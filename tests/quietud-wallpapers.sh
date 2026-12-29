#!/usr/bin/env bash
# Check the real generated wallpaper collection without modifying a running desktop.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
wallpapers=${1:?Indica coleccion generada}
quietud="$wallpapers/org.ayusos.wallpaper.quietud-de-jade"
for spec in claro:images oscuro:images_dark; do
    variant=${spec%:*}
    folder=${spec#*:}
    png="$quietud/contents/$folder/3840x2160.png"
    cmp "$root/branding/quietud-de-jade/$variant.png" "$png"
    cmp "$root/branding/cumbre-de-jade/$variant.jpg" "$wallpapers/Next/contents/$folder/3840x2160.jpg"
    test "$(magick identify -format '%wx%h' "$png")" = 3840x2160
done
printf '%s  %s\n' \
    4d88b3a06fb127037ef19bc1a85406dae8575087a6985b63bef5eb7fbf6b63ba "$quietud/contents/images/3840x2160.png" \
    5560a4d27ab386be42179d53c43e188800de50b56d3328e468b1985d8885dacc "$quietud/contents/images_dark/3840x2160.png" | sha256sum --strict -c -
pairs=("$root"/branding/wallpapers/*/)
test "$(find "$wallpapers" -name metadata.json | wc -l)" -eq "$((${#pairs[@]} + 2))"
python3 - "$quietud/metadata.json" <<'PY'
import json,sys
k=json.load(open(sys.argv[1]))['KPlugin']
assert k['Id']=='org.ayusos.wallpaper.quietud-de-jade'
assert k['Name']=='AyusOS · Quietud de Jade'
PY
grep -Fxq 'Image=org.ayusos.wallpaper.quietud-de-jade' "$root/archiso/airootfs/usr/share/plasma/look-and-feel/org.ayusos.rolling.desktop/contents/defaults"
echo QUIETUD_COLLECTION_PASS
