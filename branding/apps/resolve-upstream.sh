#!/usr/bin/env bash
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
while IFS='|' read -r name package baseline source revision; do
    # AyusOS Software owns source and version selection independently.
    if [[ $name == software ]]; then
        [[ $package == cachyos-packageinstaller && $source == https://github.com/julioayusoalende-hue/AyusOS-Software.git ]]
        [[ $revision =~ ^[a-f0-9]{40}$ && $baseline =~ ^([0-9]+:)?[0-9][a-zA-Z0-9._+]*-[0-9]+(\.[0-9]+)?$ ]]
        printf '%s|%s|%s|%s|%s\n' "$name" "$package" "$baseline" "$source" "$revision"
        continue
    fi
    version=$(pacman -Spdd --print-format '%v' "cachyos/$package")
    [[ $version =~ ^([0-9]+:)?[0-9][a-zA-Z0-9._+]*-[0-9]+(\.[0-9]+)?$ ]]
    if [[ "$version" != "$baseline" ]]; then
        release=${version#*:}
        release=${release%-*}
        refs=$(git ls-remote "$source" "refs/tags/v$release" "refs/tags/v$release^{}" \
            "refs/tags/$release" "refs/tags/$release^{}")
        revision=$(awk -v version="$release" '
            $2 == "refs/tags/v" version "^{}" { preferred = $1 }
            $2 == "refs/tags/v" version { tagged = $1 }
            $2 == "refs/tags/" version "^{}" { alternative = $1 }
            $2 == "refs/tags/" version { bare = $1 }
            END { print preferred ? preferred : tagged ? tagged : alternative ? alternative : bare }
        ' <<< "$refs")
        if [[ -z "$revision" ]]; then
            # Some CachyOS packages build a commit rather than a release tag.
            recipe=$(curl -fsSL "https://raw.githubusercontent.com/CachyOS/CachyOS-PKGBUILDS/master/$package/PKGBUILD")
            recipe_version=$(awk -F= '/^pkgver=[0-9]/{v=$2} /^pkgrel=[0-9]/{r=$2} END{print v "-" r}' <<< "$recipe")
            if [[ "$recipe_version" == "${version#*:}" ]]; then
                revision=$(sed -nE "s@.*${source%.git}(\.git)?#commit=([a-f0-9]{40}).*@\2@p" <<< "$recipe")
            fi
        fi
        if [[ ! $revision =~ ^[a-f0-9]{40}$ ]]; then
            printf 'No se encontró la revisión de origen de %s %s\n' "$package" "$version" >&2
            exit 1
        fi
    fi
    printf '%s|%s|%s|%s|%s\n' "$name" "$package" "$version" "$source" "$revision"
done < "$here/upstream.tsv"
