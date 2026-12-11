"""Offline fault-injection tests for future native RGB service handoff."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location(
    "rgb_handoff_model", Path(__file__).with_name("rgb_handoff_model.py")
)
module = importlib.util.module_from_spec(spec)
# Dataclasses resolve annotations through sys.modules.
import sys
sys.modules[spec.name] = module
spec.loader.exec_module(module)

PHASES = [
    "capture_and_verify_fresh_snapshot",
    "arm_independent_watchdog",
    "block_visual_standby",
    "stop_persistence",
    "stop_openrgb",
    "begin_single_stick_native_write",
    "end_native_write",
]
RECOVERY_STEPS = [
    "recovery_start_openrgb",
    "recovery_restore_modes",
    "recovery_start_persistence",
    "recovery_release_standby",
    "recovery_disarm_watchdog",
]


class HandoffModelTest(unittest.TestCase):
    def assert_safe(self, host):
        self.assertTrue(host.openrgb_running)
        self.assertTrue(host.persistence_running)
        self.assertFalse(host.native_writer_running)
        self.assertFalse(host.watchdog_armed)
        self.assertFalse(host.standby_blocked)

    def test_successful_modelled_handoff(self):
        host = module.SimulatedHost()
        host.run()
        host.invariant()
        self.assertTrue(host.completed)
        self.assertTrue(host.original_modes_restored)
        self.assert_safe(host)
        self.assertLess(host.operations.index("arm_independent_watchdog"),
                        host.operations.index("stop_openrgb"))
        self.assertLess(host.operations.index("block_visual_standby"),
                        host.operations.index("capture_and_verify_fresh_snapshot"))
        self.assertLess(host.operations.index("capture_and_verify_fresh_snapshot"),
                        host.operations.index("stop_persistence"))
        self.assertLess(host.operations.index("recovery_restore_modes"),
                        host.operations.index("recovery_start_persistence"))

    def test_failures_at_each_phase_recover(self):
        for step in PHASES:
            with self.subTest(step=step):
                host = module.SimulatedHost(fail_on=step)
                with self.assertRaises(module.PilotFault):
                    host.run()
                self.assert_safe(host)
                self.assertFalse(host.completed)
                self.assertIn("recovery_start_openrgb", host.operations)

    def test_recovery_failure_keeps_watchdog_armed(self):
        # Model a recovery exception when OpenRGB is stopped.
        host = module.SimulatedHost()
        host.pilot_snapshot_verified = True
        host.watchdog_armed = True
        host.standby_blocked = True
        host.openrgb_running = False
        host.persistence_running = False
        host.fail_on = "recovery_start_openrgb"
        with self.assertRaises(module.PilotFault):
            host.recover()
        self.assertTrue(host.watchdog_armed)
        self.assertFalse(host.openrgb_running)

    def test_disallow_native_writer_with_openrgb_running(self):
        host = module.SimulatedHost(native_writer_running=True)
        with self.assertRaises(AssertionError):
            host.invariant()

    def test_disallow_stop_without_guard(self):
        host = module.SimulatedHost(openrgb_running=False)
        with self.assertRaises(AssertionError):
            host.invariant()

    def test_fail_closed_initial_state(self):
        host = module.SimulatedHost(openrgb_running=False)
        with self.assertRaises(module.PilotFault):
            host.run()


if __name__ == "__main__":
    unittest.main()
