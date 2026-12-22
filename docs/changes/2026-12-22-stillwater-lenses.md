# 2026-12-22 — Stillwater compositor lenses on Tensor

Implementation `e533cc15f82792fe17beeabea0c30f0b745e64d8` on `feat/tensor-desktop-glass-20261213`. The previous painted rim did not itself reflect the scene. This change samples it in the compositor, without a continuous Quickshell screencopy or a replacement notification daemon.

## Material and scope

`user/.config/hypr/hyprland.lua:145-189` selects three profiles: narrow, strongly reflecting capsules; deeper cards; and larger sheets. HyprGlass manages blur only for matched surfaces. Background resampling is damage-driven with a 30 Hz layer limit, not a forced desktop redraw. Bar and Walker geometry are explicit; variable silhouettes use alpha contours. Power has a separate namespace. The opt-in window rules are for non-fullscreen Ghostty, Zen, Thunar and Dolphin, not arbitrary games, lock screens or opaque app interiors.

The QML roles, GTK and Eww fills leave more scene detail visible. SwayNC renders independent cards separated by transparent gaps. Quickshell's original compiled shaders are unchanged; the QML overlay adds a local moving rim glint, and popovers combine scale and opacity. Native acrylic remains configured underneath. The tracked and deployed Lua files received the same scoped change without replacing live-only integrations.

## Rebuild and inspect

Build as an ordinary user with Git, Make, a C++23 compiler, pkg-config, Wayland development tools including wayland-scanner, pixman, libdrm and headers matching the running Hyprland. The binary is local, not vendored. For this build only (Hyprland 0.57.2, `11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947`):

```sh
set -eu
git clone --branch v1.3.0 --depth=1 https://github.com/hyprnux/hyprglass.git hyprglass-build
cd hyprglass-build
test "$(git rev-parse HEAD)" = 11c0dd6a3f8ce7ecfb22471a67931244b24ce367
test "$(pkg-config --modversion hyprland)" = 0.57.2
test "$(hyprctl -j version | jq -r .commit)" = 11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947
make -j5
```

Test `hyprctl plugin load` and `hyprctl plugin unload` with the built library in a disposable nested compositor first, targeting its own IPC instance. Use a short private runtime path to fit Unix socket names. After that check, install to a vacant path with `install -Dm755 hyprglass.so ~/.local/lib/stillwater/hyprglass-1.3.0-hyprland-0.57.2.so`. Never overwrite a mapped library in place or skip compatibility checks. Reload on the intended session, inspect `hyprctl configerrors`, `hyprctl -j hyprglass status`, `hyprctl hyprglass stats`, `hyprctl -j clients` and `hyprctl -j layers`. Revalidate the build before compositor or ABI upgrades.

## Checks and limits

- Nested Hyprland: loaded and unloaded the build, tested config reload and native fallback. A 540×232 Quickshell test card over a grid was captured with refraction and reflection independently toggled at two grid positions. On the initial grid the top rim mean absolute RGB change was 12.78/255 for refraction and 5.39/255 for reflection. After a 19 px shift the respective changes were 2.53 and 4.20. The interior comparison strip was unchanged in both tests. These are test-card measurements, not a rating of the desktop.
- Live: matching version, shaders ready, layer/popup support active and window draws reported. Both outputs retained their bars and wallpaper layers. Audio menu text was detected locally; power mapped and dismissed via Escape. The OSD mapped only on DP-5. Walker opened as a card and dismissed. Eww reload and ping succeeded. Native Lua and deployed Lua passed `luac -p` and `Hyprland --verify-config`; GTK4 parsed all three affected styles. The Stillwater and Quickshell unittest suites passed (24 + 67). Git checks and Gitleaks passed for the implementation.
- SwayNC: measured distinct bands over a controlled backdrop, no change outside the visible panel, and checked silent transient notification and center dismissal without clearing history or switching DND. A smaller `layer-shell-cover-screen: false` layer saved work but lost outside-click dismissal; restored the original config and verified dismissal. Full-output masks can cost more while the center is open.
- Short GPU samples were not workload-matched, so they cannot isolate plugin overhead. No fresh graphical login, physical hotplug, sustained gaming/frame-pacing test, or visual acceptance is claimed.

## Recovery

For a fast fallback, move the versioned library out of the configured path to a vacant disabled name and run `hyprctl reload`. Check `hyprctl -j plugin list`, `hyprctl configerrors` and the bar. If a bad plugin prevents login, move it aside from a console or SSH before starting Hyprland. For a full visual rollback compare against `7bce783f0dc831217615a85a441f6630849e183a`, reverse only the implementation changes and preserve local Lua differences. Reload SwayNC CSS with `swaync-client -rs`, Eww with `eww reload`, reopen Walker and refresh SwayOSD through the existing awake-state GPU admission path. Do not replace the entire live configuration with the repository copy.
