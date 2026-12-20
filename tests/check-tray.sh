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
pending="$root/usr/share/icons/hicolor/scalable/apps/ayusos-update-pending.svg"
test -s "$pending"
for tray_icon_style in blue light dark; do
    for colorblind_mode in '' -cb; do
        for provider in packages aur flatpak; do
            result="$statedir/last_updates_check_$provider"
            echo 'demo 1 -> 2' > "$result"
            source "$lib/check.sh" --check test
            grep -Fxq ayusos-update-pending "$statedir/tray_icon"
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
