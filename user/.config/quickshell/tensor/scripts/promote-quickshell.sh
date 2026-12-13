#!/usr/bin/env bash
# Git-only, guarded promotion from Waybar/GTK to the Tensor Quickshell baseline.
# Execute from a pinned, throwaway Git checkout; never keep installer copies.
set -Eeuo pipefail
[[ "${1:-}" == "--apply" ]] || { echo "STOP: Pass --apply to authorize the legacy-bar retirement" >&2; exit 2; }
[[ "$(hostname -s)" == "tensor" ]] || { echo "STOP: Run on the tensor workstation" >&2; exit 2; }
root="$(git -C "$(dirname -- "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
pinned="${2:?Pass the exact new baseline commit SHA}"
old="c49dda79916946377e25ccf5e88d82a0345edfaf"
[[ "$(git -C "$root" rev-parse HEAD)" == "$pinned" ]] || { echo "STOP: Checkout not at pinned baseline" >&2; exit 2; }
git -C "$root" cat-file -e "$old^{commit}" || { echo "STOP: Historical Waybar commit missing; clone with sufficient Git history (depth 10)" >&2; exit 2; }
[[ -n "${WAYLAND_DISPLAY:-}" ]] || { echo "STOP: Need a live Wayland graphical session" >&2; exit 2; }
command -v qs >/dev/null && command -v hyprctl >/dev/null && command -v systemctl >/dev/null
[[ -d "$HOME/.config/quickshell/tensor" ]] || { echo "STOP: Quickshell live config absent" >&2; exit 2; }

# Check all modified files before applying anything. Intentional live edits
# must be reconciled through Git rather than overwritten by this script.
updated=(
  'user/.config/quickshell/tensor/shell.qml'
  'user/.config/quickshell/tensor/components/WorkspaceStrip.qml'
  'user/.config/quickshell/tensor/components/LeftPill.qml'
  'user/.config/quickshell/tensor/components/Clock.qml'
  'user/.config/hypr/scripts/session-start.sh'
  'user/.config/hypr/hyprland.lua'
  'user/.local/bin/bar'
)
printf '=== VERIFY SOURCE AND LIVE CONFIG BLOBS ===\n'
for path in "${updated[@]}"; do
  dst="$HOME/${path#user/}"
  src="$root/$path"
  [[ -f "$src" && -f "$dst" && ! -L "$src" && ! -L "$dst" ]] || { echo "STOP: Missing/symlinked $path" >&2; exit 2; }
  before="$(git -C "$root" rev-parse "$old:$path")"
  # Exact locally verified live startup is archived in Git before cutover.
  # Other paths still require their original tracked preimages.
  if [[ "$path" == "user/.config/hypr/scripts/session-start.sh" ]]; then
    before="fff952c8837a8bc08e7f306ab3d5425846338c6b"
  fi
  after="$(git -C "$root" rev-parse "$pinned:$path")"
  [[ "$(git hash-object "$src")" == "$after" ]] || { echo "STOP: Staged source changed: $path" >&2; exit 2; }
  actual="$(git hash-object "$dst")"
  [[ "$actual" == "$before" || "$actual" == "$after" ]] || {
    echo "STOP: Preserve uncommitted live differences in $path (hash $actual)" >&2; exit 2;
  }
  echo "PASS $path"
done

unit="$HOME/.config/systemd/user/quickshell-bar.service"
unit_source="$root/user/.config/systemd/user/quickshell-bar.service"
[[ -f "$unit_source" ]] || { echo "STOP: Missing new unit" >&2; exit 2; }
if [[ -e "$unit" || -L "$unit" ]]; then
  [[ -f "$unit" && ! -L "$unit" && "$(git hash-object "$unit")" == "$(git hash-object "$unit_source")" ]] || {
    echo "STOP: Existing quickshell-bar.service differs" >&2; exit 2;
  }
fi

# Preflight the complete tracked legacy file list, including configuration,
# all old side scripts, service units and the standalone GTK workspace strip.
mapfile -t retired < <(git -C "$root" ls-tree -r --name-only "$old" -- \
  user/.config/waybar user/.config/hypr/scripts/waybar \
  user/.config/hypr/scripts/start-waybar.sh \
  user/.config/hypr/scripts/start-workspace-strip.sh \
  user/.config/systemd/user/waybar.service \
  user/.config/systemd/user/workspace-strip.service \
  user/.local/bin/waybar-reload)
[[ "${#retired[@]}" -eq 19 ]] || { echo "STOP: Unexpected legacy manifest size" >&2; exit 2; }
printf '=== VERIFY 19 RETIRED LEGACY FILES ===\n'
for path in "${retired[@]}"; do
  [[ ! -e "$root/$path" ]] || { echo "STOP: Legacy file retained in new Git baseline: $path" >&2; exit 2; }
  dst="$HOME/${path#user/}"
  if [[ -e "$dst" || -L "$dst" ]]; then
    [[ -f "$dst" && ! -L "$dst" ]] || { echo "STOP: Unexpected legacy path: $dst" >&2; exit 2; }
    [[ "$(git hash-object "$dst")" == "$(git -C "$root" rev-parse "$old:$path")" ]] || {
      echo "STOP: Untracked live changes to retired file: $dst" >&2; exit 2;
    }
  fi
done

# Do not recursively delete unknown files in the old Waybar directories.
for d in "$HOME/.config/waybar" "$HOME/.config/hypr/scripts/waybar"; do
  [[ -d "$d" && ! -L "$d" ]] || continue
  while IFS= read -r -d '' file; do
    path="user/${file#"$HOME/"}"
    known=false
    for allowed in "${retired[@]}"; do
      if [[ "$path" == "$allowed" ]]; then known=true; break; fi
    done
    [[ "$known" == true ]] || { echo "STOP: Unknown file in legacy directory: $file" >&2; exit 2; }
  done < <(find "$d" \( -type f -o -type l \) -print0)
done

# The GTK strip previously owned the workspace ordering; relocate the state
# before removing its legacy directory, without changing the saved order.
old_state="$HOME/.local/state/waybar-workspaces/order.json"
new_state="$HOME/.local/state/quickshell/workspace-order.json"
if [[ -e "$old_state" || -L "$old_state" ]]; then
  [[ -f "$old_state" && ! -L "$old_state" ]] || { echo "STOP: Unexpected legacy workspace state" >&2; exit 2; }
  python3 - "$old_state" <<'PY'
import json,sys
v=json.load(open(sys.argv[1],encoding="utf-8"))
assert isinstance(v,list), "Saved order is not a JSON list"
PY
  if [[ -e "$new_state" ]]; then
    cmp -s "$old_state" "$new_state" || { echo "STOP: New workspace state conflicts" >&2; exit 2; }
  fi
fi

printf '=== TEST PINNED PRODUCTION SOURCE ===\n'
cd "$root"
python3 shared/tests/test_tensor_quickshell_workspace_apps.py
python3 shared/tests/test_tensor_quickshell_icon_normalizer.py
python3 shared/tests/test_tensor_quickshell_liquid_glass.py
python3 shared/tests/test_tensor_quickshell_production.py
python3 shared/tests/test_tensor_quickshell_system.py
python3 shared/tests/test_tensor_quickshell_network.py
python3 shared/tests/test_quickshell_monitor_units.py
python3 shared/tests/test_quickshell_desktop_crlf.py

printf '=== MIGRATE WORKSPACE ORDER ===\n'
install -d -m 0755 "$(dirname "$new_state")"
if [[ -f "$old_state" ]]; then
  install -m 0644 "$old_state" "$new_state"
elif [[ ! -f "$new_state" ]]; then
  printf '[]\n' > "$new_state"
fi
printf '=== INSTALL NEW GRAPHICAL CONFIG AND SERVICE ===\n'
qs kill --path "$HOME/.config/quickshell/tensor" 2>/dev/null || true
for path in "${updated[@]}"; do
  src="$root/$path"; dst="$HOME/${path#user/}"
  mode=0644
  case "$path" in */session-start.sh|*/bin/bar) mode=0755;; esac
  install -D -m "$mode" "$src" "$dst"
  [[ "$(git hash-object "$dst")" == "$(git -C "$root" rev-parse "$pinned:$path")" ]] || {
    echo "STOP: Verification failed after installing $path" >&2; exit 1;
  }
done
install -D -m 0644 "$unit_source" "$unit"
systemctl --user daemon-reload
systemctl --user enable quickshell-bar.service
systemctl --user restart quickshell-bar.service
sleep 3
systemctl --user is-active --quiet quickshell-bar.service || {
  echo "STOP: Quickshell bar not active; legacy bars remain installed" >&2; exit 1;
}
pid="$(systemctl --user show quickshell-bar.service -p MainPID --value)"
[[ "$pid" =~ ^[0-9]+$ && "$pid" != 0 ]] && kill -0 "$pid" || {
  echo "STOP: Quickshell process did not remain running" >&2; exit 1;
}

printf '=== RETIRE OLD BARS AFTER QUICKSHELL IS HEALTHY ===\n'
systemctl --user disable --now waybar.service workspace-strip.service 2>/dev/null || true
pkill -u "$USER" -x waybar 2>/dev/null || true
pkill -u "$USER" -f "^python3 $HOME/.config/waybar/workspace-strip.py$" 2>/dev/null || true
for path in "${retired[@]}"; do
  dst="$HOME/${path#user/}"
  [[ -f "$dst" && ! -L "$dst" ]] && rm -f -- "$dst" || true
done
rmdir "$HOME/.config/hypr/scripts/waybar" "$HOME/.config/waybar" 2>/dev/null || true

# Remove only known runtime artifacts; never touch other application state.
for tmpfile in "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/waybar-$USER.lock" \
  "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/waybar-config-$USER.jsonc" \
  "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/waybar-workspace-strip.lock" \
  "$HOME/.local/state/hypr/waybar.log"; do
  [[ -f "$tmpfile" && ! -L "$tmpfile" ]] && rm -f -- "$tmpfile" || true
done
if [[ -f "$old_state" ]]; then rm -f -- "$old_state"; fi
rmdir "$HOME/.local/state/waybar-workspaces" 2>/dev/null || true


# Four old man pages are managed by Ops, not the public snapshot. Remove
# them only when byte-identical to its historical, reviewed Git blobs.
man_paths=(
  'start-waybar.sh.1'
  'start-workspace-strip.sh.1'
  'waybar-reload.1'
  'workspace-strip.py.1'
)
man_hashes=(
  '56bd144e1b442dd0bed15cf587e1ad5b2e5718a8'
  '3171e468d3416551ac2371cc3500fe24c2977310'
  '6d932cf8b751dbb195b3219540634ae55151ed4'
  '78e07835115e658f291d29590b02b33ab8d240b8'
)
for i in "${!man_paths[@]}"; do
  manual="$HOME/.local/share/man/man1/${man_paths[$i]}"
  if [[ -f "$manual" && ! -L "$manual" ]]; then
    if [[ "$(git hash-object "$manual")" == "${man_hashes[$i]}" ]]; then
      rm -f -- "$manual"
    else
      echo "NOTE: Preserved modified legacy man page: $manual"
    fi
  fi
done

systemctl --user daemon-reload
hyprctl reload
printf '=== VERIFY PRODUCTION ===\n'
systemctl --user is-active quickshell-bar.service
systemctl --user is-enabled quickshell-bar.service
for unit in waybar.service workspace-strip.service; do
  if systemctl --user is-active --quiet "$unit"; then
    echo "STOP: Legacy unit still active: $unit" >&2; exit 1
  fi
done
printf 'PASS: Quickshell is the permanent graphical-session bar; legacy bar files retired.\n'
printf 'NOTE: This starts at graphical login after boot, not before login.\n'
printf 'NOTE: Waybar system package is not removed automatically (requires sudo).\n'
