#!/usr/bin/env python3
"""Verify the original Rolling JPEG bytes and GNOME light/dark catalog in the DEB."""
import hashlib
import json
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
from PIL import Image

root=Path(sys.argv[1])
manifest=json.loads(Path(sys.argv[2]).read_text())
data=root/"usr/share/backgrounds/ayusos"
xml=root/"usr/share/gnome-background-properties/ayusos-rolling.xml"
expected={"rolling-"+f["name"]:f for f in manifest["files"]}
assert len(expected)==10
found=set()
for wp in ET.parse(xml).getroot().findall("wallpaper"):
    assert wp.get("deleted")=="false" and wp.findtext("options")=="zoom"
    p=Path(wp.findtext("filename")); q=Path(wp.findtext("filename-dark"))
    assert p.parent==q.parent==Path("/usr/share/backgrounds/ayusos")
    assert p.name.endswith("-claro.jpg") and q.name==p.name.replace("-claro.jpg","-oscuro.jpg")
    for item in (p,q):
        assert item.name not in found
        f=data/item.name
        b=f.read_bytes(); spec=expected[item.name]
        assert len(b)==spec["size"], item
        assert hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()==spec["git_blob"], item
        with Image.open(f) as im:
            assert im.format=="JPEG"
            print(item.name,im.size,hashlib.sha256(b).hexdigest())
            im.verify()
        found.add(item.name)
assert found==set(expected),found
assert set(x.name for x in data.glob("rolling-*.jpg"))==found
# No appearance preference, autostart, or user profile is added by this asset update.
print("FIVE_WALLPAPER_PAIRS_ORIGINAL_BYTES_PASS")
