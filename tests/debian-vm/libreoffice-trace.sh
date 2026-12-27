#!/bin/bash
set -Eeuo pipefail
root=$(realpath -e "$1")
out=$(realpath -e "$2")
test "$EUID" = 0
test -d "$root/var/lib/dpkg"
grep -Fxq 'AYUSOS_VERSION="2.0"' "$root/etc/ayusos-release"
mount --bind /dev "$root/dev"
mount -t proc proc "$root/proc"
trap 'umount "$root/proc" || :; umount "$root/dev" || :; chmod -R a+rX "$out"' EXIT
stat -c '%a %U:%G %n' "$root" "$root/tmp" "$root/etc" "$root/usr/lib/libreoffice/program" "$root/etc/libreoffice" || :
for file in unorc bootstraprc fundamentalrc services.rdb types.rdb; do
    ls -l "$root/usr/lib/libreoffice/program/$file" || :
    if test -L "$root/usr/lib/libreoffice/program/$file"; then
        chroot "$root" readlink -f "/usr/lib/libreoffice/program/$file" || :
    fi
done
chroot "$root" /bin/sh -c 'find -L /usr/lib/libreoffice /etc/libreoffice -type l -print' || :
chroot "$root" /bin/sh -c 'ls -la /etc/libreoffice /usr/lib/libreoffice/program/services /usr/lib/libreoffice/program/types 2>/dev/null' || :
for p in ure uno-libs-private libreoffice-core libreoffice-common; do
    echo "PACKAGE=$p"
    chroot "$root" dpkg -L "$p" | grep -E '\.(rdb|rc)$|/(unorc|bootstraprc|fundamentalrc|sofficerc)$' || :
done
install -d -o 65534 -g 65534 -m700 "$root/tmp/lo-lab" "$root/tmp/lo-lab/runtime"
trace(){
    local label=$1
    shift
    set +e
    timeout 60 strace -f -s 200 -e trace=%file,process -o "$out/$label.strace" chroot --userspec=65534:65534 "$root" /usr/bin/env HOME=/tmp/lo-lab XDG_RUNTIME_DIR=/tmp/lo-lab/runtime LANG=es_ES.UTF-8 LC_ALL=es_ES.UTF-8 SAL_LOG=+WARN /usr/bin/libreoffice "-env:UserInstallation=file:///tmp/lo-lab/$label" "$@"
    local rc=$?
    set -e
    echo "$label RC=$rc"
    tail -70 "$out/$label.strace"
    grep -E 'EACCES|EPERM|ENOENT.*(libreoffice|rdb|unorc|bootstraprc)|/etc/machine-id' "$out/$label.strace" | tail -70 || :
    return "$rc"
}
trace before --headless --version || :
# The ISO intentionally ships a blank machine-id. This is diagnostic only,
# in a temporary extracted filesystem, not a change to the published image.
chroot "$root" dbus-uuidgen --ensure=/etc/machine-id || :
if test ! -s "$root/var/lib/dbus/machine-id"; then
    install -d "$root/var/lib/dbus"
    rm -f "$root/var/lib/dbus/machine-id"
    ln -s /etc/machine-id "$root/var/lib/dbus/machine-id"
fi
trace with-machine-id --headless --version || :
# Inspect whether all installed package-owned file permissions are usable by
# the unprivileged user, including paths not covered by md5 checks.
chroot --userspec=65534:65534 "$root" /bin/sh -c 'for f in /usr/lib/libreoffice/program/{unorc,bootstraprc,fundamentalrc,services.rdb,types.rdb}; do [ -r "$f" ] || echo "not readable: $f"; done' || :
echo LIBREOFFICE_TRACE_COMPLETE
