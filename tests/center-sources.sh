#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../branding/control-center"
source ./PKGBUILD
[[ ${#source[@]} == 40 && ${#sha256sums[@]} == 40 ]]
for i in "${!source[@]}"; do
    printf '%s  %s\n' "${sha256sums[i]}" "${source[i]}"
done | sha256sum --check
echo '40/40 fuentes verificadas'
