#!/usr/bin/env bash
# Exact-blob guarded, reversible promotion for large native Quickshell popovers.
# No Hyprland Lua, Eww, SwayNC, Walker, Keycue or hardware policy changes.
set -Eeuo pipefail
[[ "$#" -eq 2 && "$1" == "--apply" ]] || { echo "Usage: $0 --apply <pinned Git commit>" >&2; exit 2; }
[[ "$(hostname -s)" == tensor && -n "${WAYLAND_DISPLAY:-}" ]] || { echo "STOP: run on Tensor graphical session" >&2; exit 2; }
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
rev="$2"
[[ "$(git -C "$root" rev-parse HEAD)" == "$rev" ]] || { echo "STOP: wrong Git revision" >&2; exit 2; }
base=f1364594b6df6b76af624aa2ade8f03ceb68f1f7
previous=d7d3646af1ca52d973e505691e93344a441c053f
git -C "$root" cat-file -e "$base^{commit}" || { echo "STOP: clone with --depth 15" >&2; exit 2; }
git -C "$root" cat-file -e "$previous^{commit}" || { echo "STOP: missing last deployed popover commit" >&2; exit 2; }
components="$HOME/.config/quickshell/tensor/components"
files=(GlassPopupSurface.qml AudioMenu.qml GpuIndicator.qml SystemIndicator.qml SsdIndicator.qml NetworkIndicator.qml PowerMenu.qml AudioIndicator.qml)
newfiles=(GlassPopupSurface.qml AudioMenu.qml)
service=quickshell-bar.service
systemctl --user is-active --quiet "$service" || { echo "STOP: production Quickshell bar must be running" >&2; exit 2; }
echo "=== VERIFY LIVE AND STAGED BLOBS BEFORE STOPPING BAR ==="
for file in "${files[@]}"; do
  dst="$components/$file"; src="$root/user/.config/quickshell/tensor/components/$file"
  [[ -f "$src" && ! -L "$src" ]] || { echo "STOP: staged file missing $file" >&2; exit 2; }
  target="$(git -C "$root" rev-parse "$rev:user/.config/quickshell/tensor/components/$file")"
  [[ "$(git hash-object "$src")" == "$target" ]] || { echo "STOP: staged source drift $file" >&2; exit 2; }
  if [[ -e "$dst" || -L "$dst" ]]; then
    [[ -f "$dst" && ! -L "$dst" ]] || { echo "STOP: unexpected live path $dst" >&2; exit 2; }
    actual="$(git hash-object "$dst")"
    if [[ "$file" == GlassPopupSurface.qml || "$file" == AudioMenu.qml ]]; then
      [[ "$actual" == "$target" || "$actual" == "$(git -C "$root" rev-parse "$previous:user/.config/quickshell/tensor/components/$file")" ]] || { echo "STOP: preserve untracked $file ($actual)" >&2; exit 2; }
    else
      old="$(git -C "$root" rev-parse "$base:user/.config/quickshell/tensor/components/$file")"
      [[ "$actual" == "$old" || "$actual" == "$target" || "$actual" == "$(git -C "$root" rev-parse "$previous:user/.config/quickshell/tensor/components/$file")" ]] || { echo "STOP: preserve live changes in $file ($actual)" >&2; exit 2; }
    fi
  elif [[ "$file" != GlassPopupSurface.qml && "$file" != AudioMenu.qml ]]; then
    echo "STOP: required live QML missing $file" >&2; exit 2
  fi
  echo "PASS $file"
done
echo "=== RUN SOURCE REGRESSIONS ==="
cd "$root"
python3 shared/tests/test_tensor_quickshell_popup_glass.py
python3 shared/tests/test_tensor_quickshell_liquid_glass.py
python3 shared/tests/test_tensor_quickshell_production.py

# Previous config bytes exist only under an ephemeral, trap-cleaned directory.
# This ensures rollback to the exact pre-run state even on a repeat apply.
backup="$(mktemp -d)"
changed=false
cleanup() { rm -rf -- "$backup"; }
rollback() {
  rc="$1"
  trap - ERR
  if [[ "$changed" == true ]]; then
    echo "ROLLBACK: restore original popovers after failed promotion" >&2
    systemctl --user stop "$service" 2>/dev/null || true
    for file in "${files[@]}"; do
      if [[ -f "$backup/$file" ]]; then
        install -m 0644 "$backup/$file" "$components/$file" || true
      else
        rm -f -- "$components/$file" || true
      fi
    done
    systemctl --user start "$service" || true
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'rollback "$?"' ERR
for file in "${files[@]}"; do
  [[ ! -f "$components/$file" ]] || cp -p -- "$components/$file" "$backup/$file"
done
echo "=== REPLACE NATIVE PANEL QML ==="
# Stop the bar once, before touching files, to avoid repeated live-reload
# teardown of the v0.3.2 screencopy pipeline. The user service is kept enabled.
changed=true
systemctl --user stop "$service"
for file in "${files[@]}"; do
  install -m 0644 "$root/user/.config/quickshell/tensor/components/$file" "$components/$file"
done
echo "=== START PRODUCTION BAR AND VERIFY ==="
systemctl --user start "$service"
sleep 5
systemctl --user is-active --quiet "$service" || { echo "STOP: bar failed to start" >&2; false; }
pid="$(systemctl --user show "$service" -p MainPID --value)"
[[ "$pid" =~ ^[0-9]+$ && "$pid" -gt 1 ]] && kill -0 "$pid" || { echo "STOP: bar process missing" >&2; false; }
systemctl --user is-enabled --quiet "$service" || { echo "STOP: graphical login service not enabled" >&2; false; }
echo "PASS: enlarged refracting glass popups installed, Quickshell active PID $pid"
echo "NOTE: verify menu visuals and controls; Eww advanced mixer and external application menus retained."
changed=false
