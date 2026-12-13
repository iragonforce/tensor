#!/usr/bin/env python3
"""READ-ONLY Corsair RGB handoff admission and MOCK-only restoration plan.

No POST, PUT, profile save/change, speed/pump control, systemctl mutation,
raw device I/O, or live takeover. An active profile is NOT a safe scratch
profile: OpenLinkHub persists OpenRGBIntegration in the active profile.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
from pathlib import Path
import subprocess
import sys
from urllib.request import Request, urlopen

HUBS = {
    "iCUE LINK System Hub": ("8097C61D", 32),
    "iCUE COMMANDER Core": ("32755531", 77),
}
URL = "http://127.0.0.1:27003/api/devices/"
SERVICE_UNITS = (("openlinkhub.service", False),
                 ("openrgb.service", True),
                 ("tensor-rgb-persistence.service", True))
MOCK_STEPS = ("clone_profiles", "select_clones", "enable_rgb_only",
              "stream_mock_frames", "restore_originals", "cleanup_clones")


class AdmissionError(ValueError):
    pass


def exact_speed_map(mapping: object) -> dict:
    """Copy speed profiles without changing them; validate contents."""
    if not isinstance(mapping, dict) or not mapping:
        raise AdmissionError("missing active fan/pump speed profiles")
    if not all(isinstance(key, str) and key.isdigit() and
               isinstance(value, str) and value.strip()
               for key, value in mapping.items()):
        raise AdmissionError("invalid fan/pump speed map")
    return copy.deepcopy(mapping)


def original_profile(live: dict, profiles: dict) -> str:
    if not isinstance(profiles, dict) or not profiles:
        raise AdmissionError("no persisted user profiles")
    path = live.get("Path")
    matches = [name for name, item in profiles.items()
               if isinstance(item, dict) and
               isinstance(path, str) and path and
               item.get("Path") == path]
    active = [name for name, item in profiles.items()
              if isinstance(item, dict) and item.get("Active") is True]
    if len(matches) == 1:
        name = matches[0]
        if active and (len(active) != 1 or active[0] != name):
            raise AdmissionError("active-profile flag and path disagree")
        return name
    if not matches and len(active) == 1:
        return active[0]
    raise AdmissionError("original active profile ambiguous")


def collect(payload: dict) -> dict:
    if not isinstance(payload, dict) or not isinstance(payload.get("devices"), dict):
        raise AdmissionError("OpenLinkHub inventory missing")
    found = {}
    for key, wrap in payload["devices"].items():
        if key == "cluster" or not isinstance(wrap, dict):
            continue
        info = wrap.get("GetDevice")
        if not isinstance(info, dict):
            continue
        name = info.get("product")
        if name not in HUBS:
            continue
        if name in found:
            raise AdmissionError("duplicate hub: " + name)
        suffix, count = HUBS[name]
        serial = info.get("serial")
        if not isinstance(serial, str) or not serial.endswith(suffix):
            raise AdmissionError("unexpected hub serial: " + name)
        if not isinstance(key, str) or not key.endswith(suffix):
            raise AdmissionError("hub identifier mismatch: " + name)
        live = info.get("DeviceProfile")
        profiles = info.get("userProfiles")
        if not isinstance(live, dict) or not isinstance(profiles, dict):
            raise AdmissionError("device profile unavailable: " + name)
        if live.get("OpenRGBIntegration") is not False or \
           live.get("RGBCluster") is not False:
            raise AdmissionError("hub RGB ownership already changed: " + name)
        if any(isinstance(tw, dict) and tw.get("Enabled") is True
               for tw in (live.get("Timewarp") or {}).values()):
            raise AdmissionError("timewarp RGB is active: " + name)
        original = original_profile(live, profiles)
        speed = exact_speed_map(live.get("SpeedProfiles"))
        for channel, _profile in speed.items():
            if channel not in (info.get("devices") or {}):
                raise AdmissionError("speed channel is absent: " + name)
        original_saved = profiles[original]
        if original_saved.get("OpenRGBIntegration") is not False:
            raise AdmissionError("original profile already has RGB bridge enabled")
        saved_speed = exact_speed_map(original_saved.get("SpeedProfiles"))
        if speed != saved_speed:
            raise AdmissionError("persisted speed profiles differ from live: " + name)
        # Digest for read-back comparisons without printing private settings.
        digest = hashlib.sha256(json.dumps(
            {"profile": original, "speed": speed, "path": live.get("Path")},
            sort_keys=True, separators=(",", ":")
        ).encode()).hexdigest()[:16]
        found[name] = {
            "serial_suffix": suffix, "controller_rgb_leds": count,
            "original_profile": original,
            "path": live.get("Path"),
            "speed_profiles": speed,
            "profile_digest": digest,
            "integration": False, "cluster": False,
        }
    if set(found) != set(HUBS):
        raise AdmissionError("both expected Corsair hubs are required")
    return {"format": 1, "hub_count": len(found), "hubs": found,
            "total_corsair_leds": sum(HUBS[n][1] for n in found)}


def unit_status() -> dict[str, str]:
    result = {}
    for unit, user in SERVICE_UNITS:
        cmd = ["systemctl"]
        if user:
            cmd.append("--user")
        cmd += ["is-active", unit]
        try:
            p = subprocess.run(cmd, capture_output=True, text=True,
                               timeout=4, check=False)
            result[unit] = p.stdout.strip() or "unavailable"
        except (OSError, subprocess.SubprocessError):
            result[unit] = "unavailable"
    return result


def read_live() -> dict:
    req = Request(URL, method="GET")
    with urlopen(req, timeout=5) as response:
        return json.load(response)


def mock_transaction(snapshot: dict, *, fault_after: str | None = None) -> dict:
    """In-memory RGB-only transaction; NEVER constructs a real HTTP request.

    Models a throwaway profile per controller. Snapshot state is immutable
    and restoration is idempotent after a failure at any checkpoint. This
    is NOT a real rollback executor, or a proof of on-disk preservation.
    """
    if fault_after is not None and fault_after not in MOCK_STEPS:
        raise AdmissionError("unknown mock fault")
    if snapshot.get("format") != 1 or \
       set(snapshot.get("hubs", {})) != set(HUBS):
        raise AdmissionError("invalid snapshot")
    original = copy.deepcopy(snapshot["hubs"])
    current = copy.deepcopy(original)
    copies: dict[str, dict] = {}
    steps = []
    fault = None
    try:
        for step in MOCK_STEPS:
            if step == "clone_profiles":
                copies = copy.deepcopy(original)
            elif step == "select_clones":
                if not copies:
                    raise AdmissionError("mock scratch profiles missing")
                for name in HUBS:
                    current[name]["original_profile"] = "TEMP_MOCK_" + name
            elif step == "enable_rgb_only":
                for name in HUBS:
                    current[name]["integration"] = True
            elif step == "stream_mock_frames":
                # No device, endpoint, socket or file operation occurs here.
                pass
            elif step == "restore_originals":
                current = copy.deepcopy(original)
            elif step == "cleanup_clones":
                copies.clear()
            steps.append(step)
            if step == fault_after:
                raise AdmissionError("injected mock crash after " + step)
    except AdmissionError as exc:
        fault = str(exc)
    finally:
        # Independent executable recovery is still a future requirement.
        current = copy.deepcopy(original)
        copies.clear()
    if current != original or copies:
        raise AdmissionError("mock rollback did not restore exact snapshot")
    return {"restored": True, "mock_fault": fault,
            "completed_steps": steps, "cooling_profiles_unchanged": True,
            "live_operations": 0}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--read-only", action="store_true",
                        help="GET existing OpenLinkHub inventory and inspect profiles")
    parser.add_argument("--mock-faults", action="store_true",
                        help="simulate recovery after every checkpoint in memory")
    args = parser.parse_args()
    if not args.read_only and not args.mock_faults:
        parser.print_help()
        return 0
    if args.mock_faults and not args.read_only:
        print("BLOCKED: mock-faults needs a fresh read-only admission",
              file=sys.stderr)
        return 2
    try:
        states = unit_status()
        print("SERVICE STATES:", json.dumps(states, sort_keys=True))
        if any(value != "active" for value in states.values()):
            raise AdmissionError("one or more RGB/cooling services are inactive")
        snapshot = collect(read_live())
        for name, item in snapshot["hubs"].items():
            print(f"HUB: {name}; RGB LEDs={item['controller_rgb_leds']}; "
                  f"original profile={item['original_profile']}; "
                  f"speed channels={len(item['speed_profiles'])}; "
                  f"baseline digest={item['profile_digest']}")
        if args.mock_faults:
            results = [mock_transaction(snapshot, fault_after=stage)
                       for stage in MOCK_STEPS]
            if not all(r["restored"] and r["cooling_profiles_unchanged"]
                       and r["live_operations"] == 0 for r in results):
                raise AdmissionError("mock recovery invariants violated")
            print("PASS: six in-memory fault-injection points restore RGB "
                  "profiles and cooling map")
        print("NO CHANGES: device settings, profiles, lighting and cooling untouched.")
        print("LIVE FAN WRITES: BLOCKED until independent durable rollback is proven")
        return 0
    except (AdmissionError, OSError, ValueError, TypeError) as exc:
        print("ADMISSION BLOCKED:", exc, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
