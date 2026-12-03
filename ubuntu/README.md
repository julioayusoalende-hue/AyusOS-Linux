# AyusOS Linux con Ubuntu 26.04 LTS

Edición amd64 basada en Ubuntu 26.04 LTS (Resolute Raccoon) con GNOME y el punto de actualización vigente de los repositorios oficiales, actualmente 26.04.1. La sesión Live arranca con Casper y se instala con Calamares, con el logotipo, los colores y el recorrido de AyusOS.

**AiO Debian GUI 1.6.19** gestiona paquetes APT y aplicaciones Flatpak. Flathub está registrado para todo el sistema. La selección de paquetes omite Snap, el Centro de aplicaciones de Ubuntu y GNOME Software. En `/etc/os-release`, el nombre visible es AyusOS Linux y el identificador de compatibilidad es `ubuntu`, que AiO utiliza para activar sus operaciones para Ubuntu.
El botón de aplicaciones del dock y el panel Acerca de muestran el emblema de AyusOS. La receta protege estos recursos ante actualizaciones de Yaru y Configuración. La extensión de AiO muestra **Centro de Control de AyusOS** en la cabecera cuando el sistema declara `VARIANT_ID=ayusos`. El color de resaltado inicial es morado. La sesión Live muestra el instalador en el dock y en el escritorio.

GNOME utiliza Ubuntu Sans. Ghostty es la única terminal gráfica preinstalada en el modo Live y en ambos perfiles, con el tema Ubuntu y tamaño de letra de 10 puntos. Cada cuenta nueva recibe su configuración en `~/.config/ghostty/config.ghostty`. Las consolas virtuales usan la variante de mapa de bits de Ubuntu Mono. **Emblema Ubuntu** es el fondo predeterminado, con variantes clara y oscura en morado y naranja. También están disponibles Seda Granate y los fondos originales de AyusOS Debian.

## Escritorio Live

La imagen inicia la sesión Ubuntu de GNOME con Ubuntu Dock, AppIndicators, Desktop Icons NG y Tiling Assistant. Incluye Google Chrome desde el repositorio oficial de Google, LibreOffice Writer, Calc e Impress, Thunderbird, Deluge, Papers, Loupe y utilidades de GNOME. Las aplicaciones están disponibles desde el arranque en modo Live.

La imagen incorpora el agente invitado SPICE. En QEMU con vídeo VirtIO se comprobó el cambio a 1920 × 1080. Si en GNOME Boxes la imagen queda centrada con bordes negros y la máquina usa QXL, apágala y abre **Preferencias → Recursos → Editar configuración**. Dentro de `<video>`, usa `<model type='virtio' heads='1' primary='yes'/>`. Al volver a arrancar, pulsa el botón de pantalla completa de Boxes. [Documentación de GNOME Boxes](https://help.gnome.org/gnome-boxes/edit-domain.html)

Al apagar el Live, la máquina se apaga sin detenerse a pedir que se retire el medio.

## Opciones de instalación

Ambos perfiles incluyen los metapaquetes oficiales `ubuntu-minimal`, `ubuntu-standard` y `ubuntu-desktop-minimal`, con impresión, Bluetooth, audio, VPN, accesibilidad y gestión de firmware. Flatpak y el remoto Flathub del sistema vienen preparados de fábrica. Google Chrome sustituye al navegador distribuido como Snap. El sistema conserva initramfs-tools para el arranque y las instantáneas de AyusOS.

Calamares selecciona **Instalación mínima** de forma predeterminada. **Instalación completa** añade la selección ampliada de Ubuntu 26.04, con Deluge en lugar de Transmission y Thunderbird distribuido como Flatpak desde Flathub. La imagen incluye Thunderbird y su entorno de ejecución para que la instalación completa pueda hacerse sin conexión. La selección de paquetes excluye Snap, su centro de aplicaciones y los paquetes puente de Firefox y Thunderbird. Ambos perfiles se pueden instalar sin conexión. Al terminar, Calamares purga el instalador, Casper y las dependencias automáticas que el perfil elegido ya no utiliza.

El dock ordena los favoritos como Archivos, Ghostty, Google Chrome, Gestor de software, Actualización de paquetes y Centro de Control de AyusOS. El instalador ocupa la primera posición en el Live. Las unidades y la papelera se muestran al final. Nautilus abre en cuadrícula con iconos de 64 px, carpetas primero y apertura con un clic. La vista de lista se muestra sin carpetas desplegables y el menú contextual incluye Crear enlace y Eliminar permanentemente.

Los accesos **Gestor de software** y **Actualización de paquetes** abren los mismos modos de AiO que en la edición Debian. Los iconos de esos accesos y del instalador usan morado y naranja, con Yaru Purple como tema general del escritorio.

## Btrfs e instantáneas

Calamares usa Btrfs por defecto, con los subvolúmenes `@` para el sistema y `@home` para los archivos personales, como en la edición Debian. Timeshift crea una instantánea inicial en el primer arranque y otra antes de cada transacción de APT que invoque a dpkg, incluidas las iniciadas desde AiO Debian GUI. Si Timeshift falla, APT interrumpe la transacción. Actualizar los índices con `apt update` queda fuera de ese hook.

El submenú **Instantáneas de AyusOS Linux** de GRUB muestra hasta 12 entradas. El servicio `grub-btrfsd` detecta cambios de Timeshift y actualiza el menú. Las instantáneas incluyen el sistema y excluyen `@home`, igual que en Debian. Este mecanismo se activa en el sistema instalado cuando la raíz está montada desde `@`, y se omite en la sesión Live y al arrancar desde una instantánea.

## Compilación

En Ubuntu amd64 con Internet y al menos 18 GB libres, desde la raíz del repositorio:

```bash
sudo apt install debootstrap ubuntu-keyring curl gpgv xorriso squashfs-tools grub-pc-bin grub-efi-amd64-bin mtools gtk-update-icon-cache
sudo ./ubuntu/construir.sh
sha256sum --check AyusOS-Linux-Ubuntu-26.04-amd64.iso.sha256
```

El script admite una ruta de salida como argumento y usa `TMPDIR` o `/var/tmp` para el árbol de compilación. El workflow manual **ISO AyusOS Ubuntu LTS** permite generar y descargar la ISO y su suma SHA-256 como artefacto de GitHub Actions.

## Verificación en una máquina virtual

Usa un disco vacío de al menos 25 GB y 4 GB de RAM. Arranca la ISO primero con BIOS y luego con UEFI, con Secure Boot desactivado. En ambos modos, abre Calamares desde la sesión Live, instala, retira la ISO y comprueba que el equipo inicia desde el disco y que la cuenta creada puede usar `sudo`.

En la sesión Live y en el sistema instalado, abre AiO Debian GUI y prueba la búsqueda de paquetes APT y aplicaciones Flatpak. Comprueba el remoto con `flatpak remotes --system` y alterna el estilo claro y oscuro en GNOME. `dpkg-query -W snapd gnome-software snap-store` debe indicar que esos paquetes están ausentes.

Tras la primera instalación con el particionado Btrfs predeterminado, comprueba los subvolúmenes con `findmnt -no FSTYPE,FSROOT /` y `findmnt -no FSTYPE,FSROOT /home`. Consulta la instantánea inicial con `sudo timeshift --list`. Instala o retira un paquete de prueba con APT, revisa que aparezca una instantánea nueva y reinicia para comprobar el submenú de GRUB.
