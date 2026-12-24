"""Install the same update policy on the 4.5 and 4.7 layouts."""
from pathlib import Path
import shutil
import sys

base = Path(sys.argv[1])
lib = base/'lib'
for name in ['automatic.sh','review.py','check_updates.sh']:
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
# Ghostty and other terminals default to the executable name (arch-update).
# Change only the visible title of interactive sessions; retain the internal ID.
case "$option" in
    ""|-d|--devel|--avanzado|--revisiones|--resolver|-s|--services)
        if [[ -t 0 && -t 1 && ${TERM:-dumb} != dumb ]]; then
            printf '\\033]2;AyusOS Update\\007'
        fi ;;
esac
ayus_mode=auto
case "$option" in
    --avanzado) ayus_mode=advanced; option="" ;;
    --revisiones)
        python3 -I "${ARCH_UPDATE_LIBDIR:-/usr/share/arch-update/lib}/review.py" "${XDG_STATE_HOME:-$HOME/.local/state}/arch-update" --show
        result=$?
        if [[ $result == 0 && -t 0 && -t 1 && -x /usr/lib/ayusos/resolve-config.py ]] &&
                [[ -e /etc/pacman.conf.pacnew || -L /etc/pacman.conf.pacnew || -e /etc/resolv.conf.pacnew || -L /etc/resolv.conf.pacnew ]]; then
            if read -r -p '¿Resolver archivos de configuración de forma guiada? [s/N] ' confirmation && [[ $confirmation == [sSyY] ]]; then
                exec "$0" --resolver
            fi
        fi
        if [[ -t 0 ]]; then read -r -p "Pulsa Intro para salir."; fi
        exit "$result" ;;
esac''')
edit(app,'case "${option}" in','''case "${option}" in
    --resolver)
        check_su_cmd
        if [[ ! -t 0 || ! -t 1 ]]; then
            error_msg 'Abre una terminal interactiva para resolver archivos.'
            exit 2
        fi
        "${su_cmd}" /usr/lib/ayusos/resolve-config.py --guided
        result=$?
        python3 -I "$libdir/review.py" "$statedir" --show || result=5
        quit_msg
        exit "$result" ;;
''')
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
    ayus_finish_status=$?
    quit_msg
    if [[ -n $error_during_update ]]; then exit 5; fi
    exit "$ayus_finish_status"
fi
# Source the "orphan_packages" library''')
full.write_text(full.read_text().replace('#source "${libdir}/pacnew_files.sh"','source "${libdir}/pacnew_files.sh"'))
up=lib/'update.sh'
edit(up,'source "${libdir}/orphan_packages.sh"','if [[ $ayus_mode == advanced ]]; then source "$libdir/orphan_packages.sh"; fi')
edit(up,'\t\terror_msg "', '''        ayus_log 'No se completó la instalación. Comprueba la red y el espacio disponible. Consulta AyusOS Doctor antes de reintentar.'
        error_msg "''')
edit(up,'\t\terror_during_update="true"','''        ayus_log 'No se actualizó este grupo de aplicaciones. Revisa el mensaje anterior y vuelve a intentarlo.'
        error_during_update="true"''',2)
# Do not silently disable a configured source after a failed probe.
common=lib/'common.sh'
edit(common,'unset aur_helper','ayus_missing_aur=true')
edit(common,'''	if [ -n "${flatpak_support}" ] && [ -z "$(flatpak list --user ; flatpak list --system)" ]; then
		unset flatpak_support
	fi''','''    if [[ -n $flatpak_support ]]; then
        if ayus_apps=$(timeout "$update_check_timeout" flatpak list --user &&
                        timeout "$update_check_timeout" flatpak list --system); then
            [[ -n $ayus_apps ]] || unset flatpak_support
        else
            ayus_flatpak_error=$?
        fi
    fi''')
edit(lib/'tray.sh','\ticon_up-to-date','\techo dialog-warning > "$statedir/tray_icon"')
tray=base/'tray/src/tray.rs'
edit(tray,'fn status(&self) -> ksni::Status {','''fn status(&self) -> ksni::Status {
        if self.icon_name() == "dialog-warning" {
            return ksni::Status::Active;
        }''')
edit(tray,'description: match tray_helpers', '''description: if self.icon_name() == "dialog-warning" {
                "Consulta sin confirmar. Vuelve a comprobar.".into()
            } else { match tray_helpers''')
edit(tray,'            },\n            ..Default::default()', '            } },\n            ..Default::default()')
edit(tray,'        match tray_helpers::get_updates_count(&self.updates_statefile_type.all) {\n            0 => {',
     '''        if self.icon_name() == "dialog-warning" {
            menu.push(StandardItem {
                label: "Datos sin confirmar. Vuelve a comprobar.".into(),
                enabled: false,
                ..Default::default()
            }.into());
        } else { match tray_helpers::get_updates_count(&self.updates_statefile_type.all) {
            0 => {''')
edit(tray,'        // Add the "All" entry','        }\n        // Add the "All" entry')

with tray.open('a') as out:
    out.write(Path(__file__).with_name('tray_test.rs').read_text())

news=lib/'list_news.sh'
for key in ('news','news_content'):
    edit(news,'if [ "${'+key+'}" == "error" ]; then',
         'if [[ -z $'+key+' || $'+key+' == error ]]; then')
    line=next(line for line in news.read_text().splitlines() if line.strip().startswith(key+'=$(curl '))
    if not line.endswith(' || echo "error")'):
        raise RuntimeError('Revisar descarga de noticias')
    edit(news,line,line.removesuffix(' || echo "error")')+') || '+key+'=error')
edit(news,'before updating your system")"', 'before updating your system")"\n        exit 5',2)
edit(news,'if ! diff ','''if [[ ! -s $statedir/current_news_check ]]; then
            error_msg 'No se pudieron leer los titulares.'
            exit 5
        fi
        if ! diff ''')
edit(news,'''\t\tif [ -f "${statedir}/current_news_check" ]; then
\t\t\tmv -f "${statedir}/current_news_check" "${statedir}/last_news_check"
\t\tfi''','')
edit(news,'\t\tmapfile -t news_dates', '''        if [[ -z $news_titles ]]; then error_msg 'No se pudieron leer los titulares.'; exit 5; fi
        mapfile -t news_dates''')
edit(news,'\t\twhile true; do','''        if [[ -z $news_option ]]; then
            warning_msg 'Puede requerirse intervención manual. Revisa https://archlinux.org/news/ antes de instalar.'
            if ! read -r -p '¿Has revisado las noticias y quieres continuar? [s/N] ' confirmation ||
                    [[ $confirmation != [sS] ]]; then
                info_msg 'Actualización cancelada. Puedes leer las noticias con arch-update --news.'
                exit 4
            fi
            mv -fT "$statedir/current_news_check" "$statedir/last_news_check" || exit 5
            return 0
        fi
        while true; do''')
# Older versions recorded headlines before review. Do not trust that marker.
edit(news,'/last_news_check','/ayus_news_reviewed',2)
help_file=lib/'help.sh'
text=help_file.read_text()
start=text.index('cat <<EOF')
end=text.index('$(eval_gettext "Options:")')
help_file.write_text(text[:start]+'''cat <<EOF
AyusOS Update
  arch-update               Actualizar y revisar la configuración
  arch-update --avanzado    Revisar archivos, paquetes y servicios manualmente
  arch-update --revisiones  Mostrar los cambios de configuración pendientes
  arch-update --resolver    Resolver archivos de configuración de forma guiada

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
