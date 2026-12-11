"""Independent watchdog crash/timeout tests. No real service or device calls."""
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

FILE = Path(__file__).with_name("rgb_pilot_guardian.py")
spec = importlib.util.spec_from_file_location("rgb_pilot_guardian", FILE)
module = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = module
spec.loader.exec_module(module)


class GuardianTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        os.chmod(self.root, 0o700)
        self.journal = self.root / "lease.json"
        self.owner = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(10)"])
        self.addCleanup(self.stop_owner)

    def stop_owner(self):
        if self.owner.poll() is None:
            self.owner.terminate()
            try:
                self.owner.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.owner.kill()
                self.owner.wait(timeout=2)

    def start_guardian(self):
        return subprocess.Popen(
            [sys.executable, str(FILE), "--mock-watch", str(self.journal)],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True
        )

    def test_owner_crash_requests_recovery_independently(self):
        module.make_mock_journal(self.journal, self.owner.pid, 3.0, "testsession001")
        guardian = self.start_guardian()
        self.owner.kill()
        self.owner.wait(timeout=2)
        out, err = guardian.communicate(timeout=3)
        self.assertEqual(guardian.returncode, 0, err)
        self.assertIn("RECOVERY_REQUESTED", out)
        data = module.journal_read(self.journal)
        self.assertEqual(data["phase"], "RECOVERY_REQUESTED")
        self.assertEqual(data["reason"], "owner_exit")

    def test_expiry_requests_recovery_even_if_owner_lives(self):
        module.make_mock_journal(self.journal, self.owner.pid, 0.12, "testsession002")
        guardian = self.start_guardian()
        out, err = guardian.communicate(timeout=3)
        self.assertEqual(guardian.returncode, 0, err)
        self.assertIsNone(self.owner.poll())
        self.assertEqual(module.journal_read(self.journal)["reason"], "lease_expiry")

    def test_normal_close_has_no_recovery_request(self):
        module.make_mock_journal(self.journal, self.owner.pid, 3.0, "testsession003")
        data = module.journal_read(self.journal)
        data["phase"] = "CLOSED"
        module.journal_write(self.journal, data)
        guardian = self.start_guardian()
        out, err = guardian.communicate(timeout=3)
        self.assertEqual(guardian.returncode, 0, err)
        self.assertIn("CLOSED", out)
        self.assertEqual(module.journal_read(self.journal)["phase"], "CLOSED")

    def test_detect_reused_pid_identity(self):
        module.make_mock_journal(self.journal, self.owner.pid, 3.0, "testsession004")
        data = module.journal_read(self.journal)
        data["start_ticks"] = str(int(data["start_ticks"]) + 1)
        module.journal_write(self.journal, data)
        self.assertEqual(module.watch_test_journal(self.journal), "RECOVERY_REQUESTED")
        self.assertEqual(module.journal_read(self.journal)["reason"], "owner_exit")

    def test_reject_unsafe_journal_permissions(self):
        module.make_mock_journal(self.journal, self.owner.pid, 1.0, "testsession005")
        self.journal.chmod(0o644)
        with self.assertRaises(module.JournalError):
            module.journal_read(self.journal)

    def test_reject_symlink(self):
        module.make_mock_journal(self.journal, self.owner.pid, 1.0, "testsession006")
        link = self.root / "symlink.json"
        link.symlink_to(self.journal)
        with self.assertRaises(OSError):
            module.journal_read(link)

    def test_reject_invalid_state(self):
        module.make_mock_journal(self.journal, self.owner.pid, 1.0, "testsession007")
        data = module.journal_read(self.journal)
        data["phase"] = "UNSAFE"
        module.journal_write(self.journal, data)
        with self.assertRaises(module.JournalError):
            module.journal_read(self.journal)

    def test_no_real_execution_cli(self):
        response = subprocess.run(
            [sys.executable, str(FILE), "--help"], capture_output=True,
            text=True, timeout=3
        )
        self.assertEqual(response.returncode, 0)
        self.assertNotIn("--execute", response.stdout)
        self.assertIn("--mock-watch", response.stdout)


if __name__ == "__main__":
    unittest.main()
