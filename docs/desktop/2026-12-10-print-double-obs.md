# Print Screen: single Omasnap, double OBS (Tensor)

Status: On 2026-12-10, the user installed the new Hyprland Lua binding and reported that the double press opens OBS. `hyprland-reload` completed, `hyprctl configerrors` showed no errors, and `obs` was found at `/usr/bin/obs`. The single-press screenshot path is unchanged in intent; verify after restoration.

## Behavior

| Gesture | Action |
| --- | --- |
| Single `Print` | Launch `~/.local/bin/omasnap --capture-region` after a 300 ms decision window |
| Double `Print` within 300 ms | Launch or focus OBS Studio using `~/.local/bin/tensor-obs-launch` |
| `Super+Shift+3` | Move window to workspace 3 |
| `Super+Shift+4` | Move window to workspace 4 |

The binding uses a Lua timer and an incrementing generation token to cancel the pending single-press action when a second press arrives. It adds no resident daemon.

**Scope:** Double-press **opens/focuses OBS**, but does **not** start/stop recording, choose between monitor and area capture, or control recording through OBS WebSocket. Those are separate features pending implementation. For whole-screen/window captures OBS can use PipeWire sources; an arbitrary rectangle requires an explicit crop workflow.

## OBS recording profile (recommended; not yet machine-verified)

The intended recording destination is `/home/iragonforce/screenshots` (the same folder used for Omasnap PNGs). The recommended **Recording Format** is **Hybrid MP4 (.mp4)**: a crash-resilient MP4 option with broad playback compatibility. For the RTX 5070, prefer **NVIDIA NVENC AV1** when supported by the playback/editing workflow, or **NVENC H.264** for wider compatibility. For high-quality local desktop captures, `CQP` with a CQ value around `18–20` is a reasonable starting point.

Set these manually in **OBS → Settings → Output → Recording** (switch Output Mode to Advanced where needed). These values are **recommendations**, not a verified export of the live OBS profile. Do not claim they are installed until checked in OBS.

Validation: perform a short recording and use **File → Show Recordings** to inspect its output path and extension.

**Security:** OBS profile data under `~/.config/obs-studio/` can include service details and private settings. Do **not** publish an entire profile/configuration tree from Tensor to this public GitHub repository without explicit sanitization and review.

## Files

- `user/.config/hypr/hyprland.lua`: the one binding for `Print`, with the single/double press handler.
- `user/.local/bin/tensor-obs-launch`: launcher checks OBS installation, focuses an existing OBS window using `hyprctl` and `jq`, or starts OBS.
- `user/.config/omasnap/omasnap.conf`: autosave captures to `~/screenshots/`.
- [Omasnap setup and 15-second preview](2026-12-08-omasnap-screenshots.md).

## Manual deployment and verification

This public repository is **not** an automated source for live-host deployment. Compare the entire live files before replacement and preserve other uncommitted changes. For an initial launcher installation, ensure its executable bit is set:

```bash
chmod +x ~/.local/bin/tensor-obs-launch
hyprland-reload
hyprctl configerrors
```

Test a single press (Omasnap after a brief delay) and two presses within 300 ms (OBS opens, no Omasnap). OBS recording requires explicit configuration in OBS itself. When testing screenshot clipboard, do not call `capture` before pasting the image; that shell helper overwrites clipboard data.

The local configuration backup created during setup was `~/.config/hypr/hyprland.lua.bak-print-double-20261210-210659`. It is not tracked in Git.
