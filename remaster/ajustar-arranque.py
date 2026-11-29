#!/usr/bin/env python3
"""Adapta el menú de arranque de Debian Live a AyusOS."""

import re
import sys
from pathlib import Path

PARAMETERS = (
    "locales=es_ES.UTF-8 "
    "keyboard-layouts=es "
    "timezone=Europe/Madrid "
    "hostname=ayusos"
)
RECOVERY_PARAMETER = b"ayusos-recovery"


def _recovery_command(line: bytes) -> bytes:
    ending = b"\r\n" if line.endswith(b"\r\n") else b"\n" if line.endswith(b"\n") else b""
    body = line[:-len(ending)] if ending else line
    # Mostrar los mensajes de arranque al diagnosticar problemas.
    body = re.sub(rb"[ \t]+(?:quiet|splash)(?=[ \t]|$)", b"", body)
    if RECOVERY_PARAMETER not in body.split():
        body += b" " + RECOVERY_PARAMETER
    return body + ending


def add_grub_recovery(text: bytes) -> bytes:
    """Clona la entrada Live normal y añade el parámetro de recuperación."""
    if b'"AyusOS Recovery"' in text or b"'AyusOS Recovery'" in text:
        return text
    pattern = re.compile(
        rb'(?ms)^menuentry [^\n]*AyusOS Linux \(Live\)[^\n]*\n.*?^\}[^\n]*(?:\n|$)'
    )
    match = pattern.search(text)
    if match is None:
        return text
    block = match.group(0)
    block = re.sub(
        rb'(?m)^menuentry [^\n]*$',
        b'menuentry "AyusOS Recovery" --hotkey=r {',
        block,
        count=1,
    )
    block = re.sub(
        rb'(?m)^(\s*linux\s+[^\n]*)$',
        lambda found: _recovery_command(found.group(1)),
        block,
        count=1,
    )
    separator = b"" if block.endswith(b"\n") else b"\n"
    return text[:match.end()] + separator + block + text[match.end():]


def add_isolinux_recovery(text: bytes) -> bytes:
    """Añade una entrada Recovery a live.cfg sin cambiar la entrada por defecto."""
    if re.search(rb'(?m)^label\s+ayusos-recovery\s*$', text):
        return text
    pattern = re.compile(rb'(?ms)^label\s+live-amd64\s*\n.*?(?=^label\s+|\Z)')
    match = pattern.search(text)
    if match is None:
        return text
    block = match.group(0)
    block = re.sub(
        rb'(?m)^label\s+live-amd64\s*$',
        b"label ayusos-recovery",
        block,
        count=1,
    )
    block = re.sub(
        rb'(?m)^(\s*menu label\s+).*$',
        rb'\1AyusOS ^Recovery',
        block,
        count=1,
    )
    block = re.sub(rb'(?m)^\s*menu default\s*\n', b"", block, count=1)
    block = re.sub(
        rb'(?m)^(\s*append\s+[^\n]*)$',
        lambda found: _recovery_command(found.group(1)),
        block,
        count=1,
    )
    separator = b"" if block.endswith(b"\n") else b"\n"
    return text[:match.end()] + separator + block + text[match.end():]


def adjust(filename: str) -> None:
    path = Path(filename)
    original = path.read_bytes()
    lines = original.splitlines(keepends=True)
    is_grub = "grub" in path.parts
    is_isolinux = "isolinux" in path.parts
    result: list[bytes] = []
    skip_debian_installer = False

    for line in lines:
        stripped = line.lstrip()
        if path.name == "grub.cfg" and stripped.startswith(b"# Installer (if any)"):
            skip_debian_installer = True
        if skip_debian_installer:
            if stripped.startswith(b"submenu 'Utilities"):
                skip_debian_installer = False
            else:
                continue
        is_grub_live = is_grub and re.match(rb"linux\s", stripped) and b"/live/" in line
        is_isolinux_live = is_isolinux and stripped.startswith(b"append ") and b"boot=live" in line
        if (is_grub_live or is_isolinux_live) and b"locales=es_ES.UTF-8" not in line:
            ending = b"\r\n" if line.endswith(b"\r\n") else b"\n" if line.endswith(b"\n") else b""
            body = line[: -len(ending)] if ending else line
            line = body + b" " + PARAMETERS.encode("ascii") + ending

        if path.name == "grub.cfg":
            line = line.replace(
                b"Live system (amd64 fail-safe mode)",
                b"AyusOS Linux (Live, modo seguro)",
            ).replace(b"Live system (amd64)", b"AyusOS Linux (Live)")
        elif path.name == "live.cfg":
            line = line.replace(
                b"Live system (amd64 fail-safe mode)",
                b"AyusOS Linux (Live, modo seguro)",
            ).replace(b"^Live system (amd64)", b"^AyusOS Linux (Live)")
        elif path.name == "menu.cfg":
            # AyusOS instala desde Calamares dentro de la sesión Live.
            if stripped.split() == [b"include", b"install.cfg"]:
                continue
            if stripped.startswith(b"menu title Boot menu"):
                line = b"menu title AyusOS Linux\n"
        elif path.name == "theme.txt":
            line = line.replace(
                b'title-text: "Live Boot Menu with GRUB"',
                b'title-text: "AyusOS Linux"',
            )

        result.append(line)

    content = b"".join(result)
    if path.name == "grub.cfg":
        content = add_grub_recovery(content)
    elif path.name == "live.cfg":
        content = add_isolinux_recovery(content)
    if content != original:
        path.write_bytes(content)
        print(f"Arranque ajustado: {path}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit("Uso: ajustar-arranque.py ARCHIVO [ARCHIVO ...]")
    for filename in sys.argv[1:]:
        adjust(filename)
