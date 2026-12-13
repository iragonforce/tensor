#!/usr/bin/env python3
"""Regression checks for safe CRLF .desktop normalization."""
import importlib.util
import os
from pathlib import Path
import stat
import tempfile
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[2] / (
    "user/.config/quickshell/tensor/scripts/diagnose-desktop-crlf.py"
)
spec = importlib.util.spec_from_file_location("quickshell_crlf", SOURCE)
crlf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(crlf)


class DesktopEntryCRLFTests(unittest.TestCase):
    def test_only_user_launcher_roots_are_eligible(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            owned = home / ".local/share/applications/app.desktop"
            managed = home / ".local/share/flatpak/exports/share/applications/pkg.desktop"
            owned.parent.mkdir(parents=True)
            managed.parent.mkdir(parents=True)
            owned.write_bytes(crlf.CRLF_HEADER + b"Name=Test\r\n")
            managed.write_bytes(crlf.CRLF_HEADER + b"Name=Pkg\r\n")
            self.assertTrue(crlf.eligible(owned, home))
            self.assertFalse(crlf.eligible(managed, home))

    def test_only_crlf_line_endings_are_changed(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "entry.desktop"
            original = crlf.CRLF_HEADER + b"Name=Hello\r\nExec=env FOO=bar\r\n"
            path.write_bytes(original)
            path.chmod(0o755)
            self.assertTrue(crlf.repair(path, original))
            self.assertEqual(path.read_bytes(),
                             b"[Desktop Entry]\nName=Hello\nExec=env FOO=bar\n")
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o755)
            self.assertEqual(list(Path(tmp).glob(".desktop-crlf-*")), [])

    def test_no_repair_without_exact_bad_header(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "good.desktop"
            data = b"[Desktop Entry]\nName=Good\n"
            path.write_bytes(data)
            self.assertFalse(crlf.repair(path, data))
            self.assertEqual(path.read_bytes(), data)

    def test_skip_symlinks(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            owned = home / ".config/autostart/a.desktop"
            owned.parent.mkdir(parents=True)
            owned.write_bytes(crlf.CRLF_HEADER)
            link = home / ".config/autostart/link.desktop"
            link.symlink_to(owned)
            self.assertFalse(crlf.eligible(link, home))

    def test_read_only_is_default(self):
        import argparse
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn('parser.add_argument("--fix-user", action="store_true"', source)
        self.assertIn("if args.fix_user and eligible(path, home)", source)
        self.assertIn("os.replace(tempname, path)", source)


if __name__ == "__main__":
    unittest.main()
