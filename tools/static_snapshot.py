#!/usr/bin/env python3
"""Copy untrusted static-site staging into a fresh administrator-owned snapshot."""
import argparse
import os
from pathlib import Path
import re
import shutil
import stat
import tempfile

DIRECTORY=os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC
FILE=os.O_RDONLY|os.O_NONBLOCK|os.O_NOFOLLOW|os.O_CLOEXEC
SENSITIVE=re.compile(r'^(?:\.env.*|.*\.(?:pem|key|p12|pfx))$',re.I)


def snapshot(staging,quarantine,max_files=10000,max_bytes=500000000):
    stage=os.open(staging,DIRECTORY)
    result=None
    try:
        release_fd=os.open('.release-id',FILE,dir_fd=stage)
        with os.fdopen(release_fd,'rb') as source:
            metadata=os.fstat(source.fileno())
            if not stat.S_ISREG(metadata.st_mode) or metadata.st_nlink!=1 or metadata.st_size>96:
                raise ValueError('Invalid release identifier file')
            release=source.read(97).decode('ascii').strip()
        if not re.fullmatch(r'[0-9]{8}T[0-9]{6}Z-[0-9a-f]{7,40}',release):
            raise ValueError('Invalid release identifier')
        root=os.open('current',DIRECTORY,dir_fd=stage)
        try:
            result=Path(tempfile.mkdtemp(prefix=release+'-',dir=quarantine))
            counts=[0,0,0]
            def copy_tree(src,dst,depth):
                if depth>32:raise ValueError('Staged directory nesting exceeds limits')
                for name in os.listdir(src):
                    if SENSITIVE.fullmatch(name) or any(ord(c)<32 for c in name):
                        raise ValueError('Staged content contains a sensitive or invalid filename')
                    metadata=os.stat(name,dir_fd=src,follow_symlinks=False)
                    if stat.S_ISDIR(metadata.st_mode):
                        counts[2]+=1
                        if counts[2]>max_files:raise ValueError('Too many staged directories')
                        child=os.open(name,DIRECTORY,dir_fd=src)
                        try:
                            os.mkdir(dst/name,0o755)
                            copy_tree(child,dst/name,depth+1)
                        finally:os.close(child)
                    elif stat.S_ISREG(metadata.st_mode):
                        counts[0]+=1
                        if counts[0]>max_files:raise ValueError('Too many staged files')
                        fd=os.open(name,FILE,dir_fd=src)
                        with os.fdopen(fd,'rb') as source:
                            before=os.fstat(source.fileno())
                            if not stat.S_ISREG(before.st_mode) or before.st_nlink!=1:
                                raise ValueError('Staged files must be regular files without hard links')
                            if before.st_size>max_bytes-counts[1]:raise ValueError('Staged content exceeds byte limit')
                            with (dst/name).open('xb') as target:
                                while chunk:=source.read(65536):
                                    counts[1]+=len(chunk)
                                    if counts[1]>max_bytes:raise ValueError('Staged content exceeds byte limit')
                                    target.write(chunk)
                            after=os.fstat(source.fileno())
                            if (before.st_size,before.st_mtime_ns,before.st_ctime_ns)!=(after.st_size,after.st_mtime_ns,after.st_ctime_ns):
                                raise ValueError('Staged content changed during copying')
                        (dst/name).chmod(0o644)
                    else:raise ValueError('Staged content contains a link or unsupported file type')
            copy_tree(root,result,0)
            return release,result
        finally:os.close(root)
    except BaseException:
        if result:shutil.rmtree(result)
        raise
    finally:os.close(stage)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('staging');parser.add_argument('quarantine');parser.add_argument('--max-bytes',type=int,default=500000000)
    args=parser.parse_args()
    try:
        release,destination=snapshot(args.staging,args.quarantine,max_bytes=args.max_bytes)
        print(release,destination)
    except (OSError,ValueError) as error:
        parser.exit(1,'Static publication rejected: '+str(error)+'\n')
