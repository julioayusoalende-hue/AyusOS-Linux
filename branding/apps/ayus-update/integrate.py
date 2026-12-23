"""Install the same update policy on the 4.5 and 4.7 layouts."""
from pathlib import Path
import shutil
import sys

base = Path(sys.argv[1])
lib = base/'lib'
for name in ['automatic.sh','review.py']:
    shutil.copyfile(Path(__file__).with_name(name),lib/name)


def edit(file,old,new,expected=1):
    text=file.read_text()
    if text.count(old)!=expected:
        raise RuntimeError(f'Revisar compatibilidad de {file} con {old}')
    file.write_text(text.replace(old,new))


app=base/'arch-update.sh'
edit(app,'option="${1}"','''option="${1}"
if [[ $LANG == es* && ${LC_ALL:-$LC_MESSAGES} == C* ]]; then
    unset LC_ALL
    export LC_MESSAGES="$LANG"
fi
ayus_mode=auto
case "$option" in
    --avanzado) ayus_mode=advanced; option="" ;;
    --revisiones)
        python3 -I "${ARCH_UPDATE_LIBDIR:-/usr/share/arch-update/lib}/review.py" "${XDG_STATE_HOME:-$HOME/.local/state}/arch-update" --show
        result=$?
        if [[ -t 0 ]]; then read -r -p "Pulsa Intro para salir."; fi
        exit "$result" ;;
esac''')
edit(app,'\t\tcheck_diff_prog\n','\t\tif [[ $ayus_mode == advanced ]]; then check_diff_prog; fi\n',2)
edit(lib/'common.sh','export TEXTDOMAIN="${_name}"','export TEXTDOMAIN="Arch-Update"')
edit(lib/'check.sh','--setenv=TEXTDOMAIN="${_name}"','--setenv=TEXTDOMAIN="Arch-Update"')
full=lib/'full_upgrade.sh'
edit(full,'if ! flock -n "${fd_upgrade}"; then','''source "$libdir/automatic.sh"
if ! flock -n "${fd_upgrade}"; then
    if [[ $ayus_mode == auto ]]; then
        ayus_log 'Ya hay una actualización en curso. Espera a que termine.'
        quit_msg
        exit 17
    fi''')
edit(full,'source "${libdir}/update.sh"','''if ! ayus_pre; then quit_msg; exit 5; fi
    source "${libdir}/update.sh"''')
edit(full,'date +%Y-%m-%d > "${statedir}/last_update_run"','''if [[ -z $error_during_update ]]; then date +%Y-%m-%d > "$statedir/last_update_run"; fi''')
edit(full,'# Source the "orphan_packages" library','''if [[ $ayus_mode == auto ]]; then
    ayus_finish
    quit_msg
    if [[ -n $error_during_update ]]; then exit 5; fi
    exit 0
fi
# Source the "orphan_packages" library''')
full.write_text(full.read_text().replace('#source "${libdir}/pacnew_files.sh"','source "${libdir}/pacnew_files.sh"'))
up=lib/'update.sh'
edit(up,'source "${libdir}/orphan_packages.sh"','if [[ $ayus_mode == advanced ]]; then source "$libdir/orphan_packages.sh"; fi')
edit(up,'\t\terror_msg "', '''        ayus_log 'No se completó la instalación. Comprueba la red y el espacio disponible. Consulta AyusOS Doctor antes de reintentar.'
        error_msg "''')
edit(up,'\t\terror_during_update="true"','''        ayus_log 'No se actualizó este grupo de aplicaciones. Revisa el mensaje anterior y vuelve a intentarlo.'
        error_during_update="true"''',2)
edit(lib/'list_packages.sh','source "${libdir}/check_updates.sh"','''source "${libdir}/check_updates.sh"
if [[ $packages_exit_code != 0 && $packages_exit_code != 2 ]]; then
    error_msg "No se pudo consultar el repositorio. Revisa la conexión y vuelve a intentarlo."
    if [[ -z $list_option ]]; then quit_msg; fi
    exit 5
fi''')
edit(lib/'list_news.sh','\t\twhile true; do','''        if [[ $ayus_mode == auto && -z $news_option ]]; then
            info_msg 'Puedes consultar estas noticias con arch-update --news.'
            return 0
        fi
        while true; do''')
help_file=lib/'help.sh'
text=help_file.read_text()
start=text.index('cat <<EOF')
end=text.index('$(eval_gettext "Options:")')
help_file.write_text(text[:start]+'''cat <<EOF
AyusOS Update
  arch-update               Actualizar y realizar mantenimiento automático
  arch-update --avanzado    Revisar archivos, paquetes y servicios manualmente
  arch-update --revisiones  Mostrar los cambios de configuración pendientes

'''+text[end:])

# Complete the four Spanish entries pending upstream review in 4.7.
catalog = base.parent/'po/es.po'
if catalog.exists():
    entries = catalog.read_text().split('\n\n')
    for index,entry in enumerate(entries):
        if 'msgid "Systray applet binary not found"' in entry:
            entry = entry.replace('msgstr ""','msgstr "No se encontró la aplicación de la bandeja del sistema."')
        if any(text in entry for text in ('msgid "Invalid option:', 'Would you like to remove this old or uninstalled package', 'Would you like to remove these old and / or uninstalled packages')):
            entry = entry.replace('#, fuzzy, sh-format','#, sh-format')
            if 'remove this old' in entry:
                entry = entry.replace('eliminarlos','eliminarlo')
        entries[index] = entry
    catalog.write_text('\n\n'.join(entries))
