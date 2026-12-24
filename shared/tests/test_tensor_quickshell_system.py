#!/usr/bin/env python3
"""Unit tests for Quickshell CPU and PSS/RSS process accounting."""
import importlib.util
import os
from pathlib import Path
import tempfile
import unittest
from collections import deque
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[2] / (
    "user/.config/quickshell/tensor/scripts/system-status.py"
)
spec = importlib.util.spec_from_file_location("tensor_quickshell_system", SOURCE)
system = importlib.util.module_from_spec(spec)
spec.loader.exec_module(system)


class SystemWatcherTests(unittest.TestCase):
    def test_load_and_boot_seconds(self):
        with patch.object(system.os, "getloadavg", return_value=(1.5, 2, 3)), \
             patch.object(system.time, "clock_gettime", return_value=90061.4) as clock:
            self.assertEqual(system.system_load(), {"load": [1.5, 2, 3], "uptimeSeconds": 90061})
            clock.assert_called_once_with(system.time.CLOCK_BOOTTIME)

    def test_parse_proc_stat_with_parentheses_and_spaces(self):
        fields = ["S"] + ["0"] * 40
        fields[11] = "75"
        fields[12] = "25"
        fields[19] = "12345"
        fields[21] = "15"
        raw = "234 (main (worker) thread) " + " ".join(fields)
        self.assertEqual(
            system.parse_proc_stat(raw),
            (234, "main (worker) thread", 100, 12345, 15)
        )

    def test_parse_bad_proc_stat(self):
        with self.assertRaises(ValueError):
            system.parse_proc_stat("123 broken")

    def test_cpu_rolling_average_and_pid_reuse(self):
        a = (42, 100)
        b = (42, 200)
        old = {a: {"pid": 42, "name": "old", "start": 100, "ticks": 10}}
        latest = {b: {"pid": 42, "name": "new", "start": 200, "ticks": 100}}
        samples = {a: deque([(4.5, 200)])}
        rows = system.update_cpu(old, latest, 0.5, 100, 16, samples, 5)
        self.assertEqual(rows, [])
        self.assertNotIn(a, samples)

        second = {b: {"pid": 42, "name": "new", "start": 200, "ticks": 150}}
        rows = system.update_cpu(latest, second, 0.5, 100, 16, samples, 5.5)
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["cpuPercent"], 100.0)

    def test_top_memory_uses_pss_and_explicit_rss_fallback(self):
        current = {
            (1, 11): {"pid": 1, "start": 11, "name": "pss",
                      "rssBytes": 250 * system.MIB},
            (2, 12): {"pid": 2, "start": 12, "name": "rss",
                      "rssBytes": 100 * system.MIB},
        }
        def fake_pss(pid):
            return 200 * system.MIB if pid == 1 else None
        with patch.object(system, "pss_bytes", side_effect=fake_pss):
            rows = system.memory_top(current)
        self.assertEqual([row["method"] for row in rows], ["PSS", "RSS"])
        self.assertEqual([row["memoryBytes"] for row in rows],
                         [200 * system.MIB, 100 * system.MIB])

    def test_meminfo_available_and_swap(self):
        content = (
            "MemTotal: 1000000 kB\nMemFree: 100000 kB\n"
            "MemAvailable: 400000 kB\nCached: 100000 kB\n"
            "SwapTotal: 500000 kB\nSwapFree: 300000 kB\n"
            "SReclaimable: 20000 kB\nBuffers: 10000 kB\n"
        )
        with tempfile.TemporaryDirectory() as temp:
            (Path(temp) / "meminfo").write_text(content)
            with patch.object(system, "PROC", Path(temp)):
                result = system.meminfo()
        self.assertEqual(result["usedPercent"], 60.0)
        self.assertEqual(result["swapUsedBytes"], 200000 * 1024)
        self.assertEqual(result["cachedBytes"], 120000 * 1024)

    @patch.dict(system.os.environ, {"HYPRLAND_INSTANCE_SIGNATURE": "session"})
    def test_gpu_skips_nvidia_on_display_standby(self):
        from types import SimpleNamespace
        with patch.object(system.subprocess, "run", return_value=SimpleNamespace(
                stdout='[{"name":"DP-5","dpmsStatus":false,"disabled":false}]')) as run:
            result = system.gpu_snapshot()
        self.assertFalse(result["available"])
        self.assertEqual(run.call_count, 1)
        self.assertEqual(run.call_args.args[0][0], "hyprctl")

    def test_gpu_rankings_separate_utilization_and_memory(self):
        sample = ("# gpu pid type sm mem fb ccpm command\n"
                  "# Idx # C/G % % MB MB name\n"
                  "0 10 G 35 4 100 - renderer\n"
                  "0 11 C - - 500 - idle worker\n")
        ranked = system.gpu_leaders(sample)
        self.assertEqual([row["pid"] for row in ranked["sm"]], [10])
        self.assertEqual(ranked["vram"][0]["name"], "idle worker")
        self.assertIsNone(ranked["vram"][0]["sm"])

    @patch.dict(system.os.environ, {"HYPRLAND_INSTANCE_SIGNATURE": "session"})
    def test_gpu_samples_only_after_awake_display(self):
        from types import SimpleNamespace
        def answer(args, **kwargs):
            if args[0] == "hyprctl":
                return SimpleNamespace(stdout='[{"name":"DP-5","dpmsStatus":true,"disabled":false}]')
            return SimpleNamespace(stdout="54, 28, 1743, 12227\n")
        with patch.object(system.subprocess, "run", side_effect=answer) as run:
            result = system.gpu_snapshot()
        self.assertEqual(run.call_count, 3)
        self.assertEqual(run.call_args.args[0][1], "pmon")
        self.assertTrue(result["available"])
        self.assertEqual(result["temperatureC"], 54)
        self.assertEqual(result["utilizationPercent"], 28)
        self.assertEqual(result["totalMiB"], 12227)

    @patch.dict(system.os.environ, {"HYPRLAND_INSTANCE_SIGNATURE": ""})
    def test_gpu_resolves_single_instance_without_session_environment(self):
        from types import SimpleNamespace
        responses = [SimpleNamespace(stdout=value) for value in (
            '[{"instance":"session"}]', '[{"dpmsStatus":true}]', '51, 29, 5260, 12227\n', '',
        )]
        with patch.object(system.subprocess, "run", side_effect=responses) as run:
            result = system.gpu_snapshot()
        self.assertTrue(result["available"])
        self.assertEqual(run.call_args_list[1].args[0],
                         ["hyprctl", "-j", "-i", "session", "monitors"])

    @patch.dict(system.os.environ, {"HYPRLAND_INSTANCE_SIGNATURE": ""})
    def test_gpu_rejects_ambiguous_instance_without_querying_nvidia(self):
        from types import SimpleNamespace
        with patch.object(system.subprocess, "run", return_value=SimpleNamespace(
                stdout='[{"instance":"first"},{"instance":"second"}]')) as run:
            result = system.gpu_snapshot()
        self.assertFalse(result["available"])
        self.assertEqual(run.call_count, 1)
        self.assertEqual(run.call_args.args[0], ["hyprctl", "-j", "instances"])

    def test_gpu_hyprland_unavailable_fails_closed(self):
        with patch.object(system.subprocess, "run", side_effect=OSError("socket unavailable")) as run:
            result = system.gpu_snapshot()
        self.assertFalse(result["available"])
        self.assertIsNone(result["temperatureC"])
        self.assertEqual(run.call_count, 1)

    def test_atomic_publish(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "nested" / "system.json"
            system.publish(path, {"cpu": {"usagePercent": 17}})
            self.assertIn('"usagePercent":17', path.read_text())
            self.assertFalse(path.with_name(path.name + ".tmp").exists())


if __name__ == "__main__":
    unittest.main()
