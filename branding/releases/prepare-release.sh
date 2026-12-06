#!/usr/bin/env bash
set -euo pipefail

artifact=$(realpath "${1:?Indica el ZIP o directorio generado por GitHub Actions}")
output=$(realpath -m "${2:?Indica el directorio de entrega}")
version=${3:-1.0-beta1}
[[ "$version" =~ ^[0-9]+\.[0-9]+(-[a-z0-9]+)?$ ]]
install -d "$output"
if [[ -d "$artifact" ]]; then
    mapfile -t images < <(find "$artifact" -maxdepth 1 -type f -name '*.iso' -printf '%f\n')
else
    mapfile -t images < <(unzip -Z1 "$artifact" | sed -n '/^[^/]*\.iso$/p')
fi
[[ ${#images[@]} == 1 ]]
image=${images[0]}
iso="ayusos-rolling-$version-x86_64.iso"
stage=$(mktemp -d --tmpdir="$output" .release.XXXXXX)
trap 'rm -rf -- "$stage"' EXIT
if [[ -d "$artifact" ]]; then
    cp --reflink=auto -- "$artifact/$image" "$stage/$iso"
    read -r published_hash published_filename < "$artifact/$image.sha256"
else
    unzip -p "$artifact" "$image" > "$stage/$iso"
    read -r published_hash published_filename < <(unzip -p "$artifact" "$image.sha256")
fi
[[ "$published_hash" =~ ^[a-f0-9]{64}$ && "$published_filename" == "$image" ]]
(
    cd "$stage"
    printf '%s  %s\n' "$published_hash" "$iso" > "$iso.sha256"
    sha256sum --strict --check "$iso.sha256"
    split --bytes=1900M --numeric-suffixes=1 --suffix-length=2 "$iso" "$iso.part-"
    parts=("$iso.part-"*)
    [[ ${#parts[@]} == 2 ]]
    [[ $(cat "${parts[@]}" | sha256sum | cut -d' ' -f1) == "$published_hash" ]]
    sha256sum "${parts[@]}" > "$iso.parts.sha256"
)
for file in "$stage/"*; do
    target="$output/${file##*/}"
    if [[ -e "$target" ]]; then
        cmp -- "$file" "$target"
    else
        mv -- "$file" "$target"
    fi
done
