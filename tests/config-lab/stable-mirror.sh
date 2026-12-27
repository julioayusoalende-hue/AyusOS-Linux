#!/bin/bash
# Export only the five live packages of the exact official stable repository,
# verifying signatures before they enter the disposable VM. Never publish.
set -Eeuo pipefail
pub=$1
out=$2
test "$GITHUB_ACTIONS" = true
test "$GITHUB_REF" = refs/heads/dot/repair-config-deadline
sha=${3:-a5da43e50a1d5e4e8a7685ed564bfcb35490d1c7}
test "$(gpg --batch --with-colons --show-keys "$pub" | awk -F: '$1=="fpr"&&!n++{print $10}')" = 6CE1E4751A400903E43BE89C57F5D9D9BB75A13D
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$out"
gpg --batch --dearmor < "$pub" > "$tmp/key.gpg"
fetch(){
    local file=$1
    [[ "$file" =~ ^[A-Za-z0-9._+-]+$ ]]
    if curl -fsSL --retry 2 --connect-timeout 10 "https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/$sha/x86_64/$file" -o "$out/$file"; then
        return
    fi
    if [[ ! -d "$tmp/git" ]]; then
        git init -q "$tmp/git"
        git -C "$tmp/git" remote add origin https://github.com/julioayusoalende-hue/AyusOS-Rolling.git
        git -C "$tmp/git" config remote.origin.promisor true
        git -C "$tmp/git" config remote.origin.partialclonefilter blob:none
        git -C "$tmp/git" fetch --filter=blob:none --depth 1 origin "$sha"
        test "$(git -C "$tmp/git" rev-parse FETCH_HEAD)" = "$sha"
    fi
    git -C "$tmp/git" cat-file blob "$sha:x86_64/$file" > "$out/$file"
}
for file in ayusos.db ayusos.files; do
    fetch "$file"
    fetch "$file.sig"
    gpgv --keyring "$tmp/key.gpg" "$out/$file.sig" "$out/$file"
done
mapfile -t filenames < <(bsdtar -xOf "$out/ayusos.db" '*/desc' | awk '/^%FILENAME%$/{getline;print}')
test "$(printf '%s\n' "${filenames[@]}" | wc -l)" = 5
for file in "${filenames[@]}"; do
    [[ "$file" =~ ^[A-Za-z0-9._+-]+\.pkg\.tar\.zst$ ]]
    fetch "$file"
    fetch "$file.sig"
    gpgv --keyring "$tmp/key.gpg" "$out/$file.sig" "$out/$file"
done
echo VERIFIED_PINNED_STABLE_REPOSITORY
