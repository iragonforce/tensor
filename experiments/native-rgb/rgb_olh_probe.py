#!/usr/bin/env python3
"""READ-ONLY Corsair fan RGB/OLH bridge inventory for Tensor.

No POST/PUT, no hardware access, no service control, no configuration writes.
Uses GET /api/devices/ and optionally an ORGB protocol/version query to the
existing OpenLinkHub target server (default 127.0.0.1:6743).
"""
from __future__ import annotations

import json
from pathlib import Path
import socket
import struct
import subprocess
import sys
from urllib.request import Request, urlopen

ENDPOINT = "http://127.0.0.1:27003/api/devices/"
CONFIG = Path("/etc/OpenLinkHub/config.json")


def describe_devices(data: dict) -> list[dict]:
    entries = data.get("devices")
    if not isinstance(entries, dict):
        raise ValueError("OpenLinkHub response is missing devices map")
    report: list[dict] = []
    for device_id, wrapper in sorted(entries.items()):
        if device_id == "cluster" or not isinstance(wrapper, dict):
            continue
        info = wrapper.get("GetDevice")
        if not isinstance(info, dict):
            continue
        name = info.get("product")
        if not isinstance(name, str) or not name.strip():
            continue
        profile = info.get("DeviceProfile")
        if not isinstance(profile, dict):
            profile = {}
        channels: list[dict] = []
        seen = set()
        for group in ("devices", "RgbDevices"):
            items = info.get(group)
            if not isinstance(items, dict):
                continue
            for channel_id, channel in sorted(items.items()):
                if channel_id in seen or not isinstance(channel, dict):
                    continue
                seen.add(channel_id)
                leds = channel.get("LedChannels", 0)
                if type(leds) is not int or leds < 0 or leds > 4096:
                    leds = 0
                if leds or channel.get("HasSpeed"):
                    channels.append({
                        "channel": channel_id,
                        "leds": leds,
                        "has_speed": bool(channel.get("HasSpeed")),
                        "description": str(channel.get("description", ""))[:60],
                    })
        report.append({
            "name": name,
            "id_suffix": str(device_id)[-8:],
            "openrgb_integration": bool(profile.get("OpenRGBIntegration")),
            "rgb_cluster": bool(profile.get("RGBCluster")),
            "channels": channels,
            "user_profiles": sorted(str(k) for k in
                                   (info.get("userProfiles") or {}).keys())[:15],
        })
    return report


def get_configuration() -> dict:
    try:
        data = json.loads(CONFIG.read_text())
        if not isinstance(data, dict):
            return {"status": "invalid JSON structure"}
        return {
            "status": "read",
            "bridge_enabled": data.get("enableOpenRGBTargetServer"),
            "port": data.get("openRGBPort", 6743),
            "listen_address": data.get("listenAddress"),
        }
    except (OSError, ValueError) as exc:
        return {"status": type(exc).__name__, "port": 6743,
                "bridge_enabled": "unknown"}


def exact_recv(sock: socket.socket, count: int) -> bytes:
    data = bytearray()
    while len(data) < count:
        portion = sock.recv(count - len(data))
        if not portion:
            raise ConnectionError("target server closed the connection")
        data.extend(portion)
    return bytes(data)


def bridge_probe(port: int) -> dict:
    if type(port) is not int or port < 1024 or port > 65535 or port == 6742:
        raise ValueError("invalid or unsafe OpenLinkHub target-server port")
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=1.2) as sock:
            sock.settimeout(1.2)
            def query(op: int, payload: bytes) -> bytes:
                sock.sendall(struct.pack("<4sIII", b"ORGB", 0, op,
                                         len(payload)) + payload)
                header = exact_recv(sock, 16)
                magic, _id, answer_opcode, size = struct.unpack("<4sIII", header)
                if magic != b"ORGB" or answer_opcode != op or size > 4096:
                    raise ValueError("unexpected OpenRGB target-server response")
                return exact_recv(sock, size)
            version_payload = query(40, struct.pack("<I", 4))
            if len(version_payload) != 4:
                raise ValueError("invalid OpenRGB target protocol version")
            version = struct.unpack("<I", version_payload)[0]
            if not 1 <= version <= 5:
                raise ValueError("unsupported target protocol")
            count_payload = query(0, b"")
            if len(count_payload) != 4:
                raise ValueError("invalid OpenRGB target controller count")
            count = struct.unpack("<I", count_payload)[0]
            if count > 64:
                raise ValueError("unexpectedly large target controller count")
            return {"reachable": True, "sdk_version": version,
                    "controllers": count}
    except (OSError, ConnectionError) as exc:
        return {"reachable": False, "reason": type(exc).__name__}


def service_status() -> str:
    try:
        r = subprocess.run(["systemctl", "is-active", "openlinkhub.service"],
                           capture_output=True, text=True, timeout=3,
                           check=False)
        return r.stdout.strip() or "unknown"
    except (OSError, subprocess.SubprocessError):
        return "unavailable"


def main() -> int:
    print("=== CORSAIR FAN RGB — READ-ONLY INVENTORY ===")
    print("openlinkhub.service:", service_status())
    try:
        request = Request(ENDPOINT, method="GET")
        with urlopen(request, timeout=4) as response:
            inventory = describe_devices(json.load(response))
    except (OSError, ValueError, TypeError) as exc:
        print("BLOCKED: unable to query OpenLinkHub devices:",
              type(exc).__name__)
        return 2
    for device in inventory:
        print("HUB:", device["name"], "id_suffix:", device["id_suffix"])
        print("  OpenRGBIntegration:", device["openrgb_integration"],
              "RGBCluster:", device["rgb_cluster"])
        print("  saved profiles:", ", ".join(device["user_profiles"]))
        for ch in device["channels"]:
            print("  channel:", ch["channel"], "LEDs:", ch["leds"],
                  "fan/pump speed capable:", ch["has_speed"],
                  "description:", ch["description"])
    config = get_configuration()
    print("OpenLinkHub config:", json.dumps(config, sort_keys=True))
    port = config.get("port", 6743)
    try:
        print("OpenLinkHub OpenRGB target:",
              json.dumps(bridge_probe(port), sort_keys=True))
    except ValueError as exc:
        print("OpenLinkHub target probe blocked:", str(exc))
    print("NO CHANGES: no RGB profiles, fan speeds, pump controls, or services altered.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
