#!/usr/bin/env python3
"""Independent mock-only RGB pilot supervisor.

Runs the guardian and, on a recovery request, automatically dispatches the
separate MOCK recovery executable. No systemctl, OpenRGB, hardware or cooling
calls are present. No production or live option is supported.
"""
from __future__ import annotations

import argparse
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
GUARDIAN = HERE / "rgb_pilot_guardian.py"
RECOVERY = HERE / "rgb_pilot_recovery.py"
STEPS = ("stop_mock_writer", "start_mock_openrgb", "restore_mock_modes",
         "start_mock_persistence", "release_mock_standby")


def run_mock(lease: Path, snapshot: Path, host: Path, *,
             interrupt_after_request: bool = False,
             fail_after_recovery_step: str | None = None) -> int:
    if fail_after_recovery_step is not None and fail_after_recovery_step not in STEPS:
        raise ValueError("invalid mock recovery failure injection")
    if len({lease.name, snapshot.name, host.name}) != 3 or \
       len({lease.parent, snapshot.parent, host.parent}) != 1:
        raise ValueError("mock fixture paths must be distinct and colocated")

    try:
        watched = subprocess.run(
            [sys.executable, str(GUARDIAN), "--mock-watch", str(lease)],
            capture_output=True, text=True, timeout=40, check=False)
    except subprocess.TimeoutExpired:
        print("MOCK SUPERVISOR: guardian wait exceeded test deadline",
              file=sys.stderr)
        return 2
    if watched.returncode:
        print("MOCK SUPERVISOR: guardian rejected lease",
              file=sys.stderr)
        if watched.stderr:
            print(watched.stderr.strip(), file=sys.stderr)
        return 2

    # The guardian reports CLOSED or RECOVERY_REQUESTED. Recovery always
    # validates the journal again; stdout alone cannot grant permission.
    if interrupt_after_request:
        print("MOCK SUPERVISOR: injected interruption before dispatch",
              file=sys.stderr)
        return 3

    command = [sys.executable, str(RECOVERY),
               "--mock-recover", str(lease),
               "--mock-snapshot", str(snapshot),
               "--mock-host", str(host)]
    if fail_after_recovery_step is not None:
        command += ["--mock-fail-after", fail_after_recovery_step]
    try:
        recovered = subprocess.run(command, capture_output=True, text=True,
                                   timeout=10, check=False)
    except subprocess.TimeoutExpired:
        print("MOCK SUPERVISOR: recovery process exceeded test deadline",
              file=sys.stderr)
        return 2
    if recovered.returncode:
        print("MOCK SUPERVISOR: recovery subprocess failed; journal remains pending",
              file=sys.stderr)
        if recovered.stderr:
            print(recovered.stderr.strip(), file=sys.stderr)
        return 2
    print("MOCK SUPERVISOR:", recovered.stdout.strip())
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mock-lease", type=Path, required=True)
    parser.add_argument("--mock-snapshot", type=Path, required=True)
    parser.add_argument("--mock-host", type=Path, required=True)
    parser.add_argument("--mock-interrupt-after-request", action="store_true",
                        help="simulate supervisor termination after guardian exit")
    parser.add_argument("--mock-fail-after-recovery-step", choices=STEPS,
                        help="inject recovery process failure after a checkpoint")
    args = parser.parse_args()
    try:
        return run_mock(args.mock_lease, args.mock_snapshot, args.mock_host,
                        interrupt_after_request=args.mock_interrupt_after_request,
                        fail_after_recovery_step=args.mock_fail_after_recovery_step)
    except (OSError, ValueError) as exc:
        print("MOCK SUPERVISOR BLOCKED:", exc, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
