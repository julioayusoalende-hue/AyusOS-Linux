#!/bin/bash
set -Eeuo pipefail
test "$(cat /etc/hostname)" = ayus-lab
systemd-detect-virt --vm
mkdir /probe
cd /probe
tar -xf /dev/vdb
sha256sum -c SHA256SUMS
gpg --batch --pinentry-mode loopback --passphrase '' --quick-gen-key 'Lab <lab@example.invalid>' ed25519 sign 1d
key=$(gpg --batch --with-colons --list-keys lab@example.invalid | awk -F: '$1=="fpr"&&!n++{print $10}')
gpg --export "$key" >public.gpg
pacman-key --add public.gpg
pacman-key --lsign-key "$key"
install -d -o tester /home/tester/recipe
for n in aaa-unused aaa-explicit aaa-needed aaa-consumer; do
    cat >/home/tester/recipe/PKGBUILD <<PKG
pkgname=$n
pkgver=1
pkgrel=1
arch=(any)
license=(MIT)
package() { install -Dm644 /etc/hostname "\$pkgdir/opt/$n"; }
PKG
    if [[ $n == aaa-consumer ]]; then echo 'depends=(aaa-needed)' >>/home/tester/recipe/PKGBUILD; fi
    (cd /home/tester/recipe; runuser -u tester -- makepkg --cleanbuild --nodeps --noconfirm)
done
cp /home/tester/recipe/*.pkg.tar.zst .
for f in *.pkg.tar.zst; do gpg --batch -u "$key" --detach-sign "$f"; done
pacman -U --noconfirm ./*.pkg.tar.zst
pacman -D --asdeps aaa-needed aaa-unused
helper=/usr/lib/ayusos-control-center/resources.py
u(){ runuser -u tester -- env HOME=/home/tester "$@"; }
u "$helper" pacman | tee native.json
grep -F aaa-unused native.json
if grep -E 'aaa-needed|aaa-explicit' native.json; then exit 1; fi
token=$(python -c 'import json;print(json.load(open("native.json"))["token"])')
pacman -D --asexplicit aaa-unused
if u "$helper" pacman | grep aaa-unused; then exit 1; fi
if python -I - "$helper" "$token" <<'PY'
import sys,runpy
runpy.run_path(sys.argv[1])['select_row']('pacman',sys.argv[2],'aaa-unused')
PY
then exit 1; fi
pacman -D --asdeps aaa-unused
echo STALE_PLAN_DENIED
u mkdir -p /home/tester/.local/state/arch-update
for lock in operation consulta; do
    u flock /home/tester/.local/state/arch-update/$lock.lock bash -c '/usr/lib/ayusos/software-restart probe; test $? = 17'
done
echo LOCKS_DENIED
u flock /home/tester/.local/state/arch-update/operation.lock bash -c '/usr/lib/ayusos-control-center/resources.py user invalid demo 2> /home/tester/locked; grep -F "otra operación" /home/tester/locked'
mkdir -p runtime/files runtime/usr/share/test
for id in org.ayusos.Unused org.ayusos.Pinned; do
    echo "$id" >runtime/usr/share/test/value
    printf '[Runtime]\nname=%s\nruntime=%s/x86_64/stable\nsdk=%s/x86_64/stable\n' "$id" "$id" "$id" >runtime/metadata
    flatpak build-export --runtime --arch=x86_64 --gpg-sign="$key" --gpg-homedir=/root/.gnupg repo runtime stable
done
flatpak build-update-repo --gpg-sign="$key" --gpg-homedir=/root/.gnupg repo
chmod -R a+rX repo
for scope in system user; do
    fp=(flatpak --system)
    if [[ $scope == user ]]; then fp=(u dbus-run-session -- flatpak --user); fi
    "${fp[@]}" remote-add --gpg-import=/probe/public.gpg local file:///probe/repo
    "${fp[@]}" install --noninteractive local runtime/org.ayusos.Unused/x86_64/stable runtime/org.ayusos.Pinned/x86_64/stable
    "${fp[@]}" pin --remove runtime/org.ayusos.Unused/x86_64/stable
    "${fp[@]}" pin
    u "$helper" "$scope" | tee "$scope.json"
    grep -F org.ayusos.Unused "$scope.json"
    if grep -F org.ayusos.Pinned "$scope.json"; then exit 1; fi
done
