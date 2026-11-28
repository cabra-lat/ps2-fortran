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
static int g_iop_inited = 0;
static char g_pad_buf[2][256] __attribute__((aligned(64)));
static int g_pad_port_open[2] = {0, 0};
static int g_pad_ds_configured[2] = {0, 0};
static int g_pad_act_ready[2] = {0, 0};

void hal_pad_scr_init(void)
{
    if (!g_scr_ready) {
        init_scr();
        scr_setbgcolor(0x00281408u);
        scr_setfontcolor(0x00FFFFFFu);
        scr_setCursor(0);
        scr_clear();
        g_scr_ready = 1;
    }
    if (!g_iop_inited) {
        sceSifInitRpc(0);
        if (SifLoadModule("rom0:SIO2MAN", 0, NULL) < 0)
            SifLoadModule("rom0:XSIO2MAN", 0, NULL);
        if (SifLoadModule("rom0:MCMAN", 0, NULL) < 0)
            SifLoadModule("rom0:XMCMAN", 0, NULL);
        if (SifLoadModule("rom0:MCSERV", 0, NULL) < 0)
            SifLoadModule("rom0:XMCSERV", 0, NULL);
        if (SifLoadModule("rom0:PADMAN", 0, NULL) < 0)
            SifLoadModule("rom0:XPADMAN", 0, NULL);
        mcInit(MC_TYPE_MC);
        padInit(0);
        g_iop_inited = 1;
    }
}

void ps2_fortran_write(const char *buf, unsigned len)
{
    if (!buf || len == 0)
        return;
    hal_pad_scr_init();
    scr_printf("%.*s", (int)len, buf);
    fioWrite(1, buf, len);
}

void hal_scr_home(void)
{
    hal_pad_scr_init();
    scr_setXY(0, 0);
}

void hal_scr_print_at(int col, int row, const char *s, int len)
{
    hal_pad_scr_init();
    scr_setXY(col, row);
    scr_printf("%.*s", len, s);
}

void hal_link_print(const char *s, int len)
{
    if (s && len > 0)
        fioWrite(1, s, (unsigned)len);
}

void hal_pad_poll(int port, int rumble, int *out_state, int *out_mode,
                  int *out_btns, int *out_lx, int *out_ly, int *out_rx, int *out_ry)
{
    struct padButtonStatus status;
    hal_pad_scr_init();

    if (port < 0 || port > 1)
        return;

    if (!g_pad_port_open[port]) {
        if (padPortOpen(port, 0, g_pad_buf[port]) != 0)
            g_pad_port_open[port] = 1;
    }

    int st = padGetState(port, 0);
    int mode = 0, btns = 0, lx = 128, ly = 128, rx = 128, ry = 128;

    if (st == PAD_STATE_DISCONN) {
        g_pad_ds_configured[port] = 0;
        g_pad_act_ready[port] = 0;
    } else if (st == PAD_STATE_STABLE || st == PAD_STATE_FINDCTP1) {
        if (!g_pad_ds_configured[port]) {
            int modes = padInfoMode(port, 0, PAD_MODETABLE, -1);
            for (int i = 0; i < modes; ++i) {
                if (padInfoMode(port, 0, PAD_MODETABLE, i) == PAD_TYPE_DUALSHOCK) {
                    padSetMainMode(port, 0, PAD_MMODE_DUALSHOCK, PAD_MMODE_UNLOCK);
                    break;
                }
            }
            if (padInfoAct(port, 0, -1, 0) > 0) {
                static const char align[6] = {0, 1, (char)0xff, (char)0xff, (char)0xff, (char)0xff};
                padSetActAlign(port, 0, align);
                g_pad_act_ready[port] = 1;
            }
            g_pad_ds_configured[port] = 1;
        }
        if (g_pad_act_ready[port] && padGetState(port, 0) == PAD_STATE_STABLE) {
            char act[6] = {rumble ? 1 : 0, (char)(rumble ? 160 : 0), 0, 0, 0, 0};
            padSetActDirect(port, 0, act);
        }
        mode = padInfoMode(port, 0, PAD_MODECURID, 0);
        if (padRead(port, 0, &status) != 0 && status.ok == 0) {
            btns = (int)(0xffffu ^ status.btns);
            lx = (int)status.ljoy_h;
            ly = (int)status.ljoy_v;
            rx = (int)status.rjoy_h;
            ry = (int)status.rjoy_v;
        }
    }

    *out_state = st;
    *out_mode = mode;
    *out_btns = btns;
    *out_lx = lx;
    *out_ly = ly;
    *out_rx = rx;
    *out_ry = ry;
}

int hal_mc_probe(int port, int *out_type, int *out_free, int *out_entries,
                 char *first_name, int max_name)
{
    static sceMcTblGetDir dir_tbl[16] __attribute__((aligned(64)));
    int ret = -1, mtype = 0, mfree = 0, mfmt = 0, entries = 0;
    hal_pad_scr_init();
    mcGetInfo(port, 0, &mtype, &mfree, &mfmt);
    mcSync(0, NULL, &ret);
    if (ret >= -2 && mtype == MC_TYPE_PS2) {
        int dret = 0;
        mcGetDir(port, 0, "/*", 0, 16, dir_tbl);
        mcSync(0, NULL, &dret);
        entries = dret;
        if (first_name && max_name > 0) {
            int idx = -1;
            for (int i = 0; i < dret && i < 16; ++i) {
                if (dir_tbl[i].EntryName[0] != '.') {
                    idx = i;
                    break;
                }
            }
            if (idx < 0 && dret > 0)
                idx = 0;
            int j = 0;
            if (idx >= 0) {
                while (j < max_name - 1 && dir_tbl[idx].EntryName[j] != '\0') {
                    first_name[j] = (char)dir_tbl[idx].EntryName[j];
                    ++j;
                }
            }
            for (; j < max_name; ++j)
                first_name[j] = ' ';
        }
    } else if (first_name && max_name > 0) {
        for (int j = 0; j < max_name; ++j)
            first_name[j] = ' ';
    }
    *out_type = mtype;
    *out_free = mfree;
    *out_entries = entries;
    return ret;
}

void hal_wait_frame(void)
{
    uint64_t t0 = ps2_fortran_timer_t0_ticks64();
    while ((ps2_fortran_timer_t0_ticks64() - t0) < 9600u) {
        RotateThreadReadyQueue(0);
    }
}
