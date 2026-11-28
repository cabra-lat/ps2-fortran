#include <debug.h>
#include <dma.h>
#include <draw.h>
#include <draw2d.h>
#include <gif_tags.h>
#include <graph.h>
#include <gs_psm.h>
#include <kernel.h>
#include <packet.h>
#include <stdint.h>
#include <tamtypes.h>

static framebuffer_t g_frame;
static zbuffer_t g_z;
static packet_t *g_packet = NULL;
static qword_t *g_q = NULL;

void hal_gs_init(int width, int height)
{
    dma_channel_initialize(DMA_CHANNEL_GIF, NULL, 0);
    dma_channel_fast_waits(DMA_CHANNEL_GIF);

    g_frame.width = (unsigned int)width;
    g_frame.height = (unsigned int)height;
    g_frame.mask = 0;
    g_frame.psm = GS_PSM_32;
    g_frame.address = graph_vram_allocate(g_frame.width, g_frame.height,
                                          g_frame.psm, GRAPH_ALIGN_PAGE);

    g_z.enable = DRAW_DISABLE;
    g_z.mask = 1;
    g_z.method = ZTEST_METHOD_ALLPASS;
    g_z.zsm = GS_ZBUF_32;
    g_z.address = graph_vram_allocate(g_frame.width, g_frame.height,
                                      g_z.zsm, GRAPH_ALIGN_PAGE);

    graph_initialize(g_frame.address, (int)g_frame.width, (int)g_frame.height,
                     (int)g_frame.psm, 0, 0);

    g_packet = packet_init(256, PACKET_NORMAL);
    qword_t *q = g_packet->data;
    q = draw_setup_environment(q, 0, &g_frame, &g_z);
    q = draw_finish(q);
    dma_channel_send_normal(DMA_CHANNEL_GIF, g_packet->data,
                            (int)(q - g_packet->data), 0, 0);
    dma_wait_fast();
}

void hal_gs_begin_frame(int r, int g, int b)
{
    packet_reset(g_packet);
    g_q = g_packet->data;
    g_q = draw_disable_tests(g_q, 0, &g_z);
    g_q = draw_clear(g_q, 0, 0.0f, 0.0f,
                     (float)g_frame.width, (float)g_frame.height, r, g, b);
}

void hal_gs_draw_triangle(const float *xy, const uint8_t *rgba)
{
    triangle_t tri;
    tri.v0.x = xy[0];
    tri.v0.y = xy[1];
    tri.v0.z = 1;
    tri.v1.x = xy[2];
    tri.v1.y = xy[3];
    tri.v1.z = 1;
    tri.v2.x = xy[4];
    tri.v2.y = xy[5];
    tri.v2.z = 1;
    tri.color.r = rgba[0];
    tri.color.g = rgba[1];
    tri.color.b = rgba[2];
    tri.color.a = rgba[3];
    tri.color.q = 1.0f;
    g_q = draw_triangle_filled(g_q, 0, &tri);
}

void hal_gs_present(void)
{
    g_q = draw_finish(g_q);
    dma_channel_send_normal(DMA_CHANNEL_GIF, g_packet->data,
                            (int)(g_q - g_packet->data), 0, 0);
    draw_wait_finish();
    graph_wait_vsync();
}

void hal_gs_shutdown(void)
{
    draw_wait_finish();
    if (g_packet != NULL) {
        packet_free(g_packet);
        g_packet = NULL;
    }
    dma_channel_shutdown(DMA_CHANNEL_GIF, 0);
    /* Restore visible GS text mode without disabling CRTC sync, which can
     * stall ps2link resets on real hardware if graph_shutdown() blanks GS. */
    init_scr();
    scr_setCursor(0);
    scr_printf("gs_triangle: rendered 120 frames\n");
}
