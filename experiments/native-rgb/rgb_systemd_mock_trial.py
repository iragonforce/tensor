#!/usr/bin/env python3
"""Run a disposable native-RGB MOCK pilot under the real systemd user manager.

Explicit --run-mock opt-in. Creates ONLY random transient test user units
with systemd-run, temporary private JSON fixtures, and sleeping Python
children owned by this script. No production units are installed/modified,
no OpenRGB SDK or I2C/HID API is used, and there is no native RGB writer.
Any failure leaves existing lighting services untouched.
"""
from __future__ import annotations

import argparse
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
import tempfile
import time

import rgb_pilot_guardian as guardian
import rgb_pilot_recovery as recovery

BASE = Path(__file__).resolve().parent
SUPERVISOR = BASE / "rgb_pilot_supervisor.py"
BASELINE = (("--user", "openrgb.service"),
            ("--user", "tensor-rgb-persistence.service"),
            ("", "openlinkhub.service"))


class TrialError(RuntimeError):
    pass


def baseline_status() -> dict[str, str]:
    """Read-only systemctl inspection, no service control."""
    result = {}
    for scope, unit in BASELINE:
        command = ["systemctl"]
        if scope:
            command.append(scope)
        command.extend(["is-active", unit])
        checked = subprocess.run(
            command, capture_output=True, text=True, timeout=5,
            check=False,
        )
        status = checked.stdout.strip()
        result[unit] = status
        print(f"BASELINE {unit}={status}")
    return result


def ensure_baseline() -> dict[str, str]:
    state = baseline_status()
    if any(value != "active" for value in state.values()):
        raise TrialError("existing RGB/cooling services are not all active")
    return state


def unit_name() -> str:
    return "tensor-rgb-mock-" + secrets.token_hex(6) + ".service"


def build_command(unit: str, directory: Path, *, inject: bool) -> list[str]:
    """Hardcoded, narrowly limited transient unit; no user command injection."""
    if not unit.startswith("tensor-rgb-mock-") or not unit.endswith(".service"):
        raise TrialError("unexpected test unit name")
    path = directory.resolve(strict=True)
    if not path.is_dir() or path.is_symlink():
        raise TrialError("invalid temporary directory")
    guardian._checked_directory(path / "lease.json")
    properties = (
        "Type=exec",
        "Restart=on-failure",
        "RestartSec=200ms",
        "StartLimitBurst=4",
        "StartLimitIntervalSec=15s",
        "RuntimeMaxSec=12s",
        "NoNewPrivileges=yes",
        "PrivateDevices=yes",
        "PrivateTmp=yes",
        "ProtectSystem=strict",
        "RestrictAddressFamilies=AF_UNIX",
        "UMask=0077",
        "Environment=PYTHONDONTWRITEBYTECODE=1",
        "ReadWritePaths=" + str(path),
    )
    command = [
        "systemd-run", "--user", "--wait", "--collect",
        "--unit=" + unit,
    ]
    command.extend("--property=" + prop for prop in properties)
    command += [
        sys.executable, str(SUPERVISOR),
        "--mock-lease", str(path / "lease.json"),
        "--mock-snapshot", str(path / "snapshot.json"),
        "--mock-host", str(path / "host.json"),
    ]
    if inject:
        # First invocation fails after a durable simulated checkpoint;
        # second launch resumes beyond that checkpoint and succeeds.
        command += ["--mock-fail-after-recovery-step", "start_mock_openrgb"]
    return command


def setup_fixtures(directory: Path, pid: int, session: str) -> None:
    guardian.make_mock_journal(
        directory / "lease.json", pid, 5.0, session
    )
    guardian.journal_write(directory / "snapshot.json", {
        "format": 1,
        "session": session,
        "captured_monotonic_ns": time.monotonic_ns(),
        "devices": {
            name: {
                "mode": "Rain" if name.startswith("ram_") else "Direct",
                "colors": [[10, 20, 30] for _ in range(count)],
            }
            for name, count in recovery.LED_COUNTS.items()
        },
    })
    guardian.journal_write(directory / "host.json", {
        "format": 1,
        "session": session,
        "native_writer_running": True,  # synthetic boolean, NO process
        "openrgb_running": False,       # synthetic boolean, real service stays UP
        "persistence_running": False,   # synthetic boolean, real service stays UP
        "standby_blocked": True,        # synthetic boolean, real standby unchanged
        "openlinkhub_running": True,
        "cooling_owner": "OpenLinkHub",
        "completed_steps": [],
    })


def validate_restored(directory: Path) -> None:
    lease = guardian.journal_read(directory / "lease.json")
    snapshot = recovery.read_private(directory / "snapshot.json")
    host = recovery.read_private(directory / "host.json")
    if lease["phase"] != "CLOSED" or lease.get("recovery") != "mock_complete":
        raise TrialError("transient service did not finish mock recovery")
    recovery.validate_host(host, lease["session"])
    devices = recovery.validate_snapshot(snapshot, lease["session"])
    if not recovery.complete(host, devices):
        raise TrialError("restoration fixture is incomplete")
    for stick in ("ram_0x19", "ram_0x1b"):
        if host["restored_modes"][stick] != "Rain":
            raise TrialError("original mock Rain mode not restored")
        if host["restored_colors"][stick][0] != [10, 20, 30]:
            raise TrialError("individual RGB values not restored")


def stop_own_unit(unit: str) -> None:
    # This name is generated by this script; never target live services.
    subprocess.run(["systemctl", "--user", "stop", unit],
                   capture_output=True, text=True, timeout=5, check=False)
    subprocess.run(["systemctl", "--user", "reset-failed", unit],
                   capture_output=True, text=True, timeout=5, check=False)


def run_case(runtime: Path, *, inject: bool) -> None:
    label = "restart-after-fault" if inject else "owner-crash"
    unit = unit_name()
    owner = None
    runner = None
    with tempfile.TemporaryDirectory(prefix="tensor-rgb-mock-", dir=runtime) as temp:
        directory = Path(temp)
        try:
            owner = subprocess.Popen(
                [sys.executable, "-c", "import time; time.sleep(60)"],
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            setup_fixtures(directory, owner.pid, "mock-" + secrets.token_hex(12))
            cmd = build_command(unit, directory, inject=inject)
            print(f"CASE {label}: starting transient user unit {unit}")
            runner = subprocess.Popen(cmd, text=True, stdout=subprocess.PIPE,
                                      stderr=subprocess.PIPE)
            # Kill only the disposable Python owner created immediately above.
            # The independent service must notice owner exit and recover.
            time.sleep(0.2)
            owner.kill()
            owner.wait(timeout=3)
            output, errors = runner.communicate(timeout=18)
            print(f"CASE {label}: systemd-run exit={runner.returncode}")
            if runner.returncode:
                raise TrialError(
                    "test transient unit failed; systemd-run output: " +
                    (errors.strip() or output.strip())[:1200])
            validate_restored(directory)
            print(f"PASS {label}: systemd user manager dispatched independent "
                  "mock restoration; Rain and LED colours recovered")
        finally:
            if owner is not None and owner.poll() is None:
                owner.kill()
                owner.wait(timeout=3)
            if runner is not None and runner.poll() is None:
                runner.kill()
                runner.communicate(timeout=3)
            stop_own_unit(unit)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run-mock", action="store_true",
                        help="explicitly run disposable transient systemd test units")
    args = parser.parse_args()
    if not args.run_mock:
        parser.print_help()
        return 0
    if os.geteuid() == 0:
        print("BLOCKED: must run as desktop user, never root/sudo", file=sys.stderr)
        return 2
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", ""))
    if not runtime.is_absolute() or not runtime.is_dir() or \
       runtime.resolve() != Path(f"/run/user/{os.getuid()}").resolve():
        print("BLOCKED: expected per-user XDG_RUNTIME_DIR", file=sys.stderr)
        return 2
    for tool in ("systemd-run", "systemctl"):
        if shutil.which(tool) is None:
            print(f"BLOCKED: {tool} not found", file=sys.stderr)
            return 2
    try:
        initial = ensure_baseline()
        run_case(runtime, inject=False)
        run_case(runtime, inject=True)
        ending = ensure_baseline()
        if initial != ending:
            raise TrialError("baseline service state changed during mock trial")
    except (OSError, subprocess.SubprocessError, guardian.JournalError,
            recovery.RecoveryError, TrialError) as exc:
        print("SYSTEMD MOCK PILOT BLOCKED:", exc, file=sys.stderr)
        return 2
    print("PASS: both transient systemd user units completed")
    print("PASS: OpenRGB, persistence and OpenLinkHub remained active")
    print("LIVE HARDWARE WRITES: BLOCKED; no device or cooling commands ran")
    return 0


if __name__ == "__main__":
    sys.exit(main())
