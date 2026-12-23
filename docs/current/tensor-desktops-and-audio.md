# Tensor — independent desktops and Stillwater audio

## Window policy

- Verified: Tensor briefly disables workspace sliding during fullscreen transfers and restores it after 40 ms (`user/.config/hypr/hyprland.lua:171-174,269-295`, eb3b23a). Center-strip pixel sampling on DP-3 and DP-5 found no large horizontal reversal during keyboard, double-wheel or native fullscreen entry. See `docs/changes/2026-12-21-fullscreen-motion.md` for reproduction and limits.

- Verified: Tensor keyboard Super+F and double middle-click inside an application share the floating → fullscreen → tiled → floating cycle (`user/.config/hypr/hyprland.lua:328-379`, 4a17f17). Virtual keyboard and mouse input on DP-3 and DP-5 returned the probe to its original workspace and restored its 550×420 floating size. The second click must be within 360 ms and 10 logical pixels per axis on the same window.
- Verified: On Tensor, a held wheel drag moved floating probes on both displays. Test clients using the Ghostty and Chatgpt classes ignored both wheel gestures but accepted Super+F (`hyprland.lua:351-379`, 4a17f17). Separate local single-click actions are outside this binding.

- Verified: On Tensor, `user/.config/hypr/hyprland.lua:242` at a88e968 routes Super+Space, F4 and XF86Search to DP-5. From DP-3, Super+Space mapped Walker on DP-5 and selecting Thunar created a floating DP-5 client. Existing singleton windows and application-owned placement were not tested.
- Verified: Tensor Super+Tab and Super+Shift+Tab cycle existing positive numeric workspace IDs on the pointer output. `user/.config/hypr/hyprland.lua:538-557` at a412d34 skips missing IDs before comparing. Live forward and reverse input tests covered both outputs with the Alt/Win swap enabled and a nonnumeric workspace present.
- Verified: Tensor Super+1–9 selects and Shift moves the focused window with follow on the pointer display. DP-5 slots 1–9 map to IDs 1–9 and DP-3 slots 1–9 to 10–18. `user/.config/hypr/hyprland.lua:518-535,839-849` at a412d34 and live client/monitor readback verified slot 8 to 7 on both displays.
- Verified: True fullscreen (state 2) is isolated by `hyprland.lua:268`. Native fullscreen can return to its original desktop. The explicit mode cycle below exits to tiled instead. Super+Shift+F maximized in place (state 1). This is compositor policy, not a claim of exclusive GPU ownership. The return map lives only in the current Lua configuration instance.
- Verified: The Tensor desktop float list (`hyprland.lua:808`) excludes ordinary Ghostty. A real Ghostty opened tiled and Thunar floated. Super+Alt+V toggles floating; Super+left drag moves, Super+right drag resizes. The startup script still owns initial workspace placement.
- Verified: Tensor `user/.config/quickshell/tensor/shell.qml:162` and `components/WorkspaceStrip.qml:96-110,296,351` at a412d34 use local desktop numbers for hover and empty labels. The plus control tries local slots before overflow IDs starting at 19. The workspace icon regressions check bare app icons; layer readback showed strips on both outputs and the main controls on DP-5.

## Tray and telemetry

- Verified: Tensor excludes `steam_app_431960` from workspace app badges but keeps other Steam games and the workspace itself (`user/.config/quickshell/tensor/components/WorkspaceApps.js:36`, e1c91bf; Node identity regression). `TrayIndicator.qml:34-63` provides a separate Wallpaper Engine shortcut to the existing picker. Live tray hover text was verified with region OCR; this is a launcher, not a StatusNotifier service.
- Verified: Tensor CPU, RAM and GPU readings use four-pixel row spacing and fixed-width value slots in `SystemIndicator.qml` and `GpuIndicator.qml`. Isolated QML label readback and `shared/tests/test_tensor_stillwater_roles.py` checked `Stillwater.js:85` display bands: amber/red at 80/95% utilization, 80/90 °C CPU and 75/85 °C GPU. These apply to rounded values and are not thermal control limits.

- Verified: Tensor uses right-aligned trailing values and optical padding in `SystemIndicator.qml:28-81`, `GpuIndicator.qml:19-66` and `NetworkIndicator.qml:24-25` at c251fc3. Repeated DP-5 pixel samples measured 18 px between each consecutive RAM, CPU, GPU and globe group. Isolated QML probes at 5, 35 and 100 showed no label truncation. `user/.config/quickshell/tensor/components/NetworkIndicator.qml:261-281` aligns the online md-web glyph with both rate rows. Live bar pixel bounds and installed font glyph checks confirmed the meridian icon at fc70925.

## Volume overlay

- Verified: Tensor’s Hyprland audio bindings and Quickshell audio wheel explicitly pass `--monitor DP-5` to SwayOSD (`user/.config/hypr/hyprland.lua:692-761`, `user/.config/quickshell/tensor/components/AudioIndicator.qml:133-135`, fc70925). With DP-3 focused, a volume key produced one DP-5 layer; the panel wheel also produced only a DP-5 layer. The shared GTK4 style is `user/.config/swayosd/style.css`; this is per-invocation routing, not a server-wide monitor restriction.

## Audio

- Verified: `user/.config/quickshell/tensor/scripts/stillwater-audio.py:164` changes device PCM format, not the graph clock. On Tensor the active Beyerdynamic path is the USB Speaker node, not the disabled Headphones node. A 24-bit/96 kHz request produced ALSA S24_3LE at 96000 and restoring 32-bit/192 kHz produced S32_LE at 192000. The Edifier SPDIF USB path advertised S16_LE only in ALSA stream descriptors.
- Verified: Tensor WirePlumber can leave a sink suspended and ALSA hw_params closed after a restart. The helper opens a short silent stream before checking negotiated formats. Applying PCM briefly interrupts user audio; the base configuration remains separate from the generated override. See `user/.local/share/man/man1/stillwater-audio.1`.
- Verified: Tensor’s Quickshell panel switched between wired and connected AirPods playback. Profile changes in `stillwater-audio.py:206` were checked against the live BlueZ sink codec for AAC, SBC-XQ, SBC, mSBC and CVSD. The last two are headset profiles. The helper lists available choices for one matching connected card, without storing its address. Profile negotiation does not establish acoustic fidelity or microphone quality.

## Audio menu and reconnect

- Verified: Tensor `user/.config/quickshell/tensor/components/AudioIndicator.qml:54-79` at a412d34 opens audio after intentional hover or click and no longer closes it on pointer departure. Live panel switching, move-away and outside-click checks confirmed dismissal through `shell.qml:23-41`.
- Verified: Tensor’s explicit `select airpods` requests BlueZ Device1.Connect when no supported sink exists. It requires one unblocked paired device matching the supported model and waits for a playback sink before routing. A live disconnected-tile click exercised connecting and retry without changing output or input. `shared/tests/test_tensor_stillwater_desktops.py` covers ambiguous, blocked, absent and already routed cases. See `user/.config/quickshell/tensor/scripts/stillwater-audio.py:61-110` at 50029e7. A successful disconnected-to-connected transition has not been verified on hardware.
