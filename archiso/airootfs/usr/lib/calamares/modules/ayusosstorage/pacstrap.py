"""Narrow compatibility overlay for the pinned Calamares Next 3.4.2-16."""
from pathlib import Path
import sys

PACSTRAP_OLD = '''    elif is_root_on_btrfs:
        libcalamares.utils.debug("Root on BTRFS")
        base_packages += ["snapper", "btrfs-assistant"]
'''
PACSTRAP_NEW = PACSTRAP_OLD + '''        # AyusOS: restore stable Calamares Btrfs bootloader integration.
        if bootloader == "limine":
            base_packages += ["limine-snapper-sync"]
        elif bootloader == "grub":
            base_packages += ["grub-btrfs-support"]
        elif bootloader == "refind":
            base_packages += ["refind-btrfs"]
'''
POST_OLD = '    limine-update || exit 1\n'
POST_NEW = '''    # AyusOS: restore stable Calamares Btrfs Limine snapshot boot support.
    if pacman -Qq limine-snapper-sync >/dev/null 2>&1; then
        test -f /usr/lib/initcpio/install/sd-btrfs-overlayfs || exit 1
        install -d /etc/mkinitcpio.conf.d || exit 1
        printf '%s\\n' 'HOOKS+=(sd-btrfs-overlayfs)' > /etc/mkinitcpio.conf.d/10-limine-snapper-sync.conf || exit 1
        systemctl enable limine-snapper-sync.service || exit 1
    fi

''' + POST_OLD

def patch(path, before, after):
    original = path.read_text()
    if original.count(after) == 1:
        return
    if original.count(before) != 1 or after in original:
        raise ValueError(f"Configuración de Calamares inesperada: {path.name}")
    path.write_text(original.replace(before, after, 1))

def configure(root):
    root = Path(root)
    patch(root/"usr/lib/calamares/modules/pacstrap/main.py", PACSTRAP_OLD, PACSTRAP_NEW)
    patch(root/"etc/calamares/scripts/bootloader-post-setup", POST_OLD, POST_NEW)

if __name__ == "__main__":
    configure(Path(sys.argv[1]) if len(sys.argv)>1 else Path("/"))
