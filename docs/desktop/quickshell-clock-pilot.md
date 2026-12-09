# Waybar → Quickshell: clock pilot

Status: **preview only**. Never treat this branch as an automatic deployment.

This repository is the public Tensor configuration snapshot; the private
`ops` repository remains the deployment authority. Do not overwrite local
Hyprland or session-start files from this branch.

## First migrated component

- Date `ddd MMM dd`, time `hh:mm AP` via Quickshell `SystemClock`
- Date hover: full-date tooltip (Waybar's month-grid tooltip is still TODO)
- Time click: `swaync-client -t -sw`
- Font `JetBrainsMono Nerd Font`, existing Waybar text and pill colors
- Target only `DP-5`; position under current Waybar (top=69, right=8)
- Ignore shell exclusive zones; **no new screen reservation**
- No changes to Waybar, GTK workspace strip, Eww, SwayNC, or autostart

## Preview on tensor

The directory `user/.config/quickshell/tensor/` maps to
`~/.config/quickshell/tensor/`.

Install the two tracked QML files and the launcher from the *specific revision*
you intend to test. Make the launcher executable, then run:

```sh
~/.local/bin/quickshell-tensor
```

The launcher runs `qs --no-duplicate --path ~/.config/quickshell/tensor`
with `QT_QPA_PLATFORMTHEME` removed **for that process only**. This avoids
two `QVariant::load: unknown user type` warnings caused by the `qt6ct`
platform-theme integration on this host, while preserving global Qt settings.
Direct equivalent: `env -u QT_QPA_PLATFORMTHEME qs -n -p "$HOME/.config/quickshell/tensor"`.

After Qt was upgraded to 6.12.1, the stable Quickshell 0.3.2 package was
rebuilt as local pacman version `0.3.2-1.1` against the installed Qt ABI.
With both changes, the user verified that the clock renders and the preview
loads without Qt or font warnings on December 8, 2026.

Use Ctrl+C in the foreground terminal to stop this preview.

## Acceptance checks

1. A translucent date/time pill appears **only** below Waybar on DP-5.
2. Date and 12-hour time agree with the old Waybar modules.
3. Clicking the preview's time toggles the existing SwayNC notification center.
4. The original Waybar, workspace strip, Eww windows, and screen geometry remain
   unchanged.
5. No QML errors in the terminal when opening or closing the preview.

Visual clock rendering and clean startup are verified; the click action still
needs an explicit acceptance check. Nothing is autostarted yet.
Migrate each additional module independently,
then unify the shell and retire Waybar only after complete parity testing.

Rule: Git commits and pushed branches provide version history. Do not create
`.bak`, `.old`, timestamped, or before-change configuration copies.
