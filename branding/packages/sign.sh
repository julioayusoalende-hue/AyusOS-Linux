#!/usr/bin/env bash
set -euo pipefail

packages=$(realpath "${1:?Indica los paquetes verificados}")
destination=$(realpath -m "${2:?Indica el directorio de publicación}")
public_key=${3:?Indica la clave pública de AyusOS}
fingerprint=6CE1E4751A400903E43BE89C57F5D9D9BB75A13D
export GNUPGHOME
GNUPGHOME=$(mktemp -d)
trap 'gpgconf --kill gpg-agent >/dev/null 2>&1 || true; rm -rf -- "$GNUPGHOME"' EXIT
chmod 700 "$GNUPGHOME"

printf '%s\n' "${AYUSOS_SIGNING_SUBKEY:?Falta la subclave de publicación}" | gpg --batch --import
unset AYUSOS_SIGNING_SUBKEY
install -d "$destination"
install -m644 "$public_key" "$destination/ayusos.asc"
candidate=$(mktemp -d "$GNUPGHOME/repo.XXXXXX")

sign() {
    local file=$1 signature=$2
    gpg --batch --no-tty --pinentry-mode loopback --passphrase-fd 3 \
        --local-user "$fingerprint" --output "$signature" --detach-sign "$file" \
        3<<< "${AYUSOS_SIGNING_PASSPHRASE:?Falta la contraseña de firma}"
    gpg --batch --verify "$signature" "$file"
}

for name in ayusos-apps ayusos-branding limine-editor limine-snapper-sync ayusos-control-center; do
    matches=("$packages/$name-"*.pkg.tar.zst)
    [[ ${#matches[@]} == 1 && -f "${matches[0]}" ]]
    archive="$candidate/${matches[0]##*/}"
    install -m644 "${matches[0]}" "$archive"
    sign "$archive" "$archive.sig"
done

repo-add "$candidate/ayusos.db.tar.gz" "$candidate/"*.pkg.tar.zst
for database in ayusos.db ayusos.files; do
    cp -L "$candidate/$database" "$destination/$database"
    rm -f -- "$destination/$database.sig"
    sign "$destination/$database" "$destination/$database.sig"
done
install -m644 -t "$destination" "$candidate/"*.pkg.tar.zst{,.sig}
