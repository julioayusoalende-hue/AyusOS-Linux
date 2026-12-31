#!/bin/bash
# Disposable synthetic keys and file:// APT only. No package install or production access.
set -Eeuo pipefail
export LC_ALL=C
gpgv_bin=${1:?path to Debian 13 gpgv}
helpers=$(cd "$(dirname "$0")" && pwd)
w=$(mktemp -d)
cleanup() { for h in "$w/"*home; do test -d "$h" && GNUPGHOME="$h" gpgconf --kill gpg-agent >/dev/null 2>&1 || :; done; rm -rf -- "$w"; }
trap cleanup EXIT
mkdir -m 700 "$w/"{primaryhome,signerhome,otherhome,expiredhome,verifyhome}
gp() { local h=$1; shift; GNUPGHOME="$h" gpg --batch --yes --pinentry-mode loopback --passphrase '' "$@"; }
fpr() { gp "$1" --with-colons --list-keys | awk -F: '$1=="fpr"{print $10;exit}'; }
subfpr() { gp "$1" --with-colons --list-keys | awk -F: '$1=="sub"{x=1;next} x&&$1=="fpr"{print $10;exit}'; }
export_key() { gp "$1" --export "$2" >"$3"; }
p="$w/primaryhome"; online="$w/signerhome"; other="$w/otherhome"; ex="$w/expiredhome"
gp "$p" --quick-generate-key 'SYNTHETIC AyusOS archive laboratory only' ed25519 cert,sign 3y
primary=$(fpr "$p"); export_key "$p" "$primary" "$w/old.gpg"
gp "$p" --quick-add-key "$primary" ed25519 sign 1y
sub=$(subfpr "$p"); test "$sub" != "$primary"
export_key "$p" "$primary" "$w/new.gpg"
gp "$p" --export-secret-subkeys "$sub!" | gp "$online" --import
gp "$online" --with-colons --with-keygrip --list-secret-keys
printf 'local synthetic proof\n' >"$w/probe"
if gp "$online" --local-user "$primary!" --detach-sign -o "$w/forbidden-primary.sig" "$w/probe"; then echo 'FAIL: primary usable online'; exit 2; fi
if gp "$online" --quick-add-key "$primary" ed25519 sign 1d; then echo 'FAIL: online can certify'; exit 2; fi
gp "$online" --local-user "$sub!" --detach-sign -o "$w/probe.sig" "$w/probe"
"$gpgv_bin" --keyring "$w/new.gpg" "$w/probe.sig" "$w/probe"
if "$gpgv_bin" --keyring "$w/old.gpg" "$w/probe.sig" "$w/probe"; then echo 'FAIL: old keyring trusts unknown subkey'; exit 2; fi
echo ONLINE_SIGNING_SUBKEY_ONLY_AND_OLD_RING_DENIAL_PASS
gp "$other" --quick-generate-key 'SYNTHETIC untrusted signer only' ed25519 cert,sign 1y
otherf=$(fpr "$other")
# Build small packages, not install them. Store keyring only inside bridge DEB.
make_pkg() {
  local repo=$1 name=$2 version=$3 depends=$4
  local stage="$w/pkg"
  rm -rf "$stage"; mkdir -p "$stage/DEBIAN"
  printf 'Package: %s\nVersion: %s\nArchitecture: all\nMaintainer: Test <test@example.invalid>\nDescription: Synthetic isolated test only\n' "$name" "$version" > "$stage/DEBIAN/control"
  if test -n "$depends"; then printf 'Depends: %s\n' "$depends" >>"$stage/DEBIAN/control"; fi
  if test "$name" = ayusos-lab-bridge; then
    mkdir -p "$stage/usr/share/keyrings"; cp "$w/new.gpg" "$stage/usr/share/keyrings/ayusos-lab-v4.gpg"
  fi
  dpkg-deb --root-owner-group -b "$stage" "$repo/${name}_${version}_all.deb" >/dev/null
}
make_repo() {
  local repo=$1 until=${2:-+30 days}
  (cd "$repo"; dpkg-scanpackages --multiversion . /dev/null > Packages; gzip -9n -c Packages > Packages.gz)
  python3 - "$repo" "$until" <<'PY'
import hashlib,sys,subprocess
from pathlib import Path
from datetime import datetime,UTC
from email.utils import format_datetime
p=Path(sys.argv[1])
valid=subprocess.check_output(['date','-u','-d',sys.argv[2],'-R'],text=True).strip()
lines=['Origin: AyusOS Synthetic Lab','Label: AyusOS Synthetic Lab','Architectures: amd64 all','Date: '+format_datetime(datetime.now(UTC)),'Valid-Until: '+valid,'SHA256:']
for name in ('Packages','Packages.gz'):
 d=(p/name).read_bytes(); lines.append(' '+hashlib.sha256(d).hexdigest()+f' {len(d)} {name}')
(p/'Release').write_text('\n'.join(lines)+'\n')
PY
}
sign_repo() {
 local repo=$1 home=$2 signer=$3
 gp "$home" --local-user "$signer!" --digest-algo SHA256 --clearsign --output "$repo/InRelease" "$repo/Release"
 gp "$home" --local-user "$signer!" --digest-algo SHA256 --detach-sign --output "$repo/Release.gpg" "$repo/Release"
}
mkdir "$w/"{v3,v4,unauthorized,wrong-primary,stale,expired,revoked}
make_pkg "$w/v3" ayusos-lab-bridge 1.1 ''
make_repo "$w/v3" '+365 days'; sign_repo "$w/v3" "$p" "$primary"
make_pkg "$w/v4" ayusos-lab-release 2.0 'ayusos-lab-bridge (>= 1.1)'
make_repo "$w/v4"; sign_repo "$w/v4" "$online" "$sub"
cp "$w/v4/"*.deb "$w/unauthorized/"
make_repo "$w/unauthorized"; sign_repo "$w/unauthorized" "$other" "$otherf"
cp "$w/v4/"*.deb "$w/wrong-primary/"
make_repo "$w/wrong-primary"; sign_repo "$w/wrong-primary" "$p" "$primary"
cp "$w/v4/"*.deb "$w/stale/"
make_repo "$w/stale" '-1 day'; sign_repo "$w/stale" "$online" "$sub"
# Exact old v3 package status; APT state/cache/config confined to disposable lab.
cat >"$w/status-old" <<'STATUS'
Package: ayusos-lab-bridge
Status: install ok installed
Architecture: all
Version: 1.0
Maintainer: Synthetic <test@example.invalid>
Description: Synthetic old status

Package: ayusos-lab-release
Status: install ok installed
Architecture: all
Version: 1.0
Maintainer: Synthetic <test@example.invalid>
Description: Synthetic old status

STATUS
sed '0,/Version: 1.0/s//Version: 1.1/' "$w/status-old" >"$w/status-new"
apt_case() {
 local name=$1 repo=$2 ring=$3 pin=$4 status=$5 expected=$6
 local c="$w/case-$name"; mkdir -p "$c"/{lists/partial,cache/archives/partial,empty,log,downloads}
 cp "$status" "$c/status"
 APT_CONFIG="$c/apt.conf"
 cat >"$c/source.sources" <<SRC
Types: deb
URIs: file:$repo
Suites: ./
Signed-By: $ring $pin
SRC
 cat >"$c/apt.conf" <<CONF
Dir::Etc::main "$c/empty/none";
Dir::Etc::parts "$c/empty";
Dir::Etc::sourcelist "$c/source.sources";
Dir::Etc::sourceparts "$c/empty";
Dir::State::status "$c/status";
Dir::State::lists "$c/lists";
Dir::Cache "$c/cache";
Dir::Log "$c/log";
APT::Sandbox::User "$(id -un)";
APT::Update::Error-Mode "any";
Acquire::Languages "none";
Acquire::AllowInsecureRepositories "false";
APT::Get::AllowUnauthenticated "false";
Acquire::Check-Valid-Until "true";
CONF
 if APT_CONFIG="$c/apt.conf" /usr/bin/apt-get update >"$c/update.log" 2>&1; then
   cat "$c/update.log"
   test "$expected" = pass || test "$expected" = observe || { echo "FAIL: $name accepted"; exit 3; }
   echo "APT_CASE_${name}_OBSERVED_ACCEPTED"
 else
   cat "$c/update.log"
   test "$expected" = deny || test "$expected" = observe || { echo "FAIL: $name denied"; exit 3; }
   echo "APT_CASE_${name}_OBSERVED_DENIED"
 fi
 echo "APT_CASE_${name}_${expected}_PASS"
}
apt_case bridge_old_ring "$w/v3" "$w/old.gpg" "" "$w/status-old" pass
# Debian 13 sqv currently compares literal fingerprint including !; record compatibility.
apt_case apt3_exact_primary_bang_compatibility "$w/v3" "$w/old.gpg" "$primary!" "$w/status-old" observe
c="$w/case-bridge_old_ring"
APT_CONFIG="$c/apt.conf" /usr/bin/apt-get -s --no-remove install ayusos-lab-bridge=1.1 | tee "$c/plan"
grep '^Inst ayusos-lab-bridge \[1.0\] (1.1 ' "$c/plan"
if grep '^Remv ' "$c/plan"; then exit 3; fi
(cd "$c/downloads"; APT_CONFIG="$c/apt.conf" /usr/bin/apt-get download ayusos-lab-bridge=1.1)
cmp "$c/downloads/ayusos-lab-bridge_1.1_all.deb" "$w/v3/ayusos-lab-bridge_1.1_all.deb"
dpkg-deb -x "$c/downloads/ayusos-lab-bridge_1.1_all.deb" "$w/migrated"
cmp "$w/migrated/usr/share/keyrings/ayusos-lab-v4.gpg" "$w/new.gpg"
echo AUTHENTICATED_BRIDGE_PACKAGE_KEYRING_PASS
apt_case v4_old_ring "$w/v4" "$w/old.gpg" "" "$w/status-old" deny
apt_case v4_new_ring "$w/v4" "$w/migrated/usr/share/keyrings/ayusos-lab-v4.gpg" "" "$w/status-new" pass
c="$w/case-v4_new_ring"
APT_CONFIG="$c/apt.conf" /usr/bin/apt-get -s --no-remove install ayusos-lab-release=2.0 | tee "$c/plan"
grep '^Inst ayusos-lab-release \[1.0\] (2.0 ' "$c/plan"
if grep '^Remv ' "$c/plan"; then exit 3; fi
echo V4_MIGRATED_EXACT_DEPENDENCIES_NO_REMOVALS_PASS
python3 "$helpers/verify-subkey.py" "$gpgv_bin" "$w/new.gpg" "$primary" "$sub" "$w/v4/Release" "$w/v4/Release.gpg"
python3 "$helpers/transition-lab.py" "$w/transition-root" "file:$w/v3" "file:$w/v4" "$w/old.gpg" "$w/new.gpg" "$sub"
# APT uses the actual generated two-field Signed-By source after migration.
cp "$w/transition-root/etc/apt/sources.list.d/ayusos.sources" "$c/source.sources"
APT_CONFIG="$c/apt.conf" /usr/bin/apt-get update
echo ACTUAL_APT_ACCEPTS_CONSENT_MIGRATED_SOURCE_PASS
apt_case unauthorized "$w/unauthorized" "$w/new.gpg" "" "$w/status-new" deny
# APT trusts the offline primary explicitly retained in dedicated ring.
apt_case offline_primary_trusted_root "$w/wrong-primary" "$w/new.gpg" "" "$w/status-new" pass
# The operational signing gate, however, requires the exact operational subkey.
if python3 "$helpers/verify-subkey.py" "$gpgv_bin" "$w/new.gpg" "$primary" "$sub" "$w/wrong-primary/Release" "$w/wrong-primary/Release.gpg"; then echo 'FAIL: operational verifier accepted primary signature'; exit 3; fi
echo STRICT_OPERATIONAL_REJECTS_PRIMARY_PASS
apt_case expired_release "$w/stale" "$w/new.gpg" "" "$w/status-new" deny
# A separate historical key generated and signed while its subkey was valid.
oldtime=$(date -u -d '30 days ago' +%s)
gp "$ex" --faked-system-time "$oldtime" --quick-generate-key 'SYNTHETIC expired-subkey archive only' ed25519 cert,sign 3y
expired_primary=$(fpr "$ex")
gp "$ex" --faked-system-time "$((oldtime+60))" --quick-add-key "$expired_primary" ed25519 sign 1d
expired_sub=$(subfpr "$ex"); export_key "$ex" "$expired_primary" "$w/expired.gpg"
cp "$w/v4/"*.deb "$w/expired/"
make_repo "$w/expired"
gp "$ex" --faked-system-time "$((oldtime+120))" --local-user "$expired_sub!" --digest-algo SHA256 --clearsign --output "$w/expired/InRelease" "$w/expired/Release"
gp "$ex" --faked-system-time "$((oldtime+120))" --local-user "$expired_sub!" --digest-algo SHA256 --detach-sign --output "$w/expired/Release.gpg" "$w/expired/Release"
if python3 "$helpers/verify-subkey.py" "$gpgv_bin" "$w/expired.gpg" "$expired_primary" "$expired_sub" "$w/expired/Release" "$w/expired/Release.gpg"; then echo 'FAIL: strict verifier accepted expired key'; exit 3; fi
echo STRICT_EXPIRED_SUBKEY_REJECTED_PASS
# Actual APT policy may accept historically-valid signatures; observe honestly.
if (apt_case expired_subkey "$w/expired" "$w/expired.gpg" "" "$w/status-new" deny); then
 echo APT_EXPIRED_SUBKEY_DENIED
else
 echo APT_HISTORICALLY_VALID_SIGNATURE_ACCEPTANCE_REQUIRES_EXPIRY_POLICY
fi
# Revoke the sole signing subkey with the offline primary. Never export secrets.
printf 'key 1\nrevkey\ny\n0\n\ny\nsave\n' | GNUPGHOME="$p" gpg --batch --yes --command-fd 0 --status-fd 2 --edit-key "$primary"
export_key "$p" "$primary" "$w/revoked.gpg"
gp "$p" --with-colons --list-keys "$primary" | grep '^sub:r:'
if python3 "$helpers/verify-subkey.py" "$gpgv_bin" "$w/revoked.gpg" "$primary" "$sub" "$w/v4/Release" "$w/v4/Release.gpg"; then echo 'FAIL: strict verifier accepted revoked key'; exit 3; fi
echo STRICT_REVOKED_SUBKEY_REJECTED_PASS
apt_case revoked_subkey "$w/v4" "$w/revoked.gpg" "" "$w/status-new" deny
echo SYNTHETIC_LAB_COMPLETE
