# AyusOS Linux 2.0 (Debian) — candidato de desarrollo

Esta rama independiente parte del código de AyusOS Linux 1.5.1. No sustituye a la ISO estable ni modifica los repositorios APT publicados.

Objetivo: base Debian 13.8 GNOME autenticada mediante firma de Debian, actualizaciones de Debian estable y seguridad, AiO Debian GUI y AyusOS Control Centre 1.6.19 estables, canal APT oficial v3 y mismo escritorio e instalador de AyusOS. El kernel de la imagen debe corresponder al metapaquete vigente instalado.

Validaciones pendientes antes de publicar: construcción, modo Live, Calamares en BIOS y UEFI, instalación y primer arranque en Btrfs, mantenimiento firmado, recuperación Timeshift/GRUB y compatibilidad en ext4 si se ofrece. No se publica automáticamente. La actualización de sistemas 1.5/1.5.1 será una tarea separada y deberá probarse antes de poner un nuevo paquete en el canal firmado.
