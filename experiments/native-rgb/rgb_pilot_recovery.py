#!/usr/bin/env python3
"""Separate MOCK RGB restoration executor. JSON fixtures only, NEVER hardware.

No systemctl/OpenRGB, HID, I2C, cooling, or service-control functionality.
No production execution option. It is not an operational recovery service.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
from pathlib import Path
import stat
import sys
import time

import rgb_pilot_guardian as guardian

LED_COUNTS = {"ram_0x19": 10, "ram_0x1b": 10, "gpu_0x67": 4, "asus_hid": 13}
STEPS = ("stop_mock_writer", "start_mock_openrgb", "restore_mock_modes",
         "start_mock_persistence", "release_mock_standby")
SNAPSHOT_MAX_AGE_NS = 30_000_000_000


class RecoveryError(RuntimeError):
    pass


def read_private(path: Path) -> dict:
    guardian._checked_directory(path)
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid() or info.st_mode & 0o077:
            raise RecoveryError("mock file must be private regular file")
        with os.fdopen(fd, "rb", closefd=False) as stream:
            raw = stream.read(8193)
    finally:
        os.close(fd)
    if len(raw) > 8192:
        raise RecoveryError("mock file too large")
    try:
        value = json.loads(raw)
    except (ValueError, UnicodeError) as exc:
        raise RecoveryError("invalid mock JSON") from exc
    if not isinstance(value, dict) or value.get("format") != 1:
        raise RecoveryError("invalid mock file format")
    return value


def validate_snapshot(snapshot: dict, session: str, *, admission: bool = False) -> dict:
    """A fresh snapshot is required at pilot admission, never age out rollback.

    A later recovery must accept a matching protected snapshot even if more
    than 30 seconds elapsed. Real recovery additionally needs boot/session
    binding, not implemented here.
    """
    if snapshot.get("session") != session:
        raise RecoveryError("snapshot session mismatch")
    stamp = snapshot.get("captured_monotonic_ns")
    age_ns = time.monotonic_ns() - stamp if type(stamp) is int else -1
    if age_ns < 0:
        raise RecoveryError("invalid mock snapshot capture timestamp")
    if admission and age_ns > SNAPSHOT_MAX_AGE_NS:
        raise RecoveryError("snapshot too old for pilot admission")
    devices = snapshot.get("devices")
    if not isinstance(devices, dict) or set(devices) != set(LED_COUNTS):
        raise RecoveryError("mock snapshot device list mismatch")
    for name, count in LED_COUNTS.items():
        device = devices[name]
        if not isinstance(device, dict) or not isinstance(device.get("mode"), str) or \
           not device["mode"].strip() or len(device["mode"]) > 64:
            raise RecoveryError("original lighting mode missing")
        colors = device.get("colors")
        if not isinstance(colors, list) or len(colors) != count:
            raise RecoveryError("saved LED count differs")
        if any(not isinstance(rgb, list) or len(rgb) != 3 or any(
               type(channel) is not int or not 0 <= channel <= 255
               for channel in rgb) for rgb in colors):
            raise RecoveryError("bad saved LED color")
    return devices


def validate_host(host: dict, session: str) -> None:
    if host.get("session") != session or host.get("cooling_owner") != "OpenLinkHub" or \
       host.get("openlinkhub_running") is not True:
        raise RecoveryError("mock session or cooling owner mismatch")
    steps = host.get("completed_steps")
    if not isinstance(steps, list) or steps != list(STEPS[:len(steps)]):
        raise RecoveryError("bad recovery checkpoint")
    for name in ("native_writer_running", "openrgb_running",
                 "persistence_running", "standby_blocked"):
        if type(host.get(name)) is not bool:
            raise RecoveryError("invalid mock service state")


def complete(host: dict, devices: dict) -> bool:
    return (host["completed_steps"] == list(STEPS) and
            not host["native_writer_running"] and
            host["openrgb_running"] and host["persistence_running"] and
            not host["standby_blocked"] and
            host.get("restored_modes") ==
            {name: item["mode"] for name, item in devices.items()} and
            host.get("restored_colors") ==
            {name: item["colors"] for name, item in devices.items()})


def apply_mock(host: dict, step: str, devices: dict) -> None:
    if step == "stop_mock_writer":
        host["native_writer_running"] = False
    elif step == "start_mock_openrgb":
        if host["native_writer_running"]:
            raise RecoveryError("mock writer still owns hardware")
        host["openrgb_running"] = True
    elif step == "restore_mock_modes":
        if not host["openrgb_running"]:
            raise RecoveryError("mock OpenRGB unavailable")
        host["restored_modes"] = {name: data["mode"] for name, data in devices.items()}
        host["restored_colors"] = {name: data["colors"] for name, data in devices.items()}
    elif step == "start_mock_persistence":
        if host.get("restored_modes") != {name: data["mode"] for name, data in devices.items()}:
            raise RecoveryError("mock modes have not been restored")
        host["persistence_running"] = True
    elif step == "release_mock_standby":
        if not host["persistence_running"]:
            raise RecoveryError("mock persistence not restored")
        host["standby_blocked"] = False


def mock_recover(lease: Path, snapshot: Path, state: Path,
                 fail_after: str | None = None) -> str:
    if fail_after is not None and fail_after not in STEPS:
        raise RecoveryError("unknown failure-injection step")
    if len({lease.name, snapshot.name, state.name}) != 3 or \
       lease.parent != snapshot.parent or lease.parent != state.parent:
        raise RecoveryError("mock files must be distinct and in one private directory")

    guardian._checked_directory(lease)
    lock_path = lease.parent / ".mock-recovery.lock"
    lock_fd = os.open(lock_path, os.O_RDWR | os.O_CREAT |
                      getattr(os, "O_NOFOLLOW", 0), 0o600)
    try:
        info = os.fstat(lock_fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid() or info.st_mode & 0o077:
            raise RecoveryError("unsafe mock lock")
        try:
            fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise RecoveryError("mock recovery is already locked") from exc

        journal = guardian.journal_read(lease)
        if journal["phase"] not in ("RECOVERY_REQUESTED", "CLOSED"):
            raise RecoveryError("no guardian recovery request")
        saved = validate_snapshot(read_private(snapshot), journal["session"])
        host = read_private(state)
        validate_host(host, journal["session"])
        if journal["phase"] == "CLOSED":
            if not complete(host, saved):
                raise RecoveryError("closed journal without completed mock recovery")
            return "ALREADY_RESTORED"

        for step in STEPS[len(host["completed_steps"]):]:
            apply_mock(host, step, saved)
            host["completed_steps"].append(step)
            guardian.journal_write(state, host)
            if step == fail_after:
                raise RecoveryError("injected interruption after checkpoint: " + step)

        if not complete(host, saved):
            raise RecoveryError("mock recovery incomplete")
        journal["phase"] = "CLOSED"
        journal["recovery"] = "mock_complete"
        guardian.journal_write(lease, journal)
        return "MOCK_RESTORED"
    finally:
        os.close(lock_fd)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mock-recover", type=Path, required=True)
    parser.add_argument("--mock-snapshot", type=Path, required=True)
    parser.add_argument("--mock-host", type=Path, required=True)
    parser.add_argument("--mock-fail-after", choices=STEPS)
    args = parser.parse_args()
    try:
        outcome = mock_recover(args.mock_recover, args.mock_snapshot,
                               args.mock_host, args.mock_fail_after)
    except (OSError, RecoveryError, guardian.JournalError) as exc:
        print("MOCK RECOVERY BLOCKED:", exc, file=sys.stderr)
        return 2
    print(outcome, "- no real hardware or services accessed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
