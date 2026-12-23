# Sourced by arch-update after the AyusOS Doctor checks.
ayus_log() {
    printf '%s\n' "$*"
    printf '%s %s\n' "$(date -Is)" "$*" >> "$statedir/historial"
}
ayus_snapshots() {
    "${su_cmd}" snapper -c root --csvout --no-headers list --disable-used-space --columns number,type,description 2>/dev/null |
        awk -F, '$1 ~ /^[1-9][0-9]*$/ && ($2=="pre" || $3 ~ /AyusOS · Antes de actualizar/) {if ($1+0>n) n=$1} END{print n+0}'
    return "${PIPESTATUS[0]}"
}
ayus_pre() {
    local cache free
    ayus_versions=$(pacman -Q 2>/dev/null) || ayus_versions=""
    cache=$(pacman-conf CacheDir | head -1)
    free=$(df -Pk -- "${cache:-/var/cache/pacman/pkg}" | awk 'NR==2{print $4}')
    if [[ ! $free =~ ^[0-9]+$ || $free -lt 1048576 ]]; then
        ayus_log 'Comprueba la caché de descargas. Se necesita al menos 1 GiB libre.'
        return 1
    fi
    if [[ -n $packages$aur_packages ]] && command -v snapper >/dev/null && [[ $(findmnt -no FSTYPE --target /) == btrfs ]]; then
        ayus_before=$(ayus_snapshots) || ayus_before=''
    fi
    return 0
}
ayus_finish() {
    local after services current number
    echo
    main_msg 'AyusOS Update · Resumen'
    if [[ -n $error_during_update ]]; then
        ayus_log 'La actualización quedó incompleta. Revisa los mensajes anteriores y vuelve a intentarlo.'
    elif [[ -n $proceed_with_update ]]; then
        ayus_log 'El proceso de actualización ha terminado sin errores.'
        if [[ -n $ayus_versions ]] && current=$(pacman -Q); then
            number=$(awk 'NR==FNR {v[$1]=$2;next} $1 in v && v[$1]!=$2 {n++} END{print n+0}' <(printf '%s\n' "$ayus_versions") <(printf '%s\n' "$current"))
            ayus_log "Paquetes con cambio de versión · $number"
        fi
    fi
    if [[ -n $ayus_before ]]; then
        if after=$(ayus_snapshots) && ((after > ayus_before)); then
            ayus_log "Snapper ha creado la instantánea previa #$after."
        else
            ayus_log 'No se pudo confirmar una nueva instantánea. Consulta las copias en el Centro de Control.'
        fi
    elif [[ -n $proceed_with_update ]]; then
        ayus_log 'Sin verificación de instantánea para esta operación.'
    fi
    if [[ -n $packages_updated && -z $error_during_update ]]; then
        if [[ ${old_packages_num:-3} =~ ^[0-9]+$ ]] && ((old_packages_num > 3)); then
            ayus_log 'Se respeta tu política personalizada de caché.'
        elif "${su_cmd}" /usr/lib/ayusos-control-center/maintenance.py scheduled >/dev/null; then
            ayus_log 'Caché revisada. Se conservan las tres últimas versiones y la instalada.'
        else
            ayus_log 'No se pudo limpiar la caché. Puedes revisarla en el Centro de Control.'
        fi
        if services=$("${su_cmd}" checkservices -F -P -R -L -S 2>/dev/null); then
            if [[ $services == *.service* ]]; then
                ayus_log 'Hay servicios pendientes de reinicio. Guarda tu trabajo y reinicia cuando puedas.'
            fi
        else
            ayus_log 'No se pudo comprobar si hay servicios pendientes de reinicio.'
        fi
    fi
    python3 -I "$libdir/review.py" "$statedir" || ayus_log 'No se pudo revisar la configuración.'
    if [[ -e /run/reboot-required || ! -f /usr/lib/modules/$(uname -r)/vmlinuz ]]; then
        ayus_log 'Reinicio recomendado para completar los cambios. Guarda tu trabajo primero.'
    elif [[ $services != *.service* ]]; then
        ayus_log 'No se detectó un reinicio pendiente del núcleo.'
    fi
}
