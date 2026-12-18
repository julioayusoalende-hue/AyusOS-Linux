"""Run inside the ISO root with python3 -B - or supply the module path."""
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch

sys.path.insert(0, sys.argv[1] if len(sys.argv) > 1 else "/usr/lib/calamares/modules/ayusosstorage")
import configure
import main
import yaml

with TemporaryDirectory() as tmp:
    directory = Path(tmp)
    for name in ("welcome_online.conf", "welcome.conf"):
        (directory / name).write_text("""requirements:
  requiredStorage: 8.0
  check: [ram, internet, storage]
  required: [ram, internet]
""")
    configure.configure(directory)
    configure.configure(directory)
    configure.configure(directory, verify=True)
    for path in directory.iterdir():
        req = yaml.safe_load(path.read_text())["requirements"]
        assert req["requiredStorage"] == 24
        assert req["required"] == req["check"] == ["ram", "internet", "storage"]

cal = Mock()
cal.globalstorage.value.return_value = "/tmp/calamares-root"
with patch.dict(sys.modules, libcalamares=cal), patch("os.path.ismount") as mounted, patch("os.statvfs") as stats:
    mounted.return_value = False
    assert main.run() and not stats.called
    mounted.return_value = True
    stats.return_value.f_frsize = 4096
    minimum = 16 * 1024**3 // 4096
    for blocks in (minimum // 4, minimum - 1, minimum, 36 * 1024**3 // 4096):
        stats.return_value.f_bavail = blocks
        assert (main.run() is None) == (blocks >= minimum)
print("AyusOS storage checks OK")
