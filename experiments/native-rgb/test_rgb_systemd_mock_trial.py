"""Offline tests for the opt-in transient systemd mock trial.

These tests NEVER invoke systemd-run, systemctl, or real hardware.
"""
import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

BASE = Path(__file__).resolve().parent
FILE = BASE / "rgb_systemd_mock_trial.py"
spec = importlib.util.spec_from_file_location("rgb_systemd_mock_trial", FILE)
trial = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = trial
spec.loader.exec_module(trial)


class SystemdMockTrialTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.root.chmod(0o700)

    def test_command_runs_only_mock_supervisor(self):
        command = trial.build_command("tensor-rgb-mock-a1b2c3.service",
                                      self.root, inject=False)
        self.assertEqual(command[0], "systemd-run")
        self.assertIn("--user", command)
        self.assertIn("--wait", command)
        self.assertIn("--collect", command)
        self.assertIn("--property=Restart=on-failure", command)
        self.assertIn("--property=PrivateDevices=yes", command)
        self.assertIn("--property=ProtectSystem=strict", command)
        self.assertIn("--property=NoNewPrivileges=yes", command)
        self.assertIn("--property=RestrictAddressFamilies=AF_UNIX", command)
        self.assertIn("--property=ReadWritePaths=" + str(self.root), command)
        self.assertIn(str(trial.SUPERVISOR), command)
        self.assertIn("--mock-lease", command)
        self.assertIn("--mock-snapshot", command)
        self.assertIn("--mock-host", command)
        self.assertNotIn("openrgb.service", command)
        self.assertNotIn("openlinkhub.service", command)
        self.assertNotIn("/dev/i2c-8", command)
        self.assertNotIn("--live", command)
        self.assertNotIn("--sudo", command)

    def test_injection_is_mock_failure_only(self):
        command = trial.build_command("tensor-rgb-mock-a1b2c3.service",
                                      self.root, inject=True)
        self.assertEqual(command[-2:],
                         ["--mock-fail-after-recovery-step", "start_mock_openrgb"])

    def test_reject_wrong_unit_name(self):
        for name in ("openrgb.service", "openlinkhub.service",
                     "tensor-rgb-persistence.service", "random.service"):
            with self.subTest(name=name):
                with self.assertRaises(trial.TrialError):
                    trial.build_command(name, self.root, inject=False)

    def test_fixture_contains_only_mock_states(self):
        import os
        owner_id = trial.guardian.process_identity(os.getpid())
        self.assertIsNotNone(owner_id)
        trial.setup_fixtures(self.root, os.getpid(), "mock-test-session-00001")
        lease = trial.guardian.journal_read(self.root / "lease.json")
        snapshot = trial.recovery.read_private(self.root / "snapshot.json")
        host = trial.recovery.read_private(self.root / "host.json")
        self.assertEqual(lease["session"], "mock-test-session-00001")
        self.assertEqual(snapshot["devices"]["ram_0x19"]["mode"], "Rain")
        self.assertEqual(snapshot["devices"]["ram_0x1b"]["mode"], "Rain")
        self.assertEqual(snapshot["devices"]["ram_0x19"]["colors"][0],
                         [10, 20, 30])
        self.assertTrue(host["openlinkhub_running"])
        self.assertEqual(host["cooling_owner"], "OpenLinkHub")
        self.assertTrue(host["native_writer_running"])  # a boolean, not process

    def test_baseline_status_only_uses_is_active(self):
        class Fake:
            returncode = 0
            stdout = "active\n"
            stderr = ""
        with patch.object(trial.subprocess, "run", return_value=Fake()) as call:
            result = trial.baseline_status()
        self.assertEqual(len(call.call_args_list), 3)
        self.assertEqual(set(result.values()), {"active"})
        for call_args in call.call_args_list:
            args = call_args.args[0]
            self.assertEqual(args[0], "systemctl")
            self.assertIn("is-active", args)
            self.assertNotIn("stop", args)
            self.assertNotIn("restart", args)
            self.assertNotIn("disable", args)

    def test_root_refused_before_services(self):
        with patch.object(trial.os, "geteuid", return_value=0):
            with patch.object(sys, "argv", ["rgb_systemd_mock_trial.py",
                                            "--run-mock"]):
                with patch.object(trial, "ensure_baseline") as baseline:
                    result = trial.main()
        self.assertEqual(result, 2)
        baseline.assert_not_called()

    def test_no_opt_in_does_not_touch_services(self):
        with patch.object(sys, "argv", ["rgb_systemd_mock_trial.py"]):
            with patch.object(trial, "ensure_baseline") as baseline:
                result = trial.main()
        self.assertEqual(result, 0)
        baseline.assert_not_called()


if __name__ == "__main__":
    unittest.main()
