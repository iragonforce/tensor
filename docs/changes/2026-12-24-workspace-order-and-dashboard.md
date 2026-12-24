# Tensor workspace order and dashboard — 2026-12-24

Implementation `9a89a7ca87a8aca36737237651762c146ec0c29d` on `feat/tensor-desktop-glass-20261213`, verified against the remote. Baseline `a6cd19225d63e1878f71187b22913d8190062319`.

## What changed

- The Stillwater strip and Hyprland use one local order, without moving windows to different compositor workspaces just to reorder tiles. Hold left mouse and drag to an edge to insert or onto a center to swap. The preview animates and blurs tile artwork without screen capture. Hover shows app names and icon slots grew from 28 to 30 px.
- Grouping before ranking prevents repeated worker names from filling SSD lists. VFS groups by name within filesystem and direction; the cgroup fallback combines matching display labels. The all-filesystem user view remains separate from physical counters. Unrelated same-name workers can share a row; differently named children are not collapsed into a process tree.
- CPU shows uptime and three load averages. CPU uses the chip symbol, RAM a DIMM. The AirPods tile includes the MIT-licensed Tabler `device-airpods` outline from v3.34.1 (`e8fcec66034d15fa893d4d3c740e584f8518ed44`), recolored for Stillwater with its notice in `user/.config/quickshell/tensor/assets/`.
- No network counter change was needed. Boot and lifetime use separate counters for both directions. Lifetime includes the initial boot’s available counters but cannot reconstruct earlier boots. Normal stops checkpoint the ledger; sudden power loss may lose an uncheckpointed interval.

## Checks and limits

- Live virtual input on December 23: moving tile three before tile one yielded 3/1/2; a center drop yielded 3/2/1. The order file stayed unchanged during preview. Checked outside cancellation, inverse swap, ordinary click, Super+1/3, Shift+1/3 with a temporary client and forward Tab on DP-5. Reordering DP-3 changed its shortcuts without changing DP-5. Test order was restored after each probe. No ongoing capture or input automation was installed.
- Three same-name workers appeared as one VFS group per direction, count three, and one user row. CPU readings agreed with `uptime`. Opened CPU, SSD and audio panels; physical AirPods connection was not tested.
- Tested a private ledger copy with a changed boot ID: session counters and baselines reset while lifetime persisted. Reloading within the simulated boot counted only subsequent deltas. A live collector restart was also checked. No machine reboot was performed.
- December 24: repeated `python -B -m unittest discover -s shared/tests` with patterns `test_tensor_stillwater*.py` and `test_tensor_quickshell*.py` (31 and 72 passed). The installed VFS self-test, both Lua syntax checks, WorkspaceStrip QML parse, Hyprland config check, live file comparisons, `git diff --check` and Git guard scans passed. The bar, three dashboard collectors and transient VFS service were active. VFS was not made boot-persistent.

## Inspection and recovery

Inspect `user/.config/hypr/hyprland.lua`, `user/.config/quickshell/tensor/{components,scripts,assets}` and the current desktops and widgets documents. Keep the local order and network ledger under `~/.local/state/quickshell/` private. The order is a JSON array of numeric strings.

For rollback revert only the implementation changes. Compare the saved pre-change files in the private Stillwater `reorder23/before` directory against current files first. Restore the live Lua edits separately from the public snapshot, validate before reload, and use the matching root-owned collector backup only if the installed version still matches this change. Restart only affected services and recheck Hyprland and both strips. Preserve later workspace order changes and never replace the current ledger with a stale backup.
