# Tensor bar: calendar hover and active AirPods output — 2026-12-29

Implementation: `de68ab9fd2b20635a6f6b97e5b68f2f39d031c07` on `feat/tensor-desktop-glass-20261213`.

The date already opened a month grid, but leaving its label immediately closed an unpinned preview. The audio menu had AirPods artwork; the compact bar still used only generic glyphs.

## Changes and checks

- Verified: In an isolated Hyprland session, the prior calendar disappeared when the test pointer moved from the date into the grid. With `user/.config/quickshell/tensor/components/Clock.qml` updated, the same path crossed the gap and stayed open. Discrete test-region OCR showed December 2026, next month January 2027, and a return to December via the month heading. Leaving closed the preview. Clicking the date pinned it until an outside click. The time and corner notification actions remain separate.
- Verified: `AudioMenu.qml` refreshes status on Bluetooth sink changes even when closed. `AudioIndicator.qml` reuses `assets/device-airpods.svg`, with mute and fallback glyphs. In an isolated Quickshell fixture using synthetic sink/card inputs and the existing `stillwater-audio.py` discovery logic, the SVG reported ready and was visible only for the unmuted active AirPods case. Wired, muted AirPods, unrelated Bluetooth and wired again all used glyphs. No physical pair, disconnect or output switch was performed.
- Verified: Three `/usr/bin/python -B -m unittest discover -s shared/tests -p PATTERN -q` runs passed: `test_tensor_stillwater*.py` (37), `test_tensor_quickshell*.py` (72) and `test_quickshell*.py` (7). `git diff --check` passed.
- Verified: The three live component files matched the reviewed snapshot. The production bar reloaded in place, logged Configuration Loaded without warnings or errors, and retained the expected Hyprland bar layers on both outputs.

## Inspection and recovery

Use `systemctl --user is-active quickshell-bar`, its user journal, and `hyprctl -j layers` for service and layer checks. Hover the date and cross into the card without clicking; compare the active output with the menu after an authorized device switch. For rollback compare current live files against the installed snapshot, restore only the three affected components from the pre-change backup (baseline `78895168fd0b8fa40d2b50ff5b57c287111f1a14`) and check the reload. No audio policy, pairing data or runtime state needs replacing.
