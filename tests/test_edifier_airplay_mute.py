#!/usr/bin/env python3
"""Unit tests for the Edifier AirPlay mute hook; never touch real audio."""
import importlib.util
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

SCRIPT = (
    Path(__file__).resolve().parents[1]
    / "user/.local/libexec/edifier-airplay-mute.py"
)
spec = importlib.util.spec_from_file_location("edifier_airplay_mute", SCRIPT)
assert spec is not None and spec.loader is not None
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


class TestAirPlayVolumeInput(unittest.TestCase):
    def test_mute_at_exact_zero(self):
        for s in ("-144", "-144.0", "-144.00"):
            with self.subTest(value=s):
                self.assertTrue(mod.sink_should_be_muted(s))

    def test_nonzero_airplay_values_unmute(self):
        for s in ("-30", "-29.99", "-28.12", "-15", "-0.001", "0", "-0"):
            with self.subTest(value=s):
                self.assertFalse(mod.sink_should_be_muted(s))

    def test_reject_malformed_and_outside_range(self):
        for s in ("", "hi", "NaN", "Infinity", "-144.01", "-143.99", "-31", "0.01", "1"):
            with self.subTest(value=s):
                with self.assertRaises(ValueError):
                    mod.sink_should_be_muted(s)


class TestMuteHook(unittest.TestCase):
    @patch.object(mod.subprocess, "run")
    def test_exact_zero_mutes_only_edifier(self, run):
        self.assertEqual(mod.main(["-144.00"]), 0)
        run.assert_called_once_with(
            [mod.PACTL, "set-sink-mute", mod.EDIFIER_SINK, "1"],
            check=True, timeout=3,
        )

    @patch.object(mod.subprocess, "run")
    def test_nonzero_unmutes_only_edifier(self, run):
        self.assertEqual(mod.main(["-24.38"]), 0)
        run.assert_called_once_with(
            [mod.PACTL, "set-sink-mute", mod.EDIFIER_SINK, "0"],
            check=True, timeout=3,
        )

    @patch.object(mod.subprocess, "run")
    def test_invalid_command_never_calls_pactl(self, run):
        self.assertEqual(mod.main(["1"]), 2)
        self.assertEqual(mod.main([]), 2)
        self.assertEqual(mod.main(["-144", "x"]), 2)
        run.assert_not_called()

    @patch.object(mod.subprocess, "run", side_effect=subprocess.CalledProcessError(1, "pactl"))
    def test_pactl_failure_is_reported(self, run):
        self.assertEqual(mod.main(["-144"]), 1)
        run.assert_called_once()

    @patch.object(mod.subprocess, "run", side_effect=subprocess.TimeoutExpired("pactl", 3))
    def test_pactl_timeout_is_reported(self, run):
        self.assertEqual(mod.main(["-144"]), 1)
        run.assert_called_once()


if __name__ == "__main__":
    unittest.main()
