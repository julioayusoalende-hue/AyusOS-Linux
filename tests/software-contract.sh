#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
manifest=branding/apps/upstream.tsv
test "$(grep -c '^software|' "$manifest")" = 1
grep -Ex 'software\|cachyos-packageinstaller\|2.1.0-1\|https://github.com/julioayusoalende-hue/AyusOS-Software.git\|[a-f0-9]{40}' "$manifest"
if grep -E '(^update\||\|cachy-update\||CachyOS/(cachyos-packageinstaller|cachy-update))' "$manifest"; then exit 1; fi
for f in branding/apps/{build,resolve-upstream,labels}.sh branding/packages/{build,labels}.sh; do bash -n "$f"; done
grep -Fq 'ayusos-control-center>=1.0.0-9' branding/packages/PKGBUILD
grep -Fq 'packaging/install-updater.sh' branding/packages/build.sh
grep -Fxq 'software|cachyos-packageinstaller|2.1.0-1|https://github.com/julioayusoalende-hue/AyusOS-Software.git|f0b458607a0f92209b80ec54aeb07c69aeac2fa0' "$manifest"
grep -Fq 'install=ayusos-apps.install' branding/packages/PKGBUILD
grep -Fq 'arch-update cachy-update' branding/packages/PKGBUILD
