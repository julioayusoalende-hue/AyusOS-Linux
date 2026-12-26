"""Generate an isolated Calamares profile from the tested online configuration."""
from pathlib import Path
import yaml


def configure(base):
    def load(name):
        return yaml.safe_load((base/name).read_text())

    def write(name, data):
        (base/name).write_text(yaml.safe_dump(data, sort_keys=False, allow_unicode=True))

    settings = load('settings.conf')
    show, jobs, finish = settings['sequence']
    pages = show['show']
    pages[pages.index('welcome@online')] = 'welcome'
    pages.remove('packagechooser@desktop')
    pages.remove('netinstall')
    steps = jobs['exec']
    for name in ('shellprocess@ayusos_preflight','zfs','chwd','packages@online',
                 'gucc@zfshostid','gucc@enable_ufw','shellprocess@greetd'):
        steps.remove(name)
    steps[steps.index('pacstrap')] = 'ayusosoffline'
    required = ['partition','mount','ayusosstorage','shellprocess@initialize_pacman',
                'shellprocess@before-online','ayusosoffline','users','ayusosassets',
                'bootloader','ayusosbranding','umount']
    if sorted(required,key=steps.index) != required:
        raise ValueError('Secuencia de instalación incompatible.')
    steps.insert(0,"shellprocess@offline_check")
    settings["instances"].append(dict(module="shellprocess",id="offline_check",config="shellprocess_offline_check.conf"))
    write("modules/shellprocess_offline_check.conf", dict(dontChroot=True, timeout=600,
        i18n={"name":"AyusOS · Verificar la ISO antes de particionar"},
        script=[{"command":"python3 /usr/lib/calamares/modules/ayusosoffline/main.py","verbose":True}]))
    settings['instances'] = [i for i in settings['instances']
                             if i['module']+'@'+i['id'] in pages + steps]
    locale = load("modules/locale.conf")
    locale.pop("geoip", None)
    write("modules/locale.conf", locale)
    welcome = load('modules/welcome.conf')
    welcome.pop('geoip',None)
    for field in ('check','required'):
        req = welcome['requirements'][field]
        if 'internet' in req or 'storage' not in req:
            raise ValueError('Requisitos del modo local incompatibles.')
    write('modules/welcome.conf',welcome)
    loaders = load('modules/packagechooser_bootloader.conf')
    loaders['default'] = 'grub'
    loaders['items'] = [i for i in loaders['items'] if i['id']=='grub']
    if len(loaders['items']) != 1:
        raise ValueError('GRUB no disponible.')
    loaders['items'][0]['screenshot'] = '/usr/share/ayusos/arranque.png'
    write('modules/packagechooser_bootloader.conf',loaders)
    part = load('modules/partition.conf')
    for section in [part] + part['bootloaderOverrides']:
        section['availableFileSystemTypes'] = ['btrfs','ext4']
    write('modules/partition.conf',part)
    init = load('modules/shellprocess_initialize_pacman.conf')
    init['script'] = [s for s in init['script'] if isinstance(s,str) and
                      s.startswith(('mkdir -p ','cp '))]
    if not any('/gnupg' in s for s in init['script']):
        raise ValueError('Falta el llavero local.')
    init['i18n'] = {'name':'AyusOS · Preparar las claves de la ISO'}
    write('modules/shellprocess_initialize_pacman.conf',init)
    before = load('modules/shellprocess-before-online.conf')
    before['script'] = [s for s in before['script'] if s['command'].startswith(
        ('cp ', "grep -Fxq 'Include = /etc/pacman.d/ayusos-testing.conf'", 'mkdir -p ${ROOT}/usr/share/pacman/keyrings ', "grep -Fxq 'Include = /etc/pacman.d/ayusos.conf'"))]
    if not any('ayusos.gpg' in s['command'] for s in before['script']):
        raise ValueError('Falta el llavero de AyusOS en el destino.')
    before['i18n'] = {'name':'AyusOS · Preparar el sistema sin conexión'}
    write('modules/shellprocess-before-online.conf',before)
    write('settings.conf',settings)


if __name__ == '__main__':
    configure(Path('/etc/calamares'))
