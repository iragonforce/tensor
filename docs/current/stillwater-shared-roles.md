# Stillwater shell design roles

- Verified: Tensor’s Quickshell bar components and notification details use the same palette and motion definitions from `user/.config/quickshell/tensor/components/{Stillwater,Motion}.js` at 4626ffc. `shared/tests/test_tensor_stillwater_roles.py` checks the local links, referenced names, inline colors, spacing and animation durations. Both configs reloaded in place, and a synthetic detail notification mapped and dismissed on pointer exit.
- Verified: On Tensor a direct parent-directory JS import failed in the standalone details process (`qrc:/qs-blackhole`), even though a parent test harness could load it. Local relative symlinks in `tensor-notification-details` resolved in the isolated standalone launch and live service; preserve the sibling folder layout and links. Test the actual config root with a separate runtime directory to avoid binding the production socket.
- Verified: The notification detail exit delay at `tensor-notification-details/shell.qml:67` uses `Motion.quick + Motion.exitGuard`, leaving the 140 ms animation 20 ms to finish before unmapping. The separate map delay and telemetry debounce intervals are not animation durations. See `Motion.js` and `shared/tests/test_tensor_stillwater_roles.py`.

## SwayNC notification surfaces

- Verified: Tensor SwayNC uses the same four gradient stops as Quickshell notification details, with 22 px center and 18 px toast radii. `shared/tests/test_tensor_stillwater.py` compares the CSS with `Stillwater.js` at 70945c4. GTK4 parsed `user/.config/swaync/style.css` without errors.
- Verified: Tensor SwayNC 0.12.7 accepted an in-place `swaync-client -rs` stylesheet reload. Normal and critical transient progress probes showed mint fills and only the critical probe showed the red accent. The center opened and closed without restarting the daemon, changing the history count or toggling DND. See `docs/changes/2026-12-22-swaync-stillwater.md`.
