#!/usr/bin/env python3
"""Synthetic fixture-only consent-aware source switch; never use on real /."""
import hashlib
import os
import stat
import tempfile
from pathlib import Path

def regular(path, uid):
    if any(p.is_symlink() for p in (path,*path.parents)):
        raise ValueError("symlink rejected")
    info=path.stat()
    if not stat.S_ISREG(info.st_mode) or info.st_uid!=uid or info.st_mode&0o022:
        raise ValueError("untrusted owner or mode")
    return path.read_bytes()

def atomic(path,data,mode):
    fd,tmp=tempfile.mkstemp(prefix=".lab-",dir=path.parent)
    try:
        with os.fdopen(fd,"wb") as stream:
            stream.write(data);stream.flush();os.fchmod(stream.fileno(),mode);os.fsync(stream.fileno())
        os.replace(tmp,path)
        dirfd=os.open(path.parent,os.O_DIRECTORY)
        try: os.fsync(dirfd)
        finally: os.close(dirfd)
    finally: Path(tmp).unlink(missing_ok=True)

def switch(root, *, approved, old_uri, new_uri, old_ring, new_ring, subkey, ring_sha, validated):
    root=Path(root)
    if root==Path("/") or not (root/"SYNTHETIC_LAB").is_file(): raise ValueError("synthetic only")
    if not approved or not validated: raise ValueError("consent and signed preflight required")
    uid=os.geteuid()
    source=root/"etc/apt/sources.list.d/ayusos.sources"
    old=regular(source,uid)
    fields={}
    for line in old.decode().splitlines():
        if not line or line.lstrip().startswith("#"):continue
        name,sep,value=line.partition(":")
        if not sep or name.lower() in fields or line[0].isspace():raise ValueError("ambiguous field")
        fields[name.lower()]=value.strip()
    if fields!={"types":"deb","uris":old_uri,"suites":"./","signed-by":old_ring}:
        raise ValueError("custom source preserved")
    key=regular(Path(new_ring),uid)
    if hashlib.sha256(key).hexdigest()!=ring_sha:raise ValueError("unexpected keyring")
    backup=source.with_name(source.name+".pre-v4")
    if backup.exists() or backup.is_symlink():raise ValueError("existing backup preserved")
    atomic(backup,old,0o600)
    atomic(source,("Types: deb\nURIs: "+new_uri+"\nSuites: ./\nSigned-By: "+new_ring+" "+subkey+"!\n").encode(),0o644)
    return source

def lab(root, old_uri,new_uri,old_ring,new_ring,subkey):
    root=Path(root);root.mkdir();(root/"SYNTHETIC_LAB").touch()
    d=root/"etc/apt/sources.list.d";d.mkdir(parents=True)
    s=d/"ayusos.sources"; original=("Types: deb\nURIs: "+old_uri+"\nSuites: ./\nSigned-By: "+old_ring+"\n").encode()
    s.write_bytes(original);s.chmod(0o644)
    kw=dict(old_uri=old_uri,new_uri=new_uri,old_ring=old_ring,new_ring=new_ring,subkey=subkey,ring_sha=hashlib.sha256(Path(new_ring).read_bytes()).hexdigest())
    for opts in (dict(approved=False,validated=True),dict(approved=True,validated=False)):
        try:switch(root,**kw,**opts);raise AssertionError("unexpected switch")
        except ValueError:pass
        assert s.read_bytes()==original
    s.write_bytes(original+b"Trusted: yes\n")
    try:switch(root,**kw,approved=True,validated=True);raise AssertionError("custom switched")
    except ValueError:pass
    assert b"Trusted: yes" in s.read_bytes()
    s.write_bytes(original)
    s.unlink();s.symlink_to("/dev/null")
    try:switch(root,**kw,approved=True,validated=True);raise AssertionError("symlink switched")
    except ValueError:pass
    assert s.is_symlink()
    s.unlink();s.write_bytes(original);s.chmod(0o644)
    result=switch(root,**kw,approved=True,validated=True)
    assert result.with_name(result.name+".pre-v4").read_bytes()==original
    print("CONSENT_CUSTOM_SOURCE_SYMLINK_BACKUP_ATOMIC_SWITCH_PASS")
    print(result.read_text())

if __name__=="__main__":
    import sys
    lab(*sys.argv[1:])
