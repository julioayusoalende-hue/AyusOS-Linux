#!/usr/bin/env bash
# Package the AyusOS wallpapers for Plasma.
set -euo pipefail

# Older packaging jobs pass the former Debian source directory first.
destination=${2:-${1:?Indica el directorio de fondos de Plasma}}
branding=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
originals="$branding/wallpapers"

write_metadata() {
    local package=$1 id=$2 name=$3
    cat > "$package/metadata.json" <<JSON
{"KPlugin":{"Id":"$id","Name":"$name","Authors":[{"Name":"AyusOS"}]}}
JSON
}

# Breeze uses Next when the desktop has no explicit image.
default="$destination/Next"
while IFS="|" read -r variant directory; do
    image="$branding/cumbre-de-jade/$variant.jpg"
    [[ $(magick identify -format "%wx%h" "$image") == 3840x2160 ]] || exit 1
    install -Dm644 "$image" "$default/contents/$directory/3840x2160.jpg"
done <<'VARIANTS'
claro|images
oscuro|images_dark
VARIANTS
write_metadata "$default" Next "AyusOS · Cumbre de Jade"

# Keep Cumbre de Jade under the historic Next identifier. A separate package
# lets a user choose the old artwork again and keeps all previous collections.
quietud="$destination/org.ayusos.wallpaper.quietud-de-jade"
while IFS="|" read -r variant directory; do
    image="$branding/quietud-de-jade/$variant.png"
    [[ $(magick identify -format "%wx%h" "$image") == 3840x2160 ]] || exit 1
    install -Dm644 "$image" "$quietud/contents/$directory/3840x2160.png"
done <<'VARIANTS'
claro|images
oscuro|images_dark
VARIANTS
write_metadata "$quietud" org.ayusos.wallpaper.quietud-de-jade "AyusOS · Quietud de Jade"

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
