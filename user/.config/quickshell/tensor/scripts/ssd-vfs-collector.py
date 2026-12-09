#!/usr/bin/env python3
"""Privileged, opt-in VFS I/O monitor; install ROOT-OWNED before running.

Runs the checked-in bpftrace VFS probe at 500 ms, accumulates per-process
logical bytes per filesystem, and atomically publishes read-only snapshots
for an unprivileged Quickshell collector. Never execute this program from a
user-writable path as root. No persistent disk history is written.

VFS reads include cache hits; buffered VFS writes are not physical writes.
These rankings are deliberately distinct from /sys/block physical rates.
"""
import argparse
from collections import defaultdict
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

MIB = 1024 * 1024
STATE_DIR = Path("/run/tensor-ssd-vfs")
STATE_FILE = STATE_DIR / "snapshot.json"
TRACE_FILE = Path("/usr/local/libexec/tensor-ssd-vfs-trace.bt")
MAX_SOURCES = 8192


def parse_row(line):
    parts = line.rstrip("\n").split("\t")
    if len(parts) != 5 or parts[0] not in ("R", "W"):
        return None
    try:
        fs, pid, count = int(parts[1]), int(parts[2]), int(parts[4])
    except ValueError:
        return None
    if fs < 0 or pid <= 0 or count <= 0:
        return None
    return parts[0], str(fs), pid, parts[3][:16], count


def snapshot(history, current, seconds):
    """Keep session leaders visible at 0 MiB/s between I/O bursts."""
    result = {}
    active_fs = {key[1] for key in history}
    elapsed = max(seconds, 0.001)
    for fs in active_fs:
        fs_data = {}
        for direction, output_key in (("R", "topReads"), ("W", "topWrites")):
            leaders = sorted(
                ((key, total) for key, total in history.items()
                 if key[0] == direction and key[1] == fs),
                key=lambda item: (-item[1], item[0][2], item[0][3]),
            )[:5]
            fs_data[output_key] = [
                {
                    "sourceId": f"{key[2]}:{key[3]}",
                    "name": f"{key[3]} ({key[2]})",
                    "pid": key[2],
                    "processCount": 1,
                    "rateMiBps": round(current.get(key, 0) / MIB / elapsed, 2),
                    "totalMiB": round(total / MIB, 2),
                }
                for key, total in leaders
            ]
        result[fs] = fs_data
    return result


def ensure_secure_dir(gid):
    if STATE_DIR.is_symlink():
        raise RuntimeError("Refusing symlinked tracer state directory")
    STATE_DIR.mkdir(mode=0o750, exist_ok=True)
    if STATE_DIR.stat().st_uid != 0:
        raise RuntimeError("Tracer state directory must be root-owned")
    os.chown(STATE_DIR, 0, gid)
    os.chmod(STATE_DIR, 0o750)


def publish(payload, gid):
    encoded = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
    fd, tmpname = tempfile.mkstemp(prefix=".snapshot-", dir=STATE_DIR)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as output:
            output.write(encoded + "\n")
            output.flush()
        os.chown(tmpname, 0, gid)
        os.chmod(tmpname, 0o640)
        os.replace(tmpname, STATE_FILE)
    finally:
        if os.path.exists(tmpname):
            os.unlink(tmpname)


def self_test():
    one = parse_row("R\t33\t1234\tdemux\t1048576\n")
    assert one == ("R", "33", 1234, "demux", MIB)
    assert parse_row("R\t33\t1234\tdemux\t0") is None
    assert parse_row("invalid") is None
    history = {("R", "33", 1234, "demux"): 3 * MIB}
    output = snapshot(history, {}, 0.5)["33"]["topReads"]
    assert output[0]["name"] == "demux (1234)"
    assert output[0]["totalMiB"] == 3.0
    assert output[0]["rateMiBps"] == 0.0
    print("PASS: VFS parser and persistent ranking")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gid", type=int, required=False)
    parser.add_argument("--self-test", action="store_true")
    options = parser.parse_args()
    if options.self_test:
        self_test()
        return
    if os.geteuid() != 0 or options.gid is None or options.gid < 0:
        raise SystemExit("A root-owned install and --gid are required")
    if TRACE_FILE.is_symlink() or TRACE_FILE.stat().st_uid != 0:
        raise SystemExit("Refusing BPF program not owned by root")
    ensure_secure_dir(options.gid)

    history = {}
    current = defaultdict(int)
    last_tick = time.monotonic()
    with subprocess.Popen(
        ["/usr/bin/bpftrace", "-q", str(TRACE_FILE)],
        stdout=subprocess.PIPE,
        text=True,
        bufsize=1,
    ) as tracer:
        for line in tracer.stdout:
            row = parse_row(line)
            if row is not None:
                direction, fs, pid, name, count = row
                key = (direction, fs, pid, name)
                current[key] += count
            elif line.strip() == "TICK":
                now = time.monotonic()
                elapsed = now - last_tick
                last_tick = now
                for key, count in current.items():
                    if key in history or len(history) < MAX_SOURCES:
                        history[key] = history.get(key, 0) + count
                payload = {
                    "collectedAt": time.time(),
                    "sampleSeconds": elapsed,
                    "attribution": "VFS logical I/O by PID; not physical SSD bytes",
                    "filesystems": snapshot(history, current, elapsed),
                    "observedSources": len(history),
                }
                publish(payload, options.gid)
                current.clear()

        status = tracer.wait()
        if status != 0:
            raise SystemExit(f"bpftrace exited with status {status}")
        raise SystemExit("bpftrace exited unexpectedly")


if __name__ == "__main__":
    main()
