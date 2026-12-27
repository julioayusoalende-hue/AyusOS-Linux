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
click 'Configuración pendiente'
click wait 'Pendientes · 4'
exec 8<>~/.local/state/arch-update/operation.lock
flock -n 8
click Comprobar
click wait ocupado
flock -u 8
click Comprobar
click wait 'Pendientes · 4'
click 'Revisar /etc/pacman.d/cachyos-v4-mirrorlist.pacnew'
click 'Más tarde'
sha256sum /etc/pacman.conf{,.pacnew} >check
click 'Revisar /etc/pacman.conf.pacnew'
click 'Aplicar solución recomendada'
click cancel-auth
click wait 'cancelada'
sha256sum -c check
echo CANCEL_PASS
click Comprobar
click wait 'Pendientes · 4'
for file in pacman.conf pacman.d/cachyos{,-v3,-v4}-mirrorlist; do
    click "Revisar /etc/$file.pacnew"
    click 'Aplicar solución recomendada'
    click auth
    click wait 'Solución aplicada'
    test ! -e "/etc/$file.pacnew"
done
click wait 'Sin propuestas pendientes'
echo UI_DONE
