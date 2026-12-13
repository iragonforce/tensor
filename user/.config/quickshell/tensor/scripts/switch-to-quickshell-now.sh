#!/usr/bin/env bash
# Targeted production bar switch; preserve all other live Hyprland changes.
set -Eeuo pipefail
[[ "$1" == "--apply" && "$#" == 2 ]] || { echo "STOP: Usage --apply <pinned commit>" >&2; exit 2; }
[[ "$(hostname -s)" == "tensor" && -n "$(printenv WAYLAND_DISPLAY 2>/dev/null || true)" ]] || { echo "STOP: Run on Tensor's Wayland desktop" >&2; exit 2; }
repo="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
pinned="$2"
[[ "$(git -C "$repo" rev-parse HEAD)" == "$pinned" ]] || { echo "STOP: Unpinned checkout" >&2; exit 2; }
old="c49dda79916946377e25ccf5e88d82a0345edfaf"
git -C "$repo" cat-file -e "$old^{commit}" || { echo "STOP: Need depth 12" >&2; exit 2; }

# Preserve the user's exact archived startup (Keycue, GPU lease, workspace placement).
start="$HOME/.config/hypr/scripts/session-start.sh"
newstart="$repo/user/.config/hypr/scripts/session-start.sh"
prev="$(git hash-object "$start")"
target="$(git hash-object "$newstart")"
[[ "$prev" == "fff952c8837a8bc08e7f306ab3d5425846338c6b" || "$prev" == "$target" ]] || { echo "STOP: Startup changed since Git archive: $prev" >&2; exit 2; }
[[ "$target" == "$(git -C "$repo" rev-parse "$pinned:user/.config/hypr/scripts/session-start.sh")" ]] || { echo "STOP: Bad staged startup" >&2; exit 2; }
for marker in run_in_workspace Keycue gpu-app-restore.py startup-admit hermes-desktop quickshell-bar.service; do
  grep -Fq -- "$marker" "$newstart" || { echo "STOP: Missing startup feature $marker" >&2; exit 2; }
done

echo "=== VERIFY EXISTING QML ==="
for file in shell.qml components/WorkspaceStrip.qml components/LeftPill.qml components/Clock.qml; do
  path="user/.config/quickshell/tensor/$file"
  src="$repo/$path"; dst="$HOME/.config/quickshell/tensor/$file"
  [[ -f "$src" && -f "$dst" && ! -L "$dst" ]] || { echo "STOP: Missing $file" >&2; exit 2; }
  actual="$(git hash-object "$dst")"
  original="$(git -C "$repo" rev-parse "$old:$path")"
  staged="$(git -C "$repo" rev-parse "$pinned:$path")"
  [[ "$(git hash-object "$src")" == "$staged" && ( "$actual" == "$original" || "$actual" == "$staged" ) ]] || { echo "STOP: Unsaved QML differences $file" >&2; exit 2; }
  echo "PASS $file"
done
unit="$HOME/.config/systemd/user/quickshell-bar.service"
srcunit="$repo/user/.config/systemd/user/quickshell-bar.service"
[[ ! -e "$unit" || ( -f "$unit" && ! -L "$unit" && "$(git hash-object "$unit")" == "$(git hash-object "$srcunit")" ) ]] || { echo "STOP: Unit differs" >&2; exit 2; }
echo "=== TEST ==="
cd "$repo"
python3 shared/tests/test_tensor_quickshell_liquid_glass.py
python3 shared/tests/test_tensor_quickshell_production.py

oldstate="$HOME/.local/state/waybar-workspaces/order.json"
newstate="$HOME/.local/state/quickshell/workspace-order.json"
if [[ ! -e "$newstate" ]]; then
  install -d -m 0755 "$(dirname "$newstate")"
  if [[ -f "$oldstate" ]]; then
    install -m 0644 "$oldstate" "$newstate"
  else
    printf '[]\n' > "$newstate"
  fi
fi
echo "=== START QUICKSHELL PRODUCTION ==="
for file in shell.qml components/WorkspaceStrip.qml components/LeftPill.qml components/Clock.qml; do
  install -m 0644 "$repo/user/.config/quickshell/tensor/$file" "$HOME/.config/quickshell/tensor/$file"
done
install -m 0755 "$newstart" "$start"
install -D -m 0644 "$srcunit" "$unit"
qs kill --path "$HOME/.config/quickshell/tensor" 2>/dev/null || true
systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP DISPLAY 2>/dev/null || true
systemctl --user daemon-reload
systemctl --user enable quickshell-bar.service
systemctl --user restart quickshell-bar.service
sleep 2
systemctl --user is-active --quiet quickshell-bar.service || { echo "STOP: Quickshell failed; Waybar retained" >&2; exit 1; }
pid="$(systemctl --user show -p MainPID --value quickshell-bar.service)"
[[ "$pid" =~ ^[0-9]+$ && "$pid" -gt 0 ]] && kill -0 "$pid" || { echo "STOP: Quickshell exited" >&2; exit 1; }
echo "=== STOP OLD BARS ==="
systemctl --user disable --now waybar.service workspace-strip.service 2>/dev/null || true
pkill -u "$USER" -x waybar 2>/dev/null || true
pkill -u "$USER" -f "^python3 $HOME/.config/waybar/workspace-strip.py$" 2>/dev/null || true
sleep 1
if pgrep -u "$USER" -x waybar >/dev/null || pgrep -u "$USER" -f "^python3 $HOME/.config/waybar/workspace-strip.py$" >/dev/null; then
  echo "STOP: Legacy bar process remains" >&2; exit 1;
fi
systemctl --user is-active --quiet quickshell-bar.service
systemctl --user is-enabled --quiet quickshell-bar.service
echo "PASS: Quickshell permanent and running; Waybar and GTK strip stopped."
echo "NOTE: Original Hyprland Lua untouched; legacy disk-file cleanup separate."
