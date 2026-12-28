#!/usr/bin/env python3
"""Build a self-contained, original AyusOS icon theme with Papirus fallbacks."""
import argparse
import json
import re
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent.parent
GLYPHS = json.loads((HERE / "glyphs.json").read_text())
BRAND = PROJECT / "archiso/airootfs/usr/local/share/icons/AyusOS/128x128/apps"
PENDING = PROJECT / "branding/packages/ayusos-update-pending.svg"
NS = 'http://www.w3.org/2000/svg'
SAFE = re.compile(r"^[A-Za-z0-9._+-]+$")
STYLES = {
    "AyusOS-Icons": dict(name="AyusOS Icons", inherits="Papirus-Dark,Papirus,breeze-dark,hicolor",
                         bg="#103f3c", rim="#3ca08d", folder="#218c7f", back="#135e58", shine="#65d2be"),
    "AyusOS-Icons-Light": dict(name="AyusOS Icons Claro", inherits="Papirus,Papirus-Light,breeze,hicolor",
                               bg="#154943", rim="#258775", folder="#168779", back="#116b5f", shine="#78cfb8"),
}
CONTEXTS = {"apps": "Applications", "places": "Places", "devices": "Devices"}
# Native PNG assets stay intact in the legacy theme. The new theme renders
# the Software store bag and its historical name with its own coherent vector.
BRAND_VECTOR_OVERRIDES = {"ayusos-software", "cachyos-pi"}

def svg(context, glyph, palette):
    if context == "places":
        base = f'<path d="M7 16h20l5 6h25v28a5 5 0 0 1-5 5H12a5 5 0 0 1-5-5z" fill="{palette["back"]}"/>'
        base += f'<path d="M7 26h50v24a5 5 0 0 1-5 5H12a5 5 0 0 1-5-5z" fill="{palette["folder"]}"/>'
        base += f'<path d="M11 28h42" stroke="{palette["shine"]}" stroke-width="2.5" stroke-linecap="round"/>'
    else:
        base = f'<rect x="4" y="4" width="56" height="56" rx="13" fill="{palette["bg"]}"/>'
        base += f'<rect x="5" y="5" width="54" height="54" rx="12" fill="none" stroke="{palette["rim"]}" stroke-width="1.5"/>'
    artwork = base + glyph
    # Rounded app/device plates match the native 118/128 Control Center and
    # 124/128 Plasma launcher footprints. Folder silhouettes stay unchanged.
    if context != "places":
        artwork = f'<g transform="translate(32 32) scale(1.08) translate(-32 -32)">{artwork}</g>'
    content=f'<svg xmlns="{NS}" width="64" height="64" viewBox="0 0 64 64">{artwork}</svg>\n'
    ET.fromstring(content)
    return content

def index(p):
    dirs = ["128x128/apps", *[f"scalable/{x}" for x in CONTEXTS]]
    body = [
        "[Icon Theme]", f'Name={p["name"]}', "Comment=Iconos propios teal de AyusOS con herencia Papirus",
        f'Inherits={p["inherits"]}', "FollowsColorScheme=true", "Directories="+",".join(dirs),
        "", "[128x128/apps]", "Size=128", "Context=Applications", "Type=Fixed",
    ]
    for key, context in CONTEXTS.items():
        body.extend(["", f"[scalable/{key}]", "Size=64", f"Context={context}", "Type=Scalable",
                     "MinSize=16", "MaxSize=512"])
    return "\n".join(body)+"\n"

def build(output):
    output = Path(output)
    for theme, palette in STYLES.items():
        dst = output / theme
        if dst.exists():
            raise SystemExit(f"Refusing to overwrite an existing output: {dst}")
        dst.mkdir(parents=True)
        (dst/"index.theme").write_text(index(palette))
        brand_dir=dst/"128x128/apps"
        brand_dir.mkdir(parents=True)
        for file in sorted(BRAND.glob("*.png")):
            if file.stem not in BRAND_VECTOR_OVERRIDES:
                shutil.copyfile(file,brand_dir/file.name)
        assert BRAND_VECTOR_OVERRIDES <= {file.stem for file in BRAND.glob("*.png")}
        shutil.copyfile(PENDING,brand_dir/"ayusospending.svg")
        (brand_dir/"ayusos-update-pending.svg").symlink_to("ayusospending.svg")
        seen={p.stem for p in BRAND.glob("*.png")} - BRAND_VECTOR_OVERRIDES | {"ayusospending","ayusos-update-pending"}
        for ctx, glyphs in GLYPHS.items():
            dest=dst/"scalable"/ctx
            dest.mkdir(parents=True)
            for identity, data in glyphs.items():
                aliases=data["names"]
                if not aliases or len(set(aliases)) != len(aliases):
                    raise ValueError(f"Bad aliases: {identity}")
                for name in aliases:
                    if not SAFE.fullmatch(name) or name in seen:
                        raise ValueError(f"Duplicate/unsafe icon name: {name}")
                    seen.add(name)
                main=aliases[0]+".svg"
                (dest/main).write_text(svg(ctx,data["g"],palette))
                for alias in aliases[1:]:
                    (dest/(alias+".svg")).symlink_to(main)

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("output",type=Path)
    build(p.parse_args().output)
