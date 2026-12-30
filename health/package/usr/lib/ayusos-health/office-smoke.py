#!/usr/bin/python3
"""Unprivileged isolated LibreOffice conversion of two synthetic documents."""
# SPDX-License-Identifier: GPL-3.0-or-later
import os
from pathlib import Path
import subprocess
import tempfile
import zipfile

def run(root, app, source, output, target, env):
    profile = (root / ("profile-" + app)).as_uri()
    try:
        result = subprocess.run(
            ["/usr/bin/libreoffice", "-env:UserInstallation=" + profile,
             "--headless", "--nologo", "--nodefault", "--norestore",
             "--convert-to", target, "--outdir", str(root), str(source)],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, env=env, timeout=30)
        return result.returncode == 0 and output.is_file() and output.stat().st_size > 0
    except (OSError, subprocess.SubprocessError):
        return False

def installed(package):
    try:
        result = subprocess.run(
            ["/usr/bin/dpkg-query", "-W", "-f=${db:Status-Abbrev}", package],
            capture_output=True, text=True, timeout=5)
        return result.returncode == 0 and result.stdout.startswith("ii")
    except (OSError, subprocess.SubprocessError):
        return False

def main():
    if os.geteuid() == 0:
        return 12
    writer = installed("libreoffice-writer")
    calc = installed("libreoffice-calc")
    if not (writer or calc):
        return 12  # concurrent package change or test not applicable
    try:
        with tempfile.TemporaryDirectory(prefix="ayusos-office-") as name:
            root = Path(name)
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            env = {"PATH": "/usr/bin:/bin", "HOME": str(root), "XDG_RUNTIME_DIR": str(runtime),
                   "XDG_CONFIG_HOME": str(root / "config"), "XDG_CACHE_HOME": str(root / "cache"),
                   "XDG_DATA_HOME": str(root / "data"), "LC_ALL": "C.UTF-8",
                   "SAL_USE_VCLPLUGIN": "svp"}
            if writer:
                source, output = root / "prueba.txt", root / "prueba.pdf"
                source.write_text("AyusOS test\n", encoding="utf-8")
                if not run(root, "writer", source, output, "pdf:writer_pdf_Export", env):
                    return 10
                with output.open("rb") as stream:
                    if stream.read(5) != b"%PDF-":
                        return 10
            if calc:
                source, output = root / "prueba.csv", root / "prueba.xlsx"
                source.write_text("A,B\n1,2\n", encoding="utf-8")
                if not run(root, "calc", source, output, "xlsx:Calc MS Excel 2007 XML", env):
                    return 11
                try:
                    with zipfile.ZipFile(output) as workbook:
                        if "xl/workbook.xml" not in workbook.namelist():
                            return 11
                except (OSError, zipfile.BadZipFile):
                    return 11
    except OSError:
        return 12
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
