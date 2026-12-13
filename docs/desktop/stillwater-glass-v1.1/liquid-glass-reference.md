# Stillwater v1.1 — “Apple-like, not Apple” reference architecture

Source: [sudarshanmg/liquid-glass](https://github.com/sudarshanmg/liquid-glass) at pinned upstream commit [`e1dffd3`](https://github.com/sudarshanmg/liquid-glass/tree/e1dffd379e99055cc56e6213b2377b1de70932b6), reviewed 2026-12-13. This is a **technical inspiration and licensed code reference**, not a request to copy its brand, animations verbatim, wallpaper, fonts, keyboard bindings, or install procedure.

## Design invariants

- Stillwater is **dark-only**. Preserve the requested concept controls: **clarity 40/100, refraction 100/100, reflection 100/100, perceived blur 1px**. These are normalized *design-intent* targets and require calibration against QML GLSL and Hyprland; they are not literal reusable shader numbers.
- Glass should look like a thick, nearly clear dark lens with **edge-local optical displacement**, prismatic reflection, minimal central frosting and visible boundaries on both black and white backgrounds.
- One consistent light direction across system surfaces; hover and focus cause restrained moving speculars. Use a shared token package, not one-off CSS values.
- Preserve behavior: live Quickshell metrics, GPU lifecycle, Keycue workspace indicators, Walker shell commands, SwayNC notifications, existing Hyprland Lua keybinds and hypridle/lock behavior.
- Preserve **DP-5 ultrawide 3440×1440 @ ~160 Hz** and **DP-3 portrait 3840×2160 @ 60 Hz**; test fractional scaling and cross-GPU compositing.
- User wants an independent design, not the upstream project's 'Not Apple' lettering, exact layout or copyrighted wallpaper imagery.

## What the upstream *actually* implements

| Optical / motion technique | Source evidence | Adaptation decision |
|---|---|---|
| Prismatic edge on controls | `quickshell/components/chromeedge.frag`, `ChromeEdge.qml` | **Adopt** GLSL/QML approach under MIT attribution; begin isolated preview. |
| Prismatic edge on real application windows | `quickshell/effects/EdgeLight.qml` | **Later:** overlay geometry and pointer tracking, profile with fullscreen, multi-GPU and scaling. Avoid any input interception. |
| Physical-style rim bending and RGB dispersion | `quickshell/components/refract.frag`, `Refraction.qml` | **Adopt** native shader path. Source uses `ScreencopyView` for active floating panels and wallpaper image for dock. Live capture is rim-only to avoid feedback, and runs only when visible. |
| Dock droplet and synchronized spring morph | `quickshell/dock/Dock.qml`, `droplet.frag` | **Adapt** from top-bar workflow into a future bottom capsule only after feature parity; no immediate removal of Waybar/GTK workspace strip. |
| Capsule-to-spotlight geometry | `quickshell/launcher/Spotlight.qml`, `services/ShellState.qml` | **Adapt** the shared-geometry motion. Walker keeps `Super+Space` until native launcher reproduces provider/shell support. |
| Bento control center and volume knob | `controlcenter/BentoHome.qml`, `osd/KnobRing.qml` | **Adapt** components and audio/metrics services incrementally; avoid mock/placeholder production controls. |
| Notifications and lock screen | `notifications/*`, `Lock.qml`, `lock/*`, `scripts/lock.sh` | **Later:** preserve SwayNC as D-Bus owner and hyprlock as trusted lock for now. Any switch of notification daemon or PAM/session lock is a separate safety review. |
| Theme presets | `quickshell/themes/presets/*.json`, `scripts/apply-theme.py` | **Adapt** a single Stillwater JSON tokens source generating validated targets for QML, GTK CSS and Hyprland. |
| kitty liquid cursor | `quickshell/themes/kitty/liquid-cursor.slang` | **Do not import** as a default: Tensor uses Ghostty. Handle terminal features separately after core shell. |

**Important compatibility note:** Upstream's dock wallpaper-refraction path reads wallpaper from `awww query`. Tensor's desktop uses a different wallpaper mechanism; copying that service would not automatically reflect the actual background. For initial Tensor tests, prefer explicit test textures or an opt-in screen capture, then measure capture feedback and GPU overhead.

## Native graphics boundaries

1. **Inside Quickshell:** real QML GPU shaders can create chromatic edge light and lens-like displacement from a known texture. They must be compiled into Qt Shader Baker `.qsb` files. An `ScreencopyView` source is required for *actual windows behind* a top-layer panel.
2. **SwayNC and Walker (GTK):** CSS can share palette, spacing, corner shapes and compositor-blurred translucency, but cannot directly host the Quickshell shader. To achieve *identical* refractive animation long term, migrate these surfaces behind full feature parity to the common Quickshell renderer; do not pretend GTK styling already reproduces this.
3. **hyprlock / hypridle:** hypridle only schedules events. hyprlock remains the secure production lock; the QML lock design is preview-only until PAM/failure-path and multi-monitor validation.
4. **Hyprland:** preserve Lua configuration ownership; integrate only scoped layer blur and non-input-intercepting edge overlays. Existing global blur should not be overwritten to chase a preview's 1px control.
5. **Performance:** the upstream README reports roughly 0.3–2% GPU at rest and about 5–6% while its refraction panel is open **on Intel Iris Xe**. These are upstream-specific measurements, not estimates for Tensor. Profile on RTX 5070 + portrait/ultrawide separately.

## Rollout: reversible native verification, not a desktop replacement

1. **Optical pilot:** compile the MIT-licensed upstream shader sources into a temporary directory and render in the existing DP-5-only `stillwater-preview` shell. Opt-in live screencopy, otherwise no capture. No external sends, startup changes or system-key binding.
2. **Motion system:** shared cursor-directed light direction, sprung capsule dimensions, interruptible hover state. Reduced-motion disables continuous/intermediate transforms.
3. **Feature-parity comparison:** list each actual status/service/shortcut in current Quickshell, Waybar, Walker and SwayNC. Only replace a provider when parity tests pass and rollback is documented.
4. **Unified production style:** common QML tokens and generated GTK CSS; move components toward a unified Quickshell surface only where an equal or better functional replacement is tested.
5. **Security and deployment:** test separately on DP-5 and DP-3, black/white/busy wallpapers, standby/wake, screencopy failure, disconnection, 100% GPU pressure. Every deployed component has exact original file hashes and single-command rollback.

## Source licensing and attribution

Upstream project is MIT licensed, copyright © 2026 sudarshanmg. Shader copies (where imported) keep the upstream MIT license beside the source. See `user/.config/quickshell/stillwater-preview/shaders/LICENSE.upstream`. Bundled font files are **not** imported here. This work is independent and not affiliated with Apple or sudarshanmg.

## Source reference links

- [Refraction component](https://github.com/sudarshanmg/liquid-glass/blob/e1dffd379e99055cc56e6213b2377b1de70932b6/quickshell/components/Refraction.qml)
- [Refraction shader](https://github.com/sudarshanmg/liquid-glass/blob/e1dffd379e99055cc56e6213b2377b1de70932b6/quickshell/components/refract.frag)
- [Chrome-edge shader](https://github.com/sudarshanmg/liquid-glass/blob/e1dffd379e99055cc56e6213b2377b1de70932b6/quickshell/components/chromeedge.frag)
- [Capsule morphing](https://github.com/sudarshanmg/liquid-glass/blob/e1dffd379e99055cc56e6213b2377b1de70932b6/quickshell/dock/Dock.qml)
- [MIT license](https://github.com/sudarshanmg/liquid-glass/blob/e1dffd379e99055cc56e6213b2377b1de70932b6/LICENSE)

**Not yet verified on Tensor:** QML shader compilation, actual screencopy availability, pointer-following edge animation, GPU cost. No live configurations are changed by this document.
