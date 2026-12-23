# Tensor desktop controls and activity — 2026-12-23

Implementation `a412d34ed5bace8bfd342e89855bca1c88b0bf72` on `feat/tensor-desktop-glass-20261213`. Baseline `e2f78dd6a457ccddee4fe5691bcb8025472f8f23`.

## What changed

- Pointer-local desktop keys, Shift moves and safe numeric Tab traversal in `user/.config/hypr/hyprland.lua`. The local labels and plus allocator in Quickshell agree with the monitor bindings. App icons no longer get individual badge fills or selected glass boxes. The left pill measures the application label, with a smaller logo gap and 15 px trailing layout inset to match the clock. Native fallback blur radius uses 9 rather than 10 (integer rounding); the three previously reduced HyprGlass presets are unchanged.
- `user/.config/quickshell/tensor/shell.qml` owns one pinned dashboard and a focus grab including the bar and current popup. SSD clicks no longer launch the malformed terminal command. Removed sampling labels and the audio leave timer. `Clock.qml` owns notification count and corner rearm. SwayNC transitions run at approximately 1.5x the earlier rate, without speeding up other applications.
- `PowerMenu.qml` uses the existing Caffeinate state, not an optimistic button flag. A direct child of the hardened bar left recovery pending during the initial trial. After explicit recovery the user-manager launch completed the full visual standby cycle without changing the bar's privilege policy. No OS suspend or hibernation is requested.
- `scripts/{system,network,ssd}-status.py` supply ranked GPU samples, physical-link byte accounting, controller health and grouped application I/O. Dependencies include NVIDIA SMI, sysfs, procfs, python-dbus and UDisks2. Network checkpoints are atomic every 30 seconds and on normal stop. A sudden power loss can lose the uncheckpointed tail; no pre-tracking boot history is implied.
- The existing root-owned VFS pilot was verified against source and started as a transient unit. Its session ranking was hiding new small reads behind old totals. Only the ranking function changed; it now prefers current bytes. No new privileged boot service or persistent process log. Grouped user storage activity remains available without tracing.

## Checks and inspection

- Both tracked and separately prepared live Lua passed config validation. Real alternate-modifier input on DP-3 and DP-5 verified selection, Shift movement of disposable clients, and forward/reverse Tab. Original active slots restored. Check `hyprctl configerrors`, `hyprctl -j monitors` and `hyprctl -j layers`.
- SwayNC config and CSS reload, clean Quickshell start, clock count versus OCR, corner open/close, pinned network inside click, panel switching and click-away verified. No continuous screen capture. Compare `swaync-client -c` with clock hover. No frame-time or fresh-login claim.
- Caffeinate on/off/on followed by Sleep gave Caffeinate off, visual standby, both DPMS off and unavailable GPU sampling. Resume restored CPU/GPU settings and both outputs. Ended awake. No destructive power actions tested.
- Live physical-interface counters compared with sysfs and checked after collector restart. Nine GPU samples had a 500 ms median tick and descending rankings. Both NVMe controllers reported writes and temperature. Temporary file I/O appeared in grouped and per-filesystem reads/writes. Inspect private snapshots under `$XDG_RUNTIME_DIR/tensor-{system,network,ssd}-status.json` locally; do not publish their contents. Short-lived tasks between samples may be missed.
- `python -B -m unittest discover -s shared/tests -p 'test_tensor_stillwater*.py'` (31) and `test_tensor_quickshell*.py` (70) passed. `git diff --check`, root-owned collector self-test, live comparisons and Git secret guards passed. No physical reboot or monitor hotplug test.

## Recovery

Restore only affected files from the baseline and reverse the shared Lua edits separately to retain live integrations. Reload Hyprland and SwayNC; restart affected Quickshell user units under the normal session policy. Preserve the network ledger. For the optional tracer, stop `tensor-ssd-vfs.service` and restore the prior reviewed collector root-owned at `/usr/local/libexec/tensor-ssd-vfs-collector.py`. Never run user-writable source as root. In incomplete visual standby use the existing `hibernate resume` and verify both outputs.
