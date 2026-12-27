#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../branding/control-center"
source ./PKGBUILD
[[ ${#source[@]} == 39 && ${#sha256sums[@]} == 39 ]]
for i in "${!source[@]}"; do
    printf '%s  %s\n' "${sha256sums[i]}" "${source[i]}"
done | sha256sum --check
echo '39/39 fuentes verificadas'
