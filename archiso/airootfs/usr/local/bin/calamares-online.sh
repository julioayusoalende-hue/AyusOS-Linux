#!/bin/bash
set -euo pipefail

main() {
    if [[ -f /usr/share/pacman/keyrings/ayusos.gpg ]]; then
        sudo pacman-key --init && sudo pacman-key --populate archlinux cachyos ayusos || return 1
    fi
    # Do not partially upgrade the immutable live environment or swap the
    # tested Calamares binary for an incompatible stable/next version.
    # The current ISO includes the verified official keyrings; preflight
    # verifies destination repositories before partitioning. If keys are too
    # old, stop and offer the signed offline installer or a newer ISO.
    sudo pacman-key --init
    sudo pacman-key --populate archlinux cachyos ayusos || return 1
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

    # The ISO build locks the tested upstream installer ABI. Check it again
    # before presenting any destructive installation choices.
    /usr/local/lib/ayusos/verify-installer-runtime.sh || return 1

    # Get Hardware Informations
    inxi -F > "$log"

    cat <<EOF >> "$log"
########## $log by $progname
########## Started (UTC): $(date -u "+%x %X")
########## ISO version: $ISO_VERSION
########## System: $SYSTEM
EOF

    sudo /usr/local/bin/ayusos-configure-calamares "$mode" || return 1
    exec pkexec-wrapper calamares -D6 >> $log
}

main "$@"
