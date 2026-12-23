#!/usr/bin/env python3
"""Regression tests for Quickshell SSD VFS superblock mapping."""
import importlib.util
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from types import SimpleNamespace

SOURCE = Path(__file__).resolve().parents[2] / (
    "user/.config/quickshell/tensor/scripts/ssd-status.py"
)
spec = importlib.util.spec_from_file_location("tensor_ssd_status", SOURCE)
ssd = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ssd)


class SsdVfsMountMappingTests(unittest.TestCase):
    def test_user_io_delta_groups_workers_but_not_reused_pids(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            def sample(pid, start, count):
                p = root / str(pid)
                p.mkdir(exist_ok=True)
                (p / "stat").write_text(f"{pid} (worker) S " + "0 " * 18 + str(start))
                (p / "io").write_text(f"read_bytes: {count}\nwrite_bytes: {count * 2}\n")
            for pid in (1, 2, 3):
                sample(pid, 4, 0)
            rows, old = ssd.user_io({}, 1, root)
            self.assertEqual(rows, [])
            for pid in (1, 2, 3):
                sample(pid, 4 if pid != 3 else 8, ssd.MIB)
            rows, _ = ssd.user_io(old, 0.5, root)
            self.assertEqual(rows, [{"name": "worker", "read": 4.0, "write": 8.0}])

    def test_findmnt_root_superblock_id(self):
        with patch.object(ssd.subprocess, "run", return_value=SimpleNamespace(stdout="0:33\n")) as run:
            self.assertEqual(ssd.mounted_vfs_id("/"), "33")
            run.assert_called_once()
            self.assertEqual(run.call_args.args[0][:4],
                             ["findmnt", "--kernel", "--target", "/"])

    def test_findmnt_second_btrfs_superblock_id(self):
        with patch.object(ssd.subprocess, "run", return_value=SimpleNamespace(stdout="0:57\n")):
            self.assertEqual(ssd.mounted_vfs_id("/home/iragonforce/data"), "57")

    def test_mount_id_uses_linux_dev_encoding(self):
        with patch.object(ssd.subprocess, "run", return_value=SimpleNamespace(stdout="259:2\n")):
            self.assertEqual(ssd.mounted_vfs_id("/mnt/test"), str(os.makedev(259, 2)))

    def test_missing_or_failed_mount_lookup_is_not_guessed(self):
        self.assertIsNone(ssd.mounted_vfs_id(None))
        with patch.object(ssd.subprocess, "run", side_effect=subprocess.CalledProcessError(1, "findmnt")):
            self.assertIsNone(ssd.mounted_vfs_id("/missing"))

    def test_traced_sources_match_both_ssds(self):
        first = {"name": "elephant (1299)", "rateMiBps": 0.0}
        second = {"name": "demux (578839)", "rateMiBps": 7.1}
        reports = [
            {"device": "nvme0n1", "mount": "/", "logicalFsId": "33",
             "topReads": [], "topWrites": []},
            {"device": "nvme1n1", "mount": "/home/iragonforce/data",
             "logicalFsId": "57", "topReads": [], "topWrites": []},
        ]
        traced = {"filesystems": {
            "33": {"topReads": [], "topWrites": [first]},
            "57": {"topReads": [second], "topWrites": []},
        }}
        self.assertEqual(ssd.apply_vfs_trace(reports, traced), 2)
        self.assertEqual(reports[0]["topWrites"], [first])
        self.assertEqual(reports[1]["topReads"], [second])

    def test_unmatched_filesystem_does_not_use_other_drives_sources(self):
        reports = [
            {"device": "nvme0n1", "logicalFsId": "36",
             "topReads": [{"name": "old group"}], "topWrites": []},
        ]
        self.assertEqual(ssd.apply_vfs_trace(reports, {"filesystems": {"33": {}}}), 0)
        self.assertEqual(reports[0]["topReads"], [])


if __name__ == "__main__":
    unittest.main()
