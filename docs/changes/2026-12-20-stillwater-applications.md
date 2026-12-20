# 2026-12-20 — Stillwater applications and live acceptance

Verified implementation 5da07f32dd5de07baa1729a345ee34832aab2299 on the registered Tensor desktop branch `feat/tensor-desktop-glass-20261213`. See `docs/current/stillwater-applications.md` for effective settings and `docs/plans/2026-12-20-stillwater.md` for the plan.

Replaced high-contrast black overrides in the Dolphin stylesheet, GTK3 Thunar selectors and terminal palette with shared dark, text and accent roles. Added one palette for Qt 5 and 6, plus a btop theme. Used small configuration overlays rather than sharing whole machine settings. Kept the local Ghostty font size, cursor shape and bindings. This is a targeted change, not permission to overwrite local configurations with repository snapshots.

## Checks

- Ran both Stillwater and Quickshell unittest discovery patterns in a clean Git archive: 72 tests passed. Staged diff and secret scans passed. Compared deployed application files and reverse-checked Qt and btop overlays. Both Qt application probes and Ghostty validation passed; GTK3 settings loaded. Thunar selectors were checked statically, not by opening a live Thunar window.
- Opened temporary Dolphin and Ghostty windows on an empty workspace. Sampled aggregate render values, not saved images. With a stable background, pointer movement over real bar indicators produced distinct regions consistent with the storage, system, GPU and network popup widths and the changed area fell after exit. A compositor cursor warp alone was not sufficient for this test. Restored the original workspace and closed the test window. No change to browser or Hermes application-internal themes.
- A temporary btop probe emitted expected colors. Its short quit wait expired, so the test harness terminated its own child and process inspection confirmed no test instance remained. Existing btop sessions were not restarted.
- After a normal session lock request, hyprlock appeared and later exited with the session active. The login manager locked hint alone did not verify the lock. A separate full visual standby/resume cycle restored both wallpaper layers and all three panel layers. Checked Eww ping, the original app processes, zero bar restarts, acrylic variant 8, 79 bindings and no compositor errors. No sleep policy changes.

## Limits and rollback

No logout, cable reconnect or system suspend. Native app interiors, live Thunar styling, persistence at next login and every click path are not certified. Reopen clients to pick up palette changes. For rollback check for newer edits, reverse the scoped settings overlays first and restore only corresponding pre-change application files. Do not revert the earlier capture, motion, Eww or standby changes.
