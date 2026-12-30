#!/bin/bash
# Official current package archives only. Fail if upstream moved; never
# downgrade, fetch Arch Archive or synthesize an unsigned repo.
set -Eeuo pipefail
lock=${1:?installer-lock.tsv}
out=${2:?verified output directory}
mkdir -p "$out"
while IFS='|' read -r repo name version filename sha signer; do
    [[ -n "$repo" && "$repo" != \#* ]] || continue
    [[ $name =~ ^[a-z0-9-]+$ && $version =~ ^[0-9.]+-[0-9.]+$ && $sha =~ ^[a-f0-9]{64}$ && $signer =~ ^[A-F0-9]{40}$ ]]
    [[ "$filename" == "$name-$version-x86_64.pkg.tar.zst" ]]
    case "$repo" in
      cachyos) url=https://mirror.cachyos.org/repo/x86_64/cachyos ;;
      extra) url=https://geo.mirror.pkgbuild.com/extra/os/x86_64 ;;
      *) exit 2 ;;
    esac
    # Match the currently synchronized *official* repository package, not an
    # archived version, and stop if a competing repo would resolve differently.
    actual=$(LC_ALL=C pacman -Sddp --print-format '%n %v' "$repo/$name")
    test "$actual" = "$name $version"
    for item in "$filename" "$filename.sig"; do
        curl -fsSL --retry 3 --connect-timeout 15 --proto '=https' --proto-redir '=https' "$url/$item" -o "$out/$item"
    done
    printf '%s  %s\n' "$sha" "$out/$filename" | sha256sum --strict -c
    test "$(pacman -Qp "$out/$filename")" = "$name $version"
    pacman-key --verify "$out/$filename.sig" "$out/$filename"
    status=$(gpg --homedir /etc/pacman.d/gnupg --batch --status-fd 1 --verify "$out/$filename.sig" "$out/$filename" 2>/dev/null)
    awk -v key="$signer" '$2=="VALIDSIG" && ($3==key || $NF==key) {ok=1} END{exit !ok}' <<<"$status"
    if grep -Eq '^\[GNUPG:\] (BADSIG|ERRSIG|REVKEYSIG|EXPSIG|EXPKEYSIG|KEYEXPIRED|SIGEXPIRED)' <<<"$status"; then exit 1; fi
    # Actual install resolution must remain under normal trusted Pacman
    # signatures. Seed cache only with these exact verified bytes.
    install -m644 "$out/$filename" "$out/$filename.sig" /var/cache/pacman/pkg/
done <"$lock"
# Inspect the actual verified installer ELF, not just package metadata.
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
bsdtar -xf "$out/cachyos-calamares-next-3.4.2-16-x86_64.pkg.tar.zst" -C "$tmp"
deps=$(readelf -d "$tmp/usr/lib/libcalamares.so.3.4.2")
grep -Fq 'libboost_python314.so.1.93.0' <<<"$deps"
grep -Fq 'libkpmcore.so.14' <<<"$deps"
! grep -Eq 'libboost_.*\.1\.92\.0|libkpmcore\.so\.13' <<<"$deps"
deps=$(readelf -d "$tmp/usr/lib/calamares/modules/partition/libcalamares_viewmodule_partition.so")
grep -Fq 'libkpmcore.so.14' <<<"$deps"
echo VERIFIED_OFFICIAL_CALAMARES_NEXT_ABI
