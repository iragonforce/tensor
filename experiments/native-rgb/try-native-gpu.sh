#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Direct ASUS GPU RGB via kernel I2C; temporary OpenRGB shutdown only.
set -euo pipefail
if [[ $EUID -eq 0 ]]; then
  echo 'BLOCKED: run as desktop user, never sudo/root' >&2
  exit 2
fi
here="$(cd -- "$(dirname -- "$0")" && pwd -P)"
if ! systemctl is-active --quiet openlinkhub.service; then
  echo 'BLOCKED: OpenLinkHub cooling service not active' >&2
  exit 2
fi
if ! systemctl --user is-active --quiet openrgb.service; then
  echo 'BLOCKED: OpenRGB is not active; inspect service ownership first' >&2
  exit 2
fi
if ! systemctl --user is-active --quiet tensor-rgb-persistence.service; then
  echo 'BLOCKED: RGB persistence baseline service not active' >&2
  exit 2
fi
make -C "$here" build/rgb-native-gpu

restore_services() {
  local rc=$?
  trap - EXIT INT TERM
  echo 'RESTORING original OpenRGB and persistence services ...'
  systemctl --user start openrgb.service || true
  systemctl --user start tensor-rgb-persistence.service || true
  if ! systemctl --user is-active --quiet openrgb.service ||
     ! systemctl --user is-active --quiet tensor-rgb-persistence.service; then
    echo 'WARNING: Original RGB services did not restart; inspect user units' >&2
    return 1
  fi
  return "$rc"
}
trap restore_services EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo 'Temporarily stopping OpenRGB. Corsair fan/pump cooling remains active.'
systemctl --user stop tensor-rgb-persistence.service openrgb.service
if systemctl --user is-active --quiet openrgb.service; then
  echo 'BLOCKED: OpenRGB still owns the GPU bus' >&2
  exit 2
fi
if ! systemctl is-active --quiet openlinkhub.service; then
  echo 'BLOCKED: cooling service unexpectedly inactive' >&2
  exit 2
fi
if command -v pgrep >/dev/null && pgrep -x openrgb >/dev/null; then
  echo 'BLOCKED: another OpenRGB process still exists; refusing concurrent I2C' >&2
  exit 2
fi
echo 'Reading GPU ENE firmware identity with /dev/i2c-11 ...'
"$here/build/rgb-native-gpu" --identify
echo 'Running a 5-second DIRECT GPU colour morph ...'
TENSOR_GPU_RGB_EXCLUSIVE=YES "$here/build/rgb-native-gpu" --run
