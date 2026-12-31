#!/bin/bash
set -Eeuo pipefail
# Invoked by GNOME XDG autostart only in disposable installed VM.
fixture=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
logfile=$(mktemp)
exec >"$logfile" 2>&1
root() { printf '%s\n' ayuslab2026 | sudo -S -- "$@"; }
stage() { echo "$1"; root sh -c 'printf "%s\n" "$1" >/dev/ttyS1' sh "$1"; }
finish() {
 rc=$?;trap - EXIT
 echo "AYUS_NATIVE_EXIT=$rc"
 root sh -c 'cat "$1" > /dev/ttyS1' sh "$logfile"
 rm -rf -- "$work"
 exit "$rc"
}
trap finish EXIT
set -x
test "$(id -un)" = ayuslab
case "$(systemd-detect-virt)" in kvm|qemu) ;; *) exit 2 ;; esac
test -c /dev/ttyS1
root stty -F /dev/ttyS1 115200 raw -echo clocal
stage AYUS_NATIVE_STARTED
sleep 30
test "$XDG_SESSION_TYPE" = wayland
for p in ayusos-release=2.5.0 ayusos-post-update-health=0.1.0 ayusos-branding=2.0.1 aio-debian-gui=1:2.0.0; do
 test "$(dpkg-query -W -f='${Version}' "${p%=*}")" = "${p#*=}"
done
manifest() {
    dpkg-query -W -f='${db:Status-Status}\t${binary:Package}\t${Version}\n' | awk '$1=="installed" {print $2 "\t" $3}' | LC_ALL=C sort
}
# Runner's QEMU SLIRP has restrict=on; the only explicit forwarding rule
# is the local fixture HTTP endpoint. Prove an external APT URL unreachable.
if curl --noproxy '*' -fsS --connect-timeout 3 --max-time 8 https://deb.debian.org/debian/dists/trixie/InRelease -o "$work/unexpected-online"; then
    echo "Expected isolated test network, but external URL reachable" >&2
    exit 93
fi
echo REAL_LAB_EXTERNAL_NETWORK_BLOCKED
manifest > "$work/packages-rebooted"
python3 - "$HOME/.ayusos-lab-packages-after" "$work/packages-rebooted" <<'PY'
import sys
from pathlib import Path
def read(p): return dict(line.split('\t') for line in Path(p).read_text().splitlines())
a,b=map(read,sys.argv[1:])
changes={k:(a.get(k),b.get(k)) for k in a.keys()|b.keys() if a.get(k)!=b.get(k)}
print("PACKAGE_REBOOT_DELTA",changes)
# The post-reboot VM has no external network; no update should be downloaded.
# No package changes whatsoever are expected from reboot.
assert changes=={},changes
assert b['ayusos-control-center']=='2.0.0',b['ayusos-control-center']
PY
dpkg-query -W -f='${Version}\n' ayusos-control-center
loginctl list-sessions --no-legend
echo REAL_UPGRADED_WAYLAND_SESSION_PASS
stage NATIVE_SESSION_AND_MANIFEST_PASS
failures=0
# Run independent probes, preserving their actual outcomes.
if timeout 180s bash "$fixture/animation.sh"; then
    stage NATIVE_ANIMATION_PASS
else
    rc=$?; stage "NATIVE_ANIMATION_FAIL=$rc"; failures=$((failures+1))
fi
 # Run through the actual installed GNOME terminal, not the autostart process.
if fastfetch --version && timeout 45s gnome-terminal --wait -- bash -c 'fastfetch --pipe false --show-errors true > "$1"' bash "$work/fastfetch.ansi" && python3 - "$work/fastfetch.ansi" <<'PY'
import sys
s=open(sys.argv[1]).read()
print(s)
assert 'AyusOS' in s and '2.5' in s
assert '\x1b[' in s
assert 'Error:' not in s
print('REAL_DEBIAN25_FASTFETCH_PASS')
PY
then
    stage NATIVE_FASTFETCH_PASS
else
    rc=$?; stage "NATIVE_FASTFETCH_FAIL=$rc"; failures=$((failures+1))
fi
(cd "$fixture"; grep 'health' SHA256SUMS | sha256sum -c)
if timeout 300s bash "$fixture/health.sh" "$fixture/ayusos-post-update-health_0.1.0_all.deb" --already-installed; then
    stage NATIVE_HEALTH_PASS
else
    rc=$?; stage "NATIVE_HEALTH_FAIL=$rc"; failures=$((failures+1))
fi
test "$failures" = 0
echo REAL_DEBIAN25_INTEGRATED_PASS
