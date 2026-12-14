# Restore missing wallpaper layers after display wake

- Verified: `user/.local/bin/wallpaper-engine-sync` repairs only a live renderer whose layer remains missing on an awake output for two observations; it pauses during visual standby and backs off after failure. The 41 `test_tensor_gpu_wallpaper*.py` checks passed.
- Verified: running the same Ctrl+L handler over SSH brought Tensor out of visual standby. After the one-time activation of the new wallpaper supervisor, both DP-3 and DP-5 had `linux-wallpaperengine` layers in `hyprctl -j layers`. The live test did not induce a subsequent link flap. Caffeinate stayed off.

See [power state](../current/power-state.md) and Ops `docs/changes/2026-12-14-wallpaper-wake-recovery.md` for installation and rollback.
