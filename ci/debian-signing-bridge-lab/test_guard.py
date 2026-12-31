import importlib.util,tempfile,json,unittest,gzip,hashlib
from pathlib import Path
from datetime import datetime,timezone,timedelta
from email.utils import format_datetime
spec=importlib.util.spec_from_file_location('guard',Path(__file__).with_name('guard-approved.py'))
g=importlib.util.module_from_spec(spec);spec.loader.exec_module(g)
def digest(b):return hashlib.sha256(b).hexdigest()
class Guard(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name);self.archive=self.root/'archive';self.archive.mkdir(); self.manifest=self.root/'approval.json';self.ring=self.root/'ring';self.ring.write_bytes(b'fake public ring only')
  self.now=datetime.now(timezone.utc); self.debname='example_1.0_all.deb'; self.deb=b'fake inert unit test only'
  self.pkg=f'Package: example\nVersion: 1.0\nFilename: ./{self.debname}\nSize: {len(self.deb)}\nSHA256: {digest(self.deb)}\n'.encode()
  self.gz=gzip.compress(self.pkg,mtime=0)
  self.release=(f'Origin: AyusOS\nLabel: AyusOS\nDate: {format_datetime(self.now)}\nValid-Until: {format_datetime(self.now+timedelta(days=20))}\nSHA256:\n {digest(self.pkg)} {len(self.pkg)} Packages\n {digest(self.gz)} {len(self.gz)} Packages.gz\n').encode()
  files={'Release':self.release,'Packages':self.pkg,'Packages.gz':self.gz,self.debname:self.deb}
  for n,b in files.items():(self.archive/n).write_bytes(b)
  self.a={'schema':1,'enabled':True,'repository':'julioayusoalende-hue/AyusOS-Linux','control_ref':'refs/heads/apt-v4-signing-control','base_commit':'a'*40,'candidate_commit':'b'*40,'workflow_id':1,'run_id':2,'artifact_id':3,'artifact_digest':'sha256:'+'c'*64,'files':{n:digest(b) for n,b in files.items()},'public_keyring_sha256':digest(self.ring.read_bytes()),'primary_fingerprint':'D4556BDD015EBB368A903913B9EBD8201A2EEA9E','subkey_fingerprint':'A'*40,'approval_expires':(self.now+timedelta(hours=1)).isoformat()}; self.save()
 def tearDown(self):self.tmp.cleanup()
 def save(self):self.manifest.write_text(json.dumps(self.a))
 def check(self):return g.approval(self.manifest,self.now)
 def test_valid(self):
  a=self.check();g.check_archive(a,self.archive);g.check_release(a,self.archive/'Release',self.ring)
 def test_disabled(self):
  self.a['enabled']=False;self.save()
  with self.assertRaises(ValueError):self.check()
 def test_expired(self):
  self.a['approval_expires']=(self.now-timedelta(seconds=1)).isoformat();self.save()
  with self.assertRaises(ValueError):self.check()
 def test_scope(self):
  self.a['repository']='elsewhere/repo';self.save()
  with self.assertRaises(ValueError):self.check()
 def test_path(self):
  self.a['files']['../file']='a'*64;self.save()
  with self.assertRaises(ValueError):self.check()
 def test_changed_deb(self):
  (self.archive/self.debname).write_bytes(b'changed')
  with self.assertRaises(ValueError):g.check_archive(self.check(),self.archive)
 def test_extra_file(self):
  (self.archive/'script.sh').write_bytes(b'not executable')
  with self.assertRaises(ValueError):g.check_archive(self.check(),self.archive)
 def test_symlink(self):
  f=self.archive/self.debname;f.unlink();f.symlink_to(self.ring)
  with self.assertRaises(ValueError):g.check_archive(self.check(),self.archive)
 def test_changed_ring(self):
  self.ring.write_bytes(b'changed')
  with self.assertRaises(ValueError):g.check_release(self.check(),self.archive/'Release',self.ring)
 def test_release_expiry(self):
  s=self.release.decode().replace(format_datetime(self.now+timedelta(days=20)),format_datetime(self.now+timedelta(days=40))).encode()
  with self.assertRaises(ValueError):g.release_policy(s,self.now)
 def test_casefold_duplicate_release_field(self):
  with self.assertRaises(ValueError):g.release_policy(self.release.replace(b'Origin: AyusOS\n',b'Origin: AyusOS\norigin: AyusOS\n'),self.now)
 def test_casefold_duplicate_package_field(self):
  pkg=self.pkg.replace(b'Package: example\n',b'Package: example\npackage: other\n')
  gz=gzip.compress(pkg,mtime=0)
  release=self.release.decode().replace(f'{digest(self.pkg)} {len(self.pkg)} Packages',f'{digest(pkg)} {len(pkg)} Packages').replace(f'{digest(self.gz)} {len(self.gz)} Packages.gz',f'{digest(gz)} {len(gz)} Packages.gz').encode()
  for n,b in [('Release',release),('Packages',pkg),('Packages.gz',gz)]:
   (self.archive/n).write_bytes(b);self.a['files'][n]=digest(b)
  self.save()
  with self.assertRaises(ValueError):g.check_archive(self.check(),self.archive)
 def test_secret_only(self):
  def listing(primary_marker,subkey_marker):
   def row(kind,marker):return ':'.join([kind]+['']*13+[marker,''])
   def fpr(f):return ':'.join(['fpr']+['']*8+[f,''])
   return '\n'.join([row('sec',primary_marker),fpr(self.a['primary_fingerprint']),row('ssb',subkey_marker),fpr(self.a['subkey_fingerprint'])])
  g.check_secret_listing(listing('#','+'),self.a['primary_fingerprint'],self.a['subkey_fingerprint'])
  with self.assertRaises(ValueError):g.check_secret_listing(listing('+','+'),self.a['primary_fingerprint'],self.a['subkey_fingerprint'])
  with self.assertRaises(ValueError):g.check_secret_listing(listing('#','#'),self.a['primary_fingerprint'],self.a['subkey_fingerprint'])
if __name__=='__main__':unittest.main()
