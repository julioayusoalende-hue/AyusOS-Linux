#!/bin/bash
set -Eeuo pipefail
test "$(id -u)" = 0
grep -qw ayus_http416_live_lab /proc/cmdline
test -d /run/archiso/bootmnt
systemd-detect-virt --vm
test ! -e /.dockerenv
test "$(findmnt -no FSTYPE /)" = overlay
grep -qw landlock /sys/kernel/security/lsm
root=$(realpath "$1")
cd "$root"
: <<'C'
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
chmod 755 "$root"
test -x "$root/landlock"
getent passwd alpm
runuser -u alpm -- "$root/landlock"
pacman-conf DownloadUser | grep -Fx alpm
if pacman-conf | grep -E '^DisableSandbox'; then exit 1; fi
echo NATIVE_FULL_PACMAN_SANDBOX_CONFIG_PASS
cd candidate
sha256sum -c SHA256SUMS
key=$(cat FINGERPRINT)
test "$key" = B12FC0B6960D4CF7D0FF6D5AB24123C920CE57FA
[[ "$key" =~ ^[0-9A-F]{40}$ ]]
actual=$(gpg --batch --show-keys --with-colons test.gpg|awk -F: '$1=="fpr"{print $10;exit}')
test "$actual" = "$key"
archive=$(find "$PWD" -maxdepth 1 -name 'ayusos-apps-*.pkg.tar.zst' -type f)
[[ $(printf '%s\n' "$archive"|wc -l) = 1 && -n "$archive" ]]
echo "7a7d632073cd08f6fda9ee6f8e98172eebee3d6adc8e29c4be6e365107ca6663  $archive" | sha256sum -c -
echo "92d97b4e7b2e8091f60ddbd47b1d93b50277b98f05f0ae8acbb0921f3cfd0920  ayusos.db" | sha256sum -c -
cp -L ayusos.db ayus-candidate.db
cp -L ayusos.db.sig ayus-candidate.db.sig
db="$PWD/ayus-candidate.db"
test -f "$archive.sig" && test -f "$db" && test -f "$db.sig"
target=$(pacman -Qp "$archive")
[[ "$target" == 'ayusos-apps '* ]]
before=$(pacman -Q ayusos-apps)
test "$target" = "ayusos-apps 2026.12.31.1-1.529521103080001"
test "$before" = "ayusos-apps 2026.12.30.3-1.528477147390001"
test "$(vercmp "$(echo "$target"|cut -d' ' -f2)" "$(echo "$before"|cut -d' ' -f2)")" -gt 0
printf 'CANDIDATE_PREVIOUS %s\nCANDIDATE_TARGET %s\n' "$before" "$target"
# Only the disposable lab signing key is trusted in this VM, then removed.
fingerprints=$(gpg --batch --homedir /etc/pacman.d/gnupg --list-keys --with-colons | awk -F: '$1=="fpr"{print $10}')
! grep -Fxq "$key" <<<"$fingerprints"
trap 'pacman-key --delete "$key" >/dev/null 2>&1 || true' EXIT
pacman-key --add test.gpg
pacman-key --lsign-key "$key"
pacman-key --verify "$archive.sig" "$archive"
pacman-key --verify "$db.sig" "$db"
cat >"$root/candidate.conf" <<CONF
[options]
Architecture = auto
SigLevel = Required DatabaseRequired TrustedOnly
LocalFileSigLevel = Required TrustedOnly
DownloadUser = alpm
ParallelDownloads = 10
[ayus-candidate]
Server = file://$PWD
CONF
test "$(pacman-conf --config "$root/candidate.conf" --repo-list)" = ayus-candidate
pacman-conf --config "$root/candidate.conf" DownloadUser | grep -Fx alpm
pacman-conf --config "$root/candidate.conf" SigLevel | tee "$root/candidate-effective-siglevel.log"
grep -Eq '(^|[[:space:]])(Required|PackageRequired)($|[[:space:]])' "$root/candidate-effective-siglevel.log"
grep -Eq '(^|[[:space:]])(Required|DatabaseRequired)($|[[:space:]])' "$root/candidate-effective-siglevel.log"
if grep -E "Never|Optional|TrustAll|UnknownOK|MarginalOK" "$root/candidate-effective-siglevel.log"; then exit 1; fi
if pacman-conf --config "$root/candidate.conf" | grep -E '^DisableSandbox'; then exit 1; fi
sha256sum /etc/pacman.conf >"$root/system-config.sha"
if [[ -f /etc/pacman.d/ayusos.conf ]]; then sha256sum /etc/pacman.d/ayusos.conf >>"$root/system-config.sha"; fi
pacman -Q >"$root/inventory-before"
pacman --config "$root/candidate.conf" -Dk
pacman --config "$root/candidate.conf" -Syu --noconfirm --noprogressbar
test "$(pacman -Q ayusos-apps)" = "$target"
pacman -Q | sed '/^ayusos-apps /d' | cmp - <(sed '/^ayusos-apps /d' "$root/inventory-before")
sha256sum -c "$root/system-config.sha"
pacman -Qoq /usr/lib/ayusos/software-commit | grep -Fx ayusos-apps
bsdtar -xOf "$archive" usr/lib/ayusos/software-commit | sha256sum >"$root/helper-archive.sha"
test "$(cut -d' ' -f1 "$root/helper-archive.sha")" = "$(sha256sum /usr/lib/ayusos/software-commit | cut -d' ' -f1)"
test "$(cat HELPER_SHA256)" = 18c2d20d6e56b0a7f0d017fc15adb767dd23c4b5d78e3560e5201ae48803e14d
echo "18c2d20d6e56b0a7f0d017fc15adb767dd23c4b5d78e3560e5201ae48803e14d  /usr/lib/ayusos/software-commit" | sha256sum -c -
pacman --config "$root/candidate.conf" -Dk
echo CANDIDATE_SIGNED_PACKAGE_UPGRADE_PASS
cd "$root"
mkdir -p evidence
# Private mount namespace for two synthetic independent probes only. The
# actual helper, package manager, signatures, cache and kernel sandbox are real.
unshare --mount --propagation private -- bash "$root/native-range.sh" "$root"
sha256sum -c "$root/system-config.sha"
pacman --config "$root/candidate.conf" -Dk
echo NATIVE_CONFIGURATION_PRESERVED_PASS
echo NATIVE_PACKAGE_AND_RANGE_PASS
