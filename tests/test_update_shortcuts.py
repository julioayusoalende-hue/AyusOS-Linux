import configparser
import re
import unittest
from pathlib import Path
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "remaster/release"


class SystemUpdateTests(unittest.TestCase):
    def test_launcher_names_commands_and_svg_assets(self):
        for icon, name, option in (
            ("ayusos-actualizacion-paquetes", "Actualización de paquetes", "--maintenance-standard"),
            ("ayusos-gestor-software", "Gestor de software", "--software"),
        ):
            with self.subTest(icon=icon):
                desktop = configparser.ConfigParser(interpolation=None)
                desktop.read(PACKAGE / f"usr/share/applications/{icon}.desktop")
                entry = desktop["Desktop Entry"]
                self.assertEqual(entry["Name"], name)
                self.assertEqual(entry["Exec"], "aio-debian-gui " + option)
                self.assertEqual(entry["Terminal"], "false")
                svg = PACKAGE / f"usr/share/icons/hicolor/scalable/apps/{entry['Icon']}.svg"
                self.assertEqual(ElementTree.parse(svg).getroot().tag, "{http://www.w3.org/2000/svg}svg")

    def test_system_update_requires_matching_aio_and_extension(self):
        control = (PACKAGE / "DEBIAN/control").read_text()
        version = re.search(r"^Version: (.+)$", control, re.M)[1]
        self.assertEqual(version, "1.5.1")
        self.assertIn('AYUSOS_VERSION="' + version + '"', (PACKAGE / "etc/ayusos-release").read_text())
        self.assertIn("aio-debian-gui (>= 1:1.6.11)", control)
        self.assertIn("ayusos-control-center (>= 1.6.11)", control)


if __name__ == "__main__":
    unittest.main()
