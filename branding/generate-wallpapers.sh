#!/usr/bin/env bash
# Package the AyusOS wallpapers for Plasma.
set -euo pipefail

source_repo=${1:?Indica el repositorio de AyusOS Debian}
destination=${2:?Indica el directorio de fondos de Plasma}
revision=94bec80306cbecdc314402a42f0ffea12a572806
prefix=config/includes.chroot/usr/share/backgrounds/ayusos
originals=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/wallpapers" && pwd)
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT

write_metadata() {
    local package=$1 id=$2 name=$3
    cat > "$package/metadata.json" <<JSON
{"KPlugin":{"Id":"org.ayusos.wallpaper.$id","Name":"$name","Authors":[{"Name":"AyusOS"}]}}
JSON
}

while IFS='|' read -r original id name; do
    package="$destination/org.ayusos.wallpaper.$id"
    install -d "$package/contents/images"
    git -C "$source_repo" show "$revision:$prefix/$original" > "$work/$original"
    dimensions=$(magick identify -format '%wx%h' "$work/$original")
    image="$work/$original"
    if [[ "$id" == ayusos-claro || "$id" == ayusos-oscuro ]]; then
        # The two main wallpapers share the same lettering coordinates at 3840 × 2160.
        magick \
            \( "$image" -crop 1140x1+1350+1436 +repage \) \
            \( "$image" -crop 1140x1+1350+1520 +repage \) \
            -append -filter Triangle -resize '1140x84!' "$work/subtitle-background.png"
        ink='#1c2721'
        [[ "$id" != ayusos-oscuro ]] || ink='#e1f3e8'
        magick "$image" "$work/subtitle-background.png" -geometry +1350+1437 -composite \
            -font DejaVu-Sans -pointsize 55 -fill "$ink" -gravity North \
            -annotate +0+1446 'Rolling Release · KDE Plasma' "$work/rolling.png"
        image="$work/rolling.png"
    fi
    magick "$image" -colorspace gray -colorspace sRGB \
        \( -size 1x256 gradient:'#092719-#d6fbe8' \) -clut -type TrueColor -strip -quality 91 \
        "$package/contents/images/$dimensions.${original##*.}"
    write_metadata "$package" "$id" "$name"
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

while IFS='|' read -r id name; do
    package="$destination/org.ayusos.wallpaper.$id"
    dimensions=$(magick identify -format '%wx%h' "$originals/$id/claro.jpg")
    install -Dm644 "$originals/$id/claro.jpg" "$package/contents/images/$dimensions.jpg"
    install -Dm644 "$originals/$id/oscuro.jpg" "$package/contents/images_dark/$dimensions.jpg"
    write_metadata "$package" "$id" "$name"
done <<'PAIRS'
falla-de-jade|Falla de Jade
anillo-de-bruma|Anillo de Bruma
PAIRS
