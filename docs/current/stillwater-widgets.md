# Tensor — Stillwater widget contract

## Shared materials and movement

- Verified: Tensor Quickshell reads shared surface, text, accent, font and geometry roles in `user/.config/quickshell/tensor/components/Stillwater.js:1-16` at 126e127. `shared/tests/test_tensor_stillwater.py` cross-checks selected palette and radius values against Walker, Eww, SwayNC and SwayOSD in a clean Git archive. Native CSS is not generated automatically.
- Verified: The Tensor shared popup body replays a 140 ms entrance when the window becomes visible, not on each data sample (`GlassPopupSurface.qml:22-36`, `Motion.js:4-6` under the same components directory). A noninteractive QML harness mapped audio, disk, memory, CPU, GPU, network and power cards on both outputs; all reached full opacity. The motion regression test converts Hyprland deciseconds to milliseconds and checks matching animation roles at 126e127.

## Eww placement and startup

- Verified: Tensor Eww resolves the GTK model `LG ULTRAWIDE`, not the Hyprland connector `DP-5`, in the tested dual-output layout. An explicit connector lookup failed; the model placed the audio menu on the ultrawide. `user/.config/eww/eww.yuck:42-55,117-125,177-185` at 126e127 uses the model with index zero fallback. `hyprctl -j layers` confirmed placement for audio, calendar, dismissal and power surfaces.
- Verified: On Tensor, a traced Eww start blocked in filesystem statistics on a network mount before IPC was ready. `user/.config/hypr/scripts/session-start.sh:108-116` at 126e127 uses installed Bubblewrap to hide the network mount parent only from Eww and its descendants. The scoped launch answered `eww ping`, and repeating the startup block left one daemon. This is a mount visibility workaround, not a repair of network connectivity. If the mount directory or Bubblewrap is absent, the ordinary launch path remains.
