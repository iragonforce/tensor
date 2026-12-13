# Tensor native RGB — master implementation plan

**Authoritative project direction — 13 December 2026**

**GitHub master tracker:** https://github.com/iragonforce/tensor/issues/2  
**Repository:** iragonforce/tensor  
**Branch:** test/unified-rgb-20261209  
**Tensor worktree:** ~/tensor-rgb-test  
**Priority: RAM → fan/AIO RGB → GPU and motherboard RGB → 146-LED scheduler → retire old services.**  
**Goal:** direct control of **all 146 RGB LEDs, 15 logical zones**, from a self-owned native C implementation. OpenRGB/OpenLinkHub are protocol references and temporary fallback services, **not RGB runtime dependencies in the final design**.

> Read this document at the beginning of every RGB session. Complete the first unfinished milestone and update its evidence. Do not introduce new mock-only “stages”, SDK bridges, UI features, or unrelated inputs in place of the hardware-driver work.

## 1. Exact goal and scope

The product is one C-based RGB lighting system: a monotonic scheduler renders an addressable 146-pixel frame, and independently implemented Linux hardware drivers transmit those values via the verified hardware protocols (SMBus/I²C, USB/HID, or the interface actually used). Each device has an exclusive owner, measured safe packet rate, independent error handling and restore path.

**GPU RGB** means the four decorative LEDs on the ASUS TUF RTX 5070; **never** GPU clocks, voltage, performance, cooling fans or BIOS. The GPU is a small part of the overall 146-LED project, not the main objective.

The renderer's provider interface must be general enough to accept future colour sources, but **DO NOT IMPLEMENT** desktop/theme/wallpaper colour matching, video mimicking, screen capture, audio-reactive scenes or a GUI. Those were examples of future uses only, not requirements.

No final LED write may pass through OpenRGB SDK TCP 6742, OpenLinkHub RGB SDK TCP 6743, OpenLinkHub REST, or an OpenRGB-controlled bridge. Upstream source may be read for packet facts and attributed where appropriate.

## Protocol-capture-first implementation method (confirmed 13 Dec 2026)
**2026-12-13 actual USB enumeration:** LINK System Hub `Bus 008 Device 008, 1b1c:0c3f`; Commander Core `Bus 008 Device 009, 1b1c:0c32`. Both on USB bus 8. `tcpdump` and `lsusb` available, `tshark` missing. Capture each independently; the same-bus PCAP includes both devices and must be device-filtered before review/sharing. SMBus tracepoints absent; USB capture first.


**Do not repair or modify OpenRGB/OpenLinkHub profiles, services or current restoration helpers.** Existing applications are **temporary protocol oracles**: cause one deliberate colour change through the application, record the **actual kernel hardware transactions**, identify physical USB device address/endpoint or I2C bus/address/register, independently implement the matching packet in C, and verify visually without the application forwarding colour frames. After each confirmed native driver, transfer ownership and eventually stop the corresponding legacy app. The installed historical service `tensor-rgb-persistence.service` is not the final name: deploy a single **`rgb.service`** for the native scheduler once replacement is ready.

- **Corsair fan/AIO RGB:** capture per-device USB URBs from OpenLinkHub with Linux `usbmon` / `tcpdump`; select the exact Bus/Device from `lsusb -d 1b1c:`, match HID endpoints, colour frames, chunking, device-identity commands, and observed safe command rates. Prefer pre/post known static colours. Tool: `bash experiments/native-rgb/capture-hardware-traffic.sh inventory`, followed by `usb BUS DEVICE 10`. Filter PCAP to the chosen USB address before sharing; bus-level captures can include other USB devices.
- **Corsair DDR5 RAM / other SMBus RGB:** capture OpenRGB-generated SMBus `i2c:smbus_write`, `i2c:smbus_reply`, `i2c:smbus_result` kernel tracepoints and correlate the exact target bus/addresses, colour command/CRC and any required mode/init sequence. Tool: `bash experiments/native-rgb/capture-hardware-traffic.sh smbus 10`; filter the local output for i2c-8 RGB targets `0x19`/`0x1b`. Captures alone never guarantee LEDs physically changed.
- **Implementation:** use the captured bytes **and upstream driver source** to implement native HID/SMBus transports, test packet equivalence, then physically validate while old RGB packet owner is released. No SDK/TCP/REST bridge in final daemon.
- **Cooling:** OpenLinkHub owns **11 fan/pump cooling channels** and may share USB endpoints with lighting. The user permits stopping both apps, but we must **first establish real fan/pump hardware failsafe behavior or bring up a reliable independently owned cooling driver**. Until then, keep it running during capture. Never send competing raw HID writes, change fan curves or blindly shut off a controller that may control the AIO pump.
- **Capture privacy:** raw USB captures remain local under `~/.local/state/tensor-native-rgb/captures` (0700); USB captures may contain unrelated bus traffic. Do not commit PCAP/trace data to public GitHub. Share only device-filtered data when possible.

**Next immediate action:** run capture-tool inventory (no writes and no service changes), then select one Corsair LINK and one Commander Core bus/device for short targeted colour-change USB captures. Keep RAM state restoration incident documented but **do not attempt legacy profile repair**; proceed with native driver extraction.

### Native Corsair USB/HID implementation — source-derived, now committed

**Verified HID interfaces (actual Tensor host, 2026-12-13):**
- LINK `1b1c:0c3f`: `/dev/hidraw4` = USB interface 00, `/dev/hidraw5` = 01; USB bus 008 device 008.
- Commander Core `1b1c:0c32`: `/dev/hidraw6` = USB interface 00, `/dev/hidraw7` = 01; USB bus 008 device 009.
- Both devices use the exact same VID:PID on two hidraw interfaces; **VID/PID alone cannot safely identify the RGB report writer**. The original `stat` output of 4096 for `report_descriptor` is a sysfs synthetic file length, not the HID report payload size.
- Native C report-descriptor parser now reads actual binary descriptor contents and extracts USB HID Output reports (including report ID 00). `build/rgb-corsair-native --devices` annotates each interface as `RGB-CANDIDATE` only when the descriptor advertises a **513-byte LINK** or **65-byte Commander** host report. `tensor_corsair_open_verified()` **rejects** incorrect interface widths; `tensor_corsair_transmit()` checks descriptor, VID/PID and fd identity before sending.
- **Next:** run the updated read-only `--devices` to establish which interface(s) match the required report lengths. Then implement a bounded supervised LINK-only RGB physical test with verified cooling failover, not concurrent OpenLinkHub HID writes. Do not rely on interface number 0 without descriptor confirmation.



The previous capture of USB device 8 contained 894 packets from LINK, but the user did **not** change the lights during recording. That capture was useful for identifying the USB report envelope and routine telemetry, **not proof of RGB output**; do not request more blind captures.

Read the OpenLinkHub device source directly: `src/devices/lsh/lsh.go`, `src/devices/cc/cc.go`, `src/common/common.go`, and `src/rgb/rgb.go` (GPL-3.0). The independent implementation is `experiments/native-rgb/rgb_corsair_native_hid.{c,h}`.

**Exact wire framing in the new native C driver:**

| Controller | VID:PID | HID report | Header | Max RGB packet fragment | LEDs / packets |
| --- | --- | --- | --- | ---: | --- |
| iCUE LINK System Hub | 1b1c:0c3f | 513 bytes | report ID 00, byte 1 = 00, byte 2 = 01, RGB opcode at bytes 3–4 = 06 00 | 508 bytes | 32 LEDs / 1 packet |
| Commander Core | 1b1c:0c32 | 65 bytes | report ID 00, byte 1 = 08, RGB opcode at bytes 2–3 = 06 00 | 61 bytes | 77 LEDs / 4 packets |

Logical RGB body is **little-endian (LED count x 3 + 2)** in two bytes; two reserved bytes; datatype `12 00`; then R-G-B triplets. For LINK: `62 00 00 00 12 00` plus 96 colour bytes. For Commander: `e9 00 00 00 12 00` plus 231 colour bytes, split 61+61+61+54. Subsequent HID report chunks use opcode `07 00`. Endpoint initialization, separated from colour frames, is software mode `01 03 00 02`, close RGB endpoint `05 01 01 22`, then open RGB endpoint `0d 00 22`; this also affects controller ownership, not a no-risk read.

The library includes a **real Linux hidraw writer**: sysfs HID_ID allowlist, direct `open()`/`write()`/`poll()`/`read()`, bounded responses, and `tensor_corsair_rgb_sink` as a callback to the native 146-LED scheduler. This is independent of OpenLinkHub and OpenRGB. The inspect-only CLI `build/rgb-corsair-native --devices` and `--packet link|commander` prints devices and source-protocol packets without touching lighting or cooling; `make check` validates frames with GCC and Clang.

**Status:** native RGB packet format and Linux direct writer **implemented and tested in CI; not physically executed**. The old OpenLinkHub currently controls the same USB devices and their cooling channels. Do **not** send those writes concurrently or switch hubs into software mode until verified safe cooling takeover/failsafe is established. Its normal `Stop()` code sends the hardware-mode command `01 03 00 01`, but that source alone does **not** prove all 11 fans/pump channels remain spinning safely in hardware mode. Next: identify actual `hidraw` nodes, validate cooling failover, then conduct a short monitored LINK-only direct RGB trial with automatic recovery; later do Commander and its AIO pump.

## 2. Verified physical LED layout

| Offset | Device / logical zone | LEDs | Direct transport target |
| ---: | --- | ---: | --- |
| 0 | Corsair Vengeance DDR5 A | 10 | AMD SMBus /dev/i2c-8, RGB address 0x19 (audited) |
| 10 | Corsair Vengeance DDR5 B | 10 | AMD SMBus /dev/i2c-8, RGB address 0x1B (audited) |
| 20 | ASUS TUF RTX 5070 RGB | 4 | ENE RGB controller, candidate I²C address 0x67; validate actual Tensor bus/firmware |
| 24 | ASUS X870-A Aura and ARGB header | 13 | Native endpoint/protocol not yet pinned; do not assume USB versus SMBus |
| 37 | Corsair LINK RX fans 1–4 | 4 × 8 = 32 | LINK System Hub USB/HID |
| 69 | Commander Core H150i ELITE CAPELLIX XT AIO lighting | 29 | Commander Core USB/HID |
| 98 | Commander Core fan lighting 1–6 | 6 × 8 = 48 | Commander Core USB/HID |
| | **TOTAL** | **146** | **15 logical zones** |

The LED counts are confirmed from the real OpenRGB and OpenLinkHub read-only SDK inventories. Physical per-device native transports still need to be confirmed. Previous live bridge test turned nearly all lighting pink, **except the GPU**; this was NOT direct driver proof.

Both Corsair hubs also control **11 cooling channels** (Commander: pump/AIO and six fans; LINK: four fans). Lighting and cooling may share USB ownership. Safety and complete eventual replacement of cooling are part of the final dependency-removal requirement.

## 3. Current status and files

- **CPU renderer:** experiments/native-rgb/rgb_engine.c and .h — implemented.
- **Independent 146-LED scheduler:** rgb_native_scheduler.c and .h — implemented, builds with GCC/Clang; actual hardware performance not established. One monotonic clock, separate sink callbacks and per-sink rate limits.
- **Direct DDR5 protocol:** corsair_ddr5_packet.c, rgb_ddr5_transport.c, rgb_ddr5_linux.c — packet encoder and bounded SMBus backend implemented, live writing gated. Address 0x51/0x53 are SPD, **not RGB; never touch them**.
- **Direct GPU decorative LED protocol:** rgb_native_gpu.c/.h, rgb_native_gpu_cli.c, try-native-gpu.sh — direct I²C **hardware identity verified** on Tensor at `/dev/i2c-11`, address `0x67`, ENE firmware `AUMA0-E6K5-1107`, four RGB LEDs. Live kernel colour commands returned successfully, but **the user visually confirmed no colour change** even after a 100/100-frame yellow/green test. It must not race OpenRGB for the same bus.
- **Legacy diagnostic bridges:** rgb_unified.c, rgb_stream.c, rgb_live_trial.py, rgb_olh_* — not accepted as native output drivers. Keep for topology and backup reference only.
- **Original Corsair configuration backup:** ~/.local/state/tensor-control/olh-profile-safety/snapshot-3bba4ef15b7bbdcf83382203. This backup alone does NOT justify interrupting AIO cooling.
- **Native hardware evidence (Tensor, 2026-12-13):** `rgb-native-gpu --identify` returned `bus=11 addr=0x67 firmware=AUMA0-E6K5-1107 LEDs=4`. The 5-second `--run` produced `frames=100 dropped=0 output=60 restore=OK`; the wrapper stopped OpenRGB/persistence and reported restarting both. **This is submitted hardware I/O, not proof of visible LED change.** A subsequent native yellow/green run yielded `frames=100 dropped=0 output=100 restore=OK`, and the user reported **nothing changed**. The driver now reads back the actual ENE `0x8020` direct flag and `0x8100` first LED RGB registers after streaming, before restoration, to distinguish register persistence from LED activation. The 60/100 scheduler loss was traced to comparing actual, jittery wake-up timestamps against exact 50 ms deadlines; fixed by comparing scheduled frame deadlines. Repeat physical observation still pending.

## 4. Ordered implementation milestones

### M1 — Direct RGB control of Corsair Vengeance DDR5 RAM (20 LEDs)
**STATUS: IN PROGRESS — PRIORITY 1.**

- [x] Verify two 10-LED RAM sticks at `/dev/i2c-8`, addresses `0x19` and `0x1B`; never touch SPD `0x51` or `0x53`.
- [x] Implement own SMBus CRC-8 packet, Linux direct transport, and 20-LED native scheduler sink in `rgb_native_ram_cli.c`.
- [x] Commit `try-native-ram.sh`: temporarily stop OpenRGB/RGB persistence, restore them automatically, and keep OpenLinkHub cooling active.
- [ ] **REAL HARDWARE VALIDATION — PARTIAL / RESTORE BLOCKER:** native DDR5 pilot submitted 100 frames each to `0x19` and `0x1B`, with no transport errors; user observed **one RAM stick yellow after the trial**. This does not establish both sticks animated, and normal lighting restoration was not verified. Do not rerun until normal RGB state is restored and the exit path is fixed.
- [ ] Record the actual physical outcome and correct driver/protocol details if the RAM does not respond.

**M1 complete only when:** the physical RAM LEDs visibly respond to our native Linux I/O, not an SDK/bridge.
### M2 — Native Corsair USB/HID RGB, with cooling preserved
**STATUS: NEXT — PRIORITY 2, FANS AND AIO RGB.**

- [ ] Extract real LINK and Commander USB report framing, endpoint IDs, LED ordering, chunking and protection behaviours from upstream source plus exact Tensor USB descriptors.
- [ ] Implement RGB packet writers in C: 32 LINK + 77 Commander LEDs. No SDK/REST bridge.
- [ ] Prove whether a separately claimed **RGB-only USB interface** can coexist with OpenLinkHub's cooling owner. If not, **never concurrently write the same HID device**.
- [ ] When the device cannot be shared, implement a native service taking over **both** RGB and necessary fan/pump/temperature/safety functions, including current cooling curves and fail-safes, before stopping OpenLinkHub.
- [ ] Visually validate each Corsair controller and verify cooling telemetry and operation throughout the handoff.

**Done =** all 109 Corsair RGB LEDs physically controlled through our direct HID path with safe, continuous ownership of all 11 cooling channels.

### M3 — Finish all 37 non-Corsair RGB LEDs (RAM + ASUS GPU + motherboard)
**STATUS: AFTER FAN RGB — PRIORITY 3.**

- [ ] Both RAM sticks: reuse the direct SMBus RAM driver from M1.
- [ ] GPU: four decorative LEDs; the previous ENE `0x67` direct test submitted 100 frames but visibly did NOT change lighting; investigate after RAM/fans.
- [ ] ASUS motherboard and addressable header: identify the real interface(s) and implement all 13 LEDs (may need multiple native sinks).
- [ ] Drive all 37 LEDs from a single shared scheduler timebase with measured packet cadence and no OpenRGB running during ownership.
- [ ] Verify restoration, errors, standby and reboot-safe fallback.

**Done =** each of 37 LEDs responds directly, no OpenRGB SDK or process handling the RGB packet.

### M4 — One stable 146-LED native scheduler/daemon
**STATUS: NOT STARTED.**

- [ ] Wire all 15 zones to real direct drivers at verified offsets, under one monotonic clock.
- [ ] Provide simple static, morph and wave effects plus per-LED/per-zone overrides; **no ambient inputs**.
- [ ] Implement process ownership, rate limiting, bounded queues, disconnect recovery, boot/stop/restart, visual standby and mode restoration.
- [ ] Measure actual physical refresh behaviour and CPU/bus load; do not confuse socket-submit latency with LED rate.
- [ ] Prove 146-LED cross-device transitions repeatedly, including all four GPU LEDs, while cooling is safe and no RGB SDK/REST requests occur.

**Done =** an independent daemon visibly drives the entire machine and recovers from normal failure modes.

### M5 — Retire OpenRGB and OpenLinkHub dependencies
**STATUS: NOT STARTED.**

- [ ] Remove OpenRGB runtime dependencies and its old persistence/ready hooks only after M2/M4 device handoff proves safe.
- [ ] Remove OpenLinkHub only after M3 proves safe independent RGB **and pump/fan cooling** management; the existing cooling service must not be stopped prematurely.
- [ ] Integrate start/stop, login, standby, suspend/resume, boot, cold reboot, service crash, recovery, and controlled rollback.
- [ ] Verify actual RGB output, pump/fan telemetry, service ownership and full 146-LED recovery after cold boot.
- [ ] Record installation and rollback and mark the milestone complete only after these proofs.

**Done =** independent direct control without either old service as a runtime dependency.

## 5. Permanent guardrails

1. **Hardware results, not more mock-only stages.** Each code task belongs to the first unfinished M1–M5 criterion, produces a real driver/ownership capability, and has one small verifiable observation. Targeted compilation/protocol regression tests remain required but do not replace real hardware verification.
2. **No intermediate SDK client as the destination.** Learn packet formats from upstream; translate them into our own Linux device writes.
3. **Do not compromise cooling.** Never disable the running Corsair controller service simply to take over its HID RGB reports; do not flash firmware, touch unknown reports, or modify speed/pump settings without a tested native cooling owner and fallback.
4. **Clearly label evidence:** source inspected / compiled / kernel packet submitted / physically changed / fully integrated. Never collapse these states into a generic PASS.
5. **No feature drift.** Ambient screen or video colour, audio, GUI and cosmetic extensions are expressly not authorized. No extra mock projects unless they directly unblock a concrete device driver.

## 6. Handoff protocol for every future chat

1. Read THIS master plan from GitHub first, then inspect current branch and worktree.
2. Find the **first unchecked milestone** and work only toward its physical acceptance condition.
3. Commit the actual code and update the checkboxes/status with observed evidence, not predictions.
4. Keep the device mapping and protocol notes in the repository.
5. Return the single next Tensor command/observation, rather than proposing unrelated stages.

**Immediate work item:** pull the report-size checked native driver and run `make -C experiments/native-rgb build/rgb-corsair-native && experiments/native-rgb/build/rgb-corsair-native --devices`. Use actual per-interface report byte matches to select the LINK hub RGB interface. Next verify independent cooling-safe handoff; only then send first bounded RGB write.
