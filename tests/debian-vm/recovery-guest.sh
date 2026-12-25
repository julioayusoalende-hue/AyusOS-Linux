#!/bin/bash
# Test only inside a throwaway VM booted from the unmodified candidate ISO.
set -euo pipefail
export LC_ALL=C.UTF-8
mode=$1
case "$mode" in bios|uefi) ;; *) exit 2 ;; esac
base=http://10.0.2.2:8765
logfile=$(mktemp)
exec 3>&1
exec >"$logfile" 2>&1
finish() {
  rc=$?
  trap - EXIT
  echo "AYUS_TEST_EXIT=$rc"
  curl -fsS --retry 3 -X POST --data-binary @"$logfile" "$base/live-recovery/$rc" || true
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
# The installed disk is the only virtio block device; no host filesystem.
lsblk -o NAME,FSTYPE,SIZE
lsblk -nr -o FSTYPE /dev/vda | grep -Fx btrfs
helper=/usr/lib/aio-debian-gui/extensions/ayusos/ayusos-recovery
sudo -n "$helper" snapshot-status | tee /tmp/recovery-status.json
sudo -n "$helper" snapshots | tee /tmp/recovery-snapshots.json
python3 - <<'PY'
import json
s=json.load(open("/tmp/recovery-status.json"))
assert s["success"] and "status" in s,s
a=json.load(open("/tmp/recovery-snapshots.json"))
assert a["success"] and a["snapshots"],a
assert not s["status"]["btrfs_root"],s
PY
dpkg --audit
echo "REAL_DEBIAN20_LIVE_INSTALLED_SNAPSHOTS_PASS"
