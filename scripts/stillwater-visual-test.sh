#!/usr/bin/env bash
# Stillwater isolated QML + Qt Shader Tools experiment.
# Foreground-only, no autostart, no live config writes, no service changes.
set -euo pipefail

REPO="$HOME/.local/state/stillwater/v1.1"
SOURCE="$REPO/user/.config/quickshell/stillwater-preview"

[[ -f "$SOURCE/shell.qml" ]] || {
    printf 'Missing preview: %s\nFetch the test branch first.\n' "$SOURCE/shell.qml" >&2
    exit 1
}
[[ -n "${WAYLAND_DISPLAY:-}" ]] || {
    echo "Run from the active Hyprland Wayland session." >&2
    exit 1
}
if command -v quickshell >/dev/null 2>&1; then
    QS="$(command -v quickshell)"
elif command -v qs >/dev/null 2>&1; then
    QS="$(command -v qs)"
else
    echo "Quickshell not found (qs/quickshell)." >&2
    exit 1
fi
# Arch packages Qt Shader Baker under /usr/lib/qt6/bin, not always in PATH.
if command -v qsb >/dev/null 2>&1; then
    QSB="$(command -v qsb)"
elif [[ -x /usr/lib/qt6/bin/qsb ]]; then
    QSB="/usr/lib/qt6/bin/qsb"
else
    echo "Qt Shader Baker not found. Install Arch package qt6-shadertools." >&2
    echo "Expected: /usr/lib/qt6/bin/qsb. No changes were made." >&2
    exit 1
fi

RUNTIME="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}"
[[ -d "$RUNTIME" ]] || { echo "No private runtime directory"; exit 1; }
SCRATCH="$(mktemp -d "$RUNTIME/stillwater-optics.XXXXXX")"
cleanup() {
    [[ -n "${SCRATCH:-}" && -d "$SCRATCH" ]] && rm -rf -- "$SCRATCH"
}
trap cleanup EXIT

# All compiled artifacts remain in this disposable runtime directory.
cp -a -- "$SOURCE/." "$SCRATCH/"
for shader in refract chromeedge; do
    [[ -f "$SCRATCH/shaders/$shader.frag" ]] || {
        echo "Missing source shader: $shader"; exit 1;
    }
    "$QSB" --glsl "100 es,120,150" --hlsl 50 --msl 12 \
        -o "$SCRATCH/shaders/$shader.frag.qsb" \
        "$SCRATCH/shaders/$shader.frag"
done

echo "=== STILLWATER NATIVE OPTICS PREVIEW ==="
echo "DP-5 only; no automatic startup or OS controls."
echo "Prismatic edge shader: native QtQuick."
echo "Live screencopy refraction: OFF by default. Click OPTICS ON while in LIVE."
echo "Only local GPU textures; captures are not stored or transmitted."
echo "Close with X or Ctrl+C. Tested components of live desktop remain unchanged."
"$QS" --no-duplicate -p "$SCRATCH/shell.qml"
