import unittest
from unittest.mock import Mock, patch
import pending as p


class TestPending(unittest.TestCase):
    def test_scope(self):
        self.assertEqual(len(p.TARGETS),6)
        self.assertNotIn('/etc/shadow.pacnew',p.TARGETS)
        self.assertNotIn('/etc/pacman.conf.pacsave',p.TARGETS)

    def test_stale(self):
        f=Mock()
        f.secure_dir.return_value=4
        with patch.object(p,'snapshot'),patch.object(p,'fingerprint',return_value='changed'),patch.object(p.os,'close'):
            with self.assertRaisesRegex(ValueError,'cambiado'):
                p.keep(dict(files=f),'/etc/pacman.conf.pacnew','old',{},0)
        f.save_copy.assert_not_called()

    def test_no_merge(self):
        f=Mock()
        f.read_file.return_value=(b'list',0)
        f.parse.return_value=(['a'],set())
        f.merge.return_value=b'new'
        with self.assertRaisesRegex(ValueError,'nuevos'):
            p.mirror_policy(f,'mirrorlist',b'list',b'list')

    def test_wrong_origin(self):
        f=Mock()
        f.parse.return_value=([],set())
        f.merge.return_value=b'other'
        f.backup_md5.return_value='0'*32
        with self.assertRaisesRegex(ValueError,'paquete instalado'):
            p.mirror_policy(f,'mirrorlist',b'other',b'other')
        f.query.assert_not_called()



class RepairTests(unittest.TestCase):
    a='https://a.org/$arch/$repo'
    b='https://b.org/$arch/$repo'
    c='https://custom.org/$arch/$repo'
    def policy(self,active,disabled):
        f=Mock()
        f.parse.side_effect=[(active,set()),([self.b],disabled)]
        import re
        f.DIRECTIVE=re.compile(r'(?P<comment># )?Server = (?P<url>.*)')
        return f

    def test_retired_and_custom(self):
        f=self.policy([self.a,self.c],{self.a})
        data=f'Server = {self.a}\n# local\nServer = {self.c}\n'.encode()
        result=p.repair.mirrors(f,data,b'',None,lambda url:True)
        self.assertEqual(result,b'# '+data+f'Server = {self.b}\n'.encode())

    def test_offline(self):
        with self.assertRaisesRegex(ValueError,'conexión'):
            p.repair.mirrors(self.policy([self.a],{self.a}),b'',b'',None,lambda url:False)

    def test_deadline_before_second_server(self):
        f=self.policy([self.a],{self.a})
        f.parse.side_effect=[([self.a],set()),([self.b,self.c],{self.a})]
        probe=Mock(return_value=False)
        clock=Mock()
        clock.monotonic.side_effect=[0,0,36]
        with patch.dict(p.repair.mirrors.__globals__,time=clock):
            with self.assertRaisesRegex(ValueError,'conexión'):
                p.repair.mirrors(f,b'',b'',None,probe)
        probe.assert_called_once_with(self.b)

    def test_probe_success_after_deadline_is_not_accepted(self):
        probe=Mock(return_value=True)
        clock=Mock()
        clock.monotonic.side_effect=[0,0,36]
        with patch.dict(p.repair.mirrors.__globals__,time=clock):
            with self.assertRaisesRegex(ValueError,'conexión'):
                p.repair.mirrors(self.policy([self.a],{self.a}),b'',b'',None,probe)
        probe.assert_called_once_with(self.b)

    def test_no_official(self):
        f=self.policy([],set())
        f.parse.side_effect=[([],set()),([],{self.a})]
        with self.assertRaisesRegex(ValueError,'activos'):
            p.repair.mirrors(f,b'',b'',None,lambda url:True)

    def test_preserve_policy(self):
        local=b'[options]\nSigLevel = Required\nParallelDownloads = 2\n[ayusos]\n'
        vendor=b'[options]\nCheckSpace\nParallelDownloads = 5\nSigLevel = Optional\n'
        self.assertEqual(p.repair.pacman(local,vendor,None),local.replace(b'SigLevel',b'CheckSpace\nSigLevel'))
        self.assertIn(b'ParallelDownloads = 5',p.repair.pacman(local,vendor,local))
        self.assertIn(b'ParallelDownloads = 2',p.repair.pacman(local,vendor,vendor))

    def test_corrupt(self):
        f=Mock()
        f.query.return_value="pacman 1-1"
        with patch.dict(p.repair.prepare.__globals__,template=lambda *a:b'signed'):
            with self.assertRaisesRegex(ValueError,'difiere'):
                p.repair.prepare(dict(files=f),'pacman.conf',(b'',None,b'other',None,None),None)

if __name__=="__main__":
    unittest.main()
