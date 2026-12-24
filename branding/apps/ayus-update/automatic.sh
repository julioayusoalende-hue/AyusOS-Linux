# Sourced by arch-update after the AyusOS Doctor checks.
ayus_log() {
    if [[ -f $statedir/historial && $(stat -c %s "$statedir/historial") -ge 262144 ]]; then
        mv -fT "$statedir/historial" "$statedir/historial.1" || return 1
    fi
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
# Only offer disruptive actions in an interactive, successful update session.
# Retain the upstream checkservices exclusions (display managers log users out).
ayus_service_candidates() {
    local output line unit ignored
    local quoted="^'([[:alnum:]_.:@-]+[.]service)'$"
    local bare='^[[:alnum:]_.:@-]+[.]service$'
    local -a exclude=(display-manager.service gdm.service plasmalogin.service sddm.service
        lightdm.service lxdm.service slim.service xdm.service greetd.service nodm.service ly.service lemurs.service)
    local -a args=() candidates=()
    for unit in "${exclude[@]}"; do args+=(-i "$unit"); done
    output=$("${su_cmd}" checkservices -F -P -R -L -S "${args[@]}" 2>/dev/null) || return 1
    while IFS= read -r line; do
        if [[ $line =~ $quoted ]]; then unit=${BASH_REMATCH[1]}
        elif [[ $line =~ $bare ]]; then unit=$line
        else continue; fi
        [[ $unit != -* ]] || continue
        for ignored in "${exclude[@]}"; do [[ $unit != "$ignored" ]] || continue 2; done
        for ignored in "${candidates[@]}"; do [[ $unit != "$ignored" ]] || continue 2; done
        candidates+=("$unit")
    done <<< "$output"
    if (( ${#candidates[@]} )); then printf '%s\n' "${candidates[@]}"; fi
}
ayus_reboot_pending() {
    [[ -e /run/reboot-required || ! -f /usr/lib/modules/$(uname -r)/vmlinuz ]]
}
ayus_restart_safe() {
    if [[ -e /var/lib/pacman/db.lck ]]; then
        ayus_log 'Pacman está ocupado. Aplaza el reinicio hasta que termine.'
        return 1
    fi
    return 0
}
ayus_restart_prompt() {
    local reboot=$1 services=$2 answer index unit duplicate item failed=0
    local -a available=() selected=() choices=()
    [[ -t 0 && -t 1 && -z $error_during_update ]] || return 0
    command -v systemctl >/dev/null || return 0
    if ! command -v systemd-detect-virt >/dev/null || systemd-detect-virt --container --quiet; then return 0; fi
    ayus_restart_safe || return 0
    if [[ $reboot == true ]]; then
        if read -r -p 'Guarda tu trabajo. ¿Reiniciar el equipo ahora? [s/N] ' answer && [[ $answer == [sSyY] ]]; then
            ayus_restart_safe || return 0
            ayus_log 'Reinicio del equipo solicitado por el usuario.'
            if systemctl reboot; then return 0; fi
            ayus_log 'No se pudo reiniciar el equipo. Inténtalo desde el menú del sistema.'
            return 6
        fi
        ayus_log 'Reinicio del equipo aplazado.'
    fi
    [[ -n $services ]] || return 0
    mapfile -t available <<< "$services"
    main_msg 'Servicios pendientes de reinicio'
    for index in "${!available[@]}"; do printf '%s - %s\n' "$((index+1))" "${available[index]}"; done
    while true; do
        echo 'Reiniciar servicios puede interrumpir temporalmente sus conexiones.'
        if ! read -r -a choices -p 'Elige los números separados por espacios, 0 para todos, o Intro para aplazar: '; then return 0; fi
        (( ${#choices[@]} )) || return 0
        if [[ ${#choices[@]} == 1 && ${choices[0]} == 0 ]]; then selected=("${available[@]}"); break; fi
        selected=()
        for index in "${choices[@]}"; do
            if [[ ! $index =~ ^[1-9][0-9]{0,5}$ ]] || (( index > ${#available[@]} )); then
                echo 'Selección no válida.'
                continue 2
            fi
            unit=${available[index-1]}
            duplicate=false
            for item in "${selected[@]}"; do if [[ $item == "$unit" ]]; then duplicate=true; break; fi; done
            [[ $duplicate == true ]] || selected+=("$unit")
        done
        break
    done
    for unit in "${selected[@]}"; do
        ayus_restart_safe || return 11
        if "${su_cmd}" systemctl restart -- "$unit"; then
            ayus_log "Servicio reiniciado: $unit"
        else
            ayus_log "No se pudo reiniciar: $unit. Revisa su estado."
            failed=1
        fi
    done
    (( failed == 0 )) || return 11
}
# Only prompt after a successful interactive session. Identical proposals
# are already handled by the post-transaction hook; nothing is forced.
ayus_config_review() {
    local answer
    [[ -t 0 && -t 1 && -z $error_during_update && -x /usr/lib/ayusos/resolve-config.py ]] || return 0
    [[ -e /etc/pacman.conf.pacnew || -L /etc/pacman.conf.pacnew || -e /etc/resolv.conf.pacnew || -L /etc/resolv.conf.pacnew ]] || return 0
    if read -r -p '¿Resolver archivos de configuración de forma guiada? [s/N] ' answer && [[ $answer == [sSyY] ]]; then
        if ! "${su_cmd}" /usr/lib/ayusos/resolve-config.py --guided; then
            ayus_log 'No se completó la revisión guiada; se mantienen pendientes las propuestas.'
        fi
        if ! python3 -I "$libdir/review.py" "$statedir" --show; then
            ayus_log 'No se pudo renovar el informe de configuración.'
        fi
    fi
    return 0
}
ayus_finish() {
    local after services="" current number reboot=false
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
            ayus_log "Snapper ha creado la instantánea previa #$after. No sustituye a una copia externa."
        else
            ayus_log 'No se pudo confirmar una nueva instantánea. Consulta las copias en el Centro de Control.'
        fi
    elif [[ -n $proceed_with_update ]]; then
        ayus_log 'Sin verificación de instantánea para esta operación.'
    fi
    if [[ -n $packages_updated ]]; then
        if services=$(ayus_service_candidates); then
            if [[ -n $services ]]; then
                ayus_log 'Hay servicios pendientes de reinicio. Guarda tu trabajo y reinicia cuando puedas.'
            fi
        else
            services=""
            ayus_log 'No se pudo comprobar si hay servicios pendientes de reinicio.'
        fi
    fi
    if ! python3 -I "$libdir/review.py" "$statedir"; then
        ayus_log 'No se pudo revisar la configuración. Abre Revisiones para reintentar.'
        error_during_update=true
    fi
    ayus_config_review
    if ayus_reboot_pending; then
        reboot=true
        ayus_log 'Reinicio recomendado para completar los cambios. Guarda tu trabajo primero.'
    else
        ayus_log 'No se detectó un reinicio pendiente del núcleo.'
    fi
    ayus_restart_prompt "$reboot" "$services"
}
