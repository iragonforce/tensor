"""Stage 17 read-only restoration admission tests; all profiles are synthetic."""
from __future__ import annotations

import copy
import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
import rgb_olh_restore_audit as restore
import rgb_olh_profile_backup as backups
from test_rgb_olh_profile_backup import fixture


class RestoreAdmissionTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.inventory = fixture(self.root)
        self.source = backups.audit(copy.deepcopy(self.inventory))
        self.snap = backups.persist_new_snapshot(self.source, self.root / "snapshots")

    def test_exact_source_matches_backed_up_bytes(self):
        result = restore.validate_snapshot(self.snap, copy.deepcopy(self.inventory))
        self.assertEqual(sum(hub["leds"] for hub in result.values()), 109)
        self.assertEqual(len(result), 2)
        self.assertTrue(all(hub["profile"] == "default" for hub in result.values()))

    def test_source_profile_changed_after_snapshot_is_rejected(self):
        saved = self.inventory["devices"]["TEST8097C61D"]["GetDevice"]
        orig = Path(saved["DeviceProfile"]["Path"])
        before = orig.read_bytes()
        orig.write_bytes(before + b" ")
        with self.assertRaises(restore.RestoreAdmissionError):
            restore.validate_snapshot(self.snap, self.inventory)

    def test_backed_up_file_corruption_is_rejected(self):
        first = self.snap / "hub-0.json"
        first.write_bytes(b"modified")
        with self.assertRaises(backups.ProfileAuditError):
            restore.validate_snapshot(self.snap, self.inventory)

    def test_change_live_cooling_map_is_rejected(self):
        info = self.inventory["devices"]["TEST32755531"]["GetDevice"]
        info["DeviceProfile"]["SpeedProfiles"]["0"] = "Other"
        with self.assertRaises(Exception):
            restore.validate_snapshot(self.snap, self.inventory)

    def test_wrong_manifest_source_is_rejected(self):
        doc = backups.json.loads((self.snap / "manifest.json").read_text())
        doc["profiles"]["iCUE LINK System Hub"]["source_path"] = "/tmp/wrong"
        (self.snap / "manifest.json").write_text(backups.json.dumps(doc))
        with self.assertRaises(restore.RestoreAdmissionError):
            restore.validate_snapshot(self.snap, self.inventory)

    def test_root_disallowed(self):
        with patch.object(restore.os, "geteuid", return_value=0):
            with self.assertRaises(restore.RestoreAdmissionError):
                restore.validate_snapshot(self.snap, self.inventory)

    def test_action_contract_excludes_speed_and_pump(self):
        allowed = {
            ("POST", "/api/color/setOpenRgbIntegration"),
            ("POST", "/api/userProfile/change"),
            ("GET", "/api/devices/")
        }
        self.assertEqual(
            {(m, url) for _, m, url, _ in restore.ACTIONS}, allowed
        )
        self.assertFalse(any("speed" in url.lower() or "pump" in url.lower()
                             for _, _, url, _ in restore.ACTIONS))
        source = (ROOT / "rgb_olh_restore_audit.py").read_text()
        self.assertNotIn("Request(", source)
        self.assertNotIn("urlopen(", source)
        self.assertNotIn("subprocess.run(", source)

    def test_cli_preflight_is_read_only(self):
        with patch.object(restore.plan, "read_live", return_value=self.inventory):
            with patch.object(restore.plan, "unit_status",
                              return_value={"openlinkhub.service": "active",
                                            "openrgb.service": "active",
                                            "tensor-rgb-persistence.service": "active"}):
                with patch.object(restore.os, "geteuid", return_value=1000):
                    with patch.object(sys, "argv", [
                        "rgb_olh_restore_audit.py", "--snapshot",
                        str(self.snap), "--read-only"
                    ]):
                        self.assertEqual(restore.main(), 0)
        with patch.object(restore.plan, "read_live",
                          side_effect=AssertionError("should not GET")):
            with patch.object(sys, "argv", [
                    "rgb_olh_restore_audit.py",
                    "--snapshot", str(self.snap)]):
                with self.assertRaises(SystemExit):
                    restore.main()


if __name__ == "__main__":
    unittest.main()
