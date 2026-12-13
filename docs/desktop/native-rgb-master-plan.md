# Tensor native RGB — master implementation plan

**Authoritative project direction — 13 December 2026**

**GitHub master tracker:** https://github.com/iragonforce/tensor/issues/2  
**Repository:** iragonforce/tensor  
**Branch:** test/unified-rgb-20261209  
**Tensor worktree:** ~/tensor-rgb-test  
**Goal:** direct control of **all 146 RGB LEDs, 15 logical zones**, from a self-owned native C implementation. OpenRGB/OpenLinkHub are protocol references and temporary fallback services, **not RGB runtime dependencies in the final design**.

> Read this document at the beginning of every RGB session. Complete the first unfinished milestone and update its evidence. Do not introduce new mock-only “stages”, SDK bridges, UI features, or unrelated inputs in place of the hardware-driver work.

## 1. Exact goal and scope

The product is one C-based RGB lighting system: a monotonic scheduler renders an addressable 146-pixel frame, and independently implemented Linux hardware drivers transmit those values via the verified hardware protocols (SMBus/I²C, USB/HID, or the interface actually used). Each device has an exclusive owner, measured safe packet rate, independent error handling and restore path.

**GPU RGB** means the four decorative LEDs on the ASUS TUF RTX 5070; **never** GPU clocks, voltage, performance, cooling fans or BIOS. The GPU is a small part of the overall 146-LED project, not the main objective.

The renderer's provider interface must be general enough to accept future colour sources, but **DO NOT IMPLEMENT** desktop/theme/wallpaper colour matching, video mimicking, screen capture, audio-reactive scenes or a GUI. Those were examples of future uses only, not requirements.

No final LED write may pass through OpenRGB SDK TCP 6742, OpenLinkHub RGB SDK TCP 6743, OpenLinkHub REST, or an OpenRGB-controlled bridge. Upstream source may be read for packet facts and attributed where appropriate.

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

### M1 — First physically confirmed direct RGB hardware write
**STATUS: IN PROGRESS.**

- [ ] Read exact native endpoints from Tensor Linux (device sysfs, udev, i2c adapter list, USB VID/PID/interfaces) without guessing bus numbers or issuing unsafe commands.
- [x] Confirm ENE GPU RGB firmware and true bus/address: `/dev/i2c-11`, `0x67`, `AUMA0-E6K5-1107`, four decorative LEDs (reported directly by native I²C identification).
- [x] Temporarily stop OpenRGB and RGB persistence, retain OpenLinkHub cooling, and report restoration after direct trial. User command completed without error. Verify service state again if any unexpected lighting/cooling behaviour occurs.
- [ ] **VISUAL CONFIRMATION PENDING:** own I²C backend submitted 60 colour updates in the 5-second run and returned `restore=OK`, but user has not yet reported whether the four decorative LEDs visibly changed. Do not mark done until a colour change and restoration are observed. No TCP SDK/REST used for LED writes.
- [ ] Record actual Linux device node, protocol details, permissions, before/after lighting and exact outcome.

**Done =** actual hardware LEDs change through our own Linux I/O and revert safely. Compilation, a mock test, SDK success and simulated frames do not qualify.

### M2 — All 37 non-Corsair LEDs under native drivers
**STATUS: NOT STARTED.**

- [ ] Both RAM sticks: 10 + 10 direct SMBus LEDs.
- [ ] GPU: four decorative LEDs, including solving the earlier failure to change their colour.
- [ ] ASUS motherboard and addressable header: identify the real interface(s) and implement all 13 LEDs (may need multiple native sinks).
- [ ] Drive all 37 LEDs from a single shared scheduler timebase with measured packet cadence and no OpenRGB running during ownership.
- [ ] Verify restoration, errors, standby and reboot-safe fallback.

**Done =** each of 37 LEDs responds directly, no OpenRGB SDK or process handling the RGB packet.

### M3 — Native Corsair USB/HID RGB, with cooling preserved
**STATUS: NOT STARTED.**

- [ ] Extract real LINK and Commander USB report framing, endpoint IDs, LED ordering, chunking and protection behaviours from upstream source plus exact Tensor USB descriptors.
- [ ] Implement RGB packet writers in C: 32 LINK + 77 Commander LEDs. No SDK/REST bridge.
- [ ] Prove whether a separately claimed **RGB-only USB interface** can coexist with OpenLinkHub's cooling owner. If not, **never concurrently write the same HID device**.
- [ ] When the device cannot be shared, implement a native service taking over **both** RGB and necessary fan/pump/temperature/safety functions, including current cooling curves and fail-safes, before stopping OpenLinkHub.
- [ ] Visually validate each Corsair controller and verify cooling telemetry and operation throughout the handoff.

**Done =** all 109 Corsair RGB LEDs physically controlled through our direct HID path with safe, continuous ownership of all 11 cooling channels.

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

**Immediate work item:** pull the direct ENE register readback instrumentation and run the same short guarded direct RGB command; inspect `ENE AFTER: direct=... expected_first=... actual_first=... match=...`, observe whether LEDs respond, and diagnose the ENE direct-mode state versus hardware output. The prior native controller identity is VERIFIED, but GPU LED output is visually **NOT WORKING**. The next code step after visual confirmation is DDR5 native RGB sink; the 146-LED goal and Corsair cooling protections are unchanged.
