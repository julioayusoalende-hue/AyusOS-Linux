#!/bin/bash
set -euo pipefail

raiz=$(realpath -- "${1:?Indica la raíz del sistema AyusOS}")
marca=/usr/share/ayusos/vendor-logos

# Configuración de Ubuntu carga estos SVG por ruta absoluta según el tema.
{
    printf '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="96" height="96" viewBox="0 0 96 96"><image width="96" height="96" xlink:href="data:image/png;base64,'
    base64 -w0 -- "$raiz/usr/share/icons/hicolor/512x512/apps/ayusos.png"
    printf '"/></svg>\n'
} > "$raiz$marca/ayusos.svg"

sustituir_recurso() {
    local destino=$1
    local recurso=$2

    # Conserva el recurso original y protege el de AyusOS en actualizaciones.
    dpkg-divert --root "$raiz" --local --rename --add "$destino"
    install -m 0644 -- "$raiz$marca/$recurso" "$raiz$destino"
}

sustituir_recurso /usr/share/icons/Yaru/scalable/actions/view-app-grid-ubuntu-symbolic.svg ayusos-symbolic.svg
sustituir_recurso /usr/share/icons/Yaru/scalable/categories/preferences-ubuntu-panel-symbolic.svg ayusos-symbolic.svg
sustituir_recurso /usr/share/pixmaps/ubuntu-logo-text.svg ayusos.svg
sustituir_recurso /usr/share/pixmaps/ubuntu-logo-text-dark.svg ayusos.svg
sustituir_recurso /usr/share/pixmaps/ubuntu-logo-text-dark.png logo-text-version-64.png

gtk-update-icon-cache -f "$raiz/usr/share/icons/Yaru"
