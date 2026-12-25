#!/bin/bash
# Real installed Debian VM, only the explicitly created throwaway test account.
set -euo pipefail
export LC_ALL=C.UTF-8
mode=$1
phase=$2
case "$mode" in bios|uefi) ;; *) exit 2 ;; esac
case "$phase" in installed|recover) ;; *) exit 2 ;; esac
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
grep -Eq '^[[:space:]]*XKBLAYOUT="?es"?[[:space:]]*
test ! -e /usr/share/applications/ayusos-instalar.desktop
for pair in 'ayusos-release 2.0' 'ayusos-branding 2.0' 'aio-debian-gui 1:1.6.19' 'ayusos-control-center 1.6.19'; do
  read -r p version <<< "$pair"
  test "$(dpkg-query -W -f='${Version}' "$p")" = "$version"
done
test "$(dpkg-query -W -f='${db:Status-Status}' "linux-image-$(uname -r)")" = installed
[[ "$XDG_CURRENT_DESKTOP" == *GNOME* ]]
gnome-shell --version
root /usr/local/libexec/ayusos-timeshift compatible
helper=/usr/lib/aio-debian-gui/extensions/ayusos/ayusos-recovery
if [[ "$phase" == recover ]]; then
    test "$(cat /etc/ayus20-vm-marker)" = before
    test "$(cat "$HOME/ayus20-home-marker")" = after
    ! dpkg-query -W -f='${db:Status-Status}' hello 2>/dev/null | grep -Fxq installed
    root apt-get -o APT::Update::Error-Mode=any update
    root dpkg --audit
    echo "REAL_DEBIAN20_RESTORATION_PASS:$mode"
    exit 0
fi
# Verify all installed sources normally, with original signature policies.
root apt-get -o APT::Update::Error-Mode=any update
root dpkg --audit
sudo -n true || true
root "$helper" snapshot-status | tee /tmp/ayus-snapshot-status.json
root "$helper" snapshots | tee /tmp/ayus-snapshots-before.json
python3 - <<'PY'
import json
s=json.load(open("/tmp/ayus-snapshots-before.json"))
assert s["success"] and s["snapshots"],s
PY
test ! -e /etc/ayus20-vm-marker
! dpkg-query -W -f='${db:Status-Status}' hello 2>/dev/null | grep -Fxq installed
printf before | root tee /etc/ayus20-vm-marker
printf before > "$HOME/ayus20-home-marker"
sleep 2
# Benign real APT install, not a simulator, exercises the snapshot hook.
root apt-get -s --no-remove install hello
root apt-get -y --no-remove install hello
test "$(dpkg-query -W -f='${db:Status-Status}' hello)" = installed
root "$helper" snapshots | tee /tmp/ayus-snapshots-after.json
snapshot=$(python3 - <<'PY'
import json
before=json.load(open("/tmp/ayus-snapshots-before.json"))
after=json.load(open("/tmp/ayus-snapshots-after.json"))
ids={x["id"] for x in before["snapshots"]}
new=[x for x in after["snapshots"] if x["id"] not in ids and "antes de cambios de paquetes APT" in x["comment"]]
assert len(new)==1,new
print(new[0]["id"])
PY
)
printf after | root tee /etc/ayus20-vm-marker
printf after > "$HOME/ayus20-home-marker"
root update-grub
if [[ -f /boot/grub/grub-btrfs.cfg ]]; then root grep -Fi "$snapshot" /boot/grub/grub-btrfs.cfg; else root grep -Fi "$snapshot" /boot/grub/grub.cfg; fi
echo "REAL_DEBIAN20_INSTALLED_APT_SNAPSHOT_PASS:$mode"
# Revert only this disposable VM's test transaction via the shipped helper.
root "$helper" restore "$snapshot" | tee /tmp/ayus-restore.json
python3 - <<'PY'
import json
s=json.load(open("/tmp/ayus-restore.json"));assert s["success"],s
PY
echo "REAL_DEBIAN20_RESTORE_REQUEST_PASS:$mode"
# Send the result while the network and running root are still present.
finish
 /etc/default/keyboard
locale | grep -Eq 'LANG=.?es_ES.UTF-8'

test ! -e /usr/share/applications/ayusos-instalar.desktop
for pair in 'ayusos-release 2.0' 'ayusos-branding 2.0' 'aio-debian-gui 1:1.6.19' 'ayusos-control-center 1.6.19'; do
  read -r p version <<< "$pair"
  test "$(dpkg-query -W -f='${Version}' "$p")" = "$version"
done
test "$(dpkg-query -W -f='${db:Status-Status}' "linux-image-$(uname -r)")" = installed
[[ "$XDG_CURRENT_DESKTOP" == *GNOME* ]]
gnome-shell --version
root /usr/local/libexec/ayusos-timeshift compatible
helper=/usr/lib/aio-debian-gui/extensions/ayusos/ayusos-recovery
if [[ "$phase" == recover ]]; then
    test "$(cat /etc/ayus20-vm-marker)" = before
    test "$(cat "$HOME/ayus20-home-marker")" = after
    ! dpkg-query -W -f='${db:Status-Status}' hello 2>/dev/null | grep -Fxq installed
    root apt-get -o APT::Update::Error-Mode=any update
    root dpkg --audit
    echo "REAL_DEBIAN20_RESTORATION_PASS:$mode"
    exit 0
fi
# Verify all installed sources normally, with original signature policies.
root apt-get -o APT::Update::Error-Mode=any update
root dpkg --audit
sudo -n true || true
root "$helper" snapshot-status | tee /tmp/ayus-snapshot-status.json
root "$helper" snapshots | tee /tmp/ayus-snapshots-before.json
python3 - <<'PY'
import json
s=json.load(open("/tmp/ayus-snapshots-before.json"))
assert s["success"] and s["snapshots"],s
PY
test ! -e /etc/ayus20-vm-marker
! dpkg-query -W -f='${db:Status-Status}' hello 2>/dev/null | grep -Fxq installed
printf before | root tee /etc/ayus20-vm-marker
printf before > "$HOME/ayus20-home-marker"
sleep 2
# Benign real APT install, not a simulator, exercises the snapshot hook.
root apt-get -s --no-remove install hello
root apt-get -y --no-remove install hello
test "$(dpkg-query -W -f='${db:Status-Status}' hello)" = installed
root "$helper" snapshots | tee /tmp/ayus-snapshots-after.json
snapshot=$(python3 - <<'PY'
import json
before=json.load(open("/tmp/ayus-snapshots-before.json"))
after=json.load(open("/tmp/ayus-snapshots-after.json"))
ids={x["id"] for x in before["snapshots"]}
new=[x for x in after["snapshots"] if x["id"] not in ids and "antes de cambios de paquetes APT" in x["comment"]]
assert len(new)==1,new
print(new[0]["id"])
PY
)
printf after | root tee /etc/ayus20-vm-marker
printf after > "$HOME/ayus20-home-marker"
root update-grub
if [[ -f /boot/grub/grub-btrfs.cfg ]]; then root grep -Fi "$snapshot" /boot/grub/grub-btrfs.cfg; else root grep -Fi "$snapshot" /boot/grub/grub.cfg; fi
echo "REAL_DEBIAN20_INSTALLED_APT_SNAPSHOT_PASS:$mode"
# Revert only this disposable VM's test transaction via the shipped helper.
root "$helper" restore "$snapshot" | tee /tmp/ayus-restore.json
python3 - <<'PY'
import json
s=json.load(open("/tmp/ayus-restore.json"));assert s["success"],s
PY
echo "REAL_DEBIAN20_RESTORE_REQUEST_PASS:$mode"
# Send the result while the network and running root are still present.
finish
