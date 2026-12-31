#!/usr/bin/env python3
"""Inert lease and content gate. No git push. Only local candidate worktree."""
import hashlib,importlib.util,os,re,stat,subprocess,sys
from pathlib import Path
spec=importlib.util.spec_from_file_location('guard',Path(__file__).with_name('guard-approved.py'))
guard=importlib.util.module_from_spec(spec);spec.loader.exec_module(guard)
def req(ok,msg):guard.req(ok,msg)
def git(tree,*args):return subprocess.check_output(['git','-C',str(tree),*args],text=True,stderr=subprocess.STDOUT).strip()
def base_packages(tree,base):
    raw=subprocess.check_output(['git','-C',str(tree),'show',f'{base}:Packages'])
    d={}
    for s in raw.decode().strip().split('\n\n'):
        if not s:continue
        row=dict(line.split(': ',1) for line in s.splitlines() if not line.startswith((' ','\t')))
        name=row['Filename'].removeprefix('./')
        req(guard.NAME.fullmatch(name) and name not in d,"base index path")
        d[name]=row['SHA256']
    return d
def validate_base(a,tree,archive,observed_base):
    req(re.fullmatch(r'[a-f0-9]{40}',observed_base or '') and observed_base==a['base_commit'],'base moved')
    req(git(tree,'rev-parse','HEAD')==observed_base,'checkout base differs')
    req(git(tree,'status','--porcelain')=='','base not clean')
    guard.check_archive(a,archive)
    # Previous archive packages retained byte-for-byte; no source/archive credential changes.
    old=base_packages(tree,observed_base)
    req(set(old)<=set(a['files']),'previous packages removed')
    for f,h in old.items():
        req(a['files'][f]==h and hashlib.sha256(guard.read_regular(tree/f)).hexdigest()==h,'previous package changed')
    print("APPROVED_BASE_LEASE_AND_PRESERVED_HISTORY_PASS")
def validate(a,tree,archive,signed,observed_base):
    validate_base(a,tree,archive,observed_base)
    req(set(x.name for x in signed.iterdir())=={'Release','InRelease','Release.gpg','PUBLIC-SHA256SUMS'},'public signature outputs')
    req(guard.read_regular(signed/'Release')==guard.read_regular(archive/'Release'),'signatures refer to wrong Release')
def verify_commit(a,tree,commit,signed):
    req(re.fullmatch(r'[a-f0-9]{40}',commit or ''),'commit format')
    parents=git(tree,'show','-s','--format=%P',commit).split()
    req(parents==[a['base_commit']],'candidate parent/merge mismatch')
    changed=git(tree,'diff-tree','--no-commit-id','--name-status','-r',commit).splitlines()
    allowed=set(a['files'])|{'InRelease','Release.gpg'}
    for line in changed:
        m=re.fullmatch(r'([AM])\t([^\t]+)',line)
        req(m is not None and m[2] in allowed,'unexpected/deleted path')
    for name,h in a['files'].items():
        raw=subprocess.check_output(['git','-C',str(tree),'show',f'{commit}:{name}'])
        req(hashlib.sha256(raw).hexdigest()==h,'published candidate file mismatch')
    for name in ('InRelease','Release.gpg'):
        raw=subprocess.check_output(['git','-C',str(tree),'show',f'{commit}:{name}'])
        req(raw==guard.read_regular(signed/name),'signature differs from verified public output')
    print('EXACT_FAST_FORWARD_TREE_PASS')
if __name__=='__main__':
    a=guard.approval(Path(sys.argv[2]))
    if sys.argv[1]=='base':validate_base(a,Path(sys.argv[3]),Path(sys.argv[4]),sys.argv[5])
    elif sys.argv[1]=='preflight':validate(a,*map(Path,sys.argv[3:6]),sys.argv[6])
    elif sys.argv[1]=='commit':verify_commit(a,Path(sys.argv[3]),sys.argv[4],Path(sys.argv[5]))
    else:raise SystemExit('unknown command')
