#!/bin/bash
# Resolve from an empty local database, never from packages installed on the runner.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=${1:?live root}
config=${2:?signed pacman configuration}
dest=$root/opt/ayusos-offline
mkdir -p "$dest"/{pkg,db/local}
cp "$here/packages" "$dest/"
printf '%s\n' snapper btrfs-assistant grub-btrfs-support > "$dest/btrfs"
mapfile -t selection < <(cat "$dest/packages" "$dest/btrfs")
pacman --config "$config" --dbpath "$dest/db" --cachedir "$dest/pkg" --logfile /dev/null \
    --noconfirm -Syw limine-snapper-sync "${selection[@]}"
manifest=$(realpath "$here/five.sha256")
cd "$dest"
test -s db/sync/ayusos-testing.db.sig
grep 'pkg.tar.zst$' "$manifest" | (cd pkg && sha256sum -c -)
test -s db/sync/ayusos.db.sig
# No network servers, and no unsigned substitute index created from local files.
cat > local.conf <<'CONF'
[options]
Architecture = auto
SigLevel = Required DatabaseOptional
NoExtract = usr/share/wallpapers/cachyos-wallpapers/* usr/share/wallpapers/Next/*
[ayusos-testing]
SigLevel = PackageRequired DatabaseRequired TrustedOnly
Server = file:///opt/ayusos-offline/pkg
[ayusos]
SigLevel = PackageRequired DatabaseRequired TrustedOnly
Server = file:///opt/ayusos-offline/pkg
[cachyos]
Server = file:///opt/ayusos-offline/pkg
[core]
Server = file:///opt/ayusos-offline/pkg
[extra]
Server = file:///opt/ayusos-offline/pkg
[multilib]
Server = file:///opt/ayusos-offline/pkg
CONF
sha256sum packages btrfs local.conf db/sync/*.db* pkg/*.pkg.tar.* > SHA256SUMS
python "$root/usr/lib/calamares/modules/ayusosoffline/main.py" "$dest"
