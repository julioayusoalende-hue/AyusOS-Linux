#!/bin/bash

main() {
    # Remove current keyring first, to complete initiate it
    sudo rm -rf /etc/pacman.d/gnupg
    # We are using this, because archlinux is signing the keyring often with a newly created keyring
    # This results into a failed installation for the user.
    # Installing archlinux-keyring fails due not being correctly signed
    # Mitigate this by installing the latest archlinux-keyring on the ISO, before starting the installation
    # The issue could also happen, when the installation does rank the mirrors and then a "faulty" mirror gets used
    sudo pacman -Sy --noconfirm archlinux-keyring cachyos-keyring
    # Also populate the keys, before starting the Installer, to avoid above issue
    sudo pacman-key --init
    sudo pacman-key --populate archlinux cachyos
    # Also use timedatectl to sync the time with the hardware clock
    # There has been a bunch of reports, that the keyring was created in the future
    # Syncing appears to fix it
    timedatectl set-ntp true

    local progname="$(basename "$0")"
    local log="/home/liveuser/cachy-install.log"
    local mode="online"  # TODO: keep this line for now

    local SYSTEM=""

    if [ -d /sys/firmware/efi ]; then
        SYSTEM="UEFI SYSTEM"
    else
        SYSTEM="BIOS/MBR SYSTEM"
    fi

    local ISO_VERSION="$(cat /etc/version-tag)"
    echo "USING ISO VERSION: ${ISO_VERSION}"

    # NOTE: in order to keep both releases working, we need to bump with -next postfix for both
    # calamares and installer libs
    sudo pacman -Sy --noconfirm cachyos-calamares cachyos-installer-libs

    # Get Hardware Informations
    inxi -F > "$log"

    cat <<EOF >> "$log"
########## $log by $progname
########## Started (UTC): $(date -u "+%x %X")
########## ISO version: $ISO_VERSION
########## System: $SYSTEM
EOF

    local settings="/usr/share/calamares/settings_${mode}.conf"
    if ! grep -Eq '^[[:space:]]+- bootloader[[:space:]]*$' "$settings"; then
        printf '%s\n' 'No se encontró la fase de arranque de Calamares.' >&2
        return 1
    fi
    local generated
    generated=$(mktemp) || return 1
    if ! sed -E \
        -e 's/^branding:.*/branding: ayusos/' \
        -e 's/^([[:space:]]*)- bootloader[[:space:]]*$/\1- bootloader\n\1- ayusosbranding/' \
        "$settings" > "$generated" ||
        ! sudo install -Dm644 "$generated" /etc/calamares/settings.conf; then
        unlink "$generated"
        return 1
    fi
    unlink "$generated"

    local packages=/etc/calamares/modules/pacstrap.conf
    local package
    for package in cachyos-hello cachyos-packageinstaller cachy-update; do
        if ! grep -Fxq "  - $package" "$packages"; then
            sudo sed -i "/^basePackages:[[:space:]]*$/a\  - $package" "$packages" || return 1
        fi
    done
    exec pkexec-wrapper calamares -D6 >> $log
}

main "$@"
