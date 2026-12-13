# Tensor Quickshell production baseline — 2026-12-13

**Status: production cutover committed in Git; host-side cutover and reboot verification are pending.** Previous user-verified preview: `c49dda79916946377e25ccf5e88d82a0345edfaf`. The branch commit containing this document is the **candidate baseline** until the host-side promotion script reports success. Do not claim Waybar is already removed or Quickshell already starts on login without host evidence.

## Permanent decisions

1. **Single production bar:** Quickshell 0.3.2 / Qt 6.12.1 replaces Waybar and the standalone Python/GTK workspace strip for the entire **primary DP-5** top row. The right tray/telemetry group, center dynamic 28 px workspace app icons, left Arch/title pill, real glass shader, and native power menu remain part of the same `~/.config/quickshell/tensor` shell. DP-3 remains excluded, deliberately.
2. **Placement and struts:** All three panels move from the preview's `top: 69` to `top: 8`; refraction coordinates also use 8. The center panel reserves a **50 px** top exclusive zone; left and right panels retain `ExclusionMode.Ignore` to avoid stacking exclusive gaps. Quickshell's v0.3.2 API allows a zone with a single top anchor. Validate tiled/maximized/fullscreen windows on host.
3. **Login activation:** one `quickshell-bar.service` user unit, launched from Hyprland `session-start.sh` after importing the actual graphical environment and enabled for `graphical-session.target`. It uses the existing `~/.local/bin/bar` launcher with `qs --no-duplicate`; systemd restarts on failure. This starts at the **graphical login after boot**, not at system boot without Wayland.
4. **Telemetry unchanged:** retain `quickshell-system.service`, `quickshell-ssd.service`, and `quickshell-network.service` (with their existing `tensor-*-status.json` runtime paths). GPU `nvidia-smi` remains guarded by Hyprland's awake DPMS state; screencopy remains a one-shot rest frame, live only on hover.
5. **No legacy files or permanent installer copies:** retire both legacy user services, Waybar/GTK launchers, all 19 tracked Waybar-related config/scripts, and their known transient locks/log. Git retains all retired source in the history of the previous commit. Promote via an **explicit one-time command** executed from a `mktemp -d` Git clone with pinned commit, integrity and regression guards; the shell trap removes the temporary checkout automatically.

## State migration and caveats

- The GTK strip saved workspace order at `~/.local/state/waybar-workspaces/order.json`. Migrate it to `~/.local/state/quickshell/workspace-order.json` **before** removing the old state directory. The native workspace strip reads this new location; no backup files are made.
- Native Quickshell does not yet implement every GTK interaction, notably drag-to-reorder, delete confirmation and empty-workspace recovery. This cutover reflects the user's decision to make the **currently accepted functionality** the baseline, not a claim of feature parity with the retired strip. Future improvements can be incremental.
- Keep other Eww widgets and their focus daemon: they are not Waybar and are outside this decision. Also preserve Wallpaper Engine, RGB, screen standby, SSD VFS tracer, screenshots, network tooling and notification service.
- Package removal (`pacman -R waybar`) requires sudo and is **not automatic**; the Git-managed promotion removes only the old bar's user files/services. Once the production bar survives a re-login, remove the package separately if installed and safe.
- In `iragonforce/ops` (authoritative infrastructure management), retire old Waybar deployment records and point restoration to this audited Git baseline; do not allow old Ops manifests to reinstall the legacy bar.
- If live files differ from their previous Git blob SHAs, the promotion stops before modifying them. No forced overwrites or blanket `rm -rf`. This intentionally protects local uncommitted fixes.

## Acceptance evidence required on tensor

1. Run regression tests from the pinned temporary checkout; `test_tensor_quickshell_production.py` is the cutover-specific guard. Confirm clean exit and `PASS: Quickshell is the permanent graphical-session bar`.
2. Verify only one bar row at y=8; `systemctl --user is-active quickshell-bar.service` and `systemctl --user is-enabled quickshell-bar.service` both succeed, and both old services are inactive/disabled.
3. Verify CPU/RAM/SSD/network/GPU readings, tray icons/menus, workspace icons and click navigation, and the GPU DPMS standby guard. The saved workspace order must not reset during migration.
4. Log out and back in (or reboot and log in); verify the service comes back by itself and no Waybar/GTK strip process starts. Only then mark this candidate **live-verified**.

## Source of truth and rollback

- Last user-confirmed preview commit: `c49dda79916946377e25ccf5e88d82a0345edfaf`.
- Production candidate lives on `feat/quickshell-liquid-glass-preview-20261213` and is pinned by the explicit command used in the cutover.
- Git history is the sole source of retired legacy scripts and unit files. Rollback intentionally requires reintroducing those reviewed old blobs from the historical commit; no local `.bak` files exist.
- Public `iragonforce/tensor` is a reviewed snapshot, not an unattended deploy source. Host-side installation is user initiated, and authoritative Ops mappings require synchronization.

## Reconciled live session startup (2026-12-13)

The first cutover attempt stopped **before installing anything**, because the local `~/.config/hypr/scripts/session-start.sh` blob was `fff952c8837a8bc08e7f306ab3d5425846338c6b` rather than the old public baseline. This is **not discardable drift**: it includes `run_in_workspace` precise placement, Keycue's independent Quickshell overlay, and `gpu-app-restore.py --startup-admit` guarding the startup of Ghostty, Obsidian, Zen, Steam, ChatGPT, Hermes, Wallpaper Engine, Tailscale, and Bambu Studio.

Its exact original content is now retained in the published `archive/tensor-pre-quickshell-session-20261213` branch, commit `2edf479f21ad00142ea6662cc85737dbc1a1cdb3` (blob `fff952c8837a8bc08e7f306ab3d5425846338c6b`). The new production `session-start.sh` **starts from that verified live version** and changes only the Waybar-launching block to `systemctl --user start quickshell-bar.service`, plus a nonfunctional comment. The deployment preflight explicitly permits only that exact archived live SHA for this file; unexpected newer edits still stop safely. Source changes are committed in Git, not stored as extra files on the workstation.

Because the previous migration halted in the source-hash preflight, the old Waybar and standalone GTK workspace strip remained active and `quickshell-bar.service` was absent at the latest user-provided diagnostic. Host-side cutover and post-login acceptance remain pending.

## Interrupted handoff: singleton collision (2026-12-13)

The targeted on-host switch passed 10 glass and 5 production tests, installed production QML, the migrated `session-start.sh` and `quickshell-bar.service`, but stopped before retiring Waybar. The service journal said **`An instance of this configuration is already running.`** Because `~/.local/bin/bar` uses `qs --no-duplicate`, a surviving preview instance prevented the new systemd instance from owning the bar. The prior `qs kill --path` also generated a Quickshell v0.3.2 SIGSEGV during destruction of `IccScreencopyContext` (image-copy capture context), so repeating the ordinary IPC stop is not a reliable one-time handoff.

The Git-tracked `scripts/finish-quickshell-handoff.sh` is a **one-time recovery helper** for this specific partially installed state. It verifies pinned Git and installed hashes, enumerates live Quickshell registrations, matches the exact Tensor bar `shell.qml` configuration path and same-user Quickshell executable, force-terminates **only** that stale bar process to bypass the buggy C++ destructor, and waits for the registry to release it. It then enables/starts `quickshell-bar.service`; only after a long-running service PID is verified does it stop the Waybar and GTK workspace-strip processes. Keycue runs from a distinct `~/src/keycue/keycue/qml/shell.qml` and is not targeted. No permanent installer files or other desktop configuration are touched.

**Operational status:** code committed but helper has **not** yet been run on the host. The last confirmed state was Waybar still running and Quickshell's production user service disabled. Old on-disk Waybar scripts remain until separately verified cleanup. Do not claim boot/login verification without subsequent host results.
