import importlib.util
import os
from pathlib import Path
import tempfile
import unittest

spec=importlib.util.spec_from_file_location('snapshot',Path(__file__).resolve().parents[1]/'deploy/lib/static_snapshot.py')
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)

class StaticPublication(unittest.TestCase):
    def setUp(self):
        self.temporary=tempfile.TemporaryDirectory();self.root=Path(self.temporary.name)
        self.stage=self.root/'stage';self.stage.mkdir();(self.stage/'current').mkdir()
        self.quarantine=self.root/'quarantine';self.quarantine.mkdir(mode=0o700)
        (self.stage/'.release-id').write_text('20261222T120000Z-abcdef123456\n')
        (self.stage/'current/index.html').write_text('original')
    def tearDown(self):self.temporary.cleanup()
    def capture(self,**kwargs):return module.snapshot(self.stage,self.quarantine,**kwargs)
    def test_copied_content_is_independent_of_later_staging_writes(self):
        _,result=self.capture();(self.stage/'current/index.html').write_text('changed')
        self.assertEqual((result/'index.html').read_text(),'original')
        self.assertEqual(result.stat().st_mode&0o777,0o700)
    def test_rejects_symbolic_link(self):
        (self.stage/'current/link').symlink_to('/etc/passwd')
        with self.assertRaises((ValueError,OSError)):self.capture()
        self.assertEqual(list(self.quarantine.iterdir()),[])
    def test_rejects_hard_link(self):
        os.link(self.stage/'current/index.html',self.stage/'current/linked')
        with self.assertRaises(ValueError):self.capture()
    def test_rejects_fifo_without_opening_it(self):
        os.mkfifo(self.stage/'current/pipe')
        with self.assertRaises(ValueError):self.capture()
    def test_rejects_sensitive_filenames(self):
        (self.stage/'current/.env.production').write_text('not published')
        with self.assertRaises(ValueError):self.capture()
    def test_rejects_oversized_snapshot(self):
        with self.assertRaises(ValueError):self.capture(max_bytes=2)
    def test_rejects_staging_root_symlink(self):
        alias=self.root/'alias';alias.symlink_to(self.stage)
        with self.assertRaises(OSError):module.snapshot(alias,self.quarantine)
    def test_rejects_release_identifier_link(self):
        (self.stage/'.release-id').unlink();(self.stage/'.release-id').symlink_to('/etc/hostname')
        with self.assertRaises(OSError):self.capture()

if __name__=='__main__':unittest.main()
