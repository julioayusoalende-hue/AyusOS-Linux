import unittest
from unittest.mock import patch
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess as sp
import health as h

def process(code=0,out='',err=''):
    return sp.CompletedProcess([],code,out,err)

class HealthTests(unittest.TestCase):
    def setUp(self):
        tmp=TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name)
        self.conf=self.root/'limine.conf'
        p=patch.multiple(h,CONFIGS=[self.conf],EFI=self.root,LIVE=self.root/'iso')
        p.start()
        self.addCleanup(p.stop)

    def test_live(self):
        h.LIVE.mkdir()
        self.assertIn('live',h.boot()['summary'])

    def test_limine(self):
        self.conf.write_text('timeout: 4\n/+AyusOS\n//Linux\n  protocol: linux\n  cmdline: secret\n')
        self.assertEqual(h.boot()['level'],'ok')
        self.assertNotIn('secret',str(h.boot()))

    def test_empty_boot(self):
        self.conf.write_text('timeout: 4')
        self.assertEqual(h.boot()['level'],'warn')

    def test_missing(self):
        self.assertEqual(h.boot()['level'],'info')

    def test_units(self):
        with patch.object(h,'query',return_value=process(out='demo.service loaded failed failed Desc')) as q:
            self.assertEqual(h.units(True)['detail'],'demo.service')
            self.assertIn('--user',q.call_args.args)

    def test_orphans(self):
        with patch.object(h,'query',side_effect=[process(1),process(1,err='error'),process(out='abc\n')]):
            self.assertEqual(h.orphans()['level'],'ok')
            with self.assertRaises(ValueError):
                h.orphans()
            self.assertIn('abc',h.orphans()['detail'])

    def test_live_missing_indexes(self):
        warning="warning: database file for 'core' does not exist (use '-Sy' to download)\n"
        with patch.object(h,'query',side_effect=[process(1,err=warning),process(1,err=warning+'error')]):
            self.assertEqual(h.orphans()['level'],'ok')
            with self.assertRaises(ValueError):
                h.orphans()

    def test_dependencies(self):
        with patch.object(h,'query',return_value=process(1,err='missing dependency')):
            self.assertEqual(h.dependencies()['level'],'warn')

    def test_timeout_and_privacy(self):
        with patch.object(h,'query',side_effect=[sp.TimeoutExpired('systemctl',15),
                process(out='private.service failed'),process(1,err='/home/private'),process(out='private')]), \
                patch.object(h,'repositories',return_value=h.row('ok','ok')):
            data=h.scan()
            self.assertEqual(len(data['rows']),10)
            self.assertEqual(data['rows'][1]['level'],'unknown')
            self.assertNotIn('private',data['report'])
            self.assertIn('private',str(data['rows']))

    def test_space(self):
        with patch.object(h.shutil,'disk_usage',return_value=(10**11,10**11-1,1)):
            self.assertEqual(h.disk()['level'],'warn')

    def test_repos(self):
        key = self.root/'key.gpg'
        key.write_bytes(b'test')
        locations = patch.multiple(h.repos, BASE=self.root, KEY=key)
        locations.start()
        self.addCleanup(locations.stop)
        with patch.object(h.repos,'conf',side_effect=[['ayusos','cachyos'],[str(self.root)]]), \
             patch.object(h.repos,'validate'),patch.object(h.repos,'verify',side_effect=['firma válida','firma no verificada']):
            self.assertIn('Sistema base · firma no verificada',h.repositories()['detail'])

    def test_lock(self):
        (self.root/'db.lck').touch()
        with patch.object(h.repos,'conf',side_effect=[['core'],[str(self.root)]]):
            self.assertIn('bloqueo',h.repositories()['detail'])

if __name__=='__main__':
    unittest.main()
