#!/usr/bin/env python3
"""Read-only eligibility check for a *future* native DDR5 RGB hardware pilot.

No device files are opened, no low-level writes are sent, no profiles are
loaded, no systemd units are changed, and no snapshots are modified.
This tool can NEVER authorize a write. Its role is to locate blockers.
"""
from __future__ import annotations

import json
import os
import pathlib
import re
import stat
import subprocess
import sys
import urllib.request

RAM = "Corsair Vengeance RGB DDR5"
BOARD = "ASUS ROG STRIX X870-A GAMING WIFI"
GPU = "ASUS TUF GeForce RTX 5070 Gaming OC"
LOCATIONS = ("0x19", "0x1b")


def check_inventory(devices):
    """Validate OpenRGB metadata, with no I2C/HID access."""
    issues = []
    if len(devices) != 4:
        issues.append(f"expected 4 OpenRGB controllers, got {len(devices)}")
    ram = [d for d in devices if d.get("name") == RAM]
    if len(ram) != 2:
        issues.append(f"expected 2 Corsair Vengeance RGB DDR5 controllers, got {len(ram)}")
    else:
        seen = set()
        for d in ram:
            loc = d.get("location", "").lower()
            targets = [addr for addr in LOCATIONS if "address " + addr in loc]
            if "/dev/i2c-8" not in loc or len(targets) != 1:
                issues.append("RAM does not map unambiguously to the verified /dev/i2c-8 addresses")
                continue
            seen.add(targets[0])
            if d.get("leds") != 10:
                issues.append(f"RAM {targets[0]} has an unexpected LED count")
            # Native SMBus frames have their own encoding; an existing hardware
            # effect such as Rain is a restoration target, not a preflight
            # blocker. A *future* exclusive-owner test must capture this mode.
            mode = d.get("mode")
            if not isinstance(mode, str) or not mode.strip():
                issues.append(f"RAM {targets[0]} has no readable active mode")
        if seen != set(LOCATIONS):
            issues.append("RAM addresses are not exactly 0x19 and 0x1b")

    for name, count, location in (
        (GPU, 4, "/dev/i2c-11"),
        (BOARD, 13, "/dev/hidraw3")
    ):
        found = [d for d in devices if d.get("name") == name]
        if len(found) != 1:
            issues.append(f"missing/duplicate controller: {name}")
        elif found[0].get("leds") != count or location not in found[0].get("location", ""):
            issues.append(f"controller topology differs from audit: {name}")
    return issues


def check_snapshot(snapshot):
    issues = []
    if not isinstance(snapshot, dict) or snapshot.get("format") != 3:
        return ["saved reboot snapshot is missing format-3 device state"]
    devices = snapshot.get("native_devices")
    if not isinstance(devices, list) or len(devices) != 4:
        return ["saved reboot snapshot does not contain four native devices"]
    for device in devices:
        if not isinstance(device, dict) or not isinstance(device.get("identity"), list):
            issues.append("snapshot contains an invalid native device identity")
            break
        if not isinstance(device.get("colors"), list) or not isinstance(device.get("mode"), dict):
            issues.append("snapshot is missing per-LED colours or mode data")
            break
    if not isinstance(snapshot.get("hub"), dict) or len(snapshot["hub"]) != 2:
        issues.append("saved reboot snapshot is missing two OpenLinkHub controller records")
    return issues


def check_hubs(payload):
    issues = []
    items = payload.get("devices") if isinstance(payload, dict) else None
    if not isinstance(items, dict):
        return ["OpenLinkHub device API returned no controller inventory"]
    found = {}
    for entry in items.values():
        if not isinstance(entry, dict):
            continue
        device = entry.get("GetDevice") or {}
        if not isinstance(device, dict):
            continue
        name = device.get("product")
        if name in ("iCUE LINK System Hub", "iCUE COMMANDER Core"):
            found[name] = device
    for name in ("iCUE LINK System Hub", "iCUE COMMANDER Core"):
        if name not in found:
            issues.append("OpenLinkHub controller missing: " + name)
        elif (found[name].get("DeviceProfile") or {}).get("OpenRGBIntegration"):
            issues.append("OpenRGB bridge unexpectedly enabled for " + name)
    return issues


def unit_state(name, *args):
    try:
        result = subprocess.run(
            ["systemctl", *args, "show", name, "--property=ActiveState",
             "--property=Restart", "--property=PartOf", "--property=Requires",
             "--property=FragmentPath", "--no-pager"],
            check=True, text=True, capture_output=True, timeout=5
        )
    except (OSError, subprocess.SubprocessError):
        return None
    return dict(line.split("=", 1) for line in result.stdout.splitlines() if "=" in line)


def openrgb_metadata():
    from openrgb import OpenRGBClient
    client = OpenRGBClient("127.0.0.1", 6742,
                           name="Tensor native RGB pilot preflight (read-only)")
    try:
        result = []
        for d in client.devices:
            mode = d.modes[d.active_mode].name if d.modes else ""
            result.append({
                "name": d.name,
                "location": d.metadata.location,
                "leds": len(d.colors),
                "mode": mode,
            })
        return result
    finally:
        client.disconnect()


def main():
    print("=== TENSOR DDR5 NATIVE PILOT — READ-ONLY PREFLIGHT ===")
    issues = []
    for name, prefix in (
        ("openrgb.service", "--user"),
        ("tensor-rgb-persistence.service", "--user"),
        ("openlinkhub.service", ""),
    ):
        opts = ["--user"] if prefix else []
        state = unit_state(name, *opts)
        if state is None:
            issues.append(f"cannot inspect unit {name}")
            continue
        active = state.get("ActiveState", "")
        print(f"{name}: {active}")
        if active != "active":
            issues.append(f"baseline service not active: {name}")
        if name == "tensor-rgb-persistence.service":
            if "openrgb.service" not in state.get("Requires", ""):
                issues.append("persistence unit dependency differs from reviewed design")
    marker = pathlib.Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")) / "tensor-visual-standby.json"
    print("Standby marker:", "present" if marker.exists() else "absent")
    if marker.exists():
        issues.append("visual standby or recovery is active; no RGB pilot permitted")

    path = pathlib.Path("/dev/i2c-8")
    try:
        info = path.stat()
        identified = stat.S_ISCHR(info.st_mode) and os.major(info.st_rdev) == 89 and os.minor(info.st_rdev) == 8
        print("/dev/i2c-8 kernel character-device identity:", "verified" if identified else "mismatch")
        if not identified:
            issues.append("unexpected /dev/i2c-8 device identity")
    except OSError:
        issues.append("/dev/i2c-8 unavailable")

    try:
        devices = openrgb_metadata()
        print("OpenRGB controller count:", len(devices))
        issues.extend(check_inventory(devices))
        for d in devices:
            if d["name"] == RAM:
                print("RAM:", d["location"], "LEDs:", d["leds"],
                      "original mode to preserve:", d["mode"])
    except Exception as exc:
        issues.append("OpenRGB SDK readback failed: " + type(exc).__name__)

    try:
        request = urllib.request.Request("http://127.0.0.1:27003/api/devices/",
                                          method="GET")
        with urllib.request.urlopen(request, timeout=5) as response:
            issues.extend(check_hubs(json.load(response)))
        print("OpenLinkHub: inventory read")
    except Exception as exc:
        issues.append("OpenLinkHub readback failed: " + type(exc).__name__)

    state_dir = pathlib.Path.home() / ".local/state/tensor-control"
    snapshot_path = state_dir / "reboot-rgb-snapshot.json"
    try:
        snapshot = json.loads(snapshot_path.read_text())
        issues.extend(check_snapshot(snapshot))
        print("Saved reboot snapshot: format", snapshot.get("format"),
              "with", len(snapshot.get("native_devices", [])), "native devices")
        print("NOTE: periodic reboot snapshot is NOT a fresh pilot rollback snapshot")
    except (OSError, ValueError, TypeError, AttributeError):
        issues.append("saved reboot RGB snapshot missing or unreadable")
    for name in ("Default", "Off"):
        if not (pathlib.Path.home() / ".config/OpenRGB/profiles" / f"{name}.json").is_file():
            issues.append(f"saved OpenRGB {name} profile missing")

    print("\n=== BASELINE CHECKS ===")
    if issues:
        for issue in issues:
            print("BLOCKER:", issue)
    else:
        print("PASS: baseline metadata matches the reviewed Tensor inventory.")
    print("\n=== HARDWARE WRITE GATE ===")
    print("BLOCKED: no deployed exclusive-owner handoff, independent watchdog,")
    print("         fresh pilot snapshot, or restoration executor yet.")
    print("No Linux I2C devices were opened. No profiles/services changed.")
    return 1 if issues else 0


if __name__ == "__main__":
    sys.exit(main())
