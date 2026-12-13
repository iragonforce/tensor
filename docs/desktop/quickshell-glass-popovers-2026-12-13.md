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
- **Actual shader refraction is required**, not merely ChromeEdge + alpha tint. Phase two places the already-licensed and already-tested `Refraction.qml` behind every native popup, with a DPMS-gated, screen-local, active-only ScreencopyView and the repo's exact `refract.frag.qsb` rim shader. While the popup is visible, refraction updates just as upstream `source: "screen"` does. Quickshell requests compositor blur separately for the interior. Full-screen source sampling costs GPU memory and can expose the previous Quickshell v0.3.2 capture teardown bug, so start with an **independent foreground preview**, not a live bar restart.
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

## 2026-12-13 — Corrective optical implementation

The user confirmed the first implementation was **transparent, not actual glass**. This is expected from the original `GlassPopupSurface.qml`: it rendered ChromeEdge + GlassSheen and asked Hyprland to blur, but had no `Refraction` component. The prior claim that it fully matched the upstream glass material was incorrect.

This second branch reuses the exact production bar's MIT-licensed `Refraction.qml` and compiled `refract.frag.qsb`, and supplies per-popup display and position. The shader's `rimOnly: 1` mode samples outside the panel to avoid capturing its own content in a feedback loop. True blurred background **across the center** remains a distinct Hyprland compositor capability and is not created by this shader. `BackgroundEffect.blurRegion` still requests the compositor blur; verify `decoration:blur:enabled`, `render:ext_background_effect_enabled`, protocol availability and popup support using the read-only preview runner.

### Visual proof before the next production restart

Use the opt-in `experiments/popup-refraction-preview/run.sh` from an ephemeral checkout. It launches **a completely separate Quickshell process** on DP-5 with a native popup using exactly the staged glass component. A small GLASS trigger toggles the demo. It makes no changes to PipeWire, Eww, bar, systemd, Hyprland Lua or persistent configuration. The terminal prints renderer output, capture readiness and screen coordinates, so we can distinguish absent screen sampling from disabled compositor blur. Close with Ctrl+C.

The live bar's last-confirmed functional state must remain intact until the demo demonstrates **both** an optical rim and a blurred backing over the user's actual desktop. If only the rim appears, fix/compositor-blur strategy first; do not install transparent-but-labelled-glass panels again. Optical live capture stops when popup is hidden or DPMS is off.
