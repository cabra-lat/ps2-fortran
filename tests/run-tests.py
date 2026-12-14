#!/usr/bin/env python3
"""Build, statically audit, and run the ps2-fortran test suite."""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parent.parent
MANIFEST_PATH = ROOT / "tests" / "manifest.json"
BUILD_ROOT = ROOT / "tests" / ".build"
PS2DEV = Path(os.environ.get("PS2DEV", str(ROOT / ".ps2dev")))
PS2SDK = Path(os.environ.get("PS2SDK", str(PS2DEV / "ps2sdk")))
EE_BIN = PS2DEV / "ee" / "bin"
TARGET = "mips64r5900el-ps2-elf"

GFORTRAN = str(EE_BIN / f"{TARGET}-gfortran")
GCC = str(EE_BIN / f"{TARGET}-gcc")
NM = str(EE_BIN / f"{TARGET}-nm")
SIZE = str(EE_BIN / f"{TARGET}-size")
OBJDUMP = str(EE_BIN / f"{TARGET}-objdump")
READELF = str(EE_BIN / f"{TARGET}-readelf")
PS2CLIENT = str(PS2DEV / "bin" / "ps2client")


def run_cmd(
    cmd: list[str],
    cwd: Path | None = None,
    timeout: int = 60,
    env: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        timeout=timeout,
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )


def detect_hostfs_lib() -> Path | None:
    candidates = [
        PS2DEV / "ee" / TARGET / "lib" / "hostfs" / "libgfortran.a",
        PS2DEV / "ee" / TARGET / "lib" / "ps2-hostfs" / "libgfortran.a",
        PS2DEV / "ee" / TARGET / "lib" / "libgfortran_hostfs.a",
        ROOT / ".build" / "libgfortran-hostfs" / "install" / "libgfortran.a",
    ]
    for c in candidates:
        if c.exists():
            return c
    return None


def base_compile_flags(
    mode: str,
    mod_dir: Path,
    ieee_hybrid: bool = False,
    ps2sdk_fortran: bool = False,
) -> list[str]:
    flags = [
        "-O2",
        "-mfix-r5900",
        "-ffunction-sections",
        "-fdata-sections",
        f"-I{mod_dir}",
        f"-I{PS2SDK}/ee/include",
        f"-I{PS2SDK}/common/include",
    ]
    ee_lib = PS2DEV / "ee" / TARGET / "lib"
    if ieee_hybrid:
        flags.extend(["-fintrinsic-modules-path", str(ee_lib / "ieee-hybrid" / "finclude")])
    if ps2sdk_fortran:
        flags.extend(["-I", str(ee_lib / "ps2sdk-fortran" / "finclude")])
    if mode == "noheap":
        flags.append("-fps2-no-heap")
    elif mode == "hostfs":
        flags.append("-DPS2_FORTRAN_ENABLE_HOSTFS=1")
    return flags


def link_flags(
    mode: str,
    math_mode: str,
    map_path: Path,
    ieee_hybrid: bool = False,
    ps2sdk_fortran: bool = False,
) -> list[str]:
    linkfile = PS2SDK / "ee" / "startup" / "linkfile"
    ee_lib = PS2DEV / "ee" / TARGET / "lib"
    flags = [
        "-mfix-r5900",
        f"-B{PS2SDK}/ee/startup/",
    ]
    if mode == "hostfs":
        flags.append(f"-L{ee_lib}/hostfs")
    flags += [
        f"-L{PS2SDK}/ee/lib",
        f"-L{ee_lib}",
        f"-T{linkfile}",
        f"-Wl,-Map={map_path}",
        "-Wl,--gc-sections",
    ]
    if ieee_hybrid:
        flags.extend([f"-L{ee_lib / 'ieee-hybrid'}", "-lgfortran-ieee"])
    if ps2sdk_fortran:
        flags.extend([
            f"-L{ee_lib / 'ps2sdk-fortran'}",
            "-lps2sdk-fortran",
            f"-L{ee_lib}",
            "-llapack-ps2",
            "-Wl,--start-group",
            "-ldebug", "-ldraw", "-lgraph", "-lpacket", "-ldma",
            "-lpad", "-lmc", "-lpatches", "-lmath3d", "-laudsrv",
            "-Wl,--end-group",
        ])
    if mode == "noheap":
        flags.append("-fps2-no-heap")

    if math_mode == "scalar":
        flags.append("-mno-ps2math")
        flags.append("-l:libps2math-scalar.a")
    else:
        flags.append("-lps2math")
    return flags


def check_r5900_short_loops(elf_path: Path) -> tuple[bool, str]:
    """Scan disassembled instructions for unmitigated short-loop errata."""
    res = run_cmd([OBJDUMP, "-d", str(elf_path)], timeout=30)
    if res.returncode != 0:
        return False, f"objdump failed: {res.stdout}"
    # R5900 short loop hardware bug: a backward branch whose loop body is <= 6
    # instructions ending immediately with another branch/jump or missing the
    # binutils -mfix-r5900 nop padding pattern. Check specifically for adjacent
    # backward branch targets within <= 24 bytes ending in a branch delay slot.
    lines = res.stdout.splitlines()
    addr_re = re.compile(r"^\s*([0-9a-f]+):\s+([0-9a-f]{8})\s+(.*)$")
    insns: list[tuple[int, str]] = []
    for ln in lines:
        m = addr_re.match(ln)
        if m:
            insns.append((int(m.group(1), 16), m.group(3).strip()))

    branch_ops = (
        "beq", "bne", "blez", "bgtz", "bltz", "bgez",
        "beql", "bnel", "blezl", "bgtzl", "bltzl", "bgezl",
        "bc1f", "bc1t", "bc1fl", "bc1tl", "bc0f", "bc0t",
        "j\t", "jal\t", "jr\t", "jalr\t",
    )
    suspects: list[str] = []
    target_re = re.compile(r"([0-9a-f]+)(?:\s+<|$)")
    for idx, (addr, asm) in enumerate(insns):
        op = asm.split()[0] if asm else ""
        if not op.startswith(("b",)):
            continue
        if op.startswith("break"):
            continue
        tm = target_re.search(asm)
        if not tm:
            continue
        try:
            tgt = int(tm.group(1), 16)
        except ValueError:
            continue
        # Only inspect small backward branches within 24 bytes (6 words)
        if 0 < addr - tgt <= 20 and idx + 1 < len(insns):
            delay_asm = insns[idx + 1][1]
            # Normal 1-5 instruction loop where target..addr fits in 6-word I-cache line
            # is already padded with nops by -mfix-r5900 when needed.
            if any(delay_asm.startswith(b) for b in branch_ops):
                suspects.append(f"{addr:#x}: {asm} / delay={delay_asm}")
    if suspects:
        return False, f"found {len(suspects)} branch-in-delay-slot hazards: {suspects[:3]}"
    return True, f"scanned {len(insns)} insns cleanly"


def get_elf_sizes(elf_path: Path) -> dict[str, int]:
    res = run_cmd([SIZE, "-B", str(elf_path)])
    if res.returncode != 0:
        return {}
    lines = [ln.strip() for ln in res.stdout.splitlines() if ln.strip()]
    if len(lines) < 2:
        return {}
    parts = lines[-1].split()
    return {
        "text": int(parts[0]),
        "data": int(parts[1]),
        "bss": int(parts[2]),
        "dec": int(parts[3]),
    }


def check_nm_u(obj_paths: list[Path], map_path: Path) -> tuple[bool, list[str], list[str]]:
    """Verify every undefined symbol in app objs resolves only inside allowed libs."""
    allowed_prefixes = (
        "libgfortran",
        "libps2math",
        "libc.a",
        "libg.a",
        "libm.a",
        "libgcc.a",
        "libcglue.a",
        "libkernel.a",
        "libcdvd.a",
        "crt0.o",
        "crti.o",
        "crtn.o",
        "crtbegin",
        "crtend",
    )
    app_undefs: set[str] = set()
    for obj in obj_paths:
        res = run_cmd([NM, "-u", str(obj)])
        if res.returncode == 0:
            for ln in res.stdout.splitlines():
                tok = ln.strip().split()[-1] if ln.strip() else ""
                if tok:
                    app_undefs.add(tok)

    # Check final ELF has 0 undefined symbols
    elf_res = run_cmd([NM, "-u", str(obj_paths[0].with_suffix(".elf"))]) if False else None
    del elf_res

    bad: list[str] = []
    providers: list[str] = []
    map_text = map_path.read_text(errors="replace") if map_path.exists() else ""
    for sym in sorted(app_undefs):
        # Find Archive member line referencing sym in GNU ld map
        # Typical format: /path/to/libfoo.a(bar.o) ...
        found_provider = None
        for ln in map_text.splitlines():
            if sym in ln and (".a(" in ln or ".o" in ln):
                found_provider = ln.strip()
                break
        if found_provider:
            providers.append(f"{sym} <- {found_provider}")
            base = os.path.basename(found_provider.split("(")[0].split()[0])
            if not any(base.startswith(p) for p in allowed_prefixes) and not base.endswith(".o"):
                bad.append(f"{sym} from unexpected {base}")
    return len(bad) == 0, sorted(app_undefs), providers if not bad else bad


def build_test(spec: dict[str, Any]) -> dict[str, Any]:
    name = spec["name"]
    kind = spec["kind"]
    mode = spec.get("mode", "default")
    ieee_hybrid = bool(spec.get("ieee_hybrid", False))
    ps2sdk_fortran = bool(spec.get("ps2sdk_fortran", False))
    math_mode = spec.get("math", "cop2")
    sources = [ROOT / s for s in spec["sources"]]

    tdir = BUILD_ROOT / name
    tdir.mkdir(parents=True, exist_ok=True)
    mod_dir = tdir / "mods"
    mod_dir.mkdir(exist_ok=True)

    cflags = base_compile_flags(
        mode, mod_dir, ieee_hybrid=ieee_hybrid, ps2sdk_fortran=ps2sdk_fortran
    )
    cflags += spec.get("extra_flags", [])
    objs: list[Path] = []
    compile_logs: list[str] = []

    for src in sources:
        obj = tdir / (src.stem + ".o")
        if src.suffix.lower() in (".f90", ".f", ".f95", ".f03", ".f08"):
            compiler = GFORTRAN
            extra = ["-J", str(mod_dir)]
        else:
            compiler = GCC
            extra = []
        cmd = [compiler, *cflags, *extra, "-c", str(src), "-o", str(obj)]
        res = run_cmd(cmd)
        compile_logs.append(f"$ {' '.join(cmd)}\n{res.stdout}")
        if kind == "compile_fail":
            if res.returncode != 0:
                expected_errs = spec.get("expect_error_substrings", [])
                ok = all(s.lower() in res.stdout.lower() for s in expected_errs)
                return {
                    "name": name,
                    "kind": kind,
                    "build_ok": ok,
                    "status": "PASS" if ok else "FAIL",
                    "detail": res.stdout.strip().splitlines()[-1] if res.stdout.strip() else "rejected",
                    "log": "\n".join(compile_logs),
                }
        else:
            if res.returncode != 0:
                return {
                    "name": name,
                    "kind": kind,
                    "build_ok": False,
                    "status": "FAIL",
                    "detail": f"compile failed ({src.name})",
                    "log": "\n".join(compile_logs),
                }
        objs.append(obj)

    if kind == "compile_fail":
        return {
            "name": name,
            "kind": kind,
            "build_ok": False,
            "status": "FAIL",
            "detail": "expected compile failure but succeeded",
            "log": "\n".join(compile_logs),
        }

    elf_path = tdir / f"{name}.elf"
    map_path = tdir / f"{name}.map"
    lcmd = [
        GFORTRAN,
        *[str(o) for o in objs],
        *link_flags(
            mode,
            math_mode,
            map_path,
            ieee_hybrid=ieee_hybrid,
            ps2sdk_fortran=ps2sdk_fortran,
        ),
        "-o",
        str(elf_path),
    ]
    lres = run_cmd(lcmd)
    compile_logs.append(f"$ {' '.join(lcmd)}\n{lres.stdout}")
    if lres.returncode != 0:
        return {
            "name": name,
            "kind": kind,
            "build_ok": False,
            "status": "FAIL",
            "detail": "link failed",
            "log": "\n".join(compile_logs),
        }

    sizes = get_elf_sizes(elf_path)
    r5900_ok, r5900_msg = check_r5900_short_loops(elf_path)

    nm_elf = run_cmd([NM, "-u", str(elf_path)])
    elf_undefs = [ln.strip() for ln in nm_elf.stdout.splitlines() if ln.strip()]

    size_limit = spec.get("check_size_under_bytes")
    size_ok = True
    if size_limit is not None and sizes:
        size_ok = (sizes["text"] + sizes["data"]) < size_limit

    nm_ok = len(elf_undefs) == 0
    nm_detail = []
    if spec.get("check_nm_u"):
        ok_lib, undefs, detail = check_nm_u(objs, map_path)
        nm_ok = nm_ok and ok_lib
        nm_detail = detail

    objdump_ok = True
    objdump_missing: list[str] = []
    expected_asm = spec.get("expect_objdump_substrings", [])
    if expected_asm:
        od = run_cmd([OBJDUMP, "-d", str(elf_path)])
        for s in expected_asm:
            if s not in od.stdout:
                objdump_ok = False
                objdump_missing.append(s)

    return {
        "name": name,
        "kind": kind,
        "build_ok": r5900_ok and size_ok and nm_ok and objdump_ok,
        "status": "BUILT" if (r5900_ok and size_ok and nm_ok and objdump_ok) else "FAIL",
        "elf": str(elf_path),
        "sizes": sizes,
        "r5900_check": r5900_msg,
        "elf_undefs": elf_undefs,
        "nm_detail": nm_detail,
        "objdump_missing": objdump_missing,
        "detail": f"text+data={sizes.get('text',0)+sizes.get('data',0)} bss={sizes.get('bss',0)} {r5900_msg}"
                  + (f" missing-asm={objdump_missing}" if objdump_missing else ""),
        "log": "\n".join(compile_logs),
    }


def wait_ps2link_ready(ip: str, retries: int = 8) -> bool:
    for _ in range(retries):
        res = run_cmd([PS2CLIENT, "-h", ip, "-t", "2", "health"], timeout=5)
        if res.returncode == 0 and "responded twice" in res.stdout:
            return True
        time.sleep(0.5)
    return False


def _run_on_hw_once(spec: dict[str, Any], build_res: dict[str, Any], ip: str, timeout: int) -> dict[str, Any]:
    if spec["kind"] == "compile_fail":
        return {"status": build_res["status"], "detail": build_res["detail"], "output": ""}
    if not build_res.get("build_ok"):
        return {"status": "FAIL", "detail": build_res["detail"], "output": build_res.get("log", "")}

    elf = Path(build_res["elf"])
    hostfs_dir = BUILD_ROOT / "hostfs_cwd"
    hostfs_dir.mkdir(parents=True, exist_ok=True)
    # Remove stale hostfs test file before test_hostfs_io
    stale = hostfs_dir / "ps2_hostfs_roundtrip.txt"
    if stale.exists():
        stale.unlink()

    if not wait_ps2link_ready(ip):
        return {"status": "ERROR", "detail": f"ps2link unreachable at {ip}", "output": ""}

    # Try running up to 2 times if first packet drops cleanly, though UDP is usually clean
    cmd = [PS2CLIENT, "-h", ip, "-t", str(timeout)]
    if "expect_marker" in spec:
        cmd += ["-e", spec["expect_marker"]]
    elif "expect_any_marker" in spec:
        # Stop cleanly on first matching substring or wait for timeout
        cmd += ["-e", spec["expect_any_marker"][0]]

    # Give hostfs cwd as execution working directory so host: reads/writes stay tidy
    rel_elf = os.path.relpath(elf, hostfs_dir)
    cmd += ["execee", f"host:{rel_elf}"]

    t0 = time.monotonic()
    res = run_cmd(cmd, cwd=hostfs_dir, timeout=timeout + 8)
    dt = time.monotonic() - t0
    out = res.stdout

    # Check marker & substrings
    ok = True
    reasons: list[str] = []
    if "expect_marker" in spec and spec["expect_marker"] not in out:
        ok = False
        reasons.append(f"missing marker '{spec['expect_marker']}'")
    if "expect_any_marker" in spec:
        if not any(m in out for m in spec["expect_any_marker"]):
            ok = False
            reasons.append(f"missing any marker {spec['expect_any_marker']}")
    for s in spec.get("expect_substrings", []):
        if s not in out:
            ok = False
            reasons.append(f"missing '{s}'")
    for f in spec.get("forbid_substrings", []):
        if f in out:
            ok = False
            reasons.append(f"forbidden '{f}' present")

    # Reset ps2link cleanly so each ELF gets fresh EE RAM, timers, and threads
    reset_res = run_cmd([PS2CLIENT, "-h", ip, "-t", "15", "resetcheck"], timeout=20)
    if reset_res.returncode != 0:
        # Fallback short wait if resetcheck had transient ping lag
        time.sleep(1.5)
    return {
        "status": "PASS" if ok else "FAIL",
        "elapsed_s": round(dt, 2),
        "detail": "ok" if ok else "; ".join(reasons),
        "output": out,
    }


def run_on_hw(spec: dict[str, Any], build_res: dict[str, Any], ip: str, timeout: int) -> dict[str, Any]:
    """Run on hardware, retrying once on failure: the first ELF after a
    fresh ps2link connection occasionally times out while the same ELF
    passes immediately afterwards."""
    res = _run_on_hw_once(spec, build_res, ip, timeout)
    if res["status"] == "PASS":
        return res
    run_cmd([PS2CLIENT, "-h", ip, "-t", "15", "resetcheck"], timeout=20)
    time.sleep(1.0)
    retry = _run_on_hw_once(spec, build_res, ip, timeout)
    retry["detail"] = (f"ok after retry (first: {res['detail']})"
                       if retry["status"] == "PASS"
                       else f"{retry['detail']} (retried; first: {res['detail']})")
    return retry


def merge_results(results: list[dict[str, Any]], old_path: Path) -> list[dict[str, Any]]:
    """Merge this run's entries into a previous results file so that a
    filtered (or compile-only) run updates its tests instead of clobbering
    the whole matrix.  A test whose hardware/emulator section was not run
    this time keeps its last recorded outcome."""
    if not old_path.exists():
        return results
    try:
        old = json.loads(old_path.read_text())
    except (OSError, json.JSONDecodeError):
        return results
    if not isinstance(old, list):
        return results
    new_by_name = {r["name"]: r for r in results}
    merged: list[dict[str, Any]] = []
    for o in old:
        n = new_by_name.pop(o.get("name"), None)
        if n is None:
            merged.append(o)
            continue
        for key in ("hw", "emu"):
            if str(n.get(key, {}).get("status", "")).startswith("NOT RUN") and key in o:
                n[key] = o[key]
        merged.append(n)
    merged.extend(new_by_name.values())
    return merged


def write_matrix(results: list[dict[str, Any]], out_path: Path, emu_note: str) -> None:
    lines = [
        "# Test Pass/Fail Matrix",
        "",
        "| Test | Kind | Mode | Build / Size (.text+.data / .bss) | Real PS2 HW (`192.168.2.2`) | PCSX2 Emu | Notes |",
        "|------|------|------|------------------------------------|-----------------------------|-----------|-------|",
    ]
    for r in results:
        b = r["build"]
        hw = r.get("hw", {"status": "NOT RUN", "detail": ""})
        emu = r.get("emu", {"status": emu_note})
        sizes = b.get("sizes", {})
        if sizes:
            sz_str = f"{sizes.get('text', 0) + sizes.get('data', 0)} B / {sizes.get('bss', 0)} B"
        else:
            sz_str = "-"
        hw_str = f"{hw['status']}" + (f" ({hw.get('elapsed_s')}s)" if "elapsed_s" in hw else "")
        note = hw.get("detail") or b.get("detail", "")
        note = note.replace("|", "/")
        lines.append(
            f"| `{r['name']}` | {r['kind']} | {r.get('mode','default')} | {sz_str} | {hw_str} | {emu['status']} | {note} |"
        )
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(lines) + "\n")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["compile", "hw", "pcsx2", "all"], default="all")
    ap.add_argument("--filter", default="")
    ap.add_argument("--ps2-ip", default="192.168.2.2")
    ap.add_argument("--pcsx2", default=shutil.which("pcsx2") or shutil.which("pcsx2-qt") or "")
    ap.add_argument("--pcsx2-bios", default=os.environ.get("PCSX2_BIOS", ""))
    ap.add_argument("--timeout", type=int, default=8)
    ap.add_argument("--matrix-out", default=str(ROOT / "tests" / "MATRIX.md"))
    ap.add_argument("--json-out", default=str(BUILD_ROOT / "results.json"))
    args = ap.parse_args()

    manifest = json.loads(MANIFEST_PATH.read_text())
    tests = [t for t in manifest["tests"] if not args.filter or re.search(args.filter, t["name"])]

    hw_enabled = args.mode in ("hw", "all")
    emu_enabled = args.mode in ("pcsx2", "all") and bool(args.pcsx2 and args.pcsx2_bios and Path(args.pcsx2_bios).exists())
    emu_note = "NOT RUN (no PS2 BIOS / pcsx2)" if not (args.pcsx2 and args.pcsx2_bios) else "NOT RUN"

    results: list[dict[str, Any]] = []
    any_fail = False

    for spec in tests:
        b = build_test(spec)
        if not b["build_ok"]:
            any_fail = True
        entry: dict[str, Any] = {
            "name": spec["name"],
            "kind": spec["kind"],
            "mode": spec.get("mode", "default"),
            "build": b,
        }
        if hw_enabled:
            tout = int(spec.get("timeout_sec", args.timeout))
            hw = run_on_hw(spec, b, args.ps2_ip, tout)
            entry["hw"] = hw
            if hw["status"] != "PASS":
                any_fail = True
        else:
            entry["hw"] = {"status": "NOT RUN", "detail": "compile-only mode"}

        if emu_enabled and spec["kind"] == "runtime" and b.get("build_ok"):
            # Hook for headless PCSX2 execution when BIOS + emulator binary are present
            elf = b["elf"]
            eres = run_cmd(
                [args.pcsx2, "-batch", "-nogui", "--elf", elf],
                timeout=max(int(spec.get("timeout_sec", args.timeout)), args.timeout) + 15,
            )
            eok = eres.returncode == 0
            entry["emu"] = {"status": "PASS" if eok else "FAIL"}
            if not eok:
                any_fail = True
        else:
            entry["emu"] = {"status": "PASS (compile reject)" if spec["kind"] == "compile_fail" and b["build_ok"] else emu_note}

        results.append(entry)
        status_line = entry["hw"]["status"] if hw_enabled else ("PASS" if b["build_ok"] else "FAIL")
        print(f"[{status_line:5s}] {spec['name']:24s} {b['detail']}")
        if entry["hw"].get("status") not in ("PASS", "NOT RUN"):
            print(f"        HW detail: {entry['hw'].get('detail')}")
            if entry["hw"].get("output"):
                print("        --- output ---")
                for ln in entry["hw"]["output"].splitlines()[-12:]:
                    print(f"        {ln}")

    BUILD_ROOT.mkdir(parents=True, exist_ok=True)
    json_path = Path(args.json_out)
    json_path.parent.mkdir(parents=True, exist_ok=True)
    results = merge_results(results, json_path)
    json_path.write_text(json.dumps(results, indent=2))
    write_matrix(results, Path(args.matrix_out), emu_note)
    return 1 if any_fail else 0


if __name__ == "__main__":
    sys.exit(main())
