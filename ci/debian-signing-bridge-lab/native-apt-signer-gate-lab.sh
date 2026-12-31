#!/bin/bash
# Real Debian APT gate + local candidate commit, synthetic public data only.
set -Eeuo pipefail
export LC_ALL=C
test -f /.dockerenv
src=$(cd "$(dirname "$0")" && pwd)
w=$(mktemp -d)
trap 'for h in "$w/"*home; do test -d "$h" && GNUPGHOME="$h" gpgconf --kill gpg-agent >/dev/null 2>&1 || :; done; rm -rf "$w"' EXIT
mkdir -m 700 "$w/keyhome" "$w/signerhome"
mkdir "$w/base" "$w/archive" "$w/control" "$w/fixture" "$w/pkg"
p=$w/keyhome;o=$w/signerhome
gp(){ GNUPGHOME="$1" gpg --batch --yes --pinentry-mode loopback --passphrase '' "${@:2}"; }
gp "$p" --quick-generate-key 'SYNTHETIC native signer gate primary' ed25519 cert,sign 3y
primary=$(gp "$p" --with-colons --list-keys | awk -F: '$1=="fpr"{print $10;exit}')
gp "$p" --quick-add-key "$primary" ed25519 sign 1y
sub=$(gp "$p" --with-colons --list-keys | awk -F: '$1=="sub"{x=1;next} x&&$1=="fpr"{print $10;exit}')
gp "$p" --export "$primary" >"$w/control/public-ring.gpg"
gp "$p" --export-secret-subkeys "$sub!" | gp "$o" --import
for ver in 0.0.0+lab 0.0.1+lab;do
 mkdir -p "$w/pkg/DEBIAN"
 printf 'Package: ayusos-release\nVersion: %s\nArchitecture: all\nMaintainer: Test <test@example.invalid>\nDescription: Synthetic only\n' "$ver" >"$w/pkg/DEBIAN/control"
 dpkg-deb --root-owner-group -b "$w/pkg" "$w/archive/ayusos-release_${ver}_all.deb" >/dev/null
done
cp "$w/archive/ayusos-release_0.0.0+lab_all.deb" "$w/base/"
(cd "$w/base";dpkg-scanpackages --multiversion . /dev/null >Packages; echo 'synthetic preserve' >README.md;git init -q;git config user.name Lab;git config user.email test@example.invalid;git add .;git commit -qm base)
base=$(git -C "$w/base" rev-parse HEAD)
(cd "$w/archive";dpkg-scanpackages --multiversion . /dev/null >Packages;gzip -9n -c Packages >Packages.gz)
cp "$src/"{guard-approved.py,verify-subkey.py,verify_signatures.py,verify_native_apt.py,verify_lease.py,prepare_commit.py} "$w/control/"
sed -i "s/D4556BDD015EBB368A903913B9EBD8201A2EEA9E/$primary/" "$w/control/guard-approved.py"
python3 - "$w" "$base" "$primary" "$sub" <<'PY'
from datetime import datetime,UTC,timedelta
from email.utils import format_datetime
from pathlib import Path
import sys,hashlib,json
w=Path(sys.argv[1]);archive=w/'archive';d=lambda b:hashlib.sha256(b).hexdigest();now=datetime.now(UTC)
lines=['Origin: AyusOS','Label: AyusOS','Date: '+format_datetime(now),'Valid-Until: '+format_datetime(now+timedelta(days=20)),'Architectures: amd64 all','SHA256:']
for x in ('Packages','Packages.gz'):
 b=(archive/x).read_bytes();lines.append(f' {d(b)} {len(b)} {x}')
(archive/'Release').write_text('\n'.join(lines)+'\n')
a={'schema':1,'enabled':True,'repository':'julioayusoalende-hue/AyusOS-Linux','control_ref':'refs/heads/apt-v4-signing-control','base_commit':sys.argv[2],'candidate_commit':'b'*40,'workflow_id':1,'run_id':2,'artifact_id':3,'artifact_digest':'sha256:'+'1'*64,'files':{x.name:d(x.read_bytes()) for x in archive.iterdir()},'public_keyring_sha256':d((w/'control/public-ring.gpg').read_bytes()),'primary_fingerprint':sys.argv[3],'subkey_fingerprint':sys.argv[4],'approval_expires':(now+timedelta(hours=1)).isoformat()}
(w/'control'/'approval.json').write_text(json.dumps(a))
status=b'Package: ayusos-release\nStatus: install ok installed\nArchitecture: all\nVersion: 0.0.0+lab\nMaintainer: Synthetic <test@example.invalid>\nDescription: Synthetic old status\n'
(w/'fixture/status').write_bytes(status)
(w/'fixture/apt-plan.json').write_text(json.dumps({'schema':1,'baseline_status_sha256':d(status),'target_version':'0.0.1+lab','changes':{'ayusos-release':['0.0.0+lab','0.0.1+lab']}}))
PY
mkdir "$w/public";cp "$w/archive/Release" "$w/public/Release"
gp "$o" --local-user "$sub!" --digest-algo SHA256 --clearsign --output "$w/public/InRelease" "$w/public/Release"
gp "$o" --local-user "$sub!" --digest-algo SHA256 --detach-sign --output "$w/public/Release.gpg" "$w/public/Release"
(cd "$w/public";sha256sum Release InRelease Release.gpg >PUBLIC-SHA256SUMS)
python3 "$w/control/verify_signatures.py" "$w/control/approval.json" "$w/archive" "$w/control/public-ring.gpg" "$w/public"
python3 "$w/control/verify_native_apt.py" "$w/control/approval.json" "$w/fixture" "$w/archive" "$w/control/public-ring.gpg" "$w/public" local
python3 "$w/control/prepare_commit.py" "$w/control/approval.json" "$w/base" "$w/archive" "$w/public"
test "$(git -C "$w/base" show -s --format=%P HEAD)" = "$base"
test "$(git -C "$w/base" show HEAD:README.md)" = 'synthetic preserve'
echo SYNTHETIC_NATIVE_APT_GATE_AND_EXACT_LOCAL_COMMIT_PASS
