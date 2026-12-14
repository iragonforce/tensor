# Report desktop power modes and wake DPMS independently

- Verified: `system/usr/local/bin/power-state` and `system/systemd/system/power-state.{path,service}` matched the deployed Tensor source. The units passed `systemd-analyze verify`. A separate unprivileged account observed both transitions when `power-state set CAFFEINATE=0` and `power-state set CAFFEINATE=1` ran as the desktop owner.
- Verified: with no standby marker, the live handler corresponding to `user/.local/bin/tensor-standby-key` changed both configured displays from DPMS off to on according to `hyprctl -j monitors`; the same lock process remained active. Neither physical illumination nor a full hardware standby cycle was tested. Wallpaper Engine was not changed.
- Verified: at 11:31:33 EST, `hyprctl -j monitors` again showed both outputs off during unattended lock-only operation (`HIBERNATE=0`, `CAFFEINATE=1`). This change provides a wake path; the original DPMS-off trigger is unresolved.

See [current operation](../current/power-state.md) and Ops `docs/changes/2026-12-14-desktop-power-state.md` for deployment and rollback. Do not deploy this snapshot directly.
