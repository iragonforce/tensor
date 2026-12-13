#!/usr/bin/env python3
"""Stage 17: read-only admission for restoring real Corsair RGB profiles.

Checks original exact-byte backups against the CURRENT on-disk profiles
and current OpenLinkHub REST inventory. Documents precise limited
restoration operations but CANNOT execute them. No POST/PUT, no systemctl
changes, no HID/I2C, no user profile switches, no fan/pump commands.
"""
from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path
import sys

import rgb_olh_lease_plan as plan
import rgb_olh_profile_backup as backups

HUB_NAMES = frozenset(plan.HUBS)
ACTIONS = (
    ("disable_rgb_only", "POST", "/api/color/setOpenRgbIntegration", "mode=0"),
    ("select_original_profile", "POST", "/api/userProfile/change", "original name"),
    ("verify_cooling", "GET", "/api/devices/", "unchanged speed map"),
)
# These are intentionally documentation data, NOT executable HTTP methods.


class RestoreAdmissionError(RuntimeError):
    pass


def validate_snapshot(snapshot_dir: Path, inventory: dict) -> dict:
    if os.geteuid() == 0:
        raise RestoreAdmissionError("run as normal desktop user, not root")
    if not snapshot_dir.is_absolute():
        raise RestoreAdmissionError("snapshot directory must be absolute")
    backups.safe_components(snapshot_dir)
    manifest = backups.verify_backup(snapshot_dir)
    baseline = plan.collect(inventory)
    active = backups.audit(inventory)
    if set(active) != HUB_NAMES or set(manifest["profiles"]) != HUB_NAMES:
        raise RestoreAdmissionError("both original profiles are required")
    result = {}
    for name in sorted(HUB_NAMES):
        current = active[name]
        saved = manifest["profiles"][name]
        if (saved["original_profile"] != current["profile"] or
                saved["source_path"] != current["path"] or
                saved["serial_suffix"] != current["serial_suffix"] or
                saved["bytes"] != current["bytes"] or
                saved["sha256"] != current["sha256"]):
            raise RestoreAdmissionError("on-disk profile drift since backup: " + name)
        full = snapshot_dir / saved["filename"]
        raw = backups.open_original(full)
        if raw != current["raw"] or \
           hashlib.sha256(raw).hexdigest() != saved["sha256"]:
            raise RestoreAdmissionError("protected bytes no longer match source: " + name)
        original_path = Path(current["path"])
        dir_writable = os.access(original_path.parent, os.W_OK | os.X_OK)
        file_writable = os.access(original_path, os.W_OK)
        result[name] = {
            "leds": plan.HUBS[name][1],
            "profile": current["profile"],
            "sha256_prefix": current["sha256"][:16],
            "speed_channels": current["speed_channels"],
            "original_file_user_writable": bool(file_writable and dir_writable),
        }
    if set(result) != HUB_NAMES or sum(v["leds"] for v in result.values()) != 109:
        raise RestoreAdmissionError("unknown RGB controller layout")
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", type=Path, required=True)
    parser.add_argument("--read-only", action="store_true", required=True,
                        help="verify CURRENT baseline and backup, without any writes")
    args = parser.parse_args()
    try:
        states = plan.unit_status()
        if any(value != "active" for value in states.values()):
            raise RestoreAdmissionError("OpenRGB/persistence/OpenLinkHub inactive")
        checked = validate_snapshot(args.snapshot, plan.read_live())
        for name, hub in checked.items():
            print(f"PROFILE MATCH: {name} {hub['leds']} LEDs;"
                  f" original={hub['profile']};"
                  f" speed channels={hub['speed_channels']};"
                  f" sha256={hub['sha256_prefix']};"
                  f" original path user-writable={hub['original_file_user_writable']}")
        print("READ-ONLY RESTORE DESIGN:")
        for step, method, url, hint in ACTIONS:
            print(f"  WOULD {step}: {method} {url} ({hint})")
        print("NO ACTIONS EXECUTED. Original profiles, RGB and cooling unchanged.")
        print("LIVE RESTORE/ANIMATION STILL BLOCKED: independently restarted"
              " recovery and safe scratch profile activation are not implemented.")
        return 0
    except (OSError, ValueError, TypeError, RestoreAdmissionError,
            plan.AdmissionError, backups.ProfileAuditError) as exc:
        print("RESTORE ADMISSION BLOCKED:", exc, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
