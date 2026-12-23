#!/usr/bin/env bash
# No iniciar mkarchiso hasta que Pacman pueda resolver el Centro de control.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
base=$(sed -n 's/^Server = //p' branding/packages/ayusos.conf)
base=${base%/*}/x86_64
gpg --batch --dearmor < branding/packages/ayusos.asc > "$tmp/key.gpg"
version=$(sed -n 's/^pkgver=//p' branding/control-center/PKGBUILD)
release=$(sed -n 's/^pkgrel=//p' branding/control-center/PKGBUILD)
# Accept only complete numeric Control Center releases. Fail closed when
# vercmp is unavailable, fails or emits anything except its documented result.
at_least() {
    local result
    [[ $1 =~ ^[0-9]+([.][0-9]+)*-[0-9]+([.][0-9]+)?$ ]] || return 1
    [[ $2 =~ ^[0-9]+([.][0-9]+)*-[0-9]+([.][0-9]+)?$ ]] || return 1
    result=$(vercmp "$1" "$2") || return 1
    [[ $result == 0 || $result == 1 ]]
}
# A PR tests an unpublished packaging revision. Check the signed dependency
# against the merge base, and require the candidate revision for every release.
if [[ ${GITHUB_EVENT_NAME:-} == pull_request ]]; then
    [[ ${AYUSOS_BASE_SHA:-} =~ ^[0-9a-f]{40}$ ]]
    curl -fsSL --retry 3 --proto "=https" --proto-redir "=https" --max-time 25 \
        "https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/$AYUSOS_BASE_SHA/branding/control-center/PKGBUILD" -o "$tmp/base"
    base_version=$(sed -n 's/^pkgver=//p' "$tmp/base")
    base_release=$(sed -n 's/^pkgrel=//p' "$tmp/base")
    [[ -n $base_release && $base_version == "$version" ]]
    at_least "$version-$release" "$base_version-$base_release"
    release=$base_release
fi
check_index() {
    local f
    for f in ayusos.db ayusos.db.sig; do
        curl -fsSL --proto '=https' --proto-redir '=https' --max-time 25 "$base/$f" -o "$tmp/$f" || return 1
    done
    gpgv --keyring "$tmp/key.gpg" "$tmp/ayusos.db.sig" "$tmp/ayusos.db" || return 1
    bsdtar -xOf "$tmp/ayusos.db" 'ayusos-control-center-*/desc' > "$tmp/desc" || return 1
    local actual minimum
    actual=$(awk '/^%NAME%$/ {getline; names++; name=$0}
                  /^%VERSION%$/ {getline; versions++; version=$0}
                  END {if (names!=1 || name!="ayusos-control-center" || versions!=1) exit 1
                       print version}' "$tmp/desc") || return 1
    bsdtar -xOf "$tmp/ayusos.db" 'ayusos-apps-*/desc' > "$tmp/apps" || return 1
    minimum=$(awk '
        /^%NAME%$/ {getline; names++; name=$0; next}
        /^%DEPENDS%$/ {deps=1; next}
        /^$|^%/ {deps=0}
        deps && /^ayusos-control-center([<>=]|$)/ {
            count++
            if (sub(/^ayusos-control-center>=/, "")) minimum=$0
        }
        END {
            if (names!=1 || name!="ayusos-apps" || count!=1 || !minimum) exit 1
            print minimum
        }' "$tmp/apps") || return 1
    at_least "$minimum" "$version-$release" && at_least "$actual" "$minimum"
}
for ((attempt=1; attempt<=${ATTEMPTS:-60}; attempt++)); do
    if check_index; then echo 'Índice firmado y dependencia verificados'; exit 0; fi
    if (( attempt < ${ATTEMPTS:-60} )); then sleep 30; fi
done
echo "Falta un índice firmado con ayusos-control-center >= $version-$release y su dependencia en ayusos-apps" >&2
exit 1
