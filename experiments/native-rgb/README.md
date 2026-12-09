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
