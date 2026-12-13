#!/usr/bin/env bash
# One-window optical visual check; does not stop or install the working bar.
set -Eeuo pipefail
[[ "$(hostname -s)" == "tensor" && -n "${WAYLAND_DISPLAY:-}" ]] || { echo "STOP: run from Tensor Wayland desktop" >&2; exit 2; }
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
echo "=== STATIC SOURCE CHECKS ==="
python3 "$root/shared/tests/test_tensor_quickshell_popup_glass.py"
echo "=== COMPOSITOR BACKDROP CAPABILITY ==="
if command -v hyprctl >/dev/null 2>&1; then
  hyprctl getoption decoration:blur:enabled || true
  hyprctl getoption decoration:blur:size || true
  hyprctl getoption render:ext_background_effect_enabled || true
fi
if command -v wayland-info >/dev/null 2>&1; then
  wayland-info 2>/dev/null | grep -m1 ext_background_effect_manager_v1 || true
fi
echo "=== RUN INDEPENDENT FOREGROUND GLASS POPUP ==="
echo "Use the GLASS button to toggle, close with Ctrl+C. Main bar is untouched."
exec env -u QT_QPA_PLATFORMTHEME /usr/bin/qs -p "$root/experiments/popup-refraction-preview/shell.qml"
