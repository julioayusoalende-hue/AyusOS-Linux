# AyusOS Control Center 0.1.0

Versión de desarrollo para Plasma 6 en AyusOS Rolling x86_64. Reúne doce accesos de aplicaciones, sistema y escritorio. Pulsa Ctrl+F para buscar sin distinguir tildes. El botón «Actualizar datos» relee la información local. El estado del repositorio refleja la lista de pacman-conf, sin comprobar la conexión ni las firmas.

## Probar el paquete local

Desde la carpeta de entrega, verifica los archivos y usa pacman para instalar el paquete de prueba sin firmar.

```sh
sha256sum -c SHA256SUMS
sudo pacman -U ./ayusos-control-center-0.1.0-1-x86_64.pkg.tar.zst
ayusos-control-center
```

El acceso aparece en AyusOS Herramientas si está instalada la categoría de AyusOS. El centro funciona como usuario normal. Cada herramienta gestiona sus permisos. Los accesos ausentes quedan desactivados. Actualizaciones requiere Ghostty, arch-update y el lanzador de AyusOS.

Para desinstalarlo usa `sudo pacman -R ayusos-control-center`.

## Compilar y comprobar

Con base-devel instalado, ejecuta `makepkg -s` como usuario normal en este directorio. La prueba automática valida el lanzador y abre la interfaz sin pantalla, comprueba los filtros, el recuento de herramientas y el rechazo de índices fuera de rango. No ejecuta operaciones administrativas.

Antes de distribuir, verificar en AyusOS live e instalado que el menú aparece, que los doce accesos abren la herramienta indicada y que el repositorio figura como configurado. Revisar temas claro y oscuro y una pantalla de 1280 × 720.
