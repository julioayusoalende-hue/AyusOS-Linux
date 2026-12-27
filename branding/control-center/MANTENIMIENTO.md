# Mantenimiento de AyusOS Rolling

En el Centro de Control, **Realizar mantenimiento** analiza una vez los cuatro ámbitos. Revisa el resumen y pulsa **Confirmar limpieza**, o cierra el cuadro para cancelar. Solo se solicita autorización para tareas del sistema. Si prefieres elegir un elemento concreto, usa los botones individuales. El tamaño es una estimación, no una promesa de espacio libre.

## Programación semanal

Elige **Desactivada**, **Solo caché** o **Limpieza completa**. La programación anterior sigue siendo solo de caché hasta que se autorice la ampliación. Se utiliza el mismo temporizador de sistema, cada domingo entre las 12:00 y las 12:30, con recuperación al arrancar. La modalidad completa vincula una única cuenta mediante autorización administrativa. Requiere su sesión para tomar los bloqueos de Software y consultar su instalación personal de Flatpak. Nunca ejecuta la limpieza personal como administrador.

Si no hay sesión o Software está ocupado se reintenta a los 30 minutos, hasta tres intentos. Después queda pendiente para revisión manual o el siguiente ciclo. Con la sesión disponible se muestra un aviso. Consulta el historial del sistema en `/var/lib/ayusos-maintenance/historial`, el personal en `${XDG_STATE_HOME:-$HOME/.local/state}/ayusos-maintenance/historial` y los intentos en `journalctl -u ayusos-maintenance-full.service`.

## Límites y recuperación

En las retiradas individuales, conjuntas y semanales se omiten las dependencias sin copia firmada verificable, con configuración respaldada por Pacman o con scripts de instalación. La retirada de una dependencia no incluye las que queden huérfanas después. Los archivos firmados para recuperación se conservan aparte en `/var/lib/ayusos-maintenance/pacman`. Antes de reinstalar un archivo con Pacman comprueba su firma, versión y compatibilidad con el sistema actual. No fuerces una degradación ni omitas dependencias.

Para los componentes de Flatpak se guarda una copia local del commit en el repositorio OSTree del ámbito de mantenimiento y se verifica su integridad antes de retirar. El archivo `componentes.jsonl` registra referencia, origen y commit. Estas copias no son una reinstalación automática, no se purgan con la caché y pueden consumir más espacio del que se recupera. Si no hay suficiente espacio, no se verifica la copia o se detectan otras cuentas para una instalación compartida, se aplaza la retirada correspondiente. No se borran aplicaciones Flatpak ni sus datos. No se instalan actualizaciones ni se solicitan reinicios.

Cada directorio de mantenimiento (sistema o cuenta) tiene un umbral de 5 GiB. Se exige además que quede libre más del 10 % del volumen y más de 2 GiB. Para Pacman se comprueba el tamaño real del archivo y su firma en el volumen de destino. Para Flatpak se estima el doble del tamaño instalado más 64 MiB. Se vuelve a comprobar después de la copia. Es un control preventivo y no una cuota de disco frente a otras escrituras simultáneas. Si se alcanza el límite, consulta el historial antes de trasladar copias verificadas a almacenamiento externo. No se eliminan copias automáticamente.

El resumen muestra el primer aplazamiento. El historial registra por separado cada elemento aplazado durante la ejecución y su motivo. Si el plan completo cambió, hay que analizarlo de nuevo.

## Servicios después de actualizar

AyusOS Software abre su propio resumen cuando corresponde. Compara la instancia y el ejecutable de las unidades antes y después de la transacción nativa verificada. Distingue la revisión manual de los servicios seguros seleccionables. Se puede reiniciar uno, aplazar y volver desde la bandeja. Si se elige reiniciar el equipo, no se ejecuta además un reinicio individual. El cambio exclusivo de una biblioteca no siempre se identifica como sustitución del ejecutable. El diagnóstico de Servicios del Centro es independiente.

## Acciones individuales

En el Centro de Control, abre **Mantenimiento** y elige un ámbito. Analizar no retira nada. Para retirar un elemento, pulsa en la fila, comprueba el nombre completo y acepta. Cancela si reconoces una herramienta que usas directamente. Repite el análisis para ver el estado actual.

* **Caché de Pacman** conserva la política manual y semanal opcional existente, las tres últimas versiones más la instalada. La opción Solo caché no retira dependencias ni componentes Flatpak.
* **Dependencias huérfanas** usa la base local de Pacman, incluidos paquetes de AUR. Solo considera dependencias que ya no son necesarias ni opcionales para otro paquete registrado. Excluye grupos, excepciones de Pacman y una lista conservadora de componentes protegidos. No puede saber si un script personal utiliza una herramienta. A diferencia de la retirada recursiva de Arch Update, solo solicita retirar la selección, sin borrar automáticamente otras dependencias. Para conservar una dependencia como explícita se puede usar `sudo pacman -D --asexplicit nombre`.
* **Flatpak** separa la instalación personal y la predeterminada del sistema. Se usa la detección de componentes sin uso de libflatpak por instalación. No se ofrecen aplicaciones ni borrado de datos. El tamaño instalado no equivale al espacio recuperable por la compartición de objetos. En sistemas multiusuario revisa también el uso de componentes compartidos por otras cuentas.
* **Servicios** identifica unidades fallidas y permite solicitar el reinicio individual de CUPS, colord y Avahi activos. Que aparezcan no significa que deban reiniciarse. Las unidades con alias u otra identidad no admiten la operación. El diagnóstico ampliado de la bandeja sigue disponible. Con la versión compatible de Software también se pueden retomar avisos de reinicio pendientes. Guarda tu trabajo antes de reiniciar.

Las operaciones requieren la protección de AyusOS Software. El nombre de estado arch-update mantiene la compatibilidad. Los cambios del sistema requieren Polkit. Si hay una actualización, una consulta o mantenimiento bloqueando la operación, repite el análisis al terminar. No borres db.lck. Una herramienta externa que no respete los bloqueos del usuario queda fuera de la exclusión de Software.

La revisión posterior de Software no garantiza una instantánea ni una copia de archivos personales. Comprueba las instantáneas en el Centro antes de hacer cambios y conserva una copia externa. Para recuperar un elemento necesitarás el paquete o componente original y su origen de confianza. Volver a otra versión del Centro no reinstala lo retirado.
