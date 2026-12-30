#!/bin/bash
# Live only, exact package versions, never install or refresh anything.
set -euo pipefail
while IFS='|' read -r repo name version filename sha signer; do
    [[ -n "$repo" && "$repo" != \#* ]] || continue
    test "$(pacman -Q "$name")" = "$name $version"
done </usr/local/share/ayusos/installer-lock.tsv
for package in cachyos-calamares cachyos-installer-libs; do
    if pacman -Qq "$package" >/dev/null 2>&1; then
        echo "Paquete de instalador incompatible: $package" >&2
        exit 1
    fi
done
for f in /usr/bin/calamares /usr/lib/libcalamares.so.3.4.2 /usr/lib/calamares/modules/partition/libcalamares_viewmodule_partition.so; do
    test -f "$f"
    deps=$(ldd "$f")
    if grep -Fq 'not found' <<<"$deps"; then
        printf '%s\n' "$deps" >&2
        exit 1
    fi
done
readelf -d /usr/lib/libcalamares.so.3.4.2 | grep -q 'libboost_python314.so.1.93.0'
readelf -d /usr/lib/libcalamares.so.3.4.2 | grep -q 'libkpmcore.so.14'
test ! -e /usr/lib/libboost_python314.so.1.92.0
test ! -e /usr/lib/libkpmcore.so.13
