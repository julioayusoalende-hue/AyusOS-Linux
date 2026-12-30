#!/bin/bash
set -Eeuo pipefail
base=http://10.0.2.2:8765
logfile=$(mktemp)
work=$(mktemp -d)
exec 3>&1
exec >"$logfile" 2>&1
finish() {
 rc=$?;trap - EXIT
 echo "AYUS_TEST_EXIT=$rc"
 curl -fsS --retry 3 -X POST --data-binary @"$logfile" "$base/upgrade/$rc" || true
 [[ "$rc" = 0 ]] && rm -rf -- "$work"
 echo "AYUS_TEST_EXIT=$rc" >&3
 exit "$rc"
}
trap finish EXIT
set -x
test "$(id -un)" = ayuslab
case "$(systemd-detect-virt)" in kvm|qemu) ;; *) exit 2 ;; esac
! grep -qw boot=live /proc/cmdline
test ! -d /run/live/medium
test "$XDG_SESSION_TYPE" = wayland
gnome-shell --version | grep -Fx 'GNOME Shell 48.7'
root() { printf '%s\n' ayuslab2026 | sudo -S -- "$@"; }
for p in ayusos-release=2.0.1 ayusos-branding=2.0.1 aio-debian-gui=1:2.0.0 ayusos-control-center=2.0.0; do
 test "$(dpkg-query -W -f='${Version}' "${p%=*}")" = "${p#*=}"
done
root install -d -m 0755 /var/lib/ayusos
root sh -c 'printf "%s\n" "$1" > /var/lib/ayusos/onboarding-uid' sh "$(id -u)"
root touch /var/lib/ayusos/onboarding-done
root systemctl stop ayusos-onboarding.service ayusos-aio-inicial.service
PYTHONPATH=/usr/lib/aio-debian-gui/extensions:/usr/lib/aio-debian-gui /usr/bin/python3 - <<'PY'
from ayusos.aio_core.ayusos_config import mark_onboarding_done,is_onboarding_completed
assert mark_onboarding_done("2.0.1")
assert is_onboarding_completed()
from gi.repository import Gio
s=Gio.Settings.new("org.gnome.shell")
assert len(s.get_strv("enabled-extensions"))==8
assert s.get_user_value("enabled-extensions") is None
PY
root useradd -m ayuscustom
custom() { root runuser -u ayuscustom -- env HOME=/home/ayuscustom XDG_CONFIG_HOME=/home/ayuscustom/.config dbus-run-session -- "$@"; }
custom dconf write /org/gnome/shell/enabled-extensions "['dash-to-dock@micxgx.gmail.com']"
custom dconf write /org/gnome/desktop/interface/enable-animations false
custom dconf write /org/gnome/shell/extensions/ayusos-animation-speed/duration-factor 0.75
custom mkdir -p /home/ayuscustom/.config/fastfetch
custom sh -c 'printf "{}\n" > /home/ayuscustom/.config/fastfetch/config.jsonc'
root sha256sum /home/ayuscustom/.config/dconf/user /home/ayuscustom/.config/fastfetch/config.jsonc > "$work/custom.sha"
boot=$(cat /proc/sys/kernel/random/boot_id)
curl -fsS "$base/release.deb" -o "$work/ayusos-release_2.5.0_all.deb"
curl -fsS "$base/health-candidate.deb" -o "$work/ayusos-post-update-health_0.1.0_all.deb"
curl -fsS "$base/checksums" -o "$work/SHA256SUMS"
(cd "$work"; sha256sum -c SHA256SUMS)
chmod 755 "$work"
# APT 3's --no-download mishandles local-DEB basenames even with absolute
# arguments. Disable every remote source instead; explicit SHA-verified files
# and installed dependencies make this transaction fully local.
aptlocal=(-o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=- -o Acquire::Retries=0)
deb_health="$work/ayusos-post-update-health_0.1.0_all.deb"
deb_release="$work/ayusos-release_2.5.0_all.deb"
test "$(realpath "$deb_health")" = "$deb_health"
test "$(realpath "$deb_release")" = "$deb_release"
test -f "$deb_health" && test -f "$deb_release"
manifest() {
    dpkg-query -W -f='${db:Status-Status}\t${binary:Package}\t${Version}\n' | awk '$1=="installed" {print $2 "\t" $3}' | LC_ALL=C sort
}
manifest > "$work/packages-before"
root apt-get "${aptlocal[@]}" -s --no-remove install "$deb_health" "$deb_release" | tee "$work/plan"
test "$(grep -c '^Inst ' "$work/plan")" = 2
! grep -q '^Remv ' "$work/plan"
grep '^Inst ayusos-release ' "$work/plan"
grep '^Inst ayusos-post-update-health ' "$work/plan"
root env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get "${aptlocal[@]}" -y --no-remove install "$deb_health" "$deb_release"
for p in ayusos-release=2.5.0 ayusos-post-update-health=0.1.0 ayusos-branding=2.0.1 aio-debian-gui=1:2.0.0 ayusos-control-center=2.0.0; do
 test "$(dpkg-query -W -f='${Version}' "${p%=*}")" = "${p#*=}"
done
manifest > "$HOME/.ayusos-lab-packages-after"
python3 - "$work/packages-before" "$HOME/.ayusos-lab-packages-after" <<'PY'
import sys
from pathlib import Path
def read(p): return dict(line.split('\t') for line in Path(p).read_text().splitlines())
a,b=map(read,sys.argv[1:])
changes={k:(a.get(k),b.get(k)) for k in a.keys()|b.keys() if a.get(k)!=b.get(k)}
print("PACKAGE_TRANSACTION_DELTA",changes)
assert changes=={'ayusos-release':('2.0.1','2.5.0'),'ayusos-post-update-health':(None,'0.1.0')},changes
PY
grep -Fx 'AYUSOS_VERSION="2.5.0"' /etc/os-release
root sha256sum -c "$work/custom.sha"
test "$(custom gsettings get org.gnome.shell enabled-extensions)" = "['dash-to-dock@micxgx.gmail.com']"
test "$(custom gsettings get org.gnome.desktop.interface enable-animations)" = false
test "$(custom gsettings get org.gnome.shell.extensions.ayusos-animation-speed duration-factor)" = 0.75
test "$(gsettings get org.gnome.shell.extensions.ayusos-animation-speed duration-factor)" = 0.5
test -z "$(root dpkg --audit)"
test "$boot" = "$(cat /proc/sys/kernel/random/boot_id)"
# Do not install the probe outside this disposable guest.
probe=/usr/share/gnome-shell/extensions/ayusos-animation-probe@tests
root install -d -m 755 "$probe"
for name in extension.js metadata.json; do
 case "$name" in extension.js) endpoint=probe.js;; *) endpoint=probe.json;; esac
 curl -fsS "$base/$endpoint" -o "$work/$name"
 root install -m 644 "$work/$name" "$probe/$name"
done
# Lab only: the existing AiO schedule independently started a full maintenance
# transaction after reboot in V4/V5. Suspend precisely the disposable user's
# pre-existing schedule, not the new health units or application settings.
# Never interrupt a running APT job; fail if the service isn't already idle.
lab_uid=$(id -u)
old_timer="aio-debian-gui-maintenance-${lab_uid}.timer"
old_service="aio-debian-gui-maintenance@${lab_uid}.service"
root systemctl cat "$old_timer"
root systemctl cat "$old_service"
root systemctl disable --now "$old_timer"
old_state=$(root systemctl show "$old_service" -p ActiveState --value)
if [[ "$old_state" != inactive && "$old_state" != failed ]]; then
    echo 'Existing scheduled maintenance unexpectedly active; not interrupting it' >&2
    exit 93
fi
root systemctl mask "$old_service"
test "$(root systemctl is-enabled "$old_service" || true)" = masked
test "$(root systemctl is-active "$old_timer" || true)" = inactive
echo LAB_ONLY_EXISTING_AIO_SCHEDULE_SUSPENDED
# A normal shutdown, scheduled via authenticated structured guest control,
# rather than typing a sudo command into a fresh unverified terminal.
root systemd-run --unit=ayusos-lab-shutdown --on-active=20s --timer-property=AccuracySec=1s /usr/bin/systemctl poweroff
root systemctl is-active --quiet ayusos-lab-shutdown.timer
echo GUEST_SHUTDOWN_REQUEST_ACCEPTED
echo REAL_INTEGRATED_APT_UPGRADE_PASS
