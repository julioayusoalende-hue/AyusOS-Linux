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
