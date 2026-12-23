#!/bin/bash
set -euo pipefail
mkdir out
export PKGDEST=$PWD/out
bash tests/center-sources.sh
(cd branding/control-center && makepkg --verifysource && makepkg --check --noconfirm)
bash tests/center-repo-fixtures.sh
bash tests/ayus-update.sh
bash tests/update-integrated.sh
git init -q update
git -C update fetch --depth 1 https://github.com/CachyOS/cachy-update.git 2d83ba2360d3c646a45f008358dcf588ea8b9ac9
git -C update checkout --detach FETCH_HEAD
git -C update apply "$PWD/branding/apps/update-4.7.patch"
python3 branding/apps/ayus-update/integrate.py update/src
bash tests/update-ui.sh "$PWD/update/src"
cargo test --locked --release --manifest-path update/src/tray/Cargo.toml
cargo build --locked --release --manifest-path update/src/tray/Cargo.toml
# Reuse only unchanged payloads from the signed Rolling build, keyed by exact digest.
base=https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/e390dcf6bf02e77d6cfca4e4df37dc11be872ca2/x86_64
old=ayusos-apps-2026.12.23.83-1-x86_64.pkg.tar.zst
for f in "$old" "$old.sig"; do curl -fsSL --retry 3 "$base/$f" -o "$f"; done
echo "12e817559dbb6ccd8cd35ac62094cb647115f1ea1cdc23fad03e6c0823c607b5  $old" | sha256sum -c -
gpg --dearmor <branding/packages/ayusos.asc >official.gpg
gpgv --keyring "$PWD/official.gpg" "$old.sig" "$old"
export AYUSOS_PACKAGE_STAGE=$PWD/stage AYUSOS_PACKAGE_VERSION=2026.12.23.83.1
apps=$AYUSOS_PACKAGE_STAGE/apps
mkdir -p "$apps"
bsdtar -xf "$old" -C "$apps" --exclude .PKGINFO --exclude .BUILDINFO --exclude .MTREE --exclude .INSTALL
bsdtar -xOf "$old" .PKGINFO >metadata
for key in depend optdepend provides replaces; do
    dest=$key
    [[ $key == *depend ]] && dest=${key}s
    sed -n "s/^$key = //p" metadata | grep -Ev '^(ayusos-branding|ayusos-control-center>=.*|libnotify)$' >"stage/apps.$dest"
done
builds=$PWD
project=$PWD
# Use the production install steps, including the Doctor preflight.
sed -n '/^install .*update\/src\/tray\/target/,/^chmod 755 .*notification.sh/p' branding/packages/build.sh > install-update.sh
source install-update.sh
grep -q 'doctor.py check' "$apps/usr/bin/arch-update"
# makepkg has no --pkg selector. Construct a test-only single package
# using the production apps packaging function and unchanged metadata.
mkdir -p packaging-lab
sed -e 's/^pkgname=(ayusos-apps ayusos-branding)$/pkgname=(ayusos-apps)/' \
    -e 's/^package_ayusos-apps() {/package() {/' \
    branding/packages/PKGBUILD > packaging-lab/PKGBUILD
grep -qx 'pkgname=(ayusos-apps)' packaging-lab/PKGBUILD
grep -qx 'package() {' packaging-lab/PKGBUILD
(cd packaging-lab && makepkg --noconfirm)
(cd out && pacman -Qip ./*.pkg.tar.zst && sha256sum ./*.pkg.tar.zst >SHA256SUMS && cat SHA256SUMS)
