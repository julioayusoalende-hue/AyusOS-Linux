#!/bin/bash
# Real installed Debian VM, only the explicitly created throwaway test account.
set -euo pipefail
export LC_ALL=C.UTF-8
mode=$1
phase=$2
case "$mode" in bios|uefi) ;; *) exit 2 ;; esac
case "$phase" in installed|recover|liveverify|writer|calc) ;; *) exit 2 ;; esac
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
grep -Fx 'AYUSOS_VERSION="2.5.0"' /etc/os-release
test "$(findmnt -n -o FSTYPE --mountpoint /)" = btrfs
findmnt --target /
findmnt --target /home
test -s /boot/grub/grub.cfg
test "$(readlink -f /etc/localtime)" = /usr/share/zoneinfo/Europe/Madrid
grep -Eq '^[[:space:]]*XKBLAYOUT="?es"?[[:space:]]*$' /etc/default/keyboard
grep -Eq '^[[:space:]]*LANG="?es_ES\.UTF-8"?[[:space:]]*$' /etc/default/locale

test ! -e /usr/share/applications/ayusos-instalar.desktop
for pair in 'ayusos-release 2.5.0' 'ayusos-branding 2.5.0' 'aio-debian-gui 1:2.0.0' 'ayusos-control-center 2.0.3' 'ayusos-post-update-health 0.1.0'; do
  read -r p version <<< "$pair"
  test "$(dpkg-query -W -f='${Version}' "$p")" = "$version"
done
test "$(dpkg-query -W -f='${db:Status-Status}' "linux-image-$(uname -r)")" = installed
[[ "$XDG_CURRENT_DESKTOP" == *GNOME* ]]
gnome-shell --version
if [[ "$phase" == installed ]]; then
  gnome-extensions list --enabled | grep -Fx animation-speed@ayusos-linux
  test "$(gsettings get org.gnome.shell.extensions.ayusos-animation-speed duration-factor)" = 0.5
  cmp /etc/xdg/fastfetch/config.jsonc /usr/share/ayusos/fastfetch/config-2.5.jsonc
  fastfetch --config /etc/xdg/fastfetch/config.jsonc >/tmp/fastfetch-test.txt
  test -s /tmp/fastfetch-test.txt
  root systemctl is-enabled ayusos-post-update-health.timer
  systemctl --user is-enabled ayusos-health-notifier.path
  echo REAL_25_GNOME_FASTFETCH_HEALTH_DEFAULTS_PASS
fi
if [[ "$phase" == writer || "$phase" == calc ]]; then
    cmp /etc/libreoffice/registry/main.xcd /usr/lib/libreoffice/share/.registry/main.xcd
    dir=$(mktemp -d)
    if [[ "$phase" == writer ]]; then
        printf 'AYUSOS VALIDACION WRITER\n' >"$dir/prueba.txt"
        timeout 45 libreoffice "-env:UserInstallation=file://$dir/headless" --headless --convert-to pdf --outdir "$dir" "$dir/prueba.txt"
        test -s "$dir/prueba.pdf"
        head -c 5 "$dir/prueba.pdf" | grep -aFx '%PDF-'
    else
        printf 'AYUSOS VALIDACION CALC,,\n1,2\n' >"$dir/prueba.csv"
        timeout 45 libreoffice "-env:UserInstallation=file://$dir/headless" --headless --convert-to xlsx --outdir "$dir" "$dir/prueba.csv"
        test -s "$dir/prueba.xlsx"
    fi
    if [[ "$phase" == writer ]]; then document="$dir/prueba.txt"; else document="$dir/prueba.xlsx"; fi
    env -u LC_ALL LANG=es_ES.UTF-8 libreoffice "--$phase" "$document" >"$dir/gui.log" 2>&1 &
    for i in {1..20}; do
        if pgrep -u "$UID" -x soffice.bin >/dev/null; then break; fi
        sleep 1
    done
    sleep 5
    cat "$dir/gui.log"
    pgrep -a -u "$UID" -x soffice.bin
    echo "REAL_201_GUI_PROCESS_PASS:$phase"
    exit 0
fi
root test -x /usr/sbin/hwclock
root hwclock --version
test "$(dpkg-query -W -f='${db:Status-Status}' util-linux-extra)" = installed
# On some CI runners the emulated RTC tick interrupt cannot be observed
# by hwclock --show. Verify the device's actual sysfs date and time too.
if ! root hwclock --show > /tmp/rtc-check.log 2>&1; then
    cat /tmp/rtc-check.log
    grep -Fq 'select() to /dev/rtc0 to wait for clock tick timed out' /tmp/rtc-check.log
    test -r /sys/class/rtc/rtc0/date
    test -r /sys/class/rtc/rtc0/time
    cat /sys/class/rtc/rtc0/date /sys/class/rtc/rtc0/time
    echo "RTC_EMULATED_TICK_TIMEOUT"
else
    cat /tmp/rtc-check.log
fi
echo "RTC_UTILITY_PRESENT"
root /usr/local/libexec/ayusos-timeshift compatible
helper=/usr/lib/aio-debian-gui/extensions/ayusos/ayusos-recovery
if [[ "$phase" == liveverify ]]; then
    test "$(cat /etc/ayus20-vm-marker)" = live-before
    test "$(cat "$HOME/ayus20-home-marker")" = live-after
    test "$(root blockdev --getsize64 /dev/vdb)" = 17179869184
    test "$(lsblk -nr -o LABEL /dev/vdb)" = RECOVERY_LAB_SECOND
    root mkdir -p /run/lab-second
    root mount -t btrfs -o ro,nologreplay /dev/vdb /run/lab-second
    test "$(cat /run/lab-second/sentinel)" = second-disk-unchanged
    test "$(cat /run/lab-second/@/etc/ayus20-vm-marker)" = other-after
    root umount /run/lab-second
    root apt-get -o Acquire::Retries=10 -o Acquire::https::Timeout=30 -o APT::Update::Error-Mode=any update
    root dpkg --audit
    echo REAL_AIO_LIVE_RESTORE_MULTIDISK_PASS
    exit 0
fi
if [[ "$phase" == recover ]]; then
    test "$(cat /etc/ayus20-vm-marker)" = before
    test "$(cat "$HOME/ayus20-home-marker")" = after
    ! dpkg-query -W -f='${db:Status-Status}' hello 2>/dev/null | grep -Fxq installed
    root apt-get -o Acquire::Retries=10 -o Acquire::https::Timeout=30 -o APT::Update::Error-Mode=any update
    root dpkg --audit
    echo "REAL_DEBIAN20_RESTORATION_PASS:$mode"
    # Create a known root-only snapshot for an independent Live USB rollback.
    root sh -c 'printf %s live-before > /etc/ayus20-vm-marker'
    printf live-before > "$HOME/ayus20-home-marker"
    root "$helper" snapshot-create RECOVERY_LIVE_LAB O | tee /tmp/live-created.json
    python3 -c 'import json; assert json.load(open("/tmp/live-created.json"))["success"]'
    root "$helper" snapshots | tee /tmp/live-known.json
    python3 -c 'import json; assert any(r["comment"]=="RECOVERY_LIVE_LAB" for r in json.load(open("/tmp/live-known.json"))["snapshots"])'
    root sh -c 'printf %s live-after > /etc/ayus20-vm-marker'
    test "$(cat /etc/ayus20-vm-marker)" = live-after
    printf live-after > "$HOME/ayus20-home-marker"
    echo REAL_AIO_LIVE_FIXTURE_READY
    exit 0
fi
# Verify all installed sources normally, with original signature policies.
root apt-get -o Acquire::Retries=10 -o Acquire::https::Timeout=30 -o APT::Update::Error-Mode=any update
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
root sh -c 'printf %s before > /etc/ayus20-vm-marker'
test "$(cat /etc/ayus20-vm-marker)" = before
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
root sh -c 'printf %s after > /etc/ayus20-vm-marker'
test "$(cat /etc/ayus20-vm-marker)" = after
printf after > "$HOME/ayus20-home-marker"
root update-grub
# grub-btrfsd may concurrently regenerate the menu after a new snapshot.
# The separate cfg was present when stat'ed in one UEFI run, then gone when
# opened. Wait for two identical valid reads without altering the daemon.
menu_a=$(mktemp)
menu_b=$(mktemp)
menu_main=$(mktemp)
menu_ready=false
for attempt in {1..30}; do
    if root cat /boot/grub/grub.cfg > "$menu_main" &&
       grep -Fq 'grub-btrfs.cfg' "$menu_main" &&
       root cat /boot/grub/grub-btrfs.cfg > "$menu_a" &&
       grep -Fiq "$snapshot" "$menu_a" &&
       root grub-script-check "$menu_main" &&
       root grub-script-check "$menu_a"; then
        sleep 1
        if root cat /boot/grub/grub-btrfs.cfg > "$menu_b" &&
           cmp -s "$menu_a" "$menu_b" &&
           root cat /boot/grub/grub.cfg > "$menu_b" &&
           cmp -s "$menu_main" "$menu_b"; then
            menu_ready=true
            grep -Fi "$snapshot" "$menu_a"
            break
        fi
    elif root cat /boot/grub/grub.cfg > "$menu_a" &&
         grep -Fiq "$snapshot" "$menu_a" &&
         root grub-script-check "$menu_a"; then
        sleep 1
        if root cat /boot/grub/grub.cfg > "$menu_b" &&
           cmp -s "$menu_a" "$menu_b"; then
            menu_ready=true
            grep -Fi "$snapshot" "$menu_a"
            break
        fi
    fi
    sleep 1
done
if ! "$menu_ready"; then
    root ls -la /boot/grub
    root systemctl status grub-btrfsd.service --no-pager || true
    root journalctl -u grub-btrfsd.service --no-pager -n 100 || true
    exit 1
fi
echo "REAL_GRUB_SNAPSHOT_MENU_STABLE_PASS:$mode"
rm -f -- "$menu_a" "$menu_b" "$menu_main"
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
