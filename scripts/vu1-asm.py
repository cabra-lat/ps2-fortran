#!/usr/bin/env python3
"""
PS2 VU0/VU1 Dual-Issue Assembler, Hazard Scheduler, and !$vu1 Fortran Kernel Compiler.

Emits exact 64-bit little-endian PS2 VU microcode pairs (upper32 << 32 | lower32)
as Fortran `integer(int64)` parameter arrays, C headers, `.vsm` assembly, or raw binaries.
"""

from __future__ import annotations

import argparse
import os
import re
import struct
import sys
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Tuple


# ---------------------------------------------------------------------------
# Bitfield helpers & register/mask parsers
# ---------------------------------------------------------------------------

DEST_BITS = {"x": 8, "y": 4, "z": 2, "w": 1}
BC_INDEX = {"x": 0, "y": 1, "z": 2, "w": 3}

FLAG_BITS = {
    "I": 1 << 31,
    "E": 1 << 30,
    "M": 1 << 29,
    "D": 1 << 28,
    "T": 1 << 27,
}


def parse_dest(mask_str: str) -> int:
    if not mask_str:
        return 0xF
    val = 0
    for ch in mask_str.lower():
        if ch not in DEST_BITS:
            raise ValueError(f"Invalid destination mask '.{mask_str}'")
        val |= DEST_BITS[ch]
    return val


def parse_vf(tok: str) -> Tuple[int, Optional[str]]:
    """Parse VF register with optional field suffix, e.g. 'VF07', '$vf7', 'VF07x', 'VF07[x]', 'VF07xyz'."""
    s = tok.strip().lower()
    if s.startswith("$"):
        s = s[1:]
    m = re.fullmatch(r"vf0*(\d+)(?:\[([xyzw]+)\]|([xyzw]+))?", s)
    if not m:
        raise ValueError(f"Expected VF register, got '{tok}'")
    reg = int(m.group(1))
    if not (0 <= reg <= 31):
        raise ValueError(f"VF register out of range (0..31): '{tok}'")
    suf = m.group(2) or m.group(3)
    return reg, suf


def parse_vi(tok: str) -> int:
    s = tok.strip().lower()
    if s.startswith("$"):
        s = s[1:]
    m = re.fullmatch(r"vi0*(\d+)", s)
    if not m:
        raise ValueError(f"Expected VI register, got '{tok}'")
    reg = int(m.group(1))
    if not (0 <= reg <= 15):
        raise ValueError(f"VI register out of range (0..15): '{tok}'")
    return reg


def parse_int(tok: str) -> int:
    s = tok.strip()
    if s.lower().startswith("0x") or s.lower().startswith("-0x"):
        return int(s, 16)
    if s.lower().startswith("0b"):
        return int(s, 2)
    return int(s, 0)


def parse_float_bits(tok: str) -> int:
    s = tok.strip()
    if s.lower().startswith("0x"):
        val = int(s, 16)
        if not (0 <= val <= 0xFFFFFFFF):
            raise ValueError(f"LOI hex immediate out of 32-bit range: '{tok}'")
        return val
    fval = float(s)
    return struct.unpack("<I", struct.pack("<f", fval))[0]


def parse_mem_operand(tok: str) -> Tuple[int, int]:
    """Parse imm(viN) or (viN)."""
    m = re.fullmatch(r"^\s*([+-]?(?:0x[0-9a-fA-F]+|\d+))?\s*\(\s*([^)]+)\s*\)\s*$", tok)
    if not m:
        raise ValueError(f"Expected memory operand imm(viN), got '{tok}'")
    imm = parse_int(m.group(1)) if m.group(1) else 0
    vi = parse_vi(m.group(2))
    return imm, vi


def parse_mem_inc_dec(tok: str, mode: str) -> int:
    """Parse (viN++) or (--viN)."""
    s = tok.strip()
    if mode == "inc":
        m = re.fullmatch(r"\(\s*([^+\s)]+)\s*\+\+\s*\)", s)
        if not m:
            raise ValueError(f"Expected '(viN++)', got '{tok}'")
        return parse_vi(m.group(1))
    elif mode == "dec":
        m = re.fullmatch(r"\(\s*--\s*([^\s)]+)\s*\)", s)
        if not m:
            raise ValueError(f"Expected '(--viN)', got '{tok}'")
        return parse_vi(m.group(1))
    else:
        m = re.fullmatch(r"\(\s*([^\s)]+)\s*\)", s)
        if not m:
            raise ValueError(f"Expected '(viN)', got '{tok}'")
        return parse_vi(m.group(1))


def split_operands(op_str: str) -> List[str]:
    if not op_str.strip():
        return []
    return [x.strip() for x in op_str.split(",") if x.strip()]


def encode_imm11(val: int, context: str) -> int:
    if not (-1024 <= val <= 1023):
        raise ValueError(f"Signed 11-bit immediate out of range ({val}) in {context}")
    return val & 0x7FF


def encode_imm5(val: int, context: str) -> int:
    if not (-16 <= val <= 15):
        raise ValueError(f"Signed 5-bit immediate out of range ({val}) in {context}")
    return val & 0x1F


def encode_imm15(val: int, context: str) -> int:
    if not (0 <= val <= 0x7FFF):
        raise ValueError(f"Unsigned 15-bit immediate out of range ({val}) in {context}")
    return val


# ---------------------------------------------------------------------------
# Upper instruction encoding
# ---------------------------------------------------------------------------

UPPER_SIMPLE_OPS = {
    "add": 0x28,
    "madd": 0x29,
    "mul": 0x2A,
    "max": 0x2B,
    "sub": 0x2C,
    "msub": 0x2D,
    "opmsub": 0x2E,
    "mini": 0x2F,
    "addq": 0x20,
    "maddq": 0x21,
    "addi": 0x22,
    "maddi": 0x23,
    "subq": 0x24,
    "msubq": 0x25,
    "subi": 0x26,
    "msubi": 0x27,
    "mulq": 0x1C,
    "maxi": 0x1D,
    "muli": 0x1E,
    "minii": 0x1F,
}

UPPER_QI_OPS = {
    "addq", "maddq", "addi", "maddi",
    "subq", "msubq", "subi", "msubi",
    "mulq", "maxi", "muli", "minii",
}

UPPER_BC_BASE = {
    "add": 0x00,
    "sub": 0x04,
    "madd": 0x08,
    "msub": 0x0C,
    "max": 0x10,
    "mini": 0x14,
    "mul": 0x18,
}

# Special upper table: op in 0x3C..0x3F, sub-op in fd (bits 10..6)
UPPER_SPECIAL_UNARY = {
    "itof0": (0x04, 0x3C),
    "itof4": (0x04, 0x3D),
    "itof12": (0x04, 0x3E),
    "itof15": (0x04, 0x3F),
    "ftoi0": (0x05, 0x3C),
    "ftoi4": (0x05, 0x3D),
    "ftoi12": (0x05, 0x3E),
    "ftoi15": (0x05, 0x3F),
    "abs": (0x07, 0x3D),
}

UPPER_ACC_BC_FD = {
    "adda": 0x00,
    "suba": 0x01,
    "madda": 0x02,
    "msuba": 0x03,
    "mula": 0x06,
}

UPPER_ACC_QI = {
    "mulaq": (0x07, 0x3C),
    "mulai": (0x07, 0x3E),
    "addaq": (0x08, 0x3C),
    "maddaq": (0x08, 0x3D),
    "addai": (0x08, 0x3E),
    "maddai": (0x08, 0x3F),
    "subaq": (0x09, 0x3C),
    "msubaq": (0x09, 0x3D),
    "subai": (0x09, 0x3E),
    "msubai": (0x09, 0x3F),
}

UPPER_ACC_FULL = {
    "adda": (0x0A, 0x3C),
    "madda": (0x0A, 0x3D),
    "mula": (0x0A, 0x3E),
    "suba": (0x0B, 0x3C),
    "msuba": (0x0B, 0x3D),
    "opmula": (0x0B, 0x3E),
}

UPPER_MNEMONICS = (
    set(UPPER_SIMPLE_OPS.keys())
    | {f"{k}{bc}" for k in UPPER_BC_BASE for bc in "xyzw"}
    | set(UPPER_SPECIAL_UNARY.keys())
    | {f"{k}{bc}" for k in UPPER_ACC_BC_FD for bc in "xyzw"}
    | set(UPPER_ACC_QI.keys())
    | set(UPPER_ACC_FULL.keys())
    | {"clipw", "clip", "nop"}
)

LOWER_MNEMONICS = {
    "nop", "lq", "sq", "lqi", "sqi", "lqd", "sqd",
    "ilw", "isw", "ilwr", "iswr",
    "iadd", "isub", "iaddi", "iaddiu", "isubiu", "iand", "ior",
    "ibeq", "ibne", "ibltz", "ibgtz", "iblez", "ibgez",
    "b", "bal", "jr", "jalr",
    "xtop", "xitop", "xgkick",
    "div", "sqrt", "rsqrt", "waitq", "waitp",
    "fceq", "fcset", "fcand", "fcor", "fcget",
    "fseq", "fsset", "fsand", "fsor",
    "fmeq", "fmand", "fmor",
    "move", "mr32", "mtir", "mfir",
    "rinit", "rget", "rnext", "rxor",
    "eleng", "erleng", "esadd", "ersadd", "ercpr", "esqrt", "ersqrt",
    "esin", "eatan", "eatanxy", "eatanxz", "esum", "eexp", "mfp",
    "loi",
}


def split_mnemonic(token: str) -> Tuple[str, Optional[str], int]:
    """Parse mnemonic with optional flags [I][E][M][D][T] and optional .dest mask."""
    s = token.strip()
    flags = 0

    def extract_flags(text: str) -> str:
        nonlocal flags
        while True:
            m = re.search(r"\[([iemdtIEMDT]+)\]", text)
            if not m:
                break
            for ch in m.group(1).upper():
                if ch not in FLAG_BITS:
                    raise ValueError(f"Unknown VU upper flag '[{ch}]' in '{token}'")
                flags |= FLAG_BITS[ch]
            text = text[:m.start()] + text[m.end():]
        return text

    s = extract_flags(s)
    if "." in s:
        base, mask = s.split(".", 1)
    else:
        base, mask = s, None
    return base.lower(), mask.lower() if mask else None, flags


def encode_upper(mnemonic_tok: str, ops: List[str], force_i_bit: bool = False) -> int:
    base, mask_str, flags = split_mnemonic(mnemonic_tok)
    if force_i_bit:
        flags |= FLAG_BITS["I"]

    if base == "nop":
        if ops:
            raise ValueError(f"Upper NOP takes no operands, got {ops}")
        return flags | (0x0B << 6) | 0x3F

    # CLIPw.xyz fs, ft
    if base in ("clipw", "clip"):
        if len(ops) != 2:
            raise ValueError(f"{mnemonic_tok} requires 2 operands (fs, ft)")
        dest = parse_dest(mask_str) if mask_str else 0xE
        if dest != 0xE:
            raise ValueError(f"CLIPw dest must be .xyz (0xE), got .{mask_str}")
        fs, _ = parse_vf(ops[0])
        ft, _ = parse_vf(ops[1])
        return flags | (dest << 21) | (ft << 16) | (fs << 11) | (0x07 << 6) | 0x3F

    # Unary special: ABS, FTOI*, ITOF* (ft, fs)
    if base in UPPER_SPECIAL_UNARY:
        if len(ops) != 2:
            raise ValueError(f"{mnemonic_tok} requires 2 operands (ft, fs)")
        dest = parse_dest(mask_str)
        ft, _ = parse_vf(ops[0])
        fs, _ = parse_vf(ops[1])
        fd_ext, op = UPPER_SPECIAL_UNARY[base]
        return flags | (dest << 21) | (ft << 16) | (fs << 11) | (fd_ext << 6) | op

    # OPMULA.xyz ACC, fs, ft (or OPMULA.xyz fs, ft)
    if base == "opmula":
        if len(ops) == 3 and ops[0].strip().lower().lstrip("$") == "acc":
            fs_tok, ft_tok = ops[1], ops[2]
        elif len(ops) == 2:
            fs_tok, ft_tok = ops[0], ops[1]
        else:
            raise ValueError(f"OPMULA requires (ACC, fs, ft), got {ops}")
        dest = parse_dest(mask_str) if mask_str else 0xE
        if dest != 0xE:
            raise ValueError(f"OPMULA dest must be .xyz (0xE), got .{mask_str}")
        fs, _ = parse_vf(fs_tok)
        ft, _ = parse_vf(ft_tok)
        fd_ext, op = UPPER_ACC_FULL["opmula"]
        return flags | (dest << 21) | (ft << 16) | (fs << 11) | (fd_ext << 6) | op

    # OPMSUB.xyz fd, fs, ft
    if base == "opmsub":
        if len(ops) != 3:
            raise ValueError(f"OPMSUB requires 3 operands (fd, fs, ft)")
        dest = parse_dest(mask_str) if mask_str else 0xE
        if dest != 0xE:
            raise ValueError(f"OPMSUB dest must be .xyz (0xE), got .{mask_str}")
        fd, _ = parse_vf(ops[0])
        fs, _ = parse_vf(ops[1])
        ft, _ = parse_vf(ops[2])
        return flags | (dest << 21) | (ft << 16) | (fs << 11) | (fd << 6) | 0x2E

    # ACC instructions: ADDA/SUBA/MULA/MADDA/MSUBA (with optional ACC first arg)
    acc_stem = base
    acc_bc: Optional[str] = None
    if len(base) >= 5 and base[:-1] in UPPER_ACC_BC_FD and base[-1] in "xyzw":
        acc_stem = base[:-1]
        acc_bc = base[-1]
    elif base in UPPER_ACC_BC_FD or base in UPPER_ACC_QI or base in UPPER_ACC_FULL:
        pass
    else:
        acc_stem = ""

    if acc_stem:
        # Check operands (accept ACC, fs, ft OR fs, ft)
        if ops and ops[0].strip().lower().lstrip("$") == "acc":
            rem = ops[1:]
        else:
            rem = ops
        if len(rem) != 2:
            raise ValueError(f"{mnemonic_tok} requires (ACC, fs, ft_or_Q_I), got {ops}")
        dest = parse_dest(mask_str)
        fs, _ = parse_vf(rem[0])
        op2 = rem[1].strip().lower().lstrip("$")

        if base in UPPER_ACC_QI:
            fd_ext, op = UPPER_ACC_QI[base]
            return flags | (dest << 21) | (0 << 16) | (fs << 11) | (fd_ext << 6) | op

        if acc_bc is not None:
            ft, ft_suf = parse_vf(rem[1])
            if ft_suf and ft_suf != acc_bc:
                raise ValueError(f"Broadcast mismatch between {base} and {rem[1]}")
            fd_ext = UPPER_ACC_BC_FD[acc_stem]
            op = 0x3C + BC_INDEX[acc_bc]
            return flags | (dest << 21) | (ft << 16) | (fs << 11) | (fd_ext << 6) | op

        # Maybe broadcast specified via suffix on 2nd operand, e.g. MULA ACC, VF01, VF02x
        if op2 == "q" and f"{base}q" in UPPER_ACC_QI:
            fd_ext, op = UPPER_ACC_QI[f"{base}q"]
            return flags | (dest << 21) | (0 << 16) | (fs << 11) | (fd_ext << 6) | op
        if op2 == "i" and f"{base}i" in UPPER_ACC_QI:
            fd_ext, op = UPPER_ACC_QI[f"{base}i"]
            return flags | (dest << 21) | (0 << 16) | (fs << 11) | (fd_ext << 6) | op

        ft, ft_suf = parse_vf(rem[1])
        if ft_suf and len(ft_suf) == 1 and ft_suf in BC_INDEX and base in UPPER_ACC_BC_FD:
            fd_ext = UPPER_ACC_BC_FD[base]
            op = 0x3C + BC_INDEX[ft_suf]
            return flags | (dest << 21) | (ft << 16) | (fs << 11) | (fd_ext << 6) | op

        if base in UPPER_ACC_FULL:
            fd_ext, op = UPPER_ACC_FULL[base]
            # Note: in Sony manual, ADDA/SUBA have fs (bits 15..11) and ft (bits 20..16)
            return flags | (dest << 21) | (ft << 16) | (fs << 11) | (fd_ext << 6) | op

    # Standard 3-operand instructions: ADD, SUB, MUL, MADD, MSUB, MAX, MINI + bc/q/i
    dest = parse_dest(mask_str)
    if base in UPPER_SIMPLE_OPS:
        op = UPPER_SIMPLE_OPS[base]
        if base in UPPER_QI_OPS:
            # Could be written with 3 args (fd, fs, Q/I) or 2 args (fd, fs)
            if len(ops) == 3:
                exp = "q" if base.endswith("q") else "i"
                if ops[2].strip().lower().lstrip("$") != exp:
                    raise ValueError(f"{mnemonic_tok} 3rd operand must be {exp.upper()}, got {ops[2]}")
            elif len(ops) != 2:
                raise ValueError(f"{mnemonic_tok} requires 2 or 3 operands, got {ops}")
            fd, _ = parse_vf(ops[0])
            fs, _ = parse_vf(ops[1])
            return flags | (dest << 21) | (0 << 16) | (fs << 11) | (fd << 6) | op
        else:
            if len(ops) != 3:
                raise ValueError(f"{mnemonic_tok} requires 3 operands, got {ops}")
            fd, _ = parse_vf(ops[0])
            fs, _ = parse_vf(ops[1])
            op3 = ops[2].strip().lower().lstrip("$")
            if op3 == "q" and f"{base}q" in UPPER_SIMPLE_OPS:
                op = UPPER_SIMPLE_OPS[f"{base}q"]
                return flags | (dest << 21) | (0 << 16) | (fs << 11) | (fd << 6) | op
            if op3 == "i" and f"{base}i" in UPPER_SIMPLE_OPS:
                op = UPPER_SIMPLE_OPS[f"{base}i"]
                return flags | (dest << 21) | (0 << 16) | (fs << 11) | (fd << 6) | op
            ft, ft_suf = parse_vf(ops[2])
            if ft_suf and len(ft_suf) == 1 and ft_suf in BC_INDEX and base in UPPER_BC_BASE:
                op = UPPER_BC_BASE[base] + BC_INDEX[ft_suf]
            return flags | (dest << 21) | (ft << 16) | (fs << 11) | (fd << 6) | op

    # Explicit broadcast suffix on mnemonic: addx, suby, mulz, maddw, etc.
    if len(base) >= 4 and base[:-1] in UPPER_BC_BASE and base[-1] in "xyzw":
        if len(ops) != 3:
            raise ValueError(f"{mnemonic_tok} requires 3 operands, got {ops}")
        bc_char = base[-1]
        fd, _ = parse_vf(ops[0])
        fs, _ = parse_vf(ops[1])
        ft, ft_suf = parse_vf(ops[2])
        if ft_suf and ft_suf != bc_char:
            raise ValueError(f"Broadcast mismatch between {base} and {ops[2]}")
        op = UPPER_BC_BASE[base[:-1]] + BC_INDEX[bc_char]
        return flags | (dest << 21) | (ft << 16) | (fs << 11) | (fd << 6) | op

    raise ValueError(f"Unknown or unsupported VU Upper instruction: '{mnemonic_tok}'")


# ---------------------------------------------------------------------------
# Lower instruction encoding
# ---------------------------------------------------------------------------

def encode_lower(
    mnemonic_tok: str,
    ops: List[str],
    cur_idx: int,
    labels: Dict[str, int],
) -> Tuple[int, bool]:
    """Encode VU Lower instruction. Returns (word32, is_loi)."""
    base, mask_str, flags = split_mnemonic(mnemonic_tok)
    if flags != 0:
        raise ValueError(f"Flags only allowed on Upper instruction, got '{mnemonic_tok}'")

    if base == "loi":
        if len(ops) != 1:
            raise ValueError(f"LOI requires 1 float/hex operand, got {ops}")
        return parse_float_bits(ops[0]), True

    if base == "nop":
        if ops:
            raise ValueError(f"Lower NOP takes no operands, got {ops}")
        return 0x8000033C, False

    def resolve_branch_off(tok: str) -> int:
        t = tok.strip()
        if t in labels:
            off = labels[t] - (cur_idx + 1)
        elif t.lower() in labels:
            off = labels[t.lower()] - (cur_idx + 1)
        else:
            off = parse_int(t)
        return encode_imm11(off, f"{mnemonic_tok} {tok}")

    # Load/Store with immediate offset
    if base == "lq":
        if len(ops) != 2:
            raise ValueError(f"LQ requires 2 operands, got {ops}")
        dest = parse_dest(mask_str)
        ft, _ = parse_vf(ops[0])
        imm, is_reg = parse_mem_operand(ops[1])
        imm11 = encode_imm11(imm, mnemonic_tok)
        return (0x00 << 25) | (dest << 21) | (ft << 16) | (is_reg << 11) | imm11, False

    if base == "sq":
        if len(ops) != 2:
            raise ValueError(f"SQ requires 2 operands, got {ops}")
        dest = parse_dest(mask_str)
        fs, _ = parse_vf(ops[0])
        imm, it_reg = parse_mem_operand(ops[1])
        imm11 = encode_imm11(imm, mnemonic_tok)
        return (0x01 << 25) | (dest << 21) | (it_reg << 16) | (fs << 11) | imm11, False

    if base in ("ilw", "isw"):
        if len(ops) != 2:
            raise ValueError(f"{base.upper()} requires 2 operands, got {ops}")
        if not mask_str or len(mask_str) != 1 or mask_str not in DEST_BITS:
            raise ValueError(f"{base.upper()} requires single-field mask (.x/.y/.z/.w), got '{mnemonic_tok}'")
        dest = parse_dest(mask_str)
        it_reg = parse_vi(ops[0])
        imm, is_reg = parse_mem_operand(ops[1])
        imm11 = encode_imm11(imm, mnemonic_tok)
        op7 = 0x04 if base == "ilw" else 0x05
        return (op7 << 25) | (dest << 21) | (it_reg << 16) | (is_reg << 11) | imm11, False

    if base in ("iaddiu", "isubiu"):
        if len(ops) != 3:
            raise ValueError(f"{base.upper()} requires 3 operands (it, is, imm15)")
        it_reg = parse_vi(ops[0])
        is_reg = parse_vi(ops[1])
        imm15 = encode_imm15(parse_int(ops[2]), mnemonic_tok)
        op7 = 0x08 if base == "iaddiu" else 0x09
        return (
            (op7 << 25)
            | (((imm15 >> 11) & 0xF) << 21)
            | (it_reg << 16)
            | (is_reg << 11)
            | (imm15 & 0x7FF),
            False,
        )

    # Clip flags (24-bit imm; optional VI01 dest operand)
    if base in ("fceq", "fcset", "fcand", "fcor"):
        op7 = {"fceq": 0x10, "fcset": 0x11, "fcand": 0x12, "fcor": 0x13}[base]
        if base == "fcset":
            if len(ops) != 1:
                raise ValueError(f"FCSET requires 1 operand (imm24)")
            imm_tok = ops[0]
        else:
            if len(ops) == 2:
                vi = parse_vi(ops[0])
                if vi != 1:
                    raise ValueError(f"{base.upper()} destination must be VI01, got {ops[0]}")
                imm_tok = ops[1]
            elif len(ops) == 1:
                imm_tok = ops[0]
            else:
                raise ValueError(f"{base.upper()} requires (vi01, imm24)")
        imm24 = parse_int(imm_tok) & 0xFFFFFF
        return (op7 << 25) | imm24, False

    if base in ("fseq", "fsset", "fsand", "fsor"):
        op7 = {"fseq": 0x14, "fsset": 0x15, "fsand": 0x16, "fsor": 0x17}[base]
        if base == "fsset":
            if len(ops) != 1:
                raise ValueError("FSSET requires 1 operand (imm12)")
            it_reg = 0
            imm12 = parse_int(ops[0]) & 0xFFF
        else:
            if len(ops) != 2:
                raise ValueError(f"{base.upper()} requires 2 operands (it, imm12)")
            it_reg = parse_vi(ops[0])
            imm12 = parse_int(ops[1]) & 0xFFF
        return (op7 << 25) | (((imm12 >> 11) & 1) << 21) | (it_reg << 16) | (imm12 & 0x7FF), False

    if base in ("fmeq", "fmand", "fmor"):
        if len(ops) != 2:
            raise ValueError(f"{base.upper()} requires 2 operands (it, is)")
        op7 = {"fmeq": 0x18, "fmand": 0x1A, "fmor": 0x1B}[base]
        it_reg = parse_vi(ops[0])
        is_reg = parse_vi(ops[1])
        return (op7 << 25) | (it_reg << 16) | (is_reg << 11), False

    if base == "fcget":
        if len(ops) != 1:
            raise ValueError("FCGET requires 1 operand (it)")
        it_reg = parse_vi(ops[0])
        return (0x1C << 25) | (it_reg << 16), False

    # Branches / Jumps
    if base == "b":
        if len(ops) != 1:
            raise ValueError("B requires 1 operand (target)")
        return (0x20 << 25) | resolve_branch_off(ops[0]), False

    if base == "bal":
        if len(ops) != 2:
            raise ValueError("BAL requires 2 operands (it, target)")
        it_reg = parse_vi(ops[0])
        return (0x21 << 25) | (it_reg << 16) | resolve_branch_off(ops[1]), False

    if base == "jr":
        if len(ops) != 1:
            raise ValueError("JR requires 1 operand (is)")
        is_reg = parse_vi(ops[0])
        return (0x24 << 25) | (is_reg << 11), False

    if base == "jalr":
        if len(ops) != 2:
            raise ValueError("JALR requires 2 operands (it, is)")
        it_reg = parse_vi(ops[0])
        is_reg = parse_vi(ops[1])
        return (0x25 << 25) | (it_reg << 16) | (is_reg << 11), False

    if base in ("ibeq", "ibne"):
        if len(ops) != 3:
            raise ValueError(f"{base.upper()} requires 3 operands (it, is, target)")
        op7 = 0x28 if base == "ibeq" else 0x29
        it_reg = parse_vi(ops[0])
        is_reg = parse_vi(ops[1])
        return (op7 << 25) | (it_reg << 16) | (is_reg << 11) | resolve_branch_off(ops[2]), False

    if base in ("ibltz", "ibgtz", "iblez", "ibgez"):
        if len(ops) != 2:
            raise ValueError(f"{base.upper()} requires 2 operands (is, target)")
        op7 = {"ibltz": 0x2C, "ibgtz": 0x2D, "iblez": 0x2E, "ibgez": 0x2F}[base]
        is_reg = parse_vi(ops[0])
        return (op7 << 25) | (is_reg << 11) | resolve_branch_off(ops[1]), False

    # op7 == 0x40 (bit 31 = 1) group
    hi = 0x80000000

    if base in ("iadd", "isub", "iand", "ior"):
        if len(ops) != 3:
            raise ValueError(f"{base.upper()} requires 3 operands (id, is, it)")
        op = {"iadd": 0x30, "isub": 0x31, "iand": 0x34, "ior": 0x35}[base]
        id_reg = parse_vi(ops[0])
        is_reg = parse_vi(ops[1])
        it_reg = parse_vi(ops[2])
        return hi | (it_reg << 16) | (is_reg << 11) | (id_reg << 6) | op, False

    if base == "iaddi":
        if len(ops) != 3:
            raise ValueError("IADDI requires 3 operands (it, is, imm5)")
        it_reg = parse_vi(ops[0])
        is_reg = parse_vi(ops[1])
        imm5 = encode_imm5(parse_int(ops[2]), mnemonic_tok)
        return hi | (it_reg << 16) | (is_reg << 11) | (imm5 << 6) | 0x32, False

    if base in ("move", "mr32"):
        if len(ops) != 2:
            raise ValueError(f"{base.upper()} requires 2 operands (ft, fs)")
        dest = parse_dest(mask_str)
        ft, _ = parse_vf(ops[0])
        fs, _ = parse_vf(ops[1])
        op = 0x3C if base == "move" else 0x3D
        return hi | (dest << 21) | (ft << 16) | (fs << 11) | (0x0C << 6) | op, False

    if base == "lqi":
        if len(ops) != 2:
            raise ValueError("LQI requires 2 operands (ft, (is++))")
        dest = parse_dest(mask_str)
        ft, _ = parse_vf(ops[0])
        is_reg = parse_mem_inc_dec(ops[1], "inc")
        return hi | (dest << 21) | (ft << 16) | (is_reg << 11) | (0x0D << 6) | 0x3C, False

    if base == "sqi":
        if len(ops) != 2:
            raise ValueError("SQI requires 2 operands (fs, (it++))")
        dest = parse_dest(mask_str)
        fs, _ = parse_vf(ops[0])
        it_reg = parse_mem_inc_dec(ops[1], "inc")
        return hi | (dest << 21) | (it_reg << 16) | (fs << 11) | (0x0D << 6) | 0x3D, False

    if base == "lqd":
        if len(ops) != 2:
            raise ValueError("LQD requires 2 operands (ft, (--is))")
        dest = parse_dest(mask_str)
        ft, _ = parse_vf(ops[0])
        is_reg = parse_mem_inc_dec(ops[1], "dec")
        return hi | (dest << 21) | (ft << 16) | (is_reg << 11) | (0x0D << 6) | 0x3E, False

    if base == "sqd":
        if len(ops) != 2:
            raise ValueError("SQD requires 2 operands (fs, (--it))")
        dest = parse_dest(mask_str)
        fs, _ = parse_vf(ops[0])
        it_reg = parse_mem_inc_dec(ops[1], "dec")
        return hi | (dest << 21) | (it_reg << 16) | (fs << 11) | (0x0D << 6) | 0x3F, False

    if base in ("div", "rsqrt"):
        if len(ops) == 3 and ops[0].strip().lower().lstrip("$") == "q":
            fs_tok, ft_tok = ops[1], ops[2]
        elif len(ops) == 2:
            fs_tok, ft_tok = ops[0], ops[1]
        else:
            raise ValueError(f"{base.upper()} requires (Q, fs[f], ft[f])")
        fs, fs_suf = parse_vf(fs_tok)
        ft, ft_suf = parse_vf(ft_tok)
        fsf = BC_INDEX[fs_suf] if fs_suf in BC_INDEX else 0
        ftf = BC_INDEX[ft_suf] if ft_suf in BC_INDEX else 0
        op = 0x3C if base == "div" else 0x3E
        return hi | (ftf << 23) | (fsf << 21) | (ft << 16) | (fs << 11) | (0x0E << 6) | op, False

    if base == "sqrt":
        if len(ops) == 2 and ops[0].strip().lower().lstrip("$") == "q":
            ft_tok = ops[1]
        elif len(ops) == 1:
            ft_tok = ops[0]
        else:
            raise ValueError("SQRT requires (Q, ft[f])")
        ft, ft_suf = parse_vf(ft_tok)
        ftf = BC_INDEX[ft_suf] if ft_suf in BC_INDEX else 0
        # Bit 21=0 in VU manual (binutils sets bit 21=1 as don't-care)
        return hi | (ftf << 23) | (ft << 16) | (0x0E << 6) | 0x3D, False

    if base == "waitq":
        if ops:
            raise ValueError("WAITQ takes no operands")
        return hi | (0x0E << 6) | 0x3F, False

    if base == "mtir":
        if len(ops) != 2:
            raise ValueError("MTIR requires 2 operands (it, fs[f])")
        it_reg = parse_vi(ops[0])
        fs, fs_suf = parse_vf(ops[1])
        fsf = BC_INDEX[fs_suf] if fs_suf in BC_INDEX else 0
        return hi | (fsf << 21) | (it_reg << 16) | (fs << 11) | (0x0F << 6) | 0x3C, False

    if base == "mfir":
        if len(ops) != 2:
            raise ValueError("MFIR requires 2 operands (ft, is)")
        dest = parse_dest(mask_str)
        ft, _ = parse_vf(ops[0])
        is_reg = parse_vi(ops[1])
        return hi | (dest << 21) | (ft << 16) | (is_reg << 11) | (0x0F << 6) | 0x3D, False

    if base in ("ilwr", "iswr"):
        if len(ops) != 2:
            raise ValueError(f"{base.upper()} requires 2 operands (it, (is))")
        if not mask_str or len(mask_str) != 1 or mask_str not in DEST_BITS:
            raise ValueError(f"{base.upper()} requires single-field mask (.x/.y/.z/.w)")
        dest = parse_dest(mask_str)
        it_reg = parse_vi(ops[0])
        is_reg = parse_mem_inc_dec(ops[1], "plain")
        op = 0x3E if base == "ilwr" else 0x3F
        return hi | (dest << 21) | (it_reg << 16) | (is_reg << 11) | (0x0F << 6) | op, False

    if base in ("rnext", "rget", "rinit", "rxor"):
        if base in ("rnext", "rget"):
            dest = parse_dest(mask_str)
            ft, _ = parse_vf(ops[0])
            op = 0x3C if base == "rnext" else 0x3D
            return hi | (dest << 21) | (ft << 16) | (0x10 << 6) | op, False
        else:
            fs, fs_suf = parse_vf(ops[0])
            fsf = BC_INDEX[fs_suf] if fs_suf in BC_INDEX else 0
            op = 0x3E if base == "rinit" else 0x3F
            return hi | (fsf << 21) | (fs << 11) | (0x10 << 6) | op, False

    if base == "mfp":
        if len(ops) != 2:
            raise ValueError("MFP requires 2 operands (ft, P)")
        dest = parse_dest(mask_str)
        ft, _ = parse_vf(ops[0])
        return hi | (dest << 21) | (ft << 16) | (0x19 << 6) | 0x3C, False

    if base == "xtop":
        if len(ops) != 1:
            raise ValueError("XTOP requires 1 operand (it)")
        it_reg = parse_vi(ops[0])
        return hi | (it_reg << 16) | (0x1A << 6) | 0x3C, False

    if base == "xitop":
        if len(ops) != 1:
            raise ValueError("XITOP requires 1 operand (it)")
        it_reg = parse_vi(ops[0])
        return hi | (it_reg << 16) | (0x1A << 6) | 0x3D, False

    if base == "xgkick":
        if len(ops) != 1:
            raise ValueError("XGKICK requires 1 operand (is)")
        is_reg = parse_vi(ops[0])
        return hi | (is_reg << 11) | (0x1B << 6) | 0x3C, False

    if base == "waitp":
        if ops:
            raise ValueError("WAITP takes no operands")
        return hi | (0x1E << 6) | 0x3F, False

    # EFU (VU1 P-register)
    efu_vec = {
        "esadd": (0x1D, 0x3C),
        "ersadd": (0x1D, 0x3D),
        "eleng": (0x1D, 0x3E),
        "erleng": (0x1D, 0x3F),
        "eatanxy": (0x1E, 0x3C),
        "eatanxz": (0x1E, 0x3D),
        "esum": (0x1E, 0x3E),
    }
    if base in efu_vec:
        src_tok = ops[1] if (len(ops) == 2 and ops[0].strip().lower() == "p") else ops[0]
        fs, _ = parse_vf(src_tok)
        fd_ext, op = efu_vec[base]
        return hi | (fs << 11) | (fd_ext << 6) | op, False

    efu_scalar = {
        "eatan": (0x1C, 0x3C),
        "eexp": (0x1C, 0x3D),
        "ercpr": (0x1F, 0x3C),
        "esqrt": (0x1F, 0x3D),
        "ersqrt": (0x1F, 0x3E),
        "esin": (0x1F, 0x3F),
    }
    if base in efu_scalar:
        src_tok = ops[1] if (len(ops) == 2 and ops[0].strip().lower() == "p") else ops[0]
        fs, fs_suf = parse_vf(src_tok)
        fsf = BC_INDEX[fs_suf] if fs_suf in BC_INDEX else 0
        fd_ext, op = efu_scalar[base]
        return hi | (fsf << 21) | (fs << 11) | (fd_ext << 6) | op, False

    raise ValueError(f"Unknown or unsupported VU Lower instruction: '{mnemonic_tok}'")


# ---------------------------------------------------------------------------
# Parser & Assembler
# ---------------------------------------------------------------------------

@dataclass
class InsnLine:
    upper_mnem: str
    upper_ops: List[str]
    lower_mnem: str
    lower_ops: List[str]
    line_no: int = 0
    raw: str = ""
    labels: List[str] = field(default_factory=list)


def strip_comment(line: str) -> str:
    for marker in (";", "//", "#"):
        idx = line.find(marker)
        if idx != -1:
            line = line[:idx]
    return line.strip()


def is_upper_mnemonic(tok: str) -> bool:
    base, _, flags = split_mnemonic(tok)
    if flags != 0:
        return True
    if base == "nop":
        return False  # ambiguous; resolved by position
    return base in UPPER_MNEMONICS


def is_lower_mnemonic(tok: str) -> bool:
    base, _, flags = split_mnemonic(tok)
    if flags != 0:
        return False
    return base in LOWER_MNEMONICS


def split_insn_tokens(text: str) -> Tuple[str, List[str], str]:
    """Split '<mnemonic> <op1>, <op2>, ...  <rest>' where operands are comma-separated."""
    parts = text.strip().split(None, 1)
    mnem = parts[0]
    if len(parts) == 1:
        return mnem, [], ""
    rest = parts[1].strip()
    base, _, _ = split_mnemonic(mnem)

    # Zero-operand mnemonics
    if base in ("nop", "waitq", "waitp"):
        return mnem, [], rest

    # Single-operand mnemonics (no commas)
    if base in ("b", "jr", "xtop", "xitop", "xgkick", "fcset", "fsset", "fcget", "loi", "rinit", "rxor"):
        m = re.match(r"^([^\s,]+)(?:\s+(.*))?$", rest)
        if m:
            return mnem, [m.group(1)], (m.group(2) or "").strip()

    # Scan comma-separated operands (max 3 for upper, 2..3 for lower)
    # Operands are separated by ',', and whitespace after the last operand (not preceded by ',') starts the next instruction.
    tokens = []
    cur = []
    i = 0
    n = len(rest)
    expect_more = True
    while i < n:
        ch = rest[i]
        if ch == ",":
            tokens.append("".join(cur).strip())
            cur = []
            expect_more = True
            i += 1
            while i < n and rest[i].isspace():
                i += 1
        elif ch.isspace():
            # Check if next non-space char is ',' (part of current operand) or if we already finished the operand
            j = i
            while j < n and rest[j].isspace():
                j += 1
            if j < n and rest[j] == ",":
                i = j
                continue
            # Operand ended; if expect_more is True we just finished one operand!
            tokens.append("".join(cur).strip())
            cur = []
            expect_more = False
            i = j
            if i < n and rest[i] != ",":
                # Next instruction starts here!
                break
        else:
            cur.append(ch)
            i += 1
    if cur:
        tokens.append("".join(cur).strip())
        i = n
    trailing = rest[i:].strip() if i < n else ""
    return mnem, [t for t in tokens if t], trailing


def parse_vsm(source: str) -> Tuple[List[InsnLine], Dict[str, int]]:
    insns: List[InsnLine] = []
    labels: Dict[str, int] = {}
    pending_labels: List[str] = []

    for line_no, raw_line in enumerate(source.splitlines(), start=1):
        line = strip_comment(raw_line)
        if not line:
            continue

        # Extract any leading labels 'foo:'
        while True:
            m = re.match(r"^([A-Za-z_.$][A-Za-z0-9_.$]*)\s*:\s*(.*)$", line)
            if not m:
                break
            lbl = m.group(1)
            labels[lbl] = len(insns)
            labels[lbl.lower()] = len(insns)
            pending_labels.append(lbl)
            line = m.group(2).strip()
            if not line:
                break
        if not line:
            continue

        # Ignore assembler directives (.vu, .align, .global, .syntax, .name, --enter, etc.)
        if line.startswith(".") or line.startswith("--"):
            continue

        # Explicit pipe separator
        if "|" in line:
            left, right = [p.strip() for p in line.split("|", 1)]
            u_m, u_ops, u_rem = split_insn_tokens(left)
            if u_rem:
                raise ValueError(f"Line {line_no}: unexpected trailing tokens '{u_rem}' in upper slot")
            l_m, l_ops, l_rem = split_insn_tokens(right)
            if l_rem:
                raise ValueError(f"Line {line_no}: unexpected trailing tokens '{l_rem}' in lower slot")
        else:
            m1, ops1, rem = split_insn_tokens(line)
            base1, _, flags1 = split_mnemonic(m1)
            if rem:
                # Dual-issue pair: first is Upper, second is Lower
                u_m, u_ops = m1, ops1
                l_m, l_ops, l_rem = split_insn_tokens(rem)
                if l_rem:
                    raise ValueError(f"Line {line_no}: unexpected extra tokens '{l_rem}' after lower instruction")
            else:
                # Single instruction on line: check whether Upper or Lower
                if flags1 != 0 or (is_upper_mnemonic(m1) and not is_lower_mnemonic(m1)):
                    u_m, u_ops = m1, ops1
                    l_m, l_ops = "nop", []
                elif is_lower_mnemonic(m1):
                    u_m, u_ops = "nop", []
                    l_m, l_ops = m1, ops1
                else:
                    raise ValueError(f"Line {line_no}: unrecognized instruction '{m1}'")

        insns.append(
            InsnLine(
                upper_mnem=u_m,
                upper_ops=u_ops,
                lower_mnem=l_m,
                lower_ops=l_ops,
                line_no=line_no,
                raw=raw_line.rstrip(),
                labels=pending_labels,
            )
        )
        pending_labels = []

    return insns, labels


# ---------------------------------------------------------------------------
# Hazard analysis & Dual-issue Scheduler
# ---------------------------------------------------------------------------

def upper_rw(mnem: str, ops: List[str]) -> Tuple[set, set, bool, bool]:
    """Return (reads_vf_or_acc, writes_vf_or_acc, writes_clip, reads_q)."""
    base, _, _ = split_mnemonic(mnem)
    reads, writes = set(), set()
    writes_clip = False
    reads_q = False
    if base == "nop":
        return reads, writes, False, False

    if base in ("clipw", "clip"):
        fs, _ = parse_vf(ops[0])
        ft, _ = parse_vf(ops[1])
        if fs:
            reads.add(f"vf{fs}")
        if ft:
            reads.add(f"vf{ft}")
        writes_clip = True
        return reads, writes, True, False

    if base in UPPER_SPECIAL_UNARY:
        ft, _ = parse_vf(ops[0])
        fs, _ = parse_vf(ops[1])
        if fs:
            reads.add(f"vf{fs}")
        if ft:
            writes.add(f"vf{ft}")
        return reads, writes, False, False

    # ACC ops
    is_acc_write = (
        base in UPPER_ACC_QI
        or base in UPPER_ACC_FULL
        or (len(base) >= 5 and base[:-1] in UPPER_ACC_BC_FD and base[-1] in "xyzw")
    )
    if is_acc_write:
        rem = ops[1:] if (ops and ops[0].strip().lower().lstrip("$") == "acc") else ops
        fs, _ = parse_vf(rem[0])
        if fs:
            reads.add(f"vf{fs}")
        if "madda" in base or "msuba" in base:
            reads.add("acc")
        if base.endswith("q") or rem[1].strip().lower().lstrip("$") == "q":
            reads_q = True
        elif not base.endswith("i") and rem[1].strip().lower().lstrip("$") != "i":
            ft, _ = parse_vf(rem[1])
            if ft:
                reads.add(f"vf{ft}")
        writes.add("acc")
        return reads, writes, False, reads_q

    # Standard 3-op
    fd, _ = parse_vf(ops[0])
    fs, _ = parse_vf(ops[1])
    if fs:
        reads.add(f"vf{fs}")
    if base.startswith("madd") or base.startswith("msub") or base == "opmsub":
        reads.add("acc")
    if base in UPPER_QI_OPS and base.endswith("q"):
        reads_q = True
    elif base not in UPPER_QI_OPS and len(ops) == 3:
        op3 = ops[2].strip().lower().lstrip("$")
        if op3 == "q":
            reads_q = True
        elif op3 != "i":
            ft, _ = parse_vf(ops[2])
            if ft:
                reads.add(f"vf{ft}")
    if fd:
        writes.add(f"vf{fd}")
    return reads, writes, False, reads_q


def lower_rw(mnem: str, ops: List[str]) -> Tuple[set, set, bool, bool, bool]:
    """Return (reads_regs, writes_regs, writes_q_cycles_7_or_13, is_branch, reads_clip)."""
    base, _, _ = split_mnemonic(mnem)
    reads, writes = set(), set()
    q_lat = 0
    is_branch = base in ("b", "bal", "jr", "jalr", "ibeq", "ibne", "ibltz", "ibgtz", "iblez", "ibgez")
    reads_clip = base in ("fceq", "fcand", "fcor")

    if base in ("nop", "loi", "waitq", "waitp", "fcset", "fsset"):
        return reads, writes, q_lat, False, False

    if base in ("lq", "lqi", "lqd"):
        ft, _ = parse_vf(ops[0])
        if ft:
            writes.add(f"vf{ft}")
        vi = parse_mem_inc_dec(ops[1], "inc" if base == "lqi" else "dec") if base != "lq" else parse_mem_operand(ops[1])[1]
        if vi:
            reads.add(f"vi{vi}")
            if base != "lq":
                writes.add(f"vi{vi}")
        return reads, writes, 0, False, False

    if base in ("sq", "sqi", "sqd"):
        fs, _ = parse_vf(ops[0])
        if fs:
            reads.add(f"vf{fs}")
        vi = parse_mem_inc_dec(ops[1], "inc" if base == "sqi" else "dec") if base != "sq" else parse_mem_operand(ops[1])[1]
        if vi:
            reads.add(f"vi{vi}")
            if base != "sq":
                writes.add(f"vi{vi}")
        return reads, writes, 0, False, False

    if base in ("div", "rsqrt"):
        q_lat = 7 if base == "div" else 13
        fs_tok = ops[1] if len(ops) == 3 else ops[0]
        ft_tok = ops[2] if len(ops) == 3 else ops[1]
        fs, _ = parse_vf(fs_tok)
        ft, _ = parse_vf(ft_tok)
        if fs:
            reads.add(f"vf{fs}")
        if ft:
            reads.add(f"vf{ft}")
        writes.add("q")
        return reads, writes, q_lat, False, False

    if base == "sqrt":
        ft_tok = ops[1] if len(ops) == 2 else ops[0]
        ft, _ = parse_vf(ft_tok)
        if ft:
            reads.add(f"vf{ft}")
        writes.add("q")
        return reads, writes, 7, False, False

    if base in ("iadd", "isub", "iand", "ior"):
        d = parse_vi(ops[0]); s = parse_vi(ops[1]); t = parse_vi(ops[2])
        if s: reads.add(f"vi{s}")
        if t: reads.add(f"vi{t}")
        if d: writes.add(f"vi{d}")
    elif base in ("iaddi", "iaddiu", "isubiu"):
        t = parse_vi(ops[0]); s = parse_vi(ops[1])
        if s: reads.add(f"vi{s}")
        if t: writes.add(f"vi{t}")
    elif base in ("ibeq", "ibne"):
        t = parse_vi(ops[0]); s = parse_vi(ops[1])
        if t: reads.add(f"vi{t}")
        if s: reads.add(f"vi{s}")
    elif base in ("ibltz", "ibgtz", "iblez", "ibgez", "jr"):
        s = parse_vi(ops[0])
        if s: reads.add(f"vi{s}")
    elif base == "jalr":
        t = parse_vi(ops[0]); s = parse_vi(ops[1])
        if s: reads.add(f"vi{s}")
        if t: writes.add(f"vi{t}")
    elif base in ("xtop", "xitop", "fcget"):
        t = parse_vi(ops[0])
        if t: writes.add(f"vi{t}")
    elif base == "xgkick":
        s = parse_vi(ops[0])
        if s: reads.add(f"vi{s}")
    elif base in ("move", "mr32"):
        ft, _ = parse_vf(ops[0]); fs, _ = parse_vf(ops[1])
        if fs: reads.add(f"vf{fs}")
        if ft: writes.add(f"vf{ft}")
    elif base == "mtir":
        t = parse_vi(ops[0]); fs, _ = parse_vf(ops[1])
        if fs: reads.add(f"vf{fs}")
        if t: writes.add(f"vi{t}")
    elif base == "mfir":
        ft, _ = parse_vf(ops[0]); s = parse_vi(ops[1])
        if s: reads.add(f"vi{s}")
        if ft: writes.add(f"vf{ft}")
    elif base in ("ilw", "ilwr"):
        t = parse_vi(ops[0])
        s = parse_mem_inc_dec(ops[1], "plain") if base == "ilwr" else parse_mem_operand(ops[1])[1]
        if s: reads.add(f"vi{s}")
        if t: writes.add(f"vi{t}")
    elif base in ("isw", "iswr"):
        t = parse_vi(ops[0])
        s = parse_mem_inc_dec(ops[1], "plain") if base == "iswr" else parse_mem_operand(ops[1])[1]
        if t: reads.add(f"vi{t}")
        if s: reads.add(f"vi{s}")
    elif base in ("fceq", "fcand", "fcor"):
        writes.add("vi1")

    return reads, writes, q_lat, is_branch, reads_clip


def schedule_insns(insns: List[InsnLine]) -> Tuple[List[InsnLine], Dict[str, int]]:
    """
    Pack adjacent single-slot Upper/Lower instructions into dual-issue pairs where safe,
    and insert NOPs for non-interlocked hazards (Q register, CLIP flags, VI->branch, branch/E delay).
    Preserves basic-block boundaries at labels and branches.
    """
    out: List[InsnLine] = []
    labels: Dict[str, int] = {}

    def emit(insn: InsnLine):
        for lbl in insn.labels:
            labels[lbl] = len(out)
            labels[lbl.lower()] = len(out)
        out.append(insn)

    q_ready_cycle = 0
    clip_ready_cycle = 0
    vi_ready: Dict[str, int] = {}
    vf_ready: Dict[str, int] = {}
    cycle = 0
    prev_was_branch = False

    i = 0
    n = len(insns)
    while i < n:
        cur = insns[i]
        u_m, u_ops = cur.upper_mnem, cur.upper_ops
        l_m, l_ops = cur.lower_mnem, cur.lower_ops
        lbls = list(cur.labels)

        # Try dual-issue packing with next instruction if current has a free slot and next has no label
        if not prev_was_branch and i + 1 < n and not insns[i + 1].labels:
            nxt = insns[i + 1]
            _, _, u_flags = split_mnemonic(u_m)
            _, _, nu_flags = split_mnemonic(nxt.upper_mnem)
            l_base, _, _ = split_mnemonic(l_m)
            nl_base, _, _ = split_mnemonic(nxt.lower_mnem)
            u_base, _, _ = split_mnemonic(u_m)
            nu_base, _, _ = split_mnemonic(nxt.upper_mnem)

            # Case 1: cur is Lower-only (upper is plain NOP) and nxt is Upper-only (lower is NOP)
            if (
                u_base == "nop" and u_flags == 0
                and l_base != "loi"
                and nl_base == "nop"
                and nu_base != "nop"
                and not lower_rw(l_m, l_ops)[3]  # don't pull across branch
            ):
                ur, uw, _, _ = upper_rw(nxt.upper_mnem, nxt.upper_ops)
                lr, lw, _, _, _ = lower_rw(l_m, l_ops)
                if not (uw & lr) and not (lw & ur) and not (uw & lw):
                    u_m, u_ops = nxt.upper_mnem, nxt.upper_ops
                    i += 1
            # Case 2: cur is Upper-only (lower is NOP) and nxt is Lower-only (upper is plain NOP)
            elif (
                l_base == "nop"
                and nu_base == "nop" and nu_flags == 0
                and nl_base not in ("nop", "loi")
                and (u_flags & (FLAG_BITS["E"] | FLAG_BITS["I"])) == 0
            ):
                ur, uw, _, _ = upper_rw(u_m, u_ops)
                lr, lw, _, is_br, _ = lower_rw(nxt.lower_mnem, nxt.lower_ops)
                if not is_br and not (uw & lr) and not (lw & ur) and not (uw & lw):
                    l_m, l_ops = nxt.lower_mnem, nxt.lower_ops
                    i += 1

        ur, uw, u_wclip, u_rq = upper_rw(u_m, u_ops)
        lr, lw, l_qlat, l_br, l_rclip = lower_rw(l_m, l_ops)

        # Insert NOPs if Q or CLIP or VI-branch hazard is active
        needed_cycle = cycle
        if u_rq:
            needed_cycle = max(needed_cycle, q_ready_cycle)
        if l_rclip:
            needed_cycle = max(needed_cycle, clip_ready_cycle)
        if l_br:
            for r in lr:
                needed_cycle = max(needed_cycle, vi_ready.get(r, 0))
        # Also respect FMAC 4-cycle RAW latency for explicit scheduling
        for r in ur | lr:
            if r.startswith("vf") or r == "acc":
                needed_cycle = max(needed_cycle, vf_ready.get(r, 0))

        while cycle < needed_cycle:
            emit(InsnLine("NOP", [], "NOP", [], cur.line_no, "; scheduled stall/hazard NOP", lbls))
            lbls = []
            cycle += 1

        emit(InsnLine(u_m, u_ops, l_m, l_ops, cur.line_no, cur.raw, lbls))
        _, _, u_flags = split_mnemonic(u_m)

        # Update pipeline readiness
        for w in uw:
            vf_ready[w] = cycle + 4
        for w in lw:
            if w.startswith("vf"):
                vf_ready[w] = cycle + 4
            elif w.startswith("vi"):
                vi_ready[w] = cycle + 2 if split_mnemonic(l_m)[0] in ("ilw", "ilwr") else cycle + 2
        if u_wclip:
            clip_ready_cycle = cycle + 4
        if l_qlat > 0:
            q_ready_cycle = cycle + l_qlat

        cycle += 1
        prev_was_branch = l_br

        # If E-bit or branch has no explicit delay slot following, ensure delay slot safety
        if (u_flags & FLAG_BITS["E"]) != 0:
            # Ensure a trailing NOP delay slot exists
            nxt_is_nop = (i + 1 < n and split_mnemonic(insns[i + 1].upper_mnem)[0] == "nop"
                          and split_mnemonic(insns[i + 1].lower_mnem)[0] == "nop")
            if not nxt_is_nop:
                emit(InsnLine("NOP", [], "NOP", [], cur.line_no, "; [E] delay slot"))
                cycle += 1

        i += 1

    return out, labels


def assemble_vsm(
    source: str,
    schedule: bool = False,
    check_hazards: bool = False,
) -> Tuple[List[int], List[str], List[str]]:
    """Assemble VSM text into 64-bit little-endian VU microcode words (upper32 << 32 | lower32)."""
    insns, labels = parse_vsm(source)
    if schedule:
        insns, labels = schedule_insns(insns)

    warnings: List[str] = []
    if check_hazards:
        q_ready = 0
        clip_ready = 0
        for idx, insn in enumerate(insns):
            ur, _, _, u_rq = upper_rw(insn.upper_mnem, insn.upper_ops)
            _, _, l_qlat, _, l_rclip = lower_rw(insn.lower_mnem, insn.lower_ops)
            if u_rq and idx < q_ready:
                warnings.append(f"Line {insn.line_no} (PC={idx}): Q read before ready (ready at PC={q_ready})")
            if l_rclip and idx < clip_ready:
                warnings.append(f"Line {insn.line_no} (PC={idx}): CLIP read before ready (ready at PC={clip_ready})")
            if l_qlat > 0:
                q_ready = idx + l_qlat
            if upper_rw(insn.upper_mnem, insn.upper_ops)[2]:
                clip_ready = idx + 4

    words64: List[int] = []
    listing: List[str] = []
    for idx, insn in enumerate(insns):
        lower32, is_loi = encode_lower(insn.lower_mnem, insn.lower_ops, idx, labels)
        upper32 = encode_upper(insn.upper_mnem, insn.upper_ops, force_i_bit=is_loi)
        w64 = ((upper32 & 0xFFFFFFFF) << 32) | (lower32 & 0xFFFFFFFF)
        words64.append(w64)
        u_txt = f"{insn.upper_mnem} {', '.join(insn.upper_ops)}".strip()
        l_txt = f"{insn.lower_mnem} {', '.join(insn.lower_ops)}".strip()
        listing.append(f"[{idx:03d}] 0x{w64:016X} : {u_txt:<28s} | {l_txt}")

    if len(words64) % 2 == 1:
        pad_idx = len(words64)
        pad_w64 = 0x000002FF8000033C
        words64.append(pad_w64)
        listing.append(f"[{pad_idx:03d}] 0x{pad_w64:016X} : {'NOP':<28s} | nop (128-bit align)")

    return words64, listing, warnings


# ---------------------------------------------------------------------------
# !$vu1 Fortran 4-vec Kernel Compiler
# ---------------------------------------------------------------------------

def compile_vu1_fortran(source: str) -> str:
    """
    Lower a Fortran kernel annotated with `!$vu1` / high-level 4-vec statements into VSM assembly.

    Supported high-level constructs inside `!$vu1 kernel <name>` ... `!$vu1 end kernel`
    (or standalone lines):
      - Register aliases: `vec4 :: pos=vf10, nrm=vf11, ...`, `mat4 :: mvp=vf01..vf04`, `int :: ptr=vi03`
      - `xtop(i_base)`
      - `load(vf, base, offset)` / `store(vf, base, offset)` / `load_int.w(vi, base, offset)`
      - `store_adc(vi, base, offset)`
      - `v = mat * p` (4x4 matrix * vec4)
      - `v = mat3 * p` (3x3 matrix * vec3)
      - `s = dot3(a, b)` / `s = max0_dot3(a, b)`
      - `c = cross(a, b)`
      - `clip(v)`
      - `vi = clip_adc()`
      - `q = div_w(v)` / `q = rsqrt_dot3(v)`
      - `dst = mulq.xyz(src)` / `dst = mulq(src)`
      - `dst = madd_scale(src, scale, offset)` (`offset + src * scale`)
      - `dst = ftoi4.xyz(src)` / `dst = ftoi0(src)`
      - `dst = min_vec(a, b)` / `dst = max_vec(a, b)`
      - `dst = mul(a, b)` / `dst = add(a, b)` / `dst = sub(a, b)`
      - `dst = madd_acc(a, b, c)` (`a + b * c`)
      - `vi = add_imm(vi_s, imm)` / `vi = add(vi_a, vi_b)` / `vi = sub_imm(vi_s, imm)`
      - `do_loop <counter_vi>, <limit_vi>, <label>` ... `end_do <label>`
      - `xgkick(addr_vi)`
      - Raw passthrough: `!$vu1 asm: <vsm instruction>`
    """
    lines = source.splitlines()
    in_kernel = False
    has_kernel_block = any("!$vu1 kernel" in ln.lower() for ln in lines)

    aliases: Dict[str, str] = {}
    mat_aliases: Dict[str, List[str]] = {}
    vsm: List[str] = ["; Generated by scripts/vu1-asm.py --vu1-fortran"]
    loop_stack: List[Tuple[str, str, str]] = []
    temp_vf_pool = [f"VF{r:02d}" for r in range(24, 32)]
    next_temp = 0

    def resolve(name: str) -> str:
        k = name.strip().lower()
        if k in aliases:
            return aliases[k]
        return name.strip()

    def alloc_temp() -> str:
        nonlocal next_temp
        r = temp_vf_pool[next_temp % len(temp_vf_pool)]
        next_temp += 1
        return r

    def resolve_vec_bc(name: str) -> str:
        s_in = name.strip()
        m_bc = re.fullmatch(r"([A-Za-z_]\w*)(?:%([xyzw])|\[([xyzw])\])", s_in, re.I)
        if m_bc:
            base_v = m_bc.group(1).lower()
            bc = (m_bc.group(2) or m_bc.group(3)).lower()
            return f"{resolve(base_v)}{bc}"
        return resolve(s_in)

    for raw in lines:
        s = raw.strip()
        low = s.lower()

        if has_kernel_block:
            if low.startswith("!$vu1 kernel"):
                in_kernel = True
                kname = s.split(None, 2)[2].strip() if len(s.split(None, 2)) >= 3 else "vu1_kernel"
                vsm.append(f"; kernel {kname}")
                continue
            if low.startswith("!$vu1 end kernel"):
                in_kernel = False
                break
            if not in_kernel:
                continue

        if not s or (s.startswith("!") and not low.startswith("!$vu1")):
            continue
        if low.startswith("!$vu1 asm:"):
            vsm.append("  " + s.split(":", 1)[1].strip())
            continue
        if low.startswith("!$vu1"):
            s = s[5:].strip()
            low = s.lower()

        if low.startswith(("pure ", "subroutine ", "end subroutine", "implicit ", "integer", "real")):
            # Check for declarations like `!$vu1 vec4 :: ...` handled below; standard Fortran headers skipped
            if "::" not in low:
                continue

        # Declarations: vec4 :: a=vf10, b=vf11  |  int :: ptr=vi03  |  mat4 :: mvp=vf01..vf04
        if "::" in s:
            kind_part, decls_part = [p.strip() for p in s.split("::", 1)]
            kind_low = kind_part.lower()
            for item in decls_part.split(","):
                item = item.strip()
                if "=" in item:
                    var, reg = [x.strip() for x in item.split("=", 1)]
                    if ".." in reg:
                        r0, r1 = [x.strip() for x in reg.split("..", 1)]
                        i0 = int(re.sub(r"[^0-9]", "", r0))
                        i1 = int(re.sub(r"[^0-9]", "", r1))
                        mat_aliases[var.lower()] = [f"VF{r:02d}" for r in range(i0, i1 + 1)]
                    else:
                        aliases[var.lower()] = reg.upper()
            continue

        # Control flow: do_loop cnt, limit, label  /  end_do label
        m_do = re.fullmatch(r"do_loop\s+(\w+)\s*,\s*(\w+)\s*,\s*(\w+)", s, re.I)
        if m_do:
            cnt = resolve(m_do.group(1))
            lim = resolve(m_do.group(2))
            lbl = m_do.group(3)
            vsm.append(f"{lbl}:")
            loop_stack.append((cnt, lim, lbl))
            continue

        m_enddo = re.fullmatch(r"end_do\s+(\w+)", s, re.I)
        if m_enddo:
            lbl = m_enddo.group(1)
            cnt, lim, _ = loop_stack.pop()
            vsm.append(f"  isubiu {cnt}, {cnt}, 1")
            vsm.append(f"  ibne {cnt}, {lim}, {lbl}")
            vsm.append(f"  NOP")
            continue

        # Statement calls
        m_call = re.fullmatch(r"(\w+(?:\.[xyzw]+)?)\s*\(([^)]*)\)", s, re.I)
        if m_call:
            fn = m_call.group(1).lower()
            args = [a.strip() for a in m_call.group(2).split(",") if a.strip()]
            if fn == "xtop":
                vsm.append(f"  xtop {resolve(args[0])}")
            elif fn == "fcset":
                vsm.append(f"  fcset {args[0]}")
            elif fn.startswith("load_int."):
                fld = fn.split(".", 1)[1]
                vsm.append(f"  ilw.{fld} {resolve(args[0])}, {args[2]}({resolve(args[1])})")
            elif fn.startswith("load"):
                suf = "." + fn.split(".", 1)[1] if "." in fn else ""
                vsm.append(f"  lq{suf} {resolve(args[0])}, {args[2]}({resolve(args[1])})")
            elif fn.startswith("store_adc"):
                vsm.append(f"  isw.w {resolve(args[0])}, {args[2]}({resolve(args[1])})")
            elif fn.startswith("store"):
                suf = "." + fn.split(".", 1)[1] if "." in fn else ""
                vsm.append(f"  sq{suf} {resolve(args[0])}, {args[2]}({resolve(args[1])})")
            elif fn == "clip":
                v = resolve(args[0])
                vsm.append(f"  clipw.xyz {v}xyz, {v}w")
            elif fn == "div_w":
                v = resolve(args[0])
                vsm.append(f"  div Q, VF00w, {v}w")
            elif fn == "rsqrt_dot3":
                v = resolve(args[0])
                tmp = alloc_temp()
                vsm.append(f"  mul.xyz {tmp}, {v}, {v}")
                vsm.append(f"  addy.x {tmp}, {tmp}, {tmp}y")
                vsm.append(f"  addz.x {tmp}, {tmp}, {tmp}z")
                vsm.append(f"  rsqrt Q, VF00w, {tmp}x")
            elif fn == "xgkick":
                vsm.append(f"  xgkick {resolve(args[0])}")
            elif fn == "halt" or fn == "end":
                vsm.append("  NOP[E]")
                vsm.append("  NOP")
            else:
                raise ValueError(f"Unsupported !$vu1 statement call: {s}")
            continue

        # Assignments: dst = expr
        if "=" in s:
            lhs, rhs = [p.strip() for p in s.split("=", 1)]
            dst = resolve(lhs)
            # Remove optional .mask from lhs
            dst_mask = ""
            if "." in dst:
                dst, dst_mask = dst.split(".", 1)
                dst_mask = "." + dst_mask.lower()

            # v = mat * p
            m_mm = re.fullmatch(r"(\w+)\s*\*\s*(\w+)", rhs)
            if m_mm and m_mm.group(1).lower() in mat_aliases:
                rows = mat_aliases[m_mm.group(1).lower()]
                vec = resolve(m_mm.group(2))
                if len(rows) == 4:
                    vsm.append(f"  mulax ACC, {rows[0]}, {vec}x")
                    vsm.append(f"  madday ACC, {rows[1]}, {vec}y")
                    vsm.append(f"  maddaz ACC, {rows[2]}, {vec}z")
                    vsm.append(f"  maddw {dst}, {rows[3]}, {vec}w")
                elif len(rows) == 3:
                    vsm.append(f"  mulax.xyz ACC, {rows[0]}, {vec}x")
                    vsm.append(f"  madday.xyz ACC, {rows[1]}, {vec}y")
                    vsm.append(f"  maddz.xyz {dst}, {rows[2]}, {vec}z")
                else:
                    raise ValueError(f"Matrix {m_mm.group(1)} must have 3 or 4 rows")
                continue

            # Function RHS
            m_fn = re.fullmatch(r"(\w+(?:\.[xyzw]+)?)\s*\(([^)]*)\)", rhs, re.I)
            if m_fn:
                fn = m_fn.group(1).lower()
                args = [a.strip() for a in m_fn.group(2).split(",") if a.strip()]
                if fn in ("dot3", "max0_dot3"):
                    a, b = resolve(args[0]), resolve(args[1])
                    vsm.append(f"  mul.xyz {dst}, {a}, {b}")
                    vsm.append(f"  addy.x {dst}, {dst}, {dst}y")
                    vsm.append(f"  addz.x {dst}, {dst}, {dst}z")
                    if fn == "max0_dot3":
                        vsm.append(f"  maxx.x {dst}, {dst}, VF00x")
                elif fn == "cross":
                    a, b = resolve(args[0]), resolve(args[1])
                    vsm.append(f"  opmula.xyz ACC, {a}, {b}")
                    vsm.append(f"  opmsub.xyz {dst}, {a}, {b}")
                elif fn == "clip_adc":
                    vsm.append(f"  fcand VI01, 0x3FFFF")
                    vsm.append(f"  iaddiu {dst}, VI01, 0x7FFF")
                elif fn == "div_w":
                    v = resolve(args[0])
                    vsm.append(f"  div Q, VF00w, {v}w")
                elif fn == "rsqrt_dot3":
                    v = resolve(args[0])
                    tmp = alloc_temp()
                    vsm.append(f"  mul.xyz {tmp}, {v}, {v}")
                    vsm.append(f"  addy.x {tmp}, {tmp}, {tmp}y")
                    vsm.append(f"  addz.x {tmp}, {tmp}, {tmp}z")
                    vsm.append(f"  rsqrt Q, VF00w, {tmp}x")
                elif fn.startswith("mulq"):
                    suf = "." + fn.split(".", 1)[1] if "." in fn else dst_mask
                    vsm.append(f"  mulq{suf} {dst}, {resolve(args[0])}, Q")
                elif fn.startswith("madd_scale"):
                    suf = "." + fn.split(".", 1)[1] if "." in fn else (dst_mask or ".xyz")
                    src, sc, off = resolve(args[0]), resolve(args[1]), resolve(args[2])
                    vsm.append(f"  mulaw{suf} ACC, {off}, VF00w")
                    vsm.append(f"  madd{suf} {dst}, {src}, {sc}")
                elif fn.startswith(("maddx_acc", "maddy_acc", "maddz_acc", "maddw_acc", "madd_acc")):
                    stem = fn.split(".", 1)[0]
                    bc = stem[4] if len(stem) > 4 and stem[4] in "xyzw" else ""
                    suf = "." + fn.split(".", 1)[1] if "." in fn else dst_mask
                    a, b, c = resolve(args[0]), resolve(args[1]), resolve_vec_bc(args[2])
                    vsm.append(f"  mulaw{suf} ACC, {a}, VF00w")
                    if bc and c[-1].lower() not in "xyzw":
                        c = f"{c}{bc}"
                    vsm.append(f"  madd{bc}{suf} {dst}, {b}, {c}")
                elif fn.startswith("ftoi4"):
                    suf = "." + fn.split(".", 1)[1] if "." in fn else (dst_mask or ".xyz")
                    vsm.append(f"  ftoi4{suf} {dst}, {resolve(args[0])}")
                elif fn.startswith("ftoi0"):
                    suf = "." + fn.split(".", 1)[1] if "." in fn else dst_mask
                    vsm.append(f"  ftoi0{suf} {dst}, {resolve(args[0])}")
                elif fn.startswith("min_vec"):
                    suf = "." + fn.split(".", 1)[1] if "." in fn else dst_mask
                    vsm.append(f"  mini{suf} {dst}, {resolve(args[0])}, {resolve_vec_bc(args[1])}")
                elif fn.startswith("max_vec"):
                    suf = "." + fn.split(".", 1)[1] if "." in fn else dst_mask
                    vsm.append(f"  max{suf} {dst}, {resolve(args[0])}, {resolve_vec_bc(args[1])}")
                elif fn.startswith("mul"):
                    suf = "." + fn.split(".", 1)[1] if "." in fn else dst_mask
                    vsm.append(f"  mul{suf} {dst}, {resolve(args[0])}, {resolve_vec_bc(args[1])}")
                elif fn.startswith("add_imm"):
                    vsm.append(f"  iaddiu {dst}, {resolve(args[0])}, {args[1]}")
                elif fn.startswith("sub_imm"):
                    vsm.append(f"  isubiu {dst}, {resolve(args[0])}, {args[1]}")
                elif fn == "add_vi":
                    vsm.append(f"  iadd {dst}, {resolve(args[0])}, {resolve(args[1])}")
                elif fn.startswith("add"):
                    suf = "." + fn.split(".", 1)[1] if "." in fn else dst_mask
                    vsm.append(f"  add{suf} {dst}, {resolve(args[0])}, {resolve_vec_bc(args[1])}")
                elif fn.startswith("sub"):
                    suf = "." + fn.split(".", 1)[1] if "." in fn else dst_mask
                    vsm.append(f"  sub{suf} {dst}, {resolve(args[0])}, {resolve_vec_bc(args[1])}")
                else:
                    raise ValueError(f"Unsupported !$vu1 RHS function: {rhs}")
                continue

            raise ValueError(f"Unsupported !$vu1 assignment: {s}")

        raise ValueError(f"Unsupported !$vu1 statement: {s}")

    if not any("[E]" in ln for ln in vsm):
        vsm.append("  NOP[E]")
        vsm.append("  NOP")

    return "\n".join(vsm) + "\n"


# ---------------------------------------------------------------------------
# Code emitters (Fortran module, C header, binary)
# ---------------------------------------------------------------------------

def emit_fortran_module(words64: List[int], module_name: str, symbol: str, listing: List[str]) -> str:
    if module_name.lower() in (f"{symbol.lower()}_ucode", f"{symbol.lower()}_count"):
        module_name = f"{module_name}_mod"
    n = len(words64)
    lines = [
        f"! Auto-generated by scripts/vu1-asm.py -- DO NOT EDIT",
        f"module {module_name}",
        f"  use, intrinsic :: iso_c_binding, only: c_int64_t",
        f"  implicit none",
        f"  public :: {symbol}_ucode, {symbol}_count",
        f"",
        f"  integer, parameter :: {symbol}_count = {n}",
        f"  integer(c_int64_t), parameter :: {symbol}_ucode({n}) = [ &",
    ]
    for i, (w64, desc) in enumerate(zip(words64, listing)):
        comma = "," if i + 1 < n else " "
        lines.append(f"    int(z'{w64:016X}', c_int64_t){comma} & ! {desc}")
    lines.append("  ]")
    lines.append(f"end module {module_name}")
    return "\n".join(lines) + "\n"


def emit_c_header(words64: List[int], symbol: str, listing: List[str]) -> str:
    guard = f"__{symbol.upper()}_VU_H__"
    lines = [
        f"/* Auto-generated by scripts/vu1-asm.py -- DO NOT EDIT */",
        f"#ifndef {guard}",
        f"#define {guard}",
        f"#include <stdint.h>",
        f"",
        f"#define {symbol.upper()}_COUNT {len(words64)}",
        f"static const uint64_t {symbol}_ucode[{len(words64)}] __attribute__((aligned(16))) = {{",
    ]
    for i, (w64, desc) in enumerate(zip(words64, listing)):
        comma = "," if i + 1 < len(words64) else ""
        lines.append(f"    0x{w64:016X}ULL{comma} /* {desc} */")
    lines.append("};")
    lines.append(f"#endif /* {guard} */")
    return "\n".join(lines) + "\n"


# ---------------------------------------------------------------------------
# Built-in self-test suite (--test)
# ---------------------------------------------------------------------------

def run_tests() -> int:
    print("Running vu1-asm.py self-tests...")

    # 1. Exact Upper opcodes verified against Sony EE/VU Manual & R5900 COP2 binutils
    # Mask off COP2 bits 31..25 (0x4A..0x4B -> & 0x01FFFFFF)
    upper_vectors = [
        ("NOP", 0x000002FF),
        ("NOP[E]", 0x400002FF),
        ("NOP[I]", 0x800002FF),
        ("NOP[M][D][T]", 0x380002FF),
        ("ADD.xyzw VF1, VF2, VF3", 0x01E31068),
        ("ADDx.xyz VF1, VF2, VF3x", 0x01C31040),
        ("ADDy.xyzw VF1, VF2, VF3y", 0x01E31041),
        ("ADDz.xyzw VF1, VF2, VF3z", 0x01E31042),
        ("ADDw.xyzw VF1, VF2, VF3w", 0x01E31043),
        ("ADDi.xyzw VF1, VF2, I", 0x01E01062),
        ("ADDq.xyzw VF1, VF2, Q", 0x01E01060),
        ("SUB.xyzw VF1, VF2, VF3", 0x01E3106C),
        ("MUL.xyzw VF1, VF2, VF3", 0x01E3106A),
        ("MULq.xyz VF7, VF7, Q", 0x01C039DC),
        ("MADD.xyz VF7, VF7, VF5", 0x01C539E9),
        ("MSUB.xyzw VF1, VF2, VF3", 0x01E3106D),
        ("MAX.xyzw VF1, VF2, VF3", 0x01E3106B),
        ("MINI.xyzw VF1, VF2, VF3", 0x01E3106F),
        ("ABS.xyzw VF9, VF5", 0x01E929FD),
        ("CLIPw.xyz VF7xyz, VF7w", 0x01C739FF),
        ("FTOI4.xyz VF7, VF7", 0x01C7397D),
        ("FTOI0.xyzw VF1, VF2", 0x01E1117C),
        ("ITOF0.xyzw VF1, VF2", 0x01E1113C),
        ("ITOF4.xyzw VF1, VF2", 0x01E1113D),
        ("MULAx.xyzw ACC, VF1, VF7x", 0x01E709BC),
        ("MADDAy.xyzw ACC, VF2, VF7y", 0x01E710BD),
        ("MSUBAx.xyzw ACC, VF1, VF5x", 0x01E508FC),
        ("OPMULA.xyz ACC, VF1, VF5", 0x01C50AFE),
        ("OPMSUB.xyz VF9, VF1, VF5", 0x01C50A6E),
    ]
    for asm, exp_hi in upper_vectors:
        words, _, _ = assemble_vsm(asm)
        got_hi = (words[0] >> 32) & 0xFFFFFFFF
        assert got_hi == exp_hi, f"Upper mismatch for '{asm}': got 0x{got_hi:08X}, expected 0x{exp_hi:08X}"

    # 2. Exact Lower opcodes + LOI + branch offsets
    lower_vectors = [
        ("NOP | NOP", 0x8000033C),
        ("NOP | LQ VF1, 0(VI0)", 0x01E10000),
        ("NOP | LQ.xyz VF5, 2(VI2)", (0x00 << 25) | (0xE << 21) | (5 << 16) | (2 << 11) | 2),
        ("NOP | SQ.xyz VF7, -1(VI6)", (0x01 << 25) | (0xE << 21) | (6 << 16) | (7 << 11) | 0x7FF),
        ("NOP | LQI.xyzw VF1, (VI2++)", 0x81E1137C),
        ("NOP | SQI.xyzw VF1, (VI2++)", 0x81E20B7D),
        ("NOP | LQD.xyzw VF1, (--VI2)", 0x81E1137E),
        ("NOP | SQD.xyzw VF1, (--VI2)", 0x81E20B7F),
        ("NOP | ILW.w VI7, 0(VI2)", (0x04 << 25) | (1 << 21) | (7 << 16) | (2 << 11) | 0),
        ("NOP | ISW.w VI1, -1(VI6)", (0x05 << 25) | (1 << 21) | (1 << 16) | (6 << 11) | 0x7FF),
        ("NOP | IADDIU VI3, VI2, 6", (0x08 << 25) | (3 << 16) | (2 << 11) | 6),
        ("NOP | ISUBIU VI7, VI7, 1", (0x09 << 25) | (7 << 16) | (7 << 11) | 1),
        ("NOP | IADD VI1, VI2, VI3", 0x80031070),
        ("NOP | ISUB VI1, VI2, VI3", 0x80031071),
        ("NOP | IADDI VI1, VI2, 5", 0x80011172),
        ("NOP | XTOP VI2", 0x800206BC),
        ("NOP | XITOP VI2", 0x800206BD),
        ("NOP | XGKICK VI5", 0x80002EFC),
        ("NOP | DIV Q, VF0w, VF7w", 0x81E703BC),
        ("NOP | SQRT Q, VF7x", 0x800703BD),
        ("NOP | RSQRT Q, VF0w, VF7x", 0x806703BE),
        ("NOP | WAITQ", 0x800003BF),
        ("NOP | WAITP", 0x800007BF),
        ("NOP | FCSET 0", 0x22000000),
        ("NOP | FCAND VI01, 262143", 0x2403FFFF),
        ("NOP | FCOR VI01, 0xFFFF", 0x2600FFFF),
        ("NOP | FMAND VI1, VI2", 0x34011000),
        ("NOP | MOVE.xyzw VF1, VF2", 0x81E1133C),
        ("NOP | MR32.xyzw VF1, VF2", 0x81E1133D),
        ("NOP | MTIR VI1, VF2y", 0x802113FC),
        ("NOP | MFIR.xyzw VF1, VI2", 0x81E113FD),
        ("NOP | LOI 1.0", 0x3F800000),
    ]
    for asm, exp_lo in lower_vectors:
        words, _, _ = assemble_vsm(asm)
        got_lo = words[0] & 0xFFFFFFFF
        assert got_lo == exp_lo, f"Lower mismatch for '{asm}': got 0x{got_lo:08X}, expected 0x{exp_lo:08X}"

    # Verify LOI automatically sets I-bit (bit 31) on Upper word
    loi_words, _, _ = assemble_vsm("ADD.xyzw VF1, VF2, VF3  LOI 2.5")
    assert (loi_words[0] >> 63) == 1, "LOI must set I-bit (bit 31 of upper word)"
    assert (loi_words[0] & 0xFFFFFFFF) == 0x40200000, "LOI 2.5 must encode 0x40200000"

    # 3. Verify branch offsets (forward + backward PC-relative)
    br_src = """
    loop:
      NOP  b fwd
      NOP  NOP
      NOP  ibne VI7, VI2, loop
      NOP  NOP
    fwd:
      NOP[E]  NOP
      NOP  NOP
    """
    br_words, _, _ = assemble_vsm(br_src)
    # idx 0 -> fwd at idx 4: off = 4 - (0 + 1) = +3
    assert (br_words[0] & 0x7FF) == 3, f"Forward B offset expected 3, got {br_words[0] & 0x7FF}"
    # idx 2 -> loop at idx 0: off = 0 - (2 + 1) = -3 -> 0x7FD
    assert (br_words[2] & 0x7FF) == ((-3) & 0x7FF), f"Backward IBNE offset expected 0x7FD, got 0x{br_words[2] & 0x7FF:X}"
    assert ((br_words[4] >> 32) & 0xFFFFFFFF) == 0x400002FF, "[E] bit on idx 4"

    # 4. Assemble PS2SDK draw_3D.vsm if available
    draw3d_path = "/home/cabra.lat/documents/coding/ps2-fortran/.ps2dev/ps2sdk/samples/draw/vu1/draw_3D.vsm"
    if os.path.exists(draw3d_path):
        with open(draw3d_path, "r", encoding="utf-8") as f:
            d3d_words, _, d3d_warn = assemble_vsm(f.read(), check_hazards=True)
        assert len(d3d_words) == 48, f"draw_3D.vsm expected 48 instructions (47 + 128-bit pad), got {len(d3d_words)}"
        assert not d3d_warn, f"draw_3D.vsm unexpected hazard warnings: {d3d_warn}"
        print(f"  draw_3D.vsm assembled: {len(d3d_words)} dual-issue instructions, 0 hazards.")

    # 5. Test !$vu1 Fortran kernel compiler + dual-issue hazard scheduler
    vu1f_src = """
    !$vu1 kernel test_lit_transform
      mat4 :: mvp = vf01..vf04
      mat4 :: mrot = vf09..vf11
      vec4 :: scale = vf05, offset = vf06, ldir = vf12, lcol = vf13, amb = vf14, maxc = vf15
      vec4 :: pos = vf16, nrm = vf17, col = vf18, wpos = vf19, wnrm = vf20, lit = vf21
      int  :: ibase = vi02, vptr = vi03, nptr = vi04, cptr = vi05, outp = vi06, cnt = vi07, kick = vi08, adc = vi01
      xtop(ibase)
      fcset(0)
      load_int.w(cnt, ibase, 0)
      vptr = add_imm(ibase, 2)
      nptr = add_vi(vptr, cnt)
      cptr = add_vi(nptr, cnt)
      outp = add_vi(cptr, cnt)
      kick = add_vi(cptr, cnt)
      do_loop cnt, ibase, vloop
        load(pos, vptr, 0)
        load(nrm, nptr, 0)
        load(col, cptr, 0)
        wpos = mvp * pos
        clip(wpos)
        div_w(wpos)
        wnrm = mrot * nrm
        lit = max0_dot3(wnrm, ldir)
        lit = maddx_acc.xyz(amb, lcol, lit[x])
        col = mul.xyz(col, lit)
        col = min_vec.xyz(col, maxc)
        col = ftoi0.xyzw(col)
        wpos = mulq.xyz(wpos)
        adc = clip_adc()
        wpos = madd_scale.xyz(wpos, scale, offset)
        wpos = ftoi4.xyz(wpos)
        store(col, outp, 0)
        store.xyz(wpos, outp, 1)
        store_adc(adc, outp, 1)
        vptr = add_imm(vptr, 1)
        nptr = add_imm(nptr, 1)
        cptr = add_imm(cptr, 1)
        outp = add_imm(outp, 2)
      end_do vloop
      xgkick(kick)
      halt()
    !$vu1 end kernel
    """
    vsm_gen = compile_vu1_fortran(vu1f_src)
    sched_words, _, sched_warn = assemble_vsm(vsm_gen, schedule=True, check_hazards=True)
    assert len(sched_words) > 15, "Compiled !$vu1 kernel too short"
    assert not sched_warn, f"Scheduled !$vu1 kernel had hazards: {sched_warn}"
    f90_mod = emit_fortran_module(sched_words, "test_vu1_mod", "test_lit", ["line"] * len(sched_words))
    assert "integer(c_int64_t), parameter :: test_lit_ucode(" in f90_mod
    print(f"  !$vu1 compiler + scheduler: {len(sched_words)} dual-issue instructions, 0 hazards.")
    print("ALL vu1-asm.py tests PASSED.")
    return 0


# ---------------------------------------------------------------------------
# CLI entrypoint
# ---------------------------------------------------------------------------

def main() -> int:
    ap = argparse.ArgumentParser(description="PS2 VU0/VU1 Dual-Issue Assembler & !$vu1 Kernel Compiler")
    ap.add_argument("input", nargs="?", help="Input .vsm or !$vu1 .f90/.vu1f source file")
    ap.add_argument("--test", action="store_true", help="Run built-in instruction & scheduler test suite")
    ap.add_argument("--vu1-fortran", action="store_true", help="Compile !$vu1 Fortran kernel input")
    ap.add_argument("--schedule", action="store_true", help="Enable dual-issue packer & hazard scheduler")
    ap.add_argument("--check-hazards", action="store_true", help="Verify Q/CLIP/branch hazard readiness")
    ap.add_argument("--fortran", metavar="OUT_F90", help="Write Fortran module with integer(c_int64_t) microcode")
    ap.add_argument("--c-header", metavar="OUT_H", help="Write C header with uint64_t microcode array")
    ap.add_argument("--vsm", metavar="OUT_VSM", help="Write assembled/scheduled VSM text")
    ap.add_argument("--bin", metavar="OUT_BIN", help="Write raw 64-bit little-endian microcode binary")
    ap.add_argument("--module", default="vu1_microcode", help="Fortran module name (default: vu1_microcode)")
    ap.add_argument("--symbol", default="vu1_shader", help="Array symbol prefix (default: vu1_shader)")
    args = ap.parse_args()

    if args.test:
        return run_tests()

    if not args.input:
        ap.error("input file is required unless --test is specified")

    with open(args.input, "r", encoding="utf-8") as f:
        src = f.read()

    is_fortran = args.vu1_fortran or args.input.lower().endswith((".f90", ".vu1f"))
    if is_fortran:
        vsm_text = compile_vu1_fortran(src)
        do_sched = True
    else:
        vsm_text = src
        do_sched = args.schedule

    if args.vsm:
        with open(args.vsm, "w", encoding="utf-8") as f:
            f.write(vsm_text)

    words64, listing, warnings = assemble_vsm(
        vsm_text, schedule=do_sched, check_hazards=args.check_hazards or is_fortran
    )
    for w in warnings:
        print(f"WARNING: {w}", file=sys.stderr)

    if args.fortran:
        mod_text = emit_fortran_module(words64, args.module, args.symbol, listing)
        with open(args.fortran, "w", encoding="utf-8") as f:
            f.write(mod_text)

    if args.c_header:
        h_text = emit_c_header(words64, args.symbol, listing)
        with open(args.c_header, "w", encoding="utf-8") as f:
            f.write(h_text)

    if args.bin:
        with open(args.bin, "wb") as f:
            for w64 in words64:
                f.write(struct.pack("<Q", w64))

    if not any([args.fortran, args.c_header, args.vsm, args.bin]):
        for row in listing:
            print(row)

    return 0


if __name__ == "__main__":
    sys.exit(main())
