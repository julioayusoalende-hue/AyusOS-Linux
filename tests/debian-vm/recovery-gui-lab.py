#!/usr/bin/env python3
"""Real GTK RecoveryWindow and normal pkexec flow in a disposable Live VM."""
import os
import sys
import time
from pathlib import Path
import gi

gi.require_version("Gtk","3.0")
from gi.repository import Gtk, GLib

assert os.geteuid()!=0 and "boot=live" in Path("/proc/cmdline").read_text().split()
assert "ayusos-recovery" in Path("/proc/cmdline").read_text().split()
sys.path.insert(0,"/usr/lib/aio-debian-gui")
sys.path.insert(0,"/usr/lib/aio-debian-gui/extensions")
from ayusos.recovery import open_recovery

primary,other,snapshot=sys.argv[1:]
parent=Gtk.Window()
operations=[]
parent._iniciar_operacion=lambda _name: operations.append("start") or object()
parent._finalizar_operacion=lambda _token:operations.append("end")
window=open_recovery(parent)
window.present()

def pump_until(predicate,timeout=240):
    until=time.monotonic()+timeout
    while time.monotonic()<until:
        while Gtk.events_pending():Gtk.main_iteration_do(False)
        if predicate():return
        time.sleep(.1)
    raise RuntimeError("Timeout waiting for real GTK recovery operation: "+window.status.get_text())

window.buttons["snapshots"].clicked()
pump_until(lambda:not window.busy)
rows=[tuple(row) for row in window.snapshot_store]
assert {row[4] for row in rows}=={primary,other},rows
assert any(row[0]==snapshot and row[4]==primary for row in rows)
assert any(row[0]==snapshot and row[4]==other for row in rows)
assert not window.buttons["repair"].get_sensitive()
assert not window.buttons["grub"].get_sensitive()
print("REAL_AIO_GUI_TWO_TARGETS_PASS",flush=True)

def select(uuid):
    model=window.snapshot_store
    for row in model:
        if row[0]==snapshot and row[4]==uuid:
            window.snapshot_view.get_selection().select_iter(row.iter)
            return
    raise AssertionError("Missing selected disk")

def confirm(uuid,answer):
    seen=[]
    def respond():
        for dialog in Gtk.Window.list_toplevels():
            if isinstance(dialog,Gtk.MessageDialog) and dialog.get_visible():
                detail=dialog.get_property("secondary-text") or ""
                assert uuid in detail,detail
                seen.append(True)
                dialog.response(answer)
                return GLib.SOURCE_REMOVE
        return GLib.SOURCE_CONTINUE
    source=GLib.timeout_add(500,respond)
    window.restore_button.clicked()
    assert seen,"No confirmation dialog"
    if not seen:GLib.source_remove(source)

select(other)
count=len(operations)
confirm(other,Gtk.ResponseType.NO)
assert not window.busy and len(operations)==count
print("REAL_AIO_GUI_CANCEL_PASS",flush=True)
select(primary)
confirm(primary,Gtk.ResponseType.YES)
pump_until(lambda:not window.busy,timeout=600)
assert "restaurado" in window.status.get_text().lower(),window.status.get_text()
assert len(operations)==count+2,operations
print("REAL_AIO_GUI_PKEXEC_RESTORE_PASS",flush=True)
window.destroy();parent.destroy()
