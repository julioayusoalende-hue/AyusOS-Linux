import unittest
from unittest.mock import patch, Mock
import upkeep as u


class TestPlan(unittest.TestCase):
    def setUp(self):
        self.rows = [dict(name='demo',label='demo 1-1',size=200,identity='ab')]
        self.token = u.r.digest(self.rows)

    def test_scopes(self):
        self.assertEqual(set(u.LABEL), {'user','cache','system','pacman'})
        self.assertNotIn('user',u.ADMIN)

    def test_changed(self):
        with patch.object(u,'inspect',return_value=[]), patch.object(u.r,'apply') as apply:
            with self.assertRaises(ValueError):
                u.clean('pacman',self.token)
            apply.assert_not_called()

    def test_no_recovery(self):
        with patch.object(u,'record'), patch.object(u,'inspect',return_value=self.rows), patch.object(u,'backup_package',side_effect=ValueError('sin copia')), patch.object(u.r,'apply') as apply:
            self.assertIn('pendientes',u.clean('pacman',self.token))
            apply.assert_not_called()

    def test_every_pending_item(self):
        rows = [dict(name=x) for x in ('uno','dos','tres')]
        with patch.object(u,'inspect',return_value=rows), patch.object(u,'record') as log, \
                patch.object(u,'backup_package',side_effect=ValueError('sin copia')):
            u.batch(['pacman'],None)
            for row in rows:
                log.assert_any_call('pacman','Pendiente · '+row['name']+' · sin copia')

    def test_space(self):
        disk = Mock(total=40*u.GIB,free=5*u.GIB)
        with patch.object(u.shutil,'disk_usage',return_value=disk), \
                patch.object(u.sp,'check_output',return_value=b'0 directory') as du:
            u.check_space(u.SYSTEM,10)
            with self.assertRaisesRegex(ValueError,'reserva'):
                u.check_space(u.SYSTEM,u.GIB)
            disk.free=30*u.GIB
            du.return_value=str(5*u.GIB).encode()
            with self.assertRaisesRegex(ValueError,'límite'):
                u.check_space(u.SYSTEM,1)

    def test_new_orphans_not_included(self):
        with patch.object(u,'inspect',side_effect=[self.rows,self.rows+[dict(name='other')]]), patch.object(u,'backup_package'), patch.object(u,'record'), patch.object(u.r,'apply') as apply:
            u.clean('pacman',self.token)
            self.assertEqual(apply.call_count,1)
            self.assertEqual(apply.call_args.args[-1],'demo')

    def test_personal_never_root(self):
        with patch.object(u.os,'geteuid',return_value=0):
            with self.assertRaises(ValueError):
                u.backup_runtime('user',{})

    def test_shared(self):
        with patch.object(u.os,'geteuid',return_value=0),patch.object(u,'single_account',return_value=False):
            with self.assertRaises(ValueError):
                u.backup_runtime('system',{})

    def test_missing(self):
        with patch.object(u,'inspect',side_effect=ValueError('sin Flatpak')),patch.object(u,'record') as log:
            result = u.batch(['system','user'],None)
            self.assertEqual(log.call_count,2)
            self.assertTrue(all('Pendiente' in x for x in result.values()))

    def test_live(self):
        with patch.object(u.Path,'exists',return_value=True):
            with self.assertRaises(ValueError):
                u.main(['scan'])

    def test_no_services(self):
        with self.assertRaises(ValueError):
            u.manual({'services':'x'})


if __name__=='__main__':
    unittest.main()
