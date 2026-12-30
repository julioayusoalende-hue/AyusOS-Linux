"""Preserve the tested Limine boot/ESP policy with the new upstream installer."""
from pathlib import Path
import sys
import yaml

LIMINE = {
    "name": "limine",
    "allowZfsEncryption": True,
    "defaultFileSystemType": "btrfs",
    "availableFileSystemTypes": ["btrfs", "xfs", "ext4", "f2fs", "zfs"],
    "efiSystemPartition": "/boot",
    "efiSystemPartitionSize": "4096M",
    "luksGeneration": "luks2",
    "initialSwapChoice": "none",
    "initialPartitioningChoice": "none",
}

def configure(directory, verify=False):
    path = directory / "partition.conf"
    cfg = yaml.safe_load(path.read_text())
    overrides = cfg["bootloaderOverrides"]
    if not isinstance(overrides, list):
        raise ValueError("Formato de bootloaderOverrides incompatible")
    grub = [o for o in overrides if o.get("name") == "grub"]
    if len(grub) != 1 or grub[0].get("efiSystemPartition") != "/boot/efi":
        raise ValueError("Configuración GRUB inesperada")
    limine = [o for o in overrides if o.get("name") == "limine"]
    if len(limine) > 1:
        raise ValueError("Configuración Limine duplicada")
    if limine:
        if limine[0] != LIMINE:
            raise ValueError("Configuración Limine diferente; revisar manualmente")
    elif verify:
        raise ValueError("Falta la política de Limine validada")
    else:
        overrides.append(dict(LIMINE))
        path.write_text(yaml.safe_dump(cfg, sort_keys=False, allow_unicode=True))

if __name__ == "__main__":
    configure(Path("/etc/calamares/modules"), verify="--verify" in sys.argv)
