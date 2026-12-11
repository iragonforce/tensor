"""Systemd-style supervisor regression tests: mock-only, isolated subprocesses."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

BASE = Path(__file__).resolve().parent
SUPERVISOR = BASE / "rgb_pilot_supervisor.py"
UNIT = BASE / "mock-rgb-pilot-supervisor@.service"
sys.path.insert(0, str(BASE))
import rgb_pilot_guardian as guardian
import rgb_pilot_recovery as recovery


class MockSupervisorTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.root.chmod(0o700)
        self.lease = self.root / "lease.json"
        self.snapshot = self.root / "snapshot.json"
        self.host = self.root / "host.json"
        self.owner = subprocess.Popen(
            [sys.executable, "-c", "import time; time.sleep(10)"])
        self.addCleanup(self.stop_owner)
        self.reset_fixtures(ttl=3.0)

    def stop_owner(self):
        if self.owner.poll() is None:
            self.owner.kill()
        self.owner.wait(timeout=3)

    def reset_fixtures(self, ttl):
        guardian.make_mock_journal(self.lease, self.owner.pid, ttl,
                                   "test-supervisor-session-01")
        guardian.journal_write(self.snapshot, {
            "format": 1,
            "session": "test-supervisor-session-01",
            "captured_monotonic_ns": time.monotonic_ns(),
            "devices": {
                name: {
                    "mode": "Rain" if name.startswith("ram_") else "Direct",
                    "colors": [[(i * 17) % 256, 24, 72] for i in range(count)]
                }
                for name, count in recovery.LED_COUNTS.items()
            }
        })
        guardian.journal_write(self.host, {
            "format": 1,
            "session": "test-supervisor-session-01",
            "cooling_owner": "OpenLinkHub",
            "openlinkhub_running": True,
            "native_writer_running": True,
            "openrgb_running": False,
            "persistence_running": False,
            "standby_blocked": True,
            "completed_steps": [],
        })

    def args(self, *extra):
        return [
            sys.executable, str(SUPERVISOR),
            "--mock-lease", str(self.lease),
            "--mock-snapshot", str(self.snapshot),
            "--mock-host", str(self.host), *extra
        ]

    def subprocess_run(self, *extra):
        return subprocess.run(self.args(*extra), text=True,
                              capture_output=True, timeout=5)

    def assert_restored(self):
        host = recovery.read_private(self.host)
        self.assertEqual(host["completed_steps"], list(recovery.STEPS))
        self.assertEqual(guardian.journal_read(self.lease)["phase"], "CLOSED")
        self.assertEqual(host["restored_modes"]["ram_0x19"], "Rain")
        self.assertEqual(host["restored_modes"]["ram_0x1b"], "Rain")
        self.assertEqual(host["restored_colors"]["ram_0x19"][3], [51, 24, 72])
        self.assertTrue(host["openrgb_running"])
        self.assertTrue(host["persistence_running"])
        self.assertFalse(host["native_writer_running"])
        self.assertFalse(host["standby_blocked"])
        self.assertTrue(host["openlinkhub_running"])

    def test_owner_crash_automatically_dispatches_recovery(self):
        supervisor = subprocess.Popen(self.args(), stdout=subprocess.PIPE,
                                      stderr=subprocess.PIPE, text=True)
        self.stop_owner()
        out, err = supervisor.communicate(timeout=5)
        self.assertEqual(supervisor.returncode, 0, err)
        self.assertIn("MOCK_RESTORED", out)
        self.assert_restored()

    def test_expiry_dispatches_recovery_without_owner_exit(self):
        self.reset_fixtures(ttl=0.12)
        result = self.subprocess_run()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIsNone(self.owner.poll())
        self.assert_restored()

    def test_supervisor_restart_after_request_before_dispatch(self):
        self.stop_owner()
        first = self.subprocess_run("--mock-interrupt-after-request")
        self.assertEqual(first.returncode, 3, first.stdout)
        self.assertEqual(guardian.journal_read(self.lease)["phase"],
                         "RECOVERY_REQUESTED")
        self.assertEqual(recovery.read_private(self.host)["completed_steps"], [])
        second = self.subprocess_run()
        self.assertEqual(second.returncode, 0, second.stderr)
        self.assert_restored()

    def test_supervisor_restart_after_executor_failure(self):
        self.stop_owner()
        first = self.subprocess_run(
            "--mock-fail-after-recovery-step", "start_mock_openrgb")
        self.assertEqual(first.returncode, 2, first.stdout)
        self.assertEqual(
            recovery.read_private(self.host)["completed_steps"],
            ["stop_mock_writer", "start_mock_openrgb"])
        self.assertEqual(guardian.journal_read(self.lease)["phase"],
                         "RECOVERY_REQUESTED")
        second = self.subprocess_run()
        self.assertEqual(second.returncode, 0, second.stderr)
        self.assert_restored()

    def test_second_execution_is_idempotent(self):
        self.stop_owner()
        first = self.subprocess_run()
        self.assertEqual(first.returncode, 0, first.stderr)
        old = recovery.read_private(self.host)
        second = self.subprocess_run()
        self.assertEqual(second.returncode, 0, second.stderr)
        self.assertIn("ALREADY_RESTORED", second.stdout)
        self.assertEqual(recovery.read_private(self.host), old)

    def test_wrong_session_snapshot_refused(self):
        self.stop_owner()
        snapshot = recovery.read_private(self.snapshot)
        snapshot["session"] = "unrelated"
        guardian.journal_write(self.snapshot, snapshot)
        result = self.subprocess_run()
        self.assertEqual(result.returncode, 2)
        self.assertEqual(recovery.read_private(self.host)["completed_steps"], [])
        self.assertEqual(guardian.journal_read(self.lease)["phase"],
                         "RECOVERY_REQUESTED")

    def test_garbage_journal_refused_without_execution(self):
        guardian.journal_write(self.lease, {"format": 1, "phase": "UNKNOWN"})
        result = self.subprocess_run()
        self.assertEqual(result.returncode, 2)
        self.assertEqual(recovery.read_private(self.host)["completed_steps"], [])

    def test_mock_systemd_template_cannot_start_live_services(self):
        unit = UNIT.read_text()
        self.assertIn("Restart=on-failure", unit)
        self.assertIn("PrivateDevices=yes", unit)
        self.assertIn("--mock-lease", unit)
        self.assertIn("--mock-snapshot", unit)
        self.assertIn("--mock-host", unit)
        self.assertNotIn("WantedBy=", unit)
        self.assertNotIn("BindsTo=openrgb", unit)
        self.assertNotIn("Requires=openrgb", unit)
        self.assertNotIn("systemctl", unit)
        self.assertNotIn("sudo ", unit)


if __name__ == "__main__":
    unittest.main()
