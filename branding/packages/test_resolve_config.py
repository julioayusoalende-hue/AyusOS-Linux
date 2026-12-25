from contextlib import redirect_stdout
import io
import importlib.util
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import shutil

spec=importlib.util.spec_from_file_location('resolver',Path(__file__).with_name('resolve-config.py'))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
BASE=b'[options]\nArchitecture = auto\nSigLevel = Required DatabaseOptional\n[ayusos]\nServer = https://example.invalid/$repo/$arch\n[core]\nServer = https://example.invalid/$repo/$arch\n'
COSMETIC=BASE.replace(b'Architecture',b'Color\nArchitecture')

class PolicyTests(unittest.TestCase):
    def test_cosmetics_only(self):
        self.assertEqual(m.active_lines(BASE),m.active_lines(COSMETIC))
        self.assertTrue(m.same_policy(BASE,COSMETIC,[BASE.decode(),'ayusos\ncore'],[COSMETIC.decode(),'ayusos\ncore']))
    def test_security_and_repo_changes(self):
        for changed in (BASE.replace(b'Required',b'Never'),BASE.replace(b'ayusos',b'foreign'),BASE.replace(b'https:',b'http:'),BASE.replace(b'Architecture = auto',b'Architecture = i686'),BASE+b'Include = /tmp/new\n',BASE.replace(b'[core]',b'[core]\nColor')):
            with self.subTest(changed=changed): self.assertNotEqual(m.active_lines(BASE),m.active_lines(changed))
    def test_effective_repos_and_settings_protected(self):
        a=[BASE.decode(),'ayusos\ncore']
        self.assertFalse(m.same_policy(BASE,COSMETIC,a,[COSMETIC.decode(),'core\nayusos']))
        self.assertFalse(m.same_policy(BASE,COSMETIC,a,[COSMETIC.decode().replace('Required','Never'),'ayusos\ncore']))
    def test_controls_rejected(self):
        for text in (b'abc\x1b]0;bad',b'a\x00b',b'a\rb',b'\xff'):
            with self.assertRaises((ValueError,UnicodeError)):m.clean_text(text)
    def test_diff_cap(self):
        with self.assertRaises(ValueError): m.diff_lines(b'a\n'*500,b'b\n'*500)
    @unittest.skipUnless(shutil.which('pacman-conf'),'pacman-conf not present outside Arch')
    def test_actual_pacman_conf(self):
        with tempfile.TemporaryDirectory() as t:
            d=Path(t);(d/'pacman.conf').write_bytes(BASE);(d/'pacman.conf.pacnew').write_bytes(COSMETIC)
            self.assertTrue(m.compatible('pacman.conf',BASE,COSMETIC,etc=d))
            (d/'pacman.conf.pacnew').write_bytes(BASE.replace(b'Required',b'Never'))
            self.assertFalse(m.compatible('pacman.conf',BASE,(d/'pacman.conf.pacnew').read_bytes(),etc=d))

class FileTests(unittest.TestCase):
    def setUp(self):
        self.t=tempfile.TemporaryDirectory();self.addCleanup(self.t.cleanup)
        self.d=Path(self.t.name)/'etc';self.d.mkdir(mode=0o755)
        self.a=Path(self.t.name)/'archive';self.a.mkdir(mode=0o700)
        self.uid=os.getuid();self.dfd=m.files.secure_dir(self.d,self.uid);self.afd=m.files.secure_dir(self.a,self.uid)
        self.addCleanup(os.close,self.dfd);self.addCleanup(os.close,self.afd)
        self.name='pacman.conf';self.active=self.d/self.name;self.new=self.d/(self.name+'.pacnew')
        self.active.write_bytes(BASE);self.new.write_bytes(COSMETIC)
    def validate(self,path): return [path.read_text(),'ayusos\ncore']
    def pair(self,name=None): return m.pair(self.dfd,name or self.name,self.uid)
    def resolve(self,decision,preview=None,check=lambda b:True,validate=None,name=None):
        return m.resolve(self.dfd,self.afd,name or self.name,preview or self.pair(name),decision,self.uid,validate or self.validate,check,self.d)
    def test_identical_archive(self):
        self.new.write_bytes(BASE)
        self.resolve('identical');self.assertEqual(self.active.read_bytes(),BASE);self.assertFalse(self.new.exists())
        self.assertEqual({x.read_bytes() for x in self.a.iterdir()},{BASE})
    def test_differing_auto_refuses(self):
        with self.assertRaises(ValueError):self.resolve('identical')
        self.assertTrue(self.new.exists());self.assertEqual(self.active.read_bytes(),BASE)
    def test_keep_real_difference(self):
        data=BASE.replace(b'Required',b'Never');self.new.write_bytes(data)
        self.resolve('keep');self.assertEqual(self.active.read_bytes(),BASE);self.assertFalse(self.new.exists())
        self.assertEqual({x.read_bytes() for x in self.a.iterdir()},{BASE,data})
        for f in self.a.iterdir(): self.assertEqual(f.stat().st_mode & 0o777,0o600)
    def test_apply_cosmetic_preserves_mode(self):
        self.active.chmod(0o600);self.resolve('apply');self.assertEqual(self.active.read_bytes(),COSMETIC);self.assertFalse(self.new.exists())
        self.assertEqual(self.active.stat().st_mode&0o777,0o600)
    def test_apply_insecure_proposal_refused(self):
        self.new.write_bytes(BASE.replace(b'Required',b'Never'))
        with self.assertRaises(ValueError):self.resolve('apply')
        self.assertEqual(self.active.read_bytes(),BASE);self.assertTrue(self.new.exists())
    def test_unverified_package_refused(self):
        with self.assertRaises(ValueError):self.resolve('apply',check=lambda b:False)
        self.assertTrue(self.new.exists());self.assertEqual(self.active.read_bytes(),BASE)
    def test_validation_failure_restores_original(self):
        def validates(path):
            if path==self.active and path.read_bytes()==COSMETIC:raise ValueError('failed')
            return self.validate(path)
        with self.assertRaises(ValueError):self.resolve('apply',validate=validates)
        self.assertEqual(self.active.read_bytes(),BASE);self.assertTrue(self.new.exists())
        self.assertEqual({x.read_bytes() for x in self.a.iterdir()},{BASE,COSMETIC})
    def test_stale_preview_refused(self):
        preview=self.pair();self.new.write_bytes(b'changed')
        with self.assertRaises(ValueError):self.resolve('keep',preview)
        self.assertEqual(self.new.read_bytes(),b'changed');self.assertEqual(self.active.read_bytes(),BASE)
    def test_symlink_proposal_refused(self):
        self.new.unlink();self.new.symlink_to(self.active)
        with self.assertRaises(OSError):self.pair()
        self.assertTrue(self.new.is_symlink())
    def test_hardlink_proposal_refused(self):
        os.link(self.new,self.d/'copy')
        with self.assertRaises(ValueError):self.pair()
    def test_world_writable_refused(self):
        self.new.chmod(0o666)
        with self.assertRaises(ValueError):self.pair()
    def test_archive_full_refuses(self):
        for i in range(m.files.ARCHIVE_LIMIT):(self.a/str(i)).write_text('old')
        with self.assertRaises(ValueError):self.resolve('keep')
        self.assertTrue(self.new.exists());self.assertEqual(self.active.read_bytes(),BASE)
    def test_dns_regular_never_applied(self):
        (self.d/'resolv.conf').write_text('nameserver 192.0.2.1\n');(self.d/'resolv.conf.pacnew').write_text('nameserver 192.0.2.2\n')
        with self.assertRaises(ValueError):self.resolve('apply',name='resolv.conf')
        self.resolve('keep',name='resolv.conf');self.assertEqual((self.d/'resolv.conf').read_text(),'nameserver 192.0.2.1\n');self.assertFalse((self.d/'resolv.conf.pacnew').exists())
    def test_managed_dns_symlink_preserved(self):
        p=self.d/'resolv.conf';p.symlink_to('/run/systemd/resolve/stub-resolv.conf');(self.d/'resolv.conf.pacnew').write_text('# Managed by filesystem\n')
        with self.assertRaises(ValueError):self.resolve('identical',name='resolv.conf')
        self.resolve('keep',name='resolv.conf');self.assertTrue(p.is_symlink());self.assertEqual(os.readlink(p),'/run/systemd/resolve/stub-resolv.conf')
        self.assertFalse((self.d/'resolv.conf.pacnew').exists());self.assertTrue(any(x.name.startswith('resolv.conf.enlace') for x in self.a.iterdir()))
    def test_unknown_dns_symlink_refused(self):
        (self.d/'resolv.conf').symlink_to('/tmp/unrelated');(self.d/'resolv.conf.pacnew').write_text('nameserver 192.0.2.2\n')
        with self.assertRaises(ValueError):self.pair('resolv.conf')
    def test_explicit_confirmation(self):
        with patch.object(m,'compatible',return_value=False),patch('builtins.input',side_effect=['c','']): self.assertIsNone(m.guided_decision(self.name,self.pair()))
        with patch.object(m,'compatible',return_value=False),patch('builtins.input',side_effect=['c','s']): self.assertEqual(m.guided_decision(self.name,self.pair()),'keep')
    def test_details_hidden_by_default(self):
        output=io.StringIO()
        with patch.object(m,'compatible',return_value=False),patch('builtins.input',return_value=''),redirect_stdout(output):
            self.assertIsNone(m.guided_decision(self.name,self.pair()))
        self.assertIn('Recomendación:',output.getvalue())
        self.assertIn('D = ver detalles técnicos',output.getvalue())
        self.assertNotIn('Detalle de las diferencias',output.getvalue())
        self.assertNotIn('+Color',output.getvalue())
    def test_details_repeat_summary_and_do_not_decide(self):
        output=io.StringIO()
        with patch.object(m,'compatible',return_value=False),patch('builtins.input',side_effect=['D','d','']),redirect_stdout(output):
            self.assertIsNone(m.guided_decision(self.name,self.pair()))
        value=output.getvalue()
        self.assertEqual(value.count('Detalle de las diferencias'),2)
        self.assertEqual(value.count('Recomendación:'),3)
        self.assertIn('+Color',value)
        self.assertTrue(self.new.exists())
        self.assertEqual(self.active.read_bytes(),BASE)
    def test_details_then_apply_needs_confirmation(self):
        for answers,expected in ((['d','a',''],None),(['d','a','s'],'apply')):
            with patch.object(m,'compatible',return_value=True),patch.object(m,'proposal_is_package_version',return_value=True),patch('builtins.input',side_effect=answers),redirect_stdout(io.StringIO()):
                self.assertEqual(m.guided_decision(self.name,self.pair()),expected)
        self.assertTrue(self.new.exists())
        self.assertEqual(self.active.read_bytes(),BASE)
    def test_long_diff_stays_pending_without_prompt(self):
        self.new.write_bytes(b'changed\n'*500)
        self.active.write_bytes(b'current\n'*500)
        with patch.object(m,'compatible',return_value=False),patch('builtins.input') as prompt,redirect_stdout(io.StringIO()):
            with self.assertRaises(ValueError): m.guided_decision(self.name,self.pair())
        prompt.assert_not_called()
        self.assertTrue(self.new.exists())
    def test_dns_detail_cannot_enable_apply(self):
        (self.d/'resolv.conf').symlink_to('/run/systemd/resolve/stub-resolv.conf')
        (self.d/'resolv.conf.pacnew').write_text('# Managed by filesystem\n')
        output=io.StringIO()
        with patch('builtins.input',side_effect=['d','a']),redirect_stdout(output):
            self.assertIsNone(m.guided_decision('resolv.conf',self.pair('resolv.conf')))
        self.assertIn('Propuesta:',output.getvalue())
        self.assertNotIn('A = aplicar',output.getvalue())
        self.assertTrue((self.d/'resolv.conf.pacnew').exists())
    def test_default_no_change(self):
        with patch.object(m,'compatible',return_value=False),patch('builtins.input',return_value=''):self.assertIsNone(m.guided_decision(self.name,self.pair()))
        self.assertTrue(self.new.exists());self.assertEqual(self.active.read_bytes(),BASE)

if __name__=='__main__':unittest.main()
