import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import subprocess as sp
import doctor as d
import desktop_backup as b


class Doctor(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        for ctx in (patch.multiple(d, LIVE=self.root/'live', MODULES=self.root/'modules'),
                    patch.multiple(d.repos, BASE=self.root, KEY=self.root/'key.gpg'),
                    patch.multiple(b, CONFIG=self.root/'config',STORE=self.root/'backups')):
            ctx.start()
            self.addCleanup(ctx.stop)
        d.repos.KEY.write_bytes(b'key')
        b.CONFIG.mkdir()

    def test_inventory(self):
        with patch.object(d,'output',side_effect=['ayusos-branding','ext4']):
            self.assertEqual(d.missing(),list(d.BASE[1:]))

    def test_migration_btrfs(self):
        with patch.object(d,'output',return_value='btrfs'):
            self.assertIn('snapper',d.required())
            self.assertIn('btrfs-assistant',d.required())

    def test_damage(self):
        with patch.object(d,'output',side_effect=['ayusos-branding','ext4']), patch.object(
                d,'query',return_value=sp.CompletedProcess([],1,'','warning: ayusos-branding: /usr/bin/test (missing)\nwarning: injected: /path')):
            self.assertEqual(d.damaged(),['ayusos-branding'])

    def test_unsigned(self):
        with patch.object(d.repos,'conf',return_value=[str(self.root)]), patch.object(d,'output'), patch.object(
                d.repos,'validate'), patch.object(d.repos,'online',return_value='firma no verificada'), patch.object(d.sp,'call') as call:
            with self.assertRaisesRegex(ValueError,'firma no verificada'):
                d.action('sync')
            call.assert_not_called()

    def test_low_space(self):
        with patch.object(d.repos,'conf',return_value=[str(self.root)]), patch.object(d.shutil,'disk_usage') as disk:
            disk.return_value.free=0
            with self.assertRaisesRegex(ValueError,'Espacio'):
                d.preflight()

    def test_lock(self):
        (self.root/'db.lck').touch()
        with patch.object(d.repos,'conf',return_value=[str(self.root)]):
            with self.assertRaisesRegex(ValueError,'ocupado'):
                d.preflight()

    def test_kernel(self):
        for pkg in ['linux-cachyos','linux-cachyos-lts']:
            path=d.MODULES/pkg
            path.mkdir(parents=True)
            (path/'pkgbase').write_text(pkg)
            (path/'vmlinuz').touch()
            self.assertEqual(d.fallback(),['linux-cachyos-lts'] if pkg=='linux-cachyos' else [])

    def test_last_kernel(self):
        with patch.object(d,'kernels',return_value={'linux':'6.0','linux-lts':'5.0'}):
            self.assertEqual(d.protect(['linux']),0)
            with self.assertRaises(ValueError):
                d.protect(['linux','linux-lts'])

    def test_upgrade(self):
        with patch.object(d,'preflight'),patch.object(d,'missing',return_value=['ayusos-apps']),patch.object(d.sp,'call') as run:
            d.action('migrate')
            run.assert_called_once_with(['/usr/bin/sudo',d.PM,'-Syu','--needed','ayusos-apps'])

    def test_live(self):
        d.LIVE.mkdir()
        with self.assertRaises(ValueError):
            d.action('repair')

    def test_desktop(self):
        p=b.CONFIG/'kdeglobals'
        p.write_bytes(b'old')
        other=b.CONFIG/'secrets'
        other.write_bytes(b'not exported')
        key=b.save(b.capture())
        self.assertEqual(b.load(key),{'kdeglobals':b'old'})
        p.write_bytes(b'changed')
        before=b.restore(key)
        self.assertEqual(b.load(before),{'kdeglobals':b'changed'})
        self.assertEqual(p.read_bytes(),b'old')
        self.assertEqual((b.STORE/key).stat().st_mode & 0o777,0o600)
        self.assertEqual(other.read_bytes(),b'not exported')

    def test_bad_copy(self):
        key=b.save({'../bad':b'bad'})
        with self.assertRaises(ValueError):
            b.restore(key)
        (b.STORE/key).write_text('["x","{}"]')
        with self.assertRaises(ValueError):
            b.restore(key)

    def test_links(self):
        (b.CONFIG/'dolphinrc').symlink_to('/etc/hosts')
        with self.assertRaises(ValueError):
            b.capture()


if __name__=='__main__':
    unittest.main()
