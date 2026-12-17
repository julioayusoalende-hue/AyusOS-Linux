#!/bin/bash
# Renderiza el ejecutable local sin abrir aplicaciones ni modificar el sistema.
set -euo pipefail
binary=${1:-./ayusos-control-center}
dest=${2:-./previews}
mkdir -p "$dest"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
for scale in 0.65 1 1.65; do
    export AYUSOS_PREVIEW="$dest/control-$scale.png"
    QT_SCALE_FACTOR=$scale timeout 20 "$binary" --self-test
    test -s "$AYUSOS_PREVIEW"
done
