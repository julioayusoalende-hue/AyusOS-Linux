# AyusOS Control Center 0.4.0

Versión de desarrollo para Plasma 6 en AyusOS Rolling x86_64. Reúne doce accesos de aplicaciones, sistema y escritorio. Pulsa Ctrl+F para buscar sin distinguir tildes. Si solo queda un resultado disponible, pulsa Intro para abrirlo. Si falta el monitor de Plasma, se usa btop en Ghostty. El botón «Actualizar datos» relee la información local. El estado del repositorio refleja la lista de pacman-conf, sin comprobar la conexión ni las firmas.

## Probar el paquete local

Desde la carpeta de entrega, verifica los archivos y usa pacman para instalar el paquete de prueba sin firmar.

```sh
sha256sum -c SHA256SUMS
sudo pacman -U ./ayusos-control-center-0.4.0-1-x86_64.pkg.tar.zst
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

## Instantáneas y recuperación

El panel detecta el sistema de archivos de la raíz. Para crear, listar y extraer se necesita Snapper con el perfil root sobre / y el subvolumen de instantáneas configurado. No se formatean discos ni se crean perfiles automáticamente. Las operaciones de Snapper solicitan autorización con Polkit.

1. Escribe una descripción y confirma «Crear». La instantánea es manual y de solo lectura.
2. Pulsa «Ver lista» para actualizar los resultados. Se muestran primero las más recientes.
3. «Extraer copia» crea un subvolumen de solo lectura en /ayusos-recovery/root-N. Solo root tiene acceso. Recupera los archivos que necesites desde allí. La extracción no reemplaza archivos activos ni sobrescribe una extracción anterior. Las copias conservan bloques en el mismo sistema Btrfs y pueden consumir espacio con el tiempo.
4. Para volver a una versión del sistema, arranca la entrada correspondiente de Snapshots en Limine y abre el asistente de recuperación. Se necesita limine-snapper-sync y una instantánea arrancable. Si esa versión no incluye Control Center, usa el asistente propio de Limine. Revisa los cambios antes de confirmar.

Guarda una copia externa. Otros subvolúmenes como /home y la partición de arranque pueden quedar fuera de la instantánea raíz. No se garantiza que cada punto creado esté disponible en el menú de arranque.

## Mantenimiento y limpieza

Abre Mantenimiento para analizar la caché estándar de Pacman. El análisis se ejecuta sin permisos elevados. La lista muestra los archivos de paquete y las firmas que se retirarían. Se conservan las tres versiones más recientes por paquete y arquitectura y también la instalada. La estimación suma los bloques asignados a los archivos. Con instantáneas Btrfs, compresión o bloques compartidos, el espacio libre real puede variar.

«Limpiar caché» pide confirmación y autorización. Se vuelve a calcular la lista antes de eliminar archivos. Si los candidatos cambiaron o hay un bloqueo de Pacman, la operación se interrumpe. Una interrupción durante el borrado puede dejar una limpieza parcial. Vuelve a analizar para comprobar el resultado. No hay papelera ni recuperación automática para las versiones retiradas.

El módulo se limita a /var/cache/pacman/pkg y requiere la base de datos estándar de Pacman. No desinstala programas ni borra instantáneas, datos personales o descargas parciales.

## Validación de 0.4.0

- Pasaron 8 pruebas de mantenimiento, 10 de instantáneas, 6 de repositorios y la autoprueba de interfaz.
- AyusOS Rolling 1.5 live en QEMU/KVM sin red ni discos del usuario. Pacman comprobó 23 entradas del paquete sin alteraciones.
- Se usaron cinco versiones simuladas con archivos de firma de ejemplo. La vista previa indicó 4 archivos y 3 MiB recuperables. Se canceló una vez antes de confirmar. Tras la limpieza gráfica, las versiones 3, 4 y 5 seguían en la caché con sus firmas. La caché de prueba pasó de 15 a 12 MiB.
- En el anfitrión solo se analizó la caché, sin retirar archivos. No se ha probado la limpieza en un sistema instalado de uso diario. Paquete de desarrollo sin firmar.
