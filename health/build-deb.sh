#!/bin/sh
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
cp -a package/. "$stage/"
find "$stage" -type d -name __pycache__ -prune -exec rm -rf -- {} +
find "$stage" -type f -name '*.pyc' -delete
find "$stage" -type d -exec chmod 0755 {} +
find "$stage" -type f -exec chmod 0644 {} +
chmod 0755 "$stage/DEBIAN/postinst" "$stage/DEBIAN/prerm"
version=$(sed -n 's/^Version: //p' "$stage/DEBIAN/control")
case "$version" in *[!0-9.]*|'') exit 1 ;; esac
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git log -1 --format=%ct)}"
find "$stage" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
mkdir -p dist
dpkg-deb --root-owner-group -Zxz --build "$stage" "dist/ayusos-post-update-health_${version}_all.deb"
