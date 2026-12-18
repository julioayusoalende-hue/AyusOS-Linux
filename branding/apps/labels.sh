#!/usr/bin/env bash
# Apply after the UI patches, before Qt generates translation resources.
set -euo pipefail
cd "${1:?}"
sed -i 's/CachyOS/AyusOS/g; s/Cachy Update/AyusOS Update/g' bienvenida/i18n/*/*.ftl
sed -i 's/CachyOS/AyusOS/g' bienvenida/src/{cli,cli_handler,tweak}.rs
sed -i '/We, the CachyOS Developers/c\Explore AyusOS Rolling and find documentation and support on GitHub.</property>' bienvenida/ui/cachyos-hello.glade
sed -i 's/Enable CachyOS config/Enable base kernel config/g' kernel/src/conf-options-page.ui
sed -i 's/CachyOS default Scheduler/Default kernel scheduler/g' kernel/src/conf-window.cpp
sed -i '/QApplication::setApplicationName/a\    QApplication::setApplicationDisplayName("AyusOS Gestor de núcleos");' kernel/src/main.cpp
sed -i '/QApplication::setApplicationName/a\    QApplication::setApplicationDisplayName("AyusOS Planificador");' planificador/src/main.cpp
sed -i 's/Arch and CachyOS mirrors/Arch and base system mirrors/g' software/src/transaction.cpp
# Match the patched source strings, keeping Qt context IDs and resource paths.
sed -i '
    s/Enable CachyOS config/Enable base kernel config/g
    s/Habilitar configuración de CachyOS/Habilitar configuración del núcleo base/g
    s/CachyOS default Scheduler/Default kernel scheduler/g
    s/Planificador por defecto de CachyOS/Planificador predeterminado del núcleo/g
    s/CachyOS Kernel Manager Configure/Configurar núcleos de AyusOS/g
    s/CachyOS Kernel Manager/AyusOS Gestor de núcleos/g
    s/CachyOS Configure sched-ext/AyusOS Planificador/g
    s/CachyOS/AyusOS/g
' kernel/lang/*.ts planificador/lang/*.ts
sed -i '
    /<name>SourceBadge<\/name>/,/<\/context>/s/>CachyOS</>Base repository</g
    s/Optimised packages from the CachyOS and Arch repositories, plus the AUR when you want it\./Optimised packages from the base system and Arch repositories, plus the AUR./g
    s/Arch and CachyOS mirrors/Arch and base system mirrors/g
    s/If CachyOS published/If the base distribution published/g
    s/Arch y CachyOS/Arch y del sistema base/g
    s/repositorios de CachyOS y Arch/repositorios del sistema base y de Arch/g
    s/Si CachyOS publicó/Si la distribución base publicó/g
    s/Instalador de paquetes de CachyOS/AyusOS Software/g
    s/CachyOS/AyusOS/g
' software/i18n/*.ts
sed -i 's@<translation>Base repository</translation>@<translation>Repositorio base</translation>@g' software/i18n/*_es.ts
