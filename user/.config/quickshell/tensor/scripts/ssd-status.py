#!/usr/bin/env python3
"""Read-only SSD monitoring at 500 ms intervals.

Physical-device throughput comes from /sys/block/DEVICE/stat. The top I/O
sources for each disk come from cgroup v2 io.stat, grouped by application
scope. A scope with one process is labelled as that process; multi-process
scopes are labelled as groups. This is device-specific accounting without
privileged BPF tracing; kernels without accessible io.stat show a notice.

The kernel's per-scope accounting may differ from physical disk throughput
because of writeback attribution, layered devices and unaccounted I/O.
"""
import json
import os
from pathlib import Path
import subprocess
import time

SAMPLE_SECONDS = 0.5
DISK_REFRESH_SECONDS = 30.0
GROUP_REFRESH_SECONDS = 8.0
MAX_GROUPS = 2048
SECTOR_BYTES = 512
MIB = 1024 * 1024
CGROUP_ROOT = Path("/sys/fs/cgroup")


def mounts_in_tree(node):
    mounts = [m for m in (node.get("mountpoints") or [])
              if isinstance(m, str) and m.startswith("/")]
    for child in node.get("children") or []:
        mounts.extend(mounts_in_tree(child))
    return mounts


def representative_mount(node):
    mounts = sorted(set(mounts_in_tree(node)))
    if "/" in mounts:
        return "/"
    normal = [m for m in mounts if not m.startswith(("/boot", "/efi", "/run"))]
    return min(normal, key=lambda m: (m.count("/"), len(m), m)) if normal else None


def device_ids_for_disk(device):
    """Include a whole disk and its partition device IDs for blkcg mapping."""
    root = Path("/sys/block") / device
    ids = set()
    for candidate in [root, *root.iterdir()]:
        if candidate != root and not (candidate / "partition").exists():
            continue
        try:
            ids.add((candidate / "dev").read_text().strip())
        except OSError:
            continue
    return ids


def discover_ssds():
    result = subprocess.run(
        ["lsblk", "--json", "--bytes", "--output", "NAME,TYPE,ROTA,MODEL,MOUNTPOINTS"],
        text=True, capture_output=True, check=True, timeout=5,
    )
    drives = []
    for node in json.loads(result.stdout).get("blockdevices", []):
        if node.get("type") != "disk" or node.get("rota") not in (False, 0, "0"):
            continue
        name = node.get("name") or ""
        if not name or name.startswith(("loop", "zram", "ram", "dm-", "md")):
            continue
        if not (Path("/sys/block") / name / "stat").is_file():
            continue
        drives.append({
            "device": name,
            "model": (node.get("model") or "").strip(),
            "mount": representative_mount(node),
            "_ids": device_ids_for_disk(name),
        })
    return sorted(drives, key=lambda d: d["device"])


def disk_usage(mount):
    empty = {"usedPercent": None, "used": None, "size": None, "free": None}
    if not mount:
        return empty
    try:
        proc = subprocess.run(["df", "-hP", "--", mount],
                              capture_output=True, text=True, check=True, timeout=5)
        fields = proc.stdout.splitlines()[-1].split()
        return {"usedPercent": int(fields[-2].rstrip("%")),
                "used": fields[-4], "size": fields[-5], "free": fields[-3]}
    except (OSError, ValueError, IndexError, subprocess.SubprocessError):
        return empty


def physical_counters(name):
    try:
        fields = (Path("/sys/block") / name / "stat").read_text().split()
        return (int(fields[2]), int(fields[6]))
    except (OSError, ValueError, IndexError):
        return None


def sample_physical(drives, previous, now):
    reports = []
    current_previous = {}
    for number, drive in enumerate(drives, start=1):
        name = drive["device"]
        counts = physical_counters(name)
        before = previous.get(name)
        read_rate = write_rate = None
        if counts is not None and before is not None:
            old_counts, old_time = before
            elapsed = now - old_time
            if elapsed > 0 and all(n >= o for n, o in zip(counts, old_counts)):
                read_rate = round((counts[0] - old_counts[0]) * SECTOR_BYTES / MIB / elapsed, 2)
                write_rate = round((counts[1] - old_counts[1]) * SECTOR_BYTES / MIB / elapsed, 2)
        if counts is not None:
            current_previous[name] = (counts, now)
        reports.append({
            "number": number,
            "device": name,
            "model": drive["model"],
            "mount": drive["mount"],
            "usedPercent": drive["usedPercent"],
            "used": drive["used"], "size": drive["size"], "free": drive["free"],
            "readMiBps": read_rate, "writeMiBps": write_rate,
            "topReads": [], "topWrites": [],
        })
    return reports, current_previous


def display_name(path, pids):
    """Report an exact process only for a one-PID cgroup."""
    if len(pids) == 1:
        pid = pids[0]
        try:
            name = (Path("/proc") / str(pid) / "comm").read_text().strip()
        except OSError:
            name = "PID " + str(pid)
        return name + " (" + str(pid) + ")", 1

    label = path.name
    if label.endswith(".scope") or label.endswith(".service"):
        label = label.rsplit(".", 1)[0]
    if label.startswith("app-"):
        label = label[4:]
    # A scope can contain many related workers: show the group rather than
    # inventing individual-process disk attribution.
    return label[:35] + (" [group]" if len(pids) > 1 else " [scope]"), len(pids)


def discover_groups():
    """Discover populated leaf cgroups. Refresh relatively rarely, not each 0.5s."""
    if not (CGROUP_ROOT / "cgroup.controllers").exists():
        return [], "cgroup v2 not mounted"

    discovered = []
    try:
        for directory, subdirs, _ in os.walk(CGROUP_ROOT):
            base = Path(directory)
            # A hierarchy parent can include its descendants in io.stat.
            # Reading only leaf cgroups avoids double-counting their I/O.
            if subdirs:
                continue
            stat_file = base / "io.stat"
            if not stat_file.is_file():
                continue
            try:
                pids = [int(pid) for pid in (base / "cgroup.procs").read_text().split()]
            except (OSError, ValueError):
                continue
            if not pids:
                continue
            label, process_count = display_name(base, pids)
            discovered.append((str(stat_file), label, process_count))
            if len(discovered) >= MAX_GROUPS:
                break
    except OSError:
        pass

    if not discovered:
        return [], "No readable application I/O groups"
    return discovered, None


def parse_group_io(raw):
    """Parse blkcg counters in bytes keyed by major:minor."""
    counts = {}
    for line in raw.splitlines():
        parts = line.split()
        if not parts or ":" not in parts[0]:
            continue
        dev = parts[0]
        fields = {}
        for field in parts[1:]:
            key, _, value = field.partition("=")
            if key in ("rbytes", "wbytes"):
                try:
                    fields[key] = int(value)
                except ValueError:
                    pass
        if "rbytes" in fields or "wbytes" in fields:
            counts[dev] = (fields.get("rbytes", 0), fields.get("wbytes", 0))
    return counts


def sample_groups(groups, drives, previous, elapsed):
    """Rate each leaf app cgroup by disk, never mix global per-PID I/O totals."""
    valid_ids = set().union(*(d["_ids"] for d in drives)) if drives else set()
    rates = {d["device"]: {"read": [], "write": []} for d in drives}
    fresh = {}
    any_readable = False

    for path, label, count in groups:
        try:
            counts_by_device = parse_group_io(Path(path).read_text())
            any_readable = True
        except OSError:
            continue

        for dev_id, counts in counts_by_device.items():
            if dev_id not in valid_ids:
                continue
            key = (path, dev_id)
            fresh[key] = counts
            before = previous.get(key)
            if before is None or elapsed <= 0:
                continue
            reads, writes = (max(0, counts[0] - before[0]),
                             max(0, counts[1] - before[1]))
            if not reads and not writes:
                continue
            for drive in drives:
                if dev_id not in drive["_ids"]:
                    continue
                name = drive["device"]
                if reads:
                    rates[name]["read"].append({
                        "name": label, "rateMiBps": round(reads / MIB / elapsed, 2),
                        "processCount": count,
                    })
                if writes:
                    rates[name]["write"].append({
                        "name": label, "rateMiBps": round(writes / MIB / elapsed, 2),
                        "processCount": count,
                    })

    # A cgroup can have separate whole-disk and partition records; combine
    # its per-device contributions into one row per application per SSD.
    def top_five(rows):
        combined = {}
        for row in rows:
            key = (row["name"], row["processCount"])
            combined[key] = combined.get(key, 0.0) + row["rateMiBps"]
        return [{"name": k[0], "processCount": k[1], "rateMiBps": round(v, 2)}
                for k, v in sorted(combined.items(), key=lambda kv: -kv[1])[:5]]

    for drive in drives:
        name = drive["device"]
        rates[name]["read"] = top_five(rates[name]["read"])
        rates[name]["write"] = top_five(rates[name]["write"])
    return rates, fresh, any_readable


def main():
    drives = []
    groups = []
    previous_disk = {}
    previous_group = {}
    last_tick = time.monotonic()
    last_drive_refresh = -DISK_REFRESH_SECONDS
    last_group_refresh = -GROUP_REFRESH_SECONDS
    group_problem = "Collecting app activity…"

    while True:
        tick = time.monotonic()
        if tick - last_drive_refresh >= DISK_REFRESH_SECONDS:
            try:
                drives = discover_ssds()
                for drive in drives:
                    drive.update(disk_usage(drive["mount"]))
            except (OSError, ValueError, subprocess.SubprocessError):
                # Keep last known physical drives through transient lsblk errors.
                pass
            last_drive_refresh = tick

        if tick - last_group_refresh >= GROUP_REFRESH_SECONDS:
            groups, group_problem = discover_groups()
            last_group_refresh = tick

        reports, previous_disk = sample_physical(drives, previous_disk, tick)
        elapsed = tick - last_tick
        top, previous_group, readable = sample_groups(
            groups, drives, previous_group, elapsed
        )
        for row in reports:
            source = top.get(row["device"], {})
            row["topReads"] = source.get("read", [])
            row["topWrites"] = source.get("write", [])

        # Empty io.stat data is not evidence that physical SSDs are idle.
        if group_problem:
            status = group_problem
        elif not readable:
            status = "Application io.stat files are inaccessible"
        else:
            status = "Per-SSD app scopes (cgroup v2; grouped processes noted)"

        payload = {"drives": reports, "attribution": status, "sampleSeconds": elapsed}
        try:
            print(json.dumps(payload, ensure_ascii=False), flush=True)
        except BrokenPipeError:
            return

        last_tick = tick
        time.sleep(max(0.0, SAMPLE_SECONDS - (time.monotonic() - tick)))


if __name__ == "__main__":
    main()
