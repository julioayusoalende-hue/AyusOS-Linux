# AyusOS Icons

Tema original de AyusOS Linux basado en la **herencia** de Papirus, no en modificar sus archivos. Dos variantes, oscura y clara, un lenguaje visual teal, carpetas con pictogramas legibles y aplicaciones de uso diario. Las aplicaciones propias conservan sus activos originales, salvo AyusOS Software, cuya bolsa y cubo se adaptan al nuevo tema mediante un diseño vectorial de escala homogénea. El tema legado conserva los originales. Los nuevos SVG se escalan sin perder calidad.

- Cobertura explícita de la selección de aplicaciones predeterminadas de AyusOS: Firefox, Thunderbird, Ghostty, GIMP, Okular, KTorrent, LibreOffice, Discos, htop y btop (la traducción de LibreOffice no incorpora lanzador). Cada una dispone de su iconografía propia.
- Las categorías de Preferencias del sistema y del menú conservan los iconos distintos de Papirus/Breeze; evitamos que los nombres genéricos hagan aparecer el mismo engranaje en todos los módulos de Plasma.
- Las aplicaciones y carpetas reconocidas usan diseños de AyusOS; los iconos que faltan (especialmente indicadores, acciones y alertas) siguen procediendo de Papirus.
- Instala como paquete independiente `ayusos-icons`, sin reemplazar el tema legado AyusOS, Papirus ni la configuración de los usuarios.
- En Plasma: **Preferencias del sistema → Colores y temas → Iconos → AyusOS Icons** o **AyusOS Icons Claro**. Selecciona después el tema anterior si quieres revertir.
- Desde la versión 0.1.1, el contorno de los iconos vectoriales de aplicaciones y dispositivos ocupa aproximadamente el 94,5 % del lienzo, entre los tamaños ópticos del lanzador de Plasma y del Centro de Control. Se prueba el tamaño real dibujado por Qt a siete escalas; los iconos de referencia y las carpetas permanecen intactos. Papirus Teal continúa siendo el tema predeterminado hasta que se apruebe expresamente el nuevo tema.
- Para ampliar la colección, añade un diseño vectorial y sus nombres FreeDesktop/desktop IDs en `glyphs.json`; el generador rechaza colisiones y crea alias internos. Los iconos de origen AyusOS siguen viniendo de sus activos nativos.

```bash
python generate.py /tmp/ayusos-icons
python verify.py /tmp/ayusos-icons
```

Licencia GPL-3.0-or-later, en el marco del repositorio. Papirus conserva su propia licencia y se instala como dependencia; no se redistribuyen ni alteran sus SVG.
