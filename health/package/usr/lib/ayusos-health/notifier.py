#!/usr/bin/python3
"""Read only the sanitized health report and open the existing AiO GUI."""
# SPDX-License-Identifier: GPL-3.0-or-later
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import time

APP_ID = "org.ayusos.PostUpdateHealth"
NOTICE = "ayusos-post-update-health"
REPORT = Path("/var/lib/ayusos-health/result.json")
PENDING = Path("/var/lib/ayusos-health/pending.json")
LABELS = {
    "health_check_unavailable": "comprobación posterior incompleta",
    "services_check_unavailable": "comprobación de servicios incompleta",
    "dpkg": "paquetes pendientes de configurar",
    "dependencies": "dependencias de software",
    "new_services": "servicios que han fallado después de actualizar",
    "space_root": "espacio libre del sistema",
    "space_var": "espacio libre de datos del sistema",
    "space_boot": "espacio libre de arranque",
    "libreoffice": "inicio de LibreOffice",
    "dpkg_check_unavailable": "comprobación de paquetes incompleta",
    "dependency_check_unavailable": "comprobación de dependencias incompleta",
    "space_check_unavailable": "comprobación de espacio incompleta",
    "libreoffice_check_unavailable": "comprobación de LibreOffice incompleta",
}

def installed_session():
    try:
        # The units are bound to the graphical session; D-Bus activation is
        # also guarded when there is no graphical display.
        return (os.geteuid() != 0
                and Path("/etc/ayusos-release").is_file()
                and not Path("/run/live/medium").exists()
                and "boot=live" not in Path("/proc/cmdline").read_text().split()
                and bool(os.environ.get("WAYLAND_DISPLAY") or os.environ.get("DISPLAY")))
    except OSError:
        return False

def report(path=REPORT):
    try:
        if path == REPORT and PENDING.exists():
            return None
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as stream:
            st = os.fstat(stream.fileno())
            if (not stat.S_ISREG(st.st_mode) or st.st_uid != 0
                    or st.st_mode & 0o022 or st.st_size > 8192):
                return None
            raw = stream.read(8193)
        if len(raw) > 8192:
            return None
        value = json.loads(raw)
        if (not isinstance(value, dict) or set(value) != {"schema", "checked", "fingerprint", "issues", "snapshot"}
                or value["schema"] != 1
                or type(value["checked"]) is not int
                or value["checked"] <= 0 or value["checked"] > time.time() + 3600
                or not isinstance(value["fingerprint"], str)
                or re.fullmatch(r"[a-f0-9]{64}", value["fingerprint"]) is None
                or not isinstance(value["issues"], list) or len(value["issues"]) > len(LABELS)
                or not all(isinstance(code, str) and code in LABELS for code in value["issues"])
                or len(set(value["issues"])) != len(value["issues"])
                or value["snapshot"] != "unverified"):
            return None
        return value
    except (OSError, ValueError, TypeError):
        return None

def state_path():
    return Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "ayusos/post-update-health.json"

def seen(path):
    try:
        with path.open("rb") as stream:
            value = json.loads(stream.read(2048))
        return value.get("fingerprint") if isinstance(value, dict) else None
    except (OSError, ValueError):
        return None

def save(path, fingerprint):
    try:
        path.parent.mkdir(parents=True, mode=0o700, exist_ok=True)
        fd, name = tempfile.mkstemp(prefix=".health-", dir=path.parent)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as stream:
                json.dump({"fingerprint": fingerprint}, stream)
            os.replace(name, path)
        finally:
            Path(name).unlink(missing_ok=True)
    except OSError:
        pass

def body(value):
    return ("Revisa: " + "; ".join(LABELS[code] for code in value["issues"])
            + ". Abre AiO Debian GUI → Inicio → Información del sistema → Salud del sistema. "
              "Comprueba las instantáneas en Backup antes de restaurar. No se ha aplicado ninguna reparación.")

def main():
    if not installed_session():
        return 0
    import gi
    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib

    class HealthNotifier(Gio.Application):
        def __init__(self):
            super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.FLAGS_NONE)
            self.set_inactivity_timeout(1000)

        def do_startup(self):
            Gio.Application.do_startup(self)
            for name, callback in (("open", self.open_gui), ("later", self.later)):
                action = Gio.SimpleAction.new(name, GLib.VariantType.new("s"))
                action.connect("activate", callback)
                self.add_action(action)

        def do_activate(self):
            value = report()
            if value is None:
                return
            path = state_path()
            if not value["issues"]:
                self.withdraw_notification(NOTICE)
                path.unlink(missing_ok=True)
                return
            if seen(path) == value["fingerprint"]:
                return
            notice = Gio.Notification.new("AyusOS: revisión tras actualizar")
            notice.set_body(body(value))
            notice.set_icon(Gio.ThemedIcon.new("ayusos-control-center"))
            notice.set_priority(Gio.NotificationPriority.NORMAL)
            target = GLib.Variant("s", value["fingerprint"])
            open_action = Gio.Action.print_detailed_name("app.open", target)
            notice.add_button("Abrir AiO Debian GUI", open_action)
            notice.add_button("Más tarde", Gio.Action.print_detailed_name("app.later", target))
            notice.set_default_action(open_action)
            self.send_notification(NOTICE, notice)
            save(path, value["fingerprint"])

        def open_gui(self, _action, parameter):
            value = report()
            if not value or value["fingerprint"] != parameter.get_string() or not value["issues"]:
                self.do_activate()
                return
            try:
                # The existing GUI owns all authorization/confirmation and
                # repair/recovery flows. This action never invokes a helper.
                subprocess.Popen(["/usr/bin/aio-debian-gui"], start_new_session=True)
            except OSError:
                return
            self.withdraw_notification(NOTICE)

        def later(self, _action, parameter):
            value = report()
            if value and value["fingerprint"] == parameter.get_string():
                save(state_path(), value["fingerprint"])
                self.withdraw_notification(NOTICE)

    return HealthNotifier().run(sys.argv)

if __name__ == "__main__":
    raise SystemExit(main())
