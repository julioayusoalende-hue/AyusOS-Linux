#!/usr/bin/env bash
# Exercise the packaged check stage with deterministic Pacman, AUR and Flatpak results.
set -euo pipefail
root=${1:-}
lib="$root/usr/share/arch-update/lib"
statedir=$(mktemp -d)
trap 'rm -rf -- "$statedir"' EXIT
libdir=$statedir
notification_support=''
touch "$libdir/check_updates.sh" "$statedir"/last_updates_check_{packages,aur,flatpak}
source <(sed -n '/^icon_up-to-date() {/,/^}/p; /^icon_updates-available() {/,/^}/p' "$lib/common.sh")
pending="$root/usr/share/icons/hicolor/scalable/apps/ayusospending.svg"
test -s "$pending"
for tray_icon_style in blue light dark; do
    for colorblind_mode in '' -cb; do
        for provider in packages aur flatpak; do
            result="$statedir/last_updates_check_$provider"
            echo 'demo 1 -> 2' > "$result"
            source "$lib/check.sh" --check test
            grep -Fxq ayusospending "$statedir/tray_icon"
            : > "$result"
            source "$lib/check.sh" --check test
            grep -Fxq "cachy-update-$tray_icon_style" "$statedir/tray_icon"
            idle="$root/usr/share/ayusos-profile/usr/local/share/icons/hicolor/scalable/apps/$(cat "$statedir/tray_icon").svg"
            test -s "$idle"
            grep -q '<circle ' "$idle"
            grep -q '<rect ' "$pending"
        done
    done
done
# Test the lookup Plasma uses. Dash fallbacks can select the generic app icon.
export XDG_CONFIG_HOME="$statedir/config" XDG_CACHE_HOME="$statedir/cache"
export XDG_DATA_DIRS="$root/usr/share/ayusos-profile/usr/local/share:$root/usr/share:/usr/share"
export QT_QPA_PLATFORM=offscreen
mkdir -p "$XDG_CONFIG_HOME"
printf '[Icons]\nTheme=AyusOS\n' > "$XDG_CONFIG_HOME/kdeglobals"
resolved=$(kiconfinder6 ayusospending)
cmp "$pending" "$resolved"
