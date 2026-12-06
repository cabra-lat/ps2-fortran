#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _EE
#include <fcntl.h>
#include <unistd.h>
#include <loadfile.h>
#include <netman.h>
#include <ps2ip.h>
#endif

#define REMOTE_QUEUE_CAP 16
#define REMOTE_CMD_LEN   128
#define REMOTE_STATE_LEN 256

typedef struct {
    int32_t buttons;
    int32_t tap_mask;
    int32_t lx;
    int32_t ly;
    int32_t rx;
    int32_t ry;
    int32_t ttl;
} ps2_vpad_t;

static ps2_vpad_t s_vpad[2];
static char       s_cmd_q[REMOTE_QUEUE_CAP][REMOTE_CMD_LEN];
static int32_t    s_q_head = 0;
static int32_t    s_q_tail = 0;
static int32_t    s_q_count = 0;

static char       s_state_str[REMOTE_STATE_LEN];
static int32_t    s_inited = 0;
static int32_t    s_host_boot = 0;
static int32_t    s_host_poll = 0;
static int32_t    s_net_ready = 0;
static int32_t    s_sock = -1;
static int32_t    s_quit_flag = 0;
static int32_t    s_seen_timer = 0;
static int32_t    s_frame_ctr = 0;
static int32_t    s_last_seq = 0;
static int32_t    s_state_dirty = 0;
static int32_t    s_host_cmd_missing = 0;

#ifdef _EE
__attribute__((weak)) extern unsigned char ps2_remote_dev9_irx[];
__attribute__((weak)) extern unsigned int  ps2_remote_dev9_irx_size;
__attribute__((weak)) extern unsigned char ps2_remote_netman_irx[];
__attribute__((weak)) extern unsigned int  ps2_remote_netman_irx_size;
__attribute__((weak)) extern unsigned char ps2_remote_smap_irx[];
__attribute__((weak)) extern unsigned int  ps2_remote_smap_irx_size;
#endif

static int32_t clamp_i32(int32_t v, int32_t lo, int32_t hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static void enqueue_cmd_cstr(const char *s) {
    while (*s == ' ' || *s == '\t') s++;
    if (!*s) return;
    if (s_q_count >= REMOTE_QUEUE_CAP) return;
    int32_t len = (int32_t)strlen(s);
    while (len > 0 && (s[len - 1] == ' ' || s[len - 1] == '\t' || s[len - 1] == '\r' || s[len - 1] == '\n')) {
        len--;
    }
    if (len <= 0) return;
    if (len >= REMOTE_CMD_LEN) len = REMOTE_CMD_LEN - 1;
    memcpy(s_cmd_q[s_q_tail], s, (size_t)len);
    s_cmd_q[s_q_tail][len] = '\0';
    s_q_tail = (s_q_tail + 1) % REMOTE_QUEUE_CAP;
    s_q_count++;
}

static void parse_remote_line(const char *raw_line,
                              int32_t send_udp_reply,
                              const void *from_addr,
                              int32_t from_len) {
    char line[256];
    int32_t len = (int32_t)strlen(raw_line);
    while (len > 0 && (raw_line[len - 1] == '\r' || raw_line[len - 1] == '\n' ||
                       raw_line[len - 1] == ' '  || raw_line[len - 1] == '\t')) {
        len--;
    }
    if (len <= 0) return;
    if (len >= (int32_t)sizeof(line)) len = (int32_t)sizeof(line) - 1;
    memcpy(line, raw_line, (size_t)len);
    line[len] = '\0';

    const char *p = line;
    while (*p == ' ' || *p == '\t') p++;
    if (!*p || *p == '#') return;

    s_seen_timer = 180;

    if (strncmp(p, "PAD ", 4) == 0) {
        int32_t port = 0, btn = 0, lx = 128, ly = 128, rx = 128, ry = 128, ttl = 20;
        int parsed = sscanf(p + 4, "%d %x %d %d %d %d %d", &port, &btn, &lx, &ly, &rx, &ry, &ttl);
        if (parsed >= 2 && (port == 0 || port == 1)) {
            s_vpad[port].buttons = btn & 0xFFFF;
            s_vpad[port].lx = clamp_i32(lx, 0, 255);
            s_vpad[port].ly = clamp_i32(ly, 0, 255);
            s_vpad[port].rx = clamp_i32(rx, 0, 255);
            s_vpad[port].ry = clamp_i32(ry, 0, 255);
            s_vpad[port].ttl = clamp_i32(ttl, 1, 300);
        }
    } else if (strncmp(p, "TAP ", 4) == 0) {
        int32_t port = 0, btn = 0;
        if (sscanf(p + 4, "%d %x", &port, &btn) == 2 && (port == 0 || port == 1)) {
            s_vpad[port].tap_mask |= (btn & 0xFFFF);
            if (s_vpad[port].ttl <= 0) s_vpad[port].ttl = 2;
        }
    } else if (strncmp(p, "CTL ", 4) == 0) {
        float y = 0.0f, pt = 0.0f, r = 0.0f;
        int32_t fl = 0;
        if (sscanf(p + 4, "%f %f %f %d", &y, &pt, &r, &fl) >= 3) {
            if (y  < -1.0f) y  = -1.0f; else if (y  > 1.0f) y  = 1.0f;
            if (pt < -1.0f) pt = -1.0f; else if (pt > 1.0f) pt = 1.0f;
            if (r  < -1.0f) r  = -1.0f; else if (r  > 1.0f) r  = 1.0f;
            int32_t btn = 0;
            if (r < -0.25f) btn |= 0x0100; /* PAD_L2 */
            if (r >  0.25f) btn |= 0x0200; /* PAD_R2 */
            if (fl & 1)     btn |= 0x4000; /* PAD_CROSS */
            if (fl & 2)     btn |= 0x8000; /* PAD_SQUARE */
            if (fl & 4)     btn |= 0x1000; /* PAD_TRIANGLE */
            if (fl & 8)     btn |= 0x2000; /* PAD_CIRCLE */
            s_vpad[0].buttons = btn;
            s_vpad[0].lx = 128;
            s_vpad[0].ly = 128;
            s_vpad[0].rx = clamp_i32((int32_t)(128.0f + y  * 127.0f), 0, 255);
            s_vpad[0].ry = clamp_i32((int32_t)(128.0f - pt * 127.0f), 0, 255);
            s_vpad[0].ttl = 25;
        }
    } else if (strcmp(p, "PING") == 0 || strcmp(p, "STATE") == 0) {
        s_state_dirty = 1;
#ifdef _EE
        if (send_udp_reply && s_sock >= 0 && from_addr != NULL && from_len > 0) {
            char reply[300];
            int rlen = snprintf(reply, sizeof(reply), "STATE %s\n", s_state_str);
            if (rlen > 0) {
                sendto(s_sock, reply, (size_t)rlen, 0,
                       (const struct sockaddr *)from_addr, (socklen_t)from_len);
            }
        }
#else
        (void)send_udp_reply; (void)from_addr; (void)from_len;
#endif
    } else if (strcmp(p, "QUIT") == 0 || strcmp(p, "OPL") == 0) {
        s_quit_flag = 1;
        enqueue_cmd_cstr("QUIT");
    } else if (strcmp(p, "OSDSYS") == 0) {
        s_quit_flag = 2;
        enqueue_cmd_cstr("OSDSYS");
    } else if (strncmp(p, "CMD ", 4) == 0) {
        enqueue_cmd_cstr(p + 4);
    } else {
        enqueue_cmd_cstr(p);
    }
}

static void feed_script_buffer(const char *buf, int32_t nbytes, int32_t use_seq) {
    char line[256];
    int32_t pos = 0;
    while (pos < nbytes) {
        while (pos < nbytes && (buf[pos] == '\r' || buf[pos] == '\n')) pos++;
        if (pos >= nbytes) break;
        int32_t start = pos;
        while (pos < nbytes && buf[pos] != '\n' && buf[pos] != '\r') pos++;
        int32_t llen = pos - start;
        if (llen <= 0) continue;
        if (llen >= (int32_t)sizeof(line)) llen = (int32_t)sizeof(line) - 1;
        memcpy(line, buf + start, (size_t)llen);
        line[llen] = '\0';

        if (use_seq) {
            char *endp = NULL;
            long seq = strtol(line, &endp, 10);
            if (endp != line && (*endp == ' ' || *endp == '\t')) {
                if ((int32_t)seq <= s_last_seq) continue;
                s_last_seq = (int32_t)seq;
                parse_remote_line(endp + 1, 0, NULL, 0);
                continue;
            }
        }
        parse_remote_line(line, 0, NULL, 0);
    }
}

#ifdef _EE
static void flush_host_state_file(void) {
    if (!s_host_boot || !s_host_poll) return;
    int fd = open("host:.ps2_remote_state", O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0) {
        char out[320];
        int olen = snprintf(out, sizeof(out), "%ld %s\n", (long)s_last_seq, s_state_str);
        if (olen > 0) (void)write(fd, out, (size_t)olen);
        close(fd);
    }
    s_state_dirty = 0;
}

static void poll_host_cmd_file(void) {
    if (!s_host_boot || !s_host_poll) return;
    int fd = open("host:.ps2_remote_cmd", O_RDONLY);
    if (fd < 0) {
        s_host_cmd_missing = 1;
        return;
    }
    s_host_cmd_missing = 0;
    char buf[1536];
    int n = (int)read(fd, buf, sizeof(buf) - 1);
    close(fd);
    if (n > 0) {
        buf[n] = '\0';
        feed_script_buffer(buf, (int32_t)n, 1);
    }
}
#endif

void ps2_remote_c_enqueue(const char *line, int32_t len) {
    char tmp[256];
    if (!line || len <= 0) return;
    if (len >= (int32_t)sizeof(tmp)) len = (int32_t)sizeof(tmp) - 1;
    memcpy(tmp, line, (size_t)len);
    tmp[len] = '\0';
    parse_remote_line(tmp, 0, NULL, 0);
}

void ps2_remote_c_init(int32_t udp_port, int32_t host_boot, int32_t host_poll, const char *ip_str) {
    for (int i = 0; i < 2; ++i) {
        s_vpad[i].buttons = 0;
        s_vpad[i].tap_mask = 0;
        s_vpad[i].lx = 128;
        s_vpad[i].ly = 128;
        s_vpad[i].rx = 128;
        s_vpad[i].ry = 128;
        s_vpad[i].ttl = 0;
    }
    s_host_boot = host_boot;
    s_host_poll = host_poll;
    s_quit_flag = 0;
    s_seen_timer = 0;
    s_frame_ctr = 0;
    s_last_seq = 0;
    s_state_dirty = 0;
    s_host_cmd_missing = 0;
    if (!s_state_str[0]) snprintf(s_state_str, sizeof(s_state_str), "READY");
    s_inited = 1;

#ifdef _EE
    if (host_boot) {
        int bfd = open("host:ps2_remote.boot", O_RDONLY);
        if (bfd >= 0) {
            char bbuf[1024];
            int bn = (int)read(bfd, bbuf, sizeof(bbuf) - 1);
            close(bfd);
            if (bn > 0) {
                bbuf[bn] = '\0';
                feed_script_buffer(bbuf, (int32_t)bn, 0);
            }
        }
        return;
    }

    if (ps2_remote_dev9_irx && ps2_remote_netman_irx && ps2_remote_smap_irx) {
        SifExecModuleBuffer(ps2_remote_dev9_irx,   (int)ps2_remote_dev9_irx_size,   0, NULL, NULL);
        SifExecModuleBuffer(ps2_remote_netman_irx, (int)ps2_remote_netman_irx_size, 0, NULL, NULL);
        SifExecModuleBuffer(ps2_remote_smap_irx,   (int)ps2_remote_smap_irx_size,   0, NULL, NULL);
        NetManInit();

        struct ip4_addr ip, nm, gw;
        unsigned int a = 192, b = 168, c = 2, d = 2;
        if (ip_str && ip_str[0]) (void)sscanf(ip_str, "%u.%u.%u.%u", &a, &b, &c, &d);
        IP4_ADDR(&ip, (uint8_t)a, (uint8_t)b, (uint8_t)c, (uint8_t)d);
        IP4_ADDR(&nm, 255, 255, 255, 0);
        IP4_ADDR(&gw, (uint8_t)a, (uint8_t)b, (uint8_t)c, 1);

        if (ps2ipInit(&ip, &nm, &gw) >= 0) {
            s_sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
            if (s_sock >= 0) {
                int fl = fcntl(s_sock, F_GETFL, 0);
                if (fl >= 0) fcntl(s_sock, F_SETFL, fl | O_NONBLOCK);
                struct sockaddr_in addr;
                memset(&addr, 0, sizeof(addr));
                addr.sin_family = AF_INET;
                addr.sin_port = htons((uint16_t)(udp_port > 0 ? udp_port : 5555));
                addr.sin_addr.s_addr = htonl(INADDR_ANY);
                if (bind(s_sock, (struct sockaddr *)&addr, sizeof(addr)) == 0) {
                    s_net_ready = 1;
                } else {
                    close(s_sock);
                    s_sock = -1;
                }
            }
        }
    }
#else
    (void)udp_port; (void)ip_str;
#endif
}

void ps2_remote_c_poll(void) {
    if (!s_inited) return;
    s_frame_ctr++;

    for (int i = 0; i < 2; ++i) {
        if (s_vpad[i].ttl > 0) {
            s_vpad[i].ttl--;
            if (s_vpad[i].ttl == 0) {
                s_vpad[i].buttons = 0;
                s_vpad[i].lx = 128;
                s_vpad[i].ly = 128;
                s_vpad[i].rx = 128;
                s_vpad[i].ry = 128;
            }
        }
    }
    if (s_seen_timer > 0) s_seen_timer--;

#ifdef _EE
    if (s_net_ready && s_sock >= 0) {
        char buf[256];
        struct sockaddr_in from;
        for (int iter = 0; iter < 8; ++iter) {
            socklen_t fromlen = sizeof(from);
            memset(&from, 0, sizeof(from));
            int n = recvfrom(s_sock, buf, sizeof(buf) - 1, MSG_DONTWAIT,
                             (struct sockaddr *)&from, &fromlen);
            if (n <= 0) break;
            buf[n] = '\0';
            parse_remote_line(buf, 1, &from, (int32_t)fromlen);
        }
    }

    if (s_host_boot && s_host_poll) {
        int period = s_host_cmd_missing ? 30 : 6;
        if ((s_frame_ctr % period) == 0) {
            poll_host_cmd_file();
        }
        if (s_state_dirty) {
            flush_host_state_file();
        }
    }
#endif
}

void ps2_remote_c_set_state(const char *state, int32_t len) {
    if (!state || len <= 0) return;
    if (len >= REMOTE_STATE_LEN) len = REMOTE_STATE_LEN - 1;
    memcpy(s_state_str, state, (size_t)len);
    s_state_str[len] = '\0';
#ifdef _EE
    if (s_host_boot && s_host_poll && (s_state_dirty || (s_seen_timer > 0 && (s_frame_ctr % 30) == 0))) {
        flush_host_state_file();
    }
#endif
}

int32_t ps2_remote_c_pop_cmd(char *out_buf, int32_t cap) {
    if (!out_buf || cap <= 0 || s_q_count <= 0) return 0;
    const char *src = s_cmd_q[s_q_head];
    int32_t len = (int32_t)strlen(src);
    if (len >= cap) len = cap - 1;
    memcpy(out_buf, src, (size_t)len);
    out_buf[len] = '\0';
    s_q_head = (s_q_head + 1) % REMOTE_QUEUE_CAP;
    s_q_count--;
    return len;
}

int32_t ps2_remote_c_apply_pad(int32_t port, int32_t *buttons, int32_t *lx, int32_t *ly, int32_t *rx, int32_t *ry) {
    if (port < 0 || port > 1 || !buttons || !lx || !ly || !rx || !ry) return 0;
    ps2_vpad_t *vp = &s_vpad[port];
    int32_t active = (vp->ttl > 0 || vp->tap_mask != 0) ? 1 : 0;
    if (!active) return 0;

    *buttons = (*buttons) | vp->buttons | vp->tap_mask;
    vp->tap_mask = 0;
    if (vp->lx != 128) *lx = vp->lx;
    if (vp->ly != 128) *ly = vp->ly;
    if (vp->rx != 128) *rx = vp->rx;
    if (vp->ry != 128) *ry = vp->ry;
    return 1;
}

int32_t ps2_remote_c_quit_flag(void) {
    return s_quit_flag;
}

int32_t ps2_remote_c_is_active(void) {
    return s_seen_timer > 0 ? 1 : 0;
}

void ps2_remote_c_shutdown(void) {
#ifdef _EE
    if (s_sock >= 0) {
        close(s_sock);
        s_sock = -1;
    }
    if (s_net_ready) {
        ps2ipDeinit();
        NetManDeinit();
        s_net_ready = 0;
    }
#endif
    s_inited = 0;
}
