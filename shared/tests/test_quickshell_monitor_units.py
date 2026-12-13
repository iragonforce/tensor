#!/usr/bin/env python3
"""Systemd user-unit naming and exact collector wiring regression checks."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
UNITS = ROOT / "user/.config/systemd/user"
DIAGNOSTIC = ROOT / "user/.config/quickshell/tensor/scripts/diagnose-quickshell-monitors.sh"


class UserUnitRenameTest(unittest.TestCase):
    def test_renamed_units_preserve_collectors(self):
        for kind in ("system", "ssd", "network"):
            path = UNITS / f"quickshell-{kind}.service"
            self.assertTrue(path.is_file(), str(path))
            self.assertFalse((UNITS / f"tensor-{kind}-monitor.service").exists())
            source = path.read_text(encoding="utf-8")
            self.assertIn(
                f"ExecStart=/usr/bin/python3 -u %h/.config/quickshell/tensor/scripts/{kind}-status.py",
                source,
            )
            self.assertIn(f"--state-file %t/tensor-{kind}-status.json", source)
            self.assertIn("NoNewPrivileges=yes", source)
            self.assertIn("WantedBy=default.target", source)

    def test_diagnostic_uses_new_names(self):
        source = DIAGNOSTIC.read_text(encoding="utf-8")
        for kind in ("system", "ssd", "network"):
            self.assertIn(f"quickshell-{kind}.service", source)
            self.assertNotIn(f"tensor-{kind}-monitor.service", source)


if __name__ == "__main__":
    unittest.main()
