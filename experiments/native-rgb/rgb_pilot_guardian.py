#!/usr/bin/env python3
"""Independent process-failure and lease-expiry detector (mock recovery only).

This prototype NEVER executes systemctl, OpenRGB, subprocesses, I2C, HID,
or cooling commands. On a simulated owner crash/timeout it atomically marks a
private test journal RECOVERY_REQUESTED; a future separately reviewed
recovery executor will be required before any hardware pilot.

Not installed as a systemd unit. No live takeover capability.
"""
from __future__ import annotations

import argparse
import json
import os
import pathlib
import stat
import sys
import tempfile
import time

FORMAT = 1
PHASES = {"ARMED", "STANDBY_GUARDED", "SNAPSHOT_VERIFIED",
          "PERSISTENCE_STOPPED", "OPENRGB_STOPPED", "NATIVE_ACTIVE",
          "RECOVERY_REQUESTED", "CLOSED"}


class JournalError(ValueError):
    pass


def process_identity(pid: int) -> tuple[int, str] | None:
    """Linux PID plus kernel start-time ticks, reducing PID reuse ambiguity."""
    if not isinstance(pid, int) or pid < 1:
        return None
    try:
        line = pathlib.Path(f"/proc/{pid}/stat").read_text()
        # /proc/<pid>/stat field 22 is process start time.
        tail = line.rsplit(")", 1)[1].strip().split()
        if len(tail) < 20 or tail[0] in {"Z", "X"}:
            return None
        return pid, tail[19]
    except (OSError, IndexError, ValueError):
        return None


def _checked_directory(path: pathlib.Path) -> None:
    directory = path.parent
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.geteuid() or (info.st_mode & 0o077):
        raise JournalError("journal directory must be user-owned and mode 0700")


def journal_read(path: pathlib.Path) -> dict:
    _checked_directory(path)
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_CLOEXEC", 0)
    fd = os.open(path, flags)
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid() or (info.st_mode & 0o077):
            raise JournalError("journal must be a private, regular 0600 file")
        with os.fdopen(fd, "rb", closefd=False) as stream:
            raw = stream.read(8193)
    finally:
        os.close(fd)
    if len(raw) > 8192:
        raise JournalError("journal too large")
    try:
        value = json.loads(raw)
    except (UnicodeError, ValueError) as exc:
        raise JournalError("invalid journal JSON") from exc
    if not isinstance(value, dict) or value.get("format") != FORMAT:
        raise JournalError("unsupported journal version")
    if value.get("phase") not in PHASES:
        raise JournalError("unexpected journal phase")
    if not isinstance(value.get("session"), str) or len(value["session"]) < 8:
        raise JournalError("invalid session identity")
    if not isinstance(value.get("pid"), int) or isinstance(value["pid"], bool) or value["pid"] <= 0:
        raise JournalError("invalid owner PID")
    if not isinstance(value.get("start_ticks"), str) or not value["start_ticks"].isdigit():
        raise JournalError("invalid owner process start time")
    deadline = value.get("deadline")
    if not isinstance(deadline, (float, int)) or isinstance(deadline, bool):
        raise JournalError("invalid monotonic lease deadline")
    if not (deadline > 0.0 and deadline < float("inf")):
        raise JournalError("invalid lease deadline")
    return value


def journal_write(path: pathlib.Path, value: dict) -> None:
    """Atomic replacement; only for local *test* journal, never live state."""
    _checked_directory(path)
    payload = json.dumps(value, sort_keys=True, separators=(",", ":")).encode()
    if len(payload) > 8192:
        raise JournalError("journal too large")
    fd, tmp = tempfile.mkstemp(prefix=".rgb-lease-", dir=str(path.parent))
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as stream:
            stream.write(payload)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(tmp, path)
        dir_fd = os.open(path.parent, os.O_RDONLY | getattr(os, "O_DIRECTORY", 0))
        try:
            os.fsync(dir_fd)
        finally:
            os.close(dir_fd)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def make_mock_journal(path: pathlib.Path, pid: int, ttl: float, session: str) -> None:
    if ttl < 0.05 or ttl > 30.0:
        raise JournalError("test TTL must be 0.05-30 seconds")
    identity = process_identity(pid)
    if identity is None:
        raise JournalError("owner process identity not found")
    journal_write(path, {
        "format": FORMAT,
        "session": session,
        "pid": identity[0],
        "start_ticks": identity[1],
        "deadline": time.monotonic() + ttl,
        "phase": "ARMED",
    })


def watch_test_journal(path: pathlib.Path, poll_interval: float = 0.02) -> str:
    """Monitor separate process + expiry; only records simulated recovery."""
    if poll_interval <= 0.0 or poll_interval > 1.0:
        raise JournalError("invalid polling interval")
    initial = journal_read(path)
    session = initial["session"]
    while True:
        current = journal_read(path)
        if current["session"] != session or current["pid"] != initial["pid"] or current["start_ticks"] != initial["start_ticks"]:
            raise JournalError("journal owner/session changed while watched")
        if current["phase"] == "CLOSED":
            return "CLOSED"
        if current["phase"] == "RECOVERY_REQUESTED":
            return "RECOVERY_REQUESTED"
        identity = process_identity(current["pid"])
        expired = time.monotonic() >= current["deadline"]
        dead = identity != (current["pid"], current["start_ticks"])
        if expired or dead:
            # Only a request marker. No executable recovery callback exists.
            current["phase"] = "RECOVERY_REQUESTED"
            current["reason"] = "owner_exit" if dead else "lease_expiry"
            journal_write(path, current)
            return "RECOVERY_REQUESTED"
        time.sleep(poll_interval)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mock-watch", type=pathlib.Path,
                        help="monitor an existing private test journal only")
    args = parser.parse_args()
    if args.mock_watch is None:
        parser.error("only --mock-watch is supported; live recovery unavailable")
    try:
        outcome = watch_test_journal(args.mock_watch)
    except (OSError, JournalError) as exc:
        print(f"GUARDIAN BLOCKED: {exc}", file=sys.stderr)
        return 2
    print("GUARDIAN:", outcome)
    if outcome == "RECOVERY_REQUESTED":
        print("MOCK ONLY: recovery requested; no services or lighting changed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
