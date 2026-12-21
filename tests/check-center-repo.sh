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
# A PR tests an unpublished packaging revision. Check the signed dependency
# against the merge base, and require the candidate revision for every release.
if [[ ${GITHUB_EVENT_NAME:-} == pull_request ]]; then
    [[ ${AYUSOS_BASE_SHA:-} =~ ^[0-9a-f]{40}$ ]]
    curl -fsSL --retry 3 --proto "=https" --proto-redir "=https" --max-time 25 \
        "https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/$AYUSOS_BASE_SHA/branding/control-center/PKGBUILD" -o "$tmp/base"
    base_version=$(sed -n 's/^pkgver=//p' "$tmp/base")
    base_release=$(sed -n 's/^pkgrel=//p' "$tmp/base")
    [[ -n $base_release && $base_version == "$version" ]]
    [[ $(vercmp "$version-$release" "$base_version-$base_release") -ge 0 ]]
    release=$base_release
fi
check_index() {
    local f
    for f in ayusos.db ayusos.db.sig; do
        curl -fsSL --proto '=https' --proto-redir '=https' --max-time 25 "$base/$f" -o "$tmp/$f" || return 1
    done
    gpgv --keyring "$tmp/key.gpg" "$tmp/ayusos.db.sig" "$tmp/ayusos.db" || return 1
    bsdtar -xOf "$tmp/ayusos.db" 'ayusos-control-center-*/desc' > "$tmp/desc" || return 1
    local actual
    actual=$(awk '/^%VERSION%$/{getline; print; exit}' "$tmp/desc")
    [[ -n $actual && $(vercmp "$actual" "$version-$release") -ge 0 ]] || return 1
    bsdtar -xOf "$tmp/ayusos.db" 'ayusos-apps-*/desc' > "$tmp/apps" || return 1
    awk '/^%DEPENDS%$/{deps=1; next} /^$/{deps=0} deps && /^ayusos-control-center$/{ok=1} END{exit !ok}' "$tmp/apps"
}
for ((attempt=1; attempt<=${ATTEMPTS:-60}; attempt++)); do
    if check_index; then echo 'Índice firmado y dependencia verificados'; exit 0; fi
    if (( attempt < ${ATTEMPTS:-60} )); then sleep 30; fi
done
echo "Falta un índice firmado con ayusos-control-center >= $version-$release y su dependencia en ayusos-apps" >&2
exit 1
