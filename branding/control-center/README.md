# AyusOS Control Center 0.1.1

Versión de desarrollo para Plasma 6 en AyusOS Rolling x86_64. Reúne doce accesos de aplicaciones, sistema y escritorio. Pulsa Ctrl+F para buscar sin distinguir tildes. Si solo queda un resultado disponible, pulsa Intro para abrirlo. Si falta el monitor de Plasma, se usa btop en Ghostty. El botón «Actualizar datos» relee la información local. El estado del repositorio refleja la lista de pacman-conf, sin comprobar la conexión ni las firmas.

## Probar el paquete local

Desde la carpeta de entrega, verifica los archivos y usa pacman para instalar el paquete de prueba sin firmar.

```sh
sha256sum -c SHA256SUMS
sudo pacman -U ./ayusos-control-center-0.1.1-1-x86_64.pkg.tar.zst
ayusos-control-center
```

El acceso aparece en AyusOS Herramientas si está instalada la categoría de AyusOS. El centro funciona como usuario normal. Cada herramienta gestiona sus permisos. Los accesos ausentes quedan desactivados. Actualizaciones requiere Ghostty, arch-update y el lanzador de AyusOS.

Para desinstalarlo usa `sudo pacman -R ayusos-control-center`.

## Compilar y comprobar

Con base-devel instalado, ejecuta `makepkg -s` como usuario normal en este directorio. La prueba automática valida el lanzador y abre la interfaz sin pantalla, comprueba los filtros, el recuento de herramientas y el rechazo de índices fuera de rango. No ejecuta operaciones administrativas.

Antes de distribuir, verificar en AyusOS live e instalado que el menú aparece, que los doce accesos abren la herramienta indicada y que el repositorio figura como configurado. Revisar temas claro y oscuro y una pantalla de 1280 × 720.

## Pruebas de 0.1.1 en AyusOS Rolling 1.5

Sesión live en QEMU con KVM, sin red ni discos persistentes, Plasma a 1280 × 800. Se instaló el paquete local mediante pacman -U. El control de integridad informó de 16 entradas y 0 alteraciones. La autoprueba terminó correctamente. Plasma localizó la aplicación por nombre, con su icono, y la abrió. Las doce tarjetas caben en la ventana. Ctrl+F y escribir btop filtran sin lanzar procesos. Intro abre una ventana y al cerrar btop se vuelve al centro.

| Accesos | Resultado observado |
| --- | --- |
| Bienvenida, Software, Planificador, Discos, Información del equipo, Preferencias, Tema global y Fondos de pantalla | Aparece la interfaz correspondiente. |
| Limine Editor | Abre la versión 0.1.9 en modo de ejemplo. |
| Monitor del sistema | Abre btop en Ghostty en ausencia de plasma-systemmonitor. |
| Núcleos | Abre el gestor, sin catálogo por falta de bases sincronizadas. |
| Actualizaciones | Abre Ghostty e informa de que no puede consultar las actualizaciones sin red. |

Quedan pendientes la prueba en sistema instalado, la validación con red, la categoría del menú y las operaciones que modifican el sistema. No se ha actualizado ningún equipo ni publicado el paquete.
