set -euo pipefail
test -f /.dockerenv
sed -i '/^\[options\]/a DisableSandboxNetwork' /etc/pacman.conf
pacman -Syu --noconfirm --needed libnotify diffutils base-devel qt6-base qt6-declarative qt6-svg kirigami breeze-icons polkit util-linux pacman-contrib desktop-file-utils ttf-dejavu python-gobject
useradd -m builder
cd /home/builder
cp -r /src center
sed -i "s/^pkgrel=10$/pkgrel=10.$1/" center/PKGBUILD
chown -R builder center /packages
cd center
runuser -u builder -- env PKGDEST=/packages makepkg --cleanbuild --noconfirm
