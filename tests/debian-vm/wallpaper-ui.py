#!/usr/bin/env python3
"""Exercise the actual GNOME Settings appearance selection over AT-SPI."""
import subprocess,time,gi
gi.require_version("Atspi","2.0")
from gi.repository import Atspi
Atspi.init()
pairs={
"Blasón de Ayuso":"blason-ayuso",
"El templario de Ayuso":"templario",
"Madrid · Gran Vía":"madrid-gran-via",
"Pulso de Terminal":"pulso-de-terminal",
"Teide de Obsidiana":"teide-de-obsidiana"}
def tree():
    nodes=[]
    def visit(a,parents=()):
        if a is None or len(nodes)>5000:return
        try:
            name=a.get_name() or ""
            try: desc=a.get_description() or ""
            except Exception: desc=""
            nodes.append((a,name,desc,parents))
            for i in range(a.get_child_count()):visit(a.get_child_at_index(i),parents+(a,))
        except Exception:pass
    visit(Atspi.get_desktop(0))
    return nodes
def get_setting(key):
    return subprocess.check_output(["gsettings","get","org.gnome.desktop.background",key],text=True).strip().strip("'")
def click(node,parents):
    for a in (node,*reversed(parents[-3:])):
        try:
            n=a.get_n_actions()
            for i in range(n):
                action=(a.get_action_name(i) or "").lower()
                if action in ("click","activate","press","select") and a.do_action(i):
                    print("ACTION",action,a.get_name(),flush=True)
                    return True
        except Exception:pass
        try:
            # GTK flow boxes may expose selection instead of a click.
            comp=a.get_component_iface()
            ext=comp.get_extents(Atspi.CoordType.SCREEN)
            if ext.width>10 and ext.height>10 and ext.x>=0 and ext.y>=0:
                Atspi.generate_mouse_event(ext.x+ext.width//2,ext.y+ext.height//2,"b1c")
                return True
        except Exception:pass
    return False
for i in range(25):
    nodes=tree()
    text="\n".join(f"{n} | {d}" for _,n,d,_ in nodes)
    print("GNOME_ATSPI_NAMES",text[:20000],flush=True)
    matches={name:[x for x in nodes if name.casefold() in (x[1]+" "+x[2]).casefold()] for name in pairs}
    if all(matches.values()):break
    time.sleep(2)
else:raise RuntimeError("GNOME appearance did not expose all five wallpaper titles")
print("ACTUAL_GNOME_APPEARANCE_FIVE_PAIRS_VISIBLE",flush=True)
# Select one of the new entries via actual Settings UI; verify both schema URIs.
name="Blasón de Ayuso"
for a,n,d,parents in matches[name]:
    if click(a,parents):break
else:raise RuntimeError("No accessible wallpaper action")
slug=pairs[name];prefix="file:///usr/share/backgrounds/ayusos/rolling-"+slug
for i in range(12):
    l=get_setting("picture-uri");dark=get_setting("picture-uri-dark")
    print("CURRENT_URIS",l,dark,flush=True)
    if l==prefix+"-claro.jpg" and dark==prefix+"-oscuro.jpg":break
    time.sleep(1)
else:raise RuntimeError("Actual GNOME selection did not set both light and dark wallpapers")
print("GNOME_ACTUAL_SELECTION_BOTH_THEME_URIS_PASS",flush=True)
