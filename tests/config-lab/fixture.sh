#!/bin/bash
set -Eeuo pipefail
test "$(cat /etc/hostname)" = ayus-lab
systemd-detect-virt --vm
mkdir /probe
cd /probe
tar -xf /dev/vdb
sha256sum -c SHA256SUMS
grep -F '0.1.1' /usr/share/ayusos-software/build/version.tsv
pacman -Q ayusos-apps | grep '2026.12.27.5'
pacman -Q ayusos-control-center|grep -F '1.0.0-11.520803905790001'
systemctl enable --now ayusos-maintenance.timer
pacman -Q >before
export GNUPGHOME=/run/maintenance-test-key
mkdir -m700 "$GNUPGHOME"
gpg --batch --passphrase '' --quick-gen-key 'VM only <vm@example.invalid>' ed25519 sign 1d
gpg --export >lab.pub
key=$(gpg --list-keys --with-colons | awk -F: '/^fpr:/{print $10;exit}')
pacman-key --add lab.pub
pacman-key --lsign-key "$key"
gpg --batch --detach-sign ayusos-control-center-*.zst
repo-add -s -k "$key" maintenanceprobe.db.tar.gz ayusos-control-center-*.zst
unset GNUPGHOME
cat >probe.conf <<'CONF'
[options]
SigLevel = Required TrustedOnly
[maintenanceprobe]
Server = file:///probe
CONF
cp /etc/pacman.conf /etc/pacman.conf.pacnew
cp /etc/pacman.conf /probe/identical
pacman --config probe.conf -Syu --noconfirm
pacman -Q >after
diff <(grep -v '^ayusos-control-center ' before) <(grep -v '^ayusos-control-center ' after)
grep -Fx "ayusos-control-center 1.0.0-12.$(cat revision)" after
pacman -Qkk ayusos-control-center
systemctl daemon-reload
systemctl is-enabled ayusos-maintenance.timer
echo ONLY_CENTER_UPGRADED
test ! -e /etc/pacman.conf.pacnew
cmp /probe/identical /etc/pacman.conf
cmp /probe/identical /var/lib/ayusos/config-revisions/pacman.conf.pacnew-$(sha256sum /probe/identical|cut -d" " -f1)
echo UNATTENDED_IDENTICAL_PASS
ls /usr/share/pacman/keyrings/
pacman -Q pacman
for x in pacman cachyos{,-v3,-v4}-mirrorlist; do
    v=$(pacman -Q "$x" |cut -d' ' -f2)
    file=$(pacman -Sp --print-format '%f' cachyos/$x)
    path=/var/cache/pacman/pkg/$file
    test -f "$path" || pacman -Sw --noconfirm "cachyos/$x"
    bsdtar -xOf /var/lib/pacman/sync/cachyos.db "$x-$v/desc" >desc
    awk '/^%PGPSIG%$/{getline;print;exit}' desc |base64 -d >"$path.sig"
    pacman-key --verify "$path.sig" "$path"
    if [[ $x == pacman ]]; then
        active=/etc/pacman.conf
        sed -i '/^CheckSpace$/d' "$active"
    else
        active=/etc/pacman.d/$x
    fi
    bsdtar -xOf "$path" "${active#/}" >"$active.pacnew"
    if [[ $x != pacman ]]; then
        first=$(grep -m1 '^Server = https://' "$active.pacnew")
        disabled=$(grep -m1 '^# Server = https://' "$active.pacnew"|cut -c3-)
        echo "$disabled" >"$x.disabled"
        {
            echo '# mi orden'
            echo "$disabled"
            if [[ $x != cachyos-v4-mirrorlist ]]; then
                echo "$first"
                echo 'Server = https://custom.example.invalid/$arch/$repo'
            fi
        } >"$active"
        if [[ $x == cachyos-v3-mirrorlist ]]; then
            mv "$path" "$path.sig" /probe/
            echo CACHE_MISS_FIXTURE
        fi
    fi
done
cat >>/etc/pacman.conf <<'END'
[cachyos-v3]
Include = /etc/pacman.d/cachyos-v3-mirrorlist
[cachyos-v4]
Include = /etc/pacman.d/cachyos-v4-mirrorlist
END
pacman-conf --repo-list >repos.before
pacman-conf | grep SigLevel >signatures.before
for f in /etc/pacman.conf /etc/pacman.d/cachyos{,-v3,-v4}-mirrorlist; do
    cp "$f" "$(basename "$f").anterior"
    cp "$f.pacnew" .
done
cd /
runuser -u tester -- env HOME=/home/tester /usr/lib/ayusos-control-center/pending.py >/probe/report
python -c 'import json;print([(x["path"],x["note"]) for x in json.load(open("/probe/report"))["rows"]])'
# Real disconnected network namespace. The signed cached v4 package is
# available but no remote is reachable. v3 is missing its archive entirely.
cd /probe
sha256sum /etc/pacman.conf* /etc/pacman.d/cachyos* >negative.check
cat > negative.py <<'PY'
import runpy,os,json,subprocess
from pathlib import Path
root='/usr/lib/ayusos-control-center/'
pending=runpy.run_path(root+'pending.py')
rows=json.load(open('report'))['rows']
for row in rows:
    path=row['path']
    if '-v3-' not in path and '-v4-' not in path:
        continue
    p=subprocess.run([root+'pending.py',path,'repair-'+row['token']],input='go\n',capture_output=True,text=True,timeout=80)
    print(p.returncode,p.stderr,flush=True)
    assert p.returncode and ('Falta cachyos-v3' if '-v3-' in path else 'Sin conexión') in p.stderr
print('OFFLINE_AND_MISSING_PASS')
PY
unshare --net python3 -I negative.py
sha256sum -c negative.check
test ! -e /var/lib/pacman/db.lck
python3 -I - <<'PY'
from pathlib import Path
import os, runpy, tempfile
lib=Path('/usr/lib/ayusos-control-center')
p=runpy.run_path(str(lib/'pending.py'))
r=p['repair']
mod=runpy.run_path('/usr/lib/ayusos/resolve-config.py')
f=mod['files']
m=runpy.run_path(str(lib/'maintenance.py'))
with tempfile.TemporaryDirectory() as tmp:
    folder=Path(tmp)
    pkg,=Path('/var/cache/pacman/pkg').glob('cachyos-mirrorlist-*-any.pkg.tar.zst')
    bad=folder/pkg.name
    bad.write_bytes(pkg.read_bytes()+b'altered')
    try:
        r.signature(bad,Path(str(pkg)+'.sig'),'cachyos')
    except ValueError as e:
        assert 'Firma' in str(e)
    else:
        raise AssertionError('accepted corrupted package')
    print('REJECT_CORRUPT_PASS')
    fd=f.secure_dir('/etc')
    pair=mod['pair'](fd,'pacman.conf')
    plan=r.prepare(mod,'pacman.conf',pair,folder)
    real=mod['validate_pacman']
    def inject(path):
        if path==Path('/etc/pacman.conf') and path.read_bytes()==plan[2]:
            raise ValueError('forced validation failure')
        return real(path)
    mod['validate_pacman']=inject
    with m['transaction']() as lock:
        try:
            r.commit(mod,fd,'pacman.conf',pair,plan,folder,lambda:m['check_lock'](lock))
        except ValueError as e:
            assert 'forced validation failure' in str(e)
        else:
            raise AssertionError('missing failure')
    os.close(fd)
print('INJECTED_ROLLBACK_PASS')
PY
sha256sum -c negative.check
test ! -e /var/lib/pacman/db.lck
