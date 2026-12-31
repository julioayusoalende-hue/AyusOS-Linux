#!/bin/bash
# Real GNOME session in disposable installed VM only.
set -Eeuo pipefail
fixture=$(cd "$(dirname "$0")" && pwd)
root(){ printf '%s\n' ayuslab2026 | sudo -S -- "$@"; }
stage(){ echo "$1";root sh -c 'printf "%s\n" "$1" > /dev/ttyS1' sh "$1"; }
test "$(id -un)" = ayuslab
case "$(systemd-detect-virt)" in kvm|qemu);;*)exit 2;;esac
test "$XDG_SESSION_TYPE" = wayland
! grep -qw boot=live /proc/cmdline
test "$(dpkg-query -W -f='${Version}' ayusos-release)" = 2.5.0
test "$(dpkg-query -W -f='${Version}' ayusos-control-center)" = 2.0.0
b=/var/tmp/ayusos-native-bridge-lab
root install -d -m 755 "$b"
root tar -xzf "$fixture/bridge.tar.gz" -C "$b"
(cd "$b";sha256sum -c SHA256SUMS)
root apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- -y --no-remove install "$b/original/ayusos-control-center_2.0.3_all.deb"
test "$(dpkg-query -W -f='${Version}' ayusos-control-center)" = 2.0.3
# Freeze only known scheduler timers in this disposable fixture, without
# stopping active services or killing an apt process. Record actual owner.
root systemctl list-timers --all --no-pager
systemctl --user list-timers --all --no-pager || true
for unit in apt-daily.timer apt-daily-upgrade.timer ayusos-release-refresh.timer; do
 if test "$(root systemctl show -p LoadState --value "$unit")" = loaded; then
  root systemctl stop "$unit"
 fi
done
wait_apt_locks() {
 root /usr/bin/python3 -c '
import fcntl, os, stat, subprocess, time
locks=("/var/lib/apt/lists/lock","/var/cache/apt/archives/lock","/var/lib/dpkg/lock","/var/lib/dpkg/lock-frontend")
deadline=time.monotonic()+240
while True:
 busy=[]
 for p in locks:
  try: fd=os.open(p,os.O_RDWR|os.O_NOFOLLOW)
  except FileNotFoundError:continue
  try:
   assert stat.S_ISREG(os.fstat(fd).st_mode)
   try:fcntl.lockf(fd,fcntl.LOCK_EX|fcntl.LOCK_NB);fcntl.lockf(fd,fcntl.LOCK_UN)
   except BlockingIOError:busy.append(p)
  finally:os.close(fd)
 if not busy:
  print("NATIVE_APT_LOCKS_IDLE_PASS");break
 print("Waiting on active APT locks (not removing):",busy,flush=True)
 subprocess.run(["ps","-eo","pid,etimes,args"],check=False)
 if time.monotonic()>=deadline:raise SystemExit("Active APT job did not finish within test timeout")
 time.sleep(5)
'
}
wait_apt_locks
# The official exact baseline is installed. FROM HERE ON this VM alone uses
# synthetic trust anchors and repository contents local to the fixture.
root install -d -m 700 "$b/original-sources"
root sh -c 'for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.sources /etc/apt/sources.list.d/*.list; do test ! -f "$f" || mv -- "$f" "$1"/; done' sh "$b/original-sources"
root install -m 600 /usr/share/keyrings/ayusos-archive.gpg "$b/original-sources/original-v3.gpg"
root install -m 644 "$b/old.gpg" /usr/share/keyrings/ayusos-archive.gpg
root install -m 644 "$b/cc.gpg" /usr/share/keyrings/ayusos-lab-cc.gpg
root sh -c 'printf "Types: deb\nURIs: file:/var/tmp/ayusos-native-bridge-lab/v3/\nSuites: ./\nSigned-By: /usr/share/keyrings/ayusos-archive.gpg\n" >/etc/apt/sources.list.d/ayusos.sources'
root sh -c 'printf "Types: deb\nURIs: file:/var/tmp/ayusos-native-bridge-lab/aio/\nSuites: ./\nSigned-By: /usr/share/keyrings/ayusos-lab-cc.gpg\n" >/etc/apt/sources.list.d/ayusos-lab-cc.sources'
old=$(sha256sum /etc/apt/sources.list.d/ayusos.sources)
wait_apt_locks
root apt-get update
wait_apt_locks
root env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get -y --no-remove install 'ayusos-control-center=2.0.3+lab'
echo "$old" | sha256sum -c
wait_apt_locks
root env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get -y --no-remove install 'ayusos-release=2.5.0+lab'
echo "$old" | sha256sum -c
test "$(dpkg-query -W -f='${Version}' ayusos-release)" = 2.5.0+lab
test "$(dpkg-query -W -f='${Version}' ayusos-control-center)" = 2.0.3+lab
test -z "$(root dpkg --audit)"
command -v zenity
command -v pkexec
wait_apt_locks
stage REAL_NATIVE_INSTALLED_PAIRED_BRIDGE_V3_PASS
stage BRIDGE_GUI_CANCEL_READY
/usr/lib/ayusos/switch-archive-v4-gui
echo "$old"|sha256sum -c
test ! -e /etc/apt/sources.list.d/ayusos.sources.pre-v4
stage REAL_NATIVE_GUI_CANCEL_PRESERVES_V3_PASS
wait_apt_locks
stage BRIDGE_GUI_ACCEPT_READY
/usr/lib/ayusos/switch-archive-v4-gui
grep -Fx 'URIs: file:/var/tmp/ayusos-native-bridge-lab/v4/' /etc/apt/sources.list.d/ayusos.sources
grep -Fx 'Signed-By: /usr/share/keyrings/ayusos-archive-2026-v4.gpg' /etc/apt/sources.list.d/ayusos.sources
test "$(root stat -c %a /etc/apt/sources.list.d/ayusos.sources.pre-v4)" = 600
test "$(root sha256sum /etc/apt/sources.list.d/ayusos.sources.pre-v4|cut -d' ' -f1)" = "${old%% *}"
stage REAL_NATIVE_GUI_POLKIT_SIGNED_SWITCH_V4_PASS
PYTHONPATH=/usr/lib/aio-debian-gui/extensions:/usr/lib/aio-debian-gui python3 - <<'PY'
from ayusos.aio_core import ayusos_notify
c=ayusos_notify.query_candidate()
assert c and c.current=='2.5.0+lab' and c.version=='2.5.1+lab',c
print('REAL_NATIVE_GNOME_NOTIFIER_V4_CANDIDATE_PASS')
PY
stage REAL_NATIVE_GNOME_NOTIFIER_V4_CANDIDATE_PASS
boot=$(cat /proc/sys/kernel/random/boot_id)
doc="$HOME/Documents/ayusos-native-bridge-dummy.txt"
mkdir -p "$(dirname "$doc")";printf 'synthetic preserved document\n' >"$doc"
docsha=$(sha256sum "$doc")
test -f /etc/apt/apt.conf.d/80ayusos-timeshift
test -f /boot/grub/grub.cfg
root /usr/local/libexec/ayusos-timeshift compatible
root timeshift --list >"$fixture/snapshots-before.txt"
# Real existing updater, real consent, never auto-reboot.
sudo -k
printf 'ayuslab2026\nn\n' | sudo -S /usr/lib/ayusos/actualizar |tee "$fixture/cancel.txt"
grep -F 'Actualización cancelada.' "$fixture/cancel.txt"
test "$(dpkg-query -W -f='${Version}' ayusos-release)" = 2.5.0+lab
stage REAL_NATIVE_OS_UPDATER_CANCEL_PASS
# Prevent cached sudo password from consuming the wrong input: invalidate
# before feeding the controlled fixture password and explicit acceptance.
wait_apt_locks
sudo -k
printf 'ayuslab2026\ns\n' | sudo -S /usr/lib/ayusos/actualizar |tee "$fixture/update.txt"
grep -F 'AyusOS 2.5.1+lab se ha instalado.' "$fixture/update.txt"
test "$(dpkg-query -W -f='${Version}' ayusos-release)" = 2.5.1+lab
test "$(cat /proc/sys/kernel/random/boot_id)" = "$boot"
test -z "$(root dpkg --audit)"
echo "$docsha"|sha256sum -c
root timeshift --list >"$fixture/snapshots-after.txt"
cat "$fixture/snapshots-before.txt" "$fixture/snapshots-after.txt"
# Existing Timeshift hook is expected to create a snapshot for explicit version
# upgrade. Compare actual snapshot names, not textual elapsed time.
python3 - "$fixture/snapshots-before.txt" "$fixture/snapshots-after.txt" <<'PY'
import re,sys
from pathlib import Path
pat=r'\b20\d\d-\d\d-\d\d_\d\d-\d\d-\d\d\b'
a,b=[set(re.findall(pat,Path(p).read_text())) for p in sys.argv[1:]]
assert b-a,(a,b)
print('REAL_NATIVE_TIMESHIFT_NEW_SNAPSHOT_PASS',sorted(b-a))
PY
stage REAL_NATIVE_V4_ACTUAL_UPDATER_TIMESHIFT_AND_NO_REBOOT_PASS
