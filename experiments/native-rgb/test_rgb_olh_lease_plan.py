"""Read-only Corsair RGB lease admission and mock-only restoration tests."""
import copy
import importlib.util
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

FILE = Path(__file__).with_name("rgb_olh_lease_plan.py")
spec = importlib.util.spec_from_file_location("rgb_olh_lease_plan", FILE)
mod = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = mod
spec.loader.exec_module(mod)

def fixture():
    out = {"devices": {"cluster": {"GetDevice": {}}}}
    for name, (suffix, _) in mod.HUBS.items():
        path = "/etc/OpenLinkHub/database/profiles/" + suffix + ".json"
        speed = {"0": "AIO" if "COMMANDER" in name else "Quiet",
                 "1": "Quiet"}
        saved = {"Active": True, "Path": path, "OpenRGBIntegration": False,
                 "SpeedProfiles": copy.deepcopy(speed)}
        out["devices"][suffix] = {"GetDevice": {
            "product": name, "serial": "SERIAL" + suffix,
            "DeviceProfile": {"Path": path, "OpenRGBIntegration": False,
                              "RGBCluster": False, "Timewarp": {},
                              "SpeedProfiles": copy.deepcopy(speed)},
            "userProfiles": {"default": saved,
                             "Off": {"Active": False, "Path": "/tmp/Off.json",
                                     "OpenRGBIntegration": False,
                                     "SpeedProfiles": copy.deepcopy(speed)}},
            "devices": {"0": {"HasSpeed": True, "profile": speed["0"]},
                        "1": {"HasSpeed": True, "profile": speed["1"]}},
        }}
    return out

class OLHLeaseTests(unittest.TestCase):
    def test_read_only_admission_is_non_mutating(self):
        source = fixture()
        baseline = copy.deepcopy(source)
        snap = mod.collect(source)
        self.assertEqual(source, baseline)
        self.assertEqual(snap["total_corsair_leds"], 109)
        self.assertEqual(snap["hub_count"], 2)
        for name in mod.HUBS:
            self.assertEqual(snap["hubs"][name]["original_profile"], "default")
        self.assertEqual(snap["hubs"]["iCUE COMMANDER Core"]["speed_profiles"]["0"], "AIO")

    def test_fails_missing_or_wrong_hub(self):
        for mode in ("missing", "wrong_serial", "duplicate", "wrong_id"):
            with self.subTest(mode=mode):
                x = fixture()
                if mode == "missing":
                    del x["devices"]["8097C61D"]
                elif mode == "wrong_serial":
                    x["devices"]["8097C61D"]["GetDevice"]["serial"] = "wrong"
                elif mode == "wrong_id":
                    x["devices"]["wrong"] = x["devices"].pop("8097C61D")
                else:
                    x["devices"]["new8097C61D"] = copy.deepcopy(x["devices"]["8097C61D"])
                with self.assertRaises(mod.AdmissionError):
                    mod.collect(x)

    def test_active_profile_ambiguity_rejected(self):
        x = fixture()
        info = x["devices"]["8097C61D"]["GetDevice"]
        info["userProfiles"]["Off"]["Path"] = info["DeviceProfile"]["Path"]
        with self.assertRaises(mod.AdmissionError):
            mod.collect(x)

    def test_inconsistent_speed_map_rejected(self):
        for mode in ("empty", "changed", "missing_channel", "invalid"):
            with self.subTest(mode=mode):
                x = fixture()
                info = x["devices"]["32755531"]["GetDevice"]
                if mode == "empty":
                    info["DeviceProfile"]["SpeedProfiles"] = {}
                elif mode == "changed":
                    info["userProfiles"]["default"]["SpeedProfiles"]["0"] = "Off"
                elif mode == "missing_channel":
                    del info["devices"]["1"]
                else:
                    info["DeviceProfile"]["SpeedProfiles"]["bad"] = "Quiet"
                with self.assertRaises(mod.AdmissionError):
                    mod.collect(x)

    def test_integration_cluster_timewarp_refused(self):
        for mode in ("integration", "cluster", "timewarp"):
            with self.subTest(mode=mode):
                x = fixture()
                live = x["devices"]["8097C61D"]["GetDevice"]["DeviceProfile"]
                if mode == "integration":
                    live["OpenRGBIntegration"] = True
                elif mode == "cluster":
                    live["RGBCluster"] = True
                else:
                    live["Timewarp"] = {"13": {"Enabled": True}}
                with self.assertRaises(mod.AdmissionError):
                    mod.collect(x)

    def test_faults_are_pure_mock_and_restore_exact_state(self):
        snapshot = mod.collect(fixture())
        original = copy.deepcopy(snapshot)
        for step in mod.MOCK_STEPS:
            with self.subTest(step=step):
                result = mod.mock_transaction(snapshot, fault_after=step)
                self.assertTrue(result["restored"])
                self.assertIn("injected", result["mock_fault"])
                self.assertTrue(result["cooling_profiles_unchanged"])
                self.assertEqual(result["live_operations"], 0)
                self.assertEqual(snapshot, original)
        done = mod.mock_transaction(snapshot)
        self.assertIsNone(done["mock_fault"])
        self.assertEqual(done["completed_steps"], list(mod.MOCK_STEPS))

    def test_service_inspection_is_read_only(self):
        class Fake:
            stdout = "active"
        with patch.object(mod.subprocess, "run", return_value=Fake()) as runner:
            statuses = mod.unit_status()
        self.assertEqual(len(statuses), 3)
        for entry in runner.call_args_list:
            cmd = entry.args[0]
            self.assertEqual(cmd[0], "systemctl")
            self.assertIn("is-active", cmd)
            self.assertNotIn("stop", cmd)
            self.assertNotIn("restart", cmd)

    def test_network_read_method_is_get(self):
        class FakeResponse:
            def __enter__(self): return self
            def __exit__(self, *args): return None
        with patch.object(mod, "urlopen", return_value=FakeResponse()) as opener:
            with patch.object(mod.json, "load", return_value=fixture()):
                mod.read_live()
        request = opener.call_args.args[0]
        self.assertEqual(request.get_method(), "GET")
        self.assertIsNone(request.data)

    def test_default_cli_cannot_access_live(self):
        with patch.object(sys, "argv", ["rgb_olh_lease_plan.py"]):
            with patch.object(mod, "read_live") as read:
                self.assertEqual(mod.main(), 0)
            read.assert_not_called()

if __name__ == "__main__":
    unittest.main()
