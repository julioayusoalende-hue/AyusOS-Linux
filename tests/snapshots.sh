#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export tmp PATH="$tmp/usr/bin:$PATH"
mkdir -p "$tmp"/{usr/bin,etc/snapper/configs,usr/share/libalpm/hooks,etc/pacman.d/hooks}
sed -E "s@/(usr/|etc/|run/|var/|[.]snapshots)@$tmp/\1@g" branding/packages/prepare-snapper > "$tmp/pre"
cat > "$tmp/usr/bin/findmnt" <<'EOF'
#!/bin/bash
if [[ $2 == FSROOT ]]; then echo "${ROOTFS:-/@}"; else echo "${FS:-btrfs}"; fi
EOF
cat > "$tmp/usr/bin/snapper" <<'EOF'
#!/bin/bash
echo "$*" >> "$tmp/actions"
if [[ $4 == create-config ]]; then echo 'SUBVOLUME="/"' > "$tmp/etc/snapper/configs/root"; fi
exit "${FAIL:-0}"
EOF
printf '#!/bin/bash\necho same\n' > "$tmp/usr/bin/stat"
printf '#!/bin/bash\necho "$*" >> "$tmp/actions"\n' > "$tmp/usr/bin/systemctl"
chmod +x "$tmp"/usr/bin/*
FS=ext4 bash "$tmp/pre"
ROOTFS=/@/.snapshots/5/snapshot bash "$tmp/pre"
SNAP_PAC_SKIP=1 bash "$tmp/pre"
test ! -e "$tmp/actions"
bash "$tmp/pre"
bash "$tmp/pre"
test "$(grep -c 'create-config' "$tmp/actions")" = 1
test "$(grep -c 'create --read-only' "$tmp/actions")" = 2
if FAIL=1 bash "$tmp/pre"; then exit 1; fi
touch "$tmp/usr/share/libalpm/hooks/05-snap-pac-pre.hook"
FAIL=1 bash "$tmp/pre"
test "$(grep -c 'create --read-only' "$tmp/actions")" = 3
grep -Fxq AbortOnFail branding/packages/04-ayusos-snapper.hook
echo "Snapper OK"
