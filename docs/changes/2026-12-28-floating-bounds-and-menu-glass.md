# Tensor — floating bounds and application menu glass

Implementation: `20ba1341e81a375e44789265c2c2eca3df10b2ef` (December 27, 2026). Live state and regressions rechecked December 28, 2026.

## What changed

Hyprland 0.57.2 allowed explicit resize dispatches to exceed the native floating maximum. `user/.config/hypr/hyprland.lua` combines native onscreen rules with a 250 ms Lua guard for oversized mapped, visible floats on awake, active normal workspaces. It swaps axes for rotated outputs, converts to logical dimensions, subtracts reserved space and leaves 10 px total clearance per axis. It does not enlarge smaller windows. Tiled, fullscreen, unnamed and empty-title wallpaper clients are excluded from the guard. The guard is armed once by a window event; registration during startup or config reload crashed the standalone verifier in testing. Explicit resizes can briefly overshoot before correction.

The X11 Electron test menu included asymmetric transparent shadow space. `user/overlays/hyprglass-menu.patch` opts into the existing compositor sampler via the `stillwater_menu` preset. It suppresses the rectangular native blur on eligible X11 override-redirect menus and Wayland application popups, traces the client alpha and lets the lens show through dark fills. Native glyphs and input remain client-owned. GTK 3 also gets tighter spacing in `user/.config/gtk-3.0/gtk.css`. This does not replace menus drawn directly inside app content. No continuous screen capture is used.

## Reproduction and inspection

Use the build prerequisites and compatibility checks in `2026-12-22-stillwater-lenses.md`. From a clean HyprGlass checkout at `11c0dd6a3f8ce7ecfb22471a67931244b24ce367`, with `TENSOR` pointing at the Tensor checkout, run:

```sh
git apply --check "$TENSOR/user/overlays/hyprglass-menu.patch"
git apply "$TENSOR/user/overlays/hyprglass-menu.patch"
make -j5
make test-contrast test
```

Test load, reload and unload in an isolated nested compositor before installing to a vacant `~/.local/lib/stillwater/hyprglass-1.3.0-hyprland-0.57.2-menu1.so`. The modified build reports `1.3.0-dirty` because the patch is applied over the upstream tag. Never overwrite a mapped library. Apply the tracked Lua changes separately to the live configuration and validate both with `luac -p` and `Hyprland --verify-config -c` before reloading. Inspect `hyprctl configerrors`, `hyprctl -j hyprglass status`, `hyprctl hyprglass items` while the popup is open and `hyprctl -j getoption misc:float_force_onscreen`.

## Acceptance checks

- A disposable GTK window was floated, moved DP-5 → DP-3 → DP-5, explicitly resized to 3800×2500 and moved to (5000,4000) on each stop. Size and position assertions passed after both operations: 3430×1372 landscape and 1286×2236 portrait, with 58 logical pixels reserved above each desktop.
- Nested Electron X11: comparing single menu crops with normal versus disabled refraction and reflection on a striped background gave a difference box of `[24,12,264,149)` inside a 288×185 surface. The outer padding was unchanged. A synthetic click reached the test Copy callback; the system clipboard was not tested. GTK 3 Wayland showed three 30 px rows in a 224×100 popup. Both live probes reported the menu preset.
- Nested stock → patched → stock swap passed. Live status reported matching ABI, ready shaders and active layers/popups. No configuration errors. The public overlay reproduced all four modified build sources byte for byte against the pinned base. Upstream contrast and memfd tests passed.
- `python -B -m unittest discover -s shared/tests -p 'test_tensor_stillwater*.py'` passed 33 tests and the same command with `test_tensor_quickshell*.py` passed 72. No fresh login or physical hotplug test.

## Recovery

Keep the original stock library. To revert, unload the menu build by its full path, reverse only the matching configuration edits from `20ba134` against the live Lua and GTK files, verify and reload Hyprland, then check plugin status and restart affected GTK clients as needed. The loader also falls back to the stock build if the menu library is absent. Do not replace the private configuration wholesale with the public snapshot.
