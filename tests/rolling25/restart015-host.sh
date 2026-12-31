#!/bin/bash
set -euo pipefail
test -c /dev/kvm
export PATH="$PWD/emulator:$PATH"
test "$(stat -c %s staging/ayusos-rolling-2.5-x86_64.iso)" = 7227963392
echo '09ccaa2604548bfe39552817ddf61c22036fbaa801cd27f1843d321c505ba7df  staging/ayusos-rolling-2.5-x86_64.iso' | sha256sum -c -
echo EXACT_PUBLISHED_ROLLING_25_ISO_PASS
mkdir -p machines/cachyos-dailylive
mv staging/ayusos-rolling-2.5-x86_64.iso machines/cachyos-dailylive/
echo 'boot="legacy"' >>machines/cachyos-dailylive.conf
export PROOF_DIR="$PWD/proof"
mkdir proof
cp tests/rolling25/restart015-probe.sh proof/probe
cp tests/rolling25/restart015-center.py proof/center
cp /tmp/candidate.tar.gz proof/candidate.tar.gz
(cd proof && sha256sum candidate.tar.gz >candidate.tar.sha)
bash -n proof/probe
sha256sum proof/probe | sed 's@proof/probe@lab.sh@' >proof/check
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
import shutil
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        names=('probe','check','diag','launch','center','center-check','candidate.tar.gz','candidate.tar.sha')
        if self.path[1:] not in names: return self.send_error(404)
        path=Path(self.path[1:])
        self.send_response(200)
        self.send_header('Content-Length',str(path.stat().st_size))
        self.end_headers()
        with path.open('rb') as f: shutil.copyfileobj(f,self.wfile)
    def do_PUT(self):
        n=int(self.headers['Content-Length'])
        names={'/proof':'guest.log','/installer-log':'installer.log'}
        if self.path not in names or not 0<n<8000000: return self.send_error(400)
        Path('temp').write_bytes(self.rfile.read(n))
        Path('temp').replace(names[self.path])
        self.send_response(200)
        self.end_headers()
HTTPServer(('127.0.0.1',8071),Handler).serve_forever()
PY
(cd proof && python server.py) &
trap 'tail -120 proof/guest.log || true; tail -100 proof/installer.log || true' EXIT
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
    for n in {1..240}; do
        if grep -qs LAB_ERROR "$PROOF_DIR/guest.log"; then return 1; fi
        if grep -qs LAB_PASS "$PROOF_DIR/guest.log"; then break; fi
        if grep -qs GUI_ORDINARY_UPDATE_STARTED "$PROOF_DIR/guest.log" && ((n%3==0)); then qt_screenshot_ppm "ordinary-update-gui"; fi
        qt_wait_for_seconds 5
    done
    grep -Fxq LAB_PASS "$PROOF_DIR/guest.log" || return 1
    qt_send_key_combo "alt-f4"
PLASMA
sed -i '/^    test_limine_editor_window "test_limine_editor_installed"/r /tmp/plasma-check' testcases/cachyos/dailylive/test_install_calamares
grep -F 'bash launch.sh' testcases/cachyos/dailylive/test_install_calamares
export AYUSOS_VM_PROOF="$(mktemp)"
./quicktest/quicktest test_install_calamares cachyos dailylive
grep -Fxq grub/ext4 "$AYUSOS_VM_PROOF"
for marker in NATIVE_INSTALLED_STABLE_014_AND_SANDBOX_PASS NATIVE_SIGNED_014_TO_015_NO_OTHER_PACKAGE_MUTATION_PASS GUI_COMPROBAR_FRESH_EXACT_ONE_PACKAGE_PASS NATIVE_POST_UPDATE_REVIEW_BUSY_OBSERVED NATIVE_GUI_ORDINARY_SIGNED_UPDATE_REVIEW_DEFER_NO_RESTART_NO_DUPLICATE_PASS LAB_PASS; do
  grep -Fx "$marker" proof/guest.log
done
