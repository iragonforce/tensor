#!/usr/bin/env python3
"""Audit and optionally back up original OpenLinkHub profiles without mutation.

--audit: GET REST inventory, then READ existing profile JSON files.
--backup: also store exact original file bytes with SHA-256 in a private,
          fsynced, never-overwritten local snapshot directory.
Neither option changes OpenLinkHub, systemd, RGB, pumps, or fan speeds.
This is NOT a live RGB takeover or an executable recovery service.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import secrets
import stat
import sys
import time

import rgb_olh_lease_plan as plan

MAX_PROFILE = 1024 * 1024
BASE = Path.home() / ".local/state/tensor-control/olh-profile-safety"
EXPECTED = frozenset(plan.HUBS)


class ProfileAuditError(RuntimeError):
    pass


def safe_components(path: Path) -> None:
    """Fail closed on symlinked profile files and parent path components."""
    if not path.is_absolute() or ".." in path.parts:
        raise ProfileAuditError("profile must be an absolute canonical path")
    for component in (path, *path.parents):
        try:
            mode = component.lstat().st_mode
        except OSError as exc:
            raise ProfileAuditError("profile component missing or unreadable") from exc
        if stat.S_ISLNK(mode):
            raise ProfileAuditError("symlinked profile path is not allowed")


def open_original(path: Path) -> bytes:
    safe_components(path)
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        meta = os.fstat(fd)
        if not stat.S_ISREG(meta.st_mode) or meta.st_size > MAX_PROFILE:
            raise ProfileAuditError("original profile is not a bounded regular file")
        with os.fdopen(fd, "rb", closefd=False) as reader:
            raw = reader.read(MAX_PROFILE + 1)
    finally:
        os.close(fd)
    if not raw or len(raw) > MAX_PROFILE:
        raise ProfileAuditError("original profile file is missing or oversized")
    return raw


def profile_paths(inventory: dict, snapshot: dict) -> dict:
    """Obtain only two canonical active profile paths from the REST response."""
    entries = inventory["devices"]
    result: dict = {}
    for key, wrapper in entries.items():
        if not isinstance(wrapper, dict):
            continue
        info = wrapper.get("GetDevice")
        if not isinstance(info, dict):
            continue
        name = info.get("product")
        if name not in EXPECTED:
            continue
        serial = info.get("serial")
        live = info.get("DeviceProfile")
        saved = info.get("userProfiles")
        if not isinstance(serial, str) or not serial.endswith(plan.HUBS[name][0]):
            raise ProfileAuditError("unrecognized serial on " + name)
        if not isinstance(live, dict) or not isinstance(saved, dict):
            raise ProfileAuditError("incomplete active profile")
        selected = snapshot["hubs"][name]["original_profile"]
        if selected not in saved or not isinstance(saved[selected], dict):
            raise ProfileAuditError("selected original not found")
        source = live.get("Path")
        if not isinstance(source, str) or saved[selected].get("Path") != source:
            raise ProfileAuditError("saved and live original paths disagree")
        path = Path(source)
        # Anchor the file path to the daemon's profiles directory without
        # assuming a distribution-specific /etc or /opt installation prefix.
        if (len(path.parts) < 4 or path.parts[-3:-1] != ("database", "profiles") or
            path.name not in (serial + ".json", serial + "-" + selected + ".json")):
            raise ProfileAuditError("refusing non-OpenLinkHub profile filename")
        if not path.is_absolute():
            raise ProfileAuditError("relative profile path is not safe")
        result[name] = (path, serial, selected)
    if set(result) != EXPECTED:
        raise ProfileAuditError("did not identify both original profiles")
    if len({str(item[0]) for item in result.values()}) != len(EXPECTED):
        raise ProfileAuditError("both controllers resolved to same file")
    return result


def audit(inventory: dict) -> dict:
    baseline = plan.collect(inventory)
    files = profile_paths(inventory, baseline)
    captured = {}
    for name, (path, serial, selected) in files.items():
        raw = open_original(path)
        try:
            data = json.loads(raw)
        except (UnicodeError, ValueError) as exc:
            raise ProfileAuditError("invalid saved profile JSON") from exc
        if not isinstance(data, dict):
            raise ProfileAuditError("original saved profile is not an object")
        if data.get("Serial") != serial or data.get("OpenRGBIntegration") is not False or \
           data.get("RGBCluster") is not False:
            raise ProfileAuditError("original on-disk identity/RGB ownership differs")
        speed = baseline["hubs"][name]["speed_profiles"]
        saved_speed = data.get("SpeedProfiles")
        # Disk speed channel keys are serialized as strings in JSON.
        if saved_speed != speed:
            raise ProfileAuditError("original on-disk cooling-speed map differs")
        if data.get("Path") != str(path):
            raise ProfileAuditError("original on-disk profile path differs")
        captured[name] = {
            "profile": selected, "path": str(path), "serial_suffix": serial[-8:],
            "sha256": hashlib.sha256(raw).hexdigest(),
            "bytes": len(raw), "raw": raw,
            "speed_channels": len(speed),
        }
    return captured


def private_directory(path: Path) -> None:
    info = path.lstat()
    if (not stat.S_ISDIR(info.st_mode) or info.st_uid != os.geteuid() or
            info.st_mode & 0o077):
        raise ProfileAuditError("snapshot directory must be user-owned, mode 0700")


def ensure_base(root: Path = BASE) -> None:
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    private_directory(root)
    safe_components(root)


def persist_new_snapshot(captured: dict, root: Path = BASE) -> Path:
    if set(captured) != EXPECTED:
        raise ProfileAuditError("incomplete profile snapshot")
    ensure_base(root)
    dest = root / ("snapshot-" + secrets.token_hex(12))
    dest.mkdir(mode=0o700)
    private_directory(dest)
    manifest = {"format": 1, "created_ns": time.time_ns(), "profiles": {}}
    try:
        for i, name in enumerate(sorted(EXPECTED)):
            profile = captured[name]
            raw = profile["raw"]
            if hashlib.sha256(raw).hexdigest() != profile["sha256"]:
                raise ProfileAuditError("profile bytes changed before backup")
            filename = "hub-" + str(i) + ".json"
            target = dest / filename
            fd = os.open(target, os.O_CREAT | os.O_EXCL | os.O_WRONLY |
                         os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)
            try:
                with os.fdopen(fd, "wb", closefd=False) as sink:
                    sink.write(raw)
                    sink.flush()
                    os.fsync(sink.fileno())
            finally:
                os.close(fd)
            manifest["profiles"][name] = {
                "filename": filename, "sha256": profile["sha256"],
                "source_path": profile["path"],
                "original_profile": profile["profile"],
                "speed_channels": profile["speed_channels"],
                "serial_suffix": profile["serial_suffix"],
                "bytes": profile["bytes"],
            }
        target = dest / "manifest.json"
        fd = os.open(target, os.O_CREAT | os.O_EXCL | os.O_WRONLY |
                     os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)
        try:
            with os.fdopen(fd, "wb", closefd=False) as sink:
                sink.write(json.dumps(manifest, sort_keys=True, indent=2).encode())
                sink.write(b"\n")
                sink.flush()
                os.fsync(sink.fileno())
        finally:
            os.close(fd)
        dir_fd = os.open(dest, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(dir_fd)
        finally:
            os.close(dir_fd)
        verify_backup(dest)
        return dest
    except BaseException:
        # Do not remove raw profile bytes after an interrupted operation.
        # An incomplete directory lacks a valid manifest, and cannot be used
        # for recovery. No source files are ever modified.
        raise


def verify_backup(directory: Path) -> dict:
    private_directory(directory)
    manifest_path = directory / "manifest.json"
    raw = open_original(manifest_path)
    data = json.loads(raw)
    if (not isinstance(data, dict) or data.get("format") != 1 or
            set(data.get("profiles", {})) != EXPECTED):
        raise ProfileAuditError("incomplete snapshot manifest")
    for name, entry in data["profiles"].items():
        if entry.get("filename") not in ("hub-0.json", "hub-1.json"):
            raise ProfileAuditError("unexpected snapshot filename")
        profile_file = directory / entry["filename"]
        profile = open_original(profile_file)
        if len(profile) != entry.get("bytes") or \
           hashlib.sha256(profile).hexdigest() != entry.get("sha256"):
            raise ProfileAuditError("saved original profile hash mismatch")
    return data


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--audit", action="store_true",
                        help="read live inventory + original on-disk JSON only")
    action.add_argument("--backup", action="store_true",
                        help="store exact original JSON in private new snapshot")
    args = parser.parse_args()
    try:
        states = plan.unit_status()
        if any(value != "active" for value in states.values()):
            raise ProfileAuditError("OpenRGB, persistence and OpenLinkHub must be active")
        collected = audit(plan.read_live())
        for name, entry in collected.items():
            print(f"VERIFIED {name}: profile={entry['profile']} "
                  f"bytes={entry['bytes']} "
                  f"speed_channels={entry['speed_channels']} "
                  f"sha256={entry['sha256'][:16]}")
        if args.backup:
            dest = persist_new_snapshot(collected)
            print("BACKUP CREATED:", dest)
            print("Original profile files and live cooling remain untouched")
        else:
            print("AUDIT ONLY: zero local or device writes")
        return 0
    except (OSError, ProfileAuditError, plan.AdmissionError, ValueError) as exc:
        print(f"PROFILE AUDIT BLOCKED: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
