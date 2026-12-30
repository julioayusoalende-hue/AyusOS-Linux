# Autoprotección tras actualizar (candidata Debian)

Paquete independiente de diagnóstico de solo lectura. No sustituye el gancho
Timeshift ni su bloqueo previo. Tras los cambios de APT, espera a poder
adquirir los bloqueos POSIX reales de APT/dpkg y comprueba dpkg, dependencias
locales, espacio disponible y servicios que no estaban fallidos al principio
de la transacción. No compara servicios entre arranques distintos. Si cambia
algún paquete relacionado con LibreOffice, prueba Writer/Calc con documentos
sintéticos bajo un usuario dinámico, sin acceso al hogar ni red. No confunde
una prueba incompleta con una comprobación correcta.

Las comprobaciones no bloquean la actualización ante un error del diagnóstico.
Un temporizador sin daemon permanente retoma el estado pendiente tras
contención/reinicio; un resultado obsoleto no se ofrece mientras existe un
nuevo trabajo pendiente. La notificación GNOME ofrece abrir AiO Debian GUI
y explica cómo acceder a Salud del sistema y a las instantáneas de Backup.
No afirma que exista una instantánea específica si no ha podido verificarla.
Nunca repara, reinicia servicios, reinicia el sistema ni restaura una copia
automáticamente. Un error de comprobación se distingue de una incidencia.
Las notificaciones respetan la configuración de GNOME.

El paquete se integra en la edición AyusOS Debian exclusivamente tras la
validación de la candidata, sin modificar otros sistemas. Los nuevos hooks
se leen desde la siguiente transacción APT; los servicios de sesión
preconfigurados se activan al volver a iniciar sesión.

## Pruebas

- `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s health/tests -v`.
- `health/build-deb.sh` (compilación sin instalación local).
- `health/tests/native-apt-lab.sh`: APT/dpkg de Debian 13 real con paquetes
  sintéticos y raíz/usuario/procesos separados por namespaces; requiere
  `health/dist/native/python3-apt.deb` verificado con el índice Debian firmado.
- `health/tests/installed-gnome-lab.sh candidate.deb`: solamente en la
  máquina virtual desechable del laboratorio, usuario ayuslab, AyusOS 2.0.1
  Btrfs y GNOME, con un paquete construido localmente sin firmar.
- Flujo de CI de rama exclusiva: descarga ISO 2.0.1 exacta por SHA-256,
  instalación real Calamares y pruebas de sesión; sin liberar versiones,
  firmar repositorios ni publicar actualizaciones.
