#!/usr/bin/env python3
"""Create only a local direct-child candidate commit; never pushes."""
import importlib.util,subprocess,sys,shutil
from pathlib import Path
spec=importlib.util.spec_from_file_location('guard',Path(__file__).with_name('guard-approved.py'))
g=importlib.util.module_from_spec(spec);spec.loader.exec_module(g)
from verify_lease import validate,git,verify_commit
a=g.approval(Path(sys.argv[1]));tree,archive,signed=map(Path,sys.argv[2:])
validate(a,tree,archive,signed,a['base_commit'])
files=sorted(set(a['files'])|{'InRelease','Release.gpg'})
for name in files:
 p=tree/name
 if p.exists():g.read_regular(p)
 g.req(not p.is_symlink(),'symlink in controlled path')
 shutil.copyfile(archive/name if name in a['files'] else signed/name,p)
subprocess.run(['git','-C',str(tree),'add','--',*files],check=True)
subprocess.run(['git','-C',str(tree),'-c','user.name=AyusOS reviewed APT publisher','-c','user.email=actions@users.noreply.github.com','commit','-m','Publish exact reviewed signed APT update'],check=True)
verify_commit(a,tree,git(tree,'rev-parse','HEAD'),signed)
