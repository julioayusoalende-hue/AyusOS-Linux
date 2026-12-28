#!/usr/bin/env bash
# New home directories inherit the image through the standard skeleton.
# protect-profile preserves a locally customised skeleton; never write into existing homes.
set -euo pipefail
stage=${1:?Indica staging de ayusos-branding}
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
logo="$here/../../archiso/airootfs/usr/share/icons/hicolor/256x256/apps/ayusos.png"
gallery="$stage/usr/share/plasma/avatars/ayusos"
install -Dm644 "$logo" "$gallery/AyusOS Rolling.png"
install -Dm644 "$here/avatar.png" "$gallery/AyusOS Hacker.png"
# AccountsService rejects large files; retain the source at original resolution
# and make a lossless PNG derivative of the same approved artwork for the chooser.
magick "$here/blason.png" -resize '512x512>' -strip "PNG24:$gallery/AyusOS Blason.png"
chmod 644 "$gallery/AyusOS Blason.png"
test "$(stat -c %s "$gallery/AyusOS Blason.png")" -lt 1000000
install -Dm644 "$logo" "$stage/usr/share/ayusos/avatars/default.png"
install -Dm644 "$logo" "$stage/usr/share/ayusos-profile/etc/skel/.face"
install -Dm644 "$here/avatar-pending" "$stage/usr/share/ayusos-profile/etc/skel/.config/ayusos/avatar-default.pending"
install -Dm755 "$here/register-avatar" "$stage/usr/lib/ayusos/register-avatar"
install -Dm644 "$here/avatar.desktop" "$stage/etc/xdg/autostart/ayusos-avatar.desktop"
