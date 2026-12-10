#!/usr/bin/env python3
"""Unified benchmark data for the PS2 docs.

`benchmarks/results.json` is the single source of truth; the Markdown
tables in BENCHMARKS.md are generated from it between marker comments:

    <!-- BEGIN GENERATED: <suite> -->
    <!-- END GENERATED: <suite> -->

Usage:
  benchmark-data.py capture LOG [--suite S] [--variant V] [--date D]
  benchmark-data.py render [--results FILE] [--doc FILE]
  benchmark-data.py show

`capture` parses console output (ps2blas lines, "BENCH ..." lines and
"PIPE ..." lines) and merges them into the data file; `render` rewrites
the generated blocks.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import date as _date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RESULTS = ROOT / "benchmarks" / "results.json"
DOC = ROOT / "BENCHMARKS.md"

SUITES = ("ee-bench", "ps2blas", "vu1-code", "vu-pipeline")


def load(path: Path) -> dict:
    return json.loads(path.read_text())


def save(data: dict, path: Path) -> None:
    path.write_text(json.dumps(data, indent=2) + "\n")


METRICS = ("ns_per_elem", "mflops", "ms", "us")


def merge(data: dict, entry: dict) -> None:
    """Merge an entry; metric values are kept as samples so repeated runs
    can be summarized (avg/std/best/worst)."""
    key = (entry["suite"], entry["kernel"], entry["variant"])
    old = None
    for e in data["entries"]:
        if (e["suite"], e["kernel"], e["variant"]) == key:
            old = e
            break
    if old is None:
        old = {"suite": entry["suite"], "kernel": entry["kernel"],
               "variant": entry["variant"], "samples": {}}
        data["entries"].append(old)
    for k, v in entry.items():
        if k in ("suite", "kernel", "variant"):
            continue
        if k in METRICS:
            old.setdefault("samples", {}).setdefault(k, []).append(v)
            old[k] = v
        else:
            old[k] = v


def stats(values: list[float]) -> tuple[float, float, float, float]:
    n = len(values)
    mean = sum(values) / n
    var = sum((v - mean) ** 2 for v in values) / n
    return mean, var ** 0.5, min(values), max(values)


def samples(e: dict, metric: str) -> list[float]:
    s = e.get("samples", {}).get(metric)
    if s:
        return s
    return [e[metric]] if metric in e else []


def cell(e: dict, metric: str, unit: str = "") -> str:
    vals = samples(e, metric)
    if not vals:
        return "—"
    if len(vals) == 1:
        return f"{fmt(vals[0])}{unit}"
    mean, sd, lo, hi = stats(vals)
    return f"{fmt(mean)} ±{fmt(sd)}{unit} ({fmt(lo)}/{fmt(hi)})"


def capture(data: dict, log: str, suite: str | None, variant: str | None,
            day: str) -> int:
    n = 0
    cur_variant = variant
    for line in log.splitlines():
        line = line.strip()
        # Track which benchmark ELF is running when no variant is given.
        if variant is None:
            if re.search(r"bench_scalar\.elf", line):
                cur_variant = "EE scalar"
            elif re.search(r"bench_vu\.elf", line):
                cur_variant = "VU (plugin)"
            elif re.search(r"bench_be\.elf", line):
                cur_variant = "VU0 (`-mvu0`)"
        # ps2blas: "saxpy ticks=37554688 ns/elem=60.721" / "sgemv ticks=... mflops=40.76"
        m = re.match(r"^([a-z]+)\s+ticks=\d+\s+(ns/elem|mflops)=([0-9.]+)$", line)
        if m and (suite in (None, "ps2blas")):
            kernel, metric, value = m.group(1), m.group(2), float(m.group(3))
            entry = {"suite": "ps2blas", "kernel": kernel,
                     "variant": cur_variant or "unknown", "date": day}
            entry["ns_per_elem" if metric == "ns/elem" else "mflops"] = value
            merge(data, entry)
            n += 1
            continue
        # vu-elf microcode: "BENCH gcc  ms=      19.871 MFLOPS=      5.15"
        m = re.match(r"^BENCH\s+(\S+)\s+ms=\s*([0-9.]+)\s+MFLOPS=\s*([0-9.]+)$", line)
        if m and suite in (None, "vu1-code"):
            names = {"gcc": "GCC-generated (vu-elf)", "hand": "Hand-written VU1 kernel"}
            merge(data, {"suite": "vu1-code",
                         "kernel": variant or "addk, 256 qwords x 100",
                         "variant": names.get(m.group(1), m.group(1)),
                         "ms": float(m.group(2)), "mflops": float(m.group(3)),
                         "date": day})
            n += 1
            continue
        # pipeline: "PIPE ee   us=      56.373" / "PIPE overlap=  1.00"
        m = re.match(r"^PIPE\s+(\S+)\s+us=\s*([0-9.]+)$", line)
        if m and suite in (None, "vu-pipeline"):
            names = {"ee": "VU0 only", "vu1": "VU1 only", "seq": "Sequential",
                     "both": "Pipelined"}
            merge(data, {"suite": "vu-pipeline",
                         "kernel": variant or "VU0 saxpy + VU1 add",
                         "variant": names.get(m.group(1), m.group(1)),
                         "us": float(m.group(2)), "date": day})
            n += 1
            continue
        m = re.match(r"^PIPE overlap=\s*([0-9.]+)$", line)
        if m and suite in (None, "vu-pipeline"):
            merge(data, {"suite": "vu-pipeline",
                         "kernel": variant or "VU0 saxpy + VU1 add",
                         "variant": "Pipelined", "overlap": float(m.group(1)),
                         "date": day})
            n += 1
    return n


def fmt(v: float) -> str:
    return f"{v:g}"


def render_ee_bench(entries: list[dict]) -> str:
    out = ["| Kernel | Variant | Best EE Cycles | Ratio vs C (`libps2math` binary) | Ratio vs Newlib C (`bench_naive`) | Max Error vs Ref |",
           "|--------|---------|---------------:|---------------------------------:|----------------------------------:|-----------------:|"]
    for e in entries:
        cyc = e["cycles"]
        c1 = e.get("c_ps2math")
        c2 = e.get("c_naive")
        baseline = e["variant"].startswith("C ")
        r1 = "1.00x" if baseline else (f"{cyc / c1:.2f}x" if c1 else "—")
        r2 = "1.00x" if baseline else (f"{cyc / c2:.2f}x" if c2 else "—")
        out.append(f"| `{e['kernel']}` | {e['variant']} | {cyc:,} | {r1} | {r2} | {e.get('error') or '—'} |")
    return "\n".join(out)


def render_ps2blas(entries: list[dict]) -> str:
    kernels = []
    for e in entries:
        if e["kernel"] not in kernels:
            kernels.append(e["kernel"])
    variants = []
    for e in entries:
        if e["variant"] not in variants:
            variants.append(e["variant"])
    out = ["| Kernel | " + " | ".join(variants) + " |",
           "|--------|" + "|".join("-------:" for _ in variants) + "|"]
    for k in kernels:
        cells = []
        for v in variants:
            e = next((x for x in entries if x["kernel"] == k and x["variant"] == v), None)
            if e is None:
                cells.append("—")
            elif samples(e, "ns_per_elem"):
                cells.append(cell(e, "ns_per_elem", " ns/elem"))
            else:
                cells.append(cell(e, "mflops", " MFLOPS"))
        out.append(f"| `{k}` | " + " | ".join(cells) + " |")
    return "\n".join(out)


def render_vu1_code(entries: list[dict]) -> str:
    out = ["| Kernel | Variant | Time (100 runs) | MFLOPS |",
           "|--------|---------|----------------:|-------:|"]
    for e in entries:
        out.append(f"| {e['kernel']} | {e['variant']} | {cell(e, 'ms', ' ms')} | {cell(e, 'mflops')} |")
    return "\n".join(out)


def render_vu_pipeline(entries: list[dict]) -> str:
    out = ["| Stage | Time per iteration |", "|-------|-------------------:|"]
    for e in entries:
        extra = f" (overlap {e['overlap']:.2f})" if "overlap" in e else ""
        out.append(f"| {e['variant']} | {cell(e, 'us', ' us')}{extra} |")
    return "\n".join(out)


RENDERERS = {
    "ee-bench": render_ee_bench,
    "ps2blas": render_ps2blas,
    "vu1-code": render_vu1_code,
    "vu-pipeline": render_vu_pipeline,
}


def render(data: dict, doc: Path) -> None:
    text = doc.read_text()
    for suite in SUITES:
        entries = [e for e in data["entries"] if e["suite"] == suite]
        if not entries:
            continue
        table = RENDERERS[suite](entries)
        begin = f"<!-- BEGIN GENERATED: {suite} -->"
        end = f"<!-- END GENERATED: {suite} -->"
        block = f"{begin}\n{table}\n{end}"
        if begin in text and end in text:
            pre = text[:text.index(begin)]
            post = text[text.index(end) + len(end):]
            text = pre + block + post
        else:
            text = text.rstrip("\n") + "\n\n" + block + "\n"
    doc.write_text(text)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("capture")
    c.add_argument("log")
    c.add_argument("--suite", choices=SUITES)
    c.add_argument("--variant")
    c.add_argument("--date", default=str(_date.today()))
    c.add_argument("--results", default=str(RESULTS))
    r = sub.add_parser("render")
    r.add_argument("--results", default=str(RESULTS))
    r.add_argument("--doc", default=str(DOC))
    sub.add_parser("show")
    args = ap.parse_args()

    if args.cmd == "show":
        data = load(Path(args.results if hasattr(args, "results") else RESULTS))
        for e in data["entries"]:
            print(json.dumps(e))
        return 0

    data = load(Path(args.results))
    if args.cmd == "capture":
        n = capture(data, Path(args.log).read_text(), args.suite, args.variant,
                    args.date)
        save(data, Path(args.results))
        print(f"captured {n} entries into {args.results}")
    else:
        render(data, Path(args.doc))
        print(f"rendered {args.doc} from {args.results}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
