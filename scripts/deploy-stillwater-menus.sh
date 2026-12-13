#!/usr/bin/env bash
# Hash-guarded, GTK-only Stillwater preview. Preserve Quickshell and Hyprland.
set -Eeuo pipefail
[[ "$#" -eq 2 && "$1" == "--apply" ]] || { echo "Usage: $0 --apply <pinned-commit>" >&2; exit 2; }
[[ "$(hostname -s)" == "tensor" ]] || { echo "STOP: run on tensor" >&2; exit 2; }
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
rev="$2"
[[ "$(git -C "$root" rev-parse HEAD)" == "$rev" ]] || { echo "STOP: checkout is not pinned" >&2; exit 2; }
echo "=== VERIFY STAGED AND LIVE FILES ==="
while IFS='|' read -r path approved; do
    [[ -n "$path" ]] || continue
    rel="$(printf '%s\n' "$path" | cut -c6-)"
    src="$root/$path"
    dst="$HOME/$rel"
    [[ -f "$src" && -f "$dst" && ! -L "$src" && ! -L "$dst" ]] || { echo "STOP: file missing/symlinked $path" >&2; exit 2; }
    target="$(git -C "$root" rev-parse "$rev:$path")"
    [[ "$(git hash-object "$src")" == "$target" ]] || { echo "STOP: staged source changed $path" >&2; exit 2; }
    actual="$(git hash-object "$dst")"
    if [[ "$actual" != "$target" ]]; then
        case " $approved " in
            *" $actual "*) ;;
            *) echo "STOP: preserve unknown live edits in $path ($actual)" >&2; exit 2 ;;
        esac
    fi
    echo "PASS $path"
done <<'APPROVED'
user/.config/walker/themes/expanded/style.css|569ad2dbb6306eb9d219c5d183db5dca75e5730a
user/.config/walker/config.toml|50ff1c818027f219b116744825b6e011b978176c
user/.config/swaync/style.css|8e27acdb5d778ca36f3c9330e778c03bcc7a23cd a4449ba16c7146957705fc7c702b03ea95ffaef2
user/.config/hypr/scripts/audio-switcher.sh|83452604edeb2964a594ff80fd4f9ed6054e4199
APPROVED
bash -n "$root/user/.config/hypr/scripts/audio-switcher.sh"
python3 "$root/shared/tests/test_stillwater_unified_menus.py"
echo "=== INSTALL STYLE ONLY ==="
install -m 0644 "$root/user/.config/walker/themes/expanded/style.css" "$HOME/.config/walker/themes/expanded/style.css"
install -m 0644 "$root/user/.config/walker/config.toml" "$HOME/.config/walker/config.toml"
install -m 0644 "$root/user/.config/swaync/style.css" "$HOME/.config/swaync/style.css"
install -m 0755 "$root/user/.config/hypr/scripts/audio-switcher.sh" "$HOME/.config/hypr/scripts/audio-switcher.sh"
if command -v swaync-client >/dev/null 2>&1; then
    swaync-client --reload-css || echo "NOTE: SwayNC CSS will load on next start"
fi
echo "PASS: Walker theme, SwayNC notifications/center, and GTK audio chooser styled."
echo "NOTE: Active Eww audio-menu remains untouched pending source review."
