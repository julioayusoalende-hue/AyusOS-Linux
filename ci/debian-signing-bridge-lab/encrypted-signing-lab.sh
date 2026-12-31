#!/bin/bash
# Ephemeral encrypted keys, two distinct synthetic passphrases. Never real secret.
set -Eeuo pipefail
export LC_ALL=C
test -f /.dockerenv
src=$(cd "$(dirname "$0")" && pwd)
w=$(mktemp -d)
trap 'for h in "$w/"*home; do test -d "$h" && GNUPGHOME="$h" gpgconf --kill gpg-agent >/dev/null 2>&1 || :; done; rm -rf "$w"' EXIT
mkdir -m 700 "$w/primaryhome" "$w/rewraphome" "$w/checkhome"
p="$w/primaryhome";r="$w/rewraphome";c="$w/checkhome"
# Literal strings here are synthetic test values, never real secret.
old='SYNTHETIC-only-primary-passphrase-71a';op='SYNTHETIC-only-separate-operational-42z'
gp(){ local home=$1 pw=$2;shift 2;GNUPGHOME="$home" gpg --batch --yes --pinentry-mode loopback --passphrase-fd 3 "$@" 3< <(printf '%s\n' "$pw"); }
gp "$p" "$old" --quick-generate-key 'SYNTHETIC encrypted primary' ed25519 cert,sign 3y
primary=$(gp "$p" "$old" --with-colons --list-keys | awk -F: '$1=="fpr"{print $10;exit}')
gp "$p" "$old" --quick-add-key "$primary" ed25519 sign 1y
sub=$(gp "$p" "$old" --with-colons --list-keys | awk -F: '$1=="sub"{x=1;next} x&&$1=="fpr"{print $10;exit}')
gp "$p" "$old" --export "$primary" >"$w/ring.gpg"
gp "$p" "$old" --export-secret-subkeys "$sub!" | gp "$r" "$old" --import
# Isolated keyring contains only the subkey, so passphrase change cannot
# re-wrap the primary. Normal user operation uses pinentry, not this fixture.
GNUPGHOME="$r" gpgconf --kill gpg-agent
rc=0
printf '%s\n%s\n%s\n' "$old" "$op" "$op" | GNUPGHOME="$r" gpg --batch --yes --pinentry-mode loopback --command-fd 0 --status-fd 2 --passwd "$sub!" 2>"$w/rewrap-status" || rc=$?
# GnuPG 2.4.7 iterates the absent primary stub even with exact subkey
# selector, reports missing primary and SUCCESS keyedit.passwd for actual
# subkey, and exits 2. Accept only this identified result; independent
# postconditions prove old invalid/new valid in fresh agent and export.
if test "$rc" != 0; then
 test "$rc" = 2
 test "$(grep -c 'error changing passphrase: No secret key' "$w/rewrap-status")" = 1
 grep -F '[GNUPG:] SUCCESS keyedit.passwd' "$w/rewrap-status"
 ! grep -E 'Bad passphrase|Invalid passphrase|Operation cancelled' "$w/rewrap-status"
fi
GNUPGHOME="$r" gpgconf --kill gpg-agent
printf 'synthetic change proof\n' >"$w/probe"
if gp "$r" "$old" --local-user "$sub!" --detach-sign -o "$w/bad.sig" "$w/probe"; then echo 'FAIL old passphrase still works';exit 1;fi
GNUPGHOME="$r" gpgconf --kill gpg-agent
gp "$r" "$op" --local-user "$sub!" --detach-sign -o "$w/good.sig" "$w/probe"
gpgv --keyring "$w/ring.gpg" "$w/good.sig" "$w/probe"
echo SYNTHETIC_OPERATIONAL_PASSPHRASE_REWRAP_PASS
gp "$r" "$op" --armor --export-secret-subkeys "$sub!" | gp "$c" "$op" --import
# Recheck exported secret packet imports as subkey only on clean verifier.
GNUPGHOME="$c" gpgconf --kill gpg-agent
if gp "$c" "$op" --local-user "$primary!" --detach-sign -o "$w/bad-primary.sig" "$w/probe";then echo 'FAIL primary usable';exit 1;fi
GNUPGHOME="$c" gpgconf --kill gpg-agent
if gp "$c" "$old" --local-user "$sub!" --detach-sign -o "$w/bad-export.sig" "$w/probe";then echo 'FAIL export accepts old passphrase';exit 1;fi
gp "$c" "$op" --local-user "$sub!" --detach-sign -o "$w/good-export.sig" "$w/probe"
gpgv --keyring "$w/ring.gpg" "$w/good-export.sig" "$w/probe"
echo SYNTHETIC_ENCRYPTED_SUBKEY_ONLY_EXPORT_PASS
# Execute exact signer/verifier model with synthetic primary pin only.
mkdir "$w/control" "$w/archive"
cp "$src/"{guard-approved.py,verify-subkey.py,verify_signatures.py} "$w/control/"
cp "$src/sign-reviewed-release.sh.example" "$w/control/sign-reviewed-release.sh"
sed -i "s/D4556BDD015EBB368A903913B9EBD8201A2EEA9E/$primary/" "$w/control/guard-approved.py"
cp "$w/ring.gpg" "$w/control/public-ring.gpg"
python3 - "$w" "$primary" "$sub" <<'PY'
from datetime import datetime,UTC,timedelta
from email.utils import format_datetime
from pathlib import Path
import sys,hashlib,gzip,json
w=Path(sys.argv[1]);a=w/'archive';d=lambda b:hashlib.sha256(b).hexdigest()
deb=b'SYNTHETIC package bytes; signing test, no install';name='synthetic-key-lab_0.0.1_all.deb'
(a/name).write_bytes(deb)
p=f'Package: synthetic-key-lab\nVersion: 0.0.1\nFilename: ./{name}\nSize: {len(deb)}\nSHA256: {d(deb)}\n'.encode()
(a/'Packages').write_bytes(p);(a/'Packages.gz').write_bytes(gzip.compress(p,mtime=0))
n=datetime.now(UTC)
lines=['Origin: AyusOS','Label: AyusOS','Date: '+format_datetime(n),'Valid-Until: '+format_datetime(n+timedelta(days=20)),'SHA256:']
for x in ('Packages','Packages.gz'):
 b=(a/x).read_bytes();lines.append(f' {d(b)} {len(b)} {x}')
(a/'Release').write_text('\n'.join(lines)+'\n')
approval={'schema':1,'enabled':True,'repository':'julioayusoalende-hue/AyusOS-Linux','control_ref':'refs/heads/apt-v4-signing-control','base_commit':'a'*40,'candidate_commit':'b'*40,'workflow_id':1,'run_id':2,'artifact_id':3,'artifact_digest':'sha256:'+'1'*64,'files':{x.name:d(x.read_bytes()) for x in a.iterdir()},'public_keyring_sha256':d((w/'ring.gpg').read_bytes()),'primary_fingerprint':sys.argv[2],'subkey_fingerprint':sys.argv[3],'approval_expires':(n+timedelta(hours=1)).isoformat()}
(w/'control'/'approval.json').write_text(json.dumps(approval))
PY
# Synthetic encrypted key and passphrase in scoped env, key never printed/artifacted.
export DEBIAN_APT_OPERATIONAL_SUBKEY="$(gp "$r" "$op" --armor --export-secret-subkeys "$sub!")"
export DEBIAN_APT_OPERATIONAL_PASSPHRASE="$op"
GITHUB_REF=refs/heads/apt-v4-signing-control GITHUB_EVENT_NAME=workflow_dispatch bash "$w/control/sign-reviewed-release.sh" "$w/control" "$w/archive/Release" "$w/control/public-ring.gpg" "$w/public"
unset DEBIAN_APT_OPERATIONAL_SUBKEY DEBIAN_APT_OPERATIONAL_PASSPHRASE
python3 "$w/control/verify_signatures.py" "$w/control/approval.json" "$w/archive" "$w/control/public-ring.gpg" "$w/public"
echo EXACT_SIGNER_ENCRYPTED_SYNTHETIC_SUBKEY_ONLY_PASS
