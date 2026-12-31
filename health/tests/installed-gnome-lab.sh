#!/bin/bash
# Intended only for an installed throwaway AyusOS 2.0.1 VM, user ayuslab.
# Run from its GNOME terminal with the candidate .deb staged by test harness.
set -Eeuo pipefail
export PS4='+health ${LINENO}: '
trap 'rc=$?; printf "HEALTH_LAB_ERROR line=%s rc=%s command=%s\n" "$LINENO" "$rc" "$BASH_COMMAND" >&2' ERR
set -x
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
    rc=$?
    set +ex
    if [[ "$rc" != 0 ]]; then
        echo "HEALTH_LAB_FAILURE_DIAGNOSTICS rc=$rc"
        root journalctl -b -u ayusos-post-update-health.service -u ayusos-health-office.service --no-pager -o short-precise
        root systemctl show ayusos-health-office.service -p ActiveState -p Result -p ExecMainStatus -p ExecMainStartTimestampMonotonic
        root test -f /var/lib/ayusos-health/pending.json && echo PENDING_STILL_PRESENT
        if test -r /var/lib/ayusos-health/result.json; then cat /var/lib/ayusos-health/result.json; printf '\n'; fi
        if test -f "$work/bus.log"; then cat "$work/bus.log"; fi
    fi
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
root journalctl --sync
root journalctl -b -u ayusos-health-office.service --no-pager -o json >"$work/office-before.jsonl"
root env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get -o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- -o Acquire::Retries=0 -y --no-remove install "$work/synthetic.deb"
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
import hashlib,json
from pathlib import Path
r=json.loads(Path("/var/lib/ayusos-health/result.json").read_text())
print("SANITIZED_HEALTH_RESULT",r)
assert r["issues"]==["new_services"],r
assert r["snapshot"]=="unverified",r
expected=hashlib.sha256(json.dumps([["new_services"],["ayusos-health-lab-new.service"]],sort_keys=True).encode()).hexdigest()
assert r["fingerprint"]==expected,r
print("REAL_POST_APT_NEW_FAILURE_ONLY_PASS")
PY
root journalctl --sync
journal=$(root journalctl -b -u ayusos-post-update-health.service --no-pager -o cat)
printf "HEALTH_SERVICE_JOURNAL\n%s\n" "$journal"
grep -Fq 'Servicios recién fallidos: ayusos-health-lab-new.service' <<<"$journal"
if grep -Fq 'Servicios recién fallidos: ayusos-health-lab-old.service' <<<"$journal"; then exit 91; fi
office_after=$(root systemctl show ayusos-health-office.service -p ExecMainStartTimestampMonotonic --value)
printf "OFFICE_ONESHOT_TIMESTAMPS before=%s after=%s\n" "$office_before" "$office_after"
# A completed oneshot can be garbage-collected, resetting its live status.
# Verify the actual extra successful systemd start event in this boot.
root journalctl -b -u ayusos-health-office.service --no-pager -o json >"$work/office-after.jsonl"
python3 - "$work" <<'PY'
import json,sys
from pathlib import Path
def successful(path):
    events=[json.loads(line) for line in path.read_text().splitlines() if line]
    return [e for e in events if e.get("MESSAGE_ID")=="39f53479d3a045ac8e11786248231fbf"]
d=Path(sys.argv[1])
a=successful(d/"office-before.jsonl")
b=successful(d/"office-after.jsonl")
print("OFFICE_SUCCESSFUL_SYSTEMD_EVENTS",len(a),len(b))
assert len(a)>=1 and len(b)>len(a),(a,b)
PY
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
gapplication action org.ayusos.PostUpdateHealth later "'$fingerprint'"
test "$(cat /proc/sys/kernel/random/boot_id)" = "$boot"
test "$(root systemctl is-failed ayusos-health-lab-new.service || true)" = failed
if pgrep -u "$UID" -f '^(/usr/bin/)?python3.*aio-debian-gui|^/usr/bin/aio-debian-gui'; then exit 94; fi
echo REAL_GNOME_DISMISS_NO_REPAIR_PASS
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
