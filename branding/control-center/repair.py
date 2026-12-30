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


def signature(path,sig,ring,*,timestamp=False,strict=False):
    try:
        key=Path('/usr/share/pacman/keyrings')/(ring+'.gpg')
        if strict or timestamp:
            parent=key.parent.lstat()
            require(stat.S_ISDIR(parent.st_mode) and parent.st_uid==0 and not parent.st_mode&0o022,'Llavero oficial no seguro.')
            trusted_file(key)
        with tempfile.TemporaryDirectory() as tmp:
            if key.read_bytes().startswith(b'-----BEGIN PGP'):
                plain=Path(tmp)/'vendor.gpg'
                run('/usr/bin/gpg','--no-options','--homedir',tmp,'--batch','--dearmor',
                    '--output',str(plain),str(key))
                key=plain
            status=run('/usr/bin/gpgv','--status-fd','1','--homedir',tmp,'--keyring',str(key),str(sig),str(path))
        run('/usr/bin/pacman-key','--verify',str(sig),str(path))
        if timestamp:
            stamps=[int(line.split()[4]) for line in status.decode().splitlines() if line.startswith('[GNUPG:] VALIDSIG ')]
            require(len(stamps)==1 and 0<stamps[0]<=time.time()+300,'Fecha de firma no válida.')
            return stamps[0]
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

# Standalone fallback repair. Only a sole known CDN can opt into this action;
# ranked, private, customized, or pending configurations are never rewritten.
FALLBACK_HOSTS = ('download.cachyos.org','mirror.cachyos.org')
CDN_HOST = 'cdn77.cachyos.org'
FALLBACK_ARCH = {'cachyos-mirrorlist':'$arch','cachyos-v3-mirrorlist':'$arch_v3',
                 'cachyos-v4-mirrorlist':'$arch_v4'}


def mirror_url(host,arch):
    return 'https://'+host+'/repo/'+arch+'/$repo'


def fallback_repos(name):
    suffix={'$arch':'','$arch_v3':'-v3','$arch_v4':'-v4'}[FALLBACK_ARCH[name]]
    return {'cachyos'+suffix,'cachyos-core'+suffix,'cachyos-extra'+suffix}


def fallback_policy(f,name,current,allow_commented=False):
    arch=FALLBACK_ARCH[name]
    active,disabled=f.parse(current)
    require(active==[mirror_url(CDN_HOST,arch)],
            'La lista tiene preferencias o servidores distintos. No se modificarán.')
    # Reject duplicate active lines too, rather than relying on parser de-duplication.
    require(sum(bool(m and not m['comment']) for m in
                (f.DIRECTIVE.fullmatch(line) for line in current.decode().splitlines()))==1,
            'La lista contiene servidores repetidos. No se modificará.')
    canonical=mirror_url('mirror.cachyos.org',arch)
    if allow_commented:
        require(canonical in disabled,'No hay un servidor oficial comentado que habilitar.')
        return [canonical]
    choices=[mirror_url(host,arch) for host in FALLBACK_HOSTS if mirror_url(host,arch) not in disabled]
    require(choices,'Todas las alternativas oficiales están desactivadas por tu configuración.')
    return choices


def mirror_candidate(current,choice):
    prefix=current if current.endswith(b'\n') else current+b'\n'
    data=prefix+b'\n# Alternativa oficial verificada por AyusOS\nServer = '+choice.encode()+b'\n'
    require(len(data)<=LIMIT,'Lista resultante demasiado grande.')
    return data


def effective_fallback(name,config,main,choice):
    """Return exact expected effective pacman-conf output and targeted repos."""
    include='/etc/pacman.d/'+name
    section=None
    used=[]
    for line in main.decode().splitlines():
        match=re.fullmatch(r'\s*\[([^]]+)\]\s*',line)
        if match:
            section=match[1]
        if line.strip().startswith('#'):
            continue
        if include in line:
            require(re.fullmatch(r'\s*Include\s*=\s*'+re.escape(include)+r'\s*',line)
                    and section in fallback_repos(name) and section not in used,
                    'Inclusión personalizada. No se modificarán los servidores.')
            used.append(section)
    require(used,'No hay repositorios activos con esta lista.')
    arch=FALLBACK_ARCH[name].replace('$arch','x86_64')
    section=None
    expected=[]
    found=[]
    primary=mirror_url(CDN_HOST,FALLBACK_ARCH[name]).replace(FALLBACK_ARCH[name],arch)
    alternative=choice.replace(FALLBACK_ARCH[name],arch)
    for line in config[0].splitlines(keepends=True):
        match=re.fullmatch(r'\[([^]]+)\]\s*',line)
        if match:
            section=match[1]
        expected.append(line)
        if section not in used:
            continue
        if re.match(r'^\s*(Server|CacheServer)\s*=',line):
            require(section not in found and line.strip()=='Server = '+primary.replace('$repo',section),
                    'El repositorio usa servidores o cachés personalizados.')
            expected.append('Server = '+alternative.replace('$repo',section)+'\n')
            found.append(section)
    require(set(found)==set(used),'No se reconocen los repositorios activos.')
    return [''.join(expected),config[1]],used


def no_pending(fd,name):
    try:
        os.stat(name+'.pacnew',dir_fd=fd,follow_symlinks=False)
    except FileNotFoundError:
        return True
    return False


def fallback_snapshot(mod,fd,name,allow_commented=False):
    f=mod['files']
    require(name in FALLBACK_ARCH and no_pending(fd,name),'Hay una configuración pendiente; revísala primero.')
    require(f.query('/usr/bin/pacman','-Qoq','/etc/pacman.d/'+name)==name,
            'La lista no pertenece al paquete oficial instalado.')
    current,st=f.read_file(fd,name)
    etc=f.secure_dir(CONF.parent)
    try:
        main,mst=f.read_file(etc,CONF.name)
    finally:
        os.close(etc)
    config=mod['validate_pacman'](CONF)
    choices=fallback_policy(f,name,current,allow_commented)
    effective_fallback(name,config,main,choices[0])
    h=hashlib.sha256()
    for value in (repr(f.identity(st)).encode(),current,repr(f.identity(mst)).encode(),main,
                  config[0].encode(),config[1].encode(),str(allow_commented).encode(),*map(str.encode,choices)):
        h.update(len(value).to_bytes(8,'big')); h.update(value)
    return current,st,main,config,choices,h.hexdigest()


def fallback_preview(mod):
    require(not Path('/run/archiso/bootmnt').exists(),'La reparación se aplica únicamente en un sistema instalado.')
    f=mod['files']; rows=[]
    fd=f.secure_dir(Path('/etc/pacman.d'))
    try:
        for name in FALLBACK_ARCH:
            for allow_commented in (False,True):
                try:
                    current,st,main,config,choices,token=fallback_snapshot(mod,fd,name,allow_commented)
                except (OSError,ValueError,sp.SubprocessError):
                    continue
                if allow_commented:
                    detail='Se habilitará explícitamente este servidor oficial comentado, únicamente si supera las verificaciones:\n'+choices[0]+'\nEl comentario original se conserva.'
                    note='Esta opción activa un servidor oficial que estaba comentado en la configuración. Selecciónala solo si deseas habilitarlo. No se modificarán otras preferencias ni se instalarán paquetes.'
                else:
                    detail='Se conserva la lista actual y su orden. Se añadirá una alternativa oficial de las siguientes, solo si se verifica:\n'+'\n'.join(choices)
                    note='Se verificará un índice oficial firmado y un paquete firmado de cada repositorio activo. Se guardará una copia. No se instalará nada ni se cambiarán las claves. Después vuelve a comprobar las actualizaciones.'
                rows.append(dict(path='/etc/pacman.d/'+name,name=name,token=token,repair=True,fallback=True,commented=allow_commented,detail=detail,note=note))
    finally:
        os.close(fd)
    return rows


def validate_index_time(db,sig,repo):
    stamp=signature(db,sig,'cachyos',timestamp=True)
    require(time.time()-7*86400<=stamp,'El índice oficial está desactualizado.')
    previous=Path('/var/lib/pacman/sync')/(repo+'.db')
    prior_sig=previous.with_suffix('.db.sig')
    # Where the local index is independently signed, don't select an older
    # mirror. Missing legacy signatures don't count as trusted freshness.
    if previous.exists() and prior_sig.exists():
        trusted_file(previous); trusted_file(prior_sig)
        earlier=signature(previous,prior_sig,'cachyos',timestamp=True)
        require(stamp>=earlier,'La alternativa tiene un índice anterior al ya verificado.')


def probe_signed_sample(folder,url,repo,deadline):
    require(time.monotonic()<deadline,'Tiempo de verificación agotado.')
    db=folder/(repo+'.db'); dbsig=folder/(repo+'.db.sig')
    download(url+'/'+db.name,db); download(url+'/'+dbsig.name,dbsig)
    validate_index_time(db,dbsig,repo)
    listings=run('/usr/bin/bsdtar','-tf',str(db),timeout=10).decode().splitlines()
    # Choose one small, signed package from this same signed index, not from
    # an unrelated mirror or unauthenticated listing. No extraction to disk.
    for member in [p for p in listings if re.fullmatch(r'[A-Za-z0-9._+~:-]+/desc',p)][:80]:
        require(time.monotonic()<deadline,'Tiempo de verificación agotado.')
        raw=run('/usr/bin/bsdtar','-xOf',str(db),member,timeout=5).decode()
        fields=dict(item.split('\n',1) for item in raw.strip().split('\n\n') if '\n' in item)
        filename=fields.get('%FILENAME%','')
        size=fields.get('%CSIZE%','')
        digest=fields.get('%SHA256SUM%','')
        if not (re.fullmatch(r'[A-Za-z0-9._+~:-]+\.pkg\.tar\.zst',filename) and size.isdecimal()
                and 0<int(size)<=LIMIT and re.fullmatch(r'[a-f0-9]{64}',digest) and fields.get('%PGPSIG%')):
            continue
        package=folder/filename; sig=folder/(filename+'.sig')
        download(url+'/'+filename,package)
        download(url+'/'+filename+'.sig',sig)
        require(package.stat().st_size==int(size) and hashlib.sha256(package.read_bytes()).hexdigest()==digest,
                'El paquete no coincide con su índice verificado.')
        signature(package,sig,'cachyos',strict=True)
        require(time.monotonic()<deadline,'Tiempo de verificación agotado.')
        return
    raise ValueError('No se encontró un paquete pequeño verificable.')


def select_fallback(name,main,config,choices,folder):
    deadline=time.monotonic()+80
    for choice in choices:
        if time.monotonic()>=deadline:
            break
        expected,repos=effective_fallback(name,config,main,choice)
        try:
            for repo in repos:
                arch=FALLBACK_ARCH[name]
                url=choice.replace(arch,arch.replace('$arch','x86_64')).replace('$repo',repo)
                probe_signed_sample(folder,url,repo,deadline)
            return choice,expected
        except (OSError,ValueError,sp.SubprocessError):
            continue
    raise ValueError('No se pudo verificar ninguna alternativa oficial. No se han cambiado los servidores. Espera y vuelve a comprobar.')


def fallback_apply(mod,fd,name,token,maintenance,restart,allow_commented=False):
    f=mod['files']
    current,st,main,config,choices,observed=fallback_snapshot(mod,fd,name,allow_commented)
    require(observed==token,'La configuración cambió. Vuelve a comprobar.')
    with tempfile.TemporaryDirectory() as tmp:
        folder=Path(tmp)
        choice,expected=select_fallback(name,main,config,choices,folder)
        candidate=mirror_candidate(current,choice)
        replacement=folder/name; replacement.write_bytes(candidate)
        test=folder/'pacman.conf'
        test.write_text(re.sub(r'(?m)^(\s*Include\s*=\s*)'+re.escape('/etc/pacman.d/'+name)+r'[ \t]*$',
                               lambda m:m[1]+str(replacement),main.decode()))
        require(mod['validate_pacman'](test)==expected,'Cambiaría otra configuración. No se ha modificado ningún archivo.')
        restart['idle']()
        with maintenance['transaction']() as lock:
            def check():
                maintenance['check_lock'](lock)
                return fallback_snapshot(mod,fd,name,allow_commented)[-1]==token
            require(check(),'La configuración cambió. Vuelve a comprobar.')
            with mod['archive_dir']() as archive:
                copy=f.save_copy(archive,name+'.anterior',current)
                require(f.read_file(archive,copy)[0]==current,'Copia de respaldo no verificada.')
            def write(data,guard):
                f.write_atomic(fd,name,data,stat.S_IMODE(st.st_mode),st.st_uid,st.st_gid,replace=True,guard=guard)
            updated=None
            try:
                write(candidate,check)
                data,updated=f.read_file(fd,name)
                maintenance['check_lock'](lock)
                require(data==candidate and no_pending(fd,name) and mod['validate_pacman'](CONF)==expected,
                        'Resultado inesperado de Pacman. Se restaurará la copia.')
            except BaseException:
                data,end=f.read_file(fd,name)
                if data==candidate and (updated is None or f.identity(end)==f.identity(updated)):
                    write(current,lambda:f.unchanged(fd,name,end))
                raise
            return choice
