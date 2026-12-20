#!/usr/bin/env bash
# Run against both the package staging tree and the ISO profile.
set -euo pipefail
root=${1:?profile}
src=$(cd "$(dirname "$0")/.." && pwd)
share=$root/usr/share
theme=$share/grub/themes/AyusOS
cmp "$src/branding/themes/AyusOS" "$share/ghostty/themes/AyusOS"
cmp "$src/branding/packages/config.ghostty" "$root/etc/skel/.config/ghostty/config.ghostty"
grep -Fxq 'theme = AyusOS' "$root/etc/skel/.config/ghostty/config.ghostty"
test "$(grep -c '^palette = ' "$share/ghostty/themes/AyusOS")" -eq 16
grep -Fxq 'Image=file:///usr/share/ayusos/aurora.png' "$root/usr/lib/plasmalogin/plasmalogin.conf.d/90-ayusos.conf"
test "$(magick identify -format '%wx%h' "$share/ayusos/aurora.png")" = 3840x2160
test "$(magick identify -format '%wx%h' "$theme/aurora.png")" = 1280x720
test -s "$theme/selected_c.png"
grep -Fxq 'desktop-image: "aurora.png"' "$theme/theme.txt"
grep -Fq 'GRUB_THEME: "/boot/grub/themes/AyusOS/theme.txt"' "$src/archiso/airootfs/usr/local/bin/ayusos-configure-calamares"
if [[ ${2:-} == live ]]; then
    cmp "$theme/aurora.png" "$share/ayusos/arranque.png"
fi
# Plasma Login reads vendor fragments after /etc/plasmalogin.conf.d.
# The primary /etc/plasmalogin.conf remains the user's override.
cmp "$src/branding/themes/login.conf" "$root/usr/lib/plasmalogin/plasmalogin.conf.d/90-ayusos.conf"
