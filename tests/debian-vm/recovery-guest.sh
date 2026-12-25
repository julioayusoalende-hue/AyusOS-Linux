#!/bin/bash
# Test only inside a throwaway VM booted from the unmodified candidate ISO.
set -euo pipefail
export LC_ALL=C.UTF-8
mode=$1
phase=$2
case "$phase" in empty|restore) ;; *) exit 2 ;; esac
case "$mode" in bios|uefi) ;; *) exit 2 ;; esac
base=http://10.0.2.2:8765
result=live-recovery
if [[ "$phase" == empty ]]; then result=live-empty; fi
logfile=$(mktemp)
exec 3>&1
exec >"$logfile" 2>&1
finish() {
  rc=$?
  trap - EXIT
  echo "AYUS_TEST_EXIT=$rc"
  curl -fsS --retry 3 -X POST --data-binary @"$logfile" "$base/$result/$rc" || true
  echo "AYUS_TEST_EXIT=$rc" >&3
  exit "$rc"
}
trap finish EXIT
set -x
test "$(systemd-detect-virt)" = kvm || test "$(systemd-detect-virt)" = qemu
grep -qw boot=live /proc/cmdline
grep -qw ayusos-recovery /proc/cmdline
pgrep -af "[a]io-debian-gui"
if [[ "$mode" == uefi ]]; then test -d /sys/firmware/efi; else test ! -d /sys/firmware/efi; fi
grep -Fx 'AYUSOS_VERSION="2.0"' /etc/os-release
for pair in 'ayusos-release 2.0' 'ayusos-branding 2.0' 'aio-debian-gui 1:1.6.19' 'ayusos-control-center 1.6.19'; do
  read -r p version <<< "$pair"
  test "$(dpkg-query -W -f='${Version}' "$p")" = "$version"
done
test "$(dpkg-query -W -f='${db:Status-Status}' "linux-image-$(uname -r)")" = installed
echo "ACTUAL_KERNEL=$(uname -r)"
test "$XDG_CURRENT_DESKTOP" = GNOME || [[ "$XDG_CURRENT_DESKTOP" == *GNOME* ]]
gnome-shell --version
test -x /usr/local/libexec/ayusos-instalar
test -x /usr/lib/aio-debian-gui/extensions/ayusos/ayusos-recovery
grep -Fx 'URIs: https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/refs/heads/apt-stable-v3/' /etc/apt/sources.list.d/ayusos.sources
grep -Fx 'Signed-By: /usr/share/keyrings/ayusos-archive.gpg' /etc/apt/sources.list.d/ayusos.sources

# Exact unpublished experimental package, only in disposable Live overlay.
curl -fsS "$base/lab.deb" -o /tmp/recovery-lab.deb
curl -fsS "$base/lab.sha" -o /tmp/recovery-lab.sha
sha256sum --strict -c /tmp/recovery-lab.sha
sudo -n dpkg -i /tmp/recovery-lab.deb
test "$(dpkg-query -W -f='${Version}' ayusos-control-center)" = '1.6.20~recoverylab1'
helper=/usr/lib/aio-debian-gui/extensions/ayusos/ayusos-recovery
lsblk -o NAME,FSTYPE,SIZE,UUID,MOUNTPOINTS
if [[ "$phase" == empty ]]; then
    ! lsblk -nr -o FSTYPE /dev/vda | grep -Fx btrfs
    ! lsblk -nr -o FSTYPE /dev/vdb | grep -Fx btrfs
    sudo -n "$helper" snapshot-status | tee /tmp/recovery-status.json
    sudo -n "$helper" snapshots | tee /tmp/recovery-snapshots.json
    python3 - <<'PY'
import json
s=json.load(open("/tmp/recovery-status.json"))
a=json.load(open("/tmp/recovery-snapshots.json"))
assert s["success"] and s["status"]["live_recovery"] and not s["status"]["timeshift_snapshots"],s
assert a["success"] and a["live_recovery"] and not a["snapshots"] and "No se detectó" in a["message"],a
PY
    ! sudo -n "$helper" repair
    ! sudo -n "$helper" grub
    ! sudo -n "$helper" restore 2026-01-01_00-00-00
    echo REAL_AIO_LIVE_EMPTY_PASS
    exit 0
fi
# Independent real Btrfs on second test disk, not the installed root.
test "$(sudo -n blockdev --getsize64 /dev/vdb)" = 2147483648
test "$(lsblk -nr -o NAME /dev/vdb)" = vdb
! lsblk -nr -o FSTYPE /dev/vdb | grep -q '[[:alnum:]]'
lsblk -nr -o FSTYPE /dev/vda | grep -Fx btrfs
sudo -n mkfs.btrfs -f -L RECOVERY_LAB_SECOND /dev/vdb
sudo -n mkdir -p /run/lab-second
sudo -n mount -t btrfs /dev/vdb /run/lab-second
printf '%s\n' second-disk-unchanged | sudo -n tee /run/lab-second/sentinel
sudo -n umount /run/lab-second
rootuuid=$(lsblk -nr -o UUID,FSTYPE /dev/vda | awk '$2=="btrfs"{print $1}')
seconduuid=$(lsblk -nr -o UUID /dev/vdb)
test -n "$rootuuid" && test -n "$seconduuid" && test "$rootuuid" != "$seconduuid"
sudo -n "$helper" snapshot-status | tee /tmp/recovery-status.json
sudo -n "$helper" snapshots | tee /tmp/recovery-snapshots.json
snapshot=$(python3 - "$rootuuid" <<'PY'
import json,sys
s=json.load(open("/tmp/recovery-status.json")); a=json.load(open("/tmp/recovery-snapshots.json"))
assert s["success"] and s["status"]["live_recovery"] and not s["status"]["btrfs_root"],s
assert a["success"] and len(a["snapshots"])>=2,a
assert {row["device_uuid"] for row in a["snapshots"]}=={sys.argv[1]},a
known=[row for row in a["snapshots"] if row["comment"]=="RECOVERY_LIVE_LAB"]
assert len(known)==1,known
print(known[0]["id"])
PY
)
echo REAL_AIO_LIVE_TARGET_DISCOVERY_PASS
! sudo -n "$helper" restore-live "$snapshot" "$seconduuid"
! sudo -n "$helper" restore "$snapshot"
sudo -n "$helper" restore-live "$snapshot" "$rootuuid" | tee /tmp/live-restore.json
python3 - <<'PY'
import json
s=json.load(open("/tmp/live-restore.json"))
assert s["success"],s
PY
echo REAL_AIO_LIVE_RESTORE_REQUEST_PASS
