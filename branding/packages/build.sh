#!/usr/bin/env bash
set -euo pipefail

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
builds=$(realpath "${1:?Indica los binarios de las aplicaciones}")
cache=$(realpath "${2:?Indica la caché de pacman verificada}")
output=$(realpath -m "${3:?Indica el directorio de salida}")
debian=$(realpath "${4:?Indica el repositorio de AyusOS Debian}")
manifest=${AYUSOS_UPSTREAM_MANIFEST:-$project/branding/apps/upstream.tsv}
export AYUSOS_PACKAGE_VERSION=${AYUSOS_PACKAGE_VERSION:-$(date -u +%Y.%m.%d.%s)}
export AYUSOS_PACKAGE_STAGE
AYUSOS_PACKAGE_STAGE=$(mktemp -d)
trap 'rm -rf -- "$AYUSOS_PACKAGE_STAGE"' EXIT
stage=$AYUSOS_PACKAGE_STAGE
apps="$stage/apps"
# Optional publisher-provided release token; never reuse a release on rebuild.
release_suffix=${AYUSOS_RELEASE_SUFFIX:-}
[[ -z $release_suffix || $release_suffix =~ ^[1-9][0-9]{0,20}$ ]]
bump_pkgrel() {
    local file=$1
    [[ -n $release_suffix ]] || return 0
    [[ $(grep -Ec '^pkgrel=[0-9]+$' "$file") == 1 ]]
    sed -Ei "s/^pkgrel=([0-9]+)$/pkgrel=\\1.$release_suffix/" "$file"
}
install -d "$apps" "$output"

software_stage="$builds/software/stage"
software_metadata="$builds/software/stage.runtime.tsv"
software_version="$builds/software/stage.version.tsv"
test -d "$software_stage/usr"
test -f "$software_metadata"
test -f "$software_version"
software_dep_re='^[a-zA-Z0-9@._+<>=:-]+$'
while IFS='|' read -r name package version source revision; do
    if [[ $name == software ]]; then
        [[ $package == cachyos-packageinstaller && $source == https://github.com/julioayusoalende-hue/AyusOS-Software.git ]]
        grep -Fxq "compatible-upstream|$version" "$software_version"
        [[ $(git -C "$builds/software" rev-parse HEAD) == "$revision" ]]
        while IFS='|' read -r kind dependency; do
            case "$kind" in
                '#'*) continue ;;
                depend) [[ $dependency =~ $software_dep_re ]]; printf '%s\n' "$dependency" >> "$stage/apps.depends" ;;
                optdepend) [[ "$dependency" == *': '* && "$dependency" != *$'\r'* ]]; printf '%s\n' "$dependency" >> "$stage/apps.optdepends" ;;
                *) printf 'Metadato de software inválido: %s\n' "$kind" >&2; exit 1 ;;
            esac
        done < "$software_metadata"
        printf '%s=%s\n' "$package" "$version" >> "$stage/apps.provides"
        printf '%s\n' "$package" >> "$stage/apps.replaces"
        continue
    fi
    found=false
    for archive in "$cache/$package-"*.pkg.tar.zst; do
        [[ -f "$archive" ]] || continue
        [[ $(pacman -Qp "$archive") == "$package $version" ]] || continue
        found=true
        break
    done
    if ! "$found"; then
        printf 'Falta el paquete verificado %s %s\n' "$package" "$version" >&2
        exit 1
    fi
    metadata=$(bsdtar -xOf "$archive" .PKGINFO)
    sed -n 's/^depend = //p' <<< "$metadata" >> "$stage/apps.depends"
    sed -n 's/^optdepend = //p' <<< "$metadata" >> "$stage/apps.optdepends"
    printf '%s=%s\n' "$package" "$version" >> "$stage/apps.provides"
    printf '%s\n' "$package" >> "$stage/apps.replaces"
    bsdtar -xf "$archive" -C "$apps" --exclude .PKGINFO --exclude .BUILDINFO \
        --exclude .MTREE --exclude .INSTALL
done < "$manifest"

sed -i '/^scx-manager$/d' "$stage/apps.depends"
sort -u -o "$stage/apps.depends" "$stage/apps.depends"
sort -u -o "$stage/apps.optdepends" "$stage/apps.optdepends"

install -m755 "$builds/bienvenida/build/src/cachyos-hello" "$apps/usr/bin/cachyos-hello"
# Transfer only the fork's independently compiled files. A conflict with
# other app payloads is a release blocker, never an overwrite.
find "$software_stage" -mindepth 1 -print0 > "$stage/software-files"
while IFS= read -r -d '' entry; do
    relative=${entry#"$software_stage/"}
    [[ "$relative" == usr || "$relative" == usr/* ]]
    if [[ -d "$entry" && ! -L "$entry" ]]; then
        [[ ! -L "$apps/$relative" ]]
        if [[ -e "$apps/$relative" ]]; then [[ -d "$apps/$relative" ]]; fi
        continue
    fi
    [[ -f "$entry" || -L "$entry" ]]
    if [[ -e "$apps/$relative" || -L "$apps/$relative" ]]; then
        printf 'Colisión del staging de AyusOS Software: %s\n' "$relative" >&2
        exit 1
    fi
done < "$stage/software-files"
cp -a -- "$software_stage/usr/." "$apps/usr/"
install -Dm755 "$project/branding/packages/reconcile-mirrors.py" "$apps/usr/lib/ayusos/reconcile-mirrors.py"
install -Dm755 "$project/branding/packages/resolve-config.py" "$apps/usr/lib/ayusos/resolve-config.py"
install -Dm644 "$project/branding/packages/zz-ayusos-safe-revisions.hook" "$apps/usr/share/libalpm/hooks/zz-ayusos-safe-revisions.hook"
install -Dm644 "$project/branding/packages/zz-ayusos-mirror-revisions.hook" "$apps/usr/share/libalpm/hooks/zz-ayusos-mirror-revisions.hook"
install -Dm644 "$project/branding/packages/ayusos-update-pending.svg" "$apps/usr/share/icons/hicolor/scalable/apps/ayusospending.svg"
bash "$builds/software/packaging/install-updater.sh" "$apps"
install -m644 "$builds/software/packaging/ayusos-apps.install" "$stage/ayusos-apps.install"
hooks_version=$(pacman -Spdd --print-format %v cachyos/cachyos-hooks)
bash "$project/branding/packages/reboot.sh" "$apps" "$cache/cachyos-hooks-$hooks_version-any.pkg.tar.zst"
install -m755 "$builds/kernel/build/cachyos-kernel-manager" "$apps/usr/bin/cachyos-kernel-manager"
install -m755 "$builds/planificador/build/scx-manager" "$apps/usr/bin/scx-manager"
rm -f -- "$apps/usr/lib/"libscxctl-ui.so*
cp -a -- "$builds/planificador/prefix/lib/"libscxctl-ui.so* "$apps/usr/lib/"
# The built kernel manager links to the scheduler library in the build prefix.
patchelf --remove-rpath "$apps/usr/bin/cachyos-kernel-manager"
patchelf --remove-rpath "$apps/usr/bin/scx-manager"

brand_launcher() {
    local file=$1 name=$2 icon=$3
    sed -i -E '/^Name\[/d; s/^Name=.*/Name='"$name"'/; s/^Icon=.*/Icon='"$icon"'/;
        /^(Comment|GenericName|Keywords)(\[[^]]+\])?=/s/(CachyOS|Cachy Update)/AyusOS/g' "$file"
}
while IFS='|' read -r desktop name icon; do
    brand_launcher "$apps/usr/share/applications/$desktop.desktop" "$name" "$icon"
done <<'DESKTOPS'
cachyos-hello|AyusOS Bienvenida|ayusos-bienvenida
arch-update|AyusOS Software (actualizaciones)|ayusos-software
arch-update-tray|AyusOS Software (bandeja)|ayusos-software
org.cachyos.KernelManager|AyusOS Gestor de núcleos|ayusos-kernel
org.cachyos.scx-manager|AyusOS Planificador|ayusos-planificador
DESKTOPS
brand_launcher "$apps/etc/skel/.config/autostart/cachyos-hello.desktop" 'AyusOS Bienvenida' ayusos-bienvenida
brand_launcher "$apps/etc/xdg/autostart/arch-update-tray.desktop" 'AyusOS Software (bandeja)' ayusos-software
# Keep old desktop IDs for pinned launchers, but only expose the actual Software app.
for launcher in arch-update arch-update-tray; do
    entry="$apps/usr/share/applications/$launcher.desktop"
    if grep -q '^NoDisplay=' "$entry"; then
        sed -i 's/^NoDisplay=.*/NoDisplay=true/' "$entry"
    else
        printf '\nNoDisplay=true\n' >> "$entry"
    fi
done
bash "$project/branding/packages/labels.sh" "$apps"

profile="$stage/branding/usr/share/ayusos-profile"
install -d "$profile"
(
    cd "$project/archiso/airootfs"
    cp -a --parents etc/xdg/{breezerc,dolphinrc,kdeglobals,kservicemenurc,kwinrc,fastfetch,mimeapps.list} \
        etc/skel/.config/ghostty usr/share/ayusos/{plasma-panel.ini,plasma-profile} \
        usr/share/plasma/look-and-feel/org.ayusos.rolling.desktop usr/share/color-schemes/AyusOSRolling.colors \
        usr/lib/firefox/{defaults/pref,distribution/extensions} usr/share/licenses/ayusos-branding/firefox-green.txt \
        usr/lib/libreoffice/share/registry/ayusos-locale.xcd \
        etc/xdg/menus/applications-merged/ayusos-tools.menu \
        usr/share/desktop-directories/ayusos-tools.directory \
        etc/xdg/autostart/ayusos-{wallpaper,trash-defaults}.desktop \
        usr/local/bin/ayusos-{app,brand-launchers,release,trash-defaults,wallpaper} \
        usr/local/share/ayusos/os-release usr/share/icons/hicolor/256x256/apps/ayusos.png \
        usr/local/share/icons/{AyusOS,hicolor/scalable/apps} "$profile/"
)
# Resolve directly in the active theme, including state cached by the previous tray.
bash "$project/branding/themes/install.sh" "$profile"
tray_theme="$profile/usr/local/share/icons/AyusOS/128x128/apps"
install -Dm644 "$project/branding/packages/ayusos-update-pending.svg" "$tray_theme/ayusospending.svg"
ln -s ayusospending.svg "$tray_theme/ayusos-update-pending.svg"
wallpapers="$profile/usr/local/share/wallpapers"
"$project/branding/generate-wallpapers.sh" "$debian" "$wallpapers"
install -Dm755 "$project/branding/packages/apply.sh" "$stage/branding/usr/lib/ayusos/apply-branding"
install -Dm755 "$project/branding/packages/plasma-labels" "$stage/branding/usr/lib/ayusos/plasma-labels"
install -Dm755 "$project/branding/packages/audit-branding" "$stage/branding/usr/lib/ayusos/audit-branding"
install -Dm644 "$project/branding/packages/zzz-ayusos-audit.hook" "$stage/branding/usr/share/libalpm/hooks/zzz-ayusos-audit.hook"
install -Dm644 "$project/branding/packages/zz-ayusos-themes.hook" "$stage/branding/usr/share/libalpm/hooks/zz-ayusos-themes.hook"
install -Dm644 "$project/archiso/airootfs/etc/pacman.d/hooks/zz-ayusos-release.hook" "$stage/branding/usr/share/libalpm/hooks/zz-ayusos-release.hook"
install -Dm644 "$project/branding/packages/zz-ayusos-profile.hook" \
    "$stage/branding/usr/share/libalpm/hooks/zz-ayusos-profile.hook"
install -Dm644 "$project/branding/packages/config.ghostty" "$profile/etc/skel/.config/ghostty/config.ghostty"
bash "$project/tests/themes.sh" "$profile"
install -Dm755 "$project/branding/packages/migrate-user" "$stage/branding/usr/lib/ayusos/migrate-user"
install -Dm755 "$project/branding/packages/ghostty-default" "$profile/usr/local/bin/ayusos-ghostty-default"
install -Dm755 "$project/branding/packages/protect-profile" "$stage/branding/usr/lib/ayusos/protect-profile"
install -Dm755 "$project/branding/packages/prepare-snapper" "$stage/branding/usr/lib/ayusos/prepare-snapper"
install -Dm644 "$project/branding/packages/04-ayusos-snapper.hook" "$stage/branding/usr/share/libalpm/hooks/04-ayusos-snapper.hook"
install -Dm755 "$project/branding/packages/fix-limine" "$stage/branding/usr/lib/ayusos/fix-limine"
install -Dm755 "$project/branding/packages/refresh-boot-art" "$stage/branding/usr/lib/ayusos/refresh-boot-art"
install -Dm644 "$project/branding/packages/migrate.desktop" "$stage/branding/etc/xdg/autostart/ayusos-migrate.desktop"
bash "$project/branding/packages/stage-avatar.sh" "$stage/branding"
install -m644 "$project/branding/packages/ayusos-branding.install" "$stage/ayusos-branding.install"
cp "$project/branding/packages/PKGBUILD" "$stage/PKGBUILD"
bump_pkgrel "$stage/PKGBUILD"
(cd "$stage" && PKGDEST="$output" makepkg --nodeps --noconfirm)

# Limine Editor se compila desde la etiqueta de su release y se publica en el
# mismo repositorio, para que llegue con pacman -Syu como el resto de apps.
limine_version=${LIMINE_EDITOR_VERSION:?Falta la versión de Limine Editor}
[[ $limine_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
limine_src="$stage/limine-editor-src"
git clone --quiet --depth 1 --branch "v$limine_version" \
    https://github.com/julioayusoalende-hue/limine-editor.git "$limine_src"
bump_pkgrel "$limine_src/packaging/PKGBUILD"
bash "$limine_src/packaging/build.sh" arch
limine_rel=1${release_suffix:+.$release_suffix}
limine_package="$limine_src/dist/limine-editor-$limine_version-$limine_rel-any.pkg.tar.zst"
[[ -f $limine_package ]]
[[ $(pacman -Qp "$limine_package") == "limine-editor $limine_version-$limine_rel" ]]
install -m644 "$limine_package" "$output/"

# Snapshots arrancables con Limine: limine-snapper-sync se compila desde su
# PKGBUILD de AUR y se publica en el mismo repositorio firmado.
snapper_src="$stage/limine-snapper-sync"
git init -q "$snapper_src"
git -C "$snapper_src" fetch -q --depth 1 https://aur.archlinux.org/limine-snapper-sync.git "${SNAPPER_REVISION:-HEAD}"
git -C "$snapper_src" checkout -q --detach FETCH_HEAD
if [[ -n ${SNAPPER_REVISION:-} ]]; then [[ $(git -C "$snapper_src" rev-parse HEAD) == "$SNAPPER_REVISION" ]]; fi
# The recovery correction is deliberately pinned to the reviewed upstream
# release. A newer upstream must be re-audited before the patch is rebased.
grep -Fxq 'pkgver=1.33.3' "$snapper_src/PKGBUILD"
grep -Fxq 'pkgrel=1' "$snapper_src/PKGBUILD"
sed -i "s/^pkgrel=1$/pkgrel=1.${release_suffix:-1}/" "$snapper_src/PKGBUILD"
(
    cd "$snapper_src"
    PKGDEST="$output" makepkg --nodeps --noconfirm --nobuild
    patch --batch --forward -p1 -d src/limine-snapper-sync < "$project/branding/packages/limine-restore-lock.patch"
    PKGDEST="$output" makepkg --nodeps --noconfirm --noextract
)
snapper_package=$(printf '%s\n' "$output"/limine-snapper-sync-*.pkg.tar.zst)
[[ -f $snapper_package ]]
[[ $(pacman -Qp "$snapper_package") == limine-snapper-sync\ * ]]

# Construir en el entorno temporal, sin escribir en el árbol de fuentes.
cp -a "$project/branding/control-center" "$stage/control-center"
bump_pkgrel "$stage/control-center/PKGBUILD"
(cd "$stage/control-center" && PKGDEST="$output" makepkg --noconfirm --cleanbuild)
control=("$output"/ayusos-control-center-*.pkg.tar.zst)
[[ ${#control[@]} == 1 && $(pacman -Qqp "${control[0]}") == ayusos-control-center ]]

# Independent original icon theme, built in a private staging tree. The release
# token prevents overwriting a previously published package with different bytes.
icons_root="$stage/icons-source"
install -d "$icons_root/branding" "$icons_root/archiso/airootfs/usr/local/share/icons/AyusOS/128x128/apps" "$icons_root/branding/packages" "$icons_root/archiso/airootfs/usr/local/share/ayusos"
cp -a "$project/branding/icon-theme" "$icons_root/branding/"
cp -a "$project/archiso/airootfs/usr/local/share/icons/AyusOS/128x128/apps/." "$icons_root/archiso/airootfs/usr/local/share/icons/AyusOS/128x128/apps/"
install -m644 "$project/branding/packages/ayusos-update-pending.svg" "$icons_root/branding/packages/ayusos-update-pending.svg"
install -m644 "$project/archiso/airootfs/usr/local/share/ayusos/default-apps.list" "$icons_root/archiso/airootfs/usr/local/share/ayusos/default-apps.list"
bump_pkgrel "$icons_root/branding/icon-theme/PKGBUILD"
(cd "$icons_root/branding/icon-theme" && PKGDEST="$output" makepkg --nodeps --noconfirm)
icons=("$output"/ayusos-icons-*.pkg.tar.zst)
[[ ${#icons[@]} == 1 && $(pacman -Qqp "${icons[0]}") == ayusos-icons ]]
