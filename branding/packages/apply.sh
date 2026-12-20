#!/usr/bin/env bash
set -euo pipefail

root=${1:-/}
root=${root%/}
profile="$root/usr/share/ayusos-profile"
"$root/usr/lib/ayusos/protect-profile" "${root:-/}"

# Retire files deployed outside pacman's ownership by the first AyusOS images.
wallpapers="$root/usr/local/share/wallpapers"
while IFS='|' read -r id image; do
    plugin="org.ayusos.wallpaper.$id"
    package="$wallpapers/$plugin"
    if [[ -f "$package/metadata.json" ]] && grep -Fq "\"Id\":\"$plugin\"" "$package/metadata.json"; then
        rm -f -- "$package/contents/images/$image" "$package/metadata.json"
        rmdir -- "$package/contents/images" "$package/contents" "$package" 2>/dev/null || true
    fi
done <<'RETIRED'
arranque|800x600.png
ayusos-claro|3840x2160.jpg
emblema-claro|2560x1440.jpg
emblema-oscuro|2560x1440.jpg
esmeralda|1920x1080.png
guadarrama-claro|2560x1440.jpg
guadarrama-oscuro|2560x1440.jpg
horizonte-claro|1920x1080.png
horizonte-oscuro|1920x1080.png
matrix-claro|2560x1440.jpg
matrix-oscuro|2560x1440.jpg
perla|1920x1080.png
RETIRED
for id in falla-de-jade anillo-de-bruma; do
    for variant in images images_dark; do
        rm -f -- "$wallpapers/org.ayusos.wallpaper.$id/contents/$variant/1672x941.jpg"
    done
done
"$root/usr/local/bin/ayusos-release" "${root:-/}"
"$root/usr/local/bin/ayusos-brand-launchers" "${root:-/}"
if [[ -z $root ]]; then /usr/lib/ayusos/fix-limine; fi
"$root/usr/lib/ayusos/plasma-labels" "${root:-/}"
"$root/usr/lib/ayusos/refresh-boot-art" "${root:-/}"
