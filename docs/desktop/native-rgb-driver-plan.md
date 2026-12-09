# Tensor native RGB: hardware-specific driver extraction plan

Status: protocol-source mapping and safety plan only. No live device writes or controller ownership changes.

## Goal

Replace OpenRGB and OpenLinkHub RGB functionality with a small, native C implementation tailored to Tensor's actual hardware, with per-LED control and one synchronized effect timeline. Ultimately replace OpenLinkHub's non-lighting functions **only after** an independently verified cooling controller with failsafe behaviour exists.

## Verified Tensor inventory (2026-12-09)

| Device | Existing owner | Observed LEDs | Protocol source |
| --- | --- | ---: | --- |
| 2 x Corsair Vengeance RGB DDR5 | OpenRGB :6742 | 10 each | OpenRGB `CorsairDRAMController`; SMBus |
| ASUS TUF RTX 5070 Gaming OC | OpenRGB :6742 | 4 | OpenRGB `ENESMBusController`, exact detector for this model; GPU I2C |
| ASUS ROG STRIX X870-A GAMING WIFI | OpenRGB :6742 | 3 motherboard + 10 header 1 | Identify exact runtime OpenRGB ASUS Aura controller and transport before implementation |
| iCUE LINK System Hub (USB 1b1c:0c3f) | OpenLinkHub :27003 | 4 x RX RGB (8 LEDs each) = 32 | OpenLinkHub `src/devices/lsh/`; compare `hirparak/coolerlink/internal/hid/color.go` (that project tests LX, **not** RX) |
| Corsair COMMANDER Core / ST (USB 1b1c:0c32) | OpenLinkHub :27003 | unknown: AIO H150i ELITE CAPELLIX XT + channels 1-6 | OpenLinkHub Commander implementation; liquidctl `docs/developer/protocol/commander_core.md` |

Total independently verified LEDs: 69. Commander-connected LEDs must be enumerated separately. OpenLinkHub `/api/led/` did not expose their full LED count.

## Relevant upstream references

- OpenRGB canonical source: https://gitlab.com/CalcProgrammer1/OpenRGB
- OpenRGB mirrored ENE GPU detector: https://github.com/CalcProgrammer1/OpenRGB/blob/master/Controllers/ENESMBusController/ENESMBusControllerDetect.cpp
- OpenLinkHub source: https://github.com/jurkovic-nikola/OpenLinkHub
- iCUE LINK direct HID example: https://github.com/hirparak/coolerlink
- Commander Core protocol: https://github.com/liquidctl/liquidctl/blob/main/docs/developer/protocol/commander_core.md
- Reference for Corsair DDR5 protocol: https://github.com/ushineko/sanshoku/blob/main/docs/corsair-dram.md

Licensing: OpenRGB source is GPL-2.0-or-later; OpenLinkHub and coolerlink are GPL-3.0-only. If code is adapted from both into one distributed program, GPL-3.0 obligations likely apply. Keep attribution, SPDX identifiers, upstream revision and notices for adapted files; verify individual file licences before copying. Prefer small original protocol-specific C modules based on documented packet formats rather than lifting whole application subsystems.

## Proposed native architecture

```
rgbd (C, userspace)
  effect engine: monotonic clock -> per-device RGB framebuffers
  scheduler: rate caps, frame coalescing, latency tracking
  protocol drivers:
    corsair_dram_smbus
    asus_gpu_ene_i2c
    asus_aura_board [transport pending]
    corsair_link_hid
    corsair_commander_hid
  output interface: Unix socket; CLI/GUI built independently
```

Use Linux /dev/i2c-* and /dev/hidraw* interfaces and existing kernel drivers. A custom kernel module is not a performance prerequisite; assembly offers little advantage over C for I/O-bound frames.

## Implementation stages and gates

1. **Read-only driver identification.** Record exact kernel I2C adapter/device mapping, HID interface numbers, firmware versions, active owner, device/LED counts, and cooling telemetry. Do not probe random I2C addresses or publish device serials.
2. **C engine simulator.** Implement time-based frames, per-LED mapping, layout, capped transmit rates, and deterministic tests without touching real hardware.
3. **OpenRGB hardware extraction.** Under a controlled exclusive-ownership handoff, implement DDR5, GPU, and ASUS motherboard lighting drivers one at a time, with snapshot/restore, device-ID allowlists and rollback.
4. **Corsair lighting extraction.** Implement isolated HID lighting transport from studied protocols. Do not open a hub while OpenLinkHub owns it. Require independently proven cooling continuity before replacing its handle, especially for AIO pump. The LINK hub and Commander Core each require separate tests.
5. **Production transition.** Run unified effect tests, compare maximum stable frame rate / CPU utilization / USB+SMBus traffic / frame skew, verify crash recovery, thermal failsafes, startup and standby restoration, and only then disable legacy daemons.

## Non-negotiable safety constraints

- Never stop OpenLinkHub just to test LEDs while it controls fans or the AIO pump.
- Never send cooling, speed or firmware commands during RGB discovery.
- Avoid firmware flash, EEPROM writes, and unbounded SMBus probing.
- Never run two writers to the same controller simultaneously.
- If native control crashes, cooling must continue in a verified safe mode; do not assume this without testing.
- Leave existing user/system units, fan curves, OpenRGB profiles and checkpoint files untouched until a staged opt-in migration.

## Existing Tensor integration

- Tensor test branch: `test/unified-rgb-20261209`.
- Tensor worktree clone: `~/tensor-rgb-test`.
- Existing read-only audits: `scripts/audit-rgb.sh`, `scripts/rgb-topology.py`.
- Current live controller script: `~/.local/share/tensor-control/tensor-rgb.py`.
- Existing persistence: `~/.local/share/tensor-control/rgb-persistence.py`.
- Visual standby: `~/.local/share/tensor-control/visual-standby.py`.
- Authoritative operational source: `iragonforce/ops`, under `hosts/tensor/files/`.
- Published `iragonforce/tensor` is a curated snapshot, not a deployment system.

Next engineering action: implement a **simulated** native C RGB engine (no device access), then a targeted read-only inventory for exact adapters and Corsair LED counts before any live driver takeover.
