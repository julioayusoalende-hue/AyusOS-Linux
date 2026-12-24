#!/bin/bash
# With no arguments fetch only the pinned upstream commits. No package operations.
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME=$tmp XDG_RUNTIME_DIR=$tmp/run XDG_CONFIG_HOME=$tmp/conf XDG_STATE_HOME="$tmp/custom state"
mkdir -p "$tmp/bin" "$XDG_CONFIG_HOME/arch-update"
export PATH="$tmp/bin:/usr/bin"
printf 'NoNotification\nNoColor\nOldPackagesNum = 8\n' > "$XDG_CONFIG_HOME/arch-update/arch-update.conf"
echo 'eval_gettext() { printf "%s" "$1"; }' > "$tmp/bin/gettext.sh"
cat > "$tmp/bin/mock" <<'MOCK'
#!/bin/bash
case ${0##*/} in
checkupdates) [[ $P != 0 ]] || echo 'linux 1 -> 2'; exit "$P";;
paru) [[ $* != *-Sua* ]] || exit "${INSTALL_AUR:-0}"
      [[ -z ${AUR_ERR:-} ]] || printf '%s\n' "$AUR_ERR" >&2
      [[ -z $AUR ]] || echo "$AUR"; exit "$A";;
flatpak)
    case $1 in
        list) echo app; exit "${PROBE:-0}";;
        mask) exit "${MASK:-0}";;
        remote-ls) [[ -z $FLAT ]] || echo "$FLAT"; exit "$F";;
        update) exit "${META:-0}";;
    esac;;
column) cat;;
sudo) echo "$*" >> "$HOME/admin"; exit "${INSTALL:-0}";;
pacman) echo 'linux 1';;
pacman-conf) echo /tmp;;
df) printf 'head\na b c 5000000\n';;
curl) echo news; exit "${MOCK_NETWORK:-0}";;
htmlq) cat >/dev/null; [[ $1 == td ]] && echo 2026-01-01 || echo 'View: Manual intervention';;
pacdiff) echo /etc/otro.pacnew; exit "${SCAN:-0}";;
doctor) exit "${DOCTOR:-0}";;
esac
MOCK
chmod +x "$tmp/bin/mock"
for name in checkupdates paru flatpak column sudo pacman pacman-conf df curl htmlq pacdiff doctor; do
    ln -s mock "$tmp/bin/$name"
done
sed 's|upstream=/usr/bin/arch-update$|upstream="$HOME/bin/arch-update"|' "$project/archiso/airootfs/usr/local/bin/ayusos-app" > "$tmp/bin/ayusos-app"
chmod +x "$tmp/bin/ayusos-app"
run() {
    local expected=$1 rc=0
    shift
    ayusos-app update "$@" >"$tmp/out" 2>&1 || rc=$?
    if [[ $rc != "$expected" ]]; then cat "$tmp/out"; echo "expected $expected, got $rc"; exit 1; fi
}
[[ $# == 0 || $# == 2 ]] || exit 2
for version in 45 47; do
    revision=638c0267b5089b61267bea2bdfc2d6f2be98bcc5 patch=update.patch
    if [[ $version == 47 ]]; then revision=2d83ba2360d3c646a45f008358dcf588ea8b9ac9 patch=update-4.7.patch; fi
    dir=$tmp/$version
    mkdir "$dir"
    if (( $# )); then
        upstream=$1
        shift
    else
        upstream=$tmp/upstream-$version
        git init -q "$upstream"
        git -C "$upstream" fetch --depth 1 https://github.com/CachyOS/cachy-update.git "$revision"
    fi
    git -C "$upstream" archive "$revision" src po | tar -x -C "$dir"
    (cd "$dir" && git apply "$project/branding/apps/$patch")
    python3 "$project/branding/apps/ayus-update/integrate.py" "$dir/src"
    for script in "$dir"/src/{arch-update.sh,lib/*.sh}; do bash -n "$script"; done
    export ARCH_UPDATE_LIBDIR=$dir/src/lib XDG_STATE_HOME="$dir/custom state"
    sed -i "s|/usr/bin/pacdiff|$tmp/bin/pacdiff|" "$ARCH_UPDATE_LIBDIR/review.py"
    sed '/^\s*source ".*full_upgrade[.]sh"$/i\    doctor check || exit 1' "$dir/src/arch-update.sh" > "$tmp/bin/arch-update"
    chmod +x "$tmp/bin/arch-update"
    state=$XDG_STATE_HOME/arch-update
    export P=1 A=0 F=0 AUR='' FLAT=''
    run 5 --check
    [[ $(cat "$state/tray_icon") == dialog-warning && ! -s $state/last_updates_check_time ]]
    P=0 run 0 --check
    (flock -n 8; run 17 --check) 8>"$state/consulta.lock"
    for P in 1 124; do
        run 5 --check
        run 5 --list
        run 5 </dev/null
        grep -q 'linux 1' "$state/last_updates_check_packages"
        grep -q dialog-warning "$state/tray_icon"
    done
    P=2 AUR='aur 1 -> 2' FLAT='app 2'
    run 0 --check
    AUR='' FLAT=''
    for rc in 1 124; do
        AUR="aur 1 -> 2" FLAT="app 2" run 0 --check
        A=$rc AUR_ERR='error: failed AUR RPC request' FLAT='app 2' run 5 --check
        grep -q 'failed AUR RPC request' "$tmp/out"
        A=$rc AUR_ERR='error: failed AUR RPC request' F=$rc run 5 --check
        grep -q aur "$state/last_updates_check_aur"
        grep -q app "$state/last_updates_check_flatpak"
        META=$rc run 5 --list
        MASK=$rc run 5 --check
        PROBE=$rc run 5 --check
    done
    # Regression: Paru -Qua returns 1 silently when nothing is pending.
    # Do not misclassify that as a failed check, or clear a cached result
    # after a genuine failure. Exercise both timer and interactive listing.
    AUR='aur 1 -> 2' run 0 --check
    A=1 AUR='aur 1 -> 2' run 5 --check
    grep -q aur "$state/last_updates_check_aur"
    [[ $(cat "$state/tray_icon") == dialog-warning ]]
    A=124 run 5 --check
    grep -q aur "$state/last_updates_check_aur"
    A=1 AUR_ERR='error: failed AUR RPC request' run 5 --list
    grep -q 'failed AUR RPC request' "$tmp/out"
    grep -q aur "$state/last_updates_check_aur"
    A=1 run 0 --check
    [[ ! -s $state/last_updates_check_aur ]]
    grep -q cachy-update "$state/tray_icon"
    [[ -z $(cat "$state/last_updates_check") ]]
    A=1 run 7 --list
    grep -q 'No update available' "$tmp/out"
    if grep -q 'Error de consulta' "$tmp/out"; then exit 1; fi
    # If Pacman has updates, a silent empty AUR query must not prevent them.
    P=0 A=1 run 0 --check
    grep -q linux "$state/last_updates_check_packages"
    P=0
    DOCTOR=1 run 1 </dev/null
    echo "Manual intervention" > "$state/last_news_check"
    MOCK_NETWORK=1 run 5 <<< y
    A=1 run 4 <<< $'y\nn'
    [[ ! -e $state/ayus_news_reviewed && ! -e $state/last_update_run ]]
    INSTALL=1 run 5 <<< $'y\ns'
    grep -q -- '-Syu' "$tmp/admin"
    [[ ! -e $state/last_update_run ]]
    INSTALL_AUR=1 AUR='aur 1 -> 2' run 5 <<< y
    grep -q incompleta "$tmp/out"
    SCAN=1 run 5 <<< y
    grep -q 'No se pudo revisar' "$tmp/out"
    run 0 <<< y
    [[ -s $state/last_update_run ]]
    run 0 --revisiones </dev/null
    grep -q otro "$state/pendientes.json"
    SCAN=1 run 1 --revisiones </dev/null
    [[ -e $state/revision.incompleta ]]
    run 0 --revisiones </dev/null
    [[ ! -e $state/revision.incompleta ]]
    echo "OK $revision"
done
