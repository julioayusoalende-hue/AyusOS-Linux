"""Install the offline GRUB/KDE profile using only the ISO's signed package cache."""
from pathlib import Path
import shutil
import re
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


def deferred_packages(fs, firmware):
    """Match the exact pinned Next bootloader-post-setup package requests."""
    if fs not in ('ext4', 'btrfs') or firmware not in ('bios', 'efi'):
        raise ValueError('Perfil local de recuperación no válido.')
    names = ['cachyos-recovery' if firmware == 'efi' else 'cachyos-recovery-legacy']
    if fs == 'btrfs':
        names.append('cachyos-snapper-support')
    return names


def archive_plan(cmd, names):
    plan = sp.check_output(cmd + ['--noconfirm', '-Sp', '--print-format', '%f', *names],
                           text=True).splitlines()
    for archive in plan:
        if not re.fullmatch(r'[A-Za-z0-9._+:-]+\.pkg\.tar\.zst', archive):
            raise ValueError('Archivo de paquete no válido: ' + archive)
    return plan


def check(media):
    sp.run(['sha256sum', '--check', '--strict', '--quiet', 'SHA256SUMS'], cwd=media, check=True)
    with tempfile.TemporaryDirectory() as tmp:
        db = Path(tmp)
        (db/'local').mkdir()
        shutil.copytree(media/'db/sync', db/'sync')
        for fs in ('ext4', 'btrfs'):
            for firmware in ('bios', 'efi'):
                # Resolve every mutually exclusive firmware-specific closure
                # from the signed index before Calamares writes partitions.
                cmd = ['pacman', '--config', media/'local.conf', '--dbpath', db,
                       '--cachedir', media/'pkg']
                plan = archive_plan(cmd, packages(media, fs) + deferred_packages(fs, firmware))
                if not plan:
                    raise ValueError('El perfil local está vacío.')
                for archive in plan:
                    if not (media/'pkg'/archive).is_file():
                        raise ValueError('Paquete ausente en la ISO: ' + archive)
                print(f'OFFLINE_CLOSURE_PASS {fs}/{firmware} {len(plan)} archivos')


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
    # Next installs firmware recovery and (for Btrfs) snapper support AFTER
    # bootloader setup. Keep its tested order: stage only those signed
    # packages/dependencies in the target cache, not the entire ISO cache.
    firmware = 'efi' if Path('/sys/firmware/efi/efivars').is_dir() else 'bios'
    cmd = ['pacman', '--root', root, '--config', media/'local.conf',
           '--cachedir', media/'pkg', '--needed']
    for archive in archive_plan(cmd, deferred_packages(fs, firmware)):
        source = media/'pkg'/archive
        if not source.is_file():
            raise ValueError('Recuperación sin conexión incompleta: ' + archive)
        shutil.copy2(source, cache/archive)
        signature = media/'pkg'/(archive + '.sig')
        if signature.is_file():
            shutil.copy2(signature, cache/signature.name)
        print('OFFLINE_BOOT_RECOVERY_CACHED', firmware, archive)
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
    if len(sys.argv) == 5 and sys.argv[1] == '--selection':
        media = Path(sys.argv[2]).resolve()
        print('\n'.join(packages(media, sys.argv[3]) + deferred_packages(sys.argv[3], sys.argv[4])))
    else:
        check(Path(sys.argv[1]).resolve() if len(sys.argv)>1 else MEDIA)
