#!/usr/bin/env bash
set -euo pipefail
cd "${1:?}"
project=https://github.com/julioayusoalende-hue/AyusOS-Rolling
# Preserve Exec, D-Bus identifiers, Polkit action IDs and authentication rules.
sed -Ei '/^(Name|Comment|GenericName|Keywords)(\[[^]]+\])?=/ {
    s/Cachy[- ]Update/AyusOS Update/Ig
    s/CachyOS/AyusOS/Ig
}' usr/share/applications/*.desktop etc/xdg/autostart/arch-update-tray.desktop etc/skel/.config/autostart/cachyos-hello.desktop
sed -Ei "s@<vendor>.*</vendor>@<vendor>AyusOS</vendor>@
    s@<vendor_url>.*</vendor_url>@<vendor_url>$project</vendor_url>@
    s@<icon_name>cachyos-pi</icon_name>@<icon_name>ayusos-software</icon_name>@
    s@<icon_name>cachyos-kernel-manager</icon_name>@<icon_name>ayusos-kernel</icon_name>@" usr/share/polkit-1/actions/org.cachyos.*.policy
sed -Ei "s@(<name[^>]*>)[^<]*CachyOS[^<]*(</name>)@\\1AyusOS Software\\2@
    s@CachyOS and Arch repositories@base system and Arch repositories@
    s@for CachyOS@for AyusOS@
    s@https://github.com/CachyOS/packageinstaller@$project@g
    /<developer /,/<\\/developer>/s@<name>AyusOS Software</name>@<name>AyusOS</name>@
    s@<developer id=\\\"org.cachyos\\\">@<developer id=\\\"org.ayusos\\\">@" usr/share/metainfo/org.cachyos.cachyos-pi.metainfo.xml
sed -i 's/--app-name=CachyOS /--app-name=AyusOS /' usr/share/cachyos-hello/scripts/terminal-helper usr/lib/cachyos-kernel-manager/terminal-helper
sed -i 's@^Exec=/usr/bin/cachyos-hello@Exec=/usr/local/bin/ayusos-app bienvenida@' etc/skel/.config/autostart/cachyos-hello.desktop
