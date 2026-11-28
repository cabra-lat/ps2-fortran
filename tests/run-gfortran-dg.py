#!/usr/bin/env python3
"""Run a filtered subset of upstream gcc/testsuite/gfortran.dg on PS2 hardware."""

from __future__ import annotations

import argparse
import glob
import json
import os
import re
import shlex
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
DG_DIR = ROOT / ".build" / "src" / "gcc" / "gcc" / "testsuite" / "gfortran.dg"
BUILD_ROOT = ROOT / "tests" / ".build" / "gfortran_dg"
PS2DEV = Path(os.environ.get("PS2DEV", str(ROOT / ".ps2dev")))
PS2SDK = Path(os.environ.get("PS2SDK", str(PS2DEV / "ps2sdk")))
EE_BIN = PS2DEV / "ee" / "bin"
TARGET = "mips64r5900el-ps2-elf"

GFORTRAN = str(EE_BIN / f"{TARGET}-gfortran")
GCC = str(EE_BIN / f"{TARGET}-gcc")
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


def classify_skip_or_xfail(src_path: Path, text: str, allow_hostfs: bool) -> str | None:
    low = text.lower()
    if "dg-additional-sources" in low or "dg-compile-aux-modules" in low:
        return "multi-file dg-additional-sources harness not used in single-file runner"
    if "dg-error" in low or "dg-warning" in low or "dg-bogus" in low:
        return "diagnostic-checking dejagnu test (dg-error/dg-warning)"
    if re.search(r"dg-do\s+\w+\s*\{\s*target", low):
        return "target-restricted dejagnu directive"
    if "dg-options" in low and any(
        bad in low for bad in ("-fopenmp", "-fcoarray", "-facc", "-flto", "-fsanitize", "-m64", "-march=", "-fdump-", "-fmax-errors", "-W")
    ):
        return "unsupported dejagnu dg-options flag (OpenMP/Coarray/LTO/host-arch/dump)"
    if "ieee_arithmetic" in low or "ieee_exceptions" in low or "ieee_features" in low:
        return "IEEE_* modules intentionally unsupported on non-IEEE R5900 FPU"
    if re.search(r"real\s*\(\s*(kind\s*=\s*)?(10|16)\s*\)|selected_real_kind\s*\(\s*(2[5-9]|3[0-9])|_16\b|_10\b", low):
        return "REAL(10)/REAL(16) quad precision unsupported on R5900 target"
    if any(k in low for k in ("execute_command_line", "get_environment_variable", "get_command", "call system(", "hostnm", "fdate", "ctime", "fork", "kill(", "getpid")):
        return "POSIX/OS environment call unavailable on bare-metal PS2"
    if "coarray" in low or "sync all" in low or "this_image" in low or "!$omp" in low or "!$acc" in low:
        return "Coarray/OpenMP/OpenACC multi-thread/parallelism disabled (--disable-threads)"
    if not allow_hostfs:
        # Exclude external I/O tests unless testing hostfs
        if re.search(r"\b(open|close|inquire|rewind|backspace|endfile|flush)\s*\(", low):
            return "External unit/file I/O intentionally disabled when HOSTFS=0 (LIBGFOR_NO_EXTERNAL_IO)"
        if re.search(r"(^|\n)\s*(print\s*\*|print\s*['\"]|write\s*\(\s*(\*|6|[0-9]+)\s*,)", low):
            return "Formatted external stdout/unit WRITE disabled when HOSTFS=0"
    if "stop " in low and re.search(r"error\s+stop", low) and "dg-do run" in low:
        return "ERROR STOP returns nonzero exit code by design"
    # Skip C/Fortran interop relying on external C stubs or huge static/heap sizes
    if re.search(r"\b10000000\b|\b100000000\b", low):
        return "Exceeds PS2 32 MiB physical RAM / 4 MiB default arena"
    return None


def extract_safe_dg_options(text: str) -> list[str]:
    opts: list[str] = []
    allowed_prefixes = (
        "-fcray-pointer", "-ffree-form", "-ffixed-form", "-fdec",
        "-std=", "-fno-range-check", "-fallow-argument-mismatch",
        "-ffast-math", "-fno-math-errno", "-fdefault-", "-fcheck=",
    )
    for m in re.finditer(r'dg-options\s+"([^"]*)"', text):
        try:
            toks = shlex.split(m.group(1))
        except ValueError:
            continue
        for tok in toks:
            if tok.startswith(allowed_prefixes):
                opts.append(tok)
    return opts


def discover_tests(max_compile: int, max_run: int, allow_hostfs: bool) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    files = sorted(glob.glob(str(DG_DIR / "*.f90")))
    selected: list[dict[str, Any]] = []
    excluded_sample: list[dict[str, Any]] = []
    cnt_run = 0
    cnt_cmp = 0

    for fpath in files:
        p = Path(fpath)
        text = p.read_text(errors="replace")
        head = "\n".join(text.splitlines()[:40])
        m = re.search(r"dg-do\s+(run|compile)\b", head)
        if not m:
            continue
        dg_kind = m.group(1)

        # Keep clean single-file standalone numeric/language/array/internal-io tests
        reason = classify_skip_or_xfail(p, text, allow_hostfs)
        if reason is not None:
            if len(excluded_sample) < 30:
                excluded_sample.append({"name": p.name, "kind": dg_kind, "reason": reason})
            continue

        shouldfail = bool(re.search(r"dg-shouldfail\b", head))
        extra_opts = extract_safe_dg_options(head)

        # Also skip runtime tests expecting abort() output unless tiny; allow clean compile/run
        if dg_kind == "compile" and cnt_cmp < max_compile:
            selected.append({"path": p, "name": p.name, "kind": "compile", "opts": extra_opts, "shouldfail": shouldfail})
            cnt_cmp += 1
        elif dg_kind == "run" and cnt_run < max_run:
            # Prefer self-contained computational/intrinsic/array/internal-io tests
            selected.append({"path": p, "name": p.name, "kind": "run", "opts": extra_opts, "shouldfail": shouldfail})
            cnt_run += 1

        if cnt_cmp >= max_compile and cnt_run >= max_run:
            break

    return selected, excluded_sample


def wait_ps2link_ready(ip: str) -> bool:
    for _ in range(12):
        res = run_cmd([PS2CLIENT, "-h", ip, "-t", "2", "health"], timeout=5)
        if res.returncode == 0 and "responded twice" in res.stdout:
            return True
        time.sleep(0.5)
    return False


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--max-compile", type=int, default=60)
    ap.add_argument("--max-run", type=int, default=40)
    ap.add_argument("--hostfs", action="store_true")
    ap.add_argument("--ps2-ip", default="192.168.2.2")
    ap.add_argument("--compile-only", action="store_true")
    ap.add_argument("--out-md", default=str(ROOT / "tests" / "GFORTRAN-DG.md"))
    args = ap.parse_args()

    BUILD_ROOT.mkdir(parents=True, exist_ok=True)
    wrap_c = ROOT / "tests" / "common" / "dg_exit_wrap.c"
    wrap_o = BUILD_ROOT / "dg_exit_wrap.o"

    wres = run_cmd([
        GCC, "-D_EE", "-G0", "-O2", "-mfix-r5900",
        f"-I{PS2SDK}/ee/include", f"-I{PS2SDK}/common/include",
        "-c", str(wrap_c), "-o", str(wrap_o),
    ])
    if wres.returncode != 0:
        print(f"Failed building dg_exit_wrap.c:\n{wres.stdout}", file=sys.stderr)
        return 1

    selected, excluded = discover_tests(args.max_compile, args.max_run, args.hostfs)
    print(f"Selected {len(selected)} gfortran.dg tests (filtered {len(excluded)} documented XFAIL samples)")

    ee_lib = PS2DEV / "ee" / TARGET / "lib"
    linkfile = PS2SDK / "ee" / "startup" / "linkfile"
    results: list[dict[str, Any]] = []

    for item in selected:
        p: Path = item["path"]
        kind: str = item["kind"]
        tdir = BUILD_ROOT / p.stem
        tdir.mkdir(parents=True, exist_ok=True)
        obj = tdir / f"{p.stem}.o"

        cres = run_cmd([
            GFORTRAN, "-O2", "-mfix-r5900", "-ffunction-sections", "-fdata-sections",
            *item.get("opts", []), "-J", str(tdir), "-c", str(p), "-o", str(obj),
        ])
        if cres.returncode != 0:
            results.append({
                "name": item["name"], "kind": kind, "status": "FAIL",
                "reason": cres.stdout.strip().splitlines()[-1] if cres.stdout.strip() else "compile error",
            })
            continue

        if kind == "compile":
            results.append({"name": item["name"], "kind": kind, "status": "PASS", "reason": "compiled cleanly"})
            continue

        elf = tdir / f"{p.stem}.elf"
        lcmd = [
            GFORTRAN, "-mfix-r5900", f"-B{PS2SDK}/ee/startup/",
            f"-L{PS2SDK}/ee/lib", f"-L{ee_lib}", f"-T{linkfile}",
            "-Wl,--gc-sections",
            "-Wl,--wrap=ps2_fortran_halt", "-Wl,--wrap=__libcglue_exit",
            str(obj), str(wrap_o), "-o", str(elf),
        ]
        lres = run_cmd(lcmd)
        if lres.returncode != 0:
            results.append({
                "name": item["name"], "kind": kind, "status": "FAIL",
                "reason": "link failed: " + (lres.stdout.strip().splitlines()[-1] if lres.stdout.strip() else ""),
            })
            continue

        if args.compile_only:
            results.append({"name": item["name"], "kind": kind, "status": "PASS_BUILD", "reason": "linked cleanly (HW skipped)"})
            continue

        if not wait_ps2link_ready(args.ps2_ip):
            results.append({"name": item["name"], "kind": kind, "status": "ERROR", "reason": "ps2link unreachable"})
            continue

        rel = os.path.relpath(elf, BUILD_ROOT)
        rres = run_cmd(
            [PS2CLIENT, "-h", args.ps2_ip, "-t", "6", "-e", "__PS2_DG_EXIT__", "execee", f"host:{rel}"],
            cwd=BUILD_ROOT,
            timeout=12,
        )
        run_cmd([PS2CLIENT, "-h", args.ps2_ip, "-t", "25", "resetcheck"], timeout=30)
        out = rres.stdout
        em = re.search(r"__PS2_DG_EXIT__\s+(-?\d+)", out)
        exit_code = int(em.group(1)) if em else None
        if item.get("shouldfail", False):
            if exit_code is not None and exit_code != 0:
                results.append({"name": item["name"], "kind": kind, "status": "PASS", "reason": f"HW exit {exit_code} (expected shouldfail)"})
            else:
                last = out.strip().splitlines()[-1] if out.strip() else "expected nonzero shouldfail"
                results.append({"name": item["name"], "kind": kind, "status": "FAIL", "reason": last})
        elif exit_code == 0:
            results.append({"name": item["name"], "kind": kind, "status": "PASS", "reason": "HW exit 0"})
        else:
            last = out.strip().splitlines()[-1] if out.strip() else "timeout/nonzero exit"
            results.append({"name": item["name"], "kind": kind, "status": "FAIL", "reason": last})

    # Write report
    pass_cnt = sum(1 for r in results if r["status"].startswith("PASS"))
    fail_cnt = sum(1 for r in results if r["status"] != "PASS" and r["status"] != "PASS_BUILD")
    lines = [
        "# Filtered Upstream `gfortran.dg` Results",
        "",
        f"- Attempted: {len(results)} standalone single-file tests (`{args.max_compile}` max compile, `{args.max_run}` max run, `--hostfs={args.hostfs}`)",
        f"- Passed: {pass_cnt} | Failed: {fail_cnt} | Sampled Excluded/XFAIL Categories: {len(excluded)}",
        "",
        "## Attempted Tests",
        "",
        "| Test | Kind | Result | Notes |",
        "|------|------|--------|-------|",
    ]
    for r in results:
        lines.append(f"| `{r['name']}` | {r['kind']} | {r['status']} | {r['reason'].replace('|','/')} |")

    lines += [
        "",
        "## Representative XFAIL / Filtered Upstream Tests (with Reasons)",
        "",
        "| Test | Kind | Reason Excluded / XFAIL |",
        "|------|------|-------------------------|",
    ]
    for e in excluded:
        lines.append(f"| `{e['name']}` | {e['kind']} | {e['reason']} |")

    Path(args.out_md).write_text("\n".join(lines) + "\n")
    (BUILD_ROOT / "dg_results.json").write_text(json.dumps({"results": results, "excluded": excluded}, indent=2))
    print(f"Done: PASS={pass_cnt}, FAIL={fail_cnt} -> {args.out_md}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
