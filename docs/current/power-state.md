# Desktop power state

Run `power-state` on Tensor (SSH works) to print `HIBERNATE=0|1` and `CAFFEINATE=0|1`. `power-state get NAME` prints one value. The desktop user can run `power-state set NAME=VALUE`; an assignment in a shell alone does not change the machine.

- `HIBERNATE=1` means visual standby is active, entering, or still needs recovery. `hibernate status` distinguishes these states. This is not kernel hibernation, and DPMS can be off independently.
- `CAFFEINATE=1` makes the existing five-minute, media-aware idle rule lock only. `CAFFEINATE=0` allows automatic visual standby. It does not prevent an explicit request to enter standby.
- Ctrl+L requests standby recovery when a marker is present. Otherwise it asks Hyprland to wake outputs that report DPMS off, without unlocking or restarting desktop applications.
- Ctrl+L from visual standby and `hibernate resume` center the pointer on the
  awake 3440×1440 display, including if it reconnects during wake.
- From SSH, run `~/.local/bin/standby-key ctrl`. `power-state logs --follow`
  follows timestamped power-state, Hypridle and hyprmoncfgd events in one stream.
  Hyprmoncfgd can turn DPMS off again when it treats a reconnect during wake
  as a link flap during sleep. The shortcut checks that outputs stay on and
  sends bounded retries if they don't. It starts the production Quickshell bar
  once the outputs settle, without restarting an already-active bar.
- SwayNC receives one notice when caffeinate turns on or visual standby fully
  enters. Check notification history after wake if the display was already off.
- After Ctrl+L, Wallpaper Engine verifies its layer on each awake output. A
  renderer whose layer stays missing is replaced without restarting healthy
  renderers. Inspect `journalctl --user -u wallpaper-engine-sync.service -b`.

`system/systemd/system/power-state.path` watches both markers. `power-state.service` publishes `/run/power-state/env` for local readers other than the desktop owner. Logs are available via `journalctl -u power-state.service -b`. Ops owns deployment; this repository is a reviewed snapshot.

The live GPU scheduler has `USER`, `IDLE` and `ACTIVE` (not `OFF`). A confirmed
standby makes it `IDLE` unless a managed job holds the GPU. The merged power log
includes GPU state, VRAM reclaim and job claim/finish events. `power-state gpu-jobs`
lists durable receipts, optionally filtered by `--kind tts_wav`, `mineru_pdf`,
`qwen_chat` or `embedding_batch`. Unmanaged model calls have no FIFO receipt.
