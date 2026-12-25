# AyusOS Linux 2.0 (Debian) — candidato de desarrollo

Esta rama independiente parte del código de AyusOS Linux 1.5.1. No sustituye a la ISO estable ni modifica los repositorios APT publicados.

Objetivo: base Debian 13.8 GNOME autenticada mediante firma de Debian, actualizaciones de Debian estable y seguridad, AiO Debian GUI y AyusOS Control Centre 1.6.19 estables, canal APT oficial v3 y mismo escritorio e instalador de AyusOS. El kernel de la imagen debe corresponder al metapaquete vigente instalado.

Validaciones pendientes antes de publicar: construcción, modo Live, Calamares en BIOS y UEFI, instalación y primer arranque en Btrfs, mantenimiento firmado, recuperación Timeshift/GRUB y compatibilidad en ext4 si se ofrece. No se publica automáticamente. La actualización de sistemas 1.5/1.5.1 será una tarea separada y deberá probarse antes de poner un nuevo paquete en el canal firmado.

## Resultados verificados de la primera compilación

- [Construcción](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51813008531): 8 pruebas, manifiesto Debian firmado, 271 paquetes actualizados y 4 instalados, ninguno pendiente tras el upgrade de base. GNOME 48.7, kernel Live 6.12.122+deb13, AiO y Centro de Control 1.6.19. Se verificó el canal AyusOS firmado v3.
- SHA-256 de la ISO exacta: `9e0fbafe847b812c5a46e483ce59a8a19474b33250a0f3721f17da3c1e229559`. [Artefacto temporal de CI](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51813008531/artifacts/17859996500).
- [Pruebas Live BIOS y UEFI](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51814359368): arranque real en máquinas virtuales desechables, kernel correcto, identidad AyusOS 2.0, paquetes exactos, GNOME y actualización del índice APT oficial validada.
- [Actualización 1.5.1 a 2.0](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51815055310): actualización real de paquete mediante un repositorio local firmado en un contenedor Debian 13; sin retirar paquetes y conservando los archivos del canal firmado oficial. No es una prueba de escritorio ni de restauración Btrfs.

La prueba de instalación en disco, funcionamiento posterior y restauración aún está en curso. No se publica automáticamente.

## Recuperación en modo Live: incidencia bajo investigación

La entrada UEFI AyusOS Recovery inicia GNOME y abre AiO 1.6.19 en la sesión real; el parámetro `ayusos-recovery` se verificó en el kernel y el proceso gráfico. En un disco virtual vacío, el helper `snapshot-status` de la versión estable devuelve un error de Timeshift/libgee en vez de un estado vacío. [Registro y capturas](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51818568213/artifacts/17862025033). No afecta a la comprobación de arranque Live normal, pero antes de publicar debe verificarse la recuperación con un sistema Btrfs instalado y snapshots reales. No se ha modificado AiO ni el repositorio firmado.

## Segunda revisión del candidato

En el ensayo de instalación (Calamares en español de España) se observó que la página de ubicación ofrecía América/Nueva York, español (Estados Unidos), formato estadounidense y teclado inglés. Se corrigen los valores iniciales con la configuración soportada por Calamares 3.3.14: Madrid, sin consulta GeoIP, y preservación del teclado español de la sesión Live. El usuario sigue pudiendo seleccionar cualquier región, zona horaria o teclado. Pendiente reconstrucción y nueva validación de la ISO.

## Verificación de la segunda compilación y ajuste de teclado

[Segunda compilación](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51821315871), SHA-256 `5d2a2d0f9c40424d122611724b464c4308f5df54c4aab9cc2f040c55c42b2116`. [Live BIOS y UEFI verificados](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51822502068). La ubicación muestra España, idioma y formatos correctos; la segunda prueba Calamares todavía propone English (US) porque el teclado Wayland de GNOME no coincide necesariamente con la selección detectada por Calamares. El código upstream 3.3.14 permite inferir el teclado a partir del locale elegido mediante `guessLayout: true`, sin forzar ni sobrescribir una selección del usuario. Se aplica este ajuste y se reconstruye el candidato. La prueba de instalación llegó al resumen Btrfs, pero la automatización no pulsó el botón apropiado. Todavía no se ha validado una instalación completa.

## Tercera revisión y validación de instalación/recuperación

- [ISO tercera revisión](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51825753426): SHA-256 `3f64cbc5e2911b1c3297c526eabaf75197f01ec490620f3e39705376df0943d5`.
- [Arranque Live BIOS/UEFI](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51826894475): ambas máquinas reales, kernel 6.12.122, GNOME 48.7, canal firmado v3 y APT.
- [Instalación real UEFI, Btrfs y recuperación](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51836614995): Calamares en español con Madrid y teclado español seleccionados, 40 GiB, primer inicio de sesión GNOME sin ISO, actualizaciones APT firmadas, snapshot antes de instalar un paquete de prueba, restauración del sistema, segundo reinicio y comprobación de que la raíz volvió a su estado previo mientras los datos personales se conservaron. Se verificó que el paquete de prueba desapareció y APT sigue funcionando. La validación no equivale a aprobación de publicación.
- Calamares completó su tarea, si bien la operación RTC no fatal devolvía 127 porque Debian 13 proporciona `hwclock` en [util-linux-extra](https://packages.debian.org/trixie/amd64/util-linux-extra/filelist). Se incorpora ese paquete firmado y se protege de la eliminación; se requiere el binario durante la compilación. Se reconstruirá y revalidará la ISO final. Pendiente comprobar modo Recovery Live con disco instalado y BIOS instalado.
