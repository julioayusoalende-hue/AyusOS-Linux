import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
class LibreOfficeRepairTests(unittest.TestCase):
    def test_scoped_repair_and_smoke(self):
        helper=(ROOT/'remaster/release/usr/lib/ayusos/reparar-registro-libreoffice').read_text()
        self.assertIn('fda9a2f1bfa01c14b6e7793adf1a51779c2193dd6b2a443008612ada208d9461',helper)
        self.assertIn('a2b502ba606366b1f8183f9ed7ab1abd4251f524b75259631f627c84f3e61a4a',helper)
        self.assertIn('se conserva sin cambios',helper)
        self.assertIn('mv -T -- "$tmp" "$target"',helper)
        build=(ROOT/'remaster/crear-iso-debian-gnome.sh').read_text()
        self.assertIn('--userspec=65534:65534',build)
        self.assertIn('LIBREOFFICE_WRITER_CALC_SMOKE_PASS',build)
        self.assertIn('--convert-to xlsx',build)
if __name__=='__main__': unittest.main()
