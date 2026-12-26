import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import repos as r

MAIN = b'[options]\nArchitecture = auto\n[core]\nServer = https://example.invalid\n'

class Tests(unittest.TestCase):
    def test_insert(self):
        new = r.plan(MAIN,r.OFFICIAL)
        self.assertIn((r.INCLUDE+'\n[core]').encode(), new)
        self.assertEqual(new,r.plan(new,None))

    def test_priority(self):
        start=b'[options]\n[ayusos-testing]\nServer = https://example.invalid\n'
        other=b'[cachyos]\n[extra]\n'
        line=(r.INCLUDE+'\n').encode()
        desired=start+line+other
        for original in (desired,start+other+line,start+other):
            self.assertEqual(r.plan(original,r.OFFICIAL),desired)
        with self.assertRaises(ValueError):
            r.plan(start+other+line+b'# local\n',r.OFFICIAL)

    def test_custom(self):
        for main,repo in [(MAIN,b'custom'),(MAIN+b'[ayusos]\n',None),
                          (MAIN+(r.INCLUDE+'\n').encode()*2,None),(b'',None)]:
            with self.assertRaises(ValueError):
                r.plan(main,repo)

    def test_policy(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d)/'test'
            config = MAIN.replace(b'[core]',r.OFFICIAL+b'\n[core]')
            p.write_bytes(config)
            r.validate(p)
            p.write_bytes(config.replace(b'DatabaseRequired',b'DatabaseOptional'))
            with self.assertRaises(ValueError):
                r.validate(p)

    def test_no_http(self):
        self.assertEqual(r.online('test','http://example.invalid',r.KEY),'se requiere HTTPS')

    def test_signature(self):
        with tempfile.TemporaryDirectory() as d:
            db = Path(d)/'index.db'
            key = Path('key.gpg').absolute()
            self.assertEqual(r.verify(db,key),'sin índice')
            db.write_bytes(b'changed')
            self.assertEqual(r.verify(db,key),'sin firma local')
            Path(str(db)+'.sig').write_bytes(b'bad')
            self.assertEqual(r.verify(db,key),'firma no verificada')

    def test_rollback(self):
        with tempfile.TemporaryDirectory() as d:
            main,repo = Path(d)/'main',Path(d)/'repo'
            main.write_bytes(MAIN)
            new=r.plan(MAIN,None)
            backup=Path(d)/'backup'
            backup.mkdir()
            with patch.object(r,'MAIN',main),patch.object(r,'REPO',repo), \
                 patch.object(r,'candidate',return_value=(MAIN,new,None)), \
                 patch.object(r,'validate',side_effect=[None,ValueError('fallo')]), \
                 patch.object(r.tempfile,'TemporaryDirectory',return_value=tempfile_dir(d)), \
                 patch.object(r.tempfile,'mkdtemp',return_value=str(backup)):
                with self.assertRaisesRegex(ValueError,'fallo'):
                    r.restore()
            self.assertEqual(main.read_bytes(),MAIN)
            self.assertEqual((backup/'pacman.conf').read_bytes(),MAIN)
            self.assertFalse(repo.exists())

from contextlib import nullcontext as tempfile_dir
unittest.main()
