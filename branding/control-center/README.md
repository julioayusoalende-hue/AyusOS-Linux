# AyusOS Control Center 0.2.0

Versión de desarrollo para Plasma 6 en AyusOS Rolling x86_64. Reúne doce accesos de aplicaciones, sistema y escritorio. Pulsa Ctrl+F para buscar sin distinguir tildes. Si solo queda un resultado disponible, pulsa Intro para abrirlo. Si falta el monitor de Plasma, se usa btop en Ghostty. El botón «Actualizar datos» relee la información local. El estado del repositorio refleja la lista de pacman-conf, sin comprobar la conexión ni las firmas.

## Probar el paquete local

Desde la carpeta de entrega, verifica los archivos y usa pacman para instalar el paquete de prueba sin firmar.

```sh
sha256sum -c SHA256SUMS
sudo pacman -U ./ayusos-control-center-0.2.0-1-x86_64.pkg.tar.zst
ayusos-control-center
```

El acceso aparece en AyusOS Herramientas si está instalada la categoría de AyusOS. El centro funciona como usuario normal. Cada herramienta gestiona sus permisos. Los accesos ausentes quedan desactivados. Actualizaciones requiere Ghostty, arch-update y el lanzador de AyusOS.

Para desinstalarlo usa `sudo pacman -R ayusos-control-center`.

## Compilar y comprobar

Con base-devel instalado, ejecuta `makepkg -s` como usuario normal en este directorio. La prueba automática valida el lanzador y abre la interfaz sin pantalla, comprueba los filtros, el recuento de herramientas y el rechazo de índices fuera de rango. No ejecuta operaciones administrativas.

Antes de distribuir, verificar en AyusOS live e instalado que el menú aparece, que los doce accesos abren la herramienta indicada y que el repositorio figura como configurado. Revisar temas claro y oscuro y una pantalla de 1280 × 720.

## Repositorios y firmas

«Revisar equipo» lee la configuración efectiva de Pacman y comprueba la presencia de índices. Verifica las firmas de los índices locales de AyusOS y CachyOS cuando están disponibles. «Verificar en línea» consulta el servidor oficial de AyusOS y el primer servidor configurado de cachyos si usa HTTPS. Descarga en un directorio temporal. La comprobación de gpgv no sustituye la política de confianza de Pacman ni certifica que el índice sea reciente.

«Restaurar AyusOS» repone el archivo oficial o la inclusión ausente tras pedir confirmación y autorización. Exige ayusos-branding y el llavero esperado. Respeta las configuraciones personalizadas. La copia de pacman.conf se guarda en /etc/ayusos-backup-*. Si falla la validación final, se revierte el cambio. No borra bloqueos, importa claves ni sincroniza paquetes. Ante una firma incorrecta, comprueba el reloj y el espejo antes de repetir la consulta. No desactives la verificación.

## Pruebas de 0.2.0

- Paquete local instalado en AyusOS 1.5 live en QEMU sin red. Pacman comprobó 21 entradas sin alteraciones.
- Se retiró la inclusión y se restauró con el asistente desde la terminal. Pacman reconoció AyusOS de nuevo.
- Se retiró ayusos.conf y se recuperó mediante pkexec. El diálogo de diagnóstico mostró el error y habilitó la reparación.
- Seis pruebas automáticas de configuración, HTTP, firmas y reversión más la autoprueba de interfaz.
- En el anfitrión se verificaron los índices remotos de AyusOS y CachyOS. Una copia modificada del índice de AyusOS falló la verificación como estaba previsto.
- Pendientes el recorrido de confirmación gráfica y la validación en un sistema instalado. Paquete de desarrollo sin firmar.
