#include <libpad.h>
#include <stddef.h>

_Static_assert(sizeof(struct padButtonStatus) == 32,
               "padButtonStatus size mismatch");

static char s_pad_dma_buf[2][1][256] __attribute__((aligned(64)));

int ps2_pad_open_default(int port, int slot);
int ps2_pad_read_status(int port, int slot, int *btns, int *lx, int *ly,
                        int *rx, int *ry, int *mode, int *ok);
int ps2_pad_read_pressure(int port, int slot, int *btns, int axes4[4],
                          int press12[12], int *mode, int *ok);

int
ps2_pad_open_default(int port, int slot)
{
    if (port < 0 || port >= 2 || slot != 0)
        return 0;
    return padPortOpen(port, slot, s_pad_dma_buf[port][slot]);
}

int
ps2_pad_read_status(int port, int slot, int *btns, int *lx, int *ly,
                    int *rx, int *ry, int *mode, int *ok)
{
    struct padButtonStatus st;
    int rc = (int)padRead(port, slot, &st);
    if (rc == 0) {
        if (btns) *btns = 0;
        if (lx)   *lx   = 128;
        if (ly)   *ly   = 128;
        if (rx)   *rx   = 128;
        if (ry)   *ry   = 128;
        if (mode) *mode = 0;
        if (ok)   *ok   = 0;
        return 0;
    }
    if (btns) *btns = (int)(0xffffu ^ st.btns);
    if (lx)   *lx   = (int)st.ljoy_h;
    if (ly)   *ly   = (int)st.ljoy_v;
    if (rx)   *rx   = (int)st.rjoy_h;
    if (ry)   *ry   = (int)st.rjoy_v;
    if (mode) *mode = (int)st.mode;
    if (ok)   *ok   = (st.ok == 0) ? 1 : 0;
    return 1;
}

int
ps2_pad_read_pressure(int port, int slot, int *btns, int axes4[4],
                      int press12[12], int *mode, int *ok)
{
    struct padButtonStatus st;
    int rc = (int)padRead(port, slot, &st);
    if (rc == 0) {
        if (btns) *btns = 0;
        if (axes4) {
            axes4[0] = 128; axes4[1] = 128; axes4[2] = 128; axes4[3] = 128;
        }
        if (press12) {
            for (int i = 0; i < 12; ++i)
                press12[i] = 0;
        }
        if (mode) *mode = 0;
        if (ok)   *ok   = 0;
        return 0;
    }
    if (btns) *btns = (int)(0xffffu ^ st.btns);
    if (axes4) {
        axes4[0] = (int)st.ljoy_h;
        axes4[1] = (int)st.ljoy_v;
        axes4[2] = (int)st.rjoy_h;
        axes4[3] = (int)st.rjoy_v;
    }
    if (press12) {
        press12[0]  = (int)st.right_p;
        press12[1]  = (int)st.left_p;
        press12[2]  = (int)st.up_p;
        press12[3]  = (int)st.down_p;
        press12[4]  = (int)st.triangle_p;
        press12[5]  = (int)st.circle_p;
        press12[6]  = (int)st.cross_p;
        press12[7]  = (int)st.square_p;
        press12[8]  = (int)st.l1_p;
        press12[9]  = (int)st.r1_p;
        press12[10] = (int)st.l2_p;
        press12[11] = (int)st.r2_p;
    }
    if (mode) *mode = (int)st.mode;
    if (ok)   *ok   = (st.ok == 0) ? 1 : 0;
    return 1;
}
