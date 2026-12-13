#!/usr/bin/env python3
"""Real five-second Tensor RGB gradient, with independent systemd shutdown.

LIVE MODE DOES modify OpenLinkHub's *current* default profile temporarily:
its OpenRGBIntegration switch is enabled, then disabled via REST. It never
touches speed endpoints, raw HID, I2C or the running cooling service.
OpenLinkHub may reserialize the active profile; protected exact-byte
backups remain available in the original snapshot directory.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import secrets
import stat
import subprocess
import sys
import time
from urllib.request import Request, urlopen

import rgb_olh_lease_plan as baseline
import rgb_olh_restore_audit as audit
from rgb_pilot_guardian import process_identity

ROOT = Path(__file__).resolve().parent
CONTROLLER = ROOT / "build" / "rgb-unified"
SESSION_ROOT = Path.home() / ".local/state/tensor-control/olh-live-session"
SNAPSHOT = Path.home() / ".local/state/tensor-control/olh-profile-safety/snapshot-3bba4ef15b7bbdcf83382203"
TOKEN = b"RGB146-WATCHDOG-OK"
DEADLINE_SECONDS = 14
TRIES = 100


class LiveError(RuntimeError):
    pass


def safe_json(path: Path) -> dict:
    if path.is_symlink() or not path.is_file():
        raise LiveError("invalid session file")
    if path.stat().st_mode & 0o077:
        raise LiveError("unsafe session file permissions")
    with path.open("r") as f:
        obj = json.load(f)
    if not isinstance(obj, dict) or obj.get("format") != 1:
        raise LiveError("invalid session format")
    return obj


def atomic_file(path: Path, raw: bytes) -> None:
    if path.parent.stat().st_mode & 0o077:
        raise LiveError("session directory is not private")
    tmp = path.with_name("." + path.name + ".tmp-" + secrets.token_hex(6))
    fd = os.open(tmp, os.O_CREAT | os.O_EXCL | os.O_WRONLY |
                 os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        with os.fdopen(fd, "wb", closefd=False) as f:
            f.write(raw)
            f.flush()
            os.fsync(f.fileno())
    finally:
        os.close(fd)
    os.replace(tmp, path)
    df = os.open(path.parent, os.O_DIRECTORY | os.O_RDONLY)
    try:
        os.fsync(df)
    finally:
        os.close(df)


def inventory() -> dict:
    return baseline.read_live()["devices"]


def hub_state(session: dict, nodes: dict) -> dict:
    expected = session["hubs"]
    result = {}
    for key, wrap in nodes.items():
        if not isinstance(wrap, dict):
            continue
        info = wrap.get("GetDevice")
        if not isinstance(info, dict):
            continue
        name = info.get("product")
        if name not in expected:
            continue
        serial = info.get("serial")
        if (name in result or key != expected[name]["device_id"] or
                not isinstance(serial, str) or
                not serial.endswith(expected[name]["suffix"])):
            raise LiveError("hub identity changed or duplicated: " + str(name))
        profile = info.get("DeviceProfile")
        if not isinstance(profile, dict):
            raise LiveError("hub current profile missing")
        if profile.get("Path") != expected[name]["path"] or \
           profile.get("SpeedProfiles") != expected[name]["speed"] or \
           profile.get("RGBCluster") is not False:
            raise LiveError("active original/cooling profile changed: " + name)
        result[name] = profile.get("OpenRGBIntegration")
    if set(result) != set(expected):
        raise LiveError("one or more live Corsair hubs missing")
    return result


def integration(session: dict, name: str, enabled: bool) -> None:
    payload = json.dumps({"deviceId": session["hubs"][name]["device_id"],
                          "mode": 1 if enabled else 0}).encode()
    req = Request("http://127.0.0.1:27003/api/color/setOpenRgbIntegration",
                  data=payload,
                  headers={"Content-Type": "application/json"},
                  method="POST")
    with urlopen(req, timeout=4) as result:
        answer = json.load(result)
    if not isinstance(answer, dict) or answer.get("status") != 1:
        raise LiveError("OpenLinkHub RGB integration refused change for " + name)


def restore(session: dict, *, retry: bool) -> bool:
    """Only disable RGB integration, then verify unchanged cooling maps."""
    for attempt in range(TRIES if retry else 1):
        try:
            states = hub_state(session, inventory())
            for name, enabled in states.items():
                if enabled is True:
                    integration(session, name, False)
                elif enabled is not False:
                    raise LiveError("invalid OpenRGBIntegration state")
            states = hub_state(session, inventory())
            if all(v is False for v in states.values()):
                return True
            raise LiveError("RGB integration still active")
        except (OSError, ValueError, TypeError, KeyError, LiveError) as exc:
            print("RGB recovery retry:", str(exc), flush=True, file=sys.stderr)
            if not retry:
                return False
            time.sleep(1)
    return False


def watchdog(folder: Path) -> int:
    if folder.is_symlink() or not folder.is_dir() or \
       folder.stat().st_mode & 0o077:
        raise LiveError("unsafe live session folder")
    session = safe_json(folder / "session.json")
    if session.get("deadline") < time.time() or \
       session.get("deadline") > time.time() + 25:
        raise LiveError("stale or invalid session deadline")
    # The independent systemd process must be ready before either hub
    # receives the first OpenRGBIntegration=1 HTTP request.
    hub_state(session, inventory())
    atomic_file(folder / "armed", TOKEN)
    print("RGB WATCHDOG ARMED", flush=True)
    pid, ticks = session["pid"], session["start_ticks"]
    while time.time() < session["deadline"]:
        if (folder / "complete").exists():
            if restore(session, retry=True):
                (folder / "armed").unlink(missing_ok=True)
                return 0
            return 1
        if process_identity(pid) != (pid, ticks):
            break
        time.sleep(0.15)
    if restore(session, retry=True):
        (folder / "armed").unlink(missing_ok=True)
        atomic_file(folder / "recovered", b"OK")
        print("RGB WATCHDOG: integration disabled and cooling profiles unchanged",
              flush=True)
        return 0
    print("URGENT: OpenLinkHub integration may still be enabled. "
          "Use rgb-default; inspect OpenLinkHub cooling.", file=sys.stderr)
    return 1


def select_hubs(source: dict, baseline_state: dict, checked: dict) -> dict:
    """Select only verified Corsair hubs; ignore null/malformed cluster entries."""
    hubs = {}
    for device_id, wrap in source.items():
        if not isinstance(wrap, dict):
            continue
        info = wrap.get("GetDevice")
        if not isinstance(info, dict):
            continue
        name = info.get("product")
        if name not in baseline_state["hubs"]:
            continue
        if name in hubs:
            raise LiveError("duplicate Corsair hub: " + name)
        live = baseline_state["hubs"][name]
        serial = info.get("serial")
        if (not isinstance(device_id, str) or
                not device_id.endswith(live["serial_suffix"]) or
                not isinstance(serial, str) or
                not serial.endswith(live["serial_suffix"])):
            raise LiveError("Corsair hub identity mismatch: " + name)
        hubs[name] = {
            "device_id": device_id,
            "suffix": live["serial_suffix"],
            "path": live["path"],
            "speed": live["speed_profiles"],
            "original_profile": live["original_profile"],
            "bytes_verified": checked[name]["sha256_prefix"],
        }
    if set(hubs) != set(baseline.HUBS):
        raise LiveError("incorrect Corsair hub set")
    return hubs


def make_session(snapshot: Path) -> tuple[Path, dict]:
    state = baseline.unit_status()
    if any(v != "active" for v in state.values()):
        raise LiveError("OpenRGB, RGB persistence and OpenLinkHub must all be active")
    checked = audit.validate_snapshot(snapshot, baseline.read_live())
    source = inventory()
    baseline_state = baseline.collect({"devices": source})
    hubs = select_hubs(source, baseline_state, checked)
    SESSION_ROOT.mkdir(parents=True, mode=0o700, exist_ok=True)
    if SESSION_ROOT.is_symlink() or SESSION_ROOT.stat().st_mode & 0o077:
        raise LiveError("untrusted session root")
    folder = SESSION_ROOT / secrets.token_hex(12)
    folder.mkdir(mode=0o700)
    pid = os.getpid()
    ident = process_identity(pid)
    if not ident:
        raise LiveError("unable to verify orchestrator identity")
    sess = {"format": 1, "pid": pid, "start_ticks": ident[1],
            "deadline": time.time() + DEADLINE_SECONDS,
            "snapshot": str(snapshot), "hubs": hubs}
    atomic_file(folder / "session.json",
                json.dumps(sess, sort_keys=True).encode())
    return folder, sess


def run(snapshot: Path) -> int:
    if os.geteuid() == 0:
        raise LiveError("never run live RGB trial with sudo/root")
    if not CONTROLLER.is_file():
        raise LiveError("build first: make -C experiments/native-rgb build/rgb-unified")
    folder, session = make_session(snapshot)
    name = "tensor-rgb-live-guard-" + folder.name
    cmd = ["systemd-run", "--user", "--collect", "--unit=" + name,
           "--property=Restart=on-failure",
           "--property=RestartSec=2s",
           "--property=RuntimeMaxSec=180s",
           sys.executable, str(Path(__file__).resolve()),
           "--watchdog", str(folder)]
    started = subprocess.run(cmd, capture_output=True, text=True,
                             timeout=8, check=False)
    if started.returncode:
        raise LiveError("cannot start independent watchdog: " + started.stderr)
    print("GUARD:", name, flush=True)
    for _ in range(60):
        if (folder / "armed").exists():
            break
        time.sleep(.1)
    else:
        raise LiveError("watchdog did not arm: refusing to enable Corsair LEDs")
    if (folder / "armed").read_bytes() != TOKEN:
        raise LiveError("watchdog capability invalid")
    unit_state = subprocess.run(
        ["systemctl", "--user", "is-active", name + ".service"],
        capture_output=True, text=True, check=False, timeout=4)
    if unit_state.stdout.strip() != "active":
        raise LiveError("independent watchdog is not active")
    changed = False
    try:
        # Unlike the old mock, this is an actual live, limited REST
        # toggle. It only changes RGB ownership, never pump/fan speeds.
        for hub in baseline.HUBS:
            changed = True
            integration(session, hub, True)
            current = hub_state(session, inventory())
            if current[hub] is not True:
                raise LiveError("RGB integration failed to activate")
        print("LIVE FAN RGB: both Corsair bridges enabled", flush=True)
        result = subprocess.run(
            [str(CONTROLLER), "--live-gradient", str(folder / "armed")],
            timeout=8, check=False)
        return result.returncode
    finally:
        (folder / "armed").unlink(missing_ok=True)
        if changed:
            if restore(session, retry=False):
                print("RESTORED: both Corsair RGB integrations disabled; "
                      "cooling maps unchanged", flush=True)
                atomic_file(folder / "complete", b"OK")
            else:
                print("WARNING: independent watchdog owns RGB restoration",
                      file=sys.stderr)
        else:
            atomic_file(folder / "complete", b"OK")
        # Existing user utility restores the native OpenRGB mode too.
        if changed and (folder / "complete").exists():
            subprocess.run(["rgb-default"], timeout=8, check=False)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--live-5s", action="store_true")
    group.add_argument("--watchdog", type=Path)
    parser.add_argument("--snapshot", type=Path, default=SNAPSHOT)
    args = parser.parse_args()
    try:
        if args.watchdog is not None:
            return watchdog(args.watchdog)
        return run(args.snapshot)
    except (OSError, ValueError, TypeError, subprocess.TimeoutExpired,
            LiveError) as exc:
        print("LIVE RGB BLOCKED/FAILED:", str(exc), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
