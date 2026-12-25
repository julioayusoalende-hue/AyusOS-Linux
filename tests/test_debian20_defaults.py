import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULES = ROOT / "config/includes.chroot/etc/calamares/modules"

class SpanishDefaultsTests(unittest.TestCase):
    def test_timezone_keeps_spanish_live_defaults(self):
        config = (MODULES / "locale.conf").read_text()
        self.assertIn('region: "Europe"', config)
        self.assertIn('zone: "Madrid"', config)
        self.assertIn("useSystemTimezone: true", config)
        self.assertNotIn("\ngeoip:", config)

    def test_preserve_keyboard_without_forcing_selection(self):
        config = (MODULES / "keyboard.conf").read_text()
        self.assertIn("guessLayout: false", config)
        self.assertIn("writeEtcDefaultKeyboard: true", config)
        hook = (ROOT / "config/hooks/live/0900-ayusos.hook.chroot").read_text()
        self.assertIn('XKBLAYOUT="es"', hook)
        self.assertIn("Europe/Madrid", hook)

if __name__ == "__main__":
    unittest.main()
