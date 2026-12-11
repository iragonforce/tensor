#!/usr/bin/env python3
"""Offline-only handoff/recovery model for Tensor RGB takeover design.

There is intentionally NO subprocess, filesystem, network, USB, I2C, SDK,
systemctl, or hardware code here. This file defines a state-machine model,
not a runnable service orchestrator or watchdog.
"""
from __future__ import annotations

from dataclasses import dataclass, field


class PilotFault(RuntimeError):
    pass


@dataclass
class SimulatedHost:
    """One model instance; no real host side effects."""
    persistence_running: bool = True
    openrgb_running: bool = True
    watchdog_armed: bool = False
    pilot_snapshot_verified: bool = False
    standby_blocked: bool = False
    native_writer_running: bool = False
    original_modes_restored: bool = False
    completed: bool = False
    operations: list[str] = field(default_factory=list)
    fail_on: str | None = None
    failed_once: bool = False

    def action(self, step: str) -> None:
        self.operations.append(step)
        # Fail once so the independent restoration path can be exercised.
        if self.fail_on == step and not self.failed_once:
            self.failed_once = True
            raise PilotFault(f"simulated failure during {step}")

    def invariant(self) -> None:
        if self.native_writer_running and (
            self.openrgb_running or self.persistence_running
            or not self.watchdog_armed or not self.pilot_snapshot_verified
            or not self.standby_blocked
        ):
            raise AssertionError("native writer lacks exclusive guarded ownership")
        if not self.openrgb_running and not self.watchdog_armed:
            raise AssertionError("OpenRGB stopped without an independent watchdog")
        if not self.openrgb_running and not self.standby_blocked:
            raise AssertionError("standby access was not blocked during takeover")

    def recover(self) -> None:
        """Simulate independent recovery; watchdog stays armed on failure."""
        self.native_writer_running = False
        self.action("recovery_start_openrgb")
        self.openrgb_running = True
        if self.pilot_snapshot_verified:
            self.action("recovery_restore_modes")
            self.original_modes_restored = True
        self.action("recovery_start_persistence")
        self.persistence_running = True
        self.action("recovery_release_standby")
        self.standby_blocked = False
        self.action("recovery_disarm_watchdog")
        self.watchdog_armed = False
        self.invariant()

    def run(self) -> None:
        """Exercise a future design's ordering using booleans only."""
        if not self.persistence_running or not self.openrgb_running:
            raise PilotFault("baseline services must be active")
        try:
            self.action("arm_independent_watchdog")
            self.watchdog_armed = True
            self.action("block_visual_standby")
            self.standby_blocked = True
            self.action("capture_and_verify_fresh_snapshot")
            self.pilot_snapshot_verified = True
            self.action("stop_persistence")
            self.persistence_running = False
            self.action("stop_openrgb")
            self.openrgb_running = False
            self.invariant()
            self.action("begin_single_stick_native_write")
            self.native_writer_running = True
            self.invariant()
            self.action("end_native_write")
            self.native_writer_running = False
            self.action("recovery_start_openrgb")
            self.openrgb_running = True
            self.action("recovery_restore_modes")
            self.original_modes_restored = True
            self.action("recovery_start_persistence")
            self.persistence_running = True
            self.action("recovery_release_standby")
            self.standby_blocked = False
            self.action("recovery_disarm_watchdog")
            self.watchdog_armed = False
            self.invariant()
            self.completed = True
        except PilotFault:
            # The model of the independent guardian performs the rollback;
            # this is NOT a real guardian or guarantee of crash recovery.
            try:
                self.recover()
            except PilotFault:
                self.invariant()
                raise
            raise


def main() -> None:
    host = SimulatedHost()
    host.run()
    print("SIMULATED handoff steps:")
    for i, step in enumerate(host.operations, 1):
        print(f"  {i}. {step}")
    print("PASS: simulated services restored; no real services or devices accessed")
    print("LIVE HARDWARE WRITE GATE: BLOCKED (watchdog/lease not implemented)")


if __name__ == "__main__":
    main()
