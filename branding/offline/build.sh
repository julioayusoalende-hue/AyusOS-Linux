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
# One isolated signed database sync, then separately resolve BIOS and EFI
# Btrfs supersets (their recovery packages may conflict). Never install both.
main="$root/usr/lib/calamares/modules/ayusosoffline/main.py"
pacman --config "$config" --dbpath "$dest/db" --cachedir "$dest/pkg" --logfile /dev/null \
    --noconfirm -Sy
for firmware in bios efi; do
    selection_text=$(python "$main" --selection "$dest" btrfs "$firmware")
    mapfile -t selection <<<"$selection_text"
    pacman --config "$config" --dbpath "$dest/db" --cachedir "$dest/pkg" --logfile /dev/null \
        --noconfirm -Sw "${selection[@]}"
done
cd "$dest"
test -s db/sync/ayusos.db.sig
test -s db/sync/cachyos.db.sig
for pkg in cachyos-recovery cachyos-recovery-legacy cachyos-snapper-support; do
    match=$(find pkg -maxdepth 1 -name "$pkg-[0-9]*.pkg.tar.zst" | wc -l)
    test "$match" = 1
done
# No network servers, and no unsigned substitute index created from local files.
cat > local.conf <<'CONF'
[options]
Architecture = auto
SigLevel = Required DatabaseOptional
NoExtract = usr/share/wallpapers/cachyos-wallpapers/* usr/share/wallpapers/Next/*
[ayusos]
SigLevel = PackageRequired DatabaseRequired TrustedOnly
Server = file:///opt/ayusos-offline/pkg
[cachyos]
SigLevel = PackageRequired DatabaseRequired TrustedOnly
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
