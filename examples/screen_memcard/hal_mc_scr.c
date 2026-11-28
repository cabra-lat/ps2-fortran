#define NEWLIB_PORT_AWARE
#include <debug.h>
#include <fileio.h>
#include <kernel.h>
#include <libmc.h>
#include <libpad.h>
#include <loadfile.h>
#include <ps2_fortran.h>
#include <sifrpc.h>
#include <stdint.h>

static int g_scr_ready = 0;
static int g_iop_sio_ready = 0;
static char g_pad_buf[2][256] __attribute__((aligned(64)));
static int g_pad_inited = 0;

void hal_scr_ensure(void)
{
    if (!g_scr_ready) {
        init_scr();
        scr_setCursor(0);
        g_scr_ready = 1;
    }
}

/* Override weak ps2_fortran_write() so PRINT * / runtime diagnostics echo to
 * BOTH the PS2 GS screen (TV/monitor) AND ps2link host console. */
void ps2_fortran_write(const char *buf, unsigned len)
{
    if (!buf || len == 0)
        return;
    hal_scr_ensure();
    scr_printf("%.*s", (int)len, buf);
    fioWrite(1, buf, len);
}

static void hal_iop_sio_init(void)
{
    if (g_iop_sio_ready)
        return;
    sceSifInitRpc(0);
    /* Try standard ROM modules first, fall back to slim XM* if missing */
    if (SifLoadModule("rom0:SIO2MAN", 0, NULL) < 0)
        SifLoadModule("rom0:XSIO2MAN", 0, NULL);
    if (SifLoadModule("rom0:MCMAN", 0, NULL) < 0)
        SifLoadModule("rom0:XMCMAN", 0, NULL);
    if (SifLoadModule("rom0:MCSERV", 0, NULL) < 0)
        SifLoadModule("rom0:XMCSERV", 0, NULL);
    if (SifLoadModule("rom0:PADMAN", 0, NULL) < 0)
        SifLoadModule("rom0:XPADMAN", 0, NULL);
    g_iop_sio_ready = 1;
}

int hal_mc_init_and_probe(int port, int *out_type, int *out_free,
                          int *out_format, int *out_entries)
{
    int ret = 0;
    static int mc_inited = 0;
    static sceMcTblGetDir dir_tbl[32] __attribute__((aligned(64)));

    hal_scr_ensure();
    hal_iop_sio_init();
    if (!mc_inited) {
        mcInit(MC_TYPE_MC);
        mc_inited = 1;
    }

    int mtype = 0, mfree = 0, mfmt = 0;
    mcGetInfo(port, 0, &mtype, &mfree, &mfmt);
    mcSync(0, NULL, &ret);

    if (out_type) *out_type = mtype;
    if (out_free) *out_free = mfree;
    if (out_format) *out_format = mfmt;

    int entries = 0;
    if (ret >= -2 && mtype == MC_TYPE_PS2) {
        int dret = 0;
        mcGetDir(port, 0, "/*", 0, 32, dir_tbl);
        mcSync(0, NULL, &dret);
        entries = dret;
    }
    if (out_entries) *out_entries = entries;
    return ret;
}

int hal_pad_probe(int port, int *out_state, int *out_mode, int *out_btns,
                  int *out_lx, int *out_ly, int *out_rx, int *out_ry)
{
    struct padButtonStatus status;
    static int port_open[2] = {0, 0};

    hal_scr_ensure();
    hal_iop_sio_init();
    if (!g_pad_inited) {
        padInit(0);
        g_pad_inited = 1;
    }

    if (port < 0 || port > 1)
        return 0;

    if (!port_open[port]) {
        if (padPortOpen(port, 0, g_pad_buf[port]) != 0)
            port_open[port] = 1;
    }

    int st = padGetState(port, 0);
    /* Wait briefly for pad state machine to settle (non-blocking bounded poll) */
    for (int i = 0; i < 60000 && st != PAD_STATE_STABLE && st != PAD_STATE_FINDCTP1; ++i) {
        if (st == PAD_STATE_DISCONN && i > 10000)
            break;
        st = padGetState(port, 0);
    }

    int mode = 0, btns = 0, lx = 128, ly = 128, rx = 128, ry = 128, ok = 0;
    if (st == PAD_STATE_STABLE || st == PAD_STATE_FINDCTP1) {
        mode = padInfoMode(port, 0, PAD_MODECURID, 0);
        if (padRead(port, 0, &status) != 0 && status.ok == 0) {
            btns = (int)(0xffffu ^ status.btns);
            lx = (int)status.ljoy_h;
            ly = (int)status.ljoy_v;
            rx = (int)status.rjoy_h;
            ry = (int)status.rjoy_v;
            ok = 1;
        }
    }

    if (out_state) *out_state = st;
    if (out_mode) *out_mode = mode;
    if (out_btns) *out_btns = btns;
    if (out_lx) *out_lx = lx;
    if (out_ly) *out_ly = ly;
    if (out_rx) *out_rx = rx;
    if (out_ry) *out_ry = ry;
    return ok;
}
