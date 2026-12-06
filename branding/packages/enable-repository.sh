#!/usr/bin/env bash
set -euo pipefail

if ((EUID != 0)); then
    printf 'Ejecuta este script con sudo.\n' >&2
    exit 1
fi
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
key=${1:-$here/ayusos.asc}
repository=${2:-$here/ayusos.conf}
root=${3:-/}
root=${root%/}
fingerprint=6CE1E4751A400903E43BE89C57F5D9D9BB75A13D
gnupg=$(mktemp -d)
trap 'rm -rf -- "$gnupg"' EXIT
actual=$(gpg --homedir "$gnupg" --batch --with-colons --show-keys "$key" | awk -F: '$1 == "fpr" && !seen++ { print $10 }')
[[ "$actual" == "$fingerprint" ]]

install -Dm644 "$repository" "$root/etc/pacman.d/ayusos.conf"
install -Dm644 "$key" "$root/usr/share/pacman/keyrings/ayusos.asc"
install -Dm644 /dev/null "$root/usr/share/pacman/keyrings/ayusos-revoked"
printf '%s:4:\n' "$fingerprint" > "$root/usr/share/pacman/keyrings/ayusos-trusted"
gpg --homedir "$gnupg" --batch --yes --dearmor --output "$root/usr/share/pacman/keyrings/ayusos.gpg" "$key"

pacman_conf="$root/etc/pacman.conf"
include='Include = /etc/pacman.d/ayusos.conf'
if ! grep -Fxq "$include" "$pacman_conf"; then
    sed -i '/^\[options\]$/!b; :options; n; /^\[/!b options; i Include = /etc/pacman.d/ayusos.conf\n' "$pacman_conf"
fi

if [[ -z "$root" ]]; then
    pacman-key --populate ayusos
fi
