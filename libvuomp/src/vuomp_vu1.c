/* libvuomp - VIF1/VU1 streaming runtime.
 *
 * This is a direct C port of the packet layout validated on real hardware by
 * ps2sdk-fortran/src/ps2sdk_vu.f90.  Keeping the byte-for-byte tag sequence
 * (REF tag followed by STCYCL/UNPACK, CNT-wrapped FLUSH/MSCAL) avoids relying
 * on higher-level packet helpers whose REF semantics differ subtly.
 */
#include "vuomp.h"

#include "dma.h"
#include "kernel.h"

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define VIF_NOP    0u
#define VIF_STCYCL 1u
#define VIF_OFFSET 2u
#define VIF_BASE   3u
#define VIF_STMOD  5u
#define VIF_FLUSHE 16u
#define VIF_FLUSH  17u
#define VIF_FLUSHA 19u
#define VIF_MSCAL  20u
#define VIF_MPG    74u

#define VIF_UNPACK_BASE 0x60u
#define UNPACK_V4_32    0x0Cu

#define DMA_TAG_CNT 1u
#define DMA_TAG_REF 3u
#define DMA_TAG_END 7u

#define VUOMP_ALIGN 64u

typedef struct {
    uint32_t *raw;
    uint32_t *words;   /* 64-byte aligned view of raw */
    size_t cap_words;
    size_t pos;
    int open_tag_word; /* index of the tag's first word + 1, 0 = closed */
} packet_t;

static uint32_t vif_code(uint32_t imm, uint32_t num, uint32_t cmd, int irq)
{
    return (imm & 0xffffu) | ((num & 0xffu) << 16) |
           ((cmd & 0x7fu) << 24) | (irq ? 0x80000000u : 0u);
}

static uint32_t vif_nop(void) { return vif_code(0, 0, VIF_NOP, 0); }
static uint32_t vif_stcycl(uint32_t wl, uint32_t cl)
{
    return vif_code((cl & 0xffu) | ((wl & 0xffu) << 8), 0, VIF_STCYCL, 0);
}
static uint32_t vif_stmod(uint32_t mode)
{
    return vif_code(mode & 3u, 0, VIF_STMOD, 0);
}
static uint32_t vif_base(uint32_t base)
{
    return vif_code(base & 0x3ffu, 0, VIF_BASE, 0);
}
static uint32_t vif_offset(uint32_t offset)
{
    return vif_code(offset & 0x3ffu, 0, VIF_OFFSET, 0);
}
static uint32_t vif_flushe(void) { return vif_code(0, 0, VIF_FLUSHE, 0); }
static uint32_t vif_flush(void) { return vif_code(0, 0, VIF_FLUSH, 0); }
static uint32_t vif_mscal(uint32_t addr)
{
    return vif_code(addr & 0xffffu, 0, VIF_MSCAL, 0);
}
static uint32_t vif_mpg(uint32_t num, uint32_t addr)
{
    uint32_t n = (num == 256u) ? 0u : (num & 0xffu);
    return vif_code(addr & 0xffffu, n, VIF_MPG, 0);
}
static uint32_t vif_unpack(uint32_t mode, uint32_t vu_addr, uint32_t num,
                           int dbl_buf)
{
    uint32_t imm = vu_addr & 0x3ffu;
    uint32_t n;
    imm |= (1u << 14);            /* unsigned */
    if (dbl_buf) imm |= (1u << 15);
    n = (num == 256u) ? 0u : (num & 0xffu);
    return vif_code(imm, n, VIF_UNPACK_BASE | (mode & 15u), 0);
}

static int pkt_init(packet_t *p, size_t max_words)
{
    uintptr_t raw_addr, aligned;
    size_t off_words;

    memset(p, 0, sizeof(*p));
    p->raw = (uint32_t *)malloc((max_words + 32) * sizeof(uint32_t));
    if (!p->raw) return -1;
    raw_addr = (uintptr_t)p->raw;
    aligned = (raw_addr + VUOMP_ALIGN - 1u) & ~(uintptr_t)(VUOMP_ALIGN - 1u);
    off_words = (size_t)((aligned - raw_addr) / sizeof(uint32_t));
    p->words = p->raw + off_words;
    p->cap_words = max_words;
    p->pos = 0;
    p->open_tag_word = 0;
    return 0;
}

static void pkt_free(packet_t *p)
{
    free(p->raw);
    memset(p, 0, sizeof(*p));
}

static void pkt_push_u32(packet_t *p, uint32_t w)
{
    if (p->pos < p->cap_words) p->words[p->pos++] = w;
}

static void pkt_push_u64(packet_t *p, uint64_t v)
{
    pkt_push_u32(p, (uint32_t)(v & 0xffffffffu));
    pkt_push_u32(p, (uint32_t)(v >> 32));
}

static void pkt_pad128(packet_t *p)
{
    while ((p->pos & 3u) != 0u) pkt_push_u32(p, vif_nop());
}

static void pkt_add_tag(packet_t *p, uint32_t tag_id, uint32_t qwc,
                        const void *addr, uint32_t w2, uint32_t w3)
{
    pkt_pad128(p);
    pkt_push_u32(p, (qwc & 0xffffu) | ((tag_id & 7u) << 28));
    pkt_push_u32(p, (uint32_t)((uintptr_t)addr & 0x7fffffffu));
    pkt_push_u32(p, w2);
    pkt_push_u32(p, w3);
}

static void pkt_open_cnt(packet_t *p, uint32_t w2, uint32_t w3)
{
    pkt_pad128(p);
    p->open_tag_word = (int)p->pos + 1;
    pkt_add_tag(p, DMA_TAG_CNT, 0, NULL, w2, w3);
}

static void pkt_close_cnt(packet_t *p)
{
    size_t qwc_body;
    if (p->open_tag_word <= 0) return;
    pkt_pad128(p);
    qwc_body = ((p->pos - (size_t)(p->open_tag_word - 1)) / 4u) - 1u;
    p->words[p->open_tag_word] =
        (p->words[p->open_tag_word] & ~0xffffu) | (uint32_t)(qwc_body & 0xffffu);
    p->open_tag_word = 0;
}

static void pkt_add_unpack_ref(packet_t *p, uint32_t vu_addr,
                               const void *data, uint32_t qwc, int dbl_buf)
{
    uint32_t done = 0;
    while (done < qwc) {
        uint32_t chunk = qwc - done;
        if (chunk > 256u) chunk = 256u;
        pkt_add_tag(p, DMA_TAG_REF, chunk,
                    (const uint8_t *)data + (size_t)done * 16u,
                    vif_stcycl(1, 1),
                    vif_unpack(UNPACK_V4_32, vu_addr + done, chunk, dbl_buf));
        done += chunk;
    }
}

static void pkt_add_mscal(packet_t *p, uint32_t addr, int do_flush)
{
    pkt_add_tag(p, DMA_TAG_CNT, 0, NULL,
                do_flush ? vif_flush() : vif_nop(), vif_mscal(addr));
}

static void pkt_add_flush(packet_t *p)
{
    pkt_add_tag(p, DMA_TAG_CNT, 0, NULL, vif_flush(), vif_nop());
}

static int pkt_send(packet_t *p, int wait_done)
{
    int rc;
    pkt_add_tag(p, DMA_TAG_END, 0, NULL, vif_nop(), vif_nop());
    FlushCache(WRITEBACK_DCACHE);
    rc = dma_channel_send_chain(DMA_CHANNEL_VIF1, p->words, 0,
                                DMA_FLAG_TRANSFERTAG, 0);
    if (wait_done) rc = dma_channel_wait(DMA_CHANNEL_VIF1, 0);
    return rc;
}

void vuomp_vu1_init(void)
{
    dma_channel_initialize(DMA_CHANNEL_VIF1, NULL, 0);
    dma_channel_fast_waits(DMA_CHANNEL_VIF1);
}

void vuomp_vu1_upload(const uint64_t *ucode, size_t n_insns, unsigned vu_addr)
{
    packet_t p;
    size_t done = 0;
    size_t need = (n_insns + 1) / 2 + ((n_insns + 255) / 256) * 2 + 8;

    if (!ucode || n_insns == 0) return;
    if (pkt_init(&p, need) != 0) return;
    while (done < n_insns) {
        size_t chunk = n_insns - done;
        size_t i;
        if (chunk > 256) chunk = 256;
        pkt_open_cnt(&p, vif_flushe(), vif_mpg((uint32_t)chunk, vu_addr + (uint32_t)done));
        for (i = 0; i < chunk; i++) pkt_push_u64(&p, ucode[done + i]);
        pkt_close_cnt(&p);
        done += chunk;
    }
    pkt_send(&p, 1);
    pkt_free(&p);
}

void vuomp_vu1_double_buffer(unsigned base_qw, unsigned offset_qw)
{
    packet_t p;
    if (pkt_init(&p, 16) != 0) return;
    pkt_add_tag(&p, DMA_TAG_CNT, 0, NULL, vif_stcycl(1, 1), vif_stmod(0));
    pkt_add_tag(&p, DMA_TAG_END, 0, NULL, vif_base(base_qw), vif_offset(offset_qw));
    pkt_send(&p, 1);
    pkt_free(&p);
}

void vuomp_vu1_kick(const void *data, unsigned qwc, unsigned vu_addr,
                    unsigned start_pc, int double_buffered)
{
    packet_t p;
    size_t need = ((size_t)qwc + 255) / 256 * 8 + 16;
    if (qwc == 0) return;
    if (pkt_init(&p, need) != 0) return;
    pkt_add_unpack_ref(&p, vu_addr, data, qwc, double_buffered != 0);
    pkt_add_mscal(&p, start_pc, 1);
    pkt_add_flush(&p);
    pkt_send(&p, 1);
    pkt_free(&p);
}
