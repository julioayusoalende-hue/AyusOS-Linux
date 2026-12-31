#!/bin/bash
set -Eeuo pipefail
export SYSTEMD_PAGER=cat PAGER=cat
root=$(mktemp -d /tmp/ayus-restart-proof.XXXXXXXX)
cd "$root"
chmod 755 .
touch proof
send(){ curl --max-time 15 --retry 2 -fsS -T "$root/proof" http://10.0.2.2:8071/proof; }
trap 'echo LAB_ERROR "$LINENO"; tail -100 software.log 2>/dev/null || true; cat review-timing check-timing 2>/dev/null || true; send || true' ERR
exec >>proof 2>&1
echo NATIVE_RESTART_LAB_STARTED
send
test "$(id -un)" = ayustest
systemd-detect-virt --vm
test "${XDG_SESSION_TYPE:-}" = wayland
! test -d /run/archiso/bootmnt
grep -Fx 'VERSION_ID="2.5"' /etc/os-release
grep -Fx 'ayusos-software|0.1.4' /usr/share/ayusos-software/build/version.tsv
pacman -Q ayusos-apps | grep -Fx 'ayusos-apps 2026.12.31.1-1.529521103080001'
cat > "$root/auth" <<'AUTH'
#!/bin/bash
exec /usr/bin/sudo -S -p '' "$@" <<<ILoveCandy
AUTH
chmod 700 auth
boot=$(cat /proc/sys/kernel/random/boot_id)
# Accessibility prerequisites from the official signed repositories, then
# assert exact installed stable baseline was not replaced by a later build.
# Freeze only the official AyusOS repository for these disposable prerequisites.
cp /etc/pacman.d/ayusos.conf canonical-ayusos.conf
grep -Fx 'Server = https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/pacman-repo/$arch' canonical-ayusos.conf
sed 's@/pacman-repo/\$arch@/66d1c2e53e9cd8251a3db5c287ffa9223ce24382/$arch@' canonical-ayusos.conf >signed-immutable-ayusos.conf
"$root/auth" install -m644 signed-immutable-ayusos.conf /etc/pacman.d/ayusos.conf
"$root/auth" pacman -Syu --noconfirm --noprogressbar --needed base-devel python-gobject at-spi2-core ydotool
"$root/auth" install -m644 canonical-ayusos.conf /etc/pacman.d/ayusos.conf
cmp canonical-ayusos.conf /etc/pacman.d/ayusos.conf
grep -Fx 'ayusos-software|0.1.4' /usr/share/ayusos-software/build/version.tsv
pacman -Q ayusos-apps | grep -Fx 'ayusos-apps 2026.12.31.1-1.529521103080001'
"$root/auth" cat /sys/kernel/security/lsm >lsm
grep -qw landlock lsm
pacman-conf DownloadUser | grep -Fx alpm
! pacman-conf | grep -E '^DisableSandbox'
echo NATIVE_INSTALLED_STABLE_014_AND_SANDBOX_PASS
send
# Lab-only repo and external probe fixtures; no production signing or actual
# network updates during the following transaction. All original bytes restored.
cp -a /etc/pacman.conf orig-pacman.conf
for f in /usr/lib/ayusos-control-center/doctor.py /usr/lib/ayusos/software-preflight.py /usr/bin/checkupdates /usr/lib/ayusos/software-restart; do
  test -f "$f"
done
if [[ -d "$HOME/.config/arch-update" ]]; then
  cp -a "$HOME/.config/arch-update" orig-arch-update
else
  mkdir -p "$HOME/.config/arch-update"
  touch orig-arch-update-absent
fi
state="$HOME/.local/state/arch-update"
mkdir -p "$state"
systemctl --user stop arch-update.timer || true
systemctl --user stop ayusos-software-check.timer || true
for i in {1..120}; do
  if flock -n "$state/consulta.lock" true && flock -n "$state/operation.lock" true; then break; fi
  sleep 1
done
flock -n "$state/consulta.lock" true
flock -n "$state/operation.lock" true
# Stop old desktop processes only in this disposable VM so that the next
# launch is the actual newly installed binary, not a stale running copy.
pkill -TERM -u "$(id -u)" -x cachyos-pi || true
pkill -TERM -u "$(id -u)" -f '^(/usr/bin/)?ayusos-software-tray( |$)' || true
curl -fsS http://10.0.2.2:8071/candidate.tar.gz -o candidate.tar.gz
curl -fsS http://10.0.2.2:8071/candidate.tar.sha -o candidate.tar.sha
sha256sum -c candidate.tar.sha
mkdir candidate
tar -xzf candidate.tar.gz -C candidate
(cd candidate && sha256sum -c SHA256SUMS)
candidatepkg=$(find candidate -maxdepth 1 -name 'ayusos-apps-*.pkg.tar.zst')
test "$(printf '%s\n' "$candidatepkg" | wc -l)" = 1
test -f "$candidatepkg.sig"
candidatever=$(pacman -Qp "$candidatepkg" | awk '{print $2}')
fingerprint=$(tr -d '\n' <candidate/FINGERPRINT)
[[ "$fingerprint" =~ ^[0-9A-F]{40}$ ]]
# Verify candidate artifacts in a dedicated keyring, then trust only this
# one-use lab signer in the disposable guest's normal Pacman keyring.
gpgv --keyring "$root/candidate/test.gpg" "$candidatepkg.sig" "$candidatepkg"
gpgv --keyring "$root/candidate/test.gpg" candidate/ayusos.db.sig candidate/ayusos.db
"$root/auth" pacman-key --add "$root/candidate/test.gpg"
"$root/auth" pacman-key --lsign-key "$fingerprint"
cat >lab.conf <<CONF
[options]
Architecture = auto
SigLevel = Required DatabaseRequired TrustedOnly
LocalFileSigLevel = Required TrustedOnly
DownloadUser = alpm
[ayusos-review-lab]
Server = file://$root/candidate
CONF
cp candidate/ayusos.db candidate/ayusos-review-lab.db
cp candidate/ayusos.db.sig candidate/ayusos-review-lab.db.sig
"$root/auth" install -m644 lab.conf /etc/pacman.conf
pacman-conf DownloadUser | grep -Fx alpm
pacman-conf SigLevel | grep -F Required
! pacman-conf | grep -E '^DisableSandbox'
pacman -Q >before-package
"$root/auth" pacman -Syy --noconfirm ayusos-apps
pacman -Q ayusos-apps | grep -Fx "ayusos-apps $candidatever"
grep -Fx 'ayusos-software|0.1.5' /usr/share/ayusos-software/build/version.tsv
bsdtar -xOf "$candidatepkg" usr/bin/ayusos-software-tray | sha256sum >expectedtray
sha256sum /usr/bin/ayusos-software-tray
test "$(cut -d' ' -f1 expectedtray)" = "$(sha256sum /usr/bin/ayusos-software-tray | cut -d' ' -f1)"
test "$(cat candidate/TRAY_SHA256)" = "$(sha256sum /usr/bin/ayusos-software-tray | cut -d' ' -f1)"
test "$(cat candidate/HELPER_SHA256)" = "$(sha256sum /usr/lib/ayusos/software-commit | cut -d' ' -f1)"
pacman -Q | awk '$1!="ayusos-apps"' >after-package-other
awk '$1!="ayusos-apps"' before-package | cmp - after-package-other
pacman -Dk
echo NATIVE_SIGNED_014_TO_015_NO_OTHER_PACKAGE_MUTATION_PASS
send
# Signed benign synthetic service fixture: the running process stays the same
# while the executable file is replaced during an actual normal GUI upgrade.
mkdir service-build service-repo
export GNUPGHOME="$root/fixture-gpg"
mkdir -m700 "$GNUPGHOME"
gpg --batch --passphrase '' --quick-generate-key 'Disposable restart review fixture' ed25519 sign 0
key=$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1=="fpr"{print $10;exit}')
gpg --batch --export "$key" >fixture.gpg
"$root/auth" pacman-key --add "$root/fixture.gpg"
"$root/auth" pacman-key --lsign-key "$key"
build() {
  local v=$1
  cd "$root/service-build"
  rm -rf pkg src
  cat >PKGBUILD <<PKG
pkgname=ayus-restart-lab
pkgver=$v
pkgrel=1
pkgdesc='Disposable restart review service fixture'
arch=('x86_64')
license=('GPL-3.0-or-later')
options=('!strip')
package() {
 install -Dm755 /usr/bin/sleep "\$pkgdir/usr/bin/ayus-restart-lab"
 printf '%s' '$v' >> "\$pkgdir/usr/bin/ayus-restart-lab"
 install -d "\$pkgdir/usr/lib/systemd/system"
 cat >"\$pkgdir/usr/lib/systemd/system/ayus-restart-lab.service" <<'UNIT'
[Unit]
Description=Disposable restart review service fixture
[Service]
ExecStart=/usr/bin/ayus-restart-lab infinity
UNIT
}
PKG
  # The quoted here-document above deliberately emits literal pkgdir.
  PKGDEST="$root/service-repo" makepkg --noconfirm --cleanbuild
  local archive="$root/service-repo/ayus-restart-lab-$v-1-x86_64.pkg.tar.zst"
  test -f "$archive"
  gpg --batch --local-user "$key" --detach-sign "$archive"
  repo-add -s -k "$key" "$root/service-repo/ayus-restart-fixture.db.tar.gz" "$archive"
  cd "$root"
}
build 1.0
cat >>lab.conf <<CONF
[ayus-restart-fixture]
Server = file://$root/service-repo
CONF
"$root/auth" install -m644 lab.conf /etc/pacman.conf
"$root/auth" pacman -Syy --noconfirm ayus-restart-lab
"$root/auth" systemctl daemon-reload
"$root/auth" systemctl start ayus-restart-lab.service
"$root/auth" systemctl is-active ayus-restart-lab.service
systemctl show ayus-restart-lab.service -p MainPID -p InvocationID >service-before
stat -c '%d:%i' /usr/bin/ayus-restart-lab >inode-before
sleep 1
build 2.0
unset GNUPGHOME
test "$(pacman -Q ayus-restart-lab)" = 'ayus-restart-lab 1.0-1'
pacman -Q >before-transaction
# The signed package, actual ALPM helper, operation supervisor, execution and
# postflight remain unchanged. Only two external preflight probes are fixture
# values because the VM intentionally uses exclusively local signed repositories.
cp /usr/lib/ayusos-control-center/doctor.py doctor.orig
cp /usr/lib/ayusos/software-preflight.py preflight.orig
cp /usr/lib/ayusos/software-restart restart.orig
cp /usr/bin/checkupdates checkupdates.orig
printf '#!/usr/bin/python3 -I\nimport sys\nassert sys.argv[1:]==["check"]\nprint("verified disposable external Doctor fixture")\n' >doctor.fixture
python - <<'PY'
from pathlib import Path
src=Path("preflight.orig").read_text()
a=src.index("def fetch_news() -> bytes:")
b=src.index("def parse_news",a)
xml=b'''<rss><channel><title>Arch Linux: Recent news updates</title><item><title>Isolated restart recommendation test</title><link>https://archlinux.org/news/isolated-test/</link><pubDate>2026-12-31</pubDate><description>Benign synthetic feed for disposable test</description></item></channel></rss>'''
Path("preflight.fixture").write_text(src[:a]+f"def fetch_news() -> bytes:\n    return {xml!r}\n\n"+src[b:])
PY
"$root/auth" install -m755 doctor.fixture /usr/lib/ayusos-control-center/doctor.py
# Both production callers must see the same synthetic read-only answer:
# preflight uses Python explicitly; root commit starts the helper directly.
python -I /usr/lib/ayusos-control-center/doctor.py check | grep -Fx 'verified disposable external Doctor fixture'
"$root/auth" /usr/lib/ayusos-control-center/doctor.py check | grep -Fx 'verified disposable external Doctor fixture'
echo BOTH_DOCTOR_FIXTURE_ENTRYPOINTS_PASS
"$root/auth" install -m755 preflight.fixture /usr/lib/ayusos/software-preflight.py
# A normal post-update checker holds the real shared lock while this test
# wrapper delays the actual read-only CLI query for a bounded ten seconds.
cat >checkupdates.fixture <<CHECK
#!/bin/bash
set -eu
if [[ \$(pacman -Q ayus-restart-lab 2>/dev/null) == 'ayus-restart-lab 2.0-1' ]]; then
  printf '%s\n' checking >> '$root/check-timing'
  sleep 10
fi
exec '$root/checkupdates.orig' "\$@"
CHECK
# Wait for query lock acquisition only at the automatic review's public
# entrypoint, preserving all production restart helper functions and guards.
python - "$root" <<'PY'
import sys
from pathlib import Path
r=sys.argv[1]
src=Path("restart.orig").read_text()
anchor='        action, = sys.argv[1:]\n        sys.exit(main(action))'
assert src.count(anchor)==1
replacement='''        action, = sys.argv[1:]
        if action == "pending":
            timing = Path(%r)
            for _ in range(100):
                if timing.exists():
                    break
                time.sleep(.1)
            try:
                code = main(action)
            except BlockingIOError:
                code = 17
            with open(%r, "a") as log:
                log.write("pending=" + str(code) + "\\n")
            sys.exit(code)
        sys.exit(main(action))''' % (r+"/check-timing", r+"/review-timing")
Path("restart.fixture").write_text(src.replace(anchor,replacement))
PY
bash -n checkupdates.fixture
python -m py_compile restart.fixture preflight.fixture doctor.fixture
"$root/auth" install -m755 checkupdates.fixture /usr/bin/checkupdates
"$root/auth" install -m755 restart.fixture /usr/lib/ayusos/software-restart
python -I - <<'PY'
import runpy
m=runpy.run_path("/usr/lib/ayusos/software-restart")
rows=m["inventory"]()
assert "ayus-restart-lab.service" in rows, rows
print("NATIVE_SERVICE_INVENTORY_PRECONDITION_PASS",rows["ayus-restart-lab.service"])
PY
printf 'NoAUR\nNoFlatpak\n' >"$HOME/.config/arch-update/arch-update.conf"
# Explicitly acknowledge only the synthetic lab feed identity.
digest=$(python - <<'PY'
import runpy
m=runpy.run_path("/usr/lib/ayusos/software-preflight.py")
print(m["parse_news"](m["fetch_news"]())["digest"])
PY
)
python -I /usr/lib/ayusos/software-preflight.py --ack-news "$digest"
"$root/auth" /usr/bin/python3 -I /usr/lib/ayusos/software-preflight.py --verify-news "$digest" | grep -Fx verified
echo PRIVILEGED_NEWS_FIXTURE_ENTRYPOINT_PASS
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
# Use actual GUI check and ordinary consent, actual PolKit and exact signed
# repository commit. No manual restart-review invocation for this case.
QT_QPA_PLATFORM=wayland cachyos-pi --updates-from-tray >software.log 2>&1 &
software_pid=$!
echo GUI_ORDINARY_UPDATE_STARTED
send
# The previous fixture run deliberately exposed stale vendor rows versus a
# fresh one-package signed proposal. Use the actual GUI Comprobar control so
# its authoritative status cache is refreshed; never seed/forge the rows.
start_check=$(date +%s)
python center.py 'Comprobar'
for n in {1..120}; do
  python -I /usr/lib/ayusos/software-update-status.py >fresh-status.json
  if python - "$start_check" <<'FRESHCHECK'
import json,sys
d=json.load(open("fresh-status.json"))
assert d.get("state")=="ready", d
assert d.get("checked_at",0)>=int(sys.argv[1]),d
assert d.get("count")==1,d
assert d["groups"]["packages"]==["ayus-restart-lab 1.0-1 -> 2.0-1"],d
assert not d["groups"]["aur"] and not d["groups"]["flatpak"],d
FRESHCHECK
  then break; fi
  sleep 1
done
cat fresh-status.json
python - "$start_check" <<'FRESHCHECK'
import json,sys
d=json.load(open("fresh-status.json"))
assert d.get("state")=="ready" and d.get("checked_at",0)>=int(sys.argv[1]) and d.get("count")==1,d
assert d["groups"]["packages"]==["ayus-restart-lab 1.0-1 -> 2.0-1"],d
assert not d["groups"]["aur"] and not d["groups"]["flatpak"],d
FRESHCHECK
echo GUI_COMPROBAR_FRESH_EXACT_ONE_PACKAGE_PASS
send
python center.py 'Actualizar todo'
python center.py auth
for n in {1..120}; do
    if [[ -f review-timing ]] && grep -Fxq 'pending=17' review-timing; then break; fi
    sleep 1
done
if ! grep -Fx 'pending=17' review-timing; then
  pacman -Q ayusos-apps ayus-restart-lab || true
  tail -80 /var/log/pacman.log || true
  python -I /usr/lib/ayusos/software-update-status.py || true
  ls -la "$state" || true
  cat "$state/reinicios.json" "$state/historial" 2>/dev/null || true
  cat review-timing check-timing 2>/dev/null || true
  echo LAB_ERROR RESTART_REVIEW_NOT_OBSERVED
  send
  exit 1
fi
echo NATIVE_POST_UPDATE_REVIEW_BUSY_OBSERVED
send
python center.py wait 'Servicios actualizados que requieren revisión manual'
python center.py 'Más tarde'
grep -Fx 'pending=0' review-timing
grep -Fx 'ayus-restart-lab 2.0-1' <(pacman -Q ayus-restart-lab)
systemctl show ayus-restart-lab.service -p MainPID -p InvocationID | cmp - service-before
! stat -c '%d:%i' /usr/bin/ayus-restart-lab | cmp -s - inode-before
test "$(cat /proc/sys/kernel/random/boot_id)" = "$boot"
test "$(grep -Fc '[ALPM] upgraded ayus-restart-lab (1.0-1 -> 2.0-1)' /var/log/pacman.log)" = 1
pacman -Q | awk '$1!="ayus-restart-lab"' >after-transaction-other
awk '$1!="ayus-restart-lab"' before-transaction | cmp - after-transaction-other
test ! -e /var/lib/pacman/db.lck
pacman -Dk
python - "$state/reinicios.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
assert "ayus-restart-lab.service" in d["services"],d
PY
echo NATIVE_GUI_ORDINARY_SIGNED_UPDATE_REVIEW_DEFER_NO_RESTART_NO_DUPLICATE_PASS
send
# Restore lab-only external probe wrappers and installed configuration.
kill "$software_pid" || true
"$root/auth" systemctl stop ayus-restart-lab.service
"$root/auth" install -m755 doctor.orig /usr/lib/ayusos-control-center/doctor.py
"$root/auth" install -m755 preflight.orig /usr/lib/ayusos/software-preflight.py
"$root/auth" install -m755 restart.orig /usr/lib/ayusos/software-restart
"$root/auth" install -m755 checkupdates.orig /usr/bin/checkupdates
"$root/auth" cp -a orig-pacman.conf /etc/pacman.conf
cmp orig-pacman.conf /etc/pacman.conf
if [[ -e orig-arch-update-absent ]]; then
  rm -f "$HOME/.config/arch-update/arch-update.conf"
  rmdir "$HOME/.config/arch-update" || true
else
  cp -a orig-arch-update/. "$HOME/.config/arch-update/"
fi
echo LAB_PASS
send
