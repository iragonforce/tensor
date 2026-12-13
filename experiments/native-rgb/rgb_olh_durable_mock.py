#!/usr/bin/env python3
"""Durable, separate-process Corsair RGB handoff model. MOCK FIXTURES ONLY.

This module has NO REST client, no OpenRGB SDK, no systemctl, no HID/I2C
access, and no live fan or AIO operation. It provides the state-machine
and recovery-journal primitives for a future independently reviewed adapter.
All files live under a private (0700) test directory.
"""
from __future__ import annotations

import argparse
import copy
import fcntl
import hashlib
import json
import os
from pathlib import Path
import secrets
import stat
import sys
import tempfile
import time

import rgb_pilot_guardian as guardian

FORMAT = 1
STAGES = ("clone_profiles", "select_clones", "enable_rgb_only",
          "stream_mock_frames")
HUBS = {"iCUE LINK System Hub": 32, "iCUE COMMANDER Core": 77}
MAX_FILE = 262144


class MockLeaseError(RuntimeError):
    pass


def boot_id() -> str:
    return Path("/proc/sys/kernel/random/boot_id").read_text().strip()


def validated_dir(directory: Path) -> Path:
    if not directory.is_absolute():
        raise MockLeaseError("mock directory must be absolute")
    info = directory.lstat()
    if (not stat.S_ISDIR(info.st_mode) or info.st_uid != os.geteuid() or
            info.st_mode & 0o077):
        raise MockLeaseError("mock fixture directory must be owned and mode 0700")
    return directory


def encode(obj: dict) -> bytes:
    data = json.dumps(obj, sort_keys=True, separators=(",", ":")).encode()
    if len(data) > MAX_FILE:
        raise MockLeaseError("mock JSON exceeds size limit")
    return data


def read_file(path: Path) -> dict:
    validated_dir(path.parent)
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid != os.geteuid() or st.st_mode & 0o077:
            raise MockLeaseError("unsafe mock file")
        with os.fdopen(fd, "rb", closefd=False) as f:
            payload = f.read(MAX_FILE + 1)
    finally:
        os.close(fd)
    if len(payload) > MAX_FILE:
        raise MockLeaseError("oversized mock file")
    try:
        data = json.loads(payload)
    except (ValueError, UnicodeError) as exc:
        raise MockLeaseError("malformed mock JSON") from exc
    if not isinstance(data, dict) or data.get("format") != FORMAT:
        raise MockLeaseError("invalid mock JSON version")
    return data


def write_file(path: Path, document: dict) -> None:
    validated_dir(path.parent)
    data = encode(document)
    fd, name = tempfile.mkstemp(prefix=".rgb-mock-", dir=path.parent)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.replace(name, path)
        fd = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
    finally:
        if os.path.exists(name):
            os.unlink(name)


class Locked:
    def __init__(self, directory: Path):
        self.directory = validated_dir(directory)
        self.fd = -1

    def __enter__(self):
        p = self.directory / ".mock-rgb-lock"
        self.fd = os.open(p, os.O_RDWR | os.O_CREAT | os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)
        st = os.fstat(self.fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid != os.geteuid() or st.st_mode & 0o077:
            os.close(self.fd)
            self.fd = -1
            raise MockLeaseError("unsafe mock lock")
        fcntl.flock(self.fd, fcntl.LOCK_EX)
        return self

    def __exit__(self, *_):
        if self.fd >= 0:
            os.close(self.fd)


def validate_original(baseline: dict) -> None:
    hubs = baseline.get("hubs")
    if baseline.get("format") != FORMAT or not isinstance(hubs, dict) or set(hubs) != set(HUBS):
        raise MockLeaseError("wrong mock Corsair hub inventory")
    for name, entry in hubs.items():
        if not isinstance(entry, dict) or entry.get("leds") != HUBS[name]:
            raise MockLeaseError("unexpected mock RGB topology")
        if entry.get("integration") is not False or entry.get("cluster") is not False:
            raise MockLeaseError("mock baseline already under external control")
        profile = entry.get("active")
        saved = entry.get("profiles")
        speed = entry.get("speed_profiles")
        if (not isinstance(profile, str) or not profile or
                not isinstance(saved, dict) or profile not in saved or
                not isinstance(speed, dict) or not speed):
            raise MockLeaseError("original mock profiles missing")
        if saved[profile].get("speed_profiles") != speed or \
           saved[profile].get("integration") is not False:
            raise MockLeaseError("mock cooling and original RGB profile mismatch")


def initialize(directory: Path, baseline: dict, owner_pid: int, ttl: float = 5.0) -> str:
    if not 0.05 <= ttl <= 30:
        raise MockLeaseError("invalid TTL")
    validate_original(baseline)
    identity = guardian.process_identity(owner_pid)
    if identity is None:
        raise MockLeaseError("owner is not running")
    session = secrets.token_hex(16)
    now = time.monotonic_ns()
    with Locked(directory):
        if any((directory / filename).exists() for filename in
               ("snapshot.json", "lease.json", "state.json")):
            raise MockLeaseError("nonempty session directory")
        snap = copy.deepcopy(baseline)
        snap["session"] = session
        snap["boot_id"] = boot_id()
        snap["captured_monotonic_ns"] = now
        checksum = hashlib.sha256(encode(snap)).hexdigest()
        write_file(directory / "snapshot.json", snap)
        write_file(directory / "state.json", {
            "format": FORMAT, "session": session, "boot_id": boot_id(),
            "hubs": copy.deepcopy(baseline["hubs"]),
            "mock_frames": 0,
        })
        write_file(directory / "lease.json", {
            "format": FORMAT, "session": session, "boot_id": boot_id(),
            "pid": owner_pid, "start_ticks": identity[1],
            "deadline_ns": now + int(ttl * 1e9),
            "snapshot_digest": checksum, "phase": "ARMED",
            "steps": [], "pending": None,
        })
    return session


def inspect(directory: Path) -> tuple[dict, dict, dict]:
    lease = read_file(directory / "lease.json")
    snap = read_file(directory / "snapshot.json")
    state = read_file(directory / "state.json")
    if (lease.get("phase") not in ("ARMED", "RECOVERY_REQUESTED", "CLOSED")
            or lease.get("boot_id") != boot_id()
            or not isinstance(lease.get("session"), str)
            or len(lease["session"]) < 16
            or snap.get("session") != lease["session"]
            or state.get("session") != lease["session"]
            or state.get("boot_id") != lease["boot_id"]
            or snap.get("boot_id") != lease["boot_id"]
            or hashlib.sha256(encode(snap)).hexdigest() != lease.get("snapshot_digest")):
        raise MockLeaseError("mock session/boot/snapshot identity mismatch")
    if not isinstance(lease.get("deadline_ns"), int) or lease["deadline_ns"] <= 0:
        raise MockLeaseError("invalid mock deadline")
    validate_original({k: snap[k] for k in ("format", "hubs")})
    if not isinstance(state.get("hubs"), dict) or set(state["hubs"]) != set(HUBS):
        raise MockLeaseError("wrong mock host topology")
    steps = lease.get("steps")
    if not isinstance(steps, list) or steps != list(STAGES[:len(steps)]) or \
       lease.get("pending") not in (None, *STAGES):
        raise MockLeaseError("invalid mock journal checkpoint")
    return lease, snap, state


def owner_alive(lease: dict) -> bool:
    return (guardian.process_identity(lease.get("pid")) ==
            (lease.get("pid"), lease.get("start_ticks")))


def apply(directory: Path, step: str) -> str:
    """A mock writer may only advance its own still-valid lease."""
    if step not in STAGES:
        raise MockLeaseError("invalid mock operation")
    with Locked(directory):
        lease, snap, state = inspect(directory)
        if lease["phase"] != "ARMED" or not owner_alive(lease) or \
           time.monotonic_ns() >= lease["deadline_ns"]:
            raise MockLeaseError("owner not permitted to mutate mock RGB")
        if (lease["pending"] is not None or
                len(lease["steps"]) >= len(STAGES) or
                step != STAGES[len(lease["steps"])]):
            raise MockLeaseError("mock step out of order, complete or uncommitted")
        # Write intent before any state mutation, so recovery sees interrupted
        # work even if the operation fails before the checkpoint.
        lease["pending"] = step
        write_file(directory / "lease.json", lease)
        new_state = copy.deepcopy(state)
        for name, hub in new_state["hubs"].items():
            if step == "clone_profiles":
                tag = "TensorMock" + lease["session"][:10]
                if tag in hub["profiles"]:
                    raise MockLeaseError("temporary mock profile collision")
                hub["profiles"][tag] = copy.deepcopy(hub["profiles"][hub["active"]])
                hub["scratch"] = tag
            elif step == "select_clones":
                if not hub.get("scratch") or hub["scratch"] not in hub["profiles"]:
                    raise MockLeaseError("mock scratch profile missing")
                hub["active"] = hub["scratch"]
            elif step == "enable_rgb_only":
                if hub.get("active") != hub.get("scratch"):
                    raise MockLeaseError("would modify original mock profile")
                hub["profiles"][hub["active"]]["integration"] = True
                hub["integration"] = True
            elif step == "stream_mock_frames":
                pass
        if step == "stream_mock_frames":
            new_state["mock_frames"] += 3
        write_file(directory / "state.json", new_state)
        lease["steps"].append(step)
        lease["pending"] = None
        write_file(directory / "lease.json", lease)
    return step


def restore(directory: Path, *, fail_after_state: bool = False) -> str:
    with Locked(directory):
        lease, snap, state = inspect(directory)
        if lease["phase"] not in ("RECOVERY_REQUESTED", "CLOSED"):
            raise MockLeaseError("no mock recovery request")
        if lease["phase"] == "CLOSED":
            if state["hubs"] != snap["hubs"]:
                raise MockLeaseError("closed mock session with wrong profiles")
            return "ALREADY_RESTORED"
        # Idempotent absolute state replacement; never uses mutable scratch
        # profiles as recovery sources.
        state["hubs"] = copy.deepcopy(snap["hubs"])
        state["mock_frames"] = 0
        write_file(directory / "state.json", state)
        if fail_after_state:
            raise MockLeaseError("injected crash after restore before CLOSED")
        lease["pending"] = None
        lease["phase"] = "CLOSED"
        lease["recovery"] = "mock_complete"
        write_file(directory / "lease.json", lease)
    return "MOCK_RESTORED"


def monitor(directory: Path, poll: float = 0.02) -> str:
    """Independent watcher: a crash/expiry requests recovery and executes it."""
    if not 0.005 <= poll <= 0.2:
        raise MockLeaseError("invalid monitor interval")
    while True:
        with Locked(directory):
            lease, _, _ = inspect(directory)
            if lease["phase"] == "CLOSED":
                return "ALREADY_RESTORED"
            if lease["phase"] == "RECOVERY_REQUESTED":
                break
            if not owner_alive(lease) or time.monotonic_ns() >= lease["deadline_ns"]:
                lease["phase"] = "RECOVERY_REQUESTED"
                lease["reason"] = "owner_exit_or_timeout"
                write_file(directory / "lease.json", lease)
                break
        time.sleep(poll)
    return restore(directory)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--mock-watch", type=Path)
    group.add_argument("--mock-step", choices=STAGES)
    group.add_argument("--mock-recover", type=Path)
    parser.add_argument("--session", type=Path,
                        help="private mock directory used by --mock-step")
    parser.add_argument("--mock-fail-after-state", action="store_true",
                        help="test recovery interrupted before final journal checkpoint")
    args = parser.parse_args()
    try:
        if args.mock_watch is not None:
            result = monitor(args.mock_watch)
        elif args.mock_recover is not None:
            result = restore(args.mock_recover,
                             fail_after_state=args.mock_fail_after_state)
        else:
            if args.session is None:
                raise MockLeaseError("--session is required for mocked steps")
            result = apply(args.session, args.mock_step)
    except (OSError, ValueError, MockLeaseError, guardian.JournalError) as exc:
        print("MOCK RGB LEASE BLOCKED:", exc, file=sys.stderr)
        return 2
    print(result, "- no live RGB, speed or cooling control")
    return 0


if __name__ == "__main__":
    sys.exit(main())
