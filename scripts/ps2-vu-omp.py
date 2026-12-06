#!/usr/bin/env python3
"""
OpenMP-like Fortran !$vu0 simd and !$vu1 parallel do Directive Compiler for PS2.

Zero-runtime host fallback:
  In standard Fortran builds (host gfortran, CI, sanitizers), `!$vu0 ...` and
  `!$vu1 ...` directives are plain Fortran comments, so annotated DO loops
  execute identically on the CPU.

PlayStation 2 lowering (invoked automatically by scripts/fpm-ps2.sh):
  - Tier 1 (`!$vu0 simd`): compiles loop bodies to EE COP2 macro-mode vector C
    functions (`lqc2`/`vmulax`/`vmadd*`/`vadd`/`vsub`/`vmul`/`sqc2`) in
    `ps2_vu0_omp_gen.c` called via ISO_C_BINDING.
  - Tier 2 (`!$vu1 parallel do`): compiles loop bodies to hazard-scheduled VU1
    dual-issue microcode via `scripts/vu1-asm.py` plus streaming VIF1 double-buffered
    `XTOP` + `XGKICK` PATH1 launchers in `ps2_vu_omp_gen.f90`.
"""

from __future__ import annotations

import argparse
import dataclasses
import importlib.util
import os
import re
import shutil
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple


# ---------------------------------------------------------------------------
# Import scripts/vu1-asm.py sibling module
# ---------------------------------------------------------------------------

def _load_vu1_asm():
    here = Path(__file__).resolve().parent
    mod_path = here / "vu1-asm.py"
    spec = importlib.util.spec_from_file_location("vu1_asm", str(mod_path))
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load sibling module: {mod_path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules["vu1_asm"] = mod
    spec.loader.exec_module(mod)
    return mod


vu1_asm = _load_vu1_asm()


# ---------------------------------------------------------------------------
# Data model & directive / Fortran declaration parsing
# ---------------------------------------------------------------------------

PRIM_MAP: Dict[str, int] = {
    "point": 0,
    "line": 1,
    "line_strip": 2,
    "triangle": 3,
    "triangle_flat": 3,
    "triangle_strip": 4,
    "triangle_fan": 5,
    "sprite": 6,
    "triangle_gouraud": 11,   # PRIM_TRIANGLE(3) | IIP_GOURAUD(8)
    "strip_gouraud": 12,      # PRIM_TRIANGLE_STRIP(4) | IIP_GOURAUD(8)
}


@dataclasses.dataclass
class VarDecl:
    name: str
    kind: str       # 'f32' or 'i32'
    shape: str      # 'scalar', 'vec3', 'vec4', 'mat3', 'mat4', 'arr_vec4', 'arr_i32_vec4', 'arr_vec3'
    raw_dims: List[str] = dataclasses.field(default_factory=list)


@dataclasses.dataclass
class DirectiveBlock:
    tier: str               # 'vu0' or 'vu1'
    kernel_id: int
    start_line: int         # 0-based index of opening !$vu* line
    end_line: int           # 0-based index of closing !$vu* end line
    loop_var: str
    loop_start: str
    loop_end: str
    uniforms: List[str]
    ins: List[str]
    outs: List[str]
    inouts: List[str]
    batch_size: int = 84
    prim_name: str = "triangle_gouraud"
    kick_rgbaq: Optional[str] = None
    kick_xyz2: Optional[str] = None
    body_stmts: List[str] = dataclasses.field(default_factory=list)
    decls: Dict[str, VarDecl] = dataclasses.field(default_factory=dict)


def _split_top_level(text: str, sep: str = ",") -> List[str]:
    parts: List[str] = []
    cur: List[str] = []
    depth = 0
    for ch in text:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth = max(0, depth - 1)
        if ch == sep and depth == 0:
            s = "".join(cur).strip()
            if s:
                parts.append(s)
            cur = []
        else:
            cur.append(ch)
    s = "".join(cur).strip()
    if s:
        parts.append(s)
    return parts


def _strip_fortran_comment(line: str) -> str:
    in_sq = False
    in_dq = False
    for idx, ch in enumerate(line):
        if ch == "'" and not in_dq:
            in_sq = not in_sq
        elif ch == '"' and not in_sq:
            in_dq = not in_dq
        elif ch == "!" and not in_sq and not in_dq:
            return line[:idx]
    return line


def _join_fortran_lines(raw_lines: List[str], strip_directive_prefix: Optional[str] = None) -> List[str]:
    """Join Fortran `&` continuation lines and strip `!` comments."""
    joined: List[str] = []
    buf = ""
    continuing = False
    for raw in raw_lines:
        s = raw.strip()
        if strip_directive_prefix and s.lower().startswith(strip_directive_prefix):
            s = s[len(strip_directive_prefix):].strip()
        else:
            s = _strip_fortran_comment(s).strip()
        if not s:
            if not continuing:
                continue
            else:
                continue
        if continuing and s.startswith("&"):
            s = s[1:].strip()
        has_cont = s.endswith("&")
        if has_cont:
            s = s[:-1].rstrip()
        if continuing:
            buf = (buf + " " + s).strip()
        else:
            buf = s
        continuing = has_cont
        if not continuing and buf:
            joined.append(buf)
            buf = ""
    if buf:
        joined.append(buf)
    return joined


def _parse_clauses(clause_str: str) -> Dict[str, str]:
    """Parse OpenMP-style `key(val)` clauses from directive text."""
    out: Dict[str, str] = {}
    i = 0
    n = len(clause_str)
    while i < n:
        while i < n and clause_str[i].isspace():
            i += 1
        if i >= n:
            break
        m = re.match(r"([A-Za-z_]\w*)\s*\(", clause_str[i:])
        if m:
            key = m.group(1).lower()
            start = i + m.end()
            depth = 1
            j = start
            while j < n and depth > 0:
                if clause_str[j] == "(":
                    depth += 1
                elif clause_str[j] == ")":
                    depth -= 1
                j += 1
            val = clause_str[start : j - 1].strip()
            out[key] = val
            i = j
        else:
            m2 = re.match(r"([A-Za-z_]\w*)", clause_str[i:])
            if m2:
                out[m2.group(1).lower()] = ""
                i += m2.end()
            else:
                i += 1
    return out


def parse_proc_decls(lines: List[str], target_line: int) -> Dict[str, VarDecl]:
    """Collect type/shape declarations visible at target_line inside its enclosing procedure."""
    start = 0
    proc_re = re.compile(r"^\s*(?:pure\s+|elemental\s+|recursive\s+)?(?:subroutine|function|program)\b", re.I)
    for idx in range(target_line, -1, -1):
        if proc_re.match(lines[idx]):
            start = idx
            break
    # Also scan module-level decls before `contains` if any
    header_stmts = _join_fortran_lines(lines[start:target_line])
    decls: Dict[str, VarDecl] = {}
    for stmt in header_stmts:
        if "::" not in stmt:
            continue
        lhs, rhs = stmt.split("::", 1)
        lhs_low = lhs.strip().lower()
        if lhs_low.startswith("real"):
            kind = "f32"
        elif lhs_low.startswith("integer"):
            kind = "i32"
        else:
            continue

        # Check optional dimension(...) attribute on type side
        attr_dims: List[str] = []
        m_dim = re.search(r"dimension\s*\(([^)]+)\)", lhs_low)
        if m_dim:
            attr_dims = [d.strip() for d in m_dim.group(1).split(",")]

        for item in _split_top_level(rhs, ","):
            # Strip initialization `= ...`
            item_no_init = item.split("=", 1)[0].strip()
            m_var = re.fullmatch(r"([A-Za-z_]\w*)(?:\s*\(([^)]+)\))?", item_no_init)
            if not m_var:
                continue
            vname = m_var.group(1)
            vdims = [d.strip() for d in m_var.group(2).split(",")] if m_var.group(2) else list(attr_dims)
            if not vdims:
                shape = "scalar"
            elif len(vdims) == 1:
                if vdims[0] == "4":
                    shape = "vec4"
                elif vdims[0] == "3":
                    shape = "vec3"
                else:
                    shape = "arr_scalar"
            elif len(vdims) == 2:
                if vdims[0] == "4" and vdims[1] == "4":
                    shape = "mat4"
                elif vdims[0] == "3" and vdims[1] == "3":
                    shape = "mat3"
                elif vdims[0] == "4":
                    shape = "arr_i32_vec4" if kind == "i32" else "arr_vec4"
                elif vdims[0] == "3":
                    shape = "arr_vec3"
                else:
                    shape = "arr2d"
            else:
                shape = "arr"
            decls[vname.lower()] = VarDecl(name=vname, kind=kind, shape=shape, raw_dims=vdims)
    return decls


def find_directives(source: str, start_kid: int = 1) -> List[DirectiveBlock]:
    lines = source.splitlines()
    blocks: List[DirectiveBlock] = []
    n = len(lines)
    i = 0
    kid = start_kid

    start_re = re.compile(r"^\s*!\$vu([01])\s+(simd|parallel\s+do)\b(.*)$", re.I)
    end0_re = re.compile(r"^\s*!\$vu0\s+end\s+simd\b", re.I)
    end1_re = re.compile(r"^\s*!\$vu1\s+end\s+parallel\s+do\b", re.I)

    while i < n:
        m = start_re.match(lines[i])
        if not m:
            i += 1
            continue
        tier_num = m.group(1)
        tier = f"vu{tier_num}"
        first_rest = m.group(3).strip()

        # Gather directive continuation lines
        dir_chunks = [first_rest]
        j = i
        while lines[j].rstrip().endswith("&"):
            j += 1
            if j >= n:
                raise ValueError(f"Unterminated !$vu{tier_num} directive continuation at line {i + 1}")
            nxt = lines[j].strip()
            pref = f"!$vu{tier_num}"
            if nxt.lower().startswith(pref):
                nxt = nxt[len(pref):].strip()
            if nxt.startswith("&"):
                nxt = nxt[1:].strip()
            dir_chunks.append(nxt)

        dir_joined = " ".join(c.rstrip("&").strip() for c in dir_chunks).strip()
        clauses = _parse_clauses(dir_joined)

        # Find matching end directive
        end_idx = None
        end_re = end0_re if tier == "vu0" else end1_re
        for k in range(j + 1, n):
            if end_re.match(lines[k]):
                end_idx = k
                break
        if end_idx is None:
            raise ValueError(f"Missing !$vu{tier_num} end directive for block starting at line {i + 1}")

        # Join body statements inside the directive block
        stmts = _join_fortran_lines(lines[j + 1 : end_idx])
        if len(stmts) < 3:
            raise ValueError(f"!$vu{tier_num} block at line {i + 1} must wrap a DO loop")

        m_do = re.fullmatch(r"do\s+([A-Za-z_]\w*)\s*=\s*(.+?)\s*,\s*(.+)", stmts[0], re.I)
        if not m_do:
            raise ValueError(f"Expected DO loop immediately after !$vu{tier_num} at line {i + 1}, got: {stmts[0]}")
        if not re.fullmatch(r"end\s*do", stmts[-1], re.I):
            raise ValueError(f"Expected END DO before !$vu{tier_num} end at line {end_idx + 1}, got: {stmts[-1]}")

        loop_var = m_do.group(1)
        loop_start = m_do.group(2).strip()
        loop_end = m_do.group(3).strip()
        body_stmts = stmts[1:-1]

        def _list_arg(key: str) -> List[str]:
            raw = clauses.get(key, "")
            return [x.strip() for x in raw.split(",") if x.strip()]

        batch_size = int(clauses.get("batch", "84") or "84")
        prim_name = (clauses.get("prim", "triangle_gouraud") or "triangle_gouraud").strip().lower()
        if prim_name not in PRIM_MAP:
            raise ValueError(f"Unknown VU1 prim '{prim_name}'. Supported: {sorted(PRIM_MAP.keys())}")

        kick_rgbaq = None
        kick_xyz2 = None
        if "kick" in clauses and clauses["kick"]:
            for kv in clauses["kick"].split(","):
                if "=" in kv:
                    kk, vv = [p.strip() for p in kv.split("=", 1)]
                    if kk.lower() in ("rgbaq", "rgba", "col"):
                        kick_rgbaq = vv
                    elif kk.lower() in ("xyz2", "xyz", "pos"):
                        kick_xyz2 = vv

        decls = parse_proc_decls(lines, i)
        blocks.append(
            DirectiveBlock(
                tier=tier,
                kernel_id=kid,
                start_line=i,
                end_line=end_idx,
                loop_var=loop_var,
                loop_start=loop_start,
                loop_end=loop_end,
                uniforms=_list_arg("uniform"),
                ins=_list_arg("in"),
                outs=_list_arg("out"),
                inouts=_list_arg("inout"),
                batch_size=batch_size,
                prim_name=prim_name,
                kick_rgbaq=kick_rgbaq,
                kick_xyz2=kick_xyz2,
                body_stmts=body_stmts,
                decls=decls,
            )
        )
        kid += 1
        i = end_idx + 1
    return blocks


# ---------------------------------------------------------------------------
# Lightweight recursive-descent Fortran expression AST
# ---------------------------------------------------------------------------

class Expr:
    pass


@dataclasses.dataclass
class VarRef(Expr):
    name: str
    args: Optional[List[str]] = None   # subscripts or slice tokens if indexed


@dataclasses.dataclass
class LitFloat(Expr):
    val: float


@dataclasses.dataclass
class LitInt(Expr):
    val: int


@dataclasses.dataclass
class BinOp(Expr):
    op: str     # '+', '-', '*', '/', '<='
    left: Expr
    right: Expr


@dataclasses.dataclass
class UnaryOp(Expr):
    op: str     # '-'
    operand: Expr


@dataclasses.dataclass
class CallExpr(Expr):
    func: str
    args: List[Expr]


def _tokenize_expr(s: str) -> List[Tuple[str, str]]:
    tokens: List[Tuple[str, str]] = []
    i = 0
    n = len(s)
    while i < n:
        if s[i].isspace():
            i += 1
            continue
        if s[i : i + 2] in ("<=", ">=", "==", "/="):
            tokens.append(("OP", s[i : i + 2]))
            i += 2
            continue
        if s[i] in "+-*/(),:":
            tokens.append((s[i], s[i]))
            i += 1
            continue
        # Float or int literal (handle Fortran kind suffix e.g. 1.0_c_float or 16.0_real32)
        m_num = re.match(r"(?:\d+\.\d*|\.\d+|\d+)(?:[eEdD][+-]?\d+)?(?:_[A-Za-z0-9_]+)?", s[i:])
        if m_num:
            raw = m_num.group(0)
            core = raw.split("_", 1)[0].replace("d", "e").replace("D", "e")
            if "." in core or "e" in core.lower():
                tokens.append(("FLOAT", core))
            else:
                tokens.append(("INT", core))
            i += len(raw)
            continue
        m_id = re.match(r"[A-Za-z_]\w*", s[i:])
        if m_id:
            tokens.append(("ID", m_id.group(0)))
            i += len(m_id.group(0))
            continue
        raise ValueError(f"Unexpected character in Fortran expression: '{s[i:]}' in '{s}'")
    return tokens


class _ExprParser:
    def __init__(self, text: str, known_funcs: Optional[set] = None):
        self.toks = _tokenize_expr(text)
        self.pos = 0
        self.known_funcs = known_funcs or {
            "matmul", "dot_product", "max", "min", "abs", "int", "merge", "all", "sqrt"
        }

    def peek(self) -> Optional[Tuple[str, str]]:
        return self.toks[self.pos] if self.pos < len(self.toks) else None

    def consume(self, kind: Optional[str] = None) -> Tuple[str, str]:
        t = self.peek()
        if t is None:
            raise ValueError("Unexpected end of expression")
        if kind and t[0] != kind:
            raise ValueError(f"Expected {kind}, got {t}")
        self.pos += 1
        return t

    def parse(self) -> Expr:
        e = self.parse_cmp()
        if self.pos != len(self.toks):
            raise ValueError(f"Trailing tokens in expression: {self.toks[self.pos:]}")
        return e

    def parse_cmp(self) -> Expr:
        left = self.parse_add()
        while self.peek() and self.peek()[0] == "OP":
            op = self.consume("OP")[1]
            right = self.parse_add()
            left = BinOp(op, left, right)
        return left

    def parse_add(self) -> Expr:
        left = self.parse_mul()
        while self.peek() and self.peek()[0] in ("+", "-"):
            op = self.consume()[0]
            right = self.parse_mul()
            left = BinOp(op, left, right)
        return left

    def parse_mul(self) -> Expr:
        left = self.parse_unary()
        while self.peek() and self.peek()[0] in ("*", "/"):
            op = self.consume()[0]
            right = self.parse_unary()
            left = BinOp(op, left, right)
        return left

    def parse_unary(self) -> Expr:
        if self.peek() and self.peek()[0] in ("+", "-"):
            op = self.consume()[0]
            operand = self.parse_unary()
            return operand if op == "+" else UnaryOp("-", operand)
        return self.parse_primary()

    def _raw_balanced_parens(self) -> List[str]:
        self.consume("(")
        args: List[str] = []
        cur: List[str] = []
        depth = 0
        while True:
            t = self.peek()
            if t is None:
                raise ValueError("Unclosed '('")
            if t[0] == "(":
                depth += 1
                cur.append("(")
                self.consume()
            elif t[0] == ")":
                if depth == 0:
                    self.consume(")")
                    s = "".join(cur).strip()
                    if s:
                        args.append(s)
                    return args
                depth -= 1
                cur.append(")")
                self.consume()
            elif t[0] == "," and depth == 0:
                args.append("".join(cur).strip())
                cur = []
                self.consume()
            else:
                cur.append(t[1])
                self.consume()

    def parse_primary(self) -> Expr:
        t = self.peek()
        if t is None:
            raise ValueError("Unexpected end of expression")
        if t[0] == "(":
            self.consume("(")
            inner = self.parse_cmp()
            self.consume(")")
            return inner
        if t[0] == "FLOAT":
            self.consume()
            return LitFloat(float(t[1]))
        if t[0] == "INT":
            self.consume()
            return LitInt(int(t[1]))
        if t[0] == "ID":
            ident = self.consume()[1]
            if self.peek() and self.peek()[0] == "(":
                if ident.lower() in self.known_funcs:
                    self.consume("(")
                    cargs: List[Expr] = []
                    if not (self.peek() and self.peek()[0] == ")"):
                        cargs.append(self.parse_cmp())
                        while self.peek() and self.peek()[0] == ",":
                            self.consume(",")
                            cargs.append(self.parse_cmp())
                    self.consume(")")
                    return CallExpr(ident.lower(), cargs)
                else:
                    sub_args = self._raw_balanced_parens()
                    return VarRef(ident, sub_args)
            return VarRef(ident, None)
        raise ValueError(f"Unexpected token in primary: {t}")


def parse_expr(text: str) -> Expr:
    return _ExprParser(text).parse()


def _parse_assign(stmt: str) -> Tuple[VarRef, Expr]:
    lhs_s, rhs_s = stmt.split("=", 1)
    lhs = parse_expr(lhs_s.strip())
    if not isinstance(lhs, VarRef):
        raise ValueError(f"Expected assignable LHS, got {lhs_s}")
    return lhs, parse_expr(rhs_s.strip())


# ---------------------------------------------------------------------------
# Tier 1: !$vu0 simd -> EE COP2 C compiler
# ---------------------------------------------------------------------------

def _c_arg_order(block: DirectiveBlock) -> List[Tuple[str, VarDecl, str]]:
    """Return ordered list of (var_name, decl, role) for kernel C/Fortran signature."""
    seen = set()
    args: List[Tuple[str, VarDecl, str]] = []
    for role, lst in (("uniform", block.uniforms), ("in", block.ins), ("inout", block.inouts), ("out", block.outs)):
        for name in lst:
            k = name.lower()
            if k in seen:
                continue
            seen.add(k)
            decl = block.decls.get(k)
            if decl is None:
                decl = VarDecl(name=name, kind="f32", shape="vec4" if role == "uniform" else "arr_vec4")
            args.append((name, decl, role))
    return args


def compile_vu0_c_kernel(block: DirectiveBlock) -> Tuple[str, str]:
    """Compile a !$vu0 simd block to C (EE COP2 + portable fallback) and return (fn_name, c_source)."""
    fn_name = f"ps2_vu0_omp_k{block.kernel_id}"
    ordered = _c_arg_order(block)
    lvar = block.loop_var.lower()

    # C parameter list
    c_params = ["int32_t n_iters"]
    for name, decl, role in ordered:
        if role == "uniform" and decl.shape == "scalar":
            c_params.append(f"float {name}")
        elif decl.kind == "i32":
            c_params.append(f"int32_t * restrict {name}" if role != "in" else f"const int32_t * restrict {name}")
        else:
            c_params.append(f"float * restrict {name}" if role != "in" else f"const float * restrict {name}")

    # Emit EE COP2 inline asm body inside the loop
    # Registers: $vf1..$vf14 for uniforms/splats, $vf16..$vf30 for loop locals/temps
    reg_counter = 1
    u_regs: Dict[str, object] = {}  # name_low -> reg_id or [reg_id x 4]
    preload_c: List[str] = []
    preload_asm: List[str] = []

    def alloc_u() -> int:
        nonlocal reg_counter
        r = reg_counter
        reg_counter += 1
        if r >= 15:
            raise ValueError(f"{fn_name}: too many uniforms for VU0 COP2 register allocation")
        return r

    for name, decl, role in ordered:
        if role != "uniform":
            continue
        k = name.lower()
        if decl.shape == "mat4":
            rs = [alloc_u(), alloc_u(), alloc_u(), alloc_u()]
            u_regs[k] = rs
            preload_c.append(f"float _u_{name}[16] __attribute__((aligned(16)));")
            preload_c.append(f"memcpy(_u_{name}, {name}, 16 * sizeof(float));")
            for idx_col, rr in enumerate(rs):
                preload_asm.append(f'"lqc2 $vf{rr}, {idx_col * 16}(%[u_{name}])\\n\\t"')
        elif decl.shape == "scalar":
            r = alloc_u()
            u_regs[k] = r
            preload_c.append(f"float _u_{name}[4] __attribute__((aligned(16))) = {{{name}, {name}, {name}, {name}}};")
            preload_asm.append(f'"lqc2 $vf{r}, 0(%[u_{name}])\\n\\t"')
        else:
            r = alloc_u()
            u_regs[k] = r
            preload_c.append(f"float _u_{name}[4] __attribute__((aligned(16)));")
            preload_c.append(f"memcpy(_u_{name}, {name}, 4 * sizeof(float));")
            preload_asm.append(f'"lqc2 $vf{r}, 0(%[u_{name}])\\n\\t"')

    local_regs: Dict[str, int] = {}
    array_regs: Dict[str, int] = {}
    next_lreg = 16

    def alloc_l() -> int:
        nonlocal next_lreg
        r = next_lreg
        next_lreg += 1
        if r > 30:
            raise ValueError(f"{fn_name}: too many vector temporaries in !$vu0 simd loop")
        return r

    # Pre-assign registers for arr_vec4 in / inout / out arrays
    arr_names = [(name, decl, role) for name, decl, role in ordered if role != "uniform"]
    iter_loads: List[str] = []
    iter_stores: List[str] = []
    for name, decl, role in arr_names:
        r = alloc_l()
        array_regs[name.lower()] = r
        if role in ("in", "inout"):
            iter_loads.append(f'"lqc2 $vf{r}, 0(%[p_{name}])\\n\\t"')
        if role in ("out", "inout"):
            iter_stores.append(f'"sqc2 $vf{r}, 0(%[p_{name}])\\n\\t"')

    cop2_insns: List[str] = []

    def lower_vu0_expr(e: Expr, target_reg: Optional[int] = None) -> int:
        if isinstance(e, VarRef):
            k = e.name.lower()
            if e.args:
                if len(e.args) == 2 and e.args[0] == ":" and e.args[1].lower() == lvar and k in array_regs:
                    r = array_regs[k]
                    if target_reg is not None and target_reg != r:
                        cop2_insns.append(f'"vadd.xyzw $vf{target_reg}, $vf{r}, $vf0\\n\\t"')
                        return target_reg
                    return r
                raise ValueError(f"{fn_name}: unsupported VU0 array indexing: {e}")
            if k in u_regs:
                r = u_regs[k]
                if not isinstance(r, int):
                    raise ValueError(f"{fn_name}: matrix '{e.name}' used where vector expected")
                if target_reg is not None and target_reg != r:
                    cop2_insns.append(f'"vadd.xyzw $vf{target_reg}, $vf{r}, $vf0\\n\\t"')
                    return target_reg
                return r
            if k in local_regs:
                r = local_regs[k]
                if target_reg is not None and target_reg != r:
                    cop2_insns.append(f'"vadd.xyzw $vf{target_reg}, $vf{r}, $vf0\\n\\t"')
                    return target_reg
                return r
            raise ValueError(f"{fn_name}: unknown variable '{e.name}' in !$vu0 simd")

        if isinstance(e, (LitFloat, LitInt)):
            # Materialize scalar literal into a splatted uniform-style vector if needed
            val = float(e.val)
            lit_key = f"_lit_{len(preload_c)}"
            r = alloc_u()
            preload_c.append(f"float {lit_key}[4] __attribute__((aligned(16))) = {{{val:.9g}f, {val:.9g}f, {val:.9g}f, {val:.9g}f}};")
            preload_asm.append(f'"lqc2 $vf{r}, 0(%[{lit_key}])\\n\\t"')
            u_regs[lit_key] = r
            dst = target_reg if target_reg is not None else r
            if dst != r:
                cop2_insns.append(f'"vmulx.xyzw $vf{dst}, $vf{r}, $vf0w\\n\\t"')  # copy via mul by 1
            return dst

        if isinstance(e, UnaryOp) and e.op == "-":
            sr = lower_vu0_expr(e.operand)
            dst = target_reg if target_reg is not None else alloc_l()
            cop2_insns.append(f'"vsub.xyzw $vf{dst}, $vf0, $vf{sr}\\n\\t"')
            return dst

        if isinstance(e, CallExpr):
            if e.func == "matmul" and len(e.args) == 2 and isinstance(e.args[0], VarRef):
                mk = e.args[0].name.lower()
                if mk not in u_regs or not isinstance(u_regs[mk], list):
                    raise ValueError(f"{fn_name}: matmul expects mat4 uniform, got {e.args[0]}")
                mcols = u_regs[mk]
                vr = lower_vu0_expr(e.args[1])
                dst = target_reg if target_reg is not None else alloc_l()
                cop2_insns.append(f'"vmulax.xyzw $ACC, $vf{mcols[0]}, $vf{vr}x\\n\\t"')
                cop2_insns.append(f'"vmadday.xyzw $ACC, $vf{mcols[1]}, $vf{vr}y\\n\\t"')
                cop2_insns.append(f'"vmaddaz.xyzw $ACC, $vf{mcols[2]}, $vf{vr}z\\n\\t"')
                cop2_insns.append(f'"vmaddw.xyzw $vf{dst}, $vf{mcols[3]}, $vf{vr}w\\n\\t"')
                return dst
            if e.func in ("max", "min") and len(e.args) == 2:
                rl = lower_vu0_expr(e.args[0])
                rr = lower_vu0_expr(e.args[1])
                dst = target_reg if target_reg is not None else alloc_l()
                op = "vmax" if e.func == "max" else "vmin"
                cop2_insns.append(f'"{op}.xyzw $vf{dst}, $vf{rl}, $vf{rr}\\n\\t"')
                return dst
            if e.func == "abs" and len(e.args) == 1:
                sr = lower_vu0_expr(e.args[0])
                dst = target_reg if target_reg is not None else alloc_l()
                cop2_insns.append(f'"vabs.xyzw $vf{dst}, $vf{sr}\\n\\t"')
                return dst
            raise ValueError(f"{fn_name}: unsupported VU0 call '{e.func}'")

        if isinstance(e, BinOp):
            rl = lower_vu0_expr(e.left)
            rr = lower_vu0_expr(e.right)
            dst = target_reg if target_reg is not None else alloc_l()
            if e.op == "+":
                cop2_insns.append(f'"vadd.xyzw $vf{dst}, $vf{rl}, $vf{rr}\\n\\t"')
            elif e.op == "-":
                cop2_insns.append(f'"vsub.xyzw $vf{dst}, $vf{rl}, $vf{rr}\\n\\t"')
            elif e.op == "*":
                cop2_insns.append(f'"vmul.xyzw $vf{dst}, $vf{rl}, $vf{rr}\\n\\t"')
            else:
                raise ValueError(f"{fn_name}: unsupported VU0 operator '{e.op}'")
            return dst

        raise ValueError(f"{fn_name}: unsupported VU0 expression: {e}")

    # Translate body statements
    for stmt in block.body_stmts:
        saved_next = next_lreg
        lhs, rhs = _parse_assign(stmt)
        lk = lhs.name.lower()
        if lhs.args:
            if len(lhs.args) == 2 and lhs.args[0] == ":" and lhs.args[1].lower() == lvar and lk in array_regs:
                treg = array_regs[lk]
            else:
                raise ValueError(f"{fn_name}: unsupported VU0 LHS indexing: {stmt}")
        else:
            if lk not in local_regs:
                local_regs[lk] = alloc_l()
                saved_next = next_lreg  # preserve newly bound loop local register
            treg = local_regs[lk]
        res_reg = lower_vu0_expr(rhs, target_reg=treg)
        if res_reg != treg:
            cop2_insns.append(f'"vmulx.xyzw $vf{treg}, $vf{res_reg}, $vf0w\\n\\t"')
        next_lreg = saved_next

    # Build C function with EE fast path (16-byte aligned) and aligned-copy fallback + portable host fallback
    c_lines: List[str] = []
    c_lines.append(f"void {fn_name}({', '.join(c_params)}) {{")
    c_lines.append("  if (n_iters <= 0) return;")
    c_lines.append("#ifdef _EE")
    for pl in preload_c:
        c_lines.append(f"  {pl}")

    # Load preloaded uniforms once
    if preload_asm:
        in_ops = []
        for name, decl, role in ordered:
            if role == "uniform":
                in_ops.append(f'[u_{name}] "r" (_u_{name})')
        # Add any literal uniforms
        for k, v in u_regs.items():
            if k.startswith("_lit_") and isinstance(v, int):
                in_ops.append(f'[{k}] "r" ({k})')
        c_lines.append("  __asm__ __volatile__(")
        for aln in preload_asm:
            c_lines.append(f"    {aln}")
        c_lines.append(f"    : : {', '.join(in_ops)} : \"memory\");")

    align_cond = " || ".join(f"(((uintptr_t){name} & 15u) != 0)" for name, _, _ in arr_names)
    c_lines.append(f"  int _unaligned = ({align_cond if align_cond else '0'});")
    c_lines.append("  if (!_unaligned) {")
    c_lines.append("    for (int32_t _i = 0; _i < n_iters; ++_i) {")
    for name, decl, role in arr_names:
        qual = "const " if role == "in" else ""
        c_lines.append(f"      {qual}float *_p_{name} = {name} + _i * 4;")
    asm_ops = [f'[p_{name}] "r" (_p_{name})' for name, _, _ in arr_names]
    c_lines.append("      __asm__ __volatile__(")
    for aln in iter_loads + cop2_insns + iter_stores:
        c_lines.append(f"        {aln}")
    c_lines.append(f"        : : {', '.join(asm_ops)} : \"memory\");")
    c_lines.append("    }")
    c_lines.append("  } else {")
    for name, _, _ in arr_names:
        c_lines.append(f"    float _tmp_{name}[4] __attribute__((aligned(16)));")
    c_lines.append("    for (int32_t _i = 0; _i < n_iters; ++_i) {")
    for name, _, role in arr_names:
        if role in ("in", "inout"):
            c_lines.append(f"      memcpy(_tmp_{name}, {name} + _i * 4, 4 * sizeof(float));")
    asm_tmp_ops = [f'[p_{name}] "r" (_tmp_{name})' for name, _, _ in arr_names]
    c_lines.append("      __asm__ __volatile__(")
    for aln in iter_loads + cop2_insns + iter_stores:
        c_lines.append(f"        {aln}")
    c_lines.append(f"        : : {', '.join(asm_tmp_ops)} : \"memory\");")
    for name, _, role in arr_names:
        if role in ("out", "inout"):
            c_lines.append(f"      memcpy({name} + _i * 4, _tmp_{name}, 4 * sizeof(float));")
    c_lines.append("    }")
    c_lines.append("  }")

    c_lines.append("#else")
    # Portable scalar C fallback (for host testing of C layer)
    c_lines.extend(_emit_portable_c_fallback(block, ordered))
    c_lines.append("#endif")
    c_lines.append("}")
    return fn_name, "\n".join(c_lines)


def _emit_portable_c_fallback(block: DirectiveBlock, ordered: List[Tuple[str, VarDecl, str]]) -> List[str]:
    lvar = block.loop_var.lower()
    arr_set = {name.lower(): name for name, _, role in ordered if role != "uniform"}
    u_map = {name.lower(): decl for name, decl, role in ordered if role == "uniform"}
    locals_seen = set()

    def c_elem(e: Expr, comp: str) -> str:
        if isinstance(e, LitFloat):
            return f"{float(e.val):.9g}f"
        if isinstance(e, LitInt):
            return f"{float(e.val):.1f}f"
        if isinstance(e, VarRef):
            k = e.name.lower()
            if e.args:
                return f"{e.name}[_i * 4 + {comp}]"
            if k in u_map:
                if u_map[k].shape == "scalar":
                    return e.name
                return f"{e.name}[{comp}]"
            return f"_{e.name}[{comp}]"
        if isinstance(e, UnaryOp) and e.op == "-":
            return f"(-{c_elem(e.operand, comp)})"
        if isinstance(e, BinOp):
            return f"({c_elem(e.left, comp)} {e.op} {c_elem(e.right, comp)})"
        if isinstance(e, CallExpr):
            if e.func == "max" and len(e.args) == 2:
                a, b = c_elem(e.args[0], comp), c_elem(e.args[1], comp)
                return f"(({a}) > ({b}) ? ({a}) : ({b}))"
            if e.func == "min" and len(e.args) == 2:
                a, b = c_elem(e.args[0], comp), c_elem(e.args[1], comp)
                return f"(({a}) < ({b}) ? ({a}) : ({b}))"
            if e.func == "abs" and len(e.args) == 1:
                a = c_elem(e.args[0], comp)
                return f"fabsf({a})"
            if e.func == "matmul" and len(e.args) == 2 and isinstance(e.args[0], VarRef):
                m = e.args[0].name
                terms = [f"{m}[{c}*4 + {comp}] * ({c_elem(e.args[1], str(c))})" for c in range(4)]
                return "(" + " + ".join(terms) + ")"
        return "0.0f"

    out: List[str] = ["  for (int32_t _i = 0; _i < n_iters; ++_i) {"]
    for stmt in block.body_stmts:
        lhs, rhs = _parse_assign(stmt)
        lk = lhs.name.lower()
        if not lhs.args and lk not in arr_set and lk not in locals_seen:
            locals_seen.add(lk)
            out.append(f"    float _{lhs.name}[4];")
        tmp_exprs = [c_elem(rhs, str(c)) for c in range(4)]
        if lhs.args and lk in arr_set:
            out.append(f"    float _res_{lk}[4] = {{{', '.join(tmp_exprs)}}};")
            out.append(f"    memcpy({lhs.name} + _i * 4, _res_{lk}, 4 * sizeof(float));")
        else:
            out.append(f"    float _res_{lk}[4] = {{{', '.join(tmp_exprs)}}};")
            out.append(f"    memcpy(_{lhs.name}, _res_{lk}, 4 * sizeof(float));")
    out.append("  }")
    return out


# ---------------------------------------------------------------------------
# Tier 2: !$vu1 parallel do -> VSM compiler (assembled & scheduled by vu1-asm)
# ---------------------------------------------------------------------------

def _is_xyz_slice(v: Expr) -> Optional[str]:
    if isinstance(v, VarRef) and v.args and len(v.args) == 1 and v.args[0].replace(" ", "") == "1:3":
        return v.name
    return None


def _is_comp_idx(v: Expr) -> Optional[Tuple[str, str]]:
    if isinstance(v, VarRef) and v.args and len(v.args) == 1 and v.args[0].strip() in ("1", "2", "3", "4"):
        comp = {"1": "x", "2": "y", "3": "z", "4": "w"}[v.args[0].strip()]
        return v.name, comp
    return None


def _collect_scalar_madd_chain(e: Expr) -> Optional[Tuple[Expr, List[Tuple[Expr, Expr]]]]:
    """Recognize `base + v1*s1 + v2*s2 + ...` for ACC mulaw/maddax/maddx generation."""
    if not isinstance(e, BinOp) or e.op != "+":
        return None
    terms: List[Expr] = []

    def flatten(node: Expr):
        if isinstance(node, BinOp) and node.op == "+":
            flatten(node.left)
            flatten(node.right)
        else:
            terms.append(node)

    flatten(e)
    base: Optional[Expr] = None
    prods: List[Tuple[Expr, Expr]] = []
    for t in terms:
        if isinstance(t, BinOp) and t.op == "*":
            prods.append((t.left, t.right))
        elif base is None:
            base = t
        else:
            return None
    if base is not None and prods:
        return base, prods
    return None


def compile_vu1_kernel(block: DirectiveBlock) -> Tuple[str, List[int], List[str], List[Tuple[str, VarDecl, str]], int, List[str]]:
    """
    Compile `!$vu1 parallel do` loop body to VSM + assembled 64-bit words.
    Returns (fn_name, words64, listing, ordered_args, u_qwords, scalar_uniforms).
    """
    fn_name = f"ps2_vu1_omp_k{block.kernel_id}"
    ordered = _c_arg_order(block)
    lvar = block.loop_var.lower()

    # Allocate uniform slots starting at VU1_MEM[0] -> VF01..VF(U)
    vf_next = 1
    u_vf: Dict[str, object] = {}  # name_low -> "VFxx" or ["VFxx", ...]
    u_qwords = 0
    scalar_uniforms: List[str] = []

    for name, decl, role in ordered:
        if role != "uniform":
            continue
        k = name.lower()
        if decl.shape == "mat4":
            regs = [f"VF{vf_next + m:02d}" for m in range(4)]
            u_vf[k] = regs
            vf_next += 4
            u_qwords += 4
        elif decl.shape == "mat3":
            regs = [f"VF{vf_next + m:02d}" for m in range(3)]
            u_vf[k] = regs
            vf_next += 3
            u_qwords += 3
        else:
            u_vf[k] = f"VF{vf_next:02d}"
            if decl.shape == "scalar":
                scalar_uniforms.append(name)
            vf_next += 1
            u_qwords += 1

    if vf_next > 20:
        raise ValueError(f"{fn_name}: too many uniforms ({vf_next - 1} regs > 19)")

    # Assign SoA input streams to VI03..VI05 (starting from VI03; VI02=iBase)
    in_arrays = [name for name, decl, role in ordered if role == "in"]
    if len(in_arrays) > 4:
        raise ValueError(f"{fn_name}: supports up to 4 SoA input arrays, got {len(in_arrays)}")

    in_vi: Dict[str, str] = {}
    in_vf: Dict[str, str] = {}
    for idx, name in enumerate(in_arrays):
        in_vi[name.lower()] = f"VI{3 + idx:02d}"
        in_vf[name.lower()] = f"VF{vf_next:02d}"
        vf_next += 1

    # Output stream register is VI06; XGKICK start address is VI08; vertex loop end counter is VI07
    out_vi = f"VI{3 + len(in_arrays):02d}"
    vloop_cnt_vi = f"VI{4 + len(in_arrays):02d}"
    kick_vi = f"VI{5 + len(in_arrays):02d}"

    # Local VF pool starting at vf_next..31
    local_vf: Dict[str, str] = {}
    scalar_vf_x: set = set()   # local VF names holding scalar result in .x lane
    q_vars: set = set()        # variable names bound to hardware Q register
    clip_vars: Dict[str, str] = {}  # clip_expr or output var -> VI01 ADC register

    temp_next = vf_next + 4

    def get_local(name_low: str) -> str:
        nonlocal vf_next, temp_next
        if name_low not in local_vf:
            if vf_next >= 31:
                raise ValueError(f"{fn_name}: ran out of VF registers in VU1 kernel")
            local_vf[name_low] = f"VF{vf_next:02d}"
            vf_next += 1
            temp_next = max(temp_next, vf_next)
        return local_vf[name_low]

    def alloc_temp() -> str:
        nonlocal temp_next
        if temp_next <= 31:
            r = f"VF{temp_next:02d}"
            temp_next += 1
            return r
        return "VF31"

    vsm: List[str] = [
        f"; Auto-generated VU1 kernel for !$vu1 parallel do ({fn_name})",
        ".vu",
        ".align 4",
        f"{fn_name}_start:",
    ]

    # Prologue: load matrix col 0 first, issue xtop VI02, load rest of uniforms cleanly
    vi_base = "VI02"
    first_loaded = False
    for name, decl, role in ordered:
        if role != "uniform":
            continue
        reg_entry = u_vf[name.lower()]
        regs = reg_entry if isinstance(reg_entry, list) else [reg_entry]
        for idx_r, rr in enumerate(regs):
            qw = int(rr[2:]) - 1
            vsm.append(f"  NOP  lq {rr}, {qw}(VI00)")
            if not first_loaded:
                vsm.append(f"  NOP  xtop {vi_base}")
                first_loaded = True

    vsm.append(f"  NOP  ilw.w {vloop_cnt_vi}, 0({vi_base})")
    vsm.append("  NOP  fcset 0")

    n_hdr_qw = 2
    prev_vi = None
    for idx, name in enumerate(in_arrays):
        vi = in_vi[name.lower()]
        if idx == 0:
            vsm.append(f"  NOP  iaddiu {vi}, {vi_base}, {n_hdr_qw}")
        else:
            vsm.append(f"  NOP  iadd {vi}, {prev_vi}, {vloop_cnt_vi}")
        prev_vi = vi

    vsm.append(f"  NOP  iadd {out_vi}, {prev_vi}, {vloop_cnt_vi}")
    vsm.append(f"  NOP  iadd {kick_vi}, {prev_vi}, {vloop_cnt_vi}")
    vsm.append(f"  NOP  lq VF30, 1({vi_base})")
    vsm.append(f"  NOP  iadd {vloop_cnt_vi}, {vi_base}, {vloop_cnt_vi}")
    vsm.append(f"  NOP  sqi VF30, ({out_vi}++)")

    lbl = f"{fn_name}_vloop"
    vsm.append(f"{lbl}:")

    # Per-vertex SoA loads + pointer increments
    for name in in_arrays:
        k = name.lower()
        vsm.append(f"  NOP  lq {in_vf[k]}, 0({in_vi[k]})")
    for name in in_arrays:
        vi = in_vi[name.lower()]
        vsm.append(f"  NOP  iaddiu {vi}, {vi}, 1")

    clip_emitted_on_reg: Optional[str] = None
    adc_computed = False

    def resolve_vec(e: Expr, mask: str = "") -> Tuple[str, str]:
        """Lower expression to a VF register name; returns (vf_reg, suffix_hint)."""
        nonlocal temp_next
        if isinstance(e, VarRef):
            k = e.name.lower()
            if e.args:
                # arr(:, i) or arr(1:3, i) -> loaded SoA VF reg
                if len(e.args) == 2 and e.args[0].replace(" ", "") in (":", "1:3") and e.args[1].lower() == lvar and k in in_vf:
                    return in_vf[k], ""
                if len(e.args) == 1 and e.args[0].replace(" ", "") == "1:3":
                    if k in local_vf:
                        return local_vf[k], ".xyz"
                    if k in u_vf and isinstance(u_vf[k], str):
                        return u_vf[k], ".xyz"
                comp = _is_comp_idx(e)
                if comp and comp[0].lower() in local_vf:
                    return local_vf[comp[0].lower()], comp[1]
                if comp and comp[0].lower() in u_vf and isinstance(u_vf[comp[0].lower()], str):
                    return u_vf[comp[0].lower()], comp[1]
            if k in u_vf:
                r = u_vf[k]
                if isinstance(r, str):
                    return r, ("x" if k in scalar_uniforms else "")
            if k in local_vf:
                return local_vf[k], ("x" if k in scalar_vf_x else "")
            raise ValueError(f"{fn_name}: unknown vector operand '{e.name}'")

        if isinstance(e, CallExpr):
            dst = alloc_temp()
            compile_call_to_reg(e, dst, mask)
            return dst, ""

        if isinstance(e, BinOp):
            dst = alloc_temp()
            compile_expr_to_reg(e, dst, mask)
            return dst, ""

        raise ValueError(f"{fn_name}: unsupported vector expression {e}")

    def compile_call_to_reg(e: CallExpr, dst: str, mask: str):
        nonlocal clip_emitted_on_reg
        fn = e.func
        if fn == "matmul" and len(e.args) == 2:
            mat_expr, vec_expr = e.args
            if isinstance(mat_expr, VarRef):
                mk = mat_expr.name.lower()
                mcols = u_vf.get(mk)
                if not isinstance(mcols, list):
                    raise ValueError(f"{fn_name}: matmul expects matrix uniform '{mat_expr.name}'")
                vr, _ = resolve_vec(vec_expr)
                is_3 = len(mcols) == 3 or (mat_expr.args is not None and any("1:3" in a for a in mat_expr.args)) or (_is_xyz_slice(vec_expr) is not None)
                if is_3 or len(mcols) == 3:
                    vsm.append(f"  mulax.xyz ACC, {mcols[0]}, {vr}x  NOP")
                    vsm.append(f"  madday.xyz ACC, {mcols[1]}, {vr}y  NOP")
                    vsm.append(f"  maddz.xyz {dst}, {mcols[2]}, {vr}z  NOP")
                else:
                    vsm.append(f"  mulax ACC, {mcols[0]}, {vr}x  NOP")
                    vsm.append(f"  madday ACC, {mcols[1]}, {vr}y  NOP")
                    vsm.append(f"  maddaz ACC, {mcols[2]}, {vr}z  NOP")
                    vsm.append(f"  maddw {dst}, {mcols[3]}, {vr}w  NOP")
                return
        if fn == "dot_product" and len(e.args) == 2:
            ar, _ = resolve_vec(e.args[0])
            br, _ = resolve_vec(e.args[1])
            vsm.append(f"  mul.xyz {dst}, {ar}, {br}  NOP")
            vsm.append(f"  addy.x {dst}, {dst}, {dst}y  NOP")
            vsm.append(f"  addz.x {dst}, {dst}, {dst}z  NOP")
            return
        if fn == "max" and len(e.args) == 2:
            # Check max(0.0, dot_product(...))
            zero_side = None
            other_side = None
            if isinstance(e.args[0], LitFloat) and e.args[0].val == 0.0:
                zero_side, other_side = e.args[0], e.args[1]
            elif isinstance(e.args[1], LitFloat) and e.args[1].val == 0.0:
                zero_side, other_side = e.args[1], e.args[0]
            if other_side is not None and isinstance(other_side, CallExpr) and other_side.func == "dot_product":
                compile_call_to_reg(other_side, dst, ".x")
                vsm.append(f"  maxx.x {dst}, {dst}, VF00x  NOP")
                return
            ar, _ = resolve_vec(e.args[0])
            br, bsuf = resolve_vec(e.args[1])
            if bsuf in ("x", "y", "z", "w"):
                vsm.append(f"  max{bsuf}{mask} {dst}, {ar}, {br}{bsuf}  NOP")
            else:
                vsm.append(f"  max{mask} {dst}, {ar}, {br}  NOP")
            return
        if fn == "min" and len(e.args) == 2:
            ar, _ = resolve_vec(e.args[0])
            br, bsuf = resolve_vec(e.args[1])
            m = mask or ".xyzw"
            if bsuf in ("x", "y", "z", "w"):
                vsm.append(f"  mini{bsuf}{m} {dst}, {ar}, {br}{bsuf}  NOP")
            else:
                vsm.append(f"  mini{m} {dst}, {ar}, {br}  NOP")
            return
        if fn == "abs" and len(e.args) == 1:
            ar, _ = resolve_vec(e.args[0])
            vsm.append(f"  abs{mask or '.xyzw'} {dst}, {ar}  NOP")
            return
        if fn == "int" and len(e.args) == 1:
            # Look for int(expr * 16.0) -> ftoi4.xyz ; otherwise ftoi0.xyzw
            inner = e.args[0]
            if isinstance(inner, BinOp) and inner.op == "*" and (
                (isinstance(inner.right, LitFloat) and abs(inner.right.val - 16.0) < 1e-4)
                or (isinstance(inner.left, LitFloat) and abs(inner.left.val - 16.0) < 1e-4)
            ):
                base_e = inner.left if isinstance(inner.right, LitFloat) else inner.right
                sr, _ = resolve_vec(base_e, ".xyz")
                vsm.append(f"  ftoi4.xyz {dst}, {sr}  NOP")
                return
            sr, _ = resolve_vec(inner, mask)
            vsm.append(f"  ftoi0{mask or '.xyzw'} {dst}, {sr}  NOP")
            return
        raise ValueError(f"{fn_name}: unsupported VU1 call expression '{fn}'")

    def compile_expr_to_reg(e: Expr, dst: str, mask: str = ""):
        # Check scalar MADD chain: amb + c1 * nd1 + c2 * nd2
        chain = _collect_scalar_madd_chain(e)
        if chain is not None:
            base_e, prods = chain
            # Check if every product uses a scalar(.x) or Q, OR `off + (p * w_inv) * sc`
            if len(prods) == 1:
                p_l, p_r = prods[0]
                # Screen project pattern: off + (p * w_inv) * sc
                if isinstance(p_l, BinOp) and p_l.op == "*" and (
                    (isinstance(p_l.right, VarRef) and p_l.right.name.lower() in q_vars)
                    or (isinstance(p_l.left, VarRef) and p_l.left.name.lower() in q_vars)
                ):
                    p_var = p_l.left if (isinstance(p_l.right, VarRef) and p_l.right.name.lower() in q_vars) else p_l.right
                    pr, _ = resolve_vec(p_var)
                    scr, _ = resolve_vec(p_r)
                    offr, _ = resolve_vec(base_e)
                    tmp = alloc_temp()
                    vsm.append(f"  mulq.xyz {tmp}, {pr}, Q  NOP")
                    vsm.append(f"  mulaw.xyz ACC, {offr}, VF00w  NOP")
                    vsm.append(f"  madd.xyz {dst}, {tmp}, {scr}  NOP")
                    return
                if (isinstance(p_r, VarRef) and p_r.name.lower() in scalar_vf_x) or (
                    isinstance(p_l, VarRef) and p_l.name.lower() in scalar_vf_x
                ):
                    vec_e, sc_e = (p_l, p_r) if (isinstance(p_r, VarRef) and p_r.name.lower() in scalar_vf_x) else (p_r, p_l)
                    br, _ = resolve_vec(base_e)
                    vr, _ = resolve_vec(vec_e)
                    sr, _ = resolve_vec(sc_e)
                    m = mask or ".xyzw"
                    vsm.append(f"  mulaw{m} ACC, {br}, VF00w  NOP")
                    vsm.append(f"  maddx{m} {dst}, {vr}, {sr}x  NOP")
                    return
            elif len(prods) >= 2 and all(
                (isinstance(pr, VarRef) and (pr.name.lower() in scalar_vf_x or pr.name.lower() in scalar_uniforms))
                or (isinstance(pl, VarRef) and (pl.name.lower() in scalar_vf_x or pl.name.lower() in scalar_uniforms))
                for pl, pr in prods
            ):
                br, _ = resolve_vec(base_e)
                m = mask or ".xyzw"
                vsm.append(f"  mulaw{m} ACC, {br}, VF00w  NOP")
                for idx_p, (pl, pr) in enumerate(prods):
                    if isinstance(pr, VarRef) and (pr.name.lower() in scalar_vf_x or pr.name.lower() in scalar_uniforms):
                        vec_e, sc_e = pl, pr
                    else:
                        vec_e, sc_e = pr, pl
                    vr, _ = resolve_vec(vec_e)
                    sr, _ = resolve_vec(sc_e)
                    if idx_p + 1 < len(prods):
                        vsm.append(f"  maddax{m} ACC, {vr}, {sr}x  NOP")
                    else:
                        vsm.append(f"  maddx{m} {dst}, {vr}, {sr}x  NOP")
                return

        if isinstance(e, CallExpr):
            compile_call_to_reg(e, dst, mask)
            return

        if isinstance(e, BinOp):
            # p * Q
            if e.op == "*" and (
                (isinstance(e.right, VarRef) and e.right.name.lower() in q_vars)
                or (isinstance(e.left, VarRef) and e.left.name.lower() in q_vars)
            ):
                vec_e = e.left if (isinstance(e.right, VarRef) and e.right.name.lower() in q_vars) else e.right
                vr, _ = resolve_vec(vec_e)
                vsm.append(f"  mulq{mask or '.xyz'} {dst}, {vr}, Q  NOP")
                return

            ar, asuf = resolve_vec(e.left)
            br, bsuf = resolve_vec(e.right)
            m = mask or ".xyzw"
            op_map = {"+": "add", "-": "sub", "*": "mul"}
            if e.op not in op_map:
                raise ValueError(f"{fn_name}: unsupported binary operator '{e.op}'")
            mnem = op_map[e.op]
            if bsuf in ("x", "y", "z", "w"):
                vsm.append(f"  {mnem}{bsuf}{m} {dst}, {ar}, {br}{bsuf}  NOP")
            elif asuf in ("x", "y", "z", "w") and e.op in ("+", "*"):
                vsm.append(f"  {mnem}{asuf}{m} {dst}, {br}, {ar}{asuf}  NOP")
            else:
                vsm.append(f"  {mnem}{m} {dst}, {ar}, {br}  NOP")
            return

        if isinstance(e, VarRef):
            sr, ssuf = resolve_vec(e)
            if sr != dst:
                vsm.append(f"  move{mask or '.xyzw'} {dst}, {sr}  NOP")
            return

        raise ValueError(f"{fn_name}: unsupported expression on VU1: {e}")

    # Lower loop body statements
    out_rgba_name = (block.kick_rgbaq or "out_rgba").lower()
    out_xyz_name = (block.kick_xyz2 or "out_xyz").lower()

    for stmt in block.body_stmts:
        saved_temp = vf_next
        temp_next = vf_next + 4
        lhs, rhs = _parse_assign(stmt)
        lk = lhs.name.lower()

        # Check 1.0 / v(4) -> hardware DIV Q, VF00w, Vw
        if (
            isinstance(rhs, BinOp)
            and rhs.op == "/"
            and isinstance(rhs.left, LitFloat)
            and abs(rhs.left.val - 1.0) < 1e-6
        ):
            comp = _is_comp_idx(rhs.right)
            if comp is not None:
                vname, fld = comp
                vr = local_vf.get(vname.lower()) or u_vf.get(vname.lower())
                if not isinstance(vr, str):
                    raise ValueError(f"{fn_name}: unknown divisor vector '{vname}'")
                q_vars.add(lk)
                if clip_emitted_on_reg is None:
                    vsm.append(f"  clipw.xyz {vr}xyz, {vr}w  NOP")
                    clip_emitted_on_reg = vr
                vsm.append(f"  NOP  div Q, VF00w, {vr}{fld}")
                continue

        # Check output kick stores
        if lhs.args and lk == out_rgba_name:
            tmp_c = alloc_temp()
            compile_expr_to_reg(rhs, tmp_c, ".xyzw")
            vsm.append(f"  NOP  sq {tmp_c}, 0({out_vi})")
            continue

        if lhs.args and lk == out_xyz_name:
            if len(lhs.args) == 2 and lhs.args[0].replace(" ", "") == "1:3":
                tmp_xyz = alloc_temp()
                compile_expr_to_reg(rhs, tmp_xyz, ".xyz")
                # Defer sq.xyz into branch delay slot if possible or emit now; VU1 scheduler packs safely
                vsm.append(f"  NOP  sq.xyz {tmp_xyz}, 1({out_vi})")
                continue
            if len(lhs.args) == 2 and lhs.args[0].strip() == "4":
                # Frustum clip ADC output: merge(0, 32768, all(abs(p(1:3)) <= abs(p(4))))
                vsm.append("  NOP  fcand VI01, 0x3FFFF")
                vsm.append("  NOP  iaddiu VI01, VI01, 0x7FFF")
                vsm.append(f"  NOP  isw.w VI01, 1({out_vi})")
                adc_computed = True
                continue

        # Regular vector / scalar local assignment
        dst = get_local(lk)
        if isinstance(rhs, CallExpr) and (
            rhs.func == "dot_product"
            or (rhs.func == "max" and len(rhs.args) == 2 and isinstance(rhs.args[1], CallExpr) and rhs.args[1].func == "dot_product")
            or (rhs.func == "max" and len(rhs.args) == 2 and isinstance(rhs.args[0], CallExpr) and rhs.args[0].func == "dot_product")
        ):
            scalar_vf_x.add(lk)
            compile_expr_to_reg(rhs, dst, ".x")
        else:
            compile_expr_to_reg(rhs, dst, "")
            # Automatically emit clipw after primary matmul transform of first vertex vector if needed later
            if isinstance(rhs, CallExpr) and rhs.func == "matmul" and clip_emitted_on_reg is None:
                vsm.append(f"  clipw.xyz {dst}xyz, {dst}w  NOP")
                clip_emitted_on_reg = dst

        temp_next = max(saved_temp + 4, vf_next + 4)

    # Loop epilogue + XGKICK PATH1 (padded 4 NOPs before [E])
    vsm.append(f"  NOP  isubiu {vloop_cnt_vi}, {vloop_cnt_vi}, 1")
    vsm.append(f"  NOP  iaddiu {out_vi}, {out_vi}, 2")
    vsm.append(f"  NOP  ibne {vloop_cnt_vi}, {vi_base}, {lbl}")
    vsm.append("  NOP  NOP")
    vsm.append(f"  NOP  xgkick {kick_vi}")
    vsm.append("  NOP  NOP")
    vsm.append("  NOP  NOP")
    vsm.append("  NOP  NOP")
    vsm.append("  NOP  NOP")
    vsm.append("  NOP[E]  NOP")
    vsm.append("  NOP  NOP")

    vsm_text = "\n".join(vsm) + "\n"
    words64, listing, warnings = vu1_asm.assemble_vsm(vsm_text, schedule=True, check_hazards=True)
    if warnings:
        raise RuntimeError(f"{fn_name}: VU1 hazard check failed:\n" + "\n".join(warnings))
    return fn_name, words64, listing, ordered, u_qwords, scalar_uniforms


# ---------------------------------------------------------------------------
# Code generation for ps2_vu_omp_gen.f90 (Fortran host glue + VU1 arrays)
# ---------------------------------------------------------------------------

def generate_gen_module(
    vu0_kernels: List[Tuple[DirectiveBlock, str]],
    vu1_kernels: List[Tuple[DirectiveBlock, str, List[int], List[str], List[Tuple[str, VarDecl, str]], int, List[str]]],
) -> str:
    lines: List[str] = [
        "! Auto-generated by scripts/ps2-vu-omp.py -- DO NOT EDIT",
        "module ps2_vu_omp_gen",
        "  use, intrinsic :: iso_c_binding",
    ]
    if vu1_kernels:
        lines.append("  use ps2sdk_vu")
        lines.append("  use ps2sdk_gs, only: DMA_TAG_CNT, dma_channel_wait, DMA_CHANNEL_VIF1")
        lines.append("  use ps2sdk_kernel, only: FlushCache, WRITEBACK_DCACHE")
    lines.append("  implicit none")

    publics = [fn for _, fn in vu0_kernels] + [fn for _, fn, *_ in vu1_kernels]
    if publics:
        lines.append("  public :: " + ", ".join(publics))

    # C interfaces for !$vu0 simd COP2 kernels
    if vu0_kernels:
        lines.append("")
        lines.append("  interface")
        for block, fn_name in vu0_kernels:
            ordered = _c_arg_order(block)
            f_args = ["n_iters"] + [name for name, _, _ in ordered]
            lines.append(f"    subroutine {fn_name}({', '.join(f_args)}) bind(C, name=\"{fn_name}\")")
            lines.append("      import :: c_int32_t, c_float")
            lines.append("      integer(c_int32_t), value :: n_iters")
            for name, decl, role in ordered:
                if role == "uniform" and decl.shape == "scalar":
                    lines.append(f"      real(c_float), value :: {name}")
                elif decl.kind == "i32":
                    intent = "in" if role in ("in", "uniform") else ("out" if role == "out" else "inout")
                    lines.append(f"      integer(c_int32_t), intent({intent}) :: {name}(*)")
                else:
                    intent = "in" if role in ("in", "uniform") else ("out" if role == "out" else "inout")
                    lines.append(f"      real(c_float), intent({intent}) :: {name}(*)")
            lines.append(f"    end subroutine {fn_name}")
        lines.append("  end interface")

    # VU1 microcode arrays + state
    if vu1_kernels:
        lines.append("")
        lines.append("  logical, save :: s_vu1_omp_inited = .false.")
        lines.append("  integer, save :: s_vu1_omp_active_id = -1")
        lines.append("  type(vu1_packet_t), save :: s_vu1_omp_pkt")
        for block, fn_name, words64, listing, _, _, _ in vu1_kernels:
            n_u = len(words64)
            lines.append(f"  integer, parameter :: {fn_name}_ucode_len = {n_u}")
            lines.append(f"  integer(c_int64_t), parameter :: {fn_name}_ucode({n_u}) = [ &")
            for idx, (w64, desc) in enumerate(zip(words64, listing)):
                comma = "," if idx + 1 < n_u else " "
                lines.append(f"    int(z'{w64:016X}', c_int64_t){comma} & ! {desc}")
            lines.append("  ]")

    lines.append("")
    lines.append("contains")

    for block, fn_name, words64, _, ordered, u_qwords, scalar_uniforms in vu1_kernels:
        k_args = ["n_iters"] + [name for name, decl, role in ordered if role != "out"]
        in_arrays = [(name, decl) for name, decl, role in ordered if role == "in"]
        prim_val = PRIM_MAP[block.prim_name]
        b_max = max(3, block.batch_size - (block.batch_size % 3)) if "triangle" in block.prim_name else block.batch_size
        base_qw = max(u_qwords, 16)
        off_qw = ((1024 - base_qw) // 2) & ~1
        if base_qw + 2 * off_qw > 1024:
            off_qw = (1024 - base_qw) // 2

        lines.append("")
        lines.append(f"  subroutine {fn_name}({', '.join(k_args)})")
        lines.append("    integer, intent(in) :: n_iters")
        for name, decl, role in ordered:
            if role == "out":
                continue
            if role == "uniform":
                if decl.shape == "mat4":
                    lines.append(f"    real(c_float), intent(in) :: {name}(4, 4)")
                elif decl.shape == "mat3":
                    lines.append(f"    real(c_float), intent(in) :: {name}(3, 3)")
                elif decl.shape == "vec4":
                    lines.append(f"    real(c_float), intent(in) :: {name}(4)")
                elif decl.shape == "vec3":
                    lines.append(f"    real(c_float), intent(in) :: {name}(3)")
                else:
                    lines.append(f"    real(c_float), intent(in) :: {name}")
            else:
                if decl.shape == "arr_vec3":
                    lines.append(f"    real(c_float), intent(in) :: {name}(3, *)")
                else:
                    lines.append(f"    real(c_float), intent(in) :: {name}(4, *)")

        lines.append(f"    integer, parameter :: BATCH_V = {b_max}")
        lines.append(f"    integer, parameter :: N_STREAMS = {len(in_arrays)}")
        lines.append("    integer, parameter :: BATCH_MAX_QW = 2 + N_STREAMS * BATCH_V")
        lines.append("    integer(c_int32_t), allocatable, save, target :: g_raw(:), b_raw(:)")
        lines.append(f"    real(c_float), contiguous, pointer, save :: g_f(:,:) => null()")
        lines.append("    integer(c_int32_t), contiguous, pointer, save :: b_i(:,:,:) => null()")
        lines.append("    real(c_float), contiguous, pointer, save :: b_f(:,:,:) => null()")
        lines.append("    integer, save :: cap_batches = 0")
        lines.append("    integer(c_intptr_t) :: raw_addr")
        lines.append("    integer :: off_w, nb, b, v_start, nv, qwc_b, need_pkt_qw, j, uq")
        lines.append("    integer(c_int64_t) :: tag_lo, tag_hi, prim_val")
        lines.append("")
        lines.append("    if (n_iters <= 0) return")
        lines.append("    if (.not. s_vu1_omp_inited) then")
        lines.append("      call ps2_vu1_init()")
        lines.append("      call ps2_vu1_pkt_init(s_vu1_omp_pkt, 256)")
        lines.append("      s_vu1_omp_inited = .true.")
        lines.append("    end if")
        lines.append(f"    if (s_vu1_omp_active_id /= {block.kernel_id}) then")
        lines.append(f"      call ps2_vu1_upload_microcode({fn_name}_ucode, 0)")
        lines.append(f"      call ps2_vu1_init_double_buffer({base_qw}, {off_qw})")
        lines.append(f"      s_vu1_omp_active_id = {block.kernel_id}")
        lines.append("    end if")
        lines.append("")
        lines.append("    if (.not. associated(g_f)) then")
        lines.append(f"      allocate(g_raw(4 * {max(1, u_qwords)} + 16))")
        lines.append("      raw_addr = transfer(c_loc(g_raw(1)), 0_c_intptr_t)")
        lines.append("      off_w = 1 + int(mod(64_c_intptr_t - mod(raw_addr, 64_c_intptr_t), 64_c_intptr_t) / 4_c_intptr_t)")
        lines.append(f"      call c_f_pointer(c_loc(g_raw(off_w)), g_f, [4, {max(1, u_qwords)}])")
        lines.append("    end if")
        lines.append("")
        lines.append("    nb = (n_iters + BATCH_V - 1) / BATCH_V")
        lines.append("    if (nb > cap_batches) then")
        lines.append("      if (associated(b_i)) nullify(b_i)")
        lines.append("      if (associated(b_f)) nullify(b_f)")
        lines.append("      if (allocated(b_raw)) deallocate(b_raw)")
        lines.append("      cap_batches = max(nb, 16)")
        lines.append("      allocate(b_raw(4 * BATCH_MAX_QW * cap_batches + 16))")
        lines.append("      raw_addr = transfer(c_loc(b_raw(1)), 0_c_intptr_t)")
        lines.append("      off_w = 1 + int(mod(64_c_intptr_t - mod(raw_addr, 64_c_intptr_t), 64_c_intptr_t) / 4_c_intptr_t)")
        lines.append("      call c_f_pointer(c_loc(b_raw(off_w)), b_i, [4, BATCH_MAX_QW, cap_batches])")
        lines.append("      call c_f_pointer(c_loc(b_raw(off_w)), b_f, [4, BATCH_MAX_QW, cap_batches])")
        lines.append("    end if")
        lines.append("")
        lines.append("    need_pkt_qw = nb * 3 + 8")
        lines.append("    if (s_vu1_omp_pkt%max_words < need_pkt_qw * 4) then")
        lines.append("      call ps2_vu1_pkt_init(s_vu1_omp_pkt, need_pkt_qw)")
        lines.append("    else")
        lines.append("      call ps2_vu1_pkt_reset(s_vu1_omp_pkt)")
        lines.append("    end if")
        lines.append("")
        # Fill uniforms into g_f
        lines.append("    uq = 0")
        for name, decl, role in ordered:
            if role != "uniform":
                continue
            if decl.shape == "mat4":
                lines.append(f"    g_f(:, uq + 1 : uq + 4) = {name}(:, 1:4); uq = uq + 4")
            elif decl.shape == "mat3":
                lines.append(f"    g_f(1:3, uq + 1 : uq + 3) = {name}(:, 1:3); g_f(4, uq + 1 : uq + 3) = 0.0_c_float; uq = uq + 3")
            elif decl.shape == "vec4":
                lines.append(f"    g_f(:, uq + 1) = {name}; uq = uq + 1")
            elif decl.shape == "vec3":
                lines.append(f"    g_f(1:3, uq + 1) = {name}; g_f(4, uq + 1) = 0.0_c_float; uq = uq + 1")
            else:
                lines.append(f"    g_f(:, uq + 1) = {name}; uq = uq + 1")
        lines.append("")
        lines.append("    call ps2_vu1_pkt_add_tag(s_vu1_omp_pkt, DMA_TAG_CNT, 0, c_null_ptr, vif1_flushe(), vif1_nop())")
        if u_qwords > 0:
            lines.append(f"    call ps2_vu1_pkt_add_unpack_ref(s_vu1_omp_pkt, 0, c_loc(g_f(1, 1)), {u_qwords}, dbl_buf=.false.)")
        lines.append("")
        lines.append(f"    prim_val = {prim_val}_c_int64_t")
        lines.append("    tag_hi = int(z'51', c_int64_t)")
        lines.append("    v_start = 1")
        lines.append("    do b = 1, nb")
        lines.append("      nv = min(BATCH_V, n_iters - v_start + 1)")
        lines.append("      b_i(1:3, 1, b) = 0_c_int32_t")
        lines.append("      b_i(4, 1, b) = int(nv, c_int32_t)")
        lines.append("      tag_lo = ior(ior(int(nv, c_int64_t), ishft(1_c_int64_t, 15)), &")
        lines.append("                   ior(ishft(1_c_int64_t, 46), ior(ishft(prim_val, 47), ishft(2_c_int64_t, 60))))")
        lines.append("      b_i(1, 2, b) = int(iand(tag_lo, int(z'FFFFFFFF', c_int64_t)), c_int32_t)")
        lines.append("      b_i(2, 2, b) = int(iand(ishft(tag_lo, -32), int(z'FFFFFFFF', c_int64_t)), c_int32_t)")
        lines.append("      b_i(3, 2, b) = int(iand(tag_hi, int(z'FFFFFFFF', c_int64_t)), c_int32_t)")
        lines.append("      b_i(4, 2, b) = int(iand(ishft(tag_hi, -32), int(z'FFFFFFFF', c_int64_t)), c_int32_t)")
        lines.append("      do j = 1, nv")
        for s_idx, (sname, sdecl) in enumerate(in_arrays):
            row_off = f"2 + {s_idx} * nv + j"
            if sdecl.shape == "arr_vec3":
                lines.append(f"        b_f(1:3, {row_off}, b) = {sname}(1:3, v_start + j - 1); b_f(4, {row_off}, b) = 0.0_c_float")
            else:
                lines.append(f"        b_f(:, {row_off}, b) = {sname}(1:4, v_start + j - 1)")
        lines.append("      end do")
        lines.append("      qwc_b = 2 + N_STREAMS * nv")
        lines.append("      call ps2_vu1_pkt_add_unpack_ref(s_vu1_omp_pkt, 0, c_loc(b_i(1, 1, b)), qwc_b, dbl_buf=.true.)")
        lines.append("      call ps2_vu1_pkt_add_mscal(s_vu1_omp_pkt, addr=0, do_flush=.true.)")
        lines.append("      v_start = v_start + nv")
        lines.append("    end do")
        lines.append("")
        lines.append("    call ps2_vu1_pkt_add_flush(s_vu1_omp_pkt)")
        lines.append("    call ps2_vu1_pkt_send(s_vu1_omp_pkt, wait_done=.true.)")
        lines.append(f"  end subroutine {fn_name}")

    lines.append("")
    lines.append("end module ps2_vu_omp_gen")
    return "\n".join(lines) + "\n"


# ---------------------------------------------------------------------------
# Fortran source transformation & project preprocessing
# ---------------------------------------------------------------------------

def transform_fortran_source(source: str, blocks: List[DirectiveBlock]) -> str:
    if not blocks:
        return source
    lines = source.splitlines()
    # Replace blocks from bottom to top so line indices remain valid
    for blk in reversed(blocks):
        ordered = _c_arg_order(blk)
        if blk.tier == "vu0":
            fn_name = f"ps2_vu0_omp_k{blk.kernel_id}"
            call_args = [f"int(({blk.loop_end}) - ({blk.loop_start}) + 1, 4)"] + [name for name, _, _ in ordered]
        else:
            fn_name = f"ps2_vu1_omp_k{blk.kernel_id}"
            call_args = [f"(({blk.loop_end}) - ({blk.loop_start}) + 1)"] + [
                name for name, _, role in ordered if role != "out"
            ]
        indent = re.match(r"^(\s*)", lines[blk.start_line]).group(1)
        replacement = [f"{indent}call {fn_name}({', '.join(call_args)})"]
        lines[blk.start_line : blk.end_line + 1] = replacement

    # Insert `use ps2_vu_omp_gen` into enclosing procedures (right before implicit none, or after procedure header)
    out_lines: List[str] = []
    # Find procedures that contain calls to ps2_vu*_omp_k*
    proc_re = re.compile(r"^\s*(?:pure\s+|elemental\s+|recursive\s+)?(?:subroutine|function|program|module)\b", re.I)
    end_proc_re = re.compile(r"^\s*end\s+(?:subroutine|function|program|module)\b", re.I)

    # Simple approach: insert `use ps2_vu_omp_gen` at module/program level (once per module/program),
    # or inside standalone subroutines, right before `implicit none` if present.
    # For modules/programs, adding `use ps2_vu_omp_gen` at the top scope makes it visible to all `contains` procedures!
    inserted_top_use = False
    for idx, ln in enumerate(lines):
        if not inserted_top_use and re.match(r"^\s*implicit\s+none\b", ln, re.I):
            indent = re.match(r"^(\s*)", ln).group(1)
            out_lines.append(f"{indent}use ps2_vu_omp_gen")
            inserted_top_use = True
        out_lines.append(ln)
    if not inserted_top_use:
        # Insert after first non-comment module/program/subroutine line
        final_lines: List[str] = []
        done = False
        for ln in out_lines:
            final_lines.append(ln)
            if not done and proc_re.match(ln):
                final_lines.append("  use ps2_vu_omp_gen")
                done = True
        out_lines = final_lines
    return "\n".join(out_lines) + "\n"


def _rewrite_fpm_toml(src_toml: Path, dst_toml: Path) -> None:
    text = src_toml.read_text(encoding="utf-8")
    src_dir = src_toml.parent.resolve()

    def repl_path(m: re.Match) -> str:
        rel = m.group(2)
        p = Path(rel)
        if not p.is_absolute():
            p = (src_dir / p).resolve()
        rel_out = os.path.relpath(str(p), str(dst_toml.parent.resolve()))
        return f'{m.group(1)}"{rel_out}"'

    rewritten = re.sub(r'(\bpath\s*=\s*)"([^"]+)"', repl_path, text)
    dst_toml.write_text(rewritten, encoding="utf-8")


def preprocess_project(proj_dir: Path, out_dir: Path) -> Tuple[int, int]:
    proj_dir = proj_dir.resolve()
    out_dir = out_dir.resolve()
    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    # Mirror top-level fpm.toml with resolved dependency paths
    if (proj_dir / "fpm.toml").exists():
        _rewrite_fpm_toml(proj_dir / "fpm.toml", out_dir / "fpm.toml")

    # Collect Fortran sources from src/ and app/
    vu0_kernels: List[Tuple[DirectiveBlock, str]] = []
    vu1_kernels: List[Tuple[DirectiveBlock, str, List[int], List[str], List[Tuple[str, VarDecl, str]], int, List[str]]] = []
    next_kid = 1

    for subdir_name in ("src", "app", "test"):
        src_sub = proj_dir / subdir_name
        if not src_sub.exists():
            continue
        dst_sub = out_dir / subdir_name
        for root, _, files in os.walk(src_sub):
            rel_root = Path(root).relative_to(proj_dir)
            (out_dir / rel_root).mkdir(parents=True, exist_ok=True)
            for fname in sorted(files):
                src_f = Path(root) / fname
                dst_f = out_dir / rel_root / fname
                if fname.lower().endswith((".f90", ".f03", ".f08", ".f95")):
                    src_txt = src_f.read_text(encoding="utf-8")
                    blocks = find_directives(src_txt, start_kid=next_kid)
                    if blocks:
                        next_kid = blocks[-1].kernel_id + 1
                        for blk in blocks:
                            if blk.tier == "vu0":
                                _, c_src = compile_vu0_c_kernel(blk)
                                vu0_kernels.append((blk, c_src))
                            else:
                                fn_name, w64, listing, ordered, u_qw, s_unifs = compile_vu1_kernel(blk)
                                vu1_kernels.append((blk, fn_name, w64, listing, ordered, u_qw, s_unifs))
                        dst_f.write_text(transform_fortran_source(src_txt, blocks), encoding="utf-8")
                        continue
                os.symlink(src_f.resolve(), dst_f)

    # Ensure src/ exists for generated module/C files
    gen_dir = out_dir / "src"
    gen_dir.mkdir(parents=True, exist_ok=True)

    gen_f90 = generate_gen_module([(b, f"ps2_vu0_omp_k{b.kernel_id}") for b, _ in vu0_kernels], vu1_kernels)
    (gen_dir / "ps2_vu_omp_gen.f90").write_text(gen_f90, encoding="utf-8")

    if vu0_kernels:
        c_parts = [
            "/* Auto-generated by scripts/ps2-vu-omp.py -- DO NOT EDIT */",
            "#include <stdint.h>",
            "#include <string.h>",
            "#include <math.h>",
            "",
        ] + [c_src for _, c_src in vu0_kernels]
        (gen_dir / "ps2_vu0_omp_gen.c").write_text("\n\n".join(c_parts) + "\n", encoding="utf-8")

    return len(vu0_kernels), len(vu1_kernels)


# ---------------------------------------------------------------------------
# Inspection & built-in self-tests
# ---------------------------------------------------------------------------

def inspect_file(path: Path) -> str:
    txt = path.read_text(encoding="utf-8")
    blocks = find_directives(txt, start_kid=1)
    if not blocks:
        return f"No !$vu0 / !$vu1 directives found in {path}"
    out: List[str] = []
    for blk in blocks:
        out.append("=" * 72)
        out.append(f"Kernel #{blk.kernel_id}: !$vu{'0 simd' if blk.tier == 'vu0' else '1 parallel do'} (lines {blk.start_line + 1}..{blk.end_line + 1})")
        if blk.tier == "vu0":
            fn_name, c_src = compile_vu0_c_kernel(blk)
            out.append(f"--- EE COP2 C ({fn_name}) ---")
            out.append(c_src)
        else:
            fn_name, w64, listing, _, u_qw, _ = compile_vu1_kernel(blk)
            out.append(f"--- Hazard-Scheduled VU1 Microcode ({fn_name}: {len(w64)} insns, {u_qw} uniform qwords, 0 hazards) ---")
            out.extend(listing)
    return "\n".join(out)


def run_tests() -> int:
    print("Running ps2-vu-omp.py self-tests...")
    sample = """
    module omp_test_mod
      use, intrinsic :: iso_c_binding, only: c_float, c_int32_t
      implicit none
    contains
      subroutine sim_step(n, pos, vel, g, damp, dt)
        integer, intent(in) :: n
        real(c_float), intent(inout) :: pos(4, *), vel(4, *)
        real(c_float), intent(in) :: g(4), damp, dt
        integer :: i
        !$vu0 simd uniform(g, damp, dt) inout(pos, vel)
        do i = 1, n
          vel(:, i) = (vel(:, i) + g * dt) * damp
          pos(:, i) = pos(:, i) + vel(:, i) * dt
        end do
        !$vu0 end simd
      end subroutine sim_step

      subroutine draw_lit(n_v, mvp, mrot, sc, off, l1_dir, l1_col, amb, maxc, pos, nrm, col, out_rgba, out_xyz)
        integer, intent(in) :: n_v
        real(c_float), intent(in) :: mvp(4,4), mrot(4,4), sc(4), off(4), l1_dir(4), l1_col(4), amb(4), maxc(4)
        real(c_float), intent(in) :: pos(4, *), nrm(4, *), col(4, *)
        integer(c_int32_t), intent(out) :: out_rgba(4, *), out_xyz(4, *)
        real(c_float) :: p(4), wn(4), lit(4), c_out(4), p_scr(4), w_inv, nd1
        integer :: i
        !$vu1 parallel do batch(84) prim(triangle_gouraud) &
        !$vu1   uniform(mvp, mrot, sc, off, l1_dir, l1_col, amb, maxc) &
        !$vu1   in(pos, nrm, col) kick(rgbaq=out_rgba, xyz2=out_xyz)
        do i = 1, n_v
          p = matmul(mvp, pos(:, i))
          wn = matmul(mrot, nrm(:, i))
          w_inv = 1.0_c_float / p(4)
          nd1 = max(0.0_c_float, dot_product(wn(1:3), l1_dir(1:3)))
          lit = amb + l1_col * nd1
          c_out = min(col(:, i) * lit, maxc)
          p_scr = off + p * w_inv * sc
          out_rgba(:, i) = int(c_out)
          out_xyz(1:3, i) = int(p_scr(1:3) * 16.0_c_float)
          out_xyz(4, i) = merge(0, 32768, all(abs(p(1:3)) <= abs(p(4))))
        end do
        !$vu1 end parallel do
      end subroutine draw_lit
    end module omp_test_mod
    """
    blocks = find_directives(sample)
    assert len(blocks) == 2, f"Expected 2 directive blocks, got {len(blocks)}"
    assert blocks[0].tier == "vu0" and blocks[1].tier == "vu1"

    fn0, c_src = compile_vu0_c_kernel(blocks[0])
    assert "lqc2" in c_src and "vadd.xyzw" in c_src and "vmul.xyzw" in c_src and "sqc2" in c_src
    print(f"  VU0 COP2 C codegen ok ({fn0}).")

    fn1, w64, listing, ordered, u_qw, s_unifs = compile_vu1_kernel(blocks[1])
    assert len(w64) >= 40 and u_qw == 14, f"Expected >=40 insns and u_qw=14, got {len(w64)}, {u_qw}"
    assert any("clipw.xyz" in ln for ln in listing)
    assert any("xgkick" in ln for ln in listing)
    print(f"  VU1 microcode codegen ok ({fn1}: {len(w64)} insns, {u_qw} uniform qwords, 0 hazards).")

    transformed = transform_fortran_source(sample, blocks)
    assert "use ps2_vu_omp_gen" in transformed
    assert "call ps2_vu0_omp_k1(" in transformed
    assert "call ps2_vu1_omp_k2(" in transformed
    gen_f90 = generate_gen_module([(blocks[0], fn0)], [(blocks[1], fn1, w64, listing, ordered, u_qw, s_unifs)])
    assert "module ps2_vu_omp_gen" in gen_f90 and "ps2_vu1_upload_microcode" in gen_f90
    print("All ps2-vu-omp.py self-tests PASSED.")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="OpenMP-like !$vu0 / !$vu1 Fortran directive compiler")
    ap.add_argument("--test", action="store_true", help="Run built-in unit tests")
    ap.add_argument("--inspect", type=Path, help="Print generated VSM & COP2 C for a Fortran file")
    ap.add_argument("--preprocess", type=Path, help="Preprocess an fpm project directory into --out")
    ap.add_argument("--out", type=Path, help="Output staging directory for --preprocess")
    args = ap.parse_args()

    if args.test:
        return run_tests()
    if args.inspect:
        print(inspect_file(args.inspect))
        return 0
    if args.preprocess:
        if not args.out:
            ap.error("--preprocess requires --out")
        n0, n1 = preprocess_project(args.preprocess, args.out)
        print(f"ps2-vu-omp: lowered {n0} !$vu0 simd + {n1} !$vu1 parallel do kernel(s) -> {args.out}")
        return 0
    ap.print_help()
    return 1


if __name__ == "__main__":
    sys.exit(main())
