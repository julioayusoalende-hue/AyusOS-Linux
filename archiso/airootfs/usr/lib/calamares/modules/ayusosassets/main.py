"""Stage the installed boot resources before Calamares generates boot entries."""
from pathlib import Path
import shutil

import libcalamares


def run():
    target = libcalamares.globalstorage.value("rootMountPoint")
    if not target or Path(target).resolve() == Path("/"):
        return ("No se pudo preparar AyusOS", "Falta el montaje del sistema instalado.")
    root = Path(target)
    assets = root / "usr/share/ayusos"
    assets.mkdir(parents=True, exist_ok=True)
    shutil.copyfile("/usr/share/ayusos/arranque.png", assets / "arranque.png")

    if libcalamares.globalstorage.value("packagechooser_bootloader") == "grub":
        # Keep the theme accessible with a separate /boot or encrypted root.
        shutil.copytree("/usr/share/grub/themes/AyusOS", root / "boot/grub/themes/AyusOS",
                        dirs_exist_ok=True)

    themes = root / "usr/share/plymouth/themes"
    spinner = themes / "spinner"
    if (spinner / "spinner.plymouth").is_file():
        theme = themes / "ayusos"
        shutil.copytree(spinner, theme, dirs_exist_ok=True, ignore=shutil.ignore_patterns("spinner.plymouth"))
        overrides = {
            "Name": "AyusOS",
            "Description": "AyusOS Rolling Release, based on the Spinner theme by Jimmac",
            "ImageDir": "/usr/share/plymouth/themes/ayusos",
            "WatermarkHorizontalAlignment": ".5",
            "WatermarkVerticalAlignment": ".34",
            "HorizontalAlignment": ".5",
            "VerticalAlignment": ".70",
            "BackgroundStartColor": "0x0b2018",
            "BackgroundEndColor": "0x020705",
            "ProgressBarForegroundColor": "0x59e3aa",
        }
        config = []
        for line in (spinner / "spinner.plymouth").read_text().splitlines():
            if line.startswith(("Name[", "Description[")):
                continue
            key, separator, value = line.partition("=")
            config.append(key + separator + overrides.get(key, value))
        (theme / "ayusos.plymouth").write_text("\n".join(config) + "\n")
        shutil.copyfile("/usr/share/ayusos/plymouth-logo.png", theme / "watermark.png")
