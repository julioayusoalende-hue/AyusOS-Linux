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
grep -nE '^Image=' || true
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
# Lab-only prerequisites use the official signed canonical repositories.
"$root/auth" cp /etc/pacman.d/ayusos.conf "$root/canonical-ayusos.conf"
restore_public(){ "$root/auth" install -o root -g root -m644 "$root/canonical-ayusos.conf" /etc/pacman.d/ayusos.conf; }
trap 'rc=$?; restore_public || rc=1; exit "$rc"' EXIT
sed 's@/pacman-repo/\$arch@/fb8f17857c2a732a40db606edbe2a37867595fb5/$arch@' "$root/canonical-ayusos.conf" >"$root/signed-pinned.conf"
"$root/auth" install -o root -g root -m644 "$root/signed-pinned.conf" /etc/pacman.d/ayusos.conf
pacman-conf --repo ayusos Server | grep -Fx 'https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/fb8f17857c2a732a40db606edbe2a37867595fb5/x86_64'
"$root/auth" pacman -Syu --noconfirm --noprogressbar --needed base-devel curl
restore_public
trap - EXIT
"$root/auth" pacman -Dk
echo NATIVE_TEST_PREREQUISITES_PASS
send
units=()
for unit in arch-update.timer ayusos-software-check.timer; do
  if systemctl --user is-active "$unit"; then
    units+=("$unit")
    systemctl --user stop "$unit"
  fi
done
finish() {
  rc=$?
  trap - EXIT
  for unit in "${units[@]}"; do systemctl --user start "$unit" || rc=1; done
  if ((rc!=0)); then echo LAB_ERROR "$rc"; else echo LAB_PASS; fi
  send || true
  exit "$rc"
}
trap finish EXIT
for item in native-package.sh native-range.sh native-scripts.sha candidate.tar candidate.sha; do
  curl -fsS "http://10.0.2.2:8071/$item" -o "$item"
done
sha256sum -c native-scripts.sha
sha256sum -c candidate.sha
mkdir candidate
tar -xf candidate.tar -C candidate
# Capture existing graphical settings before the real package upgrade.
for item in "$HOME/.config/kdeglobals" "$HOME/.config/dolphinrc" "$HOME/.config/ghostty/config.ghostty" "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" "$HOME/.config/arch-update/arch-update.conf"; do
  [[ ! -f "$item" ]] || sha256sum "$item"
done >config-before
"$root/auth" bash native-package.sh "$root"
sha256sum -c config-before
pacman-conf --repo ayusos Server | grep -Fx 'https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/pacman-repo/x86_64'
test ! -e /var/lib/pacman/db.lck
echo CANDIDATE_USER_SETTINGS_PRESERVED_PASS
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
cp tests/rolling25/http416-native-package.sh proof/native-package.sh
cp tests/rolling25/http416-native-range.sh proof/native-range.sh
(cd proof && sha256sum native-package.sh native-range.sh >native-scripts.sha)
tar -cf proof/candidate.tar -C candidate-bundle .
(cd proof && sha256sum candidate.tar >candidate.sha)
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
        if self.path not in ('/probe','/check','/diag','/launch','/pin-online','/native-package.sh','/native-range.sh','/native-scripts.sha','/candidate.tar','/candidate.sha'): return self.send_error(404)
        self.send_response(200)
        self.end_headers()
        with Path(self.path[1:]).open('rb') as f:
            import shutil
            shutil.copyfileobj(f,self.wfile)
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
    if ! grep -Fxq LAB_PASS "$PROOF_DIR/guest.log"; then return 1; fi
    qt_send_string_return "cachyos-pi --updates"
    qt_wait_for_text "native-updates" "Actualizaciones\\|AyusOS Software" 12 4 || return 1
    qt_screenshot_ppm "candidate-software-native"
    qt_echo "NATIVE_CANDIDATE_SOFTWARE_UI_PASS"
    printf "%s\n" NATIVE_CANDIDATE_SOFTWARE_UI_PASS >"$PROOF_DIR/ui-proof.log"
    qt_send_key_combo "alt-f4"
PLASMA
sed -i '/^    test_limine_editor_window "test_limine_editor_installed"/r /tmp/plasma-check' testcases/cachyos/dailylive/test_install_calamares
grep -F 'bash launch.sh' testcases/cachyos/dailylive/test_install_calamares
export AYUSOS_VM_PROOF="$(mktemp)"
./quicktest/quicktest test_install_calamares cachyos dailylive
grep -Fxq "$TEST_BOOTLOADER/$TEST_FILESYSTEM" "$AYUSOS_VM_PROOF"
grep -Fx LAB_PASS proof/guest.log
grep -Fx CANDIDATE_SIGNED_PACKAGE_UPGRADE_PASS proof/guest.log
grep -E '^NATIVE_LANDLOCK_ABI [1-9][0-9]*$' proof/guest.log
grep -Fx NATIVE_FULL_PACMAN_SANDBOX_CONFIG_PASS proof/guest.log
grep -Fx NATIVE_HTTP416_ALPM_SIGNED_RECOVERY_PASS proof/guest.log
grep -Fx NATIVE_CONFIGURATION_PRESERVED_PASS proof/guest.log
grep -Fx CANDIDATE_USER_SETTINGS_PRESERVED_PASS proof/guest.log
grep -Fx NATIVE_CANDIDATE_SOFTWARE_UI_PASS proof/ui-proof.log
