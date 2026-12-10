#!/usr/bin/env bash
set -euo pipefail

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_dir=${1:?Indica dónde generar el repositorio local}
install -d "$repo_dir"
repo_dir=$(realpath -- "$repo_dir")
build_dir=$(mktemp -d)
trap 'rm -rf -- "$build_dir"' EXIT
source_name=limine-editor-0.1.0

install -d "$build_dir/$source_name/packaging"
cp -r "$source_dir"/{assets,LICENSE,README.md,limine_editor.py,limine_config.py,storage.py} \
    "$build_dir/$source_name/"
cp "$source_dir"/packaging/{install-files.sh,limine-editor} "$build_dir/$source_name/packaging/"
tar -czf "$build_dir/$source_name.tar.gz" -C "$build_dir" "$source_name"
cp "$source_dir/packaging/PKGBUILD" "$build_dir/"
(cd "$build_dir" && PKGDEST="$build_dir" makepkg --nodeps --nosign --noconfirm --clean) >&2

packages=("$build_dir"/limine-editor-*.pkg.tar.*)
[[ ${#packages[@]} == 1 && -f ${packages[0]} ]]
archive="$repo_dir/${packages[0]##*/}"
install -m644 "${packages[0]}" "$archive"
repo-add "$repo_dir/ayusos-iso-local.db.tar.gz" "$archive" >&2
printf '%s\n' "$archive"
