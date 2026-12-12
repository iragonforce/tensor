#!/usr/bin/env bash
# Read-only investigation: iPhone AirPlay -> Shairport Sync -> PipeWire stream -> S/PDIF sink.
# No volume/mute changes, service restarts, or config writes.
set -uo pipefail

sink="alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink"
default_expected="alsa_output.usb-Generic_USB_Audio-00.HiFi__Speaker__sink"

section() { printf '\n=== %s ===\n' "$1"; }

section "HOST / VERSIONS"
hostname -s
pacman -Q shairport-sync nqptp 2>&1 || true
shairport-sync -V 2>&1 || true
nqptp -V 2>&1 || true

section "SYSTEMD INSTANCES / PROCESSES"
printf 'User shairport-sync: '
systemctl --user is-active shairport-sync 2>&1 || true
printf 'System shairport-sync: '
systemctl is-active shairport-sync 2>&1 || true
printf 'System nqptp: '
systemctl is-active nqptp 2>&1 || true
printf 'System avahi-daemon: '
systemctl is-active avahi-daemon 2>&1 || true
pgrep -a -x shairport-sync || true

section "RELEVANT CONFIG (SELECTED KEYS)"
if [[ -r /etc/shairport-sync.conf ]]; then
  grep -E '^[[:space:]]*(name|service_type|output_backend|volume_range_db|volume_control_profile|ignore_volume_control|application_name|sink_target|mixer_type|hostname|topic)[[:space:]]*=' /etc/shairport-sync.conf |
    sed -E 's/^[[:space:]]*hostname[[:space:]]*=.*/[MQTT hostname omitted]/' || true
else
  echo "Configuration unreadable; no privilege escalation attempted."
fi

section "PIPEWIRE DAEMONS / DEFAULT ROUTE"
pactl info 2>&1 | grep -E '^(Server Name|Server String|Default Sink):' || true
default_sink="$(pactl get-default-sink 2>/dev/null || true)"
printf 'Current default: %s\n' "$default_sink"
if [[ "$default_sink" != "$default_expected" ]]; then
  echo "NOTE: default sink is not the previously verified Beyerdynamic output."
fi

section "ALL SINKS / INDEX MAPPING"
pactl list sinks short 2>&1 || true

section "EDIFIER SINK VOLUME AND MUTE (READ ONLY)"
pactl get-sink-volume "$sink" 2>&1 || true
pactl get-sink-mute "$sink" 2>&1 || true

section "EDIFIER SINK STATE / PORT / ROUTE"
python3 - <<'PY'
import re, subprocess
r = subprocess.run(["pactl", "list", "sinks"], text=True, capture_output=True)
if r.returncode:
    print(r.stderr.strip()); raise SystemExit(0)
target = "alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink"
found = False
for block in re.split(r"(?=^Sink #)", r.stdout, flags=re.M):
    if not re.search(r"^\s*Name:\s*" + re.escape(target) + r"\s*$", block, re.M):
        continue
    found = True
    print(block.splitlines()[0])
    for line in block.splitlines()[1:]:
        if re.match(r"\s*(State:|Name:|Description:|Mute:|Volume:|Active Port:|Sample Specification:|Channel Map:|alsa.card_name =|alsa.name =|device.profile.name =)", line):
            print(line.strip())
if not found: print("EDIFIER SINK NOT FOUND in pactl list sinks")
PY

section "ALL PLAYBACK STREAMS (SINK INPUT INDEX)"
pactl list sink-inputs short 2>&1 || true

section "STREAM MUTE / VOLUME / TARGET / APPLICATION"
python3 - <<'PY'
import re, subprocess
r = subprocess.run(["pactl", "list", "sink-inputs"], text=True, capture_output=True)
if r.returncode:
    print(r.stderr.strip()); raise SystemExit(0)
blocks = [x for x in re.split(r"(?=^Sink Input #)", r.stdout, flags=re.M) if x.startswith("Sink Input #")]
if not blocks:
    print("NO ACTIVE SINK INPUTS: check whether Shairport has an active audio session.")
for block in blocks:
    print(block.splitlines()[0])
    for line in block.splitlines()[1:]:
        if re.match(r"\s*(Sink:|Mute:|Volume:|Corked:|State:|application.name =|application.process.binary =|media.name =|node.name =|target.object =)", line):
            print("  " + line.strip())
PY

section "PIPEWIRE GRAPH SUMMARY"
if command -v wpctl >/dev/null 2>&1; then
    wpctl status 2>&1 || true
else
    echo "wpctl not installed"
fi

section "RECENT SHAIRPORT SERVICE MESSAGES (NO FULL PRIVATE LOG DUMP)"
{
  journalctl --user -u shairport-sync --since "10 minutes ago" --no-pager 2>/dev/null
  journalctl -t shairport-sync --since "10 minutes ago" --no-pager 2>/dev/null
} | grep -Ei 'pipewire|audio|backend|mixer|mute|volume|connect|error|failed|playing|sink|stream' | tail -n 50 || true

section "MQTT ACTIVITY DURING 12 SECOND OBSERVATION (NO TRACK TITLES)"
if command -v mosquitto_sub >/dev/null 2>&1; then
    timeout 12s mosquitto_sub -h 192.168.4.4 -p 1883 \
      -t 'shairport/tensor/edifier/active' \
      -t 'shairport/tensor/edifier/playing' \
      -t 'shairport/tensor/edifier/volume' -v 2>&1 || true
else
    echo "mosquitto_sub not installed; skip live MQTT events."
fi

section "COMPLETE"
echo "Read-only: no audio settings, services, or files were changed."
