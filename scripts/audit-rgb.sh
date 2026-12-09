#!/usr/bin/env bash
# Read-only RGB ownership and device inventory on Tensor.
# No profile changes, LED writes, fan-speed writes, or service restarts.
set -u

section() { printf '\n=== %s ===\n' "$1"; }

section "HOST AND REVISION"
hostname
date --iso-8601=seconds
printf 'Branch: '
git -C "$(dirname "$0")/.." branch --show-current 2>/dev/null || true
printf 'Commit: '
git -C "$(dirname "$0")/.." rev-parse --short HEAD 2>/dev/null || true

section "RGB SERVICES"
for unit in openrgb.service tensor-rgb-persistence.service; do
  printf 'user %s: ' "$unit"
  systemctl --user is-active "$unit" 2>&1 || true
  printf 'user %s enabled: ' "$unit"
  systemctl --user is-enabled "$unit" 2>&1 || true
done
for unit in openlinkhub.service; do
  printf 'system %s: ' "$unit"
  systemctl is-active "$unit" 2>&1 || true
  printf 'system %s enabled: ' "$unit"
  systemctl is-enabled "$unit" 2>&1 || true
done

section "INSTALLED BINARIES AND LISTENERS"
for binary in openrgb openlinkhub lsusb; do
  command -v "$binary" || true
done
if command -v ss >/dev/null; then
  ss -ltn | grep -E ':(6742|27003)[[:space:]]' || true
fi
if command -v lsusb >/dev/null; then
  lsusb -d 1b1c: || true
fi

section "SAVED OPENRGB PROFILES"
profile_dir="$HOME/.config/OpenRGB/profiles"
if [ -d "$profile_dir" ]; then
  find "$profile_dir" -maxdepth 1 -type f -name '*.json' -printf '%f\n' | sort
else
  echo "No saved OpenRGB profile directory"
fi

section "STANDBY AND PERSISTENCE"
if [ -e "/run/user/$(id -u)/tensor-visual-standby.json" ]; then
  echo "Visual standby marker present"
else
  echo "No visual standby marker"
fi
if [ -e "$HOME/.local/state/tensor-control/reboot-rgb-snapshot.json" ]; then
  echo "Reboot RGB snapshot present"
else
  echo "No reboot RGB snapshot"
fi

section "OPENRGB AND OPENLINKHUB LIVE INVENTORY"
rgb_python="$HOME/.local/share/tensor-control/venv/bin/python"
if [ ! -x "$rgb_python" ]; then
  echo "Tensor RGB virtualenv Python not found"
  exit 0
fi
"$rgb_python" - <<'PY'
import json
import urllib.request

print("--- OpenRGB SDK (read-only) ---")
try:
    from openrgb import OpenRGBClient
    client = OpenRGBClient("127.0.0.1", 6742, name="Tensor RGB read-only audit")
    try:
        print("Controllers:", len(client.devices))
        for index, device in enumerate(client.devices, 1):
            active = device.modes[device.active_mode].name if device.modes else "(no mode)"
            print(f"[{index}] {device.name} | type={device.type} | LEDs={len(device.colors)} | active={active}")
            for zone in device.zones:
                print(f"    zone={zone.name} | LEDs={len(zone.leds)}")
            print("    modes=" + ", ".join(mode.name for mode in device.modes))
    finally:
        client.disconnect()
except Exception as exc:
    print("OpenRGB inventory unavailable:", type(exc).__name__, str(exc)[:180])

print("--- OpenLinkHub API (GET only) ---")
try:
    req = urllib.request.Request("http://127.0.0.1:27003/api/devices/", method="GET")
    with urllib.request.urlopen(req, timeout=5) as response:
        payload = json.load(response)
    devices = payload.get("devices", {})
    count = 0
    for identifier, item in devices.items():
        if identifier == "cluster" or not isinstance(item, dict):
            continue
        d = item.get("GetDevice", {})
        if not isinstance(d, dict) or not d.get("userProfiles"):
            continue
        count += 1
        profile = d.get("DeviceProfile", {})
        active = [name for name, entry in d["userProfiles"].items()
                  if isinstance(entry, dict) and entry.get("Active")]
        print(f"[{count}] controller={d.get('Product', d.get('product', d.get('name', 'unnamed')))}"
              f" | OpenRGBIntegration={profile.get('OpenRGBIntegration', 'unknown')}"
              f" | active_profiles={active or ['unknown']}")
        print("    saved_profiles=" + ", ".join(sorted(d["userProfiles"])))
        channels = d.get("devices", {})
        if isinstance(channels, dict):
            print(f"    channels={len(channels)}")
            for channel_id, channel in channels.items():
                if not isinstance(channel, dict):
                    continue
                label = channel.get("label", channel.get("description", ""))
                print(f"      channel={channel_id} | label={str(label)[:70]} |"
                      f" speed_control={bool(channel.get('HasSpeed'))}")
    print("OpenLinkHub controllers:", count)
except Exception as exc:
    print("OpenLinkHub inventory unavailable:", type(exc).__name__, str(exc)[:180])

print("--- saved logical RGB state (non-sensitive fields) ---")
from pathlib import Path
state = Path.home() / ".local/state/tensor-control/rgb-state.json"
if state.is_file():
    try:
        d = json.loads(state.read_text())
        print({k: d.get(k) for k in ("state", "fans", "corsair_owner", "openrgb_profile")})
    except Exception as exc:
        print("Unreadable:", type(exc).__name__)
else:
    print("Not found")
PY
section "AUDIT COMPLETE: NO SETTINGS CHANGED"
