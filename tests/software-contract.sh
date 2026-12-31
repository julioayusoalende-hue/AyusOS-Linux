#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
manifest=branding/apps/upstream.tsv
test "$(grep -c '^software|' "$manifest")" = 1
grep -Ex 'software\|cachyos-packageinstaller\|2.1.0-1\|https://github.com/julioayusoalende-hue/AyusOS-Software.git\|[a-f0-9]{40}' "$manifest"
if grep -E '(^update\||\|cachy-update\||CachyOS/(cachyos-packageinstaller|cachy-update))' "$manifest"; then exit 1; fi
for f in branding/apps/{build,resolve-upstream,labels}.sh branding/packages/{build,labels}.sh; do bash -n "$f"; done
# ISO gate requires the apps dependency to track the current Center recipe.
center_version=$(sed -n 's/^pkgver=//p' branding/control-center/PKGBUILD)
center_release=$(sed -n 's/^pkgrel=//p' branding/control-center/PKGBUILD)
[[ $center_version =~ ^[0-9]+([.][0-9]+)*$ && $center_release =~ ^[0-9]+([.][0-9]+)?$ ]]
grep -Fq "\"ayusos-control-center>=${center_version}-${center_release}\"" branding/packages/PKGBUILD
grep -Fq 'packaging/install-updater.sh' branding/packages/build.sh
grep -Fxq 'software|cachyos-packageinstaller|2.1.0-1|https://github.com/julioayusoalende-hue/AyusOS-Software.git|e817aa7bf669f0c7bf3220997da8e0dea7e279b9' "$manifest"
grep -Fq 'install=ayusos-apps.install' branding/packages/PKGBUILD
grep -Fq 'arch-update cachy-update' branding/packages/PKGBUILD
