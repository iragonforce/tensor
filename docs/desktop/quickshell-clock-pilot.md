# Waybar → Quickshell: incremental preview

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
~/.local/bin/bar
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

Clock rendering, clean startup, and its SwayNC click action were verified by the
user on December 8, 2026. Nothing is autostarted yet.
Migrate each additional module independently, then retire Waybar only after
complete parity testing.

Rule: Git commits and pushed branches provide version history. Do not create
`.bak`, `.old`, timestamped, or before-change configuration copies.

## Second migrated component (verified)

- Arch logo glyph `󰣇` with original Nerd Font and color.
- Left and middle click emit a request for the native Quickshell power menu.
- Right click does nothing. This intentionally differs from the current Waybar `custom/arch` binding.
- Preview appears below Waybar at DP-5 top=69, left=8, independent of the clock.
- Still no screen reservation, autostart change, or Waybar restart.

The user verified the original Eww menu invocation, then requested left click
and click-outside/Escape dismissal. The click binding now opens a native
Quickshell power menu; the existing Eww configuration stays untouched.

## Third migrated component (verified: primary use)

- Active window title from `Quickshell.Hyprland.Hyprland.activeToplevel`, no polling process.
- Fallback `Arch Linux` when no active window exists.
- Apply the original Waybar's em-dash and hyphen rewrite rules, then limit
  the title to 48 Unicode characters.
- Use the existing text color, Nerd Font and 13px bold type.
- The preview has its own non-exclusive surface below Waybar, top=69 and
  left=82 on DP-5, adjacent to the Arch logo. The two surfaces will be
  unified after the title's behavior is verified.

User confirmed that the active-window title works. Primary functionality is verified;
DP-3 focus transitions and complete `separate-outputs` parity remain final-cutover
acceptance criteria.

No startup changes and no configuration backups.

## Launcher naming

The user requested dropping the redundant host suffix. The tracked launcher is
now `user/.local/bin/bar` (invoked as `bar` when `~/.local/bin` is on PATH).
Its Qt6ct isolation and Quickshell configuration path are unchanged.
The older `quickshell-tensor` launcher is retired; the live rename should be a
plain move, without creating backups or modifying system startup.

## Left-pill integration (visually and functionally verified)

The verified Arch logo and active-window title are now composed inside one
`LeftPill.qml` surface, matching Waybar's `group/pill-left`. Each existing
component supports `embedded: true`, which removes its standalone background
without changing the glyph, title formatting, or Eww click action. The merged
surface is on DP-5, left=8, top=69, below Waybar. The clock remains separate.

The user verified one translucent pill, previous menu actions, and title
updates. Later changes reroute left/middle click to a native popup while
leaving Waybar's Eww actions untouched. No autostart changes.

## Native power menu: outside-click and Escape (pending live test)

The installed Eww 0.5.0 predates Eww's `unfocus-close` property.
Instead of adding a permanent global Escape bind or a fullscreen invisible
click-catcher, use a separate `PowerMenu.qml` PanelWindow with
`HyprlandFocusGrab`. It is visible only on request; clicking outside its
430x150 hitbox emits `dismissed`. `Shortcut { sequence: "Escape" }` dismisses
only while its window has keyboard focus.

- Keep original menu placement centered on DP-5 and preserve four actions:
  Off (`systemctl poweroff`), Reboot (`systemctl reboot`), Lock
  (`hyprlock`), Sleep (`systemctl suspend`).
- The Quickshell preview's Arch logo opens/closes the native menu on left or
  middle click. Right-click does nothing.
- Waybar still invokes the original Eww menu (right/middle-click), providing
  an unchanged fallback during acceptance testing.
- No modifications to `~/.config/eww/`, Hyprland, autostart, or system services.

Download the updated `shell.qml`, `components/ArchLogo.qml`,
`components/LeftPill.qml`, and new `components/PowerMenu.qml` from one pinned
revision, then run `bar`. Acceptance: menu appears at screen center; clicking
outside closes it without blocking unrelated desktop input; Escape closes it;
the logo toggles it; clock and active title still work. Do not click Off,
Reboot, or Sleep during these dismissal tests.
