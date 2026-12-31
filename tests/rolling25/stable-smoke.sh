#!/bin/bash
set -euo pipefail
test -c /dev/kvm
export PATH="$PWD/emulator:$PATH"
(cd staging && sha256sum -c SHA256SUMS)
# Test-only retry of the exact already built and validated candidate.
test "$(cat staging/source-commit.txt)" = "9a95195634205b4fc868dc042ad5c14637d7619f"
test "$(cat staging/ISO_BYTES)" = 7227963392
test "$(stat -c %s staging/*.iso)" = "7227963392"
test "$(sha256sum staging/*.iso | cut -d' ' -f1)" = "09ccaa2604548bfe39552817ddf61c22036fbaa801cd27f1843d321c505ba7df"
cmp staging/ayusos-repo-lock.json tests/rolling25/ayusos-repo-lock.json
cmp staging/installer-lock.tsv tests/rolling25/installer-lock.tsv
grep -Fx '18c2d20d6e56b0a7f0d017fc15adb767dd23c4b5d78e3560e5201ae48803e14d  -' staging/HTTP416_HELPER_SHA256
echo STABLE_NEW_ISO_PIN_PASS
echo "STABLE_EXACT_ISO_SHA $(sha256sum staging/*.iso)"
mkdir -p machines/cachyos-dailylive
mv staging/*.iso machines/cachyos-dailylive/
echo "boot=\"$TEST_FIRMWARE\"" >>machines/cachyos-dailylive.conf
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
sed 's@/pacman-repo/\$arch@/66d1c2e53e9cd8251a3db5c287ffa9223ce24382/$arch@' "$f" >/tmp/ayusos-fixture.conf
sudo install -m644 /tmp/ayusos-fixture.conf "$f"
pacman-conf --repo ayusos Server | grep -Fx 'https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/66d1c2e53e9cd8251a3db5c287ffa9223ce24382/x86_64'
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
send(){ curl --max-time 15 --retry 2 -fsS -T "$root/proof" http://10.0.2.2:8071/proof; }
trap 'echo LAB_ERROR "$LINENO"; send || true' ERR
exec >>proof 2>&1
echo STABLE_INSTALLED_PROBE_STARTED
send
test "$(id -un)" = ayustest
test "$(systemd-detect-virt)" = kvm || test "$(systemd-detect-virt)" = qemu
cat > "$root/auth" <<'AUTH'
#!/bin/bash
exec /usr/bin/sudo -S -p '' "$@" <<<ILoveCandy
AUTH
chmod 700 "$root/auth"
test "$(id -u)" != 0
echo "ACTUAL_SESSION_TYPE ${XDG_SESSION_TYPE:-unset}"
test "${XDG_SESSION_TYPE:-}" = wayland
echo "ACTUAL_PACKAGE_INVENTORY"
pacman -Q ayusos-apps ayusos-branding ayusos-control-center ayusos-icons limine-editor
if [[ $(findmnt -no FSTYPE /) == btrfs ]]; then pacman -Q limine-snapper-sync; fi
pacman-conf --repo ayusos Server | grep -Fx 'https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/pacman-repo/x86_64'
test ! -d /run/archiso/bootmnt
! test -e /etc/ayusos-testing
grep -Fx 'VERSION_ID="2.5"' /etc/os-release
test "$(findmnt -no TARGET --target /etc)" = /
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
pacman -Q ayusos-apps | grep -Fx 'ayusos-apps 2026.12.31.1-1.529521103080001'
pacman -Qoq /usr/lib/ayusos/software-commit | grep -Fx ayusos-apps
echo '18c2d20d6e56b0a7f0d017fc15adb767dd23c4b5d78e3560e5201ae48803e14d  /usr/lib/ayusos/software-commit' | sha256sum -c -
ldd /usr/lib/ayusos/software-commit >helper-libraries.txt
cat helper-libraries.txt
if grep -F 'not found' helper-libraries.txt; then echo LAB_ERROR HELPER_ABI; send; exit 1; fi
pacman-conf DownloadUser | grep -Fx alpm
if pacman-conf | grep -E '^DisableSandbox'; then echo LAB_ERROR SANDBOX_DISABLED; send; exit 1; fi
"$root/auth" cat /sys/kernel/security/lsm | tee installed-lsm.txt
grep -qw landlock installed-lsm.txt
# securityfs lsm has no trailing newline; keep the proof marker a separate line.
printf '\n'
echo STABLE_INSTALLED_HTTP416_HELPER_PASS
send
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
echo STABLE_BASELINE_IDENTITY_PASS
send
if [[ $(findmnt -no FSTYPE /) == btrfs ]]; then
    pacman -Q limine-snapper-sync
else
    test "$(findmnt -no FSTYPE /)" = ext4
    if pacman -Q limine-snapper-sync >/dev/null 2>&1; then echo LAB_ERROR UNEXPECTED_LIMINE_SNAPPER_EXT4; send; exit 1; fi
    echo BIOS_EXT4_NO_LIMINE_SNAPPER_PASS
fi
pacman-conf --repo-list
pacman-conf --repo ayusos Server
systemctl --user is-active arch-update.timer
systemctl --user show arch-update.timer -p TimersMonotonic -p Unit
systemctl --user cat ayusos-software-resume.service
systemctl --user is-enabled arch-update.timer || systemctl --user is-enabled ayusos-software-check.timer
test "$(pgrep -fc '^(/usr/bin/)?ayusos-software-tray( |$)')" = 1
echo PROFILE_PASS
send

printf 'AyusOS 2.5 estable\n' >prueba.txt
timeout 45 libreoffice "-env:UserInstallation=file://$root/lo-writer" --headless --convert-to pdf --outdir "$root" prueba.txt
test -s prueba.pdf
printf 'A,B\n1,2\n' >prueba.csv
timeout 45 libreoffice "-env:UserInstallation=file://$root/lo-calc" --headless --convert-to xlsx --outdir "$root" prueba.csv
test -s prueba.xlsx
pacman -Dk
echo STABLE_INSTALLED_IDENTITY_OFFICE_PASS
send
if [[ $(findmnt -no FSTYPE /) = ext4 ]]; then
  ! pacman -Qq | grep -Fx limine-snapper-sync
  echo LAB_PASS
  send
  exit
fi
test "$(findmnt -no FSTYPE /)" = btrfs
test -d /sys/firmware/efi/efivars
 "$root/auth" systemctl is-enabled limine-snapper-sync.service
 if "$root/auth" systemctl is-active limine-snapper-sync.service; then
    echo LIMINE_SNAPSHOT_WATCHER_ACTIVE
 else
    # This exact signed upstream package exits successfully without
    # optional inotifywait; its native Snapper plugin handles events.
    if command -v inotifywait; then echo 'Unexpected inactive watcher with inotifywait'; exit 1; fi
    "$root/auth" systemctl show limine-snapper-sync.service -p Result -p ExecMainStatus
    test "$("$root/auth" systemctl show limine-snapper-sync.service -p Result --value)" = success
    test "$("$root/auth" systemctl show limine-snapper-sync.service -p ExecMainStatus --value)" = 0
    "$root/auth" journalctl -b -u limine-snapper-sync.service --no-pager | tee watcher.log
    grep -F 'inotifywait is not installed. Falling back to Snapper plugin integration.' watcher.log
    test -x /usr/lib/snapper/plugins/10-limine-snapper-sync
    pacman -Qo /usr/lib/snapper/plugins/10-limine-snapper-sync | grep -F 'limine-snapper-sync 1.33.3-1.528639532580001'
    echo LIMINE_SNAPSHOT_PLUGIN_FALLBACK_PASS
 fi
 "$root/auth" snapper --no-dbus list-configs | grep -E '^[[:space:]]*root[[:space:]]'
 "$root/auth" bash -c 'grep -Fx "HOOKS+=(sd-btrfs-overlayfs)" /etc/mkinitcpio.conf.d/10-limine-snapper-sync.conf'
 "$root/auth" bash -c 'find /boot -type f -name "initramfs*" -print | while read -r img; do lsinitcpio "$img" || exit 1; done' >initramfs-list
 grep -i overlayfs initramfs-list
 echo LIMINE_SNAPSHOT_INITRAMFS_PASS
 # Only this disposable VM: stage a boot-time proof BEFORE taking
 # a snapshot, then boot the actual generated snapshot menu entry.
 cat >snapshot-proof.sh <<'SNAPPROOF'
#!/bin/bash
set -Eeuo pipefail
exec >/run/ayusos-snapshot-proof 2>&1
finish() {
    rc=$?
    trap - EXIT
    echo "SNAPSHOT_PROOF_EXIT $rc"
    journalctl -b --no-pager -u ayusos-snapshot-proof.service -u limine-snapper-sync.service | tail -100 || true
    curl --retry 8 --retry-delay 3 --retry-all-errors --max-time 120 -fsS -T /run/ayusos-snapshot-proof http://10.0.2.2:8071/snapshot || true
    exit "$rc"
}
trap finish EXIT
echo "BOOTED_SNAPSHOT_CMDLINE $(cat /proc/cmdline)"
findmnt /
findmnt /boot || true
ls -l /etc/ayusos-lab-before /etc/ayusos-lab-after /boot/ayusos-lab-snapshot /boot/ayusos-lab-limine-original || true
systemd-detect-virt --vm
test -f /boot/ayusos-lab-snapshot
readarray -t marker </boot/ayusos-lab-snapshot
prior=${marker[0]}
snap=${marker[1]}
[[ "$snap" =~ ^[0-9]+$ ]]
now=$(cat /proc/sys/kernel/random/boot_id)
echo "BOOT_ID $now, prior $prior, expected snapshot $snap"
test "$prior" != "$now"
grep -Eq "rootflags=[^ ]*subvol=[^ ]*/$snap/snapshot([[:space:],]|$)" /proc/cmdline
test -f /etc/ayusos-lab-before
test ! -e /etc/ayusos-lab-after
echo '18c2d20d6e56b0a7f0d017fc15adb767dd23c4b5d78e3560e5201ae48803e14d  /usr/lib/ayusos/software-commit' | sha256sum -c -
echo STABLE_SNAPSHOT_HTTP416_HELPER_PASS
# Restore only the test VM's transient boot selection.
cp /boot/ayusos-lab-limine-original /boot/limine.conf
cmp /boot/ayusos-lab-limine-original /boot/limine.conf
rm -f /boot/ayusos-lab-snapshot /boot/ayusos-lab-limine-original
echo SNAPSHOT_BOOT_FROM_MENU_PASS
SNAPPROOF
 cat >snapshot-proof.service <<'SNAPUNIT'
[Unit]
Description=Disposable AyusOS snapshot boot proof
After=local-fs.target network-online.target
Wants=network-online.target
RequiresMountsFor=/boot
[Service]
Type=oneshot
ExecStart=/usr/local/bin/ayusos-snapshot-proof
[Install]
WantedBy=multi-user.target
SNAPUNIT
 "$root/auth" install -m755 snapshot-proof.sh /usr/local/bin/ayusos-snapshot-proof
 "$root/auth" install -m644 snapshot-proof.service /etc/systemd/system/ayusos-snapshot-proof.service
 "$root/auth" systemctl enable ayusos-snapshot-proof.service
 "$root/auth" touch /etc/ayusos-lab-before
 num=$("$root/auth" snapper --no-dbus -c root create -p -d 'AyusOS 2.5 snapshot boot proof')
 [[ "$num" =~ ^[0-9]+$ ]]
 "$root/auth" touch /etc/ayusos-lab-after
 "$root/auth" btrfs subvolume show "/.snapshots/$num/snapshot" >subvol-info
 cat subvol-info
 subid=$(awk -F: '/Subvolume ID:/ {gsub(/[[:space:]]/,"",$2);print $2;exit}' subvol-info)
 [[ "$subid" =~ ^[0-9]+$ ]]
 found=false
 # Prove the automatic watcher or native Snapper plugin creates a
 # real menu entry; don't manually invoke sync and mask a failure.
 for i in {1..60}; do
     "$root/auth" cat /boot/limine.conf >limine-menu.txt
     if grep -Eq "(^|[=/])$num/snapshot([[:space:],]|$)|subvolid=$subid([[:space:],]|$)" limine-menu.txt; then
         found=true; break
     fi
     sleep 2
 done
 cat limine-menu.txt
 "$root/auth" journalctl -b --no-pager -u 'limine-snapper-*' -t limine-snapper-sync | tail -100 || true
 "$found"
 "$root/auth" limine-snapper-list
 echo AUTOMATIC_SNAPSHOT_MENU_GENERATION_PASS
 # Locate exact kernel entry by the root subvolume argument.
 # Limine's one-based index counts menu entries, including directories.
 python - "$num" <<'LIM'
import re,sys
from pathlib import Path
n=sys.argv[1]
sub=re.search(r"(?m)^\s*Subvolume ID:\s*(\d+)",Path("subvol-info").read_text())
assert sub, "no snapshot subvolume ID"
s=Path("limine-menu.txt").read_text()
entries=re.split(r"(?m)(?=^[ \t]*/+[^/\n])",s)
entries=[x for x in entries if x.lstrip().startswith("/")]
candidates=[]
stack=[]
def escape(name):
    return name.replace("\\","\\\\").replace("/","\\/").replace("#","\\#")
for entry in entries:
    title=re.match(r"^[ \t]*(/+)(\+?)([^\n]+)",entry)
    assert title
    depth=len(title.group(1))
    stack=stack[:depth-1]+[title.group(3).strip()]
    if not re.search(r"(?m)^[ \t]*protocol:[ \t]*linux[ \t]*$",entry): continue
    if not re.search(r"(?m)^[ \t]*(?:kernel_)?cmdline:.*(?:[/=]"+re.escape(n)+r"/snapshot(?:[\s,]|$)|subvolid="+sub.group(1)+r"(?:[\s,]|$))",entry): continue
    if stack[-1]!="linux-cachyos": continue
    candidates.append(("/".join(escape(part) for part in stack),entry))
assert len(candidates)==1, "snapshot kernel entry not unique: "+s
path,entry=candidates[0]
print("SNAPSHOT_ENTRY_PATH",path,entry)
header,sep,rest=s.partition("\n/")
assert sep
for key,value in (("default_entry",path),("timeout","no"),("remember_last_entry","no"),("quiet","no")):
    header=re.sub(r"(?mi)^[ \t]*"+key+r"[ \t]*:.*\n?","",header)
    header=header.rstrip()+"\n"+key+": "+value+"\n"
menu=sep+rest
# Expand the existing snapshot folder and selected snapshot directory, so
# the exact generated leaf is visible during the test-only paused menu.
menu=re.sub(r"(?m)^([ \t]*/{2})(?:\+)?(Snapshots)$",r"\1+\2",menu)
menu=re.sub(r"(?m)^([ \t]*/{3})(?:\+)?("+re.escape(n)+r"[^\n]*)$",r"\1+\2",menu)
Path("limine-menu-test").write_text(header.rstrip()+menu)
LIM
 "$root/auth" cp /boot/limine.conf /boot/ayusos-lab-limine-original
 "$root/auth" install -m644 limine-menu-test /boot/limine.conf
 { cat /proc/sys/kernel/random/boot_id; echo "$num"; } >boot-marker
 "$root/auth" install -m644 boot-marker /boot/ayusos-lab-snapshot
 echo "SNAPSHOT_ID $num"
 echo SNAPSHOT_MENU_PASS
 echo LAB_PASS
 send
 sync
 "$root/auth" systemctl reboot
 exit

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
cat >proof/launch <<'LAUNCH'
#!/bin/bash
set -Eeuo pipefail
printf "%s\n" STABLE_LAUNCH_STARTED >launch.log
curl --max-time 15 -fsS -T launch.log http://10.0.2.2:8071/launch-log
if ! sha256sum -c lab.sha >>launch.log 2>&1; then
  echo LAB_ERROR_PROBE_HASH >>launch.log
  curl --max-time 15 -fsS -T launch.log http://10.0.2.2:8071/launch-log
  exit 1
fi
echo PROBE_HASH_PASS >>launch.log
curl --max-time 15 -fsS -T launch.log http://10.0.2.2:8071/launch-log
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
        if self.path not in ('/probe','/check','/diag','/launch','/pin-online'): return self.send_error(404)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(Path(self.path[1:]).read_bytes())
    def do_PUT(self):
        n=int(self.headers['Content-Length'])
        names={'/proof':'guest.log','/installer-log':'installer.log','/snapshot':'snapshot.log','/launch-log':'launch.log'}
        if self.path not in names or not 0<n<8000000: return self.send_error(400)
        Path('temp').write_bytes(self.rfile.read(n))
        Path('temp').replace(names[self.path])
        self.send_response(200)
        self.end_headers()
HTTPServer(('127.0.0.1',8071),Handler).serve_forever()
PY
(cd proof && python server.py) &
trap 'cat proof/launch.log || true; tail -80 proof/guest.log || true; tail -100 proof/installer.log || true; cat proof/snapshot.log || true' EXIT
cat > /tmp/plasma-check <<'PLASMA'
    qt_send_key_combo "alt-f2"
    qt_wait_for_seconds 2
    qt_send_string_return "ghostty -e bash --norc"
    qt_wait_for_seconds 5
    qt_send_string_return 'ayusos-control-center'
    qt_wait_for_text "center" "Control Center" 10 4 || return 1
    qt_send_key_combo "alt-f4"
    qt_wait_for_seconds 2
    qt_send_string_return 'cachyos-pi --updates'
    qt_wait_for_text "software-native" "Actualizaciones\\|AyusOS Software" 12 4 || return 1
    qt_echo "NATIVE_SOFTWARE_UI_PASS"
    printf "%s\n" NATIVE_SOFTWARE_UI_PASS >"$PROOF_DIR/ui-proof.log"
    qt_send_key_combo "alt-f4"
    qt_wait_for_seconds 2
    qt_send_key_combo "ctrl-c"
    qt_send_string_return 'curl -fsS http://10.0.2.2:8071/probe -o lab.sh'
    qt_wait_for_seconds 2
    qt_send_string_return 'curl -fsS http://10.0.2.2:8071/check -o lab.sha'
    qt_wait_for_seconds 2
    qt_send_string_return 'curl -fsS http://10.0.2.2:8071/launch -o launch.sh'
    qt_wait_for_seconds 2
    qt_send_string_return 'bash launch.sh'
    qt_wait_for_seconds 8
    for n in {1..90}; do
        if grep -qs LAB_ERROR "$PROOF_DIR/guest.log"; then return 1; fi
        if grep -qs LAB_PASS "$PROOF_DIR/guest.log"; then break; fi
        if grep -qs LAB_ERROR "$PROOF_DIR/launch.log"; then return 1; fi
        if ((n % 10 == 0)); then qt_screenshot_ppm "proof-progress"; fi
        qt_wait_for_seconds 3
    done
    grep -Fxq LAB_PASS "$PROOF_DIR/guest.log" || return 1
    if [[ "$TEST_FILESYSTEM" != btrfs ]]; then qt_send_key_combo "alt-f4"; return 0; fi
    snap=$(awk '/^SNAPSHOT_ID /{print $2;exit}' "$PROOF_DIR/guest.log")
    [[ "$snap" =~ ^[0-9]+$ ]] || return 1
    # Real Limine menu, paused and expanded for test-only visibility.
    seen=false
    for n in {1..30}; do
        qt_wait_for_seconds 3
        qt_screenshot_ppm "snapshot-menu"
        printf -v idx '%04d' "$QT_SCREENSHOT_COUNT"
        img="$QT_RESULTS/screenshot_${idx}_snapshot-menu.ppm"
        magick "$img" "$QT_RESULTS/snapshot-menu-$n.png"
        if qt_search_screenshot "snapshot-menu" "Snapshots" &&
           qt_search_screenshot "snapshot-menu" "linux-cachyos" &&
           qt_search_screenshot "snapshot-menu" "$snap"; then
            seen=true; break
        fi
    done
    "$seen" || { qt_echo "Snapshot menu never became visible"; return 1; }
    qt_echo "VISIBLE_SNAPSHOT_MENU_PASS $snap"
    qt_send_key "enter"
    for n in {1..40}; do
        qt_wait_for_seconds 5
        qt_screenshot_ppm "snapshot-boot"
        printf -v idx '%04d' "$QT_SCREENSHOT_COUNT"
        img="$QT_RESULTS/screenshot_${idx}_snapshot-boot.ppm"
        magick "$img" "$QT_RESULTS/snapshot-boot-$n.png"
        if test -s "$PROOF_DIR/snapshot.log"; then break; fi
    done
    cat "$PROOF_DIR/snapshot.log" || return 1
    grep -Fxq SNAPSHOT_BOOT_FROM_MENU_PASS "$PROOF_DIR/snapshot.log" || return 1
    qt_echo "VISIBLE_SNAPSHOT_BOOT_AND_PROOF_PASS"
PLASMA
sed -i '/^    test_limine_editor_window "test_limine_editor_installed"/r /tmp/plasma-check' testcases/cachyos/dailylive/test_install_calamares
grep -F 'bash launch.sh' testcases/cachyos/dailylive/test_install_calamares
export AYUSOS_VM_PROOF="$(mktemp)"
./quicktest/quicktest test_install_calamares cachyos dailylive
grep -Fxq "$TEST_BOOTLOADER/$TEST_FILESYSTEM" "$AYUSOS_VM_PROOF"
grep -Fx LAB_PASS proof/guest.log
grep -Fx STABLE_INSTALLED_IDENTITY_OFFICE_PASS proof/guest.log
grep -Fx PROFILE_PASS proof/guest.log
grep -Fx STABLE_INSTALLED_HTTP416_HELPER_PASS proof/guest.log
grep -Fx NATIVE_SOFTWARE_UI_PASS proof/ui-proof.log
if [[ "$TEST_FILESYSTEM" == ext4 ]]; then grep -Fx BIOS_EXT4_NO_LIMINE_SNAPPER_PASS proof/guest.log; fi
if [[ "$TEST_FILESYSTEM" == btrfs ]]; then
    cat proof/snapshot.log
    grep -Fx SNAPSHOT_BOOT_FROM_MENU_PASS proof/snapshot.log
    grep -Fx STABLE_SNAPSHOT_HTTP416_HELPER_PASS proof/snapshot.log
fi
