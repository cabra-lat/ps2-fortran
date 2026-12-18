#!/usr/bin/env bash
# Regenerate the embedded VU microcode of the vu-elf GCC tests from the
# kernel sources in tests/vu/.  The test drivers themselves (checks,
# runtime setup) are kept; only the ucode array is rewritten.
#
# Requires a built vu-elf compiler (see docs/vu-gcc-target.md).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VU_CC="${VU_CC:-$ROOT/.build/obj/gcc-vu/gcc/xgcc}"
VU_CC_DIR="$(dirname "$VU_CC")"
EE_BIN="${EE_BIN:-$ROOT/.ps2dev/ee/bin}"
AS="$EE_BIN/mips64r5900el-ps2-elf-as"
OBJCOPY="$EE_BIN/mips64r5900el-ps2-elf-objcopy"
WORK="${WORK:-${TMPDIR:-/tmp}/gen-vu-tests}"

[ -x "$VU_CC" ] || { echo "vu-elf compiler not found: $VU_CC" >&2; exit 1; }

mkdir -p "$WORK"

# kernel source, test source, optimization flags
CASES=(
  "addk.c   test_vu1_gcc.f90       -O2"
  "callk.c  test_vu1_gcc_call.f90  -O1 -fno-inline"
  "abi.c    test_vu1_gcc_abi.f90   -O1 -fno-inline"
  "abi2.c   test_vu1_gcc_abi2.f90  -O1 -fno-inline"
  "addk.c   test_vu1_bench.f90     -O2"
  "pipeline.c test_vu0_vu1_pipeline.f90 -O2"
  "saxpyk.c test_vu1_blas.f90 -O2"
  "sdotk.c test_vu1_blas_dot.f90 -O2"
  "mulaxpyk.c test_vu1_reload.f90 -O2"
  "dblok4.c test_vu1_dblpipe.f90 -O2"
  "vubench.f90 test_vu1_vbench.f90 -O2"
)

for entry in "${CASES[@]}"; do
  read -r cfile f90file opt <<<"$entry"
  base="${cfile%.c}"
  "$VU_CC" -B "$VU_CC_DIR" -S $opt "$ROOT/tests/vu/$cfile" -o "$WORK/$base.s"
  "$AS" -o "$WORK/$base.o" "$WORK/$base.s"
  "$OBJCOPY" -O binary --only-section=.vu_ucode "$WORK/$base.o" "$WORK/$base.bin"

  n=$(od -An -tx8 -v "$WORK/$base.bin" | wc -w)
  {
    echo "  integer(c_int64_t), parameter :: ucode($n) = [ &"
    first=1
    for w in $(od -An -tx8 -v "$WORK/$base.bin"); do
      [ $first -eq 1 ] || printf ", &\n"
      printf "    int(z'%s', c_int64_t)" "$w"
      first=0
    done
    printf " &\n"
    echo "  ]"
  } > "$WORK/$base.block"

  f90="$ROOT/tests/src/$f90file"
  awk -v block="$WORK/$base.block" '
    BEGIN { skip = 0 }
    /^  integer\(c_int64_t\), parameter :: ucode\(/ {
      while ((getline line < block) > 0) print line
      close (block)
      skip = 1
      next
    }
    skip && /^  \]$/ { skip = 0; next }
    skip { next }
    { print }
  ' "$f90" > "$f90.tmp"
  mv "$f90.tmp" "$f90"
  echo "$f90file: $n ucode words"
done
