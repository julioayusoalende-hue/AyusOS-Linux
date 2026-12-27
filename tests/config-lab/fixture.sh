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
pacman -Q ayusos-control-center|grep '1.0.0-10.520750192990001'
systemctl enable --now ayusos-maintenance.timer
test ! -e /etc/ayusos-maintenance-owner
systemctl start ayusos-maintenance.service
sha256sum /usr/lib/systemd/system/ayusos-maintenance* /usr/lib/ayusos-control-center/{maintenance,resources,upkeep}.py >/probe/policy
pacman -Q ayusos-apps ayusos-branding limine-editor limine-snapper-sync >other
cat other
cp /etc/pacman.conf pacman.before
cp -P /etc/resolv.conf dns.before
cp /etc/pacman.conf /etc/pacman.conf.pacnew
echo 'nameserver 192.0.2.1' >/etc/resolv.conf.pacnew
x=cachyos-mirrorlist
v=$(pacman -Q "$x" |cut -d' ' -f2)
file=$(pacman -Sp --print-format '%f' cachyos/$x)
path=/var/cache/pacman/pkg/$file
test -f "$path" || pacman -Sw --noconfirm "cachyos/$x"
bsdtar -xOf /var/lib/pacman/sync/cachyos.db "$x-$v/desc" >desc
awk '/^%PGPSIG%$/{getline;print;exit}' desc |base64 -d >"$path.sig"
pacman-key --verify "$path.sig" "$path"
cd /etc/pacman.d
bsdtar -xOf "$path" etc/pacman.d/$x >$x.pacnew
cp "$x.pacnew" "$x"
echo '# orden local' >>"$x"
for id in cachyos-v3-mirrorlist cachyos-v4-mirrorlist; do
    echo 'Server = https://example.invalid/$repo/$arch' >"$id"
    cp "$id" "$id.pacnew"
    echo '# no coincide' >>"$id.pacnew"
done
printf '#Server = https://example.invalid/$repo/$arch\nServer = https://other.invalid/$repo/$arch\n' >cachyos-v4-mirrorlist.pacnew
sha256sum /etc/pacman.conf /etc/resolv.conf "$x" cachyos-v?-mirrorlist cachyos-v?-mirrorlist.pacnew >/probe/check
# Invoke the normal installed hooks inside a genuine signed libalpm transaction.
pacman-conf >/probe/effective
cp "$x.pacnew" /probe/vendor
pushd /probe
sha256sum -c SHA256SUMS
pacman -Q >before
grep '^ayusos-control-center 1.0.0-10.520750192990001$' before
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
pacman --config probe.conf -Syu --noconfirm
pacman -Q >after
diff <(grep -v '^ayusos-control-center ' before) <(grep -v '^ayusos-control-center ' after)
grep -Fx "ayusos-control-center 1.0.0-11.520803905790001" after
pacman -Qkk ayusos-control-center
systemctl daemon-reload
systemctl is-enabled ayusos-maintenance.timer
systemctl is-active ayusos-maintenance.timer
test ! -e /etc/ayusos-maintenance-owner
sha256sum -c policy
pacman-conf | cmp - effective
pacman -Q ayusos-apps ayusos-branding limine-editor limine-snapper-sync | cmp - other
echo ONLY_CENTER_UPGRADED
popd
test ! -e /etc/pacman.conf.pacnew
test ! -e "$x.pacnew"
grep -Fx 'nameserver 192.0.2.1' /etc/resolv.conf.pacnew
sha256sum -c /probe/check
cmp /probe/pacman.before /var/lib/ayusos/config-revisions/pacman.conf.pacnew-*
cmp /probe/vendor /var/lib/ayusos/mirror-revisions/$x.pacnew-*
echo AUTOMATIC_HOOKS_PASS
cp /probe/pacman.before /etc/pacman.conf.pacnew
echo 'Server = https://example.invalid/$repo/$arch' >>/etc/pacman.conf.pacnew
cp /probe/vendor "$x.pacnew"

for f in /etc/pacman.conf.pacnew /etc/resolv.conf.pacnew "$x.pacnew"; do cp "$f" /probe; done
cd /
runuser -u tester -- env HOME=/home/tester /usr/lib/ayusos-control-center/pending.py > /probe/report
head -c 600 /probe/report
