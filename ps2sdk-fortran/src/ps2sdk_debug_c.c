#define NEWLIB_PORT_AWARE
#include <debug.h>
#include <fileio.h>
#include <stddef.h>

static int s_scr_initialized = 0;

void ps2_scr_init_once(void);
void ps2_scr_reinit(void);
void ps2_scr_write(const char *buf, int len);
void ps2_scr_write_at(int col, int row, const char *buf, int len);
void ps2_tee_write(const char *buf, unsigned len);

void
ps2_scr_init_once(void)
{
    if (!s_scr_initialized) {
        init_scr();
        s_scr_initialized = 1;
    }
}

void
ps2_scr_reinit(void)
{
    init_scr();
    s_scr_initialized = 1;
}

void
ps2_scr_write(const char *buf, int len)
{
    if (buf == NULL || len <= 0)
        return;
    ps2_scr_init_once();
    scr_printf("%.*s", len, buf);
}

void
ps2_scr_write_at(int col, int row, const char *buf, int len)
{
    if (buf == NULL || len <= 0)
        return;
    ps2_scr_init_once();
    scr_setXY(col, row);
    scr_printf("%.*s", len, buf);
}

void
ps2_tee_write(const char *buf, unsigned len)
{
    if (buf == NULL || len == 0)
        return;
    ps2_scr_init_once();
    scr_printf("%.*s", (int)len, buf);
    fioWrite(1, buf, (int)len);
}
