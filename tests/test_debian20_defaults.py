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

    def test_guess_keyboard_without_forcing_selection(self):
        config = (MODULES / "keyboard.conf").read_text()
        self.assertIn("guessLayout: true", config)
        self.assertIn("writeEtcDefaultKeyboard: true", config)
        hook = (ROOT / "config/hooks/live/0900-ayusos.hook.chroot").read_text()
        self.assertIn('XKBLAYOUT="es"', hook)
        self.assertIn("Europe/Madrid", hook)

    def test_rtc_tool_is_installed_and_protected(self):
        packages = (ROOT / "config/package-lists/escritorio.list.chroot").read_text().splitlines()
        self.assertIn("util-linux-extra", packages)
        build = (ROOT / "remaster/crear-iso-debian-gnome.sh").read_text()
        self.assertIn("    util-linux-extra\n", build)
        self.assertIn('test -x "$raiz/usr/sbin/hwclock"', build)

if __name__ == "__main__":
    unittest.main()
