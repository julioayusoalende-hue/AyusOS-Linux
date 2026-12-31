"""Prototype explicit v3->v4 switch. No automatic migration/postinst changes."""
import os,stat,tempfile,fcntl
from pathlib import Path
from archive_profile import (SOURCE, V3,V4, get_profile,checked_file,parse,req)
def atomic(path,data,mode):
 path=Path(path);fd,name=tempfile.mkstemp(prefix='.ayusos-source-',dir=path.parent)
 try:
  with os.fdopen(fd,'wb') as f:
   f.write(data);os.fchmod(f.fileno(),mode);f.flush();os.fsync(f.fileno())
  os.replace(name,path)
  d=os.open(path.parent,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
  try:os.fsync(d)
  finally:os.close(d)
 finally:Path(name).unlink(missing_ok=True)
def switch(root,profiles,uid,confirmed,compatible,preflight,refresh):
 """Caller authorizes in visible UI; installed package/version checks and APT
 checks are required callbacks, not privilege obtained from a user data file."""
 root=Path(root);v3,v4=profiles
 if not confirmed:return 'cancelled'
 req(compatible(),'Debes actualizar primero ambos componentes del actualizador.')
 selected=get_profile(root,profiles,uid)
 if selected==v4:return 'already-v4'
 req(selected==v3,'No se reconoce el canal anterior.')
 source=checked_file(root/SOURCE.lstrip('/'),uid,root if root!=Path('/') else None)
 ring=checked_file(root/v4.keyring.lstrip('/'),uid,root if root!=Path('/') else None)
 req(ring.stat().st_size>0,'Falta llavero autenticado de v4.')
 before=source.read_bytes();mode=stat.S_IMODE(source.stat().st_mode)
 f=parse(before)
 # Keep comments and optional stock architecture field; edit only two exact lines.
 result=[]
 for line in before.decode().splitlines(keepends=True):
  name,sep,_=line.partition(':')
  if sep and name.lower()=='uris':line='URIs: '+v4.uri+'\n'
  if sep and name.lower()=='signed-by':line='Signed-By: '+v4.keyring+'\n'
  result.append(line)
 after=''.join(result).encode();fields=parse(after)
 req((fields['uris'],fields['signed-by'])==(v4.uri,v4.keyring),'No se pudo construir el perfil.')
 req(preflight(after,v4),'No se pudo verificar el canal nuevo; no se ha cambiado nada.')
 req(checked_file(source,uid,root if root!=Path('/') else None).read_bytes()==before,'Configuración cambió mientras se comprobaba.')
 backup=source.with_name(source.name+'.pre-v4')
 if backup.exists() or backup.is_symlink():
  req(checked_file(backup,uid,root if root!=Path('/') else None).read_bytes()==before,'Ya existe una copia diferente; no se sobrescribe.')
  req(stat.S_IMODE(backup.stat().st_mode)==0o600,'Copia previa no protegida.')
 else:
  # Create without overwrite; restore previous source if refresh fails.
  fd=os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
  with os.fdopen(fd,'wb') as f:f.write(before);f.flush();os.fsync(f.fileno())
 atomic(source,after,mode)
 try:
  req(get_profile(root,profiles,uid)==v4,'El perfil final no coincide.')
  req(refresh(v4),'La actualización del índice no se completó.')
 except BaseException:
  if checked_file(source,uid,root if root!=Path('/') else None).read_bytes()==after:atomic(source,before,mode)
  else:raise RuntimeError('La fuente cambió externamente; se conserva la copia y no se sobrescribe.')
  raise
 return 'switched'
# No executable entry point until native Polkit/GUI and APT preflight are reviewed.
