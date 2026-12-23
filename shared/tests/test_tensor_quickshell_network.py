#!/usr/bin/env python3
"""Regress Quickshell's unprivileged 500 ms network collector."""
import importlib.util
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[2] / (
    "user/.config/quickshell/tensor/scripts/network-status.py"
)
spec = importlib.util.spec_from_file_location("tensor_network_status", SOURCE)
net = importlib.util.module_from_spec(spec)
spec.loader.exec_module(net)


class NetworkCollectorTests(unittest.TestCase):
    def test_waybar_compatible_bits_per_second(self):
        self.assertEqual(net.format_bps(0), "0.0 Kb/s")
        self.assertEqual(net.format_bps(125_000 * 8), "1.0 Mb/s")
        self.assertEqual(net.format_bps(1_000_000_000), "1.0 Gb/s")
        self.assertEqual(net.format_bps(None), "…")

    def test_readable_byte_totals(self):
        self.assertEqual(net.format_bytes(0), "0 B")
        self.assertEqual(net.format_bytes(1024), "1.0 KiB")
        self.assertEqual(net.format_bytes(2 * 1024**2), "2.0 MiB")

    def test_choose_lowest_metric_default_route(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name in ("wlan0", "enp5s0"):
                (Path(tmp) / name).mkdir()
            routes = [
                {"dst": "default", "dev": "wlan0", "metric": 600},
                {"dst": "default", "dev": "enp5s0", "metric": 100},
            ]
            with patch.object(net, "SYS_CLASS_NET", Path(tmp)):
                with patch.object(net.subprocess, "run", return_value=SimpleNamespace(
                        stdout=json.dumps(routes))):
                    self.assertEqual(net.default_interface(), "enp5s0")

    def test_ipv6_fallback_when_no_ipv4_route(self):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "enp5s0").mkdir()

            def command(args, **kwargs):
                if "-4" in args:
                    return SimpleNamespace(stdout="[]")
                return SimpleNamespace(stdout='[{"dev":"enp5s0"}]')

            with patch.object(net, "SYS_CLASS_NET", Path(tmp)):
                with patch.object(net.subprocess, "run", side_effect=command):
                    self.assertEqual(net.default_interface(), "enp5s0")

    def test_no_default_route_reports_offline(self):
        with patch.object(net.subprocess, "run", return_value=SimpleNamespace(stdout="[]")):
            self.assertIsNone(net.default_interface())

    def test_sample_rates_and_interface_switch(self):
        before = {"rx_bytes": 100, "tx_bytes": 200}
        _, _, _, _, state = net.sample_rates("eth0", before, None, 5.0)
        current = {"rx_bytes": 125100, "tx_bytes": 25200}
        down, up, rx, tx, updated = net.sample_rates("eth0", current, state, 5.5)
        self.assertEqual((down, up), (2_000_000, 400_000))
        self.assertEqual((rx, tx), (125000, 25000))
        self.assertEqual(updated[0], "eth0")

        down, up, rx, tx, _ = net.sample_rates("wlan0", current, updated, 6.0)
        self.assertIsNone(down)
        self.assertIsNone(up)
        self.assertEqual((rx, tx), (0, 0))

    def test_counter_reset_discards_bad_deltas(self):
        _, _, _, _, state = net.sample_rates(
            "eth0", {"rx_bytes": 300, "tx_bytes": 500}, None, 1.0)
        down, up, rx, tx, _ = net.sample_rates(
            "eth0", {"rx_bytes": 100, "tx_bytes": 20}, state, 1.5)
        self.assertEqual((down, up, rx, tx), (None, None, 0, 0))

    def test_persistent_physical_totals(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "totals.json"
            data = net.load_totals(path, "boot1")
            net.account(data, "eth0", 900, 100)
            net.atomic_publish(path, data)
            data = net.load_totals(path, "boot1")
            net.account(data, "eth0", 1000, 120)
            net.account(data, "wlan0", 3, 4)
            self.assertEqual(data["session"], [1003, 124])
            net.account(data, "eth0", 2, 5)
            net.atomic_publish(path, data)
            data = net.load_totals(path, "boot2")
            net.account(data, "eth0", 25, 7)
            self.assertEqual(data["life"], [1030, 136])
            self.assertEqual(data["session"], [25, 7])
            path.write_text("not JSON")
            self.assertIsNone(net.load_totals(path, "boot2"))

    def test_read_linux_interface_counters(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp) / "enp5s0"
            stats = base / "statistics"
            stats.mkdir(parents=True)
            for key in net.COUNTERS:
                (stats / key).write_text("42\n")
            (base / "operstate").write_text("up\n")
            (base / "carrier").write_text("1\n")
            with patch.object(net, "SYS_CLASS_NET", Path(tmp)):
                counters = net.read_counters("enp5s0")
            self.assertEqual(counters["rx_bytes"], 42)
            self.assertTrue(counters["carrier"])

    def test_atomic_snapshot_write(self):
        with tempfile.TemporaryDirectory() as tmp:
            state = Path(tmp) / "nested" / "network.json"
            net.atomic_publish(state, {"online": True, "interface": "eth0"})
            self.assertEqual(json.loads(state.read_text())["interface"], "eth0")
            self.assertFalse(state.with_name("network.json.tmp").exists())


if __name__ == "__main__":
    unittest.main()
