#!/bin/bash
# Build a system hotfix package; no ISO build or host changes.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^Version: //p' remaster/release/DEBIAN/control)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
cp -a remaster/release/. "$stage/"
find "$stage" -type d -exec chmod 755 {} +
find "$stage" -type f -exec chmod 644 {} +
chmod 755 "$stage/DEBIAN/postinst" "$stage/DEBIAN/prerm" \
    "$stage/usr/lib/ayusos/actualizar" "$stage/usr/lib/ayusos/actualizar-terminal" \
    "$stage/usr/lib/ayusos/reparar-registro-libreoffice" "$stage/usr/lib/ayusos/actualizar-fastfetch"
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git log -1 --format=%ct)}"
find "$stage" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
mkdir -p dist
dpkg-deb --root-owner-group -Zxz --build "$stage" "dist/ayusos-release_${version}_all.deb"
cd dist
sha256sum "ayusos-release_${version}_all.deb" > SHA256SUMS
sha256sum --check SHA256SUMS
