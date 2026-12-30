#!/bin/bash
# Real Debian 13 APT/dpkg + real POSIX locks, entirely inside disposable
# user/mount/PID namespaces (empty APT sources). Never install on the caller's host.
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(id -u)" -ne 0
test -r dist/native/python3-apt.deb
./build-deb.sh
work=$(mktemp -d "$PWD/dist/native/apt-lab.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
for kind in success fail broken; do
    mkdir -p "$work/$kind/DEBIAN" "$work/$kind/usr/share/ayusos-health-lab"
    depend=
    [[ $kind != broken ]] || depend='Depends: ayusos-nonexistent-dependency'
    cat > "$work/$kind/DEBIAN/control" <<CONTROL
Package: ayusos-health-lab-$kind
Version: 1.0
Architecture: all
Maintainer: Test fixture <test@example.invalid>
Description: Synthetic isolated APT health test fixture
CONTROL
    [[ -z "$depend" ]] || printf "%s\n" "$depend" >> "$work/$kind/DEBIAN/control"
    printf '%s\n' "$kind" > "$work/$kind/usr/share/ayusos-health-lab/$kind"
    if [[ $kind = success ]]; then
        cat > "$work/$kind/DEBIAN/postinst" <<'POST'
#!/bin/sh
set -eu
test -s /var/lib/ayusos-health/pending.json
/usr/bin/python3 -I /usr/lib/ayusos-health/health.py check
test -s /var/lib/ayusos-health/pending.json
test ! -e /var/lib/ayusos-health/result.json
echo REAL_APT_FRONTEND_LOCK_DEFERRED
POST
    elif [[ $kind = fail ]]; then
        printf '#!/bin/sh\nexit 1\n' > "$work/$kind/DEBIAN/postinst"
    fi
    if [[ -f "$work/$kind/DEBIAN/postinst" ]]; then
        chmod 755 "$work/$kind/DEBIAN/postinst"
    fi
    dpkg-deb --root-owner-group -b "$work/$kind" "$work/$kind.deb" >/dev/null
done
# Read-only host /usr is linked into a fresh namespace; /var, /etc, /run,
# /tmp, /boot and /root are new filesystems. No real host data is writable.
bwrap --unshare-user --unshare-pid --uid 0 --gid 0 --die-with-parent --new-session \
    --tmpfs / --ro-bind /usr /host-usr --tmpfs /usr \
    --symlink host-usr/bin /bin --symlink host-usr/sbin /sbin --symlink host-usr/lib /lib --symlink host-usr/lib64 /lib64 \
    --proc /proc --dev /dev --tmpfs /etc --tmpfs /var --tmpfs /run --tmpfs /tmp \
    --tmpfs /boot --tmpfs /root --ro-bind "$PWD/dist" /candidate --ro-bind "$work" /fixtures \
    --setenv HOME /root --setenv PATH /usr/sbin:/usr/bin:/sbin:/bin --setenv LC_ALL C \
    /host-usr/bin/bash -eu <<'LAB'
export PATH=/host-usr/bin:/host-usr/sbin:/bin:/sbin
mkdir -p /usr/lib/python3/dist-packages /usr/share
for item in /host-usr/*; do
    case "${item##*/}" in lib|share) ;; *) ln -s "$item" "/usr/${item##*/}" ;; esac
done
for item in /host-usr/lib/*; do
    case "${item##*/}" in python3) ;; *) ln -s "$item" "/usr/lib/${item##*/}" ;; esac
done
for item in /host-usr/lib/python3/*; do
    case "${item##*/}" in dist-packages) ;; *) ln -s "$item" "/usr/lib/python3/${item##*/}" ;; esac
done
for item in /host-usr/share/*; do ln -s "$item" "/usr/share/${item##*/}"; done
export PATH=/usr/bin:/usr/sbin:/bin:/sbin
mkdir -p /etc/apt/apt.conf.d /etc/apt/preferences.d /etc/dpkg /run/systemd/system \
    /var/lib/dpkg/{info,updates,triggers,parts} /var/lib/ayusos-health \
    /var/lib/apt/lists/partial /var/cache/apt/archives/partial /var/log/apt
touch /var/lib/dpkg/status /etc/apt/sources.list
printf 'ID=ayusos\n' >/etc/ayusos-release
cat >/etc/passwd <<'PASSWD'
root:x:0:0:root:/root:/bin/sh
PASSWD
printf 'root:x:0:\n' >/etc/group
printf 'APT::Sandbox::User "root";\nDpkg::Use-Pty "false";\nAPT::Install-Recommends "false";\n' >/etc/apt/apt.conf
dpkg-deb -x /candidate/native/python3-apt.deb /tmp/package-apt
cp -a /tmp/package-apt/usr/lib/python3/dist-packages/. /usr/lib/python3/dist-packages/
dpkg-deb -x /candidate/ayusos-post-update-health_0.1.0_all.deb /tmp/package-health
cp -a /tmp/package-health/usr/lib/ayusos-health /usr/lib/
cp -a /tmp/package-health/etc/apt/apt.conf.d/. /etc/apt/apt.conf.d/
/usr/bin/python3 -I -c 'import apt; print("PYTHON_APT_REAL:", apt.__file__)'
# Correct local package install. Its postinst checks health while APT
# is holding the frontend lock. Check must defer without publishing.
apt-get -y install /fixtures/success.deb
test -f /var/lib/ayusos-health/pending.json
/usr/bin/python3 -I /usr/lib/ayusos-health/health.py check
/usr/bin/python3 - <<'PY'
import json
from pathlib import Path
assert not Path("/var/lib/ayusos-health/pending.json").exists()
r=json.loads(Path("/var/lib/ayusos-health/result.json").read_text())
assert r["issues"]==[],r
assert r["snapshot"]=="unverified",r
print("REAL_APT_TRANSACTION_HEALTHY_PASS")
PY
# An interrupted/failed maintainer script must not be interpreted as clean.
if apt-get -y install /fixtures/fail.deb; then exit 90; fi
test -f /var/lib/ayusos-health/pending.json
/usr/bin/python3 -I /usr/lib/ayusos-health/health.py check
/usr/bin/python3 - <<'PY'
import json
from pathlib import Path
r=json.loads(Path("/var/lib/ayusos-health/result.json").read_text())
assert "dpkg" in r["issues"],r
print("REAL_APT_FAILED_CONFIGURE_DETECTED_PASS")
PY
# Deliberately construct a real broken package dependency in the fixture.
dpkg --unpack /fixtures/broken.deb
/usr/bin/python3 -I /usr/lib/ayusos-health/health.py pre
/usr/bin/python3 -I /usr/lib/ayusos-health/health.py check
/usr/bin/python3 - <<'PY'
import json
from pathlib import Path
r=json.loads(Path("/var/lib/ayusos-health/result.json").read_text())
assert "dependencies" in r["issues"],r
print("REAL_APT_DEPENDENCY_INCONSISTENCY_PASS")
PY
# Live guard; real diagnostic must not execute even with a pending marker.
mkdir -p /run/live/medium
/usr/bin/python3 -I /usr/lib/ayusos-health/health.py pre
test ! -f /var/lib/ayusos-health/pending.json
echo LIVE_GUARD_PASS
LAB
