#!/usr/bin/env python3
"""Lab exercises real signed APT preflight and source switch in disposable container."""
from pathlib import Path
import os,sys,subprocess,tempfile
w=Path(sys.argv[1]);sys.path.insert(0,str(w))
from archive_profile import get_profile,V3,V4,SOURCE
from archive_transition import switch
source=Path(SOURCE);previous=source.read_bytes()
def compatible():
 return all(subprocess.check_output(['dpkg-query','-W','-f=${Version}',n],text=True)=='0.0.2+lab' for n in ('ayusos-release','ayusos-control-center'))
def preflight(raw,profile):
 with tempfile.TemporaryDirectory(dir=w) as temp:
  d=Path(temp);d.chmod(0o755)
  (d/'source.sources').write_bytes(raw);(d/'empty').mkdir();(d/'lists/partial').mkdir(parents=True)
  cmd=['apt-get','-o',f'Dir::Etc::sourcelist={d}/source.sources','-o',f'Dir::Etc::sourceparts={d}/empty','-o',f'Dir::State::lists={d}/lists','update']
  return subprocess.run(cmd).returncode==0
def refresh(profile):return subprocess.run(['apt-get','update']).returncode==0
kwargs=dict(root=Path('/'),profiles=(V3,V4),uid=0,compatible=compatible,preflight=preflight,refresh=refresh)
assert get_profile()==V3
assert switch(confirmed=False,**kwargs)=='cancelled' and source.read_bytes()==previous
print('REAL_INSTALLED_PAIR_EXPLICIT_CANCEL_NO_CHANGE_PASS')
try:switch(confirmed=True,**{**kwargs,'compatible':lambda:False})
except ValueError:pass
else:raise AssertionError('incomplete bridge accepted')
assert source.read_bytes()==previous
try:switch(confirmed=True,**{**kwargs,'refresh':lambda p:False})
except ValueError:pass
else:raise AssertionError('failed refresh accepted')
assert source.read_bytes()==previous
print('REAL_INSTALLED_PAIR_ATOMIC_ROLLBACK_PASS')
assert switch(confirmed=True,**kwargs)=='switched'
assert get_profile()==V4
assert source.with_name('ayusos.sources.pre-v4').read_bytes()==previous
assert source.with_name('ayusos.sources.pre-v4').stat().st_mode&0o777==0o600
# CC legacy postinst recognises migrated v4 and never reverts it.
sys.path.insert(0,'/usr/lib/aio-debian-gui/extensions')
from ayusos.aio_core import ayusos_archive
current=source.read_bytes()
assert ayusos_archive.migrate() is False and source.read_bytes()==current
print('REAL_INSTALLED_PAIRED_CONSENT_AND_CC_V4_IDEMPOTENCE_PASS')
