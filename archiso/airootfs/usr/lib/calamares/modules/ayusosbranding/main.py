"""Apply the Live branding to a successfully installed target."""
from pathlib import Path
import shutil
import subprocess
import runpy

import libcalamares

ASSETS = Path("/usr/share/ayusos")
OVERLAY = Path("/usr/local/share/ayusos-installed-overlay")
FILES = (
    "etc/pacman.d/hooks/95-ayusos-brand-launchers.hook",
    "etc/pacman.d/hooks/zz-ayusos-release.hook",
    "etc/xdg/fastfetch/config.jsonc",
    "etc/xdg/fastfetch/ayusos.txt",
    "etc/xdg/fastfetch/ayusos-small.txt",
    "etc/xdg/kdeglobals",
    "etc/xdg/mimeapps.list",
    "etc/skel/.config/ghostty/config.ghostty",
    "usr/share/ghostty/themes/AyusOS",
    "usr/share/ayusos/aurora.png",
    "usr/lib/plasmalogin/plasmalogin.conf.d/90-ayusos.conf",
    "usr/share/ayusos/plasma-panel.ini",
    "usr/share/color-schemes/AyusOSRolling.colors",
    "usr/share/licenses/ayusos-branding/firefox-green.txt",
    "usr/lib/firefox/defaults/pref/ayusos-theme.js",
    "usr/lib/libreoffice/share/registry/ayusos-locale.xcd",
    "etc/xdg/menus/applications-merged/ayusos-tools.menu",
    "usr/share/desktop-directories/ayusos-tools.directory",
    "etc/xdg/dolphinrc",
    "etc/xdg/kservicemenurc",
    "etc/xdg/kwinrc",
    "etc/xdg/breezerc",
    "etc/xdg/autostart/ayusos-trash-defaults.desktop",
    "usr/local/bin/ayusos-trash-defaults",
    "usr/local/bin/ayusos-brand-launchers",
    "usr/local/bin/ayusos-release",
    "usr/local/bin/ayusos-verify-desktop",
    "usr/local/bin/ayusos-ghostty-default",
    "usr/local/share/ayusos/os-release",
    "usr/local/bin/ayusos-app",
    "usr/local/bin/ayusos-wallpaper",
    "etc/xdg/autostart/ayusos-wallpaper.desktop",
    "usr/share/icons/hicolor/256x256/apps/ayusos.png",
)

EXECUTABLES = {
    "usr/local/bin/ayusos-trash-defaults",
    "usr/local/bin/ayusos-brand-launchers",
    "usr/local/bin/ayusos-release",
    "usr/local/bin/ayusos-verify-desktop",
    "usr/local/bin/ayusos-ghostty-default",
    "usr/local/bin/ayusos-app",
    "usr/local/bin/ayusos-wallpaper",
}


def copy_file(source, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, destination)


def update_limine(root, esp_mount):
    boot = root / esp_mount.lstrip("/")
    config = boot / "limine.conf"
    if not config.is_file():
        return
    original = config.read_text()
    header, separator, entries = original.partition("\n/")
    title, _, children = entries.partition("\n")
    # Keep generator comments and machine IDs intact, even on first boot.
    if title.strip().lstrip("+") not in ("CachyOS", "AyusOS", "AyusOS Rolling", "AyusOS Rolling Release"):
        raise RuntimeError("Unexpected Limine root entry: " + title)
    # A pre-seeded folder can precede the one populated by limine-update.
    # Remove only empty AyusOS folders, never a kernel or another OS.
    import re
    sections = re.split(r"(?m)(?=^/[^/])", "/" + entries)
    kept = []
    for section in sections:
        if not section.strip():
            continue
        name, _, body = section.partition("\n")
        if name.strip().lstrip("/+") in ("CachyOS", "AyusOS", "AyusOS Rolling", "AyusOS Rolling Release"):
            if not any(line.strip() and not line.strip().lower().startswith(("#", "comment:")) for line in body.splitlines()):
                continue
            name = "/+AyusOS Rolling Release"
        kept.append(name + "\n" + body)
    entries = "".join(kept).lstrip("/")
    menu = [line.strip() for line in ("/" + entries).splitlines() if line.strip().startswith("/")]
    index = next((i for i, line in enumerate(menu, 1) if line.startswith("//linux-")), None)
    if not index:
        raise RuntimeError("Unexpected boot menu " + repr(menu[:5]))
    theme = (ASSETS / "limine-branding.conf").read_text().replace("default_entry: 2", "default_entry: " + str(index))
    keys = {line.partition(":")[0] for line in theme.splitlines()}
    keys.update(("interface_branding_colour", "term_background", "term_background_bright"))
    header_lines = [line for line in header.splitlines()
                    if line.partition(":")[0].strip().lower() not in keys]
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
    libcalamares.utils.check_target_env_call(["pacman", "-Q", "limine-editor"])
    for relative in FILES:
        destination = root / relative
        copy_file(OVERLAY / relative, destination)
        if relative in EXECUTABLES:
            destination.chmod(0o755)
    for directory in (
        "usr/local/share/icons/hicolor/scalable/apps",
        "usr/local/share/icons/AyusOS",
        "usr/share/plasma/look-and-feel/org.ayusos.rolling.desktop",
        "usr/share/ayusos/plasma-profile",
        "usr/lib/firefox/distribution/extensions",
    ):
        shutil.copytree(OVERLAY / directory, root / directory, dirs_exist_ok=True)
    wallpapers = Path("usr/local/share/wallpapers")
    for package in (Path("/") / wallpapers).iterdir():
        if package.name != "Next" and not package.name.startswith("org.ayusos.wallpaper."):
            continue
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
    copy_file(ASSETS / "arranque.png", root / "usr/share/ayusos/arranque.png")
    if (ASSETS / "apps").is_dir():
        payload = root / "usr/share/ayusos/apps"
        shutil.copytree(ASSETS / "apps", payload, dirs_exist_ok=True)
        for binary in ("cachyos-hello", "cachyos-pi", "arch-update-tray", "cachyos-kernel-manager", "scx-manager"):
            (payload / binary).chmod(0o755)
    repository = ASSETS / "repository"
    if (repository / "enable-repository.sh").is_file():
        subprocess.run(
            ["bash", str(repository / "enable-repository.sh"),
             str(repository / "ayusos.asc"), str(repository / "ayusos.conf"), str(root)],
            check=True,
        )
        libcalamares.utils.check_target_env_call(["pacman-key", "--init"])
        libcalamares.utils.check_target_env_call(["pacman-key", "--populate", "ayusos"])
        libcalamares.utils.check_target_env_call(["pacman-conf", "--repo", "ayusos", "Server"])
    libcalamares.utils.check_target_env_call(["/usr/local/bin/ayusos-release"])
    libcalamares.utils.check_target_env_call(["/usr/local/bin/ayusos-brand-launchers", "/", "--installed"])
    # Only the account created by this installation and the new skeleton.
    fresh = runpy.run_path("/usr/local/lib/ayusos/fresh-desktop.py")
    fresh["configure_target"](root, storage.value("username"))
    installed = subprocess.check_output(["pacman", "--root", str(root), "-Qq"], text=True).splitlines()
    fs = subprocess.check_output(["findmnt", "-no", "FSTYPE", "--target", str(root)], text=True).strip()
    loader = storage.value("packagechooser_bootloader")
    if fs == "btrfs":
        expected = ["snapper", "btrfs-assistant"]
        specific = {"limine": "limine-snapper-sync", "grub": "grub-btrfs-support",
                    "refind": "refind-btrfs", "systemd-boot": None}
        if loader not in specific:
            raise RuntimeError("Unknown Btrfs bootloader: " + str(loader))
        if specific[loader]:
            expected.append(specific[loader])
        if any(name not in installed for name in expected):
            raise RuntimeError("Missing Btrfs recovery packages: " + str(set(expected)-set(installed)))
        if loader == "limine":
            libcalamares.utils.check_target_env_call(["systemctl", "is-enabled", "limine-snapper-sync.service"])
            expected_hook = root / "etc/mkinitcpio.conf.d/10-limine-snapper-sync.conf"
            if expected_hook.read_text().strip() != "HOOKS+=(sd-btrfs-overlayfs)":
                raise RuntimeError("Missing Limine snapshot boot hook")
    elif "limine-snapper-sync" in installed:
        raise RuntimeError("Limine Btrfs-only package leaked into non-Btrfs installation")
    for package in ("cachyos-calamares-next", "cachyos-installer-libs-next"):
        if package in installed:
            raise RuntimeError("Installer-only package leaked into installed system: " + package)
    if (ASSETS / "repository" / "enable-repository.sh").is_file():
        libcalamares.utils.check_target_env_call(["pacman", "-Q", "ayusos-apps", "ayusos-branding", "ayusos-control-center"])
        libcalamares.utils.check_target_env_call(
            ["pacman", "-Qo", "/usr/bin/cachyos-hello", "/usr/share/applications/cachyos-hello.desktop"]
        )
    libcalamares.utils.check_target_env_call(
        ["runuser", "-u", storage.value("username"), "--", "/usr/local/bin/ayusos-ghostty-default"]
    )
    esp = storage.value("efiSystemPartition")
    if storage.value("packagechooser_bootloader") == "limine" or esp:
        for mount in dict.fromkeys(filter(None, (esp, "/boot", "/efi", "/boot/efi"))):
            if (root / mount.lstrip("/") / "limine.conf").is_file():
                update_limine(root, mount)
                break
