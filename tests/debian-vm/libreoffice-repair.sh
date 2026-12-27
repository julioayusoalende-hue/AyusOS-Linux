#!/bin/bash
set -Eeuo pipefail
root=$(realpath -e "$1")
out=$(realpath -e "$2")
test "$EUID" = 0
grep -Fxq 'AYUSOS_VERSION="2.0"' "$root/etc/ayusos-release"
mount --bind /dev "$root/dev"
mount -t proc proc "$root/proc"
trap 'umount "$root/proc" || :; umount "$root/dev" || :; chmod -R a+rX "$out"' EXIT
install -d -o 65534 -g 65534 -m700 "$root/tmp/lo-lab" "$root/tmp/lo-lab/runtime"
printf 'Documento de prueba AyusOS Debian 2.0\n' >"$root/tmp/lo-lab/test.txt"
chown 65534:65534 "$root/tmp/lo-lab/test.txt"
chroot "$root" python3 - <<'PY'
from pathlib import Path
import xml.etree.ElementTree as ET
import subprocess
registry=Path('/usr/lib/libreoffice/share/registry')
for p in sorted(registry.glob('*.xcd')):
    proc=subprocess.run(['dpkg-query','-S',str(p)],text=True,capture_output=True)
    try:
        ET.parse(p)
        print('REGISTRY_OK',p.name,p.stat().st_size,proc.stdout.strip() or 'UNOWNED')
    except Exception as e:
        print('REGISTRY_INVALID',p.name,repr(e),proc.stdout.strip() or 'UNOWNED')
PY
chroot "$root" dpkg-query -S /usr/lib/libreoffice/share/registry/main.xcd || :
chroot "$root" sha256sum /usr/lib/libreoffice/share/registry/main.xcd
lo(){
    local label=$1
    shift
    timeout 60 chroot --userspec=65534:65534 "$root" /usr/bin/env HOME=/tmp/lo-lab XDG_RUNTIME_DIR=/tmp/lo-lab/runtime LANG=es_ES.UTF-8 /usr/bin/libreoffice "-env:UserInstallation=file:///tmp/lo-lab/$label" "$@"
}

lo before --headless --version || :
# Debian deliberately ships a versioned default in .registry and a ucf
# managed live symlink. Check both inside the chroot (absolute symlinks).
chroot "$root" readlink -f /usr/lib/libreoffice/share/registry/main.xcd
chroot "$root" ls -l /usr/lib/libreoffice/share/registry/main.xcd /usr/lib/libreoffice/share/.registry/main.xcd
chroot "$root" sha256sum /usr/lib/libreoffice/share/registry/main.xcd /usr/lib/libreoffice/share/.registry/main.xcd
chroot "$root" dpkg-query -S /usr/lib/libreoffice/share/.registry/main.xcd
chroot "$root" grep -F 'registry/main.xcd' /var/lib/ucf/hashfile || :
if ! chroot "$root" cmp -s /usr/lib/libreoffice/share/registry/main.xcd /usr/lib/libreoffice/share/.registry/main.xcd; then
    echo MAIN_REGISTRY_DIFFERS_FROM_PACKAGED_DEFAULT
    target=$(chroot "$root" readlink -f /usr/lib/libreoffice/share/registry/main.xcd)
    test "$target" = /etc/libreoffice/registry/main.xcd
    cp -a -- "$root$target" "$root/tmp/main.xcd.before"
    chroot "$root" install -o root -g root -m644 /usr/lib/libreoffice/share/.registry/main.xcd "$target.ayusos-test"
    chroot "$root" mv -T "$target.ayusos-test" "$target"
    if lo registry-fix --headless --version && lo registry-fix --headless --convert-to pdf --outdir /tmp/lo-lab /tmp/lo-lab/test.txt && test -s "$root/tmp/lo-lab/test.pdf"; then
        echo TARGETED_MAIN_REGISTRY_REPAIR_PASS
        exit 0
    fi
    echo TARGETED_MAIN_REGISTRY_NOT_SUFFICIENT
    cp -a -- "$root/tmp/main.xcd.before" "$root$target"
fi
# Trace the C++ exception in the exact ISO. Do not fetch any protected memory;
# output is from a throwaway test process with no personal information.
set +e
timeout 90 gdb -q -batch -ex 'set pagination off' -ex 'set debuginfod enabled off' \
    -ex "set sysroot $root" -ex 'set confirm off' -ex 'catch throw' -ex run -ex 'bt 35' -ex 'p $_exception' -ex 'info registers rdi rsi' --args \
    chroot --userspec=65534:65534 "$root" /usr/bin/env HOME=/tmp/lo-lab XDG_RUNTIME_DIR=/tmp/lo-lab/runtime LANG=es_ES.UTF-8 /usr/lib/libreoffice/program/soffice.bin -env:UserInstallation=file:///tmp/lo-lab/trace --headless --version >"$out/gdb.log" 2>&1
set -e
tail -70 "$out/gdb.log"
# This is an extracted disposable copy; no installed user's profile or host
# package is touched. Use only signed official Debian packages, same version.
cp --remove-destination /etc/resolv.conf "$root/etc/resolv.conf"
cat >"$root/tmp/lo-official.list" <<'LIST'
deb http://deb.debian.org/debian trixie main
deb http://deb.debian.org/debian-security trixie-security main
deb http://deb.debian.org/debian trixie-updates main
LIST
aptlo(){ chroot "$root" apt-get -o Acquire::Retries=3 -o Dir::Etc::sourcelist=/tmp/lo-official.list -o Dir::Etc::sourceparts=- "$@"; }
aptlo -o APT::Update::Error-Mode=any update
version=$(chroot "$root" dpkg-query -W -f='${Version}' libreoffice-core)
echo "INSTALLED_VERSION=$version"
packages=()
for pkg in libreoffice-common libreoffice-core libreoffice-gtk3 libreoffice-writer ure uno-libs-private; do
    actual=$(chroot "$root" dpkg-query -W -f='${Version}' "$pkg")
    test "$actual" = "$version"
    packages+=("$pkg=$version")
done
aptlo -s --reinstall --no-remove install "${packages[@]}"
DEBIAN_FRONTEND=noninteractive aptlo -y --reinstall --no-remove -o Dpkg::Options::=--force-confmiss install "${packages[@]}"
chroot "$root" sha256sum /usr/lib/libreoffice/share/registry/main.xcd
if lo reinstalled --headless --version && lo reinstalled --headless --convert-to pdf --outdir /tmp/lo-lab /tmp/lo-lab/test.txt && test -s "$root/tmp/lo-lab/test.pdf"; then
    echo EXACT_VERSION_REINSTALL_REPAIR_PASS
else
    echo SAME_VERSION_REINSTALL_DID_NOT_REPAIR
fi
echo LO_REPAIR_DIAG_COMPLETE
