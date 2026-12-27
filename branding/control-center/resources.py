#!/usr/bin/python3 -I
"""Manual review only. No recursive removal, cleanup timer or automatic restart."""
import fnmatch
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import select
import subprocess as sp
import sys
import time

SELF = '/usr/lib/ayusos-control-center/resources.py'
RESTART = '/usr/lib/ayusos/software-restart'
PAC = '/usr/bin/pacman'
DB = Path('/var/lib/pacman')
FLAT = '/usr/bin/flatpak'
SAFE = ('cups.service', 'colord.service', 'avahi-daemon.service')
PROTECTED = ('base', 'base-devel', 'filesystem', 'glibc', 'bash', 'coreutils', 'sudo',
             'polkit*', 'systemd*', 'pacman*', 'linux', 'linux-*', 'linux[0-9]*',
             '*-ucode', 'mkinitcpio*', 'dracut*', 'grub*', 'limine*', 'efibootmgr',
             'snapper*', 'snap-pac', 'btrfs-progs', 'networkmanager*', 'iwd',
             'plasma*', 'sddm*', 'kwin*', 'xorg*', 'mesa*', 'nvidia*', '*-dkms',
             'ayusos*', 'cachyos*', '*keyring*', 'cryptsetup', 'lvm2', 'flatpak',
             'python', 'python-gobject', 'qt6-*', 'pipewire*', 'wireplumber*',
             'openssh', 'dbus*', 'bluez*', 'cups*', 'avahi', 'colord')
ENV = {'LC_ALL':'C', 'PATH':'/usr/bin'}


def query(*args, empty=False):
    r = sp.run(args, capture_output=True, text=True, env=ENV, timeout=60)
    if empty and r.returncode == 1 and not (r.stderr or r.stdout):
        return []
    if r.returncode or r.stderr.strip():
        raise ValueError('No se pudo verificar el estado de ' + Path(args[0]).name + '.')
    return r.stdout.splitlines()


def digest(data):
    return hashlib.sha256(json.dumps(data, sort_keys=True).encode()).hexdigest()


def protected(name, groups, patterns):
    return any(fnmatch.fnmatchcase(name, p) for p in (*PROTECTED, *patterns)) or bool(groups)


def native():
    if query('/usr/bin/pacman-conf', 'DBPath')[0].rstrip('/') != str(DB):
        raise ValueError('La base de datos de Pacman no es la estándar.')
    ignores = query('/usr/bin/pacman-conf', 'IgnorePkg')
    held = query('/usr/bin/pacman-conf', 'HoldPkg')
    rows = []
    for entry in query(PAC, '-Qdt', empty=True):
        name, version = entry.split()
        if not re.fullmatch(r'[A-Za-z0-9@_+.][A-Za-z0-9@_+.-]*', name) or '/' in version:
            raise ValueError('Identidad de paquete desconocida.')
        path = DB/'local'/f'{name}-{version}'/'desc'
        raw = path.read_bytes()
        fields = dict(item.split('\n',1) for item in raw.decode().strip().split('\n\n') if '\n' in item)
        if (fields['%NAME%'], fields['%VERSION%'], fields.get('%REASON%')) != (name, version, '1'):
            raise ValueError('Cambió el motivo de instalación. Repite el análisis.')
        if protected(name, fields.get('%GROUPS%'), ignores+held):
            continue
        rows.append(dict(name=name, label=entry, size=int(fields['%SIZE%']),
                         identity=hashlib.sha256(raw).hexdigest()))
    return sorted(rows, key=lambda x:x['name'])


def flat_install(scope):
    import gi
    gi.require_version('Flatpak','1.0')
    from gi.repository import Flatpak
    return (Flatpak.Installation.new_user(None) if scope == 'user'
            else Flatpak.Installation.new_system(None))


def runtimes(scope):
    installation = flat_install(scope)
    rows = []
    for ref in installation.list_unused_refs(None, None):
        name = ref.format_ref()
        if not name.startswith('runtime/') or not ref.get_commit():
            raise ValueError('La lista de componentes no se pudo validar.')
        rows.append(dict(name=name, label=name, size=ref.get_installed_size(),
                         identity=ref.get_commit(), origin=ref.get_origin()))
    return sorted(rows, key=lambda x:x['name'])


def scan(scope):
    if scope == 'pacman':
        return native()
    if scope in ('user','system') and os.path.isfile(FLAT):
        return runtimes(scope)
    raise ValueError('Flatpak no está instalado o no está disponible.')


def select_row(scope, token, name):
    rows = scan(scope)
    if digest([scope, rows]) != token:
        raise ValueError('La lista cambió. Vuelve a analizar antes de retirar nada.')
    matches = [r for r in rows if r['name']==name]
    if len(matches)!=1:
        raise ValueError('Selección no válida.')
    return matches[0]


def remove_native(token, name):
    row = select_row("pacman",token,name)
    if query(PAC,"-Rp","--print-format","%n %v","--",name) != [row["label"]]:
        raise ValueError("Pacman propone otra selección.")
    # Pacman holds libalpm's transaction lock at its final confirmation.
    # Refuse group/provider questions and unexpected prompts. Never answer twice.
    with sp.Popen([PAC, '--color', 'never', '-R', '--', name], stdin=sp.PIPE,
                  stdout=sp.PIPE, stderr=sp.STDOUT, env=ENV) as child:
        try:
            end = time.monotonic()+30
            buf = b''
            while not buf.endswith(b'Do you want to remove these packages? [Y/n] '):
                if len(buf)>65536 or not select.select([child.stdout],[],[],max(0,end-time.monotonic()))[0]:
                    raise ValueError('Pacman necesita una revisión manual.')
                chunk = os.read(child.stdout.fileno(),4096)
                if not chunk:
                    raise ValueError('Pacman no pudo preparar la retirada.')
                buf += chunk
            if not (DB/'db.lck').is_file() or child.poll() is not None:
                raise ValueError('No se confirmó el bloqueo de Pacman.')
            select_row('pacman', token, name)
            output,_ = child.communicate(b'y\n')
            if child.returncode or b'error:' in output:
                raise ValueError('Pacman informó de un fallo. Revisa el registro antes de continuar.')
        finally:
            if child.poll() is None:
                child.communicate(b'n\n')
    if name in query(PAC, '-Qq'):
        raise ValueError('No se confirmó la retirada.')
    query(PAC, '-Dk')


def remove_runtime(scope, token, name):
    installation = flat_install(scope)
    from gi.repository import Flatpak
    tx = Flatpak.Transaction.new_for_installation(installation, None)
    tx.set_disable_dependencies(True)
    tx.set_disable_related(True)
    tx.set_no_interaction(True)
    tx.add_uninstall(name)
    approved = []
    def ready(transaction):
        ops = transaction.get_operations()
        if len(ops)!=1 or ops[0].get_ref()!=name or ops[0].get_operation_type()!=Flatpak.TransactionOperationType.UNINSTALL:
            return False
        select_row(scope, token, name)
        approved.append(True)
        return True
    tx.connect('ready', ready)
    if not tx.run(None) or not approved:
        raise ValueError('Flatpak no confirmó el plan.')
    if any(ref.format_ref()==name for ref in flat_install(scope).list_installed_refs(None)):
        raise ValueError('El componente sigue instalado.')


def apply(scope, token, name):
    select_row(scope, token, name)
    if scope == 'pacman':
        remove_native(token, name)
    else:
        remove_runtime(scope, token, name)


def individual(scope, token, name):
    upkeep = runpy.run_path('/usr/lib/ayusos-control-center/upkeep.py')
    upkeep['installed']()
    log = upkeep['record']
    log(scope,'Selección individual '+name)
    try:
        row = select_row(scope, token, name)
        if scope=='pacman':
            upkeep['backup_package'](row)
        else:
            upkeep['backup_runtime'](scope,row)
        apply(scope,token,name)
    except Exception as exc:
        log(scope,'Pendiente · '+str(exc))
        raise
    log(scope,'Retirado '+name)


def services():
    failed = query('/usr/bin/systemctl','--failed','--type=service','--no-legend','--plain','--no-pager')
    rows = []
    for name in SAFE:
        state = query('/usr/bin/systemctl','show','-p','ActiveState','--value',name)
        if state==['active']:
            rows.append(dict(name=name, label=name))
    # Earlier versions of the tray do not understand --review.
    reminders = False
    if os.path.isfile(RESTART) and 'pending' in runpy.run_path(RESTART):
        result = sp.run([RESTART,'pending'],capture_output=True,timeout=15)
        if result.returncode:
            raise ValueError('No se pudieron comprobar los avisos pendientes. Repite el análisis.')
        reminders = bool(result.stdout.strip())
    return dict(rows=rows, reminders=reminders, note='Solo reinicia si el servicio falla o necesita recargar bibliotecas. '
                +'Los demás servicios requieren revisión manual. Fallidos: '
                +(', '.join(line.split()[0] for line in failed) or 'ninguno detectado.'))


def main(args):
    scope, *rest = args
    if os.geteuid()==0:
        if scope not in ('system','pacman') or len(rest)!=2:
            raise ValueError('Operación no permitida.')
        print('ready',flush=True)
        if sys.stdin.buffer.readline(4)!=b'go\n':
            raise ValueError('Operación cancelada.')
        runpy.run_path(RESTART)['idle']()
        if scope=='system':
            transaction = runpy.run_path('/usr/lib/ayusos-control-center/maintenance.py')['transaction']
            with transaction():
                individual(scope,*rest)
        else:
            individual(scope,*rest)
        return {}
    if rest and not os.access(RESTART, os.X_OK):
        raise ValueError('Se necesita AyusOS Software con protección de operaciones. No se hizo ningún cambio.')
    if scope=='reminders' and not rest:
        if 'pending' not in runpy.run_path(RESTART):
            raise ValueError('Esta versión de Software no ofrece avisos guardados.')
        sp.run(['/usr/bin/ayusos-software-tray','--review'], check=True)
        return services()
    if scope=='services':
        if not rest:
            return services()
        if len(rest)!=2 or rest[1] not in SAFE:
            raise ValueError('Servicio no permitido.')
        result = sp.run([RESTART,rest[1]], capture_output=True)
        if result.returncode==17:
            raise BlockingIOError()
        if result.returncode==126:
            raise ValueError('Reinicio cancelado.')
        if result.returncode or query('/usr/bin/systemctl','show','-p','ActiveState','--value',rest[1])!=['active']:
            raise ValueError('No se pudo confirmar el reinicio del servicio.')
        return dict(note='Solicitud de reinicio completada. Vuelve a comprobar el estado.')
    if not rest:
        if scope in ('user','system'):
            try:
                os.stat(FLAT)
            except FileNotFoundError:
                return dict(note='Flatpak no está instalado.')
        if os.path.lexists(DB/'db.lck'):
            raise BlockingIOError()
        rows = scan(scope)
        return dict(rows=rows, token=digest([scope,rows]), size=sum(x['size'] for x in rows),
                    note='Selecciona un elemento para revisarlo.' if rows else 'No se encontraron elementos retirables en este ámbito.')
    token,name = rest
    state = Path(os.environ.get('XDG_STATE_HOME') or Path.home()/'.local/state')/'arch-update'
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    guard = runpy.run_path(RESTART)['guard']
    if scope=='user':
        with guard():
            individual(scope, token, name)
    elif scope in ('system','pacman'):
        with sp.Popen(['/usr/bin/pkexec',SELF,*args],stdin=sp.PIPE,stdout=sp.PIPE) as child:
            try:
                if child.stdout.readline(16)!=b'ready\n':
                    raise ValueError('Autorización cancelada o denegada.')
                with guard():
                    child.communicate(b'go\n')
                    if child.returncode:
                        raise ValueError('No se confirmó la operación. Repite el análisis.')
            finally:
                child.stdin.close()
    else:
        raise ValueError('Ámbito desconocido.')
    return dict(note='Retirada verificada. Puedes volver a analizar.')


if __name__=='__main__':
    try:
        print(json.dumps(main(sys.argv[1:])))
    except BlockingIOError:
        sys.exit('Hay otra operación en curso. Inténtalo más tarde.')
    except Exception as exc:
        sys.exit('No se pudo completar la revisión. '+str(exc)[:240])
