#!/usr/bin/python3 -I
"""Read-only inventory and interactive, full-system Pacman transactions."""
import os
from pathlib import Path
import re
import shutil
import subprocess as sp
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import repos

LIVE = Path('/run/archiso/bootmnt')
MODULES = Path('/usr/lib/modules')
BASE = ('ayusos-branding', 'ayusos-control-center', 'ayusos-apps', 'limine-editor')
PM = '/usr/bin/pacman'
GIB = 1024 ** 3


def query(*args):
    return sp.run(args, text=True, capture_output=True, timeout=90,
                  errors='replace', env={**os.environ, 'LC_ALL':'C'})


def output(*args):
    result = query(*args)
    if result.returncode:
        raise ValueError(result.stderr[:450] or 'Falló la consulta de ' + args[0])
    return result.stdout.strip()


def required():
    packages = list(BASE)
    if not LIVE.exists() and output('/usr/bin/findmnt','-no','FSTYPE','--target','/') == 'btrfs':
        packages.extend(['snapper', 'btrfs-assistant'])
        if Path('/usr/bin/limine-update').exists():
            packages.append('limine-snapper-sync')
    return packages


def missing():
    installed = set(output(PM, '-Qq').splitlines())
    return [p for p in required() if p not in installed]


def damaged():
    # Ignore locally modified backup files. Pacman reports missing files and
    # failed mtree checks on stderr, including filenames containing spaces.
    installed = set(output(PM, '-Qq').splitlines())
    targets = [p for p in required() if p in installed]
    if not targets:
        return []
    check = query(PM, '-Qkk', *targets)
    problems = sorted({m[1] for m in re.finditer(r'^warning: ([^: ]+): /', check.stderr, re.M)
                       if m[1] in targets})
    if check.returncode and not problems:
        raise ValueError('No se pudo completar la comprobación de archivos.')
    return problems


def kernels():
    result = {}
    for entry in sorted(MODULES.glob('*/pkgbase')):
        if (entry.parent/'vmlinuz').is_file():
            result[entry.read_text().strip()] = entry.parent.name
    return result


def protect(removing):
    installed = set(kernels())
    if installed and installed <= set(removing):
        raise ValueError('Instala y prueba otro núcleo antes de retirar el último disponible.')
    return 0


def fallback():
    found = kernels()
    if not found:
        raise ValueError('No se ha identificado el núcleo instalado. Revisa /usr/lib/modules.')
    if len(found) >= 2:
        return []
    return ['linux-cachyos' if next(iter(found)).endswith('-lts') else 'linux-cachyos-lts']


def preflight(repair=False):
    if LIVE.exists():
        raise ValueError('Arranca desde el disco instalado para actualizar.')
    db = Path(repos.conf('DBPath')[0])
    if os.path.lexists(db/'db.lck'):
        raise ValueError('Pacman está ocupado. Espera sin borrar el bloqueo.')
    for folder, minimum in [('/', 2*GIB), ('/boot', 256*1024**2)]:
        if shutil.disk_usage(folder).free < minimum:
            raise ValueError(f'Espacio insuficiente en {folder}. Se requieren {minimum//1024**2} MiB libres.')
    if not repair:
        output(PM, '-Dk')
    repos.validate(repos.MAIN)
    key = repos.BASE/'key.gpg'
    if repos.KEY.read_bytes() != key.read_bytes():
        raise ValueError('El llavero instalado de AyusOS no coincide con el oficial.')
    result = repos.online('ayusos', repos.SERVER, key)
    if result != 'firma válida':
        raise ValueError('AyusOS · '+result+'. Revisa la conexión, la hora y las firmas.')
    # Pacman handles mirror fallback, package signatures and actual transaction space.


def action(mode):
    if mode == 'protect':
        return protect(sys.stdin.read().splitlines())
    if mode not in ('check','repair','migrate','kernel','sync'):
        raise ValueError('Operación desconocida.')
    preflight(mode in ('repair','migrate'))
    if mode == 'check':
        print('AyusOS Doctor · Comprobaciones previas superadas.')
        return 0
    targets = []
    if mode == 'repair':
        targets = missing() + damaged()
    if mode == 'migrate':
        targets = missing()
    if mode == 'kernel':
        targets = fallback()
    if mode not in ('repair','sync') and not targets:
        print('No hay componentes pendientes.')
        return 0
    if mode == 'repair' and not targets:
        # A broken dependency may need re-resolution even when files are intact.
        if query(PM,'-Dk').returncode:
            targets = required()
        else:
            print('No se detectaron paquetes de AyusOS que reparar.')
            return 0
    cmd = ['/usr/bin/sudo', PM, '-Syyu' if mode=='sync' else '-Syu']
    if mode in ('kernel','migrate'):
        cmd.append('--needed')
    print('Revisa la propuesta de Pacman antes de confirmar.', flush=True)
    return sp.call(cmd + targets)


if __name__ == '__main__':
    try:
        sys.exit(action(sys.argv[1] if len(sys.argv)==2 else ''))
    except (OSError, ValueError, IndexError, sp.TimeoutExpired) as exc:
        sys.exit('AyusOS Doctor · '+str(exc))
