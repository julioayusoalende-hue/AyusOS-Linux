#!/bin/bash
set -Eeuo pipefail
echo AYUS_LIVE_ENTRY_STARTED
test "$(id -u)" = 0
grep -qw ayus_http416_live_lab /proc/cmdline
test -d /run/archiso/bootmnt
test "$(findmnt -no FSTYPE /)" = overlay
systemd-detect-virt --vm
findmnt /mnt/ayuslab
findmnt -no OPTIONS /mnt/ayuslab | grep -Eq '(^|,)ro(,|$)'
test "$(ls /sys/class/net)" = lo
test -z "$(ip route show default)"
cd /mnt/ayuslab
sha256sum --strict -c SHA256SUMS.live
echo AYUS_LIVE_MEDIA_HASHES_PASS
for n in {1..120}; do
  if pgrep -u liveuser -x plasmashell >/dev/null; then break; fi
  sleep 1
done
pgrep -u liveuser -x plasmashell
test ! -e /var/lib/pacman/db.lck
echo LIVE_SESSION_READY_PASS
root=$(mktemp -d /tmp/ayus-http416-live.XXXXXXXX)
chmod 755 "$root"
cp -a . "$root/"
cd "$root"
# Directory and file metadata are in the disposable RAM overlay, never in the
# read-only tools medium or user's machine.
chmod u+w "$root" "$root/candidate" "$root/fixture"
bash package.sh "$root"
echo AYUS_LIVE_SIGNED_RECOVERY_STAGE_DONE
# Actual native GUI, launched under the existing Live session, no alternate
# renderer or fake screenshots. No external network exists.
uid=$(id -u liveuser)
runtime=/run/user/$uid
for n in {1..120}; do
  if pgrep -u "$uid" -x plasmashell >/dev/null && test -S "$runtime/bus"; then break; fi
  sleep 1
done
pgrep -u "$uid" -x plasmashell
test -S "$runtime/bus"
wayland=$(find "$runtime" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n' | head -1)
test -n "$wayland"
runuser -u liveuser -- env HOME=/home/liveuser XDG_RUNTIME_DIR="$runtime" \
 DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/bus" WAYLAND_DISPLAY="$wayland" \
 XDG_SESSION_TYPE=wayland cachyos-pi --updates >"$root/gui.log" 2>&1 &
sleep 5
pgrep -u "$uid" -x cachyos-pi || { cat "$root/gui.log"; exit 1; }
echo LIVE_GUI_PROCESS_STARTED
