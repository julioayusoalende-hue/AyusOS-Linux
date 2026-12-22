"""Install the offline GRUB/KDE profile using only the ISO's signed package cache."""
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile

MEDIA = Path('/opt/ayusos-offline')


def packages(media, fs):
    if fs not in ('ext4', 'btrfs'):
        raise ValueError('La instalación local requiere una raíz ext4 o Btrfs.')
    names = (media/'packages').read_text().split()
    if fs == 'btrfs':
        names += (media/'btrfs').read_text().split()
    return names


def check(media):
    sp.run(['sha256sum', '--check', '--strict', '--quiet', 'SHA256SUMS'], cwd=media, check=True)
    with tempfile.TemporaryDirectory() as tmp:
        db = Path(tmp)
        (db/'local').mkdir()
        shutil.copytree(media/'db/sync', db/'sync')
        for fs in ('ext4', 'btrfs'):
            # Ask libalpm to resolve the actual transaction before writing partitions.
            cmd = ['pacman', '--config', media/'local.conf', '--dbpath', db,
                   '--cachedir', media/'pkg', '--noconfirm', '-Sp', '--print-format', '%f']
            plan = sp.check_output(cmd + packages(media, fs), text=True).splitlines()
            if not plan:
                raise ValueError('El perfil local está vacío.')
            for archive in plan:
                if not (media/'pkg'/archive).is_file():
                    raise ValueError('Paquete ausente en la ISO: ' + archive)


def install(root, media, loader):
    if loader != 'grub' or root.resolve() == Path('/') or not root.is_mount():
        raise ValueError('Comprueba el destino y el gestor GRUB.')
    fs = sp.check_output(['findmnt','-no','FSTYPE','--target',root], text=True).strip()
    selected = packages(media, fs)
    db = root/'var/lib/pacman'
    if (db/'local').exists() and any((db/'local').iterdir()):
        raise ValueError('El destino ya contiene una base de paquetes.')
    shutil.copytree(media/'db/sync', db/'sync', dirs_exist_ok=True)
    cache = root/'var/cache/pacman/pkg'
    cache.mkdir(parents=True, exist_ok=True)
    (root/'var/log').mkdir(exist_ok=True)
    # --root keeps ISO paths accessible to libalpm. No -y, no remote server.
    sp.run(['pacman', '--root',root, '--config',media/'local.conf',
            '--cachedir',cache, '--cachedir',media/'pkg', '--noconfirm', '-S',
            *selected], check=True)
    for name in ('etc/default/grub','etc/mkinitcpio.conf','etc/calamares/scripts/dmcheck',
                 'etc/calamares/scripts/bootloader-post-setup','etc/calamares/scripts/shell-setup'):
        (root/name).parent.mkdir(parents=True,exist_ok=True)
        if name in ("etc/default/grub", "etc/mkinitcpio.conf") and not (Path("/")/name).exists():
            continue
        shutil.copy2(Path('/')/name, root/name)
    sp.run(['systemctl','--root',root,'enable','firewalld.service'],check=True)


def run():
    import libcalamares
    store = libcalamares.globalstorage
    try:
        target = store.value('rootMountPoint')
        if not target:
            raise ValueError('Falta el destino de instalación.')
        install(Path(target), MEDIA, store.value('packagechooser_bootloader'))
        store.insert('online', False)
    except (OSError, ValueError, sp.CalledProcessError) as error:
        return ('No se pudo instalar AyusOS desde la ISO', str(error)[:450])


if __name__ == '__main__':
    check(Path(sys.argv[1]).resolve() if len(sys.argv)>1 else MEDIA)
