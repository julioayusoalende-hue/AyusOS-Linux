#!/bin/bash
set -Eeuo pipefail
test "$GITHUB_ACTIONS" = true
test "$GITHUB_REF" = refs/heads/ci/restart-review-015-release-package
source_sha=99ab1c488fbd7c3c291e306d97f3dbcdc4a4213c
stable=66d1c2e53e9cd8251a3db5c287ffa9223ce24382
software=ebe14e3681a672ed9440ea39f7a98df0ad777fee
repo=https://github.com/julioayusoalende-hue/AyusOS-Rolling.git
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0="$PWD"
test "$(git rev-parse "$source_sha^{tree}")" = 5f4491c1339d505d6850e6100b72fb1e00928f8f
test "$(git rev-parse HEAD^)" = "$source_sha"
test "$(git -C software rev-parse HEAD)" = "$software"
test "$(git -C software rev-parse HEAD^{tree})" = 10cd64e61370eb1b3569ba5fb097793a96d2dc4c
test "$(git ls-remote "$repo" refs/heads/pacman-repo|cut -f1)" = "$stable"
pub=branding/packages/ayusos.asc
gpg --dearmor <"$pub" >public.gpg
test "$(gpg --show-keys --with-colons "$pub"|awk -F: '$1=="fpr"&&!n++{print $10}')" = 6CE1E4751A400903E43BE89C57F5D9D9BB75A13D
git init -q --bare prior.git
git -C prior.git remote add origin "$repo"
git -C prior.git config remote.origin.promisor true
git -C prior.git config remote.origin.partialclonefilter blob:none
git -C prior.git fetch --depth 1 --filter=blob:none origin "$stable"
mkdir prior
fetch(){ git -C prior.git cat-file blob "$stable:x86_64/$1" >"prior/$1"; }
for f in ayusos.db ayusos.files; do fetch "$f";fetch "$f.sig";gpgv --keyring "$PWD/public.gpg" "prior/$f.sig" "prior/$f";done
fetch input.lock
apps=ayusos-apps-2026.12.31.1-1.529521103080001-x86_64.pkg.tar.zst
brand=ayusos-branding-2026.12.30.113-1.528639532580001-x86_64.pkg.tar.zst
for f in "$apps" "$brand"; do fetch "$f";fetch "$f.sig";gpgv --keyring "$PWD/public.gpg" "prior/$f.sig" "prior/$f";done
printf '%s  %s\n' 7a7d632073cd08f6fda9ee6f8e98172eebee3d6adc8e29c4be6e365107ca6663 "prior/$apps" b39112827a44de34eae6753571420bd1d4b6490a9a3315e248cdf8b976b05658 "prior/$brand" | sha256sum --strict -c -
echo VERIFIED_STABLE_SIGNED_BASE_BYTES_PASS
bash tests/software-contract.sh
bash tests/center-sources.sh
bash branding/apps/resolve-upstream.sh >upstream.tsv
# No unrelated upstream/ABI change allowed; previous signed lock is exact.
python3 - <<'PY'
from pathlib import Path
old=Path('prior/input.lock').read_text().splitlines(); new=Path('upstream.tsv').read_text().splitlines()
assert [x for x in old if '|' in x and not x.startswith('software|')]==[x for x in new if not x.startswith('software|')]
assert [x for x in new if x.startswith('software|')]==['software|cachyos-packageinstaller|2.1.0-1|https://github.com/julioayusoalende-hue/AyusOS-Software.git|ebe14e3681a672ed9440ea39f7a98df0ad777fee']
PY
for n in pacman glibc glib2 qt6-base qt6-declarative appstream-qt flatpak rust; do
  test "$(pacman -Q "$n")" = "$(grep -E "^$n " prior/input.lock)"
done
test "gtk3 $(pkg-config --modversion gtk+-3.0)" = "$(grep '^gtk3 ' prior/input.lock)"
test "$(pacman -Spdd --print-format '%n %v' cachyos/cachyos-hooks)" = "$(grep '^cachyos-hooks ' prior/input.lock)"
# Same official upstream package metadata as the standard build.sh.
mapfile -t upstream_packages < <(awk -F'|' '$1 != "software" {print "cachyos/"$2}' upstream.tsv)
pacman -Swdd --noconfirm "${upstream_packages[@]}" cachyos/cachyos-hooks
# Compile the exact official Release build sequence, not CI's debug-bearing
# RelWithDebInfo stage. Use unmodified production commands and run CTest
# against the actual binaries that will be staged, packaged and native-tested.
mkdir -p builds/software
cp -a software/. builds/software/
test "$(git -C builds/software rev-parse HEAD)" = "$software"
build_root="$PWD/builds"
jobs=3
export build_root jobs
python3 - <<'PY2'
from pathlib import Path
src=Path('branding/apps/build.sh').read_text()
a=src.index('cmake -S "$build_root/software"')
b=src.index('cmake -S "$build_root/planificador"',a)
seq=src[a:b]
assert '-DCMAKE_BUILD_TYPE=Release' in seq and 'ctest' in seq and 'packaging/stage.sh' in seq
Path('release-sequence.sh').write_text('set -Eeuo pipefail\n'+seq)
PY2
bash release-sequence.sh
echo EXACT_STANDARD_RELEASE_CTEST_STAGE_PASS
cmp software/packaging/version.tsv builds/software/stage/usr/share/ayusos-software/build/version.tsv
cmp software/packaging/source-pins.tsv builds/software/stage/usr/share/ayusos-software/build/source-pins.tsv
test -x builds/software/stage/usr/lib/ayusos/software-commit
sha256sum builds/software/stage/usr/lib/ayusos/software-commit
(
 cd builds/software/stage
 find usr -type f -print0 | sort -z | xargs -0 sha256sum
) >RELEASE_STAGE_SHA256SUMS
# Unrelated compiled ELF files are taken byte-exact from already official
# signed package, not recompiled or replaced manually inside a package.
mkdir unpack
bsdtar -xf "prior/$apps" -C unpack
mkdir -p builds/bienvenida/build/src builds/kernel/build builds/planificador/build builds/planificador/prefix/lib
cp -a unpack/usr/bin/cachyos-hello builds/bienvenida/build/src/
cp -a unpack/usr/bin/cachyos-kernel-manager builds/kernel/build/
cp -a unpack/usr/bin/scx-manager builds/planificador/build/
cp -a unpack/usr/lib/libscxctl-ui.so* builds/planificador/prefix/lib/
# Use the exact established build.sh apps staging prefix and unmodified
# split recipe/package_ayusos-apps function. Stop before irrelevant branding,
# Limine and other builds. The split's unused branding staging is from the
# already signed stable archive; discard its temporary output, never install.
python3 - <<'PY'
from pathlib import Path
s=Path('branding/packages/build.sh').read_text()
mark='profile="$stage/branding/usr/share/ayusos-profile"'
assert s.count(mark)==1
prefix=s.split(mark)[0]
assert 'packaging/install-updater.sh' in prefix and 'Colisión del staging' in prefix
tail=r'''
mkdir -p "$stage/branding"
bsdtar -xf "$AYUSOS_PRIOR_BRANDING" -C "$stage/branding" --exclude .PKGINFO --exclude .BUILDINFO --exclude .MTREE --exclude .INSTALL
cp "$project/branding/packages/ayusos-branding.install" "$stage/"
cp "$project/branding/packages/PKGBUILD" "$stage/PKGBUILD"
bump_pkgrel "$stage/PKGBUILD"
(cd "$stage" && PKGDEST="$output" makepkg --nodeps --noconfirm)
'''
p=Path('branding/packages/build-restart-review-015-lab.sh');p.write_text(prefix+tail)
PY
# Source packaging script's split recipe was not edited; candidate lab script
# is generated only on this disposable runner.
useradd --create-home builder
mkdir candidate signed-lab
chown -R builder:builder builds candidate
# Build script wants a path for the alternate distro even if unused prefix.
mkdir empty-debian
version=2026.12.31.2
test "$(vercmp "$version" 2026.12.31.1)" = 1
suffix=$(printf '%s%04d' "$GITHUB_RUN_ID" "$GITHUB_RUN_ATTEMPT")
runuser -u builder -- env AYUSOS_UPSTREAM_MANIFEST="$PWD/upstream.tsv" AYUSOS_PACKAGE_VERSION="$version" AYUSOS_RELEASE_SUFFIX="$suffix" AYUSOS_PRIOR_BRANDING="$PWD/prior/$brand" bash branding/packages/build-restart-review-015-lab.sh "$PWD/builds" /var/cache/pacman/pkg "$PWD/candidate" "$PWD/empty-debian"
pkg=(candidate/ayusos-apps-*.pkg.tar.zst)
test "${#pkg[@]}" = 1 && test -f "${pkg[0]}"
read -r name newver < <(pacman -Qp "${pkg[0]}")
test "$name" = ayusos-apps
test "$(vercmp "$newver" 2026.12.31.1-1.529521103080001)" = 1
# Exact app artifact contains the helper tested in source CI, not a manual
# replacement. All other app ELF payload is verified byte-for-byte.
mkdir new-unpack
bsdtar -xf "${pkg[0]}" -C new-unpack
cmp builds/software/stage/usr/lib/ayusos/software-commit new-unpack/usr/lib/ayusos/software-commit
for f in usr/bin/cachyos-hello usr/bin/cachyos-kernel-manager usr/bin/scx-manager;do cmp "unpack/$f" "new-unpack/$f";done
for f in unpack/usr/lib/libscxctl-ui.so*;do n=${f#unpack/}; if [[ -L $f ]];then test "$(readlink "$f")" = "$(readlink "new-unpack/$n")";else cmp "$f" "new-unpack/$n";fi;done
grep -Fxq 'ayusos-software|0.1.5' new-unpack/usr/share/ayusos-software/build/version.tsv
bsdtar -xOf "${pkg[0]}" .PKGINFO | grep -Fx 'depend = ayusos-control-center>=1.0.0-13'
python3 - <<'PY'
from pathlib import Path
from collections import defaultdict
def fields(p):
 d=defaultdict(list)
 for l in p.read_text().splitlines():
  if ' = ' in l and not l.startswith('#'):
   k,v=l.split(' = ',1);d[k].append(v)
 return {k:v for k,v in d.items() if k not in ('pkgver','builddate','size','packager')}
a=fields(Path('unpack/.PKGINFO'));b=fields(Path('new-unpack/.PKGINFO'))
assert a==b,(a,b)
PY
echo EXACT_NATIVE_PACKAGING_STAGE_AND_METADATA_PASS
cp "${pkg[0]}" signed-lab/
# Only synthetic one-use key in a disposable runner. Private material is
# never exported or included in artifacts, no access to production signing.
export GNUPGHOME=$(mktemp -d)
chmod 700 "$GNUPGHOME"
trap 'rm -rf -- "$GNUPGHOME"' EXIT
gpg --batch --pinentry-mode loopback --passphrase '' --quick-gen-key 'AyusOS restart review 015 disposable lab <lab@example.invalid>' ed25519 sign 1d
key=$(gpg --batch --with-colons --list-secret-keys|awk -F: '$1=="fpr"{print $10;exit}')
[[ $key =~ ^[A-F0-9]{40}$ ]]
gpg --export "$key" >signed-lab/test.gpg
printf '%s\n' "$key" >signed-lab/FINGERPRINT
(
 cd signed-lab
 gpg --batch -u "$key" --detach-sign *.pkg.tar.zst
 repo-add ayusos.db.tar.gz *.pkg.tar.zst
 for f in ayusos.db ayusos.files;do cp -L "$f" "$f.new";rm "$f";mv "$f.new" "$f";gpg --batch -u "$key" --detach-sign "$f";done
 rm ayusos.db.tar.gz ayusos.files.tar.gz
 for f in *.pkg.tar.zst ayusos.db ayusos.files;do gpgv --keyring "$PWD/test.gpg" "$f.sig" "$f";done
 sha256sum *.pkg.tar.zst *.pkg.tar.zst.sig ayusos.db ayusos.db.sig ayusos.files ayusos.files.sig test.gpg FINGERPRINT >SHA256SUMS
 cat SHA256SUMS
)
rm -rf -- "$GNUPGHOME";trap - EXIT
sha256sum new-unpack/usr/lib/ayusos/software-commit | awk '{print $1}' >signed-lab/HELPER_SHA256
printf '%s\n' "$source_sha" "$software" "$stable" "$newver" >signed-lab/PINS
sha256sum new-unpack/usr/bin/ayusos-software-tray | awk '{print $1}' >signed-lab/TRAY_SHA256
printf 'TRAY_SHA256=%s\n' "$(cat signed-lab/TRAY_SHA256)"
cp RELEASE_STAGE_SHA256SUMS signed-lab/RELEASE_STAGE_SHA256SUMS
# Prove EVERY native Software stage file kept exact bytes in the actual package.
(cd new-unpack && sha256sum --strict -c ../RELEASE_STAGE_SHA256SUMS)
for binary in usr/bin/cachyos-pi usr/bin/cachyos-pi-scan usr/bin/ayusos-software-plan usr/bin/ayusos-flatpak-plan usr/bin/ayusos-software-tray usr/lib/ayusos/software-commit usr/lib/cachyos-pi/cachyos-pi-helper; do
    sections=$(readelf -SW "new-unpack/$binary")
    ! grep -Eq '\.debug_|\.zdebug_' <<<"$sections"
done
# No accidental large debug artifacts: release target should stay under 60 MiB.
size=$(bsdtar -xOf "${pkg[0]}" .PKGINFO|sed -n 's/^size = //p')
test "$size" -lt 62914560
printf 'RELEASE_PACKAGE_INSTALL_BYTES=%s\n' "$size"
echo NO_DEBUG_DWARF_RELEASE_PACKAGE_PASS
cp source-ci-proof.json signed-lab/SOURCE_CI_PROOF.json
echo SIGNED_SYNTHETIC_LAB_CANDIDATE_PASS
