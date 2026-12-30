#!/usr/bin/python3 -I
"""Native review. Explicit repairs require a verified package and an unchanged preview."""
import contextlib, io
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess as sp
import sys
import tempfile
from types import SimpleNamespace

repair=SimpleNamespace(**runpy.run_path(str(Path(__file__).with_name('repair.py'))))

LIB = Path('/usr/lib/ayusos')
SELF = '/usr/lib/ayusos-control-center/pending.py'
MIRRORS = ('mirrorlist','cachyos-mirrorlist','cachyos-v3-mirrorlist','cachyos-v4-mirrorlist')
TARGETS = {str(Path('/etc')/name)+'.pacnew': name for name in ('pacman.conf','resolv.conf')}
TARGETS.update({'/etc/pacman.d/'+name+'.pacnew': name for name in MIRRORS})


def fingerprint(pair):
    h = hashlib.sha256()
    for data, st in ((pair[0],pair[1]),(pair[2],pair[3])):
        h.update(str((st.st_dev,st.st_ino,st.st_ctime_ns,len(data))).encode())
        h.update(data)
    return h.hexdigest()


def snapshot(mod, fd, name):
    if name in mod['NAMES']:
        return mod['pair'](fd,name)
    f = mod['files']
    a, b = f.read_file(fd,name)
    c, d = f.read_file(fd,name+'.pacnew')
    return a,b,c,d,False


def mirror_policy(f,name,a,c):
    if not f.parse(c)[0] and name!='mirrorlist':
        raise ValueError('Plantilla sin servidores activos.')
    if f.merge(a,c)!=a:
        raise ValueError('Se proponen servidores nuevos. Requiere revisión manual.')
    incoming=c
    expected = f.backup_md5('/var/lib/pacman',name)
    if hashlib.md5(incoming,usedforsecurity=False).hexdigest()!=expected:
        raise ValueError('La propuesta no corresponde al paquete instalado.')


def verify_mirror(f, name, incoming):
    pkg = f.OWNERS[name]
    version = f.query('/usr/bin/pacman','-Q',pkg).split()[1]
    cache = Path('/var/cache/pacman/pkg')
    os.close(f.secure_dir(cache))
    for path in cache.glob(pkg+'-'+version+'-*.pkg.tar.zst'):
        sig = Path(str(path)+'.sig')
        if not sig.exists():
            continue
        for p in (path,sig):
            st = p.lstat()
            if not p.is_file() or p.is_symlink() or st.st_uid or st.st_mode & 0o022:
                raise ValueError('Caché no segura.')
        sp.run(['/usr/bin/pacman-key','--verify',str(sig),str(path)],capture_output=True,
               timeout=40,check=True,env=f.ENV)
        if f.query('/usr/bin/pacman','-Qp',str(path))!=pkg+' '+version:
            continue
        raw = sp.check_output(['/usr/bin/bsdtar','-xOf',str(path),'etc/pacman.d/'+name],
                              timeout=20,env=f.ENV)
        if raw==incoming:
            return
    raise ValueError('Falta la copia firmada exacta del paquete. Se mantiene pendiente.')


def keep(mod, path, token, maintenance, lock):
    name = TARGETS[path]
    f = mod['files']
    fd = f.secure_dir(Path(path).parent)
    try:
        preview = snapshot(mod,fd,name)
        if fingerprint(preview)!=token:
            raise ValueError('Los archivos han cambiado. Vuelve a comprobar.')
        if name in MIRRORS:
            if name in repair.TARGETS:
                with tempfile.TemporaryDirectory() as tmp:
                    version=f.query('/usr/bin/pacman','-Q',name).split()[1]
                    vendor=repair.template(f,Path(tmp),name,version,'etc/pacman.d/'+name)
                    if vendor!=preview[2] or f.backup_md5('/var/lib/pacman',name)!=hashlib.md5(vendor,usedforsecurity=False).hexdigest():
                        raise ValueError('No se confirmó la plantilla oficial.')
            else:
                mirror_policy(f,name,preview[0],preview[2])
                verify_mirror(f,name,preview[2])
        maintenance['check_lock'](lock)
        with mod['archive_dir']() as archive:
            if name not in MIRRORS:
                mod['resolve'](fd,archive,name,preview,'keep')
            else:
                for suffix,data in (('.anterior',preview[0]),('.pacnew',preview[2])):
                    saved=f.save_copy(archive,name+suffix,data)
                    if f.read_file(archive,saved)[0]!=data:
                        raise ValueError('Copia no verificada.')
                maintenance['check_lock'](lock)
                if not mod['guard'](fd,name,preview[1],preview[3]):
                    raise ValueError('La lista ha cambiado.')
                os.unlink(name+'.pacnew',dir_fd=fd)
                os.fsync(fd)
    finally:
        os.close(fd)


def scan(mod,state):
    with contextlib.redirect_stdout(io.StringIO()):
        runpy.run_path(str(LIB/'software-review.py'))['main'](state)
    paths=set(json.loads((state/'pendientes.json').read_text()))
    for path in TARGETS:
        try:
            os.lstat(path)
            paths.add(path)
        except FileNotFoundError:
            pass
    rows=[]
    for path in sorted(paths):
        item=dict(path=path, note='Revisión manual. La propuesta queda pendiente.')
        name=TARGETS.get(path)
        if name:
            try:
                fd=mod['files'].secure_dir(Path(path).parent)
                try:
                    pair=snapshot(mod,fd,name)
                finally:
                    os.close(fd)
                item['detail']='\n'.join(mod['diff_lines'](pair[0],pair[2])) or 'Contenido idéntico.'
                if len(item['detail'])>16000:
                    raise ValueError('Propuesta extensa. Se mantiene pendiente.')
                if name in repair.TARGETS:
                    f=mod['files']
                    active=f.parse(pair[0])[0]
                    allowed,disabled=f.parse(pair[2])
                    count=len(set(active)&(disabled-set(allowed)))
                    if hashlib.md5(pair[2],usedforsecurity=False).hexdigest()!=f.backup_md5('/var/lib/pacman',name):
                        raise ValueError('Propuesta distinta a la instalada. Recupera la plantilla de la versión instalada antes de reparar.')
                    if count or set(active)-set(allowed):
                        item['repair']=True
                        note=(f'{count} servidores deshabilitados en la propuesta. Se verificarán las firmas y la conexión. '
                              'Se comentarán solo bajas demostradas y se mantendrá el orden local. Si hace falta, se añadirá un servidor HTTPS oficial.')
                    else:
                        mirror_policy(f,name,pair[0],pair[2])
                        note='Se conserva el orden actual. No se necesitan sustituciones.'
                elif name in MIRRORS:
                    mirror_policy(mod['files'],name,pair[0],pair[2])
                    note='Se comprobará la firma antes de archivar.'
                elif name=='pacman.conf':
                    proposed=repair.pacman(pair[0],pair[2],None)
                    new=set(mod['active_lines'](pair[2]))-set(mod['active_lines'](pair[0]))
                    changes=', '.join(sorted({l.split('=')[0].strip() for l in new}))[:150]
                    item['repair']=proposed!=pair[0]
                    changes_to_apply=[]
                    if proposed!=pair[0]:
                        if repair.options(proposed).get('CheckSpace')!=repair.options(pair[0]).get('CheckSpace'):
                            changes_to_apply.append('comprobar el espacio libre antes de instalar')
                        if repair.options(proposed).get('ParallelDownloads')!=repair.options(pair[0]).get('ParallelDownloads'):
                            changes_to_apply.append('usar el número de descargas paralelas del proveedor')
                    note=('Se conservarán los repositorios, firmas y preferencias locales. '+
                          ('Diferencias en la propuesta: '+changes+'. ' if changes else '')+
                          ('Se propone '+ ' y '.join(changes_to_apply)+'. Solo se aplicarán estos ajustes compatibles. Las demás diferencias no se aplicarán; la propuesta completa se archivará como copia después de confirmar.' if item['repair']
                           else 'No hay ajustes compatibles nuevos. Si quieres mantener tu política, conserva y archiva.'))
                else:
                    note='Si tu conexión funciona, conserva el DNS actual.'
                item.update(token=fingerprint(pair),note=note)
            except (ValueError,OSError,sp.SubprocessError) as exc:
                item['note']='Mantén la propuesta pendiente. '+str(exc)[:160]
                if len(item.get('detail',''))>16000:
                    del item['detail']
        rows.append(item)
    return rows


def fallback_main(mod,restart,args):
    applying=args[0] in ('--fallback','--fallback-commented')
    allow_commented=args[0]=='--fallback-commented'
    if applying:
        if len(args)!=2 or ':' not in args[1]:
            raise ValueError('Selección no válida.')
        name,token=args[1].split(':',1)
        if name not in repair.FALLBACK_ARCH or len(token)!=64 or any(c not in '0123456789abcdef' for c in token):
            raise ValueError('Selección no válida.')
    elif args not in (['--mirrors'],['--mirrors','']):
        raise ValueError('Selección no válida.')
    if os.geteuid()==0:
        if not applying:
            raise ValueError('La revisión debe iniciarse desde la sesión de usuario.')
        mod['runtime_check'](False)
        maintenance=runpy.run_path(str(Path(SELF).with_name('maintenance.py')))
        print('ready',flush=True)
        if sys.stdin.readline(4)!='go\n':
            raise ValueError('Cancelado.')
        restart['idle']()
        fd=mod['files'].secure_dir(Path('/etc/pacman.d'))
        try:
            choice=repair.fallback_apply(mod,fd,name,token,maintenance,restart,allow_commented)
        finally:
            os.close(fd)
        print('Servidor alternativo verificado: '+choice,flush=True)
        return
    state=Path(os.environ.get('XDG_STATE_HOME') or Path.home()/'.local/state')/'arch-update'
    state.mkdir(parents=True,mode=0o700,exist_ok=True)
    message=''
    if applying:
        with sp.Popen(['/usr/bin/pkexec',SELF,*args],stdin=sp.PIPE,stdout=sp.PIPE,text=True) as proc:
            try:
                if proc.stdout.readline(12)!='ready\n':
                    raise ValueError('Autorización cancelada o denegada.')
                with restart['guard']():
                    result,_=proc.communicate('go\n')
                    if proc.returncode or not result.startswith('Servidor alternativo verificado: '):
                        raise ValueError('No se confirmó la reparación. Comprueba los servidores o vuelve a intentarlo más tarde.')
                    message=result.strip()+'\nCopia en /var/lib/ayusos/config-revisions. Vuelve a comprobar las actualizaciones. '
            finally:
                proc.stdin.close()
    with restart['guard']():
        rows=repair.fallback_preview(mod)
    print(json.dumps(dict(rows=rows,note=message+('Alternativas verificables disponibles.' if rows else 'Sin reparaciones automáticas aplicables. Se conservan tus preferencias. Si hay una propuesta pendiente, revísala antes; si los servidores ya están configurados, espera y vuelve a comprobar.'))))


def main(args):
    mod=runpy.run_path(str(LIB/'resolve-config.py'))
    restart=runpy.run_path(str(LIB/'software-restart'))
    if args and args[0] in ('--mirrors','--fallback','--fallback-commented'):
        fallback_main(mod,restart,args)
        return
    if os.geteuid()==0:
        if len(args)!=2 or args[0] not in TARGETS:
            raise ValueError('Selección no válida.')
        mod['runtime_check'](False)
        maintenance=runpy.run_path(str(Path(SELF).with_name('maintenance.py')))
        print('ready',flush=True)
        if sys.stdin.readline(4)!='go\n':
            raise ValueError('Cancelado.')
        restart['idle']()
        if not args[1].startswith('repair-'):
            with maintenance['transaction']() as lock:
                keep(mod,*args,maintenance,lock)
            return
        path,token=args
        name=TARGETS[path]
        if name not in repair.TARGETS and name!='pacman.conf':
            raise ValueError('Reparación no admitida.')
        fd=mod['files'].secure_dir(Path(path).parent)
        try:
            pair=snapshot(mod,fd,name)
            if 'repair-'+fingerprint(pair)!=token:
                raise ValueError('La propuesta cambió. Vuelve a comprobar.')
            with tempfile.TemporaryDirectory() as tmp:
                plan=repair.prepare(mod,name,pair,Path(tmp))
                restart['idle']()
                with maintenance['transaction']() as lock:
                    if fingerprint(snapshot(mod,fd,name))!=fingerprint(pair):
                        raise ValueError('Cambió la configuración. Repite la revisión.')
                    repair.commit(mod,fd,name,pair,plan,Path(tmp),lambda:maintenance['check_lock'](lock))
        finally:
            os.close(fd)
        return
    state=Path(os.environ.get('XDG_STATE_HOME') or Path.home()/'.local/state')/'arch-update'
    state.mkdir(parents=True,mode=0o700,exist_ok=True)
    message=''
    if args:
        if len(args)!=2 or args[0] not in TARGETS:
            raise ValueError('Selección no válida.')
        with sp.Popen(['/usr/bin/pkexec',SELF,*args],stdin=sp.PIPE,stdout=sp.PIPE,text=True) as proc:
            try:
                if proc.stdout.readline(12)!='ready\n':
                    raise ValueError('Autorización cancelada o denegada.')
                with restart['guard']():
                    proc.communicate('go\n')
                    if proc.returncode:
                        raise ValueError('No se confirmó el archivo. Vuelve a comprobar.')
            finally:
                proc.stdin.close()
        message=(('Solución aplicada y verificada: solo ajustes compatibles de Pacman; las demás diferencias no se aplicaron. ' if args[0]=='/etc/pacman.conf.pacnew' else 'Solución aplicada y verificada. ') if args[1].startswith('repair-') else
                 'Configuración conservada. ')+'Copias en /var/lib/ayusos/config-revisions. '
    with restart['guard']():
        rows=scan(mod,state)
    print(json.dumps(dict(rows=rows,note=message+('Pendientes · '+str(len(rows)) if rows else 'Sin propuestas pendientes.'))))


if __name__=='__main__':
    try:
        main(sys.argv[1:])
    except BlockingIOError:
        sys.exit('Software o Pacman ocupado. Vuelve a comprobar cuando termine.')
    except Exception as exc:
        sys.exit('Revisión sin confirmar. '+str(exc)[:250])
