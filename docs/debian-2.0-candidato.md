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
