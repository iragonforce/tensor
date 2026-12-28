# Tensor — Stillwater desktop

- Verified: On Tensor, Walker uses a centered card-sized Wayland layer for the lens (acrylic fallback). With Walker open, `hyprctl -j layers` showed a card rather than an output-sized surface after clearing all four shell anchors. A filtered Wayland client trace confirmed blur-region requests both before and after this change. See `user/overlays/walker-card.patch` and `user/.config/walker/themes/expanded/style.css` at 6b48e01. Escape closes it; outside clicks may pass through.
- Verified: Tensor Hyprland 0.57.2 reports acrylic as variant 8. `hyprctl -j descriptions` after reload confirmed refraction 24, bulb 48, clarity 0.82 and aberration 0.025 from `user/.config/hypr/hyprland.lua:141-143` at 6b48e01. These remain global fallback settings; HyprGlass takes over its selected surfaces.
- Verified: Tensor’s three bar panels use the tensor-glass-bar namespace instead of active screen capture. Inspect `user/.config/quickshell/tensor/shell.qml:19,84,118` and the component changes at 3c6e942. Both outputs reported DPMS off and back on with unchanged bar PID and zero service restarts in a display-only test. This is not a system suspend or hotplug guarantee.
- Verified: Tensor Qt 5 and 6 Wayland QApplication probes started through Hyprland reported Fusion and JetBrains Mono NL 10 after native QSettings font serialization. See `user/overlays/qt-fonts.patch`, `user/overlays/qt6ct-fusion.patch` and `user/.config/hypr/hyprland.lua:71-72` at 9b124c5. Check the actual application font, not the readable substring inside a serialized variant.

## Compositor lenses

- Verified: Tensor’s base HyprGlass 1.3.0 build uses `hyprnux/hyprglass` at 11c0dd6a3f8ce7ecfb22471a67931244b24ce367 against Hyprland 0.57.2. `hyprctl -j hyprglass status` returned a matching version and ready shaders with the layer, popup and window paths active. See `user/.config/hypr/hyprland.lua:145-189` at e533cc1 and `docs/changes/2026-12-22-stillwater-lenses.md` for reproduction and recovery.
- Verified: Tensor uses three base lens presets for capsules, cards and larger surfaces. Windows are opt-in, with the non-fullscreen matching rule in `user/.config/hypr/hyprland.lua:170-187` at e533cc1. `hyprctl -j clients` showed the enable and sheet tags on Ghostty and Zen, not on unlisted applications. Window tags do not make opaque application content translucent.
- Verified: On Tensor the no-library path in `user/.config/hypr/hyprland.lua:145-154` at e533cc1 passed `Hyprland --verify-config` before installation. In a nested session switching back to native-only configuration removed the plugin from `hyprctl -j plugin list`. Never bypass plugin ABI checks.
- Verified: Tensor’s HyprGlass capsule, card and sheet use blur strengths 0.36, 0.53 and 0.77 respectively (`user/.config/hypr/hyprland.lua:170-172` at 50029e7). The Lua diff changed only those strengths, not lens geometry, refraction or reflection. The deployed file matched the separately patched live candidate; after reload `hyprctl -j hyprglass status` reported ready shaders and matching version.

## Floating windows and application menus

- Verified: On Tensor, an explicit 3800×2500 resize and off-screen move of a disposable floating client settled within DP-5 at 3430×1372 and rotated, scaled DP-3 at 1286×2236 logical pixels. The client returned to DP-5 within its bounds. See `user/.config/hypr/hyprland.lua:259-302` at `20ba134` and the size and placement checks in `docs/changes/2026-12-28-floating-bounds-and-menu-glass.md`.
- Verified: Tensor loads a local overlay on HyprGlass v1.3.0 for application menus. `hyprctl hyprglass items` showed `stillwater_menu` for Electron X11 and GTK 3 Wayland probes; `hyprctl -j hyprglass status` reported a match and ready shaders. See `user/overlays/hyprglass-menu.patch` and `user/.config/hypr/hyprland.lua:145-178` at `20ba134`.
- Verified: Tensor’s isolated Electron test showed optical differences only inside the visible panel, not the asymmetric outer shadow. A simulated pointer click invoked the disposable Copy handler. See the bounded comparison in `docs/changes/2026-12-28-floating-bounds-and-menu-glass.md`.

## X11 popup dismissal

- Verified: Tensor Hyprland 0.57.2 no longer showed the transient shadow rectangle in the isolated Electron dismissal test after `user/.config/hypr/hyprland.lua:917-921` at `3d21a51` disabled animation for unpinned, anonymous, non-fullscreen X11 floats. A bounded post-Escape crop matched the settled background. See `docs/changes/2026-12-28-menu-exit-calendar-dolphin.md`.
