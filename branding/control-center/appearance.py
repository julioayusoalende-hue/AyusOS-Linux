#!/usr/bin/python3 -I
"""Restauración de Plasma en la sesión del usuario, sin privilegios."""
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess as sp
import sys
import tempfile
import time

BASE = Path(__file__).resolve().parent
CFG = Path(os.environ.get('XDG_CONFIG_HOME') or Path.home()/'.config')
STATE = Path(os.environ.get('XDG_STATE_HOME') or Path.home()/'.local/state')/'ayusos/appearance'
THEME = 'org.ayusos.rolling.desktop'
COLORS = Path('/usr/share/color-schemes/AyusOSRolling.colors')
PANEL = Path('/usr/share/ayusos/plasma-panel.ini')
IMAGE = Path('/usr/local/share/wallpapers/org.ayusos.wallpaper.quietud-de-jade')
LAYOUT = 'plasma-org.kde.plasma.desktop-appletsrc'
SHELL = 'plasmashellrc'
UNIT = 'plasma-plasmashell.service'
OPTIONS = {'theme','panel','wallpaper'}
# El formato de diez campos conserva el peso normal en Qt 5 y Qt 6.
FONT = "Noto Sans,11,-1,5,50,0,0,0,0,0"
STYLE = {
    'kdeglobals': {
        'General':dict(font=FONT,menuFont=FONT,toolBarFont=FONT,smallestReadableFont=FONT,
                       fixed=FONT.replace('Sans','Sans Mono'),ColorScheme='AyusOSRolling',AccentColor='25,181,121'),
        'KDE':dict(LookAndFeelPackage=THEME,widgetStyle='Breeze'),
        'Icons':dict(Theme='AyusOS'),'WM':dict(activeFont=FONT)},
    'kwinrc':{'Plugins':dict(magiclampEnabled='true',squashEnabled='false'),
              'org.kde.kdecoration2':dict(library='org.kde.breeze',theme='Breeze',BorderSizeAuto='true')},
    'breezerc':{'Common':dict(ShadowColor='23,133,91',ShadowSize='ShadowMedium',
                              ShadowStrength='255',OutlineEnabled='true')},
    'kcminputrc':{'Mouse':dict(cursorTheme='capitaine')},
    'plasmarc':{'Theme':dict(name='default')},
}

def sections(text):
    result={'':[]}
    section=''
    for line in text.splitlines():
        if line.startswith('[') and line.endswith(']'):
            section=line[1:-1]
            if section in result:
                raise ValueError('Grupo duplicado en la configuración de Plasma.')
            result[section]=[]
        else:
            result[section].append(line)
    return result

def render(groups):
    return ''.join(('['+s+']\n' if s else '')+''.join(x+'\n' for x in lines)
                   for s,lines in groups.items())

def values(lines):
    return dict(x.split('=',1) for x in lines if '=' in x and not x.startswith('#'))

def put(groups,section,entries):
    old=groups.get(section,[])
    groups[section]=[x for x in old if x.split('=',1)[0] not in entries]+[
        k+'='+v for k,v in entries.items() if v is not None]

def style(name,groups,scheme,previous=None):
    if name=='kdeglobals':
        for section in list(groups):
            if section.startswith(('Colors:','ColorEffects:')):
                del groups[section]
        for section,lines in (scheme if previous is None else previous).items():
            if section.startswith(('Colors:','ColorEffects:')):
                groups[section]=lines
    for section,settings in STYLE[name].items():
        target=dict(settings)
        if name=='kdeglobals' and section in ('WM','KDE'):
            target.update(values(scheme.get(section,[])))
        if previous is not None:
            saved=values(previous.get(section,[]))
            target={key:saved.get(key) for key in target}
        put(groups,section,target)

def plugin(groups,section):
    return values(groups[section]).get('plugin','')

def panels(groups):
    ids={s.split('][')[1] for s in groups if re.fullmatch(r'Containments\]\[\d+',s)
         and plugin(groups,s)=='org.kde.panel'}
    for s,lines in groups.items():
        parts=s.split('][')
        if len(parts)>2 and parts[0]=='Containments' and parts[1] in ids:
            ref=values(lines).get('SystrayContainmentId','')
            if ref.isdigit() and plugin_safe(groups,ref)=='org.kde.plasma.private.systemtray':
                ids.add(ref)
    return ids

def plugin_safe(groups,number):
    return values(groups.get('Containments]['+number,[])).get('plugin')

def ids_in(groups):
    return {int(n) for s in groups for n in re.findall(r'(?:Containments|Applets)\]\[(\d+)',s)}

def panel_sections(groups):
    ids=panels(groups)
    return {s:lines for s,lines in groups.items()
            if s.startswith('Containments][') and s.split('][')[1] in ids}

def relocate(groups,offset):
    """Desplaza también los applets anidados de la bandeja de Plasma 6."""
    def shift(match):
        return match[1]+str(int(match[2])+offset)
    result={}
    for section,lines in groups.items():
        dest=re.sub(r'((?:Containments|Applets)\]\[|^PlasmaViews\]\[Panel )(\d+)',shift,section)
        result[dest]=[re.sub(r'(^|;|=)(\d+)',shift,line)
                      if line.startswith(('AppletOrder=','SystrayContainmentId=')) else line for line in lines]
    return result

def replace_panel(layout,shell,old=None):
    for s in panel_sections(layout):
        del layout[s]
    for s in list(shell):
        if s.startswith('PlasmaViews][Panel '):
            del shell[s]
    if old is not None:
        restored=panel_sections(old[LAYOUT])
        views={s:v for s,v in old[SHELL].items() if s.startswith('PlasmaViews][Panel ')}
        taken=ids_in(layout)
        if taken & ids_in(restored):
            offset=max(taken)
            restored=relocate(restored,offset)
            views=relocate(views,offset)
            if taken & ids_in(restored):
                raise ValueError('No se pudieron reasignar los identificadores del panel.')
        layout.update(restored)
        shell.update(views)
        return
    template=sections((BASE/'profile.ini').read_text())
    source=PANEL if PANEL.is_file() else BASE/'launchers.ini'
    settings=values(sections(source.read_text())['Panel'])
    launch=settings['Launchers']
    if not launch.startswith('applications:'):
        raise ValueError('No se ha encontrado la lista de aplicaciones del panel.')
    # Los identificadores de los widgets deben ser únicos entre todos los escritorios.
    offset=max(ids_in(layout),default=0)
    layout.update(relocate(panel_sections(template),offset))
    panel='Containments]['+str(offset+23)
    put(layout,panel+'][Applets]['+str(offset+26)+'][Configuration][General',dict(launchers=launch))
    put(layout,panel+'][Applets]['+str(offset+38)+'][Configuration][Appearance',
        dict(dateDisplayFormat=settings.get('ClockDateDisplayFormat','BelowTime')))
    view='PlasmaViews][Panel '+str(offset+23)
    shell[view]=['floating=1']
    shell[view+'][Defaults']=['thickness=44']

def wallpaper(layout,previous=None):
    desktops=[s for s in layout if re.fullmatch(r'Containments\]\[\d+',s)
              and plugin(layout,s) in ('org.kde.plasma.folder','org.kde.desktopcontainment','org.kde.plasma.desktopcontainment')]
    if not desktops:
        raise ValueError('No se encontró un escritorio compatible.')
    for s in desktops:
        if previous is not None and s not in previous:
            continue
        target=s+'][Wallpaper][org.kde.image][General'
        if previous is None:
            put(layout,s,dict(wallpaperplugin='org.kde.image'))
            put(layout,target,dict(Image=IMAGE.as_uri(),PreviewImage=IMAGE.as_uri(),FillMode='2'))
        else:
            put(layout,s,dict(wallpaperplugin=values(previous[s]).get('wallpaperplugin')))
            saved=values(previous.get(target,[]))
            put(layout,target,{k:saved.get(k) for k in ('Image','PreviewImage','FillMode')})

def names(parts):
    if not parts or not parts<=OPTIONS:
        raise ValueError('Selecciona al menos un apartado.')
    return (set(STYLE) if 'theme' in parts else set()) | ({LAYOUT} if parts & {'wallpaper','panel'} else set()) | ({SHELL} if 'panel' in parts else set())

def prepare(parts,current,saved=None):
    data={n:sections(t or '') for n,t in current.items()}
    old={n:sections(t or '') for n,t in saved.items()} if saved is not None else None
    if 'theme' in parts:
        scheme=sections(COLORS.read_text())
        if 'Colors:Window' not in scheme:
            raise ValueError('El esquema de color está incompleto.')
        for name in STYLE:
            style(name,data[name],scheme,None if old is None else old[name])
    if 'panel' in parts:
        replace_panel(data[LAYOUT],data[SHELL],old)
    if 'wallpaper' in parts:
        wallpaper(data[LAYOUT],None if old is None else old[LAYOUT])
    return {name:render(groups) for name,groups in data.items()}

def write(path,text):
    if path.is_symlink():
        raise ValueError('Se ha omitido un enlace simbólico en '+path.name)
    if text is None:
        path.unlink(missing_ok=True)
        return
    with tempfile.NamedTemporaryFile(mode='w',dir=path.parent,delete=False) as t:
        temp=Path(t.name)
        try:
            t.write(text)
            t.flush()
            os.fsync(t.fileno())
            os.replace(temp,path)
        finally:
            temp.unlink(missing_ok=True)

def service(op):
    sp.run(['/usr/bin/systemctl','--user',op,UNIT],check=True,capture_output=True,timeout=55)

def read_current(parts):
    data={}
    for name in names(parts):
        path=CFG/name
        if path.is_symlink() or (path.exists() and not path.is_file()):
            raise ValueError('Configuración enlazada o no estándar en '+name)
        data[name]=path.read_text() if path.exists() else None
    return data

def apply(parts,previous=None):
    service('is-active')
    prepare(parts,read_current(parts),previous)
    before={}
    written=[]
    try:
        service('stop')
        before=read_current(parts)
        after=prepare(parts,before,previous)
        backup=STATE/('plasma-'+str(time.time_ns())+'.json')
        write(backup,json.dumps(dict(parts=sorted(parts),files=before)))
        for n,text in after.items():
            write(CFG/n,text)
            written.append(n)
        service('start')
        write(STATE/'last',backup.name)
    except Exception:
        try:
            for n in written:
                write(CFG/n,before[n])
        finally:
            service('start')
        raise
    if 'theme' in parts:
        try:
            sp.run(['/usr/bin/qdbus6','org.kde.KWin','/KWin','org.kde.KWin.reconfigure'],timeout=5,capture_output=True)
        except (OSError,sp.TimeoutExpired):
            pass
    return str(backup)

def missing():
    files=[COLORS, IMAGE/'metadata.json', IMAGE/'contents/images/3840x2160.jpg',
           IMAGE/'contents/images_dark/3840x2160.jpg', Path('/usr/share/plasma/look-and-feel')/THEME/'metadata.json',
           Path('/usr/local/share/icons/AyusOS/index.theme')]
    return [p.name for p in files if not p.is_file()]

def latest():
    pointer=STATE/'last'
    if not pointer.is_file():
        return None
    name=pointer.read_text()
    if not re.fullmatch(r'plasma-\d+\.json',name):
        raise ValueError('Nombre de copia incorrecto.')
    return STATE/name

def execute(args):
    if not os.getuid() or not CFG.is_absolute() or not STATE.is_absolute():
        raise ValueError('Abre Control Center desde tu cuenta de Plasma.')
    absent=missing()
    note='Elige qué quieres recuperar.' if not absent else 'Faltan recursos de AyusOS · '+', '.join(absent)
    if args!=['status']:
        STATE.mkdir(mode=0o700,parents=True,exist_ok=True)
        with (STATE/'lock').open('a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            if args==['undo'] and latest():
                backup=json.loads(latest().read_text())
                parts=set(backup['parts'])
                if names(parts)!=set(backup['files']):
                    raise ValueError('Copia de apariencia incompleta.')
                apply(parts,backup['files'])
            elif args[:1]==['apply'] and not absent:
                apply(set(args[1:]))
            else:
                raise ValueError('No se puede aplicar esta selección.')
            note='Cambios aplicados. Cierra y vuelve a iniciar sesión si alguna aplicación conserva el aspecto anterior.'
    return dict(ready=not absent,note=note,backup=str(latest() or ''))

if __name__=='__main__':
    try:
        print(json.dumps(execute(sys.argv[1:])))
    except sp.SubprocessError:
        sys.exit('No se pudo reiniciar Plasma. Comprueba el servicio plasma-plasmashell de tu sesión.')
    except (OSError,ValueError,TypeError,KeyError) as err:
        sys.exit(str(err))
