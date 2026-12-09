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

## Native power menu: outside-click and Escape (verified)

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

Installed from the pinned branch on December 8, 2026. User confirmed:
left-click opens the native menu; outside clicks and Escape both dismiss it;
clicking inside empty menu space leaves it open; clock and active title still
work; no QML warnings or errors. Poweroff/reboot/suspend actions were not
exercised during acceptance testing. Waybar/Eww remain unchanged.

## Fourth migrated component: Bluetooth indicator (initial live test passed)

- Native `Quickshell.Bluetooth` singleton uses the default BlueZ adapter and
  reactive device list, not a periodically spawned `bluetoothctl` process.
- Render Nerd Font glyph ``, and append the number of connected devices when
  greater than zero. At zero devices show the icon only.
- Grey down to opacity 0.45 when the adapter is off or absent.
- Hover: adapter state or connected device aliases, plus click hints.
- Left click launches `blueman-manager` detached; right click invokes the
  existing `~/.local/bin/bluetooth-toggle` script to preserve its semantics.
- The Bluetooth bubble is immediately left of the existing clock bubble,
  below Waybar on DP-5. Both are in one non-exclusive PanelWindow with 8px
  spacing so connected-device count changes cannot overlap the clock.
- Eww, Waybar, the clock, the combined left pill, and the native power popup
  remain unchanged. No autostart, services, or backup files are involved.

User confirmed that the Bluetooth indicator loads and works without warnings.
A full power-toggle/connected-device transition was not separately documented.
The prior preview remains available through Waybar until final cutover.

## Fifth migrated component: Audio status (pending live test)

- Native reactive `Quickshell.Services.Pipewire.Pipewire.defaultAudioSink`
  plus `PwObjectTracker` supplies the active sink's volume and mute state
  without launching a persistent status process.
- Preserve the Waybar `audio-status.sh` friendly-name overrides for Edifier,
  Beyerdynamic and PRO X USB and classify headphones/speakers identically.
- Render the existing Nerd Font headphones/speakers/muted/default icons,
  followed by the volume percentage (or N/A when unavailable).
- Left/right-click either portion toggles the existing Eww `audio-menu`.
  Middle-click invokes the existing `audio-output.sh toggle`.
- Scrolling over the percentage (not the icon) invokes SwayOSD's
  `--output-volume raise/lower --max-volume 100` commands, matching Waybar.
- The separate translucent audio preview pill appears between Bluetooth and
  clock on DP-5, below Waybar, at 42px height and 8px pill spacing.

Install the new `components/AudioIndicator.qml` and updated `shell.qml`
from one pinned commit. Start `bar` and check that it loads without QML
warnings, volume and default sink match Waybar, icons reflect speakers vs
headphones and mute, Eww audio selector opens, middle-click switches output,
scroll changes volume, and Bluetooth/clock/power menu remain functional.

No changes to Waybar, existing Eww selector, SwayOSD, PipeWire/WirePlumber,
autostart, or Hyprland. No backup copies.

## Audio visual alignment refinement (verified)

The user reported that the audio icon and percentage have mismatched vertical
alignment, **not** inadequate horizontal spacing. The Bluetooth, audio, and
clock indicators are intentionally **separate pills**; do not merge these into
a `RightPill`. A minimal fix gives both audio Text items a shared 26px
line box with vertical centering, without changing spacing, pill dimensions,
click actions, or any other module. The user confirmed the alignment is now
correct. Audio click and scroll actions are retained as before.

## Sixth migrated component: All SSDs and per-device I/O (pending live test)

- Initial preview reused the existing `ssd-io.sh`, which monitors
  only the root filesystem. The user reported that Tensor has **two SSDs**
  and requested an individual read/write breakdown for each on hover.
- New `scripts/ssd-status.py` discovers physical nonrotating disks via
  `lsblk --json` and reads each disk's `/sys/block/<name>/stat` counters.
  It computes real read/write throughput from 512-byte sector deltas over
  approximately 2 seconds, as **MiB/s** (not cumulative bytes).
- Every 30 seconds it refreshes the drive list and a representative mounted
  filesystem's used percentage per drive. An unmounted SSD still appears
  with `—` usage and with its physical I/O statistics in the tooltip.
  Mounted filesystem percentage is not identical to whole-drive capacity
  usage, particularly on multi-partition disks.
- The bar shows `󱂵 1:xx% 2:yy%` in one SSD pill, and the tooltip maps
  the indices to actual kernel disk names and models, mount, usage,
  instantaneous read rate, and instantaneous write rate.
- Python streams one JSON record every 2 seconds to Quickshell's
  `SplitParser`. Its one long-running process replaces the old SSD status
  process in this preview. The old Waybar script remains unchanged.
- Left-click only the icon to launch the existing btop window. No other
  SSD input actions change.
- SSD remains a distinct pill between audio and clock on DP-5.
  Bluetooth/audio/clock also remain separate pills.
- No Waybar, Hyprland, Eww, autostart, service, or backup changes.

Install the revised `components/SsdIndicator.qml` and new
`scripts/ssd-status.py` from one pinned commit. `shell.qml` is unchanged
from the already-installed SSD pilot. Run `bar`; verify that both drives
are listed; hover shows non-stale per-drive read/write MiB/s; root disk
usage agrees with `df -hP /`; click the icon to open btop.

## SSD hover popup visual correction (pending live visual test)

The default Qt `ToolTip` on this desktop rendered as a wide pale-yellow
rectangle with unwrapped black text that obscured the other bar indicators.
The user supplied a screenshot demonstrating the problem. Replaced the
attached `ToolTip` in `SsdIndicator.qml` with a native Quickshell
`PopupWindow` anchored below and right-aligned with the existing SSD pill.
It expands leftward, uses the preview's dark translucent styling, and displays
each SSD in a separate vertical section with a drive name, model, per-drive
read/write speeds and mounted filesystem usage. It does not grab focus and
appears only while hovering the SSD pill. The data collector, refresh
interval, clickable SSD icon, and all other pills are unchanged.

Install only the revised `components/SsdIndicator.qml` from a pinned commit,
start `bar`, and verify it loads without errors, hover shows a readable
non-clipped dark popup below the bar, and individual read/write rates update.

## SSD 500 ms refresh and per-device top I/O sources (pending live test)

User requested 500 ms SSD read/write updates, five highest-read and
five highest-write processes **for each physical SSD**, and a reusable
hover-monitoring pattern for later network/CPU/RAM/GPU modules.

- `scripts/ssd-status.py` now samples `/sys/block/<drive>/stat`
  every **0.5 seconds** for physical disk rates. The slower 30-second
  `lsblk`/filesystem discovery remains unchanged to limit overhead.
- For per-drive workload attribution, discover populated *leaf* cgroup v2
  application scopes via `/sys/fs/cgroup/**/io.stat`. These counters are
  keyed by kernel major:minor device IDs, so they can distinguish the SSDs
  instead of using the misleading system-wide `/proc/PID/io` counters.
  Discover scopes every 8 seconds and calculate top-five read/write
  MiB/s separately for each drive at the same 500 ms cadence.
- When a cgroup contains one process, report its command name and PID.
  When a cgroup contains several processes, label the result as a
  **group/scope** rather than falsely assigning its total to one PID.
  Block-cgroup I/O attribution may differ from physical throughput due
  to writeback and layered block devices. Some cgroup trees have no
  accessible I/O accounting; then the popup explicitly reports the
  limitation instead of making up process metrics.
- The SSD popup has a fixed-width two-column top-five panel for each drive,
  retaining the same dark preview theme, status, physical read/write rates,
  mount, and usage. Only the SSD files change.
- Replace deprecated `PopupWindow.width`/`height` assignments with
  `implicitWidth`/`implicitHeight`. The user reported warnings for
  the former in Quickshell 0.3.2.
- The icon and click behavior, other pills, Waybar, autostart, and
  system privileges remain unchanged. No backups or privileged services.

Check by installing only the updated `SsdIndicator.qml` and
`scripts/ssd-status.py` from the same pinned commit, then running
`bar`. Acceptance: no deprecated-window-dimension warnings,
a visually stable per-SSD popup, accurate read/write physical rates
at roughly 500 ms, top app rows changing with I/O, and a clear status
message if the kernel's unprivileged per-scope I/O stats are unavailable.

## SSD top-five retention (pending live check)

After enabling runtime cgroup I/O accounting, top read/write sources briefly
appeared and then vanished whenever their per-500ms I/O delta fell to zero.
This is a presentation/ranking issue, not a missing-kernel-controller issue.

The collector now retains the last five observed source IDs **per physical
SSD and per read/write direction**. Active sources appear first, ordered by
their current rate. Inactive sources remain in open slots showing an honest
`0.00 MiB/s`, even if the process/scope has exited; they are displaced only
when more active sources occupy the slots. The cgroup path is the ranking
identity, so two scopes with identical labels and changing process counts are
not incorrectly merged. The scope ranking remains distinct from true per-PID
disk accounting.

Only `scripts/ssd-status.py` changes. `SsdIndicator.qml`, the tooltip
dimensions, physical throughput, 500 ms cadence, Waybar and autostart stay
unchanged. To test, restart `bar`, generate normal disk activity and confirm
a process/scope label stays visible at `0.00 MiB/s` when its I/O stops.

## Continuous SSD background monitoring and full-history rankings (pending live test)

User observed only one attributed process despite several monitoring sessions.
Previous versions were tied to the foreground `bar` preview, so stopping
the preview erased source history. The collector also scanned only populated
filesystem-leaf cgroups every eight seconds and retained only five sources
which had already appeared on screen, potentially skipping valid nested
accounting groups and short-lived activity.

- Run `scripts/ssd-status.py --state-file %t/tensor-ssd-status.json`
  as `systemd --user` service `tensor-ssd-monitor.service`.
  Start it **manually** using `systemctl --user start tensor-ssd-monitor`;
  do **not** enable login autostart in this pilot. It continues sampling every
  500 ms when the SSD popup is hidden or Quickshell `bar` is stopped.
  Store live snapshots in the user's runtime directory (tmpfs) using an
  atomic replace, with no backups or persistent disk writes.
- `SsdIndicator.qml` uses `Quickshell.Io.FileView` to watch snapshots
  rather than starting its own sampling process. The pill geometry and
  themed popup are unchanged. Rankings are labelled **session readers**
  and **session writers**, because they sort by cumulative attributed
  bytes since the background service began. Displayed MiB/s is still
  the current 500 ms sample, so idle historical names display 0.00.
- Rediscover candidate I/O scopes once per second, including cgroups with
  no direct processes and parent groups with unaccounted directory
  children. Prefer terminal *accounted* branches to avoid double-counting
  their ancestor aggregates. Keep every observed cgroup source in memory,
  not only those which were temporarily the five most active.
- Status footer exposes how many distinct I/O sources have actually been
  recorded. Fewer than five entries is valid if the kernel has accounted
  fewer than five different sources; no process or per-drive statistics
  are fabricated. A multi-PID scope remains labelled as a group rather
  than falsely attributing its I/O to a single PID.
- The user's earlier `IOAccounting=yes` changes were runtime-only;
  persistent cgroup IO accounting and service autostart remain separate
  decisions after the pilot passes. Only the collector, SSD QML, and new
  user service unit change in this step. Other pills, Waybar, and Hyprland
  startup remain untouched.

Acceptance: `systemctl --user start tensor-ssd-monitor` starts one service,
its snapshot has both SSDs and a 500 ms cadence, the popup updates through
FileView without warnings, and `systemctl --user stop tensor-ssd-monitor`
can stop background monitoring without stopping the bar. Leave it running
after testing to build a history; the rankings survive closing/restarting
`bar` but reset if the monitor service itself restarts.

## Opt-in eBPF VFS process attribution (pending live test)

The user confirmed two independent Btrfs mounts: root filesystem
`/dev/nvme0n1p3[/@]` has superblock `s_dev=33`, and the second SSD
`/dev/nvme1n1p1` has `s_dev=57`. bpftrace 0.27.1, Clang, kernel BTF,
and `kprobe:vfs_read`/`kretprobe:vfs_write` tracing are available.
Block request tracing works but many writes are attributed to kernel
workers rather than the originating application. The first VFS probe
also showed spurious huge unsigned values when failed reads were included.

- `scripts/ssd-vfs-trace.bt` attaches to `vfs_read`/`vfs_write`
  entry and return probes, attributes **positive signed** returned
  byte counts to `s_dev` + PID + `comm`, and aggregates in kernel
  over 500 ms windows. Failed/negative returns are excluded.
- `scripts/ssd-vfs-collector.py` supervises the tracer and keeps all
  observed sources in memory, listing top-five **cumulative** logical
  VFS readers and writers for each filesystem. The current 500 ms
  throughput appears alongside persistent historical names.
- These are **logical filesystem bytes**, not physical disk requests.
  Cached reads can count and asynchronous writeback may be performed
  later. Direct I/O, mmap, vectored I/O, and filesystems spanning
  multiple disks may require additional probes or mapping logic.
  This pilot uses a representative mounted filesystem per physical SSD
  and is appropriate for the observed two independent Btrfs mounts.
- The tracer requires root. To avoid running user-editable source with
  elevated privileges, verified pinned source must be copied to
  `/usr/local/libexec/tensor-ssd-vfs-collector.py` and
  `/usr/local/libexec/tensor-ssd-vfs-trace.bt` under root ownership.
  Launch a **runtime-only** root systemd transient service:
  `sudo systemd-run --unit=tensor-ssd-vfs ...`. The tracer publishes
  a root-owned snapshot under `/run/tensor-ssd-vfs/`, restricted to
  the desktop user's primary group. No permanent root unit or login
  autostart is installed in this pilot.
- The existing unprivileged `tensor-ssd-monitor.service` continues
  collecting physical SSD rates and disk usage; it reads the root
  tracer's summarized snapshot when fresh and merges matching
  `os.stat(mount).st_dev` logical filesystem rankings into its own
  `%t/tensor-ssd-status.json` snapshot. When tracing is absent or
  stale, the old cgroup-based rankings remain as fallback.
- `SsdIndicator.qml` labels the traced rankings `TOP 5 VFS READERS`
  and `TOP 5 VFS WRITERS`, retains the existing dark popup and
  physical SSD read/write rates, and clearly distinguishes logical
  per-process attribution from physical I/O.
- No BCC Python bindings are required. The previous runtime-only
  `IOAccounting=yes` configuration is not needed for the eBPF path.
  The preview does not change Waybar, Hyprland autostart, other pills,
  permanent systemd settings, or configuration backups.

Acceptance: installation verifies blobs and Python syntax, the root
transient service starts and emits fresh per-PID samples on both known
filesystems under ordinary workload, the user collector merges the data,
Quickshell loads without QML warnings, and the popup labels and ranks
individual processes rather than `user@1000 [scope]`. A failure to
attach must leave the existing unprivileged SSD monitor working; stop
the opt-in tracer with `sudo systemctl stop tensor-ssd-vfs.service`.

## Btrfs VFS filesystem ID mapping correction (pending live test)

The privileged VFS tracer was confirmed working with thousands of PID
sources and active filesystem IDs `33` and `57`. However, the
unprivileged SSD collector looked up `os.stat(mount).st_dev` and obtained
IDs `36` and `58` for the two mounted Btrfs paths. This caused both
Top 5 VFS columns to remain empty even though the tracing snapshot
included process entries for both SSDs.

Fix: cache `findmnt --kernel --target MOUNT --noheadings --output MAJ:MIN`
during the existing 30-second disk discovery, convert the kernel
major/minor pair with `os.makedev`, and use that ID to join the VFS
tracer's `s_dev` counter. For the observed mounts `0:33` and
`0:57`, this yields IDs `33` and `57`, respectively.

Do not invoke `findmnt` every 500 ms. If a mount cannot be verified,
show no guessed VFS attribution for that drive. The physical SSD
throughput and volume usage remain unchanged. No privileged tracer,
popup QML, or user service unit modifications are required. Restart
only `tensor-ssd-monitor.service` after installing the collector;
leave `tensor-ssd-vfs.service` running to preserve its cumulative
process history.

Regression tests: `shared/tests/test_tensor_quickshell_ssd_mapping.py`
checks both observed Btrfs ID mappings, nonzero major/minor conversion,
failed lookup, correct per-disk ranking join, and no leakage from an
unmatched filesystem.

## Live VFS process rankings verified; background cap correction pending

The user verified the prior Btrfs mount-ID fix on tensor with six passing
regression tests and a screenshot: `nvme0n1` showed five per-process readers
and five writers, while `nvme1n1` showed three readers and no writes.
The logs confirmed `FS ID 33` and `FS ID 57`, with
`PASS: Per-process SSD rankings connected`. The system remained at a
500 ms sample cadence.

An additional background-monitoring defect was discovered in that screenshot:
`8192 observed sources` equalled the privileged supervisor's
`MAX_SOURCES=8192` limit. The previous code permanently stopped admitting
new PID identities at this threshold. It counted every VFS filesystem,
including procfs/tmpfs and other non-SSD mounts, leading to high churn.

This patch improves long-running correctness:

- The root-owned VFS supervisor discovers mounted SSD filesystem IDs with
  `lsblk` and kernel `findmnt MAJ:MIN` **once when the tracer starts**.
  It only aggregates process events whose VFS IDs correspond to those
  filesystems, instead of storing temporary filesystems and pseudo-device
  I/O. The existing bpftrace probe remains unchanged.
- For bounded memory, a 4,096-source ceiling triggers pruning to roughly
  2,048 entries, protecting top-five cumulative readers/writers in each
  tracked filesystem. Low-value old PID identities are evicted by last
  activity so new identities are admitted. These are **session cumulative
  rankings of retained sources**, not a lossless historical audit log.
- The process snapshot reports retained/tracked source count, cumulative
  evictions, and active filesystem IDs. The unprivileged collector's status
  line calls them "tracked sources" rather than incorrectly implying a
  lifetime unique count. The 500 ms frequency, popup layout, and physical
  read/write metrics are unchanged.
- Regression tests in `shared/tests/test_tensor_quickshell_ssd_tracer.py`
  verify dynamic SSD IDs, pseudo/non-SSD exclusion, fail-closed
  discovery, cap pruning, preservation of leaders, and idle display.
- Installation changes only the root-owned Python supervisor and
  unprivileged `ssd-status.py`. The user may restart the transient
  `tensor-ssd-vfs.service` to reload the supervised script (which resets
  its session history), then restart the user SSD monitor. No systemd
  unit, QML, autostart, backup, or persistent logging changes.

Acceptance pending a live service restart and confirmation that the trace
snapshot contains only physical SSD VFS IDs and that new PID identities
continue to be counted when older records are evicted.

## Network activity pill and 500 ms background collection (pending live test)

The user requested migrating the Waybar network-speed module to Quickshell,
using the SSD module's background-snapshot architecture, and stopping the
`bar` foreground preview. The separate `bar` launcher still remains
available for manual verification; do not start it automatically and do not
alter Waybar. The preview is only stopped by an explicit command on tensor
which targets the exact `qs --path ~/.config/quickshell/tensor` process.

- `scripts/network-status.py` runs an **unprivileged 500 ms** monitor
  independent of `bar`. It reads
  `/sys/class/net/<interface>/statistics/{rx_bytes,tx_bytes,...}`,
  converts counter deltas into SI **bits/sec**, and tracks the selected
  default-route interface. Every 3 seconds it inspects `ip -j -4 route
  show default` (falling back to IPv6) and chooses the smallest route
  metric. A route/interface change or counter reset discards previous
  rate baselines to avoid displaying incorrect spikes.
- The collector publishes atomic JSON snapshots to
  `%t/tensor-network-status.json` in RAM. No root permission, eBPF,
  disk history, or network request is required. It keeps a rolling
  30-second interval of time-weighted average speeds and sampled peaks,
  current up/down speed, link status, interface name, lifetime
  rx/tx packet/error/drop counters, and data totals for the currently
  selected interface since selection.
- A new opt-in `tensor-network-monitor.service` runs the collector as
  `systemd --user`. Start it manually with
  `systemctl --user start tensor-network-monitor.service`, but do **not**
  enable login startup in this preview. It continues to run after `bar`
  is closed, analogous to `tensor-ssd-monitor.service`.
- `components/NetworkIndicator.qml` reads the snapshot through a
  Quickshell.Io `FileView` and uses the existing translucent 42px pill
  theme. The glyph `󰀂` is from Waybar's `icon.sh net`; a two-line
  `↑` upload / `↓` download value preserves the Waybar units and
  arrow directions. A matching dark hover popup displays default
  interface, link state, live speeds, 30-second averages/peaks, totals,
  packets, errors, and drops. Values represent **interface traffic**,
  not attributed per-process network traffic.
- `shell.qml` adds **one separate network pill between SSD and clock**,
  preserving the existing left pill, audio, Bluetooth, SSD, clock, and
  native power menu. No Quickshell autostart, Waybar, Hyprland, Eww,
  production service, or backups are created/changed.
- `shared/tests/test_tensor_quickshell_network.py` covers SI bit-rate
  formatting, route priority and IPv6 fallback, network absence,
  500ms counter deltas, interface/counter resets, rolling averages/peaks,
  reading sysfs counters and atomic snapshot publication.

Acceptance: a pinned installation passes Python regression tests; the
background service emits valid snapshots when `bar` is closed; the
existing SSD monitors remain active; the optional `bar` preview loads
without QML errors, shows a distinct network pill under Waybar on DP-5,
and its popup reports active interface and changing counters.

## Accelerated Quickshell migration: CPU/RAM + native workspaces (pending live test)

This preview adds two missing performance indicators and stages the center
workspace switcher without waiting for another HTML mockup. The foreground
`bar` preview was previously stopped; **do not start it automatically**.
Waybar and its separate GTK workspace-strip service remain unchanged and
available until parity is confirmed.

### System process watcher

- `scripts/system-status.py`: read `/proc/stat` and all readable
  `/proc/<pid>/stat` every 500 ms. Calculate percentage over deltas:
  100% process CPU = one busy logical CPU (processes may exceed 100%).
  Rank top ten processes by CPU ticks over a rolling five-second window.
  Identify each process by (PID, starttime), so reused PIDs do not inherit
  an older process's CPU history.
- Read `/proc/meminfo` every five seconds for memory used/available,
  cached/buffered and swap; scan readable `smaps_rollup` for PSS to
  rank the top ten RAM consumers. If inaccessible, use RSS **explicitly
  labelled RSS** for that process. PSS work is expensive; measure its
  runtime before making this a permanent session service.
- Keep 120 samples = 60 seconds of user/system CPU and total RAM
  percentage; atomic snapshots in `%t/tensor-system-status.json`.
  `tensor-system-monitor.service` is **manual start only** during
  validation. The bar reads those snapshots and never spawns the
  /proc scan itself. No root permission or persistent data files.
- `SystemIndicator.qml` is reused twice with `kind: "memory"` and
  `kind: "cpu"`; each gets an independent 42px glass pill, compact
  numeric status, a detail popover, a 60-second Canvas history chart,
  and ten PSS/RSS or CPU process rows. A click pins the popup for
  inspection, while hover previews it. The chart draws actual raw
  samples without smoothing CPU spikes into a fictional trend.
- `components/Motion.js` centralizes quick, standard, and deliberate
  durations; animations are limited to interactive state and hover
  transitions, not continuously pulsing sampled data.
- `shared/tests/test_tensor_quickshell_system.py` checks /proc stat
  parsing, PID reuse, CPU calculation, PSS vs RSS labels, meminfo and
  atomic publication. Nothing touches the existing SSD, network,
  GPU controls or Hyprland idle/hibernate behavior.

### Reactive workspace preview

- `WorkspaceStrip.qml` is a native Quickshell.Hyprland switcher for
  DP-5, anchored as a separate center **preview surface** below the
  existing GTK strip. Uses Hyprland's event-driven workspaces and
  their window counts; no `hyprctl` polling loop.
- Preserve Waybar's workspace glyph mapping (1 terminal, 2 window,
  3 browser, 4 Steam, 9 Apple, generic dot) and saved order from
  `~/.local/state/waybar-workspaces/order.json`, with workspace 10
  first when the saved list is empty. On hover, show workspace number
  instead of icon. The active workspace has a restrained animated
  highlight; urgent workspaces use a warning tint.
- Click an existing workspace or `+` to focus a workspace via the
  Hyprland 0.57 **Lua dispatcher**, first focusing DP-5. `+`
  chooses the lowest unused positive ID except 10, matching the
  existing GTK strip's workspace creation strategy.
- Important gaps before replacing the GTK strip: reorder via drag
  and drop, explicit workspace-close confirmation, close-event empty
  workspace recovery, and final multi-monitor/focus regression testing.
  These are **not** claimed implemented. No GTK strip disabling or
  Waybar removal until those behaviors pass.

### Pilot installation and acceptance

Install the new Python collector, shared QML/JS components, user service,
and revised `shell.qml` from one pinned Git revision after verifying
Git blob SHAs. Run unit tests first. Start
`systemctl --user start tensor-system-monitor.service` manually,
verify a fresh snapshot and 500 ms sampling while `bar` is stopped,
then explicitly launch `capture bar` for visual testing.

Check CPU and RAM values, ten process rows, chart rendering, click
pinning, native workspace selections, primary-monitor targeting,
and QML/runtime warnings. The old Waybar and workspace-strip services
must remain operational throughout testing. No backups; Git is the
version history. Make permanent startup changes only at cutover.

## Preview follow-up: tray, temperatures, and workspace visibility (pending live test)

User screenshot (December 9): the preview correctly shows Bluetooth, audio, SSD,
memory, CPU, network, and clock, but only a subset of workspace icons compared
with the GTK strip above it. User also requested background application tray
icons beside Bluetooth and temperatures for both CPU and GPU.

- Add `components/TrayIndicator.qml` before Bluetooth in the right-side
  preview. It observes `Quickshell.Services.SystemTray.SystemTray.items`
  and uses the items' actual StatusNotifier icons. Left-click activates
  apps, right-click opens their native context menu when available,
  middle-click invokes secondary activation. Native menus require
  `//@ pragma UseQApplication` at the top of `shell.qml`. Only apps
  implementing the StatusNotifierItem protocol are displayed; ordinary
  background processes without a tray item do not get invented icons.
- Show the CPU temperature from the already tracked `k10temp` readout
  alongside the CPU usage percentage without adding any new CPU polling.
- Add a distinct RTX 5070 `GpuIndicator.qml` near CPU with temperature
  and utilization in the pill and VRAM information on hover. The existing
  unprivileged CPU/RAM collector now queries `nvidia-smi` every five
  seconds, but **only if** `hyprctl -j monitors` verifies that at least
  one Hyprland monitor has DPMS enabled and is not disabled. If the
  display state cannot be verified, the GPU poll is skipped. This avoids
  deliberately preventing the GPU reclamation/visual standby lifecycle
  from completing. The fallback state is explicit, not a fabricated 0°C.
- For the native `WorkspaceStrip.qml`, do not filter workspace visibility
  solely via `ws.toplevels.count`: on this Hyprland 0.57/Quickshell 0.3.2
  combination that can drop otherwise existing workspaces. Show all
  enumerated positive-ID workspaces on DP-5. Refresh workspace/monitor
  and toplevel data after a debounced Hyprland socket event. Add a
  restrained selected-workspace underline. Existing saved workspace order,
  Lua focus dispatch and GTK backup strip remain unchanged.
- Add three regression tests for the NVIDIA standby guard:
  standby skips nvidia-smi, awake displays permit a valid temperature
  query, and unavailable Hyprland state fails closed.
- All changes remain confined to the preview branch. No Waybar removal,
  GTK strip shutdown, Hyprland autostart, session service enablement,
  backup copies, or permanent system settings. The GPU module is preview
  monitoring only, not an alternative to the GPU lease manager.

Acceptance: fetch all pinned revisions, run system Python tests, install
the QML and revised user collector, restart only
`tensor-system-monitor.service`, then manually `capture bar`.
Confirm app tray icons next to Bluetooth (where available), CPU die
temperature displayed with CPU%, GPU die temperature + utilization
without GPU wake during DPMS standby, and workspace icon parity with
the older GTK strip. Inspect runtime console for QML warnings or
duplicate StatusNotifier watchers before considering Waybar cutover.

## Network pill width stability (pending live check)

The user verified app tray, CPU/GPU temperatures and overall Quickshell
preview, but reported that network-rate spikes made the entire right-hand
bar shift horizontally. The cause was
`NetworkIndicator.qml: implicitWidth: labels.implicitWidth + 26`,
which resized every time the network text changed width (Kb/s, Mb/s,
Gb/s, and offline). Since the whole bar is anchored to the right, every
other module moves when this indicator's width changes.

Fix only `NetworkIndicator.qml`: reserve a fixed 184px pill width,
allocate a 122px rate column, right-align both upload/download lines,
and elide exceptionally long values rather than resizing the pill.
The 500ms network collector, snapshot schema, popup size, Waybar,
workspace strip, and autostart remain unchanged.

Acceptance: saturate network throughput while the preview is running
and verify that both the network pill's bounds and its neighbours
stay in place as rates cross Kb/s, Mb/s and Gb/s.

## Compact network rate alignment (pending visual verification)

User found the original 184px fixed network pill too padded. The issue was
not the need for a fixed width, but the 122px right-aligned text block.
Replace it with a stable **144px** pill and three narrow columns per row:
12px arrow, 42px numeric value, 31px SI unit, with 3px gaps.
Separate numeric and unit columns preserve alignment when rates change
from Kb/s to Mb/s and Gb/s without introducing blank trailing space.
Offline is indicated by a dimmed icon and an em dash in the number column.
No collector, popup, startup, or other bar module changes.

## Network pill density adjustment (pending screenshot)

The fixed 144px network pill still looked oversized compared with Waybar.
Keep the 500 ms sampling and stable columns but narrow the text layout:
6px icon-to-rates gap, 2px arrow/number/unit gaps, 10px arrow column,
28px numeric column, and 27px unit column. Size the overall pill to
the fixed intrinsic row width plus 14px (7px per side). Because rate
column widths are explicitly set, changes in Kb/s, Mb/s or Gb/s do not
resize the parent bar. Do not modify the collector or other modules.

## Unified icon palette: hardware indicators (pending live preview)

The user asked for better-looking icons after the compact network-rate
layout stabilized. An audit against Nerd Fonts 3.5.1 glyphnames.json
showed semantic mismatches: CPU had `md-memory`, SSD showed
`md-folder_home`, and Ethernet displayed `md-access_point_network`.
Bluetooth and RAM also used glyphs from other icon families.

New `components/Icons.js` is a QML JavaScript shared library holding
verified Material Design Icons symbols and codepoints. The six existing
hardware components now import it: Bluetooth, audio, SSD, CPU/RAM,
GPU and network. UI glyphs use a common 18px font size with the existing
JetBrainsMono Nerd Font; no font installation or SVG dependencies. CPU
uses `md-chip`, RAM `md-memory`, SSD `md-harddisk`, GPU
`md-expansion_card_variant`, and wired Ethernet `md-ethernet`.
Bluetooth and Ethernet switch to corresponding off icons when unavailable.
Audio keeps its existing headphone/speaker/mute state-dependent behavior,
now using shared icon tokens.

Do not replace application-provided StatusNotifier tray images, custom
workspace app glyphs, or the Arch brand symbol. No collector, session
service, Waybar, Hyprland, autostart or popup behavior changes.

`shared/tests/test_tensor_quickshell_icons.py` checks verified codepoints,
all six imports, and unmodified native tray icon binding. Acceptance:
install pinned files, run tests, launch `bar`, verify consistent visual
weight and no QML symbol/font errors in the current preview.

## Workspace icon refinement (pending live preview)

After the hardware palette moved to Material Design glyphs, the user
requested improved virtual-desktop icons. These represent **stable workspace
identities**, not transient app focus; the original GTK strip is preserved
as the semantic reference. `components/WorkspaceIcons.js` defines:

- 1 terminal → `md-console` instead of an unrelated FontAwesome terminal;
- 2 notes → `md-note_edit` (same role as existing GTK strip);
- 3 Firefox → original Firefox brand glyph;
- 4 Steam → original Steam brand glyph;
- 9 Apple → original Apple brand glyph;
- unspecified desktops → `md-view_grid`, replacing a generic dot;
- create button → `md-plus`, visually consistent with other controls.

Glyphs are Nerd Font 3.5.1 codepoint-verified. `WorkspaceStrip.qml` now
imports the shared registry and uses 18 px icons with the existing fixed
37x34 px button geometry, hover-to-workspace-number, selected underline,
and animations unchanged. No live app icon lookup is added in this phase:
constantly changing desktop identity would undermine muscle memory and
may make the switcher harder to scan. The brand icons intentionally remain
identifiable rather than forcing them into an unrelated shape family.

`shared/tests/test_tensor_quickshell_workspace_icons.py` verifies the
mapping, import, hover numbers, click actions and unchanged underline.
Only `WorkspaceStrip.qml`, `WorkspaceIcons.js` and gitignore/docs
are modified. No Waybar, GTK strip, autostart or workspace order changes.

Acceptance: install pinned sources and run tests; manually `capture bar`,
visually assess rendering of the notes glyph, Steam/Firefox/Apple brands,
generic workspace icon, and plus button at 18px, with clicks and hover
numbers unchanged.

## Dynamic monochrome app icons per workspace (pending live verification)

The user requested an app-aware center workspace switcher: if Ghostty and
ChatGPT have windows on one workspace, show both application icons there,
in black/white, and update them as apps move, open, or close.

- `WorkspaceApps.js` gathers the `Hyprland.toplevels.values` for each
  visible DP-5 workspace by its `workspace.id`. It uses Hyprland's
  `lastIpcObject.class` (and Wayland appId as fallback) as the app
  identity, deduplicating multiple windows of the same class into one
  icon. It exposes desktop-entry candidate IDs, including Ghostty and
  ChatGPT aliases.
- `WorkspaceStrip.qml` snapshots each workspace's app list whenever
  the existing 170ms-debounced Hyprland raw event handler refreshes
  workspaces, monitors and toplevels. Resolve each app's real desktop
  entry icon with `DesktopEntries.heuristicLookup`, then
  `Quickshell.iconPath`; absolute desktop icon paths use `file://`.
  No custom app logo reimplementation, disk scanning loop, or polling
  daemon is added.
- `MonochromeAppIcon.qml` uses Qt 6 `QtQuick.Effects.MultiEffect`
  with full brightness and full colorization to render actual icons as
  neutral white/grey alpha silhouettes, with the original multicolor
  textures hidden. Missing or loading icons show a readable initial.
- Show up to three distinct app icons per desktop, followed by
  `+N` for additional apps. Width increases to accommodate multiple
  icons and decreases when apps leave. Empty desktops retain
  the stable `WorkspaceIcons.js` glyph; hover always shows workspace
  number, and active underline / Lua dispatch / saved order remain.
- The existing Waybar/GTK strip remains untouched for comparison.
  Drag reorder and workspace close are still not ported; no changes to
  its systemd unit, Quickshell autostart, or session services.
- `shared/tests/test_tensor_quickshell_workspace_apps.py` validates
  the source wiring, monochrome effect, hover and click invariants,
  and, when Node.js is available, actual helper behavior for two
  Ghostty windows + ChatGPT, app movement, duplicate suppression,
  cross-monitor filtering and icon alias candidates.

Acceptance: install pinned files, run tests, then run `capture bar`.
On DP-5, open Ghostty and ChatGPT in the same workspace; both
monochrome app icons should appear. Move ChatGPT to another workspace
and verify it moves; close Ghostty and verify it disappears. Inspect
console for QtQuick.Effects module or icon resolution warnings. If
some apps show initials instead of icons, inspect their Hyprland
window classes and .desktop IDs and add a targeted lookup alias.

## Fix: washed-out app icons (user screenshot December 9)

The first dynamic implementation used `MultiEffect` with
`brightness: 1.0` and `colorization: 1.0` to try to make app icons
solid white silhouettes. User's before/after screenshot showed a
functional workspace strip but app icons rendered as **white squares
and circles**, obscuring Firefox, Steam and the other logos. This is
a luminance/contrast issue, not evidence that the workspace event
listener failed. Many actual .desktop icons have opaque backgrounds,
so pure white tinting erases all dark foreground detail.

Change only `MonochromeAppIcon.qml`: replace those two forced tint
effects with Qt 6's standard `MultiEffect { saturation: -1.0 }`.
Full desaturation removes color while preserving light/dark
differences, alpha, recognizable logos and application counts.
Source images stay invisible behind the effected copy, and the
existing loading/missing icon initial fallback is retained. No
changes to `WorkspaceApps.js`, `WorkspaceStrip.qml`, Waybar or
Hyprland dispatch. Tests now explicitly reject 100% brightness/tint.
Live rendering still needs testing on Tensor's Qt driver.

## Workspace screenshot adjustment: phantom Steam and icon scale (Dec 9)

The user compared GTK and Quickshell strips in a screenshot. Quickshell
rendered a Steam logo on workspace 4 even though Steam was not open
there. This was not a false assignment from the live toplevel query:
`WorkspaceStrip.qml` deliberately fell back to the old
`WorkspaceIcons.glyph(4)` whenever `apps.length === 0`, and that
old static mapping was Steam. Now any workspace with zero detected
application windows displays its numeric ID with subdued opacity,
not an implied application icon. `WorkspaceIcons.js` retains only
the create-workspace glyph. Hover and active selection continue to
display ID and underline, respectively. `WorkspaceApps.js` still
deduplicates live applications by Hyprland workspace and class.

The actual application icons are enlarged from 18 to 21px (with a
48px source request for good resampling), the dynamic workspace button
width accounts for 21px icons, and Qt `MultiEffect` retains full
desaturation (`saturation: -1.0`) with increased luminance contrast
(`contrast: 0.65`). This is neutral high-contrast monochrome, not
the previous full-white tint which erased detail on opaque backgrounds.
It is intentionally not a binary-only shader, which could reduce
recognizability of detailed app logos at 21px.

Updated both workspace regression suites to reject old static app
fallbacks and verify enlarged monochrome icons. Still pending live
rendering and runtime QML validation; this phase does not touch
window routing, the GTK strip, Waybar, or autostart.

## Exact app icon mapping based on Tensor's live Hyprland dump (Dec 9)

The user provided `hyprctl -j clients` plus desktop-entry metadata.
Actual DP-5 windows were Ghostty + ChatGPT on workspace 1, Proton Mail
on 3, `steam_app_431960` on 4, and `steam` on 5. Workspace 10
SonoBus belongs to DP-3. Thus Steam's two indicators correspond to
**different programs**: `431960` is Wallpaper Engine on Steam, while
`steam` is the Steam client. The earlier assumption that workspace
4 showed a phantom app was incorrect after live diagnostics.

New mapping in `WorkspaceApps.js`: prefer exact desktop IDs
`com.mitchellh.ghostty`, `chatgpt`,
`proton-mail_proton-mail`; keep a separate Steam game path
`steam_icon_<id>` and NEVER silently alias `steam_app_<id>` to
the Steam client. The game tries its own icon through the desktop
theme and fallback local Steam librarycache files, including
`~/.local/share/Steam/appcache/librarycache/<id>_icon.jpg`.
`DesktopEntries.byId()` now precedes fuzzy heuristic lookup, and
`MonochromeAppIcon` retries multiple candidate URLs on a failed
image decode. For Wallpaper Engine an unavailable icon falls back
to initial W rather than a misleading Steam logo. Proton Mail's
exact Snap desktop entry points to an SVG under
`/var/lib/snapd/snap/proton-mail/current/meta/gui/icon.svg`.

The app icons have grown from 21 to 25 px and source image requests
from 48 to 64 px; the effect zoom is 1.07. Keep neutral monochrome
(`saturation: -1.0`, `contrast: 0.65`) so opaque logos retain
readable internal contrast. One icon per distinct window class.
The GTK workspace strip and Quickshell workspace activation, saved
order, and startup remain untouched.

Tests include the exact observed classes, launcher alias candidates,
separate Steam game/client identity, Steam cache candidate path,
workspace membership, deduplication, window moves, and the icon
renderer size/source retry. Pending on-host runtime/QML tests and
visual confirmation.
