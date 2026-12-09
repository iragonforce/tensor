# Tensor native RGB — CPU-only simulation

Experimental, dependency-free C11 renderer for the **verified 2026-12-09
Tensor inventory**. Nothing here communicates with devices, opens HID/I²C,
runs as root, or changes OpenRGB/OpenLinkHub, fan speeds, AIO cooling, standby,
profiles, or RGB persistence.

The order is a **logical placeholder**, not a verified physical layout:
two Corsair DDR5 sticks (10 each), RTX 5070 (4), ASUS Aura motherboard (3),
ASUS ARGB header 1 (10), and four Corsair LINK RX RGB fans (8 each):
**69 LEDs, nine zones**. Commander Core fan/AIO LEDs are not included because
the real counts have not been established. Do not mistake simulator zone indexes
for hardware channel IDs.

## Build and test

```sh
cd ~/tensor-rgb-test/experiments/native-rgb
make check
```

Examples:

```sh
./build/rgb-sim --effect rainbow --frames 5 --fps 120
./build/rgb-sim --effect wave --frames 5 --fps 60 --speed 0.5
./build/rgb-sim --effect static --frames 1 --set-led 27 --set-color 00FFAA
./build/rgb-sim --bench 100000
```

`--bench` measures **CPU colour computation only**, not the actual achievable
USB, SMBus, I²C or HID update rates. The simulator renders timestamps without
sleeping or accessing hardware.

## First native packet protocol: Vengeance DDR5 (offline only)

The read-only transport audit confirmed both sticks on the AMD PIIX4 SMBus:
`/dev/i2c-8` at `0x19` and `0x1B`. Each has 10 LEDs. Their two
`spd5118` devices at `0x51` and `0x53` are **not RGB targets** and must
never be touched by this driver.

`corsair_ddr5_packet.c` encodes the documented 32-byte direct RGB packet:
one LED-count byte (10), 30 bytes of RGB colours, and CRC-8 (poly `0x07`).
It enforces the exact verified Tensor target allowlist as a separate function.
The encoder does not use `i2c-dev`, `ioctl`, `open`, `write`, or
hardware-specific I/O. A transport capable of sending this packet is **not yet
implemented**.

For a safe packet demonstration:

```sh
make check
./build/rgb-ddr5-dryrun
```

This displays what *would* be sent to each RAM RGB address, including the
checksums, without contacting the SMBus. Only on-host benchmarks will tell
whether physical bus updates are sustainable; CPU-only speed is not I/O speed.

Protocol references: [OpenRGB CorsairDRAMController](https://github.com/CalcProgrammer1/OpenRGB/tree/master/Controllers/CorsairDRAMController)
(GPL-2.0-or-later), [Sanshoku protocol notes](https://github.com/ushineko/sanshoku/blob/main/docs/corsair-dram.md).
The separately identified C protocol implementation is GPL-3.0-or-later;
upstream source was studied for protocol facts, not imported wholesale.

## Next steps

1. Identify the exact transport/driver for each OpenRGB device by matching
   hardware interfaces and upstream source (especially the ASUS Aura board).
2. Obtain a read-only Commander Core LED count and firmware/interface details;
   avoid device probing while OpenLinkHub controls AIO cooling.
3. Define a frame transport abstraction with bounded per-bus rates, ownership,
   timeouts, and a recovery strategy. Add tests before attaching real devices.
4. Integrate native hardware outputs **one device at a time**. Never open
   OpenLinkHub's HID handles concurrently or transfer cooling responsibility
   without verified pump/fan failsafes.

Plan: [native RGB driver extraction](../../docs/desktop/native-rgb-driver-plan.md).
