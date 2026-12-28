#!/usr/bin/env bash
# New home directories inherit the image through the standard skeleton.
# protect-profile preserves any locally customised skeleton; do not write into homes.
set -euo pipefail
stage=${1:?Indica staging de ayusos-branding}
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
install -Dm644 "$here/avatar.png" "$stage/usr/share/ayusos/avatars/default.png"
install -Dm644 "$here/avatar.png" "$stage/usr/share/ayusos-profile/etc/skel/.face"
