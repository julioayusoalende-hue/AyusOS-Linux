#!/usr/bin/python3 -I
"""Acciones limitadas a la configuración root de Snapper."""
import csv
import io
import json
import os
from pathlib import Path
import re
import stat
import subprocess as sp
import sys

SNAP = '/usr/bin/snapper'
BTRFS = '/usr/bin/btrfs'
RESTORE = '/usr/bin/limine-snapper-restore'
CONFIG = Path('/etc/snapper/configs/root')
DEST = Path('/ayusos-recovery')
ENV = dict(PATH='/usr/bin', LC_ALL='C.UTF-8', HOME='/')
def run(*args):
    p = sp.run(args, capture_output=True, text=True, env=ENV)
    if p.returncode:
        raise ValueError(p.stderr.strip()[:360] or 'Falló '+str(args[0]))
    return p.stdout.strip()

def boot_id(line):
    m = re.search(r'(?:^|\s)rootflags=(?:[^\s]*,)?subvol=[^\s,]*/([1-9][0-9]*)/snapshot(?:,|\s|$)',line)
    return m[1] if m else ''

def protection():
    hooks = Path('/usr/share/libalpm/hooks')
    overrides = Path('/etc/pacman.d/hooks')
    for name, provider in [('05-snap-pac-pre.hook','snap-pac'),('04-ayusos-snapper.hook','AyusOS')]:
        if os.path.lexists(overrides/name):
            return 'Hay una configuración local de Pacman. Revisa las instantáneas antes de actualizar.'
        if (hooks/name).is_file():
            return 'Antes de actualizar · ' + provider + ' · Comprueba la última copia en Ver lista.'
    return 'Sin integración automática de Pacman. Crea una copia manual antes de actualizar.'

def status():
    fs = run('/usr/bin/findmnt','-n','-o','FSTYPE','--target','/')
    active = boot_id(Path('/proc/cmdline').read_text())
    restore = bool(active and fs in ('btrfs','overlay') and os.access(RESTORE,os.X_OK)
                   and os.access('/usr/bin/limine-snapper-sync',os.X_OK))
    if active:
        note = 'Arranque desde la instantánea #'+active+'. Evita realizar cambios antes de restaurar.'
        if not restore:
            note += ' No se encontró el asistente de Limine.'
    elif fs != 'btrfs':
        note = 'La raíz utiliza '+fs+'. Inicia el sistema instalado sobre Btrfs para gestionar sus instantáneas.'
    elif not os.access(SNAP,os.X_OK):
        note = 'Falta Snapper. Instala el paquete snapper y configura la raíz.'
    elif not CONFIG.is_file() and os.access(CONFIG.parent,os.X_OK):
        note = 'Snapper no tiene un perfil root para la raíz del sistema.'
    else:
        return dict(ready=True,restore=False,protection=protection(),assistant=os.access('/usr/bin/btrfs-assistant',os.X_OK),note='Raíz Btrfs · perfil root de Snapper')
    return dict(ready=False,restore=restore,note=note)

def parse_rows(data):
    rows=[]
    for row in csv.reader(io.StringIO(data)):
        if len(row)!=4 or not row[0].isascii() or not row[0].isdigit():
            raise ValueError('Respuesta de Snapper no reconocida.')
        if int(row[0]):
            rows.append(dict(number=row[0],date=row[1],description=row[2] or 'Sin descripción',before=row[3]=='pre' or row[2]=='AyusOS · Antes de actualizar'))
    return sorted(rows,key=lambda x:int(x['number']),reverse=True)

def check_root():
    if not status()['ready'] or not re.search(r'(?m)^SUBVOLUME="/"$', CONFIG.read_text()):
        raise ValueError('Se requiere el perfil root de Snapper con SUBVOLUME="/".')

def catalog():
    return parse_rows(run(SNAP,'--no-dbus','--iso','--csvout','--no-headers','-c','root',
                          'list','--disable-used-space','--columns','number,date,description,type'))

def label(value):
    if not 1<=len(value.strip())<=80 or not value.isprintable():
        raise ValueError('Usa una descripción de 1 a 80 caracteres imprimibles.')
    return 'AyusOS · '+value.strip()

def extract(number):
    if not re.fullmatch('[1-9][0-9]{0,9}',number) or not any(x['number']==number for x in catalog()):
        raise ValueError('Selecciona una instantánea existente.')
    source=Path('/.snapshots')/number/'snapshot'
    if source.resolve(strict=True)!=source or run(BTRFS,'property','get',source,'ro')!='ro=true':
        raise ValueError('Se requiere una instantánea de solo lectura y sin enlaces simbólicos.')
    DEST.mkdir(mode=0o700,exist_ok=True)
    st=DEST.lstat()
    if not stat.S_ISDIR(st.st_mode) or st.st_uid!=0 or st.st_mode & 0o077:
        raise ValueError('El directorio de recuperación debe ser privado de root.')
    target=DEST/('root-'+number)
    if os.path.lexists(target):
        raise ValueError('Ya existe una copia en '+str(target))
    run(BTRFS,'subvolume','snapshot','-r',source,target)
    return 'Copia de solo lectura disponible para el administrador en '+str(target)

def action(args):
    if args==['status']:
        return status()
    if os.geteuid()!=0:
        raise ValueError('Se requiere autorización de administrador.')
    check_root()
    if args==['list']:
        return dict(rows=catalog(),note='Instantáneas de la raíz, de más reciente a más antigua.')
    if len(args)!=2 or args[0] not in ('create','extract'):
        raise ValueError('Acción no permitida.')
    if Path('/var/lib/pacman/db.lck').exists():
        raise ValueError('Pacman está ocupado. Espera a que termine.')
    if args[0]=='extract':
        return dict(note=extract(args[1]))
    number=run(SNAP,'--no-dbus','-c','root','create','--read-only','--print-number',
               '--description',label(args[1]))
    return dict(note='Instantánea #'+number+' creada. Pulsa Ver lista para actualizar.')

if __name__=='__main__':
    try:
        print(json.dumps(action(sys.argv[1:])))
    except (ValueError,OSError) as exc:
        sys.exit(str(exc))
