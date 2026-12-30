#!/bin/bash
# Disposable installed Plasma only, never on a user's real session.
set -Eeuo pipefail
export SYSTEMD_PAGER=cat PAGER=cat
test "$(id -un)" = ayustest
test "$XDG_SESSION_TYPE" = wayland
case "$(systemd-detect-virt)" in kvm|qemu) ;; *) exit 1;; esac
root=$(mktemp -d /tmp/ayus-guided-mirror-vm.XXXXXXXX)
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
# Disposable installed guest only: install signed accessibility test tooling
# if not present, before recording the exact stable package baseline.
systemctl --user stop arch-update.timer || :
if ! command -v ydotoold >/dev/null || ! python3 -c 'import gi; gi.require_version("Atspi","2.0"); from gi.repository import Atspi' ; then
  cat >"$root/tooling.conf" <<'TOOL'
[options]
Architecture = auto
SigLevel = Required DatabaseOptional
DisableSandboxNetwork
[cachyos]
Server = https://mirror.cachyos.org/repo/$arch/$repo
[core]
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
[extra]
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
[multilib]
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
TOOL
  auth pacman --config "$root/tooling.conf" -Syu --noconfirm --needed ydotool python-gobject at-spi2-core
fi
command -v ydotoold
python3 -c 'import gi; gi.require_version("Atspi","2.0"); from gi.repository import Atspi'
# Validate original distribution and upgrade from the exact published packages.
auth pacman -U --noconfirm --noprogressbar "$root"/stable/*.pkg.tar.zst
grep -Fxq 'ayusos-software|0.1.3' /usr/share/ayusos-software/build/version.tsv
pacman -Q ayusos-control-center | grep -E '^ayusos-control-center 1\.0\.0-12\.'
pacman -Q ayusos-apps ayusos-branding ayusos-control-center ayusos-icons limine-editor limine-snapper-sync | tee stable-versions
pacman -Q ayusos-branding ayusos-icons limine-editor limine-snapper-sync > unchanged.before
before_theme=$(kreadconfig6 --file kdeglobals --group Icons --key Theme)
test -n "$before_theme"
# Actual ordinary Pacman upgrade from the disposable signed local channel.
candidate=("$root"/candidate/ayusos-apps-*.pkg.tar.zst "$root"/candidate/ayusos-control-center-*.pkg.tar.zst)
test "${#candidate[@]}" = 2
for f in "${candidate[@]}"; do
  test -f "$f"
  read -r name version < <(pacman -Qp "$f")
  current=$(pacman -Q "$name" | awk '{print $2}')
  test "$(vercmp "$version" "$current")" = 1
done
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
for f in "${candidate[@]}"; do
  test "$(pacman -Q "$(pacman -Qpq "$f")")" = "$(pacman -Qp "$f")"
  cmp "$f" "/var/cache/pacman/pkg/${f##*/}"
done
echo REAL_SIGNED_ORDINARY_UPDATE_PASS
grep -Fxq 'ayusos-software|0.1.4' /usr/share/ayusos-software/build/version.tsv
pacman -Q ayusos-control-center | grep -E '^ayusos-control-center 1\.0\.0-13\.'
pacman -Qi ayusos-apps | grep -F 'ayusos-control-center>=1.0.0-13'
pacman -T 'ayusos-control-center>=1.0.0-13'
echo CONTROL_CENTER_DEPENDENCY_PASS
pacman -Dk
pacman -Q ayusos-branding ayusos-icons limine-editor limine-snapper-sync > unchanged.after
cmp unchanged.before unchanged.after
test "$(kreadconfig6 --file kdeglobals --group Icons --key Theme)" = "$before_theme"
echo REAL_STABLE_UPGRADE_PASS
# Real user case, in this newly installed disposable VM:
# exact single active CDN77 and explicitly commented canonical server.
systemctl --user stop arch-update.timer || :
pkill -u "$UID" -x cachyos-pi || :
pkill -u "$UID" -f "^(/usr/bin/)?ayusos-control-center( |$)" || :
state="$HOME/.local/state/arch-update"
config="$HOME/.config/arch-update/arch-update.conf"
mkdir -p "$state" "$(dirname "$config")"
for i in {1..100}; do if flock -n "$state/consulta.lock" true; then break; fi; sleep .2; done
flock -n "$state/consulta.lock" true
test ! -e /var/lib/pacman/db.lck
test "$(pacman -Qoq /etc/pacman.d/cachyos-v3-mirrorlist)" = cachyos-v3-mirrorlist
auth cp -a /etc/pacman.conf "$root/original-pacman.conf"
auth cp -a /etc/pacman.d/cachyos-v3-mirrorlist "$root/original-v3"
auth cp -a /etc/hosts "$root/original-hosts"
if [[ -f "$config" ]]; then cp -a "$config" "$root/preferences.original"; fi
if [[ -e /etc/pacman.d/cachyos-v3-mirrorlist.pacnew ]]; then
  auth mv /etc/pacman.d/cachyos-v3-mirrorlist.pacnew "$root/original-v3.pacnew"
fi
# Deliberately model a missing system sync DB, not a local inventory loss.
# Test VM only; save any prior sync files and restore the exact original on exit.
mkdir "$root/original-sync"
for f in /var/lib/pacman/sync/cachyos-v3.db /var/lib/pacman/sync/cachyos-v3.db.sig; do
  if [[ -e "$f" ]]; then auth mv "$f" "$root/original-sync/${f##*/}"; fi
done
test ! -e /var/lib/pacman/sync/cachyos-v3.db
echo REAL_MISSING_SYSTEM_SYNC_DB
fixture=true
restore_fixture() {
  if [[ ${fixture:-false} == true ]]; then
    pkill -u "$UID" -x cachyos-pi || :
    pkill -u "$UID" -f "^(/usr/bin/)?ayusos-control-center( |$)" || :
    auth cp -a "$root/original-pacman.conf" /etc/pacman.conf || :
    auth cp -a "$root/original-v3" /etc/pacman.d/cachyos-v3-mirrorlist || :
    auth cp -a "$root/original-hosts" /etc/hosts || :
    for f in /var/lib/pacman/sync/cachyos-v3.db /var/lib/pacman/sync/cachyos-v3.db.sig; do
      auth rm -f "$f" || :
      if [[ -e "$root/original-sync/${f##*/}" ]]; then auth mv "$root/original-sync/${f##*/}" "$f" || :; fi
    done
    auth rm -f /etc/pacman.d/cachyos-v3-mirrorlist.pacnew || :
    if [[ -e "$root/original-v3.pacnew" ]]; then auth mv "$root/original-v3.pacnew" /etc/pacman.d/cachyos-v3-mirrorlist.pacnew; fi
    if [[ -f "$root/preferences.original" ]]; then cp -a "$root/preferences.original" "$config"; else rm -f "$config"; fi
    fixture=false
  fi
}
trap restore_fixture EXIT
cat >"$root/fixture.conf" <<'CONF'
[options]
Architecture = x86_64
SigLevel = Required DatabaseOptional
DisableSandboxNetwork
[cachyos-v3]
Include = /etc/pacman.d/cachyos-v3-mirrorlist
CONF
printf '%s\n' '# Server = https://mirror.cachyos.org/repo/$arch_v3/$repo' 'Server = https://cdn77.cachyos.org/repo/$arch_v3/$repo' >"$root/exact-user-list"
auth install -m644 "$root/fixture.conf" /etc/pacman.conf
auth install -m644 "$root/exact-user-list" /etc/pacman.d/cachyos-v3-mirrorlist
# Test-only outage: refuse the primary's TCP connection; do not install a
# certificate or weaken TLS/signature policies. Canonical remains real HTTPS.
auth bash -c 'printf "%s\n" "127.0.0.1 cdn77.cachyos.org" >> /etc/hosts'
test "$(getent ahostsv4 cdn77.cachyos.org | awk '{print $1}' | sort -u)" = 127.0.0.1
printf 'NoAUR\nNoFlatpak\nUpdateCheckTimeout=60\n' >"$config"
pacman -Q | sort >"$root/inventory.before"
sha256sum /etc/pacman.conf /etc/pacman.d/cachyos-v3-mirrorlist >"$root/config-before.sha256"
rc=0
python3 -I /usr/lib/ayusos/software-check.py || rc=$?
test "$rc" = 19
python3 - "$state/last_updates_failure" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]));assert d["protocol"]==1 and d["reason"]=="repository-index-download"
PY
grep -Fxq dialog-warning "$state/tray_icon"
sha256sum -c "$root/config-before.sha256"
echo REAL_INDEX_OUTAGE_TYPED_FAILURE_PASS
# Start the actual GUI with its real shared failure, not a destination stub.
export QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1 QT_QPA_PLATFORM=wayland
# SDDM already started the genuine KDE polkit agent before the probe exported
# Qt accessibility. Enable the test-only accessibility flag on that exact
# service, without changing its authorization policy or executable.
trap 'echo LAB_ERROR "$LINENO"; systemctl --user status plasma-polkit-agent.service --no-pager || :; journalctl --user -b -u plasma-polkit-agent.service --no-pager | tail -30 || :; auth journalctl -b -u polkit --no-pager | tail -40 || :; tail -30 "$root/software-gui.log" || :; send || true' ERR
dbus-update-activation-environment --systemd QT_LINUX_ACCESSIBILITY_ALWAYS_ON
prior_polkit_pid=$(systemctl --user show plasma-polkit-agent.service -p MainPID --value)
systemctl --user restart plasma-polkit-agent.service
systemctl --user is-active plasma-polkit-agent.service
polkit_pid=$(systemctl --user show plasma-polkit-agent.service -p MainPID --value)
test "$polkit_pid" -gt 1
test "$polkit_pid" != "$prior_polkit_pid"
auth python3 -c 'from pathlib import Path; import sys; assert b"QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1" in Path("/proc", sys.argv[1], "environ").read_bytes().split(bytes([0]))' "$polkit_pid"
echo "REAL_POLKIT_AGENT_ACCESSIBLE_ENV $prior_polkit_pid -> $polkit_pid"
sleep 2
auth modprobe uinput
auth install -d -m700 -o "$UID" -g "$(id -g)" /run/ayus-guided-vm
auth bash -c 'printf "%s" ILoveCandy >/run/ayus-guided-vm/credential; chown "$1:$2" /run/ayus-guided-vm/credential; chmod 600 /run/ayus-guided-vm/credential' bash "$UID" "$(id -g)"
auth bash -c 'nohup ydotoold --socket-path=/run/ayus-guided-vm/input --socket-own="$1:$2" --socket-perm=0600 >/run/ayus-guided-vm/input.log 2>&1 & echo $! >/run/ayus-guided-vm/input.pid' bash "$UID" "$(id -g)"
export YDOTOOL_SOCKET=/run/ayus-guided-vm/input
for _ in {1..80}; do [[ -S "$YDOTOOL_SOCKET" ]] && break; sleep .25; done
test -S "$YDOTOOL_SOCKET"
click(){ python3 "$root/ui.py" "$@"; sleep 1; }
/usr/bin/cachyos-pi --updates-from-tray >"$root/software-gui.log" 2>&1 &
software_pid=$!
click software-press 'Reparar servidores oficiales'
for _ in {1..80}; do pgrep -u "$UID" -f '^(/usr/bin/)?ayusos-control-center --repair-official-mirrors$' >/dev/null && break; sleep .25; done
pgrep -u "$UID" -f '^(/usr/bin/)?ayusos-control-center --repair-official-mirrors$'
click wait 'Servidores oficiales'
click wait 'Habilitar servidor comentado'
echo REAL_SOFTWARE_TO_CENTER_FIXED_DEEPLINK_PASS
# Cancel the real Polkit prompt first. No config, key or inventory mutation.
click explicit-row
click wait 'Habilitar mirror.cachyos.org'
click 'Habilitar mirror.cachyos.org'
click cancel-auth
click wait 'cancelada'
sha256sum -c "$root/config-before.sha256"
test ! -e /var/lib/pacman/db.lck
pacman -Q | sort | cmp - "$root/inventory.before"
echo REAL_PKEXEC_CANCEL_NO_WRITE_PASS
# Now explicit informed consent for previously commented canonical mirror.
click Comprobar
click wait 'Habilitar servidor comentado'
click explicit-row
click wait 'Habilitar mirror.cachyos.org'
click 'Habilitar mirror.cachyos.org'
click auth
click wait 'Servidor alternativo verificado:'
cmp "$root/fixture.conf" /etc/pacman.conf
python3 - "$root/exact-user-list" <<'PY'
from pathlib import Path
import sys
before=Path(sys.argv[1]).read_bytes()
after=Path('/etc/pacman.d/cachyos-v3-mirrorlist').read_bytes()
assert after==before+b'\n# Alternativa oficial verificada por AyusOS\nServer = https://mirror.cachyos.org/repo/$arch_v3/$repo\n'
PY
backup="/var/lib/ayusos/config-revisions/cachyos-v3-mirrorlist.anterior-$(sha256sum "$root/exact-user-list"|cut -d' ' -f1)"
auth cmp "$root/exact-user-list" "$backup"
test "$(auth stat -c '%u:%a' "$backup")" = 0:600
test ! -e /var/lib/pacman/db.lck
pacman -Q | sort | cmp - "$root/inventory.before"
echo REAL_PKEXEC_EXPLICIT_CANONICAL_SIGNED_BACKUP_PASS
# No-op after apply, still no packages installed. Fresh check and fresh read-only plan.
click Comprobar
click wait 'Sin reparaciones automáticas aplicables'
sha256sum /etc/pacman.conf /etc/pacman.d/cachyos-v3-mirrorlist >"$root/repaired.sha256"
python3 -I /usr/lib/ayusos/software-check.py
test "$(cat "$state/tray_icon")" != dialog-warning
# Keep reduced fixture's exact result to distinguish an actual planner
# regression from dependencies absent in the deliberately one-repo fixture.
plan_rc=0
/usr/bin/ayusos-software-plan >"$root/reduced-plan.json" || plan_rc=$?
python3 - "$root/reduced-plan.json" "$plan_rc" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]));print("REDUCED_FIXTURE_PLAN",sys.argv[2],d.get("state"),d.get("reason",""),flush=True)
PY
# Now return to the complete installed distribution configuration, preserving
# the genuinely repaired mirror list and continued CDN77 outage. Never change
# signature policies or disable verification. The exact user mirror stays fixed.
auth cmp "$root/fixture.conf" /etc/pacman.conf
auth cp -a "$root/original-pacman.conf" /etc/pacman.conf
cmp "$root/original-pacman.conf" /etc/pacman.conf
pacman-conf --repo-list | tee "$root/complete-repos"
if ! grep -Fxq cachyos-v3 "$root/complete-repos"; then
  # The test VM may be on the generic x86_64 profile. Derive a full
  # v3-profile fixture from the installed distribution configuration by
  # adding only the official v3 repo ahead of the generic CachyOS repo.
  python3 - "$root/original-pacman.conf" "$root/complete-profile.conf" <<'PY'
from pathlib import Path
import sys
a=Path(sys.argv[1]).read_bytes()
assert a.count(b"\n[cachyos]\n")==1
Path(sys.argv[2]).write_bytes(a.replace(b"\n[cachyos]\n", b"\n[cachyos-v3]\nInclude = /etc/pacman.d/cachyos-v3-mirrorlist\n\n[cachyos]\n", 1))
PY
  auth install -m644 "$root/complete-profile.conf" /etc/pacman.conf
  cmp "$root/complete-profile.conf" /etc/pacman.conf
  pacman-conf --repo-list | tee "$root/complete-repos"
  echo COMPLETE_PROFILE_V3_INSERT_ONLY
fi
grep -Fxq cachyos-v3 "$root/complete-repos"
grep -Fxq core "$root/complete-repos"
grep -Fxq extra "$root/complete-repos"
test ! -e /var/lib/pacman/sync/cachyos-v3.db
# Old planner rejected Pacman's benign missing-sync warning. Demonstrate
# exact local inventory remains readable with the fixed local-only query.
set +e
LC_ALL=C /usr/bin/pacman -Q >"$root/ordinary-q.txt" 2>"$root/ordinary-q.err"
qrc=$?
set -e
test "$qrc" = 0
grep -Fq "database file for 'cachyos-v3' does not exist" "$root/ordinary-q.err"
LC_ALL=C /usr/bin/pacman --config /dev/null --root / --dbpath /var/lib/pacman --logfile /dev/null -Q >"$root/local-q.txt" 2>"$root/local-q.err"
test ! -s "$root/local-q.err"
cmp "$root/ordinary-q.txt" "$root/local-q.txt"
echo REAL_LOCAL_INVENTORY_SYNC_WARNING_ISOLATED_PASS
sha256sum /etc/pacman.conf /etc/pacman.d/cachyos-v3-mirrorlist >"$root/repaired.sha256"
plan_rc=0
python3 -I /usr/lib/ayusos/software-check.py || plan_rc=$?
echo "COMPLETE_FIXTURE_CHECK_EXIT $plan_rc"
test "$plan_rc" = 0
test "$(cat "$state/tray_icon")" != dialog-warning
plan_rc=0
/usr/bin/ayusos-software-plan >"$root/fresh-plan.json" || plan_rc=$?
python3 - "$root/fresh-plan.json" "$plan_rc" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]));print("COMPLETE_FIXTURE_PLAN",sys.argv[2],d.get("state"),d.get("reason",""),flush=True)
assert sys.argv[2]=="0" and d["state"]=="ready" and len(d["id"])==64,d
PY
test ! -e /var/lib/pacman/sync/cachyos-v3.db
sha256sum -c "$root/repaired.sha256"
pacman -Q | sort | cmp - "$root/inventory.before"
echo REAL_FRESH_CHECK_PLAN_NO_AUTOINSTALL_PASS
echo REAL_MISSING_INDEX_AFTER_REPAIR_FRESH_PLAN_PASS
# Remaining negative probes intentionally use the minimal one-repo fixture.
auth install -m644 "$root/fixture.conf" /etc/pacman.conf
# Negative custom/ranked/pending and rollback checks on the actual installed backend.
pkill -u "$UID" -x cachyos-pi || :
pkill -u "$UID" -f "^(/usr/bin/)?ayusos-control-center( |$)" || :
sleep 2
auth install -m644 "$root/exact-user-list" /etc/pacman.d/cachyos-v3-mirrorlist
auth bash -c 'printf "%s\n" "Server = https://private.invalid/repo/\$arch_v3/\$repo" >> /etc/pacman.d/cachyos-v3-mirrorlist'
sha256sum /etc/pacman.d/cachyos-v3-mirrorlist >"$root/custom.sha256"
python3 -I /usr/lib/ayusos-control-center/pending.py --mirrors >"$root/custom.json"
python3 - "$root/custom.json" <<'PY'
import json,sys
assert all(x["name"]!="cachyos-v3-mirrorlist" for x in json.load(open(sys.argv[1]))["rows"])
PY
sha256sum -c "$root/custom.sha256"
auth install -m644 "$root/exact-user-list" /etc/pacman.d/cachyos-v3-mirrorlist
auth install -m644 "$root/exact-user-list" /etc/pacman.d/cachyos-v3-mirrorlist.pacnew
python3 -I /usr/lib/ayusos-control-center/pending.py --mirrors >"$root/pacnew.json"
python3 - "$root/pacnew.json" <<'PY'
import json,sys
assert all(x["name"]!="cachyos-v3-mirrorlist" for x in json.load(open(sys.argv[1]))["rows"])
PY
auth cmp "$root/exact-user-list" /etc/pacman.d/cachyos-v3-mirrorlist.pacnew
auth rm /etc/pacman.d/cachyos-v3-mirrorlist.pacnew
echo REAL_CUSTOM_RANKED_AND_PACNEW_NO_WRITE_PASS
# The canonical mirror was already genuinely verified by actual PKExec apply.
# Fault injection only forces post-write validation failure to prove atomic rollback;
# actual installed lock/backup/write routines remain unchanged.
cat >"$root/rollback.py" <<'PY'
import os,runpy,hashlib
from pathlib import Path
from unittest.mock import patch,Mock
from types import SimpleNamespace
r=SimpleNamespace(**runpy.run_path('/usr/lib/ayusos-control-center/repair.py'))
mod=runpy.run_path('/usr/lib/ayusos/resolve-config.py')
m=runpy.run_path('/usr/lib/ayusos-control-center/maintenance.py')
restart=runpy.run_path('/usr/lib/ayusos/software-restart')
f=mod['files']; name='cachyos-v3-mirrorlist'; path=Path('/etc/pacman.d')/name
main=Path('/etc/pacman.conf'); before_main=main.read_bytes(); before=path.read_bytes()
fd=f.secure_dir(path.parent)
try:
    snap=r.fallback_snapshot(mod,fd,name,True)
    choice='https://mirror.cachyos.org/repo/$arch_v3/$repo'
    expected,_=r.effective_fallback(name,snap[3],snap[2],choice)
    changed=r.mirror_candidate(before,choice)
    valid=mod['validate_pacman']
    def inject(config):
        if config==main and path.read_bytes()==changed: raise ValueError('forced failure after write')
        return valid(config)
    mod['validate_pacman']=inject
    with patch.dict(r.fallback_apply.__globals__,select_fallback=Mock(return_value=(choice,expected))):
        try:r.fallback_apply(mod,fd,name,snap[-1],m,restart,True)
        except ValueError as exc:assert 'forced failure' in str(exc),exc
        else: raise AssertionError('postwrite validation accepted')
    assert path.read_bytes()==before and main.read_bytes()==before_main
    assert not Path('/var/lib/pacman/db.lck').exists()
    print('REAL_INSTALLED_POSTWRITE_ROLLBACK_AND_LOCK_PASS')
finally:os.close(fd)
PY
auth python3 -B "$root/rollback.py"
pacman -Q | sort | cmp - "$root/inventory.before"
restore_fixture
# Restore test daemon/credential from disposable guest; no real user data.
auth bash -c 'if test -f /run/ayus-guided-vm/input.pid; then kill "$(cat /run/ayus-guided-vm/input.pid)" || :; fi; rm -f /run/ayus-guided-vm/credential'
test ! -e /var/lib/pacman/db.lck
echo REAL_GUIDED_MIRROR_UI_AND_NEGATIVES_PASS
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
grep -Fxq AYUSOS_MISSING_SYSTEM_SYNC_DB_FRESH_SIGNED_PREVIEW_PASS "$root/alpm.log"
grep -Fxq AYUSOS_RESOLVED_CUSTOM_DB_AND_LOCAL_READ_FAILURE_PASS "$root/alpm.log"
grep -Fxq AYUSOS_SAME_SIGNED_PLAN_MIRROR_RECOVERY_PASS "$root/alpm.log"
grep -Fxq AYUSOS_MIRRORS_EXHAUSTED_PRETRANSACTION_REPORTED "$root/alpm.log"
grep -Fxq AYUSOS_POST_HOOK_PARTIAL_REPORTED "$root/alpm.log"
auth pacman -Qkk ayusos-apps
pacman -Q ayusos-branding ayusos-icons limine-editor limine-snapper-sync > unchanged.alpm
cmp unchanged.before unchanged.alpm
echo REAL_VM_INSTALLED_GUIDED_MIRROR_ALPM_PASS
systemctl --user start arch-update.timer
systemctl --user is-active arch-update.timer
echo LAB_PASS
send
