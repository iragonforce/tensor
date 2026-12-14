# Tensor Quickshell: stable-width telemetry and singleton wake

`user/.config/quickshell/tensor/components/{SystemIndicator,GpuIndicator}.qml` reserve right-aligned slots sized for three digits plus the unit suffix. This keeps CPU/RAM percentages, CPU/GPU temperatures and GPU utilization stable without visible leading zeroes. Network retains its existing fixed-width numeric and unit columns. The on-host QML edits preserved newer local popup styling; this repository applies the same numeric changes to its published versions.

- Verified: a live Qt/QML probe sent missing, 9, 10, 99 and 100 values to the CPU, RAM and GPU components. Their reported widths were unchanged throughout, and the network control retained its existing width. The Quickshell suite passed 66 tests.
- Verified: the production bar reloaded on restart, exactly one production configuration was registered, and three production bar layers and zero legacy layers were present. Two calls to the wake helper's `bars` subcommand caused no PID change. `user/.local/share/tensor-control/desktop.py` mirrors the Ops-owned helper; no full sleep cycle was forced.

Rollback: remove the fixed-width slot edits without overwriting unrelated live QML, and restart only the production bar. The wake helper and legacy launcher are documented in Ops `docs/changes/2026-12-14-tensor-resume-single-bar.md`.
