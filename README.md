<div align="center">

<img src="https://raw.githubusercontent.com/julioayusoalende-hue/AIO-Debian-GUI/v1.1.6/package/usr/share/aio-debian-gui/ayusos-logo.png" width="144" alt="Logotipo de AyusOS Linux">

# AyusOS Linux

**Ediciones Debian 13 y Ubuntu 26.04 LTS · GNOME en español · AiO Debian GUI**

Un escritorio para trabajar y una herramienta gráfica para mantenerlo. Arranca AyusOS desde un USB, explora GNOME y decide cuándo instalarlo.

**[Descargar Debian Edition 1.5 (amd64)](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v1.5-recovery)**

**[Descargar Ubuntu LTS Edition 1.0 (amd64)](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/ubuntu-v1.0)**

[Ubuntu LTS Edition](#ubuntu-lts-edition) · [Probar desde un USB](#probar-desde-un-usb) · [Capturas](#ayusos-en-imágenes) · [El escritorio](#el-escritorio) · [AiO Debian GUI](#aio-debian-gui) · [Construir la ISO](#construir-la-iso) · [Soporte y errores](https://github.com/julioayusoalende-hue/AyusOS-Linux/issues)

</div>

---

La guía de Debian Edition 1.5 corresponde a la etiqueta `v1.5-recovery`. La edición Ubuntu LTS tiene su propia guía y receta.

## Ubuntu LTS Edition

AyusOS Linux Ubuntu LTS Edition 1.0 está basada en **Ubuntu 26.04 LTS** para amd64. Incluye GNOME, el Centro de Control de AyusOS, Ghostty y Bazaar con Flathub. Calamares ofrece una instalación mínima o ampliada.

- [Release 1.0 y descarga desde SourceForge](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/ubuntu-v1.0)
- [Características y receta de compilación de la edición Ubuntu LTS](ubuntu/README.md)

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

*Capturas históricas de una compilación de prueba de AyusOS 1.3; no representan necesariamente la versión actual 1.5. En algunas se ve Kitty en el dock.*

## Probar desde un USB

Necesitas un PC Intel o AMD de 64 bits y una memoria USB de **8 GB o más**. Haz primero una copia de lo que haya en ella: **grabar la ISO borra todo el contenido del USB**.

1. **Descarga la ISO completa de AyusOS 1.5** desde el enlace a SourceForge que aparece en la [publicación oficial](https://github.com/julioayusoalende-hue/AyusOS-Linux/releases/tag/v1.5-recovery). Descarga también el archivo SHA‑256 y guárdalos juntos. En Linux, abre una terminal en esa carpeta y ejecuta `sha256sum -c -- *.iso.sha256` con solo los archivos de esta descarga. Si la suma no coincide, vuelve a descargar la imagen.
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

AyusOS 1.5 incluye **AiO Debian GUI 1.6.8**. La receta de la 1.5 descarga en cada compilación la última versión estable publicada y comprueba su SHA-256 antes de incorporarla al sistema Live. La aplicación reconoce AyusOS y utiliza el icono de la distribución en su interfaz.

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

## Construir la ISO

Estas instrucciones reconstruyen **AyusOS Linux 1.5** desde la etiqueta `v1.5-recovery`. La receta remasteriza la ISO Live oficial de Debian 13 con GNOME y conserva su base de escritorio e instalador Calamares.

Necesitas Debian 13 amd64, conexión a Internet, permisos de administrador y **al menos 22 GB libres**. En una carpeta donde todavía no exista `AyusOS-Linux`, ejecuta:

```bash
sudo apt update
sudo apt install git xorriso squashfs-tools curl gpgv python3 ca-certificates initramfs-tools-core
git clone --branch v1.5-recovery --depth 1 https://github.com/julioayusoalende-hue/AyusOS-Linux.git
cd AyusOS-Linux
sudo ./construir.sh
sha256sum -c AyusOS-Linux-1.5-amd64.iso.sha256
```

La imagen **AyusOS-Linux-1.5-amd64.iso** y su archivo SHA-256 quedan en el directorio del repositorio. La receta obtiene la versión del paquete `ayusos-release`, que en esta etiqueta es `1.5`.

La etiqueta conserva documentación anterior que menciona la 1.4; para compilar la 1.5, utiliza los comandos de esta página. La rama `main` conserva también recetas anteriores: clona la etiqueta indicada para utilizar el código de la versión 1.5.

### Referencias históricas

Las recetas de las versiones 0.1 y 1.2 se conservan en el historial del repositorio. No corresponden al procedimiento de compilación de AyusOS 1.5. Las capturas de la galería corresponden a una prueba de la 1.3.

### Probar en GNOME Cajas

1. Crea una máquina virtual desde la ISO, asígnale 4 GB de RAM y arranca la sesión Live.
2. Comprueba el idioma, el teclado y el nombre de la distribución en **Configuración → Sistema → Acerca de**. Busca **AiO Debian GUI** en la vista de aplicaciones y abre su diagnóstico.
3. Para probar la instalación, arranca la sesión Live, abre **Instalar AyusOS** y selecciona un disco virtual vacío. Expulsa la ISO y verifica que GNOME arranca desde el disco.

### Personalizar la imagen

Para personalizar la versión 1.5, trabaja sobre la etiqueta `v1.5-recovery`. Consulta la [receta de remasterizado](https://github.com/julioayusoalende-hue/AyusOS-Linux/blob/v1.5-recovery/remaster/crear-iso-debian-gnome.sh), la [configuración de la imagen](https://github.com/julioayusoalende-hue/AyusOS-Linux/tree/v1.5-recovery/config) y el [paquete de versión](https://github.com/julioayusoalende-hue/AyusOS-Linux/tree/v1.5-recovery/remaster/release).
