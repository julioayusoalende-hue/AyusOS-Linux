# AyusOS Control Center 1.0.0

Aplicación para Plasma 6 en AyusOS Rolling x86_64. Reúne doce accesos de aplicaciones, sistema y escritorio. Pulsa Ctrl+F para buscar sin distinguir tildes. Si solo queda un resultado disponible, pulsa Intro para abrirlo. Si falta el monitor de Plasma, se usa btop en Ghostty. El botón «Actualizar datos» relee la información local. El estado del repositorio refleja la lista de pacman-conf, sin comprobar la conexión ni las firmas.

## Instalación desde el repositorio de AyusOS

```sh
sudo pacman -Syu ayusos-control-center
ayusos-control-center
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

La aplicación guarda una copia de los archivos afectados en `$XDG_STATE_HOME/ayusos/appearance` (por defecto `~/.local/state/ayusos/appearance`). Las copias pueden incluir datos privados de widgets y se conservan localmente. Deshacer recupera los apartados de la última operación y guarda otra copia antes de hacerlo. Puede reemplazar cambios posteriores en esos apartados. Si los identificadores del panel guardado coinciden con widgets nuevos, se reasignan los del panel, incluida la bandeja del sistema, para conservar los widgets nuevos.

## Diagnóstico del sistema

Abre Diagnóstico y pulsa sobre cualquier fila para desplegar sus detalles. El análisis local se ejecuta en segundo plano sin pedir permisos ni conectarse a Internet. «Sin verificar» indica una consulta que no se pudo completar.

- Espacio disponible en la raíz. Avisa si quedan menos de 2 GiB o del 5 %.
- Servicios fallidos del sistema y de la sesión, consultados por separado. Revisa la hora si falla la sincronización.
- Coherencia de la base local, dependencias y conflictos con `pacman -Dk`. La lista de posibles huérfanos se obtiene con `pacman -Qdtq`. No se borra ningún paquete.
- Modo de arranque, entradas reconocibles y temporizador de Limine. La detección es orientativa y no evalúa el contenido de los núcleos o la configuración del firmware. El live no inspecciona el arranque del disco instalado.
- Configuración de AyusOS y firmas locales de los índices de AyusOS y CachyOS presentes en la configuración. Abre «Repositorios y firmas» para verificar en línea o reponer la configuración de AyusOS si falta.

«Guardar informe» escribe un resumen de texto con fecha UTC en la ubicación que elijas. Omite las listas de servicios y paquetes, los mensajes de error y las rutas de configuración. No lo envía a terceros.

En sistemas instalados con Ghostty y sudo, «Resincronizar» pide confirmación antes de abrir una terminal con `sudo pacman -Syyu`. Se descargan de nuevo los índices y se propone una actualización completa. Revisa la transacción y crea una instantánea antes de continuar. No hay reversión automática. Si una firma sigue fallando, comprueba el reloj, las claves y los servidores. El centro no fuerza la confianza en claves ni elimina bloqueos. Vuelve a analizar al terminar.

## Interfaz de la versión 0.7

La búsqueda está en la cabecera. Los cinco módulos tienen etiquetas permanentes y pasan a dos filas en ventanas estrechas. Usa Ctrl+D para abrir Diagnóstico y Esc para limpiar la búsqueda. Los filtros indican cuántas herramientas coinciden. El estado del repositorio en la página principal indica si está configurado. Abre Diagnóstico para comprobar firmas.

Para revisar tamaños en una máquina de desarrollo, ejecuta `bash check-ui.sh /usr/bin/ayusos-control-center` tras instalar el paquete. Genera tres capturas con la plataforma virtual de Qt. Comprueba también el estilo nativo de Plasma, que puede representar los controles de otra manera.

## Comprobaciones de la rama 0.7.0

- 44 pruebas de Python, validación del lanzador, autoprueba gráfica y dos comprobaciones de fuentes con Qt 5 y Qt 6. El formato de fuente de diez campos evita que aplicaciones de Qt 5 rechacen el valor de Noto Sans 11.
- VM de AyusOS Rolling 1.5 con arranque UEFI y Btrfs, sobre un disco diferencial aislado. Se probó la actualización del paquete local y se verificó la integridad con Pacman. Se usó una cuenta de prueba. Los fallos de los servicios vboxadd y vboxadd-service se observaron al ejecutar la imagen de VirtualBox en QEMU.
- Se comprobó la creación de una instantánea de Snapper y su extracción en modo de solo lectura. En una caché temporal se conservaron las versiones 3, 4 y 5. La restauración del archivo oficial del repositorio se verificó comparando los archivos en una copia privada de pacman.d. Estas pruebas usaron los asistentes directamente dentro de la VM.
- Verificación de índices firmados de AyusOS y CachyOS desde el anfitrión. La VM se mantuvo sin red. No se realizó una actualización completa mediante Pacman, un arranque desde instantánea ni una recuperación de la raíz. La prueba del buscador abrió Limine Editor sin modificar el arranque. No se ejecutaron individualmente todos los accesos externos.
- En 0.7.0-4 se recuperó la copia que fallaba por colisión de identificadores. Se aplicaron de nuevo tema, panel y fondo. Tras reiniciar, Pacman encontró los 27 archivos intactos, la fuente seguía a 11 puntos y Deshacer recuperó los ajustes anteriores. Se comprobaron los registros y el panel de la sesión. No se validaron configuraciones con varias pantallas.
- Al iniciar Limine Editor 0.1.10 se observó un aviso del complemento Wayland de Qt. La ventana se abrió correctamente. La advertencia de formato de fuente desapareció tras aplicar el perfil compatible. El perfil se aplica solo a petición del usuario.

## AyusOS Doctor

Abre AyusOS Doctor con Ctrl+D. El diagnóstico local comprueba las dependencias, las firmas locales y los archivos de los componentes principales con Pacman. Las discrepancias pueden ser personalizaciones legítimas. El informe exportable omite rutas y listas de archivos. En un sistema instalado, «Acciones de Doctor» permite revisar la propuesta de actualización, reparar componentes o completar una migración. Si falta el repositorio, abre primero «Repositorios y firmas». Revisa la transacción completa antes de aceptarla.

AyusOS Update comprueba la conexión y la firma del índice oficial antes de la actualización interactiva. Exige 2 GiB libres en la raíz y 256 MiB en /boot como mínimos preliminares. Pacman sigue verificando firmas y calculando el espacio de la transacción. Los avisos periódicos se mantienen independientes. La orden directa pacman -Syu conserva su comportamiento habitual.

Si solo se detecta un núcleo, Doctor ofrece añadir la variante LTS o la normal. Elige la entrada alternativa al reiniciar para comprobar que funciona con tu hardware. La protección evita retirar todos los núcleos detectados con nombre de paquete linux* en una sola operación. Instala y comprueba el sustituto antes de retirar el anterior.

## Mantenimiento y preferencias

En Mantenimiento puedes activar o desactivar la limpieza semanal del sistema. Está desactivada de fábrica. El temporizador persistente se ejecuta los domingos entre las 12:00 y las 12:30 y conserva las tres últimas versiones por arquitectura y la instalada. Consulta el registro con journalctl -u ayusos-maintenance.service.

En Apariencia, «Copias del escritorio» guarda archivos de configuración locales en $XDG_DATA_HOME/ayusos/backups, normalmente ~/.local/share/ayusos/backups. Protege estas copias como datos privados. Cierra las aplicaciones antes de restaurar. La operación crea otra copia previa, sustituye solo los archivos de la selección y omite las preferencias ausentes de la copia. Vuelve a iniciar sesión para cargar los ajustes. Las imágenes y temas externos deben seguir instalados.

### Revisiones y actualizaciones

En Revisiones, pulsa Comprobar para renovar el informe de tu usuario. Si la consulta falla, comprueba los avisos antes de interpretar el último resultado. El informe caduca a las 24 horas. Las propuestas se conservan en su sitio. Solo se omiten propuestas .pacnew legibles, no vacías, con contenido activo e idénticas byte a byte a su original en las rutas admitidas. Las copias privadas en `$XDG_STATE_HOME/arch-update/archivo` (por defecto `~/.local/state/arch-update/archivo`) se limitan a 128 entradas de hasta 1 MiB cada una. Al agotarse el cupo no se eliminan copias y las propuestas sin archivar quedan pendientes. El historial rota al alcanzar 256 KiB y conserva la generación anterior.

Después de instalar o actualizar paquetes, las cuatro listas de servidores de Arch y CachyOS se concilian automáticamente si la propuesta coincide con la suma de respaldo de Pacman. Se conserva el orden local y los servidores expresamente comentados; solo se añaden alternativas HTTPS oficiales al final. Las plantillas comentadas de Arch no se activan en bloque. Si el proveedor ha deshabilitado un servidor activo, hay directivas personalizadas, una suma no coincide o existe otra anomalía, la propuesta sigue pendiente de revisión. Las copias previas y las propuestas admitidas se conservan en `/var/lib/ayusos/mirror-revisions/` (privado de root, hasta 128 archivos; no se borran copias al llegar al límite). No se cambian `pacman.conf`, `resolv.conf` ni otras configuraciones automáticamente. Las propuestas idénticas de esos dos archivos se archivan y retiran después de una transacción, solo si son regulares, seguras y coinciden con la configuración activa.

Si quedan propuestas para `pacman.conf` o `resolv.conf`, AyusOS Update ofrece una revisión guiada (`arch-update --resolver`). Intro deja todo pendiente. Puedes conservar y archivar la propuesta tras leer las diferencias; únicamente se permite aplicar una propuesta oficial de Pacman si mantiene las directivas, repositorios, firmas y demás opciones efectivas, salvo cambios de presentación Color o VerbosePkgLists. El DNS nunca se sobrescribe; se reconocen los enlaces de gestión habituales. Antes de retirar una propuesta o aplicar un cambio se guardan las copias privadas en `/var/lib/ayusos/config-revisions/`, hasta 128 archivos, sin borrar copias al llenarse. El asistente no actúa durante otra transacción ni sobre archivos enlazados o inseguros, salvo conservar un enlace DNS reconocido sin modificarlo.

La actualización normal no limpia la caché. El mantenimiento semanal es opcional e independiente. Si Pacman está ocupado, inténtalo más tarde. Una instantánea local no sustituye a una copia externa. Al terminar una actualización correcta, la terminal ofrece reiniciar el equipo si es necesario y seleccionar los servicios pendientes (excluye los gestores de sesión gráfica). Si pulsas Intro, se aplaza. No se reinicia automáticamente ni desde las comprobaciones en segundo plano, ni si la actualización o la revisión de configuración fallaron.

Si hay noticias nuevas, revisa las instrucciones antes de confirmar. Puedes cancelar con Intro y consultarlas con `arch-update --news`. En el flujo normal, 4 indica cancelación en las preguntas de Update, 5 indica un fallo de consulta, instalación o revisión, 6 indica que el reinicio del equipo solicitado falló, 11 indica un fallo al reiniciar servicios y 17 indica una operación concurrente. Comprueba el resumen antes de reintentar porque algunos grupos pueden haberse instalado correctamente.

### Si se interrumpe el mantenimiento

El asistente reserva `/var/lib/pacman/db.lck` durante la limpieza y comprueba su identidad antes de retirarlo. SIGTERM y SIGINT desencadenan la liberación. SIGKILL o un corte eléctrico pueden dejar un bloqueo huérfano. No hay recuperación automática.

Antes de intervenir, detén los reintentos del temporizador y comprueba con `systemctl status ayusos-maintenance.service`, `ps aux` y `sudo fuser -v /var/lib/pacman/db.lck` si hay mantenimiento, Pacman, asistentes AUR u otros clientes de libalpm activos. Revisa el registro de Pacman y el diario del servicio. Que fuser no muestre un descriptor abierto no basta para demostrar que no hay una transacción. Si hay actividad o dudas, conserva el bloqueo. Solo cuando hayas descartado toda actividad y evitado nuevos arranques, un administrador puede retirar manualmente el bloqueo huérfano y comprobar la base con `sudo pacman -Dk` antes de reintentar la actualización completa. Restablece la preferencia anterior del temporizador.

En AyusOS, `limine-snapper-sync` incluye una corrección para la restauración por reemplazo del subvolumen estándar `@`: elimina únicamente el bloqueo vacío de Pacman heredado en la nueva copia desmontada del snapshot antes de convertirla en la raíz restaurada. No modifica el bloqueo de la raíz en uso, la instantánea original ni la copia de seguridad. Las rutas alternativas, permisos anómalos y otros métodos de restauración requieren revisión manual; nunca se elimina un bloqueo activo como medida de mantenimiento. Las instantáneas arrancadas que aún contienen una versión antigua del asistente no reciben retroactivamente la corrección.

### Servidores oficiales del sistema base

Si la descarga de un paquete o índice falla antes de instalar, utiliza **Reparar servidores oficiales…** en AyusOS Software (se abre únicamente la vista previa del Centro de Control), o abre **Repositorios y firmas → Reparar servidores oficiales…**. La reparación solo se ofrece para la lista activa que contiene exclusivamente el CDN conocido de CachyOS y no tiene una propuesta `.pacnew`. Las listas clasificadas, privadas y personalizadas no se sustituyen. Las alternativas comentadas se respetan por defecto; si `mirror.cachyos.org` ya estaba comentado, puedes habilitarlo mediante una opción separada que lo indica por nombre. Se conserva el comentario original. Se muestra la alternativa posible antes de autorizar.

La acción comprueba índices con firma oficial de los últimos siete días (y no anteriores a un índice local autenticado, cuando existe; si no existe se exige igualmente la antigüedad máxima de siete días, sin dar por supuesto que es el último índice publicado), verifica una muestra de paquete de cada repositorio activo contra el índice firmado y conserva una copia privada antes de añadir un servidor al final de la lista. No instala ni cambia paquetes, claves, prioridades ni política de firmas. Si no puede validar la alternativa, no modifica la lista. Después vuelve a comprobar las actualizaciones desde AyusOS Software; las nuevas versiones siempre requieren su propia revisión y el cambio no garantiza que todos los servidores estén disponibles en el futuro.
