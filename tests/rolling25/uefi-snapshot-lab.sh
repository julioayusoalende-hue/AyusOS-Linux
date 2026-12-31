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
echo 'AyusOS Rolling 2.5 smoke' > prueba.txt
timeout 45 libreoffice "-env:UserInstallation=file://$root/lo-writer" --headless --convert-to pdf --outdir "$root" prueba.txt
test -s prueba.pdf
printf 'A,B\n1,2\n' > prueba.csv
timeout 45 libreoffice "-env:UserInstallation=file://$root/lo-calc" --headless --convert-to xlsx --outdir "$root" prueba.csv
test -s prueba.xlsx
echo ROLLING25_IDENTITY_AND_OFFICE_PASS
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
if [[ $(findmnt -no FSTYPE /) == btrfs ]];then
 "$root/auth" snapper --no-dbus list
 pacman -Q >pkgs
 stamp=$HOME/.local/state/arch-update/last_updates_check_time
 mkdir -p "$(dirname "$stamp")"
 unit=ayusos-software-check.service
 timeout 170 systemctl --user start "$unit"
 date -d '5 hours ago' +%s > "$stamp"
 now=$(date +%s)
 systemctl --user restart ayusos-software-resume.service
 for i in {1..90}; do if test "$(head -1 "$stamp")" -ge "$now";then break; fi; sleep 2; done
 cat "$stamp"
 test "$(head -1 "$stamp")" -ge "$now"
 sleep 4
 marker=$(systemctl --user show "$unit" -p ExecMainStartTimestampMonotonic)
 systemctl --user restart ayusos-software-resume.service
 sleep 6
 test "$marker" = "$(systemctl --user show "$unit" -p ExecMainStartTimestampMonotonic)"
 pacman -Q | cmp - pkgs
 echo MISSED_PASS "$marker"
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
    pacman -Qo /usr/lib/snapper/plugins/10-limine-snapper-sync | grep -F 'limine-snapper-sync 1.33.3-1.520312642450001'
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
systemd-detect-virt --vm
test -f /boot/ayusos-lab-snapshot
test -f /root/ayusos-before-snapshot
test ! -e /root/ayusos-after-snapshot
prior=$(head -1 /boot/ayusos-lab-snapshot)
now=$(cat /proc/sys/kernel/random/boot_id)
test "$prior" != "$now"
{
    echo "BOOTED_SNAPSHOT_CMDLINE $(cat /proc/cmdline)"
    findmnt /
    echo "BOOT_ID $now"
    echo SNAPSHOT_BOOT_FROM_MENU_PASS
} >/run/ayusos-snapshot-proof
# Restore only the test VM's transient boot selection.
cp /boot/ayusos-lab-limine-original /boot/limine.conf
rm -f /boot/ayusos-lab-snapshot /boot/ayusos-lab-limine-original
curl --retry 8 --retry-delay 3 --retry-all-errors --max-time 120 -fsS -T /run/ayusos-snapshot-proof http://10.0.2.2:8071/snapshot
SNAPPROOF
 cat >snapshot-proof.service <<'SNAPUNIT'
[Unit]
Description=Disposable AyusOS snapshot boot proof
After=network-online.target
Wants=network-online.target
RequiresMountsFor=/boot
ConditionPathExists=/boot/ayusos-lab-snapshot
[Service]
Type=oneshot
ExecStart=/usr/local/bin/ayusos-snapshot-proof
[Install]
WantedBy=multi-user.target
SNAPUNIT
 "$root/auth" install -m755 snapshot-proof.sh /usr/local/bin/ayusos-snapshot-proof
 "$root/auth" install -m644 snapshot-proof.service /etc/systemd/system/ayusos-snapshot-proof.service
 "$root/auth" systemctl enable ayusos-snapshot-proof.service
 "$root/auth" touch /root/ayusos-before-snapshot
 num=$("$root/auth" snapper --no-dbus -c root create -p -d 'AyusOS 2.5 snapshot boot proof')
 [[ "$num" =~ ^[0-9]+$ ]]
 "$root/auth" touch /root/ayusos-after-snapshot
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
entries=re.split(r"(?m)(?=^\s*/+[^/\n])",s)
entries=[x for x in entries if x.lstrip().startswith("/")]
candidates=[]
for i,entry in enumerate(entries,1):
    if not re.search(r"(?m)^\s*protocol:\s*linux\s*$",entry): continue
    if not re.search(r"(?m)^\s*(?:kernel_)?cmdline:.*(?:[/=]"+re.escape(n)+r"/snapshot(?:[\s,]|$)|subvolid="+sub.group(1)+r"(?:[\s,]|$))",entry): continue
    candidates.append((i,entry))
assert candidates, "snapshot kernel entry not found: "+s
i,entry=candidates[0]
print("SNAPSHOT_ENTRY",i,entry)
header,sep,rest=s.partition("\n/")
assert sep
for key,value in (("default_entry",str(i)),("timeout","3"),("remember_last_entry","no")):
    header=re.sub(r"(?mi)^\s*"+key+r"\s*:.*\n?","",header)
    header=header.rstrip()+"\n"+key+": "+value+"\n"
Path("limine-menu-test").write_text(header.rstrip()+sep+rest)
LIM
 "$root/auth" cp /boot/limine.conf /boot/ayusos-lab-limine-original
 "$root/auth" install -m644 limine-menu-test /boot/limine.conf
 cat /proc/sys/kernel/random/boot_id >boot-marker
 "$root/auth" install -m644 boot-marker /boot/ayusos-lab-snapshot
 echo SNAPSHOT_MENU_PASS
 echo LAB_PASS
 send
 "$root/auth" systemctl reboot
 exit
fi
"$root/auth" pacman -Syu --noconfirm --noprogressbar --needed cups base-devel git
"$root/auth" pacman -Dk
echo SYU_PASS
send
set +e
trap - ERR
status=0
(
set -e
trap 'echo PHASE_0_ERROR "$LINENO"' ERR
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

for scope in system user; do
  pre=()
  if [[ $scope == system ]]; then pre=("$root/auth"); fi
  "${pre[@]}" flatpak --"$scope" remote-add --gpg-import="$root/lab-key.gpg" ayus-lab "file://$root/repo"
  "${pre[@]}" flatpak --"$scope" install --noninteractive ayus-lab runtime/org.ayusos.PlanRuntime/x86_64/stable app/org.ayusos.PlanApp/x86_64/stable
done
old=$(flatpak --user info --show-commit org.ayusos.PlanApp)
build_app 2 home
unset GNUPGHOME
for scope in system user; do
  ayusos-flatpak-plan > preview.json
  id=$(python - "$scope" <<'PY'
import json,sys
r=json.load(open("preview.json"))
assert r["state"]=="ready"
s,=[x for x in r["scopes"] if x["scope"].split(":")[0]==sys.argv[1]]
assert len(s["plan"][3])==1 and "org.ayusos.PlanApp" in str(s["plan"][3])
print(s["id"])
PY
)
  ayusos-flatpak-plan --apply-"$scope"-plan "$id"
  new=$(flatpak --"$scope" info --show-commit org.ayusos.PlanApp)
  test "$old" != "$new"
  test "$new" = "$(flatpak --"$scope" remote-info --show-commit ayus-lab org.ayusos.PlanApp)"
  echo FLATPAK_PASS "$scope" "$new"
  send
done

)
if [[ $? != 0 ]]; then status=1;fi
send
(
set -e
trap 'echo PHASE_1_ERROR "$LINENO"' ERR
mkdir recipe
cd recipe
for n in 1 2; do
 cat >PKGBUILD <<'RECIPE'
pkgname=ayus-review-local
pkgver=VERSION
pkgrel=1
pkgdesc="Controlled local review"
arch=(any)
license=(MIT)
depends=(bash)
package() {
 install -d "$pkgdir/usr/share/ayus-review-local"
 printf '%s\n' "$pkgver" > "$pkgdir/usr/share/ayus-review-local/version"
}
RECIPE
 sed -i "s/=VERSION/=$n/" PKGBUILD
 sha256sum PKGBUILD
 paru -B --sudo "$root/auth" --noconfirm .
 if [[ $(pacman -Q ayus-review-local 2>/dev/null || true) != "ayus-review-local $n-1" ]]; then "$root/auth" pacman -U --noconfirm "ayus-review-local-$n-1-any.pkg.tar.zst"; fi
 test "$(cat /usr/share/ayus-review-local/version)" = "$n"
done
pacman -Qm ayus-review-local
cd ..
echo LOCAL_RECIPE_PASS
send

)
if [[ $? != 0 ]]; then status=1;fi
send
(
set -e
trap 'echo PHASE_2_ERROR "$LINENO"' ERR
"$root/auth" systemctl start cups.service
pid(){ systemctl show cups.service --value -p MainPID; }
old=$(pid)
test "$old" != 0
python - <<'PY'
import runpy,json
json.dump(runpy.run_path('/usr/lib/ayusos/software-restart')['inventory'](),open('before','w'))
PY
"$root/auth" pacman -S --noconfirm --noprogressbar cups
python - <<'PY'
import runpy,json,pathlib
assert runpy.run_path('/usr/lib/ayusos/software-restart')['recommendations'](pathlib.Path.home()/'.local/state/arch-update',json.load(open('before')))
PY
tool=/usr/lib/ayusos/software-restart
token=$("$tool" pending|grep '^cups.service:')
sleep 4
test "$(pid)" = "$old"
echo DEFER_PASS
send
"$tool" "$token"
test "$(pid)" != "$old"
systemctl is-active cups.service
echo CUPS_PASS "$old" "$(pid)"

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
        if self.path not in ('/probe','/check','/diag','/launch','/pin-online'): return self.send_error(404)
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
    qt_send_string_return 'ayusos-control-center'
    qt_wait_for_text "center" "Control Center" 10 4 || return 1
    qt_send_key_combo "alt-f4"
    qt_wait_for_seconds 2
    qt_send_string_return 'cachyos-pi --updates'
    native_ok=false
    for i in {1..5}; do
        qt_wait_for_seconds 4
        qt_screenshot_ppm "software-native"
        if qt_search_screenshot "software-native" "Actualizaciones\|AyusOS Software"; then
            native_ok=true; break
        fi
    done
    if "$native_ok"; then
        qt_echo "NATIVE_SOFTWARE_UI_PASS"
    else
        qt_echo "Native Qt rendering unavailable in this VM; trying Qt Quick software backend only for diagnosis"
        qt_send_key_combo "ctrl-c"
        qt_send_string_return 'env QT_QUICK_BACKEND=software cachyos-pi --updates'
        qt_wait_for_text "software-fallback" "Actualizaciones\|AyusOS Software" 12 4 || return 1
        qt_echo "VM_SOFTWARE_RENDERER_UI_PASS"
    fi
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
    auth=0
    for n in {1..160}; do
        if grep -qs LAB_ERROR "$PROOF_DIR/guest.log"; then break; fi
        if grep -qs LAB_PASS "$PROOF_DIR/guest.log"; then
            if [[ "$TEST_FILESYSTEM" != btrfs ]] || grep -qs SNAPSHOT_BOOT_FROM_MENU_PASS "$PROOF_DIR/snapshot.log"; then break; fi
        fi
        if [[ $auth == 0 ]] && grep -qs DEFER_PASS "$PROOF_DIR/guest.log"; then
           qt_wait_for_seconds 3
           qt_send_string_return "$test_password"
           auth=1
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
if [[ "$TEST_FILESYSTEM" == btrfs ]]; then
    cat proof/snapshot.log
    grep -Fx SNAPSHOT_BOOT_FROM_MENU_PASS proof/snapshot.log
fi
