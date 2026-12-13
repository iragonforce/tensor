#!/usr/bin/env bash
# One-time version-gated Walker blur correction. No restarts; Quickshell untouched.
set -Eeuo pipefail
[[ "$#" -eq 2 && "$1" == "--apply" ]] || { echo "Usage: $0 --apply <pinned-commit>" >&2; exit 2; }
[[ "$(hostname -s)" == tensor ]] || { echo "STOP: run on Tensor" >&2; exit 2; }
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
rev="$2"
[[ "$(git -C "$root" rev-parse HEAD)" == "$rev" ]] || { echo "STOP: Git commit pin mismatch" >&2; exit 2; }
echo "=== VERIFY GTK4 AND WALKER VERSIONS ==="
command -v walker >/dev/null && command -v pacman >/dev/null || { echo "STOP: Walker or pacman missing" >&2; exit 2; }
walkerver="$(walker --version 2>&1 || true)"
gtkver="$(pacman -Q gtk4 2>/dev/null || true)"
python3 - "$walkerver" "$gtkver" <<'PY'
import re,sys
walker,gtk=sys.argv[1:]
wm=re.search(r"(?<![0-9])([0-9]+)\.([0-9]+)\.([0-9]+)",walker)
gm=re.search(r"\b(?:\d+:)?4\.([0-9]+)\.",gtk)
print("Walker:",walker, "GTK4:",gtk,flush=True)
if not wm or tuple(map(int,wm.groups())) < (2,17,2):
    sys.exit("STOP: require Walker >=2.17.2 for safe GTK 4.24 background effect handling")
if not gm or int(gm.group(1)) < 24:
    sys.exit("STOP: require gtk4 >=4.24; GTK CSS backdrop-filter unavailable")
PY
echo "=== VERIFY INSTALLED CONFIG AGAINST GIT HISTORY ==="
for rel in .config/walker/config.toml .config/walker/themes/expanded/style.css; do
  dst="$HOME/$rel"; src="$root/user/$rel"
  [[ -f "$dst" && ! -L "$dst" && -f "$src" && ! -L "$src" ]] || { echo "STOP: file missing/symlinked $rel" >&2; exit 2; }
  actual="$(git hash-object "$dst")"
  target="$(git -C "$root" rev-parse "$rev:user/$rel")"
  [[ "$(git hash-object "$src")" == "$target" ]] || { echo "STOP: unpinned staged source $rel" >&2; exit 2; }
  case "$rel:$actual" in
    .config/walker/config.toml:50ff1c818027f219b116744825b6e011b978176c|.config/walker/config.toml:60c945416f5aa0c78f0d3e8ed03c38ff0b15c27c|.config/walker/themes/expanded/style.css:569ad2dbb6306eb9d219c5d183db5dca75e5730a|.config/walker/themes/expanded/style.css:35ee62c0e69d91553c9d9ee398343e7a865946bf) ;;
    *) [[ "$actual" == "$target" ]] || { echo "STOP: preserve unknown Walker edits ($rel $actual)" >&2; exit 2; } ;;
  esac
  echo "PASS $rel"
done
echo "=== TEST STAGED GLASS ==="
python3 "$root/shared/tests/test_stillwater_unified_menus.py"
echo "=== INSTALL WALKER BACKGROUND EFFECT ONLY ==="
install -m 0644 "$root/user/.config/walker/config.toml" "$HOME/.config/walker/config.toml"
install -m 0644 "$root/user/.config/walker/themes/expanded/style.css" "$HOME/.config/walker/themes/expanded/style.css"
echo "PASS: Walker requests GTK4/Wayland background blur on the rounded glass surface."
echo "NOTE: reopen Walker to inspect. Other desktop apps and services untouched."
