> **CANONICAL ROADMAP (13 Dec 2026):** [Native 146-LED RGB master plan](native-rgb-master-plan.md) · [GitHub issue #2](https://github.com/iragonforce/tensor/issues/2). The old SDK/OpenLinkHub bridge stages below are historical diagnostics, **not the implementation target**. Build our own hardware drivers and 146-LED C scheduler; preserve cooling. Do not implement screen/video/desktop RGB sources.

# Tensor native RGB: hardware-specific driver extraction plan

Status: 69-LED C11 engine tested; read-only transport inventory verified; native
Corsair DDR5 protocol packet encoder added (dry-run only). No live hardware writes,
controller ownership changes or cooling migration performed.

## Goal

Replace OpenRGB and OpenLinkHub RGB functionality with a small, native C implementation tailored to Tensor's actual hardware, with per-LED control and one synchronized effect timeline. Ultimately replace OpenLinkHub's non-lighting functions **only after** an independently verified cooling controller with failsafe behaviour exists.

## Verified Tensor inventory (2026-12-09)

| Device | Existing owner | Observed LEDs | Protocol source |
| --- | --- | ---: | --- |
| 2 x Corsair Vengeance RGB DDR5 | OpenRGB :6742 | 10 each | OpenRGB `CorsairDRAMController`; `/dev/i2c-8` addresses `0x19`, `0x1B` |
| ASUS TUF RTX 5070 Gaming OC | OpenRGB :6742 | 4 | OpenRGB `ENESMBusController`; `/dev/i2c-11` address `0x67` |
| ASUS ROG STRIX X870-A GAMING WIFI | OpenRGB :6742 | 3 motherboard + 10 header 1 | OpenRGB Aura HID `/dev/hidraw3`; exact report formats pending |
| iCUE LINK System Hub (USB 1b1c:0c3f) | OpenLinkHub :27003 | 4 x RX RGB (8 LEDs each) = 32 | `/dev/hidraw4`, `/dev/hidraw5`; OpenLinkHub `src/devices/lsh/` (do not open alongside active cooling owner) |
| Corsair COMMANDER Core / ST (USB 1b1c:0c32) | OpenLinkHub :27003 | unknown: AIO H150i ELITE CAPELLIX XT + channels 1-6 | `/dev/hidraw6`, `/dev/hidraw7`; OpenLinkHub `src/devices/cc/`; liquidctl Commander protocol |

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

## Current native implementation and measured boundaries

- `experiments/native-rgb/rgb_engine.c`: hardware-independent synchronized animation.
- `experiments/native-rgb/corsair_ddr5_packet.c`: 10-pixel, 32-byte direct
  SMBus payload encoder and explicit target allowlist, **not a bus writer**.
- `experiments/native-rgb/rgb_ddr5_dryrun.c`: prints planned payloads only.
- `make check` covers packet CRC-8, length checks, target exclusions and
  the two DDR5 simulated channels.
- Physical bus performance, safely obtaining exclusive SMBus control and
  persistence/standby integration are not yet tested. Do **not** stop OpenRGB
  or send raw packets merely to try the encoder.

## SMBus transport stage (post-encoder)

- Exact-target callback transport is implemented with an in-memory mock:
  one 32-byte block sent to `0x31` for either DDR5 lighting address.
- Linux `I2C_SMBUS_BLOCK_DATA` backend is implemented **disabled by default**;
  it requires a pre-opened bus-8 FD, validates character-device identity,
  checks bus capabilities, and never invokes `I2C_SLAVE_FORCE`.
- The explicit compile-time enable path is built as a **non-executable object
  file** in CI. No live hardware CLI, running daemon or service configuration
  is changed.
- **Live test remains blocked** until an exclusive-openRGB handoff procedure
  is designed, with state recovery for GPU/motherboard/standby and a verified
  rollback. Running OpenRGB and this backend simultaneously is prohibited.

## Next pilot blocker — service ownership, Dec 10

Read-only inspection of the published Tensor service code established that
`tensor-rgb-persistence.service` has `Requires=openrgb.service` and
`PartOf=openrgb.service`, and a SIGTERM shutdown invokes `snapshot()` again.
`visual-standby.py` independently controls OpenRGB Default/Off on enter/wake
and holds a standby lock followed by `rgb.lock`. Consequently, merely
stopping OpenRGB without coordinating those services could create incomplete
or outdated snapshots, or provoke concurrent lighting writes on wake.

`experiments/native-rgb/rgb_pilot_preflight.py` gathers current metadata
**without** changing services, profiles or device state. It cannot authorize
live writes. An exclusive lease, pre-stop validated snapshot, independent
timeout/crash restoration and tested handoff state machine are still required.

## Live preflight correction: Rain is a restoration target

The December 10 preflight found both Corsair DDR5 modules at 0x19/0x1B
in OpenRGB's \`Rain\` effect. This is a legitimate existing mode, not a
hardware mapping error and not a reason to force Direct in the running
system. Preflight now requires readable mode metadata but does not require
\`Direct\`; an actual hardware pilot would need to record this exact current
mode in a fresh snapshot, exclusively stop the existing writer, and restore
Rain afterwards.

A pure Python \`rgb_handoff_model.py\` and fault-injection tests have been
added to specify ordering of the guardian, standby exclusion before a fresh snapshot, persistence,
OpenRGB shutdown, single-frame writer, and rollback. This model performs NO
host actions and is NOT a crash-safe executor. Real hardware gate stays
blocked.

## Stage 7: process-exit and deadline guardian prototype

\`experiments/native-rgb/rgb_pilot_guardian.py\` monitors the owning
process's PID plus Linux start time and a monotonic lease deadline,
persisted in a private atomic test journal. Its separate-process
fault-injection tests kill a disposable owner process, verify a recovery
request survives, and cover timeout, normal closure and invalid journals.

This is **not** an operational recovery executor: it does not restart
OpenRGB, restore Rain or protect against its own termination. No systemd
supervision/rollback or live hardware access has been implemented.
The next gate is a systemd-supervised independent recovery executor and
fresh snapshot/restore integration with the live RGB services.

## Stage 8 — executable MOCK rollback checkpoints

The separate \`rgb_pilot_recovery.py\` consumes the guardian's private
\`RECOVERY_REQUESTED\` test journal and validates a private synthetic
snapshot, 30-second monotonic age, four device LED counts and matching
session before applying simulated rollback steps. It checkpoints each
step atomically and can resume after an injected executor interruption.
An advisory lock refuses concurrent mock recovery attempts.

Tests launch guardian and executor as separate processes after killing
the disposable test owner, exercise lease expiry, failures at each
checkpoint, stale or corrupt snapshots, session mismatch and recovery
idempotence. The outputs mutate only temporary JSON fixtures. Real
OpenRGB service control, persisted snapshots, independent systemd
supervision, genuine per-LED restoration and hardware writes are STILL
BLOCKED. OpenLinkHub and cooling remain completely untouched.

## Stage 9 — mock service supervisor

\`rgb_pilot_supervisor.py\` dispatches \`rgb_pilot_guardian.py\` as one
process and \`rgb_pilot_recovery.py\` as another once the guardian
records a recovery request. Failures return nonzero; a restarted
supervisor can recover from the durable journal. Regression tests kill
an independent disposable owner, expire a lease, interrupt dispatch,
inject a recovery checkpoint fault and verify idempotent restarts.

A sample \`mock-rgb-pilot-supervisor@.service\` has
\`Restart=on-failure\`, \`PrivateDevices=yes\` and no \`[Install]\`.
It is NOT installed or enabled, and is strictly limited to mock JSON
file operations. Real systemd supervision and genuine service
recovery are pending, as are fresh on-host pilot snapshots, a
standby-safe ownership handoff and any native DDR5 writes.

### Snapshot lifetime correction

A protected rollback snapshot must be fresh at the **handoff admission**,
but must NOT expire during recovery. The mock executor now checks that the
capture timestamp is valid and not from the future, and only an explicit
\`admission=True\` validation rejects snapshots older than 30 seconds.
Tests verify that a pending rollback succeeds even when the saved
snapshot is over 30 seconds old. Before any real restoration adapter,
this needs boot-id/session binding plus a guaranteed snapshot created
under the original RGB owner and standby exclusion.

## Stage 10 — transient user-manager recovery trial

\`rgb_systemd_mock_trial.py --run-mock\` explicitly launches two
randomized transient user services via \`systemd-run --user --wait --collect\`.
It exercises owner death, automatic mock restoration and an injected
recovery fault with \`Restart=on-failure\`. Per-session fixture files
are private and disposable, and the test cleans up only the transient
units it creates. Real active states of \`openrgb.service\`,
\`tensor-rgb-persistence.service\` and \`openlinkhub.service\` are
inspected before and after but are never modified.

CI validates the test harness without executing systemd. Passing on-host
tests will validate mock supervision by the user's actual systemd manager
but does not authorize a native RGB writer or demonstrate recovery of
real OpenRGB modes, persistence snapshots, or standby state.

## Fast manual C client via existing OpenRGB service

\`experiments/native-rgb/rgb_manual.c\` sends documented protocol-v5
OpenRGB SDK requests through localhost. It reads/validates controller
names, locations and LED counts before translating friendly role names
(\`ram-a\`, \`ram-b\`, \`gpu\`, \`board\`) to current SDK device indices.
Single LED (1052) and full-frame (1050) requests are preceded by
SetCustomMode (1100), which is an *intentional lighting effect change*
when explicitly requested by the user. It locks the same standby and
RGB coordination files, in the same order as the existing integration.
No HID, SMBus or device reads/writes are performed by this CLI; OpenRGB
retains driver ownership. \`list\` is the read-only first validation step.

**Scope:** 37 LEDs on four native OpenRGB controllers. The Corsair LINK
System Hub and Commander Core RGB channels remain with OpenLinkHub.
Avoid describing this as all 69 LEDs or as a native physical transport.
Initial SDK payload-format assumptions need an actual read-only list
probe before any manual changes. Frame throughput must be measured
on hardware rather than inferred from CPU simulation.

## Stage 11 — persistent real-time C animation pipeline

\`rgb_stream.c\` implements a continuous colour frame pipeline with the
existing native \`rgb_engine\` renderer. It has user-definable aurora,
morph, wave, rainbow and breathe scenes, RGB palette endpoints, speed,
spatial variation, brightness, duration and target OpenRGB device.
The TCP connection is persistent across all frame updates and custom
mode is requested once, not once per packet. The frame scheduler uses
absolute CLOCK_MONOTONIC deadlines, caps output at 120 target fps and
drops overdue frames. Live mode is explicitly requested by \`--live\`;
otherwise all computation is offline. Real mode reuses standby/RGB
locks and verified inventory and never opens raw I2C/HID or the two
Corsair cooling hubs. SIGINT/SIGTERM stop the C loop.

Offline C tests exercise 37-LED topology, colour continuity, packet
format, device isolation and parameter bounds using an AF_UNIX
socketpair. Submission time counters cannot be used as measured LED
hardware refresh rate. We must benchmark actual visible updates
before raising rates or swapping to native low-level transports.

## Stage 12 — LINK fan RGB discovery before bridge activation

The 250-frame \`native-all\` stream submitted 1,000 OpenRGB packets,
but **zero fan packets** because it only covers 37 LEDs owned by
the local OpenRGB server on TCP 6742. The other 32 simulated LINK fan
LEDs belong to OpenLinkHub, and Commander Core topology is not yet
verified.

Upstream OpenLinkHub has a *separate* OpenRGB-compatible target server
(default TCP 6743, \`enableOpenRGBTargetServer=false\` by default)
and per-controller \`OpenRGBIntegration\` RGB ownership flag. Its
native RGB worker has 20 ms pacing / bounded queue, so nominal
host-side FPS does not prove physical fan FPS.

\`experiments/native-rgb/rgb_olh_probe.py\` reads real device/channel
inventory and the bridge version/count if running, without making
a single service, profile, light or cooling change. Offline tests
cover inventory parsing and ensure SDK probes send only protocol
version and controller count requests. Do not enable the bridge
or send any fan packets until observed inventory and recovery plan
have been reviewed. The intended design is a parallel C socket to
OpenLinkHub while OpenLinkHub remains the exclusive owner of
USB endpoints and AIO pump/fan cooling.

## Live fan bridge audit correction

The user's port 6743 target server responds as OpenRGB protocol v4 with exactly two controllers, though the per-hub `OpenRGBIntegration` flag is false. This means merely sending colour frames to port 6743 is **not sufficient** to update physical fans. Upstream drivers' `writeColorEx` returns without writing if the integration flag is false. The probe previously misread hidden REST `LedChannels` as zero; the SDK controller/zone inventory is the correct read-only source. The corrected probe also recognizes lower-case `rgbDevices` for Commander Core and reports unknown REST counts accurately.


## Stage 13 — 146 LED layout / transport

Live OpenLinkHub SDK 6743 topology from Tensor:
\`iCUE LINK System Hub\` 32 LEDs (4×8);
\`iCUE COMMANDER Core\` 77 LEDs (H150i pump housing 29 + 6×8 fan zones).
The four native OpenRGB controllers contain 37 LEDs. **146 LEDs/15
logical zones** is the full newly verified scope, not the previous
69-LED placeholder.

\`rgb_unified.c\` renders one common 146-LED scene and divides its
output into four OpenRGB 6742 and two OpenLinkHub 6743 protocol-v4
LED frames. It performs read-only metadata validation on the hub
interface, and has a dry-run renderer; frame write logic is accessible
only to separate socketpair-based unit tests, not in the user CLI.
The \`rgb_manual.c\` SDK device parser now recognizes the upstream
OpenLinkHub quirk of reporting matrix payload length in **bytes**
(including dimension header), vs OpenRGB's count of cells. Unit
tests cover both encodings.

Live fan streaming still **BLOCKED** because OpenLinkHub's saved
OpenRGBIntegration flag remains false on both hubs. Directly changing
this flag persists a user profile change and forces a reset of the
RGB-generation worker. We must snapshot and reapply exact hub
profiles/integration state, independently supervise restoration, and
verify standby/persistence exclusivity before any 6743 lighting
writes. Fan speeds and AIO pump must remain solely under
OpenLinkHub; no native HID transfers or speed APIs are permitted.

## Stage 14 — safe profile takeover admission, no writes

\`rgb_olh_lease_plan.py --read-only --mock-faults\` reads the live
OpenLinkHub inventory and verifies exact controllers/serial suffixes,
live and persisted speed maps, a uniquely resolvable active saved
profile and disabled OpenRGB integration / RGB cluster / timewarp.
Tests cover six in-memory interrupt points and require exact restored
profile/speed equality. The command only sends GET requests to the
OpenLinkHub API; it does not perform mutations.

Upstream \`SaveUserProfile\` aliases \`DeviceProfile\` and modifies its
Path/Active fields, and enabling \`OpenRGBIntegration\` persists the
profile on disk. Therefore **never enable the flag in the user's
currently active original profile**. The required real architecture
is a verified independent clone, atomically persisted original
snapshot and session ID, dedicated restoring guardian that cannot
be stopped by the streaming process, fault-injection across every
actual REST transition, and a rechecked cooling baseline. The
systemd-independent mock tests are *not* sufficient for live fan
control; the 6743 writer remains disabled.

## Stage 15 — durable disk-only owner/guardian handoff

\`rgb_olh_durable_mock.py\` adds a filesystem-backed RGB-ownership mock
using a private journal, atomic fsynced JSON files, a snapshot SHA-256,
a Linux boot ID, owner process start-time identity, deadline, and a
per-session flock. A recovery watcher is launched as a **separate
process** from the mocked LED owner. Recovery uses the immutable
original snapshot to replace the synthetic state and mark CLOSED.
It is safe to retry after interruption between state restoration and
the final journal checkpoint.

No real APIs, systemd service changes or physical device operations
are present. Tests cover owner crash after every synthetic RGB step,
expiry with owner still alive, incomplete-operation intent, interrupted
recovery, immutable snapshot corruption, and invalid cooling baseline.
The new protection is necessary but not sufficient: the original
OpenLinkHub RGB profile must be cloned without aliasing/mutating the
active user profile, an external systemd recovery adapter must remain
restarted independently of the animation client, and real speed
settings must be rechecked on every handoff. Live fan writes remain
BLOCKED. The nominal 146 LED layout is ready offline.

## Stage 16 — exact original profile file audit, no mutations

Source review confirms **both** LINK and Commander Core
\`ChangeDeviceProfile\` save the old active profile to disk and
reapply cooling profiles on switching. The \`SaveUserProfile\`
methods assign the live \`DeviceProfile\` pointer to a local alias,
then mutate its path before writing the temporary file.
\`ProcessSetOpenRgbIntegration\` also immediately saves the
currently active profile. Thus using the active \`default\` profile
for a temporary test is unsafe.

\`rgb_olh_profile_backup.py --audit\` checks current REST
and exact original profile files using only read-only GET and
filesystem reads. \`--backup\` optionally creates *new private
copies* under the user’s state directory with file-level SHA-256
and fsync, without changing OpenLinkHub or any hardware. Failure
to find verified original profile bytes remains a BLOCK. This
backup is a prerequisite, not the actual independent live rollback
adapter. The current C unified executable remains read-only and
offline only; both hub RGB integration flags remain disabled.

## Stage 17 — REST restoration audit with no live mutations

The existing exact-byte backup is verified as captured for two
Corsair controllers. The new \`rgb_olh_restore_audit.py\` checks a
user-supplied private snapshot directory against the **current**
original on-disk JSON bytes and REST-reported profiles and cooling
maps, reports whether those files are desktop-user-writable, and
blocks on any drift. It performs GET-only inventory plus filesystem
reads; there is **no HTTP POST or service mutation**. Its pure
\`ACTIONS\` tuples document two relevant OpenLinkHub API paths,
\`/api/color/setOpenRgbIntegration\` and \`/api/userProfile/change\`,
without invoking them.

Need next: verify Stage 10's independent systemd mock restorer
on Tensor, then add real independently supervised recovery capable
of restoring exactly saved original active profiles even after
the C owner crashes, with fail-safe cooling speed checks and
restoration read-back. The real profile change API saves and
reapplies fan/pump speed maps, so the user must explicitly approve
the first live trial. RGB-only writes remain disabled on port 6743.

## Stage 18 — opt-in real 146 LED trial

\`rgb_live_trial.py --live-5s\` now implements actual external RGB
integration enabling and restoration over the OpenLinkHub REST API.
This uses temporary RGB ownership only; no raw HID/I2C and no direct
fan or pump-speed calls. A transient systemd user watchdog arms before
the first toggle, then disables integration and verifies cooling
maps if the controller dies or the deadline expires. The live C
binary \`rgb-unified --live-gradient <armed-capability>\` keeps
OpenRGB+OpenLinkHub sockets open while emitting six controller
frame updates per frame at 20 FPS for five seconds, using one shared
146-LED morph timeline.

Tradeoff: OpenLinkHub's API saves the current \`default\` profile
when integration is toggled, so its bytes may change even though the
original exact-byte backup remains intact. The watchdog only covers
process crashes/session timeout during a running boot, not a sudden
power loss/reboot. Do not claim exact active-profile file restoration
or verified physical FPS. After successful initial visual validation,
add boot-time reconciliation and replace mutable default-profile
toggling with a dedicated scratch-profile workflow if required.

## Stage 19 — the real target: self-owned RGB scheduler and physical drivers

**Architectural correction (13 December 2026):** OpenRGB (port
6742) and OpenLinkHub (port 6743) SDK-frame forwarding is not the
desired end state. Previous 146-LED tests were *software-colour
generation backed by those existing hardware drivers*. Do not
mistake that for native control. The user wants to remove both
applications as RGB dependencies and eventually eliminate them
entirely. Do not implement desktop-colour or video-derived inputs:
those were only illustrations of possible input sources.

Now implemented, independently of both daemon APIs:

- \`rgb_native_scheduler.{h,c}\`: one 146-LED monotonic C clock,
  source-callback abstraction, up to 16 sink drivers with non-overlapping
  LED intervals, bounded per-device FPS, frame skipping on overload.
  Existing \`rgb_engine.c\` supplies a deterministic morph scene.
  A future provider could be anything, without changing the driver
  or scheduler. **No screen/video capture has been added.**
- \`rgb_native_gpu.{h,c}\`: direct Linux \`/dev/i2c-11\` SMBus
  backend for the ASUS TUF RTX 5070 at \`0x67\`. It reads the ENE
  controller name \`0x1000\` and four-LED config \`0x1C03\`,
  recognises only known v2 ENE GPU firmware versions, enters
  direct mode via \`0x8020\`, writes RGB to \`0x8100+3*n\`
  as R-B-G, and restores the previous direct flag (and original
  colours if already direct) on normal completion. All operations
  are kernel i2c-dev ioctls, not OpenRGB SDK packets. No
  SAVE-TO-FLASH opcode.
- \`rgb_native_gpu_cli.c\`: five-second bounded direct GPU
  demo at 20 FPS / 60% brightness with \`--identify\` and \`--run\`.
  \`--run\` requires \`TENSOR_GPU_RGB_EXCLUSIVE=YES\`, a nonroot
  caller, and a stopped OpenRGB SDK server. It refuses unknown
  ENE versions or unexpected LED counts.

Build only:
\`\`\`sh
make -C experiments/native-rgb build/rgb-native-gpu
\`\`\`

For an explicit one-device, direct-hardware experiment **without
OpenRGB/OpenLinkHub doing the RGB writes**, OpenRGB must be
temporarily stopped (it currently owns the GPU SMBus) and brought
back afterward. OpenLinkHub must remain running because it still
controls 11 fan/pump speed channels. Do not permanently disable
either cooling service or persistence in this phase.

\`\`\`sh
cd ~/tensor-rgb-test
git pull --ff-only
make -C experiments/native-rgb build/rgb-native-gpu
(
  set -e
  trap 'systemctl --user start openrgb.service tensor-rgb-persistence.service' EXIT
  systemctl --user stop tensor-rgb-persistence.service openrgb.service
  ./experiments/native-rgb/build/rgb-native-gpu --identify
  TENSOR_GPU_RGB_EXCLUSIVE=YES ./experiments/native-rgb/build/rgb-native-gpu --run
)
\`\`\`

Note that \`--identify\` selects ENE read registers through SMBus
pointer writes; it has no LED colour writes. This is the first
private direct protocol implementation, but physical success still
requires the user to run it and verify the GPU lights. Until the
other device drivers are complete the old daemons should remain
available for rollback. **The goal is a new native device layer,
not more REST/SDK hooks or additional mock-only test stages.**

Next direct backends: (1) complete the Corsair DDR5 \`/dev/i2c-8\`
RGB driver from the existing encoded SMBus packet and guarded backend;
(2) ASUS motherboard/ARGB via its USB HID controller;
(3) LINK and Commander Core via independently owned USB HID
interfaces, preserving all 11 fan/AIO pump cooling controls. Once
lighting and cooling ownership can be transferred safely, OpenRGB and
OpenLinkHub services can be retired. A simple frame-provider API
should remain decoupled from the scheduler and all hardware sinks.
