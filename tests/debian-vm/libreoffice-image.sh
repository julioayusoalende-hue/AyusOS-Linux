#!/bin/bash
set -Eeuo pipefail
root=$(realpath -e "$1")
test "$EUID" = 0
test -d "$root/var/lib/dpkg"
grep -Fxq 'AYUSOS_VERSION="2.0"' "$root/etc/ayusos-release"
mount --bind /dev "$root/dev"
mount -t proc proc "$root/proc"
trap 'umount "$root/proc" || :; umount "$root/dev" || :' EXIT
chroot "$root" dpkg-query -W 'libreoffice*' 'ure' 'uno-libs-private' 'libuno*' || :
chroot "$root" dpkg --audit
chroot "$root" dpkg -V libreoffice-core libreoffice-common libreoffice-gtk3 libreoffice-writer libreoffice-calc libreoffice-impress libreoffice-draw ure uno-libs-private || :
ls -l "$root/usr/bin/libreoffice" "$root/usr/lib/libreoffice/program/soffice" "$root/usr/lib/libreoffice/program/soffice.bin"
chroot "$root" ldd /usr/lib/libreoffice/program/soffice.bin
chroot "$root" ldd /usr/lib/libreoffice/program/libvclplug_gtk3lo.so || :
install -d -o 65534 -g 65534 -m700 "$root/tmp/lo-lab" "$root/tmp/lo-lab/runtime"
printf 'Prueba de LibreOffice de AyusOS Debian 2.0\n' > "$root/tmp/lo-lab/prueba.txt"
chown 65534:65534 "$root/tmp/lo-lab/prueba.txt"
lo(){ timeout 45 chroot --userspec=65534:65534 "$root" /usr/bin/env HOME=/tmp/lo-lab XDG_RUNTIME_DIR=/tmp/lo-lab/runtime LANG=es_ES.UTF-8 LC_ALL=es_ES.UTF-8 /usr/bin/libreoffice -env:UserInstallation=file:///tmp/lo-lab/profile "$@"; }
set +e
lo --headless --version
ver=$?
lo --headless --convert-to pdf --outdir /tmp/lo-lab /tmp/lo-lab/prueba.txt
conv=$?
set -e
echo "LIBREOFFICE_VERSION_RC=$ver CONVERSION_RC=$conv"
test "$ver" = 0
test "$conv" = 0
test -s "$root/tmp/lo-lab/prueba.pdf"
head -c 5 "$root/tmp/lo-lab/prueba.pdf" | grep -aFx '%PDF-'
echo ISO20_LIBREOFFICE_HEADLESS_PASS
