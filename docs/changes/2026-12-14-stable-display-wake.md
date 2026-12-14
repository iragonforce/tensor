# Stabilize display wake and restore Quickshell

- Verified: `hyprmoncfgd` sent DPMS-off after the failed 16:23 EST Ctrl+L wake. An SSH retry restored both outputs and wallpaper layers. The production Quickshell bar was inactive and a user-unit start restored three surfaces on DP-5.
- Verified: `user/.local/bin/standby-key` calls `desktop.py wake-stable` after resume. The five `shared/tests/test_tensor_display_wake.py` checks passed. Live stability readback reported both outputs on and left the running Quickshell PID unchanged. A fresh physical standby cycle was not forced.

See [power state](../current/power-state.md) and Ops `docs/changes/2026-12-14-stable-display-wake.md` for deployment and rollback.
