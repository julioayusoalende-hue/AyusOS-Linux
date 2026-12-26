"""Audit presentation fields, leaving identifiers, licenses and credits intact."""
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

root = Path(sys.argv[1] if len(sys.argv) > 1 else '/')
share = root / 'usr/share'
def check(value):
    if re.search(r'cachy(os|[- ]update)', value, re.I):
        raise ValueError(value)

for name in ['cachyos-hello', 'cachyos-pi', 'org.cachyos.KernelManager',
             'org.cachyos.scx-manager', 'arch-update', 'arch-update-tray',
             '/etc/xdg/autostart/arch-update-tray']:
    path = (root / name[1:] if name.startswith('/') else share / 'applications' / name)
    for line in Path(str(path) + '.desktop').read_text().splitlines():
        if re.match(r'^(Name|Comment|GenericName|Keywords|Icon)(\[.*\])?=', line):
            check(line)
for alias in ['arch-update', 'arch-update-tray']:
    desktop = (share / 'applications' / (alias + '.desktop')).read_text().splitlines()
    assert 'NoDisplay=true' in desktop
    assert any(line.startswith('Name=AyusOS Software') for line in desktop)
assert 'Exec=/usr/bin/cachyos-pi --updates' in (share / 'applications/arch-update.desktop').read_text()
assert 'Exec=/usr/bin/ayusos-software-tray' in (root / 'etc/xdg/autostart/arch-update-tray.desktop').read_text()
for policy in ['KernelManager.pkexec', 'cachyos-pi']:
    xml = ET.parse(share / f'polkit-1/actions/org.cachyos.{policy}.policy')
    assert xml.findtext('vendor') == 'AyusOS'
    for field in xml.iter():
        if field.tag in ['description','message','vendor_url','icon_name']:
            check(field.text)
app = ET.parse(share / 'metainfo/org.cachyos.cachyos-pi.metainfo.xml')
assert app.findtext('name') == 'AyusOS Software'
for node in app.getroot():
    if node.tag in ['name','summary','description','url']:
        check(''.join(node.itertext()))
with tempfile.TemporaryDirectory() as temp:
    theme = Path(temp) / 'usr/share/plasma/look-and-feel/org.cachyos.desktop'
    theme.mkdir(parents=True)
    metadata = theme / 'metadata.json'
    original = {'Name':'CachyOS','Name[es]':'CachyOS','Id':'org.cachyos.desktop',
                'Authors':[{'Name':'CachyOS Team'}]}
    metadata.write_text(json.dumps({'KPlugin':original}))
    for _ in range(2):
        subprocess.run([sys.executable, root / 'usr/lib/ayusos/plasma-labels', temp], check=True)
    plugin = json.loads(metadata.read_text())['KPlugin']
    assert plugin['Name'] == plugin['Name[es]'] == 'AyusOS Classic'
    assert all(plugin[k] == original[k] for k in ('Id','Authors'))
for name in ['cachyos-branding','os-release','lsb-release']:
    assert (root / f'etc/pacman.d/hooks/{name}.hook').readlink() == Path('/dev/null')
assert 'Exec=/usr/local/bin/ayusos-app bienvenida' in (root / 'etc/skel/.config/autostart/cachyos-hello.desktop').read_text()

audit = root / 'usr/lib/ayusos/audit-branding'
subprocess.run([audit, root], check=True)
with tempfile.TemporaryDirectory() as temp:
    sandbox = Path(temp)
    (sandbox / 'usr').mkdir()
    (sandbox / 'usr/share').symlink_to(share.resolve())
    (sandbox / 'etc').symlink_to((root / 'etc').resolve())
    override = sandbox / 'usr/local/share/applications/cachyos-hello.desktop'
    override.parent.mkdir(parents=True)
    override.write_text('[Desktop Entry]\nName=AyusOS\nName[es]=CachyOS\n')
    result = subprocess.run([audit, sandbox], capture_output=True, text=True)
    if result.returncode != 1 or str(override) not in result.stderr:
        raise RuntimeError('No se detectó la regresión del lanzador en español')
