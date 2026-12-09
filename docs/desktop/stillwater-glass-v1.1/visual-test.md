# Stillwater v1.1 — native visual checkpoint

**Status:** QML source committed; **not yet executed or visually approved on Tensor**.

## What exists

- `user/.config/quickshell/stillwater-preview/GlassSurface.qml`: reusable dark-only Qt Quick material with adaptive tint, two-sided optical rim and event-triggered sheen.
- `user/.config/quickshell/stillwater-preview/shell.qml`: isolated optical/motion panel scoped to DP-5, positioned below the existing Waybar and preview bar.
- `scripts/stillwater-visual-test.sh`: foreground-only launcher using `quickshell -p` or `qs -p`.

## Run on Tensor

From the active Hyprland/Wayland terminal:

```bash
REPO="$HOME/.local/state/stillwater/v1.1"
git -C "$REPO" pull --ff-only
bash "$REPO/scripts/stillwater-visual-test.sh"
```

Close via the on-screen **×** or **Ctrl+C** in the launching terminal. The preview has its own Quickshell shell ID, no exclusive zone, no autostart, no background service and no connection to privileged desktop actions.

The simulated workspaces, notification, focus switch and metrics **do not** operate Hyprland, SwayNC, or the host's actual status services. They only visualize interaction motion and material qualities. The only genuine visual behaviors in this test are Qt Quick translucency, edge lighting, pointer sheen, and locally triggered animations.

## Test matrix

| Check | Procedure | Pass criteria |
|---|---|---|
| Black | Select BLACK | Dark contours remain visible and all text readable. |
| White | Select WHITE | Adaptive tint ensures readable text and discernible edge. |
| Half black / half white | Select SPLIT | Material remains continuous across contrast boundary. |
| Actual desktop | Select LIVE | Wayland alpha compositing visible over current wallpaper/windows. |
| Workspace motion | Click 1–5 | Capsule moves smoothly with no persistent animation. |
| Notification | Show / hide sample | Enter/exit short and interruptible, no OS notifications triggered. |
| Motion modes | Quiet / Liquid / Reduced | Reduced mode skips movement; Quiet avoids excess ornament. |

## Capability boundaries

- **Native in this prototype:** QML transparency, internal highlights, border lighting, scripted per-control animation.
- **Not present:** blur of actual pixels behind the surface, physical lens displacement/refraction or real reflected desktop content. These need verified Hyprland compositor effects/plugins before claiming they work.
- **Not modified:** live Quickshell bar, SwayNC GTK styling, Walker launcher, hyprlock, hypridle, Waybar, GPU lease/visual standby services.
- **Not yet verified:** actual launch on Tensor, black/white contrast, FPS/GPU load, or visual parity with other applications.

## Before any deploy

1. Review a screenshot or actual native output on DP-5.
2. Reconcile the **newer live** `quickshell/tensor/components/WorkspaceStrip.qml`; the immutable v2 baseline intentionally does not include its latest edits.
3. Test optical effects separately with Hyprland's actual layer-surface capabilities.
4. Build SwayNC and Walker GTK CSS styles in non-live preview mode; verify their scope.
5. Roll out accepted individual components only after a rollback command and successful test.

**Baseline and archive remain untouched.** No part of this test needs the original archived QML deployed.
