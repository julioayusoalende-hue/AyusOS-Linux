#!/usr/bin/env bash
set -euo pipefail

repo_dir=${1:?Indica dónde generar el repositorio local}
install -d "$repo_dir"
repo_dir=$(realpath -- "$repo_dir")
version=0.1.9
archive="limine-editor-$version-1-any.pkg.tar.zst"
checksum=a9b06e7a77186fac9f6cc3aa055f20e641575a6d8f09b68d81bc50ede6059601
release_url="https://github.com/julioayusoalende-hue/limine-editor/releases/download/v$version"
temporary=$(mktemp -d)
trap 'rm -rf -- "$temporary"' EXIT

curl --fail --silent --show-error --location --retry 3 --connect-timeout 15 \
    --proto '=https' --proto-redir '=https' --output "$temporary/$archive" "$release_url/$archive"
( cd "$temporary" && printf '%s  %s\n' "$checksum" "$archive" | sha256sum --strict --check ) >&2
install -m644 "$temporary/$archive" "$repo_dir/$archive"
repo-add "$repo_dir/ayusos-iso-local.db.tar.gz" "$repo_dir/$archive" >&2
printf '%s\n' "$repo_dir/$archive"
