#!/usr/bin/env python3
"""Contact sheet from the actual packaged vector icons, no mockup substitutes."""
from pathlib import Path
import json
import subprocess
import sys
import tempfile
from PIL import Image, ImageDraw, ImageFont

root=Path(sys.argv[1])
out=Path(sys.argv[2])
out.mkdir(parents=True,exist_ok=True)
data=json.loads((Path(__file__).parent/"glyphs.json").read_text())
bold=ImageFont.truetype("/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",30)
font=ImageFont.truetype("/usr/share/fonts/TTF/DejaVuSans.ttf",15)
for variant,bg,ink in [("AyusOS-Icons","#122322","#d5f7ea"),("AyusOS-Icons-Light","#e7f6f1","#164b3e")]:
    theme=root/variant
    icons=[]
    for category,items in data.items():
        for label,v in items.items():
            icons.append((label,theme/"scalable"/category/(v["names"][0]+".svg")))
    for name in ("ayusos-software","ayusos-bienvenida","ayusos-kernel","ayusos-planificador","ayusos-update"):
        icons.append((name,theme/"128x128/apps"/(name+".png")))
    cols=8; cellw=170; cellh=119
    rows=(len(icons)+cols-1)//cols
    canvas=Image.new("RGB",(cols*cellw+40,rows*cellh+105),bg)
    draw=ImageDraw.Draw(canvas)
    draw.text((24,20),variant.replace("-"," ")+" · colección teal",font=bold,fill=ink)
    draw.text((24,61),"SVG propios · iconos oficiales · fallback Papirus",font=font,fill=ink)
    with tempfile.TemporaryDirectory() as tmp:
        for i,(label,path) in enumerate(icons):
            if path.suffix==".svg":
                target=Path(tmp)/"icon.png"
                subprocess.run(["rsvg-convert","-w","76","-h","76","-o",str(target),str(path)],check=True)
            else:
                target=path
            icon=Image.open(target).convert("RGBA")
            icon.thumbnail((76,76),Image.Resampling.LANCZOS)
            cx=20+(i%cols)*cellw+cellw//2
            y=98+(i//cols)*cellh
            canvas.paste(icon,(cx-icon.width//2,y),icon)
            draw.text((cx,y+86),label.replace("-"," "),font=font,fill=ink,anchor="mt")
    canvas.save(out/(variant+".png"))
