#!/bin/bash
# Real installed Debian VM, only the explicitly created throwaway test account.
set -euo pipefail
export LC_ALL=C.UTF-8
mode=$1
phase=$2
case "$mode" in bios|uefi) ;; *) exit 2 ;; esac
case "$phase" in installed|recover|liveverify) ;; *) exit 2 ;; esac
test "$(id -un)" = ayuslab
test "$(systemd-detect-virt)" = kvm || test "$(systemd-detect-virt)" = qemu
! grep -qw boot=live /proc/cmdline
test ! -d /run/live/medium
base=http://10.0.2.2:8765
logfile=$(mktemp)
exec 3>&1
exec >"$logfile" 2>&1
root() { printf '%s\n' ayuslab2026 | sudo -S -- "$@"; }
finish() {
  rc=$?
  trap - EXIT
  echo "AYUS_TEST_EXIT=$rc"
  curl -fsS --retry 3 -X POST --data-binary @"$logfile" "$base/$phase/$rc" || true
  echo "AYUS_TEST_EXIT=$rc" >&3
  exit "$rc"
}
trap finish EXIT
set -x
if [[ "$mode" == uefi ]]; then test -d /sys/firmware/efi; else test ! -d /sys/firmware/efi; fi
grep -Fx 'AYUSOS_VERSION="2.0"' /etc/os-release
test "$(findmnt -n -o FSTYPE --mountpoint /)" = btrfs
findmnt --target /
findmnt --target /home
test -s /boot/grub/grub.cfg
test "$(readlink -f /etc/localtime)" = /usr/share/zoneinfo/Europe/Madrid
grep -Eq '^[[:space:]]*XKBLAYOUT="?es"?[[:space:]]*$' /etc/default/keyboard
grep -Eq '^[[:space:]]*LANG="?es_ES\.UTF-8"?[[:space:]]*$' /etc/default/locale

test ! -e /usr/share/applications/ayusos-instalar.desktop
for pair in 'ayusos-release 2.0' 'ayusos-branding 2.0' 'aio-debian-gui 1:2.0.0' 'ayusos-control-center 2.0.0'; do
  read -r p version <<< "$pair"
  test "$(dpkg-query -W -f='${Version}' "$p")" = "$version"
done
test "$(dpkg-query -W -f='${db:Status-Status}' "linux-image-$(uname -r)")" = installed
[[ "$XDG_CURRENT_DESKTOP" == *GNOME* ]]
gnome-shell --version

# Reproduce the reported desktop launch without changing the packages or profile.
dpkg-query -W 'libreoffice*' 'ure' 'uno-libs-private' 'libuno*' || :
dpkg --audit
type -a libreoffice
readlink -f "$(command -v libreoffice)"
ldd /usr/lib/libreoffice/program/soffice.bin
ldd /usr/lib/libreoffice/program/libvclplug_gtk3lo.so || :
env | grep -E '^(LANG|LC_ALL|DISPLAY|WAYLAND_DISPLAY|SAL_USE_VCLPLUGIN|LD_LIBRARY_PATH|XDG_CURRENT_DESKTOP)=' || :
test "$phase" = installed
# Exact broken config first, then the same targeted repair given to Julio.
target=/etc/libreoffice/registry/main.xcd
default=/usr/lib/libreoffice/share/.registry/main.xcd
printf '%s  %s\n' fda9a2f1bfa01c14b6e7793adf1a51779c2193dd6b2a443008612ada208d9461 "$target" | sha256sum -c
printf '%s  %s\n' a2b502ba606366b1f8183f9ed7ab1abd4251f524b75259631f627c84f3e61a4a "$default" | sha256sum -c
root install -d /var/backups/ayusos
root cp -a --backup=numbered "$target" /var/backups/ayusos/libreoffice-main.xcd
root install -m 644 "$default" "$target"
cmp "$target" "$default"
printf '%s  %s\n' fda9a2f1bfa01c14b6e7793adf1a51779c2193dd6b2a443008612ada208d9461 /var/backups/ayusos/libreoffice-main.xcd | sha256sum -c
echo TARGETED_INSTALLED_REGISTRY_REPAIRED
dir=$(mktemp -d)
printf 'Prueba de apertura de Writer AyusOS Linux 2.0\n' >"$dir/prueba.txt"
set +e
timeout 45 env -u LC_ALL LANG=es_ES.UTF-8 libreoffice "-env:UserInstallation=file://$dir/temp-profile" --headless --convert-to pdf --outdir "$dir" "$dir/prueba.txt"
headless=$?
set -e
echo "INSTALLED_LIBREOFFICE_HEADLESS_RC=$headless"
test "$headless" = 0
test -s "$dir/prueba.pdf"
ls -l "$dir"
pgrep -a -u "$UID" soffice.bin || :
env -u LC_ALL LANG=es_ES.UTF-8 libreoffice --writer >"$dir/default.log" 2>&1 &
launcher=$!
for i in {1..20}; do
    if pgrep -u "$UID" -x soffice.bin >/dev/null; then break; fi
    sleep 1
done
sleep 5
cat "$dir/default.log"
if ! pgrep -a -u "$UID" -x soffice.bin; then
    wait "$launcher" || :
    echo ISO20_LIBREOFFICE_WRITER_PROCESS_FAILED
    journalctl --user -b -n 50 --no-pager || :
    exit 1
fi
echo ISO20_LIBREOFFICE_WRITER_PROCESS_PASS
# Keep the real window available to the QEMU screenshot/OCR test.
exit 0
