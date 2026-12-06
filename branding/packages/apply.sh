#!/usr/bin/env bash
set -euo pipefail

root=${1:-/}
root=${root%/}
profile="$root/usr/share/ayusos-profile"
cp -a -- "$profile/." "$root/"
"$root/usr/local/bin/ayusos-release" "${root:-/}"
"$root/usr/local/bin/ayusos-brand-launchers" "${root:-/}"
