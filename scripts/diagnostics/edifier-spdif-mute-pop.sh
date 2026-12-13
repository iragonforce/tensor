#!/usr/bin/env bash
# Read-only diagnostic of Edifier S/PDIF pop on mute/unmute.
# Does NOT send mute/unmute, adjust gain, restart services or change configuration.
set -uo pipefail

sink="alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink"
echo "=== HOST / DEVICE ==="
hostname -s
pactl get-default-sink 2>&1
pactl list sinks short 2>&1

echo
echo "=== EDIFIER NODE / CARD PROPERTIES ==="
if command -v pw-dump >/dev/null 2>&1; then
    pw-dump 2>/dev/null | python3 -c '
import json, sys
try:
    objects = json.load(sys.stdin)
except (ValueError, OSError):
    print("Could not read pw-dump JSON")
    raise SystemExit(0)
target = "alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink"
for obj in objects:
    info = obj.get("info") or {}
    props = info.get("props") or {}
    if props.get("node.name") != target:
        continue
    print("Sink PipeWire object:", obj.get("id"))
    for k in ("node.name", "node.description", "device.id", "api.alsa.path",
              "api.alsa.soft-mixer", "node.pause-on-idle", "node.suspend-on-idle",
              "session.suspend-timeout-seconds"):
        if k in props: print(k + ":", props[k])
    device_id = props.get("device.id")
    for dev in objects:
        if str(dev.get("id")) != str(device_id):
            continue
        device_props = (dev.get("info") or {}).get("props") or {}
        for k in ("device.name", "device.description", "api.alsa.soft-mixer",
                  "api.alsa.use-acp", "api.alsa.use-ucm"):
            if k in device_props: print("card." + k + ":", device_props[k])
'
else
    echo "pw-dump unavailable"
fi

echo
echo "=== MONITOR: TOGGLE MUTE AND UNMUTE MANUALLY DURING 15 SECONDS ==="
echo "Keep source music paused and speakers physically low."
echo "This program does not toggle mute. It samples the sink status every 0.5 s."
python3 - "$sink" <<'PY'
import re, subprocess, sys, time
sink = sys.argv[1]
previous = None
for _ in range(30):
    t = time.strftime("%H:%M:%S")
    r = subprocess.run(["pactl", "list", "sinks"], text=True, capture_output=True)
    if r.returncode != 0:
        print(t, "pactl error:", r.stderr.strip())
        break
    blocks = re.split(r"(?=^Sink #)", r.stdout, flags=re.M)
    selected = next((b for b in blocks if re.search(
        r"^\s*Name:\s*" + re.escape(sink) + r"\s*$", b, re.M)), None)
    if not selected:
        print(t, "Edifier sink not found")
        break
    def field(name):
        m = re.search(r"^\s*" + re.escape(name) + r":\s*(.*)$", selected, re.M)
        return m.group(1).strip() if m else "unknown"
    state = field("State")
    mute = field("Mute")
    v = re.search(r"(\d+%)", field("Volume"))
    vol = v.group(1) if v else "?"
    snapshot = (state, mute, vol)
    if snapshot != previous:
        print(f"{t} | state={state} | mute={mute} | volume={vol}", flush=True)
        previous = snapshot
    time.sleep(0.5)
print("=== COMPLETE: READ ONLY ===")
PY
