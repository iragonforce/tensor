#!/usr/bin/env python3
"""Read-only discovery of CRLF .desktop files scanned by Quickshell."""
from pathlib import Path
import os

home = Path.home()
roots = {
    home / ".local/share/applications",
    home / ".config/autostart",
    home / ".local/share/flatpak/exports/share/applications",
    Path("/usr/local/share/applications"),
    Path("/usr/share/applications"),
    Path("/var/lib/snapd/desktop/applications"),
    Path("/var/lib/flatpak/exports/share/applications"),
}
roots.update(Path(base) / "applications" for base in os.environ.get("XDG_DATA_DIRS", "").split(":") if base)
print("=== CRLF .desktop FILES (READ ONLY) ===")
count = 0
for root in sorted(roots):
    if not root.is_dir():
        continue
    for path in root.rglob("*.desktop"):
        try:
            data = path.read_bytes()
            bad_header = (b"[Desktop Entry]" + bytes([13])) in data.split(bytes([10]))
            if bad_header:
                kind = "USER" if path.stat().st_uid == os.getuid() else "SYSTEM"
                print(kind, path)
                count += 1
        except (OSError, PermissionError):
            continue
print(f"FOUND {count}; no desktop-entry files modified.")
