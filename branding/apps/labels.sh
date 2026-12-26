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
