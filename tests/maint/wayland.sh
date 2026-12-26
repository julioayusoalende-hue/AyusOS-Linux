#!/bin/bash
set -Eeuo pipefail
cd /run/desktop
exec >output 2>&1
trap 'touch done' EXIT
trap 'echo "FAIL $LINENO"; tail -18 center.log' ERR
test "$XDG_SESSION_TYPE" = wayland
export YDOTOOL_SOCKET=/run/lab-input
QT_QPA_PLATFORM=wayland ayusos-control-center >center.log 2>&1 &
click(){ python center.py "$@"; sleep 1; }
click Mantenimiento
click 'Dependencias huérfanas'
click aaa-unused
click Cancel
test -f /opt/aaa-unused
click aaa-unused
click OK
click auth
click wait 'Retirada verificada'
click Close
for scope in usuario sistema; do
    click "Flatpak del $scope"
    click runtime/org.ayusos.Unused
    click OK
    if [[ $scope == sistema ]]; then click auth; fi
    click wait 'Retirada verificada'
    click Close
done
flatpak --user info org.ayusos.Pinned
if flatpak --user info org.ayusos.Unused; then exit 1; fi
click Servicios
click cups.service
click Cancel
echo UI_DONE
