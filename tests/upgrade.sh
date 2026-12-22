#!/usr/bin/env bash
# Isolated pacman database, historical signed packages and local pre-signing candidate.
set -euo pipefail
candidate=$(realpath "$1")
cache=${2:-}
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cp "$candidate" "$tmp/candidate.pkg.tar.zst"
candidate=$tmp/candidate.pkg.tar.zst
base=https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling
gpg --batch --dearmor < branding/packages/ayusos.asc > "$tmp/key.gpg"
for version in 2026.12.15.41 2026.12.18.57 2026.12.21.71 2026.12.21.72; do
    case $version in
        *.71) rev=ae5b1653b9a2dcbb354f26953382ecb228088209 ;;
        *.72) rev=6039791e7f69d5836ad4926701c6dd3dae02e122 ;;
        *) rev=2c10b1f46b4f3316599e1e8ee6c6bbe6f522cfde ;;
    esac
    old=ayusos-branding-$version-1-x86_64.pkg.tar.zst
    for name in "$old" "$old.sig"; do
        if [[ -n $cache ]]; then cp "$cache/$name" "$tmp/$name"
        else curl --proto '=https' --proto-redir '=https' --retry 3 -fsSL "$base/$rev/x86_64/$name" -o "$tmp/$name"; fi
    done
    gpgv --keyring "$tmp/key.gpg" "$tmp/$old.sig" "$tmp/$old"
    unlink "$tmp/$old.sig"
    root=$tmp/$version
    mkdir -p "$root"/{var/lib/pacman,etc/pacman.d/hooks,var/log}
    # No shell in this minimal root. Invoke the installed migration programs explicitly.
    for hook in zz-ayusos-profile zzz-ayusos-audit; do ln -s /dev/null "$root/etc/pacman.d/hooks/$hook.hook"; done
    printf '[options]\nArchitecture = auto\nLocalFileSigLevel = Optional\n' > "$tmp/local.conf"
    pm=(pacman --hookdir "$root/etc/pacman.d/hooks" --root "$root" --config "$tmp/local.conf" --noconfirm)
    if (( EUID != 0 )); then pm=(fakeroot "${pm[@]}"); fi
    "${pm[@]}" -Udd "$tmp/$old"
    bash "$root/usr/lib/ayusos/protect-profile" "$root"
    export HOME=$root/home/test XDG_CONFIG_HOME=$root/home/test/.config XDG_STATE_HOME=$root/home/test/.state
    mkdir -p "$XDG_CONFIG_HOME"/{ghostty,autostart,fastfetch}
    echo Hidden=true > "$XDG_CONFIG_HOME/autostart/cachyos-hello.desktop"
    for file in ghostty/config.ghostty fastfetch/config.jsonc kdeglobals kwinrc dolphinrc plasma-org.kde.plasma.desktop-appletsrc; do
        echo "personal $version $file" > "$XDG_CONFIG_HOME/$file"
    done
    echo personal > "$root/etc/xdg/dolphinrc"
    unlink "$root/etc/xdg/kwinrc"
    cp -a "$XDG_CONFIG_HOME" "$root/before"
    test "$(vercmp "$(pacman -Qp "$candidate" | cut -d' ' -f2)" "$version-1")" -gt 0
    "${pm[@]}" -Udd "$candidate"
    test -x "$root/usr/lib/ayusos/prepare-snapper"
    grep -Fxq AbortOnFail "$root/usr/share/libalpm/hooks/04-ayusos-snapper.hook"
    test "$("${pm[@]}" -Q ayusos-branding)" = "$("${pm[@]}" -Qp "$candidate")"
    for pass in 1 2; do
        bash "$root/usr/lib/ayusos/protect-profile" "$root"
        bash "$root/usr/lib/ayusos/migrate-user"
        diff -r --no-dereference "$root/before" "$XDG_CONFIG_HOME"
        grep -Fxq personal "$root/etc/xdg/dolphinrc"
        test ! -e "$root/etc/xdg/kwinrc"
        cmp "$root/usr/share/ayusos-profile/etc/xdg/kdeglobals" "$root/etc/xdg/kdeglobals"
    done
    echo "Perfil conservado desde $version"
done
