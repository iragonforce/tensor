#!/usr/bin/env bash
# Import an immutable reviewed snapshot into Git, not the changing live desktop.
# Reports live drift but NEVER replaces user configuration or restarts services.
set -euo pipefail
REPO="$HOME/.local/state/stillwater/v1.1"
ARCHIVE="$HOME/Downloads/stillwater-source-review-v2.tar.gz"
BRANCH="test/stillwater-glass-v1.1"
HASH="1bdee757cf72d19118df7ea0aebd33aab225372b1a9e7fcd0c2182c4f84a4f9a"

echo "=== PREFLIGHT ==="
test -d "$REPO/.git"
test -f "$ARCHIVE"
test "$(git -C "$REPO" branch --show-current)" = "$BRANCH"
git -C "$REPO" remote get-url origin | grep -Eq 'github\.com[:/]iragonforce/tensor(\.git)?$'
test -z "$(git -C "$REPO" status --porcelain --untracked-files=all)"
command -v gitleaks >/dev/null
echo "$HASH  $ARCHIVE" | sha256sum --check
git -C "$REPO" fetch origin "$BRANCH"
git -C "$REPO" merge --ff-only "origin/$BRANCH"
git -C "$REPO" config core.hooksPath .githooks

echo "=== VERIFY PINNED REVIEWED SNAPSHOT AND REPORT LIVE DRIFT ==="
python3 - "$ARCHIVE" "$REPO" "$HOME/.config" <<'PY'
import ast
import pathlib
import sys
import tarfile
import tomllib
import xml.etree.ElementTree as ET

archive, repo, config = sys.argv[1:]
repo, config = pathlib.Path(repo), pathlib.Path(config)
files = """
quickshell/tensor/shell.qml
quickshell/tensor/components/ActiveWindow.qml
quickshell/tensor/components/ArchLogo.qml
quickshell/tensor/components/AudioIndicator.qml
quickshell/tensor/components/BluetoothIndicator.qml
quickshell/tensor/components/Clock.qml
quickshell/tensor/components/GpuIndicator.qml
quickshell/tensor/components/Icons.js
quickshell/tensor/components/LeftPill.qml
quickshell/tensor/components/Motion.js
quickshell/tensor/components/NetworkIndicator.qml
quickshell/tensor/components/PowerMenu.qml
quickshell/tensor/components/SsdIndicator.qml
quickshell/tensor/components/SystemIndicator.qml
quickshell/tensor/components/TrayIndicator.qml
quickshell/tensor/components/WorkspaceStrip.qml
quickshell/tensor/scripts/network-status.py
quickshell/tensor/scripts/ssd-status.py
quickshell/tensor/scripts/system-status.py
quickshell/tensor-notification-details/shell.qml
walker/config.toml
walker/themes/expanded/layout.xml
walker/themes/expanded/style.css
""".split()
pending = []
drift = []
with tarfile.open(archive, "r:gz") as tar:
    entries = tar.getmembers()
    for member in entries:
        p = pathlib.PurePosixPath(member.name)
        if p.is_absolute() or ".." in p.parts or not (member.isfile() or member.isdir()):
            raise SystemExit("BLOCKED: unsafe archive entry")
    actual = {m.name: m for m in entries if m.isfile()}
    if set(actual) != set(files):
        raise SystemExit("BLOCKED: archive inventory changed")
    for relative in files:
        data = tar.extractfile(actual[relative]).read()
        live = config / relative
        # This is a frozen review snapshot, not a deployment of live state.
        # Newer live edits are intentionally preserved and only reported.
        if not live.is_file() or live.is_symlink():
            drift.append((relative, "missing or symlink"))
        elif live.read_bytes() != data:
            drift.append((relative, "newer/different live content"))
        decoded = data.decode("utf-8")
        if relative.endswith(".py"):
            ast.parse(decoded, filename=relative)
        elif relative.endswith(".toml"):
            tomllib.loads(decoded)
        elif relative.endswith(".xml"):
            ET.fromstring(decoded)
        dest = repo / "user/.config" / relative
        if (dest.exists() or dest.is_symlink()) and (
            dest.is_symlink() or dest.read_bytes() != data
        ):
            raise SystemExit(f"BLOCKED: conflicting repo path: {relative}")
        pending.append((dest, data))
for dest, data in pending:
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(data)
print(f"PASS: copied {len(pending)} checksum-pinned files into isolated Git clone")
if drift:
    print(f"NOTE: {len(drift)} live files differ from the frozen review snapshot:")
    for relative, reason in drift:
        print(f"  DRIFT (not overwritten): {relative} [{reason}]")
else:
    print("PASS: all live files match the reviewed snapshot")
PY

echo "=== COMMIT QUICKSHELL ==="
git -C "$REPO" add -- user/.config/quickshell
if ! git -C "$REPO" diff --cached --quiet; then
  git -C "$REPO" commit -m "chore(stillwater): import frozen reviewed Quickshell v2 snapshot"
fi

echo "=== COMMIT WALKER ==="
git -C "$REPO" add -- user/.config/walker
if ! git -C "$REPO" diff --cached --quiet; then
  git -C "$REPO" commit -m "chore(stillwater): import frozen reviewed Walker v2 snapshot"
fi

echo "=== PUSH TEST BRANCH (PRE-PUSH GITLEAKS HOOK) ==="
git -C "$REPO" push origin "HEAD:refs/heads/$BRANCH"
echo "=== RESULT ==="
git -C "$REPO" status --short
git -C "$REPO" log -3 --oneline
echo "PASS: immutable source snapshot imported; no live files modified or services restarted"
