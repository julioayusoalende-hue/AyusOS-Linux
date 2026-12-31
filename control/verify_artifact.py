#!/usr/bin/env python3
"""Read-only immutable artifact preflight, no execution of candidate contents."""
import hashlib, json, os, re, stat, sys, tempfile, urllib.request, urllib.parse, zipfile
from pathlib import Path
import importlib.util
spec=importlib.util.spec_from_file_location("guard",Path(__file__).with_name("guard-approved.py"))
guard=importlib.util.module_from_spec(spec);spec.loader.exec_module(guard)
MAX_PACKAGE=128*1024*1024
MAX_ARCHIVE=512*1024*1024
MAX_METADATA=1024*1024
API="https://api.github.com"
def req(ok,msg):guard.req(ok,msg)
def get_json(token,path):
    req(re.fullmatch(r"/repos/julioayusoalende-hue/AyusOS-Linux/actions/(?:runs|artifacts)/[0-9]+",path),"API scope")
    # JSON endpoints must not redirect across hosts; artifact download handled separately.
    req(token and "\n" not in token and "\r" not in token,"missing API token")
    reqobj=urllib.request.Request(API+path,headers={"Accept":"application/vnd.github+json","Authorization":"Bearer "+token,"X-GitHub-Api-Version":"2022-11-28","User-Agent":"AyusOS-approved-artifact"})
    with no_redirect().open(reqobj,timeout=30) as r:
        raw=r.read(MAX_METADATA+1);req(len(raw)<=MAX_METADATA,"oversized JSON")
    return json.loads(raw)
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs):return None
def no_redirect():return urllib.request.build_opener(NoRedirect)
def validate_metadata(a,run,artifact):
    repo=a["repository"]
    req(run.get("id")==a["run_id"] and run.get("workflow_id")==a["workflow_id"],"wrong workflow run")
    req(run.get("repository",{}).get("full_name")==repo and run.get("head_repository",{}).get("full_name")==repo,"wrong repo/fork run")
    req(run.get("status")=="completed" and run.get("conclusion")=="success","run not successful")
    req(run.get("head_sha")==a["candidate_commit"] and run.get("event") in ("push","workflow_dispatch"),"wrong candidate origin")
    req(artifact.get("id")==a["artifact_id"] and artifact.get("digest")==a["artifact_digest"],"wrong artifact digest")
    req(artifact.get("expired") is False,"expired artifact")
    req(artifact.get("workflow_run",{}).get("id")==a["run_id"] and artifact.get("workflow_run",{}).get("head_sha")==a["candidate_commit"],"artifact/run mismatch")
    req(type(artifact.get("size_in_bytes")) is int and 0<artifact["size_in_bytes"]<=MAX_ARCHIVE,"artifact size")
    return artifact["size_in_bytes"]
def check_zip(a,path,out):
    info=path.lstat();req(stat.S_ISREG(info.st_mode) and not path.is_symlink() and info.st_size<=MAX_ARCHIVE,"unsafe ZIP input")
    expected=set(a["files"]);req(not out.exists(),"output already exists")
    h=hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda:f.read(1024*1024),b""):h.update(chunk)
    req("sha256:"+h.hexdigest()==a["artifact_digest"],"artifact bytes changed")
    # Reject traversal, duplicate names, symlinks, folders, extra files and ZIP bombs.
    # No extractall; only exact expected flat names, exclusive creation.
    out.mkdir(mode=0o700)
    try:
        with zipfile.ZipFile(path) as z:
            infos=z.infolist()
            req(len(infos)==len(expected) and set(i.filename for i in infos)==expected,"unexpected ZIP files or duplicates")
            req(sum(i.file_size for i in infos)<=MAX_ARCHIVE,"expanded limit")
            for i in infos:
                mode=(i.external_attr>>16)&0xffff
                req(i.filename==i.orig_filename and not i.is_dir() and not i.flag_bits&1,"unsafe ZIP entry")
                req(stat.S_IFMT(mode) in (0,stat.S_IFREG),"nonregular ZIP entry")
                req(i.compress_type in (zipfile.ZIP_STORED,zipfile.ZIP_DEFLATED),"unsupported compression")
                max_size=MAX_PACKAGE if i.filename.endswith(".deb") else MAX_METADATA
                req(0<=i.file_size<=max_size,"expanded per-file limit")
                h=hashlib.sha256();count=0
                with z.open(i) as src,(out/i.filename).open("xb") as dst:
                    while True:
                        block=src.read(1024*1024)
                        if not block:break
                        count+=len(block);req(count<=i.file_size and count<=max_size,"expanded stream limit")
                        dst.write(block);h.update(block)
                req(count==i.file_size and h.hexdigest()==a["files"][i.filename],"unexpected extracted bytes")
        guard.check_archive(a,out)
    except BaseException:
        for f in out.iterdir():f.unlink()
        out.rmdir()
        raise
    print("IMMUTABLE_BOUNDED_ZIP_PASS")
def download(a,token,dst,size):
    # Only GitHub API authenticated request. Signed storage URL is treated as
    # short-lived and never printed; redirect must be HTTPS to known GitHub blob
    # hosts, no further redirects and no GitHub Authorization header forwarded.
    url=f"{API}/repos/{a['repository']}/actions/artifacts/{a['artifact_id']}/zip"
    request=urllib.request.Request(url,headers={"Authorization":"Bearer "+token,"Accept":"application/vnd.github+json","X-GitHub-Api-Version":"2022-11-28","User-Agent":"AyusOS-approved-artifact"})
    try:
        no_redirect().open(request,timeout=30)
        raise ValueError("unexpected artifact direct response")
    except urllib.error.HTTPError as ex:
        req(ex.code==302,"artifact download redirect")
        target=ex.headers.get("Location","");p=urllib.parse.urlparse(target)
    req(p.scheme=="https" and not p.username and not p.password and p.port in (None,443),"unsafe signed artifact location")
    req(p.hostname and (p.hostname.endswith(".blob.core.windows.net") or p.hostname.endswith(".actions.githubusercontent.com") or p.hostname.endswith(".githubusercontent.com")),"unexpected artifact storage origin")
    h=hashlib.sha256();count=0
    with no_redirect().open(urllib.request.Request(target,headers={"User-Agent":"AyusOS-approved-artifact"}),timeout=60) as r,dst.open("xb") as f:
        while True:
            block=r.read(1024*1024)
            if not block:break
            count+=len(block);req(count<=size and count<=MAX_ARCHIVE,"artifact download over limit")
            f.write(block);h.update(block)
    req(count==size and "sha256:"+h.hexdigest()==a["artifact_digest"],"download mismatch")
def main():
    a=guard.approval(Path(sys.argv[1]));out=Path(sys.argv[2])
    req(os.environ.get("GITHUB_REF")==a["control_ref"] and os.environ.get("GITHUB_REPOSITORY")==a["repository"] and os.environ.get("GITHUB_EVENT_NAME")=="workflow_dispatch","control scope")
    token=os.environ["GITHUB_TOKEN"]
    try:
        run=get_json(token,f"/repos/{a['repository']}/actions/runs/{a['run_id']}")
        artifact=get_json(token,f"/repos/{a['repository']}/actions/artifacts/{a['artifact_id']}")
        size=validate_metadata(a,run,artifact)
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/"candidate.zip";download(a,token,p,size);check_zip(a,p,out)
    except (OSError,ValueError,KeyError,zipfile.BadZipFile,urllib.error.URLError):
        # Do not log signed redirect URLs, Authorization, or raw API bodies.
        raise SystemExit("Approved artifact verification failed; no signing allowed")
    print("IMMUTABLE_APPROVED_RUN_AND_ARTIFACT_PASS")
if __name__=="__main__":main()
