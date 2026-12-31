#!/usr/bin/env python3
"""Build a narrow candidate patch from exact previously published DEB sources."""
from pathlib import Path
import hashlib,sys,subprocess
osdeb,ccdeb,out=map(Path,sys.argv[1:])
assert hashlib.sha256(osdeb.read_bytes()).hexdigest()=='2a36f9585c48357f3b98843694f6abde1876f56597ce2fc1a26e48f455bf585d'
assert hashlib.sha256(ccdeb.read_bytes()).hexdigest()=='4bf0e348091da00e4bb860520a3bf28a70507737fbda92deab6028286d9550a7'
def content(deb,name):
 p=subprocess.Popen(['dpkg-deb','--fsys-tarfile',str(deb)],stdout=subprocess.PIPE)
 r=subprocess.run(['tar','-xOf','-',name],stdin=p.stdout,check=True,capture_output=True)
 p.stdout.close(); assert p.wait()==0; return r.stdout.decode()
def replace(s,before,after):
 assert s.count(before)==1, before
 return s.replace(before,after)
up=content(osdeb,'./usr/lib/ayusos/actualizar')
prefix='./usr/lib/aio-debian-gui/extensions/ayusos/aio_core/'
notifier=content(ccdeb,prefix+'ayusos_notify.py')
archive=content(ccdeb,prefix+'ayusos_archive.py')
update=content(ccdeb,prefix+'ayusos_update.py')
# OS updater: only change exact trust profile and origin of candidate; preserve
# Btrfs, shared lock, APT checks/simulation/explicit consent/Timeshift.
up_new=replace(up,'import apt_pkg\n','import apt_pkg\nfrom ayusos_archive_profile import get_profile, trusted_version\n')
start='    sources = Path("/etc/apt/sources.list.d/ayusos.sources")\n'
end='    if (not Path("/boot/grub/grub.cfg").is_file()'
i=up_new.index(start);j=up_new.index(end,i)
up_new=up_new[:i]+'''    try:
        profile = get_profile()
    except (OSError, ValueError) as error:
        sys.exit(f"Canal oficial no válido: {error}")
'''+up_new[j:]
up_new=replace(up_new,'''            origins = [origin for origin in version.origins if origin.archive != "now"]
            if (apt_pkg.version_compare(version.version, installed) > 0 and origins
                    and all(origin.trusted and origin.origin == "AyusOS" for origin in origins)):
''','''            if (apt_pkg.version_compare(version.version, installed) > 0
                    and trusted_version(version, profile)):
''')
up_new=replace(up_new,'        subprocess.run([*APT, "update"], check=True)\n','        profile = get_profile()  # revalidate under common maintenance lock\n        subprocess.run([*APT, "update"], check=True)\n')
# Notifier: preserve exact holds, candidate logic, notification semantics; use
# identical shared profile source bundled privately in CC (no file conflict).
# Lazy import permits CC to exist on systems without the OS bridge.
n_start='    if not (ayusos_update.AYUSOS_REPO_SOURCES.is_file()'
n_end='    cache = apt.Cache()\n'
i=notifier.index(n_start);j=notifier.index(n_end,i)
not_new=notifier[:i]+'''    import apt
    import apt_pkg
    from .ayusos_archive_profile import get_profile, trusted_version
    try:
        profile = get_profile()
    except (OSError, ValueError) as error:
        raise RuntimeError(f"No está disponible el canal firmado de AyusOS: {error}") from error
'''+notifier[j:]
not_new=replace(not_new,'''        origins = [origin for origin in version.origins if origin.archive != "now"]
        if not origins or not all(o.trusted and o.origin == "AyusOS" for o in origins):
            continue
        urls = list(version.uris)
        if urls and all(url.startswith(ayusos_archive.NEW_URI) for url in urls):
''','''        if trusted_version(version, profile):
''')
# CC existing legacy migration postinst: v4 recognized and returned unchanged;
# old v3 migration not executed for a confirmed valid v4. No automatic migration to v4.
arc_new=replace(archive,'    previous = source.read_bytes()\n','''    previous = source.read_bytes()
    try:
        from .ayusos_archive_profile import get_profile, V4
    except ImportError:
        pass  # CC remains installable before the OS bridge.
    else:
        try:
            if get_profile(root) == V4:
                return False
        except (OSError, ValueError):
            pass  # Existing strict legacy parser rejects custom/malformed v4.
''')
# Other CC update path (check_updates) and direct update check, same trust pair;
# preserve prior install/confirm logic but do not allow arbitrary origin.
upd_new=replace(update,'    if not AYUSOS_REPO_SOURCES.is_file():\n        raise RuntimeError("No está configurado el repositorio de AyusOS.")\n','''    from .ayusos_archive_profile import get_profile, trusted_version
    try:
        profile = get_profile()
    except (OSError, ValueError) as error:
        raise RuntimeError(f"Canal oficial no válido: {error}") from error
''')
upd_new=replace(upd_new,'''        origins = [origin for origin in version.origins if origin.archive != "now"]
        if origins and all(origin.trusted and origin.origin == "AyusOS" for origin in origins):
''','''        if trusted_version(version, profile):
''')
upd_new=replace(upd_new,'''    if not AYUSOS_KEYRING.exists():
        return False, "Falta llave de verificación del repositorio AyusOS"
    if not AYUSOS_REPO_SOURCES.exists():
        return False, "Falta configuración del repositorio AyusOS"
''','''    from .ayusos_archive_profile import get_profile
    try:
        get_profile()
    except (OSError, ValueError) as error:
        return False, f"Canal oficial no válido: {error}"
''')
# Only candidate source files, exact before/after. New source does not install
# automatically, is not a real bridge package, has no keys/credentials.
for name,old,new in [('actualizar',up,up_new),('ayusos_notify.py',notifier,not_new),('ayusos_archive.py',archive,arc_new),('ayusos_update.py',update,upd_new)]:
 for directory,source in [('before',old),('after',new)]:
  p=out/directory/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(source)
  compile(source,name,'exec')
print('EXACT_CURRENT_OS_CC_BRIDGE_PATCHES_COMPILE_PASS')
