#!/bin/bash
# Sourced by check.sh and list_packages.sh. Keep the lock until the caller
# has finished publishing the combined list and icon (including upgrades).
exec {ayus_fd}>"$statedir/consulta.lock" && flock -n "$ayus_fd" || {
    warning_msg 'Ya hay una consulta o actualización en curso.'
    exit 17
}

ayus_save() {
    local target="$statedir/last_updates_check_$1" tmp
    tmp=$(mktemp "$target.XXXXXX") || return 1
    if { [[ -z $2 ]] || printf '%s\n' "$2"; } > "$tmp" && mv -fT "$tmp" "$target"; then
        return 0
    fi
    rm -f -- "$tmp"
    return 1
}

ayus_flatpak() {
    local masks rows names id version pattern label
    local -A labels=()
    local -a filters=()
    timeout --foreground "$update_check_timeout" flatpak update --appstream >/dev/null || return
    masks=$(timeout "$update_check_timeout" flatpak mask &&
            timeout "$update_check_timeout" flatpak mask --user) || return
    if [[ -z $masks ]]; then
        local columns=name,version
        [[ -n $no_version ]] && columns=name
        rows=$(timeout "$update_check_timeout" flatpak remote-ls --updates --cached --columns="$columns") || return
        [[ -z $rows ]] || tr -s '\t' ' ' <<< "$rows"
        return
    fi
    mapfile -t filters <<< "${masks// /}"
    rows=$(timeout "$update_check_timeout" flatpak remote-ls --updates --cached --columns=application,version) || return
    names=$(timeout "$update_check_timeout" flatpak list --columns=application,name) || return
    while read -r id label; do
        [[ -z $id ]] || labels[$id]=$label
    done <<< "$names"
    while read -r id version; do
        [[ -z $id ]] && continue
        for pattern in "${filters[@]}"; do
            [[ $id == $pattern ]] && continue 2
        done
        [[ -n $no_version ]] && version=''
        printf '%s%s\n' "${labels[$id]:-$id}" "${version:+ $version}"
    done <<< "$rows"
}

failed=()
packages='' aur_packages='' flatpak_packages=()
checkupdates_db_tmpdir=$(mktemp -d "${checkupdates_db_tmpdir_prefix}XXXXX") &&
    packages=$(CHECKUPDATES_DB="$checkupdates_db_tmpdir" timeout "$update_check_timeout" checkupdates --nocolor)
packages_exit_code=$?
case $packages_exit_code in
    0) [[ -z $no_version ]] || packages=$(awk '{print $1}' <<< "$packages") ;;
    2) packages='' ;;
    *) failed+=("Pacman ($packages_exit_code)") ;;
esac
if ((! ${#failed[@]})); then
    ayus_save packages "$packages" || failed+=(Pacman)
fi

aur_rc=0
if [[ -n $ayus_missing_aur ]]; then
    aur_rc=127
elif [[ -z $no_aur && -n $aur_helper ]]; then
    # Paru's -Qua returns 1 when no upgrades are available, even after a
    # successful query (src/query.rs). Actual errors may also return 1, so
    # accept only the silent, empty result; retain any diagnostic and cache.
    if aur_stderr=$(mktemp "$statedir/aur-query.XXXXXX"); then
        aur_packages=$(LC_ALL=C timeout "$update_check_timeout" "$aur_helper" --color never "${devel_flag[@]}" -Qua </dev/null 2>"$aur_stderr") || aur_rc=$?
        if [[ ${aur_helper##*/} == paru && $aur_rc == 1 && -z $aur_packages && ! -s $aur_stderr ]]; then
            aur_rc=0
        fi
        cat -- "$aur_stderr" >&2
        rm -f -- "$aur_stderr"
        aur_packages=$(awk -v short="$no_version" 'NF && $NF!="[ignored]" {$1=$1; print (short!="" ? $1 : $0)}' <<< "$aur_packages")
    else
        aur_rc=1
    fi
fi
((aur_rc == 0)) && ayus_save aur "$aur_packages" || failed+=("AUR ($aur_rc)")

flat_rc=${ayus_flatpak_error:-0}
rows=''
if [[ $flat_rc == 0 && -n $flatpak_support ]]; then
    rows=$(ayus_flatpak) || flat_rc=$?
    [[ -z $rows ]] || mapfile -t flatpak_packages <<< "$rows"
fi
((flat_rc == 0)) && ayus_save flatpak "$rows" || failed+=("Flatpak ($flat_rc)")

if ((! ${#failed[@]})); then
    date "+%s%n%F %T" > "$statedir/last_updates_check_time" &&
        touch "$statedir/last_updates_check" || failed+=(estado)
fi
if ((${#failed[@]})); then
    warning_msg "Error de consulta · ${failed[*]} · Datos sin confirmar. Vuelve a comprobar."
    echo dialog-warning > "$statedir/tray_icon"
    [[ $1 == check || -n $list_option ]] || quit_msg
    exit 5
fi
if [[ $1 != check ]]; then
    cat "$statedir"/last_updates_check_{packages,aur,flatpak} > "$statedir/last_updates_check" || exit 5
fi
