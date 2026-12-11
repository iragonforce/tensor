"""End-to-end guardian -> recovery tests using only disposable mock files."""
import fcntl
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

BASE = Path(__file__).parent
PROGRAM = BASE / "rgb_pilot_recovery.py"
spec = importlib.util.spec_from_file_location("rgb_pilot_recovery", PROGRAM)
executor = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = executor
spec.loader.exec_module(executor)
guardian = executor.guardian


class MockRecoveryTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.root.chmod(0o700)
        self.lease = self.root / "lease.json"
        self.snapshot = self.root / "snapshot.json"
        self.host = self.root / "mock_host.json"
        self.owner = None
        self.addCleanup(self.stop_owner)
        self.reset()

    def stop_owner(self):
        if self.owner is not None:
            if self.owner.poll() is None:
                self.owner.kill()
            self.owner.wait(timeout=3)

    def reset(self):
        self.stop_owner()
        self.owner = subprocess.Popen(
            [sys.executable, "-c", "import time; time.sleep(10)"])
        guardian.make_mock_journal(self.lease, self.owner.pid, 3,
                                   "test-lease-session-001")
        snapshot_devices = {name: {
            "mode": "Rain" if name.startswith("ram_") else "Direct",
            "colors": [[0, 0, 0] for _ in range(n)]
        } for name, n in executor.LED_COUNTS.items()}
        snapshot_devices["ram_0x19"]["colors"][0] = [12, 34, 56]
        guardian.journal_write(self.snapshot, {
            "format": 1, "session": "test-lease-session-001",
            "captured_monotonic_ns": time.monotonic_ns(),
            "devices": snapshot_devices
        })
        guardian.journal_write(self.host, {
            "format": 1, "session": "test-lease-session-001",
            "native_writer_running": True,
            "openrgb_running": False,
            "persistence_running": False,
            "standby_blocked": True,
            "openlinkhub_running": True,
            "cooling_owner": "OpenLinkHub",
            "completed_steps": [],
        })

    def guardian_request_on_crash(self):
        monitor = subprocess.Popen(
            [sys.executable, str(BASE / "rgb_pilot_guardian.py"),
             "--mock-watch", str(self.lease)],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True
        )
        self.stop_owner()
        stdout, stderr = monitor.communicate(timeout=4)
        self.assertEqual(monitor.returncode, 0, stderr)
        self.assertIn("RECOVERY_REQUESTED", stdout)

    def run_executor(self, *extra):
        return subprocess.run(
            [sys.executable, str(PROGRAM),
             "--mock-recover", str(self.lease),
             "--mock-snapshot", str(self.snapshot),
             "--mock-host", str(self.host), *extra],
            capture_output=True, text=True, timeout=5
        )

    def assert_restored(self):
        actual = executor.read_private(self.host)
        self.assertEqual(actual["completed_steps"], list(executor.STEPS))
        self.assertFalse(actual["native_writer_running"])
        self.assertTrue(actual["openrgb_running"])
        self.assertTrue(actual["persistence_running"])
        self.assertFalse(actual["standby_blocked"])
        self.assertTrue(actual["openlinkhub_running"])
        self.assertEqual(actual["cooling_owner"], "OpenLinkHub")
        self.assertEqual(actual["restored_modes"]["ram_0x19"], "Rain")
        self.assertEqual(actual["restored_modes"]["ram_0x1b"], "Rain")
        self.assertEqual(actual["restored_colors"]["ram_0x19"][0], [12, 34, 56])
        self.assertEqual(guardian.journal_read(self.lease)["phase"], "CLOSED")

    def test_crash_detected_then_recovered_in_separate_process(self):
        self.guardian_request_on_crash()
        result = self.run_executor()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("MOCK_RESTORED", result.stdout)
        self.assert_restored()

    def test_lease_expiry_detected_and_recovered(self):
        journal = guardian.journal_read(self.lease)
        journal["deadline"] = time.monotonic() - 0.01
        guardian.journal_write(self.lease, journal)
        detector = subprocess.run(
            [sys.executable, str(BASE / "rgb_pilot_guardian.py"),
             "--mock-watch", str(self.lease)],
            capture_output=True, text=True, timeout=4
        )
        self.assertEqual(detector.returncode, 0, detector.stderr)
        self.assertEqual(self.run_executor().returncode, 0)
        self.assertIsNone(self.owner.poll())
        self.assert_restored()

    def test_recovery_resume_after_every_checkpoint_crash(self):
        for step in executor.STEPS:
            with self.subTest(fail_after=step):
                self.reset()
                self.guardian_request_on_crash()
                failure = self.run_executor("--mock-fail-after", step)
                self.assertEqual(failure.returncode, 2, failure.stdout)
                pending = guardian.journal_read(self.lease)
                self.assertEqual(pending["phase"], "RECOVERY_REQUESTED")
                self.assertEqual(executor.read_private(self.host)["completed_steps"][-1], step)
                result = self.run_executor()
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assert_restored()

    def test_no_request_refuses_execution(self):
        result = self.run_executor()
        self.assertEqual(result.returncode, 2)
        self.assertEqual(executor.read_private(self.host)["completed_steps"], [])

    def test_snapshot_freshness_is_admission_only(self):
        self.guardian_request_on_crash()
        data = executor.read_private(self.snapshot)
        data["captured_monotonic_ns"] = time.monotonic_ns() - 31_000_000_000
        guardian.journal_write(self.snapshot, data)
        with self.assertRaises(executor.RecoveryError):
            executor.validate_snapshot(data, "test-lease-session-001", admission=True)
        self.assertEqual(self.run_executor().returncode, 0)
        self.assert_restored()

    def test_bad_or_future_snapshot_fails_closed(self):
        self.guardian_request_on_crash()
        data = executor.read_private(self.snapshot)
        data["captured_monotonic_ns"] = time.monotonic_ns() + 31_000_000_000
        guardian.journal_write(self.snapshot, data)
        self.assertEqual(self.run_executor().returncode, 2)
        data["captured_monotonic_ns"] = time.monotonic_ns()
        data["devices"]["ram_0x19"]["colors"].pop()
        guardian.journal_write(self.snapshot, data)
        self.assertEqual(self.run_executor().returncode, 2)
        self.assertEqual(executor.read_private(self.host)["completed_steps"], [])

    def test_wrong_session_and_cooling_state_refused(self):
        self.guardian_request_on_crash()
        data = executor.read_private(self.host)
        data["session"] = "wrong-owner"
        guardian.journal_write(self.host, data)
        self.assertEqual(self.run_executor().returncode, 2)
        data["session"] = "test-lease-session-001"
        data["cooling_owner"] = "unknown"
        guardian.journal_write(self.host, data)
        self.assertEqual(self.run_executor().returncode, 2)
        self.assertEqual(executor.read_private(self.host)["completed_steps"], [])

    def test_lock_prevents_concurrent_execution(self):
        self.guardian_request_on_crash()
        fd = os.open(self.root / ".mock-recovery.lock",
                     os.O_CREAT | os.O_RDWR, 0o600)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.assertEqual(self.run_executor().returncode, 2)
        finally:
            os.close(fd)
        self.assertEqual(self.run_executor().returncode, 0)
        self.assert_restored()

    def test_repeated_recovery_does_not_repeat_actions(self):
        self.guardian_request_on_crash()
        self.assertEqual(self.run_executor().returncode, 0)
        first = executor.read_private(self.host)
        result = self.run_executor()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("ALREADY_RESTORED", result.stdout)
        self.assertEqual(executor.read_private(self.host), first)

    def test_snapshot_symlink_is_rejected(self):
        self.guardian_request_on_crash()
        link = self.root / "snapshot-symlink.json"
        link.symlink_to(self.snapshot)
        result = subprocess.run(
            [sys.executable, str(PROGRAM),
             "--mock-recover", str(self.lease),
             "--mock-snapshot", str(link),
             "--mock-host", str(self.host)],
            capture_output=True, text=True, timeout=4)
        self.assertEqual(result.returncode, 2)

    def test_no_live_cli_option(self):
        result = subprocess.run(
            [sys.executable, str(PROGRAM), "--help"],
            capture_output=True, text=True, timeout=4)
        self.assertEqual(result.returncode, 0)
        self.assertNotIn("--live", result.stdout)
        self.assertIn("--mock-recover", result.stdout)


if __name__ == "__main__":
    unittest.main()
