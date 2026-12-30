"""Candidate package defaults, controller, and GNOME preference schema."""
import ast
import json
from pathlib import Path
import shutil
import subprocess
import unittest
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'remaster/release'
UUID = 'animation-speed@ayusos-linux'
EXTENSION = PACKAGE / 'usr/share/gnome-shell/extensions' / UUID
SCHEMA = PACKAGE / 'usr/share/glib-2.0/schemas/org.gnome.shell.extensions.ayusos-animation-speed.gschema.xml'


def extension_list(path):
    return ast.literal_eval(next(line.split('=', 1)[1] for line in path.read_text().splitlines() if line.startswith('enabled-extensions=')))


class AnimationSpeedTests(unittest.TestCase):
    def test_only_stock_enabled_extension_list_changes(self):
        stock = ROOT / 'config/includes.chroot/etc/dconf/db/local.d/20-ayusos-extensions'
        candidate = PACKAGE / 'etc/dconf/db/local.d/90-ayusos-animation-speed'
        self.assertEqual(extension_list(candidate), extension_list(stock) + [UUID])
        changed_keys = [line.split('=', 1)[0] for line in candidate.read_text().splitlines() if '=' in line and not line.startswith('#')]
        self.assertEqual(changed_keys, ['enabled-extensions'])
        self.assertNotIn('disable-user-extensions', candidate.read_text())
        self.assertNotIn('enable-animations=', candidate.read_text())

    def test_schema_metadata_and_native_animation_property(self):
        metadata = json.loads((EXTENSION / 'metadata.json').read_text())
        self.assertEqual(metadata['uuid'], UUID)
        self.assertEqual(metadata['shell-version'], ['48'])
        schema = ElementTree.parse(SCHEMA).getroot().find('schema')
        self.assertEqual(schema.attrib['id'], metadata['settings-schema'])
        entry = schema.find('key')
        self.assertEqual(entry.attrib, {'name': 'duration-factor', 'type': 'd'})
        self.assertEqual(entry.find('default').text, '0.5')
        self.assertEqual(entry.find('range').attrib, {'min': '0.25', 'max': '2.0'})
        self.assertFalse((EXTENSION / 'schemas').exists())  # System GSettings source, Debian trigger compiles it.
        self.assertIn('St.Settings.get()', (EXTENSION / 'extension.js').read_text())
        for file in ('extension.js', 'speed.js'):
            text = (EXTENSION / file).read_text()
            self.assertNotIn('enable_animations =', text)
            self.assertNotIn('eval(', text)
            self.assertNotIn('prototype.', text)
        postinst = (PACKAGE / 'DEBIAN/postinst').read_text()
        self.assertNotIn('gsettings set', postinst)
        self.assertNotIn('/home/', postinst)
        self.assertNotIn('gnome-shell --replace', postinst)

    @unittest.skipUnless(shutil.which('glib-compile-schemas'), 'glib schema compiler unavailable')
    def test_gsettings_schema_compiles(self):
        subprocess.run(['glib-compile-schemas', '--strict', '--dry-run', str(SCHEMA.parent)], check=True)

    @unittest.skipUnless(shutil.which('node'), 'Node available for safe controller unit tests')
    def test_controller(self):
        for file in EXTENSION.glob('*.js'):
            subprocess.run(['node', '--input-type=module', '--check'], input=file.read_bytes(), check=True)
        subprocess.run(['node', str(ROOT / 'tests/test_animation_speed.mjs')], check=True)


if __name__ == '__main__':
    unittest.main()
