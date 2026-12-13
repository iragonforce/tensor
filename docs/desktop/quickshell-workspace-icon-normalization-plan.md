# Quickshell workspace icon normalization — implementation plan

> **Latest project-wide status (2026-12-13):** [Quickshell migration handoff](quickshell-migration-handoff-2026-12-13.md). This document describes the icon subsystem, not the whole migration; live installation of the 28px badge pipeline remains unconfirmed.


Status: **initial implementation committed to preview branch; not yet tested live on Tensor**.
The CPU normalizer and QML badge integration are implemented. Automated tests
for synthetic icon artwork pass in the development environment; the user's
Qt/Quickshell rendering and real installed icons still require validation.
No production cutover or Waybar/GTK change has occurred.
Host: `tensor` (Arch / Hyprland 0.57, Quickshell 0.3.2).
Preview branch: `feat/quickshell-clock-preview-20261208`.
Scope: **only Quickshell center workspace app icons**. No Waybar/GTK
workspace strip, production autostart, GPU broker or workspace switching changes.

## Problem and baseline

The live per-workspace app query already maps correctly:
- Workspace 1: Ghostty `com.mitchellh.ghostty` and ChatGPT `Chatgpt`.
- Workspace 3: Proton Mail `proton-mail`, desktop entry
  `proton-mail_proton-mail.desktop` with a Snap SVG.
- Workspace 4: Wallpaper Engine `steam_app_431960` (not Steam client).
- Workspace 5: Steam client `steam`.
- SonoBus workspace 10 is on DP-3, not the DP-5 preview.

The live renderer `MonochromeAppIcon.qml` displays an untrimmed vendor icon
as a 25 px QML `Image`, then applies `MultiEffect { saturation: -1.0;
contrast: 0.65 }` with scale 1.07. Vendors supply inconsistent icon
padding and backgrounds, so results look like black/white circles, square
plates or tiny app artwork. Pure white `brightness/colorization` was tried
and erased details on opaque backgrounds; do **not** repeat it.

## Desired visual language

- Uniform square **28 × 28 px** per app, **7 px radius**, with a fixed neutral
  translucent graphite backing and a subtle one-pixel stroke.
- Optical logo area **20–22 px**, centered by actual foreground bounds
  rather than the original asset canvas dimensions.
- Monochrome foreground **near-white** (`#F3F7FC` on active,
  `#CFD9E3` inactive); transparent negative space stays transparent.
- High-quality vector or >=96 px input, render at 2–4x the target size
  and downsample once with Lanczos to minimize jagged edges.
- Workspace button width based on 28 px badge units and the existing
  3 px spacing. Keep hover-to-number, active underline and `+N` overflow.
- No fake static app fallback: empty workspace shows its numeric ID.

## Implementation stages

### 1. Normalize asset selection, not window tracking

Retain `WorkspaceApps.js` for live Hyprland class identity/dedup and
per-workspace placement. Keep `WorkspaceStrip.qml` desktop-entry lookups,
including exact Ghostty, ChatGPT, Proton Mail and Steam-game distinctions.

Introduce `WorkspaceIconSources.js` (or a narrow helper in the current
resolver): prefer existing theme `-symbolic` SVGs when available, then
scalable regular SVGs, then the highest quality installed raster/icon
source. Never silently map `steam_app_<id>` to the Steam client icon.
Use the actual desktop entry's icon path (including Snap absolute SVG paths).

### 2. Generate user-local normalized assets

Add `user/.config/quickshell/tensor/scripts/normalize-workspace-icon.py`
with deterministic, on-demand output in
`$XDG_CACHE_HOME/tensor-quickshell/workspace-icons/`.
Dependencies must be checked before choosing implementation; Python Pillow
plus a local SVG rasterizer are candidates. Do not install packages blindly.

Pipeline:
1. Resolve a local source and fingerprint path, modification time and
   normalization profile; reject missing/untrusted source paths.
2. Rasterize SVG at >=128 px or load a high-res PNG without enlarging a
   tiny bitmap into fake detail.
3. For icons with real transparency, crop to their alpha bounding box,
   preserving 2 px of optical breathing room.
4. For icons with opaque branded backgrounds, **do not pretend generic
   automatic background removal is reliable**. Prefer an installed
   `-symbolic` variant or use a curated per-app extraction profile with
   visual tests. Fall back to contrast-preserving grayscale when a clean
   silhouette is not available.
5. Center the resulting foreground on a transparent, equal-size 96 px
   canvas and save lossless RGBA PNG; do not bake a black/white badge into
   each file. Render at a fixed 20–22 px optical size within a 28 px badge.
6. Use atomic replacement for cache output and limit work to cache misses.
   All processing is CPU-only; avoid waking the RTX 5070 in visual standby.

Prefer a cache key based on app identity, source fingerprint, profile
version and content hash. No network fetches and no copyrighted vendor
images committed to the public `tensor` repository.

### 3. Render one uniform badge in QML

Change `MonochromeAppIcon.qml` to own an explicit 28×28 `Rectangle`:
shared radius, border, backdrop and clip behavior. Render the normalized
transparent image at a fixed optical size in that badge. For already
normalized silhouettes apply a white/grey tint using alpha only, so dark
vendor background plates can never reappear; for unprocessed fallback
sources keep neutral desaturation rather than bleaching internal contrast.

Use `Image { smooth: true; mipmap: true }` for raster fallback.
Qt's Image supports SVG rasterization via Qt SVG plugin and mipmap
filtering for downscaling, but mipmap does not magically remove vendor
internal padding. Keep image error / missing source fallback, as well
as accessible tooltip with full application title.

Change only workspace button width accounting in `WorkspaceStrip.qml`.
Icon generation should be triggered only for a newly observed app or
cache miss, not per 170 ms Hyprland event. The current event debounce,
saved workspace order, monitor filtering and click behavior remain intact.

### 4. Deterministic validation

Extend `shared/tests/test_tensor_quickshell_workspace_apps.py` with:
- Source resolution for `com.mitchellh.ghostty`, `Chatgpt`,
  `proton-mail`, `steam_app_431960`, and `steam`.
- Two Ghostty windows deduplicate into one icon; moving/closing windows
  updates the correct workspace; DP-3 is excluded.
- Transparent icon test removes blank exterior bounds without losing
  interior holes; opaque-background icon falls back safely without
  pretending to be a white silhouette.
- Repeat normalization yields byte-identical cache output; no raster
  interpolation on every QML frame.
- QML source tests check shared badge geometry, icon spacing,
  fixed backdrop and absence of full-white `brightness: 1.0`.
- Live visual acceptance: compare a 4x cropped screenshot of preview
  vs GTK, with workspace 1 Ghostty+ChatGPT, workspace 3 Proton Mail,
  workspace 4 Wallpaper Engine, workspace 5 Steam.

Acceptance: application identity readable at a glance, consistent
badge geometry and optical scale, no illegible white discs,
no per-frame CPU work, no GPU wake, no QML warnings, and workspace
switching / empty IDs / hover numbers unchanged.

## Safe rollout

One preview-only branch commit per stage, pinned Git blob verification,
tests before installation. Stop the preview only for the install,
then run `capture bar`; keep the existing GTK strip and Waybar as a
comparison/reference. If normalized art fails for any app, render the
existing grayscale icon inside the common tile rather than hiding it.

## Initial implementation notes (December 10, 2026)

- `scripts/normalize-workspace-icons.py` reads local installed desktop entries,
  absolute SVG/PNG paths and icon theme candidates. A single CPU-only batch
  process is initiated only when the unique set of DP-5 app identities and
  candidates changes. It does not poll every 170ms Hyprland event.
- Original icons are normalized to a transparent 96px RGBA image with at
  most a 78px optical logo. Flat opaque outer backgrounds are removed only
  when four corners/edges agree; otherwise preserve the logo as grayscale.
  Transparent stroke-only icons are recolored near-white using their
  alpha mask. Solid round icon plates are not forcibly flattened into
  featureless white disks.
- Normalized icons are content-addressed by source bytes, class and
  renderer version, then written atomically beneath
  `$XDG_CACHE_HOME/tensor-quickshell/workspace-icons` (or
  `~/.cache/tensor-quickshell/workspace-icons`). Never commit vendor art.
- `MonochromeAppIcon.qml` is now a consistent 28px dark translucent
  badge with 7px rounded corners, a 1px hairline and a 26px smooth
  mipmapped icon viewport. Original grayscale icons remain visible
  when normalization is missing/slow or a file cannot be processed.
- `WorkspaceStrip.qml` retains live Hyprland app membership, its 3-icon
  cap, mouse-over workspace number and saved order, while sharing a single
  QML `Process` for the whole icon batch. This follows Quickshell guidance
  to avoid a process per widget.
- Synthetic Pillow tests cover alpha holes, flat opaque backgrounds,
  nonuniform fallback, a transparent stroke mask, cache reuse, missing
  sources and SVG rendering when `rsvg-convert` is present.
- Still outstanding: on-host QML preview and screenshot comparison
  against user-installed Ghostty, ChatGPT, Proton Mail, Wallpaper Engine
  and Steam icons. Tune specific variants only if one app fails the
  objective recognizability/optical-size tests.
