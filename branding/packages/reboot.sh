#!/usr/bin/env bash
# Build from the signed cachyos-hooks package, preserving its triggers and checks.
set -euo pipefail
apps=${1:?}
archive=${2:?}
hook="$apps/etc/pacman.d/hooks/cachyos-reboot-required.hook"
script="$apps/usr/share/libalpm/scripts/ayusos-reboot-required"
install -d "$(dirname "$hook")" "$(dirname "$script")"
bsdtar -xOf "$archive" usr/share/libalpm/hooks/cachyos-reboot-required.hook |
    sed 's@^Exec = /usr/share/libalpm/scripts/cachyos-reboot-required$@Exec = /usr/share/libalpm/scripts/ayusos-reboot-required@' > "$hook"
bsdtar -xOf "$archive" usr/share/libalpm/scripts/cachyos-reboot-required |
    sed -e 's/local header=[$]\{0,1\}"CachyOS Update"/local header="AyusOS Update"/' \
        -e 's/^            system-reboot /            ayusos-update /' \
        -e '/^    local msg=/a\
    case "${LANGUAGE:-${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}}" in\
        es|es_*|es.*|es:*)\
            title="Se recomienda reiniciar"\
            msg="Se han actualizado componentes esenciales del sistema. Reinicia el equipo para aplicar los cambios."\
            ;;\
    esac' > "$script"
grep -Fxq 'Exec = /usr/share/libalpm/scripts/ayusos-reboot-required' "$hook"
grep -Fq 'local header="AyusOS Update"' "$script"
bash -n "$script"
chmod 755 "$script"

# The only job of these upstream hooks is to write a different OS identity.
# Use AyusOS release data instead, without masking unrelated future actions.
for name in cachyos-branding os-release lsb-release; do
    original=$(bsdtar -xOf "$archive" "usr/share/libalpm/hooks/$name.hook")
    [[ $(grep '^Exec =' <<< "$original") =~ ^Exec\ =\ /usr/share/libalpm/scripts/cachyos-branding(\ (os-release|lsb-release))?$ ]]
    ln -s /dev/null "$apps/etc/pacman.d/hooks/$name.hook"
done
