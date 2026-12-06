#!/usr/bin/env bash
set -euo pipefail

# Run a PlayStation 2 ELF in PCSX2 without showing a visible Qt window by default.
# Upstream PCSX2 2.x only provides `pcsx2-qt`, so headless execution wraps `pcsx2-qt -nogui`
# inside Xvfb (`xvfb-run`), watches the console log for `__PS2_DONE__`, and exits cleanly.

usage() {
  cat <<'EOF'
Usage: scripts/pcsx2-run.sh [--gui] [--timeout SEC] [--cwd DIR] [--log FILE] <elf-path>
  --gui          Run with a visible window (-nogui -batch) on the active display
  --timeout SEC  Maximum wall-clock seconds before terminating (default: 90)
  --cwd DIR      Directory mapped to host: (default: directory containing <elf-path>)
  --log FILE     Write PCSX2 + EE console log to FILE (default: /tmp/pcsx2-run.log)
EOF
}

GUI_MODE=0
TIMEOUT_SEC=90
HOST_CWD=""
LOG_FILE="/tmp/pcsx2-run.log"
ELF_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --gui) GUI_MODE=1; shift ;;
    --timeout) TIMEOUT_SEC="$2"; shift 2 ;;
    --cwd) HOST_CWD="$2"; shift 2 ;;
    --log) LOG_FILE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *)
      if [[ -z "$ELF_PATH" ]]; then
        ELF_PATH="$1"; shift
      else
        echo "Unknown argument: $1" >&2; usage; exit 2
      fi
      ;;
  esac
done

if [[ -z "$ELF_PATH" ]]; then
  usage >&2
  exit 2
fi

ELF_ABS="$(realpath "$ELF_PATH")"
if [[ ! -f "$ELF_ABS" ]]; then
  echo "ELF not found: $ELF_PATH" >&2
  exit 2
fi

if [[ -z "$HOST_CWD" ]]; then
  HOST_CWD="$(dirname "$ELF_ABS")"
fi
HOST_CWD_ABS="$(realpath "$HOST_CWD")"
LOG_ABS="$(realpath -m "$LOG_FILE")"

if ! command -v pcsx2-qt >/dev/null 2>&1 || { [[ "$GUI_MODE" -eq 0 ]] && ! command -v xvfb-run >/dev/null 2>&1; }; then
  args=()
  [[ "$GUI_MODE" -eq 1 ]] && args+=(--gui)
  args+=(--timeout "$TIMEOUT_SEC" --cwd "$HOST_CWD_ABS" --log "$LOG_ABS" "$ELF_ABS")
  exec nix-shell -p pcsx2 xvfb-run --run "$(printf '%q ' "$0" "${args[@]}")"
fi

pcsx2_cmd=(pcsx2-qt -nogui -batch -fastboot -earlyconsolelog -logfile "$LOG_ABS" -elf "$ELF_ABS")
if [[ "$GUI_MODE" -eq 1 ]]; then
  cd "$HOST_CWD_ABS"
  exec "${pcsx2_cmd[@]}"
fi

cd "$HOST_CWD_ABS"
: > "$LOG_ABS"
xvfb-run -a "${pcsx2_cmd[@]}" >/dev/null 2>&1 &
wrapper_pid=$!

cleanup() {
  pkill -TERM -P "$wrapper_pid" 2>/dev/null || true
  kill -TERM "$wrapper_pid" 2>/dev/null || true
  wait "$wrapper_pid" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

max_ticks=$((TIMEOUT_SEC * 4))
ticks=0
exit_code=124

while kill -0 "$wrapper_pid" 2>/dev/null; do
  done_line="$(grep -m1 "__PS2_DONE__" "$LOG_ABS" 2>/dev/null || true)"
  if [[ -n "$done_line" ]]; then
    sleep 0.25
    parsed_rc="$(printf '%s\n' "$done_line" | awk '{for(i=1;i<=NF;i++) if($i=="__PS2_DONE__" && i+1<=NF) print $(i+1)}')"
    exit_code="${parsed_rc:-0}"
    break
  fi
  if [[ "$ticks" -ge "$max_ticks" ]]; then
    echo "Timed out after ${TIMEOUT_SEC}s waiting for __PS2_DONE__" >&2
    exit_code=124
    break
  fi
  sleep 0.25
  ticks=$((ticks + 1))
done

cleanup
trap - EXIT INT TERM
grep -E "DIAG_|INIT:|===|FATAL|__PS2_DONE__|FPS|SORT|FRAME_MS|HEAPS|VRAM" "$LOG_ABS" || tail -n 30 "$LOG_ABS"
exit "$exit_code"
