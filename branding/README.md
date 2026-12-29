# AyusOS Rolling Release

Perfil de CachyOS KDE con identidad visual verde de AyusOS. El fondo parte de
`arranque.png` de la edición Debian 1.5, revisión
`94bec80306cbecdc314402a42f0ffea12a572806`. La composición se conserva y se
recolorea en verde. Para Syslinux se adapta a 640 × 480.

El perfil Live conserva los paquetes originales y añade CachyOS Package
Installer y Cachy Update. Los lanzadores cambian de nombre y de icono y
conservan sus comandos originales. Update tiene iconos distintos para el
estado al día y para actualizaciones pendientes, también en modo daltónico.
El medio Live usa GRUB en UEFI y Syslinux en BIOS, como el perfil de CachyOS.

Calamares utiliza su configuración en línea de origen con el componente
visual AyusOS y un módulo posterior a la instalación del gestor de arranque.
El módulo aplica la identidad del sistema instalado, el acento de Plasma
y los lanzadores. Cuando se elige Limine, copia el fondo al volumen de
arranque y aplica el tema al menú de esa instalación.

## Aplicaciones

`apps/build.sh DIRECTORIO_NUEVO` compila los cambios de marca interna sobre
revisiones fijas de Bienvenida, Software y Update. Requiere Git, Rust,
Meson, Clang, GTK 3, CMake, Ninja, Qt 6 Declarative y Tools, AppStream Qt y
cabeceras de Vulkan, además de las herramientas de compilación de Arch.
Para incorporar los binarios recompilados, exporta
`AYUSOS_APP_BUILD_DIR` con ese directorio al ejecutar la compilación de la ISO.
Los lanzadores usan los binarios AyusOS cuando coinciden con la versión del
paquete oficial instalado. Al cambiar esa versión, usan el binario oficial
y conservan el nombre y los iconos de AyusOS.

## ISO

En un entorno CachyOS con los requisitos de Archiso, ejecutar desde la raíz
del perfil `./buildiso.sh -p desktop`. El directorio de salida es
`out/desktop/`. La compilación requiere que pacstrap pueda montar los
pseudo sistemas de archivos del entorno de instalación. El entorno aislado
de esta sesión llegó hasta pacstrap, donde el entorno bloqueó los montajes de `proc` y `sysfs`.

El flujo de GitHub Actions admite ejecución manual para compilar las tres
aplicaciones y el perfil ISO en un contenedor con los permisos requeridos.

La validación de una ISO completa requiere arrancar en una VM UEFI,
completar Calamares con Limine y comprobar el primer arranque, las apps,
la bandeja de actualizaciones y el fondo de Limine. También queda por
verificar el arranque en BIOS.

## Escritorio y fondos

El tema de iconos AyusOS cubre el menú de Plasma, la información del sistema,
el instalador y los lanzadores de Bienvenida, Software, Update, Gestor de
núcleos y Planificador. Hereda Papirus Dark y usa sus variantes teal para las carpetas. El perfil
también ajusta los valores iniciales de Plasma y GTK.

El fondo inicial de Plasma es **AyusOS · Quietud de Jade**: originales PNG
claro y oscuro en 3840×2160, procedentes de AyusOS NixOS, con los SVG y la
procedencia conservados en `branding/quietud-de-jade`. Cumbre de Jade
permanece disponible, sin cambiar sus imágenes ni el identificador `Next`.
La actualización migra una sola vez, por escritorio, las rutas exactas del
antiguo fondo predeterminado si consta el marcador de AyusOS. No modifica
fondos de otras rutas o complementos, ni perfiles previos sin marcador.
Una selección manual de la misma ruta del antiguo fondo es indistinguible
del predeterminado; se puede volver a elegir Cumbre de Jade después.
Los nombres de paquetes, servicios e identificadores que requiere CachyOS
se conservan para que el sistema pueda seguir actualizándose.

### Aurora

El perfil live y el paquete de identidad generan el mismo fondo de Plasma Login
en 4K, la paleta AyusOS de Ghostty y el menú gráfico de GRUB. La compilación
requiere librsvg, ImageMagick y GRUB. Se comprueban con `tests/themes.sh`.

Las cuentas nuevas usan `theme = AyusOS`. En cuentas existentes se conserva
el archivo personal de Ghostty. El tema queda disponible en su selector.
Plasma Login lee la imagen desde un fragmento de configuración independiente.
El inicio automático del live se mantiene.

Calamares instala el menú en `/boot/grub/themes/AyusOS` al elegir GRUB.
Las actualizaciones del paquete dejan intactos el gestor de arranque existente,
su configuración y las entradas de otros sistemas.

Limine y GRUB comparten el mismo PNG de arranque. En sistemas anteriores
solo se sustituye el fondo original identificado por su SHA-256. En Limine
también se comprueba la ruta configurada. Se mantienen los fondos personalizados,
las entradas y los tiempos de espera.
