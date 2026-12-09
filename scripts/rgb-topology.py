#!/usr/bin/env python3
"""Read-only LED topology/capability audit for Tensor's split RGB setup.

Never sends SDK writes or HTTP POST/PUT/PATCH/DELETE; serials are not printed.
Run with Tensor's existing tensor-control virtualenv Python.
"""
import json
import urllib.error
import urllib.request

BASE = "http://127.0.0.1:27003/api"

def get(path):
    request = urllib.request.Request(BASE + path, method="GET")
    with urllib.request.urlopen(request, timeout=5) as response:
        return json.load(response)

def mapping(value):
    return value if isinstance(value, dict) else {}

def seq(value):
    return value if isinstance(value, list) else []

def report_openrgb():
    print("=== OPENRGB: ADDRESSABLE LED MAP ===")
    try:
        from openrgb import OpenRGBClient
        client = OpenRGBClient("127.0.0.1", 6742, name="Tensor read-only LED topology")
    except Exception as exc:
        print("Unavailable:", type(exc).__name__, str(exc)[:140])
        return

    try:
        for device_index, device in enumerate(client.devices):
            mode_names = [m.name for m in device.modes]
            print(f"device {device_index}: {device.name} | LEDs={len(device.colors)}"
                  f" | direct={'Direct' in mode_names}")
            offset = 0
            for zone_index, zone in enumerate(device.zones):
                count = len(zone.leds)
                end = offset + count - 1
                print(f"  zone {zone_index}: {zone.name} | LEDs={count}"
                      + (f" | device LED indexes={offset}-{end}" if count else ""))
                offset += count
    finally:
        client.disconnect()

def report_openlinkhub():
    print("\n=== OPENLINKHUB: RGB CHANNELS ===")
    try:
        devices = mapping(get("/devices/").get("devices"))
    except Exception as exc:
        print("Device API unavailable:", type(exc).__name__, str(exc)[:140])
        devices = {}

    names = {}
    for serial, item in devices.items():
        if serial == "cluster":
            continue
        item = mapping(item)
        body = mapping(item.get("GetDevice"))
        if not body:
            continue
        name = body.get("product") or item.get("Product") or "unknown"
        names[serial] = name
        print(f"{name} (ID not displayed)")
        profile = mapping(body.get("DeviceProfile"))
        print("  Bridge owner:", "OpenRGB" if profile.get("OpenRGBIntegration") else "OpenLinkHub")
        channels = mapping(body.get("devices"))
        for number, details in sorted(channels.items(), key=lambda kv: str(kv[0])):
            d = mapping(details)
            if not d:
                continue
            label = str(d.get("label") or "")[:45]
            print(f"  channel {number}: {d.get('name') or d.get('description') or 'unknown'}"
                  f" | label={label or '-'} | RGB effect={d.get('rgb', '?')}"
                  f" | AIO={bool(d.get('AIO') or d.get('IsCpuBlock'))}")
    print("\n=== OPENLINKHUB: PER-LED READBACK ===")
    try:
        payload = get("/led/")
        data = payload.get("data")
    except Exception as exc:
        print("LED API unavailable:", type(exc).__name__, str(exc)[:140])
        data = None

    if isinstance(data, dict):
        records = list(data.values())
    elif isinstance(data, list):
        records = data
    else:
        records = []

    seen = 0
    for record in records:
        record = mapping(record)
        name = names.get(record.get("serial")) or record.get("deviceName") or "unknown"
        print(name)
        for device_id, obj in sorted(mapping(record.get("devices")).items(),
                                     key=lambda kv: str(kv[0])):
            obj = mapping(obj)
            leds = mapping(obj.get("channels"))
            count = len(leds)
            declared = obj.get("ledChannels")
            print(f"  LED group {device_id}: reported LED channels={declared}"
                  f" | individual LED entries={count}"
                  f" | fan={bool(obj.get('fan'))}"
                  f" | AIO={bool(obj.get('aio') or obj.get('pump'))}")
            seen += count

    print("Per-LED entries reported by OpenLinkHub:", seen)
    print("\n=== OPENLINKHUB: AVAILABLE RGB EFFECTS ===")
    try:
        payload = get("/color/")
        data = mapping(payload.get("data"))
        if not data:
            print("No effect data returned")
        for item in data.values():
            item = mapping(item)
            profiles = mapping(item.get("profiles"))
            names_list = sorted(profiles)
            if names_list:
                print(f"{item.get('device') or 'device'}: {len(names_list)} effect profiles")
                print("  " + ", ".join(names_list[:24])
                      + (" ..." if len(names_list) > 24 else ""))
    except Exception as exc:
        print("Effect API unavailable:", type(exc).__name__, str(exc)[:140])

if __name__ == "__main__":
    report_openrgb()
    report_openlinkhub()
    print("\nPASS: read-only capability audit; no RGB or fan settings changed")
