#!/usr/bin/env bash
# Native QML visual study; intentionally runs only in foreground on DP-5.
# Stop with Ctrl+C or the on-screen close button. No autostart or deployment.
set -euo pipefail

REPO="$HOME/.local/state/stillwater/v1.1"
SHELL_QML="$REPO/user/.config/quickshell/stillwater-preview/shell.qml"

[[ -f "$SHELL_QML" ]] || {
    printf 'Missing preview: %s\nFetch the test branch first.\n' "$SHELL_QML" >&2
    exit 1
}
[[ -n "${WAYLAND_DISPLAY:-}" ]] || {
    echo 'This must run from the active Wayland desktop session.' >&2
    exit 1
}
if command -v quickshell >/dev/null 2>&1; then
    QS="$(command -v quickshell)"
elif command -v qs >/dev/null 2>&1; then
    QS="$(command -v qs)"
else
    echo 'Quickshell executable not found.' >&2
    exit 1
fi

echo '=== STILLWATER NATIVE VISUAL TEST ==='
echo 'Output: DP-5 only'
echo 'Interaction: simulated controls, no OS actions'
echo 'Blur/refraction: not enabled (compositor follow-up required)'
echo 'Session: foreground process; press Ctrl+C or click X to close'
echo 'No services, scripts, live configs or system hooks will be modified.'
exec "$QS" -p "$SHELL_QML"
