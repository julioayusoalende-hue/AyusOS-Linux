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
click wait 'Programación semanal · Solo caché'
click Close
click 'Configuración pendiente'
click wait 'Pendientes · 5'
exec 8<>~/.local/state/arch-update/operation.lock
flock -n 8
click Comprobar
click wait ocupado
flock -u 8
click Comprobar
click wait 'Pendientes · 5'
click 'Revisar /etc/pacman.conf.pacnew'
click 'Ver detalles'
click wait 'example.invalid'
click 'Más tarde'
test -f /etc/pacman.conf.pacnew
sha256sum /etc/pacman.conf{,.pacnew} >cancel.check
click 'Revisar /etc/pacman.conf.pacnew'
click 'Conservar y archivar'
click cancel-auth
click wait 'cancelada'
sha256sum -c cancel.check
test ! -e /var/lib/pacman/db.lck
click Comprobar
click wait 'Pendientes · 5'
echo AUTH_CANCEL_PASS
for file in pacman.conf resolv.conf pacman.d/cachyos-mirrorlist; do
    click "Revisar /etc/$file.pacnew"
    click 'Conservar y archivar'
    click auth
    click wait 'Configuración conservada'
    test ! -e "/etc/$file.pacnew"
done
click wait 'Pendientes · 2'
click 'Revisar /etc/pacman.d/cachyos-v4-mirrorlist.pacnew'
click wait 'deshabilitado'
click 'Más tarde'
click 'Abrir AyusOS Software'
for i in {1..15}; do pgrep -x cachyos-pi && break; sleep 1; done
pgrep -x cachyos-pi
echo UI_DONE
