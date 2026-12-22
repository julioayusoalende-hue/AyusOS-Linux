#!/usr/bin/python3 -I
"""Diagnóstico local. Los detalles del equipo se excluyen del informe compartible."""
import datetime
import json
import os
from pathlib import Path
import re
import shutil
import subprocess as sp
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import repos
import doctor

LIVE = Path('/run/archiso/bootmnt')
EFI = Path('/sys/firmware/efi')
CONFIGS = [Path(p) for p in ('/boot/limine.conf','/boot/limine/limine.conf',
                            '/efi/limine.conf','/boot/efi/limine.conf',
                            '/boot/EFI/limine/limine.conf','/efi/EFI/limine/limine.conf')]
ERRORS = (ValueError, OSError, sp.TimeoutExpired, IndexError)

def query(*args):
    return sp.run(args, capture_output=True, text=True, errors='replace', timeout=15,
                  env={**os.environ,'LC_ALL':'C','SYSTEMD_COLORS':'0'})

def row(level, summary, detail=''):
    return dict(level=level,summary=summary,detail=detail)

def disk():
    total,_,free=shutil.disk_usage('/')
    if not total:
        raise ValueError()
    return row('warn' if free<2*1024**3 or free/total<.05 else 'ok',
               f'{free/1024**3:.1f} GiB disponibles en la raíz ({free/total:.0%})',
               'En una sesión live, el espacio disponible puede ser temporal.')

def units(user=False):
    p=query('/usr/bin/systemctl',*(['--user'] if user else []),'list-units',
            '--failed','--type=service','--plain','--no-legend','--no-pager','--full')
    if p.returncode:
        raise ValueError()
    names=[line.split()[0] for line in p.stdout.splitlines() if line.strip()]
    count=len(names)
    if 'systemd-time-wait-sync.service' in names:
        names.append('Comprueba la conexión y la hora antes de verificar firmas.')
    return row('warn' if names else 'ok',f'Servicios fallidos · {count}',
               '\n'.join(names) or 'Sin fallos registrados por systemd.')

def dependencies():
    p=query('/usr/bin/pacman','-Dk')
    if p.returncode:
        return row('warn','No se pudo validar la base local',
                   (p.stderr or p.stdout).strip()[:4000] or 'Revisa la configuración de Pacman.')
    return row('ok','Base local y dependencias coherentes')

def orphans():
    p=query('/usr/bin/pacman','-Qdtq')
    # En la ISO pueden faltar los índices remotos aunque la consulta local funcione.
    errors=[line for line in p.stderr.splitlines() if line.strip() and not re.fullmatch(
        r"warning: database file for '[^']+' does not exist \(use '-Sy' to download\)",line)]
    if errors or (p.returncode and not (p.returncode==1 and not p.stdout.strip())):
        raise ValueError()
    items=p.stdout.split()
    return row('info' if items else 'ok',f'Posibles huérfanos · {len(items)}',
               'Comprueba si todavía los necesitas. No se eliminan automáticamente.\n'+', '.join(items)
               if items else '')

def boot():
    mode='UEFI' if EFI.is_dir() else 'BIOS'
    if LIVE.is_dir():
        return row('info',mode+' · sesión live','El arranque del sistema instalado se comprueba después de reiniciar sin la ISO.')
    paths=[p for p in CONFIGS if p.is_file()]
    if not paths:
        return row('info',mode+' · Limine sin localizar','Puede haber otro gestor de arranque o una partición sin montar.')
    if len(paths)>1 and len({p.resolve() for p in paths})>1:
        return row('warn',mode+' · varias configuraciones de Limine','\n'.join(map(str,paths)))
    text=paths[0].read_text(errors='replace')
    header=text.split('\n/',1)[0] if not text.startswith('/') else ''
    times=re.findall(r'(?im)^[ \t]*timeout[ \t]*:[ \t]*([^#\n]*)',header)
    entries=len(re.findall(r'(?im)^\s*protocol\s*:\s*\S+',text))
    timer=times[0].strip() if len(times)==1 else ''
    if not entries:
        return row('warn',mode+' · sin entradas de arranque reconocidas',str(paths[0]))
    label=timer+' s' if re.fullmatch('[0-9]{1,6}',timer) else 'sin temporizador numérico'
    return row('ok' if timer=='4' else 'info',f'{mode} · Limine · {entries} entradas · {label}',
               str(paths[0])+'\nEl perfil de AyusOS usa 4 segundos. No se ha probado el arranque.')

def repositories():
    names=repos.conf('--repo-list')
    root=Path(repos.conf('DBPath')[0])
    issues=[]
    if (root/'db.lck').exists():
        issues.append('Existe un bloqueo. Espera a que termine Pacman.')
    if 'ayusos' not in names:
        issues.append('Falta el repositorio de AyusOS.')
    else:
        try:
            repos.validate(repos.MAIN)
        except ERRORS:
            issues.append('Revisa el servidor o la política de firmas de AyusOS.')
    if 'ayusos' in names and (not repos.KEY.is_file() or repos.KEY.read_bytes()!=(repos.BASE/'key.gpg').read_bytes()):
        issues.append('Revisa el llavero instalado de AyusOS.')
    for name,key in [('ayusos',repos.BASE/'key.gpg'),('cachyos',Path('/usr/share/pacman/keyrings/cachyos.gpg'))]:
        if name not in names:
            continue
        result=repos.verify(root/'sync'/(name+'.db'),key)
        if result!='firma válida':
            issues.append(repos.display_name(name)+" · "+result)
    if issues:
        return row('warn','Revisar configuración o firmas','\n'.join(issues))
    return row('ok','Firmas locales verificadas','Comprueba en línea si necesitas verificar los índices del servidor.')

def components():
    missing = doctor.missing()
    return row('warn' if missing else 'ok', 'Componentes pendientes · '+str(len(missing)),
               ', '.join(missing) or 'Perfil de AyusOS completo.')


def integrity():
    damaged = doctor.damaged()
    return row('warn' if damaged else 'ok', 'Paquetes de AyusOS que revisar · '+str(len(damaged)),
               ', '.join(damaged) or 'Sin anomalías en los componentes instalados.')


def kernel_status():
    found = doctor.kernels()
    note = 'En uso · '+os.uname().release+'\n'
    note += '\n'.join(f'{name} · {version}' for name,version in found.items())
    note += '\nElige el núcleo alternativo al arrancar para verificarlo.'
    return row('info' if LIVE.exists() else 'warn' if len(found)<2 else 'ok',
               'Núcleos instalados · '+str(len(found)), note)


def scan():
    checks=[('Espacio',disk),('Sistema',units),('Sesión',lambda:units(True)),
            ('Dependencias',dependencies),('Paquetes',orphans),('Arranque',boot),
            ('Repositorios',repositories),('Integridad',integrity),
            ('Migración',components),('Núcleos',kernel_status)]
    rows=[]
    for title,fn in checks:
        try:
            result=fn()
        except ERRORS:
            result=row('unknown','Sin verificar','La consulta falló, tardó demasiado o faltan permisos.')
        rows.append(dict(title=title,**result))
    now=datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%d %H:%M UTC')
    report=['AyusOS Doctor · '+now]
    labels=dict(ok='Correcto',info='Información',warn='Revisar',unknown='Sin verificar')
    report.extend(f"[{labels[r['level']]}] {r['title']} · {r['summary']}" for r in rows)
    return dict(rows=rows,report='\n'.join(report)+'\n')

if __name__=='__main__':
    print(json.dumps(scan()))
