#!/usr/bin/env python3
"""Apply the AirPlay zero-volume mute to the Edifier PipeWire sink.

Shairport Sync invokes this via general.run_this_when_volume_is_set with
one appended AirPlay volume value. This helper does not change sink gain,
route, the default sink, or the calibrated Shairport volume curve.

AirPlay values: -144 dB means mute; -30..0 dB means non-muted.
"""
from __future__ import annotations

from decimal import Decimal, InvalidOperation
import subprocess
import sys

EDIFIER_SINK = "alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink"
PACTL = "/usr/bin/pactl"
AIRPLAY_MUTE = Decimal("-144")
AIRPLAY_MIN = Decimal("-30")
AIRPLAY_MAX = Decimal("0")


def sink_should_be_muted(raw_volume: str) -> bool:
    """Parse exactly one raw AirPlay volume command, rejecting bad inputs."""
    try:
        volume = Decimal(raw_volume)
    except (InvalidOperation, ValueError) as exc:
        raise ValueError("invalid AirPlay volume") from exc
    if not volume.is_finite():
        raise ValueError("non-finite AirPlay volume")
    if volume == AIRPLAY_MUTE:
        return True
    if AIRPLAY_MIN <= volume <= AIRPLAY_MAX:
        return False
    raise ValueError("AirPlay volume outside recognized range")


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("expected one AirPlay volume argument", file=sys.stderr)
        return 2
    try:
        mute = sink_should_be_muted(argv[0])
    except ValueError as exc:
        print(f"ignored volume command: {exc}", file=sys.stderr)
        return 2

    # Never set the sink volume here: Shairport Sync owns the calibrated
    # gain mapping. Mute is independent of gain and leaves Beyerdynamic alone.
    try:
        subprocess.run(
            [PACTL, "set-sink-mute", EDIFIER_SINK, "1" if mute else "0"],
            check=True,
            timeout=3,
        )
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired, OSError) as exc:
        print(f"Edifier sink mute update failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
