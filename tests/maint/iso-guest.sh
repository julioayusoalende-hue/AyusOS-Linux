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
cat /var/lib/ayusos-maintenance/historial
test -e /etc/ayusos-maintenance-owner
test ! -e /usr/bin/tree
pacman -Q nano
test "$(find /var/cache/pacman/pkg -name 'ayuslab-*'|wc -l)" = 3
flatpak --system info org.ayusos.Pinned
if flatpak --system info org.ayusos.Unused; then exit 1; fi
# Restore the dependency from the verified archive and repeat the cycle.
pacman -U --asdeps --noconfirm /var/lib/ayusos-maintenance/pacman/tree-*.zst
pacman -Q tree
mv /probe/repo /probe/disabled-repo
mv /probe/org.ayusos.Unused.flatpak /probe/disabled.bundle
for scope in system user; do
    fp=(flatpak --system)
    if [[ $scope == user ]]; then fp=(user dbus-run-session -- flatpak --user); fi
    run=()
    state=/var/lib/ayusos-maintenance
    if [[ $scope == user ]]; then
        run=(user)
        state=/home/tester/.local/state/ayusos-maintenance
    fi
    ref=runtime/org.ayusos.Unused/x86_64/stable
    commit=$(cat /probe/$scope.commit)
    origin=$(cat /probe/$scope.origin)
    grep -F "$commit" "$state/componentes.jsonl" | grep -F "$origin" |grep -F "$ref"
    tmp=$("${run[@]}" mktemp -d)
    "${run[@]}" ostree --repo="$tmp/recovered" init --mode=archive
    "${run[@]}" ostree --repo="$tmp/recovered" pull-local "$state/ostree" "$commit"
    "${run[@]}" ostree --repo="$tmp/recovered" refs --create="$ref" "$commit"
    "${run[@]}" flatpak build-bundle --runtime "$tmp/recovered" "$tmp/org.ayusos.Unused.flatpak" org.ayusos.Unused stable
    "${fp[@]}" install --noninteractive --bundle "$tmp/org.ayusos.Unused.flatpak"
    test "$("${fp[@]}" info --show-commit "$ref")" = "$commit"
    test "$("${fp[@]}" info --show-origin "$ref")" = "$origin"
    grep -Fx org.ayusos.Unused "$("${fp[@]}" info --show-location "$ref")/files/share/test/value"
    echo RESTORE_PASS "$scope" "$ref" "$commit" "$origin"
    "${fp[@]}" pin
    if "${fp[@]}" pin | grep -Fxq runtime/org.ayusos.Unused/x86_64/stable; then "${fp[@]}" pin --remove runtime/org.ayusos.Unused/x86_64/stable; fi
done
for n in 1 2; do echo cache >/var/cache/pacman/pkg/ayuslab-$n-1-any.pkg.tar.zst; done
exec 8<>/home/tester/.local/state/arch-update/operation.lock
flock -n 8
systemctl start ayusos-maintenance.service
sleep 5
pacman -Q tree
test -f /var/cache/pacman/pkg/ayuslab-1-1-any.pkg.tar.zst
grep -F "Ciclo incompleto" /var/lib/ayusos-maintenance/historial
flock -u 8
echo WEEKLY_BUSY_PASS
systemctl reset-failed ayusos-maintenance-full.service || :
systemctl restart ayusos-maintenance-full.service || { journalctl -u ayusos-maintenance-full.service; exit 1; }
cat /var/lib/ayusos-maintenance/historial
test ! -e /usr/bin/tree
test ! -e /var/cache/pacman/pkg/ayuslab-1-1-any.pkg.tar.zst
if flatpak --system info org.ayusos.Unused; then exit 1; fi
flatpak --system info org.ayusos.Pinned
systemctl start ayusos-maintenance-full.service || { journalctl -u ayusos-maintenance-full.service; exit 1; }
pacman -Q nano
flatpak --system info org.ayusos.Pinned
ostree --repo=/var/lib/ayusos-maintenance/ostree fsck
echo REPEAT_PASS
touch /run/weekly-ok
for i in {1..20}; do test ! -e /run/desktop/done || break; sleep 1; done
grep PERSONAL_PASS /run/desktop/output
pacman -Dk
echo MAINTENANCE_UI_PASS
