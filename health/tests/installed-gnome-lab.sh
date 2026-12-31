#!/bin/bash
# Intended only for an installed throwaway AyusOS 2.0.1 VM, user ayuslab.
# Run from its GNOME terminal with the candidate .deb staged by test harness.
set -euo pipefail
export LC_ALL=C.UTF-8
test "$#" = 1 || test "$#" = 2
integrated=${2:-}
test -z "$integrated" || test "$integrated" = --already-installed
test "$(id -un)" = ayuslab
case "$(systemd-detect-virt)" in kvm|qemu) ;; *) exit 2 ;; esac
! grep -qw boot=live /proc/cmdline
test ! -d /run/live/medium
if [[ "$integrated" == --already-installed ]]; then
    grep -Fx 'AYUSOS_VERSION="2.5.0"' /etc/os-release
else
    grep -Fx 'AYUSOS_VERSION="2.0.1"' /etc/os-release
fi
[[ "$XDG_CURRENT_DESKTOP" == *GNOME* ]]
test "$(findmnt -n -o FSTYPE --mountpoint /)" = btrfs
# Authentication is scoped to the process by sudo; each helper call may
# run in its own fixture subshell. Use the fixed lab password on every call.
# No production privilege changes and no stdin-fed payloads.
root() { printf '%s\n' ayuslab2026 | sudo -S -- "$@"; }
work=$(mktemp -d)
monitor=
cleanup() {
    [[ -z "$monitor" ]] || kill "$monitor" 2>/dev/null || true
    root systemctl reset-failed ayusos-health-lab-old.service ayusos-health-lab-new.service || true
    root rm -f /run/systemd/system/ayusos-health-lab-{old,new}.service
    root systemctl daemon-reload || true
    rm -rf -- "$work"
}
trap cleanup EXIT
boot=$(cat /proc/sys/kernel/random/boot_id)
cp "$1" "$work/candidate.deb"
version=$(dpkg-deb -f "$work/candidate.deb" Version)
test "$(dpkg-deb -f "$work/candidate.deb" Package)" = ayusos-post-update-health
if [[ -z "$integrated" ]]; then
    root apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- -o Acquire::Retries=0 -y --no-remove install "$work/candidate.deb"
fi
test "$(dpkg-query -W -f='${Version}' ayusos-post-update-health)" = "$version"
root systemctl daemon-reload
systemctl --user daemon-reload
systemctl --user start ayusos-health-notifier.path
root systemctl start --wait ayusos-health-office.service
test "$(root systemctl show ayusos-health-office.service -p Result --value)" = success
test "$(root systemctl show ayusos-health-office.service -p ExecMainStatus --value)" = 0
for setting in DynamicUser PrivateNetwork PrivateTmp ProtectHome; do
    test "$(root systemctl show ayusos-health-office.service -p "$setting" --value)" = yes
done
test "$(root systemctl show ayusos-health-office.service -p ProtectSystem --value)" = strict
test "$(dpkg-query -W -f='${db:Status-Status}' libreoffice-writer libreoffice-calc | grep -o installed | wc -l)" = 2
echo REAL_DYNAMICUSER_OFFICE_WRITER_CALC_PASS
for which in old new; do
    printf '[Unit]\nDescription=Synthetic AyusOS test only\n[Service]\nType=oneshot\nExecStart=/bin/false\n' >"$work/$which.service"
    root install -m 0644 "$work/$which.service" "/run/systemd/system/ayusos-health-lab-$which.service"
done
root systemctl daemon-reload
if root systemctl start ayusos-health-lab-old.service; then exit 90; fi
helper=/usr/lib/aio-debian-gui/extensions/ayusos/ayusos-recovery
root "$helper" snapshots >"$work/before.json"
mkdir -p "$work/pkg/DEBIAN"
cat >"$work/pkg/DEBIAN/control" <<CONTROL
Package: ure-ayusos-health-lab
Version: 1.0
Architecture: all
Maintainer: Test fixture <test@example.invalid>
Description: Synthetic isolated AyusOS health test only
CONTROL
cat >"$work/pkg/DEBIAN/postinst" <<'POST'
#!/bin/sh
set -eu
test -s /var/lib/ayusos-health/pending.json
/usr/bin/python3 -I /usr/lib/ayusos-health/health.py check
test -s /var/lib/ayusos-health/pending.json
systemctl start ayusos-health-lab-new.service || true
POST
chmod 755 "$work/pkg/DEBIAN/postinst"
dpkg-deb --root-owner-group -b "$work/pkg" "$work/synthetic.deb"
dbus-monitor --session "type='method_call',interface='org.gtk.Notifications',member='AddNotification'" \
    "type='method_call',interface='org.freedesktop.Notifications',member='Notify'" >"$work/bus.log" 2>&1 &
monitor=$!
sleep 2
office_before=$(root systemctl show ayusos-health-office.service -p ExecMainStartTimestampMonotonic --value)
root apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- -o Acquire::Retries=0 -y --no-remove install "$work/synthetic.deb"
# If POST ran before APT released locks, the timer or this explicit check
# will resume the same durable transaction. No arbitrary sleeps as proof.
for _ in {1..20}; do
    root systemctl start --wait ayusos-post-update-health.service || true
    if root test ! -f /var/lib/ayusos-health/pending.json && test -s /var/lib/ayusos-health/result.json; then
        break
    fi
    sleep 5
done
root test ! -f /var/lib/ayusos-health/pending.json
python3 - <<'PY'
import json
from pathlib import Path
r=json.loads(Path("/var/lib/ayusos-health/result.json").read_text())
assert r["issues"]==["new_services"],r
assert r["snapshot"]=="unverified",r
PY
journal=$(root journalctl -u ayusos-post-update-health.service --no-pager -o cat)
grep -Fq 'Servicios recién fallidos: ayusos-health-lab-new.service' <<<"$journal"
if grep -Fq 'Servicios recién fallidos: ayusos-health-lab-old.service' <<<"$journal"; then exit 91; fi
office_after=$(root systemctl show ayusos-health-office.service -p ExecMainStartTimestampMonotonic --value)
test "$office_after" -gt "$office_before"
test "$(root systemctl show ayusos-health-office.service -p ExecMainStatus --value)" = 0
echo REAL_UPDATED_OFFICE_SMOKE_AND_NEW_SERVICES_PASS
root "$helper" snapshots >"$work/after.json"
python3 - "$work" <<'PY'
import json,sys
from pathlib import Path
d=Path(sys.argv[1])
before=json.loads((d/"before.json").read_text())
after=json.loads((d/"after.json").read_text())
assert before["success"] and after["success"]
ids={x["id"] for x in before["snapshots"]}
assert any(x["id"] not in ids and "antes de cambios de paquetes APT" in x["comment"] for x in after["snapshots"]), after
print("REAL_EXISTING_TIMESHIFT_APT_GATE_PRESERVED_PASS")
PY
systemctl --user start ayusos-health-notifier.service
for _ in {1..10}; do
    if grep -Fq 'AyusOS: revisión tras actualizar' "$work/bus.log"; then break; fi
    sleep 1
done
grep -Fq 'AyusOS: revisión tras actualizar' "$work/bus.log"
grep -Fq 'Abrir AiO Debian GUI' "$work/bus.log"
grep -Fq 'Más tarde' "$work/bus.log"
sleep 2
count=$(grep -Fc 'AyusOS: revisión tras actualizar' "$work/bus.log")
systemctl --user start ayusos-health-notifier.service
sleep 2
test "$(grep -Fc 'AyusOS: revisión tras actualizar' "$work/bus.log")" = "$count"
echo REAL_GNOME_NOTIFICATION_AND_DEDUP_PASS
# Do not credit opening AiO if a previous scheduled maintenance window
# remained open from boot.
if pgrep -u "$UID" -f '^(/usr/bin/)?python3.*aio-debian-gui|^/usr/bin/aio-debian-gui'; then
    echo 'Existing AiO process must be closed before notification action test' >&2
    exit 92
fi
fingerprint=$(python3 -c 'import json;print(json.load(open("/var/lib/ayusos-health/result.json"))["fingerprint"])')
gapplication action org.ayusos.PostUpdateHealth open "'$fingerprint'"
for _ in {1..10}; do
    if pgrep -u "$UID" -f '^(/usr/bin/)?python3.*aio-debian-gui|^/usr/bin/aio-debian-gui' >/dev/null; then break; fi
    sleep 1
done
pgrep -u "$UID" -f '^(/usr/bin/)?python3.*aio-debian-gui|^/usr/bin/aio-debian-gui'
echo REAL_GNOME_NOTIFICATION_OPENS_EXISTING_AIO_PASS
test "$(cat /proc/sys/kernel/random/boot_id)" = "$boot"
test "$(root systemctl is-failed ayusos-health-lab-new.service || true)" = failed
echo NO_AUTOMATIC_REBOOT_OR_SERVICE_RESTART_PASS
