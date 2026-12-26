#!/usr/bin/env bash
set -euo pipefail
cd "${1:?}"
project=https://github.com/julioayusoalende-hue/AyusOS-Rolling
# Preserve Exec, D-Bus identifiers, Polkit action IDs and authentication rules.
other_desktops=()
for file in usr/share/applications/*.desktop; do
    [[ $file == usr/share/applications/cachyos-pi.desktop ]] || other_desktops+=("$file")
done
other_policies=()
for file in usr/share/polkit-1/actions/org.cachyos.*.policy; do
    [[ $file == usr/share/polkit-1/actions/org.cachyos.cachyos-pi.policy ]] || other_policies+=("$file")
done
sed -Ei '/^(Name|Comment|GenericName|Keywords)(\[[^]]+\])?=/ {
    s/Cachy[- ]Update/AyusOS Update/Ig
    s/CachyOS/AyusOS/Ig
}' "${other_desktops[@]}" etc/xdg/autostart/arch-update-tray.desktop etc/skel/.config/autostart/cachyos-hello.desktop
sed -Ei "s@<vendor>.*</vendor>@<vendor>AyusOS</vendor>@
    s@<vendor_url>.*</vendor_url>@<vendor_url>$project</vendor_url>@
    s@<icon_name>cachyos-pi</icon_name>@<icon_name>ayusos-software</icon_name>@
    s@<icon_name>cachyos-kernel-manager</icon_name>@<icon_name>ayusos-kernel</icon_name>@" "${other_policies[@]}"
sed -i 's/--app-name=CachyOS /--app-name=AyusOS /' usr/share/cachyos-hello/scripts/terminal-helper usr/lib/cachyos-kernel-manager/terminal-helper
sed -i 's@^Exec=/usr/bin/cachyos-hello@Exec=/usr/local/bin/ayusos-app bienvenida@' etc/skel/.config/autostart/cachyos-hello.desktop
