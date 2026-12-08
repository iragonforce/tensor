# Omasnap screenshot workflow (Tensor)

Verified on Tensor, 2026-12-08. This is a public, reviewed snapshot of the **installed configuration** and a proposed keybinding migration; it is **not** an automatic deployment recipe. The private `iragonforce/ops` inventory remains authoritative for deployments.

## Installed

- Omasnap **v1.27.0** (Git tag `v1.27.0`, source checkout at `~/.local/src/omasnap`), compiled with CMake/Ninja and installed under `~/.local/bin/omasnap`.
- Native Wayland/Hyprland screenshot selection, preview stack, annotation editor and clipboard integration; no separate image editor is required.
- Installed `~/.config/omasnap/omasnap.conf`:

  ```ini
  [output]
  autosave = true
  directory = ~/screenshots
  ```

- Manually tested and reported working on Tensor. `omasnap --capture-region` selects an area, automatically saves to `~/screenshots/`, copies the PNG to the clipboard, and shows an interactive thumbnail. The upstream preview dismisses after **seven seconds of idle time**, not 30 seconds. Hover and pin controls can prolong it.
- Upstream default filename is `screenshot-{date}_{time}-{app}.png` (omit the app portion when empty); this differs from the prior `Screenshot YYYY-MM-DD at H.MM.SS AM.png` names.

## Reproduce installation

Install dependencies (Arch Linux):

```bash
sudo pacman -S --needed base-devel cmake ninja pkgconf qt6-base layer-shell-qt libdeflate wayland wayland-protocols wl-clipboard xdg-utils tesseract tesseract-data-eng
```

Build the **pinned** version, using a clean checkout if necessary:

```bash
git clone --depth 1 --branch v1.27.0 https://github.com/omacom/omasnap.git ~/.local/src/omasnap
cmake -S ~/.local/src/omasnap -B ~/.local/src/omasnap/build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build ~/.local/src/omasnap/build --parallel
cmake --install ~/.local/src/omasnap/build
~/.local/bin/omasnap --version
```

A repeat installation should reuse or update the existing source directory rather than cloning over it.

Test from the graphical Hyprland session (intentionally **without** `capture`, which replaces the clipboard contents with terminal output):

```bash
~/.local/bin/omasnap --capture-region
```

## Hotkey migration (requires separate live verification)

The **last verified** live screenshot script `~/.local/bin/screenshot-region` uses `slurp`, `grim`, and `wl-copy`; installing Omasnap alone **does not** replace the Print key. Keep the old script as a rollback until a new binding is validated.

Desired mappings:

| Shortcut | Desired action |
| --- | --- |
| `Print` | `$HOME/.local/bin/omasnap --capture-region` |
| `Super+Shift+3` | Move focused (under-cursor) window to workspace 3, following it |
| `Super+Shift+4` | Move focused (under-cursor) window to workspace 4, following it |

Hyprland Lua binding example, after removing old screenshot shortcuts and any duplicate workspace-movement bindings:

```lua
hl.bind("Print", hl.dsp.exec_cmd("omasnap --capture-region"))
hl.bind("SUPER + SHIFT + 3", hl.dsp.window.move({ workspace = "3", follow = true }))
hl.bind("SUPER + SHIFT + 4", hl.dsp.window.move({ workspace = "4", follow = true }))
```

Do not blindly copy the public repository's `hyprland.lua` onto Tensor: the public snapshot may lag behind the current live configuration. Inspect the actual bindings first and preserve unrelated local changes. Reload with `hyprland-reload`, then test the bindings. Do not use `capture` between taking a screenshot and pasting it.

## GPU acceleration: source-reviewed, not fully GPU-rendered

**Omasnap v1.27.0 is not proven to be an end-to-end GPU-accelerated application.** Its screenshot retrieval uses Wayland `ext-image-copy-capture` with **`wl_shm` + `mmap`** buffers in `src/surface-capture.cpp`; the editor and preview are **Qt Widgets** with `QPainter` in `src/editor.cpp` and `src/pin.cpp`. Export/annotation rendering also paints into `QImage`. These are primarily **CPU-backed** image processing and painting paths, rather than an explicit Vulkan/OpenGL/Qt Quick GPU renderer.

Hyprland itself performs GPU compositing of the resulting windows on Tensor's NVIDIA/AMD display configuration. NVIDIA driver availability, `nvidia-smi`, and GPU activity during screenshots are **not** proof that the Omasnap painting/export algorithms execute on the GPU. Likewise `QSG_INFO=1` is not a meaningful Omasnap-only test because it does not use Qt Quick.

For a true hardware-accelerated Omasnap pipeline, upstream would need changes (e.g., DMABUF capture/import, GPU-backed rendering such as Qt RHI/OpenGL/Vulkan and benchmarking) with a software fallback and cross-GPU testing on DP-5/DP-3. Do not force Qt render backend environment variables without an actual GPU path and regression tests.

Upstream sources, pinned release:
- [README](https://github.com/omacom/omasnap/blob/v1.27.0/README.md)
- [CMakeLists.txt](https://github.com/omacom/omasnap/blob/v1.27.0/CMakeLists.txt)
- [Wayland shared-memory capture](https://github.com/omacom/omasnap/blob/v1.27.0/src/surface-capture.cpp)
- [Qt Widgets preview](https://github.com/omacom/omasnap/blob/v1.27.0/src/pin.cpp)
- [Qt Widgets editor](https://github.com/omacom/omasnap/blob/v1.27.0/src/editor.cpp)

## Follow-up validation

- Test a region capture, editor, hover/pin, multiple thumbnails, and clipboard paste without calling `capture` in between.
- Verify PNGs land under `~/screenshots/`.
- Verify actual `hyprctl -j binds` output for `Print` and `Super+Shift+3/4` *after* applying the desired keybinding migration.
- Leave 30-second timeout and exact macOS shrink animation as future feature work unless changed upstream.
