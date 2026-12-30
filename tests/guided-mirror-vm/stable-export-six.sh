#!/bin/bash
set -Eeuo pipefail
out=$1
sha=$2
[[ $sha =~ ^[a-f0-9]{40}$ ]]
mkdir "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
base="https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/$sha/x86_64"
key=branding/packages/ayusos.asc
test "$(gpg --batch --with-colons --show-keys "$key" | awk -F: '$1=="fpr"&&!n++{print $10}')" = 6CE1E4751A400903E43BE89C57F5D9D9BB75A13D
gpg --batch --dearmor < "$key" >"$tmp/key.gpg"
fetch(){
    local f=$1
    [[ $f =~ ^[A-Za-z0-9._+-]+$ ]]
    if curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 "$base/$f" -o "$out/$f"; then return; fi
    if [[ ! -d "$tmp/git" ]]; then
        git init -q "$tmp/git"
        git -C "$tmp/git" remote add origin https://github.com/julioayusoalende-hue/AyusOS-Rolling.git
        git -C "$tmp/git" config remote.origin.promisor true
        git -C "$tmp/git" config remote.origin.partialclonefilter blob:none
        git -C "$tmp/git" fetch --filter=blob:none --depth 1 origin "$sha"
        test "$(git -C "$tmp/git" rev-parse FETCH_HEAD)" = "$sha"
    fi
    git -C "$tmp/git" cat-file blob "$sha:x86_64/$f" >"$out/$f"
}
for f in ayusos.db ayusos.files; do
    fetch "$f"; fetch "$f.sig"
    gpgv --keyring "$tmp/key.gpg" "$out/$f.sig" "$out/$f"
done
for name in ayusos-apps ayusos-branding ayusos-control-center ayusos-icons limine-editor limine-snapper-sync; do
    bsdtar -xOf "$out/ayusos.db" "$name-*/desc" > "$tmp/desc"
    field() { awk -v key="%$1%" '$0==key {getline; print}' "$tmp/desc"; }
    test "$(field NAME)" = "$name"
    file=$(field FILENAME)
    fetch "$file"
    fetch "$file.sig"
    gpgv --keyring "$tmp/key.gpg" "$out/$file.sig" "$out/$file"
    (cd "$out"; printf '%s  %s\n' "$(field SHA256SUM)" "$file" | sha256sum --strict -c)
done
(cd "$out"; sha256sum *.pkg.tar.zst *.pkg.tar.zst.sig > SHA256SUMS)
echo VERIFIED_STABLE_SIX
