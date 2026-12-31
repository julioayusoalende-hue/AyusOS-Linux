#!/bin/bash
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; version 2 of the License.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.

error_function() {
    if [[ -p $logpipe ]]; then
        rm "$logpipe"
    fi
    # first exit all subshells, then print the error
    if (( ! BASH_SUBSHELL )); then
        error "A failure occurred in %s()." "$1"
        plain "Aborting..."
    fi
    umount_fs
    umount_img
    exit 2
}

run_safe() {
    local restoretrap func="$1"
    set -e
    set -E
    restoretrap=$(trap -p ERR)
    trap 'error_function $func' ERR

    if ${verbose}; then
        run_log "$func"
    else
        "$func"
    fi

    eval $restoretrap
    set +E
    set +e
}

check_umount() {
    if mountpoint -q "$1"; then
        umount -l "$1"
    fi
}

trap_exit() {
    local sig=$1; shift
    error "$@"
    umount_fs
    trap -- "$sig"
    kill "-$sig" "$$"
}

generate_motd() {
    cat << 'EOF' > ${src_dir}/archiso/airootfs/etc/motd
This ISO is based on ArchLinux ISO modified to provide Installation Environment for [38;2;25;181;121mCachyOS[0m.
https://cachyos.org

CachyOS Archiso Sources:
https://github.com/cachyos/cachyos-live-iso

ArchLinux ISO Source:
https://gitlab.archlinux.org/archlinux/archiso

Calamares is used as GUI installer:
https://github.com/calamares/calamares

Live environment will start now and let you install [38;2;25;181;121mCachyOS[0m to disk.

Getting help at the forum: https://discuss.cachyos.org

Welcome to your [38;2;25;181;121mCachyOS[0m!

[41m [41m [41m [40m [44m [40m [41m [46m [45m [41m [46m [43m [41m [44m [45m [40m [44m [40m [41m [44m [41m [41m [46m [42m [41m [44m [43m [41m [45m [40m [40m [44m [40m [41m [44m [42m [41m [46m [44m [41m [46m [47m [0m
EOF
}

fetch_cachyos_mirrorlist() {
    mkdir -p ${src_dir}/archiso/airootfs/etc/pacman.d
    local _mirrorlist_url="https://github.com/CachyOS/CachyOS-PKGBUILDS/raw/master/cachyos-mirrorlist/cachyos-mirrorlist"

    curl -sSL "${_mirrorlist_url}" > ${src_dir}/archiso/airootfs/etc/pacman.d/cachyos-mirrorlist
}

change_grub_version() {
    local _version="$1"
    sed -i "s/CACHYOS_VERSION=\".*\"/CACHYOS_VERSION=\"${_version}\"/" ${src_dir}/archiso/grub/grub.cfg
}

generate_environment() {
    local _profile="$1"
    if [ "$_profile" == "desktop" ]; then
        cat << 'EOF' > ${src_dir}/archiso/airootfs/etc/environment
ZPOOL_VDEV_NAME_PATH=1
EOF
    fi
}

generate_version_tag() {
    local _profile="$1"
    local _version="$2"
    if [ "$_profile" == "desktop" ]; then
        echo "${_version}" > ${src_dir}/archiso/airootfs/etc/version-tag
    fi
}

generate_edition_tag() {
    local _edition="$1"
    echo "${_edition}" > ${src_dir}/archiso/airootfs/etc/edition-tag
}

modify_mkarchiso() {
    local _is_hack_applied="$(grep -q 'archlinux-keyring-wkd-sync.timer' /usr/bin/mkarchiso; echo $?)"
    if [ $_is_hack_applied -ne 0 ]; then
        msg "Patching mkarchiso with disabled arch keyrings timer..."

        sudo sed 's/_run_once _make_customize_airootfs/_run_once _make_customize_airootfs\n\trm -f "${pacstrap_dir}\/usr\/lib\/systemd\/system\/timers.target.wants\/archlinux-keyring-wkd-sync.timer"\n/' -i /usr/bin/mkarchiso
    else
        msg "mkarchiso is already patched!"
    fi
    # Archiso appends IMAGE_ID and IMAGE_VERSION in _make_version. Validate the
    # packed root after customization, before the costly filesystem/image step.
    if ! grep -Fq 'AYUSOS_IDENTITY_VERIFY' /usr/bin/mkarchiso; then
        [[ $(grep -cE '^\s*_run_once _make_customize_airootfs[[:space:]]*$' /usr/bin/mkarchiso) == 1 ]] || die "No se encontró el punto de verificación previo al empaquetado"
        sudo sed -i '/^[[:space:]]*_run_once _make_customize_airootfs[[:space:]]*$/a\
\tbash "$AYUSOS_IDENTITY_VERIFY" "$AYUSOS_RELEASE_TEMPLATE" "${pacstrap_dir}/etc/os-release" "$iso_name" "$iso_version" && test ! -e "${pacstrap_dir}/etc/ayusos-testing" && grep -Fxq stable "${pacstrap_dir}/etc/ayusos-iso-channel" || exit 1' /usr/bin/mkarchiso
    fi
    grep -Fq 'AYUSOS_IDENTITY_VERIFY' /usr/bin/mkarchiso || die "No se activó la comprobación de identidad"
}

prepare_profile(){
    profile=$1

    info "Profile: [%s]" "${profile}"

    local _iso_version="$(date -u --date="@$SOURCE_DATE_EPOCH" +%y%m%d)"
    change_grub_version "${_iso_version}"

    # Fetch up-to-date version of CachyOS repo mirrorlist
    fetch_cachyos_mirrorlist

    # mask cachyos-rate-mirrors timer
    ln -sf /dev/null ${src_dir}/archiso/airootfs/etc/systemd/system/cachyos-rate-mirrors.timer

    generate_motd

    rm -f ${src_dir}/archiso/airootfs/etc/systemd/system/display-manager.service
    if [ "$profile" == "desktop" ]; then
        cp ${src_dir}/archiso/packages_desktop.x86_64 ${src_dir}/archiso/packages.x86_64
        ln -sf /usr/lib/systemd/system/plasmalogin.service ${src_dir}/archiso/airootfs/etc/systemd/system/display-manager.service
    else
        die "Unknown profile: [%s]" "${profile}"
    fi

    generate_environment "${profile}"

    # Write out version to be able to check ISO version
    generate_version_tag "${profile}" "${_iso_version}"

    # Write out edition to be able to check ISO edition
    generate_edition_tag "${profile}"

    iso_file=$(gen_iso_fn).iso
}

run_build() {
    local -x SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(date +%s)}"
    prepare_profile "$1"
    local _profile="$1"

    msg "Prepare [work: ${work_dir}, out: ${outFolder}]"

    if $verbose; then
        msg2 "Making mkarchiso verbose"
        sudo sed -i 's/quiet="y"/quiet="n"/g' /usr/bin/mkarchiso
    fi

    if $clean_first; then
        msg2 "Deleting the build folder if one exists - takes some time"
        umount_fs
        [ -d ${work_dir} ] && sudo rm -rf ${work_dir}
    fi

    msg2 "Copying the Archiso folder to build work"
    mkdir -p ${work_dir}
    cp -r archiso ${work_dir}/archiso

    msg "Start [Build ISO]"

    # insert removal of archlinux keyrings timer on the ISO before pack
    modify_mkarchiso

    [ -d "$outFolder/$_profile" ] || mkdir -p "$outFolder/$_profile"
    local live_root="${work_dir}/archiso/airootfs"
    [[ ${AYUSOS_MANAGED_REPOSITORY:-} == true ]] || die "Se requiere un entorno de compilación aislado con AYUSOS_MANAGED_REPOSITORY=true"
    local iso_channel="${AYUSOS_ISO_CHANNEL:-testing}"
    [[ "$iso_channel" == stable ]] || die "Se requiere selección explícita del canal stable"
    # Spanish Qt catalog, pinned to the reviewed upstream translation.
    local ts="$work_dir/calamares_es.ts"
    curl -fsSL --retry 3 https://raw.githubusercontent.com/calamares/calamares/95aa33fd2f0ea6f081fe604fb84eb829fc806d86/lang/calamares_es.ts -o "$ts" || die "No se pudo obtener el catálogo español"
    echo "29e899ab3a7fc4aaca45c051689db5133aa5ecac8d5b16a6a94fc8759f66a1ec  $ts" | sha256sum -c - || die "Catálogo español inválido"
    sed -i 's|<translation>%Regresar</translation>|<translation>← \&amp;Regresar</translation>|' "$ts"
    grep -Fq '← &amp;Regresar' "$ts" || die "Falta la flecha de Regresar"
    mkdir -p "$live_root/usr/share/calamares/lang"
    /usr/lib/qt6/bin/lrelease "$ts" -qm "$live_root/usr/share/calamares/lang/calamares_es.qm" || die "Error de traducción"
    case "$iso_channel" in
        stable|testing) printf '%s\n' "$iso_channel" > "$live_root/etc/ayusos-iso-channel" ;;
        *) die "Canal de ISO de AyusOS inválido: %s" "$iso_channel" ;;
    esac

    cat "$live_root/usr/local/share/ayusos/default-apps.list" >> "${work_dir}/archiso/packages.x86_64"
    local registry="$src_dir/branding/packages"
    install -Dm644 -t "$live_root/usr/share/ayusos/repository" \
        "$registry"/{enable-repository.sh,ayusos.asc,ayusos.conf}
    sudo bash "$registry/enable-repository.sh" "$registry/ayusos.asc" "$registry/ayusos.conf" "$live_root"
    grep -Fxq 'Include = /etc/pacman.d/ayusos.conf' "$live_root/etc/pacman.conf" \
        || die "El repositorio de AyusOS no está habilitado en el live"
    sudo bash "$registry/enable-repository.sh"
    sed -i '/^\[cachyos\]$/iInclude = /etc/pacman.d/ayusos.conf\n' \
        "$live_root/etc/pacman-more.conf" "${work_dir}/archiso/pacman.conf"
    sed -i -E '/^(cachyos-hello|cachyos-packageinstaller|cachy-update|cachyos-kernel-manager|scx-manager)$/d' \
        "${work_dir}/archiso/packages.x86_64"
    printf '%s\n' ayusos-apps ayusos-branding limine-editor limine-snapper-sync ayusos-control-center ayusos-icons qt5-wayland python-yaml kdialog >> "${work_dir}/archiso/packages.x86_64"
    # The official CachyOS Next installer is ABI-compatible with current
    # Boost and KPMcore. Keep Arch/Cachy signing policy intact: no local
    # unsigned repository or old libraries. It is present only in Live.
    [[ -s ${AYUSOS_VERIFIED_INSTALLER_LOCK:-/nonexistent} ]] || die "Falta validar el instalador firmado"
    install -Dm644 "$AYUSOS_VERIFIED_INSTALLER_LOCK" "$live_root/usr/local/share/ayusos/installer-lock.tsv"
    if [[ -n ${AYUSOS_PINNED_REPOSITORY_CONF:-} ]]; then
        [[ -s "$AYUSOS_PINNED_REPOSITORY_CONF" ]] || die "Falta repositorio firmado fijado"
        sed -i "s|/etc/pacman.d/ayusos.conf|$AYUSOS_PINNED_REPOSITORY_CONF|" "$work_dir/archiso/pacman.conf"
    else
        die "La ISO candidata requiere paquetes oficiales fijados"
    fi
    sudo bash "$src_dir/branding/offline/build.sh" "$live_root" "$work_dir/archiso/pacman.conf" \
        || die "No se pudo verificar el perfil local de instalación"
    install -Dm644 "$src_dir/branding/offline/ayusos-offline.desktop" "$live_root/usr/share/applications/ayusos-offline.desktop"

    bash "$src_dir/branding/themes/install.sh" "$live_root" || die "No se pudo generar Aurora"
    install -m644 "$live_root/usr/share/grub/themes/AyusOS/aurora.png" "$live_root/usr/share/ayusos/arranque.png" || die "Falta el fondo de Limine"
    bash "$src_dir/tests/themes.sh" "$live_root" live || die "Recursos incompletos de Aurora"
    install -Dm644 /usr/share/grub/unicode.pf2 "$work_dir/archiso/grub/fonts/unicode.pf2" || die "Falta la fuente del menú UEFI"
    grub-script-check "$work_dir/archiso/grub/grub.cfg" || die "Menú GRUB inválido"
    cp -r "$live_root/usr/share/grub/themes/AyusOS" "$work_dir/archiso/grub/" || die "Falta el tema de GRUB"
    install -Dm755 "$registry/ghostty-default" "$live_root/usr/local/bin/ayusos-ghostty-default" || die "Falta el perfil de Ghostty"
    local overlay="$live_root/usr/local/share/ayusos-installed-overlay"
    # Use the exact six-package manifest verified above. Do not regenerate
    # or recompress artwork already shipped in the signed branding package.
    local signed_branding_dir="${AYUSOS_PINNED_PACKAGE_DIR:-}"
    [[ -d "$signed_branding_dir" ]] || die "Falta el paquete Branding firmado"
    local -a signed_branding=("$signed_branding_dir"/ayusos-branding-*.pkg.tar.zst)
    [[ ${#signed_branding[@]} == 1 && -f ${signed_branding[0]} ]] || die "Branding no es único"
    local wp_tmp
    wp_tmp=$(mktemp -d "$work_dir/wallpapers.XXXXXXXX")
    bsdtar -xf "${signed_branding[0]}" -C "$wp_tmp" usr/share/ayusos-profile/usr/local/share/wallpapers
    mkdir -p "$live_root/usr/local/share/wallpapers"
    cp -a "$wp_tmp/usr/share/ayusos-profile/usr/local/share/wallpapers/." "$live_root/usr/local/share/wallpapers/"
    bash "$src_dir/tests/quietud-wallpapers.sh" "$live_root/usr/local/share/wallpapers" || die "Branding firmado incompleto"
    rm -rf -- "$wp_tmp"
    local default_wallpaper="$live_root/usr/local/share/wallpapers/org.ayusos.wallpaper.quietud-de-jade"
    magick "$default_wallpaper/contents/images_dark/3840x2160.png" -resize '1280x720>' -strip \
        "$live_root/usr/share/ayusos/plasma-preview.jpg"
    local tour="$live_root/etc/calamares/branding/ayusos/tour"
    install -Dm644 "$live_root/usr/share/ayusos/plasma-preview.jpg" "$tour/plasma.jpg"
    install -Dm644 -t "$tour" \
        "$live_root/usr/local/share/icons/AyusOS/128x128/apps/"{ayusos-software,ayusos-update,ayusos-bienvenida}.png
    install -Dm644 "$src_dir/branding/limine-branding.conf" \
        "$live_root/usr/share/ayusos/limine-branding.conf"
    (
        cd "$live_root" || exit 1
        mkdir -p "$overlay"
        cp -r --parents \
            etc/pacman.d/hooks/95-ayusos-brand-launchers.hook \
            etc/pacman.d/hooks/zz-ayusos-release.hook \
            etc/xdg/{fastfetch,kdeglobals,mimeapps.list} \
            usr/lib/plasmalogin/plasmalogin.conf.d/90-ayusos.conf usr/share/ghostty/themes/AyusOS \
            etc/skel/.config/ghostty usr/share/ayusos/{plasma-panel.ini,plasma-profile,aurora.png} \
            usr/share/plasma/look-and-feel/org.ayusos.rolling.desktop usr/share/color-schemes/AyusOSRolling.colors \
            usr/lib/firefox/{defaults/pref,distribution/extensions} usr/share/licenses/ayusos-branding/firefox-green.txt \
            usr/lib/libreoffice/share/registry/ayusos-locale.xcd \
            etc/xdg/menus/applications-merged/ayusos-tools.menu \
            usr/share/desktop-directories/ayusos-tools.directory \
            etc/xdg/dolphinrc \
            etc/xdg/kservicemenurc \
            etc/xdg/breezerc \
            etc/xdg/kwinrc \
            etc/xdg/autostart/ayusos-trash-defaults.desktop \
            usr/local/bin/ayusos-trash-defaults \
            usr/local/bin/ayusos-brand-launchers \
            usr/local/bin/ayusos-release \
            usr/local/bin/ayusos-ghostty-default usr/local/bin/ayusos-verify-desktop \
            usr/local/share/ayusos/os-release \
            usr/local/bin/ayusos-app \
            usr/local/bin/ayusos-wallpaper \
            usr/local/share/wallpapers/Next \
            usr/local/share/wallpapers/org.ayusos.wallpaper.quietud-de-jade \
            etc/xdg/autostart/ayusos-wallpaper.desktop \
            usr/share/icons/hicolor/256x256/apps/ayusos.png \
            usr/local/share/icons/hicolor/scalable/apps \
            usr/local/share/icons/AyusOS "$overlay"
        chmod 755 "$overlay/usr/local/bin/"*
    )

    sudo env SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" TZ=UTC AYUSOS_IDENTITY_VERIFY="$src_dir/tests/rolling25/verify-release-identity.sh" AYUSOS_RELEASE_TEMPLATE="$live_root/usr/local/share/ayusos/os-release" mkarchiso -v -w ${work_dir} -o "$outFolder/$_profile" ${work_dir}/archiso/
    local built_root="$work_dir/x86_64/airootfs"
    sudo cmp "$built_root/usr/share/ayusos/arranque.png" "$built_root/usr/share/grub/themes/AyusOS/aurora.png" || die "Los fondos de Limine y GRUB difieren"
    sudo chroot "$built_root" python3 /usr/lib/calamares/modules/ayusosstorage/configure.py --verify || die "Calamares no exige suficiente espacio"
    sudo chroot "$built_root" python3 /usr/lib/calamares/modules/ayusosstorage/partition.py --verify || die "Configuración Limine inesperada"
    sudo chroot "$built_root" /usr/local/lib/ayusos/verify-installer-runtime.sh || die "ABI del instalador no verificada"
    sudo awk '$2 == "mount" {getline; if ($2 == "ayusosstorage") ok=1} END{exit !ok}' "$built_root/etc/calamares/settings.conf" || die "Falta verificar la raíz tras el montaje"
    sudo chroot "$built_root" python3 -B - < "$src_dir/tests/storage.py" || die "Error en la validación del espacio"
    if [[ $iso_channel == stable ]]; then
        sudo grep -Fxq stable "$built_root/etc/ayusos-iso-channel" || die "Canal estable ausente"
        sudo test ! -e "$built_root/etc/ayusos-testing" || die "Marcador TESTING presente"
        sudo grep -Fxq 'VERSION_ID="2.5"' "$built_root/etc/os-release" || die "Falta identidad de versión 2.5"
        sudo bash "$src_dir/tests/rolling25/verify-release-identity.sh" "$live_root/usr/local/share/ayusos/os-release" "$built_root/etc/os-release" ayusos-rolling-2.5 "$(date -u --date="@$SOURCE_DATE_EPOCH" +%Y.%m.%d)" || die "Identidad 2.5 del sistema empaquetado inválida"
        [[ $(sudo chroot "$built_root" /usr/bin/cachyos-hello --ayusos-iso-channel) == stable ]] \
            || die "Bienvenida no reconoce la ISO estable"
        local welcome_owner
        sudo test -x "$built_root/usr/lib/ayusos/protect-profile" || die "Paquete sin protección del perfil"
        sudo test -s "$built_root/usr/local/bin/ayusos-preflight" || die "Falta la comprobación de firmas"
        local mount_job="$built_root/usr/lib/calamares/modules/mount/main.py"
        sudo grep -Fq 'subprocess.check_call(["umount", root_mount_point])' "$mount_job" \
            || die "Falta la corrección del desmontaje Btrfs"
        if sudo grep -Fq 'subprocess.check_call(["umount", "-v", root_mount_point])' "$mount_job"; then
            die "El desmontaje Btrfs todavía usa la salida verbosa"
        fi
        sudo awk '/^- exec:/ {getline; if ($2 == "shellprocess@ayusos_preflight") ok=1} END{exit !ok}' "$built_root/etc/calamares/settings.conf" || die "La verificación debe preceder al particionado"
        g++ -fPIC -std=c++17 "$src_dir/tests/confirm-es.cpp" -o "$work_dir/check-es" $(pkg-config --cflags --libs Qt6Core) || die "No se pudo compilar el control de traducciones"
        "$work_dir/check-es" "$built_root/usr/share/calamares/lang/calamares_es.qm" || die "Botón Regresar incorrecto"
        welcome_owner=$(sudo chroot "$built_root" /usr/bin/pacman -Qoq \
            /usr/bin/cachyos-hello /usr/share/applications/cachyos-hello.desktop | sort -u)
        sudo chroot "$built_root" /usr/bin/pacman -Q ayusos-control-center || die "Falta el Centro de control"
        sudo chroot "$built_root" /usr/bin/env QT_QPA_PLATFORM=offscreen ayusos-control-center --check-launchers || die "Faltan accesos del Centro de control"
        [[ $welcome_owner == ayusos-apps ]] \
            || die "Bienvenida no pertenece al paquete AyusOS en la ISO estable"
        sudo cmp -s -- "$live_root/etc/skel/.config/ghostty/config.ghostty" \
            "$built_root/home/liveuser/.config/ghostty/config.ghostty" \
            || die "Falta la configuración de Ghostty en la cuenta live"
    fi
    local partition_module=/usr/lib/calamares/modules/partition/libcalamares_viewmodule_partition.so
    local partition_libraries
    partition_libraries=$(sudo chroot "$built_root" /usr/bin/ldd "$partition_module") \
        || die "No se pudieron comprobar las bibliotecas de particionado de Calamares"
    [[ "$partition_libraries" != *'not found'* ]] \
        || die "Dependencias de Calamares sin resolver: %s" "$partition_libraries"
    sudo pacman --root "$built_root" -Q limine-editor \
        || die "La ISO no contiene el paquete Limine Editor"
    diff -u \
        <(find "$live_root/usr/local/share/wallpapers" -type f -printf '%P\n' | sort) \
        <(sudo find "$built_root/usr/local/share/wallpapers" -type f -printf '%P\n' | sort) \
        || die "La ISO no contiene exactamente la colección de fondos de AyusOS"
    sudo test ! -e "$built_root/etc/pacman.d/hooks/zzzz98-ayusos-wallpaper.hook" || die "Quedó activo el hook de compilación del fondo"
    sudo cmp "$live_root/usr/local/bin/ayusos-wallpaper" "$built_root/usr/local/bin/ayusos-wallpaper" || die "El selector de fondo de la ISO está desactualizado"
    local spec pair
    for spec in claro:images oscuro:images_dark; do
        sudo cmp -s -- "$src_dir/branding/cumbre-de-jade/${spec%:*}.jpg" \
            "$built_root/usr/local/share/wallpapers/Next/contents/${spec#*:}/3840x2160.jpg" \
            || die "Falta Cumbre de Jade como fondo seleccionable"
    done
    for pair in madrid-gran-via blason-ayuso templario tempestad; do
        for spec in claro:images oscuro:images_dark; do
            sudo cmp -s -- "$src_dir/branding/wallpapers/$pair/${spec%:*}.jpg" \
                "$built_root/usr/local/share/wallpapers/org.ayusos.wallpaper.$pair/contents/${spec#*:}/2560x1440.jpg" \
                || die "Fondo ausente o alterado: %s" "$pair/$spec"
        done
    done
    bash "$src_dir/tests/quietud-wallpapers.sh" "$built_root/usr/local/share/wallpapers" || die "Colección de fondos incompleta"
    g++ -fPIC -std=c++17 "$src_dir/tests/rolling25/qicon-tray.cpp" -o "$work_dir/qicon-tray" $(pkg-config --cflags --libs Qt6Widgets Qt6Gui)
    sudo install -Dm755 "$work_dir/qicon-tray" "$built_root/tmp/qicon-tray"
    sudo chroot "$built_root" env QT_QPA_PLATFORM=offscreen /tmp/qicon-tray || die "Iconos de bandeja incompletos"
    sudo rm -f "$built_root/tmp/qicon-tray"
    local stock_path="file:///usr/local/share/wallpapers/org.ayusos.wallpaper.quietud-de-jade"
    sudo grep -Fxq "Image=$stock_path" "$built_root/home/liveuser/.config/plasma-org.kde.plasma.desktop-appletsrc" || die "Quietud de Jade no es el fondo Live"
    sudo cmp "$built_root/etc/skel/.face" "$built_root/usr/share/ayusos/avatars/default.png" || die "Avatar por defecto ausente"
    local launcher_icon=usr/local/share/icons/AyusOS/128x128/apps/ayusos-inicio.png
    sudo cmp -s -- "$live_root/$launcher_icon" "$built_root/$launcher_icon" \
        || die "La ISO no contiene el icono actualizado del lanzador AyusOS"
    local live_panel="$built_root/home/liveuser/.config/plasma-org.kde.plasma.desktop-appletsrc"
    local launcher desktop_entry
    local -a panel_launchers
    launcher=$(sed -n 's/^Launchers=//p' "$live_root/usr/share/ayusos/plasma-panel.ini")
    sudo grep -Fxq -- "launchers=$launcher" "$live_panel" \
        || die "El panel Live no contiene los accesos directos de AyusOS"
    sudo grep -Fxq 'dateDisplayFormat=BelowTime' "$live_panel" \
        || die "El reloj del panel Live no muestra la fecha debajo de la hora"
    IFS=, read -r -a panel_launchers <<< "$launcher"
    for launcher in "${panel_launchers[@]}"; do
        desktop_entry=${launcher#applications:}
        [[ -f "$built_root/usr/local/share/applications/$desktop_entry" ||
            -f "$built_root/usr/share/applications/$desktop_entry" ]] \
            || die "No existe el lanzador del panel Live: %s" "$desktop_entry"
    done
    local -a default_apps
    mapfile -t default_apps < "$live_root/usr/local/share/ayusos/default-apps.list"
    sudo chroot "$built_root" /usr/bin/pacman -Q "${default_apps[@]}" >/dev/null \
        || die "Faltan aplicaciones predeterminadas en la ISO"
    if sudo chroot "$built_root" /usr/bin/pacman -Qq qbittorrent >/dev/null 2>&1; then
        die "La ISO contiene qBittorrent, retirado de la selección predeterminada"
    fi
    grep -Fxq '# AyusOS: disable the automatic terminal greeting' "$built_root/etc/skel/.config/fish/config.fish" \
        || die "El perfil Fish de la ISO todavía puede ejecutar Fastfetch al iniciarse"
    cmp -- "$live_root/etc/ayusos-iso-channel" "$built_root/etc/ayusos-iso-channel" \
        || die "La ISO no corresponde al canal solicitado"
    local detected_os
    detected_os=$(sudo chroot "$built_root" /usr/bin/fastfetch \
        --config none --logo none --pipe true --structure OS)
    [[ "$detected_os" == 'OS: AyusOS Rolling Release '* ]] || die "Identidad del Live incorrecta: %s" "$detected_os"
    sudo chown $USER $outFolder

    cp ${work_dir}/iso/arch/pkglist.x86_64.txt "$outFolder/$_profile/$(gen_iso_fn).pkgs.txt"
    mv "$outFolder/$_profile/ayusos-rolling-2.5-$(date -u --date="@$SOURCE_DATE_EPOCH" +%Y.%m.%d)-x86_64.iso" "$outFolder/$_profile/${iso_file}"

    msg "Done [Build ISO] ${iso_file}"
    msg "Finished building [%s]" "${_profile}"

    cd "$outFolder/$_profile"
    for f in $(find . -maxdepth 1 -name '*.iso' | cut -d'/' -f2); do
        if [[ ! -e $f.sha256 ]]; then
            create_chksums $f
        elif [[ $f -nt $f.sha256 ]]; then
            create_chksums $f
        else
            info "checksums for [$f] already created"
        fi
        if [[ ! -e $f.sig ]]; then
            sign_with_key $f
        elif [[ $f -nt $f.sig ]]; then
            rm $f.sig
            sign_with_key $f
        else
            info "signature file for [$f] already created"
        fi
    done
    show_elapsed_time "${FUNCNAME}" "${timer_start}"
    if [[ "$build_in_ram" == "true" && "$remove_build_dir" == "false" ]]; then
        msg "!!! Remember to remove $work_dir !!!"
        msg2 "sudo rm -rf $work_dir"
    fi
    if [[ "$remove_build_dir" == "true" ]]; then
        msg "Automatically removing build directory ($work_dir)..."
        umount_fs
        [ -d ${work_dir} ] && sudo rm -rf ${work_dir}
        msg2 "Removed"
    fi
}

gen_iso_fn(){
    local vars=() name
    vars+=("ayusos-rolling")
    [[ -n ${profile} ]] && vars+=("${profile}")

    vars+=("linux")
    vars+=("$(date -u --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%y%m%d)")

    for n in ${vars[@]}; do
        name=${name:-}${name:+-}${n}
    done

    echo $name
}
