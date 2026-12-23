#!/usr/bin/env bash
# Run the actual gate against signed temporary databases. Only curl is replaced.
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'gpgconf --kill gpg-agent || true; rm -rf -- "$tmp"' EXIT
export GNUPGHOME=$tmp/gnupg FIXTURE=$tmp PATH="$tmp/bin:$PATH" ATTEMPTS=1
export AYUSOS_BASE_SHA=1111111111111111111111111111111111111111
mkdir -m700 "$GNUPGHOME"
cd "$tmp"
mkdir -p tests branding/{packages,control-center} bin db
cp "$project/tests/check-center-repo.sh" tests/
printf 'pkgver=1.0.0\npkgrel=7\n' > branding/control-center/PKGBUILD
printf 'pkgver=1.0.0\npkgrel=6\n' > base
echo 'Server = https://example.invalid/$arch' > branding/packages/ayusos.conf
gpg --batch --pinentry-mode loopback --passphrase '' --quick-gen-key 'Fixture <test@example.invalid>' ed25519 sign 1d
gpg --batch --armor --export > branding/packages/ayusos.asc
cat > bin/curl <<'MOCK'
#!/bin/bash
set -eu
while (( $# > 3 )); do shift; done
[[ $2 == -o ]]
case $1 in
    https://example.invalid/x86_64/ayusos.db*) cp "$FIXTURE/${1##*/}" "$3";;
    */"$AYUSOS_BASE_SHA"/branding/control-center/PKGBUILD) cp "$FIXTURE/base" "$3";;
    *) exit 1;;
esac
MOCK
chmod +x bin/curl
index() {
    local center=ayusos-control-center-1.0.0-$1 apps=ayusos-apps-1-1
    mkdir -p "db/$center" "db/$apps"
    printf '%%NAME%%\nayusos-control-center\n\n%%VERSION%%\n1.0.0-%s\n\n' "$1" > "db/$center/desc"
    printf '%%NAME%%\nayusos-apps\n\n%%DEPENDS%%\nother\n%s\n\n' "$2" > "db/$apps/desc"
    bsdtar -cf ayusos.db -C db "$center/desc" "$apps/desc"
    gpg --batch --yes --detach-sign ayusos.db
}
expect() {
    local rc=0
    GITHUB_EVENT_NAME=$1 bash tests/check-center-repo.sh >log 2>&1 || rc=$?
    if [[ $rc != "$2" ]]; then cat log; echo "Fallo en $1 ($3)" >&2; exit 1; fi
    echo "OK $1 · $3"
}
dep=ayusos-control-center
index 6 "$dep>=1.0.0-6"
expect pull_request 0 base
for mode in push workflow_dispatch workflow_call schedule release; do
    expect "$mode" 1 anterior
done
index 7 "$dep>=1.0.0-6"
expect push 1 'restricción insuficiente'
index 6 "$dep>=1.0.0-7"
expect pull_request 1 'paquete insuficiente'
expect push 1 'paquete insuficiente'
for invalid in '' "$dep" "$dep>=1.0.0-5" "$dep>=incorrecto" "$dep-extra>=1.0.0-7"; do
    index 7 "$invalid"
    expect pull_request 1 "inválida $invalid"
    expect workflow_dispatch 1 "inválida $invalid"
done
index 7 "$dep>=1.0.0-7"
for mode in pull_request push workflow_dispatch workflow_call schedule release; do
    expect "$mode" 0 candidata
done
printf 'alterado' >> ayusos.db
expect push 1 'firma inválida'
expect pull_request 1 'firma inválida'
index 10 "$dep>=1.0.0-10"
expect push 0 'comparación numérica'
