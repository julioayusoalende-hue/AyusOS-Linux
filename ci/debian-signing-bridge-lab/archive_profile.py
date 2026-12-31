"""Prototype shared trusted APT profiles; no key generation or import."""
from dataclasses import dataclass
import os,stat
from pathlib import Path
REPO='https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/refs/heads/'
SOURCE='/etc/apt/sources.list.d/ayusos.sources'
IDENTITY='/etc/ayusos-release'
V3_RING='/usr/share/keyrings/ayusos-archive.gpg'
V4_RING='/usr/share/keyrings/ayusos-archive-2026-v4.gpg'
BRIDGE_PACKAGE='ayusos-release'
@dataclass(frozen=True)
class Profile:
 name:str
 uri:str
 keyring:str
V3=Profile('v3',REPO+'apt-stable-v3/',V3_RING)
V4=Profile('v4',REPO+'apt-stable-v4/',V4_RING)
PROFILES=(V3,V4)
def req(ok,msg):
 if not ok:raise ValueError(msg)
def checked_file(path,uid=0,directory_root=None):
 """Check exact file, all parents are non-symlink root-owned nonwritable directories."""
 path=Path(path)
 req(path.is_absolute(),'Se necesita una ruta absoluta.')
 # Test fixture root only; production fixed root is None.
 for p in (path,*path.parents):
  if directory_root is not None and p==Path(directory_root).parent:break
  i=p.lstat()
  req(i.st_uid==uid and not i.st_mode&0o022 and not stat.S_ISLNK(i.st_mode),'Permisos o ruta de confianza no válidos.')
  if p==path:req(stat.S_ISREG(i.st_mode) and i.st_size<=1024*1024,'Archivo de confianza no válido.')
  else:req(stat.S_ISDIR(i.st_mode),'Directorio de confianza no válido.')
 return path
def parse(raw):
 fields={};entries=[]
 for line in raw.decode('utf-8').splitlines():
  if not line.strip():
   if fields:entries.append(fields);fields={}
   continue
  if line.lstrip().startswith('#'):continue
  name,sep,value=line.partition(':')
  name=name.lower()
  req(sep and name not in fields and not line[0].isspace(),'Configuración de origen ambigua.')
  fields[name]=value.strip()
 if fields:entries.append(fields)
 req(len(entries)==1,'Debe existir un único origen.')
 fields=entries[0]
 req(set(fields)<={'types','uris','suites','signed-by','enabled','architectures','components'},'Origen personalizado: no se modifica ni se acepta automáticamente.')
 req(fields.get('types')=='deb' and fields.get('suites')=='./' and not fields.get('components') and fields.get('enabled','yes').lower()=='yes','Origen no válido.')
 return fields
def get_profile(root=Path('/'),profiles=PROFILES,uid=0):
 root=Path(root)
 identity=checked_file(root/IDENTITY.lstrip('/'),uid,root if root!=Path('/') else None)
 req('NAME="AyusOS Linux"' in identity.read_text(),'No es una instalación AyusOS.')
 source=checked_file(root/SOURCE.lstrip('/'),uid,root if root!=Path('/') else None)
 fields=parse(source.read_bytes())
 selected=[p for p in profiles if (p.uri,p.keyring)==(fields.get('uris'),fields.get('signed-by'))]
 req(len(selected)==1,'URI y llavero no forman un perfil oficial reconocido.')
 profile=selected[0]
 ring=checked_file(root/profile.keyring.lstrip('/'),uid,root if root!=Path('/') else None)
 req(ring.stat().st_size>0,'Llavero vacío.')
 return profile
def trusted_version(version,profile):
 origins=[o for o in version.origins if o.archive!='now']
 urls=list(version.uris)
 return bool(origins and all(o.trusted and o.origin=='AyusOS' for o in origins)
             and urls and all(url.startswith(profile.uri) for url in urls))
