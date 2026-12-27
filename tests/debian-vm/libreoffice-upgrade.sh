#!/bin/bash
set -Eeuo pipefail
root=$(realpath -e "$1")
pkg=$(realpath -e "$2")
test "$EUID" = 0
grep -Fxq 'AYUSOS_VERSION="2.0"' "$root/etc/ayusos-release"
target="$root/etc/libreoffice/registry/main.xcd"
default="$root/usr/lib/libreoffice/share/.registry/main.xcd"
bad=fda9a2f1bfa01c14b6e7793adf1a51779c2193dd6b2a443008612ada208d9461
good=a2b502ba606366b1f8183f9ed7ab1abd4251f524b75259631f627c84f3e61a4a
printf '%s  %s\n' "$bad" "$target" | sha256sum -c
printf '%s  %s\n' "$good" "$default" | sha256sum -c
mount --bind /dev "$root/dev"
mount -t proc proc "$root/proc"
trap 'umount "$root/proc" || :; umount "$root/dev" || :' EXIT
install -m644 "$pkg" "$root/tmp/ayusos-release_2.0.1_all.deb"
chroot "$root" dpkg -i /tmp/ayusos-release_2.0.1_all.deb
grep -Fxq 'AYUSOS_VERSION="2.0.1"' "$root/etc/ayusos-release"
test -x "$root/usr/lib/ayusos/reparar-registro-libreoffice"
cmp "$target" "$default"
backups=("$root"/var/backups/ayusos-libreoffice.*/main.xcd)
test "${#backups[@]}" = 1
printf '%s  %s\n' "$bad" "${backups[0]}" | sha256sum -c
chroot "$root" dpkg --audit
chroot "$root" /usr/lib/ayusos/reparar-registro-libreoffice
# Once good, must not create another backup. Custom registry must survive.
test "$(find "$root/var/backups" -name main.xcd | wc -l)" = 1
printf '\n<!-- local custom configuration fixture -->\n' >> "$target"
custom=$(sha256sum "$target" | cut -d' ' -f1)
chroot "$root" /usr/lib/ayusos/reparar-registro-libreoffice
printf '%s  %s\n' "$custom" "$target" | sha256sum -c
test "$(find "$root/var/backups" -name main.xcd | wc -l)" = 1
install -m644 "$default" "$target"
install -d -o 65534 -g 65534 -m700 "$root/tmp/lo-lab" "$root/tmp/lo-lab/runtime"
printf 'Prueba de actualización 2.0.1\n' > "$root/tmp/lo-lab/prueba.txt"
chown 65534:65534 "$root/tmp/lo-lab/prueba.txt"
timeout 45 chroot --userspec=65534:65534 "$root" /usr/bin/env HOME=/tmp/lo-lab XDG_RUNTIME_DIR=/tmp/lo-lab/runtime LANG=es_ES.UTF-8 /usr/bin/libreoffice -env:UserInstallation=file:///tmp/lo-lab/profile --headless --convert-to pdf --outdir /tmp/lo-lab /tmp/lo-lab/prueba.txt
test -s "$root/tmp/lo-lab/prueba.pdf"
echo DEBIAN_201_REAL_UPGRADE_REPAIR_CUSTOM_PRESERVED_PASS
