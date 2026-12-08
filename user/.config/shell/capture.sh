# Clipboard capture for Bash and Zsh on Tensor (Arch Linux).
# capture: stream stdout/stderr and copy HTML for ChatGPT.
# clip: copy standard plain text from stdin.
# Captures are kept in /dev/shm and removed after clipboard transfer.

_capture_osc52() {
    local encoded
    encoded="$(base64 < "$1" | tr -d '\r\n')" || return 1
    printf '\033]52;c;%s\a' "$encoded" > /dev/tty
}

_capture_copy_file() {
    local file="$1" bytes
    bytes="$(wc -c < "$file" | tr -d '[:space:]')"
    if [ "$bytes" -gt "${CAPTURE_MAX_CLIP_BYTES:-262144}" ]; then
        printf 'Clipboard limit exceeded (%s bytes).\n' "$bytes" >&2
        return 1
    fi

    if [ -n "${TMUX:-}" ]; then
        tmux load-buffer -w "$file"
    elif [ -n "${SSH_CONNECTION:-}${SSH_TTY:-}" ]; then
        _capture_osc52 "$file"
    elif [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1; then
        wl-copy < "$file"
    elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then
        xclip -selection clipboard < "$file"
    else
        _capture_osc52 "$file"
    fi
}

clip() {
    local tmp rc
    tmp="$(mktemp "${TMPDIR:-/tmp}/capture-clip.XXXXXX")" || return 1
    cat > "$tmp"
    _capture_copy_file "$tmp"
    rc=$?
    rm -f "$tmp"
    return "$rc"
}

_capture_copy_html() {
    local file="$1" bytes
    bytes="$(wc -c < "$file" | tr -d '[:space:]')"
    if [ "$bytes" -gt "${CAPTURE_MAX_CLIP_BYTES:-262144}" ]; then
        printf 'Clipboard limit exceeded (%s bytes).\n' "$bytes" >&2
        return 1
    fi

    if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1; then
        (
            set -o pipefail
            python3 - "$file" <<'PY' | wl-copy --type text/html
import html
import pathlib
import sys

raw = pathlib.Path(sys.argv[1]).read_text(
    encoding="utf-8", errors="replace"
)
print("<pre><code>" + html.escape(raw) + "</code></pre>", end="")
PY
        )
    elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then
        (
            set -o pipefail
            python3 - "$file" <<'PY' | xclip -selection clipboard -t text/html
import html
import pathlib
import sys

raw = pathlib.Path(sys.argv[1]).read_text(
    encoding="utf-8", errors="replace"
)
print("<pre><code>" + html.escape(raw) + "</code></pre>", end="")
PY
        )
    else
        return 1
    fi
}

capture() {
    local dir logfile rc copy_rc

    dir="/dev/shm/capture-$(id -u)"
    mkdir -p -m 700 "$dir" || return 1
    logfile="$(mktemp "$dir/$(hostname)-$(date +%Y%m%d-%H%M%S).XXXXXX")" || return 1

    if [ "$#" -eq 0 ]; then
        (
            set -o pipefail
            cat | tee "$logfile"
        )
    else
        (
            set -o pipefail
            "$@" 2>&1 | tee "$logfile"
        )
    fi
    rc=$?

    # Always prefer rich HTML when the local desktop clipboard is reachable.
    # Otherwise preserve the original tmux/OSC52/plain-text behaviour.
    if _capture_copy_html "$logfile"; then
        copy_rc=0
    else
        _capture_copy_file "$logfile"
        copy_rc=$?
    fi

    if [ "$copy_rc" -eq 0 ]; then
        printf '\nClipboard transfer requested.\n' >&2
    else
        printf '\nClipboard unavailable.\n' >&2
    fi

    rm -f "$logfile"
    return "$rc"
}
