#!/bin/bash
# CI container only: established official CachyOS trust anchor, full fingerprint.
set -Eeuo pipefail
test "${GITHUB_ACTIONS:-}" = true
test "$EUID" = 0
fingerprint=882DCFE48E2051D48E2562ABF3B607488DB35A47
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
base=https://mirror.cachyos.org/repo/x86_64/cachyos
pkg=cachyos-keyring-20240331-1-any.pkg.tar.zst
for file in "$pkg" "$pkg.sig"; do
    curl -fsSL --retry 3 --connect-timeout 15 --proto '=https' --proto-redir '=https' "$base/$file" -o "$tmp/$file"
done
printf '%s  %s\n' a0df7a06ddd0f315b46ca9353886f786922083d0a4a4502e440473005a20d6a4 "$tmp/$pkg" | sha256sum -c
bsdtar -xOf "$tmp/$pkg" usr/share/pacman/keyrings/cachyos.gpg >"$tmp/cachyos.gpg"
test "$(gpg --batch --with-colons --show-keys "$tmp/cachyos.gpg" | awk -F: '$1=="fpr"&&!n++{print $10}')" = "$fingerprint"
gpg --batch --dearmor <"$tmp/cachyos.gpg" >"$tmp/cachyos-verified.gpg"
gpgv --keyring "$tmp/cachyos-verified.gpg" "$tmp/$pkg.sig" "$tmp/$pkg"
pacman-key --init
pacman-key --populate archlinux
pacman-key --add "$tmp/cachyos.gpg"
pacman-key --lsign-key "$fingerprint"
sed -i '/^\[core\]$/i[cachyos]\nSigLevel = Required DatabaseRequired TrustedOnly\nServer = https://mirror.cachyos.org/repo/$arch/$repo\n' /etc/pacman.conf
