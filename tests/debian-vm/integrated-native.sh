#!/bin/bash
set -Eeuo pipefail
base=http://10.0.2.100:8765
work=$(mktemp -d)
logfile=$(mktemp)
exec 3>&1
exec >"$logfile" 2>&1
finish() {
 rc=$?;trap - EXIT
 echo "AYUS_TEST_EXIT=$rc"
 curl -fsS --retry 3 -X POST --data-binary @"$logfile" "$base/native/$rc" || true
 rm -rf -- "$work"
 echo "AYUS_TEST_EXIT=$rc" >&3
 exit "$rc"
}
trap finish EXIT
set -x
test "$(id -un)" = ayuslab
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
curl -fsS "$base/animation.sh" -o "$work/animation.sh"
bash "$work/animation.sh"
fastfetch --version
fastfetch --pipe false --show-errors true >"$work/fastfetch.ansi"
cat "$work/fastfetch.ansi"
python3 - "$work/fastfetch.ansi" <<'PY'
import re,sys
s=open(sys.argv[1]).read()
assert 'AyusOS' in s and '2.5' in s
assert '\x1b[' in s
assert 'Error:' not in s
print('REAL_DEBIAN25_FASTFETCH_PASS')
PY
curl -fsS "$base/health-guest.sh" -o "$work/health.sh"
curl -fsS "$base/health-candidate.deb" -o "$work/ayusos-post-update-health_0.1.0_all.deb"
curl -fsS "$base/checksums" -o "$work/SHA256SUMS"
(cd "$work"; grep 'health' SHA256SUMS | sha256sum -c)
bash "$work/health.sh" "$work/ayusos-post-update-health_0.1.0_all.deb" --already-installed
echo REAL_DEBIAN25_INTEGRATED_PASS
