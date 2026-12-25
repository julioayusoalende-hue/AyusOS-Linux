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

## Cuarta ISO: comprobación final y bloqueo del asistente de recuperación Live

- Fuente de compilación `7f2aa7c230337d502b43b24099033948dd81bb31`, [build](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51838757536) 11 pruebas, firmas verificadas y herramienta RTC de Debian instalada. SHA-256 ISO `085517cc73cd8a8b18b895d5282f3d4dbb2a5cee0bacec183851545ec4098985`; [artefacto temporal](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51838757536/artifacts/17869338918).
- [Arranque Live BIOS](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51839935210/job/160268128990) verificado. Live UEFI y arranque instalado GNOME, instalación Calamares, RTC instalado y restauración Btrfs real pasaron en [51841822437](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51841822437/job/160274118702): sistema anterior recuperado, home conservado, paquete de prueba ausente, APT firmado correcto. El dispositivo RTC virtual puede no entregar el tick a hwclock; la fecha/hora expuesta en sysfs es legible y el binario está instalado. No se afirma prueba física del RTC.
- **Bloqueo pendiente:** en esa misma VM con disco instalado Btrfs y snapshots reales, arrancar la entrada AyusOS Recovery Live sí inicia GNOME y AiO Debian GUI 1.6.19. El helper `snapshot-status` devuelve éxito pero listas vacías, y `snapshots` devuelve `{"success":true,"snapshots":[]}`, aunque /dev/vda2 Btrfs contiene las instantáneas creadas/empleadas en la prueba anterior. En la prueba Live con disco vacío anterior el helper devolvió error de libgee. Estos casos deben distinguirse y no deben aparecer como «no hay snapshots» cuando falta seleccionar/detectar el destino. [Registro y evidencia](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51841822437/artifacts/17871600359). La instalación y restauración desde el sistema instalado no son el problema.

### Traspaso para AiO Debian GUI / Codex

- Repositorio AIO-Debian-GUI, código estable v1.6.19: `ayusos-control-center/package/usr/lib/aio-debian-gui/extensions/ayusos/aio_core/ayusos_snapshots.py`, `ayusos_recovery.py` y `recovery.py`. `list_timeshift_snapshots()` ejecuta `timeshift --list --scripted` sin indicar dispositivo ni modo, y `get_snapshot_status()` siempre lo invoca. En Live la raíz es overlay, no el sistema instalado; el modo y UUID configurados no necesariamente coinciden. Verificar la hipótesis con las opciones de la CLI oficial de Timeshift `--snapshot-device` y `--btrfs` en la VM desechable antes de modificar el producto. No usar detección por ruta fija /dev/vda2 en producción.
- Diseñar selección de destino explícita y segura por UUID/dispositivo validado, detectar candidatas en lectura sola, distinguir sin disco/instantáneas de error real, selección cuando haya varios discos, no inferir destino de restauración solo por un ID de snapshot. Restringir a dispositivos locales compatibles, validar identidad de snapshot y destino en cada operación privilegiada, no alterar configuración ni archivos personales hasta confirmación expresa; preservar sistema instalado, UEFI/BIOS y RSYNC si corresponde. No ejecutar reparación/GRUB contra overlay por error. Mantener el modo instalado que ya pasa las pruebas.
- Validar desde entrada Live Recovery real en VM con disco vacío, con instalación Btrfs y dos snapshots conocidos, múltiples discos/UUID, error y cancelación, restauración explícita de snapshot seleccionado y primer arranque sin ISO verificando raíz anterior y home conservado. Incluir pruebas unitarias, GUI, código privilegiado y artefacto firmado; no publicar ni cambiar canal estable de AiO sin la aprobación correspondiente. Una vez haya versión AiO corregida y validada, fijar su SHA y versión en una nueva ISO y repetir la matriz. No maquillar esta deficiencia del modo Recovery con un bypass o lista ficticia.


## Corrección Recovery y candidato final con AiO 2.0.0 (25/12/2026)

El fallo de Recovery Live de AiO 1.6.19 quedó corregido en una rama aislada. El helper nuevo detecta instalaciones AyusOS Btrfs reconocibles con UUID explícito, excluye snapshots con datos personales y requiere selección y confirmación del destino. No se ofrece reparación de GRUB sin un destino instalado seguro.

- [Prueba real de dos destinos Btrfs reconocibles](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51853043673): selección gráfica de dos UUID, cancelación, restauración mediante Polkit, arranque normal, conservación del otro disco y de archivos personales. El segundo destino era un clon de laboratorio con su propio UUID, no una segunda instalación arrancable certificada.
- [AiO 2.0.0 compilada](https://github.com/julioayusoalende-hue/AIO-Debian-GUI/actions/runs/51853320307): comprobaciones oficiales y 164 pruebas. [Actualización 1.6.19 a 2.0.0](https://github.com/julioayusoalende-hue/AIO-Debian-GUI/actions/runs/51854173723): dos paquetes actualizados, ninguno retirado y contenido Recovery idéntico al candidato probado.
- [Release estable AiO 2.0.0](https://github.com/julioayusoalende-hue/AIO-Debian-GUI/releases/tag/v2.0.0) y [APT público firmado verificado](https://github.com/julioayusoalende-hue/AIO-Debian-GUI/actions/runs/51859641251), fingerprint `04A52381A2035D5B9524CA6AE0E64B8EE0F9000C`. SHA-256 AiO `a1c108d0afdcd9505fcbeed9db0ee079ebc58ad890ecaf23376ef1ee609a8c13`; Centro de Control `4b86a9583b63abe9b95c76e31f943fb9520368538849664d4824ff85d0b47d6c`.

La ISO final se reconstruye con estos paquetes estables exactos; se validará la nueva imagen antes de publicarla. Las pruebas sobre la cuarta ISO son evidencia histórica y no sustituyen esa comprobación.
