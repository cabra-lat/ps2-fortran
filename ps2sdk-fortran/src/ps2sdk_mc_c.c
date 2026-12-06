#include <libmc.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

typedef struct ps2_mc_entry_c {
    int32_t size_bytes;
    uint32_t attr;
    char name[32];
} ps2_mc_entry_c_t;

_Static_assert(sizeof(ps2_mc_entry_c_t) == 40, "ps2_mc_entry_c_t size");
_Static_assert(offsetof(ps2_mc_entry_c_t, attr) == 4, "attr offset");
_Static_assert(offsetof(ps2_mc_entry_c_t, name) == 8, "name offset");

static sceMcTblGetDir s_mc_dir_buf[64] __attribute__((aligned(64)));

int ps2_mc_get_info_sync(int port, int slot, int *out_type, int *out_free,
                         int *out_fmt);
int ps2_mc_list_dir(int port, int slot, const char *path, int max_ent,
                    ps2_mc_entry_c_t *out_entries, int *out_count);

int
ps2_mc_get_info_sync(int port, int slot, int *out_type, int *out_free,
                     int *out_fmt)
{
    int ret = -1, mtype = 0, mfree = 0, mfmt = 0;
    int rc = mcGetInfo(port, slot, &mtype, &mfree, &mfmt);
    if (rc < 0)
        return rc;
    mcSync(MC_WAIT, NULL, &ret);
    if (out_type) *out_type = mtype;
    if (out_free) *out_free = mfree;
    if (out_fmt)  *out_fmt  = mfmt;
    return ret;
}

int
ps2_mc_list_dir(int port, int slot, const char *path, int max_ent,
                ps2_mc_entry_c_t *out_entries, int *out_count)
{
    int ret = -1, limit;
    if (path == NULL || out_entries == NULL || max_ent <= 0) {
        if (out_count) *out_count = 0;
        return -1;
    }
    limit = (max_ent > 64) ? 64 : max_ent;
    int rc = mcGetDir(port, slot, path, 0, limit, s_mc_dir_buf);
    if (rc < 0) {
        if (out_count) *out_count = 0;
        return rc;
    }
    mcSync(MC_WAIT, NULL, &ret);
    if (ret < 0) {
        if (out_count) *out_count = 0;
        return ret;
    }
    int count = (ret > limit) ? limit : ret;
    for (int i = 0; i < count; ++i) {
        out_entries[i].size_bytes = (int32_t)s_mc_dir_buf[i].FileSizeByte;
        out_entries[i].attr = (uint32_t)s_mc_dir_buf[i].AttrFile;
        memcpy(out_entries[i].name, s_mc_dir_buf[i].EntryName, 32);
    }
    if (out_count) *out_count = count;
    return ret;
}
