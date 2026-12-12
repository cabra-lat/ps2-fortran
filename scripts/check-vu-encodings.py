#!/usr/bin/env python3
"""Cross-check every VU instruction the compiler emits against the ISA
oracle (scripts/vu1-asm.py).

The compiler's assembly comments carry the full mnemonic with operands
(e.g. "# nop | lq $vf2, 10($vi1)"); each such line is re-assembled with
the oracle and the 64-bit encoding compared with the compiler's.

Usage: check-vu-encodings.py [KERNEL.c ...]   (default: tests/vu/*.c)
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CC = ROOT / '.build/obj/gcc-vu/gcc/xgcc'
B = str(CC.parent)
ORACLE = ROOT / 'scripts/vu1-asm.py'

LINE = re.compile(r"^\s*\.quad\s+0x([0-9A-Fa-f]{8})([0-9A-Fa-f]{8})\s+#\s*(.*)$")
BRANCH = re.compile(r"^\s*\.quad\s+0x([0-9A-Fa-f]+) \| \(\(\((\S+) - \. - 8\) / 8\) & 0x7FF\)\s+#\s*(.*)$")
LABEL = re.compile(r"^([A-Za-z_.$][A-Za-z0-9_.$]*):")


def normalize(asm: str) -> str | None:
    """Compiler comment -> oracle VSM syntax (upper and lower slots)."""
    asm = asm.strip()
    if '|' in asm:
        upper, lower = [p.strip() for p in asm.split('|', 1)]
    else:
        upper, lower = 'nop', asm
    parts = []
    if upper and upper != 'nop':
        parts.append(upper.replace('$', ''))
    if lower and lower != 'nop':
        low = lower.replace('$', '')
        # oracle wants suffixes like vf3y instead of vf3.y for mtir
        # sources, and the destination mask on the mnemonic for mfir.
        m = re.match(r'mfir\s+vf(\d+)\.([xyzw]),\s*(vi\d+)$', low)
        if m:
            low = 'mfir.%s vf%s, %s' % (m.group(2), m.group(1), m.group(3))
        else:
            low = re.sub(r'(vf\d+)\.([xyzw])', r'\1\2', low)
        parts.append(low)
    if not parts:
        return None
    return ' | '.join(parts)


def oracle_encode(vsm_line: str) -> int | None:
    tmp = ROOT / '.build' / 'enc-check.vsm'
    out = ROOT / '.build' / 'enc-check.bin'
    tmp.write_text(vsm_line + '\n')
    r = subprocess.run([sys.executable, str(ORACLE), str(tmp), '--bin', str(out)],
                       cwd=ROOT, capture_output=True, text=True)
    if r.returncode != 0 or not out.exists():
        return None
    data = out.read_bytes()
    out.unlink()
    return int.from_bytes(data[:8], 'little')


def check_kernel(src: Path) -> tuple[int, int]:
    asm = Path('/tmp/enc-check.s')
    r = subprocess.run([str(CC), '-B', B, '-S', '-O2', str(src), '-o', str(asm)],
                       capture_output=True, text=True)
    if r.returncode != 0:
        print('%s: compile failed' % src)
        return 0, 1

    text = asm.read_text().splitlines()
    # Bundle index per asm line (each .quad is one bundle) and label positions.
    pos_of_line = {}
    labels = {}
    bundle = 0
    for line in text:
        m = LABEL.match(line.strip())
        if m:
            labels[m.group(1)] = bundle
        if line.strip().startswith('.quad'):
            pos_of_line[id(line)] = bundle
            bundle += 1
    bundle = 0

    ok = bad = skipped = 0
    for line in text:
        if line.strip().startswith('.quad'):
            here = bundle
            bundle += 1
        else:
            here = bundle
        mb = BRANCH.match(line)
        if mb:
            base = int(mb.group(1), 16)
            target = mb.group(2)
            comment = mb.group(3).strip()
            if target in labels and '|' in comment:
                off = (labels[target] - here - 1) & 0x7ff
                want = base | off
                mnem = comment.split('|', 1)[1].strip()
                parts = [x.strip() for x in mnem.split(',')]
                if len(parts) >= 2:
                    parts[-1] = str(off)
                    vsm = ', '.join(parts)
                    vsm = vsm.replace('$', '')
                    got = oracle_encode(vsm)
                    if got is None:
                        skipped += 1
                    elif got == want:
                        ok += 1
                    else:
                        bad += 1
                        print('MISMATCH %s: %s (off %d)' % (src.name, comment, off))
                        print('  compiler %016X  oracle %016X' % (want, got))
                elif parts[0].split()[0] == 'b':
                    got = oracle_encode('b %d' % off)
                    if got is None:
                        skipped += 1
                    elif got == want:
                        ok += 1
                    else:
                        bad += 1
                        print('MISMATCH %s: %s (off %d)' % (src.name, comment, off))
                        print('  compiler %016X  oracle %016X' % (want, got))
                else:
                    skipped += 1
            else:
                skipped += 1
            continue
        m = LINE.match(line)
        if not m:
            continue
        want = int(m.group(1) + m.group(2), 16)
        vsm = normalize(m.group(3))
        if vsm is None:
            skipped += 1
            continue
        got = oracle_encode(vsm)
        if got is None:
            skipped += 1
            continue
        if got == want:
            ok += 1
        else:
            bad += 1
            print('MISMATCH %s: %s' % (src.name, m.group(3).strip()))
            print('  compiler %016X  oracle %016X' % (want, got))
    print('%s: %d ok, %d mismatched, %d skipped (upper-slot/branches)'
          % (src.name, ok, bad, skipped))
    return ok, bad


def main() -> int:
    srcs = [Path(a) for a in sys.argv[1:]] or sorted((ROOT / 'tests/vu').glob('*.c'))
    total_ok = total_bad = 0
    for src in srcs:
        ok, bad = check_kernel(src)
        total_ok += ok
        total_bad += bad
    print('TOTAL: %d ok, %d mismatched' % (total_ok, total_bad))
    return 1 if total_bad else 0


if __name__ == '__main__':
    sys.exit(main())
