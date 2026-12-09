#!/usr/bin/env python3
"""Read-only network monitoring for the Tensor Quickshell preview.

Every 500 ms sample kernel interface byte/packet/error counters from sysfs.
Select the primary default-route interface, as the original Waybar script
did. Update that route every 3 seconds and publish an atomic JSON snapshot
under XDG_RUNTIME_DIR for the standalone network pill.

No root privileges, persistent database, or network connections required.
Numbers are interface-level, not per-application or per-flow attribution.
"""
import argparse
from collections import deque
import json
import os
from pathlib import Path
import subprocess
import time

SAMPLE_SECONDS = 0.5
ROUTE_REFRESH_SECONDS = 3.0
WINDOW_SECONDS = 30.0
SYS_CLASS_NET = Path("/sys/class/net")

COUNTERS = (
    "rx_bytes", "tx_bytes", "rx_packets", "tx_packets",
    "rx_errors", "tx_errors", "rx_dropped", "tx_dropped",
)


def format_bps(bits):
    """Mirror Waybar's SI bits/sec units and compact precision."""
    if bits is None:
        return "…"
    bits = max(0.0, float(bits))
    if bits >= 1_000_000_000:
        value, unit = bits / 1_000_000_000, "Gb/s"
    elif bits >= 1_000_000:
        value, unit = bits / 1_000_000, "Mb/s"
    else:
        value, unit = bits / 1_000, "Kb/s"
    precision = 1 if value < 10 else 0
    return f"{value:.{precision}f} {unit}"


def format_bytes(count):
    count = float(max(0, count))
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if count < 1024 or unit == "TiB":
            return f"{count:.1f} {unit}" if unit != "B" else f"{count:.0f} B"
        count /= 1024


def default_interface():
    """Choose the lowest-metric IPv4 default, then IPv6 default."""
    for family in ("-4", "-6"):
        try:
            result = subprocess.run(
                ["ip", "-j", family, "route", "show", "default"],
                capture_output=True, text=True, check=True, timeout=3,
            )
            routes = json.loads(result.stdout)
            eligible = []
            for route in routes:
                interface = route.get("dev", "")
                if not interface or "/" in interface or interface == "lo":
                    continue
                if not (SYS_CLASS_NET / interface).exists():
                    continue
                try:
                    metric = int(route.get("metric", 0))
                except (ValueError, TypeError):
                    metric = 0
                eligible.append((metric, interface))
            if eligible:
                return min(eligible)[1]
        except (OSError, ValueError, subprocess.SubprocessError):
            continue
    return None


def read_counters(interface):
    """Return one consistent set of counters or None if a link disappeared."""
    if not interface:
        return None
    base = SYS_CLASS_NET / interface
    try:
        data = {key: int((base / "statistics" / key).read_text())
                for key in COUNTERS}
        data["operstate"] = (base / "operstate").read_text().strip()
        carrier = base / "carrier"
        data["carrier"] = carrier.read_text().strip() != "0" if carrier.exists() else None
        return data
    except (OSError, ValueError):
        return None


def sample_rates(interface, counters, previous, now):
    """Never report spurious traffic on startup, interface switch, or reset."""
    if counters is None or interface is None:
        return None, None, 0, 0, None
    if previous is None:
        return None, None, 0, 0, (interface, counters, now)
    old_interface, old_counts, old_time = previous
    elapsed = now - old_time
    if old_interface != interface or elapsed <= 0:
        return None, None, 0, 0, (interface, counters, now)
    received = counters["rx_bytes"] - old_counts["rx_bytes"]
    sent = counters["tx_bytes"] - old_counts["tx_bytes"]
    if received < 0 or sent < 0:
        return None, None, 0, 0, (interface, counters, now)
    return (received * 8 / elapsed, sent * 8 / elapsed,
            received, sent, (interface, counters, now))


def recent_stats(history, now):
    """Time-weighted mean and sampled peaks over the last 30 seconds."""
    while history and now - history[0][0] > WINDOW_SECONDS:
        history.popleft()
    if not history:
        return {"avgDownBps": None, "avgUpBps": None,
                "peakDownBps": None, "peakUpBps": None}
    duration = sum(row[3] for row in history)
    if duration <= 0:
        return {"avgDownBps": None, "avgUpBps": None,
                "peakDownBps": None, "peakUpBps": None}
    return {
        "avgDownBps": sum(row[1] * row[3] for row in history) / duration,
        "avgUpBps": sum(row[2] * row[3] for row in history) / duration,
        "peakDownBps": max(row[1] for row in history),
        "peakUpBps": max(row[2] for row in history),
    }


def atomic_publish(state_file, payload):
    state_file.parent.mkdir(parents=True, exist_ok=True)
    tmp = state_file.with_name(state_file.name + ".tmp")
    tmp.write_text(json.dumps(payload, separators=(",", ":")) + "\n", encoding="utf-8")
    os.replace(tmp, state_file)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--state-file", type=Path, required=True)
    args = parser.parse_args()

    interface = None
    previous = None
    history = deque()
    total_rx = total_tx = 0
    last_refresh = -ROUTE_REFRESH_SECONDS
    last_tick = time.monotonic()

    while True:
        tick = time.monotonic()
        if tick - last_refresh >= ROUTE_REFRESH_SECONDS:
            selected = default_interface()
            if selected != interface:
                interface = selected
                previous = None
                history.clear()
                total_rx = total_tx = 0
            last_refresh = tick

        counters = read_counters(interface)
        down_bps, up_bps, rx, tx, previous = sample_rates(
            interface, counters, previous, tick
        )
        if counters is not None and (counters["operstate"] == "down" or
                                     counters["carrier"] is False):
            down_bps = up_bps = None
            history.clear()
            previous = None
        elapsed = max(0.001, tick - last_tick)
        if down_bps is not None and up_bps is not None:
            total_rx += rx
            total_tx += tx
            history.append((tick, down_bps, up_bps, elapsed))
        stats = recent_stats(history, tick)
        online = down_bps is not None and up_bps is not None
        link = "online" if online else ("offline" if not interface else "connecting")
        if counters is not None and (counters["operstate"] == "down" or
                                     counters["carrier"] is False):
            link = "disconnected"

        payload = {
            "interface": interface,
            "link": link,
            "online": online,
            "downloadBps": down_bps,
            "uploadBps": up_bps,
            "downloadText": format_bps(down_bps),
            "uploadText": format_bps(up_bps),
            "sampleSeconds": elapsed,
            "collectedAt": time.time(),
            "totalDownBytes": total_rx,
            "totalUpBytes": total_tx,
            "totalDownText": format_bytes(total_rx),
            "totalUpText": format_bytes(total_tx),
            "rxPackets": counters.get("rx_packets") if counters else None,
            "txPackets": counters.get("tx_packets") if counters else None,
            "rxErrors": counters.get("rx_errors") if counters else None,
            "txErrors": counters.get("tx_errors") if counters else None,
            "rxDrops": counters.get("rx_dropped") if counters else None,
            "txDrops": counters.get("tx_dropped") if counters else None,
            "avgDownText": format_bps(stats["avgDownBps"]),
            "avgUpText": format_bps(stats["avgUpBps"]),
            "peakDownText": format_bps(stats["peakDownBps"]),
            "peakUpText": format_bps(stats["peakUpBps"]),
        }
        atomic_publish(args.state_file, payload)
        last_tick = tick
        time.sleep(max(0.0, SAMPLE_SECONDS - (time.monotonic() - tick)))


if __name__ == "__main__":
    main()
