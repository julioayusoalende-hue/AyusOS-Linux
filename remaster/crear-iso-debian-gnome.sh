#!/bin/bash
set -euo pipefail
export LC_ALL=C

uso() {
    printf 'Uso: sudo %s [ISO oficial Debian Live GNOME] [ISO de salida]\n' "$0" >&2
    printf 'Sin argumentos descarga la ISO GNOME fijada de Debian 13.8 y crea la ISO de AyusOS junto al repositorio.\n' >&2
}

if (( EUID != 0 )); then
    echo 'Ejecuta este script con sudo.' >&2
    exit 1
fi
if (( $# > 2 )); then
    uso
    exit 2
fi
if [[ $(dpkg --print-architecture) != amd64 ]]; then
    echo 'Se necesita un equipo amd64.' >&2
    exit 1
fi

for comando in xorriso unsquashfs mksquashfs dpkg-deb dpkg-query dpkg-divert curl gpgv gzip python3 sha256sum md5sum lsinitramfs mount umount chroot df awk sed find grep cmp; do
    command -v "$comando" >/dev/null || {
        printf 'Falta el comando %s. Instala xorriso, squashfs-tools, curl, gpgv, python3 e initramfs-tools-core.\n' "$comando" >&2
        exit 1
    }
done

repositorio=$(cd "$(dirname "$(realpath -- "$0")")/.." && pwd)
version=2.5.0
version_inicial=2.0.1
[[ "$version" =~ ^[0-9][A-Za-z0-9.+~-]*$ ]] || {
    echo 'La versión de AyusOS no es válida.' >&2
    exit 1
}
salida=${AYUSOS_OUTPUT:-${2:-"$repositorio/AyusOS-Linux-$version-amd64.iso"}}
salida=$(realpath -m -- "$salida")
if [[ -e "$salida" || -e "$salida.sha256" ]]; then
    echo 'Ya existe la ISO de salida o su archivo SHA-256.' >&2
    exit 1
fi

base_url=${DEBIAN_LIVE_URL:-https://cdimage.debian.org/debian-cd/current-live/amd64/iso-hybrid}
cache="$repositorio/descargas"
mkdir -p -- "$cache" "$(dirname "$salida")"
trabajo=$(mktemp -d -- "$(dirname "$salida")/.ayusos-debian.XXXXXX")
raiz=$trabajo/raiz
iso=$trabajo/iso
montajes=()
policy_creada=false

# GNOME y gnome-core son metapaquetes: al retirarlos desaparece la obligación
# de reinstalar las aplicaciones descartadas, pero no se retira el escritorio.
meta_paquetes=(gnome gnome-core)
paquetes_omitidos=(
    evolution
    evince
    firefox-esr
    firefox-esr-l10n-es-es
    gnome-clocks
    gnome-contacts
    gnome-logs
    gnome-maps
    gnome-music
    gnome-software
    gnome-tour
    gnome-weather
    malcontent-gui
    ibus-mozc
    mozc-data
    mozc-server
    mozc-utils-gui
    uim-mozc
    papers
    shotwell
    totem
    yelp
)
# Si una futura base de Debian cambia sus dependencias, la compilación se
# detendrá antes de retirar cualquiera de estos componentes esenciales.
paquetes_protegidos=(
    aio-debian-gui
    ayusos-control-center
    avahi-daemon
    ayusos-branding
    ayusos-release
    baobab
    base-files
    btrfs-progs
    calamares
    celluloid
    cups
    deluge
    evolution-data-server
    file-roller
    flatpak
    gdm3
    google-chrome-stable
    gnome-calculator
    gnome-calendar
    gnome-characters
    gnome-connections
    gnome-control-center
    gnome-disk-utility
    gnome-font-viewer
    gnome-keyring
    gnome-session
    gnome-settings-daemon
    gnome-shell
    gnome-shell-extension-manager
    gnome-snapshot
    gnome-sound-recorder
    gnome-system-monitor
    gnome-terminal
    gnome-text-editor
    gnome-tweaks
    grub-efi-amd64-bin
    grub-pc-bin
    libpam-gnome-keyring
    libreoffice-calc
    libreoffice-draw
    libreoffice-impress
    libreoffice-writer
    linux-image-amd64
    live-boot
    live-config
    live-config-systemd
    loupe
    malcontent
    nautilus
    network-manager
    packagekit
    pipewire-audio
    pkexec
    polkitd
    seahorse
    simple-scan
    system-config-printer-common
    system-config-printer-udev
    thunderbird
    timeshift
    util-linux-extra
    udisks2
    wireplumber
    xdg-desktop-portal
    xdg-desktop-portal-gnome
    xdg-desktop-portal-gtk
)

# grub-btrfsd se distribuye con la ISO, no como paquete de Debian. Proteger
# también sus archivos evita que una futura limpieza deje el servicio roto.
archivos_protegidos=(
    usr/bin/grub-btrfsd
    etc/grub.d/41_snapshots-btrfs
    etc/default/grub-btrfs/config
    etc/systemd/system/grub-btrfsd.service
    usr/share/doc/grub-btrfs/copyright
    usr/share/doc/grub-btrfs/upstream-commit
)

limpiar() {
    set +e
    local fallo=0
    for ((i=${#montajes[@]}-1; i>=0; i--)); do
        if ! umount -- "${montajes[i]}"; then
            fallo=1
        fi
    done
    if "$policy_creada"; then
        rm -f -- "$raiz/usr/sbin/policy-rc.d"
    fi
    if (( fallo == 0 )); then
        rm -rf -- "$trabajo"
    else
        printf 'No se pudieron desmontar todos los sistemas de archivos. Se conserva %s para revisarlo.\n' "$trabajo" >&2
    fi
}
trap limpiar EXIT

montar() {
    mount --bind "$1" "$2"
    montajes+=("$2")
    mount --make-private "$2"
}

echo 'Obteniendo la versión estable fijada de AiO Debian GUI 2.0.0...'
aio_releases=https://github.com/julioayusoalende-hue/AIO-Debian-GUI/releases
tag_aio=v2.0.0
version_aio=${tag_aio#v}
paquetes_aio="$trabajo/aio-release"
mkdir -- "$paquetes_aio"
curl -fsSL --retry 3 -o "$paquetes_aio/SHA256SUMS" "$aio_releases/download/$tag_aio/SHA256SUMS"
for paquete in aio-debian-gui ayusos-control-center; do
    version_paquete=$version_aio; tag_paquete=$tag_aio
    if [[ "$paquete" == ayusos-control-center ]]; then version_paquete=2.0.3; tag_paquete=ayusos-control-center-v2.0.3; fi
    nombre_deb="${paquete}_${version_paquete}_all.deb"
    curl -fsSL --retry 3 -o "$paquetes_aio/$nombre_deb" "$aio_releases/download/$tag_paquete/$nombre_deb"
    curl -fsSL --retry 3 -o "$paquetes_aio/$paquete.SHA256SUMS" "$aio_releases/download/$tag_paquete/SHA256SUMS"
    awk -v nombre="$nombre_deb" '$2 == nombre { print; n++ } END { exit n != 1 }' \
        "$paquetes_aio/$paquete.SHA256SUMS" > "$paquetes_aio/$paquete.sha256"
    (cd "$paquetes_aio" && sha256sum --check --strict "$paquete.sha256")
    case "$paquete" in
        aio-debian-gui) hash_esperado=a1c108d0afdcd9505fcbeed9db0ee079ebc58ad890ecaf23376ef1ee609a8c13 ;;
        ayusos-control-center) hash_esperado=4bf0e348091da00e4bb860520a3bf28a70507737fbda92deab6028286d9550a7 ;;
    esac
    printf '%s  %s\n' "$hash_esperado" "$paquetes_aio/$nombre_deb" | sha256sum --check --strict
    [[ "$(dpkg-deb -f "$paquetes_aio/$nombre_deb" Package)" == "$paquete" ]]
done
aio_publicado="$paquetes_aio/aio-debian-gui_${version_aio}_all.deb"
ayusos_publicado="$paquetes_aio/ayusos-control-center_2.0.3_all.deb"
version_aio_deb=$(dpkg-deb -f "$aio_publicado" Version)
[[ "${version_aio_deb#*:}" == "$version_aio" ]]
[[ "$(dpkg-deb -f "$ayusos_publicado" Version)" == "2.0.3" ]]
 # Exact installed versions and dependencies are checked by apt.

echo 'Obteniendo y verificando la ISO oficial de Debian Live GNOME...'
curl -fsSL --retry 3 "$base_url/SHA256SUMS" -o "$trabajo/SHA256SUMS"
# Verificar la firma con el llavero de roles oficial de Debian antes de
# confiar en el manifiesto; rechazar imágenes diferentes de la 13.8 GNOME.
curl -fsSL --retry 3 "$base_url/SHA256SUMS.sign" -o "$trabajo/SHA256SUMS.sign"
test -r /usr/share/keyrings/debian-role-keys.gpg
gpgv --keyring /usr/share/keyrings/debian-role-keys.gpg --status-fd 1 \
    "$trabajo/SHA256SUMS.sign" "$trabajo/SHA256SUMS" | tee "$trabajo/debian-signature"
grep -Eq '^\[GNUPG:\] VALIDSIG .* (10460DAD76165AD81FBC0CE9988021A964E6EA7D|DF9B9C49EAA9298432589D76DA87E80D6294BE9B)$' "$trabajo/debian-signature"
nombre_base=debian-live-13.8.0-amd64-gnome.iso
hash_base=$(awk -v f="$nombre_base" '$2 == f { print $1; n++ } END { exit n != 1 }' "$trabajo/SHA256SUMS")
[[ "$hash_base" =~ ^[0-9a-f]{64}$ ]]
if (( $# >= 1 )); then
    base=$(realpath -- "$1")
else
    base="$cache/$nombre_base"
    if [[ ! -f "$base" ]]; then
        echo "Descargando $nombre_base..."
        curl -fL --retry 3 --continue-at - -o "$base.part" "$base_url/$nombre_base"
        mv -- "$base.part" "$base"
    fi
fi
printf '%s  %s\n' "$hash_base" "$base" | sha256sum --check --strict

libres_kb=$(df -Pk -- "$(dirname "$salida")" | awk 'NR == 2 { print $4 }')
if (( libres_kb < 22 * 1024 * 1024 )); then
    printf 'Se necesitan al menos 22 GB libres en %s; hay %s KB.\n' "$(dirname "$salida")" "$libres_kb" >&2
    exit 1
fi

mkdir -p -- "$raiz" "$iso/boot/grub/live-theme" "$iso/isolinux" "$iso/.disk"
echo "Extrayendo $nombre_base..."
xorriso -osirrox on -indev "$base" \
    -extract /live/filesystem.squashfs "$trabajo/base.squashfs" \
    -extract /live/filesystem.packages "$trabajo/base.packages" \
    -extract /sha256sum.txt "$trabajo/sha256sum.txt" \
    -extract /md5sum.txt "$trabajo/md5sum.txt" \
    -extract /boot/grub/grub.cfg "$iso/boot/grub/grub.cfg" \
    -extract /boot/grub/live-theme/theme.txt "$iso/boot/grub/live-theme/theme.txt" \
    -extract /isolinux/live.cfg "$iso/isolinux/live.cfg" \
    -extract /isolinux/menu.cfg "$iso/isolinux/menu.cfg"
unsquashfs -processors "${WORKERS:-$(nproc)}" -no-progress -d "$raiz" "$trabajo/base.squashfs"
rm -- "$trabajo/base.squashfs"
mkdir -p -- "$raiz/tmp"
# Verify original kernel before updating the squashfs.
kernels_base=("$raiz"/boot/vmlinuz-*)
(( ${#kernels_base[@]} == 1 ))
[[ -f "${kernels_base[0]}" ]]
kernel_base=${kernels_base[0]##*/vmlinuz-}
xorriso -osirrox on -indev "$base" \
    -extract "/live/vmlinuz-$kernel_base" "$trabajo/vmlinuz.base" \
    -extract /live/vmlinuz "$trabajo/vmlinuz.alias"
cmp -- "${kernels_base[0]}" "$trabajo/vmlinuz.base"
cmp -- "${kernels_base[0]}" "$trabajo/vmlinuz.alias"

echo 'Preparando el chroot...'
montar /dev "$raiz/dev"
montar /dev/pts "$raiz/dev/pts"
montar /proc "$raiz/proc"
cp -L -- /etc/resolv.conf "$raiz/etc/resolv.conf"
cp -- /etc/hosts "$raiz/etc/hosts"
if [[ ! -e "$raiz/usr/sbin/policy-rc.d" ]]; then
    printf '#!/bin/sh\nexit 101\n' > "$raiz/usr/sbin/policy-rc.d"
    chmod 0755 "$raiz/usr/sbin/policy-rc.d"
    policy_creada=true
fi

# La ISO Live contiene una fuente file:/run/live/medium que no existe en el chroot.
if [[ -f "$raiz/etc/apt/sources.list" ]]; then
    mv -- "$raiz/etc/apt/sources.list" "$trabajo/sources.list.original"
fi
cat > "$raiz/etc/apt/sources.list.d/zz-sources.list" <<'FUENTES'
deb http://deb.debian.org/debian trixie main non-free-firmware
deb http://deb.debian.org/debian trixie-updates main non-free-firmware
deb http://security.debian.org/debian-security trixie-security main non-free-firmware
FUENTES
opciones_apt=(-o Dir::Etc::sourcelist=/etc/apt/sources.list.d/zz-sources.list -o Dir::Etc::sourceparts=- -o Acquire::AllowInsecureRepositories=false -o APT::Get::AllowUnauthenticated=false)
echo 'Actualizando Debian 13 estable y sus repositorios de seguridad...'
chroot "$raiz" apt-get "${opciones_apt[@]}" -o APT::Update::Error-Mode=any update
chroot "$raiz" apt-get "${opciones_apt[@]}" -s --with-new-pkgs --no-remove upgrade | tee "$trabajo/apt-upgrade-plan"
if grep -Eq '^Remv ' "$trabajo/apt-upgrade-plan"; then
    echo 'La actualización de la base propone retirar paquetes.' >&2
    exit 1
fi
DEBIAN_FRONTEND=noninteractive chroot "$raiz" apt-get "${opciones_apt[@]}" -y --with-new-pkgs --no-remove -o Dpkg::Options::=--force-confold upgrade
chroot "$raiz" apt-get "${opciones_apt[@]}" -s --with-new-pkgs --no-remove upgrade | tee "$trabajo/apt-upgrade-final"
if grep -Eq '^(Inst|Remv) ' "$trabajo/apt-upgrade-final"; then
    echo 'La base aún tiene transacciones de actualización pendientes.' >&2
    exit 1
fi

echo 'Incorporando identidad, aplicaciones y configuración de AyusOS...'
cp -a --no-preserve=ownership -- "$repositorio/config/includes.chroot/." "$raiz/"

echo 'Descargando paquetes externos verificados...'
"$repositorio/remaster/descargar-chrome.sh" "$raiz/tmp" "$repositorio/claves/google-linux.gpg"
chrome_deb=$raiz/tmp/google-chrome-stable_amd64.deb
[[ "$(dpkg-deb -f "$chrome_deb" Package)" == google-chrome-stable ]]

cp -- "$aio_publicado" "$ayusos_publicado" "$raiz/tmp/"
aio_deb=$raiz/tmp/$(basename -- "$aio_publicado")
ayusos_deb=$raiz/tmp/$(basename -- "$ayusos_publicado")
# El core debe permanecer agnóstico: hook de extensiones sí, código AyusOS no.
contenido_aio=$(dpkg-deb --contents "$aio_publicado")
grep -q 'aio_core/extensions.py' <<< "$contenido_aio" || {
    echo 'El paquete aio-debian-gui publicado no contiene el hook de extensiones.' >&2
    exit 1
}
if grep -qE 'aio_core/(ayusos_|onboarding\.py)|extensions/ayusos/' <<< "$contenido_aio"; then
    echo 'El core aio-debian-gui contiene código AyusOS; debe estar en ayusos-control-center.' >&2
    exit 1
fi

grep -Fq 'aio-debian-gui/software_manager/admin.py' <<< "$contenido_aio" || {
    echo 'El paquete aio-debian-gui no contiene el gestor de software.' >&2
    exit 1
}
grep -Fq 'es.aiodebian.gui.software.policy' <<< "$contenido_aio" || {
    echo 'El paquete aio-debian-gui no contiene la política Polkit del gestor.' >&2
    exit 1
}


contenido_ayusos=$(dpkg-deb --contents "$ayusos_publicado")
grep -q 'extensions/ayusos/extension.py' <<< "$contenido_ayusos" || {
    echo 'El paquete ayusos-control-center no contiene la extensión GUI.' >&2
    exit 1
}
grep -q 'systemd/system/ayusos-onboarding.service' <<< "$contenido_ayusos" || {
    echo 'El paquete ayusos-control-center no contiene el servicio de onboarding.' >&2
    exit 1
}
grep -q 'aio_core/ayusos_onboarding_apply.py' <<< "$contenido_ayusos" || {
    echo 'El paquete ayusos-control-center no contiene el aplicador de onboarding.' >&2
    exit 1
}
grep -q 'aio_core/ayusos_recovery.py' <<< "$contenido_ayusos" || {
    echo 'El paquete ayusos-control-center no contiene el módulo de recuperación.' >&2
    exit 1
}
grep -q 'extensions/ayusos/ayusos-recovery' <<< "$contenido_ayusos" || {
    echo 'El paquete ayusos-control-center no contiene el helper de recuperación.' >&2
    exit 1
}
grep -q 'es.aiodebian.gui.recovery.policy' <<< "$contenido_ayusos" || {
    echo 'El paquete ayusos-control-center no contiene la política Polkit de recuperación.' >&2
    exit 1
}
grep -q 'usr/local/libexec/ayusos-recovery-session' <<< "$contenido_ayusos" || {
    echo 'El paquete ayusos-control-center no contiene el lanzador de sesión Recovery.' >&2
    exit 1
}
grep -q 'etc/xdg/autostart/ayusos-recovery.desktop' <<< "$contenido_ayusos" || {
    echo 'El paquete ayusos-control-center no contiene el autostart de Recovery.' >&2
    exit 1
}
llavero=ayusos-archive-keyring_1.1_all.deb
curl -fL --retry 3 -o "$raiz/tmp/$llavero" "https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/download/v1.2/$llavero"
printf '%s  %s\n' 'ee89bba66b8d6aec1928cf8c4b436284bf803880ef01a6e352f3f714ffbb85ff' "$raiz/tmp/$llavero" | sha256sum --check --strict

cp -a -- "$repositorio/remaster/branding" "$trabajo/branding"
sed -i "s/^Version: .*/Version: $version/" "$trabajo/branding/DEBIAN/control"
dpkg-deb --root-owner-group --build "$trabajo/branding" "$raiz/tmp/ayusos-branding_${version}_all.deb"
dpkg-deb --root-owner-group --build "$repositorio/remaster/release" "$raiz/tmp/ayusos-release_${version_inicial}_all.deb"

mapfile -t paquetes < <(awk 'NF && $1 !~ /^#/ { print $1 }' "$repositorio"/config/package-lists/*.list.chroot | sort -u)
((${#paquetes[@]} > 0))

echo 'Actualizando los índices APT dentro del chroot...'
chroot "$raiz" apt-get "${opciones_apt[@]}" -o APT::Update::Error-Mode=any update
echo 'Comprobando la transacción de paquetes...'
chroot "$raiz" apt-get "${opciones_apt[@]}" -s --no-upgrade --no-install-recommends --no-remove install "${paquetes[@]}" | tee "$trabajo/apt-plan"
if ! awk '$1 == "Remv" { print "Se retiraría un paquete de la base: " $2 > "/dev/stderr"; fallo=1 } END { exit fallo }' "$trabajo/apt-plan"; then
    echo 'La instalación propone retirar paquetes de la base oficial; se aborta.' >&2
    exit 1
fi

echo 'Instalando la selección de aplicaciones de AyusOS...'
DEBIAN_FRONTEND=noninteractive chroot "$raiz" apt-get "${opciones_apt[@]}" -y --no-upgrade --no-install-recommends --no-remove install "${paquetes[@]}"
for deb in "$chrome_deb" "$aio_deb" "$ayusos_deb" "$raiz/tmp/ayusos-branding_${version}_all.deb" "$raiz/tmp/ayusos-release_${version_inicial}_all.deb" "$raiz/tmp/$llavero"; do
    DEBIAN_FRONTEND=noninteractive chroot "$raiz" apt-get "${opciones_apt[@]}" -y --no-install-recommends --no-remove install "/tmp/$(basename -- "$deb")"
done

# La identidad y el llavero heredado ya están instalados: ejecutar ahora
# la migración oficial del Centro de Control (su postinst pudo ir antes).
chroot "$raiz" /usr/bin/python3 -I /usr/lib/aio-debian-gui/extensions/ayusos/aio-run ayusos_archive
grep -Fxq 'URIs: https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/refs/heads/apt-stable-v3/' "$raiz/etc/apt/sources.list.d/ayusos.sources"
grep -Fxq 'Signed-By: /usr/share/keyrings/ayusos-archive.gpg' "$raiz/etc/apt/sources.list.d/ayusos.sources"
curl -fsSL --retry 3 https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/refs/heads/apt-stable-v3/InRelease -o "$trabajo/ayusos-InRelease"
gpgv --keyring "$raiz/usr/share/keyrings/ayusos-archive.gpg" "$trabajo/ayusos-InRelease"

echo 'Retirando las aplicaciones descartadas sin tocar el núcleo de GNOME...'
mapfile -t paquetes_a_retirar < <(
    for paquete in "${meta_paquetes[@]}" "${paquetes_omitidos[@]}"; do
        estado=$(dpkg-query --admindir="$raiz/var/lib/dpkg" -W -f='${db:Status-Status}' "$paquete" 2>/dev/null || true)
        if [[ "$estado" == installed ]]; then
            printf '%s\n' "$paquete"
        fi
    done | sort -u
)
if ((${#paquetes_a_retirar[@]} > 0)); then
    chroot "$raiz" apt-get "${opciones_apt[@]}" -s -o APT::Get::Show-Versions=false purge "${paquetes_a_retirar[@]}" |
        awk '$1 == "Purg" || $1 == "Remv" { print $1, $2 }' > "$trabajo/apt-purga"
    if ! awk -v protegidos="${paquetes_protegidos[*]}" '
        BEGIN {
            n = split(protegidos, lista, /[[:space:]]+/)
            for (i = 1; i <= n; i++) protegido[lista[i]] = 1
        }
        $1 == "Purg" || $1 == "Remv" {
            paquete = $2
            sub(/:.*/, "", paquete)
            if (paquete in protegido) {
                print "La retirada propuesta afecta a un componente protegido: " paquete > "/dev/stderr"
                fallo = 1
            }
        }
        END { exit fallo }
    ' "$trabajo/apt-purga"; then
        echo 'La selección de aplicaciones no es segura para esta base de Debian; se aborta.' >&2
        exit 1
    fi
    DEBIAN_FRONTEND=noninteractive chroot "$raiz" apt-get "${opciones_apt[@]}" -y --no-install-recommends purge "${paquetes_a_retirar[@]}"
fi
chroot "$raiz" apt-get "${opciones_apt[@]}" check
chroot "$raiz" apt-get clean
find "$raiz/var/cache/apt/archives" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +

echo 'Aplicando la configuración final del escritorio y del instalador...'
chroot "$raiz" /bin/sh -s < "$repositorio/config/hooks/live/0900-ayusos.hook.chroot"
chroot "$raiz" dconf compile /tmp/gdm-dconf.test /usr/share/gdm/dconf
rm -f -- "$raiz/tmp/gdm-dconf.test"

# Install the exact signed public 2.5 packages after the previous live setup.
echo 'Obteniendo paquetes 2.5 de APT estable firmado, sin alterar repositorios...'
apt_ayusos=(-o Dir::Etc::sourcelist=/etc/apt/sources.list.d/ayusos.sources -o Dir::Etc::sourceparts=- -o Acquire::AllowInsecureRepositories=false -o APT::Get::AllowUnauthenticated=false)
chroot "$raiz" apt-get "${apt_ayusos[@]}" -o APT::Get::List-Cleanup=false -o APT::Update::Error-Mode=any update
chroot "$raiz" /bin/sh -ec 'cd /tmp; apt-get "$@" download ayusos-release=2.5.0 ayusos-post-update-health=0.1.0' sh "${apt_ayusos[@]}"
printf '%s  %s\n' \
    2a36f9585c48357f3b98843694f6abde1876f56597ce2fc1a26e48f455bf585d "$raiz/tmp/ayusos-release_2.5.0_all.deb" \
    2fc0dcea0f3c93d5b136572d9832adc6896a1bc6f924c0871c25b21cb79bdb12 "$raiz/tmp/ayusos-post-update-health_0.1.0_all.deb" | sha256sum --check --strict
chroot "$raiz" apt-get "${opciones_apt[@]}" -s --no-install-recommends --no-remove install /tmp/ayusos-release_2.5.0_all.deb /tmp/ayusos-post-update-health_0.1.0_all.deb | tee "$trabajo/apt-25-plan"
if grep -Eq '^Remv ' "$trabajo/apt-25-plan"; then exit 1; fi
DEBIAN_FRONTEND=noninteractive chroot "$raiz" apt-get "${opciones_apt[@]}" -y --no-install-recommends --no-remove install /tmp/ayusos-release_2.5.0_all.deb /tmp/ayusos-post-update-health_0.1.0_all.deb
chroot "$raiz" apt-get "${opciones_apt[@]}" check
chroot "$raiz" apt-get clean
find "$raiz/var/cache/apt/archives" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
[[ "$(chroot "$raiz" dpkg-query -W -f='${Version}' ayusos-release)" == 2.5.0 ]]
[[ "$(chroot "$raiz" dpkg-query -W -f='${Version}' ayusos-post-update-health)" == 0.1.0 ]]
# No pending transaction from the disposable build may leak into the final image.
rm -f -- "$raiz/var/lib/ayusos-health/pending.json" "$raiz/var/lib/ayusos-health/result.json"
test -s "$raiz/usr/share/ayusos/fastfetch/config-2.5.jsonc"
cmp -s "$raiz/etc/xdg/fastfetch/config.jsonc" "$raiz/usr/share/ayusos/fastfetch/config-2.5.jsonc"
test -s "$raiz/etc/dconf/db/local.d/90-ayusos-animation-speed"
test -L "$raiz/etc/systemd/system/timers.target.wants/ayusos-post-update-health.timer"
chroot "$raiz" dconf update
echo 'SIGNED_25_EXACT_INSTALL_PASS'


# No basta con comprobar que los paquetes están instalados: verificar la
# aplicación como un usuario sin privilegios, con perfil temporal y datos
# sintéticos. El paquete ayusos-release repara solo el hash afectado por 2.0.
echo 'Comprobando el registro y arranque real de LibreOffice...'
chroot "$raiz" cmp -s /usr/lib/libreoffice/share/.registry/main.xcd /etc/libreoffice/registry/main.xcd
lo_dir=$(mktemp -d "$raiz/tmp/ayusos-lo.XXXXXX")
lo_inside=/tmp/$(basename -- "$lo_dir")
install -d -m700 -o 65534 -g 65534 "$lo_dir/runtime"
printf 'Prueba de Writer\n' > "$lo_dir/prueba.txt"
printf 'uno,dos\n1,2\n' > "$lo_dir/tabla.csv"
chown -R 65534:65534 "$lo_dir"
lo_prueba() {
    timeout 90 chroot --userspec=65534:65534 "$raiz" /usr/bin/env HOME="$lo_inside" XDG_RUNTIME_DIR="$lo_inside/runtime" LANG=es_ES.UTF-8 LC_ALL=es_ES.UTF-8 /usr/bin/libreoffice "-env:UserInstallation=file://$lo_inside/profile" "$@"
}
lo_prueba --headless --version
lo_prueba --headless --convert-to pdf --outdir "$lo_inside" "$lo_inside/prueba.txt"
lo_prueba --headless --convert-to xlsx --outdir "$lo_inside" "$lo_inside/tabla.csv"
test -s "$lo_dir/prueba.pdf"
test -s "$lo_dir/tabla.xlsx"
head -c5 "$lo_dir/prueba.pdf" | grep -aFxq '%PDF-'
echo 'LIBREOFFICE_WRITER_CALC_SMOKE_PASS'
rm -rf -- "$lo_dir"

echo 'Generando el initramfs Live con el tema de arranque de AyusOS...'
chroot "$raiz" plymouth-set-default-theme ayusos
# El metapaquete firmado linux-image-amd64 determina el kernel vigente.
kernel_paquete=$(dpkg-query --admindir="$raiz/var/lib/dpkg" -W -f='${Depends}' linux-image-amd64 | grep -oE 'linux-image-[0-9][A-Za-z0-9.+~:-]*-amd64' | head -n1)
kernel=${kernel_paquete#linux-image-}
[[ -n "$kernel" && -f "$raiz/boot/vmlinuz-$kernel" && -d "$raiz/lib/modules/$kernel" ]]
[[ "$(dpkg-query --admindir="$raiz/var/lib/dpkg" -W -f='${db:Status-Status}' "$kernel_paquete")" == installed ]]
cp -- "$raiz/boot/vmlinuz-$kernel" "$trabajo/vmlinuz"
echo "KERNEL_BASE=$kernel_base KERNEL_LIVE=$kernel"
# live-tools omite update-initramfs si el anfitrión también es una sesión Live.
chroot "$raiz" mkinitramfs -o /tmp/ayusos-initrd.img "$kernel"
mv -- "$raiz/tmp/ayusos-initrd.img" "$raiz/boot/initrd.img-$kernel"
cp -- "$raiz/boot/initrd.img-$kernel" "$trabajo/initrd.img"
lsinitramfs "$trabajo/initrd.img" > "$trabajo/initrd.files"
for ruta in ayusos.plymouth ayusos.script ayusos.png; do
    grep -Fxq "usr/share/plymouth/themes/ayusos/$ruta" "$trabajo/initrd.files"
done
grep -Eq '(^|/)plymouth/script\.so$' "$trabajo/initrd.files"

# Estado temporal que no debe formar parte de la imagen.
rm -f -- "$raiz/etc/apt/sources.list.d/zz-sources.list"
if [[ -f "$trabajo/sources.list.original" ]]; then
    mv -- "$trabajo/sources.list.original" "$raiz/etc/apt/sources.list"
fi
find "$raiz/var/lib/apt/lists" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
find "$raiz/tmp" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
: > "$raiz/etc/resolv.conf"
: > "$raiz/etc/hosts"
: > "$raiz/etc/machine-id"
rm -f -- "$raiz/var/lib/dbus/machine-id"
if "$policy_creada"; then
    rm -f -- "$raiz/usr/sbin/policy-rc.d"
    policy_creada=false
fi

for ((i=${#montajes[@]}-1; i>=0; i--)); do
    umount -- "${montajes[i]}"
done
montajes=()

echo 'Validando los paquetes y archivos críticos...'
for paquete in base-files gnome-shell gdm3 network-manager live-boot live-config live-config-systemd calamares google-chrome-stable gnome-terminal timeshift util-linux-extra aio-debian-gui ayusos-control-center ayusos-branding ayusos-release; do
    [[ "$(dpkg-query --admindir="$raiz/var/lib/dpkg" -W -f='${db:Status-Status}' "$paquete" 2>/dev/null)" == installed ]] || {
        echo "Falta el paquete obligatorio: $paquete" >&2
        exit 1
    }
done
for paquete in aio-debian-gui ayusos-control-center; do
    case "$paquete" in
        aio-debian-gui) version_esperada=$version_aio_deb ;;
        ayusos-control-center) version_esperada=2.0.3 ;;
    esac
    version_instalada=$(dpkg-query --admindir="$raiz/var/lib/dpkg" -W -f='${Version}' "$paquete")
    if [[ "$version_instalada" != "$version_esperada" ]]; then
        printf 'La imagen contiene %s %s y se esperaba %s.\n' \
            "$paquete" "$version_instalada" "$version_esperada" >&2
        exit 1
    fi
done
if dpkg-query --admindir="$raiz/var/lib/dpkg" -W -f='${db:Status-Status}\n' kitty 2>/dev/null | grep -qx installed; then
    echo 'Kitty sigue instalado en la imagen.' >&2
    exit 1
fi
for paquete in "${paquetes_protegidos[@]}"; do
    [[ "$(dpkg-query --admindir="$raiz/var/lib/dpkg" -W -f='${db:Status-Status}' "$paquete" 2>/dev/null)" == installed ]] || {
        echo "La limpieza ha retirado un componente protegido: $paquete" >&2
        exit 1
    }
done
for archivo in "${archivos_protegidos[@]}"; do
    [[ -s "$raiz/$archivo" ]] || {
        echo "La limpieza ha retirado un archivo protegido: $archivo" >&2
        exit 1
    }
done
[[ -x "$raiz/usr/bin/grub-btrfsd" ]]
[[ -x "$raiz/etc/grub.d/41_snapshots-btrfs" ]]
for paquete in "${meta_paquetes[@]}" "${paquetes_omitidos[@]}"; do
    if [[ "$(dpkg-query --admindir="$raiz/var/lib/dpkg" -W -f='${db:Status-Status}' "$paquete" 2>/dev/null || true)" == installed ]]; then
        echo "La aplicación descartada sigue instalada: $paquete" >&2
        exit 1
    fi
done
for archivo in \
    org.gnome.Contacts.desktop \
    org.gnome.Weather.desktop \
    org.gnome.clocks.desktop \
    org.gnome.Maps.desktop \
    org.gnome.Music.desktop \
    org.gnome.Totem.desktop \
    org.gnome.Tour.desktop \
    yelp.desktop \
    org.gnome.Evince.desktop \
    org.gnome.Papers.desktop \
    org.gnome.Shotwell.desktop \
    org.gnome.Software.desktop \
    org.gnome.Logs.desktop \
    org.freedesktop.MalcontentControl.desktop \
    setup-mozc.desktop \
    ibus-setup-mozc-jp.desktop \
    org.gnome.Evolution.desktop \
    firefox-esr.desktop; do
    [[ ! -e "$raiz/usr/share/applications/$archivo" ]] || {
        echo "Sigue presente el lanzador descartado: $archivo" >&2
        exit 1
    }
done
if [ -e "$raiz/usr/share/applications/ayusos-actualizar.desktop" ]; then
    echo 'El lanzador Actualizar AyusOS es redundante con el Centro de Control y no debe estar instalado.' >&2
    exit 1
fi
grep -Fxq 'Icon=ayusos-instalar' "$raiz/usr/share/applications/ayusos-instalar.desktop"
if grep -Fq 'org.gnome.Papers.desktop' "$raiz/usr/share/applications/mimeapps.list"; then
    echo 'La asociación de PDF todavía apunta a una aplicación retirada.' >&2
    exit 1
fi
[[ -L "$raiz/etc/os-release" && $(readlink "$raiz/etc/os-release") == ayusos-release ]]
[[ -s "$raiz/etc/os-release.debian" ]]
dpkg-divert --admindir="$raiz/var/lib/dpkg" --listpackage /etc/os-release | grep -qx ayusos-release
grep -Fxq "AYUSOS_VERSION=\"$version\"" "$raiz/etc/ayusos-release"
test -x "$raiz/usr/sbin/hwclock"
grep -Fq "version: \"$version\"" "$raiz/etc/calamares/branding/ayusos/branding.desc"
grep -Fq 'picture-uri-dark=' "$raiz/etc/dconf/db/local.d/10-ayusos-branding"
grep -Fq 'ayusos-oscuro.jpg' "$raiz/etc/dconf/db/local.d/10-ayusos-branding"
grep -Fq 'org.gnome.Terminal.desktop' "$raiz/etc/dconf/db/local.d/20-ayusos-extensions"
grep -Fq "'ayusos-instalar.desktop'" "$raiz/etc/dconf/db/local.d/20-ayusos-extensions" || {
    echo 'El dock de la sesion Live no incluye el lanzador del instalador.' >&2
    exit 1
}
if grep -Fq 'kitty.desktop' "$raiz/etc/dconf/db/local.d/20-ayusos-extensions"; then
    echo 'La configuración del escritorio todavía apunta a Kitty.' >&2
    exit 1
fi
for archivo in \
    "$raiz/usr/share/backgrounds/ayusos/ayusos-claro.jpg" \
    "$raiz/usr/share/backgrounds/ayusos/ayusos-oscuro.jpg" \
    "$raiz/usr/share/backgrounds/ayusos/ayusos-pliegues-claro.jpg" \
    "$raiz/usr/share/backgrounds/ayusos/ayusos-pliegues-oscuro.jpg" \
    "$raiz/usr/share/gnome-background-properties/ayusos-pliegues.xml" \
    "$raiz/usr/share/applications/aio-debian-gui.desktop" \
    "$raiz/usr/share/applications/org.gnome.Terminal.desktop" \
    "$raiz/usr/share/applications/ayusos-instalar.desktop" \
    "$raiz/usr/share/icons/hicolor/scalable/apps/ayusos-instalar.svg" \
    "$raiz/usr/share/gdm/dconf/99-zz-ayusos-accent" \
    "$raiz/usr/share/keyrings/ayusos-archive.gpg" \
    "$raiz/etc/apt/sources.list.d/ayusos.sources" \
    "$raiz/usr/lib/calamares/modules/ayusos-aio-setup/module.desc" \
    "$raiz/usr/lib/calamares/modules/ayusos-aio-setup/main.py" \
    "$raiz/etc/calamares/modules/ayusos-aio-setup.conf" \
    "$raiz/etc/calamares/modules/finished.conf" \
    "$raiz/etc/live/tools/90-ayusos-installer.conf" \
    "$raiz/etc/systemd/system/ayusos-onboarding.service" \
    "$raiz/etc/gdm3/conf.d/99-ayusos-onboarding.conf" \
    "$raiz/usr/lib/aio-debian-gui/extensions/ayusos/ayusos-recovery" \
    "$raiz/usr/share/polkit-1/actions/es.aiodebian.gui.recovery.policy" \
    "$raiz/usr/local/libexec/ayusos-recovery-session" \
    "$raiz/etc/xdg/autostart/ayusos-recovery.desktop"; do
    [[ -s "$archivo" ]] || {
        echo "Falta el archivo obligatorio: $archivo" >&2
        exit 1
    }
done
[[ -x "$raiz/usr/lib/ayusos/actualizar-terminal" ]]
[[ -x "$raiz/usr/local/libexec/ayusos-finalizar-instalacion" ]]
[[ -x "$raiz/usr/local/libexec/ayusos-reiniciar-instalador" ]]
[[ -x "$raiz/usr/bin/ayusos-onboarding-graphical" ]]
[[ -x "$raiz/usr/lib/aio-debian-gui/extensions/ayusos/ayusos-recovery" ]]
[[ -x "$raiz/usr/local/libexec/ayusos-recovery-session" ]]
[[ -L "$raiz/etc/systemd/system/graphical.target.wants/ayusos-onboarding.service" ]]
[[ -L "$raiz/etc/systemd/system/graphical.target.wants/ayusos-aio-inicial.service" ]]

dpkg-query --admindir="$raiz/var/lib/dpkg" -W -f='${db:Status-Status}\t${binary:Package}\t${Version}\n' |
    awk -F '\t' '$1 == "installed" { print $2 "\t" $3 }' > "$trabajo/filesystem.packages"

if awk '$1 ~ /(^|-)mozc($|[-:])/ { print; encontrado=1 } END { exit !encontrado }' "$trabajo/filesystem.packages"; then
    echo 'La ISO todavía contiene paquetes de Mozc.' >&2
    exit 1
fi

echo 'Creando el nuevo sistema de archivos SquashFS...'
mksquashfs "$raiz" "$trabajo/filesystem.squashfs" -noappend -comp zstd \
    -Xcompression-level 3 -b 131072 -processors "${WORKERS:-$(nproc)}" -no-progress

echo 'Adaptando el arranque y la identidad de la ISO...'
python3 "$repositorio/remaster/ajustar-arranque.py" \
    "$iso/boot/grub/grub.cfg" \
    "$iso/isolinux/live.cfg" \
    "$iso/isolinux/menu.cfg" \
    "$iso/boot/grub/live-theme/theme.txt"
grep -q 'menuentry "AyusOS Recovery"' "$iso/boot/grub/grub.cfg"
grep -q 'ayusos-recovery' "$iso/boot/grub/grub.cfg"
grep -q '^label ayusos-recovery' "$iso/isolinux/live.cfg"
grep -q 'ayusos-recovery' "$iso/isolinux/live.cfg"
if [[ "$kernel_base" != "$kernel" ]]; then
    python3 - "$kernel_base" "$kernel" "$iso/boot/grub/grub.cfg" "$iso/isolinux/live.cfg" <<'PY'
import sys
from pathlib import Path
old, new = (v.encode() for v in sys.argv[1:3])
for file in sys.argv[3:]:
    p = Path(file)
    p.write_bytes(p.read_bytes().replace(old, new))
PY
    for manifiesto in "$trabajo/sha256sum.txt" "$trabajo/md5sum.txt"; do
        awk -v kernel="$kernel_base" '$2 != "./live/vmlinuz-" kernel && $2 != "./live/initrd.img-" kernel' "$manifiesto" > "$manifiesto.new"
        mv -- "$manifiesto.new" "$manifiesto"
    done
fi
cp -- "$repositorio/config/includes.binary/boot/grub/splash.png" "$iso/boot/grub/splash.png"
cp -- "$repositorio/config/includes.binary/isolinux/splash.png" "$iso/isolinux/splash.png"
printf 'AyusOS Linux %s (base Debian Live GNOME)\n' "$version" > "$iso/.disk/info"
printf 'Remastered from official Debian Live GNOME ISO\nBase: %s\nBase SHA-256: %s\nAyusOS version: %s\nAiO version: %s\nLive kernel: %s\n' "$nombre_base" "$hash_base" "$version" "$version_aio" "$kernel" > "$iso/.disk/generator"

actualizar_suma() {
    local manifiesto=$1 archivo=$2 ruta_iso=$3 algoritmo=$4 hash
    hash=$("$algoritmo"sum -- "$archivo" | awk '{print $1 }')
    awk -v ruta="./$ruta_iso" -v hash="$hash" '
        $2 == ruta { print hash "  " $2; encontrado=1; next }
        { print }
        END { if (!encontrado) print hash "  " ruta }
    ' "$manifiesto" > "$manifiesto.new"
    mv -- "$manifiesto.new" "$manifiesto"
}

modificados=(
    'live/filesystem.squashfs'
    'live/filesystem.packages'
    'live/vmlinuz'
    "live/vmlinuz-$kernel"
    'live/initrd.img'
    "live/initrd.img-$kernel"
    'boot/grub/grub.cfg'
    'boot/grub/splash.png'
    'boot/grub/live-theme/theme.txt'
    'isolinux/live.cfg'
    'isolinux/menu.cfg'
    'isolinux/splash.png'
    '.disk/info'
    '.disk/generator'
)
for ruta in "${modificados[@]}"; do
    case "$ruta" in
        live/filesystem.squashfs) archivo=$trabajo/filesystem.squashfs ;;
        live/filesystem.packages) archivo=$trabajo/filesystem.packages ;;
        live/vmlinuz|live/vmlinuz-"$kernel") archivo=$trabajo/vmlinuz ;;
        live/initrd.img|live/initrd.img-"$kernel") archivo=$trabajo/initrd.img ;;
        *) archivo=$iso/$ruta ;;
    esac
    actualizar_suma "$trabajo/sha256sum.txt" "$archivo" "$ruta" sha256
    actualizar_suma "$trabajo/md5sum.txt" "$archivo" "$ruta" md5
done

echo 'Reconstruyendo la ISO híbrida...'
eliminar_kernel=()
if [[ "$kernel_base" != "$kernel" ]]; then
    eliminar_kernel=(-rm "/live/vmlinuz-$kernel_base" "/live/initrd.img-$kernel_base" --)
fi
xorriso -indev "$base" -outdev "$trabajo/resultado.iso" \
    -volid "AYUSOS_${version//./}" \
    "${eliminar_kernel[@]}" \
    -map "$trabajo/vmlinuz" /live/vmlinuz \
    -map "$trabajo/vmlinuz" "/live/vmlinuz-$kernel" \
    -map "$trabajo/filesystem.squashfs" /live/filesystem.squashfs \
    -map "$trabajo/filesystem.packages" /live/filesystem.packages \
    -map "$trabajo/initrd.img" /live/initrd.img \
    -map "$trabajo/initrd.img" "/live/initrd.img-$kernel" \
    -map "$trabajo/sha256sum.txt" /sha256sum.txt \
    -map "$trabajo/md5sum.txt" /md5sum.txt \
    -map "$iso/boot/grub/grub.cfg" /boot/grub/grub.cfg \
    -map "$iso/boot/grub/splash.png" /boot/grub/splash.png \
    -map "$iso/boot/grub/live-theme/theme.txt" /boot/grub/live-theme/theme.txt \
    -map "$iso/isolinux/live.cfg" /isolinux/live.cfg \
    -map "$iso/isolinux/menu.cfg" /isolinux/menu.cfg \
    -map "$iso/isolinux/splash.png" /isolinux/splash.png \
    -map "$iso/.disk/info" /.disk/info \
    -map "$iso/.disk/generator" /.disk/generator \
    -boot_image any replay

xorriso -osirrox on -indev "$trabajo/resultado.iso" -extract /sha256sum.txt "$trabajo/sha256sum.final"
xorriso -osirrox on -indev "$trabajo/resultado.iso" -extract /md5sum.txt "$trabajo/md5sum.final"
cmp -- "$trabajo/sha256sum.txt" "$trabajo/sha256sum.final"
cmp -- "$trabajo/md5sum.txt" "$trabajo/md5sum.final"
xorriso -osirrox on -indev "$trabajo/resultado.iso" \
    -extract /live/vmlinuz "$trabajo/vmlinuz.final" \
    -extract /live/initrd.img "$trabajo/initrd.final"
cmp -- "$trabajo/vmlinuz" "$trabajo/vmlinuz.final"
cmp -- "$trabajo/initrd.img" "$trabajo/initrd.final"
xorriso -indev "$trabajo/resultado.iso" -report_el_torito plain

mv -- "$trabajo/resultado.iso" "$salida"
cd -- "$(dirname "$salida")"
sha256sum -- "$(basename "$salida")" > "$salida.sha256"
if [[ -n ${SUDO_UID:-} && -n ${SUDO_GID:-} ]]; then
    chown "$SUDO_UID:$SUDO_GID" -- "$salida" "$salida.sha256"
else
    propietario=$(stat -c '%u:%g' -- "$repositorio")
    if [[ "$propietario" != 0:0 ]]; then
        chown "$propietario" -- "$salida" "$salida.sha256"
    fi
fi
printf '\nISO creada: %s\nSHA-256: %s\n' "$salida" "$(awk '{print $1}' "$salida.sha256")"
