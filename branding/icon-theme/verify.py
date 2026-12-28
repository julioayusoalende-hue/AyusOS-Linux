#!/usr/bin/env python3
import configparser
import hashlib
import json
import os
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

root=Path(sys.argv[1])
source=Path(__file__).resolve().parent
glyphs=json.loads((source/"glyphs.json").read_text())
brand=source.parent.parent/"archiso/airootfs/usr/local/share/icons/AyusOS/128x128/apps"
names=sum(len(d["names"]) for entries in glyphs.values() for d in entries.values())
owned={x for category in glyphs.values() for d in category.values() for x in d["names"]}
assert not {x for x in owned if x.startswith(("preferences-", "applications-"))}, "Generic category names must be inherited, not aliased to an app"
defaults=(source.parent.parent/"archiso/airootfs/usr/local/share/ayusos/default-apps.list").read_text().splitlines()
coverage=json.loads((source/"default-coverage.json").read_text())
assert set(defaults) | {"firefox"} == set(coverage), (defaults,coverage)
for package, aliases in coverage.items():
    assert aliases or package=="libreoffice-still-es", package
    assert set(aliases) <= owned, package
print("DEFAULT_APP_ICON_COVERAGE_PASS",len(defaults)+1,"packages including Firefox")
themes=["AyusOS-Icons","AyusOS-Icons-Light"]
for theme in themes:
    base=root/theme
    parser=configparser.ConfigParser(interpolation=None)
    parser.read(base/"index.theme")
    section=parser["Icon Theme"]
    assert "Papirus" in section["Inherits"].split(",")
    for d in section["Directories"].split(","):
        assert d in parser and (base/d).is_dir()
    for context, entries in glyphs.items():
        for data in entries.values():
            assert data["names"]
            canonical=base/"scalable"/context/(data["names"][0]+".svg")
            assert canonical.is_file()
            content=ET.parse(canonical).getroot()
            assert content.attrib["viewBox"]=="0 0 64 64"
            for alias in data["names"]:
                f=base/"scalable"/context/(alias+".svg")
                assert f.resolve()==canonical.resolve() and f.is_file()
    for file in brand.glob("*.png"):
        if file.stem in {"ayusos-software", "cachyos-pi"}:
            assert not (base/"128x128/apps"/file.name).exists()
            assert (base/"scalable/apps"/(file.stem+".svg")).is_file()
        else:
            assert (base/"128x128/apps"/file.name).read_bytes()==file.read_bytes()
    for f in base.rglob("*"):
        if f.is_symlink():
            assert not os.path.isabs(os.readlink(f)) and f.resolve().is_file() and base.resolve() in f.resolve().parents
        if f.suffix==".svg" and f.is_file():
            assert not any(e.tag.rsplit("}",1)[-1] in {"script","foreignObject","image"} for e in ET.parse(f).iter())
    print(theme, names, "named original icons; brand assets byte-identical")
print("ICON_THEME_STRUCTURE_PASS")
