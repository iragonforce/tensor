# Restore the cursor to the ultrawide on wake

- Verified: the installed resume display handler on Tensor placed the cursor at the center of the awake 3440×1440 DP-5; Hyprland reported `(1720,720)`. The common hibernate resume wrapper includes the handler, including when called from Ctrl+L. No full standby cycle was forced.
- Verified: eight display wake regression tests passed, including reconnect placement, logical coordinates and no change on ordinary DPMS-only wake.

Ops `docs/changes/2026-12-18-standby-cursor.md` records deployment and rollback.
