# Edifier AirPlay volume calibration (proposed; not deployed)

## Scope and ownership

This document records a **proposed** manual configuration for Tensor's Shairport Sync 5.6.3 (NQPTP 1.2.9 / `smi11`). The public `iragonforce/tensor` repository is a reviewed snapshot; `iragonforce/ops` owns shared infrastructure. **Do not auto-deploy from this repo.** Inspect live state and the authoritative private configuration before applying. Do not copy credentials or complete private configs into this public repository.

## Evidence from December 12, 2026

- PipeWire 1.6.12, Shairport Sync 5.6.3, NQPTP 1.2.9, all running.
- User service `shairport-sync`; system services `nqptp`, `avahi-daemon`.
- Default desktop sink (Beyerdynamic): `alsa_output.usb-Generic_USB_Audio-00.HiFi__Speaker__sink`.
- AirPlay sink (Edifier S/PDIF): `alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink`.
- `pipewire.mixer_type = "sink"` causes the iPhone volume to modify the Edifier PipeWire sink volume.
- With `volume_range_db` omitted and `volume_control_profile = "flat"`, iPhone volume changes mapped roughly between −90 dB and near 0 dB. The user observed levels around −48.15 dB at iPhone midpoint, and sound was nearly inaudible at low settings.
- MQTT topic `shairport/tensor/edifier/volume` included `-144.00` (AirPlay mute) and non-mute volume changes; PipeWire stream remained correctly routed to Edifier.
- The user requests a narrower, safe audible range: just above mute about **−63 dB**, midpoint about **−44 dB**, maximum at 100% iPhone slider **−25 dB**. At *exactly zero*, audio must be silent.
- Neither the proposed limits nor zero-volume behavior after recalibration have been tested.

## Proposed Shairport configuration

Retain existing AirPlay 2, output, MQTT, metadata, and general settings. Add/update **only** these keys in the existing `general` block:

```ini
volume_control_profile = "flat";
volume_range_db = 38;
volume_max_db = -25.0;
```

Keep these keys unchanged in the existing `pipewire` block:

```ini
sink_target = "alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink";
mixer_type = "sink";
```

The intended non-muted dB range is **−63 through −25**, computed as `max − range = −25 − 38 = −63`. A flat midpoint is nominally `−44` dB. iPhone slider position is not guaranteed to map linearly in percent; measure actual readings. The AirPlay `−144 dB` event is a separate mute signal and should make **zero-volume playback silent** even if the system sink reports a nonzero volume percentage. Actual sink mute state and audible silence must be validated separately.

Reference: https://github.com/mikebrady/shairport-sync/blob/master/scripts/shairport-sync.conf (upstream documents `volume_range_db`, `volume_max_db` and `volume_control_profile`).

## Manual deployment requirements

1. Stop AirPlay playback. Lower the physical speaker level for the initial test.
2. Inspect current live `/etc/shairport-sync.conf`, check its `general` and `pipewire` blocks, verify the correct Edifier sink, and preserve a permission-restricted rollback copy outside the public Git repository. Do **not** overwrite unrelated settings.
3. Add `volume_max_db = -25.0;` and `volume_range_db = 38;` to the `general` block, retaining `volume_control_profile = "flat";` and the existing `pipewire` block. Note that `volume_max_db` requires a decimal point.
4. Restart **only** the Shairport Sync user service (`systemctl --user restart shairport-sync`) and verify it is active. Do not restart PipeWire, NQPTP, Home Assistant, or Authentik for calibration.
5. Reconnect iPhone AirPlay; test first at 0% (must be silent), then incrementally at low, midpoint, and maximum *only if safe*. Monitor `pactl get-sink-volume` and `pactl get-sink-mute` for the Edifier sink. Confirm Beyerdynamic remains default.

If 0% remains audible or mapping exceeds the planned maximum, **stop playback**, restore the preserved configuration and restart the Shairport Sync user service. Do not attempt to fix by increasing PipeWire gain. Do not use speaker-volume writes above the previously established 25% assistant-driven testing limit.

## Read-only diagnostics

Run the existing `scripts/diagnostics/airplay-audio-path.sh` script (review before executing) with iPhone playing through Edifier. It reports service state, selected non-secret configuration, streams, route, sink volume/mute, and MQTT volume messages. It must not change volume or restart services.

Or sample sink state directly:

```bash
sink='alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink'
pactl get-sink-volume "$sink"
pactl get-sink-mute "$sink"
pactl get-default-sink
```

## Open verification

- Does iPhone **0%** produce silence even if PipeWire does not indicate `Mute: yes`?
- Does the lowest non-muted AirPlay setting produce approximately −63 dB?
- Is midpoint near −44 dB and maximum at or below −25 dB?
- Does the Edifier stream continue to play, while Beyerdynamic remains the default?
- Does MQTT/Home Assistant continue reporting playback?

All remain **unverified** for this proposed calibration; record real outputs before considering this configuration a working snapshot.
