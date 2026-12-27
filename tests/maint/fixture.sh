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
systemctl enable ayusos-maintenance.timer
test ! -e /etc/ayusos-maintenance-owner
systemctl start ayusos-maintenance.service
pacman -Q >before
grep '^ayusos-control-center 1.0.0-9.520312642450001$' before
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
grep -Fx "ayusos-control-center 1.0.0-10.$(cat revision)" after
pacman -Qkk ayusos-control-center
systemctl daemon-reload
systemctl is-enabled ayusos-maintenance.timer
echo ONLY_CENTER_UPGRADED
test ! -e /etc/ayusos-maintenance-owner
systemctl start ayusos-maintenance.service
test ! -e /etc/ayusos-maintenance-owner
echo LEGACY_CACHE_ONLY
pacman -D --asdeps tree
pacman -Qdt |grep '^tree '
pacman -D --asexplicit nano
for x in tree; do
    file=$(pacman -Sp --print-format '%f' "extra/$x")
    path=/var/cache/pacman/pkg/$file
    test -f "$path" || pacman -Sw --noconfirm "extra/$x"
    bsdtar -xOf /var/lib/pacman/sync/extra.db "$x-$(pacman -Q "$x"|cut -d" " -f2)/desc" |awk '/^%PGPSIG%$/{getline;print;exit}' >sig64 || test -s sig64
    base64 -d sig64 >"$path.sig"
    pacman-key --verify "$path.sig" "$path"
done
u(){ runuser -u tester -- env HOME=/home/tester "$@"; }
u mkdir -p /home/tester/.local/state/arch-update
for lock in operation consulta; do
    u flock /home/tester/.local/state/arch-update/$lock.lock bash -c '/usr/lib/ayusos/software-restart probe; test $? = 17'
done
echo LOCKS_DENIED
mkdir -p runtime/files runtime/usr/share/test
for id in org.ayusos.Unused org.ayusos.Pinned; do
    echo "$id" >runtime/usr/share/test/value
    printf '[Runtime]\nname=%s\nruntime=%s/x86_64/stable\nsdk=%s/x86_64/stable\n' "$id" "$id" >runtime/metadata
    flatpak build-export --runtime --arch=x86_64 repo runtime stable
    flatpak build-bundle --runtime repo "$id.flatpak" "$id" stable
done
for scope in system user; do
    fp=(flatpak --system)
    if [[ $scope == user ]]; then fp=(u dbus-run-session -- flatpak --user); fi
    for id in org.ayusos.Unused org.ayusos.Pinned; do
        "${fp[@]}" install --noninteractive --bundle "/probe/$id.flatpak"
    done
    "${fp[@]}" pin
    if "${fp[@]}" pin | grep -Fxq runtime/org.ayusos.Unused/x86_64/stable; then "${fp[@]}" pin --remove runtime/org.ayusos.Unused/x86_64/stable; fi
    "${fp[@]}" pin
    if ! "${fp[@]}" pin | grep -q org.ayusos.Pinned; then
    "${fp[@]}" pin runtime/org.ayusos.Pinned/x86_64/stable
    fi
    "${fp[@]}" info --show-origin org.ayusos.Unused >"$scope.origin"
    "${fp[@]}" info --show-commit org.ayusos.Unused >"$scope.commit"
    u /usr/lib/ayusos-control-center/resources.py "$scope" | tee "$scope.json"
    grep -F org.ayusos.Unused "$scope.json"
    if grep -F org.ayusos.Pinned "$scope.json"; then exit 1; fi
done
for n in {1..5}; do echo cache >/var/cache/pacman/pkg/ayuslab-$n-1-any.pkg.tar.zst; done
u bash -c 'mkdir -p ~/.var/app/org.ayusos.Demo; echo personal >~/.var/app/org.ayusos.Demo/data'
u /usr/lib/ayusos-control-center/upkeep.py scan
