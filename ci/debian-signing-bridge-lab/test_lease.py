import hashlib,subprocess,tempfile,unittest
from pathlib import Path
from test_guard import Guard
import verify_lease as v
class Lease(unittest.TestCase):
 def setUp(self):
  self.fixture=Guard();self.fixture.setUp();self.addCleanup(self.fixture.tearDown)
  self.root=self.fixture.root;self.archive=self.fixture.archive;self.a=self.fixture.a
  self.tree=self.root/'git';self.tree.mkdir()
  self.signed=self.root/'signed';self.signed.mkdir()
  for f in ('Release','InRelease','Release.gpg','PUBLIC-SHA256SUMS'):(self.signed/f).write_bytes((self.archive/'Release').read_bytes() if f=='Release' else b'synthetic signature')
  self.exec('init','-q')
  self.exec('config','user.name','Synthetic');self.exec('config','user.email','synthetic@example.invalid')
  for f in ('Packages',self.fixture.debname):(self.tree/f).write_bytes((self.archive/f).read_bytes())
  (self.tree/'README.md').write_text('preserve')
  self.exec('add','.');self.exec('commit','-qm','base')
  self.a['base_commit']=self.exec('rev-parse','HEAD')
 def exec(self,*args):return subprocess.check_output(['git','-C',str(self.tree),*args],text=True).strip()
 def test_valid(self):
  v.validate(self.a,self.tree,self.archive,self.signed,self.a['base_commit'])
  for f in self.archive.iterdir():(self.tree/f.name).write_bytes(f.read_bytes())
  for n in ('InRelease','Release.gpg'):(self.tree/n).write_bytes((self.signed/n).read_bytes())
  self.exec('add','.');self.exec('commit','-qm','approved')
  v.verify_commit(self.a,self.tree,self.exec('rev-parse','HEAD'),self.signed)
 def test_moved_base(self):
  with self.assertRaises(ValueError):v.validate(self.a,self.tree,self.archive,self.signed,'b'*40)
 def test_history_changed(self):
  (self.tree/self.fixture.debname).write_bytes(b'changed')
  with self.assertRaises(ValueError):v.validate(self.a,self.tree,self.archive,self.signed,self.a['base_commit'])
 def test_unrelated_change(self):
  for f in self.archive.iterdir():(self.tree/f.name).write_bytes(f.read_bytes())
  for n in ('InRelease','Release.gpg'):(self.tree/n).write_bytes((self.signed/n).read_bytes())
  (self.tree/'README.md').write_text('unapproved')
  self.exec('add','.');self.exec('commit','-qm','bad')
  with self.assertRaises(ValueError):v.verify_commit(self.a,self.tree,self.exec('rev-parse','HEAD'),self.signed)
if __name__=='__main__':unittest.main()
