#!/bin/bash
# Prepare only a disposable checkout. No network, signing or push here.
set -Eeuo pipefail
candidate=$(realpath "${1:?candidate directory}")
site=$(realpath "${2:?apt-site checkout}")
base=d32b259b83bce472cf4f1a579c1488e15554b054
fingerprint=D4556BDD015EBB368A903913B9EBD8201A2EEA9E
test "$(git -C "$site" rev-parse HEAD)" = "$base"
test -z "$(git -C "$site" status --porcelain)"
test "$(cat "$candidate/candidate-commit.txt")" = e15949a505c88567a0b0debd40874f5aa50a4e4d
(cd "$candidate"; sha256sum -c SHA256SUMS; printf '%s  %s\n' \
  2a36f9585c48357f3b98843694f6abde1876f56597ce2fc1a26e48f455bf585d ayusos-release_2.5.0_all.deb \
  2fc0dcea0f3c93d5b136572d9832adc6896a1bc6f924c0871c25b21cb79bdb12 ayusos-post-update-health_0.1.0_all.deb | sha256sum -c)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export GNUPGHOME="$work/gnupg"
mkdir -m 700 "$GNUPGHOME"
test "$(gpg --batch --show-keys --with-colons "$site/ayusos-archive.asc" 2>/dev/null | awk -F: '$1=="fpr"{print $10;exit}')" = "$fingerprint"
gpg --batch --yes --dearmor -o "$work/verify.gpg" "$site/ayusos-archive.asc"
gpg --batch --no-default-keyring --keyring "$work/verify.gpg" --decrypt "$site/InRelease" >"$work/old-signed-Release"
python3 - "$work/old-signed-Release" "$site/Release" <<'PYRELEASE'
import sys
from pathlib import Path
a,b=map(lambda p:Path(p).read_bytes(),sys.argv[1:])
# GnuPG clearsign adds one final newline; every metadata byte is identical.
assert a in (b,b+b'\n')
PYRELEASE
gpg --batch --no-default-keyring --keyring "$work/verify.gpg" --verify "$site/Release.gpg" "$site/Release"
(cd "$site"; printf '%s  %s\n' \
  e2a2475189893e81b1e833bae1cc5baa8d4c96d2a814ace3ca01a71a9b5bd609 Packages \
  1933ff39ae98b83db06905fe0ba209b2c9ec30a4d5c0c879e493e01a86e4017c Packages.gz \
  600d5b0c8e770762dad9134f4f4c5a6feb10709453253bed5601115d331d983c Release \
  90838390cf097bd854732f266663e16d690a4e5d10a7859274bdc2dc25034adc InRelease \
  35576d885a43711317ee7763531a4dce8f772bee6bdbe43c8f00d59a15a870cd Release.gpg \
  f5d34fd36e5621ae078321851d5eb1858b74fda325ea8c77865177798e90f128 ayusos-archive.asc \
  c7147734292b08a63655b630265be1a1ffb25f11077b9b04fdc77516a3d0f269 README.md \
  bec9e9d917dbcb4df340f091c5e610923af69870719d6a755a40ff474cecafef ayusos-release_1.5.1_all.deb \
  ae0f4d9b5e649ce46bda0a0748a1aaca9a450095c5a6b183cc9023fe13f389eb ayusos-release_2.0_all.deb \
  275c78cb793afd973e8c8e3f134cc718e59cb7bb1d90179bf2e74ce750e6593f ayusos-release_2.0.1_all.deb | sha256sum -c)
gzip -dc "$site/Packages.gz" | cmp - "$site/Packages"
test "$(dpkg-deb -f "$candidate/ayusos-release_2.5.0_all.deb" Package)" = ayusos-release
test "$(dpkg-deb -f "$candidate/ayusos-release_2.5.0_all.deb" Version)" = 2.5.0
dpkg-deb -f "$candidate/ayusos-release_2.5.0_all.deb" Depends | grep -F 'ayusos-post-update-health (>= 0.1.0)'
test "$(dpkg-deb -f "$candidate/ayusos-post-update-health_0.1.0_all.deb" Package)" = ayusos-post-update-health
test "$(dpkg-deb -f "$candidate/ayusos-post-update-health_0.1.0_all.deb" Version)" = 0.1.0
mkdir "$work/new"
for f in ayusos-release_2.5.0_all.deb ayusos-post-update-health_0.1.0_all.deb; do
  test ! -e "$site/$f"
  cp -- "$candidate/$f" "$work/new/$f"
done
(cd "$work/new"; dpkg-scanpackages --multiversion . /dev/null > "$work/new.Packages")
cp "$site/Packages" "$work/old.Packages"
# Append only the new stanzas; retain all previous package index bytes.
cat "$work/old.Packages" "$work/new.Packages" > "$site/Packages"
cp -- "$work/new/"*.deb "$site/"
gzip -9n -c "$site/Packages" > "$site/Packages.gz"
python3 - "$site" "$work/old.Packages" <<'PY'
from pathlib import Path
from datetime import datetime, UTC
from email.utils import format_datetime
import hashlib,sys,gzip
site=Path(sys.argv[1]); old=Path(sys.argv[2]).read_bytes()
raw=(site/'Packages').read_bytes()
assert raw.startswith(old)
assert gzip.decompress((site/'Packages.gz').read_bytes())==raw
records=[]
for stanza in raw.decode().strip().split('\n\n'):
    d=dict(line.split(': ',1) for line in stanza.splitlines() if not line.startswith((' ','\t')))
    f=site/d['Filename']
    assert f.parent==site and f.is_file() and not f.is_symlink()
    assert int(d['Size'])==f.stat().st_size
    assert hashlib.sha256(f.read_bytes()).hexdigest()==d['SHA256']
    records.append((d['Package'],d['Version']))
assert set(records)=={('ayusos-release','1.5.1'),('ayusos-release','2.0'),('ayusos-release','2.0.1'),('ayusos-release','2.5.0'),('ayusos-post-update-health','0.1.0')} and len(records)==5,records
lines=["Origin: AyusOS","Label: AyusOS","Architectures: amd64 all","Description: Canal estable de AyusOS Linux","Date: "+format_datetime(datetime.now(UTC))]
for heading,alg in (("MD5Sum","md5"),("SHA1","sha1"),("SHA256","sha256"),("SHA512","sha512")):
    lines.append(heading+":")
    for name in ("Packages","Packages.gz"):
        data=(site/name).read_bytes()
        lines.append(" "+hashlib.new(alg,data).hexdigest()+" "+str(len(data)).rjust(16)+" "+name)
(site/'Release').write_text("\n".join(lines)+"\n")
print("EXACT_TWO_PACKAGES_OLD_INDEX_BYTE_PRESERVED_PASS",records)
PY
# Old signatures intentionally retained until authorized signing step.
echo UNSIGNED_PREPARATION_ONLY_PASS
