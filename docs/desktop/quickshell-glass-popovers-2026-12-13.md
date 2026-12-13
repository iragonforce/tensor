# Tensor glass popovers — larger native panels

Status: **implementation staged on `feat/quickshell-glass-popups-20261213`; not deployed or visually accepted.**

## Request and behavior

The user wants the top-bar audio menu and every native popover larger with the same clear, reflective, prismatic glass as the production Quickshell bar, while preserving the newly stable bar and its graphical-login service. Walker redesign is paused.

| Trigger from top bar | Previous | Candidate |
| --- | --- | --- |
| Audio icon / volume | Eww `audio-menu` | Native Quickshell audio 540×520 with live volume, mute, microphone mute, output device selector (two known sinks), and explicit **Open advanced mixer** linking to the existing Eww menu |
| GPU | 305 px opaque-ish popup | 430 px optical popup |
| CPU and RAM | 470 px opaque-ish popup | 610 px optical popups |
| SSD | 546 px opaque-ish popup | 680 px optical popup |
| Network | 418 px opaque-ish popup | 540 px optical popup |
| Power | 430×150 standalone panel | 560×210 optical panel; same lock/suspend/reboot/poweroff actions |

## Implementation

- Shared `components/GlassPopupSurface.qml` uses **the same production `GlassSheen` and `ChromeEdge` shader components** as the top bar. The material is a legible dark neutral translucent panel with the same lively prismatic rim and hover animation.
- Each native popup uses Quickshell v0.3.2's `BackgroundEffect.blurRegion: Region { item: glassCard }` from `Quickshell.Wayland` to request true compositor background blur on the rounded panel (where `ext-background-effect-v1` is supported). Unlike raw GTK transparency, this is an explicit Wayland blur request.
- **Do not add `Refraction.qml` / `ScreencopyView` to all popups.** The production bar already samples the display and a previous Quickshell v0.3.2 shutdown crashed while destroying its image-copy capture context. Reusing one prismatic edge shader without allocating additional full-resolution screen captures prevents multiplied GPU load and avoids repeating that teardown risk. The result matches the bar's *edge and surface optics* but is **not full pixel-distortion parity**.
- Native audio uses existing PipeWire status via `PwObjectTracker`. `pactl` output commands are allowlisted to the two already configured sink names (Beyerdynamic speaker sink and Edifier SPDIF). The output selector preserves movement of already-playing streams to the selected output; the original Eww mixer is preserved and reachable as an explicit advanced button.
- Keep the original system-tray native menus (provided by applications), Bluetooth's `blueman-manager`, and SwayNC's notification center reachable. Those are **external application windows**, not native Quickshell popups; this branch does not pretend its QML shader can style them. They need separate integrations.
- Keep all telemetry collectors, refresh timings, user services, visual standby, keybindings, Keycue and Hyprland Lua unchanged.

## Validation and rollout

1. Run `python3 shared/tests/test_tensor_quickshell_popup_glass.py` plus existing Quickshell regression tests and QML lint if available, **before installing**.
2. Reconcile exact live preimages; reject unknown file drift. Do not overwrite locally newer files.
3. Stage changes on an isolated Git branch with a documented, commit-pinned rollback path. Do not remove current Eww or replace SwayNC/Blueman.
4. Test audio mute/volume/output transition, both device choices, right-click and wheel, advanced Eww menu, CPU/RAM/GPU/SSD/network hover, power-menu dismiss and keyboard focus; confirm popup dimensions fit on DP-5.
5. Check GPU residency, standby and crash log during opening/closing of native popups; install into graphical-login service only after manual validation.

No live host, service, or desktop session was changed through the Git connector.

## Opt-in one-shot deployment

The version-guarded script is `scripts/deploy-quickshell-glass-popovers.sh`. It accepts `--apply <exact-Git-commit>` from a pinned disposable Git clone with enough history to contain the source preimage. Before changing the running bar it checks every existing live QML blob against either the verified baseline or current staged target, and verifies new files are absent or identical. It runs existing glass/production regression suites and six dedicated popover tests.

Only after all checks pass does it stop `quickshell-bar.service` once, copy the eight reviewed component QML files, and start/verify the service. An ephemeral, trap-deleted snapshot of only those files permits automatic rollback and service restart on a failed activation; no permanent installer copy or persistent backup directory is created. The script does not edit `shell.qml`, systemd unit definitions, Quickshell shaders, user startup, Hyprland Lua, Keycue, GTK applications, or Eww definitions.

User tests to perform after successful activation: audio slider/mute/mic and Edifier/Beyerdynamic output moves, old advanced mixer button, all CPU/RAM/GPU/SSD/network panels, power menu action layout (do not actually power off when visually testing), click-away to dismiss, hover animations, and visual standby. The host was not tested at Git commit time, so do not claim runtime acceptance from static tests alone.
