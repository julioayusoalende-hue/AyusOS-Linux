#!/usr/bin/python3 -I
"""Vista previa y limpieza limitada a la caché estándar de Pacman."""
from contextlib import contextmanager, nullcontext
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import stat
import subprocess as sp
import sys

CACHE = Path('/var/cache/pacman/pkg')
LOCK = Path('/var/lib/pacman/db.lck')
ENV = {'LC_ALL':'C','PATH':'/usr/bin'}
ARCHIVE = re.compile(r'([a-zA-Z0-9@_+.][a-zA-Z0-9@_+.-]*)-([a-zA-Z0-9._+:~]+-[0-9.]+)-([a-zA-Z0-9_]+)\.pkg\.tar\.(?:zst|xz|gz|bz2|lz4|lrz|lzo|Z|lz)')

def command(args, data=None):
    result=sp.run(args, input=data, capture_output=True, text=True, env=ENV, timeout=60)
    if result.returncode:
        raise ValueError(result.stderr[:240] or 'No se pudo consultar Pacman.')
    return result.stdout.splitlines()

def free():
    if os.path.lexists(LOCK):
        raise ValueError('Pacman está ocupado. Espera a que termine y vuelve a analizar.')

def identity(fd,name):
    info=os.stat(name,dir_fd=fd,follow_symlinks=False)
    if not stat.S_ISREG(info.st_mode) or info.st_nlink!=1:
        return None
    return (info.st_dev,info.st_ino,info.st_ctime_ns,info.st_size,info.st_blocks*512)

def candidates(fd,installed):
    files={}
    for name in os.listdir(fd):
        if not ARCHIVE.fullmatch(name.removesuffix('.sig')):
            continue
        meta=identity(fd,name)
        if meta:
            files[name]=meta
    names=[n for n in files if not n.endswith('.sig')]
    if not names:
        return {},0
    ordered=command(['/usr/bin/pacsort','--files'],'\n'.join(names)+'\n')
    if sorted(names)!=sorted(ordered):
        raise ValueError('No se pudo validar el orden de las versiones.')
    keep={}
    selected={}
    for name in reversed(ordered):
        pkg,version,arch=ARCHIVE.fullmatch(name).groups()
        versions=keep.setdefault((pkg,arch),set())
        versions.add(version)
        if len(versions)<=3 or installed.get(pkg,'').split(':')[-1]==version.split(':')[-1]:
            continue
        selected[name]=files[name]
        if name+'.sig' in files:
            selected[name+'.sig']=files[name+'.sig']
    return dict(sorted(selected.items())),sum(meta[-1] for meta in files.values())

def digest(files):
    return hashlib.sha256(json.dumps(files,sort_keys=True).encode()).hexdigest()

def check_lock(lock):
    if not os.path.samestat(os.fstat(lock), LOCK.lstat()):
        raise ValueError('Ha cambiado el bloqueo de Pacman.')

@contextmanager
def transaction():
    # Single-threaded helper. Defer delivery until the descriptor is owned
    # and the cleanup block is active, and again through unlink and close.
    signals = {signal.SIGTERM, signal.SIGINT}
    previous = {}
    def stop(signum, frame):
        signal.pthread_sigmask(signal.SIG_BLOCK, signals)
        raise SystemExit(128 + signum)

    mask = signal.pthread_sigmask(signal.SIG_BLOCK, signals)
    try:
        for sig in signals:
            previous[sig] = signal.signal(sig, stop)
        try:
            lock = os.open(LOCK, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        except FileExistsError:
            raise ValueError('Pacman está ocupado.')
        try:
            try:
                signal.pthread_sigmask(signal.SIG_SETMASK, mask)
                yield lock
            finally:
                signal.pthread_sigmask(signal.SIG_BLOCK, signals)
        finally:
            try:
                check_lock(lock)
                LOCK.unlink()
            finally:
                os.close(lock)
    finally:
        for sig, handler in previous.items():
            signal.signal(sig, handler)
        signal.pthread_sigmask(signal.SIG_SETMASK, mask)

def cleanup(fd,files,token,lock=None):
    if lock is None:
        with transaction() as owned:
            return cleanup(fd,files,token,owned)
    if not files or token!=digest(files):
        raise ValueError('La caché ha cambiado. Repite el análisis antes de limpiar.')
    for name,meta in files.items():
        check_lock(lock)
        if identity(fd,name)!=meta:
            raise ValueError('Ha cambiado un archivo. Se ha detenido la limpieza.')
        os.unlink(name,dir_fd=fd)

def execute(args):
    free()
    if args!=['scan'] and not (len(args)==2 and args[0]=='clean' and os.geteuid()==0):
        raise ValueError('Operación no autorizada.')
    roots=command(['/usr/bin/pacman-conf','CacheDir'])
    if CACHE not in map(Path,roots) or command(['/usr/bin/pacman-conf','DBPath']) not in (['/var/lib/pacman/'],['/var/lib/pacman']):
        raise ValueError('Este módulo solo gestiona la caché y base de datos estándar.')
    if CACHE.resolve(strict=True)!=CACHE:
        raise ValueError('Se omiten directorios enlazados.')
    fd=os.open(CACHE,os.O_DIRECTORY|os.O_NOFOLLOW)
    try:
        info=os.fstat(fd)
        if args[0]=='clean' and (info.st_uid or info.st_mode & 0o022):
            raise ValueError('La caché no tiene los permisos esperados.')
        with (transaction() if args[0]=='clean' else nullcontext()) as lock:
            installed=dict(line.split(' ',1) for line in command(['/usr/bin/pacman','-Q']))
            files,total=candidates(fd,installed)
            if lock is None:
                free()
            size=sum(v[-1] for v in files.values())
            if args[0]=='clean':
                cleanup(fd,files,args[1],lock)
                return dict(note=f'Limpieza completada. Se retiraron {len(files)} archivos. Vuelve a analizar para comprobar el estado.')
        return dict(total=total, size=size,token=digest(files) if files else '',
                    note='Archivos previstos para eliminar' if files else 'La caché está al día. No hay archivos que retirar.',
                    rows=[dict(name=n,size=m[-1]) for n,m in files.items()])
    finally:
        os.close(fd)

if __name__=='__main__':
    try:
        args=sys.argv[1:]
        if args == ['scheduled'] and os.geteuid()==0:
            if Path("/etc/ayusos-maintenance-owner").exists():
                sp.run(["/usr/bin/systemctl","--no-block","start","ayusos-maintenance-full.service"],check=True)
                sys.exit(0)
            scan=execute(['scan'])
            print(json.dumps(execute(['clean',scan['token']]) if scan['token'] else scan['note']))
        else:
            print(json.dumps(execute(args)))
    except (ValueError,OSError,sp.TimeoutExpired) as exc:
        if args == ["scheduled"]:
            print("Mantenimiento aplazado · "+str(exc),file=sys.stderr)
            sys.exit(75)
        sys.exit(str(exc))
