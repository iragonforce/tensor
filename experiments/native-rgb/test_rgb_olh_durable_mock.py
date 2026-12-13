"""Stage 15: separate-process, durable mock RGB profile crash recovery.

No external lighting, cooling or systemd operations are made.
"""
import copy
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "rgb_olh_durable_mock.py"
sys.path.insert(0, str(HERE))
import rgb_olh_durable_mock as mock


def baseline():
    hubs = {}
    for name, leds in mock.HUBS.items():
        speed = {"0": "AIO" if "COMMANDER" in name else "Quiet",
                 "1": "Balanced", "2": "Quiet"}
        hubs[name] = {
            "leds": leds, "active": "default",
            "integration": False, "cluster": False,
            "speed_profiles": copy.deepcopy(speed),
            "profiles": {
                "default": {
                    "integration": False,
                    "speed_profiles": copy.deepcopy(speed),
                    "rgb": {"preset": "Rain", "brightness": 73},
                    "aio": {"coolant": "protected", "pump": "AIO"},
                },
                "Off": {
                    "integration": False,
                    "speed_profiles": copy.deepcopy(speed),
                    "rgb": {"preset": "Off"},
                },
            },
        }
    return {"format": 1, "hubs": hubs}


class DurableHubMockTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.root.chmod(0o700)
        self.original = baseline()
        self.owner = subprocess.Popen(
            [sys.executable, "-c", "import time; time.sleep(30)"],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL)
        self.addCleanup(self.kill_owner)
        self.session = mock.initialize(self.root, self.original,
                                       self.owner.pid, ttl=5)

    def kill_owner(self):
        if self.owner.poll() is None:
            self.owner.kill()
        self.owner.wait(timeout=3)

    def command(self, *args):
        return subprocess.run([sys.executable, str(SCRIPT), *map(str, args)],
                              text=True, capture_output=True, timeout=5)

    def verify(self):
        lease, snapshot, host = mock.inspect(self.root)
        self.assertEqual(lease["phase"], "CLOSED")
        self.assertEqual(lease["recovery"], "mock_complete")
        self.assertEqual(host["hubs"], self.original["hubs"])
        self.assertEqual(snapshot["hubs"], self.original["hubs"])
        self.assertEqual(host["mock_frames"], 0)

    def test_owner_crash_after_each_mutation_recovers_from_other_process(self):
        for fault_at in range(len(mock.STAGES) + 1):
            with self.subTest(fault_at=fault_at):
                with tempfile.TemporaryDirectory() as folder:
                    root = Path(folder).resolve()
                    root.chmod(0o700)
                    mock.initialize(root, self.original, self.owner.pid, ttl=5)
                    for stage in mock.STAGES[:fault_at]:
                        result = self.command("--mock-step", stage,
                                              "--session", root)
                        self.assertEqual(result.returncode, 0, result.stderr)
                    # Kill the owner only for the last case; for all earlier
                    # cases independently expire the private lease instead.
                    if fault_at == len(mock.STAGES):
                        self.kill_owner()
                    else:
                        with mock.Locked(root):
                            lease = mock.read_file(root / "lease.json")
                            lease["deadline_ns"] = time.monotonic_ns() - 1
                            mock.write_file(root / "lease.json", lease)
                    result = self.command("--mock-watch", root)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    lease, _, state = mock.inspect(root)
                    self.assertEqual(lease["phase"], "CLOSED")
                    self.assertEqual(state["hubs"], self.original["hubs"])
                    self.assertEqual(state["mock_frames"], 0)

    def test_separate_watcher_waits_for_actual_owner_death(self):
        watcher = subprocess.Popen([sys.executable, str(SCRIPT),
                                    "--mock-watch", str(self.root)],
                                   stdout=subprocess.PIPE,
                                   stderr=subprocess.PIPE, text=True)
        try:
            self.assertEqual(self.command("--mock-step", "clone_profiles",
                                          "--session", self.root).returncode, 0)
            self.assertEqual(self.command("--mock-step", "select_clones",
                                          "--session", self.root).returncode, 0)
            self.kill_owner()
            out, err = watcher.communicate(timeout=5)
            self.assertEqual(watcher.returncode, 0, err)
            self.assertIn("MOCK_RESTORED", out)
            self.verify()
        finally:
            if watcher.poll() is None:
                watcher.kill()
                watcher.communicate(timeout=3)

    def test_crash_in_recovery_resumes_idempotently(self):
        self.kill_owner()
        with mock.Locked(self.root):
            lease = mock.read_file(self.root / "lease.json")
            lease["phase"] = "RECOVERY_REQUESTED"
            mock.write_file(self.root / "lease.json", lease)
        self.assertEqual(self.command("--mock-recover", self.root,
                         "--mock-fail-after-state").returncode, 2)
        self.assertEqual(mock.read_file(self.root / "lease.json")["phase"],
                         "RECOVERY_REQUESTED")
        result = self.command("--mock-watch", self.root)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.verify()
        self.assertIn("ALREADY_RESTORED",
                      self.command("--mock-recover", self.root).stdout)

    def test_session_boot_digest_tampering_blocks_recovery(self):
        for file, key, value in [
            ("lease.json", "boot_id", "wrong-boot"),
            ("lease.json", "snapshot_digest", "forged"),
            ("snapshot.json", "session", "wrong-session"),
            ("snapshot.json", "captured_monotonic_ns", 0),
        ]:
            with self.subTest(file=file, key=key):
                path = self.root / file
                doc = mock.read_file(path)
                saved = copy.deepcopy(doc)
                doc[key] = value
                mock.write_file(path, doc)
                result = self.command("--mock-watch", self.root)
                self.assertEqual(result.returncode, 2)
                mock.write_file(path, saved)
        # Ensures failed validation does not disable the restoring journal.
        self.kill_owner()
        self.assertEqual(self.command("--mock-watch", self.root).returncode, 0)
        self.verify()

    def test_snapshot_symlink_blocked(self):
        snapshot = self.root / "snapshot.json"
        backup = self.root / "original-snapshot.json"
        snapshot.rename(backup)
        snapshot.symlink_to(backup)
        result = self.command("--mock-watch", self.root)
        self.assertEqual(result.returncode, 2)
        self.assertEqual(mock.read_file(self.root / "lease.json")["phase"], "ARMED")

    def test_expiry_revokes_owner_while_process_alive(self):
        with mock.Locked(self.root):
            lease = mock.read_file(self.root / "lease.json")
            lease["deadline_ns"] = time.monotonic_ns() - 1
            mock.write_file(self.root / "lease.json", lease)
        watcher = self.command("--mock-watch", self.root)
        self.assertEqual(watcher.returncode, 0, watcher.stderr)
        self.assertIsNone(self.owner.poll())
        self.verify()
        attempt = self.command("--mock-step", "clone_profiles",
                               "--session", self.root)
        self.assertEqual(attempt.returncode, 2)

    def test_pending_write_intent_forces_absolute_rollback(self):
        self.assertEqual(mock.apply(self.root, "clone_profiles"), "clone_profiles")
        with mock.Locked(self.root):
            lease = mock.read_file(self.root / "lease.json")
            lease["pending"] = "select_clones"
            mock.write_file(self.root / "lease.json", lease)
        self.kill_owner()
        self.assertEqual(self.command("--mock-watch", self.root).returncode, 0)
        self.verify()

    def test_invalid_hubs_or_profiles_rejected_before_create(self):
        for change in ["bad_count", "bad_speed", "changed_integration", "missing_original"]:
            with self.subTest(change=change):
                snapshot = baseline()
                hub = snapshot["hubs"]["iCUE COMMANDER Core"]
                if change == "bad_count":
                    hub["leds"] = 76
                elif change == "bad_speed":
                    hub["speed_profiles"]["0"] = "Turbo"
                elif change == "changed_integration":
                    hub["integration"] = True
                else:
                    del hub["profiles"]["default"]
                with self.assertRaises(mock.MockLeaseError):
                    mock.validate_original(snapshot)

    def test_no_live_hardware_option_and_no_service_mutation(self):
        result = self.command("--live")
        self.assertNotEqual(result.returncode, 0)
        # Ignore module-level safety documentation; inspect executable
        # source after the imports for forbidden live integration calls.
        source = SCRIPT.read_text().split("from __future__ import annotations", 1)[1]
        self.assertNotIn("systemctl", source)
        self.assertNotIn("urlopen", source)
        self.assertNotIn("send_packet(", source)
        self.assertNotIn("subprocess.run(", source)

    def test_step_order_and_original_copy_protection(self):
        self.assertEqual(self.command("--mock-step", "enable_rgb_only",
                                      "--session", self.root).returncode, 2)
        for stage in mock.STAGES:
            result = self.command("--mock-step", stage, "--session", self.root)
            self.assertEqual(result.returncode, 0, result.stderr)
        # Once all staged operations are committed, additional writes
        # must fail closed rather than indexing past the checkpoint list.
        extra = self.command("--mock-step", "stream_mock_frames",
                             "--session", self.root)
        self.assertEqual(extra.returncode, 2)
        lease, snap, state = mock.inspect(self.root)
        self.assertEqual(lease["phase"], "ARMED")
        for hub in state["hubs"].values():
            self.assertEqual(hub["profiles"]["default"],
                             self.original["hubs"][next(
                                 name for name, obj in state["hubs"].items() if obj is hub
                             )]["profiles"]["default"])
            self.assertTrue(hub["integration"])
            self.assertNotEqual(hub["active"], "default")
        self.assertEqual(snap["hubs"], self.original["hubs"])
        self.kill_owner()
        self.assertEqual(self.command("--mock-watch", self.root).returncode, 0)
        self.verify()


if __name__ == "__main__":
    unittest.main()
