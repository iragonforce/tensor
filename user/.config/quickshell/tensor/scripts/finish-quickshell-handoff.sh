#!/usr/bin/env bash
# Finish the interrupted Quickshell/Waybar handoff without changing Hyprland Lua.
# The previous stage already installed production QML and the user service.
set -Eeuo pipefail
[[ "$#" -eq 1 ]] || { echo "Usage: finish-quickshell-handoff.sh <pinned Git commit>" >&2; exit 2; }
[[ "$(hostname -s)" == tensor && -n "$(printenv WAYLAND_DISPLAY 2>/dev/null || true)" ]] || {
  echo "STOP: run on Tensor within its graphical session" >&2; exit 2;
}
repo="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
[[ "$(git -C "$repo" rev-parse HEAD)" == "$1" ]] || { echo "STOP: checkout differs from pinned commit" >&2; exit 2; }
config="$HOME/.config/quickshell/tensor"
unit="$HOME/.config/systemd/user/quickshell-bar.service"
[[ -f "$unit" && ! -L "$unit" ]] || { echo "STOP: Quickshell unit not installed" >&2; exit 2; }
[[ "$(git hash-object "$unit")" == "$(git -C "$repo" rev-parse "$1:user/.config/systemd/user/quickshell-bar.service")" ]] || {
  echo "STOP: Unit drift; preserve local edits" >&2; exit 2;
}
for file in shell.qml components/WorkspaceStrip.qml components/LeftPill.qml components/Clock.qml; do
  live="$config/$file"
  [[ -f "$live" && ! -L "$live" ]] || { echo "STOP: Missing $live" >&2; exit 2; }
  [[ "$(git hash-object "$live")" == "$(git -C "$repo" rev-parse "$1:user/.config/quickshell/tensor/$file")" ]] || {
    echo "STOP: QML drift in $live" >&2; exit 2;
  }
done
echo "=== FINISH EXISTING QUICKSHELL INSTANCE ==="
systemctl --user stop quickshell-bar.service 2>/dev/null || true
# Quickshell v0.3.2 may segfault while tearing down ScreencopyView via
# normal IPC shutdown. Identify the *bar config* from Quickshell's own
# registry and terminate only its process; never touch Keycue's own config.
python3 - "$config/shell.qml" <<'PY'
import json, os, pathlib, signal, subprocess, sys, time
target = str(pathlib.Path(sys.argv[1]).resolve())
uid = os.getuid()

def listed():
    cmd = subprocess.run(["qs", "list", "--all", "-j"], capture_output=True, text=True)
    if cmd.returncode:
        raise RuntimeError("qs list failed: " + (cmd.stderr or cmd.stdout).strip())
    s = cmd.stdout.strip()
    if not s or "No running instances." in s:
        return []
    data = json.loads(s)
    if not isinstance(data, list):
        raise RuntimeError("Quickshell instance listing was not an array")
    return data

matching = [i for i in listed() if i.get("config_path") == target]
for item in matching:
    pid = item.get("pid")
    if type(pid) is not int or pid <= 1:
        raise RuntimeError("Invalid registered PID for Tensor bar: " + str(pid))
    proc = pathlib.Path("/proc") / str(pid)
    if proc.stat().st_uid != uid:
        raise RuntimeError("Refusing to stop a non-user process: " + str(pid))
    exe = pathlib.Path(os.readlink(proc / "exe")).name
    if exe not in ("qs", "quickshell"):
        raise RuntimeError("Refusing unrelated executable at PID " + str(pid) + ": " + exe)
    print("Stopping only Tensor Quickshell bar PID", pid, flush=True)
    os.kill(pid, signal.SIGKILL)

for _ in range(40):
    if not any(i.get("config_path") == target for i in listed()):
        print("PASS: old bar instance released", flush=True)
        break
    time.sleep(0.2)
else:
    raise RuntimeError("Old bar still registered; Waybar left running")
PY

echo "=== ACTIVATE SUPERVISED BAR ==="
systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP DISPLAY 2>/dev/null || true
systemctl --user daemon-reload
systemctl --user enable quickshell-bar.service
systemctl --user reset-failed quickshell-bar.service || true
systemctl --user start quickshell-bar.service
sleep 3
systemctl --user is-active --quiet quickshell-bar.service || {
  echo "STOP: new service not active; keeping Waybar" >&2; exit 1;
}
pid="$(systemctl --user show -p MainPID --value quickshell-bar.service)"
[[ "$pid" =~ ^[0-9]+$ && "$pid" -gt 1 ]] && kill -0 "$pid" || {
  echo "STOP: no long-lived service PID; keeping Waybar" >&2; exit 1;
}
echo "PASS: Quickshell active under systemd PID $pid"
echo "=== RETIRE OLD VISIBLE BARS ==="
systemctl --user disable --now waybar.service workspace-strip.service 2>/dev/null || true
pkill -u "$USER" -x waybar 2>/dev/null || true
pkill -u "$USER" -f "^python3 $HOME/.config/waybar/workspace-strip.py$" 2>/dev/null || true
sleep 1
systemctl --user is-active --quiet quickshell-bar.service || { echo "STOP: Quickshell stopped" >&2; exit 1; }
if pgrep -u "$USER" -x waybar >/dev/null || pgrep -u "$USER" -f "^python3 $HOME/.config/waybar/workspace-strip.py$" >/dev/null; then
  echo "STOP: old bar processes remain" >&2; exit 1;
fi
echo "PASS: Quickshell is the only bar; enabled at graphical login."
echo "NOTE: legacy disk files await a separate drift-safe cleanup."
