#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME=$tmp/home XDG_CONFIG_HOME=$tmp/home/.config XDG_STATE_HOME=$tmp/home/.state
mkdir -p "$tmp/skel/"{autostart,ghostty} "$tmp/boot"
cp config.ghostty "$tmp/skel/ghostty/"
echo '[Desktop Entry]' > "$tmp/skel/autostart/cachyos-hello.desktop"
sed -e "s|^skel=.*|skel=$tmp/skel|" -e 's@exec /usr/local/bin/ayusos-app bienvenida@echo welcome >> "$HOME/log"@' migrate-user > "$tmp/user"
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
