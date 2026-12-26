<div align="center">

<img src="https://raw.githubusercontent.com/julioayusoalende-hue/AIO-Debian-GUI/v1.1.6/package/usr/share/aio-debian-gui/ayusos-logo.png" width="144" alt="Logotipo de AyusOS Linux">

# AyusOS Linux

**Debian 13.8 estable · GNOME 48.7 en español · AiO Debian GUI 2.0.0**

Un escritorio para trabajar y una herramienta gráfica para mantenerlo. Arranca AyusOS desde un USB, explora GNOME y decide cuándo instalarlo.

**[Descargar AyusOS Linux 2.0 (amd64) · ISO completa en Internet Archive](https://archive.org/details/ayusos-linux-2.0-amd64-554888aca3a3)**

[Descarga directa de la ISO](https://archive.org/download/ayusos-linux-2.0-amd64-554888aca3a3/AyusOS-Linux-2.0-amd64.iso) · [SourceForge (ISO completa)](https://downloads.sourceforge.net/project/ayusos-linux/AyusOS-Linux-2.0-amd64-554888aca3a39c2d.iso) · [GitHub (cuatro partes)](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v2.0) · [SHA-256](https://archive.org/download/ayusos-linux-2.0-amd64-554888aca3a3/AyusOS-Linux-2.0-amd64.iso.sha256)

[Web oficial](https://ayusos-linux.transparentjet17.chatgpt.site) · [Edición Rolling (Arch Linux)](https://github.com/julioayusoalende-hue/AyusOS-Rolling)

**[📚 Wiki oficial y guía de usuario](https://github.com/julioayusoalende-hue/AyusOS-Linux/wiki)** · [Guía de esta edición](https://github.com/julioayusoalende-hue/AyusOS-Linux/wiki/AyusOS-Debian)

[Probar desde un USB](#probar-desde-un-usb) · [Capturas](#ayusos-en-imágenes) · [El escritorio](#el-escritorio) · [AiO Debian GUI](#aio-debian-gui) · [Construir la ISO](#construir-la-iso) · [Soporte y errores](https://github.com/julioayusoalende-hue/AyusOS-Linux/issues)

</div>

---

## Novedades de AyusOS Linux 2.0

- Debian 13.8 estable y seguridad actualizadas, GNOME 48.7 y kernel 6.12.122.
- AiO Debian GUI 2.0.0 y Centro de Control integrados, con su repositorio APT firmado.
- Instalador Calamares en español, teclado inicial español y zona horaria Europe/Madrid; Btrfs predeterminado.
- Timeshift y AyusOS Recovery Live: selección del disco por UUID, confirmación explícita de la restauración y conservación de datos personales en las pruebas.

La ISO exacta superó [11 pruebas de construcción](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51859767447) y [dos máquinas virtuales reales BIOS y UEFI](https://github.com/julioayusoalende-hue/AyusOS-Linux/actions/runs/51861030836), incluida la recuperación gráfica con dos destinos Btrfs. No se certifican todas las combinaciones de hardware ni otros sistemas de archivos. [Versiones anteriores](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases).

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

*Capturas históricas de una compilación de prueba de AyusOS 1.3; no representan necesariamente la versión actual 2.0. En algunas se ve Kitty en el dock.*

## Probar desde un USB

Necesitas un PC Intel o AMD de 64 bits y una memoria USB de **8 GB o más**. Haz primero una copia de lo que haya en ella: **grabar la ISO borra todo el contenido del USB**.

1. **Descarga AyusOS Linux 2.0** como ISO completa desde [Internet Archive](https://archive.org/download/ayusos-linux-2.0-amd64-554888aca3a3/AyusOS-Linux-2.0-amd64.iso) o [SourceForge](https://downloads.sourceforge.net/project/ayusos-linux/AyusOS-Linux-2.0-amd64-554888aca3a39c2d.iso) (4.898.357.248 bytes, sin unir partes) y comprueba su SHA-256: `554888aca3a39c2d3418477066e7558a1dc401b79a6e64653dc2d28510d8982f`. Como alternativa, la [publicación oficial en GitHub](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v2.0) incluye cuatro partes y su archivo SHA-256. Descarga las cuatro y el archivo SHA-256. En una terminal Bash, desde la misma carpeta, ejecuta `cat AyusOS-Linux-2.0-amd64.iso.part-0{1,2,3,4} > AyusOS-Linux-2.0-amd64.iso` y `sha256sum -c AyusOS-Linux-2.0-amd64.iso.sha256`. Si no coincide la suma, vuelve a descargar la imagen. Ambas copias completas se han descargado íntegramente y verificado con el mismo SHA-256.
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

AyusOS 2.0 incorpora **AiO Debian GUI 2.0.0** y el Centro de Control de AyusOS 2.0.0. La receta fija estas versiones y comprueba los SHA-256 exactos antes de incorporarlas al sistema Live. La aplicación reconoce AyusOS y utiliza el icono de la distribución en su interfaz.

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

El paso de AyusOS 1.5.1 a 2.0 se ha probado en Debian 13 con tres paquetes actualizados y ninguno retirado. AiO 2.0.0 y el paquete de versión `ayusos-release` 2.0 ya están disponibles en sus canales APT firmados. Si tienes AyusOS Debian 1.5.1, abre AiO y ejecuta la actualización habitual. También puedes hacerlo desde una terminal:

```bash
sudo apt update
sudo apt upgrade
```

No hace falta reinstalar. El canal oficial v3 conserva la clave de firma original y el paquete 1.5.1. Si tu instalación antigua no detecta la actualización, consulta primero la [guía de mantenimiento Debian](https://github.com/julioayusoalende-hue/AyusOS-Linux/wiki/AyusOS-Debian). No desactives la verificación de firmas. Los cambios del instalador Calamares se aplican a nuevas instalaciones.

## Construir la ISO

Estas instrucciones construyen **AyusOS Linux 2.0** desde la etiqueta `v2.0`. La receta fija la ISO oficial Debian 13.8 Live GNOME y verifica su firma, actualiza paquetes desde Debian estable y seguridad y fija los paquetes AiO 2.0.0. Las actualizaciones de Debian posteriores pueden cambiar el resultado de una reconstrucción; para instalar la imagen exacta probada, usa la publicación oficial.

Necesitas Debian 13 amd64, conexión a Internet, permisos de administrador y **al menos 22 GB libres**. En una carpeta donde todavía no exista `AyusOS-Linux`, ejecuta:

```bash
sudo apt update
sudo apt install git xorriso squashfs-tools curl gpgv debian-keyring python3 ca-certificates initramfs-tools-core
git clone --branch v2.0 --depth 1 https://github.com/julioayusoalende-hue/AyusOS-Linux.git
cd AyusOS-Linux
sudo ./construir.sh
sha256sum -c AyusOS-Linux-2.0-amd64.iso.sha256
```

La imagen **AyusOS-Linux-2.0-amd64.iso** y su archivo SHA-256 quedan en el directorio del repositorio. La receta obtiene la versión del paquete `ayusos-release`, que en esta etiqueta es `2.0`.

La rama `main` conserva documentación y recetas históricas: clona la etiqueta `v2.0` para utilizar el código de la versión 2.0. La versión anterior se conserva en `v1.5-recovery`.

### Referencias históricas

Las recetas de las versiones 0.1 y 1.2 se conservan en el historial del repositorio. No corresponden al procedimiento de compilación de AyusOS 2.0. Las capturas de la galería corresponden a una prueba de la 1.3.

### Probar en GNOME Cajas

1. Crea una máquina virtual desde la ISO, asígnale 4 GB de RAM y arranca la sesión Live.
2. Comprueba el idioma, el teclado y el nombre de la distribución en **Configuración → Sistema → Acerca de**. Busca **AiO Debian GUI** en la vista de aplicaciones y abre su diagnóstico.
3. Para probar la instalación, arranca la sesión Live, abre **Instalar AyusOS** y selecciona un disco virtual vacío. Expulsa la ISO y verifica que GNOME arranca desde el disco.

### Personalizar la imagen

Para personalizar la versión 2.0, trabaja sobre la etiqueta `v2.0`. Consulta la [receta de remasterizado](https://github.com/julioayusoalende-hue/AyusOS-Linux/blob/v2.0/remaster/crear-iso-debian-gnome.sh), la [configuración de la imagen](https://github.com/julioayusoalende-hue/AyusOS-Linux/tree/v2.0/config) y el [paquete de versión](https://github.com/julioayusoalende-hue/AyusOS-Linux/tree/v2.0/remaster/release).
