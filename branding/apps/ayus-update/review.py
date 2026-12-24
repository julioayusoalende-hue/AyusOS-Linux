#!/usr/bin/python3 -I
"""Archive reviewed templates privately. Never write to /etc."""
import hashlib
import json
import os
from pathlib import Path
import stat
import fcntl
import subprocess
import sys
import tempfile
from datetime import datetime

MIRRORS = {'/etc/pacman.d/'+n+'mirrorlist' for n in ('','cachyos-','cachyos-v3-','cachyos-v4-')}


def read_regular(path):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, 'rb') as f:
        meta = os.fstat(fd)
        if not stat.S_ISREG(meta.st_mode) or meta.st_nlink != 1 or meta.st_size > 1048576:
            raise ValueError('Archivo no admitido')
        data = f.read(1048577)
        if len(data) > 1048576 or os.fstat(fd).st_ctime_ns != meta.st_ctime_ns:
            raise ValueError('Archivo modificado')
        return data


def write(path, data):
    f = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
    try:
        with f:
            f.write(data)
        os.replace(f.name, path)
    finally:
        Path(f.name).unlink(missing_ok=True)


def scan(state, files, root=Path('/'), show=False):
    archive = state/'archivo'
    archive.mkdir(mode=0o700,parents=True,exist_ok=True)
    if archive.is_symlink() or archive.stat().st_uid != os.getuid():
        raise ValueError('Archivo privado no disponible')
    archive.chmod(0o700)
    slots = 128 - sum(1 for _ in archive.iterdir())
    pending = {}
    count = 0
    for name in sorted(set(files)):
        path = name.removesuffix('.pacnew').removesuffix('.pacsave')
        pending[name] = None
        if name not in (path+'.pacnew', path+'.pacsave') or path not in MIRRORS | {'/etc/resolv.conf','/etc/pacman.conf'}:
            continue
        a, b = [root/n[1:] for n in (path,name)]
        try:
            if b.parent.resolve(strict=True) != b.parent.absolute():
                continue
            new = read_regular(b)
            dest = archive/(b.name+'-'+hashlib.sha256(new).hexdigest())
            if os.path.lexists(dest):
                if read_regular(dest) != new:
                    continue
            elif slots > 0:
                write(dest,new)
                slots -= 1
                count += 1
            else:
                continue  # Never evict a potentially pending copy.
            if (name.endswith('.pacnew') and new == read_regular(a)
                    and any(line.strip() and not line.lstrip().startswith(b'#') for line in new.splitlines())):
                del pending[name]
        except (OSError, ValueError):
            continue
    report = state/'pendientes.json'
    data = json.dumps(list(pending),ensure_ascii=True).encode()
    changed = not report.exists() or report.read_bytes()!=data
    write(report,data)  # mtime records the last completed scan
    if count:
        print(f'Configuración conservada · Propuestas archivadas · {count}.')
    if show or changed:
        if pending:
            print('Cambios pendientes de revisión. Se conserva la configuración actual.')
            for name in pending:
                print('  '+ascii(name))
        elif show:
            print('No hay cambios pendientes de revisión.')
    if show:
        print('Copias archivadas en',archive)
        print('Las revisiones automáticas de mirrors, si existen, se conservan en /var/lib/ayusos/mirror-revisions (administrador).')
        print('Para resolver pacman.conf y resolv.conf con seguridad, ejecuta arch-update --resolver.')
        print('Para otros conflictos pendientes, puedes utilizar sudo pacdiff con revisión manual.')
    if count or changed:
        history = state/'historial'
        if history.exists() and history.stat().st_size >= 262144:
            history.replace(state/'historial.1')
        with (state/'historial').open('a') as log:
            print(datetime.now().isoformat(), 'archivados',count,'pendientes',len(pending),file=log)


if __name__ == '__main__':
    os.umask(0o077)
    try:
        state = Path(sys.argv[1])
        state.mkdir(mode=0o700,parents=True,exist_ok=True)
        with (state/'revision.lock').open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            marker = state/'revision.incompleta'
            marker.touch()
            result = subprocess.run(['/usr/bin/pacdiff','-o'],capture_output=True,check=True,timeout=60)
            if result.stderr:
                raise ValueError('Consulta incompleta')
            scan(state,os.fsdecode(result.stdout).splitlines(),show='--show' in sys.argv)
            marker.unlink()
    except (OSError,ValueError,subprocess.SubprocessError):
        sys.exit('No se pudo completar la revisión. Se conserva el último informe.')
