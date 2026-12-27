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


if __name__=='__main__':
    unittest.main()
