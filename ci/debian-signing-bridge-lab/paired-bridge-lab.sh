#!/bin/bash
# ONLY run in ephemeral Debian container. Synthetic repositories and keys.
set -Eeuo pipefail
export LC_ALL=C DEBIAN_FRONTEND=noninteractive
test -f /.dockerenv && test "$(id -u)" = 0
src=$(cd "$(dirname "$0")" && pwd)
w=$(mktemp -d /var/tmp/ayusos-synthetic-bridge.XXXXXX);chmod 755 "$w"
trap 'for h in "$w/"*home; do test -d "$h" && GNUPGHOME="$h" gpgconf --kill gpg-agent >/dev/null 2>&1 || :; done; rm -rf "$w"' EXIT
test ! -e /etc/ayusos-release
test ! -e /etc/apt/sources.list.d/ayusos.sources
mkdir -m 700 "$w/primaryhome" "$w/cc-home" "$w/signerhome"
gp(){ GNUPGHOME="$1" gpg --batch --yes --pinentry-mode loopback --passphrase '' "${@:2}"; }
p=$w/primaryhome;c=$w/cc-home;o=$w/signerhome
gp "$p" --quick-generate-key 'SYNTHETIC bridge primary only' ed25519 cert,sign 3y
primary=$(gp "$p" --with-colons --list-keys|awk -F: '$1=="fpr"{print $10;exit}')
gp "$p" --export "$primary" >"$w/old.gpg"
gp "$p" --quick-add-key "$primary" ed25519 sign 1y
sub=$(gp "$p" --with-colons --list-keys|awk -F: '$1=="sub"{x=1;next} x&&$1=="fpr"{print $10;exit}')
gp "$p" --export "$primary" >"$w/new.gpg"
gp "$p" --export-secret-subkeys "$sub!" | gp "$o" --import
gp "$c" --quick-generate-key 'SYNTHETIC independent CC only' ed25519 cert,sign 3y
ccf=$(gp "$c" --with-colons --list-keys|awk -F: '$1=="fpr"{print $10;exit}')
gp "$c" --export "$ccf" >"$w/cc.gpg"
# Public inputs exact prior tested package bytes, no secrets.
curl --fail --silent --show-error --retry 3 'https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/2da95f8742c904596833691938184af8c0a0d984/ayusos-release_2.5.0_all.deb' -o "$w/os-original.deb"
curl --fail --silent --show-error --retry 3 'https://raw.githubusercontent.com/julioayusoalende-hue/AIO-Debian-GUI/cbe743a960ac94b0f801ed393425f4cde8b6c7d2/pool/main/a/ayusos-control-center/ayusos-control-center_2.0.3_all.deb' -o "$w/cc-original.deb"
python3 "$src/patch-bridge.py" "$w/os-original.deb" "$w/cc-original.deb" "$w/bridge"
# Replace only URI constants explicitly in the isolated lab module. The production
# candidate retains exact HTTPS endpoints and cannot use file://.
python3 - "$src/archive_profile.py" "$w" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[2]);s=Path(sys.argv[1]).read_text()
s=s.replace("REPO+'apt-stable-v3/'",repr("file:"+str(p/"v3")+"/")).replace("REPO+'apt-stable-v4/'",repr("file:"+str(p/"v4")+"/"))
assert "file:" in s
(p/"lab-profile.py").write_text(s)
PY
mkdir "$w/"{v3,v4,aio,baseline,lists,empty,cache}
mkdir "$w/lists/partial"
install -m 644 "$w/old.gpg" /usr/share/keyrings/ayusos-archive.gpg
install -m 644 "$w/cc.gpg" /usr/share/keyrings/ayusos-lab-cc.gpg
printf 'NAME="AyusOS Linux"\n' >/etc/ayusos-release
printf 'Types: deb\nURIs: file:%s/v3/\nSuites: ./\nSigned-By: /usr/share/keyrings/ayusos-archive.gpg\n' "$w" >/etc/apt/sources.list.d/ayusos.sources
printf 'Types: deb\nURIs: file:%s/aio/\nSuites: ./\nSigned-By: /usr/share/keyrings/ayusos-lab-cc.gpg\n' "$w" >/etc/apt/sources.list.d/ayusos-lab-cc.sources
orig=$(sha256sum /etc/apt/sources.list.d/ayusos.sources)
cat >"$w/apt.conf" <<EOF
Dir::Etc::main "$w/empty/none";
Dir::Etc::parts "$w/empty";
Dir::Etc::sourcelist "/dev/null";
Dir::Etc::sourceparts "/etc/apt/sources.list.d";
Dir::State::lists "$w/lists";
Dir::Cache "$w/cache";
APT::Update::Error-Mode "any";
Acquire::Languages "none";
Acquire::AllowInsecureRepositories "false";
APT::Get::AllowUnauthenticated "false";
Acquire::Check-Valid-Until "true";
EOF
# Ensure only synthetic sources in the isolated config; Debian tools installed before this script.
mkdir "$w/sources"
ln -s /etc/apt/sources.list.d/ayusos.sources "$w/sources/ayusos.sources"
ln -s /etc/apt/sources.list.d/ayusos-lab-cc.sources "$w/sources/ayusos-lab-cc.sources"
sed -i "s|Dir::Etc::sourceparts \"/etc/apt/sources.list.d\";|Dir::Etc::sourceparts \"$w/sources\";|" "$w/apt.conf"
export APT_CONFIG="$w/apt.conf"
make_pkg(){
 local role=$1 ver=$2 code=$3 repo=$4
 local name=ayusos-release; test "$role" = os || name=ayusos-control-center
 local d="$w/pkg";rm -rf "$d";mkdir -p "$d/DEBIAN"
 printf 'Package: %s\nVersion: %s\nArchitecture: all\nMaintainer: Synthetic Lab <test@example.invalid>\nDescription: SYNTHETIC ONLY; NOT DISTRIBUTABLE\n' "$name" "$ver" >"$d/DEBIAN/control"
 if [[ "$role" = os ]]; then
  mkdir -p "$d/usr/lib/ayusos"
  install -m 755 "$w/bridge/$code/actualizar" "$d/usr/lib/ayusos/actualizar"
  if [[ "$code" = after ]]; then
   mkdir -p "$d/usr/lib/python3/dist-packages"
   install -m 644 "$w/lab-profile.py" "$d/usr/lib/python3/dist-packages/ayusos_archive_profile.py"
  fi
 else
  prefix="$d/usr/lib/aio-debian-gui/extensions/ayusos/aio_core"
  mkdir -p "$prefix";touch "$prefix/__init__.py" "$(dirname "$prefix")/__init__.py"
  for f in ayusos_archive.py ayusos_update.py ayusos_notify.py;do install -m 644 "$w/bridge/$code/$f" "$prefix/$f";done
  if [[ "$code" = after ]];then
   install -m 644 "$w/lab-profile.py" "$prefix/ayusos_archive_profile.py"
   mkdir -p "$d/usr/share/keyrings"
   install -m 644 "$w/new.gpg" "$d/usr/share/keyrings/ayusos-archive-2026-v4.gpg"
  fi
 fi
 dpkg-deb --root-owner-group -b "$d" "$repo/${name}_${ver}_all.deb" >/dev/null
}
make_repo(){
 local repo=$1 origin=$2 home=$3 signer=$4
 (cd "$repo";dpkg-scanpackages --multiversion . /dev/null >Packages;gzip -9n -c Packages >Packages.gz)
 python3 - "$repo" "$origin" <<'PY'
import hashlib,sys
from datetime import datetime,UTC,timedelta
from email.utils import format_datetime
from pathlib import Path
p=Path(sys.argv[1]);o=sys.argv[2];n=datetime.now(UTC)
s=[f'Origin: {o}',f'Label: {o}','Date: '+format_datetime(n),'Valid-Until: '+format_datetime(n+timedelta(days=20)),'Architectures: amd64 all','SHA256:']
for f in ('Packages','Packages.gz'):
 b=(p/f).read_bytes();s.append(f' {hashlib.sha256(b).hexdigest()} {len(b)} {f}')
(p/'Release').write_text('\n'.join(s)+'\n')
PY
 gp "$home" --local-user "$signer!" --digest-algo SHA256 --clearsign --output "$repo/InRelease" "$repo/Release"
 gp "$home" --local-user "$signer!" --digest-algo SHA256 --detach-sign --output "$repo/Release.gpg" "$repo/Release"
}
make_pkg os 0.0.1+lab before "$w/baseline"
make_pkg cc 0.0.1+lab before "$w/baseline"
dpkg -i "$w/baseline/"*.deb
make_pkg os 0.0.2+lab after "$w/v3"
make_pkg cc 0.0.2+lab after "$w/aio"
make_pkg os 0.0.3+lab after "$w/v4"
make_repo "$w/v3" AyusOS "$p" "$primary"
make_repo "$w/aio" AIO-Synthetic "$c" "$ccf"
make_repo "$w/v4" AyusOS "$o" "$sub"
apt-get update
apt-get -s --no-remove install 'ayusos-release=0.0.2+lab' 'ayusos-control-center=0.0.2+lab' | tee "$w/plan"
grep '^Inst ayusos-release \[0.0.1+lab\] (0.0.2+lab ' "$w/plan"
grep '^Inst ayusos-control-center \[0.0.1+lab\] (0.0.2+lab ' "$w/plan"
! grep '^Remv ' "$w/plan"
# Independent signed CC-first; old OS remains v3-compatible and source untouched.
apt-get -y --no-remove install 'ayusos-control-center=0.0.2+lab'
echo "$orig"|sha256sum -c
test "$(dpkg-query -W -f='${Version}' ayusos-release)" = 0.0.1+lab
runuser -u nobody -- env APT_CONFIG="$APT_CONFIG" /usr/bin/python3 - <<'PY'
import sys
sys.path.insert(0,'/usr/lib/aio-debian-gui/extensions')
from ayusos.aio_core import ayusos_notify
c=ayusos_notify.query_candidate()
assert c and c.current=='0.0.1+lab' and c.version=='0.0.2+lab',c
print('REAL_CC_FIRST_NATIVE_APT_NOTIFICATION_V3_PASS')
PY
apt-get -y --no-remove install 'ayusos-release=0.0.2+lab'
echo "$orig"|sha256sum -c
# Copy transition helper only to fixture module directory; no automatic postinst switch.
cp "$src/archive_transition.py" "$w/archive_transition.py"
cp "$w/lab-profile.py" "$w/archive_profile.py"
export LABROOT="$w"
python3 "$src/paired-transition-check.py" "$w"
# Query actual installed notifier after migration, unprivileged user, real cache.
runuser -u nobody -- env APT_CONFIG="$APT_CONFIG" /usr/bin/python3 - <<'PY'
import sys
sys.path.insert(0,'/usr/lib/aio-debian-gui/extensions')
from ayusos.aio_core import ayusos_notify,ayusos_update
c=ayusos_notify.query_candidate()
assert c and c.current=='0.0.2+lab' and c.version=='0.0.3+lab',c
assert ayusos_update.check_updates()==(True,'0.0.2+lab','0.0.3+lab')
print('REAL_NATIVE_CC_NOTIFICATION_AND_UPDATE_V4_PASS')
PY
# Original OS update logic now imports profile and filters actual APT versions.
# Run its exact selected profile/candidate helpers, not Timeshift in container.
python3 - <<'PY'
import apt,apt_pkg,runpy
m=runpy.run_path('/usr/lib/ayusos/actualizar',run_name='fixture')
p=m['get_profile']();assert p.name=='v4'
pkg=apt.Cache()['ayusos-release']
newer=[v.version for v in pkg.versions if apt_pkg.version_compare(v.version,pkg.installed.version)>0 and m['trusted_version'](v,p)]
assert newer==['0.0.3+lab'],newer
print('REAL_NATIVE_OS_UPDATER_V4_CANDIDATE_PASS')
PY
apt-get -s --no-remove install 'ayusos-release=0.0.3+lab' |tee "$w/after-plan"
! grep '^Remv ' "$w/after-plan"
apt-get -y --no-remove install 'ayusos-release=0.0.3+lab'
test "$(dpkg-query -W -f='${Version}' ayusos-release)" = 0.0.3+lab
test -z "$(dpkg --audit)"
echo PAIRED_SYNTHETIC_BRIDGE_ACTUAL_INSTALL_AND_UPDATE_PASS
