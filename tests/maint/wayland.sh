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
click tree
click Cancel
pacman -Q tree
click Close
click 'Realizar mantenimiento'
click wait 'Confirmar limpieza'
click Close
pacman -Q tree
click 'Realizar mantenimiento'
click 'Confirmar limpieza'
click auth
click wait 'retirados'
click Close
! pacman -Q tree || exit 1
flatpak --user info org.ayusos.Pinned
if flatpak --user info org.ayusos.Unused; then exit 1; fi
click 'Programación semanal'
click wait 'Solo caché de Pacman'
click 'Limpieza completa'
click OK
click auth
click wait 'Programación guardada'
echo UI_DONE
touch ui-ready
for i in {1..160}; do test ! -e /run/weekly-ok || break; sleep 1; done
test -e /run/weekly-ok
flatpak --user info org.ayusos.Pinned
if flatpak --user info org.ayusos.Unused; then exit 1; fi
grep personal ~/.var/app/org.ayusos.Demo/data
echo PERSONAL_PASS
