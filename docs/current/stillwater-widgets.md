# Tensor — Stillwater widget contract

## Shared materials and movement

- Verified: Tensor Quickshell reads shared surface, text, accent, font and geometry roles in `user/.config/quickshell/tensor/components/Stillwater.js:1-16` at 126e127. `shared/tests/test_tensor_stillwater.py` cross-checks selected palette and radius values against Walker, Eww, SwayNC and SwayOSD in a clean Git archive. Native CSS is not generated automatically.
- Verified: Tensor's shared Quickshell popup runs a 140 ms fade and 260 ms scale entrance on mapping, not telemetry refresh, with a reduced-motion guard. See `user/.config/quickshell/tensor/components/GlassPopupSurface.qml:21-50` and `Motion.js:4-6` at e533cc1. The audio and power menus opened and dismissed in the live session.
- Verified: Tensor’s Quickshell pointer glint in `user/.config/quickshell/tensor/components/glass/ChromeEdge.qml` at e533cc1 changed the top rim during hover and returned near baseline on pointer exit over a fixed test background. It is a local highlight, separate from compositor reflections.

## Eww placement and startup

- Verified: Tensor Eww resolves the GTK model `LG ULTRAWIDE`, not the Hyprland connector `DP-5`, in the tested dual-output layout. An explicit connector lookup failed; the model placed the audio menu on the ultrawide. `user/.config/eww/eww.yuck:42-55,117-125,177-185` at 126e127 uses the model with index zero fallback. `hyprctl -j layers` confirmed placement for audio, calendar, dismissal and power surfaces.
- Verified: On Tensor, a traced Eww start blocked in filesystem statistics on a network mount before IPC was ready. `user/.config/hypr/scripts/session-start.sh:108-116` at 126e127 uses installed Bubblewrap to hide the network mount parent only from Eww and its descendants. The scoped launch answered `eww ping`, and repeating the startup block left one daemon. This is a mount visibility workaround, not a repair of network connectivity. If the mount directory or Bubblewrap is absent, the ordinary launch path remains.
