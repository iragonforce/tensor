#!/usr/bin/env python3
"""CPU, RAM and display-aware GPU process telemetry for Quickshell.

Unprivileged monitor. Read /proc CPU time at 500 ms and collect PSS from
/proc/PID/smaps_rollup every five seconds. Each process identity is
(PID, starttime), not PID alone. Snapshot to XDG_RUNTIME_DIR atomically.
No privileged tracing or persistent history. A PSS permission failure is
reported as an RSS fallback, not mislabelled as PSS.
"""
import argparse
from collections import deque
import json
import os
from pathlib import Path
import subprocess
import time

PROC = Path("/proc")
MIB = 1024 * 1024
SAMPLE_INTERVAL = 0.5
MEMORY_INTERVAL = 5.0
HISTORY_SAMPLES = 120  # 60 seconds at 500 ms
CPU_AVERAGE_SECONDS = 5.0


def system_load():
    """Kernel load averages and elapsed boot time, including suspend."""
    return {"load": list(os.getloadavg()),
            "uptimeSeconds": int(time.clock_gettime(time.CLOCK_BOOTTIME))}


def cpu_totals():
    fields = (PROC / "stat").read_text().splitlines()[0].split()[1:]
    numbers = list(map(int, fields[:10]))
    idle = numbers[3] + numbers[4]
    # guest and guest_nice are already included in user and nice.
    total = sum(numbers[:8])
    return total, idle, numbers[0] + numbers[1], numbers[2] + numbers[5] + numbers[6]


def parse_proc_stat(raw):
    """Handle arbitrary parentheses/spaces inside comm without shifting fields."""
    close = raw.rfind(")")
    open_at = raw.find("(")
    if open_at < 0 or close < open_at:
        raise ValueError("Malformed /proc/PID/stat")
    pid = int(raw[:open_at].strip())
    comm = raw[open_at + 1:close]
    parts = raw[close + 2:].split()
    # Relative indices 11 utime, 12 stime, 19 starttime, 21 rss pages.
    if len(parts) < 22:
        raise ValueError("Truncated /proc/PID/stat")
    return pid, comm, int(parts[11]) + int(parts[12]), int(parts[19]), int(parts[21])


def processes():
    result = {}
    for directory in PROC.iterdir():
        if not directory.name.isdigit():
            continue
        try:
            pid, comm, ticks, started, rss_pages = parse_proc_stat(
                (directory / "stat").read_text()
            )
        except (OSError, ValueError, IndexError):
            continue
        key = (pid, started)
        result[key] = {
            "pid": pid, "start": started, "name": comm,
            "ticks": ticks, "rssBytes": rss_pages * os.sysconf("SC_PAGE_SIZE"),
        }
    return result


def meminfo():
    raw = {}
    for line in (PROC / "meminfo").read_text().splitlines():
        key, _, value = line.partition(":")
        parts = value.split()
        if parts:
            raw[key] = int(parts[0]) * 1024
    total = raw["MemTotal"]
    available = raw.get("MemAvailable", raw.get("MemFree", 0))
    swap_total = raw.get("SwapTotal", 0)
    swap_free = raw.get("SwapFree", 0)
    return {
        "totalBytes": total, "availableBytes": available,
        "usedBytes": max(0, total - available),
        "usedPercent": round((total - available) / total * 100, 1),
        "swapTotalBytes": swap_total,
        "swapUsedBytes": max(0, swap_total - swap_free),
        "cachedBytes": raw.get("Cached", 0) + raw.get("SReclaimable", 0),
        "bufferBytes": raw.get("Buffers", 0),
    }


def pss_bytes(pid):
    """Return proportional resident memory, or None when inaccessible."""
    try:
        for line in (PROC / str(pid) / "smaps_rollup").read_text().splitlines():
            if line.startswith("Pss:"):
                return int(line.split()[1]) * 1024
    except (OSError, ValueError, IndexError):
        pass
    return None


def memory_top(current):
    rows = []
    for entry in current.values():
        pss = pss_bytes(entry["pid"])
        rows.append({
            "name": entry["name"], "pid": entry["pid"],
            "sourceId": f"{entry['pid']}:{entry['start']}",
            "memoryBytes": pss if pss is not None else entry["rssBytes"],
            "rssBytes": entry["rssBytes"],
            "method": "PSS" if pss is not None else "RSS",
        })
    return sorted(rows, key=lambda item: -item["memoryBytes"])[:10]


def update_cpu(previous, current, elapsed, hz, cores, history, now):
    active = set(current)
    for key in list(history):
        if key not in active:
            del history[key]
    for key, entry in current.items():
        before = previous.get(key)
        if not before:
            continue
        diff = entry["ticks"] - before["ticks"]
        if diff < 0 or elapsed <= 0:
            continue
        values = history.setdefault(key, deque())
        values.append((now, diff))
        while values and now - values[0][0] > CPU_AVERAGE_SECONDS:
            values.popleft()

    # 100% = one fully occupied logical CPU; processes may exceed 100%.
    rows = []
    for key, values in history.items():
        entry = current.get(key)
        if not entry or not values:
            continue
        ticks = sum(row[1] for row in values)
        span = max(elapsed, min(CPU_AVERAGE_SECONDS, now - values[0][0] + elapsed))
        cpu_pct = 100.0 * ticks / (hz * span)
        rows.append({
            "name": entry["name"], "pid": entry["pid"],
            "sourceId": f"{entry['pid']}:{entry['start']}",
            "cpuPercent": round(max(0, cpu_pct), 1),
        })
    return sorted(rows, key=lambda item: -item["cpuPercent"])[:10]


def cpu_temperature():
    base = Path("/sys/class/hwmon")
    try:
        for sensor in base.iterdir():
            name = (sensor / "name").read_text().strip()
            if name not in ("k10temp", "zenpower"):
                continue
            for field in ("temp1_input", "temp2_input"):
                path = sensor / field
                if path.exists():
                    return round(int(path.read_text()) / 1000, 1)
    except (OSError, ValueError):
        return None
    return None


def cpu_frequency():
    path = Path("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq")
    try:
        return round(int(path.read_text()) / 1_000_000, 2)
    except (OSError, ValueError):
        return None


def gpu_leaders(raw):
    """Use pmon column names; newer drivers add columns before the name."""
    columns = []
    rows = []
    for line in raw.splitlines():
        if line.startswith("#"):
            if "pid" in line:
                columns = line[1:].split()
            continue
        if not columns:
            continue
        cells = dict(zip(columns, line.split(None, len(columns) - 1)))
        try:
            pid = int(cells["pid"])
            sm, fb = cells["sm"], cells["fb"]
            rows.append({"pid": pid, "name": cells["command"][:48],
                         "sm": int(sm) if sm.isdigit() else None,
                         "vram": int(fb) if fb.isdigit() else None})
        except (KeyError, ValueError):
            continue
    return {field: sorted((row for row in rows if row[field] is not None),
                          key=lambda row: (-row[field], row["pid"]))[:5]
            for field in ("sm", "vram")}


def gpu_snapshot():
    """Read NVIDIA sensors and process activity only while a Hyprland display is awake.

    Tensor's GPU-standby lifecycle must not be interrupted by telemetry.
    Fail closed if the live display state cannot be verified rather than
    invoking nvidia-smi and potentially waking the card.
    """
    empty = {"available": False, "temperatureC": None,
             "utilizationPercent": None, "usedMiB": None, "totalMiB": None}
    try:
        command = ["hyprctl", "-j"]
        if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
            # The collector can start before Hyprland exports its environment.
            # With multiple sessions, don't guess which display state to use.
            response = subprocess.run(
                [*command, "instances"], capture_output=True,
                text=True, check=True, timeout=2,
            )
            instances = json.loads(response.stdout)
            if not isinstance(instances, list) or len(instances) != 1:
                return {**empty, "reason": "Cannot verify display power state"}
            instance = instances[0].get("instance") if isinstance(instances[0], dict) else None
            if not isinstance(instance, str) or not instance:
                return {**empty, "reason": "Cannot verify display power state"}
            command.extend(["-i", instance])
        response = subprocess.run(
            [*command, "monitors"], capture_output=True,
            text=True, check=True, timeout=2,
        )
        monitors = json.loads(response.stdout)
        if (not isinstance(monitors, list) or
            not any(m.get("dpmsStatus") in (True, 1)
                    and not m.get("disabled", False)
                    for m in monitors if isinstance(m, dict))):
            return {**empty, "reason": "Display in standby or unavailable"}
    except (OSError, ValueError, subprocess.SubprocessError):
        return {**empty, "reason": "Cannot verify display power state"}

    try:
        result = subprocess.run(
            ["nvidia-smi", "--id=0",
             "--query-gpu=temperature.gpu,utilization.gpu,memory.used,memory.total",
             "--format=csv,noheader,nounits"],
            capture_output=True, text=True, check=True, timeout=3,
        )
        cells = [v.strip() for v in result.stdout.splitlines()[0].split(",")]
        if len(cells) != 4:
            raise ValueError("Unexpected nvidia-smi fields")
        temp, util, used, total = map(float, cells)
        try:
            sample = subprocess.run(
                ["nvidia-smi", "pmon", "-i", "0", "-s", "um", "-c", "1"],
                capture_output=True, text=True, check=True, timeout=1,
            )
            leaders = gpu_leaders(sample.stdout)
        except (OSError, ValueError, subprocess.SubprocessError):
            leaders = {}

        return {
            "available": True, "temperatureC": round(temp, 1),
            "utilizationPercent": round(util, 1),
            "usedMiB": round(used, 1), "totalMiB": round(total, 1),
            "leaders": leaders, "reason": "",
        }
    except (OSError, ValueError, IndexError, subprocess.SubprocessError):
        return {**empty, "reason": "NVIDIA telemetry unavailable"}


def publish(path, payload):
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_name(path.name + ".tmp")
    temp.write_text(json.dumps(payload, separators=(",", ":")) + "\n")
    os.replace(temp, path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--state-file", type=Path, required=True)
    args = parser.parse_args()
    hz = os.sysconf("SC_CLK_TCK")
    cores = os.cpu_count() or 1
    previous = {}
    previous_cpu = None
    history = {}
    graph = deque(maxlen=HISTORY_SAMPLES)
    cpu_rows = []
    memory_rows = []
    memory = {}
    temperature = None
    frequency = None
    last_mem = -MEMORY_INTERVAL
    last_meta = -2.0
    last_tick = time.monotonic()
    while True:
        now = time.monotonic()
        current = processes()
        elapsed = max(.001, now - last_tick)
        totals = cpu_totals()
        if previous_cpu is not None:
            total, idle, user, system = (
                max(0, new - old) for new, old in zip(totals, previous_cpu)
            )
            active = max(0, total - idle)
            cpu_pct = round(100 * active / total, 1) if total else 0.0
            user_pct = round(100 * user / total, 1) if total else 0.0
            system_pct = round(100 * system / total, 1) if total else 0.0
        else:
            cpu_pct = user_pct = system_pct = 0.0
        previous_cpu = totals
        cpu_rows = update_cpu(previous, current, elapsed, hz, cores, history, now)
        previous = current

        if now - last_mem >= MEMORY_INTERVAL:
            memory = meminfo()
            memory_rows = memory_top(current)
            last_mem = now
        if now - last_meta >= 2.0:
            temperature = cpu_temperature()
            frequency = cpu_frequency()
            last_meta = now
        gpu = gpu_snapshot()

        graph.append({"cpu": cpu_pct, "user": user_pct,
                      "system": system_pct, "ram": memory.get("usedPercent", 0)})
        payload = {
            "collectedAt": time.time(), "sampleSeconds": elapsed,
            "cpu": {**system_load(), "usagePercent": cpu_pct, "userPercent": user_pct,
                    "systemPercent": system_pct, "cores": cores,
                    "temperatureC": temperature, "frequencyGHz": frequency,
                    "topProcesses": cpu_rows},
            "memory": {**memory, "topProcesses": memory_rows,
                       "method": "PSS with explicit RSS fallback"},
            "gpu": gpu,
            "history": list(graph),
        }
        publish(args.state_file, payload)
        last_tick = now
        time.sleep(max(0, SAMPLE_INTERVAL - (time.monotonic() - now)))


if __name__ == "__main__":
    main()
