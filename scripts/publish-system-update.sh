#!/bin/bash
# The v3 key is installed through the signed AiO extension before migration.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
deb=$(realpath "${1:?Paquete DEB requerido}")
site=$(realpath "${2:?Directorio del repositorio requerido}")
fingerprint=D4556BDD015EBB368A903913B9EBD8201A2EEA9E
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
python3 - <<'RELEASE'
from pathlib import Path
from datetime import UTC, datetime
from email.utils import format_datetime
import hashlib
lines = ["Origin: AyusOS", "Label: AyusOS", "Architectures: amd64 all",
         "Description: Canal estable de AyusOS Linux", "Date: " + format_datetime(datetime.now(UTC))]
for heading, algorithm in (("MD5Sum", "md5"), ("SHA1", "sha1"), ("SHA256", "sha256"), ("SHA512", "sha512")):
    lines.append(heading + ":")
    for name in ("Packages", "Packages.gz"):
        data = Path(name).read_bytes()
        lines.append(" " + hashlib.new(algorithm, data).hexdigest() + " " + str(len(data)).rjust(16) + " " + name)
Path("Release").write_text("\n".join(lines) + "\n")
RELEASE
printf '%s' "${GPG_PASSPHRASE:-}" | gpg --batch --yes --pinentry-mode loopback --passphrase-fd 0 \
    --local-user "$fingerprint" --digest-algo SHA256 --clearsign --output InRelease Release
printf '%s' "${GPG_PASSPHRASE:-}" | gpg --batch --yes --pinentry-mode loopback --passphrase-fd 0 \
    --local-user "$fingerprint" --digest-algo SHA256 --detach-sign --output Release.gpg Release
gpg --batch --yes --dearmor --output "$GNUPGHOME/verify.gpg" "$root/updates/ayusos-archive.asc"
if command -v gpgv >/dev/null 2>&1; then
    gpgv --keyring "$GNUPGHOME/verify.gpg" InRelease
else
    gpg --batch --no-default-keyring --keyring "$GNUPGHOME/verify.gpg" --verify InRelease
fi
