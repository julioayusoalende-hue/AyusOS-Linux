import unittest
from unittest.mock import patch, Mock
import resources as r


class Tests(unittest.TestCase):
    def test_protect(self):
        for pkg in ['linux-cachyos','limine','ayusos-apps','systemd','pacman','foo-dkms']:
            self.assertTrue(r.protected(pkg,[],[]))
        self.assertTrue(r.protected('demo',['base'],[]))
        self.assertTrue(r.protected('demo',[],['dem*']))
        self.assertFalse(r.protected('demo',[],[]))

    def test_exact(self):
        rows=[dict(name='demo',identity='1')]
        token=r.digest(['user', rows])
        with patch.object(r,'scan',return_value=rows):
            self.assertEqual(r.select_row('user',token,'demo'),rows[0])
            for scope, name in [('system','demo'),('user','other')]:
                with self.assertRaises(ValueError):
                    r.select_row(scope,token,name)
            rows[0]['identity']='2'
            with self.assertRaises(ValueError):
                r.select_row('user',token,'demo')

    def test_pinned_or_needed(self):
        with patch.object(r,'scan',return_value=[]), patch.object(r,'remove_runtime') as remove:
            with self.assertRaises(ValueError):
                r.apply('system',r.digest(['system',[]]),'runtime/org.demo.X/x86_64/stable')
            remove.assert_not_called()

    @patch('resources.os.geteuid',return_value=1000)
    @patch('resources.os.access',return_value=True)
    def test_service(self,access,uid):
        for s in ['sddm.service','systemd-logind.service','dbus.service','NetworkManager.service']:
            with self.assertRaises(ValueError):
                r.main(['services','',s])
        with patch('resources.sp.run',return_value=Mock(returncode=0)) as run, patch.object(r,'query',return_value=['active']):
            r.main(['services','','cups.service'])
            run.assert_called_once_with([r.RESTART,'cups.service'],capture_output=True)

    @patch('resources.os.geteuid',return_value=1000)
    def test_absent_and_busy(self,uid):
        with patch('resources.os.stat',side_effect=FileNotFoundError):
            self.assertIn('no está instalado',r.main(['user'])['note'])
        with patch('resources.os.path.lexists',return_value=True):
            with self.assertRaises(BlockingIOError):
                r.main(['pacman'])

    def test_query_errors(self):
        for rc,err in [(2,''),(1,'error'),(0,'warning')]:
            with patch('resources.sp.run',return_value=Mock(returncode=rc,stdout='',stderr=err)):
                with self.assertRaises(ValueError):
                    r.query('pacman',empty=True)

    def test_privilege_boundary(self):
        with patch('resources.os.geteuid',return_value=0):
            for scope in ['user','services','scheduled','bad']:
                with self.assertRaises(ValueError):
                    r.main([scope,'','x'])

if __name__=='__main__':
    unittest.main()
