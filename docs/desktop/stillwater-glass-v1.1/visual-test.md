# Stillwater v1.1 — native visual checkpoint

**Status:** QML source committed; **not yet executed or visually approved on Tensor**.

## What exists

- `user/.config/quickshell/stillwater-preview/GlassSurface.qml`: reusable dark-only Qt Quick material with adaptive tint, two-sided optical rim and event-triggered sheen.
- `user/.config/quickshell/stillwater-preview/shell.qml`: isolated optical/motion panel scoped to DP-5, positioned below the existing Waybar and preview bar.
- `user/.config/quickshell/stillwater-preview/OpticalEdge.qml` and `OpticalRefraction.qml`: native QML wrappers for the MIT-licensed edge/refraction shaders.
- `user/.config/quickshell/stillwater-preview/shaders/{chromeedge,refract}.frag`: copied source shaders; upstream MIT license included alongside.
- `scripts/stillwater-visual-test.sh`: foreground-only launcher; compiles `.frag` to `.qsb` **inside a disposable private runtime directory**, then launches `quickshell -p` or `qs -p`.

## Run on Tensor

Requires Qt Shader Tools' `qsb` compiler (Arch package `qt6-shadertools`) and Quickshell's Wayland screencopy support. The script checks for the compiler and exits without modifying the desktop if absent.

From the active Hyprland/Wayland terminal:

```bash
REPO="$HOME/.local/state/stillwater/v1.1"
git -C "$REPO" pull --ff-only
bash "$REPO/scripts/stillwater-visual-test.sh"
```

Close via the on-screen **×** or **Ctrl+C** in the launching terminal. The preview has its own Quickshell shell ID, no exclusive zone, no autostart, no background service and no connection to privileged desktop actions.

The simulated workspaces, notification, focus switch and metrics **do not** operate Hyprland, SwayNC, or the host's actual status services. They only visualize interaction motion and material qualities. This revision adds a **real GLSL prismatic edge shader** and an **opt-in** Wayland ScreencopyView refractive shader. Captured pixels are used only inside the local GPU texture; the experiment does not store or transmit screen frames. Nothing is captured when OPTICS is OFF.

## Test matrix

| Check | Procedure | Pass criteria |
|---|---|---|
| Black | Select BLACK | Dark contours remain visible and all text readable. |
| White | Select WHITE | Adaptive tint ensures readable text and discernible edge. |
| Half black / half white | Select SPLIT | Material remains continuous across contrast boundary. |
| Actual desktop | Select LIVE | Wayland alpha compositing visible over current wallpaper/windows. |
| Prismatic shader | Hover over large glass frame | Bright cool/white/warm edge follows pointer, no input interference. |
| Live rim refraction | Select LIVE, then click OPTICS ON | Outside-edge scene is distorted and colour-separated in an 18px rim, no mirror-feedback artifacts. Turning OFF stops capture. |
| Workspace motion | Click 1–5 | Capsule moves smoothly with no persistent animation. |
| Notification | Show / hide sample | Enter/exit short and interruptible, no OS notifications triggered. |
| Motion modes | Quiet / Liquid / Reduced | Reduced mode skips movement; Quiet avoids excess ornament. |

## Capability boundaries

- **Native source now staged for testing:** QML transparency, real fragment-shader prismatic edge, GLSL rim refraction using live local Wayland screencopy *only when enabled*, and Qt Quick motion.
- **Not yet confirmed on Tensor:** shader compilation, live screencopy availability, reflection/refraction visual quality or FPS; this remains experimental. The effect bends sampled pixels but does not simulate full physical ray-traced optics.
- **Not present:** compositor-wide effects on SwayNC/Walker/real application windows, or any global layer blur changes. Those need separate adapters and validation.
- **Not modified:** live Quickshell bar, SwayNC GTK styling, Walker launcher, hyprlock, hypridle, Waybar, GPU lease/visual standby services.
- **Not yet verified:** actual launch on Tensor, screen-capture permissions/protocol, black/white contrast, FPS/GPU load or visual parity with other applications. Upstream Intel Iris Xe benchmarks are not Tensor measurements.

## Before any deploy

1. Review a screenshot or actual native output on DP-5.
2. Reconcile the **newer live** `quickshell/tensor/components/WorkspaceStrip.qml`; the immutable v2 baseline intentionally does not include its latest edits.
3. Test optical effects separately with Hyprland's actual layer-surface capabilities.
4. Build SwayNC and Walker GTK CSS styles in non-live preview mode; verify their scope.
5. Roll out accepted individual components only after a rollback command and successful test.

**Baseline and archive remain untouched.** No part of this test needs the original archived QML deployed.

## License and operational safety

The shader sources are pinned to upstream `sudarshanmg/liquid-glass@e1dffd379e99055cc56e6213b2377b1de70932b6`, MIT © 2026 sudarshanmg, with license copied into `shaders/LICENSE.upstream`. Our QML glue is separate and intentionally minimal.

- Shader compilation is local into a disposable `$XDG_RUNTIME_DIR/stillwater-optics.XXXXXX` directory. No `.qsb` binaries are committed and no live QML is overwritten.
- `LIVE` + `OPTICS ON` enables continuous local screen capture while that test panel exists. Do not use while private on-screen content is visible; turn it off immediately after visual testing.
- If the compositor lacks screencopy support, the preview should not be treated as evidence that real refraction works. Inspect the terminal's QML warnings.
- Exit with the close control or Ctrl+C. The runtime directory should be removed as the foreground shell quits.
- The chosen surface style is dark-only, but WHITE and SPLIT are *test backgrounds*, not a light theme.
