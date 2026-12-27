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
cd /probe
for file in *.anterior *.pacnew;do
    cmp "$file" "/var/lib/ayusos/config-revisions/$file-$(sha256sum "$file"|cut -d' ' -f1)"
done
grep -Fx CheckSpace /etc/pacman.conf
grep -Fx '[ayusos]' /etc/pacman.conf
pacman-conf --repo-list |cmp - repos.before
pacman-conf |grep SigLevel|cmp - signatures.before
for m in cachyos{,-v3,-v4}-mirrorlist; do
    f=/etc/pacman.d/$m
    grep -Fx "# $(cat "$m.disabled")" "$f"
    grep -Fx '# mi orden' "$f"
    first=$(grep -m1 '^Server = https://' "$f")
    grep -Fx "$first" "$m.pacnew"
    if [[ $m != cachyos-v4-mirrorlist ]]; then
        grep -Fx 'Server = https://custom.example.invalid/$arch/$repo' "$f"
    fi
done
mkdir db
cat >verified.conf <<'END'
[options]
Architecture = auto
SigLevel = Required TrustedOnly
[cachyos]
Include = /etc/pacman.d/cachyos-mirrorlist
[cachyos-v3]
Include = /etc/pacman.d/cachyos-v3-mirrorlist
[cachyos-v4]
Include = /etc/pacman.d/cachyos-v4-mirrorlist
END
pacman --config verified.conf --dbpath /probe/db -Sy
pacman --config verified.conf --dbpath /probe/db -Si cachyos/cachyos-mirrorlist
echo THREE_SIGNED_DATABASES_PASS
pacman --config probe.conf -Syu --noconfirm
pacman -Q |cmp - after
test ! -e /var/lib/pacman/db.lck
echo CONFIG_UI_PASS
