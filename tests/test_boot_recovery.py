import importlib.util
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "ajustar_arranque", ROOT / "remaster/ajustar-arranque.py"
)
boot = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(boot)


class BootRecoveryTests(unittest.TestCase):
    def test_grub_clones_live_entry_once(self):
        original = (
            b'menuentry "AyusOS Linux (Live)" --hotkey=l {\n'
            b'\tlinux /live/vmlinuz boot=live components quiet splash\n'
            b'\tinitrd /live/initrd.img\n'
            b'}\n'
            b'menuentry "AyusOS Linux (Live, modo seguro)" {\n'
            b'\tlinux /live/vmlinuz boot=live components nomodeset\n'
            b'\tinitrd /live/initrd.img\n'
            b'}\n'
        )
        adjusted = boot.add_grub_recovery(original)
        self.assertEqual(adjusted.count(b'menuentry "AyusOS Recovery"'), 1)
        self.assertIn(b"ayusos-recovery", adjusted)
        self.assertIn(b'menuentry "AyusOS Linux (Live)" --hotkey=l', adjusted)
        self.assertEqual(boot.add_grub_recovery(adjusted), adjusted)

    def test_isolinux_recovery_is_not_default(self):
        original = (
            b"label live-amd64\n"
            b"\tmenu label ^AyusOS Linux (Live)\n"
            b"\tmenu default\n"
            b"\tlinux /live/vmlinuz\n"
            b"\tinitrd /live/initrd.img\n"
            b"\tappend boot=live components quiet splash\n\n"
            b"label live-amd64-failsafe\n"
            b"\tmenu label AyusOS Linux (Live, modo seguro)\n"
            b"\tappend boot=live components nomodeset\n"
        )
        adjusted = boot.add_isolinux_recovery(original)
        self.assertEqual(adjusted.count(b"label ayusos-recovery"), 1)
        self.assertIn(b"menu label AyusOS ^Recovery", adjusted)
        self.assertIn(b"ayusos-recovery", adjusted)
        recovery_block = adjusted.split(b"label ayusos-recovery", 1)[1].split(
            b"label live-amd64-failsafe", 1
        )[0]
        self.assertNotIn(b"menu default", recovery_block)
        self.assertNotIn(b"quiet", recovery_block)
        self.assertNotIn(b"splash", recovery_block)
        self.assertEqual(boot.add_isolinux_recovery(adjusted), adjusted)

    def test_full_adjust_is_idempotent(self):
        with tempfile.TemporaryDirectory() as tmp:
            grub = Path(tmp) / "grub.cfg"
            grub.write_bytes(
                b'menuentry "Live system (amd64)" {\n'
                b'\tlinux /live/vmlinuz boot=live components quiet\n'
                b'\tinitrd /live/initrd.img\n'
                b'}\n'
            )
            boot.adjust(str(grub))
            first = grub.read_bytes()
            boot.adjust(str(grub))
            self.assertEqual(grub.read_bytes(), first)
            self.assertIn(b'menuentry "AyusOS Recovery"', first)

    def test_bios_menu_keeps_live_and_drops_debian_installer(self):
        with tempfile.TemporaryDirectory() as tmp:
            menu = Path(tmp) / "menu.cfg"
            menu.write_bytes(b"include live.cfg\ninclude install.cfg\ninclude utilities.cfg\n")
            boot.adjust(str(menu))
            self.assertEqual(menu.read_bytes(), b"include live.cfg\ninclude utilities.cfg\n")

    def test_installed_grub_enables_splash_once_and_preserves_other_options(self):
        config = ROOT / "config/includes.chroot/etc/default/grub.d/ayusos.cfg"
        for initial, expected in (("quiet loglevel=3", "quiet loglevel=3 splash"),
                                  ("quiet splash", "quiet splash")):
            with self.subTest(initial=initial):
                result = subprocess.run(
                    ["sh", "-c", 'GRUB_CMDLINE_LINUX_DEFAULT=$1; . "$2"; '
                     '. "$2"; printf "%s" "$GRUB_CMDLINE_LINUX_DEFAULT"',
                     "test-grub", initial, str(config)],
                    check=True, capture_output=True, text=True,
                )
                self.assertEqual(result.stdout, expected)

    def test_installed_grub_uses_recovery_parameter(self):
        config = (ROOT / "config/includes.chroot/etc/default/grub.d/ayusos.cfg").read_text(
            encoding="utf-8"
        )
        self.assertIn('GRUB_RECOVERY_TITLE="AyusOS Recovery"', config)
        self.assertIn('GRUB_CMDLINE_LINUX_RECOVERY="ayusos-recovery"', config)


if __name__ == "__main__":
    unittest.main()
