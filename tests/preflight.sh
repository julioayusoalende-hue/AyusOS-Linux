#!/bin/bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$(dirname "$0")/.."
printf '[cachyos]\nInclude = /etc/pacman.d/cachyos-mirrorlist\n' > "$tmp/more"
printf 'Server = https://backup.example/repo/$arch/$repo\n' > "$tmp/cachyos-mirrorlist"
sed -e "s|^lists=.*|lists=$tmp|" -e "s|cp /etc/pacman-more.conf|cp $tmp/more|" \
    -e '/^bash .*detect-architecture/d' archiso/airootfs/usr/local/bin/ayusos-preflight > "$tmp/check"
cat > "$tmp/pacman" <<'STUB'
#!/bin/bash
set -eu
grep -Fxq 'SigLevel = Required DatabaseRequired TrustedOnly' "$2"
list=$(awk '/^Include/ {print $3}' "$2")
if grep -q backup.example "$list" && [[ ${FAIL_ALL:-} != 1 ]]; then exit 0; fi
echo 'invalid signature' >&2
exit 1
STUB
chmod +x "$tmp/pacman"
export PATH="$tmp:$PATH"
bash "$tmp/check"
grep -Fxq 'Server = https://backup.example/repo/$arch_v3/$repo' "$tmp/cachyos-v3-mirrorlist"
if FAIL_ALL=1 bash "$tmp/check"; then exit 1; fi

# Test the installer patch twice, and reject an unrecognizable upstream module.
patch=archiso/airootfs/usr/local/bin/ayusos-calamares-quiet-umount
printf '%s\n' '    subprocess.check_call(["umount", "-v", root_mount_point])' > "$tmp/mount.py"
bash "$patch" "$tmp/mount.py"
grep -Fxq '    subprocess.check_call(["umount", root_mount_point])' "$tmp/mount.py"
bash "$patch" "$tmp/mount.py"
printf '%s\n' 'unexpected upstream code' > "$tmp/mount.py"
if bash "$patch" "$tmp/mount.py"; then exit 1; fi

# Calamares selects the snapshot backend once it knows the root FS and loader.
# Unconditional packages make gucc try Btrfs snapshots on ext4, XFS and F2FS.
installer=archiso/airootfs/usr/local/bin/ayusos-configure-calamares
if grep -Eq 'snapper --root=|limine-snapper-sync|(^|[ (])snapper([ )]|$)' "$installer"; then
    echo "Snapper debe depender del sistema de archivos de destino" >&2
    exit 1
fi
# Require the complete AyusOS package set without tying the test to its order.
ayusos_apps=$(grep -E '^[[:space:]]*base_apps\+=\(' "$installer" | grep -E '(^|[[:space:](])ayusos-apps([[:space:])]|$)')
for package in ayusos-apps ayusos-branding limine-editor ayusos-icons ayusos-control-center; do
    grep -Eq "(^|[[:space:](])${package}([[:space:])]|$)" <<< "$ayusos_apps"
done
