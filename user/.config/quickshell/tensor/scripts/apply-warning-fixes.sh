#!/usr/bin/env bash
# On-demand, Git-pinned Quickshell preview update; lives only in throwaway clone.
set -Eeuo pipefail

[[ "$(hostname -s)" == tensor ]] || { echo "STOP: Run on tensor" >&2; exit 1; }
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo="$(git -C "$script_dir" rev-parse --show-toplevel)"
expected="${1:?Pass pinned Git commit SHA}"
[[ "$(git -C "$repo" rev-parse HEAD)" == "$expected" ]] || {
  echo "STOP: Git checkout differs from pinned commit" >&2; exit 1;
}
live="$HOME/.config/quickshell/tensor"
[[ -d "$live/components/glass" ]] || { echo "STOP: Preview directory missing" >&2; exit 1; }

paths=(
  'components/glass/Refraction.qml'
  'components/TrayIndicator.qml'
  'assets/battery-100.svg'
)
previous=(
  '4241c1ea3e8480ecb04118288082d68d6836025d'
  'bf64c40fe91681d582c659e3736164a9e9ac200d'
  'absent'
)
pinned=(
  'bea2d99dd65663dba6711a97e1347bba5beca17f'
  '558f24e3db5c446f12134654a379d7ed5dee87ee'
  'e6ce3fc73f8d71329936d11a57434f6b1a1a3db7'
)
printf '=== PREVIEW HASH GUARD ===\n'
for i in "${!paths[@]}"; do
  src="$repo/user/.config/quickshell/tensor/${paths[$i]}"
  dest="$live/${paths[$i]}"
  [[ -f "$src" && ! -L "$src" && "$(git hash-object "$src")" == "${pinned[$i]}" ]] || {
    echo "STOP: Staged blob mismatch: ${paths[$i]}" >&2; exit 1;
  }
  current=absent
  if [[ -e "$dest" || -L "$dest" ]]; then
    [[ -f "$dest" && ! -L "$dest" ]] || { echo "STOP: Unexpected live path: $dest" >&2; exit 1; }
    current="$(git hash-object "$dest")"
  fi
  [[ "$current" == "${previous[$i]}" || "$current" == "${pinned[$i]}" ]] || {
    echo "STOP: Local drift: ${paths[$i]} $current" >&2; exit 1;
  }
  printf 'PASS: %s\n' "${paths[$i]}"
done

printf '=== STAGED TESTS ===\n'
cd "$repo"
python3 shared/tests/test_tensor_quickshell_workspace_apps.py
python3 shared/tests/test_tensor_quickshell_icon_normalizer.py
python3 shared/tests/test_tensor_quickshell_liquid_glass.py

printf '=== STOP PREVIEW ONLY ===\n'
qs kill --path "$live" 2>/dev/null || true
printf '=== INSTALL PINNED PREVIEW FILES ===\n'
for i in "${!paths[@]}"; do
  src="$repo/user/.config/quickshell/tensor/${paths[$i]}"
  dest="$live/${paths[$i]}"
  install -D -m 0644 "$src" "$dest"
  [[ "$(git hash-object "$dest")" == "${pinned[$i]}" ]] || {
    echo "STOP: Hash mismatch after install: ${paths[$i]}" >&2; exit 1;
  }
  printf 'PASS: %s\n' "${paths[$i]}"
done

printf '=== READ-ONLY DESKTOP ENTRY DIAGNOSIS ===\n'
python3 "$repo/user/.config/quickshell/tensor/scripts/diagnose-desktop-crlf.py"
printf 'PASS: Installed; run capture bar to verify warning changes.\n'
