#!/bin/bash
# Host fixture, synthetic keys, ONLY public archive files transferred to disposable VM.
set -Eeuo pipefail
export LC_ALL=C
src=$(cd "$(dirname "$0")" && pwd)
osdeb=$(realpath "$1");ccdeb=$(realpath "$2");output=$(realpath -m "$3")
w=$(mktemp -d)
trap 'for h in "$w/"*home; do test -d "$h" && GNUPGHOME="$h" gpgconf --kill gpg-agent >/dev/null 2>&1 || :; done; rm -rf "$w"' EXIT
mkdir -m 700 "$w/primaryhome" "$w/cc-home" "$w/signerhome"
gp(){ GNUPGHOME="$1" gpg --batch --yes --pinentry-mode loopback --passphrase '' "${@:2}"; }
p=$w/primaryhome;c=$w/cc-home;o=$w/signerhome
gp "$p" --quick-generate-key 'SYNTHETIC native bridge primary only' ed25519 cert,sign 3y
primary=$(gp "$p" --with-colons --list-keys|awk -F: '$1=="fpr"{print $10;exit}')
mkdir "$w/bundle"; b="$w/bundle"
gp "$p" --export "$primary" >"$b/old.gpg"
gp "$p" --quick-add-key "$primary" ed25519 sign 1y
sub=$(gp "$p" --with-colons --list-keys|awk -F: '$1=="sub"{x=1;next} x&&$1=="fpr"{print $10;exit}')
gp "$p" --export "$primary" >"$b/new.gpg"
gp "$p" --export-secret-subkeys "$sub!" | gp "$o" --import
gp "$c" --quick-generate-key 'SYNTHETIC independent native CC only' ed25519 cert,sign 3y
ccf=$(gp "$c" --with-colons --list-keys|awk -F: '$1=="fpr"{print $10;exit}')
gp "$c" --export "$ccf" >"$b/cc.gpg"
python3 "$src/patch-bridge.py" "$osdeb" "$ccdeb" "$w/bridge"
mkdir "$b/"{v3,v4,aio,original}
cp "$ccdeb" "$b/original/ayusos-control-center_2.0.3_all.deb"
python3 - "$src" "$w" "$primary" "$sub" <<'PY'
from pathlib import Path
import hashlib,json,sys
src,w=map(Path,sys.argv[1:3]);primary,sub=sys.argv[3:]
profile=(src/'archive_profile.py').read_text()
root='/var/tmp/ayusos-native-bridge-lab'
profile=profile.replace("REPO+'apt-stable-v3/'",repr("file:"+root+"/v3/")).replace("REPO+'apt-stable-v4/'",repr("file:"+root+"/v4/"))
(w/'lab-profile.py').write_text(profile)
trans=(src/'archive_transition.py').read_text().replace('from archive_profile import','from ayusos_archive_profile import')
(w/'lab-transition.py').write_text(trans)
helper=(src/'switch-archive-v4.example').read_text().replace("PRIMARY='D4556BDD015EBB368A903913B9EBD8201A2EEA9E'",f"PRIMARY='{primary}'")
(w/'lab-helper').write_text(helper)
h=lambda b:hashlib.sha256(b).hexdigest()
prov={'schema':1,'enabled':True,'primary':primary,'subkey':sub,'keyring_sha256':h((w/'bundle/new.gpg').read_bytes()),'profile_sha256':h(profile.encode()),'os_min':'2.5.0+lab','cc_min':'2.0.3+lab'}
(w/'lab-provision.json').write_text(json.dumps(prov))
PY
make_pkg(){
 local role=$1 ver=$2 repo=$3
 local d="$w/pkg";rm -rf "$d"
 if [[ "$role" = os ]];then
  dpkg-deb -R "$osdeb" "$d";name=ayusos-release
  install -m 755 "$w/bridge/after/actualizar" "$d/usr/lib/ayusos/actualizar"
  mkdir -p "$d/usr/lib/python3/dist-packages"
  install -m 644 "$w/lab-profile.py" "$d/usr/lib/python3/dist-packages/ayusos_archive_profile.py"
  install -m 644 "$w/lab-transition.py" "$d/usr/lib/python3/dist-packages/ayusos_archive_transition.py"
  install -m 755 "$w/lab-helper" "$d/usr/lib/ayusos/switch-archive-v4"
  install -m 755 "$src/switch-archive-v4-gui.example" "$d/usr/lib/ayusos/switch-archive-v4-gui"
  install -D -m 644 "$src/org.ayusos.archive-v4.policy.example" "$d/usr/share/polkit-1/actions/org.ayusos.archive-v4.policy"
  install -D -m 644 "$w/lab-provision.json" "$d/usr/share/ayusos/archive-v4-transition.json"
 else
  dpkg-deb -R "$ccdeb" "$d";name=ayusos-control-center
  prefix="$d/usr/lib/aio-debian-gui/extensions/ayusos/aio_core"
  for f in ayusos_archive.py ayusos_update.py ayusos_notify.py;do install -m 644 "$w/bridge/after/$f" "$prefix/$f";done
  install -m 644 "$w/lab-profile.py" "$prefix/ayusos_archive_profile.py"
  install -D -m 644 "$b/new.gpg" "$d/usr/share/keyrings/ayusos-archive-2026-v4.gpg"
 fi
 sed -i "s/^Version: .*/Version: $ver/" "$d/DEBIAN/control"
 rm -f "$d/DEBIAN/md5sums"
 (cd "$d";find . -type f ! -path './DEBIAN/*' -print0 |sort -z|xargs -0 md5sum|sed 's|  ./|  |' >DEBIAN/md5sums)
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
make_pkg os 2.5.0+lab "$b/v3"
cp "$b/v3/"*.deb "$b/v4/"
make_pkg os 2.5.1+lab "$b/v4"
make_pkg cc 2.0.3+lab "$b/aio"
make_repo "$b/v3" AyusOS "$p" "$primary";make_repo "$b/v4" AyusOS "$o" "$sub";make_repo "$b/aio" AIO-Synthetic "$c" "$ccf"
gpgv --keyring "$b/old.gpg" "$b/v3/InRelease"
gpgv --keyring "$b/new.gpg" "$b/v4/InRelease"
gpgv --keyring "$b/cc.gpg" "$b/aio/InRelease"
(cd "$b";find . -type f -print0|sort -z|xargs -0 sha256sum >"$w/manifest";cp "$w/manifest" SHA256SUMS)
# No secret homes or passphrases in bundle, only signed public data.
tar -C "$b" -czf "$output" .
echo SYNTHETIC_NATIVE_BRIDGE_PUBLIC_ONLY_BUNDLE_PASS
sha256sum "$output"
