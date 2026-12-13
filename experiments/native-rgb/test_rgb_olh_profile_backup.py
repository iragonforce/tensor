"""Exact-byte OpenLinkHub saved-profile audit/backup tests (offline).

Never contacts live REST, executes OpenLinkHub, or changes a profile source.
"""
from __future__ import annotations

import copy
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("rgb_olh_profile_backup",
                                                HERE / "rgb_olh_profile_backup.py")
mod = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = mod
spec.loader.exec_module(mod)


def fixture(directory: Path) -> dict:
    root = directory / "database" / "profiles"
    root.mkdir(parents=True)
    result = {"devices": {"cluster": {"GetDevice": {}}}}
    for idx, (name, (suffix, _count)) in enumerate(mod.plan.HUBS.items()):
        serial = "TEST" + suffix
        source = root / (serial + ".json")
        speed = {"0": "AIO" if "COMMANDER" in name else "Quiet",
                 "1": "Quiet"}
        original = {
            "Serial": serial, "Product": name, "Path": str(source),
            "Active": True, "OpenRGBIntegration": False,
            "RGBCluster": False, "SpeedProfiles": copy.deepcopy(speed),
            "RGBProfiles": {"1": "Rain"},
            "OriginalBrightness": 73 + idx,
            "LCDMode": idx,
        }
        source.write_text(json.dumps(original, sort_keys=True))
        result["devices"][serial] = {"GetDevice": {
            "product": name, "serial": serial,
            "DeviceProfile": copy.deepcopy(original),
            "userProfiles": {
                "default": copy.deepcopy(original),
                "Off": {"Path": str(root / ("ignoredOff" + suffix + ".json")),
                        "Active": False, "OpenRGBIntegration": False,
                        "SpeedProfiles": copy.deepcopy(speed)},
            },
            "devices": {"0": {"HasSpeed": True}, "1": {"HasSpeed": True}}
        }}
    return result


class ProfileBackupTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name).resolve()
        self.inventory = fixture(self.root)
        self.folder = self.root / "backups"

    def test_audit_is_read_only_and_verifies_two_real_profiles(self):
        before = {p: p.read_bytes() for p in
                  (self.root / "database" / "profiles").iterdir()}
        found = mod.audit(copy.deepcopy(self.inventory))
        self.assertEqual(set(found), set(mod.EXPECTED))
        self.assertEqual(sum(entry["speed_channels"] for entry in found.values()), 4)
        self.assertEqual({p: p.read_bytes() for p in before}, before)

    def test_backup_preserves_exact_bytes_and_private_permissions(self):
        data = mod.audit(copy.deepcopy(self.inventory))
        saved = {name: item["raw"] for name, item in data.items()}
        dest = mod.persist_new_snapshot(data, self.folder)
        self.assertEqual(dest.stat().st_mode & 0o777, 0o700)
        self.assertEqual(self.folder.stat().st_mode & 0o777, 0o700)
        manifest = mod.verify_backup(dest)
        self.assertEqual(set(manifest["profiles"]), set(mod.EXPECTED))
        for name, entry in manifest["profiles"].items():
            target = dest / entry["filename"]
            self.assertEqual(target.read_bytes(), saved[name])
            self.assertEqual(target.stat().st_mode & 0o777, 0o600)
        self.assertEqual(mod.audit(self.inventory),
                         mod.audit(self.inventory))

    def test_snapshot_cannot_be_silently_overwritten(self):
        data = mod.audit(self.inventory)
        first = mod.persist_new_snapshot(data, self.folder)
        second = mod.persist_new_snapshot(data, self.folder)
        self.assertNotEqual(first, second)
        self.assertTrue((first / "manifest.json").is_file())
        self.assertTrue((second / "manifest.json").is_file())

    def test_tampered_backup_is_detected(self):
        dest = mod.persist_new_snapshot(mod.audit(self.inventory), self.folder)
        (dest / "hub-0.json").write_bytes(b"CORRUPTED")
        with self.assertRaises(mod.ProfileAuditError):
            mod.verify_backup(dest)

    def test_symlinked_source_and_parent_refused(self):
        name = "iCUE LINK System Hub"
        base = self.inventory["devices"]["TEST8097C61D"]["GetDevice"]
        original = Path(base["DeviceProfile"]["Path"])
        linked = original.with_name(original.stem + "-default.json")
        linked.symlink_to(original)
        base["DeviceProfile"]["Path"] = str(linked)
        base["userProfiles"]["default"]["Path"] = str(linked)
        with self.assertRaises(mod.ProfileAuditError):
            mod.audit(self.inventory)

    def test_profile_with_mismatched_speed_or_bridge_flag_is_rejected(self):
        info = self.inventory["devices"]["TEST32755531"]["GetDevice"]
        source = Path(info["DeviceProfile"]["Path"])
        for corrupt in ("speed", "integration", "serial", "path"):
            with self.subTest(corrupt=corrupt):
                saved = source.read_bytes()
                obj = json.loads(saved)
                if corrupt == "speed":
                    obj["SpeedProfiles"]["0"] = "Off"
                elif corrupt == "integration":
                    obj["OpenRGBIntegration"] = True
                elif corrupt == "serial":
                    obj["Serial"] = "OTHER"
                else:
                    obj["Path"] = "/tmp/unrelated"
                source.write_text(json.dumps(obj))
                with self.assertRaises(mod.ProfileAuditError):
                    mod.audit(self.inventory)
                source.write_bytes(saved)

    def test_absent_original_file_is_refused(self):
        path = Path(self.inventory["devices"]["TEST32755531"]["GetDevice"]
                    ["DeviceProfile"]["Path"])
        path.unlink()
        with self.assertRaises(mod.ProfileAuditError):
            mod.audit(self.inventory)

    def test_baseline_unit_check_and_no_default_changes(self):
        with patch.object(mod.plan, "unit_status",
                          return_value={unit: "inactive" for unit, _ in
                                        mod.plan.SERVICE_UNITS}):
            with patch.object(mod.plan, "read_live") as read:
                with patch.object(sys, "argv",
                                  ["rgb_olh_profile_backup.py", "--backup"]):
                    self.assertEqual(mod.main(), 2)
                read.assert_not_called()
        with patch.object(sys, "argv",
                          ["rgb_olh_profile_backup.py", "--audit"]):
            with patch.object(mod.plan, "unit_status",
                              return_value={unit: "active" for unit, _ in
                                            mod.plan.SERVICE_UNITS}):
                with patch.object(mod.plan, "read_live",
                                  return_value=self.inventory):
                    with patch.object(mod, "persist_new_snapshot") as save:
                        self.assertEqual(mod.main(), 0)
                    save.assert_not_called()


if __name__ == "__main__":
    unittest.main()
