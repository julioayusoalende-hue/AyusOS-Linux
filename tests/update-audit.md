# Validación aislada de AyusOS Update

Desde la raíz de la candidata, con un usuario sin privilegios, Git, Bash, Python 3, util-linux, GNU coreutils, Cargo y las dependencias de desarrollo de la bandeja y del Centro de Control (Qt 6.7 o posterior, Kirigami, GLib y gettext). En Arch, instala previamente pacman-contrib para las pruebas de mantenimiento. El script de interfaz necesita las herramientas de compilación del Centro de Control.

```bash
set -euo pipefail
tmp=$(mktemp -d)
url=https://github.com/CachyOS/cachy-update.git
for v in 45 47; do
    rev=638c0267b5089b61267bea2bdfc2d6f2be98bcc5
    patch=update.patch
    if [[ $v == 47 ]]; then
        rev=2d83ba2360d3c646a45f008358dcf588ea8b9ac9
        patch=update-4.7.patch
    fi
    dir=$tmp/$v
    git init -q "$dir"
    git -C "$dir" fetch --depth 1 "$url" "$rev"
    git -C "$dir" checkout --detach FETCH_HEAD
    git -C "$dir" apply "$PWD/branding/apps/$patch"
    python3 branding/apps/ayus-update/integrate.py "$dir/src"
    cargo test --locked --manifest-path "$dir/src/tray/Cargo.toml"
done
bash tests/center-sources.sh
bash tests/center-repo-fixtures.sh
bash tests/ayus-update.sh
bash tests/update-integrated.sh "$tmp/45" "$tmp/47"
bash tests/update-ui.sh "$tmp/47/src"
cp -r branding/control-center "$tmp/cc"
(
    cd "$tmp/cc"
    gpg --dearmor < ayusos.pub > key.gpg
    for t in test_*.py; do python3 -B "$t"; done
    bash build.sh
    bash check-ui.sh
)
```

La prueba integrada extrae los commits originales con git archive, aplica los dos parches por separado y llama al lanzador de la distribución redirigido a un prefijo temporal. Simula las herramientas externas, incluida la comprobación previa de Doctor. La prueba Qt usa una copia instrumentada, emite las señales de los botones y espera la recarga real del informe. No usa el escritorio ni los paquetes del usuario para actualizar.

Antes de publicar, probar en máquinas desechables Rolling 2.0 con ext4 y Btrfs/Snapper. Comprobar la consulta programada y manual en Plasma, cortar la red y restablecerla, cancelar ante noticias, verificar que una firma inválida detiene la transacción, instalar mediante la entrada normal con Doctor y comprobar el reinicio sugerido. Observar las versiones conservadas y enfrentar el temporizador opcional a una operación externa de Pacman. Validar el índice firmado con ayusos-control-center 1.0.0-7 y su dependencia en ayusos-apps antes de construir una ISO. No usar una actualización parcial.

Para validar las fuentes y el índice en Arch se necesitan sha256sum, GnuPG, bsdtar y vercmp de Pacman. El ensayo de índices utiliza una clave temporal y reemplaza curl en una copia privada. Una PR exige al menos el mínimo de su base. Los otros eventos exigen al menos el mínimo candidato, tanto en la restricción declarada por ayusos-apps como en el paquete disponible. La versión disponible debe satisfacer además el mínimo declarado. Ejecutar `bash tests/update-integrated.sh` sin argumentos descarga los dos commits fijados y reproduce el paso de CI sin construir imágenes.
