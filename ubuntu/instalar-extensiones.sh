#!/bin/bash
set -euo pipefail

raiz=${1:?Indica la raíz de AyusOS}
temporal=$(mktemp -d)
trap 'rm -rf -- "$temporal"' EXIT

instalar_extension() {
    local uuid=$1 version=$2 suma=$3
    local archivo="$temporal/$uuid.zip"
    local destino="/usr/share/gnome-shell/extensions/$uuid"

    curl --fail --location --retry 3 --output "$archivo" \
        "https://extensions.gnome.org/download-extension/$uuid.shell-extension.zip?version_tag=$version"
    printf '%s  %s\n' "$suma" "$archivo" | sha256sum --check --strict
    install -d -m 0755 "$raiz$destino"
    python3 -m zipfile -e "$archivo" "$raiz$destino"
    chroot "$raiz" glib-compile-schemas "$destino/schemas"
}

instalar_extension caffeine@patapon.info 76057 \
    3ec59c6d1a62c26ba5c45128b084b62ef4e112fa66008768b5094df940e6a164
instalar_extension clipboard-indicator@tudmotu.com 78425 \
    3e5af0e8f2a4c8facdf467bee67434eeb5f71be0f6181fc6b73fd14b95d65523
