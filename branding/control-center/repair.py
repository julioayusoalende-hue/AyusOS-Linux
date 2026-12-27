"""Authenticated, bounded configuration repairs. Called only by pending.py."""
import base64
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess as sp
import tempfile
import time

CACHE = Path('/var/cache/pacman/pkg')
CONF = Path('/etc/pacman.conf')
ENV = dict(PATH='/usr/bin',LC_ALL='C')
ROOT = 'https://cdn77.cachyos.org/repo/x86_64/cachyos/'
TARGETS = {'cachyos'+s+'-mirrorlist':'cachyos'+s for s in ('','-v3','-v4')}
LIMIT = 1024**2


def require(value, why):
    if not value:
        raise ValueError(why)


def run(*args, timeout=20):
    result=sp.run(args,env=ENV,capture_output=True,timeout=timeout)
    require(not result.returncode,'Falló la comprobación de '+Path(args[0]).name+'.')
    return result.stdout


def download(url,path):
    run('/usr/bin/curl','-q','--proto','=https','--proto-redir','=https','-fsSL',
        '--max-redirs','3','--connect-timeout','4','--max-time','10','--max-filesize',
        str(12*LIMIT),'--output',str(path),'--',url)


def signature(path,sig,ring):
    try:
        key=Path('/usr/share/pacman/keyrings')/(ring+'.gpg')
        with tempfile.TemporaryDirectory() as tmp:
            if key.read_bytes().startswith(b'-----BEGIN PGP'):
                plain=Path(tmp)/'vendor.gpg'
                run('/usr/bin/gpg','--no-options','--homedir',tmp,'--batch','--dearmor',
                    '--output',str(plain),str(key))
                key=plain
            run('/usr/bin/gpgv','--homedir',tmp,'--keyring',str(key),str(sig),str(path))
        run('/usr/bin/pacman-key','--verify',str(sig),str(path))
    except (OSError,ValueError,sp.TimeoutExpired) as exc:
        raise ValueError('Firma de '+path.name+' no válida o clave oficial no disponible.') from exc


def database(folder,url,repo):
    path=folder/(repo+'.db')
    sig=folder/(repo+'.db.sig')
    download(url+'/'+path.name,path)
    download(url+'/'+sig.name,sig)
    signature(path,sig,'cachyos')
    return path


def entry(db,pkg,version):
    data=run('/usr/bin/bsdtar','-xOf',str(db),pkg+'-'+version+'/desc').decode()
    fields=dict(item.split('\n',1) for item in data.strip().split('\n\n') if '\n' in item)
    require(fields.get('%NAME%')==pkg and fields.get('%VERSION%')==version,'Versión exacta no disponible.')
    return fields


def verify_package(f,folder,pkg,version,archive,sig,member):
    try:
        signature(archive,sig,'cachyos')
    except ValueError:
        if pkg!='pacman':
            raise
        signature(archive,sig,'archlinux')
    require(f.query('/usr/bin/pacman','-Qp',str(archive))==pkg+' '+version,'Paquete de otra versión.')
    data=run('/usr/bin/bsdtar','-xOf',str(archive),member)
    require(0<len(data)<=LIMIT,'Plantilla no válida.')
    return data


def trusted_file(path):
    st=path.lstat()
    require(stat.S_ISREG(st.st_mode) and st.st_uid==0 and not st.st_mode&0o022,
            'Copia en caché no segura.')


def template(f,folder,pkg,version,member,old=False):
    require(re.fullmatch(r'[A-Za-z0-9._+~:-]+',version),'Versión no admitida.')
    filename=pkg+'-'+version.split(':')[-1]+('-x86_64' if pkg=='pacman' else '-any')+'.pkg.tar.zst'
    archive=CACHE/filename
    sig=CACHE/(filename+'.sig')
    os.close(f.secure_dir(CACHE))
    if archive.exists():
        trusted_file(archive)
        if sig.exists():
            trusted_file(sig)
            return verify_package(f,folder,pkg,version,archive,sig,member)
    reason='Falta '+filename+' con firma oficial. Comprueba la conexión y vuelve a comprobar.'
    require(not old,reason)
    try:
        try:
            db=database(folder,ROOT.rstrip('/'),'cachyos')
            meta=entry(db,pkg,version)
        except (ValueError,OSError,sp.SubprocessError):
            # Only use the local Arch index to locate a detached signature.
            require(pkg=='pacman' and archive.exists(),reason)
            meta=entry(Path('/var/lib/pacman/sync/core.db'),pkg,version)
        require(meta['%FILENAME%']==filename,reason)
        if not archive.exists():
            archive=folder/filename
            download(ROOT+filename,archive)
        require(hashlib.sha256(archive.read_bytes()).hexdigest()==meta['%SHA256SUM%'],reason)
        sig=folder/(filename+'.sig')
        sig.write_bytes(base64.b64decode(meta['%PGPSIG%'],validate=True))
    except (KeyError,OSError,ValueError,sp.SubprocessError) as exc:
        raise ValueError(reason) from exc
    return verify_package(f,folder,pkg,version,archive,sig,member)


def previous(f,folder,pkg,version,member):
    try:
        with open('/var/log/pacman.log','rb') as stream:
            stream.seek(max(0,os.fstat(stream.fileno()).st_size-4*LIMIT))
            log=stream.read().decode(errors='replace')
        events=re.findall(r'\[ALPM\] (installed|upgraded|downgraded|removed) '+re.escape(pkg)+r' \(([^)]*)\)',log)
        for action,change in reversed(events):
            if action!='upgraded':
                return None
            old,new=change.split(' -> ')
            if new==version and old!=new:
                return template(f,folder,pkg,old,member,True)
            if new!=version:
                return None
    except (OSError,ValueError,sp.SubprocessError):
        pass
    return None


def mirrors(f,current,vendor,base,probe):
    active,blocked=f.parse(current)
    available,disabled=f.parse(vendor)
    require(available,'La plantilla oficial no tiene servidores activos.')
    retired=disabled-set(available)
    if base:
        retired |= set(f.parse(base)[0])-set(available)
    available=[u for u in available if u.startswith('https://') and u not in blocked]
    candidates=[u for u in active if u in available]+[u for u in available if u not in active]
    require(candidates,'No hay alternativas HTTPS autorizadas por tu configuración.')
    limit=time.monotonic()+35
    selected=None
    for url in candidates[:6]:
        if time.monotonic()>=limit:
            break
        if probe(url):
            if time.monotonic()<limit:
                selected=url
            break
    require(selected is not None,'Sin conexión a un servidor oficial verificado. Revisa la red y vuelve a comprobar.')
    lines=[]
    for line in current.decode().splitlines(keepends=True):
        match=f.DIRECTIVE.fullmatch(line.strip())
        if match and not match['comment'] and match['url'] in retired:
            line='# '+line
        lines.append(line)
    result=''.join(lines)
    if selected not in active:
        result=result.rstrip('\n')+'\nServer = '+selected+'\n'
    return result.encode()


def options(data):
    opts={}
    section=''
    for line in data.decode().splitlines():
        line=line.strip()
        if line.startswith('['):
            section=line
        if not line or section!='[options]' or line.startswith(('#','[')):
            continue
        key=line.partition('=')[0].strip()
        opts.setdefault(key,[]).append(line)
    return opts


def pacman(current,vendor,base):
    # Only import disk-space checks and vendor parallelism. Never touch
    # signatures, repos, includes, download users or local custom values.
    local,up,old=map(options,(current,vendor,base or b''))
    result=current
    for key in ('CheckSpace','ParallelDownloads'):
        lines=up.get(key,[])
        if len(lines)!=1 or not re.fullmatch(r'CheckSpace|ParallelDownloads\s*=\s*[1-9]',lines[0]):
            continue
        if re.search(rb'(?m)^\s*#+\s*'+key.encode()+rb'\b',current):
            continue
        if key not in local and key not in old:
            result=result.replace(b'[options]\n',b'[options]\n'+lines[0].encode()+b'\n',1)
        elif base and old.get(key)==local.get(key) and len(local.get(key,[]))==1:
            result=re.sub(rb'(?m)^'+re.escape(local[key][0].encode())+rb'$',lines[0].encode(),result,count=1)
    return result


def prepare(mod,name,pair,folder):
    f=mod['files']
    current,_,incoming,_,_=pair
    pkg='pacman' if name=='pacman.conf' else f.OWNERS[name]
    member='etc/pacman.conf' if pkg=='pacman' else 'etc/pacman.d/'+name
    version=f.query('/usr/bin/pacman','-Q',pkg).split()[1]
    require(template(f,folder,pkg,version,member)==incoming,
            'La propuesta difiere del paquete oficial instalado. Conserva tus ajustes y revisa el origen.')
    base=previous(f,folder,pkg,version,member)
    if pkg=='pacman':
        candidate=pacman(current,incoming,base)
    else:
        repo=TARGETS[name]
        def probe(url):
            try:
                address=url.replace('$arch','x86_64').replace('$repo',repo)
                database(folder,address.rstrip('/'),repo)
                return True
            except (ValueError,OSError,sp.SubprocessError):
                return False
        candidate=mirrors(f,current,incoming,base,probe)
    require(candidate!=current and len(candidate)<=LIMIT,'Sin cambio seguro. Conserva tus ajustes o aplaza.')
    return pkg,version,candidate


def validation(mod,name,candidate,folder):
    validate=mod['validate_pacman']
    before=validate(CONF)
    test=folder/'pacman.conf'
    if name=='pacman.conf':
        test.write_bytes(candidate)
    else:
        path='/etc/pacman.d/'+name
        replacement=folder/name
        replacement.write_bytes(candidate)
        text=CONF.read_text()
        test.write_text(re.sub(r'(?m)^(\s*Include\s*=\s*)'+re.escape(path)+r'\s*$',
                               lambda m:m[1]+str(replacement),text))
    after=validate(test)
    ignored=('CheckSpace','ParallelDownloads') if name=='pacman.conf' else ('Server',)
    def policy(output):
        return [s for s in output.splitlines() if s.split('=',1)[0].strip() not in ignored]
    require(after[1]==before[1] and policy(before[0])==policy(after[0]),
            'Cambiaría la política de Pacman. Se mantienen tus archivos.')
    return after


def commit(mod,fd,name,pair,plan,folder,check):
    f=mod['files']
    current,st,incoming,new,_=pair
    pkg,version,candidate=plan
    require(f.query('/usr/bin/pacman','-Q',pkg)==pkg+' '+version,'Cambió el paquete. Vuelve a comprobar.')
    if pkg=='pacman':
        ok=mod['proposal_is_package_version'](incoming)
    else:
        ok=f.backup_md5('/var/lib/pacman',name)==hashlib.md5(incoming,usedforsecurity=False).hexdigest()
    require(ok,'La propuesta no coincide con el respaldo del paquete instalado.')
    expected=validation(mod,name,candidate,folder)
    with mod['archive_dir']() as archive:
        for suffix,data in (('.anterior',current),('.pacnew',incoming)):
            copy=f.save_copy(archive,name+suffix,data)
            require(f.read_file(archive,copy)[0]==data,'Copia no verificada.')
    check()
    def write(data,guard):
        f.write_atomic(fd,name,data,stat.S_IMODE(st.st_mode),st.st_uid,st.st_gid,replace=True,guard=guard)
    try:
        write(candidate,lambda:mod['guard'](fd,name,st,new))
        data,updated=f.read_file(fd,name)
        require(data==candidate and mod['validate_pacman'](CONF)==expected,'Resultado inesperado de Pacman.')
        check()
        require(mod['guard'](fd,name,updated,new),'Los archivos cambiaron durante la reparación.')
        os.unlink(name+'.pacnew',dir_fd=fd)
    except BaseException:
        data,observed=f.read_file(fd,name)
        if data==candidate:
            write(current,lambda:f.unchanged(fd,name,observed))
        raise
    os.fsync(fd)
