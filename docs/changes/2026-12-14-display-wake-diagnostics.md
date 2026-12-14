# Attribute DPMS reblanking and log power decisions

- Verified: Tensor's `hyprmoncfgd` journal logged `display link flap during sleep; keeping displays asleep` for DP-3 at `11:35:29.754079-05:00` and DP-5 at `11:35:31.032573-05:00`. The installed version's source (`crmne/hyprmoncfg` `v1.30.5`, `internal/daemon/daemon.go:688-699,906-915`, `internal/hypr/client.go:333-339`) maps that message to intentional per-output DPMS-off. The original reconnect trigger remains unknown.
- Verified: `system/usr/local/bin/power-state` combines timestamped power-state, Hypridle and hyprmoncfgd logs; live readback showed caffeinate off, awake publisher state and the skip reason for an active Hyprlock. No new daemon or monitor policy was installed.
- Verified: `user/.config/hypr/hyprland.lua` now binds both shortcuts to `user/.local/bin/standby-key`. The live compositor reported both bindings with the original lock and consumption flags, no configuration errors, and the legacy command was retired.

See [desktop power state](../current/power-state.md) and Ops `docs/changes/2026-12-14-display-wake-diagnostics.md` for deploy and rollback details.
