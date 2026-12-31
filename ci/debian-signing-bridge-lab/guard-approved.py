#!/usr/bin/env python3
"""Inert production design: fail closed until reviewed immutable approval exists."""
import gzip,hashlib,io,json,re,stat,sys
from datetime import datetime,timezone,timedelta
from email.utils import parsedate_to_datetime
from pathlib import Path
FIELDS={"schema","enabled","repository","control_ref","base_commit","candidate_commit","workflow_id","run_id","artifact_id","artifact_digest","files","public_keyring_sha256","primary_fingerprint","subkey_fingerprint","approval_expires"}
HEX64=re.compile(r"^[0-9a-f]{64}$")
HEX40=re.compile(r"^[0-9a-f]{40}$")
FPR=re.compile(r"^[A-F0-9]{40}$")
NAME=re.compile(r"^[a-z0-9][a-z0-9+.-]*_[A-Za-z0-9.+:~_-]+_(?:all|amd64)\.deb$")
def req(condition,message):
    if not condition: raise ValueError(message)
def read_regular(path):
    info=path.lstat()
    req(stat.S_ISREG(info.st_mode) and not path.is_symlink(),"not a regular file")
    return path.read_bytes()
def digest(data): return hashlib.sha256(data).hexdigest()
def approval(path,now=None):
    now=now or datetime.now(timezone.utc)
    a=json.loads(read_regular(path))
    req(type(a) is dict and set(a)==FIELDS,"manifest schema")
    req(a["schema"]==1 and a["enabled"] is True,"NOT PROVISIONED OR APPROVED")
    req(a["repository"]=="julioayusoalende-hue/AyusOS-Linux" and a["control_ref"]=="refs/heads/apt-v4-signing-control","wrong scope")
    req(all(type(a[x]) is str and HEX40.fullmatch(a[x]) for x in ("base_commit","candidate_commit")),"commit")
    req(all(type(a[x]) is int and a[x]>0 for x in ("workflow_id","run_id","artifact_id")),"workflow identifiers")
    req(type(a["artifact_digest"]) is str and re.fullmatch(r"sha256:[0-9a-f]{64}",a["artifact_digest"]),"immutable artifact digest")
    req(a["primary_fingerprint"]=="D4556BDD015EBB368A903913B9EBD8201A2EEA9E","wrong original primary")
    req(type(a["subkey_fingerprint"]) is str and FPR.fullmatch(a["subkey_fingerprint"]) and a["subkey_fingerprint"]!=a["primary_fingerprint"],"operational key")
    req(type(a["public_keyring_sha256"]) is str and HEX64.fullmatch(a["public_keyring_sha256"]),"public keyring digest")
    deadline=datetime.fromisoformat(a["approval_expires"].replace("Z","+00:00"))
    req(now<deadline<=now+timedelta(days=2),"approval expired or too distant")
    files=a["files"]
    req(type(files) is dict and {"Release","Packages","Packages.gz"}<=set(files),"missing archive metadata")
    req(4<=len(files)<=300,"file count")
    for f,h in files.items():
        req(f in ("Release","Packages","Packages.gz") or NAME.fullmatch(f),"unexpected executable/path")
        req(type(h) is str and HEX64.fullmatch(h),"file digest")
    return a
def release_policy(raw,now=None):
    now=now or datetime.now(timezone.utc)
    fields={};names=set()
    for line in raw.decode("utf-8").splitlines():
        if line.startswith(" "): continue
        name,sep,value=line.partition(":")
        req(sep and name.casefold() not in names,"invalid duplicate Release header")
        names.add(name.casefold());fields[name]=value.strip()
    req(fields.get("Origin")=="AyusOS" and fields.get("Label")=="AyusOS","wrong archive identity")
    date=parsedate_to_datetime(fields["Date"]); until=parsedate_to_datetime(fields["Valid-Until"])
    req(now-timedelta(days=2)<=date<=now+timedelta(minutes=5),"stale/future Release")
    req(now<until<=date+timedelta(days=30),"invalid Valid-Until")
    return fields
def check_release(a,release,ring):
    raw=read_regular(release)
    req(digest(raw)==a["files"]["Release"],"Release changed")
    req(digest(read_regular(ring))==a["public_keyring_sha256"],"trusted keyring changed")
    release_policy(raw)
def check_archive(a,folder):
    req(set(x.name for x in folder.iterdir())==set(a["files"]),"artifact files differ")
    for f,h in a["files"].items():req(digest(read_regular(folder/f))==h,"file hash mismatch: "+f)
    raw=read_regular(folder/"Release")
    release_policy(raw)
    text=raw.decode()
    match=re.search(r"^SHA256:\n((?: [^\n]+\n)+)",text,re.M)
    req(match is not None,"missing SHA256 index section")
    entries={}
    for row in match[1].splitlines():
        h,size,name=row.split()
        req(name not in entries and name in ("Packages","Packages.gz"),"unexpected index")
        entries[name]=(h,int(size))
    req(set(entries)=={"Packages","Packages.gz"},"missing strong index digest")
    for n,(h,size) in entries.items():
        d=read_regular(folder/n);req(digest(d)==h and len(d)==size,"index mismatch")
    plain=read_regular(folder/"Packages")
    with gzip.GzipFile(fileobj=io.BytesIO(read_regular(folder/"Packages.gz"))) as gz:
        req(gz.read(len(plain)+1)==plain and gz.read(1)==b"","compressed index differs")
    referenced=set()
    for stanza in plain.decode().strip().split("\n\n"):
        fields={};names=set()
        for line in stanza.splitlines():
            if line.startswith((" ","\t")): continue
            k,v=line.split(": ",1);req(k.casefold() not in names,"duplicate package field");names.add(k.casefold());fields[k]=v
        n=fields["Filename"].removeprefix("./")
        req(NAME.fullmatch(n) and n in a["files"] and n not in referenced,"unexpected package path")
        referenced.add(n)
        d=read_regular(folder/n)
        req(fields["SHA256"]==digest(d) and int(fields["Size"])==len(d),"package index mismatch")
    req(referenced==set(a["files"])-{"Release","Packages","Packages.gz"},"package index/file mismatch")
    print("APPROVED_IMMUTABLE_ARCHIVE_PASS")
def check_secret_listing(data,primary,subkey):
    keys=[];current=None
    for line in data.splitlines():
      f=line.split(":")
      if f[0] in ("sec","ssb"):
        req(len(f)>14,"invalid key record")
        current=[f[0],f[14],None];keys.append(current)
      elif f[0]=="fpr" and current is not None and current[2] is None: current[2]=f[9]
    req(keys==[["sec","#",primary],["ssb","+",subkey]],"secret export contains unexpected material")
    print("ONLY_AUTHORIZED_OPERATIONAL_SECRET_SUBKEY_PASS")
if __name__=="__main__":
    cmd,*args=sys.argv[1:]
    if cmd=="archive":
        a=approval(Path(args[0]));check_archive(a,Path(args[1]))
    elif cmd=="sign-input":
        a=approval(Path(args[0]));check_release(a,Path(args[1]),Path(args[2]));print("PINNED_SIGN_INPUT_PASS")
    elif cmd=="secret-listing":
        a=approval(Path(args[0]));check_secret_listing(sys.stdin.read(),a["primary_fingerprint"],a["subkey_fingerprint"])
    else: raise SystemExit("unknown command")
