# Tensor — refresh Dolphin’s warm palette and increase transparency

Implementation: `b810fcccaeceaadf1b37c9edaf7eaf952748cf3e`. Previous snapshot: `2100fadbee3c082e1c2ffc1712f8a1adafc781e0`. This narrows the hot-reload conclusion in `2026-12-28-menu-exit-calendar-dolphin.md`.

## Two-folder reproduction

On Tensor, use an isolated Wayland compositor and session bus with Dolphin 26.12.0, Breeze, qt6ct and two test folders containing 35 directories each. Set Details view. Start with FullBlack and the pre-`3d21a51` stylesheet, set `[UiSettings] ColorScheme=StillwaterDolphin`, then apply the `3d21a51` QSS through the main window's QWidget interface. Verify its exact readback and open the second folder through `org.kde.dolphin.MainWindow.openDirectories` in the same process. Compare with a new process launched with the scheme and stylesheet already installed.

In a 240×460 file-list crop, the hot-updated first view had one dominant color on all 460 scanlines. The new view in that process split 231 blue / 229 near-black. After relaunch, both folders had one blue fill on all 460 scanlines. Changing the backdrop from dark gray to light blue shifted the dominant composited fill from RGB (21,27,34) to (27,43,57) without banding. This distinguishes the process refresh from the separate opacity change; it does not establish a Qt internals bug.

## Deployment and checks

Preserve active work before a process refresh. Hiding and recalling a warm window does not restart the application. For an idle warm instance, quit normally, allow warm startup to recreate it, and check the new process, Details mode and rendered fills. A bounded window-only check confirmed the new uniform `#121821` client fill. No continuous capture or new startup job is needed.

Only the Dolphin rule in `user/.config/hypr/hyprland.lua:924-926` and its test changed. Non-fullscreen opacity went from 0.85 to 0.80; the sheet preset and other apps are unchanged. Both Lua variants passed `luac -p` and `Hyprland --verify-config`. After reload `hyprctl configerrors` was empty, the glass shaders were ready, and `getprop` returned 0.8. Python unittest discovery under `shared/tests` passed 36 Stillwater and 72 Quickshell tests.

To undo the extra transparency, restore only the two Dolphin opacity values to 0.85 and the corresponding test expectation, verify Lua and reload Hyprland. Keep the matching scheme and QSS for uniform rows.
