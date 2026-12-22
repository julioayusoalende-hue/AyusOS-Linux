import unittest
from unittest.mock import patch
import snapshots as s

class Tests(unittest.TestCase):
    def test_boot(self):
        for line in ['rootflags=subvol=@/.snapshots/15/snapshot rw','ro rootflags=compress=zstd,subvol=/@snapshots/15/snapshot,ssd']:
            self.assertEqual(s.boot_id(line),'15')
        for line in ['rootflags=subvol=@','subvol=/a/1/snapshot','rootflags=subvol=/a/1/snapshot-extra']:
            self.assertFalse(s.boot_id(line))

    def test_overlay(self):
        with patch.object(s,'run',return_value='overlay'),patch.object(s.Path,'read_text',return_value=''):
            self.assertFalse(s.status()['ready'])
            self.assertFalse(s.status()['restore'])

    def test_catalog(self):
        rows=s.parse_rows('0,,current,single\n2,fecha,"antes, ahora",pre\n10,hoy,,post\n')
        self.assertEqual([x['number'] for x in rows],['10','2'])
        self.assertTrue(rows[1]['before'])
        self.assertFalse(rows[0]['before'])
        self.assertEqual(rows[1]['description'],'antes, ahora')

    def test_bad_rows(self):
        with self.assertRaises(ValueError):
            s.parse_rows('bad,row')

    def test_description(self):
        for value in [' ','a\nb','x'*81]:
            with self.assertRaises(ValueError):
                s.label(value)
        self.assertEqual(s.label('  prueba  '),'AyusOS · prueba')

    def test_path(self):
        for value in ['0','-1','1/../../home','1;echo','+2','１２']:
            with self.assertRaises(ValueError):
                s.extract(value)

    def test_unknown_id(self):
        with patch.object(s,'catalog',return_value=[]),self.assertRaises(ValueError):
            s.extract('7')

    def test_non_admin(self):
        with patch.object(s.os,'geteuid',return_value=1000), self.assertRaises(ValueError):
            s.action(['create','prueba'])

    def test_busy(self):
        with patch.object(s.os,'geteuid',return_value=0),patch.object(s,'check_root'),patch.object(s.Path,'exists',return_value=True),self.assertRaisesRegex(ValueError,'Pacman'):
            s.action(['create','prueba'])

    def test_forbidden(self):
        with patch.object(s.os,'geteuid',return_value=0),patch.object(s,'check_root'),self.assertRaises(ValueError):
            s.action(['delete','1'])

unittest.main()
