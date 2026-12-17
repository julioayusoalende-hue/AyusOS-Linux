# AyusOS Control Center 0.3.0

Versión de desarrollo para Plasma 6 en AyusOS Rolling x86_64. Reúne doce accesos de aplicaciones, sistema y escritorio. Pulsa Ctrl+F para buscar sin distinguir tildes. Si solo queda un resultado disponible, pulsa Intro para abrirlo. Si falta el monitor de Plasma, se usa btop en Ghostty. El botón «Actualizar datos» relee la información local. El estado del repositorio refleja la lista de pacman-conf, sin comprobar la conexión ni las firmas.

## Probar el paquete local

Desde la carpeta de entrega, verifica los archivos y usa pacman para instalar el paquete de prueba sin firmar.

```sh
sha256sum -c SHA256SUMS
sudo pacman -U ./ayusos-control-center-0.3.0-1-x86_64.pkg.tar.zst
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

## Validación de 0.3.0

- 10 pruebas unitarias de instantáneas, 6 de repositorios y autoprueba de interfaz.
- AyusOS Rolling 1.5 live en QEMU/KVM sin red. Pacman comprobó 22 entradas sin alteraciones. El módulo detectó la raíz overlay y desactivó las operaciones.
- Disco virtual Btrfs independiente de 2 GiB. Prueba en chroot con Snapper 0.13.2. Se recuperó la versión inicial de un archivo tras cambiar su contenido. Se conservaron la versión activa y una copia de solo lectura. Se repitió la creación y extracción con el asistente instalado.
- La interfaz gráfica listó los puntos reales con Polkit, creó la instantánea 3 y la mostró tras actualizar. La extracción se verificó desde el asistente por terminal.
- No se ha probado la restauración de una instalación completa con reinicio mediante Limine. Paquete de desarrollo sin firmar.
