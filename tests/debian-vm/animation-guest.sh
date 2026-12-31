#!/bin/bash
# Native GNOME test. Run only on an installed disposable AyusOS 2.5.0 VM
# account. Install the test-only probe system extension before starting its
# GNOME session; never install it on a user's machine or in the release DEB.
set -euo pipefail
test "$(id -un)" = ayuslab
test "$(systemd-detect-virt)" = kvm || test "$(systemd-detect-virt)" = qemu
! grep -qw boot=live /proc/cmdline
test "$XDG_SESSION_TYPE" = wayland
gnome-shell --version | grep -Fx 'GNOME Shell 48.7'
grep -Fxq 'AYUSOS_VERSION="2.5.0"' /etc/os-release
uuid=animation-speed@ayusos-linux
probe=ayusos-animation-probe@tests
schema=org.gnome.shell.extensions.ayusos-animation-speed
# A fresh upgraded stock account must already have the managed extension.
gnome-extensions list --enabled | grep -Fx "$uuid"
test "$(gsettings get "$schema" duration-factor)" = 0.5
printf "STOCK_GSETTINGS_ENABLE_ANIMATIONS=%s\n" "$(gsettings get org.gnome.desktop.interface enable-animations)"
test "$(gsettings get org.gnome.desktop.interface enable-animations)" = true
work=$(mktemp -d)
force_marker="$XDG_RUNTIME_DIR/ayusos-animation-probe-force"
cleanup() {
  rm -f -- "$force_marker"
  gsettings reset "$schema" duration-factor || :
  gsettings reset org.gnome.desktop.interface enable-animations || :
  gnome-extensions disable "$probe" || :
  gnome-extensions enable "$uuid" || :
  rm -rf -- "$work"
}
trap cleanup EXIT
measure() {
  local name=$1
  gnome-extensions disable "$probe" || :
  rm -f -- "$XDG_RUNTIME_DIR/ayusos-animation-probe.json"
  gnome-extensions enable "$probe"
  for i in {1..100}; do
    if test -s "$XDG_RUNTIME_DIR/ayusos-animation-probe.json"; then break; fi
    sleep .1
  done
  cp -- "$XDG_RUNTIME_DIR/ayusos-animation-probe.json" "$work/$name.json"
  cat "$work/$name.json"; printf '\n'
  gnome-extensions disable "$probe"
  sleep .3
}
rm -f -- "$force_marker"
measure stock-unforced
# GNOME may inhibit animations for software rendering; only the test probe
# temporarily uses its official test-only force option and restores it.
touch "$force_marker"
for i in 1 2 3; do measure "half-$i"; done
gsettings set "$schema" duration-factor 1.0
for i in 1 2 3; do measure "normal-$i"; done
gsettings reset "$schema" duration-factor
measure reset
gsettings set org.gnome.desktop.interface enable-animations false
measure accessible-forced
rm -f -- "$force_marker"
measure accessible-unforced
gsettings reset org.gnome.desktop.interface enable-animations
touch "$force_marker"
gnome-extensions disable "$uuid"
measure disabled
gnome-extensions enable "$uuid"
measure reenabled
rm -f -- "$force_marker"
measure final-unforced
python3 - "$work" <<'PY'
import json, statistics, sys
from pathlib import Path
work=Path(sys.argv[1])
def read(name): return json.loads((work/(name+'.json')).read_text())
def check(name, factor, adjusted, enabled=True, setting=True, forced=True):
    value=read(name)
    assert value['factor']==factor and value['adjusted']==adjusted and value['enabled']==enabled and value['session']=='wayland', value
    assert value['settingEnabled']==setting and value['force']==forced and value['previousForce'] is False,value
    return value['elapsed']
stock=read('stock-unforced')
assert stock['previousForce'] is False and stock['force'] is False and stock['settingEnabled'] is True,stock
expected=stock['hardwareAccelerated']
check('stock-unforced',.5,500 if expected else 0,expected,forced=False)
print('REAL_GNOME_STOCK_RENDERER_INHIBITION_PASS',stock['hardwareAccelerated'],stock['enabled'])
half=statistics.median(check(f'half-{i}',.5,500) for i in (1,2,3))
normal=statistics.median(check(f'normal-{i}',1.,1000) for i in (1,2,3))
assert .3 < half/normal < .85, (half,normal)
check('reset',.5,500)
check('accessible-forced',.5,0,False,setting=False)
check('accessible-unforced',.5,0,False,setting=False,forced=False)
check('disabled',1.,1000); check('reenabled',.5,500)
check('final-unforced',.5,500 if expected else 0,expected,forced=False)
print('REAL_GNOME_ACCESSIBILITY_AND_FORCE_RESTORED_PASS')
print('REAL_GNOME48_WAYLAND_DURATION_PASS', half, normal)
PY
