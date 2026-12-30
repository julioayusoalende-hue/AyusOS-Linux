#!/usr/bin/python3
"""Read-only, deferred health check for the installed AyusOS Debian system."""
# SPDX-License-Identifier: GPL-3.0-or-later
import contextlib
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import time
import uuid

STATE = Path("/var/lib/ayusos-health")
PENDING = STATE / "pending.json"
RESULT = STATE / "result.json"
STATUS = Path("/var/lib/dpkg/status")
APT_LOCKS = (Path("/var/lib/dpkg/lock-frontend"), Path("/var/lib/dpkg/lock"))
ENV = {"PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "LC_ALL": "C"}
BASELINE_MAX_AGE = 72 * 3600
MAX_REPORT_BYTES = 64 * 1024
SPACE_MIN = 1024**3
SPACE_WARN = 4 * 1024**3
UNIT_PATTERN = re.compile(r"^[A-Za-z0-9@_.:\\-]{1,250}\.service$")
OFFICE_RELATED = ("libreoffice", "ure", "uno-libs", "libuno", "libreoffice-style",
                  "libgtk-3", "libglib2.0", "libxml2", "libicu", "libstdc++",
                  "libfontconfig", "libfreetype", "ayusos-release")

class Busy(Exception):
    pass


def installed():
    try:
        return (Path("/etc/ayusos-release").is_file() and Path("/run/systemd/system").is_dir()
                and not Path("/run/live/medium").exists()
                and "boot=live" not in Path("/proc/cmdline").read_text().split())
    except OSError:
        return False


def boot_id():
    return str(uuid.UUID(Path("/proc/sys/kernel/random/boot_id").read_text().strip()))


def run(argv, timeout=15):
    return subprocess.run(argv, env=ENV, stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          text=True, errors="replace", timeout=timeout, check=False)


def read_json(path):
    try:
        with path.open("rb") as stream:
            raw = stream.read(MAX_REPORT_BYTES + 1)
        if len(raw) > MAX_REPORT_BYTES:
            return None
        value = json.loads(raw)
        return value if isinstance(value, dict) else None
    except (OSError, ValueError):
        return None


def write_json(path, value, mode=0o600):
    fd, filename = tempfile.mkstemp(prefix=".health-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            os.fchmod(stream.fileno(), mode)
            json.dump(value, stream, sort_keys=True, ensure_ascii=True)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(filename, path)
        fd = os.open(path.parent, os.O_DIRECTORY | os.O_CLOEXEC)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
    finally:
        Path(filename).unlink(missing_ok=True)


@contextlib.contextmanager
def lock(path):
    fd = os.open(path, os.O_CREAT | os.O_RDWR | os.O_CLOEXEC | os.O_NOFOLLOW, 0o640)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid != 0 or st.st_mode & 0o022:
            raise OSError("Unsafe health/apt lock")
        try:
            fcntl.lockf(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise Busy from exc
        yield
    finally:
        os.close(fd)


@contextlib.contextmanager
def apt_locks():
    # dpkg/APT use POSIX record locks, not flock. Same ordering as APT.
    with contextlib.ExitStack() as stack:
        for path in APT_LOCKS:
            stack.enter_context(lock(path))
        yield


def status_snapshot():
    raw = STATUS.read_bytes()
    # Restrict the input to dpkg's local trusted status database; do not
    # depend on network, package indexes or caller-provided package names.
    versions = {}
    installed_names = set()
    for entry in raw.decode("utf-8", errors="replace").split("\n\n"):
        fields = {}
        for line in entry.splitlines():
            if line and not line.startswith((" ", "\t")) and ": " in line:
                key, value = line.split(": ", 1)
                if key in ("Package", "Architecture", "Status", "Version"):
                    fields[key] = value
        pkg = fields.get("Package", "")
        if fields.get("Status", "").split()[1:] == ["ok", "installed"]:
            installed_names.add(pkg)
            if pkg.startswith(OFFICE_RELATED):
                versions[pkg + ":" + fields.get("Architecture", "")] = fields.get("Version", "")
    return hashlib.sha256(raw).hexdigest(), versions, installed_names


def failed_services():
    try:
        result = run(["/usr/bin/systemctl", "list-units", "--type=service", "--state=failed",
                      "--no-legend", "--no-pager", "--plain"], 8)
        if result.returncode:
            return None
        names = [line.split()[0] for line in result.stdout.splitlines() if line.split()]
        # A failed/partial enumeration is not evidence that a service failed.
        return sorted(set(names)) if len(names) <= 200 and all(UNIT_PATTERN.fullmatch(n) for n in names) else None
    except (OSError, subprocess.SubprocessError):
        return None


def valid_pending(value):
    return (isinstance(value, dict) and value.get("schema") == 1
            and isinstance(value.get("boot"), str) and isinstance(value.get("started"), int)
            and isinstance(value.get("token"), str) and re.fullmatch(r"[a-f0-9]{32}", value["token"]) is not None
            and isinstance(value.get("office"), dict)
            and (value.get("failed") is None or (
                isinstance(value["failed"], list)
                and all(isinstance(n, str) and UNIT_PATTERN.fullmatch(n) for n in value["failed"])))
            and type(value.get("attempts", 0)) is int and value.get("attempts", 0) >= 0)


def pre():
    # APT owns its frontend lock while executing this pre-hook. Never try to
    # take the APT locks here; this is only an observational baseline.
    with lock(STATE / "health.lock"):
        old = read_json(PENDING)
        digest, versions, _names = status_snapshot()
        current_boot = boot_id()
        if (valid_pending(old) and 0 <= time.time() - old["started"] <= BASELINE_MAX_AGE):
            value = old
            if value["boot"] != current_boot:
                # Across boot there is no comparable service baseline; keep
                # Office versions from before the original pending transaction.
                value.update(boot=current_boot, failed=failed_services())
        else:
            value = {"schema": 1, "boot": current_boot, "started": int(time.time()),
                     "failed": failed_services(), "office": versions, "digest": digest}
        # Preserve the first baseline across multiple dpkg invocations, but
        # rotate the token every time. New work invalidates a concurrent check.
        value.update(token=uuid.uuid4().hex, attempts=0)
        write_json(PENDING, value)


def package_issues():
    issues = []
    try:
        audit = run(["/usr/bin/dpkg", "--audit"], 20)
        if audit.returncode or audit.stdout.strip():
            issues.append("dpkg")
    except (OSError, subprocess.SubprocessError):
        issues.append("dpkg_check_unavailable")
    try:
        # This is read-only and memory-only, using the existing local indexes.
        # We already own both APT/dpkg POSIX locks. No apt update/check hooks.
        import apt
        import apt_pkg
        apt_pkg.init_config()
        apt_pkg.config.set("Dir::Cache::pkgcache", "")
        apt_pkg.config.set("Dir::Cache::srcpkgcache", "")
        cache = apt.Cache(memonly=True)
        if cache.broken_count:
            issues.append("dependencies")
    except (ImportError, OSError, RuntimeError, SystemError, ValueError):
        issues.append("dependency_check_unavailable")
    return issues


def space_issues():
    issues = []
    seen = set()
    for place, code in ((Path("/"), "root"), (Path("/var"), "var"), (Path("/boot"), "boot")):
        try:
            device = place.stat().st_dev
            if device in seen:
                continue
            seen.add(device)
            fs = os.statvfs(place)
            available = fs.f_bavail * fs.f_frsize
            fraction = fs.f_bavail / max(1, fs.f_blocks)
            # /boot partitions can legitimately be small; don't impose 1 GiB.
            low = (available < 100 * 1024**2) if code == "boot" else (
                available < SPACE_MIN or (available < SPACE_WARN and fraction < 0.05))
            if low:
                issues.append("space_" + code)
        except OSError:
            issues.append("space_check_unavailable")
    return issues


def observe(pending):
    digest, office, names = status_snapshot()
    issues = package_issues() + space_issues()
    failed = failed_services()
    previous = pending.get("failed")
    new_failed = []
    if (pending.get("boot") == boot_id() and isinstance(previous, list)
            and 0 <= time.time() - pending.get("started", 0) <= BASELINE_MAX_AGE):
        if failed is None:
            issues.append("services_check_unavailable")
        else:
            new_failed = sorted(set(failed) - set(previous))
        if new_failed:
            issues.append("new_services")
    # An uninstalled/removed Office component isn't necessarily an incident.
    previous_office = pending.get("office")
    office_changed = isinstance(previous_office, dict) and previous_office != office
    office_test = office_changed and bool({"libreoffice-writer", "libreoffice-calc"} & names)
    return digest, issues, new_failed, office_test


def office_smoke():
    try:
        result = run(["/usr/bin/systemctl", "start", "--wait",
                      "ayusos-health-office.service"], 100)
        if result.returncode == 0:
            return None
        status = run(["/usr/bin/systemctl", "show", "--property=ExecMainStatus",
                      "--value", "ayusos-health-office.service"], 8)
        if status.returncode == 0 and status.stdout.strip() in ("10", "11"):
            return "libreoffice"
        return "libreoffice_check_unavailable"
    except (OSError, subprocess.SubprocessError):
        return "libreoffice_check_unavailable"


def finish(_pending, _digest, issues, new_failed):
    # No raw dpkg output, package versions, paths or private files are exposed.
    issues = sorted(set(issues))
    fingerprint = hashlib.sha256(json.dumps([issues, new_failed], sort_keys=True).encode()).hexdigest()
    note = {"schema": 1, "checked": int(time.time()), "fingerprint": fingerprint,
            "issues": issues, "snapshot": "unverified"}
    if new_failed:
        print("Servicios recién fallidos:", ", ".join(new_failed))
    write_json(RESULT, note, 0o644)
    PENDING.unlink()


def check():
    # Acquire APT locks before state lock to avoid deadlock with pre-hook.
    with apt_locks(), lock(STATE / "health.lock"):
        pending = read_json(PENDING)
        if not valid_pending(pending):
            # A malformed/interrupted marker is not a successful check.
            finish({}, "", ["health_check_unavailable"], [])
            return
        if pending.get("attempts", 0) >= 4:
            finish(pending, "", ["health_check_unavailable"], [])
            return
        pending["attempts"] = pending.get("attempts", 0) + 1
        write_json(PENDING, pending)
        digest, issues, new_failed, smoke = observe(pending)
        if not smoke or any(x in issues for x in ("dpkg", "dependencies")):
            finish(pending, digest, issues, new_failed)
            return
    # Smoke may take up to 100 s; release APT locks. A new package transaction
    # can proceed. It changes the pending token and invalidates this result.
    office = office_smoke()
    with apt_locks(), lock(STATE / "health.lock"):
        active = read_json(PENDING)
        if not valid_pending(active) or active.get("token") != pending.get("token"):
            return
        latest_digest, issues, new_failed, _ = observe(active)
        if latest_digest != digest:
            return
        if office:
            issues.append(office)
        finish(active, latest_digest, issues, new_failed)


def main():
    if os.geteuid() != 0 or not installed():
        return 0
    if len(sys.argv) != 2 or sys.argv[1] not in ("pre", "check"):
        return 2
    try:
        if sys.argv[1] == "pre":
            pre()
        elif PENDING.is_file():
            check()
    except Busy:
        # Another transaction/check owns a real lock. Timer retries.
        pass
    except (OSError, ValueError, TypeError, KeyError, subprocess.SubprocessError) as exc:
        # This helper must never abort APT or force repairs; leave pending.
        print("Comprobación de salud aplazada:", type(exc).__name__, file=sys.stderr)
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
