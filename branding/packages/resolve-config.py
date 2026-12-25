#!/usr/bin/python3 -I
"""Conservative, explicit resolution of two critical .pacnew files.

The automatic hook only archives byte-identical proposals. Interactive actions
never change DNS and permit only validated cosmetic Pacman configuration changes.
"""
from contextlib import contextmanager
import difflib
import hashlib
import importlib.util
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import unicodedata

NAMES = ('pacman.conf', 'resolv.conf')
COSMETIC = frozenset(('Color', 'VerbosePkgLists'))
ETC = Path('/etc')
BASE = Path('/var/lib/ayusos')
DB = Path('/var/lib/pacman')
MANAGED_DNS = frozenset(('/run/systemd/resolve/stub-resolv.conf',
                         '/run/systemd/resolve/resolv.conf',
                         '/run/NetworkManager/resolv.conf'))
ENV = {'LC_ALL': 'C', 'PATH': '/usr/bin'}
MAX_DIFF_LINES = 400
sys.dont_write_bytecode = True


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# Reuse the already audited root-owned file, atomic write and archive primitives.
files = load_module('ayus_mirror_files', Path(__file__).with_name('reconcile-mirrors.py'))


def clean_text(data):
    text = data.decode('utf-8', 'strict')
    if any(c not in '\n\t' and unicodedata.category(c).startswith('C') for c in text):
        raise ValueError('Archivo con caracteres de control; se deja pendiente')
    return text


def active_lines(data):
    """Strict lexical comparison; never normalize active directives or reorder repos."""
    section = None
    result = []
    for line in clean_text(data).splitlines():
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        if line.startswith('[') and line.endswith(']'):
            section = line[1:-1]
        if section == 'options' and line in COSMETIC:
            continue
        result.append(line)
    return result


def resolved_without_cosmetics(data):
    # pacman-conf prints effective configuration with section headers. Ignore
    # only documented display flags in [options], not a repository directive.
    section = None
    result = []
    for line in data.splitlines():
        line = line.strip()
        if not line:
            continue
        if line.startswith('[') and line.endswith(']'):
            section = line[1:-1]
        if section in (None, 'options') and line.split('=', 1)[0].strip() in COSMETIC:
            continue
        result.append(line)
    return result


def active_file(fd, name, uid=0):
    st = os.stat(name, dir_fd=fd, follow_symlinks=False)
    if name == 'resolv.conf' and stat.S_ISLNK(st.st_mode):
        target = os.readlink(name, dir_fd=fd)
        resolved = os.path.normpath(os.path.join('/etc', target))
        if st.st_uid != uid or resolved not in MANAGED_DNS or not files.unchanged(fd, name, st):
            raise ValueError('DNS enlazado no reconocido; se conserva pendiente')
        # Do not dereference or modify managed DNS. A textual record preserves
        # the link identity; the proposal is backed up as bytes separately.
        return ('Enlace DNS administrado: '+target+'\n').encode(), st, True
    data, st = files.read_file(fd, name, uid)
    return data, st, False


def pair(fd, name, uid=0):
    if name not in NAMES:
        raise ValueError('Archivo fuera del alcance')
    current, a, linked = active_file(fd, name, uid)
    incoming, b = files.read_file(fd, name+'.pacnew', uid)
    clean_text(current); clean_text(incoming)
    return current, a, incoming, b, linked


def guard(fd, name, a, b):
    return files.unchanged(fd, name, a) and files.unchanged(fd, name+'.pacnew', b)


def validate_pacman(path, query=subprocess.run):
    output = []
    for args in ([], ['--repo-list']):
        p = query(['/usr/bin/pacman-conf','--config',str(path),*args],
                  text=True, capture_output=True, env=ENV, timeout=20)
        if p.returncode or p.stderr.strip() or not p.stdout.strip():
            raise ValueError('Pacman no pudo validar esta configuración sin avisos')
        output.append(p.stdout)
    return output


def same_policy(current, incoming, before, proposal):
    # Require exactly the same active directives outside a narrow display-only
    # whitelist, and the same effective configuration and ordered repositories.
    return (active_lines(current) == active_lines(incoming)
            and resolved_without_cosmetics(before[0]) == resolved_without_cosmetics(proposal[0])
            and before[1] == proposal[1])


def compatible(name, current, incoming, validate=validate_pacman, etc=ETC):
    if name != 'pacman.conf' or active_lines(current) != active_lines(incoming):
        return False
    try:
        return same_policy(current, incoming, validate(etc/name), validate(etc/(name+'.pacnew')))
    except (OSError, ValueError, UnicodeError, subprocess.SubprocessError):
        return False


def proposal_is_package_version(incoming):
    # A replacement must correspond to the backup metadata of installed Pacman,
    # not a stale or unrelated file. Keeping existing configuration is separate.
    if files.query('/usr/bin/pacman','-Qoq','--','/etc/pacman.conf') != 'pacman':
        return False
    package, version = files.query('/usr/bin/pacman','-Q','--','pacman').split()
    if package != 'pacman' or not re.fullmatch(r'[A-Za-z0-9._:+~-]+',version):
        return False
    fd = files.secure_dir(DB/'local'/('pacman-'+version))
    try:
        data, _ = files.read_file(fd,'files')
    finally:
        os.close(fd)
    in_backup = False
    hashes = []
    for line in data.decode().splitlines():
        if line.startswith('%'):
            in_backup = line == '%BACKUP%'
        elif in_backup and line.startswith('etc/pacman.conf\t'):
            hashes.append(line.split('\t',1)[1])
    return len(hashes)==1 and hashes[0]==hashlib.md5(incoming,usedforsecurity=False).hexdigest()


def resolve(fd, afd, name, preview, decision, uid=0, validate=validate_pacman,
            package_check=proposal_is_package_version, etc=ETC):
    """Apply one fully reviewed decision under the transaction lock.

    'identical' and 'keep' never replace sensitive configuration. 'apply' may
    only replace pacman.conf if the package provenance and policy are unchanged.
    """
    if name not in NAMES:
        raise ValueError('Archivo fuera del alcance')
    current, a, incoming, b, linked = preview
    if not guard(fd,name,a,b):
        raise ValueError('La configuración cambió; vuelve a abrir la revisión')
    if decision == 'identical':
        if linked or current != incoming or not active_lines(current):
            raise ValueError('La propuesta no es idéntica y activa')
    elif decision == 'apply':
        if linked or name != 'pacman.conf' or not package_check(incoming):
            raise ValueError('No se puede confirmar la propuesta oficial de Pacman')
        before, proposal = validate(etc/name), validate(etc/(name+'.pacnew'))
        if not same_policy(current,incoming,before,proposal):
            raise ValueError('Cambios de política o repositorios requieren revisión manual')
    elif decision != 'keep':
        raise ValueError('Decisión no reconocida')
    oldcopy = files.save_copy(afd,name+('.enlace' if linked else '.anterior'),current,uid)
    newcopy = files.save_copy(afd,name+'.pacnew',incoming,uid)
    if files.read_file(afd,oldcopy,uid)[0]!=current or files.read_file(afd,newcopy,uid)[0]!=incoming:
        raise ValueError('No se pudieron verificar las copias; se conserva pendiente')
    # Guard rechecked after archive creation: no action on stale previews.
    if not guard(fd,name,a,b):
        raise ValueError('Los archivos cambiaron durante la copia; quedan pendientes')
    if decision == 'apply':
        mode = stat.S_IMODE(a.st_mode)
        files.write_atomic(fd,name,incoming,mode,a.st_uid,a.st_gid,replace=True,
                           guard=lambda: guard(fd,name,a,b))
        # A failed final check restores only our exact replacement. Never undo
        # a concurrent root edit or remove the proposal if the check fails.
        try:
            actual, updated = files.read_file(fd,name,uid)
            if actual != incoming or validate(etc/name)!=proposal:
                raise ValueError('Validación final no coincidente')
        except (OSError,ValueError,subprocess.SubprocessError):
            actual, updated = files.read_file(fd,name,uid)
            if actual == incoming and files.unchanged(fd,name+'.pacnew',b):
                files.write_atomic(fd,name,current,mode,a.st_uid,a.st_gid,replace=True,
                                   guard=lambda: files.unchanged(fd,name,updated))
            raise ValueError('Validación final fallida; propuesta pendiente y copia conservada')
    elif not guard(fd,name,a,b):
        raise ValueError('La configuración cambió; queda pendiente')
    if decision == 'apply' and not files.unchanged(fd,name,updated):
        raise ValueError('La configuración activa cambió; queda pendiente')
    if not files.unchanged(fd,name+'.pacnew',b):
        raise ValueError('La propuesta cambió; queda pendiente')
    os.unlink(name+'.pacnew',dir_fd=fd)
    os.fsync(fd)
    return f'Configuración conservada' if decision != 'apply' else 'Propuesta compatible aplicada y validada',oldcopy,newcopy


def diff_lines(current,incoming):
    result = list(difflib.unified_diff(clean_text(current).splitlines(),clean_text(incoming).splitlines(),
                                      fromfile='Configuración actual',tofile='Propuesta .pacnew',lineterm=''))
    if len(result)>MAX_DIFF_LINES:
        raise ValueError('Diferencias demasiado extensas; se conserva pendiente')
    return result


@contextmanager
def archive_dir():
    BASE.mkdir(mode=0o755,exist_ok=True)
    basefd=files.secure_dir(BASE)
    try:
        try: os.mkdir('config-revisions',0o700,dir_fd=basefd)
        except FileExistsError: pass
        afd=files.secure_dir(BASE/'config-revisions')
        try:
            if stat.S_IMODE(os.fstat(afd).st_mode)!=0o700:
                raise ValueError('Archivo de respaldo no privado')
            yield afd
        finally: os.close(afd)
    finally: os.close(basefd)


def runtime_check(automatic):
    if os.geteuid()!=0 or Path('/run/archiso/bootmnt').exists() or not os.path.samestat(os.stat('/'),os.stat('/proc/1/root')):
        raise ValueError('Solo se admite el sistema instalado, con autorización de administrador')
    if Path(files.query('/usr/bin/pacman-conf','DBPath')).resolve()!=DB:
        raise ValueError('Se requiere la base de datos estándar de Pacman')
    if automatic:
        lock=(DB/'db.lck').lstat()
        if not stat.S_ISREG(lock.st_mode) or lock.st_uid != 0 or lock.st_nlink!=1:
            raise ValueError('La conciliación automática solo se ejecuta durante una transacción')


def guided_decision(name, preview):
    current, _, incoming, _, linked = preview
    if not linked and current == incoming and active_lines(current):
        return 'identical'
    print(f'\n/etc/{name}.pacnew')
    apply = name=='pacman.conf' and not linked and compatible(name,current,incoming)
    if apply:
        try: apply = proposal_is_package_version(incoming)
        except (OSError,ValueError,UnicodeError,subprocess.SubprocessError): apply = False
    # Keep the existing size and text guards even when the user does not
    # choose to view the technical diff. A long proposal stays pending.
    if linked:
        lines=clean_text(incoming).splitlines()
        if len(lines)>MAX_DIFF_LINES:
            raise ValueError('Propuesta extensa; se mantiene pendiente')
    else:
        lines=diff_lines(current,incoming)

    def show_options():
        if name=='resolv.conf':
            print('Qué cambia: ajustes de resolución de nombres (DNS).')
            if linked:
                print('Tu sistema gestiona el DNS mediante un enlace. No es necesario sustituirlo.')
                print('Recomendación: C para conservar el DNS administrado y guardar la propuesta.')
            else:
                print('Se protege el DNS actual. La propuesta no se aplicará desde este asistente.')
                print('Si la conexión funciona, puedes conservarla y archivar la propuesta con C; si tienes dudas, aplaza.')
        elif apply:
            print('Qué cambia: comentarios u opciones de presentación de Pacman.')
            print('Los repositorios, firmas y ajustes efectivos críticos siguen siendo los mismos.')
            print('Recomendación: A si quieres adoptar la propuesta comprobada; C si prefieres tus ajustes actuales.')
        else:
            print('Qué cambia: configuración de Pacman que no podemos validar como inocua.')
            print('Puede afectar repositorios, firmas, rutas de descarga u opciones del mantenedor.')
            print('Recomendación: Intro si no sabes qué ha cambiado. C conserva el estado actual y guarda la propuesta para revisarla más tarde.')
        print('C = conservar la configuración actual y archivar la propuesta (reversible).')
        print('Conservar puede aplazar cambios del mantenedor: elige Intro si tienes dudas.')
        if apply:
            print('A = aplicar la propuesta compatible y repetir su validación.')
        print('D = ver detalles técnicos (no cambia nada).')
        print('Intro = aplazar; no se modifica nada.')

    while True:
        show_options()
        try: choice=input('¿Qué deseas hacer? ').strip().lower()
        except EOFError: return None
        if choice == 'd':
            print('\nDetalle de las diferencias (solo información):')
            if linked:
                print(clean_text(current).strip())
                print('Propuesta:')
            print('\n'.join(lines))
            continue
        break
    decision = 'keep' if choice=='c' else ('apply' if choice=='a' and apply else None)
    if decision is None: return None
    action = 'conservar la configuración actual y archivar la propuesta' if decision=='keep' else 'aplicar la propuesta compatible y archivar ambas versiones'
    try: confirm=input(f'¿Confirmas {action}? [s/N] ').strip().lower()
    except EOFError: return None
    return decision if confirm in ('s','y') else None


def main(args):
    if args not in (['--automatic'],['--guided']):
        raise ValueError('Opción no admitida')
    automatic=args==['--automatic']
    if not automatic and not (sys.stdin.isatty() and sys.stdout.isatty()):
        raise ValueError('La revisión guiada requiere una terminal interactiva')
    runtime_check(automatic)
    # Don't hold the package lock while waiting for the user to decide.
    maintenance = None if automatic else load_module('ayus_maintenance_lock', Path('/usr/lib/ayusos-control-center/maintenance.py'))
    dfd=files.secure_dir(ETC)
    try:
        for name in NAMES:
            try:
                os.stat(name+'.pacnew',dir_fd=dfd,follow_symlinks=False)
            except FileNotFoundError: continue
            try:
                preview=pair(dfd,name)
                if automatic:
                    if preview[4] or preview[0]!=preview[2] or not active_lines(preview[0]):
                        continue
                    decision='identical'
                else:
                    decision=guided_decision(name,preview)
                    if decision is None:
                        print('Se conserva la propuesta pendiente.')
                        continue
                if automatic:
                    with archive_dir() as afd:
                        result=resolve(dfd,afd,name,preview,decision)
                else:
                    with maintenance.transaction() as lock:
                        maintenance.check_lock(lock)
                        with archive_dir() as afd:
                            result=resolve(dfd,afd,name,preview,decision)
                print(f'AyusOS · {name}: {result[0]}; copias en {BASE}/config-revisions ({result[1]}, {result[2]}).')
            except (OSError, ValueError, UnicodeError, subprocess.SubprocessError) as exc:
                print(f'AyusOS · {name}: pendiente ({exc})')
    finally: os.close(dfd)
    return 0


if __name__ == '__main__':
    try:
        raise SystemExit(main(sys.argv[1:]))
    except (OSError,ValueError,UnicodeError,subprocess.SubprocessError) as exc:
        print(f'AyusOS · Revisión pendiente: {exc}')
        # A failed automatic review must not turn a successful transaction into
        # a failed upgrade; a requested guided operation reports the problem.
        raise SystemExit(0 if sys.argv[1:]==['--automatic'] else 1)
