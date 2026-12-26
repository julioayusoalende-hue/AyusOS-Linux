#!/bin/bash
set -eu
test -e /dev/ttyS1
exec >/dev/ttyS1 2>&1
trap 'echo FAIL_LINE_$LINENO; tail -20 /tmp/soft.log || true' ERR
cat /etc/ayusos-iso-channel
pacman -Q ayusos-apps ayusos-branding ayusos-control-center limine-editor limine-snapper-sync
pacman-conf --repo-list
uid=$(id -u liveuser)
for i in {1..100}; do pgrep -u "$uid" -x plasmashell && break; sleep 2; done
sleep 12
user() { runuser -u liveuser -- env HOME=/home/liveuser XDG_RUNTIME_DIR=/run/user/$uid DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$uid/bus "$@"; }
user systemctl --user show-environment | grep -E 'DISPLAY|SESSION_TYPE'
user systemd-run --user --collect --unit=live-software /usr/bin/cachyos-pi --updates
sleep 18
pgrep -a -u "$uid" -x cachyos-pi
echo CAPTURE_SOFTWARE
sleep 12
pgrep -af -u "$uid" '^/usr/bin/ayusos-software-tray'
user busctl --user get-property org.kde.StatusNotifierWatcher /StatusNotifierWatcher org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems
user busctl --user list |grep -i ayusos
echo LIVE_UI_PASS
