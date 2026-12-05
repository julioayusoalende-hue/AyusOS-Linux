# Filter the Calamares package catalog while preserving its package identifiers.
# KDE-Desktop is also the identifier published by the desktop chooser.
/^- name:/ {
    name = $0
    sub(/^- name:[[:space:]]*/, "", name)
    gsub(/^"|"$/, "", name)
    keep = (name ~ /^(CachyOS required \(hidden\)|CachyOS kernels \(hidden\)|CachyOS kernels \(hidden\/handheld\)|CachyOS Packages|CachyOS shell configuration|Base-devel \+ Common packages|KDE-Desktop|CachyOS Handhelds|Firefox and language package|Printing-Support|Support for HP Printer\/Scanner|Accessibility Tools|Plymouth)$/)
    if (name == "KDE-Desktop") {
        kde = 1
    }
}
keep {
    if ($0 ~ /^[[:space:]]*(- )?(name|description)(\[[^]]+\])?:/) {
        gsub(/CachyOS/, "AyusOS")
    }
    print
}
END {
    if (!kde) {
        print "Calamares: falta el grupo KDE-Desktop" > "/dev/stderr"
        exit 1
    }
}
