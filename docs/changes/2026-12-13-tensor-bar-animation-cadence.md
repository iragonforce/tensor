# Tensor top bar: pin the refresh-aware Qt Quick renderer

`user/.config/systemd/user/quickshell-bar.service` sets `QSG_RENDER_LOOP=threaded` for the production bar only. This explicitly keeps the renderer that detects the primary output's nominal 160 Hz refresh; it does not change monitor modes, animation durations, collectors, or any other Quickshell process. Qt already selected the threaded renderer under the observed default, so this pins working behavior rather than claiming a measured speedup.

- Verified: on DP-5, a scratch Quickshell probe with three animated layer surfaces and the threaded renderer logged `Animation Driver: using vsync: 6.25 ms`. The basic renderer took 2,560 ms over 160 animation callbacks (16 ms per callback). Threaded multi-window mode can fall back to a rounded system timer for intermediate animation updates; these are not presented-frame measurements.
- Verified: `systemd-analyze --user verify` passed for the bar unit and the Quickshell suite passed 66 tests. After restarting only `quickshell-bar.service`, the new process environment contained `QSG_RENDER_LOOP=threaded`, its log reported the config and three glass frames loaded, and `hyprctl -j layers` still showed exactly three bar surfaces at y=8 on DP-5 only.

To revert, remove the `Environment=QSG_RENDER_LOOP=threaded` setting and its comment from the bar unit or restore the previous unit, reload the user daemon and restart only `quickshell-bar.service`. No monitor mode rollback is needed.
