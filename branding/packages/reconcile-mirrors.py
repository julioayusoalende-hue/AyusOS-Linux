#!/usr/bin/python3 -I
"""Reconcile only package-owned mirrorlist.pacnew files after Pacman transactions."""
import hashlib
import os
import re
import secrets
import stat
import subprocess
from pathlib import Path
from urllib.parse import urlsplit

OWNERS = {
    'mirrorlist': 'pacman-mirrorlist',
    'cachyos-mirrorlist': 'cachyos-mirrorlist',
    'cachyos-v3-mirrorlist': 'cachyos-v3-mirrorlist',
    'cachyos-v4-mirrorlist': 'cachyos-v4-mirrorlist',
}
LIMIT = 1024 * 1024
ARCHIVE_LIMIT = 128
DIRECTIVE = re.compile(r'^\s*(?P<comment>#+\s*)?Server\s*=\s*(?P<url>\S+)\s*$')
ENV = {'PATH': '/usr/bin', 'LC_ALL': 'C'}


def valid_url(url):
    """Only normal HTTP(S) mirror templates, no credentials or other variables."""
    try:
        parsed = urlsplit(url)
        if (parsed.scheme not in ('http', 'https') or not parsed.hostname
                or parsed.username or parsed.password or parsed.query or parsed.fragment):
            return False
        _ = parsed.port
        if not re.fullmatch(r'[A-Za-z0-9._-]+|[0-9a-fA-F:]+', parsed.hostname):
            return False
        rest = re.sub(r'\$(?:arch_v[34]|arch|repo)\b', 'X', parsed.path)
        return ('$repo' in parsed.path and re.search(r'\$arch(?:_v[34])?\b', parsed.path)
                and bool(re.fullmatch(r'/[A-Za-z0-9._~/%:+-]*', rest)))
    except (ValueError, UnicodeError):
        return False


def parse(data):
    active, disabled = [], set()
    text = data.decode('utf-8', 'strict')
    if '\x00' in text or '\r' in text:
        raise ValueError('Codificación de lista no admitida')
    for line in text.splitlines():
        stripped = line.strip()
        m = DIRECTIVE.fullmatch(line)
        if m:
            url = m['url']
            if not valid_url(url):
                if m['comment']:
                    continue  # historical examples in prose cannot become active
                raise ValueError('Servidor no reconocido')
            if m['comment']:
                disabled.add(url)
            elif url not in active:
                active.append(url)
        elif stripped and not stripped.startswith('#'):
            raise ValueError('La lista contiene directivas personalizadas')
    return active, disabled


def merge(current, vendor):
    """Preserve the ranked/edited list; append only new official HTTPS fallbacks."""
    active, disabled = parse(current)
    provided, vendor_disabled = parse(vendor)
    if not active or not (provided or vendor_disabled):
        raise ValueError('No hay una lista de servidores válida')
    if current == vendor:
        return current
    # Arch publishes a commented template rather than a preselected list.
    # Never activate the whole template or reorder a ranked list.
    if not provided:
        if not set(active).intersection(vendor_disabled):
            raise ValueError('La lista local no comparte servidores con la propuesta')
        return current
    # CachyOS sometimes explicitly disables a currently selected mirror.
    # A local preference cannot be reconciled with that change automatically.
    if set(active).intersection(vendor_disabled - set(provided)):
        raise ValueError('Un servidor activo ha sido deshabilitado por el proveedor')
    additions = [u for u in provided if u not in set(active) | disabled]
    if any(not u.startswith('https://') for u in additions):
        raise ValueError('La propuesta añade servidores sin HTTPS')
    if not additions:
        return current
    prefix = current if current.endswith(b'\n') else current + b'\n'
    trailer = '\n# Servidores HTTPS adicionales del paquete oficial (AyusOS)\n'
    trailer += ''.join('Server = '+u+'\n' for u in additions)
    return prefix + trailer.encode()


def secure_dir(path, uid=0):
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        st = os.fstat(fd)
        if st.st_uid != uid or st.st_mode & 0o022:
            raise ValueError('Directorio con propietario o permisos inesperados')
        return fd
    except BaseException:
        os.close(fd)
        raise


def identity(st):
    return st.st_dev, st.st_ino, st.st_ctime_ns, st.st_size, st.st_mode, st.st_uid, st.st_gid, st.st_nlink


def read_file(fd, name, uid=0):
    flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
    with os.fdopen(os.open(name, flags, dir_fd=fd), 'rb') as f:
        st = os.fstat(f.fileno())
        if (not stat.S_ISREG(st.st_mode) or st.st_uid != uid or st.st_nlink != 1
                or st.st_mode & 0o022 or not 0 < st.st_size <= LIMIT):
            raise ValueError('Archivo no regular, vacío o con permisos inseguros')
        if os.listxattr(f.fileno()):
            raise ValueError('Archivo con atributos especiales; requiere revisión')
        data = f.read(LIMIT+1)
        if len(data) != st.st_size or identity(os.fstat(f.fileno())) != identity(st):
            raise ValueError('El archivo cambió mientras se leía')
        return data, st


def unchanged(fd, name, st):
    return identity(os.stat(name, dir_fd=fd, follow_symlinks=False)) == identity(st)


def write_atomic(fd, name, data, mode, uid, gid, *, replace=False, guard=None):
    temp = '.ayus-mirror-'+secrets.token_hex(16)
    try:
        with os.fdopen(os.open(temp, os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW, 0o600, dir_fd=fd),'wb') as f:
            f.write(data); f.flush()
            os.fchown(f.fileno(), uid, gid)
            os.fchmod(f.fileno(), mode)
            os.fsync(f.fileno())
        if replace:
            if guard is not None and not guard():
                raise ValueError('La lista cambió antes de escribir')
            os.replace(temp, name, src_dir_fd=fd, dst_dir_fd=fd)
        else:
            os.link(temp, name, src_dir_fd=fd, dst_dir_fd=fd, follow_symlinks=False)
        os.fsync(fd)
    finally:
        try: os.unlink(temp, dir_fd=fd)
        except FileNotFoundError: pass


def save_copy(archive_fd, filename, data, uid=0):
    name = filename+'-'+hashlib.sha256(data).hexdigest()
    try:
        saved, _ = read_file(archive_fd, name, uid)
        if saved != data:
            raise ValueError('Copia de respaldo existente no coincide')
    except FileNotFoundError:
        if len(os.listdir(archive_fd)) >= ARCHIVE_LIMIT:
            raise ValueError('Archivo histórico lleno; no se elimina ninguna copia')
        write_atomic(archive_fd, name, data, 0o600, uid, os.fstat(archive_fd).st_gid)
    return name


def reconcile(fd, archive_fd, name, expected_md5, uid=0):
    """No writes unless incoming content matches the Pacman backup record."""
    if name not in OWNERS:
        raise ValueError('Lista fuera del alcance')
    current, a = read_file(fd, name, uid)
    incoming, b = read_file(fd, name+'.pacnew', uid)
    if (not re.fullmatch('[0-9a-f]{32}', expected_md5)
            or hashlib.md5(incoming, usedforsecurity=False).hexdigest() != expected_md5):
        raise ValueError('La propuesta no coincide con la versión instalada del paquete')
    merged = merge(current, incoming)
    if len(merged)>LIMIT:
        raise ValueError('Lista resultante demasiado grande')
    save_copy(archive_fd, name+'.anterior', current, uid)
    save_copy(archive_fd, name+'.pacnew', incoming, uid)
    if not (unchanged(fd,name,a) and unchanged(fd,name+'.pacnew',b)):
        raise ValueError('La lista cambió durante el respaldo')
    if merged != current:
        write_atomic(fd,name,merged,stat.S_IMODE(a.st_mode),a.st_uid,a.st_gid,replace=True,
                     guard=lambda: unchanged(fd,name,a) and unchanged(fd,name+'.pacnew',b))
    if read_file(fd,name,uid)[0] != merged:
        raise ValueError('La lista activa cambió; se conserva pendiente')
    if not unchanged(fd,name+'.pacnew',b):
        raise ValueError('La propuesta cambió; se conserva pendiente')
    os.unlink(name+'.pacnew', dir_fd=fd)
    os.fsync(fd)
    return 'alternativas HTTPS añadidas' if merged != current else 'preferencias locales conservadas'


def query(*args):
    p = subprocess.run(args, text=True, capture_output=True, env=ENV, timeout=20)
    if p.returncode:
        raise ValueError('No se pudo consultar la base local de Pacman')
    return p.stdout.strip()


def backup_md5(dbpath, name):
    owner = OWNERS[name]
    path = '/etc/pacman.d/'+name
    if query('/usr/bin/pacman','-Qoq','--',path) != owner:
        raise ValueError('Propietario no previsto')
    pkg, version = query('/usr/bin/pacman','-Q','--',owner).split()
    if pkg != owner or not re.fullmatch(r'[A-Za-z0-9._:+~-]+',version):
        raise ValueError('Versión no reconocida')
    directory = Path(dbpath)/'local'/(owner+'-'+version)
    dfd = secure_dir(directory)
    try:
        data,_ = read_file(dfd,'files')
    finally:
        os.close(dfd)
    section = False
    matches=[]
    for line in data.decode('utf-8').splitlines():
        if line.startswith('%'):
            section = line == '%BACKUP%'
            continue
        if section and line.startswith(path[1:]+'\t'):
            matches.append(line.split('\t',1)[1])
    if len(matches) != 1:
        raise ValueError('Pacman no registra una suma de respaldo para la lista')
    return matches[0]


def main():
    if os.geteuid() != 0:
        raise SystemExit('Se requiere administrador')
    # Skip Live ISO and chroots. Never change host files during image construction.
    if Path('/run/archiso/bootmnt').exists() or not os.path.samestat(os.stat('/'),os.stat('/proc/1/root')):
        return 0
    dbpath=query('/usr/bin/pacman-conf','DBPath')
    if Path(dbpath).resolve()!=Path('/var/lib/pacman'):
        return 0
    if not Path('/var/lib/pacman/db.lck').is_file():
        raise SystemExit('Se ejecuta únicamente durante una transacción de Pacman')
    # Root-owned paths, no user-configurable arguments. If any safety check fails, leave files pending.
    base=Path('/var/lib/ayusos')
    base.mkdir(mode=0o755,exist_ok=True)
    rootfd=secure_dir(base)
    try:
        try: os.mkdir('mirror-revisions',0o700,dir_fd=rootfd)
        except FileExistsError: pass
        archive=base/'mirror-revisions'
        afd=secure_dir(archive)
        dfd=secure_dir('/etc/pacman.d')
        try:
            if stat.S_IMODE(os.fstat(afd).st_mode)!=0o700:
                raise ValueError('Respaldo no privado')
            for name in OWNERS:
                try:
                    os.stat(name+'.pacnew',dir_fd=dfd,follow_symlinks=False)
                except FileNotFoundError:
                    continue
                try:
                    result=reconcile(dfd,afd,name,backup_md5(dbpath,name))
                    print(f'AyusOS · {name}: {result}; copias en {archive}')
                except (OSError,ValueError,subprocess.SubprocessError) as exc:
                    print(f'AyusOS · {name}: pendiente de revisión ({exc})')
        finally:
            os.close(dfd); os.close(afd)
    finally:
        os.close(rootfd)
    return 0


if __name__ == '__main__':
    try:
        raise SystemExit(main())
    except (OSError,ValueError,subprocess.SubprocessError) as exc:
        print(f'AyusOS · Revisión de mirrors pendiente: {exc}')
        raise SystemExit(0)
