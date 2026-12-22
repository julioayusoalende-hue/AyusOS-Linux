#!/usr/bin/python3 -I
"""Local snapshots of selected Plasma settings. Never execute archive contents."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile
from datetime import datetime

FILES = ('kdeglobals','kwinrc','kwinrulesrc','plasmarc','plasmashellrc',
         'plasma-org.kde.plasma.desktop-appletsrc','dolphinrc','breezerc',
         'kglobalshortcutsrc','kscreenlockerrc','kdeplasma-addonsrc')
CONFIG = Path(os.environ.get('XDG_CONFIG_HOME') or Path.home()/'.config')
STORE = Path(os.environ.get('XDG_DATA_HOME') or Path.home()/'.local/share')/'ayusos/backups'
LIMIT = 16*1024**2
PATTERN = r'\d{8}-\d{6}-\d{6}\.json'


def inventory():
    if STORE.is_symlink():
        raise ValueError('Directorio de copias enlazado.')
    return sorted((p.name for p in STORE.glob('*.json') if re.fullmatch(PATTERN,p.name)
                   and not p.is_symlink() and p.is_file()),reverse=True)


def atomic(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        temp = Path(out.name)
        try:
            out.write(data)
            out.flush()
            os.fsync(out.fileno())
            os.replace(temp,path)
        finally:
            temp.unlink(missing_ok=True)


def capture():
    data = {}
    if not CONFIG.is_absolute() or not STORE.is_absolute():
        raise ValueError('Se requiere una ruta absoluta.')
    for key in FILES:
        path = CONFIG/key
        if not os.path.lexists(path):
            continue
        if path.is_symlink() or not path.is_file() or path.stat().st_size>LIMIT:
            raise ValueError('Se omite la operación por seguridad. Revisa '+key)
        data[key] = path.read_bytes()
    return data


def save(files):
    STORE.mkdir(mode=0o700,parents=True,exist_ok=True)
    if STORE.is_symlink() or STORE.stat().st_uid != os.getuid():
        raise ValueError('Destino de copia no válido.')
    STORE.chmod(0o700)
    name = datetime.now().strftime('%Y%m%d-%H%M%S-%f.json')
    payload = json.dumps({k:base64.b64encode(v).decode() for k,v in files.items()},sort_keys=True)
    if len(payload)>LIMIT:
        raise ValueError('La selección supera el límite de la copia.')
    atomic(STORE/name, json.dumps([hashlib.sha256(payload.encode()).hexdigest(),payload]).encode())
    return name


def load(name):
    if name not in inventory() or (STORE/name).stat().st_size>LIMIT+1024:
        raise ValueError('Copia no encontrada o demasiado grande.')
    digest,payload = json.loads((STORE/name).read_text())
    if not isinstance(payload,str) or hashlib.sha256(payload.encode()).hexdigest()!=digest:
        raise ValueError('La copia está dañada.')
    doc = json.loads(payload)
    if not isinstance(doc,dict) or not doc.keys() <= set(FILES):
        raise ValueError('Contenido de copia no válido.')
    return {k:base64.b64decode(v,validate=True) for k,v in doc.items()}


def restore(name):
    data = load(name)
    old = capture()
    previous = save(old)
    CONFIG.mkdir(mode=0o700,parents=True,exist_ok=True)
    changed = []
    try:
        for key,value in data.items():
            atomic(CONFIG/key,value)
            changed.append(key)
    except OSError:
        for key in reversed(changed):
            if key in old:
                atomic(CONFIG/key,old[key])
            else:
                (CONFIG/key).unlink()
        raise
    return previous


if __name__=='__main__':
    try:
        if os.geteuid()==0:
            raise ValueError('Usa tu cuenta de escritorio.')
        if sys.argv[1:]==['list']:
            print(json.dumps(inventory()))
        elif sys.argv[1:]==['save']:
            files=capture()
            if not files:
                raise ValueError('No hay preferencias que guardar.')
            print('Copia guardada en', STORE/save(files))
        elif len(sys.argv)==3 and sys.argv[1]=='restore':
            print('Preferencias recuperadas. Cierra sesión y vuelve a entrar. Copia previa',restore(sys.argv[2]))
        else:
            raise ValueError('Operación no válida.')
    except (OSError,ValueError,TypeError) as error:
        sys.exit(str(error))
