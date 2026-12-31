#!/bin/bash
set -Eeuo pipefail
test "$(id -u)" = 0
grep -qw ayus_http416_live_lab /proc/cmdline
test -d /run/archiso/bootmnt
test "$(findmnt -no FSTYPE /)" = overlay
systemd-detect-virt --vm
grep -qw landlock /sys/kernel/security/lsm
test ! -e /.dockerenv
toolroot=$(realpath "$1")
out="$toolroot/evidence"
test -d "$out"
root=$(mktemp -d /tmp/ayus-live-fixture.XXXXXXXX)
chmod 755 "$root"
test -f /etc/pacman.conf && test ! -L /etc/pacman.conf
cp -a /etc/pacman.conf "$root/pacman.conf.original"
fingerprint=$(cat "$toolroot/fixture/FINGERPRINT")
[[ "$fingerprint" =~ ^[0-9A-F]{40}$ ]]
cleanup(){
  cp -a "$root/pacman.conf.original" /etc/pacman.conf
  pacman-key --delete "$fingerprint" >/dev/null 2>&1 || true
  rm -rf -- "$root"
}
trap cleanup EXIT
pacman-key --add "$toolroot/fixture/fixture.gpg"
pacman-key --lsign-key "$fingerprint"
cp -a "$toolroot/fixture/repo4" "$root/repo4"
cp -a "$toolroot/fixture/repo5" "$root/repo"
pacman-key --verify "$root/repo4/ayus-plan-lab.db.sig" "$root/repo4/ayus-plan-lab.db"
pacman-key --verify "$root/repo/ayus-plan-lab.db.sig" "$root/repo/ayus-plan-lab.db"
cat > /etc/pacman.conf <<CONF
[options]
Architecture = auto
SigLevel = Required DatabaseRequired TrustedOnly
LocalFileSigLevel = Required TrustedOnly
DownloadUser = alpm
ParallelDownloads = 10
[ayus-plan-lab]
Server = file://$root/repo4
CONF
test "$(pacman-conf --repo-list)" = ayus-plan-lab
pacman-conf SigLevel | tee "$out/initial-effective-siglevel.log"
grep -Eq '(^|[[:space:]])(Required|PackageRequired)($|[[:space:]])' "$out/initial-effective-siglevel.log"
grep -Eq '(^|[[:space:]])(Required|DatabaseRequired)($|[[:space:]])' "$out/initial-effective-siglevel.log"
if grep -E 'Never|Optional|TrustAll|UnknownOK|MarginalOK' "$out/initial-effective-siglevel.log"; then exit 1; fi
pacman -Syy --noconfirm ayus-plan-test-fixture
test "$(pacman -Q ayus-plan-test-fixture)" = 'ayus-plan-test-fixture 4.0-1'
mkdir -p "$root/http/secondary"
cp -L "$root/repo/"ayus-plan-lab.db* "$root/http/secondary/"
lock=/var/lib/pacman/db.lck
helper=/usr/lib/ayusos/software-commit
doctor=/usr/lib/ayusos-control-center/doctor.py
news=/usr/lib/ayusos/software-preflight.py
test -x "$helper" && test -f "$doctor" && test -f "$news"
cp -a "$doctor" "$root/doctor.original"
cp -a "$news" "$root/news.original"
sha256sum "$doctor" "$news" >"$out/preflight.sha"
restore_lab(){
  rc=$?
  trap - EXIT
  umount "$doctor" || rc=1
  umount "$news" || rc=1
  sha256sum -c "$out/preflight.sha" || rc=1
  if [[ -n ${mirror_server_pid:-} ]]; then kill "$mirror_server_pid" 2>/dev/null || true; fi
  if [[ -n ${owned_parity_pacnew:-} ]]; then rm -f /etc/pacman.conf.pacnew; fi
  cleanup
  exit "$rc"
}
trap restore_lab EXIT
printf '#!/bin/sh\ntest "$1" = check && echo checked\n' >"$root/doctor.stub"
chmod 755 "$root/doctor.stub"
printf 'import sys\nassert sys.argv[1:] == ["--verify-news", "a"*64]\nprint("verified")\n' >"$root/news.stub"
mount --bind "$root/doctor.stub" "$doctor"
mount --bind "$root/news.stub" "$news"
digest=$(printf 'a%.0s' {1..64})
# HTTP range handling: same signed plan fails only while resuming a partial.
# Test server prints only path/method/range on loopback; a range request
# gets 416 and a fresh request returns exact signed payload.
cp "$root/repo/"ayus-plan-test-fixture-5.0-1-any.pkg.tar.zst* "$root/http/secondary/"
export range_test_archive=ayus-plan-test-fixture-5.0-1-any.pkg.tar.zst
python -u - "$root/http" >"$root/range-http.log" 2>&1 <<'PYRANGE' &
import functools, http.server, os, sys
class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if '.pkg.tar.' in self.path and not self.path.endswith('.sig'):
            name=self.path.rsplit('/',1)[-1]
            print("PACKAGE",name,"RANGE",self.headers.get("Range","NONE"),flush=True)
            mode_file=os.path.join(sys.argv[1],"mode")
            mode=open(mode_file).read().strip() if os.path.isfile(mode_file) else "range"
            if mode=="always" or (mode=="range" and self.headers.get("Range")):
                self.send_response(416); self.send_header("Content-Length","0"); self.end_headers(); return
            if mode=="ignore" and self.headers.get("Range"):
                # Deliberately send 200 and entire body; curl must not append it.
                return super().do_GET()
        return super().do_GET()
handler=functools.partial(Handler,directory=sys.argv[1])
with http.server.ThreadingHTTPServer(("127.0.0.1",0),handler) as server:
    print("PORT",server.server_address[1],flush=True);server.serve_forever()
PYRANGE
mirror_server_pid=$!
for _ in {1..100}; do
  port=$(awk '/^PORT /{print $2;exit}' "$root/range-http.log")
  [[ "$port" =~ ^[0-9]+$ ]] && break; sleep .1
done
[[ "$port" =~ ^[0-9]+$ ]]
sed -i "/^Server = /d" /etc/pacman.conf
printf 'Server = http://127.0.0.1:%s/secondary\n' "$port" >"$root/range-servers.conf"
chmod 644 "$root/range-servers.conf"
printf 'Include = %s\n' "$root/range-servers.conf" >>/etc/pacman.conf
# Preserve the historical settings actually used by AyusOS Rolling (10
# parallel downloads, sandbox user alpm, default cache). Only the URL is
# the signed isolated fixture; do not activate any external repository.
getent passwd alpm >/dev/null
test "$(pacman-conf --repo-list)" = ayus-plan-lab
pacman-conf SigLevel | tee "$out/effective-siglevel.log"
grep -Eq '(^|[[:space:]])(Required|PackageRequired)($|[[:space:]])' "$out/effective-siglevel.log"
grep -Eq '(^|[[:space:]])(Required|DatabaseRequired)($|[[:space:]])' "$out/effective-siglevel.log"
if grep -E "Never|Optional|TrustAll|UnknownOK|MarginalOK" "$out/effective-siglevel.log"; then exit 1; fi
pacman-conf --repo ayus-plan-lab Server | grep -Fx "http://127.0.0.1:$port/secondary"
pacman-conf DownloadUser | grep -Fx alpm
pacman-conf ParallelDownloads | grep -Fx 10
if pacman-conf | grep -E '^DisableSandbox'; then exit 1; fi
echo NATIVE_FULL_PACMAN_SANDBOX_CONFIG_PASS
# A historical known pending configuration is never executed or merged by
# the transaction. Preserve any pre-existing real pacnew in the container.
if [[ ! -e /etc/pacman.conf.pacnew ]]; then
    printf '# Pending synthetic configuration, do not merge\n' >/etc/pacman.conf.pacnew
    owned_parity_pacnew=true
fi
sha256sum /etc/pacman.conf /etc/pacman.conf.pacnew "$root/range-servers.conf" >"$root/parity-config.sha"
prepare_range_plan(){
  runuser -u liveuser -- env HOME=/home/liveuser /usr/bin/ayusos-software-plan >"$out/range-plan.json"
  id=$(python -c 'import json,sys;print(json.load(open(sys.argv[1]))["id"])' "$out/range-plan.json")
}
cache=/var/cache/pacman/pkg
archive="$range_test_archive"
test ! -e "$cache/$archive" && test ! -e "$cache/$archive.part"
test ! -e "$cache/ayusos-unrelated-sentinel.pkg.tar.zst.part"
# Actual bytes from the intended signed package; server deliberately refuses
# resume even though the partial length itself is valid.
head -c 100 "$root/repo/$archive" >"$cache/$archive.part"
chown alpm: "$cache/$archive.part"
chmod 644 "$cache/$archive.part"
printf 'unrelated sentinel' >"$cache/ayusos-unrelated-sentinel.pkg.tar.zst.part"
sha256sum "$cache/ayusos-unrelated-sentinel.pkg.tar.zst.part" >"$root/unrelated.sha"
prepare_range_plan
python - "$out/range-plan.json" "$root/repo/$archive" <<'PYPLAN'
import json,sys,hashlib
r=json.load(open(sys.argv[1]));sha=hashlib.sha256(open(sys.argv[2],"rb").read()).hexdigest()
assert r["state"]=="ready" and r["plan"][3]==[["ayus-plan-test-fixture","4.0-1","5.0-1","ayus-plan-lab","any",sha]] and not r["plan"][4],r
PYPLAN
sha256sum "$root/http/secondary/ayus-plan-lab.db"* "$root/http/secondary/$archive"* >"$root/range-remote.sha"
pacman -Q >"$root/parity-before"
stat -c "%n %F %s %a %u %i" "$cache/$archive.part" >"$out/range-initial-cache.log"
rc=0
"$helper" "$id" "$digest" >"$out/range-applied.json" 2>"$out/range-applied.log" || rc=$?
cat "$out/range-applied.log"
cat "$root/range-http.log"
test "$rc" = 0
grep -F 'HTTP 416' "$out/range-applied.log"
grep -F 'descarga parcial incompatible' "$out/range-applied.log"
test "$(grep -Fc 'descarga parcial incompatible' "$out/range-applied.log")" = 1
grep -F "PACKAGE $archive RANGE bytes=100-" "$root/range-http.log"
grep -F "PACKAGE $archive RANGE NONE" "$root/range-http.log"
python - "$out/range-applied.json" "$id" <<'PYRESULT'
import json,sys
r=json.load(open(sys.argv[1]));assert r["state"]=="applied" and r["id"]==sys.argv[2],r
PYRESULT
sha256sum -c "$root/range-remote.sha"
test "$(cat /usr/share/ayus-plan-test-fixture/value)" = 5.0
sha256sum -c "$root/unrelated.sha"
test ! -e "$lock"
pacman -Q | sed '/^ayus-plan-test-fixture /d' | cmp - <(sed '/^ayus-plan-test-fixture /d' "$root/parity-before")
sha256sum -c "$root/parity-config.sha"
echo NATIVE_HTTP416_ALPM_SIGNED_RECOVERY_PASS
rm -f -- "$cache/ayusos-unrelated-sentinel.pkg.tar.zst.part"
echo AYUSOS_HTTP416_EXACT_SIGNED_PLAN_RECOVERY_PASS
