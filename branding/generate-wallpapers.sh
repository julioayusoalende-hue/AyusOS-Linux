#!/usr/bin/env bash
# Package the pinned AyusOS Debian wallpaper collection for Plasma.
set -euo pipefail

source_repo=${1:?Indica el repositorio de AyusOS Debian}
destination=${2:?Indica el directorio de fondos de Plasma}
revision=94bec80306cbecdc314402a42f0ffea12a572806
prefix=config/includes.chroot/usr/share/backgrounds/ayusos
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT

while IFS='|' read -r original id name; do
    package="$destination/org.ayusos.wallpaper.$id"
    install -d "$package/contents/images"
    git -C "$source_repo" show "$revision:$prefix/$original" > "$work/$original"
    dimensions=$(magick identify -format '%wx%h' "$work/$original")
    magick "$work/$original" -colorspace gray -colorspace sRGB \
        -level-colors '#092719','#d6fbe8' -strip -quality 91 \
        "$package/contents/images/$dimensions.${original##*.}"
    cat > "$package/metadata.json" <<JSON
{"KPlugin":{"Id":"org.ayusos.wallpaper.$id","Name":"$name","Authors":[{"Name":"AyusOS"}]}}
JSON
done <<'WALLPAPERS'
arranque.png|arranque|AyusOS Arranque
ayusos-claro.jpg|ayusos-claro|AyusOS Claro
ayusos-oscuro.jpg|ayusos-oscuro|AyusOS Oscuro
emblema-claro.jpg|emblema-claro|Emblema Claro
emblema-oscuro.jpg|emblema-oscuro|Emblema Oscuro
granate.png|esmeralda|Esmeralda
guadarrama-claro.jpg|guadarrama-claro|Guadarrama Claro
guadarrama-oscuro.jpg|guadarrama-oscuro|Guadarrama Oscuro
horizonte-claro.png|horizonte-claro|Horizonte Claro
horizonte-oscuro.png|horizonte-oscuro|Horizonte Oscuro
matrix-claro.jpg|matrix-claro|Matrix Claro
matrix-oscuro.jpg|matrix-oscuro|Matrix Oscuro
perla.png|perla|Perla Verde
WALLPAPERS
