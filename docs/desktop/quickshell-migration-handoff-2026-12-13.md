# Tensor Quickshell migration — full handoff (2026-12-13)

**HISTORICAL PREVIEW HANDOFF — superseded by [the 2026-12-13 Quickshell production baseline](quickshell-production-baseline-2026-12-13.md).** This document is the latest status and next-action queue for the long Tensor Quickshell migration project. Do not confuse **committed**, **installed**, **unit-tested**, and **visually confirmed**. Begin with Task 1 below.

## Goal, sources and constraints

- **Goal:** replace Waybar, the separate GTK workspace strip and remaining Eww widgets with a single polished, fast, animated Quickshell shell. Keep **iStat Menus-like information density**, accurate CPU/RAM/SSD/network/GPU process/sensor statistics and a real-time, app-aware workspace switcher. The user wants **crisp, unified monochrome app icons**, high usability, purposeful animations and dark/clear glass, *not* a generic gradient-heavy dashboard.
- **Public repo:** [iragonforce/tensor](https://github.com/iragonforce/tensor), active branch **`feat/quickshell-clock-preview-20261208`**. **Verified baseline branch head before this handoff was committed:** `f3c1e76c5a453dd09dd12779bf61a6c7f65e7894`. New work must check the current branch head. Private `iragonforce/ops` remains the authoritative operational/deployment repo. The public snapshot README explicitly says **do not auto-deploy**.
- **Host:** `tensor` — Arch Linux, Hyprland 0.57.x Lua configuration, Quickshell **0.3.2-1.1** rebuilt for Qt **6.12.1**. Primary display `DP-5` 3440×1440; secondary `DP-3` portrait. Pilot is deliberately DP-5 only. Waybar stays at y=8–57; Quickshell preview surfaces start at `top: 69`, with no exclusive zone.
- **Local sources:** `~/.config/quickshell/tensor/shell.qml`, `components/`, `scripts/`; `~/.config/systemd/user/`; launcher `~/.local/bin/bar`. Run preview with **`capture bar`** (the user's `capture` helper records command output). Stop **preview only** with `qs kill --path "$HOME/.config/quickshell/tensor"`. Do not stop the existing Waybar/GTK workspace strip during preview work.
- **User's strict version-control rule:** **no backup copies** (`.bak`, timestamped, etc.). Only Git/GitHub tracks file history. Verify existing live Git blob SHA first, stage pinned GitHub blobs in `mktemp -d`, verify new SHAs, run regression tests, then install. Stop if a live file is unexpectedly modified. No unapproved systemd/autostart, production bar, GPU standby or service changes.
- **Dependencies on tensor, user-verified:** `python-pillow 13.0.0-1`, `qt6-svg 6.12.1-1`, `librsvg 2:2.63.4-1`, `imagemagick 7.1.2.37-1`, commands `rsvg-convert`, `magick`, `convert`; Node.js v26 previously used for tests. Do not install more packages for the next icon task.

## What has already been implemented

| Feature | Status and evidence | Files / behavior |
| --- | --- | --- |
| Shell foundation | **Installed and user-verified**: clock, combined Arch logo + active title pill, left-click native power menu, outside-click/Escape dismissal, Bluetooth and audio indicators. Power menu was migrated from Eww for the preview. Earlier Qt mismatch and stray Qt6ct / `mtx` font warnings were investigated and preview subsequently loaded without warning. | `shell.qml`; `components/{Clock,LeftPill,ArchLogo,ActiveWindow,PowerMenu,BluetoothIndicator,AudioIndicator}.qml` |
| SSD | **Installed, user-verified** two NVMe drives, 500 ms refresh, physical read/write and top-five per-process VFS read/write rankings. | `components/SsdIndicator.qml`; `scripts/{ssd-status.py,ssd-vfs-collector.py,ssd-vfs-trace.bt}`; user `quickshell-ssd.service` and a root-owned VFS tracer `tensor-ssd-vfs.service`. Recheck live status before assuming active. |
| Network | **Installed** traffic metrics, 500 ms, stable compact upload/download layout; final traffic-spike no-jitter acceptance not conclusively documented. Went from too-wide 184px/144px pills to tight fixed subcolumns for arrow/number/`Kb/s`-`Mb/s`-`Gb/s`. | `components/NetworkIndicator.qml`; `scripts/network-status.py`; `quickshell-network.service`. Avoid reintroducing excessive blank space or bar width changes. |
| CPU/RAM | **Installed, tests passed**. CPU sampled ~500ms with 60s graph and top 10 process CPU rates; memory includes available/used/swap, top 10 by proportional PSS where accessible (RSS fallback clearly labeled), costly process scan ~5 s. User reported CPU 31.7% and 56.4°C on installation. | `components/SystemIndicator.qml`, `scripts/system-status.py`, `quickshell-system.service`. |
| GPU | **Installed, verified readings** of RTX 5070 temperature/utilization/VRAM; user reported GPU 33% and 51.7°C. | `components/GpuIndicator.qml`; system collector queries `nvidia-smi` no more than every 5s **only when Hyprland verifies display awake**. Never defeat GPU/VRAM visual standby with extra polling. |
| Native tray | **Installed and verified** background app StatusNotifier icons next to Bluetooth, activation and context menus. These are icons of apps exposing a tray entry, not all processes. | `TrayIndicator.qml` and `//@ pragma UseQApplication` in `shell.qml`. |
| Unified hardware glyphs | **Installed** Material Design Icons backed by Nerd Fonts for CPU/RAM/SSD/GPU/network/audio/Bluetooth. | `components/Icons.js` shared registry, consistent ~18px. Do not replace authentic app tray icons. |
| Workspace navigator | **Installed and user-tested in screenshots** beneath GTK strip: reactive DP-5 workspaces, click-to-focus using Hyprland Lua dispatcher, `+` add workspace, active/urgent highlights, hover workspace ID, saved order. | `components/WorkspaceStrip.qml`, `Motion.js`, `WorkspaceIcons.js`. Still lacks GTK parity for drag reorder, close confirmation and empty workspace recovery. |
| Dynamic workspace app icons | **Earlier 25px implementation installed and visually tested**: one icon per distinct app, max 3 plus `+N`, updates from Hyprland toplevels, exact desktop entry icon lookup. Correct app identity confirmed but icon sizes/backgrounds looked visually inconsistent. | `WorkspaceApps.js`, `WorkspaceStrip.qml`, `MonochromeAppIcon.qml`. Previous all-white tint destroyed internal icon detail; grayscale `saturation: -1` and contrast retained shapes but did not normalize vendor artwork. |
| Latest unified **28px badge / icon normalizer** | **COMMITTED ONLY; NOT YET INSTALLED OR LIVE-VERIFIED by user.** New 28px rounded badge, batch CPU icon preprocessing, normalized/cached 96px RGBA PNG. Synthetic fixture tests passed during development; the user has only run the dependency preflight, not the latest install. | Baseline commit `f3c1e76c`. **This is Task 1 below**. |

### SSD attribution pitfalls already solved

The initial cgroup `io.stat` approach only exposed coarse `session-2.scope` / grouped user accounting across hundreds of PIDs—not the individual apps requested. `bpftrace` with root-visible VFS tracing enabled per-PID logical read/write attribution; device-level block tracepoints often showed kernel workers instead of the originating app. Final validated Btrfs mapping in that run: `nvme0n1` → `/` (FS ID 33), `nvme1n1` → `/home/iragonforce/data` (FS ID 57). **Do not hardcode filesystem IDs across boots.** Physical NVMe rates and logical VFS per-process activity are separate quantities. The working screenshots showed `demux`, `elephant`, and other real processes. Keep that whole pipeline, stable ranking/history and clear units.

### Exact workspace app identities from tensor diagnostics

These **live `hyprctl -j clients` observations** corrected earlier guesses:

| Workspace/monitor | Class | Actual app / icon source |
| --- | --- | --- |
| DP-5 / 1 | `com.mitchellh.ghostty` | Ghostty — `com.mitchellh.ghostty.desktop`, `Icon=com.mitchellh.ghostty` |
| DP-5 / 1 | `Chatgpt` | ChatGPT — `chatgpt.desktop`, `Icon=chatgpt` |
| DP-5 / 3 | `proton-mail` | Proton Mail — `proton-mail_proton-mail.desktop`, Snap SVG `/var/lib/snapd/snap/proton-mail/current/meta/gui/icon.svg` |
| DP-5 / 4 | `steam_app_431960` | **Wallpaper Engine**, Steam app/game 431960 — *NOT* the Steam client |
| DP-5 / 5 | `steam` | Steam client — `steam.desktop`, `Icon=steam` |
| DP-3 / 10 | `SonoBus` | Secondary monitor; excluded from DP-5 workspace strip |

Important: Steam-looking icons on workspaces 4 and 5 were **two different apps**, not a duplicated process error. Separately, a historical static fallback wrongly displayed a Steam emblem for an empty workspace; that fallback was removed. An empty workspace now shows its ID. Preserve the exact per-app lookup logic in `WorkspaceApps.js` (latest blob `0a60afacd3dc0067ffa33080cedefcecd009aeb9`).

## Precise CURRENT checkpoint: newest icon normalization awaiting live install

Baseline commit `f3c1e76c5a453dd09dd12779bf61a6c7f65e7894`. These are the files/expected Git blob SHAs for the newest source (recheck after future edits):

| Repo path (under `user/.config/quickshell/tensor/` unless noted) | Baseline blob SHA |
| --- | --- |
| `components/WorkspaceStrip.qml` | `8a9a461117d585d0c20e3c1c0f4ea3f6aa5c1913` |
| `components/MonochromeAppIcon.qml` | `c470846dab0d3021bbc559a9895b5399816ff312` |
| `scripts/normalize-workspace-icons.py` | `ca1db52f6f4c0a182f42acbd1a2baba84a69ade9` |
| `components/WorkspaceApps.js` (unchanged) | `0a60afacd3dc0067ffa33080cedefcecd009aeb9` |
| `shared/tests/test_tensor_quickshell_workspace_apps.py` | `9f6c39368560ddb94c893feaee25d28845930530` |
| `shared/tests/test_tensor_quickshell_icon_normalizer.py` | `68dcd1e834c4320aec0aa9ebc0d463f251294d4c` |

Earlier installed hashes confirmed in the chat:
- `WorkspaceStrip.qml` `d813458c8f907827d8576e7d71de5c4a49a9e811`;
- `MonochromeAppIcon.qml` `91dcad6dde6fd09fdd253ba5875de9dfc0b565f7`;
- `WorkspaceApps.js` `0a60afacd3dc0067ffa33080cedefcecd009aeb9`;
- `normalize-workspace-icons.py` **absent** before the newest installer.

The new flow does **not** alter Hyprland window tracking: `WorkspaceStrip.qml` debounces new app-identity sets, launches **one shared QML Process** for a batch of new apps, caches results via the Python script under `$XDG_CACHE_HOME/tensor-quickshell/workspace-icons/` or `~/.cache/tensor-quickshell/workspace-icons/`, and shows normalized PNGs in a consistent 28×28 translucent rounded badge. It reads local SVGs/PNGs and desktop entries, uses `rsvg-convert` + Pillow to normalize to a 96px transparent canvas with ~78px optical area, conservatively removes only simple flat background plates, preserves transparent cutouts and complex greyscale logos, and atomically caches images by source bytes/class. No per-frame generation, network fetches, root access or GPU use. Vendor image assets are **not** committed.

**Real-world risks still to test:** Qt/Quickshell version compatibility of `Process.exec` and `StdioCollector.onStreamFinished`; Snap icon SVG and theme resolution; QML image reload as a cache file is created; source metadata with dynamic changes; excessive icon-theme scans on cold cache; CPU/time cost; repeat batches during workspace moves; empty/failed images, washed-out opaque plates, inconsistent optical sizes. Synthetic Python tests cannot establish live QML/visual correctness.

See: [workspace icon design and implementation plan](quickshell-workspace-icon-normalization-plan.md) and [chronological Quickshell pilot notes](quickshell-clock-pilot.md). **Some older sections of the chronological log were superseded** (static/18px/21px/25px icon specifications).

## NEXT ACTIONS — do these in order

### Task 1 — P0: Install, test and visually validate the 28px normalizer [NOT DONE]

1. Reopen current GitHub source and compare live installed file SHAs to the earlier hashes above. Use the **pinned installer from the preceding chat** (or reconstruct an equivalent staged, hash-verified installer from baseline commit). Stage in the **exact repository layout** `$stage/user/.config/quickshell/tensor/components/`, `$stage/user/.config/quickshell/tensor/scripts/` and `$stage/shared/tests/`.
2. **Previous installer bug to avoid:** a prior script downloaded to `$stage/components/` while tests imported from `$stage/user/.config/quickshell/tensor/components/`, causing four `FileNotFoundError`/Node `ENOENT` errors. Correcting the staging structure made all **4 tests pass**. Preserve this structure.
3. Run `python3 test_tensor_quickshell_workspace_apps.py` and `python3 test_tensor_quickshell_icon_normalizer.py` against staged source; only after they pass, stop **preview only**, install the **three** updated component/script files and verify post-install Git hashes. Do **not** touch Waybar, GTK workspace strip, system services or autostart.
4. Launch **`capture bar`**, inspect QML stdout, check icon cache PNGs and compare screenshots: WS1 Ghostty + ChatGPT, WS3 Proton Mail, WS4 Wallpaper Engine distinct from WS5 Steam. Icons must be readable, visually consistent, and not shrink into white/black circles or generic initials. Test app moves/close/open and warm-cache behavior.
5. If failures appear, diagnose **specific QML warnings, generated PNGs, app source resolution, cache and workload**. Do not keep incrementally increasing contrast/size without evidence. Roll back only the preview files from their verified previous Git blobs if necessary; **no backups**.

### Task 2 — P1: Finish polished workspace switcher parity and icon treatment [PENDING]

- Normalize troublesome apps with targeted symbolic/curated icon extraction while retaining recognizable marks; avoid shipping copyrighted icon art. Keep monochrome and same optical size.
- Port GTK workspace strip features **not implemented**: drag/drop reordering, workspace close confirmation, empty workspace recovery; verify the saved order file `~/.local/state/waybar-workspaces/order.json`, and monitor-local focus behavior. Don't create competing persistence.
- Test deduplication, updates on moves, multiple windows, minimized/hidden state, app icons entering/exiting, plus button, hover-to-number, selected underline, DP-3 exclusion.
- Finish purposeful workspace animations (enter/exit, position, focus, hover, creation/removal); central timing `Motion.js`: quick **140ms**, standard **190ms**, deliberate **260ms**. Avoid motion that makes the entire strip jump.

### Task 3 — P1/P2: Complete iStat-like monitoring and popovers [PENDING]

- Keep graphite/dark clear-glass appearance, readable hierarchy, tabular numbers, meaningful graphs, accurate units, useful process lists. The previous user rejected generic overly-rounded cards, saturated neon gradients, gratuitous animation and “vibe-coded” SaaS dashboard presentation.
- Validate CPU top 10 process CPU time (100% means one logical CPU), RAM top 10 PSS/RSS fallback and collection overhead, GPU temp/load/VRAM without waking idle hardware; consider GPU process details only if reliable.
- Preserve SSD root VFS attribution to **per-process** top-five per drive; distinguish physical vs logical throughput and retain historical ranking. Check root tracer and per-filesystem mapping after boot.
- Validate network compact arrow/rate/unit alignment through real Kb/s→Mb/s spikes, offline states and no bar reflow. Per-process network attribution is **not** established by existing interface metrics; do not present it as if implemented.
- Verify snapshot staleness, process stability, popup hover/focus behavior, multi-monitor geometry, CPU cost, and QML errors.

### Task 4 — P2: Complete shell interactions and the animation/design system [PENDING]

- Review tray app menus, Bluetooth, audio, SSD, CPU/RAM/GPU/network popovers, active title, clock and power menu behavior, click-away/Escape, consistent typography/icons, focus.
- Unify motion and dark Stillwater glass design across Quickshell where appropriate. User wants additional polished animations, but transitions should aid comprehension and not obscure metrics.
- Avoid duplicate status-notifier watchers, QML polling subprocesses and Qt warnings. Do not regress screenshot automation, PowerMenu, GPU standby/hibernate lifecycle, RGB services or other Tensor desktop integrations.

### Task 5 — P3: Safe Waybar/GTK/Eww production cutover [NOT STARTED]

- **Not the next action.** First achieve feature and interaction parity, visual acceptance and acceptable performance. Get explicit approval before changing autostart, disabling systemd services or stopping the legacy bar/workspace strip.
- Compare layouts at identical display geometry, avoid double indicators, reconcile native power menu/Eww widget duplication, validate logout/restart behavior and planned Git-based rollback.
- Keep operational changes and deployment inventory in the private `ops` repo where required. Public `tensor` contains only reviewed snapshots, not secrets.

## Quick start for the next ChatGPT

> Continue the Tensor Quickshell migration from `docs/desktop/quickshell-migration-handoff-2026-12-13.md` on `iragonforce/tensor` branch `feat/quickshell-clock-preview-20261208`. **Read that handoff and current code before acting.** The 25px dynamic icons were installed/tested, but the 28px icon normalization/badge pipeline at baseline `f3c1e76c` is committed **without user installation confirmation**. Begin Task 1: hash-verify/stage, run Python/Node tests, install only the three preview files, launch `capture bar`, inspect QML warnings and screenshots. Preserve Waybar and GTK strip; don't change autostart; no local backups.

### Read-only host checks

```bash
git hash-object ~/.config/quickshell/tensor/components/{WorkspaceStrip.qml,MonochromeAppIcon.qml,WorkspaceApps.js}
if [ -f ~/.config/quickshell/tensor/scripts/normalize-workspace-icons.py ]; then
  git hash-object ~/.config/quickshell/tensor/scripts/normalize-workspace-icons.py
else
  echo "normalizer absent"
fi
systemctl --user is-active quickshell-ssd.service quickshell-network.service quickshell-system.service || true
systemctl is-active tensor-ssd-vfs.service || true
hyprctl -j clients | jq -r '.[] | select(.workspace.id > 0) | "WS \(.workspace.id) \(.class) monitor=\(.monitor)"'
```

**Source provenance:** GitHub files and branch baseline verified 2026-12-13; live process/screenshot states come from user's earlier diagnostics. No claim of direct SSH access or installation of `f3c1e76c`.


### Service naming update (2026-12-13)

Collector service filenames have been renamed to `quickshell-{system,ssd,network}.service` on the liquid-glass preview branch. The original handoff predated the rename; follow the latest preview branch and the Git-pinned migration process when installing units. Snapshot filenames and collectors are intentionally unchanged.
