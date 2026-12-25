#!/bin/bash
# Real dpkg/APT upgrade in a disposable Debian container; not a Btrfs desktop test.
set -euxo pipefail
export LC_ALL=C
test "${GITHUB_ACTIONS:-}" = true
test "$(id -u)" = 0
test "$(systemd-detect-virt -c)" = docker || test -f /.dockerenv
. /etc/os-release
test "$VERSION_ID" = 13
rootdir="$PWD"; out="$rootdir/upgrade-evidence"; mkdir -p "$out"
exec > >(tee "$out/lab.log") 2>&1
lab=/tmp/ayus20-upgrade
mkdir -p "$lab"; cd "$lab"
export GNUPGHOME="$lab/gnupg"; mkdir -m700 "$GNUPGHOME"
printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d
chmod 755 /usr/sbin/policy-rc.d
# Authenticate official existing stable indexes with the known public fingerprints.
aio=https://raw.githubusercontent.com/julioayusoalende-hue/AIO-Debian-GUI/6f3a6130a20b3ee71b939e84391415ad5016d962
ayus=https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/apt-stable-v3
curl -fsSL --retry 3 "$aio/aio-debian-gui.gpg" -o aio.gpg
curl -fsSL --retry 3 "$aio/dists/stable/InRelease" -o aio-InRelease
gpgv --keyring "$PWD/aio.gpg" --status-fd 1 aio-InRelease | grep -F 'VALIDSIG 04A52381A2035D5B9524CA6AE0E64B8EE0F9000C '
curl -fsSL --retry 3 "$aio/pool/main/a/aio-debian-gui/aio-debian-gui_1.6.19_all.deb" -o aio-debian-gui_1.6.19_all.deb
curl -fsSL --retry 3 "$aio/pool/main/a/ayusos-control-center/ayusos-control-center_1.6.19_all.deb" -o ayusos-control-center_1.6.19_all.deb
curl -fsSL --retry 3 "$ayus/ayusos-archive.asc" -o ayus.asc
gpg --batch --dearmor -o ayus.gpg ayus.asc
curl -fsSL --retry 3 "$ayus/InRelease" -o ayus-InRelease
gpgv --keyring "$PWD/ayus.gpg" --status-fd 1 ayus-InRelease | grep -F 'VALIDSIG D4556BDD015EBB368A903913B9EBD8201A2EEA9E '
curl -fsSL --retry 3 "$ayus/ayusos-release_1.5.1_all.deb" -o ayusos-release_1.5.1_all.deb
curl -fsSL --retry 3 https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/download/v1.2/ayusos-archive-keyring_1.1_all.deb -o ayusos-archive-keyring_1.1_all.deb
printf '%s  %s\n' \
   ba01c319b49933d09532641f528392578564820a4ae0eeae13f6a3f67cc648cb aio-debian-gui_1.6.19_all.deb \
   29446b46ef699e7d065aa4f75b65a6b4d52a09189cad406d93ab82c36a434007 ayusos-control-center_1.6.19_all.deb \
   bec9e9d917dbcb4df340f091c5e610923af69870719d6a755a40ff474cecafef ayusos-release_1.5.1_all.deb \
   ee89bba66b8d6aec1928cf8c4b436284bf803880ef01a6e352f3f714ffbb85ff ayusos-archive-keyring_1.1_all.deb | sha256sum --strict -c
DEBIAN_FRONTEND=noninteractive apt-get -y --no-install-recommends --no-remove install ./*.deb
/usr/bin/python3 -I /usr/lib/aio-debian-gui/extensions/ayusos/aio-run ayusos_archive
grep -Fx 'AYUSOS_VERSION="1.5.1"' /etc/os-release
grep -F 'apt-stable-v3/' /etc/apt/sources.list.d/ayusos.sources
sha256sum /etc/apt/sources.list.d/ayusos.sources /usr/share/keyrings/ayusos-archive.gpg > "$lab/official.sha256"
# Build the version package from the exact candidate source, no publication.
mkdir -p "$lab/repo"
# Commit timestamp for exact released ISO source 3e56c33ea84151e8312e8d468c77426fa601dcda.
(cd "$rootdir" && SOURCE_DATE_EPOCH=1798238897 bash scripts/build-system-update.sh)
cp "$rootdir/dist/ayusos-release_2.0_all.deb" "$lab/repo/"
dpkg-deb -f "$lab/repo/ayusos-release_2.0_all.deb" Package Version
cd "$lab/repo"
apt-ftparchive packages . > Packages
apt-ftparchive -o APT::FTPArchive::Release::Origin=AyusOS -o APT::FTPArchive::Release::Label=AyusOS release . > Release
# Only a throwaway local APT key and source for the test. The public signed
# channel and its keyring remain unchanged.
gpg --batch --pinentry-mode loopback --passphrase '' --quick-generate-key 'AyusOS 2.0 disposable lab' rsa2048 sign 1d
gpg --batch --export 'AyusOS 2.0 disposable lab' > "$lab/lab-key.gpg"
gpg --batch --yes --clearsign --output InRelease Release
chmod 755 "$lab" "$lab/repo"
chmod 644 "$lab/lab-key.gpg" Packages Release InRelease *.deb
printf 'Types: deb\nURIs: file:%s\nSuites: ./\nSigned-By: %s\n' "$lab/repo" "$lab/lab-key.gpg" > /etc/apt/sources.list.d/ayusos-20-lab.sources
apt-get -o APT::Update::Error-Mode=any update
apt-cache policy ayusos-release
apt-get -s --no-remove install ayusos-release=2.0 aio-debian-gui=1:2.0.0 ayusos-control-center=2.0.0 | tee "$out/plan"
if grep -Eq '^Remv ' "$out/plan"; then exit 1; fi
DEBIAN_FRONTEND=noninteractive apt-get -y --no-remove install ayusos-release=2.0 aio-debian-gui=1:2.0.0 ayusos-control-center=2.0.0
test "$(dpkg-query -W -f='${Version}' ayusos-release)" = 2.0
test "$(dpkg-query -W -f='${Version}' aio-debian-gui)" = 1:2.0.0
test "$(dpkg-query -W -f='${Version}' ayusos-control-center)" = 2.0.0
grep -Fx 'AYUSOS_VERSION="2.0"' /etc/os-release
test "$(readlink /etc/os-release)" = ayusos-release
dpkg-divert --listpackage /etc/os-release | grep -Fx ayusos-release
sha256sum --strict -c "$lab/official.sha256"
dpkg --audit
apt-get check
sha256sum "$lab/repo/ayusos-release_2.0_all.deb" | tee "$out/package-sha256"
echo REAL_SIGNED_DEBIAN20_FINAL_UPGRADE_PASS
