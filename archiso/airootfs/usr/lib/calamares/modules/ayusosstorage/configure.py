"""Make the storage requirement mandatory even after installer updates."""
import sys
from pathlib import Path

import yaml

DISK_GIB = 24.0


def configure(directory, verify=False):
    for name in ("welcome_online.conf", "welcome.conf"):
        path = directory / name
        config = yaml.safe_load(path.read_text())
        req = config["requirements"]
        for key in ("check", "required"):
            if not isinstance(req[key], list):
                raise ValueError(f"{path}: requirements.{key}")
            if "storage" not in req[key]:
                if verify:
                    raise ValueError(f"{path}: missing storage in {key}")
                req[key].append("storage")
        if verify:
            if req["requiredStorage"] < DISK_GIB:
                raise ValueError(f"{path}: requiredStorage")
        else:
            req["requiredStorage"] = max(DISK_GIB, req["requiredStorage"])
            path.write_text(yaml.safe_dump(config, sort_keys=False, allow_unicode=True))


if __name__ == "__main__":
    configure(Path("/etc/calamares/modules"), verify="--verify" in sys.argv)
