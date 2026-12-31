#!/bin/bash
set -Eeuo pipefail
test -c /dev/kvm
# Verify exact immutable V3 cache and signed candidate before creating lab media.
(cd staging && sha256sum -c SHA256SUMS)
test "$(cat staging/source-commit.txt)" = 88acfcd0ba7c1863b8ba382eca6647356115f742
iso=$(realpath "$(find staging -maxdepth 1 -name '*.iso' -type f)")
test "$(stat -c %s "$iso")" = 7124873216
echo "77f4bcec4e13db2cff3ea5e9ae319de3d978d3410cb5222b43ea368e3f787515  $iso" | sha256sum -c -
mkdir -p live-proof tools-media/fixture
cp -a candidate-bundle tools-media/candidate
cp tests/rolling25/http416-live-package.sh tools-media/package.sh
cp tests/rolling25/http416-live-range.sh tools-media/native-range.sh
cp tests/rolling25/http416-live-entry.sh tools-media/entry.sh
cat >landlock.c <<'C'
#include <linux/landlock.h>
#include <sys/syscall.h>
#include <unistd.h>
#include <stdio.h>
int main(void) {
    long v=syscall(SYS_landlock_create_ruleset, NULL, 0, LANDLOCK_CREATE_RULESET_VERSION);
    if(v<=0) { perror("landlock"); return 1; }
    printf("NATIVE_LANDLOCK_ABI %ld\n",v); return 0;
}
C
gcc -Wall -Wextra -Werror -static landlock.c -o tools-media/landlock
# Build exactly two synthetic archives and databases outside the guest. The
# guest never downloads compiler dependencies or accesses any external server.
useradd -m -U fixturebuilder
fixture_tmp=$(mktemp -d)
chmod 755 "$fixture_tmp"
install -d -o fixturebuilder -g fixturebuilder "$fixture_tmp/build"
export GNUPGHOME="$fixture_tmp/gnupg"
install -d -m700 "$GNUPGHOME"
gpg --batch --passphrase '' --quick-generate-key 'AyusOS HTTP416 Live fixture' ed25519 sign 0
fingerprint=$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1=="fpr"{print $10;exit}')
[[ "$fingerprint" =~ ^[0-9A-F]{40}$ ]]
gpg --batch --export "$fingerprint" >tools-media/fixture/fixture.gpg
printf '%s\n' "$fingerprint" >tools-media/fixture/FINGERPRINT
for n in 4 5; do
  version="$n.0"
  repo="tools-media/fixture/repo$n"
  mkdir -m755 "$repo"
  cat >"$fixture_tmp/build/PKGBUILD" <<PKG
pkgname=ayus-plan-test-fixture
pkgver=$version
pkgrel=1
pkgdesc='Disposable signed HTTP416 fixture'
arch=('any')
license=('GPL-3.0-or-later')
package() {
    install -d "\$pkgdir/usr/share/ayus-plan-test-fixture"
    printf '%s\n' '$version' > "\$pkgdir/usr/share/ayus-plan-test-fixture/value"
}
PKG
  chown fixturebuilder: "$fixture_tmp/build/PKGBUILD"
  (cd "$fixture_tmp/build"; runuser -u fixturebuilder -- env HOME=/home/fixturebuilder makepkg --noconfirm --cleanbuild)
  name="ayus-plan-test-fixture-$version-1-any.pkg.tar.zst"
  install -m644 "$fixture_tmp/build/$name" "$repo/$name"
  gpg --batch --local-user "$fingerprint" --detach-sign "$repo/$name"
  repo-add -s -k "$fingerprint" "$repo/ayus-plan-lab.db.tar.gz" "$repo/$name"
  for f in ayus-plan-lab.db ayus-plan-lab.db.sig ayus-plan-lab.files ayus-plan-lab.files.sig; do
    cp -L "$repo/$f" "$repo/$f.regular"
    mv -f "$repo/$f.regular" "$repo/$f"
  done
  gpgv --keyring "$PWD/tools-media/fixture/fixture.gpg" "$repo/ayus-plan-lab.db.sig" "$repo/ayus-plan-lab.db"
  gpgv --keyring "$PWD/tools-media/fixture/fixture.gpg" "$repo/$name.sig" "$repo/$name"
done
gpgconf --kill gpg-agent
unset GNUPGHOME
rm -rf -- "$fixture_tmp"
(cd tools-media && find . -type f -print0 | sort -z | xargs -0 sha256sum > /tmp/ayus-tools-sha)
mv /tmp/ayus-tools-sha tools-media/SHA256SUMS.live
(cd tools-media && sha256sum -c SHA256SUMS.live)
xorriso -as mkisofs -quiet -R -J -V AYUSLAB -o tools.iso tools-media
sha256sum tools.iso >live-proof/tools.sha
# Use exact LTS kernel/initramfs and rendered command line from ISO; no ISO
# modification. Disable copytoram only for memory conservation. No NIC or
# persistent writable disk. Private ttyS1 debug shell in this disposable VM.
xorriso -osirrox on -indev "$iso" -extract /boot/grub/grub.cfg grub.cfg
xorriso -osirrox on -indev "$iso" -extract /arch/boot/x86_64/vmlinuz-linux-cachyos-lts kernel
xorriso -osirrox on -indev "$iso" -extract /arch/boot/x86_64/initramfs-linux-cachyos-lts.img initramfs
sha256sum kernel initramfs grub.cfg >live-proof/boot.sha
cmdline=$(python - <<'PY'
from pathlib import Path
lines=[l.strip() for l in Path('grub.cfg').read_text().splitlines() if l.strip().startswith('linux /arch/boot/x86_64/vmlinuz-linux-cachyos-lts ') and 'nomodeset' not in l]
assert len(lines)==1,lines
s=lines[0].split(' ',2)[2]
assert 'archisosearchuuid=' in s and '%' not in s,s
print(s.replace('copytoram=auto','copytoram=n')+' console=tty0 console=ttyS0,115200 systemd.debug_shell=ttyS1 ayus_http416_live_lab')
PY
)
printf '%s\n' "$cmdline" >live-proof/cmdline.txt
umask 077
qemu-system-x86_64 -enable-kvm -cpu host -smp 2 -m 8192 \
  -nodefaults -machine q35,accel=kvm -device virtio-vga -display none \
  -device qemu-xhci -device usb-tablet -device usb-kbd \
  -kernel kernel -initrd initramfs -append "$cmdline" \
  -drive if=none,id=liveiso,file="$iso",format=raw,media=cdrom,readonly=on \
  -device ide-cd,drive=liveiso,bus=ide.0 \
  -drive if=none,id=toolsiso,file="$PWD/tools.iso",format=raw,media=cdrom,readonly=on \
  -device ide-cd,drive=toolsiso,bus=ide.1 \
  -serial file:live-proof/boot.log \
  -chardev socket,id=lab,path="$PWD/live-proof/serial.sock",server=on,wait=off \
  -serial chardev:lab -qmp unix:"$PWD/live-proof/qmp.sock",server=on,wait=off \
  -nic none -no-reboot >live-proof/qemu.log 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; tail -100 live-proof/serial.log 2>/dev/null || true; tail -80 live-proof/boot.log 2>/dev/null || true; cat live-proof/qemu.log' EXIT
timeout 15m python tests/rolling25/http416-live-drive.py "$pid"
grep -Fx NATIVE_PACKAGE_AND_RANGE_PASS live-proof/serial.log
grep -Fx LIVE_SIGNED_PACKAGE_GUI_PASS live-proof/ui-proof.log
