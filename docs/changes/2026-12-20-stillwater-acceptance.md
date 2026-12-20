# 2026-12-20 — Stillwater widget and rendering acceptance

Implementation `126e127f8a202825483d5884ef0a2e7007eadedf` verified on `iragonforce/tensor` branch `feat/tensor-desktop-glass-20261213`. Follow-up to `docs/plans/2026-12-20-stillwater.md` and `docs/changes/2026-12-20-stillwater.md`.

Reconciled deployed QML, including the previously ignored shared theme module, with source. Recorded native audio popup behavior, role-based materials and the shared entrance. Corrected Eww placement and isolated its disk enumeration from unavailable network mounts. No new daemon, changes to host mounts or audio routing. See `docs/current/stillwater-widgets.md` for the operational checks.

## Checks

- Clean archive: `python -m unittest discover -s shared/tests -p 'test_tensor_quickshell*.py'` passed 66 tests; `python -m unittest shared.tests.test_tensor_stillwater` passed four. Bash syntax, staged diff, secret scans, live file comparisons and repeated Eww startup guard passed.
- An instrumented preview disabled focus and forced visibility for seven popup types on both outputs. It checked mapping and settled dimensions/opacity, not every live click, text wrapping, exit transition or subjective appearance. Live Eww windows opened and closed with one responsive daemon. No Hyprland configuration errors; bar remained active without restarts.
- Short two-output GTK progress-surface trial: acrylic, Kawase, Kawase, acrylic, around five seconds per pass. Presentation p95 was 16.67 ms on the 60 Hz output and 6.27–6.28 ms on the 160 Hz output. Some presentation timestamps were missing on the latter. GPU utilization samples covered the whole desktop, not just Hyprland; no causal GPU cost or application performance guarantee. Restored and verified acrylic variant 8.

## Boundaries and recovery

Full login, suspend, lock/unlock, physical hotplug and application-by-application visual acceptance remain open. Do not interrupt a live session for them without coordination. If reverting, first compare local changes, then revert only the affected hunks of 126e127. Revert theme imports together with their module, retain the prior capture-free bar, restore previous Eww startup and Yuck together if necessary and reload only affected UI. Do not replace the complete live desktop with a repository snapshot.
