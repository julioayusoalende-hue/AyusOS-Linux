#!/usr/bin/python3 -I
"""Diagnóstico sin privilegios y restauración limitada a archivos conocidos."""
import json
import os
from pathlib import Path
import re
import subprocess as sp
import sys
import tempfile

BASE = Path(__file__).resolve().parent
MAIN = Path('/etc/pacman.conf')
REPO = Path('/etc/pacman.d/ayusos.conf')
KEY = Path('/usr/share/pacman/keyrings/ayusos.gpg')
OFFICIAL = (BASE / 'ayusos.conf').read_bytes()
SERVER = OFFICIAL.decode().split('Server = ')[1].strip().replace('$arch', 'x86_64')
INCLUDE = 'Include = /etc/pacman.d/ayusos.conf'
POLICY = {'PackageRequired','PackageTrustedOnly','DatabaseRequired','DatabaseTrustedOnly'}

def run(*args, timeout=6):
    p = sp.run(args, capture_output=True, text=True, timeout=timeout)
    if p.returncode:
        raise ValueError(p.stderr.strip()[:250] or 'Falló ' + str(args[0]))
    return p.stdout.splitlines()

def conf(*args, path=MAIN):
    return run('/usr/bin/pacman-conf', '-c', path, *args)

def plan(main, repo):
    text = main.decode()
    if repo is not None and repo != OFFICIAL:
        raise ValueError('Configuración personalizada. Se conserva sin modificar.')
    if re.search(r'(?im)^\s*\[ayusos\]', text):
        raise ValueError('Hay una sección manual de AyusOS. Revísala antes de continuar.')
    refs = re.findall(r'(?m)^[ \t]*Include\s*=\s*/etc/pacman\.d/ayusos\.conf[ \t]*(?:#.*)?$', text)
    if len(refs) > 1:
        raise ValueError('Hay varias inclusiones de AyusOS.')
    if refs:
        # Only the exact vendor include may move, and only in the confirmed
        # repair action. Never move or rewrite custom sections.
        cachy = re.search(r'(?m)^\[cachyos(?:-[^]]+)?\][ \t]*$', text)
        if not cachy or text.index(refs[0]) < cachy.start():
            return main
        if refs[0]!=INCLUDE or not text.endswith(INCLUDE+'\n'):
            raise ValueError('Prioridad personalizada. Revisa el orden de los repositorios.')
        if re.search(r'(?m)^\[ayusos-testing\]', text[cachy.start():]):
            raise ValueError('Sitúa primero el canal de pruebas si lo utilizas.')
        return (text[:cachy.start()]+INCLUDE+'\n'+text[cachy.start():-len(INCLUDE)-1]).encode()
    sections = list(re.finditer(r'(?m)^[ \t]*\[([^]]+)\]', text))
    if len(sections)<2 or sections[0][1].lower() != 'options':
        raise ValueError('Estructura de pacman.conf no reconocida.')
    pos = next((m.start() for m in sections[1:] if m[1]!='ayusos-testing'),len(text))
    return (text[:pos]+INCLUDE+'\n'+text[pos:]).encode()

def candidate():
    if not Path('/var/lib/pacman/local').is_dir() or not list(Path('/var/lib/pacman/local').glob('ayusos-branding-*/desc')):
        raise ValueError('Solo se restaura en sistemas con ayusos-branding.')
    for f in (MAIN, REPO):
        if f.is_symlink() or (f.exists() and (not f.is_file() or f.stat().st_uid or f.stat().st_mode & 0o022)):
            raise ValueError('Archivo no estándar. Se requiere revisión manual.')
    if not KEY.is_file() or KEY.read_bytes() != (BASE/'key.gpg').read_bytes():
        raise ValueError('El llavero instalado difiere del distribuido. Revisa las claves.')
    if Path('/var/lib/pacman/db.lck').exists():
        raise ValueError('Pacman está ocupado. Espera a que termine.')
    old = MAIN.read_bytes()
    repo = REPO.read_bytes() if REPO.exists() else None
    new = plan(old, repo)
    if new == old and repo is not None:
        raise ValueError('La configuración ya está presente.')
    return old, new, repo

def atomic(path, data, mode):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as t:
        temp = Path(t.name)
        try:
            t.write(data)
            t.flush()
            os.fchmod(t.fileno(),mode)
            os.fsync(t.fileno())
            os.replace(temp,path)
        finally:
            temp.unlink(missing_ok=True)

def restore():
    old, new, repo = candidate()
    mode = MAIN.stat().st_mode & 0o777
    with tempfile.TemporaryDirectory(dir='/etc') as tmp:
        path = Path(tmp)/'pacman.conf'
        path.write_bytes(new.replace(b'/etc/pacman.d/ayusos.conf',os.fsencode(BASE/'ayusos.conf')))
        validate(path)
    if candidate() != (old,new,repo):
        raise ValueError('La configuración cambió durante la comprobación.')
    backup = Path(tempfile.mkdtemp(prefix='ayusos-backup-',dir='/etc'))
    atomic(backup/'pacman.conf', old, mode)
    try:
        if repo is None:
            atomic(REPO, OFFICIAL, 0o644)
        if new != old:
            atomic(MAIN, new, mode)
        validate(MAIN)
    except Exception:
        if new != old:
            atomic(MAIN, old, mode)
        if repo is None:
            REPO.unlink(missing_ok=True)
        raise
    print('Configuración restaurada. Copia en '+str(backup))

def validate(path):
    if conf('--repo-list',path=path).count('ayusos') != 1 or set(conf('-r','ayusos','SigLevel',path=path)) != POLICY or conf('-r','ayusos','Server',path=path) != [SERVER]:
        raise ValueError('No se pudo validar la configuración oficial.')

def verify(db, key):
    sig = Path(str(db)+'.sig')
    if not db.is_file() or not db.stat().st_size:
        return 'sin índice'
    if not sig.is_file():
        return 'sin firma local'
    if not key.is_file():
        return 'falta el llavero'
    if key.read_bytes().startswith(b'-----BEGIN'):
        with tempfile.TemporaryDirectory() as tmp:
            binary = Path(tmp)/'key.gpg'
            run('/usr/bin/gpg','--no-options','--homedir',tmp,'--batch','--dearmor','-o',binary,key)
            result = sp.run(['/usr/bin/gpgv','--keyring',binary,sig,db],capture_output=True,timeout=8)
    else:
        result = sp.run(['/usr/bin/gpgv','--keyring',key,sig,db],capture_output=True,timeout=8)
    return 'firma válida' if result.returncode==0 else 'firma no verificada'

def online(name, server, key):
    if not server.startswith('https://'):
        return 'se requiere HTTPS'
    with tempfile.TemporaryDirectory() as tmp:
        db = Path(tmp)/(name+'.db')
        for suffix in ('','.sig'):
            try:
                run('/usr/bin/curl','-q','-fsSL','--proto','=https','--max-time','10',
                    '--max-filesize','33554432','-o',str(db)+suffix,server.rstrip('/')+'/'+db.name+suffix,timeout=12)
            except (ValueError,sp.TimeoutExpired):
                return 'no se pudo descargar '+db.name+suffix
        return verify(db,key)

def display_name(name):
    if name == 'ayusos':
        return 'AyusOS'
    if name == 'cachyos':
        return 'Sistema base'
    if name.startswith('cachyos-'):
        return 'Sistema base · ' + name.removeprefix('cachyos-')
    return name

def diagnose(network):
    lines=[]
    repair=False
    try:
        names=conf('--repo-list')
        root=Path(conf('DBPath')[0])
        if (root/'db.lck').exists():
            lines.append('Pacman tiene un bloqueo activo.')
        first = next((i for i,n in enumerate(names) if n=='cachyos' or n.startswith('cachyos-')),len(names))
        for channel in ('ayusos-testing','ayusos'):
            if channel in names and names.index(channel)>first:
                lines.append(channel+' · prioridad inferior a CachyOS. Revisa el orden antes de actualizar.')
        if 'ayusos' in names:
            try:
                validate(MAIN)
                lines.append('AyusOS · servidor oficial y firmas obligatorias')
            except ValueError:
                lines.append('AyusOS · revisar servidor o política de firmas')
        else:
            lines.append('AyusOS · repositorio ausente')
        for name in names:
            db=root/'sync'/(name+'.db')
            if name in ('ayusos','cachyos'):
                key=BASE/'key.gpg' if name=='ayusos' else Path('/usr/share/pacman/keyrings/cachyos.gpg')
                lines.append(display_name(name)+' · '+verify(db,key))
                if network and name=='cachyos':
                    servers=conf('-r',name,'Server')
                    if servers:
                        lines.append('Sistema base en línea · '+online(name,servers[0],key))
            else:
                lines.append(display_name(name)+' · '+('índice presente' if db.is_file() and db.stat().st_size else 'sin índice'))
    except (ValueError,OSError,sp.TimeoutExpired,IndexError) as err:
        lines.append('Error al leer Pacman · '+str(err))
    try:
        candidate()
        repair=True
        lines.append('Falta el archivo oficial o su inclusión. Se puede restaurar.')
    except ValueError as err:
        if str(err)!='La configuración ya está presente.':
            lines.append(str(err))
    if network:
        lines.append('AyusOS oficial en línea · '+online('ayusos',SERVER,BASE/'key.gpg'))
    print(json.dumps(dict(report='\n'.join(lines),repair=repair)))

if __name__=='__main__':
    try:
        if sys.argv[1:]==['restore'] and os.geteuid()==0:
            restore()
        elif sys.argv[1:] in (['local'],['online']):
            diagnose(sys.argv[1]=='online')
        else:
            sys.exit(2)
    except (OSError,ValueError,sp.TimeoutExpired) as err:
        sys.exit(str(err))
