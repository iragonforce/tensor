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
        # OpenLinkHub marshals its RGB-only Commander channels as
        # "rgbDevices"; the previous probe incorrectly checked "RgbDevices".
        for group in ("devices", "rgbDevices"):
            items = info.get(group)
            if not isinstance(items, dict):
                continue
            for channel_id, channel in sorted(items.items()):
                if (group, channel_id) in seen or not isinstance(channel, dict):
                    continue
                seen.add((group, channel_id))
                # OpenLinkHub explicitly tags LedChannels as json:"-".
                # REST lacks actual LED counts. None means UNKNOWN, not zero.
                leds = channel.get("LedChannels")
                if type(leds) is not int or not (0 <= leds <= 4096):
                    leds = None
                if group == "rgbDevices" or leds or channel.get("HasSpeed"):
                    channels.append({
                        "source": group,
                        "channel": channel_id,
                        "leds": leds,
                        "has_speed": bool(channel.get("HasSpeed")),
                        "description": str(channel.get("description", ""))[:60],
                        "name": str(channel.get("name", ""))[:60],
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



def bridge_inventory(port: int, client_class=None) -> list[dict]:
    """Read-only SDK metadata: count LEDs and zones from the bridge itself.

    OpenLinkHub's JSON device endpoint cannot reveal LedChannels:
    both LINK and Commander drivers declare that field json:"-".
    The OpenRGB SDK controller topology includes actual RGB zone sizes.
    """
    if type(port) is not int or not 1024 <= port <= 65535 or port == 6742:
        raise ValueError("invalid bridge port")
    if client_class is None:
        from openrgb import OpenRGBClient
        client_class = OpenRGBClient
    client = client_class("127.0.0.1", port,
                          name="Tensor fan RGB read-only topology")
    try:
        result = []
        for device in client.devices:
            name = str(device.name)
            if name not in ("iCUE LINK System Hub", "iCUE COMMANDER Core"):
                raise ValueError("unexpected Corsair bridge controller name")
            led_count = len(device.colors)
            zones = []
            total_zone_leds = 0
            for zone in device.zones:
                n = len(zone.leds)
                if n < 0 or n > 2048:
                    raise ValueError("impossible RGB zone size")
                total_zone_leds += n
                zones.append({"name": str(zone.name)[:100], "leds": n})
            if total_zone_leds != led_count or led_count > 2048:
                raise ValueError("SDK LED/zone counts disagree")
            mode = (str(device.modes[device.active_mode].name)
                    if device.modes else "none")
            serial = str(getattr(device.metadata, "serial", ""))
            result.append({
                "name": name, "serial_suffix": serial[-8:],
                "leds": led_count, "zones": zones,
                "mode": mode,
            })
        if sorted(d["name"] for d in result) != sorted([
                "iCUE LINK System Hub", "iCUE COMMANDER Core"]):
            raise ValueError("bridge expected exactly two unique hubs")
        return result
    finally:
        client.disconnect()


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
            print("  source:", ch["source"], "channel:", ch["channel"],
                  "REST LEDs:", ch["leds"] if ch["leds"] is not None else
                  "NOT EXPOSED (not zero)",
                  "fan/pump speed capable:", ch["has_speed"],
                  "name:", ch["name"], "description:", ch["description"])
    config = get_configuration()
    print("OpenLinkHub config:", json.dumps(config, sort_keys=True))
    port = config.get("port", 6743)
    try:
        target = bridge_probe(port)
        print("OpenLinkHub OpenRGB target:", json.dumps(target, sort_keys=True))
        if target.get("reachable") and target.get("controllers") == 2:
            try:
                bridge = bridge_inventory(port)
                for item in bridge:
                    print("SDK HUB:", item["name"],
                          "serial suffix:", item["serial_suffix"],
                          "total RGB LEDs:", item["leds"],
                          "mode:", item["mode"])
                    for zone in item["zones"]:
                        print("  RGB zone:", zone["name"], "LEDs:", zone["leds"])
            except (OSError, ValueError, RuntimeError, ImportError,
                    IndexError, AttributeError, TypeError) as exc:
                print("SDK RGB topology unavailable:", type(exc).__name__,
                      str(exc)[:160])
    except ValueError as exc:
        print("OpenLinkHub target probe blocked:", str(exc))
    print("NO CHANGES: no RGB profiles, fan speeds, pump controls, or services altered.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
