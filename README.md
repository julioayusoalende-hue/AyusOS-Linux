# Actualización de AyusOS Linux 1.4 a 1.5

El canal estable con la clave nueva contiene AyusOS 1.5 para instalaciones amd64. La huella de la clave pública es `8AF3 ECD0 1369 A841 8B68 357B AC17 6C36 9ACB E6BE`.

1. Descarga [el llavero 2.0](https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/refs/heads/apt-stable-v2/ayusos-archive-keyring_2.0_all.deb) y [su archivo SHA-256](https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/refs/heads/apt-stable-v2/ayusos-archive-keyring_2.0_all.deb.sha256) en la misma carpeta.
2. Desde esa carpeta, verifica e instala el llavero.

   ```bash
   sha256sum -c ayusos-archive-keyring_2.0_all.deb.sha256 &&
     sudo apt install ./ayusos-archive-keyring_2.0_all.deb &&
     sudo apt update
   ```

   Si APT pregunta si debe sustituir `ayusos.sources`, acepta la versión del paquete para activar el canal nuevo.
3. Abre **Actualizar AyusOS**, comprueba las actualizaciones y acepta la actualización a 1.5.

La actualización instala los paquetes de versión e identidad visual 1.5 y requiere AiO Debian GUI 1.6.8 o posterior. Si Mozc está instalado y quieres retirarlo, hazlo desde el gestor de software.
