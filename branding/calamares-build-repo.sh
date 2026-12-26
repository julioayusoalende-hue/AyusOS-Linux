#!/usr/bin/env bash
set -euo pipefail

repo=${1:?Indica dónde generar el repositorio de Calamares}
install -d "$repo"
# Keep the partition manager and KPMcore on the ABI that Calamares uses.
while read -r name checksum; do
    archive="$name-26.08.3-1-x86_64.pkg.tar.zst"
    url="https://archive.archlinux.org/packages/${name:0:1}/$name/$archive"
    curl --fail --silent --show-error --location --retry 3 --connect-timeout 15 \
        --proto '=https' --proto-redir '=https' --output "$repo/$archive" "$url"
    (cd "$repo" && printf '%s  %s\n' "$checksum" "$archive" | sha256sum --strict --check)
    curl -fsSL --retry 3 --proto "=https" --proto-redir "=https" "$url.sig" -o "$repo/$archive.sig"
    repo-add "$repo/ayusos-iso-local.db.tar.gz" "$repo/$archive"
done <<'PACKAGES'
kpmcore 1316a7049e3f722e4d5108a9908d1bea1acd1e4574612ffcf57c756d2970c057
partitionmanager b9c635070faaf87968ffe35fca13a0f869f528643bfc72b826cc93fdea5813a3
PACKAGES
