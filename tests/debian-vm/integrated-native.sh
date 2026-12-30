#!/bin/bash
set -Eeuo pipefail
base=http://10.0.2.2:8765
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
for p in ayusos-release=2.5.0 ayusos-post-update-health=0.1.0 ayusos-branding=2.0.1 aio-debian-gui=1:2.0.0 ayusos-control-center=2.0.0; do
 test "$(dpkg-query -W -f='${Version}' "${p%=*}")" = "${p#*=}"
done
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
