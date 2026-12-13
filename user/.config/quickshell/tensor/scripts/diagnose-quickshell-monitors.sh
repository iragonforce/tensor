#!/usr/bin/env bash
# Read-only inspection: no services, files or autostart are changed.
set -u
runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
printf '=== QUICKSHELL COLLECTOR STATUS (READ ONLY) ===\n'
printf 'user=%s runtime=%s\n' "$(id -un)" "$runtime"
for unit in tensor-system-monitor.service tensor-ssd-monitor.service tensor-network-monitor.service; do
  printf '\n[%s]\n' "$unit"
  systemctl --user is-active "$unit" 2>&1 || true
  systemctl --user --no-pager show "$unit" -p LoadState -p ActiveState -p SubState -p ExecMainStatus -p Result || true
done
printf '\n=== SNAPSHOT AGE, SCHEMA AND VALUES ===\n'
python3 - "$runtime" <<'PY'
from pathlib import Path
import json
import sys
import time
base = Path(sys.argv[1])
for name in ("system", "ssd", "network"):
    path = base / f"tensor-{name}-status.json"
    print(f"\n{name}: {path}")
    try:
        st = path.stat()
        print(f"mtime_age={time.time()-st.st_mtime:.1f}s size={st.st_size}")
        obj = json.loads(path.read_text(encoding="utf-8"))
        collected = obj.get("collectedAt")
        print("json=ok collected_age=" +
              (f"{time.time()-float(collected):.1f}s" if collected is not None else "missing"))
        if name == "system":
            print("cpu.usagePercent=", (obj.get("cpu") or {}).get("usagePercent"),
                  "memory.usedPercent=", (obj.get("memory") or {}).get("usedPercent"),
                  "gpu.available=", (obj.get("gpu") or {}).get("available"),
                  "gpu.reason=", (obj.get("gpu") or {}).get("reason"))
        elif name == "ssd":
            print("drives=", len(obj.get("drives") or []),
                  "traceMode=", obj.get("traceMode"),
                  "attribution=", obj.get("attribution"))
        else:
            print("online=", obj.get("online"), "up=", obj.get("uploadText"),
                  "down=", obj.get("downloadText"))
    except FileNotFoundError:
        print("MISSING")
    except Exception as exc:
        print("ERROR", type(exc).__name__, str(exc))
PY
printf '\n=== RELEVANT LIVE BLOBS ===\n'
for path in "$HOME/.config/quickshell/tensor/shell.qml" "$HOME/.config/quickshell/tensor/components/SystemIndicator.qml" "$HOME/.config/quickshell/tensor/components/NetworkIndicator.qml"; do
  if [[ -f "$path" ]]; then printf '%s ' "$path"; git hash-object "$path"; else printf 'missing: %s\n' "$path"; fi
done
printf '\n=== LAST 15 SERVICE MESSAGES ===\n'
journalctl --user --no-pager -n 15 \
    -u tensor-system-monitor.service \
    -u tensor-ssd-monitor.service \
    -u tensor-network-monitor.service 2>&1 || true
