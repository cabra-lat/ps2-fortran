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

OPT_FLAGS="-O2"
PASS_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile)
      if [[ "${2:-}" == "release" ]]; then
        OPT_FLAGS="-O3 -funroll-loops"
        shift 2
        continue
      fi
      PASS_ARGS+=("$1" "${2:-}")
      shift 2 || break
      ;;
    --profile=release)
      OPT_FLAGS="-O3 -funroll-loops"
      shift
      ;;
    *)
      PASS_ARGS+=("$1")
      shift
      ;;
  esac
done

if [[ "${PS2_FPM_PROFILE:-}" == "release" ]]; then
  OPT_FLAGS="-O3 -funroll-loops"
fi

EE_FC="$PS2DEV/ee/bin/mips64r5900el-ps2-elf-gfortran"
EE_CC="$PS2DEV/ee/bin/mips64r5900el-ps2-elf-gcc"
EE_AR="$PS2DEV/ee/bin/mips64r5900el-ps2-elf-ar"

FFLAGS="$OPT_FLAGS -mfix-r5900 -ffunction-sections -fdata-sections"
CFLAGS="-D_EE -G0 $OPT_FLAGS -mfix-r5900 -ffunction-sections -fdata-sections -I$PS2SDK/ee/include -I$PS2SDK/common/include"
TARGET_LIB="$PS2DEV/ee/mips64r5900el-ps2-elf/lib"
if [[ "${PS2_FPM_HYBRID_IEEE:-0}" == "1" ]]; then
  FFLAGS="$FFLAGS -fintrinsic-modules-path $TARGET_LIB/ieee-hybrid/finclude"
fi
if [[ "${PS2_FPM_PS2SDK:-0}" == "1" ]]; then
  FFLAGS="$FFLAGS -I$TARGET_LIB/ps2sdk-fortran/finclude"
fi
if [[ "${PS2_FPM_DLFCN_STUB:-0}" == "1" ]]; then
  CFLAGS="$CFLAGS -I$TARGET_LIB/dlfcn-stub/include"
fi
if [[ "${PS2_FPM_HOSTFS:-0}" == "1" ]]; then
  LDFLAGS="-mfix-r5900 -B$PS2SDK/ee/startup/ -L$TARGET_LIB/hostfs -L$PS2SDK/ee/lib -L$TARGET_LIB -T$PS2SDK/ee/startup/linkfile -Wl,--gc-sections"
else
  LDFLAGS="-mfix-r5900 -B$PS2SDK/ee/startup/ -L$PS2SDK/ee/lib -L$TARGET_LIB -T$PS2SDK/ee/startup/linkfile -Wl,--gc-sections"
fi
if [[ "${PS2_FPM_HYBRID_IEEE:-0}" == "1" ]]; then
  LDFLAGS="$LDFLAGS -L$TARGET_LIB/ieee-hybrid -lgfortran-ieee"
fi
if [[ "${PS2_FPM_PS2SDK:-0}" == "1" ]]; then
  LDFLAGS="$LDFLAGS -L$TARGET_LIB/ps2sdk-fortran -lps2sdk-fortran -Wl,--start-group -ldebug -ldraw -lgraph -lpacket -ldma -lpad -lmc -lpatches -lmath3d -laudsrv -lps2ip -lnetman -Wl,--end-group -lps2math"
fi
if [[ "${PS2_FPM_DLFCN_STUB:-0}" == "1" ]]; then
  LDFLAGS="$LDFLAGS -L$TARGET_LIB/dlfcn-stub -ldl"
fi
if [[ -n "${PS2_FPM_ARENA:-}" ]]; then
  LDFLAGS="$LDFLAGS -Wl,--defsym=_ps2_fortran_arena_size=${PS2_FPM_ARENA}"
fi

WORK_DIR="$PWD"
HAS_VU_OMP=0
if [[ "${PS2_FPM_VU_OMP:-auto}" != "0" ]]; then
  if grep -rqiE '!\$vu(0[[:space:]]+simd|1[[:space:]]+parallel)' src app 2>/dev/null; then
    HAS_VU_OMP=1
  fi
fi

if [[ "$HAS_VU_OMP" == "1" ]]; then
  STAGED_DIR="$PWD/build/vu_omp_proj"
  python3 "$ROOT/scripts/ps2-vu-omp.py" --preprocess "$PWD" --out "$STAGED_DIR"
  WORK_DIR="$STAGED_DIR"
fi

run_fpm_cmd() {
  (
    cd "$WORK_DIR"
    "$FPM_BIN" "$1" \
      --compiler "$EE_FC" \
      --c-compiler "$EE_CC" \
      --archiver "$EE_AR" \
      --flag "$FFLAGS" \
      --c-flag "$CFLAGS" \
      --link-flag "$LDFLAGS" \
      "${@:2}"
  )
}

mirror_staged_bins() {
  if [[ "$HAS_VU_OMP" == "1" ]]; then
    local out_app="$PWD/build/vu_omp_out/app"
    mkdir -p "$out_app"
    while IFS= read -r -d '' exe_f; do
      cp -f "$exe_f" "$out_app/$(basename "$exe_f")"
    done < <(find "$WORK_DIR/build" -maxdepth 4 -type f -path '*/app/*' -executable ! -name '*.log' ! -name '*.o' ! -name '*.mod' ! -name '*.digest' -print0 2>/dev/null)
  fi
}

if [[ "$SUBCMD" == "run-hw" ]]; then
  PS2_IP="${1:-192.168.2.2}"
  run_fpm_cmd build
  mirror_staged_bins
  BIN_PATH="$(find build -maxdepth 4 -type f -path '*/app/*' -executable ! -name '*.log' ! -name '*.o' ! -name '*.mod' ! -name '*.digest' | head -n 1)"
  if [[ -z "$BIN_PATH" ]]; then
    echo "error: built fpm executable not found under build/*/app/" >&2
    exit 1
  fi
  (cd "$(dirname "$BIN_PATH")" && "$PS2DEV/bin/ps2client" -h "$PS2_IP" -t 15 -e "__PS2_DONE__ 0" execee "host:$(basename "$BIN_PATH")")
  exit $?
fi

run_fpm_cmd "$SUBCMD" "${PASS_ARGS[@]}"
mirror_staged_bins
