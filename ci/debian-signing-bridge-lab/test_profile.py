import os,tempfile,unittest
from pathlib import Path
from archive_profile import Profile,SOURCE,IDENTITY,V3_RING,V4_RING,get_profile
from archive_transition import switch
class Profiles(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
  self.root=Path(self.temp.name);self.uid=os.geteuid()
  self.v3=Profile('v3','file:/synthetic/v3/',V3_RING);self.v4=Profile('v4','file:/synthetic/v4/',V4_RING)
  for n,b in [(IDENTITY,b'NAME="AyusOS Linux"\n'),(V3_RING,b'old-public'),(V4_RING,b'new-public')]:
   f=self.root/n.lstrip('/');f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(b)
  self.src=self.root/SOURCE.lstrip('/');self.src.parent.mkdir(parents=True,exist_ok=True)
  self.old=b'# preserve me\nTypes: deb\nURIs: file:/synthetic/v3/\nSuites: ./\nSigned-By: /usr/share/keyrings/ayusos-archive.gpg\nArchitectures: amd64\n'
  self.src.write_bytes(self.old);self.profiles=(self.v3,self.v4)
 def profile(self):return get_profile(self.root,self.profiles,self.uid)
 def change(self,**kw):
  cfg={'confirmed':True,'compatible':lambda:True,'preflight':lambda raw,p:True,'refresh':lambda p:True};cfg.update(kw)
  return switch(self.root,self.profiles,self.uid,**cfg)
 def test_cancel(self):
  self.assertEqual(self.change(confirmed=False),'cancelled');self.assertEqual(self.src.read_bytes(),self.old)
 def test_reject_incomplete(self):
  with self.assertRaises(ValueError):self.change(compatible=lambda:False)
  self.assertEqual(self.src.read_bytes(),self.old)
 def test_reject_bad_preflight(self):
  with self.assertRaises(ValueError):self.change(preflight=lambda raw,p:False)
  self.assertEqual(self.src.read_bytes(),self.old);self.assertFalse(self.src.with_name(self.src.name+'.pre-v4').exists())
 def test_success_and_backup(self):
  self.assertEqual(self.profile(),self.v3);self.assertEqual(self.change(),'switched');self.assertEqual(self.profile(),self.v4)
  backup=self.src.with_name(self.src.name+'.pre-v4');self.assertEqual(backup.read_bytes(),self.old)
  self.assertEqual(backup.stat().st_mode&0o777,0o600);self.assertIn('# preserve me',self.src.read_text())
  self.assertEqual(self.change(),'already-v4')
 def test_failed_refresh_rollback(self):
  with self.assertRaises(ValueError):self.change(refresh=lambda p:False)
  self.assertEqual(self.src.read_bytes(),self.old)
 def test_custom_source_denied(self):
  before=self.old.replace(b'file:/synthetic/v3/',b'https://private.example/')
  self.src.write_bytes(before)
  with self.assertRaises(ValueError):self.change()
  self.assertEqual(self.src.read_bytes(),before)
 def test_insecure_flags_denied(self):
  for flag in (b'Trusted: yes\n',b'Check-Valid-Until: no\n',b'Check-Date: no\n'):
   self.src.write_bytes(self.old+flag)
   with self.assertRaises(ValueError):self.profile()
 def test_bad_pair(self):
  self.src.write_bytes(self.old.replace(b'file:/synthetic/v3/',b'file:/synthetic/v4/'))
  with self.assertRaises(ValueError):self.profile()
 def test_symlink(self):
  real=self.src.with_suffix('.copy');self.src.rename(real);self.src.symlink_to(real)
  with self.assertRaises(ValueError):self.change()
 def test_preserve_other_backup(self):
  backup=self.src.with_name(self.src.name+'.pre-v4');backup.write_bytes(b'other backup');backup.chmod(0o600)
  with self.assertRaises(ValueError):self.change()
  self.assertEqual(backup.read_bytes(),b'other backup');self.assertEqual(self.src.read_bytes(),self.old)
 def test_existing_cc_upgrade_no_automatic_switch(self):self.assertEqual(self.profile(),self.v3)
if __name__=='__main__':unittest.main()
