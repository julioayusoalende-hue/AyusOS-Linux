# Candidata AyusOS Rolling 2.5 — validación de la imagen estable

Pin público firmado 66d1c2e53e9cd8251a3db5c287ffa9223ce24382,
verificado en 52977305977. Incorpora Software 0.1.4 con recuperación HTTP416
(helper exacto 18c2d20d6e56b0a7f0d017fc15adb767dd23c4b5d78e3560e5201ae48803e14d)
y conserva Control Center 13 y los otros cinco paquetes. La recuperación
real del helper se probó en KVM Live con Landlock/alpm (52960365863);
la prueba gráfica posterior no llegó a abrirse por un bloqueo de transporte.
La nueva imagen se etiqueta estable para comprobar su identidad y arranque,
pero sigue siendo candidata: no sustituye la descarga pública antes de su
validación exacta y posterior autorización.

## Instalador

El Calamares oficial estable 3.4.2-10 necesita Boost 1.92 y KPMcore ABI 13,
incompatibles con el Boost 1.93 y KPMcore 26.12 ABI 14 actuales. El
paquete oficial CachyOS Next 3.4.2-16, compilado el 26 de diciembre de 2026,
está construido para ambos ABI nuevos. Su firma y la de su biblioteca auxiliar
se verifican con el llavero oficial CachyOS (huella completa
882DCFE48E2051D48E2562ABF3B607488DB35A47). El instalador es exclusivamente
Live y no se modifica ni se añade ninguna confianza a los destinos.
El entorno instalado no recibe Calamares Next ni sus bibliotecas auxiliares.
No se utilizan bibliotecas antiguas de Boost/KPMcore ni repositorios sin firma.

Next es una candidata de upstream: no supone aprobación estable de esta ISO.
La configuración de particionado conserva la política Limine previamente
validada, con ESP 4096 MiB, y el perfil sin conexión deriva de la configuración
online revisada, usando GRUB y ext4/Btrfs. Si alguno de los paquetes oficiales
cambia, la validación falla en vez de actualizar a ciegas o forzar una bajada.

## Puertas de publicación

1. Confirmación pública del repositorio de seis paquetes, firmas e inventario
   exacto en `ayusos-repo-lock.json`, con Software 0.1.4 y CC13.
2. Pruebas unitarias, firmas y ABI real de los paquetes oficiales actuales;
   comprobación de Calamares, recursos, caché offline, identidad y hashes.
3. ISO exacta por SHA-256; dos máquinas virtuales independientes:
   BIOS/GRUB/ext4 sin conexión y UEFI/Limine/Btrfs con conexión; sesión Plasma,
   repositorio y versiones, 13 parejas, Quietud de Jade, avatar, Ghostty,
   LibreOffice, Flatpak/AUR, una bandeja y comprobaciones/reinicio opcional.
4. Prueba real de recuperación Snapper/Limine, migración desde Update anterior,
   selección de fondos (también Cumbre), bandeja red/Bluetooth y botón Regresar.
   Las pruebas de migración de paquetes del compañero complementan la validación.
   El Bluetooth físico y hardware no pueden garantizarse por una VM virtual.
5. Revisión y autorización del responsable; sólo entonces decidir publicar
   una descarga de pruebas o preparar una estable.

`rolling25-installer-abi.yml` sólo instala y verifica el instalador oficial
actual en un contenedor desechable; no construye una ISO ni toca repositorios
de AyusOS. El flujo `rolling25.yml` sólo se ejecuta en su rama explícita y
con el manifiesto desbloqueado tras la verificación pública del compañero.
