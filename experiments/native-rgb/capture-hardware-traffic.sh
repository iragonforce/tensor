#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Passive capture only: never changes RGB, service state, fans or pump.
set -euo pipefail
umask 077
[[ "$EUID" -ne 0 ]] || { echo "Run as desktop user." >&2; exit 2; }
dir="$HOME/.local/state/tensor-native-rgb/captures"
mkdir -p "$dir"
chmod 700 "$dir"
usage() {
  echo "Usage: bash capture-hardware-traffic.sh inventory"
  echo "       bash capture-hardware-traffic.sh usb BUS DEVICE [SECONDS]"
  echo "       bash capture-hardware-traffic.sh smbus [SECONDS]"
  echo "USB BUS/DEVICE from lsusb -d 1b1c:; keep all raw captures private."
}
[[ $# -ge 1 ]] || { usage; exit 2; }
if [[ "$1" == inventory ]]; then
  echo "=== Corsair USB bus/device numbers ==="
  command -v lsusb >/dev/null && lsusb -d 1b1c: || true
  echo "=== Capture utilities ==="
  for x in tcpdump tshark trace-cmd lsusb; do command -v "$x" || true; done
  echo "=== SMBus kernel tracepoints ==="
  for x in smbus_write smbus_reply smbus_result; do
    if [[ -f "/sys/kernel/tracing/events/i2c/$x/format" ]]; then
      echo "$x: available"
    else echo "$x: unavailable"; fi
  done
  echo "=== I2C nodes ==="
  ls -l /dev/i2c-8 /dev/i2c-11 2>/dev/null || true
  echo "No hardware access or service modifications performed."
  exit 0
fi
mode="$1"
sec=10
if [[ "$mode" == usb ]]; then
  [[ $# -ge 3 && $# -le 4 ]] || { usage; exit 2; }
  bus="$2"
  dev="$3"
  if [[ $# -eq 4 ]]; then sec="$4"; fi
  [[ "$bus" =~ ^[0-9]{1,3}$ && "$dev" =~ ^[0-9]{1,3}$ ]] ||
    { echo "Bus/device numbers must be numeric." >&2; exit 2; }
  b=$((10#$bus)); d=$((10#$dev))
  (( b > 0 && b < 256 && d > 0 && d < 128 )) || exit 2
  printf -v bp '%03d' "$b"
  printf -v dp '%03d' "$d"
  command -v lsusb >/dev/null && command -v tcpdump >/dev/null ||
    { echo "Requires lsusb and tcpdump." >&2; exit 2; }
  lsusb -d 1b1c: | grep -q "^Bus $bp Device $dp: ID 1b1c:" ||
    { echo "Refusing to capture non-Corsair USB device." >&2; exit 2; }
  [[ "$sec" =~ ^[0-9]{1,2}$ ]] && (( sec >= 3 && sec <= 30 )) || exit 2
  file="$dir/usb-bus$bp-device$dp-$(date -u +%Y%m%dT%H%M%SZ).pcap"
  echo "Capturing usbmon$b for $sec seconds; change ONLY lighting now."
  echo "CAUTION: capture contains other traffic on same USB bus; do not publish raw pcap."
  sudo modprobe usbmon
  set +e
  sudo timeout -s INT -k 3s "$sec" tcpdump -i "usbmon$b" -s 0 -U -w "$file"
  rc=$?
  set -e
  [[ "$rc" == 0 || "$rc" == 124 ]] && [[ -s "$file" ]] || exit 1
  sudo chown "$(id -u):$(id -g)" "$file"
  chmod 600 "$file"
  echo "Private raw pcap: $file"
  if command -v tshark >/dev/null; then
    textfile="$file.device-only.txt"
    tshark -r "$file" -Y "usb.device_address == $d" -T fields \
      -e frame.number -e usb.urb_type -e usb.endpoint_address \
      -e usb.capdata > "$textfile" || true
    chmod 600 "$textfile"
    echo "Target-device packet fields: $textfile"
  fi
  exit 0
fi
if [[ "$mode" == smbus ]]; then
  [[ $# -le 2 ]] || { usage; exit 2; }
  if [[ $# -eq 2 ]]; then sec="$2"; fi
  [[ "$sec" =~ ^[0-9]{1,2}$ ]] && (( sec >= 3 && sec <= 30 )) || exit 2
  command -v trace-cmd >/dev/null ||
    { echo "Requires trace-cmd." >&2; exit 2; }
  for x in smbus_write smbus_reply smbus_result; do
    [[ -f "/sys/kernel/tracing/events/i2c/$x/format" ]] ||
      { echo "Unavailable kernel event: $x" >&2; exit 2; }
  done
  file="$dir/smbus-$(date -u +%Y%m%dT%H%M%SZ).dat"
  echo "Recording SMBus for $sec seconds; change ONLY RAM lighting now."
  sudo trace-cmd record -o "$file" \
    -e i2c:smbus_write -e i2c:smbus_reply -e i2c:smbus_result \
    sleep "$sec"
  sudo chown "$(id -u):$(id -g)" "$file"
  chmod 600 "$file"
  filtered="$file.ram-only.txt"
  trace-cmd report -i "$file" |
    grep -Ei 'i2c-8.*a=0(19|1b)' > "$filtered" || true
  chmod 600 "$filtered"
  echo "Private raw trace: $file"
  echo "RAM addresses 0x19/0x1b filtered trace: $filtered"
  exit 0
fi
usage
exit 2
