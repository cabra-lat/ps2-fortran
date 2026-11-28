#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PS2DEV="${PS2DEV:-$ROOT/.ps2dev}"
export PS2SDK="${PS2SDK:-$PS2DEV/ps2sdk}"
export PATH="$PS2DEV/bin:$PS2DEV/ee/bin:$PS2DEV/iop/bin:$PS2SDK/bin:$PATH"

FPM_BIN="$(command -v fortran-fpm || command -v fpm || true)"
if [[ -z "$FPM_BIN" ]]; then
  echo "error: neither 'fortran-fpm' nor 'fpm' found in PATH" >&2
  echo "On NixOS run inside: nix-shell -p fortran-fpm" >&2
  exit 1
fi

SUBCMD="${1:-build}"
shift || true

EE_FC="$PS2DEV/ee/bin/mips64r5900el-ps2-elf-gfortran"
EE_CC="$PS2DEV/ee/bin/mips64r5900el-ps2-elf-gcc"
EE_AR="$PS2DEV/ee/bin/mips64r5900el-ps2-elf-ar"

FFLAGS="-O2 -mfix-r5900 -ffunction-sections -fdata-sections"
CFLAGS="-D_EE -G0 -O2 -mfix-r5900 -ffunction-sections -fdata-sections -I$PS2SDK/ee/include -I$PS2SDK/common/include"
TARGET_LIB="$PS2DEV/ee/mips64r5900el-ps2-elf/lib"
if [[ "${PS2_FPM_HYBRID_IEEE:-0}" == "1" ]]; then
  FFLAGS="$FFLAGS -fintrinsic-modules-path $TARGET_LIB/ieee-hybrid/finclude"
fi
if [[ "${PS2_FPM_HOSTFS:-0}" == "1" ]]; then
  LDFLAGS="-mfix-r5900 -B$PS2SDK/ee/startup/ -L$TARGET_LIB/hostfs -L$PS2SDK/ee/lib -L$TARGET_LIB -T$PS2SDK/ee/startup/linkfile -Wl,--gc-sections"
else
  LDFLAGS="-mfix-r5900 -B$PS2SDK/ee/startup/ -L$PS2SDK/ee/lib -L$TARGET_LIB -T$PS2SDK/ee/startup/linkfile -Wl,--gc-sections"
fi
if [[ "${PS2_FPM_HYBRID_IEEE:-0}" == "1" ]]; then
  LDFLAGS="$LDFLAGS -L$TARGET_LIB/ieee-hybrid -lgfortran-ieee"
fi
if [[ -n "${PS2_FPM_ARENA:-}" ]]; then
  LDFLAGS="$LDFLAGS -Wl,--defsym=_ps2_fortran_arena_size=${PS2_FPM_ARENA}"
fi

if [[ "$SUBCMD" == "run-hw" ]]; then
  PS2_IP="${1:-192.168.2.2}"
  "$FPM_BIN" build \
    --compiler "$EE_FC" \
    --c-compiler "$EE_CC" \
    --archiver "$EE_AR" \
    --flag "$FFLAGS" \
    --c-flag "$CFLAGS" \
    --link-flag "$LDFLAGS"
  BIN_PATH="$(find build -maxdepth 4 -type f -path '*/app/*' ! -name '*.o' ! -name '*.mod' | head -n 1)"
  if [[ -z "$BIN_PATH" ]]; then
    echo "error: built fpm executable not found under build/*/app/" >&2
    exit 1
  fi
  (cd "$(dirname "$BIN_PATH")" && "$PS2DEV/bin/ps2client" -h "$PS2_IP" -t 15 -e "__PS2_DONE__ 0" execee "host:$(basename "$BIN_PATH")")
  exit $?
fi

exec "$FPM_BIN" "$SUBCMD" \
  --compiler "$EE_FC" \
  --c-compiler "$EE_CC" \
  --archiver "$EE_AR" \
  --flag "$FFLAGS" \
  --c-flag "$CFLAGS" \
  --link-flag "$LDFLAGS" \
  "$@"
