/* ps2_vu_omp.cc - GCC GIMPLE plugin lowering OpenMP SIMD loops to libvuomp.
 *
 * Standard syntax (all front ends that emit OpenMP SIMD):
 *     C/C++:    #pragma omp simd
 *     Fortran:  !$omp simd
 *
 * Supported map kernels (REAL(4) / float, unit stride):
 *     y[i] = x[i]
 *     y[i] = a * x[i]
 *     y[i] = x[i] + z[i]
 *     y[i] = x[i] * z[i]
 *     y[i] = a * x[i] + y[i]          (AXPY)
 *
 * The loop is rewritten so the OMP construct executes its body exactly once,
 * and the body becomes a call to the matching libvuomp VU0 COP2 kernel over
 * all original iterations.  The loop induction variable keeps its sequential
 * final value.  Anything else is left untouched and (with
 * -fplugin-arg-ps2-vu-omp-verbose) reported.
 *
 * Run the compiler with:
 *     -fopenmp-simd -fplugin=.../ps2_vu_omp.so
 */
#include "gcc-plugin.h"
#include "plugin-version.h"

#include "tree.h"
#include "tree-pass.h"
#include "context.h"
#include "function.h"
#include "basic-block.h"
#include "gimple.h"
#include "gimple-iterator.h"
#include "gimple-expr.h"
#include "gimplify.h"
#include "gimplify-me.h"
#include "fold-const.h"
#include "diagnostic-core.h"
#include "stringpool.h"
#include "tree-pretty-print.h"
#include "gimple-ssa.h"

#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <map>
#include <string>

int plugin_is_GPL_compatible;

namespace {

typedef std::map<tree, gimple *> DefMap;

static bool env_flag(const char *name)
{
  const char *v = getenv(name);
  return v && *v && strcmp(v, "0") != 0;
}

static bool debug_on() { return env_flag("PS2_VUOMP_DEBUG"); }

/* ---------------------------------------------------------------- */
/* Tree helpers                                                      */
/* ---------------------------------------------------------------- */

static tree strip_casts(tree t)
{
  while (t && (CONVERT_EXPR_P(t) || TREE_CODE(t) == NOP_EXPR
               || TREE_CODE(t) == NON_LVALUE_EXPR))
    t = TREE_OPERAND(t, 0);
  return t;
}

static bool is_var_node(tree t)
{
  return TREE_CODE(t) == VAR_DECL || TREE_CODE(t) == SSA_NAME
         || TREE_CODE(t) == PARM_DECL;
}

static bool is_mem_code(tree_code c)
{
  return c == MEM_REF || c == ARRAY_REF || c == INDIRECT_REF
         || c == COMPONENT_REF;
}

/* Reconstruct the full right-hand-side tree of a GIMPLE assignment.  For
 * binary ops gimple_assign_rhs1() only returns the first operand, which used
 * to silently drop the second operand (e.g. the offset of a POINTER_PLUS). */
static tree assign_rhs_tree(gimple *d)
{
  tree_code c = gimple_assign_rhs_code(d);
  if (gimple_num_ops(d) == 2)
    return gimple_assign_rhs1(d);
  return build2(c, TREE_TYPE(gimple_assign_lhs(d)),
                gimple_assign_rhs1(d), gimple_assign_rhs2(d));
}

/* Resolve a pointer expression through local assignments, accumulating a
 * byte offset.  Returns the underlying base pointer (usually a PARM_DECL). */
static tree resolve_ptr(tree p, const DefMap &defs, tree *off, int depth)
{
  if (!p || depth > 64) return p;
  p = strip_casts(p);

  if (TREE_CODE(p) == POINTER_PLUS_EXPR || TREE_CODE(p) == PLUS_EXPR) {
    tree b = resolve_ptr(TREE_OPERAND(p, 0), defs, off, depth + 1);
    tree o = TREE_OPERAND(p, 1);
    if (o) {
      if (*off)
        *off = fold_build2(PLUS_EXPR, sizetype,
                           fold_convert(sizetype, *off), fold_convert(sizetype, o));
      else
        *off = fold_convert(sizetype, o);
    }
    return b;
  }

  if (is_var_node(p)) {
    DefMap::const_iterator it = defs.find(p);
    if (it != defs.end()) {
      gimple *d = it->second;
      if (d && gimple_code(d) == GIMPLE_ASSIGN) {
        tree_code c = gimple_assign_rhs_code(d);
        if (c == POINTER_PLUS_EXPR || c == PLUS_EXPR
            || c == NOP_EXPR || c == CONVERT_EXPR
            || gimple_assign_single_p(d))
          return resolve_ptr(assign_rhs_tree(d), defs, off, depth + 1);
      }
    }
  }
  return p;
}

/* Decompose a byte-offset expression as coef * iv + rest, where `rest` is a
 * loop-invariant tree (may be a non-constant expression such as (J-1)*LDA). */
static bool decompose(tree e, tree iv, const DefMap &defs,
                      long long &coef, tree &rest, int depth)
{
  coef = 0;
  rest = NULL_TREE;
  if (!e || depth > 64) return false;
  e = strip_casts(e);

  if (operand_equal_p(e, iv, 0)) {
    coef = 1;
    rest = size_zero_node;
    return true;
  }
  if (TREE_CODE(e) == INTEGER_CST) {
    coef = 0;
    rest = fold_convert(sizetype, e);
    return true;
  }

  if (is_var_node(e)) {
    DefMap::const_iterator it = defs.find(e);
    if (it != defs.end()) {
      gimple *d = it->second;
      if (d && gimple_code(d) == GIMPLE_ASSIGN) {
        tree_code c = gimple_assign_rhs_code(d);
        if (c == PLUS_EXPR || c == MINUS_EXPR || c == MULT_EXPR
            || c == NOP_EXPR || c == CONVERT_EXPR || c == POINTER_PLUS_EXPR
            || gimple_assign_single_p(d))
          return decompose(assign_rhs_tree(d), iv, defs, coef, rest, depth + 1);
      }
      return false;
    }
    coef = 0;
    rest = fold_convert(sizetype, e);
    return true;
  }

  if (TREE_CODE(e) == PLUS_EXPR || TREE_CODE(e) == MINUS_EXPR
      || TREE_CODE(e) == POINTER_PLUS_EXPR) {
    long long c1, c2;
    tree r1, r2;
    if (!decompose(TREE_OPERAND(e, 0), iv, defs, c1, r1, depth + 1))
      return false;
    if (!decompose(TREE_OPERAND(e, 1), iv, defs, c2, r2, depth + 1))
      return false;
    if (TREE_CODE(e) == MINUS_EXPR) {
      c2 = -c2;
      r2 = fold_build1(NEGATE_EXPR, sizetype, r2);
    }
    coef = c1 + c2;
    rest = fold_build2(PLUS_EXPR, sizetype, r1, r2);
    return true;
  }

  if (TREE_CODE(e) == MULT_EXPR) {
    long long c1, c2;
    tree r1, r2;
    if (!decompose(TREE_OPERAND(e, 0), iv, defs, c1, r1, depth + 1))
      return false;
    if (!decompose(TREE_OPERAND(e, 1), iv, defs, c2, r2, depth + 1))
      return false;
    if (c1 == 0 && c2 == 0) {
      coef = 0;
      rest = fold_build2(MULT_EXPR, sizetype, r1, r2);
      return true;
    }
    if (c1 == 0 && TREE_CODE(r1) == INTEGER_CST) {
      coef = c2 * (long long)tree_to_shwi(r1);
      rest = fold_build2(MULT_EXPR, sizetype, r2, r1);
      return true;
    }
    if (c2 == 0 && TREE_CODE(r2) == INTEGER_CST) {
      coef = c1 * (long long)tree_to_shwi(r2);
      rest = fold_build2(MULT_EXPR, sizetype, r1, r2);
      return true;
    }
    return false;
  }

  return false;
}

/* ---------------------------------------------------------------- */
/* Memory reference analysis                                         */
/* ---------------------------------------------------------------- */

struct MemInfo {
  bool ok = false;
  bool iv_dep = false;
  tree base = NULL_TREE;
  tree scalar_expr = NULL_TREE;   /* reconstructed load when !iv_dep */
  tree k = NULL_TREE;             /* element offset for the first iteration */
};

static bool mem_byte_offset(tree mem, const DefMap &defs, tree *base,
                            tree *byte_off, tree *scalar_expr, int depth)
{
  if (!mem || depth > 16) return false;
  tree_code c = TREE_CODE(mem);

  if (c == MEM_REF) {
    tree ptr = TREE_OPERAND(mem, 0);
    tree off = TREE_OPERAND(mem, 1);
    tree acc = NULL_TREE;
    tree b = resolve_ptr(ptr, defs, &acc, 0);
    if (off)
      acc = acc ? fold_build2(PLUS_EXPR, sizetype,
                              fold_convert(sizetype, acc), fold_convert(sizetype, off))
                : fold_convert(sizetype, off);
    if (!acc) acc = size_zero_node;
    *base = b;
    *byte_off = acc;
    *scalar_expr = mem;
    return true;
  }

  if (c == ARRAY_REF) {
    tree arr = TREE_OPERAND(mem, 0);
    tree idx = TREE_OPERAND(mem, 1);
    tree elem = array_ref_element_size(mem);
    tree acc = NULL_TREE;
    tree arrptr = arr;
    if (TREE_CODE(arr) == MEM_REF || TREE_CODE(arr) == INDIRECT_REF)
      arrptr = TREE_OPERAND(arr, 0);
    tree b = resolve_ptr(arrptr, defs, &acc, 0);
    tree idoff = fold_build2(MULT_EXPR, sizetype,
                             fold_convert(sizetype, idx),
                             fold_convert(sizetype, elem));
    acc = acc ? fold_build2(PLUS_EXPR, sizetype,
                            fold_convert(sizetype, acc), idoff)
              : idoff;
    *base = b;
    *byte_off = acc;
    *scalar_expr = mem;
    return true;
  }

  if (c == INDIRECT_REF) {
    tree ptr = TREE_OPERAND(mem, 0);
    tree acc = NULL_TREE;
    tree b = resolve_ptr(ptr, defs, &acc, 0);
    if (!acc) acc = size_zero_node;
    *base = b;
    *byte_off = acc;
    *scalar_expr = mem;
    return true;
  }

  return false;
}

static MemInfo analyze_mem(tree mem, tree iv, const DefMap &defs,
                           unsigned elem_bytes)
{
  MemInfo mi;
  tree base = NULL_TREE, off = NULL_TREE, scalar = NULL_TREE;
  if (!mem_byte_offset(mem, defs, &base, &off, &scalar, 0)) return mi;
  if (!base) return mi;

  long long coef = 0;
  tree rest = NULL_TREE;
  if (!decompose(off, iv, defs, coef, rest, 0)) return mi;

  mi.ok = true;
  mi.base = base;
  if (coef == 0) {
    mi.iv_dep = false;
    mi.scalar_expr = scalar;
    mi.k = NULL_TREE;
    return mi;
  }
  if ((unsigned long long)coef != elem_bytes) { mi.ok = false; return mi; }
  mi.iv_dep = true;
  mi.k = fold_build2(TRUNC_DIV_EXPR, sizetype,
                     rest ? rest : size_zero_node, size_int(elem_bytes));
  return mi;
}

/* ---------------------------------------------------------------- */
/* Expression classification                                         */
/* ---------------------------------------------------------------- */

enum NKind { N_SCALAR, N_LOAD, N_ADD, N_MUL, N_OTHER };

struct Node {
  NKind kind = N_OTHER;
  tree scalar = NULL_TREE;
  tree base = NULL_TREE;
  tree k = NULL_TREE;
  bool iv_dep = false;
  Node *l = nullptr;
  Node *r = nullptr;
};

static Node *build_node(tree e, tree iv, const DefMap &defs,
                        unsigned elem_bytes, int depth)
{
  Node *n = new Node();
  if (!e || depth > 64) return n;
  e = strip_casts(e);

  if (TREE_CODE(e) == REAL_CST || TREE_CODE(e) == INTEGER_CST
      || TREE_CODE(e) == COMPLEX_CST) {
    n->kind = N_SCALAR;
    n->scalar = e;
    return n;
  }

  if (is_mem_code(TREE_CODE(e))) {
    MemInfo mi = analyze_mem(e, iv, defs, elem_bytes);
    if (!mi.ok) return n;
    if (mi.iv_dep) {
      n->kind = N_LOAD;
      n->base = mi.base;
      n->k = mi.k;
      n->iv_dep = true;
    } else {
      n->kind = N_SCALAR;
      n->scalar = mi.scalar_expr;
    }
    return n;
  }

  if (is_var_node(e)) {
    DefMap::const_iterator it = defs.find(e);
    if (it == defs.end()) {
      n->kind = N_SCALAR;
      n->scalar = e;
      return n;
    }
    gimple *d = it->second;
    if (!d || gimple_code(d) != GIMPLE_ASSIGN) return n;

    tree_code c = gimple_assign_rhs_code(d);
    if (is_mem_code(c)) {
      MemInfo mi = analyze_mem(gimple_assign_rhs1(d), iv, defs, elem_bytes);
      if (!mi.ok) return n;
      if (mi.iv_dep) {
        n->kind = N_LOAD;
        n->base = mi.base;
        n->k = mi.k;
        n->iv_dep = true;
      } else {
        n->kind = N_SCALAR;
        n->scalar = mi.scalar_expr;
      }
      return n;
    }
    if (c == PLUS_EXPR) {
      n->kind = N_ADD;
      n->l = build_node(gimple_assign_rhs1(d), iv, defs, elem_bytes, depth + 1);
      n->r = build_node(gimple_assign_rhs2(d), iv, defs, elem_bytes, depth + 1);
      return n;
    }
    if (c == MULT_EXPR) {
      n->kind = N_MUL;
      n->l = build_node(gimple_assign_rhs1(d), iv, defs, elem_bytes, depth + 1);
      n->r = build_node(gimple_assign_rhs2(d), iv, defs, elem_bytes, depth + 1);
      return n;
    }
    if (c == NOP_EXPR || c == CONVERT_EXPR)
      return build_node(gimple_assign_rhs1(d), iv, defs, elem_bytes, depth + 1);
    if (gimple_assign_single_p(d))
      return build_node(gimple_assign_rhs1(d), iv, defs, elem_bytes, depth + 1);
    return n;
  }

  if (TREE_CODE(e) == PLUS_EXPR) {
    n->kind = N_ADD;
    n->l = build_node(TREE_OPERAND(e, 0), iv, defs, elem_bytes, depth + 1);
    n->r = build_node(TREE_OPERAND(e, 1), iv, defs, elem_bytes, depth + 1);
    return n;
  }
  if (TREE_CODE(e) == MULT_EXPR) {
    n->kind = N_MUL;
    n->l = build_node(TREE_OPERAND(e, 0), iv, defs, elem_bytes, depth + 1);
    n->r = build_node(TREE_OPERAND(e, 1), iv, defs, elem_bytes, depth + 1);
    return n;
  }

  n->kind = N_SCALAR;
  n->scalar = e;
  return n;
}

static bool is_ivload(const Node *n)
{
  return n && n->kind == N_LOAD && n->iv_dep;
}

static bool is_scalar(const Node *n)
{
  return n && n->kind == N_SCALAR;
}

enum KernelKind {
  K_NONE, K_COPY, K_SCALE, K_ADD, K_MUL, K_AXPY
};

struct Kernel {
  KernelKind kind = K_NONE;
  MemInfo store;
  MemInfo a;
  MemInfo b;
  Node *scalar = nullptr;
};

static Kernel match_kernel(Node *rhs, const MemInfo &store)
{
  Kernel k;
  if (!rhs) return k;

  if (is_ivload(rhs)) {
    k.kind = K_COPY;
    k.a = MemInfo{true, true, rhs->base, NULL_TREE, rhs->k};
    return k;
  }

  if (rhs->kind == N_MUL) {
    Node *l = rhs->l, *r = rhs->r;
    if (is_ivload(l) && is_scalar(r)) {
      k.kind = K_SCALE;
      k.a = MemInfo{true, true, l->base, NULL_TREE, l->k};
      k.scalar = r;
      return k;
    }
    if (is_ivload(r) && is_scalar(l)) {
      k.kind = K_SCALE;
      k.a = MemInfo{true, true, r->base, NULL_TREE, r->k};
      k.scalar = l;
      return k;
    }
    if (is_ivload(l) && is_ivload(r)) {
      k.kind = K_MUL;
      k.a = MemInfo{true, true, l->base, NULL_TREE, l->k};
      k.b = MemInfo{true, true, r->base, NULL_TREE, r->k};
      return k;
    }
    return k;
  }

  if (rhs->kind == N_ADD) {
    Node *l = rhs->l, *r = rhs->r;
    if (is_ivload(l) && is_ivload(r)) {
      k.kind = K_ADD;
      k.a = MemInfo{true, true, l->base, NULL_TREE, l->k};
      k.b = MemInfo{true, true, r->base, NULL_TREE, r->k};
      return k;
    }
    /* a*x + y  or  y + a*x */
    /* a*x + y  or  y + a*x.  The y operand (added to the product) is both
     * read and written, so its element offset must equal the store offset. */
    if (l && l->kind == N_MUL && is_ivload(l->l) && is_scalar(l->r)
        && is_ivload(r) && operand_equal_p(r->k, store.k, 0)) {
      k.kind = K_AXPY;
      k.a = MemInfo{true, true, l->l->base, NULL_TREE, l->l->k};
      k.scalar = l->r;
      return k;
    }
    if (l && l->kind == N_MUL && is_ivload(l->r) && is_scalar(l->l)
        && is_ivload(r) && operand_equal_p(r->k, store.k, 0)) {
      k.kind = K_AXPY;
      k.a = MemInfo{true, true, l->r->base, NULL_TREE, l->r->k};
      k.scalar = l->l;
      return k;
    }
    if (r && r->kind == N_MUL && is_ivload(r->l) && is_scalar(r->r)
        && is_ivload(l) && operand_equal_p(l->k, store.k, 0)) {
      k.kind = K_AXPY;
      k.a = MemInfo{true, true, r->l->base, NULL_TREE, r->l->k};
      k.scalar = r->r;
      return k;
    }
    if (r && r->kind == N_MUL && is_ivload(r->r) && is_scalar(r->l)
        && is_ivload(l) && operand_equal_p(l->k, store.k, 0)) {
      k.kind = K_AXPY;
      k.a = MemInfo{true, true, r->r->base, NULL_TREE, r->r->k};
      k.scalar = r->l;
      return k;
    }
    return k;
  }

  (void)store;
  return k;
}

/* ---------------------------------------------------------------- */
/* Runtime declaration cache + call emission                         */
/* ---------------------------------------------------------------- */

static tree runtime_fn(const char *name, tree ftype)
{
  static std::map<std::string, tree> cache;
  std::string key(name);
  std::map<std::string, tree>::iterator it = cache.find(key);
  if (it != cache.end()) return it->second;

  tree id = get_identifier(name);
  tree decl = build_decl(UNKNOWN_LOCATION, FUNCTION_DECL, id, ftype);
  DECL_EXTERNAL(decl) = 1;
  TREE_PUBLIC(decl) = 1;
  DECL_ARTIFICIAL(decl) = 1;
  cache[key] = decl;
  return decl;
}

static tree make_ptr_arg(tree base, tree k, tree initial, tree ptr_type)
{
  tree elems = fold_build2(PLUS_EXPR, sizetype,
                           fold_convert(sizetype, unshare_expr(initial)),
                           k ? unshare_expr(k) : size_zero_node);
  tree bytes = fold_build2(MULT_EXPR, sizetype, elems, size_int(4));
  tree pptr = fold_build2(POINTER_PLUS_EXPR, TREE_TYPE(base), base, bytes);
  return fold_convert(ptr_type, pptr);
}

/* Lower EXPR to a GIMPLE value, appending any required statements to SEQ.
 * force_gimple_operand() resets its output sequence, so give it a fresh one
 * and concatenate the result. */
static tree to_val(tree expr, gimple_seq *seq)
{
  gimple_seq s = NULL;
  tree v = force_gimple_operand(expr, &s, true, NULL_TREE);
  if (s)
    gimple_seq_add_seq(seq, s);
  return v;
}

static tree make_scalar_arg(function *fn, tree scalar, gimple_seq *seq,
                             tree float_type)
{
  if (!scalar) return build_real(float_type, dconst0);
  if (is_var_node(scalar) || TREE_CODE(scalar) == REAL_CST)
    return fold_convert(float_type, scalar);
  tree tmp = create_tmp_var(float_type, "vuomp_a");
  gimple_seq_add_stmt(seq, gimple_build_assign(tmp, fold_convert(float_type, scalar)));
  return tmp;
}

static tree trip_count(tree iv, tree initial, tree final, tree_code cond)
{
  tree ity = TREE_TYPE(iv);
  tree fin = fold_convert(ity, final);
  tree ini = fold_convert(ity, initial);
  tree count = fold_build2(MINUS_EXPR, ity, fin, ini);
  if (cond == LE_EXPR)
    count = fold_build2(PLUS_EXPR, ity, count, build_int_cst(ity, 1));
  return fold_build2(MAX_EXPR, ity, count, build_int_cst(ity, 0));
}

/* Make the OMP loop execute its (now single-call) body exactly once when the
 * original trip count is positive, and zero times otherwise.  The body stores
 * the sequential final IV minus one so the OMP_CONTINUE step (+1) leaves the
 * induction variable at the value a sequential loop would produce. */
static void rewrite_loop_once(gomp_for *gomp, basic_block body, tree iv,
                              tree initial, tree count)
{
  tree ity = TREE_TYPE(iv);
  tree ini = fold_convert(ity, initial);
  tree one = build_int_cst(ity, 1);
  tree min_count = fold_build2(MIN_EXPR, ity, unshare_expr(count), one);
  tree new_final = fold_build2(PLUS_EXPR, ity, unshare_expr(ini), min_count);
  tree seq_minus1 = fold_build2(MINUS_EXPR, ity,
                                fold_build2(PLUS_EXPR, ity, unshare_expr(ini),
                                            unshare_expr(count)), one);
  gimple_seq body_tail = NULL;
  tree ivval = to_val(seq_minus1, &body_tail);
  gimple_seq_add_stmt(&body_tail, gimple_build_assign(iv, ivval));
  gimple_stmt_iterator cont = gsi_start_bb(body);
  if (!gsi_end_p(cont))
    gsi_insert_seq_before(&cont, body_tail, GSI_SAME_STMT);

  gimple_omp_for_set_initial(gomp, 0, ini);
  gimple_omp_for_set_cond(gomp, 0, LT_EXPR);
  gimple_omp_for_set_final(gomp, 0, new_final);
  gimple_omp_for_set_incr(gomp, 0, build2(PLUS_EXPR, ity, iv, one));
  update_stmt(gomp);
}

/* ---------------------------------------------------------------- */
/* The pass                                                          */
/* ---------------------------------------------------------------- */

const pass_data vuomp_pass_data = {
  GIMPLE_PASS,          /* type */
  "ps2_vuomp",          /* name */
  OPTGROUP_NONE,        /* optinfo_flags */
  TV_NONE,              /* tv_id */
  PROP_cfg,             /* properties_required */
  0,                    /* properties_provided */
  0,                    /* properties_destroyed */
  0,                    /* todo_flags_start */
  0                     /* todo_flags_finish */
};

struct vuomp_pass : gimple_opt_pass
{
  vuomp_pass(gcc::context *ctx) : gimple_opt_pass(vuomp_pass_data, ctx) {}

  unsigned int execute(function *fn) final override
  {
    if (env_flag("PS2_VUOMP_DISABLE")) return 0;
    if (debug_on())
      fprintf(stderr, "[ps2-vuomp] visiting function %s\n", function_name(fn));

    basic_block bb;
    FOR_EACH_BB_FN(bb, fn) {
      gimple_stmt_iterator gsi;
      for (gsi = gsi_start_bb(bb); !gsi_end_p(gsi); gsi_next(&gsi)) {
        gimple *s = gsi_stmt(gsi);
        if (gimple_code(s) != GIMPLE_OMP_FOR) continue;
        if (gimple_omp_for_kind(s) != GF_OMP_FOR_KIND_SIMD) continue;
        lower_one(fn, static_cast<gomp_for *>(s));
      }
    }
    return 0;
  }

  void lower_one(function *fn, gomp_for *gomp);
};

void vuomp_pass::lower_one(function *fn, gomp_for *gomp)
{
#define BAIL(why) do { if (debug_on()) \
    fprintf(stderr, "[ps2-vuomp]   bail: %s\n", why); return; } while (0)
  basic_block obb = gimple_bb(gomp);
  if (!obb) BAIL("no bb");

  /* The OMP_FOR block is the loop header: it has two successors (body and
   * exit).  Find the body successor, which ends with GIMPLE_OMP_CONTINUE. */
  basic_block body = nullptr;
  {
    edge e;
    edge_iterator ei;
    FOR_EACH_EDGE(e, ei, obb->succs) {
      basic_block d = e->dest;
      if (!d) continue;
      gimple_stmt_iterator li = gsi_last_bb(d);
      if (!gsi_end_p(li) && gimple_code(gsi_stmt(li)) == GIMPLE_OMP_CONTINUE) {
        body = d;
        break;
      }
    }
  }
  if (!body) BAIL("no body successor with OMP_CONTINUE");

  /* Body must end with GIMPLE_OMP_CONTINUE. */
  gimple_stmt_iterator last = gsi_last_bb(body);
  if (gsi_end_p(last) || gimple_code(gsi_stmt(last)) != GIMPLE_OMP_CONTINUE)
    BAIL("body does not end with OMP_CONTINUE");

  tree iv = gimple_omp_for_index(gomp, 0);
  tree initial = gimple_omp_for_initial(gomp, 0);
  tree final = gimple_omp_for_final(gomp, 0);
  tree incr = gimple_omp_for_incr(gomp, 0);
  enum tree_code cond = gimple_omp_for_cond(gomp, 0);
  if (!iv || !initial || !final || !incr) BAIL("missing iv info");

  /* In this GCC the OMP_FOR "incr" field holds the whole new-value
   * expression (e.g. `i + 1`), not just the step.  Extract the step. */
  tree icode = strip_casts(incr);
  tree step = NULL_TREE;
  if (TREE_CODE(icode) == PLUS_EXPR) {
    tree o0 = strip_casts(TREE_OPERAND(icode, 0));
    tree o1 = strip_casts(TREE_OPERAND(icode, 1));
    if (operand_equal_p(o0, iv, 0) && TREE_CODE(o1) == INTEGER_CST)
      step = o1;
    else if (operand_equal_p(o1, iv, 0) && TREE_CODE(o0) == INTEGER_CST)
      step = o0;
    else
      BAIL("increment is not iv + const");
  } else if (TREE_CODE(icode) == INTEGER_CST) {
    step = icode;
  } else {
    BAIL("unsupported increment form");
  }
  if (!integer_onep(step)) BAIL("step not 1");
  if (cond != LT_EXPR && cond != LE_EXPR) BAIL("cond not < or <=");

  /* Collect local defs in the body (non-SSA). */
  DefMap defs;
  for (gimple_stmt_iterator i = gsi_start_bb(body); !gsi_end_p(i); gsi_next(&i)) {
    gimple *s = gsi_stmt(i);
    if (gimple_code(s) == GIMPLE_ASSIGN) {
      tree lhs = gimple_assign_lhs(s);
      if (is_var_node(lhs)) defs[lhs] = s;
    }
  }

  /* Reduction fast path: s = s + a[i]*b[i]  ->  s += dot(a, b, n). */
  {
    gimple *red = NULL;
    tree rvar = NULL_TREE, acc = NULL_TREE;
    int nred = 0;
    for (gimple_stmt_iterator i = gsi_start_bb(body); !gsi_end_p(i); gsi_next(&i)) {
      gimple *s = gsi_stmt(i);
      if (gimple_code(s) != GIMPLE_ASSIGN) continue;
      if (gimple_assign_rhs_code(s) != PLUS_EXPR) continue;
      tree lhs = gimple_assign_lhs(s);
      if (!is_var_node(lhs)) continue;
      tree o1 = gimple_assign_rhs1(s);
      tree o2 = gimple_assign_rhs2(s);
      if (operand_equal_p(o1, lhs, 0)) { acc = o2; red = s; rvar = lhs; nred++; }
      else if (operand_equal_p(o2, lhs, 0)) { acc = o1; red = s; rvar = lhs; nred++; }
    }
    if (nred == 1 && acc && TREE_CODE(TREE_TYPE(rvar)) == REAL_TYPE
        && TYPE_PRECISION(TREE_TYPE(rvar)) == 32) {
      Node *mul = build_node(acc, iv, defs, 4, 0);
      if (mul->kind == N_MUL && is_ivload(mul->l) && is_ivload(mul->r)) {
        tree count = trip_count(iv, initial, final, cond);
        tree count_arg = fold_convert(size_type_node, unshare_expr(count));
        tree fp = build_pointer_type(float_type_node);
        gimple_seq seq = NULL;

        tree narg = to_val(count_arg, &seq);
        tree aptr = to_val(make_ptr_arg(mul->l->base, mul->l->k, initial, fp), &seq);
        tree bptr = to_val(make_ptr_arg(mul->r->base, mul->r->k, initial, fp), &seq);

        tree ftype = build_function_type_list(float_type_node, fp, fp,
                                              size_type_node, NULL_TREE);
        tree fndecl = runtime_fn("vuomp_vu0_dot", ftype);
        tree tmp = create_tmp_var(float_type_node, "vuomp_dot");
        gimple *call = gimple_build_call(fndecl, 3, aptr, bptr, narg);
        gimple_call_set_lhs(call, tmp);
        gimple_seq_add_stmt(&seq, call);
        gimple_seq_add_stmt(&seq, gimple_build_assign(rvar,
            build2(PLUS_EXPR, float_type_node, tmp, rvar)));

        for (gimple_stmt_iterator i = gsi_start_bb(body); !gsi_end_p(i); ) {
          gimple *s = gsi_stmt(i);
          if (gimple_code(s) == GIMPLE_OMP_CONTINUE) { gsi_next(&i); continue; }
          gsi_remove(&i, true);
        }
        gimple_stmt_iterator cont = gsi_start_bb(body);
        if (gsi_end_p(cont)) return;
        gsi_insert_seq_before(&cont, seq, GSI_SAME_STMT);
        rewrite_loop_once(gomp, body, iv, initial, count);
        if (debug_on())
          fprintf(stderr, "[ps2-vuomp] %s: lowering SIMD reduction (dot)\n",
                  function_name(fn));
        (void)red;
        return;
      }
    }
  }

  /* Find the single storing assignment and classify its RHS. */
  gimple *store_stmt = NULL;
  int stores = 0;
  for (gimple_stmt_iterator i = gsi_start_bb(body); !gsi_end_p(i); gsi_next(&i)) {
    gimple *s = gsi_stmt(i);
    if (gimple_code(s) != GIMPLE_ASSIGN) continue;
    tree lhs = gimple_assign_lhs(s);
    if (is_mem_code(TREE_CODE(lhs))) { store_stmt = s; stores++; }
  }
  if (!store_stmt || stores != 1) BAIL("store count != 1");

  tree store_mem = gimple_assign_lhs(store_stmt);
  MemInfo store = analyze_mem(store_mem, iv, defs, 4);
  if (!store.ok || !store.iv_dep) BAIL("store not iv-dependent unit-stride");

  Node *rhs = build_node(gimple_assign_rhs1(store_stmt), iv, defs, 4, 0);
  Kernel kern = match_kernel(rhs, store);
  if (kern.kind == K_NONE) {
    if (debug_on())
      fprintf(stderr, "[ps2-vuomp] %s: unsupported SIMD loop body, left scalar\n",
              function_name(fn));
    return;
  }
#undef BAIL

  /* Loop trip count. */
  tree ity = TREE_TYPE(iv);
  tree fin = fold_convert(ity, final);
  tree ini = fold_convert(ity, initial);
  tree count = fold_build2(MINUS_EXPR, ity, fin, ini);
  if (cond == LE_EXPR)
    count = fold_build2(PLUS_EXPR, ity, count, build_int_cst(ity, 1));
  count = fold_build2(MAX_EXPR, ity, count, build_int_cst(ity, 0));
  tree count_arg = fold_convert(size_type_node, unshare_expr(count));

  /* Build call operands.  Nested expression trees are lowered to GIMPLE
   * values, emitting any required intermediate statements into SEQ. */
  tree fp = build_pointer_type(float_type_node);
  gimple_seq seq = NULL;

  tree narg = to_val(count_arg, &seq);

  tree yptr = make_ptr_arg(store.base, store.k, initial, fp);
  tree yarg = to_val(yptr, &seq);

  tree xptr = make_ptr_arg(kern.a.base, kern.a.k, initial, fp);
  tree xarg = to_val(xptr, &seq);

  tree zarg = NULL_TREE;
  if (kern.kind == K_ADD || kern.kind == K_MUL) {
    tree zptr = make_ptr_arg(kern.b.base, kern.b.k, initial, fp);
    zarg = to_val(zptr, &seq);
  }

  tree atmp = NULL_TREE;
  if (kern.kind == K_SCALE || kern.kind == K_AXPY)
    atmp = make_scalar_arg(fn, kern.scalar ? kern.scalar->scalar : NULL_TREE,
                           &seq, float_type_node);

  tree ftype, fndecl;
  switch (kern.kind) {
    case K_COPY:
      ftype = build_function_type_list(void_type_node, fp, fp,
                                       size_type_node, NULL_TREE);
      fndecl = runtime_fn("vuomp_vu0_copy", ftype);
      gimple_seq_add_stmt(&seq, gimple_build_call(fndecl, 3, yarg, xarg, narg));
      break;
    case K_SCALE:
      ftype = build_function_type_list(void_type_node, fp, fp,
                                       float_type_node, size_type_node, NULL_TREE);
      fndecl = runtime_fn("vuomp_vu0_scale", ftype);
      gimple_seq_add_stmt(&seq, gimple_build_call(fndecl, 4, yarg, xarg, atmp, narg));
      break;
    case K_ADD:
      ftype = build_function_type_list(void_type_node, fp, fp, fp,
                                       size_type_node, NULL_TREE);
      fndecl = runtime_fn("vuomp_vu0_add", ftype);
      gimple_seq_add_stmt(&seq, gimple_build_call(fndecl, 4, yarg, xarg, zarg, narg));
      break;
    case K_MUL:
      ftype = build_function_type_list(void_type_node, fp, fp, fp,
                                       size_type_node, NULL_TREE);
      fndecl = runtime_fn("vuomp_vu0_mul", ftype);
      gimple_seq_add_stmt(&seq, gimple_build_call(fndecl, 4, yarg, xarg, zarg, narg));
      break;
    case K_AXPY:
      ftype = build_function_type_list(void_type_node, fp, fp,
                                       float_type_node, size_type_node, NULL_TREE);
      fndecl = runtime_fn("vuomp_vu0_axpy", ftype);
      gimple_seq_add_stmt(&seq, gimple_build_call(fndecl, 4, yarg, xarg, atmp, narg));
      break;
    default:
      return;
  }

  if (debug_on())
    fprintf(stderr, "[ps2-vuomp] %s: lowering SIMD loop kernel=%d\n",
            function_name(fn), (int)kern.kind);

  /* Remove the original body statements, keeping OMP_CONTINUE. */
  for (gimple_stmt_iterator i = gsi_start_bb(body); !gsi_end_p(i); ) {
    gimple *s = gsi_stmt(i);
    if (gimple_code(s) == GIMPLE_OMP_CONTINUE) { gsi_next(&i); continue; }
    gsi_remove(&i, true);
  }

  /* Emit the runtime sequence before OMP_CONTINUE. */
  gimple_stmt_iterator cont = gsi_start_bb(body);
  if (gsi_end_p(cont)) return;
  gsi_insert_seq_before(&cont, seq, GSI_SAME_STMT);

  /* Make the OMP construct execute its (now single-call) body exactly once
   * when the original trip count is positive, and zero times otherwise. */
  rewrite_loop_once(gomp, body, iv, initial, count);
}

} // namespace

int plugin_init(struct plugin_name_args *info, struct plugin_gcc_version *ver)
{
  (void)info;
  if (!plugin_default_version_check(ver, &gcc_version))
    return 1;

  static struct register_pass_info r;
  r.pass = new vuomp_pass(g);
  r.reference_pass_name = "cfg";
  r.ref_pass_instance_number = 1;
  r.pos_op = PASS_POS_INSERT_AFTER;
  register_callback("ps2_vu_omp", PLUGIN_PASS_MANAGER_SETUP, NULL, &r);
  return 0;
}
