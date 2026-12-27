#!/bin/bash
set -Eeuo pipefail
trap 'echo "GUEST_ERROR $LINENO"; tail -10 /run/input-log || :; journalctl -b -u polkit --no-pager | tail -15; tail -3 /home/tester/.local/state/arch-update/historial; tail -60 /run/desktop/output || true; journalctl -b -u getty@tty1 --no-pager | tail -25' ERR
test "$(cat /etc/hostname)" = ayus-lab
grep -q labfs=btrfs /proc/cmdline
test -d /sys/firmware/efi
echo "BOOT_ID $(cat /proc/sys/kernel/random/boot_id)"
user() { runuser -u tester -- env HOME=/home/tester "$@"; }
pacman -Q ayusos-control-center | tee /root/base
bash -x /root/fixture.sh
user mkdir -p /home/tester/.config/autostart /home/tester/.local/state/arch-update
    cat >/home/tester/.config/autostart/lab.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Desktop checks
Exec=/run/desktop/wayland.sh
DESKTOP
    cat > /home/tester/.bash_profile <<'LOGIN'
if [[ $(tty) == /dev/tty1 ]]; then
    export XDG_SESSION_TYPE=wayland LIBGL_ALWAYS_SOFTWARE=1 QT_QUICK_BACKEND=software QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1
    exec /usr/bin/startplasma-wayland >>/run/desktop/plasma.log 2>&1
fi
LOGIN
systemctl is-enabled --global arch-update.timer || :
install -d -o tester -g tester /run/desktop
systemctl start cups.service
modprobe uinput
ydotoold --socket-path=/run/lab-input --socket-own="$(id -u tester):$(id -g tester)" --socket-perm=0600 >/run/input-log 2>&1 &
install -m600 -o tester /dev/null /run/desktop/credential
openssl rand -hex 18 | tr -d "\n" >/run/desktop/credential
{ printf "tester:"; cat /run/desktop/credential; echo; } | chpasswd
install -m755 /root/{center.py,wayland.sh} /run/desktop
mkdir -p /run/systemd/system/getty@tty1.service.d
cat >/run/systemd/system/getty@tty1.service.d/test.conf <<'UNIT'
[Service]
ExecStart=
ExecStart=-/usr/bin/agetty --autologin tester --noclear %I linux
Restart=no
UNIT
systemctl daemon-reload
systemctl stop "user@$(id -u tester).service"

touch /run/desktop/output
chown tester:tester /run/desktop/output
systemctl restart getty@tty1
tail -n +1 -F /run/desktop/output &
for i in {1..370}; do [[ -f /run/desktop/done || -f /run/desktop/ui-ready ]] && break; sleep 1; done
tail -25 /run/desktop/plasma.log || :
cat /run/desktop/output
grep -Fxq UI_DONE /run/desktop/output
cd /etc/pacman.d
sha256sum -c /probe/check
for f in /etc/pacman.conf.pacnew /etc/resolv.conf.pacnew cachyos-mirrorlist.pacnew; do
    test ! -e "$f"
    file=$(basename "$f")
    cmp "/probe/$file" "/var/lib/ayusos/config-revisions/$file-$(sha256sum "/probe/$file"|cut -d' ' -f1)"
done
test ! -e /var/lib/pacman/db.lck
pacman-conf | cmp - /probe/effective
echo CONFIG_UI_PASS
cd /probe
# Recover the archived Pacman proposal, never replace the active configuration.
proposal=/var/lib/ayusos/config-revisions/pacman.conf.pacnew-$(sha256sum pacman.conf.pacnew|cut -d' ' -f1)
install -m644 "$proposal" /etc/pacman.conf.pacnew
cmp /etc/pacman.conf.pacnew pacman.conf.pacnew
echo ARCHIVE_RECOVERY_PASS
pacman -U --noconfirm /lab/stable/ayusos-control-center-*.pkg.tar.zst </dev/null
pacman -Q | cmp - before
pacman -Qkk ayusos-control-center
systemctl daemon-reload
systemctl is-enabled ayusos-maintenance.timer
systemctl is-active ayusos-maintenance.timer
test ! -e /etc/ayusos-maintenance-owner
sha256sum -c policy
echo SIGNED_ROLLBACK_PASS
pacman --config probe.conf -Syu --noconfirm </dev/null
pacman -Q | cmp - after
pacman -Qkk ayusos-control-center
systemctl daemon-reload
systemctl is-enabled ayusos-maintenance.timer
systemctl is-active ayusos-maintenance.timer
test ! -e /etc/ayusos-maintenance-owner
sha256sum -c policy
pacman-conf | cmp - effective
cmp /etc/pacman.conf.pacnew pacman.conf.pacnew
cd /etc/pacman.d
sha256sum -c /probe/check
echo SIGNED_CONFIG_PASS
