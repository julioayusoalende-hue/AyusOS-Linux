#!/usr/bin/env bash
# Build the same theme resources for the live system and the signed profile.
set -euo pipefail
root=${1:?staging root}
[[ $root == /* && $root != / ]]
cd "$(dirname "$0")"
logo=../../archiso/airootfs/usr/share/icons/hicolor/256x256/apps/ayusos.png
grub=$root/usr/share/grub/themes/AyusOS
install -Dm644 theme.txt "$grub/theme.txt"
install -Dm644 AyusOS "$root/usr/share/ghostty/themes/AyusOS"
install -Dm644 login.conf "$root/usr/lib/plasmalogin/plasmalogin.conf.d/90-ayusos.conf"
mkdir -p "$root/usr/share/ayusos"
# Keep the middle of the canvas clear for the greeter and boot menu.
render() {
    local mode=$1 width=$2
    {
        cat <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1920" height="1080">
<defs>
 <linearGradient id="sky" x2="95%" y2="100%">
  <stop stop-color="#103e33"/><stop offset=".46" stop-color="#071813"/><stop offset=".8" stop-color="#041a1e"/><stop offset="1" stop-color="#104439"/>
 </linearGradient>
 <linearGradient id="silk" x1="0%" y1="0%" x2="100%" y2="30%">
  <stop stop-color="#32d99b"/><stop offset=".28" stop-color="#0e715e"/><stop offset=".52" stop-color="#0d312b"/><stop offset=".75" stop-color="#1b8c80"/><stop offset="1" stop-color="#83fdb0"/>
 </linearGradient>
 <g id="wave" fill="none" stroke="url(#silk)">
SVG
        for ((i=0;i<80;i++)); do
            printf '<path d="M-50 %d C380 %d 440 %d 970 %d S1700 %d 1990 %d" stroke-width="1.5" opacity=".42"/>\n' \
              "$((660+i*8))" "$((1220-i*4))" "$((750+i*6))" "$((1020+i*2))" "$((1040+i*5))" "$((220+i*11))"
        done
        cat <<'SVG'
 </g>
</defs>
<rect width="1920" height="1080" fill="url(#sky)"/>
<use xlink:href="#wave" transform="rotate(180 960 540) translate(0 145)" opacity=".42"/>
<use xlink:href="#wave"/>
<use xlink:href="#wave" transform="translate(0 130)" opacity=".4"/>
SVG
        if [[ $mode == grub ]]; then
            echo '<rect width="1920" height="1080" fill="#02130f" opacity=".45"/>'
        fi
        printf '<image x="1656" y="95" width="116" height="116" xlink:href="data:image/png;base64,%s"/></svg>\n' "$(base64 -w0 "$logo")"
    } | rsvg-convert -w "$width" -f png
}
render login 3840 > "$root/usr/share/ayusos/aurora.png"
render grub 1280 | magick png:- -depth 8 -strip PNG24:"$grub/aurora.png"
magick -size 8x8 xc:'#69f6bc' PNG24:"$grub/selected_c.png"
