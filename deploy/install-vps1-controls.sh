#!/usr/bin/env bash
# Run only from an administrator-owned, reviewed bundle (not the build tree).
set -Eeuo pipefail
PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ ${EUID} == 0 && $# == 0 ]] || { printf 'Run as root without arguments.\n' >&2; exit 1; }
bundle_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
/usr/bin/python3 - "$bundle_dir" <<'PY'
import os,stat,sys
from pathlib import Path
root=Path(sys.argv[1])
for path in (root,*root.parents):
    value=path.stat()
    if value.st_uid!=0 or value.st_mode&0o022:
        raise SystemExit('Administrative bundle has an untrusted writable ancestor: '+str(path))
for name in ('publish-salvium-website','publish-salvium-docs','lib/static_snapshot.py','../public/downloads/approved-releases.json'):
    path=root/name
    for parent in (path,path.parent):
        value=parent.lstat()
        if stat.S_ISLNK(value.st_mode) or value.st_uid!=0 or value.st_mode&0o022:
            raise SystemExit('Administrative files must be root-owned and not writable by build/deploy users')
PY
install -d -o root -g root -m 0755 /etc/salvium-web
install -o root -g root -m 0644 "$bundle_dir/../public/downloads/approved-releases.json" /etc/salvium-web/approved-releases.json
install -d -o root -g root -m 0755 /usr/local/libexec/salvium
install -o root -g root -m 0755 "$bundle_dir/lib/static_snapshot.py" /usr/local/libexec/salvium/static_snapshot.py
install -o root -g root -m 0755 "$bundle_dir/publish-salvium-website" /usr/local/sbin/publish-salvium-website
install -o root -g root -m 0755 "$bundle_dir/publish-salvium-docs" /usr/local/sbin/publish-salvium-docs
for site in www.salvium.network docs.salvium.network; do
  [[ ! -L /var/www/$site && ! -L /var/www/$site/releases ]] || exit 1
  install -d -o root -g root -m 0755 "/var/www/$site" "/var/www/$site/releases"
done
# This installer neither selects Nginx configuration nor imports SSH keys.
visudo -cf /etc/sudoers.d/salvium-website-deploy
visudo -cf /etc/sudoers.d/salvium-docs-deploy
printf 'Installed reviewed static publishers. Site content and SSH keys are unchanged.\n'
