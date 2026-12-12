# Edifier AirPlay volume calibration and exact-zero mute

## Status (December 12, 2026)

**Calibration works; zero-volume mute is still broken in the live configuration.** This public repository contains a **proposed and unit-testable correction, not a deployed or end-to-end verified fix.** `iragonforce/ops` remains authoritative for infrastructure; never auto-deploy this public snapshot.

On Tensor:
- Shairport Sync `5.6.3`, NQPTP `1.2.9`, PipeWire `1.6.12`.
- AirPlay stream routes correctly to Edifier S/PDIF; Beyerdynamic remains the default desktop sink.
- `mixer_type = "sink"` changes the PipeWire Edifier sink volume when the iPhone slider moves.
- User reported the calibrated range was **much better**, but at iPhone 0% music remains audible.
- MQTT reports `-144.00` when the iPhone requests silence; Shairport does not reliably reflect this as `Mute: yes` on the Edifier sink.
- Do not treat `-144` as ordinary `-30` dB: the first is a separate mute event.

## Verified preferred non-muted curve

Retain the original `general` settings, including:

```ini
volume_control_profile = "flat";
volume_range_db = 38;
volume_max_db = -25.0;
```

And retain the original `pipewire` settings:

```ini
sink_target = "alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink";
mixer_type = "sink";
```

Target endpoints: iPhone just above mute ~−63 dB; midpoint ~−44 dB; maximum ~−25 dB. Those are requested targets, not exact proven numerical readings. The curve changed user-perceived loudness for the better. Do **not** change those values while investigating zero-volume silence.

## Targeted zero-mute hook

Shairport Sync supports a built-in `general.run_this_when_volume_is_set` event (see [upstream Events documentation](https://github.com/mikebrady/shairport-sync/blob/master/ADVANCED%20TOPICS/Events.md)). The configured command receives the raw AirPlay volume appended to its command string, and requires a **trailing space** after its command path. The upstream config describes `-144.0` as mute.

This branch contains:
- `user/.local/libexec/edifier-airplay-mute.py`: a minimal command-line handler to set **only** Edifier sink mute using `/usr/bin/pactl`; it never changes gain or routing. At `-144`, set mute to `1`; at `-30..0`, set mute to `0`; reject malformed values and non-finite numbers.
- `tests/test_edifier_airplay_mute.py`: mocked `pactl` tests covering exact mute, unmute, malformed data, subprocess errors and timeout.
- `scripts/diagnostics/airplay-audio-path.sh`: preexisting read-only complete signal-path diagnostic.

After reviewing and installing the Python helper to:

`/home/iragonforce/.local/libexec/edifier-airplay-mute.py`

the proposed addition **inside the existing `general` block** is:

```ini
run_this_when_volume_is_set = "/usr/bin/python3 /home/iragonforce/.local/libexec/edifier-airplay-mute.py ";
```

**The final space immediately before the closing quote matters.** Do not add another event service or MQTT listener unless the built-in hook is found inadequate.

## Manual validation and rollback

1. Stop iPhone playback and lower the physical speaker level. Verify the current live config and preserve a root-readable, permission-restricted local backup (not in public Git).
2. Fetch and review the helper and its unit tests from a *pinned GitHub commit*, run the mock tests, and install the helper under the indicated user's home.
3. Insert exactly one hook into the existing `general` section while preserving AirPlay, MQTT, PipeWire, `volume_range_db = 38`, `volume_max_db = -25.0`, and `mixer_type = "sink"`. Restart only the Shairport Sync **user** service.
4. At iPhone 0%, `pactl get-sink-mute alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink` must report `yes` and Edifier must be silent. On a low nonzero iPhone level, it should report `no` and sound should return; Shairport should still adjust Edifier gain according to the calibrated curve. Beyerdynamic must stay the default. Do not jump to maximum volume as a test.
5. If the hook fails, stop playback, restore the original `/etc/shairport-sync.conf` from the immediately preceding backup, restart the Shairport user service, and test the original behavior. Do not erase unrelated settings or stage private config in public Git.

Do not claim successful muting merely because the config loads or because the helper's unit tests pass. The *user's* live iPhone playback verification is required. The old assistant-driven 25% sink volume testing limit remains applicable to any automated volume writes; this helper writes mute only.
