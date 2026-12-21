# Tensor — independent desktops and Stillwater audio

## Window policy

- Verified: On Tensor, `user/.config/hypr/hyprland.lua:242` at a88e968 routes Super+Space, F4 and XF86Search to DP-5. From DP-3, Super+Space mapped Walker on DP-5 and selecting Thunar created a floating DP-5 client. Existing singleton windows and application-owned placement were not tested.
- Verified: Tensor cycles existing normal workspaces under the pointer with Super+Tab and Super+Shift+Tab (`hyprland.lua:426`). Live tests on each monitor left the other output unchanged. The configured Alt/Win swap matters for physical input tests.
- Verified: True fullscreen (state 2) is isolated by `hyprland.lua:265`. Native requests and Super+F preserved fullscreen across a desktop round trip on each output and restored a probe’s previous floating size on exit. Super+Shift+F maximized in place (state 1). This is compositor policy, not a claim of exclusive GPU ownership. The return map lives only in the current Lua configuration instance.
- Verified: The Tensor desktop float list (`hyprland.lua:740`) excludes ordinary Ghostty. A real Ghostty opened tiled and Thunar floated. Super+Alt+V toggles floating; Super+left drag moves, Super+right drag resizes. The startup script still owns initial workspace placement.
- Verified: The central app strip in `user/.config/quickshell/tensor/shell.qml:142` follows each display. On Tensor, layer inspection found three DP-5 capsules and a DP-3 workspace capsule; the portrait plus button created a local desktop and Super+Tab returned to 10. Main telemetry remains on DP-5. Workspace labels and audio summary were checked by display-region text recognition.

## Audio

- Verified: `user/.config/quickshell/tensor/scripts/stillwater-audio.py:124` changes device PCM format, not the graph clock. On Tensor the active Beyerdynamic path is the USB Speaker node, not the disabled Headphones node. A 24-bit/96 kHz request produced ALSA S24_3LE at 96000 and restoring 32-bit/192 kHz produced S32_LE at 192000. The Edifier SPDIF USB path advertised S16_LE only in ALSA stream descriptors.
- Verified: Tensor WirePlumber can leave a sink suspended and ALSA hw_params closed after a restart. The helper opens a short silent stream before checking negotiated formats. Applying PCM briefly interrupts user audio; the base configuration remains separate from the generated override. See `user/.local/share/man/man1/stillwater-audio.1`.
- Verified: Tensor’s Quickshell panel switched between wired and connected AirPods playback. Profile changes in `stillwater-audio.py:166` were checked against the live BlueZ sink codec for AAC, SBC-XQ, SBC, mSBC and CVSD. The last two are headset profiles. The helper lists available choices for one matching connected card, without storing its address. Profile negotiation does not establish acoustic fidelity or microphone quality.
