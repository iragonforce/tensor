# Tensor — Stillwater notification center and toasts

Implementation 70945c412ba92a9f1a16cc011a128c270174f81e on feat/tensor-desktop-glass-20261213. Updated `user/.config/swaync/style.css` to match the Quickshell detail gradient, distinguish the list cards from floating surfaces and style the title, DND, actions, grouped rows, progress and critical states. Kept the live JSON and routing unchanged. See `docs/current/stillwater-shared-roles.md`.

The GTK4 parser reported no errors. Checked live CSS equality and reload, panel title and controls via local region recognition, and normal versus critical silent transient progress toasts via layer geometry, text and color sampling. Dismissed test IDs only. Process identity, notification count, DND and live JSON remained unchanged. Did not press Clear, toggle DND or invoke application actions. 23 Stillwater and 67 Quickshell tests passed. This verifies styling and rendering, not optical refraction.

Recovery: compare the live CSS before restoring the stylesheet from ebcbb52. Run `swaync-client -rs` and verify the center. No service restart or history clearance is needed.
