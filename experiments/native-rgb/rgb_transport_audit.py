#!/usr/bin/env python3
"""Read-only transport mapping for Tensor native RGB development.

No HID device is opened and no I2C addresses are probed. The OpenRGB SDK is
used only for controller metadata. Device serial numbers are never printed.
"""
import pathlib
import re
import shutil
import subprocess
import sys
import urllib.request
import json


SYS = pathlib.Path("/sys")


def read(path):
    try:
        return path.read_text(encoding="utf-8", errors="replace").strip()
    except (FileNotFoundError, PermissionError, OSError):
        return ""


def section(title):
    print("\n=== " + title + " ===")


def pci():
    section("PCI CONTROLLERS: GPU / SMBUS / I2C")
    if not shutil.which("lspci"):
        print("lspci unavailable")
        return
    try:
        output = subprocess.run(
            ["lspci", "-Dnnk"], check=True, text=True, capture_output=True,
            timeout=10
        ).stdout
    except (OSError, subprocess.SubprocessError) as exc:
        print("PCI inspection unavailable:", type(exc).__name__)
        return
    blocks = re.split(r"(?=^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7]\s)", output, flags=re.M)
    for block in blocks:
        headline = block.splitlines()[0] if block.strip() else ""
        if re.search(r"SMBus|I2C|I²C|VGA compatible controller|3D controller", headline, re.I):
            print(block.rstrip())


def i2c():
    section("EXISTING I2C ADAPTERS (SYSFS ONLY)")
    # /sys/class/i2c-adapter may be absent even when kernel bus and OpenRGB
    # report working adapters: also inspect /sys/bus/i2c/devices.
    adapters_by_name = {}
    for base in (SYS / "class/i2c-adapter", SYS / "bus/i2c/devices",
                 SYS / "class/i2c-dev"):
        for adapter in base.glob("i2c-*"):
            if re.fullmatch(r"i2c-\d+", adapter.name):
                adapters_by_name.setdefault(adapter.name, adapter)
    adapters = sorted(adapters_by_name.values(),
                      key=lambda p: int(p.name.split("-")[1]))
    for adapter in adapters:
        name = read(adapter / "name")
        print(f"{adapter.name}: {name[:125]}")
    print(f"Adapters: {len(adapters)}")
    print("No i2cdetect/i2cdump/i2cget or raw bus access performed.")

    section("ALREADY-BOUND I2C DEVICES (NO ADDRESS SCANNING)")
    base = SYS / "bus/i2c/devices"
    found = 0
    for item in sorted(base.iterdir(), key=lambda p: p.name) if base.is_dir() else ():
        if not re.fullmatch(r"\d+-[0-9a-fA-F]{4}", item.name):
            continue
        name = read(item / "name")
        driver = item / "driver"
        owner = driver.resolve().name if driver.exists() else "(none)"
        print(f"{item.name}: name={name[:75]} kernel_driver={owner}")
        found += 1
    print(f"Existing bound I2C addresses: {found}")


def corsair_usb():
    section("CORSAIR USB DEVICES (NO SERIALS)")
    base = SYS / "bus/usb/devices"
    found = 0
    for device in sorted(base.iterdir(), key=lambda p: p.name) if base.is_dir() else ():
        vendor = read(device / "idVendor").lower()
        product = read(device / "idProduct").lower()
        if vendor != "1b1c" or product not in {"0c3f", "0c32"}:
            continue
        found += 1
        print(f"{device.name}: {vendor}:{product} product={read(device / 'product')[:90]}"
              f" interfaces={read(device / 'bNumInterfaces')}"
              f" configuration={read(device / 'bConfigurationValue')}")
        for interface in sorted(base.glob(device.name + ":*"), key=lambda p: p.name):
            driver = interface / "driver"
            owner = driver.resolve().name if driver.exists() else "(none)"
            print(f"  {interface.name}: number={read(interface / 'bInterfaceNumber')}"
                  f" class={read(interface / 'bInterfaceClass')}"
                  f" subclass={read(interface / 'bInterfaceSubClass')}"
                  f" protocol={read(interface / 'bInterfaceProtocol')}"
                  f" driver={owner}")
    print(f"Target Corsair USB devices: {found}")


def hidraw():
    section("CORSAIR HIDRAW SYSFS ASSOCIATIONS")
    base = SYS / "class/hidraw"
    found = 0
    for hid in sorted(base.glob("hidraw*"), key=lambda p: p.name):
        path = (hid / "device").resolve()
        # The HID ancestor's uevent contains HID_ID/HID_NAME; never print HID_UNIQ.
        info = {}
        for candidate in (path, *path.parents):
            data = read(candidate / "uevent")
            if "HID_ID=" in data:
                info = dict(
                    pair.split("=", 1) for pair in data.splitlines()
                    if "=" in pair and pair.split("=", 1)[0] in {"HID_ID", "HID_NAME"}
                )
                break
        identifier = info.get("HID_ID", "").lower()
        if ":00001b1c:" in identifier or ":00001b1c:" in identifier.replace("0x", ""):
            found += 1
            print(f"{hid.name}: {identifier} {info.get('HID_NAME', '')[:90]}")
    print(f"Corsair HIDRAW nodes: {found}")
    print("No /dev/hidraw* files opened.")


def openrgb_metadata():
    section("OPENRGB READ-ONLY CONTROLLER LOCATIONS")
    try:
        from openrgb import OpenRGBClient
        client = OpenRGBClient("127.0.0.1", 6742, name="Tensor native driver transport audit")
    except Exception as exc:
        print("OpenRGB SDK unavailable:", type(exc).__name__, str(exc)[:150])
        return
    try:
        for index, device in enumerate(client.devices):
            metadata = device.metadata
            print(f"[{index}] {device.name} | type={device.type}"
                  f" | location={str(metadata.location)[:160]}"
                  f" | leds={len(device.colors)}")
    finally:
        client.disconnect()
    print("Device serials omitted.")


def hub_firmware():
    section("OPENLINKHUB READ-ONLY CONTROLLER FIRMWARE")
    try:
        request = urllib.request.Request(
            "http://127.0.0.1:27003/api/devices/", method="GET"
        )
        with urllib.request.urlopen(request, timeout=5) as response:
            payload = json.load(response)
    except Exception as exc:
        print("OpenLinkHub readback unavailable:", type(exc).__name__)
        return
    count = 0
    for key, entry in payload.get("devices", {}).items():
        if key == "cluster" or not isinstance(entry, dict):
            continue
        if entry.get("Product") not in ("iCUE LINK System Hub", "iCUE COMMANDER Core"):
            continue
        count += 1
        data = entry.get("GetDevice") or {}
        print(f"{entry.get('Product')} | firmware={str(data.get('firmware', entry.get('Firmware', 'unknown')))[:50]}"
              f" | OpenRGBIntegration={bool((data.get('DeviceProfile') or {}).get('OpenRGBIntegration'))}")
    print(f"Corsair controllers enumerated: {count}")


if __name__ == "__main__":
    print("TENSOR RGB TRANSPORT AUDIT — metadata only; no hardware commands")
    pci()
    i2c()
    corsair_usb()
    hidraw()
    openrgb_metadata()
    hub_firmware()
    print("\nPASS: read-only inventory complete; no hardware settings changed")
