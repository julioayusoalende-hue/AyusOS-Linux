"""Only fresh ISO skeleton and Calamares-created account; never existing homes."""
import os
from pathlib import Path
import re
import stat
import tempfile
import sys

WALLPAPER = "file:///usr/local/share/wallpapers/org.ayusos.wallpaper.quietud-de-jade"
OLD = "file:///usr/local/share/wallpapers/Next"
BLUETOOTH = "org.kde.plasma.bluetooth"
PLASMA = ".config/plasma-org.kde.plasma.desktop-appletsrc"

def stock(value):
    return value in (OLD, OLD + "/", "/usr/local/share/wallpapers/Next") or value.startswith((
        OLD + "/contents/", "file:///usr/share/wallpapers/cachyos-wallpapers/",
        "file:///usr/share/wallpapers/Next/", "/usr/share/wallpapers/cachyos-wallpapers/",
        "/usr/share/wallpapers/Next/", "file:///usr/share/ayusos/escritorio.jpg"))

def revised(text):
    lines = []
    section = ""
    for line in text.splitlines():
        if line.startswith("["):
            section = line
        key, sep, value = line.partition("=")
        if "[Wallpaper][org.kde.image][General]" in section and sep:
            if key in ("Image","PreviewImage") and stock(value):
                line = key + "=" + WALLPAPER
            elif key == "SlidePaths" and value == "/usr/share/wallpapers/":
                line = "SlidePaths=/usr/local/share/wallpapers/"
        if key in ("extraItems", "knownItems") and sep and "org.kde.plasma.networkmanagement" in value:
            items = value.split(",")
            if BLUETOOTH not in items:
                line = key + "=" + ",".join(items + [BLUETOOTH])
        lines.append(line)
    return "\n".join(lines) + "\n"

def configure_layout(path, root):
    if not path.is_file() or path.is_symlink() or any(
        p.is_symlink() for p in path.parents if p != root and root in p.parents
    ):
        return
    original = path.read_text()
    result = revised(original)
    if original == result:
        return
    st = path.stat()
    fd, name = tempfile.mkstemp(prefix=".ayusos-fresh-", dir=path.parent)
    try:
        with os.fdopen(fd, "w") as stream:
            os.fchmod(stream.fileno(), stat.S_IMODE(st.st_mode))
            os.fchown(stream.fileno(), st.st_uid, st.st_gid)
            stream.write(result)
        os.replace(name, path)
    finally:
        Path(name).unlink(missing_ok=True)

def configure_target(root, username):
    root = Path(root).resolve()
    if root == Path("/") or not root.is_mount():
        raise ValueError("Solo se ajusta un sistema nuevo montado por Calamares")
    if not isinstance(username, str) or re.fullmatch(r"[a-zA-Z0-9._-]{1,32}", username) is None or username in (".",".."):
        raise ValueError("Nombre de cuenta inesperado")
    configure_layout(root / "etc/skel" / PLASMA, root)
    configure_layout(root / "home" / username / PLASMA, root)

if __name__ == "__main__":
    if sys.argv[1:] != ["--live"] or Path("/etc/ayusos-iso-channel").read_text().strip() != "stable" or Path("/etc/hostname").read_text().strip() != "ayusos-live" or Path("/etc/ayusos-testing").exists():
        raise SystemExit("Solo para la compilación Live de AyusOS 2.5")
    configure_layout(Path("/etc/skel") / PLASMA, Path("/"))
    configure_layout(Path("/home/liveuser") / PLASMA, Path("/"))
