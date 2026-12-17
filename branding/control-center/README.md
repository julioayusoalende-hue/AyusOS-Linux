# AyusOS Control Center 0.6.0

Versión de desarrollo para Plasma 6 en AyusOS Rolling x86_64. Reúne doce accesos de aplicaciones, sistema y escritorio. Pulsa Ctrl+F para buscar sin distinguir tildes. Si solo queda un resultado disponible, pulsa Intro para abrirlo. Si falta el monitor de Plasma, se usa btop en Ghostty. El botón «Actualizar datos» relee la información local. El estado del repositorio refleja la lista de pacman-conf, sin comprobar la conexión ni las firmas.

## Probar el paquete local

Desde la carpeta de entrega, verifica los archivos y usa pacman para instalar el paquete de prueba sin firmar.

```sh
sha256sum -c SHA256SUMS
sudo pacman -U ./ayusos-control-center-0.6.0-1-x86_64.pkg.tar.zst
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

## Restaurar la apariencia

En la sesión de Plasma del usuario, abre Apariencia. Solo el tema viene marcado de inicio. Selecciona los apartados que quieres recuperar y confirma con Restaurar.

- El tema recupera la paleta AyusOS Rolling, los iconos y el cursor, Noto Sans a 11 puntos, las sombras verdes de Brisa y Lámpara mágica. Algunas aplicaciones necesitan volver a iniciar sesión.
- Panel inferior sustituye todos los paneles y sus widgets por uno flotante de 44 píxeles en la pantalla principal. Se conservan los widgets del escritorio.
- Fondo de pantalla aplica el fondo original a todos los escritorios compatibles.

El escritorio y los paneles desaparecen brevemente durante el reinicio del servicio de Plasma. Se requieren los recursos instalados de AyusOS y plasma-plasmashell.service en la sesión de usuario. No se usa sudo para la restauración.

La aplicación guarda una copia de los archivos afectados en `$XDG_STATE_HOME/ayusos/appearance` (por defecto `~/.local/state/ayusos/appearance`). Las copias pueden incluir datos privados de widgets y se conservan localmente. Deshacer recupera los apartados de la última operación y guarda otra copia antes de hacerlo. Puede reemplazar cambios posteriores en esos apartados. Si los identificadores del panel guardado coinciden con widgets nuevos, se cancela la restauración para evitar sobrescribirlos.

## Diagnóstico del sistema

Abre Diagnóstico y pulsa sobre cualquier fila para desplegar sus detalles. El análisis local se ejecuta en segundo plano sin pedir permisos ni conectarse a Internet. «Sin verificar» indica una consulta que no se pudo completar.

- Espacio disponible en la raíz. Avisa si quedan menos de 2 GiB o del 5 %.
- Servicios fallidos del sistema y de la sesión, consultados por separado. Revisa la hora si falla la sincronización.
- Coherencia de la base local, dependencias y conflictos con `pacman -Dk`. La lista de posibles huérfanos se obtiene con `pacman -Qdtq`. No se borra ningún paquete.
- Modo de arranque, entradas reconocibles y temporizador de Limine. La detección es orientativa y no evalúa el contenido de los núcleos o la configuración del firmware. El live no inspecciona el arranque del disco instalado.
- Configuración de AyusOS y firmas locales de los índices de AyusOS y CachyOS presentes en la configuración. Abre «Repositorios y firmas» para verificar en línea o reponer la configuración de AyusOS si falta.

«Guardar informe» escribe un resumen de texto con fecha UTC en la ubicación que elijas. Omite las listas de servicios y paquetes, los mensajes de error y las rutas de configuración. No lo envía a terceros.

En sistemas instalados con Ghostty y sudo, «Resincronizar» pide confirmación antes de abrir una terminal con `sudo pacman -Syyu`. Se descargan de nuevo los índices y se propone una actualización completa. Revisa la transacción y crea una instantánea antes de continuar. No hay reversión automática. Si una firma sigue fallando, comprueba el reloj, las claves y los servidores. El centro no fuerza la confianza en claves ni elimina bloqueos. Vuelve a analizar al terminar.

## Validación de 0.6.0

43 pruebas de Python (12 de diagnóstico, 7 de apariencia, 8 de mantenimiento, 10 de instantáneas y 6 de repositorios), validación del lanzador y autoprueba de interfaz. Prueba en AyusOS Rolling 1.5 live sin acceso a red ni discos del usuario. La comprobación de Limine instalado se ensayó con archivos de ejemplo. No se ejecutó una actualización real ni se validó una instalación persistente. Paquete de desarrollo sin firmar.
