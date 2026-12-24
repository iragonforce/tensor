#!/usr/bin/env python3
"""Regression tests for bounded, SSD-only VFS process monitoring."""
import importlib.util
import json
import os
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[2] / (
    "user/.config/quickshell/tensor/scripts/ssd-vfs-collector.py"
)
spec = importlib.util.spec_from_file_location("tensor_ssd_vfs_collector", SOURCE)
vfs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vfs)


class SSDTracerTests(unittest.TestCase):
    def test_obtain_ids_from_mounted_ssds_only(self):
        disks = {"blockdevices": [
            {"name": "nvme0n1", "type": "disk", "rota": False,
             "mountpoints": [],
             "children": [{"mountpoints": ["/", "/home"]}]},
            {"name": "nvme1n1", "type": "disk", "rota": False,
             "mountpoints": [],
             "children": [{"mountpoints": ["/home/iragonforce/data"]}]},
            {"name": "sda", "type": "disk", "rota": True,
             "mountpoints": ["/media/rotating"]},
        ]}
        def fake_run(args, **kwargs):
            if args[0] == "lsblk":
                return SimpleNamespace(stdout=json.dumps(disks))
            self.assertEqual(args[0], "findmnt")
            fs = {
                "/": "0:33",
                "/home": "0:33",
                "/home/iragonforce/data": "0:57",
            }
            return SimpleNamespace(stdout=fs[args[3]] + "\n")

        with patch.object(vfs.subprocess, "run", side_effect=fake_run):
            self.assertEqual(vfs.monitored_filesystems(), {"33", "57"})

    def test_no_mounted_ssds_fails_closed(self):
        with patch.object(vfs.subprocess, "run",
                          return_value=SimpleNamespace(stdout='{"blockdevices":[]}')):
            with self.assertRaises(RuntimeError):
                vfs.monitored_filesystems()

    def test_bounded_history_admits_new_processes(self):
        history = {("R", "33", pid, "noise"): 1024 for pid in range(1, 15)}
        key1 = ("R", "33", 100, "long-reader")
        key2 = ("W", "57", 200, "long-writer")
        fresh = ("R", "57", 201, "brand-new")
        history[key1] = 10 * vfs.MIB
        history[key2] = 5 * vfs.MIB
        history[fresh] = 2 * vfs.MIB
        seen = {key: float(key[2]) for key in history}
        removed = vfs.prune_history(history, seen, limit=10, target=8)
        self.assertGreater(removed, 0)
        self.assertLessEqual(len(history), 8)
        self.assertEqual(set(history), set(seen))
        self.assertIn(key1, history)
        self.assertIn(key2, history)
        self.assertIn(fresh, history)

    def test_prune_noop_below_cap(self):
        history = {("R", "33", 1, "demux"): vfs.MIB}
        seen = {next(iter(history)): 1.0}
        self.assertEqual(vfs.prune_history(history, seen), 0)
        self.assertEqual(len(history), 1)

    def test_current_writer_displaces_idle_session_leaders(self):
        history = {("W", "33", pid, f"old{pid}"): vfs.MIB for pid in range(1, 8)}
        key = ("W", "33", 99, "active")
        history[key] = 4096
        leaders = vfs.snapshot(history, {key: 4096}, 0.5)["33"]["topWrites"]
        self.assertEqual(len(leaders), 5)
        self.assertEqual(leaders[0]["name"], "active")
        self.assertGreater(leaders[0]["rateMiBps"], 0)

    def test_aggregate_before_ranking_and_separate_drives_and_directions(self):
        rows = {("R", "33", pid, "python"): vfs.MIB for pid in range(12, 20)}
        rows.update({("R", "33", pid, f"app{pid}"): 2 * vfs.MIB for pid in range(5)})
        rows["W", "33", 12, "python"] = vfs.MIB
        rows["R", "57", 12, "python"] = 3 * vfs.MIB
        result = vfs.snapshot(rows, rows, 0.5)
        group = result["33"]["topReads"][0]
        self.assertEqual((group["name"], group["processCount"], group["rateMiBps"]), ("python", 8, 16))
        self.assertNotIn("pid", group)
        self.assertEqual(len(result["33"]["topReads"]), 5)
        self.assertEqual(result["33"]["topWrites"][0]["totalMiB"], 1)
        self.assertEqual(result["57"]["topReads"][0]["totalMiB"], 3)

    def test_idle_pid_remains_visible(self):
        key = ("R", "57", 578839, "demux")
        rows = vfs.snapshot({key: 7 * vfs.MIB}, {}, .5)
        self.assertEqual(rows["57"]["topReads"][0]["rateMiBps"], 0.0)
        self.assertEqual(rows["57"]["topReads"][0]["totalMiB"], 7)

    def test_parser_rejects_zero_reads(self):
        self.assertIsNone(vfs.parse_row("R\t33\t123\tsome-app\t0\n"))
        self.assertEqual(vfs.parse_row("R\t57\t123\tdemux\t1024\n"),
                         ("R", "57", 123, "demux", 1024))


if __name__ == "__main__":
    unittest.main()
