#pragma GCC optimize("O3", "fast-math", "no-unroll-loops")
#include <stdint.h>
#include <math.h>
#include <string.h>

static inline float fast_rsqrtf(float x) {
#if defined(_EE)
    float r;
    __asm__("rsqrt.s %0, %1, %2" : "=f"(r) : "f"(1.0f), "f"(x));
    return r;
#else
    return 1.0f / sqrtf(x);
#endif
}

static inline int clamp_i(int v, int lo, int hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

/* Matches Fortran type, bind(C) :: shade_params_t (128 bytes) */
typedef struct {
    float hero_c[3];
    float hero_rot[9]; /* 3x3 column-major local->world */
    float cam_pos[3];
    float cam_rgt[3];
    float cam_upv[3];
    float cam_fwd[3];
    float ldir[3];
    float floor_y;
    float scr_w;
    float scr_h;
    float aspect;
    float tan_fov;
} ps2_shade_params_t;

_Static_assert(sizeof(ps2_shade_params_t) == 128, "ps2_shade_params_t size mismatch");

void ps2_mesh_shade_project_c(
    int32_t nv,
    const float *pos_local,
    const float *nrm_local,
    const float *mat_arr,
    const ps2_shade_params_t *params,
    int32_t *out_x16,
    int32_t *out_y16,
    int32_t *out_rx16,
    int32_t *out_ry16,
    int64_t *out_rgbaq_m,
    int64_t *out_xyzf_m,
    int64_t *out_rgbaq_r,
    int64_t *out_xyzf_r)
{
    const float hcx = params->hero_c[0],   hcy = params->hero_c[1],   hcz = params->hero_c[2];
    const float r00 = params->hero_rot[0], r10 = params->hero_rot[1], r20 = params->hero_rot[2];
    const float r01 = params->hero_rot[3], r11 = params->hero_rot[4], r21 = params->hero_rot[5];
    const float r02 = params->hero_rot[6], r12 = params->hero_rot[7], r22 = params->hero_rot[8];
    const float cpx = params->cam_pos[0],  cpy = params->cam_pos[1],  cpz = params->cam_pos[2];
    const float crx = params->cam_rgt[0],  cry = params->cam_rgt[1],  crz = params->cam_rgt[2];
    const float cux = params->cam_upv[0],  cuy = params->cam_upv[1],  cuz = params->cam_upv[2];
    const float cfx = params->cam_fwd[0],  cfy = params->cam_fwd[1],  cfz = params->cam_fwd[2];
    const float ldx = params->ldir[0],     ldy = params->ldir[1],     ldz = params->ldir[2];
    const float fy2     = 2.0f * params->floor_y;
    const float half_w  = 0.5f * params->scr_w;
    const float half_h  = 0.5f * params->scr_h;
    const float inv_tf  = 1.0f / params->tan_fov;
    const float inv_tfa = inv_tf / params->aspect;

    uint32_t q_u32 = 0x3f800000u; /* 1.0f */
    float q_one = 1.0f;
    memcpy(&q_u32, &q_one, 4);
    const uint64_t q_bits = ((uint64_t)q_u32) << 32;
    const uint64_t f_bits = ((uint64_t)255u) << 56;
    const uint64_t a_main = ((uint64_t)128u) << 24;
    const uint64_t a_refl = ((uint64_t)26u) << 24;
    const uint64_t rz_bits = ((uint64_t)1u) << 32;

    for (int32_t v = 0; v < nv; ++v) {
        const float lx = pos_local[v * 3 + 0];
        const float ly = pos_local[v * 3 + 1];
        const float lz = pos_local[v * 3 + 2];
        const float wx = hcx + r00 * lx + r01 * ly + r02 * lz;
        const float wy = hcy + r10 * lx + r11 * ly + r12 * lz;
        const float wz = hcz + r20 * lx + r21 * ly + r22 * lz;

        const float nlx = nrm_local[v * 3 + 0];
        const float nly = nrm_local[v * 3 + 1];
        const float nlz = nrm_local[v * 3 + 2];
        const float nx = r00 * nlx + r01 * nly + r02 * nlz;
        const float ny = r10 * nlx + r11 * nly + r12 * nlz;
        const float nz = r20 * nlx + r21 * nly + r22 * nlz;

        const float dx = wx - cpx, dy = wy - cpy, dz = wz - cpz;
        float zc = dx * cfx + dy * cfy + dz * cfz;
        if (zc < 0.25f) zc = 0.25f;
        const float inv_z = 1.0f / zc;
        const float u = (dx * crx + dy * cry + dz * crz) * inv_z * inv_tfa;
        const float vv = (dx * cux + dy * cuy + dz * cuz) * inv_z * inv_tf;
        const int32_t x16 = clamp_i((int)((2048.0f + (u + 1.0f) * half_w) * 16.0f + 0.5f), 16, 65520);
        const int32_t y16 = clamp_i((int)((2048.0f + (1.0f - vv) * half_h) * 16.0f + 0.5f), 16, 65520);
        const float z_mul = zc > 0.4f ? inv_z : 2.5f;
        const uint32_t z16 = (uint32_t)clamp_i((int)(26212.0f * z_mul + 0.5f), 120, 65530);
        out_x16[v] = x16;
        out_y16[v] = y16;
        out_xyzf_m[v] = (int64_t)((uint64_t)(uint32_t)x16 | (((uint64_t)(uint32_t)y16) << 16) |
                                   (((uint64_t)z16) << 32) | f_bits);

        const float rdy = (fy2 - wy) - cpy;
        float rzc = dx * cfx + rdy * cfy + dz * cfz;
        if (rzc < 0.25f) rzc = 0.25f;
        const float inv_rz = 1.0f / rzc;
        const float ru = (dx * crx + rdy * cry + dz * crz) * inv_rz * inv_tfa;
        const float rv = (dx * cux + rdy * cuy + dz * cuz) * inv_rz * inv_tf;
        const int32_t rx16 = clamp_i((int)((2048.0f + (ru + 1.0f) * half_w) * 16.0f + 0.5f), 16, 65520);
        const int32_t ry16 = clamp_i((int)((2048.0f + (1.0f - rv) * half_h) * 16.0f + 0.5f), 16, 65520);
        out_rx16[v] = rx16;
        out_ry16[v] = ry16;
        out_xyzf_r[v] = (int64_t)((uint64_t)(uint32_t)rx16 | (((uint64_t)(uint32_t)ry16) << 16) |
                                   rz_bits | f_bits);

        const float vlen = fast_rsqrtf(dx * dx + dy * dy + dz * dz + 1.0e-12f);
        const float vdx = -dx * vlen, vdy = -dy * vlen, vdz = -dz * vlen;

        float ndl = nx * ldx + ny * ldy + nz * ldz;
        if (ndl < 0.0f) ndl = 0.0f;
        const float hvx = ldx + vdx, hvy = ldy + vdy, hvz = ldz + vdz;
        const float hlen = fast_rsqrtf(hvx * hvx + hvy * hvy + hvz * hvz + 1.0e-12f);
        float ndh = (nx * hvx + ny * hvy + nz * hvz) * hlen;
        if (ndh < 0.0f) ndh = 0.0f;
        const float sp2 = ndh * ndh, sp4 = sp2 * sp2, sp8 = sp4 * sp4;
        const float spec = sp8 * sp8 * sp4;

        float ndv = nx * vdx + ny * vdy + nz * vdz;
        if (ndv < 0.0f) ndv = 0.0f;
        const float r1 = 1.0f - ndv;
        const float rim = r1 * r1 * r1;
        const float hemi = 0.5f + 0.5f * ny;

        float mv = mat_arr[v] - 1.0f;
        if (mv < 0.0f) mv = 0.0f; else if (mv > 1.0f) mv = 1.0f;
        const float br = 0.96f * (1.0f - mv) + 0.06f * mv;
        const float bg = 0.72f * (1.0f - mv) + 0.84f * mv;
        const float bb = 0.22f * (1.0f - mv) + 1.00f * mv;
        const float emiss = 0.24f * mv;

        const float lit = 0.14f + 0.16f * hemi + 0.96f * ndl + emiss;
        float rr = br * lit + 0.68f * spec + 0.26f * rim * 0.24f;
        float rg = bg * (lit + 0.02f + 0.04f * hemi) + 0.68f * spec + 0.26f * rim * 0.84f;
        float rb = bb * (lit + 0.06f + 0.10f * hemi) + 0.68f * spec + 0.26f * rim * 1.00f;

        if (rr > 1.35f) rr = 1.35f;
        if (rg > 1.35f) rg = 1.35f;
        if (rb > 1.35f) rb = 1.35f;
        float tr = rr * (1.18f - 0.34f * rr); if (tr > 1.0f) tr = 1.0f;
        float tg = rg * (1.18f - 0.34f * rg); if (tg > 1.0f) tg = 1.0f;
        float tb = rb * (1.18f - 0.34f * rb); if (tb > 1.0f) tb = 1.0f;

        const uint64_t ir = (uint64_t)clamp_i((int)(tr * 255.0f + 0.5f), 0, 255);
        const uint64_t ig = (uint64_t)clamp_i((int)(tg * 255.0f + 0.5f), 0, 255);
        const uint64_t ib = (uint64_t)clamp_i((int)(tb * 255.0f + 0.5f), 0, 255);
        const uint64_t rgb_q = ir | (ig << 8) | (ib << 16) | q_bits;
        out_rgbaq_m[v] = (int64_t)(rgb_q | a_main);
        out_rgbaq_r[v] = (int64_t)(rgb_q | a_refl);
    }
}
