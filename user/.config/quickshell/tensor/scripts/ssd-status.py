#!/usr/bin/env python3
"""Read-only SSD monitoring at 500 ms intervals.

Physical-device throughput comes from /sys/block/DEVICE/stat. The top I/O
sources for each disk come from cgroup v2 io.stat, grouped by application
scope. A scope with one process is labelled as that process; multi-process
scopes are labelled as groups. This is device-specific accounting without
privileged BPF tracing; kernels without accessible io.stat show a notice.

The kernel's per-scope accounting may differ from physical disk throughput
because of writeback attribution, layered devices and unaccounted I/O.
Every observed cgroup source is retained across the collector session, and an idle
source remains visible at 0 MiB/s. When an opt-in privileged VFS tracer is
running, grouped logical-I/O rankings override the coarse cgroup lists. With --state-file, the collector can run
independently of the Quickshell bar as a user service. Does not invent sources
absent from io.stat. Independent /proc counters report local-user storage
activity across filesystems, never as physical per-drive data.

Rankings retain the last five observed sources in each read/write column;
when a source has no new I/O it stays visible at 0.00 MiB/s until another
active source displaces it. Names alone are not used as group identities.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import time

SAMPLE_SECONDS = 0.5
DISK_REFRESH_SECONDS = 30.0
GROUP_REFRESH_SECONDS = 1.0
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


def mounted_vfs_id(mount):
    """Convert findmnt's kernel MAJ:MIN to the VFS s_dev used by bpftrace.

    Btrfs subvolume inode stat().st_dev may differ from mountinfo's
    superblock identifier. Look up this mapping only on drive discovery,
    not on every 500 ms activity sample.
    """
    if not mount:
        return None
    try:
        result = subprocess.run(
            ["findmnt", "--kernel", "--target", mount,
             "--noheadings", "--output", "MAJ:MIN"],
            capture_output=True, text=True, check=True, timeout=3,
        )
        raw = result.stdout.strip()
        major, minor = raw.split(":")
        return str(os.makedev(int(major), int(minor)))
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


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
        mount = representative_mount(node)
        drives.append({
            "device": name,
            "model": (node.get("model") or "").strip(),
            "mount": mount,
            "_vfsFsId": mounted_vfs_id(mount),
            "_ids": device_ids_for_disk(name),
        })
    return sorted(drives, key=lambda d: d["device"])


def nvme_health(name):
    """Match the current namespace via UDisks; never guess by drive order."""
    health = {"writtenBytes": None, "temperatureC": None}
    if not name.startswith("nvme"):
        return health
    try:
        sensor = next((Path("/sys/block") / name / "device").glob("hwmon*/temp1_input"))
        health["temperatureC"] = round(int(sensor.read_text()) / 1000, 1)
    except (OSError, ValueError, StopIteration):
        pass
    try:
        import dbus
    except ImportError:
        return health
    try:
        service = "org.freedesktop.UDisks2"
        props = "org.freedesktop.DBus.Properties"
        controller = service + ".NVMe.Controller"
        bus = dbus.SystemBus()
        block = bus.get_object(service, "/org/freedesktop/UDisks2/block_devices/" + name, introspect=False)
        path = block.Get(service + ".Block", "Drive", dbus_interface=props, timeout=1)
        drive = bus.get_object(service, path, introspect=False)
        if health["temperatureC"] is None:
            kelvin = int(drive.Get(controller, "SmartTemperature", dbus_interface=props, timeout=1))
            if kelvin > 0:
                health["temperatureC"] = round(kelvin - 273.15)
        attrs = drive.SmartGetAttributes(dbus.Dictionary({}, signature="sv"),
                                        dbus_interface=controller, timeout=1)
        # UDisks already converts NVMe data units to bytes.
        health["writtenBytes"] = int(attrs["total_data_written"])
    except (dbus.DBusException, ValueError, KeyError, TypeError):
        pass
    return health


def user_io(previous, elapsed, proc=Path("/proc")):
    """Group readable storage byte deltas by comm, not by an inferred drive."""
    current, groups = {}, {}
    for pid in proc.iterdir():
        if not pid.name.isdigit():
            continue
        try:
            if pid.stat().st_uid != os.getuid():
                continue
            stat = (pid / "stat").read_text().rsplit(")", 1)
            key = (pid.name, stat[1].split()[19])  # PID and start time
            name = stat[0].split("(", 1)[1]
            io = dict(line.split(": ", 1) for line in (pid / "io").read_text().splitlines())
            values = (int(io["read_bytes"]), int(io["write_bytes"]))
        except (OSError, ValueError, IndexError, KeyError):
            continue
        current[key] = values
        if key not in previous or elapsed <= 0:
            continue
        for i, value in enumerate(values):
            delta = value - previous[key][i]
            if delta > 0:
                groups.setdefault(name, [0, 0])[i] += delta
    rows = [{"name": name, "read": pair[0] / elapsed / MIB, "write": pair[1] / elapsed / MIB}
            for name, pair in groups.items()]
    rows.sort(key=lambda row: -(row["read"] + row["write"]))
    return rows[:5], current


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
            "logicalFsId": drive.get("_vfsFsId"),
            "temperatureC": drive.get("temperatureC"), "writtenBytes": drive.get("writtenBytes"),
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
            name = path.stem
        return name, 1

    label = path.name
    if label.endswith(".scope") or label.endswith(".service"):
        label = label.rsplit(".", 1)[0]
    if label.startswith("app-"):
        label = label[4:]
    # A scope can contain many related workers: show the group rather than
    # inventing individual-process disk attribution.
    return label[:35] + (" [group]" if len(pids) > 1 else " [scope]"), len(pids)


def discover_groups():
    """Find the deepest readable io.stat group on every cgroup branch.

    A directory can contain a descendant directory without io.stat. The
    previous leaf-only filter discarded valid parent accounting in that case.
    A cgroup can also retain counters after its last process exits. Both
    situations are relevant when collecting history continuously.
    """
    if not (CGROUP_ROOT / "cgroup.controllers").exists():
        return [], "cgroup v2 not mounted"

    candidates = []
    try:
        for directory, _subdirs, files in os.walk(CGROUP_ROOT):
            base = Path(directory)
            if base == CGROUP_ROOT or "io.stat" not in files:
                continue
            stat_file = base / "io.stat"
            try:
                # Must be readable, but may be empty until the first I/O.
                stat_file.read_text()
                raw_pids = (base / "cgroup.procs").read_text().split()
                pids = [int(pid) for pid in raw_pids]
            except (OSError, ValueError):
                continue
            label, count = display_name(base, pids)
            candidates.append((base, str(stat_file), label, count))
            if len(candidates) >= MAX_GROUPS:
                break
    except OSError:
        pass

    # cgroup io.stat is hierarchical: do not count a parent's aggregate and
    # its descendants as if they were independent application I/O sources.
    # Use terminal *accounted* groups, not terminal directory names.
    candidates.sort(key=lambda row: len(row[0].parts), reverse=True)
    selected = []
    selected_dirs = []
    for base, stat_file, label, count in candidates:
        if any(child.is_relative_to(base) for child in selected_dirs):
            continue
        selected.append((stat_file, label, count))
        selected_dirs.append(base)

    if not selected:
        return [], "No readable application I/O groups"
    return selected, None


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
                        "sourceId": path, "name": label,
                        "deltaBytes": reads,
                        "processCount": count,
                    })
                if writes:
                    rates[name]["write"].append({
                        "sourceId": path, "name": label,
                        "deltaBytes": writes,
                        "processCount": count,
                    })

    # Keep ALL observed active groups per device, not only the current top 5.
    # History ranking happens after aggregation, independently of the popup.
    def combine_sources(rows):
        combined = {}
        for row in rows:
            key = row["name"]  # merge equal workers before truncating
            if key not in combined:
                combined[key] = dict(row, sourceId=key)
            else:
                combined[key]["deltaBytes"] += row["deltaBytes"]
                combined[key]["processCount"] += row["processCount"]
        for row in combined.values():
            row["rateMiBps"] = round(row["deltaBytes"] / MIB / elapsed, 2)
        return list(combined.values())

    for drive in drives:
        name = drive["device"]
        rates[name]["read"] = combine_sources(rates[name]["read"])
        rates[name]["write"] = combine_sources(rates[name]["write"])
    return rates, fresh, any_readable


def accumulate_sources(active, history, drives, elapsed):
    """Track every observed application I/O source across the lifetime of the background monitor.

    Do not discard a source merely because its current 500 ms I/O rate is zero
    or because its cgroup has exited. Rank by cumulative accounted bytes since
    the collector started, not by one intermittent 500 ms sample.
    """
    output = {}
    for drive in drives:
        device = drive["device"]
        current = active.get(device, {})
        archive = history.setdefault(device, {"read": {}, "write": {}})
        output[device] = {}
        for direction in ("read", "write"):
            latest = {}
            for item in current.get(direction, []):
                key = item["sourceId"]
                latest[key] = item
                record = archive[direction].setdefault(key, {
                    "sourceId": key,
                    "name": item["name"],
                    "processCount": item["processCount"],
                    "totalBytes": 0,
                })
                record["name"] = item["name"]
                record["processCount"] = item["processCount"]
                record["totalBytes"] += item["deltaBytes"]

            leaders = sorted(
                archive[direction].values(),
                key=lambda item: (-item["totalBytes"], item["name"], item["sourceId"])
            )[:5]
            output[device][direction] = [
                {
                    "sourceId": leader["sourceId"],
                    "name": leader["name"],
                    "processCount": leader["processCount"],
                    "rateMiBps": latest.get(leader["sourceId"], {}).get("rateMiBps", 0.0),
                    "totalMiB": round(leader["totalBytes"] / MIB, 2),
                }
                for leader in leaders
            ]
    return output


def publish(payload, state_file):
    encoded = json.dumps(payload, ensure_ascii=False)
    if state_file is None:
        print(encoded, flush=True)
        return
    # Atomic replacement keeps the popup from reading partial JSON.
    temporary = state_file.with_name(state_file.name + ".tmp")
    with temporary.open("w", encoding="utf-8") as output:
        output.write(encoded + "\n")
    os.replace(temporary, state_file)


TRACE_SNAPSHOT = Path("/run/tensor-ssd-vfs/snapshot.json")


def read_vfs_trace():
    """A root-owned bpftrace process publishes read-only summarized snapshots.

    Reject stale data so the popup does not show an abandoned tracer as live.
    Keep the existing cgroup ranking as a fallback if tracing is not active.
    """
    try:
        data = json.loads(TRACE_SNAPSHOT.read_text())
        age = time.time() - float(data["collectedAt"])
        if 0 <= age < 3 and isinstance(data.get("filesystems"), dict):
            return data
    except (OSError, ValueError, KeyError, TypeError):
        pass
    return None


def apply_vfs_trace(reports, data):
    """Join traced VFS superblock IDs to verified findmnt kernel mount IDs.

    Unlike stat(mount).st_dev, findmnt MAJ:MIN matches the VFS s_dev from
    the kernel tracing data on this Btrfs system. Logical I/O is not physical
    device throughput. Multi-device Btrfs/RAID needs a different mapping.
    """
    matched = 0
    filesystems = data["filesystems"]
    for row in reports:
        fs_id = row.get("logicalFsId")
        if not fs_id:
            # No verified mountinfo ID: never guess an attribution.
            row["topReads"] = []
            row["topWrites"] = []
            continue
        source = filesystems.get(fs_id)
        if source is None:
            row["topReads"] = []
            row["topWrites"] = []
            continue
        row["topReads"] = source.get("topReads", [])
        row["topWrites"] = source.get("topWrites", [])
        matched += 1
    return matched


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--state-file", type=Path, help="write live JSON snapshots for Quickshell")
    options = parser.parse_args()
    state_file = options.state_file
    if state_file is not None:
        state_file.parent.mkdir(parents=True, exist_ok=True)

    drives = []
    groups = []
    previous_disk = {}
    previous_group = {}
    previous_user = {}
    user_rows = []
    last_busy = 0
    source_history = {}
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
                    drive.update(nvme_health(drive["device"]))
            except (OSError, ValueError, subprocess.SubprocessError):
                # Keep last known physical drives through transient lsblk errors.
                pass
            last_drive_refresh = tick

        if tick - last_group_refresh >= GROUP_REFRESH_SECONDS:
            groups, group_problem = discover_groups()
            last_group_refresh = tick

        reports, previous_disk = sample_physical(drives, previous_disk, tick)
        elapsed = tick - last_tick
        activity, previous_user = user_io(previous_user, elapsed)
        if activity:
            user_rows, last_busy = activity, tick
        elif tick - last_busy >= 5:
            user_rows = []
        top, previous_group, readable = sample_groups(
            groups, drives, previous_group, elapsed
        )
        # Capture all observed cgroup sources even while the popup is hidden.
        leaders = accumulate_sources(top, source_history, drives, elapsed)
        for row in reports:
            source = leaders.get(row["device"], {})
            row["topReads"] = source.get("read", [])
            row["topWrites"] = source.get("write", [])

        trace = read_vfs_trace()
        trace_mode = trace is not None
        traced = apply_vfs_trace(reports, trace) if trace_mode else 0

        # Empty io.stat data is not evidence that physical SSDs are idle.
        if trace_mode:
            status = (
                f"VFS by process group · {trace['observedSources']} tracked sources · "
                f"{trace.get('evictedSources', 0)} old entries pruned · "
                f"{traced} SSD filesystems mapped · physical rates separate"
            )
        elif group_problem:
            status = "Per-drive attribution unavailable · grouped user activity below"
        elif not readable:
            status = "Application io.stat files are inaccessible"
        else:
            observed = len({
                item
                for archives in source_history.values()
                for direction in ("read", "write")
                for item in archives[direction]
            })
            status = (f"Watching {len(groups)} I/O scopes · "
                      f"{observed} distinct active sources observed this monitor session; "
                      "multi-process scopes are grouped")

        payload = {
            "drives": reports, "attribution": status,
            "sampleSeconds": elapsed, "collectedAt": time.time(),
            "traceMode": trace_mode, "userIO": user_rows,
            "ioAge": round(tick - last_busy, 1) if user_rows else None,
        }
        try:
            publish(payload, state_file)
        except BrokenPipeError:
            return

        last_tick = tick
        time.sleep(max(0.0, SAMPLE_SECONDS - (time.monotonic() - tick)))


if __name__ == "__main__":
    main()
