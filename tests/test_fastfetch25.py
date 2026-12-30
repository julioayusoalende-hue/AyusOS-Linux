"""Debian 2.5 Fastfetch parity, precise defaults migration, native output."""
import hashlib
import types
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'remaster/release'
CANDIDATE = PACKAGE / 'usr/share/ayusos/fastfetch/config-2.5.jsonc'
OLD = ROOT / 'tests/fixtures/fastfetch-debian-2.0.1.jsonc'
SISTERS = ROOT / 'tests/fixtures/fastfetch-sisters-rc2.jsonc'
LOGO = ROOT / 'config/includes.chroot/usr/share/ayusos/fastfetch/ayusos.txt'
SCRIPT = PACKAGE / 'usr/lib/ayusos/actualizar-fastfetch'
migration = types.ModuleType('migration')
exec(compile(SCRIPT.read_bytes(), str(SCRIPT), 'exec'), migration.__dict__)


def jsonc(path):
    return json.loads('\n'.join(line for line in path.read_text().splitlines() if not line.lstrip().startswith('//')))


class Fastfetch25Tests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.target = self.root / 'etc/xdg/fastfetch/config.jsonc'
        self.source = self.root / 'usr/share/ayusos/fastfetch'
        self.target.parent.mkdir(parents=True)
        self.source.mkdir(parents=True)
        shutil.copyfile(OLD, self.target)
        shutil.copyfile(CANDIDATE, self.source / CANDIDATE.name)
        shutil.copyfile(LOGO, self.source / 'ayusos.txt')
        self.uid = os.geteuid()

    def test_exact_parity_with_both_sisters_and_native_debian_palette(self):
        self.assertEqual(hashlib.sha256(SISTERS.read_bytes()).hexdigest(),
                         '1db576c5d22ed9785bd0914a3bb27dbefd30301bc8cb87398e0397db600e021c')
        sister = jsonc(SISTERS)
        debian = jsonc(CANDIDATE)
        old = jsonc(OLD)
        self.assertEqual(debian['modules'], sister['modules'])
        self.assertEqual(debian['display']['separator'], sister['display']['separator'])
        self.assertEqual(debian['logo']['padding'], sister['logo']['padding'])
        self.assertEqual(debian['logo']['source'], old['logo']['source'])
        self.assertEqual(debian['logo']['color'], old['logo']['color'])
        self.assertEqual(debian['display']['color'], {'keys': 'red', 'title': 'red'})
        self.assertEqual(CANDIDATE.read_bytes(), (ROOT / 'config/includes.chroot/etc/xdg/fastfetch/config.jsonc').read_bytes())
        self.assertEqual(hashlib.sha256(LOGO.read_bytes()).hexdigest(), migration.STOCK_LOGO_SHA256)
        self.assertEqual(hashlib.sha256(OLD.read_bytes()).hexdigest(), migration.OLD_CONFIG_SHA256)

    def test_only_exact_stock_default_changes_and_is_idempotent(self):
        home = self.root / 'home/person/.config/fastfetch/config.jsonc'
        home.parent.mkdir(parents=True)
        home.write_text('{"modules":["title"]}\n')
        before = home.read_bytes()
        self.target.chmod(0o640)
        self.assertEqual(migration.migrate(self.root, self.uid), 'changed')
        self.assertEqual(self.target.read_bytes(), CANDIDATE.read_bytes())
        self.assertEqual(stat.S_IMODE(self.target.stat().st_mode), 0o640)
        self.assertEqual(home.read_bytes(), before)
        self.assertEqual(migration.migrate(self.root, self.uid), 'already')
        self.assertEqual(list(self.target.parent.glob('.ayusos-fastfetch-*')), [])

    def test_custom_defaults_logo_missing_config_and_links_preserved(self):
        custom = b'{"modules":["kernel"]}\n'
        self.target.write_bytes(custom)
        self.assertEqual(migration.migrate(self.root, self.uid), 'preserved')
        self.assertEqual(self.target.read_bytes(), custom)
        self.target.write_bytes(OLD.read_bytes())
        (self.source / 'ayusos.txt').write_text('custom logo')
        self.assertEqual(migration.migrate(self.root, self.uid), 'preserved')
        self.assertEqual(self.target.read_bytes(), OLD.read_bytes())
        self.target.unlink()
        self.assertEqual(migration.migrate(self.root, self.uid), 'preserved')
        self.assertFalse(self.target.exists())
        other = self.root / 'elsewhere.jsonc'
        other.write_bytes(OLD.read_bytes())
        self.target.symlink_to(other)
        self.assertEqual(migration.migrate(self.root, self.uid), 'preserved')
        self.assertTrue(self.target.is_symlink())
        self.assertEqual(other.read_bytes(), OLD.read_bytes())

    def test_native_root_birth_command_does_not_invent_date(self):
        cmd = next(module['text'] for module in jsonc(CANDIDATE)['modules'] if isinstance(module, dict) and module['type'] == 'command')
        out = subprocess.check_output(['/bin/sh', '-c', cmd], text=True).strip()
        self.assertRegex(out, r'^(?:Fecha no disponible|\d{2}/\d{2}/\d{4} · \d+ días?)$')

    def test_native_fastfetch_if_available(self):
        binary = os.environ.get('AYUSOS_FASTFETCH_BIN') or shutil.which('fastfetch')
        if not binary:
            if os.environ.get('AYUSOS_REQUIRE_NATIVE_FASTFETCH'):
                self.fail('Native Fastfetch missing')
            self.skipTest('Fastfetch binary unavailable')
        (self.root / 'home/cache').mkdir(parents=True)
        env = os.environ | {'HOME': str(self.root / 'home'), 'XDG_CONFIG_HOME': str(self.root / 'home/.config'), 'XDG_CACHE_HOME': str(self.root / 'home/cache'), 'XDG_CONFIG_DIRS': str(self.root / 'etc/xdg')}
        result = subprocess.run([binary, '--config', str(CANDIDATE), '--logo', str(LOGO), '--pipe', 'false', '--show-errors', 'true'], env=env, capture_output=True, check=True, timeout=30)
        text = re.sub(rb'\x1b\[[0-9;?]*[ -/]*[@-~]', b'', result.stdout).decode()
        order = ['Sistema', 'Distribución', 'Kernel', 'Raíz creada', 'En marcha', 'Paquetes', 'Escritorio', 'Entorno', 'Gestor', 'Pantalla', 'Intérprete', 'Terminal', 'Hardware', 'CPU', 'GPU', 'RAM', 'Disco (/)', 'Red', 'IP local']
        cursor = -1
        for label in order:
            cursor = text.index(label, cursor + 1)
        self.assertIn(b'\x1b[31m', result.stdout)
        self.assertIn(b'\x1b[37m', result.stdout)
        self.assertRegex(result.stdout, rb'\x1b\[\d+A')  # actual logo and fields side by side
        self.assertRegex(result.stdout, rb'\x1b\[\d+C')
        self.assertEqual(result.stderr, b'')
        # Fastfetch itself gives a personalized user file precedence over the
        # system config. No migration of ~/.config files is needed.
        user_config = self.root / 'home/.config/fastfetch/config.jsonc'
        user_config.parent.mkdir(parents=True)
        user_config.write_text('{"modules":[{"type":"custom","format":"AYUSOS_USER_FASTFETCH_UNCHANGED"}]}')
        custom = subprocess.run([binary, '--logo', 'none', '--pipe', 'true'], env=env, capture_output=True, check=True, timeout=15)
        self.assertIn(b'AYUSOS_USER_FASTFETCH_UNCHANGED', custom.stdout)
        self.assertNotIn('Distribución'.encode(), custom.stdout)


if __name__ == '__main__':
    unittest.main()
