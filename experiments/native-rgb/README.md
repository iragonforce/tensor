> **CANONICAL ROADMAP (13 Dec 2026):** [Native 146-LED RGB master plan](../../docs/desktop/native-rgb-master-plan.md) · [GitHub issue #2](https://github.com/iragonforce/tensor/issues/2). The old SDK/OpenLinkHub bridge stages below are historical diagnostics, **not the implementation target**. Build our own hardware drivers and 146-LED C scheduler; preserve cooling. Do not implement screen/video/desktop RGB sources.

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
hardware-specific I/O. The generic SMBus transport accepts an injected
callback, tested entirely with a fake device. A Linux `i2c-dev` backend is
also implemented, but **compiled deny-by-default** and not linked to any
live command; an enabled build is compiled into an unexecuted object file
only to catch compiler errors.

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

## Native SMBus transport: safety-gated, no live executable

`rgb_ddr5_transport.c` accepts a 10-LED frame, enforces the exact target
allowlist, encodes it and passes one block to a callback. Unit tests simulate
the kernel's behaviour and verify address, command `0x31`, length, payload,
error propagation and *no retry* on failure.

`rgb_ddr5_linux.c` contains a real Linux `I2C_SMBUS` backend using
`I2C_SMBUS_BLOCK_DATA`, `I2C_SLAVE` (never `I2C_SLAVE_FORCE`), and checks
that the supplied FD is the character device for **bus 8**. Even this
backend does not open a device: it only accepts an already-opened FD. By
default it returns `-EPERM` before any ioctl. CI compiles an explicitly
enabled *object file* to check Linux headers, but does not link or execute
a hardware-capable program.

No existing command exposes an enable flag. Do not add a live CLI or
perform a test write until an exclusive-owner session protocol, preserved
lighting snapshot, restart/rollback behaviour and device identity are
reviewed. OpenRGB is currently active and cannot safely share control of
the same RAM RGB addresses; stopping it could affect the other OpenRGB
devices and the checkpoint service. Cooling remains owned by OpenLinkHub.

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

## Single-stick hardware pilot: preflight only

Run on Tensor after pulling the branch:

```sh
~/.local/share/tensor-control/venv/bin/python experiments/native-rgb/rgb_pilot_preflight.py
```

This *read-only* preflight checks the exact RAM address mapping and current
OpenRGB modes, `/dev/i2c-8` identity, whether the visual-standby marker is
absent, whether OpenRGB and the RGB persistence service are active, whether
OpenLinkHub still owns cooling, and whether a format-3 reboot snapshot and
OpenRGB Default/Off profiles exist. It prints no device serials and never opens
the kernel device node. The program **never authorizes writes**, even on PASS.

The current service layout is not safe for an improvised takeover:

- `tensor-rgb-persistence.service` requires and is part of
  `openrgb.service`; its shutdown triggers a final state snapshot.
- Every 60 seconds, that service reads both OpenRGB and OpenLinkHub state.
- `visual-standby.py` may load the OpenRGB Off/Default profiles on a separate
  system event and uses `tensor-visual-standby.lock` plus `rgb.lock`.
- `openrgb.service` uses `Restart=on-failure` and runs
  `openrgb-ready.py` when it starts; the latter may resize the ASUS
  addressable header when it discovers zero LEDs.
- Disabling OpenRGB temporarily also affects motherboard/GPU lighting.
- RGB shutdown/order rules and `iragonforce/ops` deployment ownership must
  be considered before a live pilot.

Before any write-capable CLI is built: design a recoverable exclusive-owner
lease using the existing two locks; take a fresh, validated state snapshot;
coordinate persistence/standby; have an *independent* auto-restore executor
recover OpenRGB and its profiles on crash or timeout; test those transactions
in a mock environment. Only then ask for explicit approval of a real RAM
lighting pilot. The OpenLinkHub cooling controller must not be stopped.

## Rain mode and the planned ownership handoff (2026-12-10)

The live preflight found both Vengeance DDR5 sticks in **Rain**, not Direct.
This is legitimate existing hardware lighting. The read-only preflight now
accepts any readable active RAM mode and reports it as an **original mode to
preserve and restore**. It does NOT change the RAM mode.

\`rgb_handoff_model.py\` is an **offline simulation**, with fault injection
tests. Its simulated sequence is:

1. Arm a separate recovery watchdog before any service is stopped.
2. Block concurrent visual standby, **then** capture and verify a fresh
   per-device snapshot while the original RGB owner is still active.
3. Pause RGB persistence and stop OpenRGB under the future exclusive lease.
4. Issue one simulated exclusive native frame.
5. Restore OpenRGB, original effect modes, persistence, then release guard.

These steps are a design specification, not implemented commands. The
simulator never opens files or devices, starts or stops services, acquires
real locks, or transmits RGB frames. Its tests cannot demonstrate real crash
recovery, service ordering, or actual hardware safety.

\`\`\`sh
python3 experiments/native-rgb/rgb_handoff_model.py
python3 -m unittest discover -s experiments/native-rgb -p 'test_rgb_*.py' -v
\`\`\`

**Hardware writes remain blocked** until a separately supervised watchdog,
exclusive ownership lease, live fresh-snapshot validation, service transition
and full rollback are implemented and independently tested.

## Stage 7: independent process guardian, mock recovery

\`rgb_pilot_guardian.py\` is an actual independent Python process monitor.
It validates a private (0700 directory, 0600 file) atomic journal and
records \`RECOVERY_REQUESTED\` if the recorded owner process dies, its Linux
PID/start-time identity changes, or its monotonic lease expires. The
separate-process regression test kills its own disposable sleeping Python
owner and confirms that the guardian still writes the recovery request.
Additional tests cover normal close, timeout, PID reuse, symlink and
permission rejection, and invalid state.

**Recovery action is still a mock.** The guardian never runs systemctl,
opens an I2C/HID device, restores RGB, interacts with OpenRGB, or changes
cooling. It is not installed or supervised by systemd. Passing these tests
proves failure detection in a short-lived independent test process, **not**
reliable restoration of a real desktop service.

\`\`\`sh
make -C experiments/native-rgb check
\`\`\`

Next: add a separate systemd-supervised recovery executor with a
fresh-snapshot protocol and dry-run restore verification. Test the executor
using fake systemctl/OpenRGB backends and injected process failures before
any real service migration or raw RGB frame.

## Stage 8: independent mock recovery executor

\`rgb_pilot_recovery.py\` is a **separate executable Python process**.
It requires a guardian journal marked \`RECOVERY_REQUESTED\`, a private
synthetic snapshot and private simulated host state. It validates
session identity, a valid capture timestamp, RGB values and the
expected 10/10/4/13 LED counts before acting on the mock host.
The 30-second **freshness** check applies when authorizing a new mock
pilot, not when recovering from a crash: a session-bound rollback
snapshot must remain usable after the lease deadline expires. Real
cross-boot validation and recovery are not implemented.

The recovery steps (all **mock JSON changes**, not actual commands) are:

1. Stop the simulated native RGB writer.
2. Start simulated OpenRGB.
3. Restore original simulated effects including Rain on both DDR5 sticks.
4. Start simulated RGB persistence.
5. Release simulated standby exclusion; only then close the journal.

Progress is atomically checkpointed after each stage. A second invocation
resumes at the next unfinished step, or returns \`ALREADY_RESTORED\` when
done. An advisory lock prevents simultaneous mock executors. Fault
injection covers failures after every checkpoint. Tests launch actual
separate guardian and recovery subprocesses and kill a disposable
sleeping owner to check the interface end to end.

**Limitations:** The guardian records a request, and the tests dispatch
the recovery subprocess. There is **no installed systemd supervisor,
automatic live dispatch, fresh real OpenRGB snapshot, restoration of
actual per-LED hardware state, or functioning service adapter**.
The executor cannot run \`systemctl\`, access hardware or alter cooling.
The two files are isolated experimental code; no live service is changed.

\`\`\`sh
python3 -m unittest discover -s experiments/native-rgb -p 'test_rgb_*.py' -v
\`\`\`

Next: add a narrowly scoped mock systemd supervisor/activation experiment,
then separately build a real guarded recovery adapter and test it without
enabling any native RGB writer.

## Stage 9: automatic MOCK recovery dispatch and systemd template

\`rgb_pilot_supervisor.py\` runs **independently of the test owner**.
It starts the separate guardian process, waits for owner failure or
lease timeout, and then invokes the distinct mock recovery process.
No one must manually trigger the second executable during its tests.

A mock-only \`mock-rgb-pilot-supervisor@.service\` template illustrates
\`Type=exec\` with \`Restart=on-failure\`, private devices, a limited
writable fixture directory, and **no [Install] section**. It is neither
installed nor started, and its command line contains *only* mock
fixture paths. CI validates the template's safety-critical fields but
**does not test a real systemd user manager**.

The supervisor can be interrupted after the guardian records a request,
or after a simulated restoration checkpoint. Starting another independent
supervisor process finishes recovery using the durable journal. Tests also
cover owner death, timeout, duplicate invocation and invalid mock states.

\`\`\`sh
make -C experiments/native-rgb check
\`\`\`

These tests verify independent **process dispatch** and durable mocked
recovery. They do not demonstrate protection against a real session
shutdown, machine reboot or supervisor crash. No OpenRGB/OLH services,
RGB colours, fan/pump settings or kernel devices are changed.

**Remaining gate:** independently systemd-supervise an isolated test
worker under a *real* user manager, validate journal retention across
manager restarts and create a separate reviewed recovery adapter that
restores fresh OpenRGB snapshots without enabling a native writer.
Until then the hardware-write gate remains **BLOCKED**.

## Stage 10: opt-in transient systemd user-manager test

\`rgb_systemd_mock_trial.py\` can test the mock guardian/supervisor
against **Tensor's actual systemd user manager**, without changing existing
service units. The action is explicit; without \`--run-mock\`, it only
prints help. It refuses sudo/root and fails closed if the three existing
OpenRGB/persistence/OpenLinkHub services are not active.

\`\`\`sh
python3 experiments/native-rgb/rgb_systemd_mock_trial.py --run-mock
\`\`\`

This test creates two uniquely named **transient**, non-installed
\`tensor-rgb-mock-*.service\` instances and private, temporary JSON fixtures
under \`XDG_RUNTIME_DIR\`. One tests disposable owner-process death; the
second injects a mock recovery failure and tests \`Restart=on-failure\` with
durable JSON checkpoint replay. The test itself kills **only** its own
sleeping Python child and stops/resets **only** its own transient units
during cleanup.

Systemd sandboxing requests include \`PrivateDevices=yes\`,
\`ProtectSystem=strict\`, \`NoNewPrivileges=yes\`, a single writable
temporary fixture directory, and \`RestrictAddressFamilies=AF_UNIX\`.
Some of these require unprivileged user namespaces. If the user manager
does not support them, the trial fails instead of removing protections.

No service dependency or systemd unit is persistently installed or enabled.
Actual RGB/persistence/OLH active state is checked both before and after.
The supervisor still operates **only on synthetic fixture data**; the
native SMBus write backend remains disabled. This is a test of the
independent process lifecycle and mock recovery dispatch **not** of
actual OpenRGB restoration, visual-standby blocking, boot recovery, or
hardware exclusivity.

The trial is opt-in. Its CI regression tests only inspect constructed
commands/fixtures with mocks and never call real systemd.

## Fast MANUAL control — initial native C OpenRGB client

\`rgb_manual.c\` is a small C11 client to the **existing OpenRGB SDK
server on 127.0.0.1:6742**. It never touches raw \`/dev/i2c-*\`,
\`/dev/hidraw*\`, firmware, cooling, or OpenLinkHub. Existing OpenRGB
remains the sole physical writer. The CLI requests protocol 5, enumerates
the server inventory on each invocation, and refuses to write unless
exactly these four controllers match their verified identity and LED
counts (10 + 10 + 4 + 13). It does NOT require manually supplied device
indices and does not bypass the existing visual-standby and RGB locks.

Build:

\`\`\`sh
make -C experiments/native-rgb build/rgb-manual
\`\`\`

Or simply \`make -C experiments/native-rgb\` (the binary is
\`experiments/native-rgb/build/rgb-manual\`). From that directory:

\`\`\`sh
./build/rgb-manual list
./build/rgb-manual set ram-a FF0000
./build/rgb-manual set ram-b 00FF00
./build/rgb-manual set gpu 0080FF
./build/rgb-manual set board FFFFFF
./build/rgb-manual set native-all 8000FF
./build/rgb-manual led ram-a 0 FF9900
rgb-default  # restores saved Default RGB profile
\`\`\`

\`list\` is read-only. \`set\` and \`led\` are **real OpenRGB SDK RGB
operations** when executed on Tensor: first ask OpenRGB to enter its
custom/manual mode, then submit full-frame or single-LED colours.
This changes the current lighting effect (for example, from Rain);
invoke only if you want that. OpenRGB, RGB persistence and
visual-standby remain running, but may reset the manual setting when
normal profiles are restored. \`native-all\` means **the four OpenRGB
controllers only**; it intentionally excludes the 32 Corsair LINK
fan LEDs and unknown Commander Core LEDs still owned by OpenLinkHub.
Use the OLH dashboard/API separately for now. Neither owner is
replaced or stopped.

The C client measures time spent **submitting** colour packets via the
OpenRGB SDK socket, not physical LED frame completion. Hardware
frequency and maximum stable streaming rates are not measured yet.
The CLI is a single-shot control path; a persistent, rate-capped C
renderer/transport for synchronized animations is a separate stage.
Use \`list\` first and share the output before performing initial
live colour changes; the write path must not be used until the actual
OpenRGB SDK inventory parses correctly on Tensor.

## Real-time colour morphs: persistent C animation stream

\`rgb_stream.c\` reuses the native C manual client's verified OpenRGB
device mapping and holds **one persistent TCP connection** for the whole
animation. It initializes custom/manual mode once per selected device
and sends successive complete per-LED frames, rather than reconnecting
and rediscovering controllers every frame. It reuses the existing
monotonic-time C renderer with two new effects:

- \`morph\`: continuous colour interpolation between any two hex colours,
  with the spatial phase normally disabled.
- \`aurora\`: phase-warped spectral and two-colour tint layers drifting
  smoothly across the verified OpenRGB LEDs.

\`rainbow\`, \`wave\`, \`breathe\`, \`static\`, and \`off\` are also available.
The C renderer is a **future custom-effects foundation**: new effects
are pure CPU functions that fill an RGB array independently of the
transport, so effects can later drive the Corsair LED groups as well.

The first implementation is deliberately rate-bounded to 1–120 target
frames/s for at most 30 seconds per invocation. It schedules on an
absolute monotonic clock; when a frame runs behind, it **skips**
outdated frames rather than building a hardware backlog. A SIGINT or
SIGTERM stops the stream. Output includes frames submitted, skipped,
per-device packets sent, and mean/max local socket-submission times.

\`\`\`sh
make -C experiments/native-rgb build/rgb-stream

# Default OFFLINE. No OpenRGB connection and no physical RGB change.
./experiments/native-rgb/build/rgb-stream \
  --effect aurora --fps 120 --seconds 1

# LIVE OpenRGB control; first try 30 or 60 fps:
./experiments/native-rgb/build/rgb-stream \
  --effect aurora --fps 30 --seconds 5 --live

# Smooth morph between two user-defined colours on the RAM:
./experiments/native-rgb/build/rgb-stream \
  --effect morph --color FF0080 --color2 0088FF \
  --speed 0.35 --fps 60 --seconds 5 --target ram-a --live

# Restore previous native and Corsair profile choices:
rgb-default
\`\`\`

**Live mode is opt-in** (\`--live\`). Before sending, it takes the existing
visual-standby and RGB locks, checks that standby is not active, and
re-discovers the exact four OpenRGB controllers. It **never opens
hardware devices** or connects to OpenLinkHub. Real RGB rendering is
confined to the 37 LEDs of the two DDR5 sticks, GPU and motherboard/ARGB
header; the 32 Corsair LINK fan LEDs are still controlled by OpenLinkHub
and the COMMANDER LEDs remain unenumerated.

**Performance qualification:** Local socket submission time and CPU
simulation throughput do **not** establish the physical LED update rate,
which depends on OpenRGB's backend and the SMBus/USB implementation.
The console does not claim physical refresh measurements. Persistent
socket removes per-command setup overhead but **does not speed up
hardware bus bandwidth**. A later verified physical benchmark needs
software acknowledgments / external light observation and bounded
device-specific throughput measurements. The initial practical target
is 30 fps, then 60 fps if visually and thermally stable.

## Corsair LINK fan colours: actual controller boundary

The measured 250 animation frames / 1,000 SDK packets were sent
**only to the four OpenRGB controllers (37 LEDs)**. They do not reach
the Corsair LINK fans. Zero fan colour change during that test is
expected; physical RGB bandwidth is still unmeasured.

Upstream OpenLinkHub implements a separate OpenRGB-compatible SDK
**target server** (usually TCP 6743) and REST device inventory on
127.0.0.1:27003. The SDK target server is disabled by default in
OpenLinkHub configuration. The fan RGB write worker has a 20 ms
queue pacing interval and can drop frames when its queue fills, so
30 FPS is a reasonable initial test target; 60+ FPS cannot be
assumed physically sustainable.

Before any configuration or lighting changes, run the read-only probe:

\`\`\`sh
python3 experiments/native-rgb/rgb_olh_probe.py
\`\`\`

The probe queries only /api/devices/ and (if reachable) protocol
version/controller count from the separate target server. It reports
LINK/Commander RGB channel counts, whether OpenRGB integration is on,
whether the target server is enabled and its configured port.
It does **not** enable OpenRGB integration, edit configuration,
POST REST endpoints, start/stop services or issue any lighting,
fan-speed or pump commands. Unit tests mock all network replies.

A later RGB-only fan streaming backend must:
1. Validate the **live** Corsair hub identity, controller inventory
   and per-channel LED count; never treat the 69-LED simulation as
   verified hardware placement.
2. Verify the OpenLinkHub target server is enabled and exposes the
   controllers; do not silently change the system config or
   enable its RGB bridge.
3. Under the same standby and persistence locks, snapshot hub RGB
   profiles and ensure crash-time restoration **before** transferring
   RGB effect generation to a separate persistent port-6743 client.
4. Preserve OpenLinkHub's exclusive USB/hub hardware and fan/pump
   cooling control at every step.
5. Rate-limit per-hub RGB traffic and measure visible, physical
   colour changes, not only socket submission time.

The normal \`rgb-default\` command currently loads the default hub
profile and **disables** its OpenRGB integration; it should remain
the restoration path, not be replaced with an unverified fan sender.

### Stage 12 live result and correction (December 13)

The initial read-only probe found the **port 6743 OpenLinkHub OpenRGB target active**, protocol v4, with two controllers, despite `/etc/OpenLinkHub/config.json` being unreadable. Both hub profiles currently report `OpenRGBIntegration: False`. The REST channel listing returned `0` LEDs because the source code **deliberately excludes LedChannels from JSON** (`json:"-"`). That zero was not a verified lighting count. COMMANDER's RGB-only list is `rgbDevices` (lowercase r), not `RgbDevices`.

The corrected probe prints `REST LEDs: NOT EXPOSED (not zero)` and now also uses the read-only OpenRGB SDK controller inventory on **port 6743** to report actual zone names, LED counts and total RGB LEDs. This does not enable fan RGB integration, write an LED frame, or modify fan and pump speed. Run with the same existing venv that is used by Tensor's preflight:

```sh
~/.local/share/tensor-control/venv/bin/python experiments/native-rgb/rgb_olh_probe.py
```

**Next gate:** confirm the live two-controller SDK RGB topology, then design a scoped temporary OpenRGBIntegration RGB-only ownership toggle with an automatic restore of the user's saved hub profiles. Do not enable it blindly because the current flag is false; OpenLinkHub must keep controlling Corsair cooling.


## Stage 13 — verified 146-LED unified scene, first safe transport

**Real hardware inventory supplied on Tensor** (OpenRGB SDK + OpenLinkHub
SDK, both read-only):

- Native OpenRGB 6742: RAM A/B 10+10, GPU 4, motherboard+ARGB 13 = **37**.
- LINK System Hub on 6743: 4 × RX RGB fans × 8 = **32**.
- COMMANDER Core on 6743: H150i ELITE CAPELLIX XT **29** LEDs,
  6 × eight-LED fan lighting zones = **77**.
- **146 RGB LEDs, 15 zones total**. This replaces the old simulation's
  incomplete 69-LED / nine-zone topology. Number of physically installed
  RGB LEDs reflects the two distinct live SDK inventories.

\`rgb_unified.c\` now renders **all 146 LEDs from one phase/timestamp** and
splits a frame into six binary OpenRGB SDK per-controller packets:
four sent through the native OpenRGB channel, plus two fan-hub packets
through the OpenLinkHub bridge. An offline test uses two separate local
AF_UNIX socketpairs to verify every packet's RGB bytes and LED count,
including 29-LED AIO and 77-LED Commander frames. This is the transport
foundation for custom fast morphs and gradients across all devices.

**No physical fan streaming has been enabled yet.** The executable exposes
only read-only \`--inventory\` (checks port 6743 protocol v4 and exactly
two named 32/77-LED controllers) and offline \`--dry-run\`. Its actual
frame-packet function accepts only injected file descriptors inside
the tests; there is deliberately **no live RGB write CLI** yet.

\`\`\`sh
make -C experiments/native-rgb build/rgb-unified
./experiments/native-rgb/build/rgb-unified --inventory
./experiments/native-rgb/build/rgb-unified --dry-run
\`\`\`

On Tensor, both Corsair hubs currently report
\`OpenRGBIntegration: False\` in REST. OpenLinkHub source code's
\`writeColorEx()\` checks that flag, so port 6743 RGB packet submission
will not modify the fans until the flag is enabled. Enabling the
bridge persists an OpenLinkHub profile change, restarts its RGB
generator, and may briefly blank its LEDs. It does **not** transfer
fan-speed or AIO pump control, but requires an independent fail-safe
rollback process and exact saved profile restoration before any trial.
The existing \`rgb-default\` resets the OpenRGB Integration flag but
also changes saved hub/speed profiles; do not use it as the only crash
rollback mechanism.

Next: an independently supervised, short-lived **RGB-only** ownership
lease for both Corsair hubs with exact active-profile snapshot, TTL
and verified rollback. Validate in mock mode and on the real systemd
user manager before the first 5-second live fan gradient.

## Stage 14 — original profile admission and mock rollback

The 146-LED topology is read-only verified. The first real fan RGB
trial remains **blocked** until a crash-safe, independent recovery
process can restore both hubs without changing AIO/fan-speed profiles.

\`rgb_olh_lease_plan.py\` performs a **GET-only** live admission audit:

\`\`\`sh
python3 experiments/native-rgb/rgb_olh_lease_plan.py \
  --read-only --mock-faults
\`\`\`

It requires the two known hub identities, exactly one resolvable
original active user profile per hub, no prior OpenRGBIntegration,
RGBCluster or Timewarp takeover, and an intact, saved fan/pump
\`SpeedProfiles\` map that matches the live map. Only original profile
names, channel counts and shortened fingerprints are displayed.
It does not call ANY mutating REST endpoint or create/modify any
service; six in-memory fault-injection stages show the desired exact
rollback invariant.

**Critical upstream issue discovered:** OpenLinkHub's
\`SaveUserProfile\` works with a pointer to \`DeviceProfile\`, then edits
\`Path\` and \`Active\` on that object. Moreover,
\`ProcessSetOpenRgbIntegration\` calls \`saveDeviceProfile()\` on the
current profile. A naive 'save, toggle on, toggle off' can silently
overwrite active profile details. The planned takeover must copy an
original *without modifying it*, activate a separate uniquely named
throwaway profile under controlled supervision, and independently
restore the exact original profile on exit/crash. No such mutation is
allowed in Stage 14.

A passed read-only admission and successful in-memory mock are **not**
a proven systemd recovery or verified physical fan update. Next is
durable on-disk session journaling and independently restarted
rollback that survives interruption at each profile operation, with
the cooling daemon never stopped or replaced. Only afterward is a
short, opt-in real RGB trial justified.

## Stage 15 — disk-backed RGB profile crash recovery (MOCK-ONLY)

\`rgb_olh_durable_mock.py\` prototypes a durable recovery state
machine for exactly two Corsair RGB controllers, preserving **complete
synthetic profile objects** (including fan/pump-speed maps), rather
than merely a transient in-memory mode. It is **not** a live fan
controller and has no REST, systemd, HID, I2C or OpenRGB calls.

Features:

- Private directory mode 0700, 0600 JSON and lock files, \`O_NOFOLLOW\`
  readers; fsynced atomic journal, snapshot and test-state replacement.
- Random session ID, Linux boot ID, original owner PID/start-time identity,
  monotonic timeout and SHA-256 of the immutable original snapshot.
- An exclusive flock protects phase transitions; every synthetic RGB
  mutation has an intent checkpoint **before** updating host state.
- A **separate process** runs \`--mock-watch DIRECTORY\`; if the owner
  disappears or its lease expires, it restores the exact original
  synthetic hub profiles to disk, then commits the CLOSED journal.
- Replay after failure **between** restoring state and marking CLOSED
  is idempotent, and late writer steps are refused after timeout.
- Unit tests launch the owner, mutating step commands and recovery
  watcher in different processes, kill/expire the owner after each
  stage and verify full rollback. No fan or cooling commands exist.

No live takeover, automatic persistent unit, actual profile cloning,
or real REST profile restoration is implemented yet. The test
harness runs under normal \`make -C experiments/native-rgb check\`.

Next before any live test: verify concrete profile-creation semantics
on the installed OpenLinkHub build and implement a **separate
systemd-restarted RGB-only REST recovery adapter** with exact active
profile identification and read-back of speed maps. A transient
scratch-profile save that changes the original active profile's
\`Path\` is NOT acceptable. The AIO pump and fans must remain under
OpenLinkHub's existing speed control throughout.

## Stage 16 — read-only on-disk original profiles and exact-byte backups

The live 146-LED topology, 109 Corsair LED locations, and both active
\`default\` profile names have been verified. Upstream OpenLinkHub
\`ChangeDeviceProfile\` *writes the previous active profile and
reapplies speed profiles*, and \`SaveUserProfile\` aliases the live
\`DeviceProfile\` pointer while replacing its path. It is therefore
unsafe to blindly enable OpenRGB integration on a user's active
default profile or assume a profile switch is strictly RGB-only.

Before any live trial, use \`rgb_olh_profile_backup.py\` to verify
original **on-disk bytes** (not only the REST representation):

\`\`\`sh
# READ-ONLY: does not create files or write to any service
python3 experiments/native-rgb/rgb_olh_profile_backup.py --audit

# EXPLICIT OPT-IN: copy exact original JSON files into private user snapshots
python3 experiments/native-rgb/rgb_olh_profile_backup.py --backup
\`\`\`

The audit checks that OpenRGB, persistence and OpenLinkHub are active;
each hub matches its known serial suffix; the saved and live active
profile paths agree; each original path points to a non-symlink
\`database/profiles/<serial>.json\` or
\`database/profiles/<serial>-<name>.json\`; each original JSON contains
the expected serial, path, disabled integration/cluster flags and
the **same cooling speed map** as the running service. Missing or
unreadable original files are a hard stop: do not workaround by
blindly enabling LEDs or disabling any cooling unit.

\`--backup\` adds **no OpenLinkHub writes**. It creates a new random
subdirectory under
\`~/.local/state/tensor-control/olh-profile-safety/\`, with 0700
directory permissions and 0600 exact-byte profile copies plus an
fsynced SHA-256 manifest. This is independent durable source data for
a future recovering service; it does not by itself restore profiles
on a crash or authorize live fan writes. No existing user file is
overwritten. Offline Python tests verify original bytes remain
unchanged, backup permissions, SHA-256 tampering and malformed
profiles. If the OpenLinkHub profile directory is not readable to
the invoking user, report the error and stop; do not modify its
ownership or permissions.

Next: supervised, **restartable real REST recovery** which keeps the
OpenLinkHub process and all 11 fan/pump speed channels in place, and
a validated scratch-profile strategy that does not corrupt the
original. The first physical trial is a short 30-FPS gradient with
explicit authorization after safe rollback is in place.

## Stage 17 — verified snapshot-vs-live restoration admission

The user's original OpenLinkHub \`default\` profile files are backed
up under a **specific new private SHA-256 snapshot directory**.
\`rgb_olh_restore_audit.py\` takes this folder via \`--snapshot\` and
refuses to admit a future recovery if any original profile has changed
on disk, the backup was tampered with, cooling-speed profiles differ,
the hub inventory changes or current services are not active.
It also reports whether the desktop user can write the original
source file (informational, never attempts a write).

\`\`\`sh
python3 experiments/native-rgb/rgb_olh_restore_audit.py \
  --snapshot "$HOME/.local/state/tensor-control/olh-profile-safety/snapshot-3bba4ef15b7bbdcf83382203" \
  --read-only
\`\`\`

Upstream REST contract reviewed: RGB integration
\`POST /api/color/setOpenRgbIntegration\` with \`deviceId\`, \`mode=0\`;
profile select \`POST /api/userProfile/change\` with
\`deviceId\` and \`userProfileName\`. **These are only documented
plans; this tool NEVER calls POST, and it has no live restore option.**
Using either endpoint can persist a profile and the latter can reapply
cooling profiles, so no actual hardware test can rely on these paths
without a separate, independently restarted rollback service and
revalidation of the full cooling speed map.

**Additional independent systemd mock test** (does not modify
OpenRGB/OpenLinkHub/persistence, but creates temporary mock-only
systemd user units):

\`\`\`sh
python3 experiments/native-rgb/rgb_systemd_mock_trial.py --run-mock
\`\`\`

Run only after confirming the three baseline services are active.
The Stage 10 mock test was initially blocked when OpenLinkHub was
inactive; now that OpenLinkHub is active, it can validate on-host
systemd restart behavior. It is **not** a production recovery service.

## Stage 18 — first REAL fan+native RGB morph (five seconds)

**Use this instead of running another mock test**. The verified
146-LED scene is now transmitted by the actual C \`rgb-unified\`
binary to **both** local OpenRGB (6742, 37 LEDs) and OpenLinkHub
(6743, LINK 32 + Commander 77 LEDs) simultaneously. The output is a
continuous, uniform pink-to-blue morph (not flickering/spatial flashes)
over five seconds at **20 target FPS**. A C socket remains open
throughout; latency is subject to the real hardware/USB driver queues.

The launcher uses the existing verified exact-byte source backup,
original active \`default\` profiles and cooling maps. It arms an
**independent transient systemd user service** before touching any
Corsair settings. That service remains alive while the owner runs,
and, on owner death or 14-second deadline, issues only the REST
\`/api/color/setOpenRgbIntegration\` mode=0 for the two pinned hubs;
it verifies OpenRGB integration is disabled and the original
11-channel cooling map stays the same. Restoration retries after
temporary API outages. The launcher also restores both flags in
its own \`finally\` block and runs existing \`rgb-default\`.

**Explicit side effect:** OpenLinkHub's REST toggles persist the
OpenRGBIntegration flag into the *current* \`default\` profile,
and may reserialize the original profile data. They do not change
the fan-speed API or pump-speed API, but original **exact file bytes
are not guaranteed to be identical afterward**. The user's
SHA-256-protected exact original copies remain available under
the private backup directory. Do not run if exact-byte preservation
of the installed OpenLinkHub profile is mandatory. This quick pilot
does not install a boot-time recovery unit: a sudden power loss
during its five seconds is not covered by the transient user unit.
If a problem occurs, run \`rgb-default\` and verify OpenLinkHub cooling.

\`\`\`sh
cd ~/tensor-rgb-test
git pull --ff-only
make -C experiments/native-rgb build/rgb-unified

# ACTUAL 146-LED HARDWARE CHANGES (no sudo)
capture python3 experiments/native-rgb/rgb_live_trial.py --live-5s
\`\`\`

The script needs \`systemd-run --user\`, the OpenLinkHub REST server
at 127.0.0.1:27003, its OpenRGB target at 6743, and native OpenRGB
on 6742. It refuses mismatched controllers, baseline services,
original profile backups and speed maps, and absence of the
independent watchdog. Fan/pump services are **never stopped**.

This is a real proof of colour animation, not a physical FPS
measurement. Confirm visually whether all the Corsair fans and
the AIO housing actually morph; if not, inspect the service logs
for the transient \`tensor-rgb-live-guard-*\` unit. Next steps
should focus on sustained physical LED refresh measurement,
optimizing bus throughput and custom palette/effect controls,
rather than more mock-only infrastructure.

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
