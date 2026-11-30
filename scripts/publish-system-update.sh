#!/bin/bash
# The installed AyusOS key must continue to verify this repository.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
deb=$(realpath "${1:?Paquete DEB requerido}")
site=$(realpath "${2:?Directorio del repositorio requerido}")
fingerprint=CBE7E02EAAD09810CE50D8AF16B0C8765F888B18
[[ $(dpkg-deb -f "$deb" Package) == ayusos-release ]]
[[ $(gpg --show-keys --with-colons "$site/ayusos-archive.asc" 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}') == "$fingerprint" ]]
gpg --batch --list-secret-keys "$fingerprint" >/dev/null 2>&1 || {
    echo 'Falta la clave privada de firma del canal APT instalado en AyusOS.' >&2
    exit 1
}
cp -- "$deb" "$site/"
cd "$site"
dpkg-scanpackages --multiversion . /dev/null > Packages
gzip -9nkf Packages
apt-ftparchive -o APT::FTPArchive::Release::Origin=AyusOS \
    -o APT::FTPArchive::Release::Label=AyusOS \
    -o 'APT::FTPArchive::Release::Architectures=amd64 all' \
    -o 'APT::FTPArchive::Release::Description=Canal estable de AyusOS Linux' \
    release . > Release
printf '%s' "${GPG_PASSPHRASE:-}" | gpg --batch --yes --pinentry-mode loopback --passphrase-fd 0 \
    --local-user "$fingerprint" --digest-algo SHA256 --clearsign --output InRelease Release
printf '%s' "${GPG_PASSPHRASE:-}" | gpg --batch --yes --pinentry-mode loopback --passphrase-fd 0 \
    --local-user "$fingerprint" --digest-algo SHA256 --detach-sign --output Release.gpg Release
gpg --batch --yes --dearmor --output "$GNUPGHOME/verify.gpg" "$root/updates/ayusos-archive.asc"
gpgv --keyring "$GNUPGHOME/verify.gpg" InRelease
