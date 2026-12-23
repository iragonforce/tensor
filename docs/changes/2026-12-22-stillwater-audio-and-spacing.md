# 2026-12-22 — Stillwater audio and notification spacing

Implementation `50029e7fbbfc87cf8b168c75fbfa56ea1b6b703b` on `feat/tensor-desktop-glass-20261213`. Keep the bar geometry and optical effects, reduce diffusion slightly, and make the audio and notification surfaces easier to use.

## Changes

- `user/.config/quickshell/tensor/components/AudioIndicator.qml` and `AudioMenu.qml`: replace the delayed hint with the actual interactive panel. Hover does not grab focus. The leave timer bridges the popup gap, and slider drags keep it open. Remove the advanced mixer button, not the other Eww widgets or the middle-button output switch.
- `user/.config/quickshell/tensor/scripts/stillwater-audio.py`: an explicit disconnected AirPods selection looks up a unique paired device through BlueZ and Gio. No display-name matching, stored address, discovery, pairing or trust change. Show connecting and retry feedback. Do not attempt routing before a supported sink appears. See `user/.local/share/man/man1/stillwater-audio.1` for dependencies.
- `user/.config/swaync/`: remove the duplicated top offset and inherited widget insets; use proportional text, common edges and a consistent vertical rhythm. Keep full-surface input behavior. Only the top margin changed in the deployed JSON, preserving local output preferences.
- `user/.config/hypr/hyprland.lua`: reduce the three blur strengths by about 8%, preserving the optical parameters and live-only integrations.

## Verification

Run `python -B -m unittest discover -s shared/tests -p 'test_tensor_stillwater*.py'` and repeat with `test_tensor_quickshell*.py`. Passed 29 and 67 tests. The GTK4 CSS parser, both Lua syntax and Hyprland config checks, the rendered man page, live file comparisons and implementation Gitleaks checks passed. HyprGlass remained active with ready shaders. Bar PID remained stable with zero restarts.

A temporary solid background on DP-5 isolated changed pixels. The title, DND and first three visible card bands shared x=3009–3423 and a 16 px right inset. At mean absolute RGB difference thresholds of 2 and 5 the four outer gaps measured 12 px each; at 8 one measured 13 px. The header started at y=62 rather than y=130. History count and DND were unchanged. Tests restored the workspace and removed the probe.

Hover and click both mapped the audio panel. A short sweep did not. Pointer travel across the gap to the lower controls retained it and leaving returned to the baseline. A live click on the disconnected AirPods tile showed a connection attempt and a retry message; the default sink and source remained unchanged. This verifies the attempt and failure handling, not successful reconnection or acoustic quality. To check the latter, wake the paired device and select it, then inspect `python3 ~/.config/quickshell/tensor/scripts/stillwater-audio.py status` for an active AirPods route.

## Recovery

Reverse the scoped changes against `ae4ac51043bad8c9bf74897870a8b271b58d338f`. Do not overwrite unrelated live Lua or SwayNC JSON differences. Verify Lua before `hyprctl reload`, reload SwayNC via `swaync-client -R` and `swaync-client -rs`, and check the Quickshell hot reload and `hyprctl configerrors`. No Bluetooth pairing state or audio profile migration is required.
