#!/usr/bin/env python3
"""Build and run PS2 Fortran vs C benchmarks on real PS2 hardware."""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD_DIR = ROOT / "benchmarks" / ".build"
PS2DEV = Path(os.environ.get("PS2DEV", str(ROOT / ".ps2dev")))
PS2SDK = Path(os.environ.get("PS2SDK", str(PS2DEV / "ps2sdk")))
EE_BIN = PS2DEV / "ee" / "bin"
TARGET = "mips64r5900el-ps2-elf"

GFORTRAN = str(EE_BIN / f"{TARGET}-gfortran")
GCC = str(EE_BIN / f"{TARGET}-gcc")
SIZE = str(EE_BIN / f"{TARGET}-size")
PS2CLIENT = str(PS2DEV / "bin" / "ps2client")


def run_cmd(cmd: list[str], cwd: Path | None = None, timeout: int = 30) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        timeout=timeout,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )


def build_variant(name: str, extra_f90flags: list[str], extra_ldflags: list[str], c_opt: str = "-O2", f_opt: str = "-O2") -> Path:
    vdir = BUILD_DIR / name
    vdir.mkdir(parents=True, exist_ok=True)
    mods = vdir / "mods"
    mods.mkdir(exist_ok=True)

    ee_lib = PS2DEV / "ee" / TARGET / "lib"
    linkfile = PS2SDK / "ee" / "startup" / "linkfile"
    inc = [
        f"-I{PS2DEV}/ee/{TARGET}/include",
        f"-I{PS2SDK}/ee/include",
        f"-I{PS2SDK}/common/include",
    ]

    cmds = [
        [GFORTRAN, f_opt, "-mfix-r5900", "-ffunction-sections", "-fdata-sections", "-J", str(mods),
         "-c", str(ROOT / "tests/common/ps2_test_io.f90"), "-o", str(vdir / "ps2_test_io.o")],
        [GCC, c_opt, "-D_EE", "-G0", "-mfix-r5900", "-ffunction-sections", "-fdata-sections", *inc,
         "-c", str(ROOT / "benchmarks/bench_c.c"), "-o", str(vdir / "bench_c.o")],
        [GFORTRAN, f_opt, "-mfix-r5900", "-ffunction-sections", "-fdata-sections", f"-I{mods}",
         *extra_f90flags, "-c", str(ROOT / "benchmarks/bench_fortran.F90"), "-o", str(vdir / "bench_fortran.o")],
        [GFORTRAN, "-mfix-r5900", f"-B{PS2SDK}/ee/startup/", f"-L{PS2SDK}/ee/lib", f"-L{ee_lib}",
         f"-T{linkfile}", "-Wl,--gc-sections",
         str(vdir / "ps2_test_io.o"), str(vdir / "bench_c.o"), str(vdir / "bench_fortran.o"),
         *extra_ldflags, "-o", str(vdir / f"{name}.elf")],
    ]
    for c in cmds:
        r = run_cmd(c)
        if r.returncode != 0:
            raise RuntimeError(f"Command failed: {' '.join(c)}\n{r.stdout}")
    return vdir / f"{name}.elf"


def run_hw(elf: Path, ip: str, timeout: int = 90) -> str:
    h = run_cmd([PS2CLIENT, "-h", ip, "-t", "2", "health"], timeout=5)
    if h.returncode != 0 or "responded twice" not in h.stdout:
        raise RuntimeError(f"ps2link unreachable at {ip}: {h.stdout}")
    rel = os.path.relpath(elf, BUILD_DIR)
    res = run_cmd([PS2CLIENT, "-h", ip, "-t", str(timeout), "-e", "__PS2_DONE__ 0", "execee", f"host:{rel}"], cwd=BUILD_DIR, timeout=timeout + 5)
    run_cmd([PS2CLIENT, "-h", ip, "-t", "15", "resetcheck"], timeout=20)
    if "__PS2_DONE__ 0" not in res.stdout:
        raise RuntimeError(f"Benchmark {elf.name} failed or timed out:\n{res.stdout}")
    return res.stdout


def parse_bench(out: str) -> dict[str, dict[str, str]]:
    parsed: dict[str, dict[str, str]] = {}
    for ln in out.splitlines():
        if not ln.startswith("BENCH "):
            continue
        toks = ln.split()
        bench_name = toks[1]
        kv = {}
        i = 2
        while i < len(toks):
            if "=" in toks[i]:
                k, v = toks[i].split("=", 1)
                # ES10.3 values print as "k= 0.000E+00": the value is the
                # next token.
                if v == "" and i + 1 < len(toks) and "=" not in toks[i + 1]:
                    v = toks[i + 1]
                    i += 1
                kv[k] = v
            i += 1
        parsed[bench_name] = kv
    return parsed


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ps2-ip", default="192.168.2.2")
    ap.add_argument("--no-run", action="store_true")
    args = ap.parse_args()

    # Variant 1: Default libps2math (COP2 + pure single-precision scalar overrides)
    elf_ps2math = build_variant("bench_ps2math", ["-DUSE_PS2_COP2=1"], ["-Wl,-u,ps2_matmul_r4_hook", "-lps2math"])
    # Variant 2: Naive scalar (newlib libm.a + generic libgfortran, bypassing libps2math)
    elf_naive = build_variant("bench_naive", [], ["-mno-ps2math"])

    print(f"Built {elf_ps2math} and {elf_naive}")
    if args.no_run:
        return 0

    out_ps2 = run_hw(elf_ps2math, args.ps2_ip)
    out_naive = run_hw(elf_naive, args.ps2_ip)

    print("\n--- PS2MATH (COP2 + single-precision) ---")
    print(out_ps2.strip())
    print("\n--- NAIVE (generic libgfortran + newlib libm) ---")
    print(out_naive.strip())

    p_opt = parse_bench(out_ps2)
    p_nav = parse_bench(out_naive)
    print("\n--- Summary Ratios vs C -O2 Baseline ---")
    for key in ("matmul_64x64", "dot_4096", "sin_4096"):
        if key not in p_opt:
            continue
        c_cyc = int(p_opt[key]["c_cyc"])
        f_opt_cyc = int(p_opt[key]["f90_cyc"])
        f_nav_cyc = int(p_nav.get(key, {}).get("f90_cyc", "0"))
        cop2_cyc = int(p_opt[key].get("cop2_cyc", "0"))
        line = (
            f"{key:14s}: C={c_cyc:8d} cyc | F90(naive)={f_nav_cyc:8d} cyc "
            f"| F90(ps2math)={f_opt_cyc:8d} cyc ({f_opt_cyc/max(c_cyc,1):.2f}x C)"
        )
        if cop2_cyc:
            line += f" | COP2_explicit={cop2_cyc:8d} cyc ({cop2_cyc/max(c_cyc,1):.2f}x C)"
        print(line)

    # Record the results in the unified benchmark data and refresh the docs.
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from benchmark_data import RESULTS, load, merge, render, save

    kernels = {
        "matmul_64x64": "MATMUL(64x64, REAL(4))",
        "dot_4096": "DOT_PRODUCT(4096)",
        "sin_4096": "SIN(4096)",
    }
    data = load(RESULTS)
    data["entries"] = [e for e in data["entries"] if e["suite"] != "ee-bench"]
    for key, kernel in kernels.items():
        if key not in p_opt:
            continue
        c1 = int(p_opt[key]["c_cyc"])
        c2 = int(p_nav.get(key, {}).get("c_cyc", c1))
        base = {"suite": "ee-bench", "kernel": kernel,
                "c_ps2math": c1, "c_naive": c2}
        merge(data, {**base, "variant": "C `-O2` baseline",
                     "cycles": c1})
        if key in p_nav:
            merge(data, {**base, "variant": "Fortran naive (`-mno-ps2math`)",
                         "cycles": int(p_nav[key]["f90_cyc"])})
        merge(data, {**base,
                     "variant": "Fortran `libps2math`",
                     "cycles": int(p_opt[key]["f90_cyc"]),
                     "error": p_opt[key].get("max_err", p_opt[key].get("err"))})
        if int(p_opt[key].get("cop2_cyc", "0")):
            merge(data, {**base, "variant": "Explicit COP2",
                         "cycles": int(p_opt[key]["cop2_cyc"]),
                         "error": p_opt[key].get("max_err", p_opt[key].get("err"))})
    save(data, RESULTS)
    render(data, ROOT / "BENCHMARKS.md")
    print(f"\nRecorded results in {RESULTS} and refreshed BENCHMARKS.md")
    return 0


if __name__ == "__main__":
    sys.exit(main())
