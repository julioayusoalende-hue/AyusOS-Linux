"""Apply the Live branding to a successfully installed target."""
from pathlib import Path
import re
import shutil

import libcalamares

ASSETS = Path("/usr/share/ayusos")
OVERLAY = Path("/usr/local/share/ayusos-installed-overlay")
FILES = (
    "etc/pacman.d/hooks/95-ayusos-brand-launchers.hook",
    "etc/xdg/fastfetch/config.jsonc",
    "etc/xdg/fastfetch/ayusos.txt",
    "etc/xdg/dolphinrc",
    "etc/xdg/kservicemenurc",
    "etc/xdg/kwinrc",
    "etc/xdg/autostart/ayusos-trash-defaults.desktop",
    "usr/local/bin/ayusos-trash-defaults",
    "usr/local/bin/ayusos-brand-launchers",
    "usr/local/bin/ayusos-app",
    "usr/local/bin/ayusos-wallpaper",
    "etc/xdg/autostart/ayusos-wallpaper.desktop",
    "usr/local/bin/arch-update",
    "usr/local/lib/arch-update/arch-update-tray",
    "usr/share/icons/hicolor/256x256/apps/ayusos.png",
)

EXECUTABLES = {
    "usr/local/bin/ayusos-trash-defaults",
    "usr/local/bin/ayusos-brand-launchers",
    "usr/local/bin/ayusos-app",
    "usr/local/bin/ayusos-wallpaper",
    "usr/local/bin/arch-update",
    "usr/local/lib/arch-update/arch-update-tray",
}


def copy_file(source, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, destination)


def update_os_release(root):
    # /etc takes priority and leaves the distribution-owned /usr file intact.
    values = (root / "usr/lib/os-release").read_text()
    overrides = {
        "NAME": "AyusOS Linux",
        "PRETTY_NAME": "AyusOS Rolling Release",
        "ANSI_COLOR": "38;2;25;181;121",
        "LOGO": "ayusos",
        "HOME_URL": "https://github.com/julioayusoalende-hue/AyusOS-Linux",
        "DOCUMENTATION_URL": "https://github.com/julioayusoalende-hue/AyusOS-Linux",
        "SUPPORT_URL": "https://github.com/julioayusoalende-hue/AyusOS-Linux/discussions",
        "BUG_REPORT_URL": "https://github.com/julioayusoalende-hue/AyusOS-Linux/issues",
    }
    lines = [line for line in values.splitlines() if line.partition("=")[0] not in overrides]
    lines.extend(f'{name}="{value}"' for name, value in overrides.items())
    local_release = root / "etc/os-release"
    local_release.unlink(missing_ok=True)
    local_release.write_text("\n".join(lines) + "\n")

    lsb_release = root / "etc/lsb-release"
    if lsb_release.is_file():
        lines = lsb_release.read_text().splitlines()
        lines = [line for line in lines if not line.startswith("DISTRIB_DESCRIPTION=")]
        lines.append('DISTRIB_DESCRIPTION="AyusOS Rolling Release"')
        lsb_release.write_text("\n".join(lines) + "\n")


def update_limine(root, esp_mount):
    boot = root / esp_mount.lstrip("/")
    config = boot / "limine.conf"
    if not config.is_file():
        return
    original = config.read_text()
    machine_id = (root / "etc/machine-id").read_text().strip()
    if not machine_id or f"comment: machine-id={machine_id}" not in original.splitlines():
        return

    theme = (ASSETS / "limine-branding.conf").read_text()
    keys = {line.partition(":")[0] for line in theme.splitlines()}
    keys.update(("interface_branding_colour", "term_background", "term_background_bright"))
    header, separator, entries = original.partition("\n/")
    header_lines = [line for line in header.splitlines() if line.partition(":")[0] not in keys]
    entries = re.sub(r"^\+CachyOS(?=\r?\n|$)", "+AyusOS Rolling", entries, count=1)
    copy_file(ASSETS / "arranque.png", boot / "ayusos-arranque.png")
    staged = config.with_name("limine.conf.ayusos-new")
    staged.write_text("\n".join(header_lines).rstrip() + "\n" + theme.rstrip() + "\n" + separator + entries)
    staged.replace(config)


def run():
    storage = libcalamares.globalstorage
    root_mount = storage.value("rootMountPoint")
    if not root_mount or Path(root_mount).resolve() == Path("/"):
        return ("No se pudo aplicar la identidad de AyusOS", "Falta el montaje del sistema instalado.")
    root = Path(root_mount)
    for relative in FILES:
        destination = root / relative
        copy_file(OVERLAY / relative, destination)
        if relative in EXECUTABLES:
            destination.chmod(0o755)
    for icons in ("usr/local/share/icons/hicolor/scalable/apps", "usr/local/share/icons/AyusOS"):
        shutil.copytree(OVERLAY / icons, root / icons, dirs_exist_ok=True)
    wallpapers = Path("usr/local/share/wallpapers")
    for package in (Path("/") / wallpapers).glob("org.ayusos.wallpaper.*"):
        shutil.copytree(package, root / wallpapers / package.name, dirs_exist_ok=True)
    pacman_conf = root / "etc/pacman.conf"
    wallpaper_exclusions = "NoExtract = usr/share/wallpapers/cachyos-wallpapers/* usr/share/wallpapers/Next/*"
    if pacman_conf.is_file():
        configuration = pacman_conf.read_text()
        if "usr/share/wallpapers/cachyos-wallpapers/*" not in configuration:
            configuration = configuration.replace("[options]\n", f"[options]\n{wallpaper_exclusions}\n", 1)
            pacman_conf.write_text(configuration)
    for name in ("cachyos-wallpapers", "Next"):
        installed_collection = root / "usr/share/wallpapers" / name
        if installed_collection.is_dir() and not installed_collection.is_symlink():
            shutil.rmtree(installed_collection)
    default_wallpaper = Path("usr/share/wallpapers/Next")
    shutil.copytree(Path("/") / default_wallpaper, root / default_wallpaper)
    if (root / "usr/bin/kwriteconfig6").is_file():
        defaults = (
            ("General", "AccentColor", "25,181,121"),
            ("General", "TerminalApplication", "ghostty"),
            ("General", "TerminalService", "com.mitchellh.ghostty.desktop"),
            ("Icons", "Theme", "AyusOS"),
            ("KDE", "SingleClick", "true"),
            ("KDE", "ShowDeleteCommand", "true"),
        )
        for group, key, value in defaults:
            libcalamares.utils.check_target_env_call(
                ["kwriteconfig6", "--file", "/etc/xdg/kdeglobals", "--group", group,
                 "--key", key, value]
            )
    copy_file(ASSETS / "arranque.png", root / "usr/share/ayusos/arranque.png")
    if (ASSETS / "apps").is_dir():
        payload = root / "usr/share/ayusos/apps"
        shutil.copytree(ASSETS / "apps", payload, dirs_exist_ok=True)
        for binary in ("cachyos-hello", "cachyos-pi", "arch-update-tray", "cachyos-kernel-manager", "scx-manager"):
            (payload / binary).chmod(0o755)
    update_os_release(root)
    libcalamares.utils.check_target_env_call(["/usr/local/bin/ayusos-brand-launchers", "/", "--installed"])
    esp = storage.value("efiSystemPartition")
    if storage.value("packagechooser_bootloader") == "limine" and esp:
        update_limine(root, esp)
