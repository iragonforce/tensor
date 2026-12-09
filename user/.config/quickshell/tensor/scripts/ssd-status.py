#!/usr/bin/env python3
"""Stream SSD usage and per-device I/O rates for Tensor's Quickshell preview.

Uses lsblk to discover physical nonrotating disks, df for the representative
mounted filesystem on each, and /sys/block/<device>/stat for throughput.
Does not write to disks or modify configuration.
"""
import json
import os
from pathlib import Path
import subprocess
import sys
import time

SAMPLE_SECONDS = 2.0
REFRESH_SECONDS = 30.0
SECTOR_BYTES = 512  # Linux block statistics always count 512-byte sectors.
MIB = 1024 * 1024


def mounts_in_tree(node):
    result = [m for m in (node.get("mountpoints") or []) if isinstance(m, str) and m.startswith("/")]
    for child in node.get("children") or []:
        result.extend(mounts_in_tree(child))
    return result


def representative_mount(node):
    mounts = sorted(set(mounts_in_tree(node)))
    if "/" in mounts:
        return "/"
    # Prefer a data filesystem over a boot/EFI or temporary mount.
    normal = [m for m in mounts if not m.startswith(("/boot", "/efi", "/run"))]
    return min(normal, key=lambda m: (m.count("/"), len(m), m)) if normal else None


def discover_ssds():
    completed = subprocess.run(
        ["lsblk", "--json", "--bytes", "--output", "NAME,TYPE,ROTA,MODEL,MOUNTPOINTS"],
        text=True, capture_output=True, check=True, timeout=5,
    )
    rows = json.loads(completed.stdout).get("blockdevices", [])
    drives = []
    for row in rows:
        if row.get("type") != "disk" or row.get("rota") not in (False, 0, "0"):
            continue
        name = row.get("name") or ""
        # Never mistake zram, loop, or other virtual devices for physical SSDs.
        if not name or name.startswith(("loop", "zram", "ram", "dm-", "md")):
            continue
        if not (Path("/sys/block") / name / "stat").is_file():
            continue
        drives.append({
            "device": name,
            "model": (row.get("model") or "").strip(),
            "mount": representative_mount(row),
        })
    return sorted(drives, key=lambda drive: drive["device"])


def disk_usage(mount):
    if not mount:
        return {"usedPercent": None, "used": None, "size": None, "free": None}
    try:
        proc = subprocess.run(
            ["df", "-hP", "--", mount],
            text=True, capture_output=True, check=True, timeout=5,
        )
        parts = proc.stdout.splitlines()[-1].split()
        return {
            "usedPercent": int(parts[-2].rstrip("%")),
            "used": parts[-4],
            "size": parts[-5],
            "free": parts[-3],
        }
    except (OSError, ValueError, IndexError, subprocess.SubprocessError):
        return {"usedPercent": None, "used": None, "size": None, "free": None}


def sector_counts(device):
    try:
        stat = (Path("/sys/block") / device / "stat").read_text().split()
        return (int(stat[2]), int(stat[6]))
    except (OSError, ValueError, IndexError):
        return None


def sample(drives, previous):
    now = time.monotonic()
    reports = []
    next_previous = {}
    for index, drive in enumerate(drives, start=1):
        name = drive["device"]
        current = sector_counts(name)
        old = previous.get(name)
        read_speed = write_speed = None
        if current and old:
            before, old_time = old
            elapsed = now - old_time
            if elapsed > 0 and current[0] >= before[0] and current[1] >= before[1]:
                read_speed = round((current[0] - before[0]) * SECTOR_BYTES / MIB / elapsed, 1)
                write_speed = round((current[1] - before[1]) * SECTOR_BYTES / MIB / elapsed, 1)
        if current:
            next_previous[name] = (current, now)
        reports.append({
            "number": index,
            **drive,
            "readMiBps": read_speed,
            "writeMiBps": write_speed,
        })
    return reports, next_previous


def tooltip_for(drives, error=None):
    if not drives:
        return "SSDs: none detected" + (("\n" + error) if error else "")
    descriptions = []
    for d in drives:
        model = (" — " + d["model"]) if d["model"] else ""
        usage = (str(d["usedPercent"]) + "% (" + d["used"] + " / " + d["size"] + ")"
                 if d.get("usedPercent") is not None else "not available")
        def rate(value):
            return ("measuring…" if value is None else f"{value:.1f} MiB/s")
        descriptions.append(
            f"SSD {d['number']}: {d['device']}{model}\n"
            f"Mount: {d.get('mount') or 'unmounted'} | Used: {usage}\n"
            f"Read: {rate(d['readMiBps'])} | Write: {rate(d['writeMiBps'])}"
        )
    return "\n\n".join(descriptions) + "\nClick SSD icon: open btop"


def main():
    drives = []
    previous = {}
    last_refresh = -REFRESH_SECONDS
    problem = None
    while True:
        started = time.monotonic()
        if started - last_refresh >= REFRESH_SECONDS:
            try:
                drives = discover_ssds()
                for drive in drives:
                    drive.update(disk_usage(drive["mount"]))
                problem = None
            except (OSError, ValueError, subprocess.SubprocessError) as exc:
                problem = f"Device discovery failed: {exc}"
            last_refresh = started

        results, previous = sample(drives, previous)
        payload = {"drives": results, "tooltip": tooltip_for(results, problem)}
        try:
            print(json.dumps(payload, ensure_ascii=False), flush=True)
        except BrokenPipeError:
            return
        time.sleep(max(0.0, SAMPLE_SECONDS - (time.monotonic() - started)))


if __name__ == "__main__":
    main()
