#!/bin/bash
set -Eeuo pipefail
test "$GITHUB_ACTIONS" = true
test "$GITHUB_REF" = refs/heads/ci/http416-candidate-package
source_sha=ac6beb73c23118b3da2b3e69d6f5e0aa403da5d9
stable=fb8f17857c2a732a40db606edbe2a37867595fb5
software=e817aa7bf669f0c7bf3220997da8e0dea7e279b9
repo=https://github.com/julioayusoalende-hue/AyusOS-Rolling.git
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0="$PWD"
test "$(git rev-parse "$source_sha^{tree}")" = de621ce43279da901256a00c22094b2cf1f2936c
test "$(git rev-parse HEAD^)" = "$source_sha"
test "$(git -C software rev-parse HEAD)" = "$software"
test "$(git -C software rev-parse HEAD^{tree})" = 097aabd455388d848314219cae18b54171487e49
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
apps=ayusos-apps-2026.12.30.113-1.528639532580001-x86_64.pkg.tar.zst
brand=ayusos-branding-2026.12.30.113-1.528639532580001-x86_64.pkg.tar.zst
for f in "$apps" "$brand"; do fetch "$f";fetch "$f.sig";gpgv --keyring "$PWD/public.gpg" "prior/$f.sig" "prior/$f";done
printf '%s  %s\n' f49ee6e2aad709c0c5d81f3be143d8089ea16c506c19d2ad3a819abeece1001d "prior/$apps" b39112827a44de34eae6753571420bd1d4b6490a9a3315e248cdf8b976b05658 "prior/$brand" | sha256sum --strict -c -
echo VERIFIED_STABLE_SIGNED_BASE_BYTES_PASS
bash tests/software-contract.sh
bash tests/center-sources.sh
bash branding/apps/resolve-upstream.sh >upstream.tsv
# No unrelated upstream/ABI change allowed; previous signed lock is exact.
python3 - <<'PY'
from pathlib import Path
old=Path('prior/input.lock').read_text().splitlines(); new=Path('upstream.tsv').read_text().splitlines()
assert [x for x in old if '|' in x and not x.startswith('software|')]==[x for x in new if not x.startswith('software|')]
assert [x for x in new if x.startswith('software|')]==['software|cachyos-packageinstaller|2.1.0-1|https://github.com/julioayusoalende-hue/AyusOS-Software.git|e817aa7bf669f0c7bf3220997da8e0dea7e279b9']
PY
for n in pacman glibc glib2 qt6-base qt6-declarative appstream-qt flatpak rust; do
  test "$(pacman -Q "$n")" = "$(grep -E "^$n " prior/input.lock)"
done
test "gtk3 $(pkg-config --modversion gtk+-3.0)" = "$(grep '^gtk3 ' prior/input.lock)"
test "$(pacman -Spdd --print-format '%n %v' cachyos/cachyos-hooks)" = "$(grep '^cachyos-hooks ' prior/input.lock)"
# Same official upstream package metadata as the standard build.sh.
mapfile -t upstream_packages < <(awk -F'|' '$1 != "software" {print "cachyos/"$2}' upstream.tsv)
pacman -Swdd --noconfirm "${upstream_packages[@]}" cachyos/cachyos-hooks
# Keep exact already validated Software stage. Its own stage.sh emits these two
# metadata copies verbatim; source-pins and version are also inside the tar.
(cd stage-download && sha256sum --strict -c software-stage.sha256)
mkdir -p builds/software/stage
cp -a software/. builds/software/
tar xf stage-download/software-stage.tar.gz -C builds/software/stage
cmp software/packaging/version.tsv builds/software/stage/usr/share/ayusos-software/build/version.tsv
cmp software/packaging/source-pins.tsv builds/software/stage/usr/share/ayusos-software/build/source-pins.tsv
cp software/packaging/version.tsv builds/software/stage.version.tsv
cp software/packaging/runtime.tsv builds/software/stage.runtime.tsv
test "$(git -C builds/software rev-parse HEAD)" = "$software"
test -x builds/software/stage/usr/lib/ayusos/software-commit
sha256sum builds/software/stage/usr/lib/ayusos/software-commit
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
p=Path('branding/packages/build-http416-lab.sh');p.write_text(prefix+tail)
PY
# Source packaging script's split recipe was not edited; candidate lab script
# is generated only on this disposable runner.
useradd --create-home builder
mkdir candidate signed-lab
chown -R builder:builder builds candidate
# Build script wants a path for the alternate distro even if unused prefix.
mkdir empty-debian
version=2026.12.31.1
test "$(vercmp "$version" 2026.12.30.113)" = 1
suffix=$(printf '%s%04d' "$GITHUB_RUN_ID" "$GITHUB_RUN_ATTEMPT")
runuser -u builder -- env AYUSOS_UPSTREAM_MANIFEST="$PWD/upstream.tsv" AYUSOS_PACKAGE_VERSION="$version" AYUSOS_RELEASE_SUFFIX="$suffix" AYUSOS_PRIOR_BRANDING="$PWD/prior/$brand" bash branding/packages/build-http416-lab.sh "$PWD/builds" /var/cache/pacman/pkg "$PWD/candidate" "$PWD/empty-debian"
pkg=(candidate/ayusos-apps-*.pkg.tar.zst)
test "${#pkg[@]}" = 1 && test -f "${pkg[0]}"
read -r name newver < <(pacman -Qp "${pkg[0]}")
test "$name" = ayusos-apps
test "$(vercmp "$newver" 2026.12.30.113-1.528639532580001)" = 1
# Exact app artifact contains the helper tested in source CI, not a manual
# replacement. All other app ELF payload is verified byte-for-byte.
mkdir new-unpack
bsdtar -xf "${pkg[0]}" -C new-unpack
cmp builds/software/stage/usr/lib/ayusos/software-commit new-unpack/usr/lib/ayusos/software-commit
for f in usr/bin/cachyos-hello usr/bin/cachyos-kernel-manager usr/bin/scx-manager;do cmp "unpack/$f" "new-unpack/$f";done
for f in unpack/usr/lib/libscxctl-ui.so*;do n=${f#unpack/}; if [[ -L $f ]];then test "$(readlink "$f")" = "$(readlink "new-unpack/$n")";else cmp "$f" "new-unpack/$n";fi;done
grep -Fxq 'ayusos-software|0.1.4' new-unpack/usr/share/ayusos-software/build/version.tsv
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
gpg --batch --pinentry-mode loopback --passphrase '' --quick-gen-key 'AyusOS HTTP416 disposable lab <lab@example.invalid>' ed25519 sign 1d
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
cp stage-download/software-stage.sha256 signed-lab/UPSTREAM_STAGE_SHA256SUM
echo SIGNED_SYNTHETIC_LAB_CANDIDATE_PASS
