<div align="center">

<img src="https://raw.githubusercontent.com/julioayusoalende-hue/AIO-Debian-GUI/v1.1.6/package/usr/share/aio-debian-gui/ayusos-logo.png" width="144" alt="Logotipo de AyusOS Linux">

# AyusOS Linux

<a href="https://sourceforge.net/projects/ayusos-linux/"><img align="right" width="125" src="https://b.sf-syn.com/badge_img/4175748/oss-users-love-us-white" alt="SourceForge · Users Love Us · AyusOS Linux"></a>

**AyusOS Linux Debian 2.5.0 · ISO de instalación estable y actualización por APT**

**Debian 13.8 estable · GNOME 48.7 en español · AiO Debian GUI 2.0.0**

Un escritorio para trabajar y una herramienta gráfica para mantenerlo. Arranca AyusOS desde un USB, explora GNOME y decide cuándo instalarlo.

**[Descargar AyusOS Linux 2.5.0 (amd64) · ISO completa firmada en SourceForge](https://downloads.sourceforge.net/project/ayusos-linux/debian/2.5.0/AyusOS-Linux-2.5.0-amd64.iso)**

[SHA-256 SourceForge](https://downloads.sourceforge.net/project/ayusos-linux/debian/2.5.0/AyusOS-Linux-2.5.0-amd64.iso.sha256) · [Firma SourceForge](https://downloads.sourceforge.net/project/ayusos-linux/debian/2.5.0/AyusOS-Linux-2.5.0-amd64.iso.sha256.sig) · [Verificación íntegra de SourceForge](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/53015225066) · [GitHub · ISO firmada en cuatro partes](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v2.5.0)

[SHA-256](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/download/v2.5.0/AyusOS-Linux-2.5.0-amd64.iso.sha256) · [Firma oficial](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/download/v2.5.0/AyusOS-Linux-2.5.0-amd64.iso.sha256.sig) · [Clave pública Debian](https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/2caa605eac515f5b634e5ba8eb85f3cd64f27555/updates/ayusos-archive.asc) · [Verificación íntegra de GitHub](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/53014532091)

La ISO ocupa 4.913.037.312 bytes (4,58 GiB); SHA-256 `b0f89e0373b901c221b61bfc07b12320bb07ef2bcd4fb2c69d8eee2a2ab4d0a1`. GitHub y SourceForge verificados íntegramente. Internet Archive sigue en sincronización y comprobación.

[ISO 2.0.1 histórica](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v2.0.1) · [Reparación histórica para sistemas instalados](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v2.0.1-update).

[Web oficial](https://julioayusoalende-hue.github.io/AyusOS-Linux/) · [Edición Rolling (Arch Linux)](https://github.com/julioayusoalende-hue/AyusOS-Rolling) · [Edición NixOS RC4 TESTING](https://github.com/julioayusoalende-hue/AyusOS-NixOS/releases/tag/RC4-TESTING)

**Novedad:** AyusOS NixOS RC4 está disponible como candidata experimental con KDE Plasma y Xfce: 19 de 20 comprobaciones dirigidas acreditadas en VM UEFI. HP Device Manager y Bazar (instalar y retirar una app) verificados en ambos escritorios. Pendiente comprobar el efecto activo Magic Lamp con GPU acelerada. Instalación con Internet; primer arranque instalado sin red probado. Sus ISO y manifiesto de descarga firmado están verificados en GitHub y SourceForge. Descarga la ISO completa [KDE Plasma](https://downloads.sourceforge.net/project/ayusos-linux/nixos/testing/RC4/AyusOS-NixOS-RC4-TESTING-kde.iso) o [Xfce](https://downloads.sourceforge.net/project/ayusos-linux/nixos/testing/RC4/AyusOS-NixOS-RC4-TESTING-xfce.iso); [verificación pública íntegra](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/53032499734). No se ha aprobado la actualización automática de RC4. [RC1 histórica](https://github.com/julioayusoalende-hue/AyusOS-NixOS/releases/tag/RC1-TESTING) · [RC2 histórica](https://github.com/julioayusoalende-hue/AyusOS-NixOS/releases/tag/RC2-TESTING) · [RC3 histórica](https://github.com/julioayusoalende-hue/AyusOS-NixOS/releases/tag/RC3-TESTING). No sustituye a Debian 2.5.0 ni a Rolling 2.5, que siguen siendo las ediciones estables.

**[📚 Wiki oficial y guía de usuario](https://github.com/julioayusoalende-hue/AyusOS-Linux/wiki)** · [Guía de esta edición](https://github.com/julioayusoalende-hue/AyusOS-Linux/wiki/AyusOS-Debian)

[Probar desde un USB](#probar-desde-un-usb) · [Capturas](#ayusos-en-imágenes) · [El escritorio](#el-escritorio) · [AiO Debian GUI](#aio-debian-gui) · [Construir la ISO](#construir-la-iso) · [Soporte y errores](https://github.com/julioayusoalende-hue/AyusOS-Linux/issues)

</div>

---

## Novedades de AyusOS Linux Debian 2.5.0

Disponible mediante la [nueva ISO estable firmada](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v2.5.0) y el canal APT firmado oficial. Si ya tienes AyusOS 2.0.1, no necesitas reinstalar. La imagen exacta superó [construcción e instalación BIOS](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/52978324484) y [UEFI](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/52983733519), arranque instalado, Writer/Calc y restauración Timeshift en máquinas virtuales.

- Animaciones de GNOME a 0,5× para una experiencia más ágil; se respetan las preferencias personales y de accesibilidad y las limitaciones gráficas.
- Fastfetch renovado: composición común a las tres ediciones con acentos propios de Debian, conservando las configuraciones personalizadas.
- Comprobación de salud después de actualizar: revisa la coherencia de los paquetes, espacio y servicios nuevos con errores, e incluye comprobación de LibreOffice cuando corresponde. No aplica reparaciones ni reinicios automáticos.
- Se mantienen AiO Debian GUI 2.0.0 y el Centro de Control por su canal APT independiente; el Centro de Control 2.0.3 incorpora seis parejas de fondos y notificaciones.

[Notas de la actualización 2.5.0](updates/2.5.0.md) · [Verificación pública del canal firmado](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/52925414570).

## Corrección histórica de la ISO AyusOS Linux 2.0.1

- Corrección de LibreOffice: resuelve un registro global incompatible conservado durante la actualización de la suite. No es necesario reinstalar si ya tienes la 2.0.
- La construcción comprueba obligatoriamente el arranque de LibreOffice y la creación real de documentos Writer y Calc.
- La actualización firmada identifica únicamente el registro defectuoso conocido, crea una copia previa y conserva registros diferentes y preferencias personales.

Se mantienen las novedades de la 2.0:

- Debian 13.8 estable y seguridad actualizadas, GNOME 48.7 y kernel 6.12.122.
- AiO Debian GUI 2.0.0 y Centro de Control integrados, con su repositorio APT firmado.
- Instalador Calamares en español, teclado inicial español y zona horaria Europe/Madrid; Btrfs predeterminado.
- Timeshift y AyusOS Recovery Live: selección del disco por UUID, confirmación explícita de la restauración y conservación de datos personales en las pruebas.

La ISO 2.0.1 exacta superó [construcción y conversiones de LibreOffice](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/52034905895) y [dos máquinas virtuales reales BIOS y UEFI](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/52038914341), incluida la apertura de documentos Writer/Calc y la recuperación gráfica con dos destinos Btrfs. [Prueba del paquete de reparación](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/52035888789/job/160893098124). No se certifican todas las combinaciones de hardware ni otros sistemas de archivos. [Versiones anteriores](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases).

## AyusOS en imágenes

[![Escritorio GNOME con el fondo claro de AyusOS y el dock de aplicaciones](docs/capturas/escritorio-claro.png)](docs/capturas/escritorio-claro.png)

| Modo oscuro | Ajustes de apariencia |
| --- | --- |
| [![Escritorio GNOME con el fondo oscuro de AyusOS](docs/capturas/escritorio-oscuro.png)](docs/capturas/escritorio-oscuro.png) | [![Selector de tema, acento y fondos de GNOME](docs/capturas/apariencia.png)](docs/capturas/apariencia.png) |

| Bienvenida de Calamares | Recorrido durante la instalación |
| --- | --- |
| [![Pantalla de bienvenida del instalador Calamares](docs/capturas/calamares.png)](docs/capturas/calamares.png) | [![Diapositiva de presentación de AyusOS durante la instalación](docs/capturas/recorrido-instalacion.png)](docs/capturas/recorrido-instalacion.png) |

<details>
<summary>Ver las aplicaciones y AiO Debian GUI</summary>

| Aplicaciones de GNOME | Panel de mantenimiento de AiO Debian GUI |
| --- | --- |
| [![Cuadrícula de aplicaciones de AyusOS](docs/capturas/aplicaciones.png)](docs/capturas/aplicaciones.png) | [![Panel de mantenimiento de AiO Debian GUI en AyusOS](docs/capturas/aio-debian-gui.png)](docs/capturas/aio-debian-gui.png) |

</details>

*Capturas históricas de una compilación de prueba de AyusOS 1.3; no representan necesariamente la versión instalada actual 2.5.0. En algunas se ve Kitty en el dock.*

## Probar desde un USB

Necesitas un PC Intel o AMD de 64 bits y una memoria USB de **8 GB o más**. Haz primero una copia de lo que haya en ella: **grabar la ISO borra todo el contenido del USB**.

1. **Descarga AyusOS Linux 2.5.0** desde [SourceForge (ISO completa)](https://downloads.sourceforge.net/project/ayusos-linux/debian/2.5.0/AyusOS-Linux-2.5.0-amd64.iso) o la [publicación estable de GitHub](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v2.5.0). Para SourceForge descarga la ISO, [su SHA-256](https://downloads.sourceforge.net/project/ayusos-linux/debian/2.5.0/AyusOS-Linux-2.5.0-amd64.iso.sha256) y [su firma](https://downloads.sourceforge.net/project/ayusos-linux/debian/2.5.0/AyusOS-Linux-2.5.0-amd64.iso.sha256.sig); para GitHub descarga las cuatro partes, el [SHA-256](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/download/v2.5.0/AyusOS-Linux-2.5.0-amd64.iso.sha256) y la [firma](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/download/v2.5.0/AyusOS-Linux-2.5.0-amd64.iso.sha256.sig) en la misma carpeta. La [clave pública oficial](https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/2caa605eac515f5b634e5ba8eb85f3cd64f27555/updates/ayusos-archive.asc) tiene huella `D4556BDD015EBB368A903913B9EBD8201A2EEA9E`. Guárdala como `ayusos-archive.asc`, comprueba su huella con `gpg --show-keys --with-fingerprint ayusos-archive.asc`; conviértela con `gpg --dearmor < ayusos-archive.asc > ayusos-archive.gpg` y verifica la firma con `gpgv --keyring "$PWD/ayusos-archive.gpg" AyusOS-Linux-2.5.0-amd64.iso.sha256.sig AyusOS-Linux-2.5.0-amd64.iso.sha256`. Si has elegido las cuatro partes de GitHub, únelas con `cat AyusOS-Linux-2.5.0-amd64.iso.part-0{1,2,3,4} > AyusOS-Linux-2.5.0-amd64.iso` y verifica `sha256sum -c AyusOS-Linux-2.5.0-amd64.iso.sha256`. Si no coincide la firma o la suma, no uses la imagen. La ISO tiene 4.913.037.312 bytes y el SHA-256 indicado al principio de esta página. Se han comprobado íntegramente la ISO completa de SourceForge y las cuatro partes de GitHub, así como sus firmas. Internet Archive sigue en sincronización.
2. **Graba la imagen en el USB.** En GNOME Discos, selecciona la memoria USB y usa **Restaurar imagen de disco** para elegir la ISO. En Windows puedes usar Rufus. Antes de confirmar, comprueba el nombre y la capacidad de la unidad elegida: debe ser el USB, no el disco interno. No basta con copiar el archivo `.iso` a la memoria.
3. **Arranca desde el USB.** Reinicia con la memoria conectada y elígela en el menú de arranque del equipo. La tecla depende del fabricante; suele ser **F12**, **Esc** o **F9**.
4. **Prueba el escritorio en modo Live.** Elige la opción de arranque Live para explorar GNOME sin instalar el sistema. Si solo quieres probarlo, no abras **Instalar AyusOS** (Calamares). Al terminar, apaga el equipo y retira el USB para volver a tu sistema habitual.

## El escritorio

| Al iniciar AyusOS | Qué encontrarás |
| --- | --- |
| **Sesión GNOME** | Escritorio GNOME, inicio de sesión con GDM y conexiones de red gestionadas por NetworkManager. |
| **Español de España** | Sesión Live con teclado español, horario de Madrid y Google Chrome como navegador principal. |
| **Base Debian 13** | Paquetes de Debian estable «trixie» y acceso al componente de firmware para hardware que lo necesita. |
| **Modo Live e instalación** | La ISO para PC Intel y AMD de 64 bits permite probar el escritorio en modo Live e instalarlo con Calamares. |

## AiO Debian GUI

AyusOS 2.5.0 incorpora **AiO Debian GUI 2.0.0** y el Centro de Control de AyusOS 2.0.3. La receta fija estas versiones y comprueba los SHA-256 exactos antes de incorporarlas al sistema Live. La aplicación reconoce AyusOS y utiliza el icono de la distribución en su interfaz.

![Vista de mantenimiento de AiO Debian GUI con las opciones de actualización y limpieza](https://raw.githubusercontent.com/julioayusoalende-hue/AIO-Debian-GUI/v1.1.6/docs/capturas/mantenimiento.png)

*Captura del proyecto AiO Debian GUI. La sección de mantenimiento reúne la actualización de paquetes y la limpieza del sistema.*

- **Antes de limpiar**, revisa la simulación de APT para ver qué paquetes propone retirar.
- **Si algo falla**, consulta el diagnóstico de APT y los servicios, o abre el historial de mantenimiento para revisar la ejecución.
- **Antes de cambiar el escritorio**, guarda una copia de los ajustes de GNOME y de los repositorios APT desde Backup.
- **Para automatizar el mantenimiento**, programa las tareas con systemd y consulta su resultado desde la aplicación.

<details>
<summary><strong>Ver la pantalla de copias de seguridad</strong></summary>

![Panel Backup de AiO Debian GUI para copiar y restaurar la configuración](https://raw.githubusercontent.com/julioayusoalende-hue/AIO-Debian-GUI/v1.1.6/docs/capturas/backup.png)

</details>

[Proyecto AiO Debian GUI y guía de uso](https://github.com/julioayusoalende-hue/AIO-Debian-GUI)

## Actualizar instalaciones existentes

**Si ya utilizas AyusOS 2.0.1, no reinstales.** Abre AiO Debian GUI → **Actualizar AyusOS → Comprobar actualizaciones** y acepta la 2.5.0 del canal APT firmado existente. En una instalación nueva desde la ISO 2.5.0 ya tienes la versión incorporada. Consulta las [notas de la actualización 2.5.0](updates/2.5.0.md).

Desde el 27 de diciembre, el **Centro de Control de AyusOS 2.0.1** incorporó las notificaciones y se publicó en el canal APT firmado de AiO (el núcleo AiO Debian GUI sigue en 2.0.0). Actualiza normalmente los paquetes y cierra sesión o reinicia una vez: recibirás avisos de nuevas versiones de AyusOS en GNOME, con **Instalar actualización** o **Más tarde**, sin abrir AiO. La comprobación es automática; la instalación requiere confirmación y mantiene las protecciones de recuperación. [Pruebas reales de las notificaciones](https://github.com/julioayusoalende-hue/AIO-Debian-GUI/actions/runs/52051584203) · [Actualización firmada verificada](https://github.com/julioayusoalende-hue/AIO-Debian-GUI/actions/runs/52069269091). 

**Nuevos fondos para el escritorio:** el [Centro de Control de AyusOS 2.0.3](https://github.com/julioayusoalende-hue/AIO-Debian-GUI/releases/tag/ayusos-control-center-v2.0.3) añade **Quietud de Jade** en su pareja original 4K (3840×2160), junto a las cinco parejas de Rolling (Blasón de Ayuso, El templario, Gran Vía, Pulso de Terminal y Teide de Obsidiana) en 2560×1440. Actualiza normalmente por APT y abre **Branding AyusOS → Fondos de pantalla** para elegir cada variante o la pareja automática claro/oscuro. Quietud de Jade es opcional: se conservan el fondo predeterminado de Debian, tus preferencias y las notificaciones. La versión estable de AyusOS Debian es **2.5.0**, tanto por APT como en la nueva ISO. [Actualización APT verificada](https://github.com/julioayusoalende-hue/AIO-Debian-GUI/actions/runs/52834466181).

El paso desde 1.5.1 a 2.0 también se ha probado y el canal conserva las versiones anteriores. Para actualizar la versión de AyusOS desde una terminal, usa el mismo actualizador que abre AiO:

```bash
/usr/lib/ayusos/actualizar-terminal
```

La actualización general de APT no sustituye esta confirmación específica del paquete de versión. El actualizador muestra la propuesta, solicita autorización y conserva las protecciones de recuperación.

[Verificación pública de la actualización 2.5.0](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/52924861668) · [Reparación histórica 2.0.1 de LibreOffice](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v2.0.1-update).

El canal oficial v3 conserva la clave de firma original. Si no detectas la actualización, consulta primero la [guía de mantenimiento Debian](https://github.com/julioayusoalende-hue/AyusOS-Linux/wiki/AyusOS-Debian). No desactives la verificación de firmas. Los cambios del instalador Calamares se aplican a nuevas instalaciones.

## Construir la ISO

Para la versión **2.5.0**, consulta la [receta de CI exacta](https://github.com/julioayusoalende-hue/AyusOS-Linux/blob/v2.5.0/.github/workflows/debian25-iso-candidate.yml), la [ejecución de construcción](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/52978324484) y el [código etiquetado](https://github.com/julioayusoalende-hue/AyusOS-Linux/tree/v2.5.0). La receta usa la base Debian firmada y los paquetes 2.5.0 exactos del canal firmado existente.

### Receta histórica 2.0.1

Estas instrucciones construyen **AyusOS Linux 2.0.1** desde la etiqueta `v2.0.1`. La receta fija la ISO oficial Debian 13.8 Live GNOME y verifica su firma, actualiza paquetes desde Debian estable y seguridad y fija los paquetes AiO 2.0.0. Las actualizaciones de Debian posteriores pueden cambiar el resultado de una reconstrucción; para instalar la imagen exacta probada, usa la publicación oficial.

Necesitas Debian 13 amd64, conexión a Internet, permisos de administrador y **al menos 22 GB libres**. En una carpeta donde todavía no exista `AyusOS-Linux`, ejecuta:

```bash
sudo apt update
sudo apt install git xorriso squashfs-tools curl gpgv debian-keyring python3 ca-certificates initramfs-tools-core
git clone --branch v2.0.1 --depth 1 https://github.com/julioayusoalende-hue/AyusOS-Linux.git
cd AyusOS-Linux
sudo ./construir.sh
sha256sum -c AyusOS-Linux-2.0.1-amd64.iso.sha256
```

La imagen **AyusOS-Linux-2.0.1-amd64.iso** y su archivo SHA-256 quedan en el directorio del repositorio. La receta obtiene la versión del paquete `ayusos-release`, que en esta etiqueta es `2.0.1`.

La rama `main` conserva documentación y recetas históricas: clona la etiqueta `v2.0.1` para utilizar el código de la versión 2.0.1. Las versiones anteriores se conservan en `v2.0` y `v1.5-recovery`.

### Referencias históricas

[Control de calidad obligatorio de las ISO](https://github.com/julioayusoalende-hue/AyusOS-Linux/blob/v2.0.1/docs/control-calidad-iso-debian.md).

Las recetas de las versiones 0.1 y 1.2 se conservan en el historial del repositorio. No corresponden al procedimiento de compilación de AyusOS 2.0. Las capturas de la galería corresponden a una prueba de la 1.3.

### Probar en GNOME Cajas

1. Crea una máquina virtual desde la ISO, asígnale 4 GB de RAM y arranca la sesión Live.
2. Comprueba el idioma, el teclado y el nombre de la distribución en **Configuración → Sistema → Acerca de**. Busca **AiO Debian GUI** en la vista de aplicaciones y abre su diagnóstico.
3. Para probar la instalación, arranca la sesión Live, abre **Instalar AyusOS** y selecciona un disco virtual vacío. Expulsa la ISO y verifica que GNOME arranca desde el disco.

### Personalizar la imagen

Para personalizar la versión actual 2.5.0, trabaja sobre la etiqueta `v2.5.0`. Para examinar el procedimiento histórico 2.0.1, utiliza `v2.0.1`. Consulta la [receta de remasterizado](https://github.com/julioayusoalende-hue/AyusOS-Linux/blob/v2.0.1/remaster/crear-iso-debian-gnome.sh), la [configuración de la imagen](https://github.com/julioayusoalende-hue/AyusOS-Linux/tree/v2.0.1/config) y el [paquete de versión](https://github.com/julioayusoalende-hue/AyusOS-Linux/tree/v2.0.1/remaster/release).
