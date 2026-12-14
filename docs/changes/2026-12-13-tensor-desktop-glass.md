# Tensor desktop: Stillwater notifications and Eww, with GPU telemetry restored

The production Quickshell bar is unchanged. This follow-up adds the same dark tint, bright rim and sheen to SwayNC, the expanded Quickshell notification, and Eww, with per-layer Hyprland blur. It does not copy the bar's screen-refraction shader into the other processes. The calendar click-away layer stays transparent and unblurred. The live Hyprland file was edited at the rule insertion point only; do not deploy this branch's entire Hyprland snapshot over a newer config.

## Verification on Tensor

- Verified: `systemctl --user is-active` reported active for the bar, system, network, SSD and expanded-notification services; the bar unit was enabled. `hyprctl -j layers` showed three Quickshell bar surfaces at y=8 on DP-5 and no bar surfaces on DP-3. No Waybar process was found.
- Verified: all three collector timestamps advanced between two reads. The bar's collector reported CPU load, temperature and frequency, RAM usage, Ethernet RX/TX on the default route, two NVMe usage/throughput series, and GPU temperature/utilization/VRAM. The GPU recovered after `quickshell-system.service` restarted without `HYPRLAND_INSTANCE_SIGNATURE`; `user/.config/quickshell/tensor/scripts/system-status.py` resolves a single instance in that case and still skips NVIDIA polling for ambiguous or unverified display state. The Quickshell regression suite passed 66 tests, including the GPU standby and instance-resolution cases.
- Verified: `luac -p` accepted both Hyprland configurations, `hyprctl configerrors` was empty, SwayNC returned `CSS reload success: true`, and the preloaded details service logged `Configuration Loaded`. A disposable notification, the SwayNC panel, and a synthetic notification passed through the details Unix socket each mapped the expected namespace. Sources: `user/.config/hypr/hyprland.lua`, `user/.config/swaync/style.css`, `user/.config/quickshell/tensor-notification-details/shell.qml`.
- Verified: each configured Eww window opened and closed. Calendar, audio and power mapped `tensor-eww-glass`; the click-away layer mapped `tensor-eww-dismiss` and is excluded from the blur rule. Sources: `user/.config/eww/eww.yuck`, `user/.config/eww/eww.scss`. No power or audio actions were invoked.

## Limits and rollback

SSD capacity and throughput are live; per-app I/O is unavailable because the optional `tensor-ssd-vfs.service` is not installed and the fallback found no readable app I/O groups. No privileged tracer was installed. No logout/reboot, physical display standby test, or subjective pixel comparison was performed.

To roll back the active session, restore the six pre-change files in the session's runtime rollback directory, then reload Hyprland, Eww and SwayNC CSS and restart only `quickshell-system.service` and `quickshell-notification-details.service`. After that directory expires, reverse the source changes file by file against the applicable prior snapshot; preserve unrelated live Hyprland edits.
