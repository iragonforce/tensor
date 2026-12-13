#!/usr/bin/env python3
"""Find malformed .desktop CRLF headers; optionally repair safe user launchers.

Default is read-only. --fix-user rewrites only non-symlink .desktop files owned
by the caller beneath ~/.local/share/applications or ~/.config/autostart.
No system/package-managed entries are edited, and no backup files are retained.
"""
import argparse
import os
from pathlib import Path
import stat
import tempfile

CRLF_HEADER = b"[Desktop Entry]" + bytes([13, 10])
USER_RELATIVE_ROOTS = (
    ".local/share/applications",
    ".config/autostart",
)


def search_roots(home: Path):
    roots = {
        home / ".local/share/applications",
        home / ".config/autostart",
        home / ".local/share/flatpak/exports/share/applications",
        Path("/usr/local/share/applications"),
        Path("/usr/share/applications"),
        Path("/var/lib/snapd/desktop/applications"),
        Path("/var/lib/flatpak/exports/share/applications"),
    }
    roots.update(
        Path(base) / "applications"
        for base in os.environ.get("XDG_DATA_DIRS", "").split(":") if base
    )
    return sorted(roots)


def eligible(path: Path, home: Path):
    if path.is_symlink():
        return False
    try:
        st = path.stat()
        if not stat.S_ISREG(st.st_mode) or st.st_uid != os.getuid():
            return False
        absolute = path.resolve(strict=True)
        for relative in USER_RELATIVE_ROOTS:
            if absolute.is_relative_to((home / relative).resolve()):
                return True
    except (OSError, PermissionError):
        pass
    return False


def repair(path: Path, raw: bytes):
    """Replace only CRLF line terminators, preserving mode and other bytes."""
    if CRLF_HEADER not in raw or bytes([0]) in raw:
        return False
    st = path.stat()
    if st.st_nlink != 1 or path.is_symlink():
        return False
    fd, tempname = tempfile.mkstemp(prefix=".desktop-crlf-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(raw.replace(bytes([13, 10]), bytes([10])))
            stream.flush()
            os.fsync(stream.fileno())
        os.chmod(tempname, stat.S_IMODE(st.st_mode))
        # Refuse to replace a file modified between read and write.
        newst = path.stat()
        if (newst.st_ino, newst.st_size, newst.st_mtime_ns) != (
            st.st_ino, st.st_size, st.st_mtime_ns
        ):
            raise RuntimeError(f"changed concurrently: {path}")
        os.replace(tempname, path)
    finally:
        if os.path.exists(tempname):
            os.unlink(tempname)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fix-user", action="store_true",
                        help="correct only safe user-managed CRLF .desktop files")
    args = parser.parse_args()
    home = Path.home()
    found = fixed = 0
    seen = set()
    print("=== CRLF DESKTOP ENTRY HEADER CHECK ===")
    for root in search_roots(home):
        if not root.is_dir():
            continue
        for path in root.rglob("*.desktop"):
            if path in seen:
                continue
            seen.add(path)
            try:
                raw = path.read_bytes()
                if CRLF_HEADER not in raw:
                    continue
                found += 1
                if args.fix_user and eligible(path, home):
                    if repair(path, raw):
                        print("FIXED", path)
                        fixed += 1
                else:
                    label = "SKIP (package-managed or unsafe)" if args.fix_user else "FOUND"
                    print(label, path)
            except (OSError, PermissionError, RuntimeError) as error:
                print("ERROR", path, error)
    print(f"TOTAL matched={found} fixed={fixed}")
    if not args.fix_user:
        print("Read-only run; nothing modified.")


if __name__ == "__main__":
    main()
