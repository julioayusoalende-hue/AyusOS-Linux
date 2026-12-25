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

# Clone the actual installed root to a SECOND independent Btrfs filesystem
# in this disposable VM. This is a recognizable lab copy with a real Btrfs
# snapshot and different UUID, not a second claimed bootable installation.
test "$(sudo -n blockdev --getsize64 /dev/vdb)" = 17179869184
test "$(lsblk -nr -o NAME /dev/vdb)" = vdb
if lsblk -nr -o FSTYPE /dev/vdb | grep -q '[[:alnum:]]'; then echo 'Second test disk is not blank' >&2; exit 1; fi
lsblk -nr -o FSTYPE /dev/vda | grep -Fx btrfs
rootuuid=$(lsblk -nr -o UUID,FSTYPE /dev/vda | awk '$2=="btrfs"{print $1}')
test -n "$rootuuid"
sudo -n "$helper" snapshots | tee /tmp/original-snapshots.json
snapshot=$(python3 - "$rootuuid" <<'PY'
import json,sys
a=json.load(open("/tmp/original-snapshots.json"))
assert a["success"] and {row["device_uuid"] for row in a["snapshots"]}=={sys.argv[1]},a
known=[row for row in a["snapshots"] if row["comment"]=="RECOVERY_LIVE_LAB"]
assert len(known)==1
print(known[0]["id"])
PY
)
sudo -n mkfs.btrfs -f -L RECOVERY_LAB_SECOND /dev/vdb
sudo -n udevadm settle --timeout=30
# Probe the new filesystem directly: unprivileged lsblk can see stale udev data.
seconduuid=$(sudo -n blkid -p -s UUID -o value /dev/vdb)
test -n "$seconduuid" || exit 1
test "$rootuuid" != "$seconduuid" || exit 1
echo "REAL_SECOND_UUID=$seconduuid"
sudo -n mkdir -p /run/lab-primary /run/lab-second
sudo -n mount -t btrfs -o ro,nologreplay,subvolid=5 /dev/vda2 /run/lab-primary
sudo -n mount -t btrfs -o subvolid=5 /dev/vdb /run/lab-second
sudo -n btrfs subvolume create /run/lab-second/@
sudo -n btrfs subvolume create /run/lab-second/@home
sudo -n rsync -aHAX --numeric-ids --one-file-system /run/lab-primary/@/ /run/lab-second/@/
sudo -n sed -i "s/$rootuuid/$seconduuid/g" /run/lab-second/@/etc/fstab
printf '%s\n' other-before | sudo -n tee /run/lab-second/@/etc/ayus20-vm-marker
sudo -n mkdir -p "/run/lab-second/timeshift-btrfs/snapshots/$snapshot"
sudo -n btrfs subvolume snapshot /run/lab-second/@ "/run/lab-second/timeshift-btrfs/snapshots/$snapshot/@"
sudo -n python3 - "$snapshot" "$seconduuid" <<'PY'
import json,sys
from pathlib import Path
name,uuid=sys.argv[1:]
source=Path("/run/lab-primary/timeshift-btrfs/snapshots")/name/"info.json"
dest=Path("/run/lab-second/timeshift-btrfs/snapshots")/name/"info.json"
value=json.loads(source.read_text())
value["sys-uuid"]=uuid
value["comments"]="RECOVERY_OTHER_LAB"
dest.write_text(json.dumps(value))
PY
printf '%s\n' other-after | sudo -n tee /run/lab-second/@/etc/ayus20-vm-marker
printf '%s\n' second-disk-unchanged | sudo -n tee /run/lab-second/sentinel
sudo -n umount /run/lab-second
sudo -n umount /run/lab-primary
sudo -n "$helper" snapshots | tee /tmp/two-targets.json
python3 - "$rootuuid" "$seconduuid" "$snapshot" <<'PY'
import json,sys
a=json.load(open("/tmp/two-targets.json"))
assert a["success"] and {row["device_uuid"] for row in a["snapshots"]}=={sys.argv[1],sys.argv[2]},a
assert len([r for r in a["snapshots"] if r["id"]==sys.argv[3]])==2,a
PY
echo REAL_AIO_TWO_RECOGNIZABLE_DISKS_PASS
# Use actual GTK and pkexec. The account password is created only on this
# disposable Live overlay so the normal Polkit agent can authenticate it.
test "$(id -un)" = user
set +x
printf 'user:ayuslab2026\n' | sudo -n chpasswd
set -x
curl -fsS "$base/gui.py" -o /tmp/recovery-gui-lab.py
python3 /tmp/recovery-gui-lab.py "$rootuuid" "$seconduuid" "$snapshot"
sudo -n mount -t btrfs -o ro,nologreplay,subvolid=5 /dev/vdb /run/lab-second
test "$(cat /run/lab-second/@/etc/ayus20-vm-marker)" = other-after
test "$(cat "/run/lab-second/timeshift-btrfs/snapshots/$snapshot/@/etc/ayus20-vm-marker")" = other-before
test "$(cat /run/lab-second/sentinel)" = second-disk-unchanged
sudo -n umount /run/lab-second
echo REAL_AIO_GUI_SECOND_DISK_INTACT
