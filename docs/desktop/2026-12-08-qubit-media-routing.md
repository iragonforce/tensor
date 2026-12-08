# SonoBus-aware media keys: Tensor → Qubit

Verified working on Tensor on 2026-12-08. This document records a public, reviewed configuration **snapshot**, not an automatic deployment. The private `iragonforce/ops` inventory remains authoritative for infrastructure and deployments.

## Behavior

| Tensor keyboard key | When both SonoBus applications are running and qubit's media session is available | Otherwise |
| --- | --- | --- |
| `F7`, `XF86AudioPrev` | Previous track on qubit | Tensor's previous track |
| `F8`, `XF86AudioPlay`, `XF86AudioPause` | Play/pause on qubit | Tensor's play/pause |
| `F9`, `XF86AudioNext` | Next track on qubit | Tensor's next track |

The local SwayOSD shortcut behavior remains in place for `F7`–`F9`; `XF86Audio*` shortcuts retain the prior locked-key and plain playerctl behavior. Other function keys are unchanged.

The dispatcher, `~/.local/bin/qubit-media`, requires:

- Tensor: `sonobus`, `ssh`, `timeout`, `playerctl`, and `swayosd-client`.
- Qubit: running `SonoBus.app` and `/opt/homebrew/bin/media-control`.
- SSH configuration: `ssh qubit` is usable with noninteractive public-key authentication. The alias resolves the current address; no IP or private key is committed.

The script uses process availability and a playable/paused media session, **not** a verified SonoBus peer connection. If both SonoBus processes stay open after a peer disconnect, the media keys may still control qubit. Closing SonoBus on tensor restores local behavior. If the remote check or command fails, the dispatcher falls back to the local controller.

## Snapshot paths

- `user/.local/bin/qubit-media` → `~/.local/bin/qubit-media` (executable)
- `user/.config/hypr/hyprland.lua` → `~/.config/hypr/hyprland.lua` (relevant media-key bindings)

**Do not overwrite the live Hyprland Lua file with the public snapshot.** It may be behind current live configuration. Reconcile only the `Playback control` and `F7`–`F9` bindings, preserving other live changes. Remove the redundant `bind_cmd("XF86Audio*", ...)` entries instead of registering duplicate keys.

For recovering the helper alone from a Tensor repository checkout:

```bash
install -Dm755 user/.local/bin/qubit-media "$HOME/.local/bin/qubit-media"
bash -n "$HOME/.local/bin/qubit-media"
"$HOME/.local/bin/qubit-media" status
```

After reconciling the live bindings, reload with `hyprctl reload` and test F7/F8/F9 with SonoBus open, then closed. Test with music paused as well as playing.
