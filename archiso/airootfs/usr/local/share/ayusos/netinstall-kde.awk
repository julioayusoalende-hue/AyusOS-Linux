# Filter the Calamares package catalog while preserving its package identifiers.
# KDE-Desktop is also the identifier published by the desktop chooser.
FILENAME == ARGV[1] {
    if (NF) {
        apps[++app_count] = $1
        default_app[$1] = 1
    }
    next
}
/^- name:/ {
    app_section = 0
    name = $0
    sub(/^- name:[[:space:]]*/, "", name)
    gsub(/^"|"$/, "", name)
    keep = (name ~ /^(CachyOS required \(hidden\)|CachyOS kernels \(hidden\)|CachyOS kernels \(hidden\/handheld\)|CachyOS Packages|CachyOS shell configuration|Base-devel \+ Common packages|KDE-Desktop|CachyOS Handhelds|Firefox and language package|Printing-Support|Support for HP Printer\/Scanner|Accessibility Tools|Plymouth)$/)
    hidden_group = (name ~ /^(CachyOS Packages|CachyOS shell configuration|CachyOS Handhelds)$/)
    if (name == "KDE-Desktop") {
        kde = 1
    }
}
keep && /^[[:space:]]+- name:/ {
    app_section = ($0 ~ /^[[:space:]]+- name: "Some applications selection"/)
}
keep {
    if ($0 ~ /^[[:space:]]+-[[:space:]]+[a-z0-9-]+[[:space:]]*$/ &&
        ($2 ~ /^(shelly|alacritty|qbittorrent|cachyos-wallpapers|cachyos-plymouth-bootanimation|cachyos-plymouth-theme)$/ || default_app[$2])) {
        next
    }
    if (managed_apps == "true" && $0 ~ /^[[:space:]]+-[[:space:]]+[a-z0-9-]+[[:space:]]*$/ &&
        $2 ~ /^(cachyos-hello|cachyos-packageinstaller|cachy-update|cachyos-kernel-manager|scx-manager)$/) {
        next
    }
    if ($0 ~ /^[[:space:]]+-[[:space:]]+[a-z0-9-]+[[:space:]]*$/) {
        if ($2 == "cachyos-fish-config") {
            sub(/cachyos-fish-config/, "fish")
        } else if (name == "KDE-Desktop" && $2 ~ /^cachy/) {
            desktop_support[++desktop_count] = $2
            next
        }
    }
    if (hidden_group && $0 ~ /^  hidden:/) {
        sub(/false/, "true")
    }
    if ($0 ~ /^[[:space:]]*(- )?(name|description)(\[[^]]+\])?:/) {
        gsub(/CachyOS/, "AyusOS")
    }
    print
    if (app_section && $0 ~ /^[[:space:]]+packages:[[:space:]]*$/) {
        for (i = 1; i <= app_count; ++i) {
            print "          - " apps[i]
        }
        added_apps = 1
    }
}
END {
    if (desktop_count > 0) {
        print "- name: \"AyusOS Desktop Integration\""
        print "  hidden: true"
        print "  selected: true"
        print "  critical: true"
        print "  packages:"
        for (i = 1; i <= desktop_count; ++i) {
            print "    - " desktop_support[i]
        }
    }
    if (!kde) {
        print "Calamares: falta el grupo KDE-Desktop" > "/dev/stderr"
        exit 1
    }
    if (!added_apps) {
        print "Calamares: falta la selección de aplicaciones predeterminadas" > "/dev/stderr"
        exit 1
    }
}
