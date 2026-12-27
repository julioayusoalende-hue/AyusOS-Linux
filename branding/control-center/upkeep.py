#!/usr/bin/python3 -I
"""Combined maintenance. Only fixed operations cross the Polkit boundary."""
from contextlib import contextmanager, nullcontext
import json
import os
from pathlib import Path
import pwd
import runpy
import shutil
import stat
import subprocess as sp
import sys
import tempfile
import time
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
SELF = str(HERE/'upkeep.py')
r = SimpleNamespace(**runpy.run_path(str(HERE/'resources.py')))
cache = SimpleNamespace(**runpy.run_path(str(HERE/'maintenance.py')))
OWNER = Path('/etc/ayusos-maintenance-owner')
TIMER = 'ayusos-maintenance.timer'
SERVICE = 'ayusos-maintenance-full.service'
SYSTEM = Path('/var/lib/ayusos-maintenance')
LABEL = dict(cache='Caché de Pacman', pacman='Dependencias huérfanas',
             system='Flatpak del sistema', user='Flatpak personal')
ADMIN = ('cache', 'pacman', 'system')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def installed():
    require(not Path('/run/archiso').exists() and 'archisobasedir=' not in Path('/proc/cmdline').read_text(),
            'No disponible en Live.')


def state():
    if not os.geteuid():
        return SYSTEM
    return Path(os.getenv('XDG_STATE_HOME') or Path.home()/'.local/state')/'ayusos-maintenance'


def record(scope, message):
    path = state()
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    history = path/'historial'
    text = time.strftime('%Y-%m-%d %H:%M:%S')+' '+LABEL[scope]+': '+' '.join(message.split())[:320]
    if history.exists() and history.stat().st_size > 262144:
        history.replace(path/'historial.1')
    with history.open('a') as stream:
        print(text,file=stream)
    print(text,file=sys.stderr,flush=True)


def inspect(scope):
    if scope == 'cache':
        data = cache.execute(['scan'])
        return [dict(item, plan=data['token']) for item in data['rows']]
    return r.scan(scope)


def preview():
    installed()
    rows, lines, tokens = [], [], {}
    cache.free()
    for scope,label in LABEL.items():
        try:
            found = inspect(scope)
            lines.append(f'{label}: {len(found)}')
            if found:
                tokens[scope] = r.digest(found)
            rows.extend(dict(label=label+' · '+item['name'], size=item['size']) for item in found)
        except Exception as exc:
            lines.append(label+': '+str(exc)[:120])
    return dict(rows=rows, tokens=tokens, size=sum(i['size'] for i in rows), note='\n'.join(lines))


def single_account():
    accounts = [u for u in pwd.getpwall() if 1000 <= u.pw_uid < 65534]
    if len(accounts)!=1:
        return False
    return all(p == Path(accounts[0].pw_dir) for p in Path('/home').iterdir())


GIB = 1024**3


def check_space(directory, estimate):
    disk = shutil.disk_usage(directory)
    used = int(sp.check_output(['/usr/bin/du','-s','-B1','--',str(directory)],
                               timeout=60,env=r.ENV).split()[0])
    require(estimate >= 0 and used + estimate <= 5*GIB,
            'Se alcanzaría el límite de copias de 5 GiB. Revisa las copias existentes.')
    require(disk.free > estimate + max(2*GIB,disk.total//10),
            'Falta espacio para conservar la reserva de recuperación.')


def backup_package(row):
    name, version = row['label'].split()
    base = r.DB/'local'/f'{name}-{version}'
    require(not (base/'install').exists() and '%BACKUP%' not in (base/'files').read_text(),
            'Paquete con scripts o configuración. Revisa individualmente.')
    r.query(r.PAC,'-Qkk','--',name)
    for path in cache.CACHE.iterdir():
        match = cache.ARCHIVE.fullmatch(path.name)
        if not match or match[1]!=name or match[2].split(':')[-1]!=version.split(':')[-1]:
            continue
        sig = Path(str(path)+'.sig')
        if not sig.exists():
            continue
        for item in (path,sig):
            info = item.lstat()
            require(stat.S_ISREG(info.st_mode) and not info.st_uid and not info.st_mode & 0o022,
                    'Archivo de recuperación no seguro.')
        dest = SYSTEM/'pacman'
        dest.mkdir(parents=True, exist_ok=True, mode=0o700)
        check_space(SYSTEM, path.stat().st_size + sig.stat().st_size + 65536)
        with tempfile.TemporaryDirectory(dir=dest) as tmp:
            copy = Path(tmp)/path.name
            shutil.copyfile(path, copy)
            shutil.copyfile(sig, str(copy)+'.sig')
            sp.run(['/usr/bin/pacman-key','--verify',str(copy)+'.sig',str(copy)],
                   capture_output=True,check=True,timeout=45,env=r.ENV)
            require(r.query(r.PAC,'-Qp',str(copy)) == [row['label']], 'Versión de recuperación distinta.')
            for item in Path(tmp).iterdir():
                target = dest/item.name
                if target.exists():
                    require(sp.run(['/usr/bin/cmp','-s',str(item),str(target)]).returncode==0,
                            'Ya existe otra copia distinta.')
                else:
                    item.rename(target)
        check_space(SYSTEM,0)
        return
    raise ValueError('Falta el paquete con firma verificable en caché.')


def backup_runtime(scope, row):
    require((scope=='user') == bool(os.geteuid()), 'Ámbito incorrecto.')
    if scope=='system':
        require(single_account(), 'Instalación compartida. Revisa el uso en las demás cuentas.')
    commit = row['identity']
    require(r.re.fullmatch('[0-9a-f]{64}',commit), 'Identidad de componente desconocida.')
    source = Path(r.flat_install(scope).get_path().get_path())/'repo'
    dest = state()/'ostree'
    dest.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
    # Allow for commit metadata and small files in the archive.
    check_space(dest.parent, 2*row['size'] + 64*1024**2)
    def ostree(*args):
        return sp.run(['/usr/bin/ostree','--repo='+str(dest),*args], check=True,
                      capture_output=True,text=True,timeout=300).stdout.strip()
    if not dest.exists():
        ostree('init','--mode=archive')
    ostree('pull-local',str(source),commit)
    ref = 'recovery/'+commit
    ostree('refs','--force','--create='+ref,commit)
    require(ostree('rev-parse',ref)==commit, 'No se pudo guardar el componente.')
    ostree('fsck')
    check_space(dest.parent,0)
    with (state()/'componentes.jsonl').open('a') as log:
        print(json.dumps(row),file=log)


def clean(scope, token):
    if not token:
        return 'omitido'
    rows = inspect(scope)
    require(token == r.digest(rows), 'El plan cambió. Repite el análisis.')
    if not rows:
        return 'sin elementos'
    if scope=='cache':
        plan = cache.execute(['scan'])
        require(plan['token']==rows[0]['plan'],'Cambió la caché.')
        return cache.execute(['clean',plan['token']])['note']
    done = 0
    pending = []
    for index,row in enumerate(rows):
        name = row['name']
        try:
            current = inspect(scope)
            require(row in current, 'Cambió la selección.')
            if scope=='pacman':
                backup_package(row)
            else:
                backup_runtime(scope,row)
        except Exception as exc:
            pending.append(name+' · '+str(exc)[:100])
            record(scope,'Pendiente · '+pending[-1])
            continue
        try:
            if scope=="pacman":
                r.apply(scope,r.digest([scope,current]),name)
            else:
                with cache.transaction() if scope=="system" else nullcontext():
                    r.apply(scope,r.digest([scope,current]),name)
        except Exception as exc:
            record(scope,'Resultado incierto · '+name+' · '+str(exc))
            for skipped in rows[index+1:]:
                record(scope,'Omitido por fallo anterior · '+skipped['name'])
            raise ValueError(f'{done} retirados. Revisa {name}: {str(exc)[:140]}') from exc
        done += 1
        record(scope,'Retirado '+name)
    return f'{done} retirados'+(f' · {len(pending)} pendientes: '+pending[0] if pending else '')


def batch(scopes, tokens):
    result = {}
    for scope in scopes:
        try:
            token = r.digest(inspect(scope)) if tokens is None else tokens.get(scope)
            record(scope,'Inicio' if token else 'Sin selección')
            message = clean(scope,token)
        except Exception as exc:
            message = 'Pendiente · '+str(exc)[:160]
        result[scope] = message
        record(scope,message)
    return result


def summary(result):
    return '\n'.join(LABEL[k]+': '+v for k,v in result.items())


@contextmanager
def guard():
    require(os.geteuid()!=0, 'Se necesita una sesión personal.')
    (state().parent/'arch-update').mkdir(mode=0o700,parents=True,exist_ok=True)
    with runpy.run_path(r.RESTART)['guard']():
        yield


def admin(tokens):
    installed()
    runpy.run_path(r.RESTART)['idle']()
    return batch(ADMIN,tokens)


def manual(tokens):
    require(tokens and set(tokens)<=set(LABEL), 'Selección incorrecta.')
    if not any(s in tokens for s in ADMIN):
        with guard():
            return batch(('user',),tokens)
    with sp.Popen(['/usr/bin/pkexec',SELF,'admin'],stdin=sp.PIPE,stdout=sp.PIPE,text=True) as child:
        try:
            require(child.stdout.readline(16)=='ready\n','Autorización cancelada o denegada.')
            with guard():
                output,_ = child.communicate(json.dumps(tokens)+'\n')
                require(child.returncode==0, 'Operación incompleta. Comprueba el historial.')
                result = json.loads(output)
                result.update(batch(('user',),tokens))
                return result
        finally:
            child.stdin.close()


def owner():
    info = OWNER.lstat()
    require(not info.st_uid and stat.S_ISREG(info.st_mode) and not info.st_mode & 0o022,
            'Preferencia de mantenimiento insegura.')
    uid, name, home = json.loads(OWNER.read_text())
    account = pwd.getpwuid(uid)
    require(1000 <= uid < 65534 and (account.pw_name,account.pw_dir)==(name,home),
            'Ha cambiado la cuenta. Revisa la programación.')
    return account


def configure(mode):
    installed()
    uid = int(os.environ['PKEXEC_UID'])
    user = pwd.getpwuid(uid)
    require(1000<=uid<65534 and mode in ('full','cache','off'),'Selección no permitida.')
    created = False
    if mode=='full':
        if OWNER.exists():
            require(owner().pw_uid==uid,'Otra cuenta ya tiene programada la limpieza completa.')
        else:
            with tempfile.NamedTemporaryFile(dir='/etc',mode='w',delete=False) as f:
                json.dump([uid,user.pw_name,user.pw_dir],f)
            try:
                os.link(f.name,OWNER)
                created = True
            finally:
                os.unlink(f.name)
    else:
        OWNER.unlink(missing_ok=True)
    try:
        sp.run(['/usr/bin/systemctl','enable' if mode!='off' else 'disable','--now',TIMER],check=True)
    except Exception:
        if created:
            OWNER.unlink(missing_ok=True)
        raise
    return dict(note='Programación guardada.')


def notify(text):
    try:
        sp.run(['/usr/bin/notify-send','Mantenimiento de AyusOS',text],check=True,timeout=10)
    except (OSError, sp.SubprocessError):
        print('No se pudo mostrar el aviso de mantenimiento.',file=sys.stderr)


def personal():
    installed()
    with guard():
        print('ready',flush=True)
        line = sys.stdin.readline(4096)
        require(line,'No se recibió el resultado del sistema.')
        result = json.loads(line)
        result.update(batch(('user',),None))
    notify(summary(result))


def weekly():
    installed()
    account = owner()
    # Connect to the consenting user's manager after dropping privileges.
    # The user only acknowledges that both Software locks have been acquired.
    # No user input supplies paths, package names or plans to the root worker.
    env = dict(r.ENV, HOME=account.pw_dir, XDG_RUNTIME_DIR='/run/user/'+str(account.pw_uid))
    cmd = ['/usr/bin/systemd-run','--user','--pipe','--wait','--quiet','--collect',SELF,'personal']
    with sp.Popen(cmd,stdin=sp.PIPE,stdout=sp.PIPE,user=account.pw_uid,group=account.pw_gid,
                  extra_groups=[],cwd='/',env=env,text=True) as proc:
        try:
            require(r.select.select([proc.stdout],[],[],30)[0] and proc.stdout.readline(16)=='ready\n',
                    'Sesión no disponible o Software ocupado.')
            require(account==owner(),'Cambió la preferencia.')
            result = admin(None)
            proc.communicate(json.dumps(result,ensure_ascii=False)+'\n',timeout=900)
            require(proc.returncode==0,'No se confirmó la fase personal.')
        finally:
            proc.stdin.close()
            if proc.poll() is None:
                proc.terminate()


def main(args):
    installed()
    if not os.geteuid():
        if args==['admin']:
            print('ready',flush=True)
            tokens=json.loads(sys.stdin.readline(512))
            require(isinstance(tokens,dict) and tokens,'Solicitud vacía.')
            return admin(tokens)
        if len(args)==2 and args[0]=='schedule':
            return configure(args[1])
        if args==['weekly']:
            try:
                weekly()
            except Exception as exc:
                for scope in LABEL:
                    record(scope,'Ciclo incompleto · '+str(exc))
                raise
            return {}
        raise ValueError('Operación no permitida.')
    if args==['personal']:
        try:
            personal()
        except Exception:
            notify('Limpieza pendiente. Consulta el historial o vuelve a intentarlo desde Mantenimiento.')
            raise
        return {}
    if args==['scan']:
        return preview()
    if len(args)==2 and args[0]=='apply':
        return dict(note=summary(manual(json.loads(args[1]))))
    raise ValueError('Solicitud desconocida.')


if __name__=='__main__':
    try:
        print(json.dumps(main(sys.argv[1:])))
    except BlockingIOError:
        sys.exit('Hay otra operación en curso. Inténtalo más tarde.')
    except Exception as exc:
        sys.exit(str(exc)[:320])
