# Stillwater Glass v1.1 — isolated desktop redesign

Status: **baseline verified locally; implementation not deployed**  
Branch: `test/stillwater-glass-v1.1` (branched from `main`)  
Host: Tensor (Arch Linux, Hyprland)  
Scope: Hyprland, hypridle/hyprlock, Quickshell, SwayNC, Walker; Waybar/Rofi remain available as existing components/fallbacks.

## Design contract

- Dark mode **only**.
- Reference HTML preset: **clarity 40**, **refraction 100**, **reflection 100**, **blur 1 px**.
- These are *design-control values*, **not** interchangeable Hyprland, QML, GTK, or shader parameters.
- Aim for clear neutral optical glass with edge reflections/lensing, controlled tint and dynamic contrast; avoid opaque white frosting.
- Keep informational content legible against black, white, colorful and moving backgrounds.
- Motion should convey transitions and state, be interruptible, and respect reduced-motion settings.
- Preserve existing keybindings, services, GPU-idle logic, notifications, launcher workflows, and authentication behavior.

## Current repository coverage

| Component | Tracked snapshot in `main` at branch creation | Live baseline |
|---|---|---|
| Hyprland | `user/.config/hypr/hyprland.lua` | local only (commit `a2f9a6b`) |
| hypridle | `user/.config/hypr/hypridle.conf` | local only (`072589b`) |
| hyprlock | `user/.config/hypr/hyprlock.conf` | local only (`71eea0e`) |
| Quickshell | Not tracked in source-tree inventory | local only (`4518b5a`) |
| SwayNC | `user/.config/swaync/config.json`, `style.css` | local only (`396afa2`) |
| Walker | Theme/config not tracked in source-tree inventory; helper scripts tracked | local only (`27200c8`) |
| Waybar | Config and stylesheet tracked | local only (`f756f91`) |
| Rofi | Config and styles tracked | local only (`73a269f`) |

The live baseline completed on **2026-12-09 at 19:32 UTC** and is stored privately on Tensor under:

`~/.local/state/stillwater/baselines/20261209T193213Z-3340492/`

Archive: `original-configs.tar.gz`  
Archive SHA-256: `63c32ea4e0e4eb6c796b5b10d98087fb2e4fa4cbeed49be609714fa6cf17ea3e`  
Rollback helper: `restore-component.sh`  
All eight private Git component commits succeeded; Gitleaks scanned them; no live files changed, no services restarted, nothing pushed. **The local backup and commits are not on GitHub.** Preserve them on Tensor and do not publish the archive.

## Git and ownership rules

Per repository `AGENTS.md`, `iragonforce/ops` owns shared infrastructure and deployment assets; the `tensor` repository is mostly a **reviewed public snapshot**, not an auto-deployment source. `user/.config/hypr/hyprland.lua` and `user/.config/hypr/scripts/session-start.sh` are exceptions and are authoritative here. Do not overwrite live configuration or upstream `ops` changes automatically.

- Never publish the private baseline archive or an entire unreviewed `~/.config` directory.
- Before copying any live file into this **public** branch, review it for secrets, private paths, authentication state, and generated content. Stage exact paths only; run Gitleaks.
- Match the live version, not the older GitHub copy, before proposing edits.
- Keep changes in small, component-specific commits and list test evidence.
- No `git push --force`, no deployment or service restart without the relevant validation.

## Work sequence

1. Reconcile local Git baseline against this branch and `ops`; review and commit only safe missing or changed source files, especially Quickshell and Walker.
2. Implement compositing and reusable material tokens; verify actual live background refraction separately from browser CSS effects.
3. Implement Quickshell shell surfaces; review keyboard controls, display layouts, and frame-time/GPU cost.
4. Apply compatible material styling to SwayNC and Walker. Do not claim QML shaders or CSS backdrop filters are natively portable to GTK.
5. Update hyprlock appearance while preserving hypridle's existing timing, media deferral, and standby functions.
6. Validate stress cases (black/white/busy background, portrait/ultrawide, reduced motion) and record per-component revert commits.

## Acceptance criteria

- Dark-only glass stays visible on nearly-black and pure-white backdrops.
- Each component uses the same hierarchy of clear/control/panel/lock materials.
- Refraction/reflection claims correspond to effects actually observed on Wayland, not merely in the React concept.
- No regression to existing Quickshell services, SwayNC notifications, Walker commands, GPU-lease/visual standby flow, or lock security.
- All changes are reversible: private archive + per-component branch commits + clear deploy/rollback procedure.

See `material-tokens.json` for the initial cross-tool design contract. It is a specification, not a deployable configuration.

## Progress log

### 2026-12-09 — Live baseline reconciliation

Read-only audit from Tensor reported: Hyprland, hypridle, hyprlock, Waybar, and Rofi identical; SwayNC differed; Quickshell (20 files) and Walker (3 files) were live-only.

SwayNC changes safely reconciled **on this test branch only**, in separate commits:

- `f3f845f` — `user/.config/swaync/config.json`: disable notification 2FA action, compact popup width to 320px, and pin notifications/control center to DP-5. The change also reproduces live two-space JSON formatting. Verified live blob SHA prefix: `326d5f2`.
- `5b58df4` — `user/.config/swaync/style.css`: preserve existing compact notification spacing, timing, sizing and hover effects. Verified live blob SHA prefix: `a4449ba`.

**No new glass design is deployed.** Live configuration was not changed. Quickshell and Walker remain pending file-content review; source inventory alone does not authorize copying private code into a public GitHub repository. The branch must not be used for unattended deployment.

### 2026-12-09 — Quickshell and Walker archive review

User supplied the live source archive `stillwater-source-review.tar.gz` (28,635 bytes; SHA-256 `2f1e070b55cd8d5eb05e71582829e67ed96aac0fcd4d5c0a641db427f0fdfb2b`).

- 19 Quickshell files, including main shell, components, metrics scripts, and separate notification-details shell.
- 3 Walker files: `config.toml`, expanded GTK XML layout, and stylesheet.
- Python modules parsed with AST; XML and TOML parsed successfully; no obvious credential, token, key, email, or remote URL patterns appeared in the source scan.
- Quickshell main shell is *preview-only*, deliberately positioned below Waybar on DP-5; it must **not** replace Waybar or the existing GTK workspace strip until feature parity is established.
- Preserve Quickshell's same-user Unix socket for notification details and its monitoring scripts, event handlers, and GPU/standby interactions.
- Branch allowlist updated to permit the 22 reviewed source paths while keeping generated caches ignored.
- `scripts/stillwater-import-reviewed.sh` is a one-time local importer. It requires the private review archive, verifies its SHA-256 and exact contents against live files, enables Gitleaks hooks, and creates independent Quickshell and Walker commits on the test branch.
- **Import pending:** do not describe the 22 source files as committed until the local importer completes and its push is verified.
- No live configurations or services have been modified.

### 2026-12-09 — Import blocked by newer live Quickshell icon work

The checksum-pinned archive itself passed verification, but the importer correctly stopped before copying anything because the live `AudioIndicator.qml` differs. A follow-up read-only comparison identified six changed files since the review archive:

- `quickshell/tensor/components/BluetoothIndicator.qml`
- `quickshell/tensor/components/AudioIndicator.qml`
- `quickshell/tensor/components/SsdIndicator.qml`
- `quickshell/tensor/components/GpuIndicator.qml`
- `quickshell/tensor/components/SystemIndicator.qml`
- `quickshell/tensor/components/NetworkIndicator.qml`

The live AudioIndicator now imports `Icons.js` and references exported symbols for audio icons instead of inline glyphs. This dependency was **not in the original reviewed archive**; the next snapshot must include it and any related new files. Do not weaken the SHA-256, file-inventory or live-file-drift checks. Preserve the original review archive, obtain and inspect an updated review archive, update the allowlist and checksum only after that review, and then repeat the import into isolated Git commits. No live file was overwritten.

### 2026-12-09 — Updated source archive prepared on Tensor (review pending)

User's console output confirms a replacement `stillwater-source-review-v2.tar.gz` (~29 KB), SHA-256 `1bdee757cf72d19118df7ea0aebd33aab225372b1a9e7fcd0c2182c4f84a4f9a`, with 20 Quickshell and 3 Walker files. The new Quickshell inventory adds `tensor/components/Icons.js`; there are no compiled Python caches in the listing. Gitleaks reported no leaks in either live source directory (140,688 bytes and 7,308 bytes scanned).

The new source bytes **have not been attached or inspected yet**, so the import script remains pinned to the prior reviewed archive and must not be run for v2. The `.gitignore` allowlist now includes the new `Icons.js` path. After the v2 archive is attached and reviewed, update the importer's archive name, SHA-256 and exact inventory, then import Quickshell and Walker in separate commits.

### 2026-12-09 — v2 source review complete; visual-approval gate

Reviewed the attached `stillwater-source-review-v2.tar.gz` bytes (28,977 bytes; SHA-256 `1bdee757cf72d19118df7ea0aebd33aab225372b1a9e7fcd0c2182c4f84a4f9a`). Contains **20 Quickshell source files and 3 Walker files**. No symlinks or other non-file/directory tar entries. Python AST, Walker XML, and TOML parsing passed. The user independently ran Gitleaks on both live source trees with no leaks detected.

Delta against v1: 6 Quickshell indicators changed (Audio, Bluetooth, GPU, Network, SSD, System); all changes are icon glyph consolidation and sizing/selection in these six components. New `quickshell/tensor/components/Icons.js` centralizes Nerd Fonts 3.5 Material Design Icons glyphs. No Walker files changed in the source comparison. `quickshell/tensor/shell.qml` still declares an incremental preview beneath active Waybar, not a replacement shell.

The source importer now pins v2's archive path, SHA-256 and **23-file** allowlist, and rejects live drift. Import into the test branch remains separate from actual desktop deployment.

**VISUAL APPROVAL REQUIRED:** The user has not yet inspected the Stillwater redesign running on the actual OS. Importing baseline source to Git is not design acceptance. Do not enable or install a Stillwater QML, GTK, compositor, or lockscreen change on the live desktop before building a separate native test that the user can start and stop without interrupting Waybar, SwayNC, Walker, hypridle, or display standby logic. Capture screenshots from DP-5 and DP-3, include black/white/busy backgrounds, and distinguish genuine compositor effects from React-only optical demonstrations. Provide a single explicit per-component rollback procedure before deployment.

### 2026-12-09 — Immutable baseline import, live drift tolerated

The second attempt with the fully reviewed and SHA-256-verified v2 archive stopped on newly edited `WorkspaceStrip.qml`. This demonstrates that requiring equality with continuously edited live QML files is unsuitable for an archival Git import.

The test-branch importer now performs the following operations without relaxing the **archive checksum** or **exact 23-file inventory** checks:
1. Verify the reviewed v2 tarball hash, file types, exact whitelist, UTF-8, Python syntax, TOML, and XML.
2. **Report** any live files that differ from the reviewed snapshot, rather than failing or copying live changes over the archive.
3. Copy only the vetted archive bytes into the *isolated test Git clone*, using distinct Quickshell and Walker commits and the repository's Gitleaks hooks.
4. Push to the test branch; **never** write to `~/.config`, restart user services, or deploy the frozen snapshot.

The new QML edits (including WorkspaceStrip changes after 15:00 local) are **not included** in the v2 Git baseline. Reconcile against current live configuration before writing or deploying any new Quickshell behavior. Do not confuse archived baseline import with the user's visual approval of Stillwater.

### 2026-12-13 — Editorial Mono / Liquid Glass as the native implementation reference

User selected `sudarshanmg/liquid-glass` (MIT, upstream revision `e1dffd3`) as the **technical baseline**, under the design direction **“Apple-like, not Apple”**. See [liquid-glass-reference.md](liquid-glass-reference.md) for source-level analysis, adaptation decisions, existing Tensor constraints and the five-stage rollout.

An **opt-in native optics pilot** is committed under `user/.config/quickshell/stillwater-preview/`:
- MIT upstream sources `shaders/chromeedge.frag` and `shaders/refract.frag` with the original `LICENSE.upstream`.
- Local QML adapters `OpticalEdge.qml` and `OpticalRefraction.qml`.
- The isolated preview now has an **OPTICS ON/OFF** button; live screencopy only activates in LIVE mode while ON, and edge lighting uses the native shader.
- `scripts/stillwater-visual-test.sh` compiles `.qsb` shader binaries locally in a throwaway runtime directory and launches the independent shell. Requires `qsb` and Quickshell Wayland screencopy support.

**State:** source committed and static brace/structure checks passed; Qt shader compilation and live appearance remain **unverified on Tensor**. The pilot does **not** replace Waybar, SwayNC, Walker, hyprlock, Ghostty, Keycue or Hyprland configuration. The source is attributed under MIT, not branded as an Apple product.

**Next verification:** launch the opt-in DP-5 optical pilot, confirm native QML errors are absent, test LIVE/BLACK/WHITE/SPLIT, measure FPS and observe what happens when OPTICS is switched off. Only then expand to bottom capsule, shared global light, launcher and control-center motion.
