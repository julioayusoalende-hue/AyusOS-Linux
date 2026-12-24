#!/bin/bash
set -eo pipefail
base=$(dirname "$0")
python3 -B "$base/ayus-update.py"
python3 -B "$base/../branding/packages/test_reconcile_mirrors.py"
python3 -B "$base/../branding/packages/test_resolve_config.py"
source "$base/../branding/apps/ayus-update/automatic.sh"
statedir=$(mktemp -d)
trap 'rm -rf -- "$statedir"' EXIT
libdir=$statedir
su_cmd=fake_admin
fake_admin() {
    case $1 in
        snapper) echo "$snap,pre,pacman"; echo '99,post,pacman';;
        checkservices) echo 'prueba.service';;
        /usr/lib/ayusos-control-center/maintenance.py) echo "$2" >> "$statedir/calls";;
        *) exit 99;;
    esac
}
main_msg() { echo "$*"; }
python3() { :; }
pacman() { echo "foo $snap"; }
pacman-conf() { echo /cache; }
df() { printf 'header\na b c %s\n' "$space"; }
findmnt() { echo btrfs; }
snapper() { :; }
packages=foo packages_updated=true proceed_with_update=true
space=100 snap=5
if ayus_pre; then exit 1; fi
space=2000000
ayus_pre
snap=6
ayus_finish > "$statedir/out"
grep -q 'previa #6' "$statedir/out"
grep -q 'versión · 1' "$statedir/out"
grep -q 'servicios pendientes' "$statedir/out"
error_during_update=true
ayus_before=6
ayus_finish > "$statedir/out"
grep -q 'incompleta' "$statedir/out"
grep -q 'No se pudo confirmar' "$statedir/out"
[[ ! -e $statedir/calls ]]
truncate -s 262144 "$statedir/historial"
ayus_log 'Nueva sesión'
[[ -s $statedir/historial.1 ]]
old_packages_num=8
error_during_update=''
ayus_finish > "$statedir/out"
[[ ! -e $statedir/calls ]]
