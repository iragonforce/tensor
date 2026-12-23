#!/usr/bin/env python3
"""Privileged, opt-in VFS I/O monitor; install ROOT-OWNED before running.

Runs the checked-in bpftrace VFS probe at 500 ms, accumulates per-process
logical bytes for mounted SSD filesystems, and atomically publishes read-only snapshots
for an unprivileged Quickshell collector. Never execute this program from a
user-writable path as root. No persistent disk history is written.

VFS reads include cache hits; buffered VFS writes are not physical writes.
These rankings are deliberately distinct from /sys/block physical rates.\nMemory is bounded by pruning old non-leading process identities rather than\nrefusing all new ones once a hard limit is reached.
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
MAX_SOURCES = 4096
PRUNE_TO = 2048


def collect_mountpoints(node):
    """Get mounts from an lsblk disk and its partitions."""
    mounts = [value for value in (node.get("mountpoints") or [])
              if isinstance(value, str) and value.startswith("/")]
    for child in node.get("children") or []:
        mounts.extend(collect_mountpoints(child))
    return mounts


def monitored_filesystems():
    """Allow only physical SSD-mounted VFS filesystems, not proc/tmpfs/etc.

    Determine Btrfs superblock IDs from kernel mount information. The
    process collector never uses stat(mount).st_dev, which is not the same
    ID for Btrfs subvolumes on this host.
    """
    disks = subprocess.run(
        ["lsblk", "--json", "--output", "NAME,TYPE,ROTA,MOUNTPOINTS"],
        check=True, capture_output=True, text=True, timeout=5,
    )
    mounts = set()
    for node in json.loads(disks.stdout).get("blockdevices", []):
        if (node.get("type") != "disk"
                or node.get("rota") not in (False, 0, "0")):
            continue
        mounts.update(collect_mountpoints(node))

    ids = set()
    for mount in sorted(mounts):
        try:
            result = subprocess.run(
                ["findmnt", "--kernel", "--target", mount,
                 "--noheadings", "--output", "MAJ:MIN"],
                check=True, capture_output=True, text=True, timeout=3,
            )
            major, minor = result.stdout.strip().split(":")
            ids.add(str(os.makedev(int(major), int(minor))))
        except (OSError, ValueError, subprocess.SubprocessError):
            continue
    if not ids:
        raise RuntimeError("No mounted SSD filesystem IDs discovered")
    return ids


def prune_history(history, seen, limit=MAX_SOURCES, target=PRUNE_TO):
    """Evict stale low-ranked sources before admitting further new PIDs.

    Protect existing top-five cumulative readers/writers for each monitored
    filesystem, so bursts of short-lived helper processes cannot displace
    a meaningful historical leader.
    """
    if len(history) <= limit:
        return 0
    protected = set()
    groups = {}
    for key, total in history.items():
        groups.setdefault((key[0], key[1]), []).append((total, key))
    for entries in groups.values():
        for _total, key in sorted(entries, reverse=True)[:5]:
            protected.add(key)

    candidates = sorted(
        (key for key in history if key not in protected),
        key=lambda key: (seen.get(key, 0), history[key], key)
    )
    remove_count = min(max(0, len(history) - target), len(candidates))
    for key in candidates[:remove_count]:
        del history[key]
        seen.pop(key, None)
    return remove_count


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
                # Active applications outrank idle session leaders, even on
                # the first tick of a small write after a long download.
                key=lambda item: (-current.get(item[0], 0), -item[1], item[0][2], item[0][3]),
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

    # Once the cap is reached, a newly observed process must not be silently
    # discarded. Protect the most active source while pruning older helpers.
    older = {("R", "33", pid, "helper"): 10 for pid in range(1, 12)}
    leader = ("R", "33", 40, "leader")
    recent = ("R", "33", 41, "new-process")
    older[leader] = 12 * MIB
    older[recent] = MIB
    seen = {key: float(key[2]) for key in older}
    removed = prune_history(older, seen, limit=10, target=6)
    assert removed > 0
    assert leader in older and recent in older
    assert len(older) <= 6
    assert len(older) == len(seen)

    assert collect_mountpoints({
        "mountpoints": ["/"],
        "children": [{"mountpoints": ["/home/iragonforce/data"]}],
    }) == ["/", "/home/iragonforce/data"]

    # Test kernel major/minor conversion independently of real mounts.
    assert str(os.makedev(0, 33)) == "33"
    assert str(os.makedev(0, 57)) == "57"
    print("PASS: VFS parser, persistent ranking, and bounded history")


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
    allowed_fs = monitored_filesystems()
    print("Tracing mounted SSD filesystem IDs: " +
          ", ".join(sorted(allowed_fs, key=int)), flush=True)

    history = {}
    last_seen = {}
    current = defaultdict(int)
    evicted_sources = 0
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
                if fs not in allowed_fs:
                    continue
                key = (direction, fs, pid, name)
                current[key] += count
            elif line.strip() == "TICK":
                now = time.monotonic()
                elapsed = now - last_tick
                last_tick = now
                for key, count in current.items():
                    history[key] = history.get(key, 0) + count
                    last_seen[key] = now
                evicted_sources += prune_history(history, last_seen)
                payload = {
                    "collectedAt": time.time(),
                    "sampleSeconds": elapsed,
                    "attribution": "VFS logical I/O by PID; not physical SSD bytes",
                    "filesystems": snapshot(history, current, elapsed),
                    "observedSources": len(history),
                    "evictedSources": evicted_sources,
                    "monitoredFsIds": sorted(allowed_fs, key=int),
                }
                publish(payload, options.gid)
                current.clear()

        status = tracer.wait()
        if status != 0:
            raise SystemExit(f"bpftrace exited with status {status}")
        raise SystemExit("bpftrace exited unexpectedly")


if __name__ == "__main__":
    main()
