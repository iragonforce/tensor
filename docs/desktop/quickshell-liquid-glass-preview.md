# Tensor native liquid-glass pilot (2026-12-13)

**Status:** source committed only on `feat/quickshell-liquid-glass-preview-20261213`; **NOT installed, QML-runtime tested, or visually accepted on Tensor**. The earlier Task 1 (28 px icon normalization) remains a separate prerequisite and must be completed/verified first.

## Provenance and implementation

Ported from [sudarshanmg/liquid-glass](https://github.com/sudarshanmg/liquid-glass) at upstream commit `e1dffd379e99055cc56e6213b2377b1de70932b6` (MIT license). The original `chromeedge.frag` and `refract.frag` GLSL sources and their precompiled `.qsb` shaders are preserved verbatim in `user/.config/quickshell/tensor/components/glass/`. The original license is copied there in `LICENSE-upstream.txt` and the two QML wrappers are attributed to the author.

The upstream effects are **real Qt Quick ShaderEffect rendering**:
- `ChromeEdge.qml`: same prism/conic rim shader as upstream; tracks pointer hover and press through nonblocking handlers attached to the parent. No app window edge-light daemon or global cursor stream.
- `Refraction.qml`: same rounded-rectangle refraction shader, full-screen native `ScreencopyView` source, **rim-only** sampling outside the pill to avoid self-feedback, and RGB chromatic separation.
- `LeftPill.qml`, `WorkspaceStrip.qml`, and `Clock.qml`: initial preview surfaces using both components. Other indicators/popovers are deliberately untouched until these three pass visual/performance acceptance.
- `shell.qml`: passes DP-5 screen geometry into the shader so sample coordinates align with the glass. Right panel width is dynamic, so the clock's origin is recomputed based on the panel width.

## Tensor-specific differences from upstream

1. Tensor uses Steam Wallpaper Engine, **not awww**. Do not use upstream `Wallpaper.pathFor` or wallpaper-fed always-on refraction. This pilot uses live screen-based rim refraction only.
2. **Never run the screen capture continuously.** The native `ScreencopyView` is enabled only while the pointer hovers the corresponding visible surface; `captureSource` is null and `live` false otherwise. The edge shader is lightweight and stays on at low opacity at rest.
3. Original bar text/icon metric collectors and popovers remain unchanged. Do not add GPU polling, `nvidia-smi`, screen capture daemons, global event streams, or new services.
4. Waybar, GTK workspace strip, Eww, session autostart, services, GPU standby and RGB systems remain untouched. This branch changes **only** preview Quickshell sources/tests/documents.
5. Preview positions: top 69 px on `DP-5` only. Left pill window origin 8 px, center workspace shell centered on screen, right clock shell aligned to screen right minus dynamic panel width and 8 px margin. Visually verify coordinates at 3440×1440 and when right-side text width changes.
6. Upstream binary `.qsb` shaders have exact Git hashes (see tests), but still need **Qt 6.12.1 runtime compatibility validation** on Tensor. If Qt logs shader parsing/RHI errors, recompile the **committed GLSL sources** with Tensor's matching `qsb` in a separate verified commit; do not silently patch binaries.

## Deployment order and acceptance

1. Run the prior **28 px icon normalizer Task 1** installer (its pinned original-branch hashes must not be replaced), then verify `capture bar` and workspace icon visuals.
2. Separately stage the glass branch under the same exact repository directory layout in `mktemp -d`. Before each install, compare live `git hash-object` values with the known 28 px baseline / current Git blobs, and check all fetched blobs against pinned Git hashes.
3. Run `python3 shared/tests/test_tensor_quickshell_workspace_apps.py`, `python3 shared/tests/test_tensor_quickshell_icon_normalizer.py`, `python3 shared/tests/test_tensor_quickshell_liquid_glass.py` from the staged checkout. Do not skip the Node.js app-identity tests.
4. Stop **only** the preview with `qs kill --path "$HOME/.config/quickshell/tensor"`. Install only the listed preview component files and shaders. Do not modify Waybar, GTK, service, autostart, Hyprland or user cache outside the normalizer's intended cache.
5. Restart with **`capture bar`**, save its warnings, and screenshot left/center/right pills against busy/high-contrast windows and wallpapers. Check refracted edge bending, chromatic prism, text legibility, pointer tracking, lack of pointer-event interception, workspace navigation, and no capture when the pointer leaves. Check power menu, workspace 1/3/4/5 app icons, and resource/VRAM/standby effects.
6. If any error appears, stop the preview and restore the **previous Git blobs** only; never create `.bak` or timestamped copies.

**No automatic installation or systemd/autostart changes have been performed.** This is a separate preview experiment, not permission for production cutover.

## Follow-up: V2 visible glass correction (2026-12-13)

The first preview **loaded without a QML error but user reported that it looked unchanged.** This was a substantive visual defect: the initial port kept the original 20% pale-gray Rectangle backing, a faint resting edge intensity of 0.28, and only enabled background captures on hover. A faithful interpretation of the upstream dock must make glass detectable at rest.

V2 adjusts only the three opt-in glass preview surfaces and their shared glass components. Each surface now has a mostly transparent neutral body (`#130D151E`), a subtle `GlassSheen`, and a more visible upstream chrome rim (rest 0.82, hover 1.0, echo 0.28). The actual original GLSL and compiled QSB binary assets are **unchanged**.

The refraction now requests a **single still screencopy frame when Hyprland confirms DP-5 `dpmsStatus === true`**. The previous frame is used at rest (which can go stale if windows/wallpaper move); on hover it switches to native live screencopy. At DPMS OFF (or when DPMS information is unknown), the capture source is null and capture stops. No polling timer, screen-recording daemon, or additional GPU sensor query is added. This is specifically a bounded trade-off for visual standby, not a claim of live refraction at rest.

Added diagnostic logs: `tensor.glass: ... refraction component initialized`, `display awake; capture enabled`, and `screen frame ready W x H`. The prior `battery-100` icon warning and CRLF desktop-entry parser warnings are **unrelated** to the glass render path. If these diagnostic lines are absent after installation, verify the installed Git blob hashes; if the frame-ready message is absent, check Hyprland DPMS status and the Wayland screencopy protocol. Do not change GPU standby services to work around a capture failure.

**Still required:** running the staged tests on Tensor, validating that `ScreencopyView.captureFrame()` works with Tensor's Quickshell 0.3.2/Qt 6.12.1 build, checking noninterference with hover/clicks and comparing screenshots at rest and hover. V2 has not been installed or visually verified by the assistant.

## V3: unified right-hand glass + telemetry inspection (2026-12-13)

The user compared Waybar/GTK (upper screenshot row) with Quickshell (lower row). Only left, workspace and clock surfaces had received the V2 glass treatment. The remaining right-side widgets were separated into legacy gray pills, and CPU/RAM/SSD/GPU/network showed missing values despite the legacy Waybar reporting live readings.

**Visual fix:** The entire right-side 42px readout bar is now **one** clear-glass rectangular surface with a single refraction source, sheen and interactive prism edge. The original tray, Bluetooth, audio, SSD, memory, CPU, GPU, network and clock components are nested as transparent readouts with 3px gaps. Individual click targets, tray menus, data bindings and popovers remain unchanged. The Clock's nested capture is disabled in this mode. This is intentionally more faithful to the original Waybar's one-container layout than adding a separate screencopy to each tiny pill, and keeps GPU/VRAM overhead bounded.

**Functional diagnosis required before a telemetry fix:** Three independent systemd user collectors provide atomic JSON files under `$XDG_RUNTIME_DIR`: `quickshell-system.service` writes `tensor-system-status.json` (CPU/RAM/GPU); `quickshell-network.service` writes `tensor-network-status.json`; and `quickshell-ssd.service` writes `tensor-ssd-status.json`. The Quickshell indicators subscribe to these through `FileView`; they do **not** start them. Missing values across all three suggest stopped or stale collectors, an incorrect runtime directory, or a shared QML FileView-loading problem. Use `scripts/diagnose-quickshell-monitors.sh` (read-only) to distinguish. No collector or systemd service was changed, started or enabled as part of this preview commit.

**Still unverified:** live QML/Qt 6.12 execution on Tensor, whether glass refraction texture samples update correctly, hover/click semantics with the one-container overlay, screenshot quality, monitor data freshness, and standby. The working 28px icon pipeline and legacy bars remain untouched. Install only through a pinned Git-blob staging workflow after comparing live files and running tests.

## Unit renaming (2026-12-13)

The three **per-user** Quickshell collectors are now named `quickshell-system.service`, `quickshell-ssd.service`, and `quickshell-network.service`. They run in the `iragonforce` user manager on whichever host runs `systemctl --user`; these files are installed on `tensor`. The old `tensor-*-monitor.service` names were redundant. The collector executables and existing JSON snapshot paths `tensor-system-status.json`, `tensor-ssd-status.json`, and `tensor-network-status.json` remain **unchanged**, so data-consumer QML and the GPU standby logic are unaffected. Existing active services must be safely migrated on-host; a Git commit does not automatically rename live systemd units.

## Tray icon visibility regression (2026-12-13)

Waybar showed many status-notifier icons but the Quickshell preview displayed none. In `TrayIndicator.qml`, the visibility expression was `SystemTray.items.count > 0`. Quickshell's official ObjectModel API documents `values` as the reactive list, not `count`. Changed the guard to `SystemTray.items.values.length > 0`, leaving the QML `Repeater`, existing real icons, click actions, native tray menus, and Waybar's existing D-Bus watcher untouched. If icons are still missing, inspect the running `org.kde.StatusNotifierWatcher` host and Quickshell's SNI logs; do not restart Waybar or install an alternate watcher blindly.

Next deployment must use pinned Git blob staging, run workspace app, icon normalizer and liquid glass regression suites, verify no local drift and stop only the Quickshell preview. A temporary installer must delete itself only after a fully successful installation; installed runtime scripts are permanent components and are not self-deleting.

## V4: compact embedded right-hand readouts (2026-12-13)

After the reactive tray model was fixed, the user's screenshot showed the lower Quickshell preview was wider and its status modules had excessive gaps compared with Waybar above. The cause is legacy `implicitWidth` padding retained inside eight components despite `glassEmbedded: true`; the right-side Row also added 3px between each. Set the embedded padding to 8px (tray), 14px (Bluetooth/audio/SSD/system/GPU), 10px (network), 18px (clock), while retaining the original widths outside the unified capsule. Reduce internal row spacing 3px -> 2px. Do not modify indicator values, tray icons or click actions, popovers, GPU/CPU/RAM services, or standby. On-host screenshot acceptance is pending.

## Git-only warning remediation (2026-12-13)

The user requested **no downloadable installer files**. Keep deployment helpers in Git and execute them from a temporary exact-commit checkout under `mktemp -d`; shell `trap` removes the checkout automatically. User runs the command explicitly; the public snapshot is never auto-deployed. The Git source and tests are the version history.

**Wayland screencopy:** `Refraction.qml` had two `captureFrame()` calls before the recording context existed. Quickshell 0.3.2 automatically requests an initial frame on capture-source assignment; removing the eager calls should remove `Cannot capture frame, as no recording context is ready` without changing DPMS standby gating, hover-live capture or `hasContent`.

**Icon:** a single `battery-100` icon request is missing from the active Qt icon theme; the tray now substitutes a bundled `assets/battery-100.svg` for the exact `image://icon/battery-100` reference, leaving every other icon unchanged. If the warning remains, identify a different icon consumer rather than silencing warnings.

**Desktop-entry warning:** `[Desktop Entry]\\r` indicates a CRLF-terminated header, but the QML warning does not include the offending path. The added Git-tracked `scripts/diagnose-desktop-crlf.py` scans standard user/system application directories **read-only** and reports their ownership. No external .desktop files are changed until the exact source is confirmed; system/package-managed files must not be mass-edited.

**Deploy helper:** `user/.config/quickshell/tensor/scripts/apply-warning-fixes.sh` executes from a temporary Git checkout, refuses unpinned/mismatched live sources, tests the worktree and installs only two QML files and the SVG. Waybar, GTK strip, system services, autostart and GPU lifecycles are untouched. This source-only update has **not** been installed or visually verified on the user's workstation.

## User-owned desktop-entry CRLF repair (2026-12-13)

Quickshell emits `Encountered invalid line in desktop entry (no =) "[Desktop Entry]\\r"` when an application launcher has a CRLF header. The prior diagnostic `scripts/diagnose-desktop-crlf.py` now supports `--fix-user`: it preserves its read-only default, scans standard XDG app roots, rewrites CRLF into LF **only in regular, singly-linked files owned by the current user inside `~/.local/share/applications` or `~/.config/autostart`**, and reports system/Flatpak/Snap-owned candidates without changing them. Writes are atomic with original permission mode retained; temporary file is removed, no backups are left. The real live candidate paths must be discovered on Tensor and are not yet confirmed. The tool must be run from a throwaway exact-commit Git checkout, and the checkout removed after success. If any system-managed launcher causes the remaining warning, do not modify it blindly; identify the owning package or update the Quickshell parser instead.
