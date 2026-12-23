import hashlib
import importlib.util
import os
import tempfile
import unittest
from pathlib import Path

spec=importlib.util.spec_from_file_location('reconcile',Path(__file__).with_name('reconcile-mirrors.py'))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
def url(host): return f'https://{host}.example/repo/$arch/$repo'
def line(host): return f'Server = {url(host)}\n'.encode()
def md5(data): return hashlib.md5(data,usedforsecurity=False).hexdigest()

class MergeTests(unittest.TestCase):
    def test_keep_local_priority_append_new_https(self):
        local=line('preferred')+b'# Server = '+url('disabled').encode()+b'\n'+line('custom')
        vendor=line('new')+line('preferred')+line('disabled')
        result=m.merge(local,vendor)
        self.assertTrue(result.startswith(local));self.assertEqual(m.parse(result)[0],[url('preferred'),url('custom'),url('new')])
    def test_arch_commented_template(self):
        local=line('preferred')+line('custom');vendor=b'#'+line('preferred')+b'#'+line('other')
        self.assertEqual(m.merge(local,vendor),local)
    def test_arch_unrelated_template_pending(self):
        with self.assertRaises(ValueError): m.merge(line('custom'),b'#'+line('unrelated'))
    def test_vendor_disabled_preferred_requires_review(self):
        with self.assertRaises(ValueError): m.merge(line('preferred'),b'#'+line('preferred')+line('new'))
    def test_empty_vendor(self):
        with self.assertRaises(ValueError): m.merge(line('preferred'),b'# just a comment\n')
    def test_empty_local(self):
        with self.assertRaises(ValueError): m.merge(b'# disabled\n',line('new'))
    def test_nonmirror_directive(self):
        with self.assertRaises(ValueError): m.merge(line('preferred')+b'Include = /tmp/other\n',line('new'))
    def test_insecure_new_http(self):
        with self.assertRaises(ValueError): m.merge(line('preferred'),line('new').replace(b'https:',b'http:'))
    def test_credentials_or_other_variables_rejected(self):
        for val in [b'Server = https://user:pass@mirror.example/$arch/$repo\n',b'Server = https://mirror.example/$arch/$repo/$HOME\n',b'Server = file:///tmp/$repo/$arch\n']:
            with self.subTest(val=val),self.assertRaises(ValueError): m.parse(val)
    def test_cachy_v3_v4(self):
        for arch in ['arch_v3','arch_v4']:
            value=f'Server = https://mirror.example/repo/${arch}/$repo\n'.encode()
            self.assertEqual(len(m.parse(value)[0]),1)
    def test_duplicate_and_order_only(self):
        local=line('a')+line('b');self.assertEqual(m.merge(local,line('b')+line('a')+line('a')),local)
    def test_identical_valid(self): self.assertEqual(m.merge(line('a'),line('a')),line('a'))

class FileTests(unittest.TestCase):
    def setUp(self):
        self.t=tempfile.TemporaryDirectory();self.addCleanup(self.t.cleanup)
        self.d=Path(self.t.name)/'lists';self.d.mkdir(mode=0o755)
        self.a=Path(self.t.name)/'archive';self.a.mkdir(mode=0o700)
        self.uid=os.getuid();self.dfd=m.secure_dir(self.d,self.uid);self.afd=m.secure_dir(self.a,self.uid)
        self.addCleanup(os.close,self.dfd);self.addCleanup(os.close,self.afd)
        self.name='cachyos-mirrorlist';self.active=self.d/self.name;self.new=self.d/(self.name+'.pacnew')
        self.local=line('preferred');self.vendor=line('preferred')+line('new')
        self.active.write_bytes(self.local);self.new.write_bytes(self.vendor)
    def reconcile(self,hash=None): return m.reconcile(self.dfd,self.afd,self.name,hash or md5(self.vendor),self.uid)
    def test_merge_and_archive(self):
        (self.d/'pacman.conf.pacnew').write_text('KEEP')
        self.assertIn('HTTPS',self.reconcile());self.assertFalse(self.new.exists())
        self.assertEqual(m.parse(self.active.read_bytes())[0],[url('preferred'),url('new')]);self.assertEqual((self.d/'pacman.conf.pacnew').read_text(),'KEEP')
        data={p.read_bytes() for p in self.a.iterdir()};self.assertEqual(data,{self.local,self.vendor})
        for p in self.a.iterdir(): self.assertEqual(p.stat().st_mode & 0o777,0o600)
        self.assertEqual(self.active.stat().st_mode & 0o777,0o644)
    def test_wrong_package_hash_keeps_both(self):
        with self.assertRaises(ValueError):self.reconcile('0'*32)
        self.assertEqual(self.active.read_bytes(),self.local);self.assertEqual(self.new.read_bytes(),self.vendor);self.assertFalse(list(self.a.iterdir()))
    def test_symlink_rejected(self):
        outside=self.d/'target';outside.write_bytes(self.vendor);self.new.unlink();self.new.symlink_to(outside)
        with self.assertRaises(OSError):self.reconcile()
        self.assertEqual(outside.read_bytes(),self.vendor);self.assertTrue(self.new.is_symlink())
    def test_hardlink_rejected(self):
        os.link(self.new,self.d/'copy')
        with self.assertRaises(ValueError):self.reconcile()
        self.assertTrue(self.new.exists())
    def test_group_writable_rejected(self):
        self.new.chmod(0o666)
        with self.assertRaises(ValueError):self.reconcile()
        self.assertTrue(self.new.exists())
    def test_archive_full_not_destructive(self):
        for i in range(m.ARCHIVE_LIMIT):(self.a/str(i)).write_text('old')
        with self.assertRaises(ValueError):self.reconcile()
        self.assertEqual(self.active.read_bytes(),self.local);self.assertEqual(self.new.read_bytes(),self.vendor)
    def test_repeat_is_idempotent(self):
        self.reconcile();updated=self.active.read_bytes();self.new.write_bytes(self.vendor)
        self.reconcile();self.assertEqual(updated,self.active.read_bytes());self.assertFalse(self.new.exists())
    def test_preserve_mode(self):
        self.active.chmod(0o600);self.reconcile();self.assertEqual(self.active.stat().st_mode&0o777,0o600)

if __name__=='__main__': unittest.main()
