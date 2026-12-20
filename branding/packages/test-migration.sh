#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME=$tmp/home XDG_CONFIG_HOME=$tmp/home/.config XDG_STATE_HOME=$tmp/home/.state
mkdir -p "$tmp/skel/"{autostart,ghostty} "$tmp/boot"
cp config.ghostty "$tmp/skel/ghostty/"
echo '[Desktop Entry]' > "$tmp/skel/autostart/cachyos-hello.desktop"
sed -e "/ayusos-ghostty-default/d" -e "s|^skel=.*|skel=$tmp/skel|" -e 's@exec /usr/local/bin/ayusos-app bienvenida@echo welcome >> "$HOME/log"@' migrate-user > "$tmp/user"
bash "$tmp/user"
bash "$tmp/user"
cmp config.ghostty "$XDG_CONFIG_HOME/ghostty/config.ghostty"
test "$(wc -l < "$HOME/log")" = 1
for file in config config.ghostty; do
    rm -f "$XDG_STATE_HOME/ayusos/desktop-1.5" "$XDG_CONFIG_HOME/ghostty/"config*
    echo custom > "$XDG_CONFIG_HOME/ghostty/$file"
    echo Hidden=true > "$XDG_CONFIG_HOME/autostart/cachyos-hello.desktop"
    bash "$tmp/user"
    grep -qx custom "$XDG_CONFIG_HOME/ghostty/$file"
    grep -qx Hidden=true "$XDG_CONFIG_HOME/autostart/cachyos-hello.desktop"
    test "$(ls "$XDG_CONFIG_HOME/ghostty"|wc -l)" = 1
done
sed "s|^for esp in .*|for esp in $tmp/boot; do|" fix-limine > "$tmp/fix"
f=$tmp/boot/limine.conf
printf '%s\n' 'timeout: 4' 'default_entry: 2' 'interface_branding: AyusOS Rolling Release' '/+AyusOS Rolling Release' '/+AyusOS Rolling Release' '  comment: machine-id=123' '  //linux-cachyos' '    protocol: linux' '/EFI fallback' > "$f"
cp "$f" "$tmp/original"
bash "$tmp/fix"
bash "$tmp/fix"
cmp "$tmp/original" "$f.ayusos-15.bak"
sed '4d' "$tmp/original" | cmp - "$f"
unlink "$f.ayusos-15.bak"
sed 's/timeout: 4/timeout: 9/' "$tmp/original" > "$f"
bash "$tmp/fix"
test ! -e "$f.ayusos-15.bak"
echo OK
sed 's/^  \/\//\/\//' "$tmp/original" > "$f"
bash "$tmp/fix"
test "$(grep -c '^/+' "$f")" = 1
p="$tmp/usr/share/ayusos-profile"
mkdir -p "$p/etc/xdg" "$p/usr/share" "$tmp/etc/xdg"
echo first > "$p/etc/xdg/defaults"
echo mine > "$tmp/etc/xdg/custom"
echo upstream > "$p/etc/xdg/custom"
bash protect-profile "$tmp"
echo next > "$p/etc/xdg/defaults"
bash protect-profile "$tmp"
grep -Fxq next "$tmp/etc/xdg/defaults"
echo local > "$tmp/etc/xdg/defaults"
bash protect-profile "$tmp"
grep -Fxq mine "$tmp/etc/xdg/custom"
grep -Fxq local "$tmp/etc/xdg/defaults"

art=$tmp/aurora
mkdir -p "$art"/{boot/efi,efi,usr/share/ayusos,usr/share/grub/themes/AyusOS}
img=$art/usr/share/grub/themes/AyusOS/aurora.png
echo aurora > "$img"
old=../../archiso/airootfs/usr/share/ayusos/arranque.png
cp "$old" "$art/usr/share/ayusos/arranque.png"
for esp in "$art"/{boot,efi,boot/efi}; do
    cp ../limine-branding.conf "$esp/limine.conf"
    cp "$old" "$esp/ayusos-arranque.png"
done
echo custom > "$art/efi/ayusos-arranque.png"
sed -i 's/ayusos-arranque/personal/' "$art/boot/efi/limine.conf"
bash refresh-boot-art "$art"
bash refresh-boot-art "$art"
cmp "$img" "$art/boot/ayusos-arranque.png"
cmp "$img" "$art/usr/share/ayusos/arranque.png"
cmp ../limine-branding.conf "$art/boot/limine.conf"
grep -Fxq custom "$art/efi/ayusos-arranque.png"
cmp "$old" "$art/boot/efi/ayusos-arranque.png"

# Calamares creates the account before the overlay replaces the old skel.
sed "s|^src=.*|src=$tmp/skel/ghostty/config.ghostty|" ghostty-default > "$tmp/aurora-user"
export XDG_CONFIG_HOME=$tmp/new-account
mkdir -p "$XDG_CONFIG_HOME/ghostty"
dst=$XDG_CONFIG_HOME/ghostty/config.ghostty
sed 's/^theme = AyusOS$/theme=/' config.ghostty > "$dst"
bash "$tmp/aurora-user"
bash "$tmp/aurora-user"
cmp config.ghostty "$dst"
echo 'theme = custom' > "$dst"
bash "$tmp/aurora-user"
grep -Fxq 'theme = custom' "$dst"
unlink "$dst"
ln -s "$tmp/original" "$dst"
bash "$tmp/aurora-user"
test -L "$dst"
