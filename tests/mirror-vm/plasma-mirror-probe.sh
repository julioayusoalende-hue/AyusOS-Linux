#!/bin/bash
# Disposable installed Plasma only, never on a user's real session.
set -Eeuo pipefail
export SYSTEMD_PAGER=cat PAGER=cat
test "$(id -un)" = ayustest
test "$XDG_SESSION_TYPE" = wayland
case "$(systemd-detect-virt)" in kvm|qemu) ;; *) exit 1;; esac
root=$(mktemp -d /tmp/ayus-mirror-vm.XXXXXXXX)
cd "$root"
chmod 755 .
log="$root/proof"
touch "$log"
exec >>"$log" 2>&1
send(){ curl -fsS --retry 8 --retry-all-errors --connect-timeout 4 -T "$log" http://10.0.2.2:8071/proof; }
trap 'echo LAB_ERROR "$LINENO"; send || true' ERR
auth(){ /usr/bin/sudo -S -p '' "$@" <<<ILoveCandy; }
curl -fsS http://10.0.2.2:8071/packages.tar.gz -o payload.tar.gz
echo 'PAYLOAD_SHA256  payload.tar.gz' | sha256sum -c -
tar xf payload.tar.gz
(cd stable && sha256sum -c SHA256SUMS)
(cd candidate && sha256sum -c SHA256SUMS)
# Validate original distribution and upgrade from the exact published packages.
auth pacman -U --noconfirm --noprogressbar "$root"/stable/*.pkg.tar.zst
grep -Fxq 'ayusos-software|0.1.2' /usr/share/ayusos-software/build/version.tsv
pacman -Q ayusos-apps ayusos-branding ayusos-control-center ayusos-icons limine-editor limine-snapper-sync | tee stable-versions
pacman -Q ayusos-branding ayusos-control-center ayusos-icons limine-editor limine-snapper-sync > unchanged.before
before_theme=$(kreadconfig6 --file kdeglobals --group Icons --key Theme)
test -n "$before_theme"
# Actual ordinary Pacman upgrade from the disposable signed local channel.
candidate=("$root"/candidate/ayusos-apps-*.pkg.tar.zst)
test "${#candidate[@]}" = 1 && test -f "${candidate[0]}"
read -r name version < <(pacman -Qp "${candidate[0]}")
current=$(pacman -Q "$name" | awk '{print $2}')
test "$name" = ayusos-apps && test "$(vercmp "$version" "$current")" = 1
key=$(cat "$root/candidate/FINGERPRINT")
[[ $key =~ ^[0-9A-F]{40}$ ]]
auth pacman-key --add "$root/candidate/test.gpg"
auth pacman-key --lsign-key "$key"
cat >"$root/signed-update.conf" <<CONF
[options]
Architecture = auto
SigLevel = PackageRequired DatabaseRequired TrustedOnly
DisableSandboxNetwork
[ayusos]
SigLevel = PackageRequired DatabaseRequired TrustedOnly
Server = file://$root/candidate
CONF
auth pacman --config "$root/signed-update.conf" -Syu --noconfirm --noprogressbar
test "$(pacman -Q ayusos-apps)" = "$(pacman -Qp "${candidate[0]}")"
cmp "${candidate[0]}" "/var/cache/pacman/pkg/${candidate[0]##*/}"
echo REAL_SIGNED_ORDINARY_UPDATE_PASS
grep -Fxq 'ayusos-software|0.1.3' /usr/share/ayusos-software/build/version.tsv
pacman -Qi ayusos-apps | grep -F 'ayusos-control-center>=1.0.0-12'
pacman -T 'ayusos-control-center>=1.0.0-12'
echo CONTROL_CENTER_DEPENDENCY_PASS
pacman -Dk
pacman -Q ayusos-branding ayusos-control-center ayusos-icons limine-editor limine-snapper-sync > unchanged.after
cmp unchanged.before unchanged.after
test "$(kreadconfig6 --file kdeglobals --group Icons --key Theme)" = "$before_theme"
echo REAL_STABLE_UPGRADE_PASS
# KDE must resolve the new artwork even with the legacy Papirus Teal default.
for theme in AyusOS AyusOS-Icons AyusOS-Icons-Light; do
    /usr/lib/plasma-changeicons "$theme"
    sleep 2
    for name in ayusos-software cachyos-pi; do
        icon=$(kiconfinder6 "$name")
        test -f "$icon"
        case "$theme" in
            AyusOS) cmp "$icon" "/usr/local/share/icons/AyusOS/128x128/apps/ayusos-software.png" ;;
            *) test "$(readlink -f "$icon")" = "/usr/share/icons/$theme/scalable/apps/ayusos-software.svg" ;;
        esac
        echo "ICON_RESOLVED $theme $name $icon"
    done
done
/usr/lib/plasma-changeicons "$before_theme"
test "$(kreadconfig6 --file kdeglobals --group Icons --key Theme)" = "$before_theme"
cmp /usr/share/icons/hicolor/scalable/apps/ayusos-software.svg /usr/share/icons/AyusOS-Icons/scalable/apps/ayusos-software.svg
echo REAL_ICON_BOTH_THEMES_PASS
# Start the exact newly installed tray in the actual Plasma Wayland session.
systemctl --user is-active arch-update.timer
systemctl --user stop arch-update.timer
state="$HOME/.local/state/arch-update"
config="$HOME/.config/arch-update/arch-update.conf"
mkdir -p "$state" "$(dirname "$config")"
test ! -e "$root/config.original"
if [[ -f "$config" ]]; then cp -a "$config" "$root/config.original"; fi
# Use an isolated preference fixture; restore at end. Do not query network until failure case.
printf 'NoAUR\nNoFlatpak\nUpdateCheckTimeout=10\n' >"$config"
cp "$config" "$root/preferences.fixture"
auth mv /usr/bin/checkupdates /usr/bin/checkupdates.ayusos-tray-vm-original
cat >"$root/query-fixture" <<'PROBE'
#!/bin/bash
set -eu
printf 'probe pid=%s at=%s\n' "$$" "$(date +%s%N)" >> "$HOME/.local/state/arch-update/ayusos-tray-vm-probes"
for _ in {1..80}; do
    [[ ! -e "$HOME/.local/state/arch-update/ayusos-tray-vm-release" ]] || exit 2
    sleep .1
done
exit 1
PROBE
auth install -m755 "$root/query-fixture" /usr/bin/checkupdates
old=$(pgrep -u "$UID" -f '^(/usr/bin/)?ayusos-software-tray$' || :)
if [[ -n "$old" ]]; then kill $old; fi
wait_for() {
    for _ in {1..80}; do if "$@"; then return 0; fi; sleep .25; done
    echo "TIMEOUT $*" >&2
    return 1
}
no_tray(){ ! pgrep -u "$UID" -f '^(/usr/bin/)?ayusos-software-tray$' >/dev/null; }
wait_for no_tray
nohup /usr/bin/ayusos-software-tray >"$root/tray.log" 2>&1 &
tray_pid=$!
# Locate the real Qt StatusNotifierItem registered with Plasma. Use the same
# D-Bus Activate method Plasma invokes for a left click on the item.
discover() {
    local item service path pid
    while IFS= read -r item; do
        service=${item%%/*}; if [[ "$item" = */* ]]; then path=/${item#*/}; else path=/StatusNotifierItem; fi
        pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s "$service" | awk '{print $2}') || continue
        if [[ "$pid" = "$tray_pid" ]]; then
            printf '%s\n%s\n' "$service" "$path" >sni
            return 0
        fi
    done < <(busctl --user --json=short get-property org.kde.StatusNotifierWatcher /StatusNotifierWatcher org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems | python -c 'import json,sys; d=json.load(sys.stdin)["data"]; print("\n".join(d[0] if d and isinstance(d[0],list) else d))')
    return 1
}
wait_for discover
mapfile -t sni <sni
echo "PLASMA_REGISTERED_TRAY ${sni[*]}"
activate(){ busctl --user call "${sni[0]}" "${sni[1]}" org.kde.StatusNotifierItem Activate ii 0 0; }
gui(){ pgrep -u "$UID" -f '^(/usr/bin/)?cachyos-pi --updates-from-tray$' >/dev/null; }
calls(){ [[ -f "$state/ayusos-tray-vm-probes" ]] && [[ $(wc -l < "$state/ayusos-tray-vm-probes") == "$1" ]]; }
ready(){ grep -Fxq arch-update-blue "$state/tray_icon"; }
# Make sure no Software GUI is running before cold activation.
pkill -u "$UID" -x cachyos-pi || :
activate
wait_for calls 1
wait_for gui
if flock -n "$state/consulta.lock" true; then echo MISSING_REAL_CHECK_LOCK; exit 1; fi
touch "$state/ayusos-tray-vm-release"
wait_for ready
wait_for flock -n "$state/consulta.lock" true
rm "$state/ayusos-tray-vm-release"
echo PLASMA_COLD_OPEN_AND_CHECK_PASS
activate
wait_for calls 2
if flock -n "$state/consulta.lock" true; then echo MISSING_INFLIGHT_CHECK_LOCK; exit 1; fi
activate
sleep 1
calls 2
touch "$state/ayusos-tray-vm-release"
wait_for ready
wait_for flock -n "$state/consulta.lock" true
rm "$state/ayusos-tray-vm-release"
echo PLASMA_WARM_AND_REPEATED_ACTIVATION_PASS
flock -x "$state/consulta.lock" bash -c 'touch "$HOME/.local/state/arch-update/ayusos-tray-vm-locked"; while [[ ! -e "$HOME/.local/state/arch-update/ayusos-tray-vm-unlock" ]]; do sleep .1; done' &
held=$!
wait_for test -f "$state/ayusos-tray-vm-locked"
activate
sleep 1
calls 2
touch "$state/ayusos-tray-vm-unlock"
wait "$held"
sleep 1
echo PLASMA_SHARED_LOCK_PASS
# Real network loss, using the original checkupdates and actual checker.
auth mv /usr/bin/checkupdates.ayusos-tray-vm-original /usr/bin/checkupdates
iface=$(ip -4 route show default | awk 'NR==1 {print $5}')
test -n "$iface"
auth ip link set "$iface" down
restore_network(){ auth ip link set "$iface" up || :; }
trap 'restore_network; echo LAB_ERROR "$LINENO"; sleep 4; send || true' ERR
activate
wait_for grep -Fxq dialog-warning "$state/tray_icon"
# Observe the real helper release the lock (timeout limited by fixture).
wait_for flock -n "$state/consulta.lock" true
grep -Fxq dialog-warning "$state/tray_icon"
restore_network
sleep 5
echo PLASMA_NETWORK_LOSS_UNCONFIRMED_PASS
cmp "$root/preferences.fixture" "$config"
if [[ -f "$root/config.original" ]]; then cp -a "$root/config.original" "$config"; else rm -f "$config"; fi
systemctl --user start arch-update.timer
systemctl --user is-active arch-update.timer
test "$(kreadconfig6 --file kdeglobals --group Icons --key Theme)" = "$before_theme"
pacman -Q ayusos-branding ayusos-control-center ayusos-icons limine-editor limine-snapper-sync > unchanged.final
cmp unchanged.before unchanged.final
echo PLASMA_PREFERENCES_TIMER_AND_OTHER_PACKAGES_PASS
# Run exact upstream signed ALPM regression on the installed binaries, only
# inside this disposable GitHub Actions VM after the normal upgrade proof.
mkdir "$root/alpm-results"
cat >"$root/run-alpm-proof" <<'ALPM'
#!/bin/bash
set -Eeuo pipefail
[[ $(id -u) == 0 && $(systemd-detect-virt) =~ ^(kvm|qemu)$ ]]
id ayustest >/dev/null
id ayus-test >/dev/null 2>&1 || useradd -m ayus-test
for bin in makepkg repo-add pacman-key python gpg; do command -v "$bin" >/dev/null; done
doctor=/usr/lib/ayusos-control-center/doctor.py
test -f "$doctor"
held=$(mktemp -d)
mv "$doctor" "$held/doctor.py"
restore() { mv -f "$held/doctor.py" "$doctor"; rmdir "$held"; }
trap restore EXIT
# This guest was provisioned by GitHub Actions solely for these tests.
GITHUB_ACTIONS=true bash "$1" "$2"
ALPM
sha256sum /etc/pacman.conf >"$root/config-before.sha256"
auth bash "$root/run-alpm-proof" "$root/alpm-lab.sh" "$root/alpm-results" | tee "$root/alpm.log"
sha256sum -c "$root/config-before.sha256"
grep -Fxq AYUSOS_SAME_SIGNED_PLAN_MIRROR_RECOVERY_PASS "$root/alpm.log"
grep -Fxq AYUSOS_MIRRORS_EXHAUSTED_PRETRANSACTION_REPORTED "$root/alpm.log"
grep -Fxq AYUSOS_POST_HOOK_PARTIAL_REPORTED "$root/alpm.log"
auth pacman -Qkk ayusos-apps
pacman -Q ayusos-branding ayusos-control-center ayusos-icons limine-editor limine-snapper-sync > unchanged.alpm
cmp unchanged.before unchanged.alpm
echo REAL_VM_INSTALLED_MIRROR_ALPM_PASS
echo LAB_PASS
send
