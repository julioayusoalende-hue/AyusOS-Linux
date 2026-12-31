import copy,hashlib,stat,unittest,zipfile
from pathlib import Path
from test_guard import Guard
import verify_artifact as v
class Artifact(unittest.TestCase):
 def setUp(self):
  self.fixture=Guard();self.fixture.setUp()
  self.addCleanup(self.fixture.tearDown)
  self.a=self.fixture.a;self.root=self.fixture.root;self.archive=self.fixture.archive
  self.repo={'full_name':self.a['repository']}
  self.run={'id':2,'workflow_id':1,'repository':self.repo,'head_repository':self.repo,'status':'completed','conclusion':'success','head_sha':self.a['candidate_commit'],'event':'push'}
  self.art={'id':3,'digest':self.a['artifact_digest'],'expired':False,'workflow_run':{'id':2,'head_sha':self.a['candidate_commit']},'size_in_bytes':123}
 def z(self,mutator=None,pinned=True):
  p=self.root/'candidate.zip'
  with zipfile.ZipFile(p,'w',zipfile.ZIP_DEFLATED) as z:
   for f in self.archive.iterdir():
    if mutator is None or not mutator(z,f):z.write(f,f.name)
  if pinned:self.a['artifact_digest']='sha256:'+hashlib.sha256(p.read_bytes()).hexdigest()
  return p
 def test_metadata(self):self.assertEqual(v.validate_metadata(self.a,self.run,self.art),123)
 def test_failed_or_fork_run(self):
  for key,val in [('conclusion','failure'),('event','pull_request'),('head_repository',{'full_name':'evil/repo'}),('head_sha','e'*40)]:
   run={**self.run,key:val}
   with self.assertRaises(ValueError):v.validate_metadata(self.a,run,self.art)
 def test_wrong_artifact(self):
  for key,val in [('id',4),('digest','sha256:'+'1'*64),('expired',True),('workflow_run',{'id':3,'head_sha':self.a['candidate_commit']}),('size_in_bytes',v.MAX_ARCHIVE+1)]:
   with self.assertRaises(ValueError):v.validate_metadata(self.a,self.run,{**self.art,key:val})
 def test_good_zip(self):v.check_zip(self.a,self.z(),self.root/'out')
 def test_wrong_digest(self):
  with self.assertRaises(ValueError):v.check_zip(self.a,self.z(pinned=False),self.root/'out')
 def test_traversal(self):
  def mutate(z,f):
   if f.name=='Release':z.write(f,'../Release');return True
  with self.assertRaises(ValueError):v.check_zip(self.a,self.z(mutate),self.root/'out')
 def test_symlink(self):
  def mutate(z,f):
   if f.name=='Release':
    i=zipfile.ZipInfo('Release');i.create_system=3;i.external_attr=(stat.S_IFLNK|0o777)<<16;z.writestr(i,'/etc/passwd');return True
  with self.assertRaises(ValueError):v.check_zip(self.a,self.z(mutate),self.root/'out')
 def test_extra_or_duplicate(self):
  def mutate(z,f):
   if f.name=='Release':z.write(f,'Release');z.write(f,'Release')
  with self.assertRaises(ValueError):v.check_zip(self.a,self.z(mutate),self.root/'out')
 def test_changed_bytes(self):
  def mutate(z,f):
   if f.name=='Release':z.writestr('Release',b'wrong');return True
  with self.assertRaises(ValueError):v.check_zip(self.a,self.z(mutate),self.root/'out')
 def test_inner_gzip_bound(self):
  (self.archive/'Packages.gz').write_bytes(__import__('gzip').compress(b'x'*2_000_000))
  self.a['files']['Packages.gz']=hashlib.sha256((self.archive/'Packages.gz').read_bytes()).hexdigest()
  with self.assertRaises(ValueError):v.check_zip(self.a,self.z(),self.root/'out')
if __name__=='__main__':unittest.main()
