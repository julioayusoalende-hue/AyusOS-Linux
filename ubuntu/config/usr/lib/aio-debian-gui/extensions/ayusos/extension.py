"""Identidad visual de AyusOS para AiO Debian GUI."""

import platform
from pathlib import Path

from aio_core.constants import traducir


class Extension:
    def is_active(self):
        try:
            release = platform.freedesktop_os_release()
        except OSError:
            return False
        return release.get("VARIANT_ID") == "ayusos"

    def app_title(self):
        return "Centro de Control de AyusOS"

    def show_system_in_header(self):
        return False

    def header_logo(self, size):
        from gi.repository import GdkPixbuf, Gtk

        prefix = Path(__file__).resolve().parents[4]
        path = prefix / "share/icons/hicolor/512x512/apps/ayusos.png"
        pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(path), size, size, True)
        image = Gtk.Image.new_from_pixbuf(pixbuf)
        label = traducir("Logotipo de AyusOS Linux")
        image.get_accessible().set_name(label)
        image.set_tooltip_text(label)
        return image
