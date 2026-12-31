#!/bin/bash
set -euo pipefail
test -c /dev/kvm
export PATH="$PWD/emulator:$PATH"
(cd staging && sha256sum -c SHA256SUMS)
test "$(cat staging/source-commit.txt)" = 88acfcd0ba7c1863b8ba382eca6647356115f742
test "$(stat -c %s staging/*.iso)" = 7124873216
echo "77f4bcec4e13db2cff3ea5e9ae319de3d978d3410cb5222b43ea368e3f787515  $(find staging -name '*.iso')" | sha256sum -c -
mkdir -p machines/cachyos-dailylive
mv staging/*.iso machines/cachyos-dailylive/
echo 'boot="efi"' >>machines/cachyos-dailylive.conf
export PROOF_DIR="$PWD/proof"
mkdir proof
if [[ "$AYUSOS_OFFLINE" != true ]]; then
    # Audit immutable six-package signed snapshot independently before
    # allowing the isolated online installation to read it.
    bash tests/rolling25/verify-ayusos-repo.sh branding/packages/ayusos.asc tests/rolling25/ayusos-repo-lock.json /tmp/verified-online-repo
fi
cat >proof/pin-online <<'PIN'
#!/bin/bash
set -Eeuo pipefail
test "$(cat /etc/hostname)" = ayusos-live
test -d /run/archiso/bootmnt
systemd-detect-virt --vm
f=/etc/pacman.d/ayusos.conf
grep -Fx 'SigLevel = PackageRequired DatabaseRequired TrustedOnly' "$f"
grep -Fx 'Server = https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/pacman-repo/$arch' "$f"
sed 's@/pacman-repo/\$arch@/2a8936f6f87a46bef06d2bb79a67679a3a457ff8/$arch@' "$f" >/tmp/ayusos-fixture.conf
sudo install -m644 /tmp/ayusos-fixture.conf "$f"
pacman-conf --repo ayusos Server | grep -Fx 'https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/2a8936f6f87a46bef06d2bb79a67679a3a457ff8/x86_64'
echo ONLINE FIXTURE READY
PIN
cat >proof/probe <<'PROBE'
#!/bin/bash
set -Eeuo pipefail
export SYSTEMD_PAGER=cat PAGER=cat
root=$(mktemp -d /tmp/ayus-proof.XXXXXXXX)
cd "$root"
chmod 755 .
touch proof
test "$(id -un)" = ayustest
test "$(systemd-detect-virt)" = kvm || test "$(systemd-detect-virt)" = qemu
cat > "$root/auth" <<'AUTH'
#!/bin/bash
exec /usr/bin/sudo -S -p '' "$@" <<<ILoveCandy
AUTH
chmod 700 "$root/auth"
send(){ curl -fsS -T "$root/proof" http://10.0.2.2:8071/proof; }
trap 'echo LAB_ERROR "$LINENO"; send || true' ERR
exec >>proof 2>&1
test "$(id -u)" != 0
test "$XDG_SESSION_TYPE" = wayland
echo "ACTUAL_PACKAGE_INVENTORY"
pacman -Q ayusos-apps ayusos-branding ayusos-control-center ayusos-icons limine-editor
pacman -Q limine-snapper-sync || true
pacman-conf --repo ayusos Server
pacman-conf --repo ayusos Server | grep -Fx 'https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/pacman-repo/x86_64'
kreadconfig6 --file kdeglobals --group Icons --key Theme
grep -nE '^Theme=' /etc/xdg/kdeglobals "$HOME/.config/kdeglobals" || true
grep -nE '^Image=' "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" || true
find /usr/local/share/wallpapers -name metadata.json | sort
ls -l "$HOME/.face" "$HOME/.config/ghostty" || true
echo "DIAGNOSTIC_INVENTORY_END"
send
pacman -Q ayusos-apps ayusos-control-center limine-editor ayusos-branding ayusos-icons paru flatpak
if [[ -d /sys/firmware/efi/efivars ]]; then
    pacman -Q cachyos-recovery
    ! pacman -Qq | grep -Fx cachyos-recovery-legacy
else
    pacman -Q cachyos-recovery-legacy
    ! pacman -Qq | grep -Fx cachyos-recovery
fi
echo FIRMWARE_RECOVERY_INSTALLED_PASS
installed=$(pacman -Qq)
for pkg in cachyos-calamares-next cachyos-installer-libs-next cachyos-calamares cachy-update arch-update; do
  if grep -Fxq "$pkg" <<<"$installed"; then exit 31; fi
done
grep -Fx 'ayusos-software|0.1.4' /usr/share/ayusos-software/build/version.tsv
test "$(kreadconfig6 --file kdeglobals --group Icons --key Theme)" = AyusOS
grep -Eq '^Image=file:///usr/local/share/wallpapers/org\.ayusos\.wallpaper\.quietud-de-jade(/|$)' "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc"
test "$(find /usr/local/share/wallpapers -name metadata.json | wc -l)" = 13
printf '%s  %s\n' 4d88b3a06fb127037ef19bc1a85406dae8575087a6985b63bef5eb7fbf6b63ba /usr/local/share/wallpapers/org.ayusos.wallpaper.quietud-de-jade/contents/images/3840x2160.png 5560a4d27ab386be42179d53c43e188800de50b56d3328e468b1985d8885dacc /usr/local/share/wallpapers/org.ayusos.wallpaper.quietud-de-jade/contents/images_dark/3840x2160.png | sha256sum -c -
cmp "$HOME/.face" /usr/share/ayusos/avatars/default.png
for id in arch-update arch-update-tray; do
  entry="/usr/local/share/applications/$id.desktop"
  [[ -f "$entry" ]] || entry="/usr/share/applications/$id.desktop"
  grep -Fxq 'NoDisplay=true' "$entry"
done
test -s "$HOME/.config/ghostty/config.ghostty"
echo UEFI_BASELINE_IDENTITY_PASS
send
pacman -Q limine-snapper-sync || test "$(findmnt -no FSTYPE /)" = ext4
pacman-conf --repo-list
pacman-conf --repo ayusos Server
systemctl --user is-active arch-update.timer
systemctl --user show arch-update.timer -p TimersMonotonic -p Unit
systemctl --user cat ayusos-software-resume.service
systemctl --user is-enabled arch-update.timer || systemctl --user is-enabled ayusos-software-check.timer
test "$(pgrep -fc '^(/usr/bin/)?ayusos-software-tray( |$)')" = 1
echo PROFILE_PASS
send
test "$(findmnt -no FSTYPE /)" = btrfs
test -d /sys/firmware/efi/efivars
# Only signed prerequisites for native GUI test; earlier exact UEFI run already
# proved full updates, both Flatpak scope updates, Paru and service restart.
"$root/auth" pacman -Syu --noconfirm --noprogressbar --needed python-gobject at-spi2-core ydotool
"$root/auth" pacman -Dk
grep -Fx 'ayusos-software|0.1.4' /usr/share/ayusos-software/build/version.tsv
pacman -Q ayusos-control-center | grep -E '^ayusos-control-center 1\.0\.0-13\.'
echo NATIVE_TEST_PREREQUISITES_PASS
export GNUPGHOME="$root/gnupg"
install -d -m700 "$GNUPGHOME"
gpg --batch --passphrase '' --quick-generate-key 'Disposable Flatpak' ed25519 sign 0
fingerprint=$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1=="fpr" {print $10;exit}')
gpg --batch --export "$fingerprint" > lab-key.gpg
mkdir -p "$root/runtime/files" "$root/runtime/usr/share/ayusos-plan" "$root/app/files/bin" "$root/app/export"
printf 'fixture\n' > "$root/runtime/usr/share/ayusos-plan/value"
cat > "$root/runtime/metadata" <<'META'
[Runtime]
name=org.ayusos.PlanRuntime
runtime=org.ayusos.PlanRuntime/x86_64/stable
sdk=org.ayusos.PlanRuntime/x86_64/stable
META
flatpak build-export --runtime --arch=x86_64 --gpg-sign="$fingerprint" \
    --gpg-homedir="$GNUPGHOME" "$root/repo" "$root/runtime" stable
build_app() {
    local version=$1 permissions=$2
    printf '#!/bin/sh\n# test fixture %s\nexit 0\n' "$version" > "$root/app/files/bin/fixture"
    chmod 755 "$root/app/files/bin/fixture"
    cat > "$root/app/metadata" <<META
[Application]
name=org.ayusos.PlanApp
runtime=org.ayusos.PlanRuntime/x86_64/stable
sdk=org.ayusos.PlanRuntime/x86_64/stable
command=fixture
[Context]
sockets=wayland;
filesystems=$permissions;
META
    flatpak build-export --arch=x86_64 --gpg-sign="$fingerprint" \
      --gpg-homedir="$GNUPGHOME" "$root/repo" "$root/app" stable
    flatpak build-update-repo --gpg-sign="$fingerprint" --gpg-homedir="$GNUPGHOME" "$root/repo"
}
build_app 1 home
# A distinct unused runtime is installed only through a synthetic app dependency.
cp -a "$root/runtime" "$root/unused-runtime"
sed -i "s/PlanRuntime/UnusedRuntime/g" "$root/unused-runtime/metadata"
flatpak build-export --runtime --arch=x86_64 --gpg-sign="$fingerprint" --gpg-homedir="$GNUPGHOME" "$root/repo" "$root/unused-runtime" stable
cp -a "$root/app" "$root/unused-app"
sed -i "s/PlanApp/UnusedApp/g;s/PlanRuntime/UnusedRuntime/g" "$root/unused-app/metadata"
flatpak build-export --arch=x86_64 --gpg-sign="$fingerprint" --gpg-homedir="$GNUPGHOME" "$root/repo" "$root/unused-app" stable
flatpak build-update-repo --gpg-sign="$fingerprint" --gpg-homedir="$GNUPGHOME" "$root/repo"

# Install user dependency first: user Flatpak may otherwise reuse the already-installed system runtime.
for scope in user system; do
  pre=()
  if [[ $scope == system ]]; then pre=("$root/auth"); fi
  "${pre[@]}" flatpak --"$scope" remote-add --gpg-import="$root/lab-key.gpg" ayus-lab "file://$root/repo"
  "${pre[@]}" flatpak --"$scope" install --noninteractive ayus-lab runtime/org.ayusos.PlanRuntime/x86_64/stable app/org.ayusos.PlanApp/x86_64/stable
  "${pre[@]}" flatpak --"$scope" install --noninteractive ayus-lab app/org.ayusos.UnusedApp/x86_64/stable
  "${pre[@]}" flatpak --"$scope" uninstall --noninteractive app/org.ayusos.UnusedApp/x86_64/stable
  flatpak --"$scope" info runtime/org.ayusos.UnusedRuntime/x86_64/stable
  ! flatpak --"$scope" pin | grep -F org.ayusos.UnusedRuntime
  flatpak --"$scope" info runtime/org.ayusos.PlanRuntime/x86_64/stable
  flatpak --"$scope" info app/org.ayusos.PlanApp/x86_64/stable
  echo UNUSED_RUNTIME_FIXTURE_PASS "$scope"
done
unset GNUPGHOME
for scope in system user; do flatpak --"$scope" info --show-commit org.ayusos.PlanApp >"flatpak-$scope-before"; done
echo FLATPAK_FIXTURES_PRESENT
send
set +e
trap - ERR
status=0
(
set -Eeuo pipefail
trap 'echo PHASE_3_ERROR "$LINENO"; tail -40 center.log || true' ERR
# This is a disposable VM, not a customer's configuration.
systemd-detect-virt --vm
test "$(id -un)" = ayustest
test "$(findmnt -no FSTYPE /)" = btrfs
pkg=cachyos-mirrorlist
path=/etc/pacman.d/$pkg
pacman -Qoq "$path" | grep -Fx "$pkg"
pacman-conf --repo-list | grep -Fx cachyos
"$root/auth" cp "$path" original-mirror
restored=false
restore_mirror(){
    if ! "$restored"; then
        "$root/auth" install -m644 original-mirror "$path" || return 1
        if [[ -f original-pacnew ]]; then "$root/auth" mv original-pacnew "$path.pacnew" || return 1; fi
        cmp original-mirror "$path" || return 1
        restored=true
    fi
}
trap 'rc=$?; trap - EXIT; restore_mirror || rc=1; exit "$rc"' EXIT
if [[ -f "$path.pacnew" ]]; then "$root/auth" mv "$path.pacnew" original-pacnew; fi
printf '%s\n' '# AyusOS isolated guided mirror fixture' 'Server = https://cdn77.cachyos.org/repo/$arch/$repo' >fixture-mirror
"$root/auth" install -m644 fixture-mirror "$path"
pacman-conf --repo cachyos Server | grep -Fx 'https://cdn77.cachyos.org/repo/x86_64/cachyos'
pacman-conf --repo-list >repo-before
pacman-conf | grep SigLevel >sig-before
pacman -Q >pkg-before
sha256sum /etc/pacman.conf >main-before
"$root/auth" modprobe uinput
"$root/auth" install -d -o "$(id -un)" -g "$(id -gn)" /run/desktop
printf '%s' ILoveCandy >/run/desktop/credential
chmod 600 /run/desktop/credential
"$root/auth" ydotoold --socket-path=/run/lab-input --socket-own="$(id -u):$(id -g)" --socket-perm=0600 >ydotool.log 2>&1 &
for n in {1..30}; do test -S /run/lab-input && break; sleep 1; done
test -S /run/lab-input
export YDOTOOL_SOCKET=/run/lab-input QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1
systemctl --user import-environment QT_LINUX_ACCESSIBILITY_ALWAYS_ON
systemctl --user restart plasma-polkit-agent.service
systemctl --user is-active plasma-polkit-agent.service
curl -fsS http://10.0.2.2:8071/center -o center.py
curl -fsS http://10.0.2.2:8071/center-check -o center.sha
sha256sum -c center.sha
echo GUI_GUIDED_REPAIR_STARTED
send
QT_QPA_PLATFORM=wayland ayusos-control-center >center.log 2>&1 &
center_pid=$!
click(){ python center.py "$@"; sleep 1; }
click 'Repositorios'
click 'Reparar servidores oficiales'
click "Revisar $path"
click 'Más tarde'
cmp fixture-mirror "$path"
pacman -Q | cmp - pkg-before
sha256sum -c main-before
pacman-conf --repo-list | cmp - repo-before
pacman-conf | grep SigLevel | cmp - sig-before
echo GUIDED_REPAIR_DEFER_PRESERVED_PASS
click "Revisar $path"
click 'Añadir alternativa verificada'
click auth
click wait 'Servidor alternativo verificado'
python3 - "$path" <<'PYGUIDE'
from pathlib import Path
import sys
p=Path(sys.argv[1])
before=Path("fixture-mirror").read_bytes()
after=p.read_bytes()
assert after.startswith(before),after
tail=after[len(before):]
assert tail in (b"\n# Alternativa oficial verificada por AyusOS\nServer = https://mirror.cachyos.org/repo/$arch/$repo\n",b"\n# Alternativa oficial verificada por AyusOS\nServer = https://download.cachyos.org/repo/$arch/$repo\n"),tail
print("GUIDED_OFFICIAL_MIRROR_APPLIED",tail.decode())
PYGUIDE
hash=$(sha256sum fixture-mirror|cut -d' ' -f1)
backup="/var/lib/ayusos/config-revisions/$pkg.anterior-$hash"
"$root/auth" cmp fixture-mirror "$backup"
test "$("$root/auth" stat -c '%u:%a' "$backup")" = 0:600
sha256sum -c main-before
pacman-conf --repo-list | cmp - repo-before
pacman-conf | grep SigLevel | cmp - sig-before
pacman -Q | cmp - pkg-before
test ! -e /var/lib/pacman/db.lck
echo GUIDED_REPAIR_BACKUP_AND_NO_MUTATION_PASS
send
# Restore exactly the synthetic fixture's original list for later maintenance.
restore_mirror
echo GUIDED_REPAIR_ORIGINAL_MIRROR_RESTORED_PASS
send
click Close
pacman -Qe | sort >explicit-before
for n in 1 2 3 4 5; do "$root/auth" touch "/var/cache/pacman/pkg/ayuslab-$n-1-any.pkg.tar.zst"; done
click Mantenimiento
click 'Realizar mantenimiento'
click 'Confirmar limpieza'
click auth
click wait 'Limpieza completada'
test "$(find /var/cache/pacman/pkg -name 'ayuslab-*' | wc -l)" = 3
pacman -Qe | sort | cmp - explicit-before
pacman -Q ayusos-apps ayusos-control-center
for scope in system user; do
  flatpak --"$scope" info --show-commit org.ayusos.PlanApp | cmp - "flatpak-$scope-before"
  flatpak --"$scope" info runtime/org.ayusos.PlanRuntime/x86_64/stable
  ! flatpak --"$scope" info runtime/org.ayusos.UnusedRuntime/x86_64/stable
  echo GUI_COMBINED_FLATPAK_SCOPE_PASS "$scope"
done
test ! -e /var/lib/pacman/db.lck
echo GUI_COMBINED_MAINTENANCE_PASS
send
kill "$center_pid" || true
)
if [[ $? != 0 ]]; then status=1;fi
send
if [[ $status == 0 ]]; then echo LAB_PASS; else echo LAB_ERROR; fi
send
PROBE
python3 - <<'PYLOCK'
from pathlib import Path
p=Path("proof/probe")
source=p.read_text()
anchor='echo "DIAGNOSTIC_INVENTORY_END"'
assert anchor in source
rows=[]
for line in Path("staging/inventory.tsv").read_text().splitlines():
    name,version,filename,sha=line.split("|")
    stmt=f'test "$(pacman -Q {name})" = "{name} {version}"'
    if name=="limine-snapper-sync":
        stmt='if [[ $(findmnt -no FSTYPE /) == btrfs ]]; then '+stmt+'; fi'
    rows.append(stmt)
p.write_text(source.replace(anchor,anchor+"\n"+"\n".join(rows)))
PYLOCK
bash -n proof/probe
sha256sum proof/probe | sed 's@proof/probe@lab.sh@' >proof/check
sed 's/range(40)/range(160) if mode=="wait" else range(40)/' tests/config-lab/center.py >proof/center
sha256sum proof/center | sed 's@proof/center@center.py@' >proof/center-check
cat >proof/launch <<'LAUNCH'
#!/bin/bash
set -Eeuo pipefail
sha256sum -c lab.sha
echo PROBE_HASH_PASS
exec bash lab.sh
LAUNCH
cat >proof/diag <<'DIAG'
#!/bin/bash
{
  echo 'CALAMARES_LOGS'
  sudo find /root/.cache /var/log /tmp /home -maxdepth 5 -type f \( -iname '*calamares*.log' -o -path '*/calamares/session.log' \) -print -exec tail -350 {} \; 2>/dev/null || true
  echo 'BOOTLOADER_SCRIPT'
  sudo cat /etc/calamares/scripts/bootloader-post-setup
  echo 'JOURNAL'
  sudo journalctl -b --no-pager -n 900
} > /tmp/installer.log 2>&1
curl -fsS -T /tmp/installer.log http://10.0.2.2:8071/installer-log
DIAG
cat >proof/server.py <<'PY'
from http.server import HTTPServer,BaseHTTPRequestHandler
from pathlib import Path
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path not in ('/probe','/check','/diag','/launch','/pin-online','/center','/center-check'): return self.send_error(404)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(Path(self.path[1:]).read_bytes())
    def do_PUT(self):
        n=int(self.headers['Content-Length'])
        names={'/proof':'guest.log','/installer-log':'installer.log','/snapshot':'snapshot.log'}
        if self.path not in names or not 0<n<8000000: return self.send_error(400)
        Path('temp').write_bytes(self.rfile.read(n))
        Path('temp').replace(names[self.path])
        self.send_response(200)
        self.end_headers()
HTTPServer(('127.0.0.1',8071),Handler).serve_forever()
PY
(cd proof && python server.py) &
trap 'tail -80 proof/guest.log || true; tail -100 proof/installer.log || true; cat proof/snapshot.log || true' EXIT
cat > /tmp/plasma-check <<'PLASMA'
    qt_send_key_combo "alt-f2"
    qt_wait_for_seconds 2
    qt_send_string_return "ghostty -e bash --norc"
    qt_wait_for_seconds 5
    qt_send_string_return 'curl -fsS http://10.0.2.2:8071/probe -o lab.sh'
    qt_wait_for_seconds 2
    qt_send_string_return 'curl -fsS http://10.0.2.2:8071/check -o lab.sha'
    qt_wait_for_seconds 2
    qt_send_string_return 'curl -fsS http://10.0.2.2:8071/launch -o launch.sh'
    qt_wait_for_seconds 2
    qt_send_string_return 'bash launch.sh'
    qt_wait_for_seconds 8
    auth=0
    for n in {1..240}; do
        if grep -qs LAB_ERROR "$PROOF_DIR/guest.log"; then break; fi
        if grep -qs LAB_PASS "$PROOF_DIR/guest.log"; then
            break
        fi
        if grep -qs GUI_GUIDED_REPAIR_STARTED "$PROOF_DIR/guest.log" && ((n%3==0)); then
            qt_screenshot_ppm "guided-ui"
            printf -v idx '%04d' "$QT_SCREENSHOT_COUNT"
            img="$QT_RESULTS/screenshot_${idx}_guided-ui.ppm"
            magick "$img" "$QT_RESULTS/guided-ui-$n.png"
        fi
        qt_wait_for_seconds 5
    done
    qt_send_key_combo "alt-f4"
PLASMA
sed -i '/^    test_limine_editor_window "test_limine_editor_installed"/r /tmp/plasma-check' testcases/cachyos/dailylive/test_install_calamares
grep -F 'bash launch.sh' testcases/cachyos/dailylive/test_install_calamares
export AYUSOS_VM_PROOF="$(mktemp)"
./quicktest/quicktest test_install_calamares cachyos dailylive
grep -Fxq "$TEST_BOOTLOADER/$TEST_FILESYSTEM" "$AYUSOS_VM_PROOF"
grep -Fx LAB_PASS proof/guest.log
grep -Fx GUIDED_REPAIR_BACKUP_AND_NO_MUTATION_PASS proof/guest.log
grep -Fx GUIDED_REPAIR_ORIGINAL_MIRROR_RESTORED_PASS proof/guest.log
grep -Fx GUI_COMBINED_FLATPAK_SCOPE_PASS\ system proof/guest.log
grep -Fx GUI_COMBINED_FLATPAK_SCOPE_PASS\ user proof/guest.log
grep -Fx GUI_COMBINED_MAINTENANCE_PASS proof/guest.log
