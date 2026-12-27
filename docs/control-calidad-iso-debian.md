# Control de calidad obligatorio de AyusOS Linux Debian

Esta lista es una condición de publicación, no un listado opcional de tareas. Una ISO no pasa a estable solo porque los paquetes existan, el instalador termine o el escritorio arranque.

## Cada candidata

- Verificar la procedencia y las firmas de los repositorios y de los paquetes, la versión, las dependencias (`apt check` / `dpkg --audit`) y el SHA-256 de la imagen final.
- Construir con `remaster/crear-iso-debian-gnome.sh`. El propio remaster aborta antes de empaquetar si el registro global de LibreOffice no coincide con su plantilla oficial, si la suite no arranca como usuario normal, si Writer no produce un PDF válido o si Calc no exporta una hoja de cálculo. No quitar esa comprobación ni convertirla en advertencia.
- Instalar exactamente la imagen candidata en máquinas virtuales nuevas BIOS y UEFI. Iniciar sesión en GNOME, completar la primera apertura de aplicaciones y comprobar la interfaz real, no únicamente la presencia del proceso. Abrir un documento de Writer y una hoja de Calc creados para la prueba. Hacer una comprobación de inicio y tarea básica de las aplicaciones principales (archivos, terminal, navegador, configuración, AiO Debian GUI). Registrar los resultados y capturas pertinentes.
- Probar la actualización de la versión estable anterior en una máquina desechable y comprobar que no se retiran paquetes esenciales ni se sobrescriben datos o configuraciones personales. Las reparaciones específicas requieren una identificación precisa de la configuración afectada, copia previa y pruebas de no modificación de configuraciones distintas.
- Comprobar la recuperación con Timeshift/Btrfs, el arranque posterior a la restauración y la preservación de datos y de otros discos.
- Conservar los registros y huellas de las pruebas asociados al artefacto exacto. Si se reconstruye la imagen, repetir las pruebas correspondientes al nuevo artefacto. Los fallos del entorno de prueba tampoco cuentan como éxitos.

## Publicación

Solo tras el visto bueno de todas las comprobaciones y la autorización del responsable se actualizan las descargas, el canal APT firmado, GitHub, Internet Archive, SourceForge, la web y la wiki. Verificar los bytes y enlaces públicos y mantener las versiones históricas identificadas como tales.

## Lección de la 2.0

Un registro de LibreOffice conservado de una versión anterior era incompatible con el ejecutable actualizado. Comprobar la instalación del paquete no detectaba el problema. Desde 2.0.1, la construcción exige la coincidencia del registro global con la plantilla de la suite y la creación real de documentos; la validación gráfica de la candidata cubre también la primera apertura.

La reparación de una instalación existente **no** debe restablecer todo LibreOffice ni borrar sus perfiles. El paquete identifica únicamente la configuración defectuosa conocida, guarda copia y conserva las configuraciones diferentes. No continuar a ciegas si una versión futura presenta otro fallo.
