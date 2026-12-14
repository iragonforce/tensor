# Notify on power-mode entry and diagnose missing wallpaper layers

- Verified: Tensor's existing power-state publisher delivered one caffeinate notification to SwayNC (`swaync-client --count` rose from 29 to 30); repeat publication sent no duplicate. Caffeinate was restored to off. Isolated tests exercised the completed-standby entry path without forcing standby on the live host.
- Verified: both Wallpaper Engine renderer processes were alive but had no compositor layer after monitor removals. Their per-output logs recorded that Hyprland closed the layers. The startup-only layer check and later PID-only fast path in `user/.local/bin/wallpaper-engine-sync` explain why that state persists. `user/.local/bin/wallpaper-engine-browser` starts the service but does not restart it when already running. No wallpaper behavior changed in this deployment.

See [power state](../current/power-state.md) and Ops `docs/changes/2026-12-14-power-notifications-and-wallpaper.md` for evidence and rollback.
