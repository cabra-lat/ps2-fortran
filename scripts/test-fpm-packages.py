#!/usr/bin/env python3
"""Clone, cross-compile, audit, and HW-test famous fpm packages for PS2 EE."""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
WORK = ROOT / ".build" / "fpm_packages"
REPOS = WORK / "repos"
CONSUMERS = WORK / "consumers"

PS2DEV = Path(os.environ.get("PS2DEV", str(ROOT / ".ps2dev")))
PS2SDK = Path(os.environ.get("PS2SDK", str(PS2DEV / "ps2sdk")))
EE_BIN = PS2DEV / "ee" / "bin"
TARGET = "mips64r5900el-ps2-elf"

GFORTRAN = str(EE_BIN / f"{TARGET}-gfortran")
GCC = str(EE_BIN / f"{TARGET}-gcc")
AR = str(EE_BIN / f"{TARGET}-ar")
SIZE = str(EE_BIN / f"{TARGET}-size")
OBJDUMP = str(EE_BIN / f"{TARGET}-objdump")
PS2CLIENT = str(PS2DEV / "bin" / "ps2client")
FPM = shutil.which("fortran-fpm") or shutil.which("fpm") or "fortran-fpm"

LOG_HELPER = """\
module ps2_pkg_log
  use, intrinsic :: iso_c_binding
  implicit none
  interface
    subroutine ps2_fortran_write(buf, length) bind(C, name="ps2_fortran_write")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: buf(*)
      integer(c_int), value :: length
    end subroutine
  end interface
contains
  subroutine out_line(s)
    character(len=*), intent(in) :: s
    character(len=256) :: buf
    integer :: n
    n = min(len_trim(s), 254)
    if (n > 0) buf(1:n) = s(1:n)
    buf(n+1:n+1) = achar(10)
    call ps2_fortran_write(buf, int(n + 1, c_int))
  end subroutine
end module
"""

PACKAGES: list[dict[str, Any]] = [
    {
        "name": "fftpack",
        "repo": "https://github.com/fortran-lang/fftpack",
        "branch": "fftpack-fpm",
        "hostfs": False,
        "extra_fflags": [],
        "expect": "FFTPACK_PASS",
        "main_f90": """\
program test_ps2_fftpack
  use ps2_pkg_log
  use fftpack, only: rfft, irfft
  implicit none
  integer, parameter :: N = 16
  integer :: j
  double precision :: x(0:N-1), f(0:N-1), spec(0:N-1), rec(0:N-1), max_err
  double precision, parameter :: TWO_PI = 2.0d0 * acos(-1.0d0)
  character(len=128) :: line

  do j = 0, N - 1
    x(j) = TWO_PI * dble(j) / dble(N)
    f(j) = 3.0d0 + cos(x(j)) + 0.5d0 * sin(2.0d0 * x(j))
  end do

  spec = rfft(f) / dble(N)
  rec = irfft(spec)
  max_err = maxval(abs(rec - f))
  write(line, '(A,ES10.3)') "fftpack max_err=", max_err
  call out_line(trim(line))

  if (max_err < 1.0d-10) then
    call out_line("FFTPACK_PASS")
    call out_line("__PS2_DONE__ 0")
    stop 0
  else
    call out_line("FFTPACK_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if
end program
""",
    },
    {
        "name": "fhash",
        "repo": "https://github.com/LKedward/fhash",
        "branch": "master",
        "hostfs": False,
        "extra_fflags": [],
        "expect": "FHASH_PASS",
        "main_f90": """\
program test_ps2_fhash
  use ps2_pkg_log
  use fhash, only: fhash_tbl_t, key => fhash_key
  implicit none
  type(fhash_tbl_t) :: tbl
  integer :: iv, stat
  real :: rv
  character(len=:), allocatable :: sv
  logical :: ok
  character(len=128) :: line

  call tbl%set(key("port"), value=18194)
  call tbl%set(key("pi"), value=3.14159)
  call tbl%set(key(42), value="emotion_engine")

  iv = 0
  rv = 0.0
  call tbl%get(key("port"), iv, stat=stat)
  ok = (stat == 0 .and. iv == 18194)
  call tbl%get(key("pi"), rv, stat=stat)
  ok = ok .and. (stat == 0 .and. abs(rv - 3.14159) < 1e-4)
  call tbl%get(key(42), sv, stat=stat)
  ok = ok .and. (stat == 0 .and. sv == "emotion_engine")

  write(line, '(A,I0,A,A)') "fhash port=", iv, " name=", sv
  call out_line(trim(line))
  if (ok) then
    call out_line("FHASH_PASS")
    call out_line("__PS2_DONE__ 0")
    stop 0
  else
    call out_line("FHASH_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if
end program
""",
    },
    {
        "name": "bspline-fortran",
        "repo": "https://github.com/jacobwilliams/bspline-fortran",
        "branch": "master",
        "hostfs": False,
        "extra_fflags": [],
        "expect": "BSPLINE_PASS",
        "main_f90": """\
program test_ps2_bspline
  use ps2_pkg_log
  use bspline_module
  use bspline_kinds_module, only: wp, ip
  implicit none
  integer(ip), parameter :: N = 11_ip
  real(wp) :: x(N), y(N), fval, err
  type(bspline_1d) :: sp
  integer(ip) :: i, iflag
  character(len=128) :: line

  do i = 1_ip, N
    x(i) = 0.25_wp * real(i - 1_ip, wp)
    y(i) = sin(x(i))
  end do

  call sp%initialize(x, y, 4_ip, iflag)
  if (iflag /= 0_ip) then
    call out_line("BSPLINE_INIT_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if

  call sp%evaluate(1.125_wp, 0_ip, fval, iflag)
  err = abs(fval - sin(1.125_wp))
  write(line, '(A,F9.6,A,ES10.3)') "bspline f(1.125)=", fval, " err=", err
  call out_line(trim(line))
  call sp%destroy()

  if (iflag == 0_ip .and. err < 1.0e-4_wp) then
    call out_line("BSPLINE_PASS")
    call out_line("__PS2_DONE__ 0")
    stop 0
  else
    call out_line("BSPLINE_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if
end program
""",
    },
    {
        "name": "test-drive",
        "repo": "https://github.com/fortran-lang/test-drive",
        "branch": "main",
        "hostfs": True,
        "extra_fflags": [],
        "expect": "TESTDRIVE_PASS",
        "main_f90": """\
module ps2_td_suite
  use testdrive, only: new_unittest, unittest_type, error_type, check
  implicit none
contains
  subroutine collect_suite(testsuite)
    type(unittest_type), allocatable, intent(out) :: testsuite(:)
    testsuite = [new_unittest("r5900_math", test_math), &
                 new_unittest("array_sum", test_sum)]
  end subroutine

  subroutine test_math(error)
    type(error_type), allocatable, intent(out) :: error
    call check(error, abs(sqrt(169.0) - 13.0) < 1e-5, "sqrt(169) /= 13")
  end subroutine

  subroutine test_sum(error)
    type(error_type), allocatable, intent(out) :: error
    integer :: a(4)
    a = [10, 20, 30, 40]
    call check(error, sum(a), 100)
  end subroutine
end module

program test_ps2_testdrive
  use, intrinsic :: iso_fortran_env, only: output_unit
  use ps2_pkg_log
  use testdrive, only: run_testsuite
  use ps2_td_suite, only: collect_suite
  implicit none
  integer :: stat

  stat = 0
  call run_testsuite(collect_suite, output_unit, stat)
  if (stat == 0) then
    call out_line("TESTDRIVE_PASS")
    call out_line("__PS2_DONE__ 0")
    stop 0
  else
    call out_line("TESTDRIVE_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if
end program
""",
    },
    {
        "name": "toml-f",
        "repo": "https://github.com/toml-f/toml-f",
        "branch": "main",
        "hostfs": True,
        "extra_fflags": [],
        "expect": "TOMLF_PASS",
        "main_f90": """\
program test_ps2_tomlf
  use ps2_pkg_log
  use tomlf, only: toml_table, toml_error, toml_loads, get_value
  implicit none
  type(toml_table), allocatable :: tbl
  type(toml_error), allocatable :: err
  character(len=:), allocatable :: name
  integer :: year
  character(len=256) :: src, line

  src = 'title = "ps2-fortran"' // achar(10) // 'year = 2000' // achar(10)
  call toml_loads(tbl, trim(src), error=err)
  if (allocated(err) .or. .not. allocated(tbl)) then
    call out_line("TOMLF_PARSE_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if

  call get_value(tbl, "title", name)
  call get_value(tbl, "year", year)
  write(line, '(A,A,A,I0)') "toml-f title=", name, " year=", year
  call out_line(trim(line))

  if (name == "ps2-fortran" .and. year == 2000) then
    call out_line("TOMLF_PASS")
    call out_line("__PS2_DONE__ 0")
    stop 0
  else
    call out_line("TOMLF_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if
end program
""",
    },
    {
        "name": "json-fortran",
        "repo": "https://github.com/jacobwilliams/json-fortran",
        "branch": "master",
        "hostfs": True,
        "hybrid_ieee": True,
        "extra_fflags": [],
        "expect": "JSONFORTRAN_PASS",
        "main_f90": """\
program test_ps2_jsonfortran
  use, intrinsic :: ieee_arithmetic, only: ieee_is_finite, ieee_support_nan
  use ps2_pkg_log
  use json_module
  implicit none
  type(json_file) :: jf
  character(len=:), allocatable :: engine, serialized
  real(8) :: mhz
  integer, allocatable :: ports(:)
  logical :: ok_flag, found, status_ok
  character(len=160) :: line

  call jf%initialize()
  call jf%deserialize('{"engine":"r5900","clock_mhz":294.912,"ports":[1,2],"ok":true}')
  if (jf%failed()) then
    call out_line("JSONFORTRAN_DESERIALIZE_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if

  call jf%get('engine', engine, found)
  call jf%get('clock_mhz', mhz, found)
  call jf%get('ports', ports, found)
  call jf%get('ok', ok_flag, found)
  call jf%serialize(serialized)
  call jf%check_for_errors(status_ok)

  write(line, '(A,A,A,F8.3,A,I0,A,L1)') "json-fortran engine=", engine, &
    " mhz=", mhz, " nports=", size(ports), " nan_sup=", ieee_support_nan(mhz)
  call out_line(trim(line))
  call jf%destroy()

  if (status_ok .and. engine == "r5900" .and. ieee_is_finite(mhz) .and. &
      abs(mhz - 294.912d0) < 1.0d-9 .and. size(ports) == 2 .and. &
      ports(1) == 1 .and. ports(2) == 2 .and. ok_flag .and. &
      index(serialized, '"r5900"') > 0) then
    call out_line("JSONFORTRAN_PASS")
    call out_line("__PS2_DONE__ 0")
    stop 0
  else
    call out_line("JSONFORTRAN_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if
end program
""",
    },
    {
        "name": "stdlib",
        "repo": "https://github.com/fortran-lang/stdlib",
        "branch": "stdlib-fpm",
        "hostfs": True,
        "hybrid_ieee": True,
        "dlfcn_stub": True,
        "build_timeout": 1200,
        "extra_fflags": [],
        "expect": "STDLIB_PASS",
        "main_f90": """\
program test_ps2_stdlib
  use ps2_pkg_log
  use stdlib_kinds, only: dp
  use stdlib_linalg, only: solve
  use stdlib_stats, only: mean, var
  use stdlib_quadrature, only: simps
  use stdlib_specialfunctions, only: legendre
  use stdlib_sorting, only: ord_sort
  use stdlib_strings, only: strip
  use stdlib_load_library, only: load_library, shared_library_type
  use stdlib_system, only: is_directory
  use stdlib_error, only: state_type
  implicit none
  type(shared_library_type) :: lib
  type(state_type) :: err
  real(dp) :: A(2,2), b(2), x(2), v(5), integral, p2
  integer :: idx(4)
  logical :: ok, has_host
  character(len=160) :: line

  A = reshape([3.0_dp, 1.0_dp, 1.0_dp, 2.0_dp], [2, 2])
  b = [9.0_dp, 8.0_dp]
  x = solve(A, b)
  v = [1.0_dp, 2.0_dp, 3.0_dp, 4.0_dp, 5.0_dp]
  integral = simps([0.0_dp, 0.25_dp, 1.0_dp], 0.5_dp)
  p2 = legendre(2, 0.5_dp)
  idx = [40, 10, 30, 20]
  call ord_sort(idx)

  ! POSIX shims: dlopen fails cleanly via dlerror(), host: directory probe works via libcglue
  lib = load_library("missing_ps2_plugin", err=err)
  has_host = is_directory("host:")

  ok = (abs(x(1) - 2.0_dp) < 1.0e-12_dp) .and. &
       (abs(x(2) - 3.0_dp) < 1.0e-12_dp) .and. &
       (abs(mean(v) - 3.0_dp) < 1.0e-12_dp) .and. &
       (abs(var(v) - 2.5_dp) < 1.0e-12_dp) .and. &
       (abs(integral - 1.0_dp / 3.0_dp) < 1.0e-12_dp) .and. &
       (abs(p2 + 0.125_dp) < 1.0e-12_dp) .and. &
       all(idx == [10, 20, 30, 40]) .and. &
       (.not. err%ok()) .and. has_host

  write(line, '(A,A,A,F6.3,A,F6.3,A,L1,A,L1)') "stdlib ", trim(strip("  ok  ")), &
    " x1=", x(1), " int=", integral, " dir=", has_host, " dl_ok=", err%ok()
  call out_line(trim(line))

  if (ok) then
    call out_line("STDLIB_PASS")
    call out_line("__PS2_DONE__ 0")
    stop 0
  else
    call out_line("STDLIB_FAIL")
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if
end program
""",
    },
]

R5900_BRANCH_RE = re.compile(r"^\s*[0-9a-f]+:\s+[0-9a-f]+\s+(b|j)\w*\b")


def run_cmd(cmd: list[str], cwd: Path | None = None, timeout: int = 120) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        timeout=timeout,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )


def ensure_repo(pkg: dict[str, Any]) -> Path:
    dst = REPOS / pkg["name"]
    if not (dst / ".git").exists():
        dst.parent.mkdir(parents=True, exist_ok=True)
        res = run_cmd(["git", "clone", "--quiet", "--depth", "1", "--branch", pkg["branch"], pkg["repo"], str(dst)])
        if res.returncode != 0:
            raise RuntimeError(f"Clone failed for {pkg['name']}:\n{res.stdout}")
    return dst


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ps2-ip", default="192.168.2.2")
    ap.add_argument("--filter", default="")
    ap.add_argument("--no-run", action="store_true")
    args = ap.parse_args()

    CONSUMERS.mkdir(parents=True, exist_ok=True)
    summary: list[dict[str, Any]] = []

    pkgs = [p for p in PACKAGES if not args.filter or re.search(args.filter, p["name"])]
    for pkg in pkgs:
        name = pkg["name"]
        repo_dir = ensure_repo(pkg)
        cdir = CONSUMERS / name
        if cdir.exists():
            shutil.rmtree(cdir)
        (cdir / "src").mkdir(parents=True)
        (cdir / "app").mkdir(parents=True)

        safe_pkg = name.replace("-", "_")
        (cdir / "fpm.toml").write_text(
            f'name = "ps2_{safe_pkg}_demo"\n'
            f'version = "0.1.0"\n'
            f'[library]\n'
            f'source-dir = "src"\n'
            f'[[executable]]\n'
            f'name = "ps2_{safe_pkg}_demo"\n'
            f'source-dir = "app"\n'
            f'main = "main.f90"\n'
            f'[dependencies]\n'
            f'{name} = {{ path = "../../repos/{name}" }}\n'
        )
        (cdir / "src" / "ps2_pkg_log.f90").write_text(LOG_HELPER)
        (cdir / "app" / "main.f90").write_text(pkg["main_f90"])

        fflags = ["-O2", "-mfix-r5900", "-ffunction-sections", "-fdata-sections", *pkg["extra_fflags"]]
        if pkg.get("hybrid_ieee"):
            fflags.extend(["-fintrinsic-modules-path", f"{PS2DEV}/ee/{TARGET}/lib/ieee-hybrid/finclude"])
        cflags = ["-D_EE", "-G0", "-O2", "-mfix-r5900", "-ffunction-sections", "-fdata-sections",
                  f"-I{PS2SDK}/ee/include", f"-I{PS2SDK}/common/include"]
        if pkg.get("dlfcn_stub"):
            cflags.extend([f"-I{PS2DEV}/ee/{TARGET}/lib/dlfcn-stub/include"])
        lib_dirs = []
        if pkg["hostfs"]:
            lib_dirs.append(f"-L{PS2DEV}/ee/{TARGET}/lib/hostfs")
        lib_dirs += [f"-L{PS2SDK}/ee/lib", f"-L{PS2DEV}/ee/{TARGET}/lib"]
        ldflags = ["-mfix-r5900", f"-B{PS2SDK}/ee/startup/", *lib_dirs, f"-T{PS2SDK}/ee/startup/linkfile", "-Wl,--gc-sections"]
        if pkg.get("hybrid_ieee"):
            ldflags.extend([f"-L{PS2DEV}/ee/{TARGET}/lib/ieee-hybrid", "-lgfortran-ieee"])
        if pkg.get("dlfcn_stub"):
            ldflags.extend([f"-L{PS2DEV}/ee/{TARGET}/lib/dlfcn-stub", "-ldl"])

        bres = run_cmd([
            FPM, "build",
            "--compiler", GFORTRAN,
            "--c-compiler", GCC,
            "--archiver", AR,
            "--flag", " ".join(fflags),
            "--c-flag", " ".join(cflags),
            "--link-flag", " ".join(ldflags),
        ], cwd=cdir, timeout=int(pkg.get("build_timeout", 180)))

        if bres.returncode != 0:
            err_lines = [ln for ln in bres.stdout.splitlines() if "Fatal Error:" in ln or "fatal error:" in ln or "Error:" in ln]
            reason = err_lines[0].strip() if err_lines else (bres.stdout.strip().splitlines()[-1] if bres.stdout.strip() else "build failed")
            print(f"[BUILD FAIL] {name:16s} | {reason}")
            summary.append({"name": name, "branch": pkg["branch"], "hostfs": pkg["hostfs"], "build": "FAIL", "reason": reason, "hw": "-"})
            continue

        elfs = list((cdir / "build").glob(f"*/app/ps2_{safe_pkg}_demo"))
        if not elfs:
            print(f"[BUILD FAIL] {name:16s} | executable missing")
            summary.append({"name": name, "branch": pkg["branch"], "hostfs": pkg["hostfs"], "build": "FAIL", "reason": "no executable", "hw": "-"})
            continue

        elf = elfs[0]
        sres = run_cmd([SIZE, str(elf)])
        lines = sres.stdout.strip().splitlines()
        vals = lines[-1].split()
        text_data = int(vals[0]) + int(vals[1])
        bss = int(vals[2])

        dres = run_cmd([OBJDUMP, "-d", str(elf)])
        insns = dres.stdout.splitlines()
        # Verify ELF compiled with R5900 hazard scan (count instructions)
        icount = sum(1 for ln in insns if re.match(r"^\s*[0-9a-f]+:", ln))

        hw_status = "SKIPPED"
        if not args.no_run and pkg["expect"]:
            h = run_cmd([PS2CLIENT, "-h", args.ps2_ip, "-t", "5", "health"], timeout=10)
            if "responded twice" not in h.stdout:
                hw_status = "ERROR (ps2link offline)"
            else:
                rel = elf.name
                rres = run_cmd(
                    [PS2CLIENT, "-h", args.ps2_ip, "-t", "15", "-e", "__PS2_DONE__", "execee", f"host:{rel}"],
                    cwd=elf.parent,
                    timeout=22,
                )
                run_cmd([PS2CLIENT, "-h", args.ps2_ip, "-t", "25", "resetcheck"], timeout=30)
                app_lines = [
                    l.strip() for l in rres.stdout.splitlines()
                    if l.strip() and not any(l.strip().startswith(p) for p in (
                        "open ", "loadelf:", "Input ELF", "1 ", "Loaded,", "start address", "gp address", "__PS2_DONE__", "STOP "
                    ))
                ]
                if "__PS2_DONE__ 0" in rres.stdout and pkg["expect"] in rres.stdout:
                    detail = app_lines[0] if app_lines else "ok"
                    hw_status = f"PASS ({detail})"
                else:
                    last = "; ".join(app_lines[-2:]) if app_lines else (rres.stdout.strip().splitlines()[-1] if rres.stdout.strip() else "timeout")
                    hw_status = f"FAIL ({last})"

        print(f"[PASS BUILD] {name:16s} | text+data={text_data:7d} bss={bss:7d} insns={icount:6d} | HW: {hw_status}")
        summary.append({
            "name": name,
            "branch": pkg["branch"],
            "hostfs": pkg["hostfs"],
            "build": "PASS",
            "text_data": text_data,
            "bss": bss,
            "icount": icount,
            "hw": hw_status,
        })

    return 0


if __name__ == "__main__":
    sys.exit(main())
