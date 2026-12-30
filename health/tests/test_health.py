# SPDX-License-Identifier: GPL-3.0-or-later
import contextlib
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import time
import unittest
from unittest.mock import patch, Mock

BASE = Path(__file__).resolve().parents[1] / "package/usr/lib/ayusos-health"
def module(name, file):
    spec = importlib.util.spec_from_file_location(name, BASE / file)
    obj = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(obj)
    return obj

h = module("health", "health.py")
n = module("notifier", "notifier.py")
o = module("office", "office-smoke.py")
BOOT1 = "11111111-1111-1111-1111-111111111111"
BOOT2 = "22222222-2222-2222-2222-222222222222"
@contextlib.contextmanager
def no_lock(*_):
    yield

class HealthTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.dir = Path(self.temp.name)
        self.pending = self.dir / "pending.json"
        self.result = self.dir / "result.json"
        self.status = self.dir / "status"
        self.status.write_text("")
        for name, value in (("STATE", self.dir), ("PENDING", self.pending), ("RESULT", self.result),
                            ("STATUS", self.status), ("lock", no_lock), ("apt_locks", no_lock)):
            p = patch.object(h, name, value)
            p.start()
            self.addCleanup(p.stop)
        self.boot = patch.object(h, "boot_id", return_value=BOOT1)
        self.boot.start()
        self.addCleanup(self.boot.stop)
        p = patch.object(h, "space_issues", return_value=[])
        p.start(); self.addCleanup(p.stop)
        p = patch.object(h, "package_issues", return_value=[])
        self.pkg = p.start(); self.addCleanup(p.stop)
        p = patch.object(h, "failed_services", return_value=[])
        self.failed = p.start(); self.addCleanup(p.stop)

    def set_office(self, version="1", status="install ok installed"):
        self.status.write_text(
            f"Package: libreoffice-writer\nArchitecture: amd64\nStatus: {status}\nVersion: {version}\n\n"
            f"Package: libreoffice-calc\nArchitecture: amd64\nStatus: {status}\nVersion: {version}\n\n")
    def issues(self):
        return json.loads(self.result.read_text())["issues"]
    def test_clean_transaction(self):
        h.pre()
        h.check()
        self.assertEqual(self.issues(), [])
        self.assertFalse(self.pending.exists())
        self.assertEqual(self.result.stat().st_mode & 0o777, 0o644)
        self.assertEqual(json.loads(self.result.read_text())["snapshot"], "unverified")
    def test_new_failed_not_old(self):
        self.failed.return_value = ["old.service"]
        h.pre()
        self.failed.return_value = ["old.service", "new.service"]
        h.check()
        self.assertEqual(self.issues(), ["new_services"])
        self.assertNotIn("old.service", self.result.read_text())
        self.assertNotIn("new.service", self.result.read_text())
    def test_failed_services_old_only(self):
        self.failed.return_value = ["old.service"]
        h.pre(); h.check()
        self.assertEqual(self.issues(), [])
    def test_incomplete_service_enumeration_is_not_new_failure(self):
        h.pre()
        self.failed.return_value = None
        h.check()
        self.assertEqual(self.issues(), ["services_check_unavailable"])
    def test_reboot_does_not_compare_services(self):
        h.pre()
        with patch.object(h, "boot_id", return_value=BOOT2):
            self.failed.return_value = ["other.service"]
            h.check()
        self.assertEqual(self.issues(), [])
    def test_reboot_then_pre_preserves_office_versions(self):
        self.set_office("1"); h.pre()
        self.set_office("2")
        with patch.object(h, "boot_id", return_value=BOOT2):
            h.pre()
            with patch.object(h, "office_smoke", return_value=None) as smoke:
                h.check()
            smoke.assert_called_once()
    def test_warning_package_and_space_skip_office_if_broken(self):
        self.set_office("1"); h.pre(); self.set_office("2")
        self.pkg.return_value = ["dpkg", "dependencies"]
        with patch.object(h, "space_issues", return_value=["space_root"]), patch.object(h, "office_smoke") as smoke:
            h.check()
        smoke.assert_not_called()
        self.assertEqual(self.issues(), ["dependencies", "dpkg", "space_root"])
    def test_changed_office_real_result(self):
        self.set_office("1"); h.pre(); self.set_office("2")
        with patch.object(h, "office_smoke", return_value="libreoffice") as smoke:
            h.check()
        smoke.assert_called_once()
        self.assertEqual(self.issues(), ["libreoffice"])
    def test_unrelated_update_no_office(self):
        self.set_office("1"); h.pre()
        self.status.write_text(self.status.read_text()+"Package: other\nStatus: install ok installed\nVersion: 2\n")
        with patch.object(h, "office_smoke") as smoke:
            h.check()
        smoke.assert_not_called()
    def test_removed_office_is_not_failure(self):
        self.set_office("1"); h.pre()
        self.status.write_text("")
        with patch.object(h, "office_smoke") as smoke:
            h.check()
        smoke.assert_not_called()
        self.assertEqual(self.issues(), [])
    def test_held_installed_office(self):
        self.set_office("1", "hold ok installed")
        _digest, versions, names = h.status_snapshot()
        self.assertIn("libreoffice-writer", names)
        self.assertEqual(versions["libreoffice-calc:amd64"], "1")
    def test_concurrent_transaction_invalidates_smoke(self):
        self.set_office("1"); h.pre(); self.set_office("2")
        def concurrent():
            h.pre(); self.set_office("3")
            return "libreoffice"
        with patch.object(h, "office_smoke", side_effect=concurrent):
            h.check()
        self.assertTrue(self.pending.exists())
        self.assertFalse(self.result.exists())
        with patch.object(h, "office_smoke", return_value=None):
            h.check()
        self.assertEqual(self.issues(), [])
    def test_direct_dpkg_change_invalidates_smoke(self):
        self.set_office("1"); h.pre(); self.set_office("2")
        def concurrent():
            self.set_office("3")
            return None
        with patch.object(h, "office_smoke", side_effect=concurrent):
            h.check()
        self.assertTrue(self.pending.exists())
        self.assertFalse(self.result.exists())
    def test_corrupt_pending_receives_incomplete_not_green(self):
        self.pending.write_text('{"schema":1}')
        h.check()
        self.assertEqual(self.issues(), ["health_check_unavailable"])
    def test_bounded_retries(self):
        h.pre()
        v=h.read_json(self.pending); v["attempts"]=4; h.write_json(self.pending,v)
        h.check()
        self.assertEqual(self.issues(), ["health_check_unavailable"])
    def test_real_issue_fingerprint_dedup(self):
        self.pkg.return_value=["dependencies"]
        h.pre(); h.check()
        one=h.read_json(self.result)["fingerprint"]
        h.pre(); h.check()
        self.assertEqual(h.read_json(self.result)["fingerprint"],one)
    def test_expired_service_baseline_not_attributed(self):
        h.pre()
        v=h.read_json(self.pending); v["started"]-=h.BASELINE_MAX_AGE+1
        h.write_json(self.pending,v)
        self.failed.return_value=["new.service"]
        h.check()
        self.assertEqual(self.issues(),[])
    def test_office_service_failure_distinguished_from_unavailable(self):
        with patch.object(h,"run",side_effect=[Mock(returncode=1), Mock(returncode=0,stdout="10\n")]):
            self.assertEqual(h.office_smoke(),"libreoffice")
        with patch.object(h,"run",side_effect=[Mock(returncode=1), Mock(returncode=0,stdout="203\n")]):
            self.assertEqual(h.office_smoke(),"libreoffice_check_unavailable")

class NotificationTests(unittest.TestCase):
    def test_body_uses_fixed_labels_no_snapshot_claim(self):
        body=n.body({"issues":["dpkg","libreoffice","new_services"]})
        self.assertIn("Salud del sistema",body)
        self.assertIn("Comprueba las instantáneas",body)
        self.assertIn("No se ha aplicado ninguna reparación",body)
    def test_untrusted_report_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            target=Path(tmp)/"report.json"
            target.write_text(json.dumps({"schema":1,"checked":int(time.time()),"fingerprint":"f"*64,
                                         "issues":["shell"],"snapshot":"unverified"}))
            self.assertIsNone(n.report(target))
            link=Path(tmp)/"link"; link.symlink_to(target)
            self.assertIsNone(n.report(link))
    def test_state_dedup(self):
        with tempfile.TemporaryDirectory() as tmp:
            target=Path(tmp)/"state"
            self.assertIsNone(n.seen(target))
            n.save(target,"a"*64)
            self.assertEqual(n.seen(target),"a"*64)
    def test_office_fails_closed_root(self):
        with patch.object(o.os,"geteuid",return_value=0), patch.object(o,"run") as call:
            self.assertEqual(o.main(),12)
            call.assert_not_called()
    def test_office_not_installed_skips(self):
        with patch.object(o.os,"geteuid",return_value=1000), patch.object(o,"installed",return_value=False):
            self.assertEqual(o.main(),12)

if __name__ == "__main__":
    unittest.main()
