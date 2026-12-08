# Omasnap screenshot workflow (Tensor)

Verified on Tensor, 2026-12-08. This is a public, reviewed snapshot of the **installed configuration** and verified keybinding changes; it is **not** an automatic deployment recipe. The private `iragonforce/ops` inventory remains authoritative for deployments.

## Installed

- Omasnap **v1.27.0** (Git tag `v1.27.0`, source checkout at `~/.local/src/omasnap`), compiled with CMake/Ninja and installed under `~/.local/bin/omasnap`.
- Native Wayland/Hyprland screenshot selection, preview stack, annotation editor and clipboard integration; no separate image editor is required.
- Installed `~/.config/omasnap/omasnap.conf`:

  ```ini
  [output]
  autosave = true
  directory = ~/screenshots
  ```

- Manually tested and reported working on Tensor. `omasnap --capture-region` selects an area, automatically saves to `~/screenshots/`, copies the PNG to the clipboard, and shows an interactive thumbnail. **Tensor's local Omasnap build uses a verified 15-second idle preview timeout** plus the existing 250 ms fade; hovering pauses the timer and pinning prevents dismissal. Upstream **v1.27.0 defaults to 7 seconds**. This difference is a local source patch, not an INI setting.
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


### Reproduce Tensor's 15-second preview timeout

Omasnap v1.27.0 **does not expose the idle timeout as a config option**. The Tensor-specific change updates exactly three occurrences in the upstream source: the `PinExpiry` header comment, the header's `remainingMs_` initializer, and the reset in `PinExpiry::setKept`. All other behavior, including the 250 ms fade, is unchanged.

After cloning the pinned source (and **before** building for a fresh installation), apply the change with this **idempotent, fail-closed** command:

```bash
capture python - <<'PY'
from pathlib import Path

root = Path.home() / ".local/src/omasnap/src"
patches = {
    "pin-expiry.hpp": (
        ("seven seconds of idle time", "15 seconds of idle time"),
        ("int remainingMs_ = 7000;", "int remainingMs_ = 15000;"),
    ),
    "pin-expiry.cpp": (
        ("remainingMs_ = 7000;", "remainingMs_ = 15000;"),
    ),
}
updated = {}
for filename, replacements in patches.items():
    path = root / filename
    original = path.read_text()
    result = original
    for old, new in replacements:
        if result.count(old) == 1 and new not in result:
            result = result.replace(old, new)
        elif result.count(new) == 1 and old not in result:
            pass  # Already customized
        else:
            raise SystemExit(f"Unrecognized Omasnap source in {path}: {old!r}")
    updated[path] = result

# All checks completed before writing.
for path, content in updated.items():
    if content != path.read_text():
        path.write_text(content)
print("Omasnap preview timeout source: 15 seconds")
PY
```

For an already-built installation, **rebuild and install** the patched binary:

```bash
capture bash -c '
set -euo pipefail
src="$HOME/.local/src/omasnap"
cmake --build "$src/build" --parallel 4
cp -p "$HOME/.local/bin/omasnap" "$HOME/.local/bin/omasnap.before-15s-$(date +%Y%m%d-%H%M%S)"
cmake --install "$src/build"
"$HOME/.local/bin/omasnap" --version
'
```

Note: changing `~/.config/omasnap/omasnap.conf` alone cannot change this timeout. A future upstream version may move the code or expose a proper setting; in that case, the version-specific patch above deliberately refuses to guess. After a reinstall from **unpatched** source, repeat the patch and rebuild.

**Validation on Tensor (2026-12-08):** the user captured a screenshot and confirmed its floating preview stayed for **15 seconds**. The built-in hover-to-pause, pinning, stacking, and fade logic were not altered. The 15-second expiry was manually verified; no GPU-specific speedup is implied by this patch.

Test from the graphical Hyprland session (intentionally **without** `capture`, which replaces the clipboard contents with terminal output):

```bash
~/.local/bin/omasnap --capture-region
```

## Live Print Screen binding and workspace shortcuts

On 2026-12-08, the user verified that the **live** Print Screen key launches Omasnap. The current working Lua binding is `hl.bind("Print", hl.dsp.exec_cmd("bash -lc '$HOME/.local/bin/omasnap --capture-region'"))`. The previous `~/.local/bin/screenshot-region` script uses `slurp`, `grim`, and `wl-copy` and remains available as a rollback. Installing Omasnap alone does not replace existing Hyprland keybinds.

**Snapshot status:** the public `user/.config/hypr/hyprland.lua` now records the confirmed Print/Omasnap and Super+Shift+3/4 bindings as of commit `de06e62`. Only those keybindings were synchronized from available live evidence; other lines were not byte-for-byte compared with the workstation. Before restoring the complete file, compare it against the running host and preserve any other local changes.

Committed mappings:

| Shortcut | Action |
| --- | --- |
| `Print` | `$HOME/.local/bin/omasnap --capture-region` |
| `Super+Shift+3` | Move focused (under-cursor) window to workspace 3, following it |
| `Super+Shift+4` | Move focused (under-cursor) window to workspace 4, following it |

The committed Hyprland Lua configuration contains:

```lua
hl.bind("Print", hl.dsp.exec_cmd("bash -lc '$HOME/.local/bin/omasnap --capture-region'"))
hl.bind("SUPER + SHIFT + 3", hl.dsp.window.move({ workspace = "3", follow = true }))
hl.bind("SUPER + SHIFT + 4", hl.dsp.window.move({ workspace = "4", follow = true }))
```

Do not blindly replace the live `hyprland.lua`: repository snapshots can lag other local modifications. Compare the entire file before any restore. Reload with `hyprland-reload` if applying a new binding locally, then test. Do not use `capture` between taking a screenshot and pasting it.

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
- Verify the locally patched **15-second** preview after rebuilding or reinstalling Omasnap. The original 30-second request was superseded by the user's verified preference for 15 seconds; the exact macOS shrink animation remains a separate enhancement.
