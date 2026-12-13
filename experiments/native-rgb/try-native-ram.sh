#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Real direct Corsair Vengeance DDR5 RGB trial.
# Temporarily relinquish ONLY OpenRGB-owned lighting devices.
# OpenLinkHub cooling control and USB interfaces stay untouched.
set -euo pipefail
if [[ $EUID -eq 0 ]]; then
  echo 'BLOCKED: do not use sudo/root' >&2
  exit 2
fi
here="$(cd -- "$(dirname -- "$0")" && pwd -P)"
if ! systemctl is-active --quiet openlinkhub.service; then
  echo 'BLOCKED: OpenLinkHub fan/pump cooling service is not active' >&2
  exit 2
fi
if ! systemctl --user is-active --quiet openrgb.service ||
   ! systemctl --user is-active --quiet tensor-rgb-persistence.service; then
  echo 'BLOCKED: expected OpenRGB and persistence baseline not active' >&2
  exit 2
fi
make -C "$here" build/rgb-native-ram
if [[ ! -c /dev/i2c-8 || ! -r /dev/i2c-8 || ! -w /dev/i2c-8 ]]; then
  echo 'BLOCKED: /dev/i2c-8 is not an accessible I2C character device' >&2
  exit 2
fi

lockdir="$XDG_RUNTIME_DIR"
if [[ -z "$lockdir" ]]; then lockdir="/run/user/$UID"; fi
exec 9>"$lockdir/tensor-native-rgb-handoff.lock"
if ! flock -n 9; then
  echo 'BLOCKED: another native RGB owner already holds the handoff lock' >&2
  exit 2
fi

restore() {
  local rc=$?
  trap - EXIT INT TERM
  echo 'RESTORING original OpenRGB and RGB persistence services ...'
  systemctl --user start openrgb.service || true
  systemctl --user start tensor-rgb-persistence.service || true
  if ! systemctl --user is-active --quiet openrgb.service ||
     ! systemctl --user is-active --quiet tensor-rgb-persistence.service; then
    echo 'ERROR: legacy RGB services did not restart; inspect user systemd status' >&2
    return 1
  fi
  if ! systemctl is-active --quiet openlinkhub.service; then
    echo 'ERROR: OpenLinkHub cooling service not active; inspect immediately' >&2
    return 1
  fi
  echo 'PASS: original RGB services restarted; cooling service active'
  return "$rc"
}
trap restore EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo 'Releasing only OpenRGB/persistence RGB bus ownership ...'
systemctl --user stop tensor-rgb-persistence.service openrgb.service
if systemctl --user is-active --quiet openrgb.service ||
   pgrep -x openrgb >/dev/null; then
  echo 'BLOCKED: a running OpenRGB process may own the RAM RGB bus' >&2
  exit 2
fi
if ! systemctl is-active --quiet openlinkhub.service; then
  echo 'BLOCKED: cooling owner unexpectedly inactive' >&2
  exit 2
fi
echo 'Direct native RGB: RAM A 0x19 + RAM B 0x1B, five seconds.'
TENSOR_RAM_RGB_EXCLUSIVE=YES "$here/build/rgb-native-ram" --live-5s
