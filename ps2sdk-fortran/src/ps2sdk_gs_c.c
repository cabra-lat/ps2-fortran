#include <draw.h>
#include <graph.h>
#include <packet.h>
#include <stddef.h>
#include <stdint.h>

_Static_assert(sizeof(framebuffer_t) == 20, "framebuffer_t size");
_Static_assert(offsetof(framebuffer_t, address) == 0, "fb address");
_Static_assert(offsetof(framebuffer_t, mask) == 16, "fb mask");
_Static_assert(sizeof(zbuffer_t) == 20, "zbuffer_t size");
_Static_assert(offsetof(zbuffer_t, mask) == 16, "z mask");
_Static_assert(sizeof(texbuffer_t) == 16, "texbuffer_t size");
_Static_assert(sizeof(clutbuffer_t) == 20, "clutbuffer_t size");
_Static_assert(sizeof(prim_t) == 8, "prim_t size");
_Static_assert(sizeof(blend_t) == 5, "blend_t size");
_Static_assert(sizeof(atest_t) == 4, "atest_t size");
_Static_assert(sizeof(dtest_t) == 2, "dtest_t size");
_Static_assert(sizeof(ztest_t) == 2, "ztest_t size");

qword_t *ps2_packet_data(packet_t *packet);
int ps2_packet_qwords(const packet_t *packet, const qword_t *q);
qword_t *ps2_draw_point(qword_t *q, int ctx, float x, float y, unsigned int z,
                        unsigned char r, unsigned char g, unsigned char b,
                        unsigned char a);
qword_t *ps2_draw_line(qword_t *q, int ctx,
                       float x0, float y0, unsigned int z0,
                       float x1, float y1, unsigned int z1,
                       unsigned char r, unsigned char g, unsigned char b,
                       unsigned char a);
qword_t *ps2_draw_triangle_filled(qword_t *q, int ctx,
                                  const float *xy, const unsigned int *z3,
                                  const unsigned char *rgba);
qword_t *ps2_draw_triangle_outline(qword_t *q, int ctx,
                                   const float *xy, const unsigned int *z3,
                                   const unsigned char *rgba);
qword_t *ps2_draw_rect_filled(qword_t *q, int ctx,
                              float x0, float y0, unsigned int z0,
                              float x1, float y1, unsigned int z1,
                              unsigned char r, unsigned char g, unsigned char b,
                              unsigned char a);
qword_t *ps2_draw_rect_outline(qword_t *q, int ctx,
                               float x0, float y0, unsigned int z0,
                               float x1, float y1, unsigned int z1,
                               unsigned char r, unsigned char g, unsigned char b,
                               unsigned char a);
qword_t *ps2_draw_rect_textured(qword_t *q, int ctx,
                                float x0, float y0, unsigned int z0,
                                float u0, float v0,
                                float x1, float y1, unsigned int z1,
                                float u1, float v1,
                                unsigned char r, unsigned char g,
                                unsigned char b, unsigned char a);

qword_t *
ps2_packet_data(packet_t *packet)
{
    return packet_get_qword(packet);
}

int
ps2_packet_qwords(const packet_t *packet, const qword_t *q)
{
    if (packet == NULL || packet->data == NULL || q == NULL)
        return 0;
    return (int)(q - packet->data);
}

static color_t
make_color(unsigned char r, unsigned char g, unsigned char b, unsigned char a)
{
    color_t c;
    c.r = r;
    c.g = g;
    c.b = b;
    c.a = a;
    c.q = 1.0f;
    return c;
}

qword_t *
ps2_draw_point(qword_t *q, int ctx, float x, float y, unsigned int z,
               unsigned char r, unsigned char g, unsigned char b,
               unsigned char a)
{
    point_t pt;
    pt.v0.x = x;
    pt.v0.y = y;
    pt.v0.z = z;
    pt.color = make_color(r, g, b, a);
    return draw_point(q, ctx, &pt);
}

qword_t *
ps2_draw_line(qword_t *q, int ctx,
              float x0, float y0, unsigned int z0,
              float x1, float y1, unsigned int z1,
              unsigned char r, unsigned char g, unsigned char b,
              unsigned char a)
{
    line_t ln;
    ln.v0.x = x0; ln.v0.y = y0; ln.v0.z = z0;
    ln.v1.x = x1; ln.v1.y = y1; ln.v1.z = z1;
    ln.color = make_color(r, g, b, a);
    return draw_line(q, ctx, &ln);
}

static void
fill_triangle(triangle_t *tri, const float *xy, const unsigned int *z3,
              const unsigned char *rgba)
{
    tri->v0.x = xy[0]; tri->v0.y = xy[1]; tri->v0.z = z3 ? z3[0] : 1u;
    tri->v1.x = xy[2]; tri->v1.y = xy[3]; tri->v1.z = z3 ? z3[1] : 1u;
    tri->v2.x = xy[4]; tri->v2.y = xy[5]; tri->v2.z = z3 ? z3[2] : 1u;
    tri->color = make_color(rgba[0], rgba[1], rgba[2], rgba[3]);
}

qword_t *
ps2_draw_triangle_filled(qword_t *q, int ctx,
                         const float *xy, const unsigned int *z3,
                         const unsigned char *rgba)
{
    triangle_t tri;
    fill_triangle(&tri, xy, z3, rgba);
    return draw_triangle_filled(q, ctx, &tri);
}

qword_t *
ps2_draw_triangle_outline(qword_t *q, int ctx,
                          const float *xy, const unsigned int *z3,
                          const unsigned char *rgba)
{
    triangle_t tri;
    fill_triangle(&tri, xy, z3, rgba);
    return draw_triangle_outline(q, ctx, &tri);
}

qword_t *
ps2_draw_rect_filled(qword_t *q, int ctx,
                     float x0, float y0, unsigned int z0,
                     float x1, float y1, unsigned int z1,
                     unsigned char r, unsigned char g, unsigned char b,
                     unsigned char a)
{
    rect_t rc;
    rc.v0.x = x0; rc.v0.y = y0; rc.v0.z = z0;
    rc.v1.x = x1; rc.v1.y = y1; rc.v1.z = z1;
    rc.color = make_color(r, g, b, a);
    return draw_rect_filled(q, ctx, &rc);
}

qword_t *
ps2_draw_rect_outline(qword_t *q, int ctx,
                      float x0, float y0, unsigned int z0,
                      float x1, float y1, unsigned int z1,
                      unsigned char r, unsigned char g, unsigned char b,
                      unsigned char a)
{
    rect_t rc;
    rc.v0.x = x0; rc.v0.y = y0; rc.v0.z = z0;
    rc.v1.x = x1; rc.v1.y = y1; rc.v1.z = z1;
    rc.color = make_color(r, g, b, a);
    return draw_rect_outline(q, ctx, &rc);
}

qword_t *
ps2_draw_rect_textured(qword_t *q, int ctx,
                       float x0, float y0, unsigned int z0,
                       float u0, float v0,
                       float x1, float y1, unsigned int z1,
                       float u1, float v1,
                       unsigned char r, unsigned char g,
                       unsigned char b, unsigned char a)
{
    texrect_t tr;
    tr.v0.x = x0; tr.v0.y = y0; tr.v0.z = z0;
    tr.t0.u = u0; tr.t0.v = v0;
    tr.v1.x = x1; tr.v1.y = y1; tr.v1.z = z1;
    tr.t1.u = u1; tr.t1.v = v1;
    tr.color = make_color(r, g, b, a);
    return draw_rect_textured(q, ctx, &tr);
}
