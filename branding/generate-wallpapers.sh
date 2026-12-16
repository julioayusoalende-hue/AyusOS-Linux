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
{"KPlugin":{"Id":"$id","Name":"$name","Authors":[{"Name":"AyusOS"}]}}
JSON
}

# Breeze uses Next when the desktop has no explicit image.
default="$destination/Next"
install -d "$default/contents/images"
git -C "$source_repo" show "$revision:$prefix/ayusos-oscuro.jpg" > "$work/default.jpg"
magick \
    \( "$work/default.jpg" -crop 1140x1+1350+1436 +repage \) \
    \( "$work/default.jpg" -crop 1140x1+1350+1520 +repage \) \
    -append -filter Triangle -resize '1140x84!' "$work/subtitle-background.png"
magick "$work/default.jpg" "$work/subtitle-background.png" -geometry +1350+1437 -composite \
    -font DejaVu-Sans -pointsize 55 -fill '#e1f3e8' -gravity North \
    -annotate +0+1446 'Rolling Release · KDE Plasma' "$work/rolling.png"
magick "$work/rolling.png" -colorspace gray -colorspace sRGB \
    \( -size 1x256 gradient:'#092719-#d6fbe8' \) -clut -type TrueColor -strip -quality 91 \
    "$default/contents/images/3840x2160.jpg"
write_metadata "$default" Next 'AyusOS Oscuro'

while IFS='|' read -r id name; do
    plugin="org.ayusos.wallpaper.$id"
    package="$destination/$plugin"
    while IFS='|' read -r variant directory; do
        original="$originals/$id/$variant.jpg"
        target="$package/contents/$directory/2560x1440.jpg"
        if [[ $(magick identify -format '%wx%h' "$original") == 2560x1440 ]]; then
            install -Dm644 "$original" "$target"
        else
            install -d "$package/contents/$directory"
            magick "$original" -filter Lanczos -resize '2560x1440^' -gravity center \
                -extent 2560x1440 -strip -quality 94 "$target"
        fi
    done <<'VARIANTS'
claro|images
oscuro|images_dark
VARIANTS
    write_metadata "$package" "$plugin" "$name"
done <<'PAIRS'
falla-de-jade|Falla de Jade
anillo-de-bruma|Anillo de Bruma
costa-del-flysch|Costa del Flysch
patio-de-azahar|Patio de Azahar
teide-de-obsidiana|Teide de Obsidiana
lavanda-de-la-alcarria|Lavanda de la Alcarria
pulso-de-terminal|Pulso de Terminal
madrid-gran-via|Madrid · Gran Vía
blason-ayuso|Blasón de Ayuso
templario|El templario de Ayuso
tempestad|Tempestad del Atlántico
PAIRS
