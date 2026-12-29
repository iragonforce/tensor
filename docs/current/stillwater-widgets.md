# Tensor — Stillwater widget contract

## Shared materials and movement

- Verified: Tensor Quickshell reads shared surface, text, accent, font and geometry roles in `user/.config/quickshell/tensor/components/Stillwater.js:1-16` at 126e127. `shared/tests/test_tensor_stillwater.py` cross-checks selected palette and radius values against Walker, Eww, SwayNC and SwayOSD in a clean Git archive. Native CSS is not generated automatically.
- Verified: Tensor's shared Quickshell popup runs a 140 ms fade and 260 ms scale entrance on mapping, not telemetry refresh, with a reduced-motion guard. See `user/.config/quickshell/tensor/components/GlassPopupSurface.qml:21-50` and `Motion.js:4-6` at e533cc1. The audio and power menus opened and dismissed in the live session.
- Verified: Tensor’s Quickshell pointer glint in `user/.config/quickshell/tensor/components/glass/ChromeEdge.qml` at e533cc1 changed the top rim during hover and returned near baseline on pointer exit over a fixed test background. It is a local highlight, separate from compositor reflections.

## Eww placement and startup

- Verified: Tensor Eww resolves the GTK model `LG ULTRAWIDE`, not the Hyprland connector `DP-5`, in the tested dual-output layout. An explicit connector lookup failed; the model placed the audio menu on the ultrawide. `user/.config/eww/eww.yuck:42-55,117-125,177-185` at 126e127 uses the model with index zero fallback. `hyprctl -j layers` confirmed placement for audio, calendar, dismissal and power surfaces.
- Verified: On Tensor, a traced Eww start blocked in filesystem statistics on a network mount before IPC was ready. `user/.config/hypr/scripts/session-start.sh:108-116` at 126e127 uses installed Bubblewrap to hide the network mount parent only from Eww and its descendants. The scoped launch answered `eww ping`, and repeating the startup block left one daemon. This is a mount visibility workaround, not a repair of network connectivity. If the mount directory or Bubblewrap is absent, the ordinary launch path remains.

## Clock and manual standby

- Verified: Tensor `user/.config/quickshell/tensor/components/Clock.qml:15-58,125-140` at a412d34 subscribes to SwayNC state. Live hover OCR matched `swaync-client -c`; entering DP-5's top-right 6 px corner opened the center and re-entry closed it in compositor layer readback.
- Verified: Tensor `user/.config/quickshell/tensor/components/PowerMenu.qml:96-145` at a412d34 uses a depressed bean control for Caffeinate. Live clicks switched `caffeinate status` on, off and back on; the tile shrank while active.
- Verified: Tensor Sleep uses a transient user-manager action to turn Caffeinate off before calling `hibernate` for visual standby. `PowerMenu.qml:99-101` preserves `user/.config/systemd/user/quickshell-bar.service:14` hardening. Starting from Caffeinate on, both outputs reported DPMS off and `hibernate resume` restored both displays, CPU EPP and GPU clocks.

## Dashboard accounting

- Verified: Tensor `user/.config/quickshell/tensor/scripts/system-status.py:174-259,319` at a412d34 samples awake GPU metrics every collector tick. A live nine-snapshot series had a 500 ms median interval; SM activity and framebuffer memory were separately ranked. Standby and ambiguous-instance tests check the no-query path. Driver sampling windows can repeat.
- Verified: Tensor `user/.config/quickshell/tensor/scripts/network-status.py:116-172` at a412d34 counts physical interface RX/TX, not tunnel copies. Boot totals seed from sysfs; the private `quickshell/network-totals.json` state ledger carries tracked lifetime across boots. Live collector restart preserved counts; synthetic boot, reset, corrupt-file and interface tests passed. Previous unrecorded boots are not reconstructed.
- Verified: Tensor `user/.config/quickshell/tensor/scripts/ssd-status.py:116-150` at a412d34 resolves NVMe namespaces through UDisks2 for controller host writes and uses hwmon temperature with SMART fallback. Live readback showed both drives with distinct byte counts and temperatures. These are controller totals, not NAND wear estimates.
- Verified: Tensor `user/.config/quickshell/tensor/scripts/ssd-status.py:151-178` at a412d34 groups user storage deltas by process name across filesystems, with PID/start-time baselines. A temporary-file read/write probe appeared in both directions. This fallback does not assign processes to inferred drives.
- Verified: Tensor `user/.config/quickshell/tensor/scripts/ssd-vfs-collector.py:114-140` at 9a89a7c combines matching process names per filesystem and direction before ranking the top five, prioritizing active deltas. A three-worker probe produced one read row and one write row, each with processCount 3. This groups names, not process ancestry. The opt-in runtime-only tracer counts logical I/O including cached reads and buffered writes, not physical drive throughput.
- Verified: On Tensor the CPU panel shows 1/5/15-minute load averages and uptime from CLOCK_BOOTTIME. A live snapshot agreed with `uptime`; `shared/tests/test_tensor_quickshell_system.py` checks `user/.config/quickshell/tensor/scripts/system-status.py:26-29` at 9a89a7c.
- Verified: Tensor `user/.config/quickshell/tensor/components/Icons.js:15-16` at 9a89a7c assigns the former memory chip glyph U+F035B to CPU and a DIMM glyph U+EFC5 to RAM. `shared/tests/test_tensor_quickshell_icons.py` verifies both assignments.

## Date calendar

- Verified: Tensor’s `user/.config/quickshell/tensor/components/Clock.qml:108-240` at `3d21a51` opens a glass month grid after the normal date hover delay. An isolated pointer test showed December 2026, pinned the calendar, advanced to January 2027, reset via the month title and dismissed it with an outside click. The production bar reported Configuration Loaded after restart.
- Verified: On Tensor, `user/.config/quickshell/tensor/components/Clock.qml:108-184` at `de68ab9` keeps an unpinned calendar open while crossing the gap from the date to its card. The [isolated pointer check](../changes/2026-12-29-bar-calendar-airpods.md) navigated and reset months without pinning and dismissed the card on departure.

## Active output icon

- Verified: Tensor's `user/.config/quickshell/tensor/components/AudioMenu.qml:32-72` and `AudioIndicator.qml:87-109` at `de68ab9` use the audio helper's active Bluetooth route to show the bundled AirPods SVG with the menu closed. Five [isolated route checks](../changes/2026-12-29-bar-calendar-airpods.md) covered wired, AirPods, muted, unrelated Bluetooth and return-to-wired states; this did not test a physical Bluetooth connection.
