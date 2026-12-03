#!/bin/bash
set -euo pipefail

if (( $# > 1 )); then
    echo "Uso: sudo $0 [ruta-de-salida.iso]" >&2
    exit 2
fi
if (( EUID != 0 )) || [[ $(dpkg --print-architecture) != amd64 ]]; then
    echo 'La compilación requiere permisos de administrador en Ubuntu amd64.' >&2
    exit 1
fi
for comando in debootstrap grub-mkrescue mksquashfs xorriso mformat gtk-update-icon-cache curl gpgv python3; do
    command -v "$comando" >/dev/null || { echo "Falta $comando; consulta ubuntu/README.md." >&2; exit 1; }
done
for plataforma in i386-pc x86_64-efi; do
    test -f "/usr/lib/grub/$plataforma/modinfo.sh" || { echo "Faltan los módulos GRUB para $plataforma." >&2; exit 1; }
done

fuente=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
salida=$(realpath -m -- "${1:-AyusOS-Linux-Ubuntu-26.04-amd64.iso}")
if [[ -e "$salida" || -e "$salida.sha256" || ! -d $(dirname -- "$salida") ]]; then
    echo "La salida ya existe o su directorio no existe: $salida" >&2
    exit 1
fi
trabajo=$(mktemp -d -- "${TMPDIR:-/var/tmp}/ayusos-ubuntu.XXXXXXXX")
trap 'echo "Compilación interrumpida. Archivos de trabajo: $trabajo" >&2' ERR
raiz=$trabajo/raiz
medio=$trabajo/medio
mkdir -p "$medio/casper" "$medio/boot/grub" "$medio/.disk"

debootstrap --arch=amd64 --variant=minbase --include=ca-certificates \
    --keyring=/usr/share/keyrings/ubuntu-archive-keyring.gpg \
    resolute "$raiz" https://archive.ubuntu.com/ubuntu/ /usr/share/debootstrap/scripts/gutsy

montajes=()
desmontar() {
    local indice
    for ((indice=${#montajes[@]}-1; indice>=0; indice--)); do
        umount --recursive "${montajes[indice]}" || return
        unset 'montajes[indice]'
    done
}
trap desmontar EXIT
mount --bind "$raiz" "$raiz"
montajes+=("$raiz")
mount --make-rprivate "$raiz"
mount --bind /dev "$raiz/dev"
montajes+=("$raiz/dev")
mount --make-rprivate "$raiz/dev"
mount -t devpts devpts "$raiz/dev/pts"
mount -t proc proc "$raiz/proc"
montajes+=("$raiz/proc")
mount -t sysfs sysfs "$raiz/sys"
montajes+=("$raiz/sys")

cp -a --no-preserve=ownership "$fuente/config/." "$raiz/"
# La copia del árbol de trabajo puede heredar escritura de grupo.
# GRUB ejecuta estos archivos como root y AiO exige permisos seguros.
chmod 0755 "$raiz" "$raiz/etc" "$raiz/etc/default" \
    "$raiz/etc/default/grub.d" "$raiz/etc/default/grub-btrfs" "$raiz/etc/grub.d"
chmod 0644 "$raiz/etc/default/grub.d/ayusos.cfg" "$raiz/etc/default/grub-btrfs/config"
chmod 0755 "$raiz/etc/grub.d/41_snapshots-btrfs"
rm -f -- "$raiz/etc/apt/sources.list"
cp -L --remove-destination /etc/resolv.conf "$raiz/etc/resolv.conf"
printf '#!/bin/sh\nexit 101\n' > "$raiz/usr/sbin/policy-rc.d"
chmod 0755 "$raiz/usr/sbin/policy-rc.d"

en_raiz() {
    chroot "$raiz" env TMPDIR=/tmp DEBIAN_FRONTEND=noninteractive "$@"
}
mapfile -t paquetes < <(cat "$fuente/paquetes.txt" "$fuente/base-ubuntu.txt" "$fuente/config/usr/share/ayusos/aplicaciones-ampliadas")
aio_version=1.6.19
aio_deb=aio-debian-gui_${aio_version}_all.deb
curl --fail --location --retry 3 --output "$raiz/tmp/$aio_deb" \
    "https://github.com/julioayusoalende-hue/AIO-Debian-GUI/releases/download/v$aio_version/$aio_deb"
printf 'ba01c319b49933d09532641f528392578564820a4ae0eeae13f6a3f67cc648cb  %s\n' \
    "$raiz/tmp/$aio_deb" | sha256sum --check --strict
chrome_deb=google-chrome-stable_amd64.deb
"$fuente/descargar-chrome.sh" "$raiz/tmp" "$fuente/claves/google-linux.gpg"
test "$(dpkg-deb -f "$raiz/tmp/$chrome_deb" Package)" = google-chrome-stable
terminal_deb=ayusos-terminal-ghostty_1.0_all.deb
dpkg-deb --root-owner-group --build "$fuente/terminal-ghostty" "$raiz/tmp/$terminal_deb"
en_raiz apt-get -o Acquire::Languages=none update
en_raiz apt-get install -y --no-install-recommends --no-remove "${paquetes[@]}" "/tmp/$aio_deb" "/tmp/$chrome_deb" "/tmp/$terminal_deb"
en_raiz dpkg-query -W -f='${db:Status-Status} ${Package} ${Version}\n' > "$trabajo/paquetes-instalados"
if grep -Eq '^installed (snapd|gnome-software|gnome-software-plugin-snap|app-center|ubuntu-app-center|snap-store) ' \
    "$trabajo/paquetes-instalados"; then
    echo 'Se ha instalado Snap o un centro de aplicaciones ajeno a AiO.' >&2
    exit 1
fi
if grep -Eq '^installed (gnome-terminal|ptyxis|xterm) ' "$trabajo/paquetes-instalados"; then
    echo 'La imagen contiene otro emulador de terminal además de Ghostty.' >&2
    exit 1
fi
test -x "$raiz/usr/lib/aio-debian-gui/software_manager/admin.py"
"$fuente/ajustar-aio.sh" "$raiz"
"$fuente/instalar-extensiones.sh" "$raiz"

en_raiz dpkg-divert --local --rename --add /etc/os-release
ln -s ayusos-release "$raiz/etc/os-release"
"$fuente/aplicar-marca.sh" "$raiz"
printf 'AyusOS Linux · Ubuntu 26.04 LTS \\n \\l\n' > "$raiz/etc/issue"
printf 'LANG=es_ES.UTF-8\n' > "$raiz/etc/default/locale"
printf 'es_ES.UTF-8 UTF-8\n' > "$raiz/etc/locale.gen"
en_raiz locale-gen
# El lanzador propio usa el instalador con el branding y la configuración de AyusOS.
install -d -m 1777 "$raiz/var/crash"
install -m 0644 "$fuente/config/etc/default/console-setup" "$raiz/etc/default/console-setup"
en_raiz setupcon --save-only
en_raiz dconf update
ln -sfn /usr/share/zoneinfo/Europe/Madrid "$raiz/etc/localtime"
printf 'Europe/Madrid\n' > "$raiz/etc/timezone"
printf 'ayusos\n' > "$raiz/etc/hostname"
cat >> "$raiz/etc/casper.conf" <<'CASPER'
export USERNAME="ayusos"
export USERFULLNAME="AyusOS Live"
export HOST="ayusos"
export BUILD_SYSTEM="Ubuntu"
export FLAVOUR="AyusOS"
CASPER
en_raiz flatpak remote-add --system --if-not-exists --from flathub \
    /etc/flatpak/remotes.d/flathub.flatpakrepo
en_raiz flatpak remotes --system --columns=name | grep -Fx flathub
en_raiz flatpak install --system --noninteractive -y flathub org.mozilla.thunderbird_esr

en_raiz systemctl enable NetworkManager.service systemd-resolved.service gdm.service \
    grub-btrfsd.service ayusos-snapshot-inicial.service
en_raiz systemctl set-default graphical.target
en_raiz update-initramfs -u -k all
kernel=$(find "$raiz/boot" -maxdepth 1 -name 'vmlinuz-*-generic' -printf '%f\n' | sort -V | tail -n 1)
test -n "$kernel"
cp -- "$raiz/boot/$kernel" "$medio/casper/vmlinuz"
initrd=/boot/initrd.img-${kernel#vmlinuz-}
en_raiz lsinitramfs "$initrd" > "$trabajo/initrd-archivos"
grep -Fxq scripts/casper "$trabajo/initrd-archivos"
cp -- "$raiz$initrd" "$medio/casper/initrd"
awk '$1 == "installed" {print $2, $3}' "$trabajo/paquetes-instalados" > "$medio/casper/filesystem.manifest"
cp -- "$fuente/grub.cfg" "$medio/boot/grub/grub.cfg"
cp -- "$fuente/config/usr/share/backgrounds/ayusos/arranque.png" "$medio/boot/grub/ayusos.png"
printf 'AyusOS Linux - Ubuntu 26.04 LTS amd64\n' > "$medio/.disk/info"

en_raiz apt-get clean
rm -f -- "$raiz/tmp/$aio_deb" "$raiz/tmp/$chrome_deb" "$raiz/tmp/$terminal_deb" "$raiz/usr/sbin/policy-rc.d"
ln -sfn /run/systemd/resolve/stub-resolv.conf "$raiz/etc/resolv.conf"
truncate -s 0 "$raiz/etc/machine-id"
rm -f -- "$raiz/var/lib/dbus/machine-id"
ln -s /etc/machine-id "$raiz/var/lib/dbus/machine-id"
desmontar

mksquashfs "$raiz" "$medio/casper/filesystem.squashfs" -noappend -comp zstd
rm -rf -- "$raiz"
(
    cd -- "$medio"
    find . -type f ! -name md5sum.txt -print0 | sort -z | xargs -0 md5sum > md5sum.txt
)
grub-mkrescue -o "$trabajo/ayusos.iso" "$medio" -- -volid AYUSOS_UBUNTU_2604
rm -rf -- "$medio"
chmod 0644 "$trabajo/ayusos.iso"
mv -- "$trabajo/ayusos.iso" "$salida"
(cd -- "$(dirname -- "$salida")" && sha256sum -- "$(basename -- "$salida")") > "$salida.sha256"
rm -rf -- "$trabajo"
printf 'Imagen y suma SHA-256 generadas en %s\n' "$salida"
