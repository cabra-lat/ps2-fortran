#!/usr/bin/env bash
set -euo pipefail

# Reproducible, idempotent, resumable bootstrap script for mips64r5900el-ps2-elf
# GNU Fortran (libgfortran + libgfortran-ps2 + ps2sdk + ps2client).
#
# Usage:
#   ./build-libgfortran-ps2.sh                  # Build all stages (resumes cleanly)
#   ./build-libgfortran-ps2.sh --from gcc-stage2
#   ./build-libgfortran-ps2.sh --stage libgfortran-ps2
#   ./build-libgfortran-ps2.sh --clean
#
# Debian/Ubuntu prerequisites:
#   sudo apt-get install -y build-essential git curl bison flex texinfo \
#     libgmp-dev libmpfr-dev libmpc-dev libisl-dev zlib1g-dev libzstd-dev \
#     autoconf2.69 automake libtool python3 gawk m4 patch

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT_DIR/versions.env"

BUILD_ROOT="${BUILD_ROOT:-$ROOT_DIR/.build}"
SRC_DIR="$BUILD_ROOT/src"
OBJ_DIR="$BUILD_ROOT/obj"
STAMP_DIR="$BUILD_ROOT/stamps"

export PS2DEV="${PS2DEV:-$ROOT_DIR/.ps2dev}"
export PS2SDK="$PS2DEV/ps2sdk"
export PATH="$PS2DEV/bin:$PS2DEV/ee/bin:$PS2SDK/bin:$PATH"

TARGET="mips64r5900el-ps2-elf"
TARGET_PREFIX="$PS2DEV/ee"
SYSROOT="$TARGET_PREFIX/$TARGET"
JOBS="${JOBS:-$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN || echo 4)}"

TARGET_CFLAGS="-O2 -gdwarf-2 -gz -mfix-r5900"
HOST_CXXFLAGS="-g -O2 -fno-char8_t"

STAGES=(
  fetch
  binutils
  gcc-stage1
  newlib
  ps2sdk-headers
  libgcc
  ps2sdk
  ps2client
  libgfortran-ps2
  gcc-stage2
  libgfortran-hostfs
  ieee-hybrid
  ps2sdk-fortran
  ps2blas
)

FROM_STAGE=""
ONLY_STAGE=""
FORCE_CLEAN=0

while [ $# -gt 0 ]; do
  case "$1" in
    --from)
      FROM_STAGE="$2"
      shift 2
      ;;
    --stage)
      ONLY_STAGE="$2"
      shift 2
      ;;
    --clean)
      FORCE_CLEAN=1
      shift
      ;;
    -h|--help)
      sed -n '3,16p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

if [ "$FORCE_CLEAN" -eq 1 ]; then
  echo "[clean] Removing stamps and object directories..."
  rm -rf "$STAMP_DIR" "$OBJ_DIR"
fi

mkdir -p "$SRC_DIR" "$OBJ_DIR" "$STAMP_DIR" "$PS2DEV/bin" "$TARGET_PREFIX" "$SYSROOT"

clone_pinned() {
  local name="$1" url="$2" sha="$3"
  local dir="$SRC_DIR/$name"
  if [ -d "$dir/.git" ] && [ "$(git -C "$dir" rev-parse HEAD 2>/dev/null || true)" = "$sha" ]; then
    echo "[$name] already at pinned commit $sha"
    return 0
  fi
  rm -rf "$dir"
  mkdir -p "$dir"
  git -C "$dir" init -q
  git -C "$dir" remote add origin "$url"
  git -C "$dir" fetch --depth 1 origin "$sha"
  git -C "$dir" checkout -q -b ps2-base FETCH_HEAD
}

stage_fetch() {
  clone_pinned binutils-gdb "$BINUTILS_REPO" "$BINUTILS_COMMIT"
  clone_pinned gcc "$GCC_REPO" "$GCC_COMMIT"
  clone_pinned newlib "$NEWLIB_REPO" "$NEWLIB_COMMIT"
  clone_pinned ps2sdk "$PS2SDK_REPO" "$PS2SDK_COMMIT"
  clone_pinned ps2client "$PS2CLIENT_REPO" "$PS2CLIENT_COMMIT"

  echo "[gcc] Applying PATCHES/*.patch cleanly onto $GCC_COMMIT..."
  git -C "$SRC_DIR/gcc" reset --hard -q "$GCC_COMMIT"
  git -C "$SRC_DIR/gcc" clean -fd -q
  for p in "$ROOT_DIR"/PATCHES/*.patch; do
    echo "  -> $(basename "$p")"
    git -C "$SRC_DIR/gcc" apply "$p"
  done
  # Ensure configure is newer than configure.ac so make never invokes automake
  touch "$SRC_DIR/gcc/libbacktrace/configure" "$SRC_DIR/gcc/libgfortran/configure"

  if ls "$ROOT_DIR"/PATCHES/ps2sdk/*.patch >/dev/null 2>&1; then
    echo "[ps2sdk] Applying PATCHES/ps2sdk/*.patch cleanly onto $PS2SDK_COMMIT..."
    git -C "$SRC_DIR/ps2sdk" reset --hard -q "$PS2SDK_COMMIT"
    git -C "$SRC_DIR/ps2sdk" clean -fd -q
    for p in "$ROOT_DIR"/PATCHES/ps2sdk/*.patch; do
      echo "  -> $(basename "$p")"
      git -C "$SRC_DIR/ps2sdk" apply "$p"
    done
  fi
}

stage_binutils() {
  local bdir="$OBJ_DIR/binutils"
  rm -rf "$bdir"
  mkdir -p "$bdir"
  pushd "$bdir" >/dev/null
  CXXFLAGS="$HOST_CXXFLAGS" \
  "$SRC_DIR/binutils-gdb/configure" \
    --quiet \
    --prefix="$TARGET_PREFIX" \
    --target="$TARGET" \
    --disable-multilib \
    --disable-nls \
    --disable-werror \
    --disable-gdb \
    --disable-sim
  make --quiet -j"$JOBS"
  make --quiet install
  popd >/dev/null
}

stage_gcc_stage1() {
  local bdir="$OBJ_DIR/gcc-stage1"
  rm -rf "$bdir"
  mkdir -p "$bdir"
  pushd "$bdir" >/dev/null
  CFLAGS_FOR_TARGET="$TARGET_CFLAGS" \
  CXXFLAGS="$HOST_CXXFLAGS" \
  CXXFLAGS_FOR_BUILD="$HOST_CXXFLAGS" \
  "$SRC_DIR/gcc/configure" \
    --quiet \
    --prefix="$TARGET_PREFIX" \
    --target="$TARGET" \
    --enable-languages=c \
    --with-float=hard \
    --without-headers \
    --without-newlib \
    --disable-libgcc \
    --disable-shared \
    --disable-threads \
    --disable-multilib \
    --disable-libatomic \
    --disable-nls \
    --disable-tls \
    --disable-libssp \
    --disable-libgomp \
    --disable-libmudflap \
    --disable-libquadmath \
    --disable-libstdcxx \
    --disable-backtrace
  make --quiet -j"$JOBS" all-gcc
  make --quiet install-gcc
  popd >/dev/null
}

stage_newlib() {
  local bdir="$OBJ_DIR/newlib"
  rm -rf "$bdir"
  mkdir -p "$bdir"
  pushd "$bdir" >/dev/null
  CFLAGS_FOR_TARGET="$TARGET_CFLAGS" \
  "$SRC_DIR/newlib/configure" \
    --quiet \
    --prefix="$TARGET_PREFIX" \
    --target="$TARGET" \
    --with-sysroot="$SYSROOT" \
    --enable-newlib-retargetable-locking \
    --enable-newlib-multithread \
    --enable-newlib-io-c99-formats
  make --quiet -j"$JOBS" all
  make --quiet install-strip
  # Remove newlib's dummy crt0.o; ps2sdk provides real EE crt0.o
  rm -f "$SYSROOT/lib/crt0.o"
  popd >/dev/null
}

stage_ps2sdk_headers() {
  mkdir -p "$PS2SDK/common/include" "$PS2SDK/ee/include" "$PS2SDK/ee/startup" "$SYSROOT/include"
  cp -f "$SRC_DIR/ps2sdk/common/include/"*.h "$PS2SDK/common/include/"
  for incdir in "$SRC_DIR/ps2sdk/ee"/*/include "$SRC_DIR/ps2sdk/ee"/rpc/*/include; do
    if [ -d "$incdir" ]; then
      cp -rf "$incdir/." "$PS2SDK/ee/include/"
    fi
  done
  cp -f "$SRC_DIR/ps2sdk/ee/startup/src/linkfile" "$PS2SDK/ee/startup/linkfile"
}

stage_libgcc() {
  local bdir="$OBJ_DIR/gcc-libgcc"
  rm -rf "$bdir"
  mkdir -p "$bdir"
  pushd "$bdir" >/dev/null
  CFLAGS_FOR_TARGET="$TARGET_CFLAGS" \
  CXXFLAGS="$HOST_CXXFLAGS" \
  CXXFLAGS_FOR_BUILD="$HOST_CXXFLAGS" \
  "$SRC_DIR/gcc/configure" \
    --quiet \
    --prefix="$TARGET_PREFIX" \
    --target="$TARGET" \
    --enable-languages=c \
    --with-float=hard \
    --with-sysroot="$SYSROOT" \
    --with-native-system-header-dir=/include \
    --with-newlib \
    --disable-multilib \
    --disable-nls \
    --disable-shared \
    --disable-threads \
    --disable-libquadmath \
    --disable-libssp \
    --disable-libgomp \
    --disable-libstdcxx \
    --disable-libatomic \
    --disable-tls \
    --disable-backtrace
  make --quiet -j"$JOBS" all-gcc all-target-libgcc
  make --quiet install-target-libgcc
  popd >/dev/null
}

stage_ps2sdk() {
  pushd "$SRC_DIR/ps2sdk" >/dev/null
  export PS2SDKSRC="$PWD"
  make clean-tools >/dev/null 2>&1 || true
  rm -rf common/sbus/ee_obj common/sbus/lib
  # Build EE + common/sbus (EE side) + host tools only (no iop-gcc here),
  # excluding libpthreadglue because --disable-threads omits pthread-embedded.
  # Invoke download_dependencies.sh via `bash` explicitly for NixOS (no /bin/bash).
  bash ./download_dependencies.sh
  make -j"$JOBS" all-tools
  make -j"$JOBS" -C common/sbus lib/libsbus.a lib/libsbus.erl
  # Omit libpthreadglue (requires pthread-embedded) and elf-loader* (require newlib-nano).
  local ee_subdirs=(
    startup erl kernel libcglue libprofglue rpc debug eedebug sbv
    dma graph math3d packet packet2 draw libgs libvux font
    input inputx network iopreboot ioprpgen mpeg
  )
  make -j"$JOBS" -C ee clean-startup clean-kernel clean-libcglue >/dev/null 2>&1 || true
  make -j"$JOBS" -C ee "${ee_subdirs[@]/#/all-}"
  make -j1 release_base "$PS2SDK/common/include" "$PS2SDK/ports" "$PS2SDK/ports_iop" "$PS2SDK/ports_irx" release-tools
  make -j1 -C ee release-ee-dirs "${ee_subdirs[@]/#/release-}"
  make -j1 -C common/sbus release-ee-dirs release-ee-lib
  cp -f common/sbus/include/*.h "$PS2SDK/common/include/"
  popd >/dev/null

  mkdir -p "$SYSROOT/lib"
  (
    cd "$SYSROOT/lib"
    ln -sf ../../../ps2sdk/ee/lib/libcglue.a libcglue.a
    ln -sf ../../../ps2sdk/ee/lib/libprofglue.a libprofglue.a
    ln -sf ../../../ps2sdk/ee/lib/libkernel.a libkernel.a
    ln -sf ../../../ps2sdk/ee/lib/libcdvd.a libcdvd.a
    ln -sf ../../../ps2sdk/ee/startup/linkfile linkfile
  )
}

stage_ps2client() {
  pushd "$SRC_DIR/ps2client" >/dev/null
  make clean >/dev/null 2>&1 || true
  make CC="${CC:-gcc} -std=gnu99" PREFIX="$PS2DEV" -j"$JOBS" install
  popd >/dev/null
}

stage_libgfortran_ps2() {
  make -C "$ROOT_DIR/libgfortran-ps2" clean
  make -C "$ROOT_DIR/libgfortran-ps2" PS2DEV="$PS2DEV" PS2SDK="$PS2SDK" PREFIX="$SYSROOT" -j"$JOBS" install
  if [ -d "$SYSROOT/lib/hostfs" ]; then
    cp -f "$SYSROOT/lib/libgfortran-ps2-hostfs.a" "$SYSROOT/lib/hostfs/libgfortran-ps2.a"
  fi
}

stage_gcc_stage2() {
  local bdir="$OBJ_DIR/gcc-stage2"
  rm -rf "$bdir"
  mkdir -p "$bdir"
  pushd "$bdir" >/dev/null
  # Target libstdc++ is disabled, and gfortran uses single-threaded newlib + libgfortran-ps2
  CFLAGS_FOR_TARGET="$TARGET_CFLAGS" \
  FCFLAGS_FOR_TARGET="$TARGET_CFLAGS" \
  CXXFLAGS="$HOST_CXXFLAGS" \
  CXXFLAGS_FOR_BUILD="$HOST_CXXFLAGS" \
  "$SRC_DIR/gcc/configure" \
    --quiet \
    --prefix="$TARGET_PREFIX" \
    --target="$TARGET" \
    --enable-languages=c,fortran \
    --with-float=hard \
    --with-sysroot="$SYSROOT" \
    --with-native-system-header-dir=/include \
    --with-newlib \
    --disable-multilib \
    --disable-nls \
    --disable-shared \
    --disable-libquadmath \
    --disable-libquadmath-support \
    --disable-libssp \
    --disable-libgomp \
    --disable-libstdcxx \
    --disable-threads \
    --disable-backtrace \
    --disable-libatomic \
    --disable-tls
  make --quiet -j"$JOBS" all-gcc all-target-libgcc all-target-libgfortran
  make --quiet install-strip-gcc install-target-libgcc install-target-libgfortran
  popd >/dev/null
}

stage_libgfortran_hostfs() {
  # Build the optional PS2_FORTRAN_ENABLE_HOSTFS=1 variant of libgfortran.a for
  # Tier 2 formatted external I/O and host:/fio benchmarking & footprint audits.
  local bdir="$OBJ_DIR/gcc-stage2"
  if [ ! -f "$bdir/$TARGET/libgfortran/Makefile" ]; then
    echo "Expected $bdir/$TARGET/libgfortran/Makefile from gcc-stage2" >&2
    exit 1
  fi
  pushd "$bdir" >/dev/null
  make --quiet -C "$TARGET/libgfortran" clean
  make --quiet -C "$TARGET/libgfortran" PS2_FORTRAN_ENABLE_HOSTFS=1 -j"$JOBS"
  cp -f "$bdir/$TARGET/libgfortran/.libs/libgfortran.a" "$SYSROOT/lib/libgfortran-hostfs.a"
  mkdir -p "$SYSROOT/lib/hostfs"
  cp -f "$SYSROOT/lib/libgfortran-hostfs.a" "$SYSROOT/lib/hostfs/libgfortran.a"
  cp -f "$SYSROOT/lib/libgfortran-ps2-hostfs.a" "$SYSROOT/lib/hostfs/libgfortran-ps2.a"
  # Restore default (no-external-IO) libgfortran.a in build tree
  make --quiet -C "$TARGET/libgfortran" clean
  make --quiet -C "$TARGET/libgfortran" PS2_FORTRAN_ENABLE_HOSTFS=0 -j"$JOBS"
  popd >/dev/null
}

stage_ieee_hybrid() {
  # Build the optional opt-in Hybrid IEEE runtime layer (keeping default
  # $TARGET-gfortran rejecting IEEE_* unless explicitly requested via
  # -fintrinsic-modules-path $SYSROOT/lib/ieee-hybrid/finclude and
  # -L$SYSROOT/lib/ieee-hybrid -lgfortran-ieee).
  local lf_obj="$OBJ_DIR/gcc-stage2/$TARGET/libgfortran"
  local lf_src="$SRC_DIR/gcc/libgfortran"
  local bdir="$OBJ_DIR/ieee-hybrid"
  local inst="$SYSROOT/lib/ieee-hybrid"
  local ee_cc="$TARGET_PREFIX/bin/$TARGET-gcc"
  local ee_fc="$TARGET_PREFIX/bin/$TARGET-gfortran"
  local ee_ar="$TARGET_PREFIX/bin/$TARGET-ar"
  local ee_ranlib="$TARGET_PREFIX/bin/$TARGET-ranlib"

  if [ ! -f "$lf_obj/config.h" ] || [ ! -f "$lf_obj/kinds.inc" ]; then
    echo "Expected generated libgfortran headers in $lf_obj from gcc-stage2" >&2
    exit 1
  fi

  rm -rf "$bdir" "$inst"
  mkdir -p "$bdir" "$inst/finclude"

  local comm_flags=(
    -O2 -gdwarf-2 -gz -mfix-r5900 -ffunction-sections -fdata-sections
  )
  local ieee_fcflags=(
    -DHAVE_CONFIG_H
    "-I$lf_obj" "-I$lf_src" "-I$bdir" "-J$bdir"
    -Wno-unused-dummy-argument -Wno-c-binding-type
    -ffree-line-length-0 -fallow-leading-underscore -fno-underscoring
    -fsignaling-nans -fbuilding-libgfortran
  )

  "$ee_cc" -DHAVE_CONFIG_H "-I$lf_obj" "-I$lf_src" "-I$SRC_DIR/gcc/include" \
    "${comm_flags[@]}" -fsignaling-nans -DLIBGFOR_HYBRID_NONIEEE_R4=1 \
    -c "$lf_src/ieee/ieee_helper.c" -o "$bdir/ieee_helper.o"

  "$ee_cc" "${comm_flags[@]}" -Wall -Wextra -Werror \
    -c "$ROOT_DIR/libgfortran-ps2/src/ps2_ieee_stubs.c" -o "$bdir/ps2_ieee_stubs.o"

  "$ee_fc" "${comm_flags[@]}" "${ieee_fcflags[@]}" \
    -c "$lf_src/ieee/ieee_features.F90" -o "$bdir/ieee_features.o"

  "$ee_fc" "${comm_flags[@]}" "${ieee_fcflags[@]}" \
    -c "$lf_src/ieee/ieee_exceptions.F90" -o "$bdir/ieee_exceptions.o"

  "$ee_fc" "${comm_flags[@]}" "${ieee_fcflags[@]}" -DLIBGFOR_HYBRID_NONIEEE_R4=1 \
    -c "$lf_src/ieee/ieee_arithmetic.F90" -o "$bdir/ieee_arithmetic.o"

  "$ee_ar" rc "$inst/libgfortran-ieee.a" \
    "$bdir/ieee_helper.o" "$bdir/ps2_ieee_stubs.o" \
    "$bdir/ieee_features.o" "$bdir/ieee_exceptions.o" "$bdir/ieee_arithmetic.o"
  "$ee_ranlib" "$inst/libgfortran-ieee.a"

  install -m 644 "$bdir/ieee_features.mod" "$bdir/ieee_exceptions.mod" "$bdir/ieee_arithmetic.mod" \
    "$inst/finclude/"
}

stage_ps2sdk_fortran() {
  make -C "$ROOT_DIR/ps2sdk-fortran" clean
  make -C "$ROOT_DIR/ps2sdk-fortran" PS2DEV="$PS2DEV" PS2SDK="$PS2SDK" PREFIX="$SYSROOT" -j"$JOBS" install
}

stage_ps2blas() {
  # libvuomp (VU0 COP2 runtime) + the single-precision BLAS.  The VU0 plugin is
  # picked up automatically by ps2blas/Makefile when its .so has been built.
  local ee_prefix="$TARGET_PREFIX/bin/$TARGET-"
  make -C "$ROOT_DIR/libvuomp" EE_PREFIX="$ee_prefix" PS2DEV="$PS2DEV" \
    PS2SDK="$PS2SDK" PREFIX="$SYSROOT" -j"$JOBS" install
  make -C "$ROOT_DIR/ps2blas" EE_PREFIX="$ee_prefix" PS2DEV="$PS2DEV" \
    PS2SDK="$PS2SDK" PREFIX="$SYSROOT" -j"$JOBS" install
}

run_stage() {
  local s="$1"
  local stamp="$STAMP_DIR/$s.done"
  if [ -z "$ONLY_STAGE" ] && [ -f "$stamp" ]; then
    echo "[skip] $s (already done)"
    return 0
  fi
  echo "================================================================"
  echo "[stage] $s"
  echo "================================================================"
  local fn="stage_${s//-/_}"
  "$fn"
  touch "$stamp"
}

if [ -n "$ONLY_STAGE" ]; then
  run_stage "$ONLY_STAGE"
  exit 0
fi

started=0
if [ -z "$FROM_STAGE" ]; then
  started=1
else
  # Remove stamps from FROM_STAGE onward so downstream stages rebuild cleanly
  clear=0
  for s in "${STAGES[@]}"; do
    if [ "$s" = "$FROM_STAGE" ]; then
      clear=1
    fi
    if [ "$clear" -eq 1 ]; then
      rm -f "$STAMP_DIR/$s.done"
    fi
  done
  if [ "$clear" -eq 0 ]; then
    echo "Unknown stage '$FROM_STAGE'" >&2
    exit 1
  fi
  started=1
fi

for s in "${STAGES[@]}"; do
  if [ "$started" -eq 1 ]; then
    run_stage "$s"
  fi
done

echo "Build complete. Toolchain installed at $TARGET_PREFIX"
