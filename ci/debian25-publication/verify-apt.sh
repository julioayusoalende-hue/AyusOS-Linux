#!/bin/bash
# Called in an ephemeral Debian 13 container; no installed package changes.
set -Eeuo pipefail
export LC_ALL=C
mode=${1:?local or public}
test "$mode" = local || test "$mode" = public
# Tool prerequisites in this disposable container only (official Debian sources).
apt-get update
apt-get install -y --no-install-recommends python3 ca-certificates
test -s /fixture/var/lib/dpkg/status
test -s /fixture/etc/apt/sources.list.d/ayusos.sources
test -s /fixture/etc/apt/sources.list.d/aio-debian-gui.sources
cp /fixture/usr/share/keyrings/ayusos-archive.gpg /usr/share/keyrings/
cp /fixture/usr/share/keyrings/aio-debian-gui.gpg /usr/share/keyrings/
mkdir -p /tmp/ayus-verify/{sources,lists/partial,downloads}
cp /fixture/etc/apt/sources.list.d/{ayusos,aio-debian-gui}.sources /tmp/ayus-verify/sources/
grep -Fx 'URIs: https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/refs/heads/apt-stable-v3/' /tmp/ayus-verify/sources/ayusos.sources
grep -Fx 'Signed-By: /usr/share/keyrings/ayusos-archive.gpg' /tmp/ayus-verify/sources/ayusos.sources
grep -Fx 'Signed-By: /usr/share/keyrings/aio-debian-gui.gpg' /tmp/ayus-verify/sources/aio-debian-gui.sources
if [[ "$mode" == local ]]; then
    sed -i 's|^URIs: .*|URIs: file:/candidate-repo/|' /tmp/ayus-verify/sources/ayusos.sources
fi
# Real status from the verified official ISO; check supplied baseline before
# simulation, never modify the live dpkg database or install any package.
python3 - <<'PY'
from pathlib import Path
d={}
for stanza in Path('/fixture/var/lib/dpkg/status').read_text().split('\n\n'):
    f=dict(line.split(': ',1) for line in stanza.splitlines() if ': ' in line and not line.startswith((' ','\t')))
    if f.get('Status')=='install ok installed': d[f['Package']]=f['Version']
assert d['ayusos-release']=='2.0.1' and d['ayusos-control-center']=='2.0.0' and d['aio-debian-gui']=='1:2.0.0'
assert 'ayusos-post-update-health' not in d
print('EXACT_OFFICIAL_2_0_1_STATUS_PASS')
PY
options=(-o Dir::State::status=/fixture/var/lib/dpkg/status
  -o Dir::State::lists=/tmp/ayus-verify/lists
  -o Dir::Etc::sourcelist=/dev/null
  -o Dir::Etc::sourceparts=/tmp/ayus-verify/sources
  -o Acquire::AllowInsecureRepositories=false -o APT::Get::AllowUnauthenticated=false
  -o Acquire::Retries=2)
apt-get --version
apt-get "${options[@]}" update
apt-cache "${options[@]}" policy ayusos-release ayusos-post-update-health aio-debian-gui ayusos-control-center
for p in ayusos-release=2.5.0 ayusos-post-update-health=0.1.0 aio-debian-gui=1:2.0.0 ayusos-control-center=2.0.3; do
    test "$(apt-cache "${options[@]}" policy "${p%=*}" | awk '/Candidate:/{print $2;exit}')" = "${p#*=}"
done
apt-get "${options[@]}" -s --no-remove install ayusos-release=2.5.0 ayusos-control-center=2.0.3 | tee /tmp/ayus-verify/plan
python3 - <<'PY'
import re
from pathlib import Path
s=Path('/tmp/ayus-verify/plan').read_text()
assert not re.search(r'^(Remv|Purg) ',s,re.M),s
changes=re.findall(r'^Inst (\S+)(?: \[([^\]]+)\])? \((\S+)',s,re.M)
assert set(changes)=={('ayusos-release','2.0.1','2.5.0'),('ayusos-post-update-health','','0.1.0'),('ayusos-control-center','2.0.0','2.0.3')} and len(changes)==3,changes
print('REAL_APT_SIGNED_UPGRADE_EXACT_NO_REMOVALS_PASS',changes)
PY
cd /tmp/ayus-verify/downloads
chmod 777 .
apt-get "${options[@]}" download ayusos-release=2.5.0 ayusos-post-update-health=0.1.0 aio-debian-gui=1:2.0.0 ayusos-control-center=2.0.3
python3 - <<'PY'
from pathlib import Path
import hashlib,subprocess
expected={
 'ayusos-release':('2.5.0','2a36f9585c48357f3b98843694f6abde1876f56597ce2fc1a26e48f455bf585d'),
 'ayusos-post-update-health':('0.1.0','2fc0dcea0f3c93d5b136572d9832adc6896a1bc6f924c0871c25b21cb79bdb12'),
 'aio-debian-gui':('1:2.0.0','a1c108d0afdcd9505fcbeed9db0ee079ebc58ad890ecaf23376ef1ee609a8c13'),
 'ayusos-control-center':('2.0.3','4bf0e348091da00e4bb860520a3bf28a70507737fbda92deab6028286d9550a7')}
observed={}
for f in Path('.').glob('*.deb'):
    p=subprocess.check_output(['dpkg-deb','-f',str(f),'Package'],text=True).strip()
    v=subprocess.check_output(['dpkg-deb','-f',str(f),'Version'],text=True).strip()
    observed[p]=(v,hashlib.sha256(f.read_bytes()).hexdigest())
assert observed==expected,observed
print('SIGNED_ALL_FOUR_PACKAGE_BYTES_PASS',observed)
PY
echo "AYUSOS_DEBIAN25_APT_${mode^^}_PASS"
