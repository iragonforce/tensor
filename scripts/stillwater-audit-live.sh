#!/usr/bin/env bash
# Read-only reconciliation of Tensor's live desktop files against this checked-out repository.
# Does not copy files, modify configuration, stage, commit, push, or restart services.
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
repo="$(git -C "$here" rev-parse --show-toplevel)"
config="${XDG_CONFIG_HOME:-$HOME/.config}"
baseline="$HOME/.local/state/stillwater/baselines/20261209T193213Z-3340492"
printf '=== STILLWATER v1.1 READ-ONLY LIVE AUDIT ===\n'
printf 'Host: %s\nRepo: %s\nBranch: %s\n' "$(hostname -s)" "$repo" "$(git -C "$repo" branch --show-current)"
printf 'Live config: %s\n\n' "$config"

printf '=== REPOSITORY VS LIVE FILES ===\n'
paths=(
  'hypr/hyprland.lua'
  'hypr/hypridle.conf'
  'hypr/hyprlock.conf'
  'swaync/config.json'
  'swaync/style.css'
  'waybar/config.jsonc'
  'waybar/style.css'
  'rofi/config.rasi'
  'rofi/custom.rasi'
)
for rel in "${paths[@]}"; do
  live="$config/$rel"
  tracked="$repo/user/.config/$rel"
  if [[ ! -f "$live" ]]; then
    printf 'NO LIVE FILE   %-34s\n' "$rel"
  elif [[ ! -f "$tracked" ]]; then
    printf 'NOT TRACKED    %-34s\n' "$rel"
  elif cmp -s -- "$live" "$tracked"; then
    printf 'IDENTICAL      %-34s\n' "$rel"
  else
    printf 'DIFFERS        %-34s\n' "$rel"
  fi
done

printf '\n=== LIVE-ONLY CONFIG INVENTORY (FILE NAMES, NOT CONTENT) ===\n'
for component in quickshell walker; do
  path="$config/$component"
  if [[ -d "$path" ]]; then
    total="$(find "$path" -type f | wc -l)"
    printf '%s: %s files under %s\n' "$component" "$total" "$path"
    # Names may contain private identifying information; don't print them automatically.
  else
    printf '%s: not found at %s\n' "$component" "$path"
  fi
done

printf '\n=== PRIVATE RECOVERY POINT ===\n'
if [[ -f "$baseline/original-configs.tar.gz" ]]; then
  actual="$(sha256sum "$baseline/original-configs.tar.gz" | cut -d' ' -f1)"
  expected='63c32ea4e0e4eb6c796b5b10d98087fb2e4fa4cbeed49be609714fa6cf17ea3e'
  if [[ "$actual" == "$expected" ]]; then
    printf 'PASS: recovery archive checksum matches recorded baseline\n'
  else
    printf 'WARNING: recovery archive checksum differs\n'
  fi
  [[ -x "$baseline/restore-component.sh" ]] && printf 'PASS: rollback helper is executable\n' || printf 'NOTE: rollback helper not executable or missing\n'
else
  printf 'NOT FOUND: %s\n' "$baseline/original-configs.tar.gz"
fi

printf '\n=== WORKTREE STATUS ===\n'
git -C "$repo" status --short
printf '\nAudit finished. No files copied, modified, staged, committed, or pushed.\n'
