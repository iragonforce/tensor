# Tensor — tray shortcut and compact telemetry

Implementation e1c91bf91844b77d5b4e134bcc144cd2627c83a1 on feat/tensor-desktop-glass-20261213. The wallpaper helper no longer appears as an ordinary game badge. A dedicated launcher beside the tray items uses the installed Steam icon and existing Linux picker. Compact and color CPU, RAM and GPU labels without changing collection, standby, or cooling. See `docs/current/tensor-desktops-and-audio.md` for display thresholds and component references.

The candidate loaded in Quickshell. Isolated component samples covered missing, normal, warning and critical readings without loading the hardware. Node regressions covered band boundaries and other game icons. 21 Stillwater and 66 Quickshell tests passed. Compared all five deployed files, verified hot reload with no service restart, matched the tray icon against installed artwork and read the Wallpaper Engine hint using OCR. Checked picker executable help, not a live selection change. Both bar and wallpaper supervision remained active.

Rollback: revert e1c91bf and restore only the five affected component files from eef644e after comparing any subsequent edits. Restore consumers before removing the new shared palette function, then check bar reload and both monitor strips.
