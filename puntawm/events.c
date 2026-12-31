#include "puntawm.h"
#include <sys/stat.h>
#include <fcntl.h>
#include <time.h>
#include <X11/XF86keysym.h>

static Window g_lock_warn_win = None;
static long long g_lock_warn_expire_ms = 0;

/* Explicit latched session lock state (P47-02 / MENU-16..17).
 * Once locked/requested/degraded, shortcuts stay blocked until an authenticated
 * unlock arrives AND screen_locked is absent from disk. */
static bool g_wm_lock_active = false;
static bool g_wm_lock_pending = false;
static bool g_wm_lock_degraded = false;
static long long g_wm_lock_pending_deadline_ms = 0;
static unsigned long g_wm_lock_epoch = 0;
static unsigned long g_wm_lock_token = 0;

static long long puntawm_now_ms(void) {
    struct timespec ts;
    memset(&ts, 0, sizeof(ts));
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (long long)ts.tv_sec * 1000LL + (long long)(ts.tv_nsec / 1000000LL);
}

static void set_root_ascii_prop(const char *atom_name, const char *val) {
    if (!dpy || root == None || !atom_name || !val) return;
    Atom a = XInternAtom(dpy, atom_name, False);
    if (a != None) {
        XChangeProperty(dpy, root, a, XA_STRING, 8,
                        PropModeReplace, (const unsigned char *)val, (int)strlen(val));
    }
}

static bool wm_lock_marker_exists(bool *out_rt_ok) {
    char lpath[280];
    if (!punta_runtime_path(lpath, sizeof(lpath), "screen_locked")) {
        if (out_rt_ok) *out_rt_ok = false;
        return false;
    }
    if (out_rt_ok) *out_rt_ok = true;
    return (access(lpath, F_OK) == 0);
}

static void dismiss_lock_warning_now(void) {
    if (g_lock_warn_win != None) {
        XDestroyWindow(dpy, g_lock_warn_win);
        g_lock_warn_win = None;
        g_lock_warn_expire_ms = 0;
        XFlush(dpy);
    }
}

static void puntawm_handle_lock_cmd(long op, unsigned long epoch, bool sender_marker_ok, unsigned long token);

bool puntawm_is_session_locked(void) {
    bool rt_ok = false;
    bool marker = wm_lock_marker_exists(&rt_ok);
    if (marker) {
        if (!g_wm_lock_active || g_wm_lock_pending || g_wm_lock_degraded) {
            g_wm_lock_active = true;
            g_wm_lock_pending = false;
            g_wm_lock_degraded = false;
            g_wm_lock_pending_deadline_ms = 0;
            set_root_ascii_prop("_PUNTA_LOCK_STATUS", "LOCKED");
            if (g_wm_lock_epoch > 0) {
                char ack[64];
                snprintf(ack, sizeof(ack), "LOCKED:%lu:1", g_wm_lock_epoch);
                set_root_ascii_prop("_PUNTA_LOCK_WM_ACK", ack);
            }
            dismiss_lock_warning_now();
        }
        return true;
    }
    if (g_wm_lock_active) {
        /* If lock was only inferred from marker (no token), unlock once marker cleanly vanishes (ENOENT).
         * If lock was engaged via MenuServer handshake (token != 0), keep latched until authenticated unlock! */
        if (g_wm_lock_token == 0 && rt_ok && errno == ENOENT) {
            g_wm_lock_active = false;
            g_wm_lock_degraded = false;
            set_root_ascii_prop("_PUNTA_LOCK_STATUS", "UNLOCKED");
            return false;
        }
        return true;
    }
    return g_wm_lock_pending;
}

static void report_lock_delivery_failure(int err);

/* Called both from handle_event() AND from puntawm main loop select() timeout
 * so lock failure warnings expire and clear on real lock even with zero X events (P46-10 / MENU-15, P47-02 / MENU-16..17). */
void puntawm_housekeeping_tick(void) {
    bool rt_ok = false;
    if (wm_lock_marker_exists(&rt_ok)) {
        if (g_lock_warn_win != None || g_wm_lock_pending || g_wm_lock_degraded || !g_wm_lock_active) {
            g_wm_lock_active = true;
            g_wm_lock_pending = false;
            g_wm_lock_degraded = false;
            g_wm_lock_pending_deadline_ms = 0;
            set_root_ascii_prop("_PUNTA_LOCK_STATUS", "LOCKED");
            if (g_wm_lock_epoch > 0) {
                char ack[64];
                snprintf(ack, sizeof(ack), "LOCKED:%lu:1", g_wm_lock_epoch);
                set_root_ascii_prop("_PUNTA_LOCK_WM_ACK", ack);
            }
            dismiss_lock_warning_now();
        }
        return;
    }
    if (g_wm_lock_pending && puntawm_now_ms() >= g_wm_lock_pending_deadline_ms) {
        g_wm_lock_pending = false;
        g_wm_lock_active = true;
        g_wm_lock_degraded = true;
        g_wm_lock_pending_deadline_ms = 0;
        report_lock_delivery_failure(ETIMEDOUT);
        return;
    }
    if (g_lock_warn_win != None && puntawm_now_ms() >= g_lock_warn_expire_ms) {
        dismiss_lock_warning_now();
    }
}

static void report_lock_delivery_failure(int err) {
    fprintf(stderr, "puntawm: ERROR: Failed to publish screen lock request (errno=%d: %s) — session remains UNLOCKED\n",
            err, strerror(err));
    fflush(stderr);

    if (!dpy || root == None) return;
    Atom status_atom = XInternAtom(dpy, "_PUNTA_LOCK_STATUS", False);
    if (status_atom != None) {
        const char *val = "FAILED";
        XChangeProperty(dpy, root, status_atom, XA_STRING, 8,
                        PropModeReplace, (const unsigned char *)val, (int)strlen(val));
    }
    XBell(dpy, 100);

    if (g_lock_warn_win != None) {
        XDestroyWindow(dpy, g_lock_warn_win);
        g_lock_warn_win = None;
    }
    int sw = 0, sh = 0;
    get_live_screen_size(&sw, &sh);
    if (sw <= 0) sw = 1024;
    if (sh <= 0) sh = 768;
    int ww = 420, wh = 44;
    int wx = (sw - ww) / 2;
    int wy = 36;
    XSetWindowAttributes swa;
    swa.override_redirect = True;
    swa.background_pixel = 0xB91C1C;
    swa.event_mask = ExposureMask | ButtonPressMask;
    Window warn = XCreateWindow(dpy, root, wx, wy, (unsigned int)ww, (unsigned int)wh, 2,
                                DefaultDepth(dpy, screen), InputOutput,
                                DefaultVisual(dpy, screen),
                                CWOverrideRedirect | CWBackPixel | CWEventMask, &swa);
    if (warn != None) {
        XMapRaised(dpy, warn);
        cairo_surface_t *surf = cairo_xlib_surface_create(dpy, warn, DefaultVisual(dpy, screen), ww, wh);
        if (surf) {
            cairo_t *cr = cairo_create(surf);
            if (cr) {
                cairo_set_source_rgb(cr, 0.72, 0.11, 0.11);
                cairo_paint(cr);
                cairo_set_source_rgb(cr, 1.0, 1.0, 1.0);
                cairo_select_font_face(cr, "Sans", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_BOLD);
                cairo_set_font_size(cr, 13.0);
                cairo_move_to(cr, 18.0, 27.0);
                cairo_show_text(cr, "Screen Lock Failed — Session is NOT locked!");
                cairo_destroy(cr);
            }
            cairo_surface_destroy(surf);
        }
        g_lock_warn_win = warn;
        g_lock_warn_expire_ms = puntawm_now_ms() + 4000LL;
    }
    XFlush(dpy);
}

static bool write_atomic_2bytes(const char *tmp, const char *dst, char ch, int *out_err) {
    int fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0) {
        if (out_err) *out_err = errno;
        return false;
    }
    char buf[2] = { ch, '\n' };
    ssize_t wr = write(fd, buf, 2);
    int wr_err = errno;
    int cr = close(fd);
    int cl_err = errno;
    if (wr != 2) {
        if (out_err) *out_err = wr_err ? wr_err : EIO;
        unlink(tmp);
        return false;
    }
    if (cr != 0) {
        if (out_err) *out_err = cl_err ? cl_err : EIO;
        unlink(tmp);
        return false;
    }
    if (rename(tmp, dst) != 0) {
        if (out_err) *out_err = errno;
        unlink(tmp);
        return false;
    }
    return true;
}

static bool enqueue_shortcut_cmd(char ch) {
    static unsigned long seq = 0;
    seq++;

    bool lock_flag_ok = false;
    int last_err = 0;

    /* Lock requests ALSO set a dedicated atomic flag so lock can NEVER be lost or dropped */
    if (ch == 'L') {
        char ltmp[320], ldst[280];
        if (punta_runtime_path(ldst, sizeof(ldst), "lock_requested")) {
            int ln = snprintf(ltmp, sizeof(ltmp), "%s.tmp.%d.%lu", ldst, (int)getpid(), seq);
            if (ln > 0 && ln < (int)sizeof(ltmp)) {
                lock_flag_ok = write_atomic_2bytes(ltmp, ldst, 'L', &last_err);
            } else {
                last_err = ENAMETOOLONG;
            }
        } else {
            last_err = ENOENT;
        }
    }

    bool queue_ok = false;
    char qdir[280];
    if (punta_runtime_path(qdir, sizeof(qdir), "shortcut_q")) {
        if (mkdir(qdir, 0700) == 0 || errno == EEXIST) {
            struct timespec ts;
            memset(&ts, 0, sizeof(ts));
            clock_gettime(CLOCK_MONOTONIC, &ts);

            char tmp[384], dst[384];
            int tn = snprintf(tmp, sizeof(tmp), "%s/.tmp.%d.%lu", qdir, (int)getpid(), seq);
            int dn = snprintf(dst, sizeof(dst), "%s/%010ld_%09ld_%06lu_%d.sc",
                              qdir, (long)ts.tv_sec, (long)ts.tv_nsec, seq, (int)getpid());
            if (tn > 0 && tn < (int)sizeof(tmp) && dn > 0 && dn < (int)sizeof(dst)) {
                queue_ok = write_atomic_2bytes(tmp, dst, ch, &last_err);
            } else {
                last_err = ENAMETOOLONG;
            }
        } else {
            last_err = errno;
        }
    } else if (last_err == 0) {
        last_err = ENOENT;
    }

    if (ch == 'L') {
        if (!lock_flag_ok && !queue_ok) {
            report_lock_delivery_failure(last_err ? last_err : EIO);
            return false;
        }
        g_wm_lock_pending = true;
        g_wm_lock_pending_deadline_ms = puntawm_now_ms() + 3000LL;
        set_root_ascii_prop("_PUNTA_LOCK_STATUS", "REQUESTED");
        dismiss_lock_warning_now();
        return true;
    }
    return queue_ok;
}

typedef struct {
    int x, y, w, h;
    bool is_primary;
} MonitorRect;

static Time last_click_time = 0;
static Window last_click_win = None;
static int prim_x = 0, prim_y = 0, prim_w = 0, prim_h = 0;
static MonitorRect monitors[16];
static int num_monitors = 0;

static void query_primary_monitor(int nw, int nh, int *px, int *py, int *pw, int *ph) {
    *px = 0; *py = 0; *pw = nw; *ph = nh;
    num_monitors = 0;
    XRRScreenResources *res = XRRGetScreenResourcesCurrent(dpy, root);
    if (!res) res = XRRGetScreenResources(dpy, root);
    if (!res) return;

    RROutput primary_out = XRRGetOutputPrimary(dpy, root);
    bool found_primary = false;
    for (int i = 0; i < res->noutput && num_monitors < 16; i++) {
        XRROutputInfo *oi = XRRGetOutputInfo(dpy, res, res->outputs[i]);
        if (!oi) continue;
        if (oi->connection == RR_Connected && oi->crtc != None) {
            XRRCrtcInfo *ci = XRRGetCrtcInfo(dpy, res, oi->crtc);
            if (ci) {
                if (ci->width >= 320 && ci->height >= 240) {
                    bool is_primary = (primary_out != None && res->outputs[i] == primary_out);
                    monitors[num_monitors].x = ci->x;
                    monitors[num_monitors].y = ci->y;
                    monitors[num_monitors].w = (int)ci->width;
                    monitors[num_monitors].h = (int)ci->height;
                    monitors[num_monitors].is_primary = is_primary;
                    num_monitors++;
                    if (is_primary || (!found_primary && num_monitors == 1)) {
                        *px = ci->x; *py = ci->y; *pw = (int)ci->width; *ph = (int)ci->height;
                        if (is_primary) found_primary = true;
                    }
                }
                XRRFreeCrtcInfo(ci);
            }
        }
        XRRFreeOutputInfo(oi);
    }
    XRRFreeScreenResources(res);
    if (num_monitors > 0 && !found_primary) {
        monitors[0].is_primary = true;
    }
}

static unsigned long get_double_click_ms(void) {
    char p[280];
    if (!punta_runtime_path(p, sizeof(p), "double_click_ms")) return 400;
    FILE *fp = fopen(p, "r");
    if (fp) {
        int ms = 0;
        if (fscanf(fp, "%d", &ms) == 1 && ms >= 200 && ms <= 950) {
            fclose(fp);
            return (unsigned long)ms;
        }
        fclose(fp);
    }
    return 400;
}

static bool get_titlebar_dblclick_zoom(void) {
    char p[280];
    if (!punta_runtime_path(p, sizeof(p), "titlebar_dblclick")) return false;
    FILE *fp = fopen(p, "r");
    if (fp) {
        char buf[32] = {0};
        bool zoom = (fgets(buf, sizeof(buf), fp) && strstr(buf, "zoom") != NULL);
        fclose(fp);
        return zoom;
    }
    return false;
}

void get_monitor_for_point(int cx, int cy, int *mx, int *my, int *mw, int *mh, bool *is_primary) {
    for (int i = 0; i < num_monitors; i++) {
        if (cx >= monitors[i].x && cx < monitors[i].x + monitors[i].w &&
            cy >= monitors[i].y && cy < monitors[i].y + monitors[i].h) {
            if (mx) *mx = monitors[i].x;
            if (my) *my = monitors[i].y;
            if (mw) *mw = monitors[i].w;
            if (mh) *mh = monitors[i].h;
            if (is_primary) *is_primary = monitors[i].is_primary;
            return;
        }
    }
    if (prim_w > 0 && prim_h > 0) {
        if (mx) *mx = prim_x;
        if (my) *my = prim_y;
        if (mw) *mw = prim_w;
        if (mh) *mh = prim_h;
        if (is_primary) *is_primary = true;
        return;
    }
    int sw = 0, sh = 0;
    get_live_screen_size(&sw, &sh);
    if (mx) *mx = 0;
    if (my) *my = 0;
    if (mw) *mw = sw;
    if (mh) *mh = sh;
    if (is_primary) *is_primary = true;
}

void handle_screen_resize(int nw, int nh) {
    if (nw <= 0 || nh <= 0) return;
    int px = 0, py = 0, pw = nw, ph = nh;
    query_primary_monitor(nw, nh, &px, &py, &pw, &ph);
    prim_x = px; prim_y = py; prim_w = pw; prim_h = ph;
    {
        char s_tmp[320], s_dst[280], p_tmp[320], p_dst[280];
        if (punta_runtime_path(s_dst, sizeof(s_dst), "screen_size")) {
            snprintf(s_tmp, sizeof(s_tmp), "%s.tmp", s_dst);
            FILE *sfp = fopen(s_tmp, "w");
            if (sfp) {
                fprintf(sfp, "%d %d\n", nw, nh);
                fclose(sfp);
                rename(s_tmp, s_dst);
            }
        }
        if (punta_runtime_path(p_dst, sizeof(p_dst), "primary_screen")) {
            snprintf(p_tmp, sizeof(p_tmp), "%s.tmp", p_dst);
            FILE *pfp = fopen(p_tmp, "w");
            if (pfp) {
                fprintf(pfp, "%d %d %d %d\n", px, py, pw, ph);
                fclose(pfp);
                rename(p_tmp, p_dst);
            }
        }
        char m_dst[280], m_tmp[320];
        if (punta_runtime_path(m_dst, sizeof(m_dst), "monitors")) {
            snprintf(m_tmp, sizeof(m_tmp), "%s.tmp", m_dst);
            FILE *mfp = fopen(m_tmp, "w");
            if (mfp) {
                if (num_monitors > 0) {
                    for (int mi = 0; mi < num_monitors; mi++) {
                        fprintf(mfp, "%d %d %d %d %d\n",
                                monitors[mi].x, monitors[mi].y,
                                monitors[mi].w, monitors[mi].h,
                                monitors[mi].is_primary ? 1 : 0);
                    }
                } else {
                    fprintf(mfp, "%d %d %d %d 1\n", px, py, pw, ph);
                }
                fclose(mfp);
                rename(m_tmp, m_dst);
            }
        }
    }
    if (desktop_win != None) {
        XMoveResizeWindow(dpy, desktop_win, 0, 0, nw, nh);
        XLowerWindow(dpy, desktop_win);
    }
    if (menu_server_win != None) {
        XMoveResizeWindow(dpy, menu_server_win, px, py, pw, 24);
        XRaiseWindow(dpy, menu_server_win);
    }
    if (dock_win != None) {
        XWindowAttributes dwa;
        if (XGetWindowAttributes(dpy, dock_win, &dwa)) {
            int dx = px + (pw - dwa.width) / 2;
            if (dx < px) dx = px;
            int dy = py + ph - dwa.height - 6;
            if (dy < py + 24) dy = py + 24;
            XMoveWindow(dpy, dock_win, dx, dy);
            XRaiseWindow(dpy, dock_win);
        }
    }
    /* Çözünürlük küçültüldüğünde ekran dışına taşan pencereleri görünür alana çek */
    for (Client *c = clients; c != NULL; c = c->next) {
        if (c->is_maximized && !c->is_shaded) {
            c->is_maximized = false;
            client_toggle_maximize(c);
            continue;
        }
        int bw = c->is_csd ? 0 : BORDER_WIDTH;
        int th = c->is_csd ? 0 : TITLEBAR_HEIGHT;
        int max_w = nw - 2 * bw;
        int max_h = nh - 24 - th - bw;
        bool need_resize = false;
        int new_w = c->w, new_h = c->h;
        if (new_w > max_w && max_w > 150) { new_w = max_w; need_resize = true; }
        if (new_h > max_h && max_h > 80)  { new_h = max_h; need_resize = true; }
        if (need_resize) client_resize(c, new_w, new_h);

        int nx = c->x, ny = c->y;
        int fw = c->w + 2 * bw;
        int fh = c->is_shaded ? th : (c->h + th + bw);
        if (nx + fw > nw) nx = nw - fw;
        if (ny + fh > nh) ny = nh - fh;
        if (nx < 0) nx = 0;
        {
            int mx = 0, my = 0, mw = 0, mh = 0;
            bool is_prim = true;
            get_monitor_for_point(nx + fw / 2, ny + 12, &mx, &my, &mw, &mh, &is_prim);
            int min_y = is_prim ? (my + 24) : my;
            if (ny < min_y) ny = min_y;
        }
        if (nx != c->x || ny != c->y) client_move(c, nx, ny);
    }
    /* Çözünürlük değişimi sırasında takılı kalabilecek SyncPointer kilidini serbest bırak */
    XAllowEvents(dpy, AsyncPointer, CurrentTime);
    XFlush(dpy);
}

typedef enum {
    MR_NONE = 0,
    MR_CLASSIC_MOVE,
    MR_CLASSIC_RESIZE,
    MR_EWMH_MOVERESIZE
} MoveResizeMode;

typedef struct {
    MoveResizeMode mode;
    Window target_win;
    unsigned int button;
    bool esc_grabbed;
    long dir;
    int start_rx, start_ry;
    int orig_x, orig_y, orig_w, orig_h;
    /* Immutable initial state captured at drag/resize start for Escape / cancel restore (P45-03) */
    int init_x, init_y, init_w, init_h;
    int init_save_x, init_save_y, init_save_w, init_save_h;
    bool init_maximized;
    int last_rx, last_ry;
    Time last_resize_time;
    int pending_w, pending_h;
    bool has_pending_resize;
} MoveResizeState;

typedef struct {
    bool active;
    bool kb_grabbed;
    Window hud;
    Window sel_win; /* Always XID, re-resolved via client_from_window() */
    int w, h;
} AltTabState;

static MoveResizeState mr_state = { .mode = MR_NONE };
static AltTabState alttab_state = { .active = false };

static void finish_moveresize(bool apply_commit, bool restore_orig) {
    if (mr_state.mode == MR_NONE) return;
    MoveResizeState st = mr_state;
    mr_state.mode = MR_NONE;
    mr_state.target_win = None;
    mr_state.button = 0;
    mr_state.esc_grabbed = false;
    mr_state.has_pending_resize = false;
    if (st.esc_grabbed) {
        KeyCode ekc = XKeysymToKeycode(dpy, XK_Escape);
        if (ekc) XUngrabKey(dpy, ekc, AnyModifier, root);
    }
    XUngrabPointer(dpy, CurrentTime);

    Client *c = client_from_window(st.target_win);
    if (!c) return;

    if (restore_orig) {
        c->save_x = st.init_save_x;
        c->save_y = st.init_save_y;
        c->save_w = st.init_save_w;
        c->save_h = st.init_save_h;
        if (c->x != st.init_x || c->y != st.init_y) {
            client_move(c, st.init_x, st.init_y);
        }
        if (c->w != st.init_w || c->h != st.init_h) {
            client_resize(c, st.init_w, st.init_h);
        }
        c->is_maximized = st.init_maximized;
        if (net_wm_state != None) {
            if (st.init_maximized) {
                Atom atoms[2] = { net_wm_state_max_vert, net_wm_state_max_horz };
                XChangeProperty(dpy, c->win, net_wm_state, XA_ATOM, 32,
                                PropModeReplace, (unsigned char *)atoms, 2);
            } else {
                XDeleteProperty(dpy, c->win, net_wm_state);
            }
        }
        render_frame(c);
        return;
    }

    if (!apply_commit) return;

    if (st.mode == MR_CLASSIC_RESIZE) {
        if (st.has_pending_resize) {
            client_resize(c, st.pending_w, st.pending_h);
        }
    } else if (st.mode == MR_CLASSIC_MOVE) {
        int mx = 0, my = 0, mw = 0, mh = 0;
        bool is_prim = true;
        get_monitor_for_point(st.last_rx, st.last_ry, &mx, &my, &mw, &mh, &is_prim);
        int bar_h = is_prim ? 24 : 0;
        int bw = c->is_csd ? 0 : BORDER_WIDTH;
        int th = c->is_csd ? 0 : TITLEBAR_HEIGHT;
        if (st.last_rx <= mx + 3) {
            client_move(c, mx, my + bar_h);
            client_resize(c, mw / 2 - 2 * bw, mh - bar_h - th - bw);
        } else if (st.last_rx >= mx + mw - 4) {
            client_move(c, mx + mw / 2, my + bar_h);
            client_resize(c, mw - mw / 2 - 2 * bw, mh - bar_h - th - bw);
        } else if (st.last_ry <= my + bar_h + 2) {
            if (!c->is_maximized) client_toggle_maximize(c);
        }
    }
}

static bool start_moveresize(MoveResizeMode mode, Client *c, long dir,
                             int start_rx, int start_ry, unsigned int initiator_btn) {
    if (mr_state.mode != MR_NONE || alttab_state.active) return false;
    if (!c || c->is_fullscreen) return false;
    if (mode == MR_CLASSIC_RESIZE && c->is_shaded) return false;

    if (XGrabPointer(dpy, root, False,
                     ButtonReleaseMask | PointerMotionMask,
                     GrabModeAsync, GrabModeAsync,
                     None, None, CurrentTime) != GrabSuccess) {
        /* Grab rejected (e.g. another client holds pointer): do NOT ungrab or block */
        return false;
    }

    /* Verify the initiating mouse button is still physically held (guards against async release race) */
    Window qroot = None, qchild = None;
    int qrx = 0, qry = 0, qwx = 0, qwy = 0;
    unsigned int qmask = 0;
    if (!XQueryPointer(dpy, root, &qroot, &qchild, &qrx, &qry, &qwx, &qwy, &qmask)) {
        XUngrabPointer(dpy, CurrentTime);
        return false;
    }
    if (initiator_btn == 0) {
        if (qmask & Button1Mask) initiator_btn = Button1;
        else if (qmask & Button2Mask) initiator_btn = Button2;
        else if (qmask & Button3Mask) initiator_btn = Button3;
    }
    unsigned int req_mask = (initiator_btn == Button1) ? Button1Mask
                          : (initiator_btn == Button2) ? Button2Mask
                          : (initiator_btn == Button3) ? Button3Mask : 0;
    if (req_mask == 0 || (qmask & req_mask) == 0) {
        XUngrabPointer(dpy, CurrentTime);
        return false;
    }

    bool esc_grabbed = false;
    KeyCode ekc = XKeysymToKeycode(dpy, XK_Escape);
    if (ekc) {
        XGrabKey(dpy, ekc, AnyModifier, root, True, GrabModeAsync, GrabModeAsync);
        esc_grabbed = true;
    }

    mr_state.mode = mode;
    mr_state.target_win = c->win;
    mr_state.button = initiator_btn;
    mr_state.esc_grabbed = esc_grabbed;
    mr_state.dir = dir;
    mr_state.start_rx = start_rx;
    mr_state.start_ry = start_ry;
    mr_state.orig_x = c->x;
    mr_state.orig_y = c->y;
    mr_state.orig_w = c->w;
    mr_state.orig_h = c->h;
    mr_state.init_x = c->x;
    mr_state.init_y = c->y;
    mr_state.init_w = c->w;
    mr_state.init_h = c->h;
    mr_state.init_save_x = c->save_x;
    mr_state.init_save_y = c->save_y;
    mr_state.init_save_w = c->save_w;
    mr_state.init_save_h = c->save_h;
    mr_state.init_maximized = c->is_maximized;
    mr_state.last_rx = start_rx;
    mr_state.last_ry = start_ry;
    mr_state.last_resize_time = 0;
    mr_state.pending_w = c->w;
    mr_state.pending_h = c->h;
    mr_state.has_pending_resize = false;
    return true;
}

static void handle_interactive_move(Client *c, int start_x, int start_y, unsigned int btn) {
    start_moveresize(MR_CLASSIC_MOVE, c, 8, start_x, start_y, btn);
}

static void finish_alttab(bool commit_focus) {
    if (!alttab_state.active) return;
    AltTabState st = alttab_state;
    alttab_state.active = false;
    alttab_state.kb_grabbed = false;
    alttab_state.hud = None;
    alttab_state.sel_win = None;

    if (st.kb_grabbed) {
        XUngrabKeyboard(dpy, CurrentTime);
    }
    if (st.hud != None) {
        XDestroyWindow(dpy, st.hud);
    }
    if (commit_focus && st.sel_win != None) {
        Client *sel = client_from_window(st.sel_win);
        if (sel) {
            if (sel->is_minimized) {
                sel->is_minimized = false;
                XMapWindow(dpy, sel->frame);
                if (!sel->is_shaded) XMapWindow(dpy, sel->win);
            }
            client_focus(sel);
        }
    }
    XFlush(dpy);
}

static void render_alttab_hud(void) {
    if (!alttab_state.active || alttab_state.hud == None) return;
    int count = 0;
    for (Client *c = clients; c != NULL; c = c->next) count++;
    if (count == 0) {
        finish_alttab(false);
        return;
    }

    Client *sel = client_from_window(alttab_state.sel_win);
    if (!sel) {
        sel = clients;
        alttab_state.sel_win = sel->win;
    }

    int sw = 0, sh = 0;
    get_live_screen_size(&sw, &sh);
    int w = 340;
    int row_h = 26;
    int max_h = (sh > 120) ? (sh - 48) : 200;
    int h = 16 + count * row_h;
    if (h > max_h) h = max_h;
    int hx = (sw - w) / 2;
    int hy = (sh - h) / 2;
    alttab_state.w = w;
    alttab_state.h = h;
    XMoveResizeWindow(dpy, alttab_state.hud, hx, hy, (unsigned int)w, (unsigned int)h);

    cairo_surface_t *surf = cairo_xlib_surface_create(dpy, alttab_state.hud,
                                                      DefaultVisual(dpy, screen), w, h);
    cairo_t *cr = cairo_create(surf);
    cairo_set_source_rgb(cr, 0.93, 0.93, 0.95);
    cairo_rectangle(cr, 0, 0, w, h);
    cairo_fill(cr);
    cairo_set_source_rgb(cr, 0.20, 0.20, 0.25);
    cairo_set_line_width(cr, 1.5);
    cairo_rectangle(cr, 0.5, 0.5, w - 1.0, h - 1.0);
    cairo_stroke(cr);

    cairo_select_font_face(cr, "Inter", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_BOLD);
    cairo_set_font_size(cr, 12.0);
    int idx = 0;
    for (Client *c = clients; c != NULL; c = c->next, idx++) {
        int ry = 8 + idx * row_h;
        if (ry + row_h > h - 4) break;
        if (c == sel) {
            cairo_set_source_rgb(cr, 0.20, 0.44, 0.75);
            cairo_rectangle(cr, 6, ry, w - 12, row_h - 2);
            cairo_fill(cr);
            cairo_set_source_rgb(cr, 1.0, 1.0, 1.0);
        } else {
            cairo_set_source_rgb(cr, 0.12, 0.12, 0.16);
        }
        const char *nm = c->name ? c->name : "Untitled";
        char buf[128];
        if (c->is_minimized) snprintf(buf, sizeof(buf), "%s [Minimized]", nm);
        else snprintf(buf, sizeof(buf), "%s", nm);
        cairo_move_to(cr, 14, ry + 16);
        cairo_show_text(cr, buf);
    }
    cairo_destroy(cr);
    cairo_surface_destroy(surf);
    XFlush(dpy);
}

static void start_alttab_hud(void) {
    if (mr_state.mode != MR_NONE) return;
    if (!clients) return;

    if (alttab_state.active) {
        Client *sel = client_from_window(alttab_state.sel_win);
        sel = (sel && sel->next) ? sel->next : clients;
        alttab_state.sel_win = sel->win;
        render_alttab_hud();
        return;
    }

    int count = 0;
    for (Client *c = clients; c != NULL; c = c->next) count++;
    if (count == 0) return;

    Client *sel = (focused_client && focused_client->next) ? focused_client->next : clients;
    int sw = 0, sh = 0;
    get_live_screen_size(&sw, &sh);
    int w = 340;
    int row_h = 26;
    int max_h = (sh > 120) ? (sh - 48) : 200;
    int h = 16 + count * row_h;
    if (h > max_h) h = max_h;
    int hx = (sw - w) / 2;
    int hy = (sh - h) / 2;

    XSetWindowAttributes swa;
    swa.override_redirect = True;
    swa.background_pixel = WhitePixel(dpy, screen);
    swa.event_mask = ExposureMask;
    Window hud = XCreateWindow(dpy, root, hx, hy, (unsigned int)w, (unsigned int)h, 1,
                               DefaultDepth(dpy, screen), InputOutput,
                               DefaultVisual(dpy, screen),
                               CWOverrideRedirect | CWBackPixel | CWEventMask, &swa);
    if (hud == None) return;

    if (XGrabKeyboard(dpy, root, True, GrabModeAsync, GrabModeAsync, CurrentTime) != GrabSuccess) {
        /* Keyboard grab rejected: clean up HUD immediately without blocking */
        XDestroyWindow(dpy, hud);
        XFlush(dpy);
        return;
    }

    XMapRaised(dpy, hud);
    alttab_state.active = true;
    alttab_state.kb_grabbed = true;
    alttab_state.hud = hud;
    alttab_state.sel_win = sel->win;
    alttab_state.w = w;
    alttab_state.h = h;
    render_alttab_hud();
}

static void handle_interactive_resize(Client *c, int start_x, int start_y, unsigned int btn) {
    start_moveresize(MR_CLASSIC_RESIZE, c, 4, start_x, start_y, btn);
}

static void puntawm_handle_lock_cmd(long op, unsigned long epoch, bool sender_marker_ok, unsigned long token) {
    if (op == 1) {
        /* ENGAGE */
        g_wm_lock_active = true;
        g_wm_lock_pending = false;
        g_wm_lock_pending_deadline_ms = 0;
        g_wm_lock_epoch = epoch;
        if (token != 0) g_wm_lock_token = token;
        if (alttab_state.active) finish_alttab(false);
        if (mr_state.mode != MR_NONE) finish_moveresize(false, false);

        bool wm_rt_ok = false;
        bool wm_marker_ok = sender_marker_ok && wm_lock_marker_exists(&wm_rt_ok);
        char ack[64];
        if (wm_marker_ok) {
            g_wm_lock_degraded = false;
            set_root_ascii_prop("_PUNTA_LOCK_STATUS", "LOCKED");
            snprintf(ack, sizeof(ack), "LOCKED:%lu:1", epoch);
            set_root_ascii_prop("_PUNTA_LOCK_WM_ACK", ack);
            dismiss_lock_warning_now();
        } else {
            g_wm_lock_degraded = true;
            set_root_ascii_prop("_PUNTA_LOCK_STATUS", "DEGRADED");
            snprintf(ack, sizeof(ack), "DEGRADED:%lu:0", epoch);
            set_root_ascii_prop("_PUNTA_LOCK_WM_ACK", ack);
        }
        XFlush(dpy);
    } else if (op == 0) {
        /* RELEASE: require matching token (if one was latched) AND marker absent */
        if (g_wm_lock_token != 0 && token != g_wm_lock_token) {
            char ack[64];
            snprintf(ack, sizeof(ack), "DENIED:%lu", epoch);
            set_root_ascii_prop("_PUNTA_LOCK_WM_ACK", ack);
            XFlush(dpy);
            return;
        }
        bool rt_ok = false;
        if (wm_lock_marker_exists(&rt_ok)) {
            char ack[64];
            snprintf(ack, sizeof(ack), "LOCKED:%lu:1", epoch);
            set_root_ascii_prop("_PUNTA_LOCK_WM_ACK", ack);
            XFlush(dpy);
            return;
        }
        g_wm_lock_active = false;
        g_wm_lock_pending = false;
        g_wm_lock_degraded = false;
        g_wm_lock_pending_deadline_ms = 0;
        g_wm_lock_epoch = epoch;
        g_wm_lock_token = 0;
        set_root_ascii_prop("_PUNTA_LOCK_STATUS", "UNLOCKED");
        {
            char ack[64];
            snprintf(ack, sizeof(ack), "UNLOCKED:%lu", epoch);
            set_root_ascii_prop("_PUNTA_LOCK_WM_ACK", ack);
        }
        dismiss_lock_warning_now();
        XFlush(dpy);
    }
}

void handle_event(XEvent *ev) {
    puntawm_housekeeping_tick();
    if (randr_event_base >= 0 &&
        (ev->type == randr_event_base + RRScreenChangeNotify ||
         ev->type == randr_event_base + RRNotify)) {
        if (mr_state.mode != MR_NONE) finish_moveresize(false, false);
        XRRUpdateConfiguration(ev);
        int sw = 0, sh = 0;
        get_live_screen_size(&sw, &sh);
        if (sw > 0 && sh > 0) {
            handle_screen_resize(sw, sh);
        }
        if (alttab_state.active) {
            render_alttab_hud();
        }
        return;
    }
    switch (ev->type) {
        case MapRequest: {
            Window w = ev->xmaprequest.window;
            if (!client_from_window(w)) {
                /* PuntaWeb CEF embedded browser windows are created on root and immediately
                 * reparented into PuntaWeb's containerXWin; do not decorate them as top-level. */
                char *wname = NULL;
                bool is_cef_embed = false;
                if (XFetchName(dpy, w, &wname) && wname) {
                    if (strcmp(wname, "PuntaCEFEmbed") == 0) is_cef_embed = true;
                    XFree(wname);
                }
                if (!is_cef_embed && net_wm_name && utf8_string) {
                    Atom at = None; int af = 0; unsigned long ni = 0, ba = 0;
                    unsigned char *prop = NULL;
                    if (XGetWindowProperty(dpy, w, net_wm_name, 0, 64, False, utf8_string,
                                           &at, &af, &ni, &ba, &prop) == Success && prop) {
                        if (strcmp((char *)prop, "PuntaCEFEmbed") == 0) is_cef_embed = true;
                        XFree(prop);
                    }
                }
                if (!is_cef_embed) {
                    client_manage(w);
                    if (alttab_state.active) render_alttab_hud();
                }
            }
            break;
        }

        case MotionNotify: {
            if (mr_state.mode == MR_NONE) break;
            /* Coalesce ONLY contiguous head-of-queue MotionNotify events (never skip past ButtonRelease!) */
            XEvent next_ev;
            while (XPending(dpy) > 0) {
                XPeekEvent(dpy, &next_ev);
                if (next_ev.type == MotionNotify) {
                    XNextEvent(dpy, ev);
                } else {
                    break;
                }
            }
            Client *c = client_from_window(mr_state.target_win);
            if (!c) {
                finish_moveresize(false, false);
                break;
            }
            mr_state.last_rx = ev->xmotion.x_root;
            mr_state.last_ry = ev->xmotion.y_root;
            int dx = ev->xmotion.x_root - mr_state.start_rx;
            int dy = ev->xmotion.y_root - mr_state.start_ry;
            if (mr_state.mode == MR_CLASSIC_MOVE) {
                client_move(c, mr_state.orig_x + dx, mr_state.orig_y + dy);
            } else if (mr_state.mode == MR_CLASSIC_RESIZE) {
                mr_state.pending_w = mr_state.orig_w + dx;
                mr_state.pending_h = mr_state.orig_h + dy;
                if (mr_state.last_resize_time == 0 ||
                    (ev->xmotion.time - mr_state.last_resize_time) >= 28) {
                    mr_state.last_resize_time = ev->xmotion.time;
                    mr_state.has_pending_resize = false;
                    client_resize(c, mr_state.pending_w, mr_state.pending_h);
                } else {
                    mr_state.has_pending_resize = true;
                }
            } else if (mr_state.mode == MR_EWMH_MOVERESIZE) {
                if (mr_state.dir == 8) {
                    if (c->is_maximized) {
                        client_toggle_maximize(c);
                        mr_state.orig_x = ev->xmotion.x_root - c->w / 2;
                        mr_state.orig_y = ev->xmotion.y_root - 16;
                        mr_state.orig_w = c->w;
                        mr_state.orig_h = c->h;
                        mr_state.start_rx = ev->xmotion.x_root;
                        mr_state.start_ry = ev->xmotion.y_root;
                        dx = 0; dy = 0;
                    }
                    client_move(c, mr_state.orig_x + dx, mr_state.orig_y + dy);
                } else {
                    int nx = mr_state.orig_x, ny = mr_state.orig_y;
                    int nw = mr_state.orig_w, nh = mr_state.orig_h;
                    long dir = mr_state.dir;
                    if (dir == 0 || dir == 6 || dir == 7) { nx = mr_state.orig_x + dx; nw = mr_state.orig_w - dx; }
                    if (dir == 2 || dir == 3 || dir == 4) { nw = mr_state.orig_w + dx; }
                    if (dir == 0 || dir == 1 || dir == 2) { ny = mr_state.orig_y + dy; nh = mr_state.orig_h - dy; }
                    if (dir == 4 || dir == 5 || dir == 6) { nh = mr_state.orig_h + dy; }
                    if (nw < 200) { if (nx != mr_state.orig_x) nx -= (200 - nw); nw = 200; }
                    if (nh < 120) { if (ny != mr_state.orig_y) ny -= (120 - nh); nh = 120; }
                    if (c->is_maximized) {
                        c->is_maximized = false;
                        if (net_wm_state != None) {
                            XDeleteProperty(dpy, c->win, net_wm_state);
                        }
                    }
                    if (nx != c->x || ny != c->y) client_move(c, nx, ny);
                    client_resize(c, nw, nh);
                }
            }
            break;
        }

        case ButtonRelease: {
            if (mr_state.mode != MR_NONE && ev->xbutton.button == mr_state.button) {
                mr_state.last_rx = ev->xbutton.x_root;
                mr_state.last_ry = ev->xbutton.y_root;
                finish_moveresize(true, false);
            }
            break;
        }

        case DestroyNotify: {
            Window dw = ev->xdestroywindow.window;
            if (mr_state.mode != MR_NONE && dw == mr_state.target_win) {
                finish_moveresize(false, false);
            }
            if (dw == dock_win) dock_win = None;
            if (dw == menu_server_win) menu_server_win = None;
            if (dw == desktop_win) desktop_win = None;
            Client *c = client_from_window(dw);
            if (c) {
                client_unmanage(c, false);
            }
            if (alttab_state.active) {
                if (!clients) finish_alttab(false);
                else render_alttab_hud();
            }
            break;
        }

        case UnmapNotify: {
            Window uw = ev->xunmap.window;
            if (mr_state.mode != MR_NONE && uw == mr_state.target_win) {
                finish_moveresize(false, false);
            }
            Client *c = client_from_window(uw);
            if (c && !c->is_shaded && !c->is_minimized) {
                client_unmanage(c, true);
                if (alttab_state.active) {
                    if (!clients) finish_alttab(false);
                    else render_alttab_hud();
                }
            }
            break;
        }

        case ConfigureRequest: {
            XConfigureRequestEvent *cre = &ev->xconfigurerequest;
            Client *c = client_from_window(cre->window);
            if (c) {
                if (cre->value_mask & (CWWidth | CWHeight)) {
                    client_resize(c, cre->width, cre->height);
                }
                if (cre->value_mask & (CWX | CWY)) {
                    client_move(c, cre->x, cre->y);
                }
            } else {
                int sw = 0, sh = 0;
                get_live_screen_size(&sw, &sh);
                XWindowChanges wc;
                wc.x = cre->x;
                wc.y = cre->y;
                wc.width = cre->width;
                wc.height = cre->height;
                wc.border_width = cre->border_width;
                wc.sibling = cre->above;
                wc.stack_mode = cre->detail;

                unsigned int mask = cre->value_mask;
                if (cre->window == dock_win && dock_win != None) {
                    XWindowAttributes dwa;
                    int dw = cre->width, dh = cre->height;
                    if (XGetWindowAttributes(dpy, dock_win, &dwa)) {
                        if (!(mask & CWWidth)) dw = dwa.width;
                        if (!(mask & CWHeight)) dh = dwa.height;
                    }
                    int px = (prim_w > 0) ? prim_x : 0;
                    int py = (prim_h > 0) ? prim_y : 0;
                    int pw = (prim_w > 0) ? prim_w : sw;
                    int ph = (prim_h > 0) ? prim_h : sh;
                    wc.x = px + (pw - dw) / 2;
                    if (wc.x < px) wc.x = px;
                    wc.y = py + ph - dh - 6;
                    if (wc.y < py + 24) wc.y = py + 24;
                    mask |= CWX | CWY;
                } else if (cre->window == desktop_win ||
                    (cre->width >= sw - 10 && cre->height >= sh - 40)) {
                    /* Masaüstü arka planı (Bring All to Front dahil) asla öne çıkamasın */
                    desktop_win = cre->window;
                    wc.stack_mode = Below;
                    mask |= CWStackMode;
                }

                XConfigureWindow(dpy, cre->window, mask, &wc);
            }
            break;
        }

        case ConfigureNotify: {
            if (ev->xconfigure.window == root) {
                handle_screen_resize(ev->xconfigure.width, ev->xconfigure.height);
                if (alttab_state.active) {
                    render_alttab_hud();
                }
            }
            break;
        }

        case Expose: {
            if (alttab_state.active && ev->xexpose.window == alttab_state.hud && ev->xexpose.count == 0) {
                render_alttab_hud();
                break;
            }
            Client *c = client_from_frame(ev->xexpose.window);
            if (c && ev->xexpose.count == 0) {
                render_frame(c);
            }
            break;
        }

        case PropertyNotify: {
            Client *c = client_from_window(ev->xproperty.window);
            if (c && (ev->xproperty.atom == XA_WM_NAME || ev->xproperty.atom == net_wm_name)) {
                update_client_name(c);
                render_frame(c);
                if (alttab_state.active) render_alttab_hud();
            }
            break;
        }

        case ButtonPress: {
            if (mr_state.mode != MR_NONE) break;
            XButtonEvent *be = &ev->xbutton;
            Client *rc = client_from_resize_win(be->window);
            if (rc) {
                XAllowEvents(dpy, AsyncPointer, be->time);
                client_focus(rc);
                if (be->button == Button1) {
                    handle_interactive_resize(rc, be->x_root, be->y_root, be->button);
                }
                break;
            }
            bool on_frame = false;
            Client *c = client_from_frame(be->window);
            if (c) {
                on_frame = true;
            } else {
                c = client_from_window(be->window);
            }
            if (!c) {
                XAllowEvents(dpy, ReplayPointer, be->time);
                break;
            }

            int bw = c->is_csd ? 0 : BORDER_WIDTH;
            int th = c->is_csd ? 0 : TITLEBAR_HEIGHT;
            int fw = c->w + 2 * bw;
            int fh = c->is_shaded ? th : (c->h + th + bw);
            int fx = on_frame ? be->x : (be->x + bw);
            int fy = on_frame ? be->y : (be->y + th);

            /* Başlık çubuğuna tıklama kontrolü (yalnızca WM çerçeveli pencerelerde) */
            if (!c->is_csd && on_frame && fy <= TITLEBAR_HEIGHT) {
                XAllowEvents(dpy, AsyncPointer, be->time);
                if (be->button != Button1) {
                    client_focus(c);
                    return;
                }

                /* 1. Sol: Kapatma Butonu (Go-Away Box) — odak yarışı olmadan hemen kapat */
                if (fx >= 0 && fx <= (BUTTON_MARGIN + BUTTON_SIZE + 6)) {
                    client_close(c);
                    return;
                }

                /* 1b. Sağdan 3.: Minimize Butonu */
                int mx = fw - (BUTTON_MARGIN + 3 * BUTTON_SIZE + 12);
                if (fx >= (mx - 3) && fx <= (mx + BUTTON_SIZE + 3)) {
                    client_iconify(c);
                    return;
                }

                client_focus(c);

                /* 2. Sağ: Büyütme Butonu (Zoom Box) */
                int zx = fw - (BUTTON_MARGIN + 2 * BUTTON_SIZE + 6);
                if (fx >= (zx - 3) && fx <= (zx + BUTTON_SIZE + 3)) {
                    client_toggle_maximize(c);
                    return;
                }

                /* 3. En Sağ: WindowShade Butonu */
                int sx = fw - (BUTTON_MARGIN + BUTTON_SIZE);
                if (fx >= (sx - 3) && fx <= (sx + BUTTON_SIZE + 4)) {
                    client_toggle_shade(c);
                    return;
                }

                /* 4. Başlığa Çift Tıklama -> Zoom veya WindowShade */
                if (be->time - last_click_time < get_double_click_ms() && last_click_win == be->window) {
                    if (get_titlebar_dblclick_zoom()) client_toggle_maximize(c);
                    else                              client_toggle_shade(c);
                    last_click_time = 0;
                    return;
                }
                last_click_time = be->time;
                last_click_win = be->window;

                /* 5. Pencereyi Sürükleme */
                handle_interactive_move(c, be->x_root, be->y_root, be->button);
            }
            /* Sağ Alt Köşe (Grow Box) veya Gerçek Çerçeve Kenarı -> Boyutlandırma (pasif scrollbar'ı çalmaz) */
            else if (!c->is_csd && !c->is_shaded &&
                     (be->window == c->resize_win ||
                      (on_frame && (fx >= (fw - bw) || fy >= (fh - bw))))) {
                XAllowEvents(dpy, AsyncPointer, be->time);
                client_focus(c);
                if (be->button == Button1) {
                    handle_interactive_resize(c, be->x_root, be->y_root, be->button);
                }
            }
            /* Pencere gövdesine tıklama -> Öne getir, tıklamayı uygulamaya ilet! */
            else {
                client_focus(c);
                XAllowEvents(dpy, ReplayPointer, be->time);
            }
            break;
        }

        case ClientMessage: {
            Atom lock_cmd_atom = XInternAtom(dpy, "_PUNTA_LOCK_CMD", False);
            if (lock_cmd_atom != None && ev->xclient.message_type == lock_cmd_atom) {
                puntawm_handle_lock_cmd(ev->xclient.data.l[0],
                                        (unsigned long)ev->xclient.data.l[1],
                                        (ev->xclient.data.l[2] != 0),
                                        (unsigned long)ev->xclient.data.l[3]);
                break;
            }
            bool locked_now = puntawm_is_session_locked();
            Atom wm_change_state = XInternAtom(dpy, "WM_CHANGE_STATE", False);
            if (ev->xclient.message_type == net_active_window) {
                Window w = ev->xclient.window;
                Client *c = client_from_window(w);
                if (c) {
                    if (!locked_now) {
                        XMapWindow(dpy, c->frame);
                        XMapWindow(dpy, c->win);
                        client_focus(c);
                    }
                } else if (w != None && w == desktop_win) {
                    if (!locked_now) {
                        client_focus(NULL);
                        XLowerWindow(dpy, desktop_win);
                        if (net_active_window) {
                            XChangeProperty(dpy, root, net_active_window, XA_WINDOW, 32,
                                            PropModeReplace, (unsigned char *)&desktop_win, 1);
                        }
                        XSetInputFocus(dpy, desktop_win, RevertToPointerRoot, CurrentTime);
                    }
                } else if (w != None && w != root) {
                    /* Çerçevesiz GNUstep pencerelerine (PuntaBar, PuntaDock, LockWin vb.) odak ver */
                    XWindowAttributes wa;
                    if (XGetWindowAttributes(dpy, w, &wa) && wa.map_state == IsViewable) {
                        XSetInputFocus(dpy, w, RevertToPointerRoot, CurrentTime);
                    }
                }
            } else if (locked_now) {
                /* Block desktop switching, moveresize, maximize/fullscreen and iconify while locked */
                break;
            } else if (ev->xclient.message_type == net_wm_state) {
                Client *c = client_from_window(ev->xclient.window);
                if (c) {
                    long action = ev->xclient.data.l[0]; /* 0=remove, 1=add, 2=toggle */
                    Atom p1 = (Atom)ev->xclient.data.l[1];
                    Atom p2 = (Atom)ev->xclient.data.l[2];
                    if (p1 == net_wm_state_fullscreen || p2 == net_wm_state_fullscreen) {
                        bool want = (action == 1) ? true : (action == 0 ? false : !c->is_fullscreen);
                        client_set_fullscreen(c, want);
                    } else if (p1 == net_wm_state_max_vert || p1 == net_wm_state_max_horz ||
                               p2 == net_wm_state_max_vert || p2 == net_wm_state_max_horz) {
                        bool want = (action == 1) ? true : (action == 0 ? false : !c->is_maximized);
                        if (want != c->is_maximized) client_toggle_maximize(c);
                    }
                }
            } else if (ev->xclient.message_type == net_wm_moveresize) {
                Window target_win = ev->xclient.window;
                long dir = ev->xclient.data.l[2];
                if (dir == 11) {
                    if (mr_state.mode != MR_NONE && target_win == mr_state.target_win) {
                        finish_moveresize(false, true);
                    }
                    break;
                }
                if (mr_state.mode != MR_NONE || alttab_state.active) break;
                Client *c = client_from_window(target_win);
                /* Only accept pointer-driven moveresize directions 0..8 (reject keyboard 9/10) */
                if (c && dir >= 0 && dir <= 8 && !c->is_fullscreen) {
                    long btn = ev->xclient.data.l[3];
                    unsigned int ibtn = (btn >= 1 && btn <= 3) ? (unsigned int)btn : 0;
                    client_focus(c);
                    start_moveresize(MR_EWMH_MOVERESIZE, c, dir,
                                     (int)ev->xclient.data.l[0],
                                     (int)ev->xclient.data.l[1],
                                     ibtn);
                }
            } else if (ev->xclient.message_type == net_current_desktop) {
                switch_desktop((int)ev->xclient.data.l[0]);
            } else if (ev->xclient.message_type == wm_change_state) {
                Client *c = client_from_window(ev->xclient.window);
                if (c) {
                    if (ev->xclient.data.l[0] == IconicState) {
                        client_iconify(c);
                    } else if (ev->xclient.data.l[0] == NormalState) {
                        XMapWindow(dpy, c->frame);
                        XMapWindow(dpy, c->win);
                        client_focus(c);
                    }
                }
            }
            break;
        }

        case KeyRelease: {
            if (alttab_state.active) {
                KeySym rks = XLookupKeysym(&ev->xkey, 0);
                if (rks == XK_Alt_L || rks == XK_Alt_R || rks == XK_Meta_L || rks == XK_Meta_R) {
                    finish_alttab(true);
                }
            }
            break;
        }

        case KeyPress: {
            KeySym ks = XLookupKeysym(&ev->xkey, 0);
            unsigned int mods = ev->xkey.state & (ShiftMask | ControlMask | Mod1Mask | Mod4Mask);
            if (puntawm_is_session_locked()) {
                if (alttab_state.active) finish_alttab(false);
                if (mr_state.mode != MR_NONE) finish_moveresize(false, false);
                /* Only permit Ctrl+Alt+L re-poke while lock is pending/degraded so MenuServer can always be re-triggered */
                if ((g_wm_lock_degraded || g_wm_lock_pending) && (mods & ControlMask) && (mods & Mod1Mask) && (ks == XK_l || ks == XK_L)) {
                    enqueue_shortcut_cmd('L');
                }
                break;
            }

            /* Priority 1: Screen lock MUST work even during active drag, resize, or Alt+Tab */
            if ((mods & ControlMask) && (mods & Mod1Mask) && (ks == XK_l || ks == XK_L)) {
                if (alttab_state.active) finish_alttab(false);
                if (mr_state.mode != MR_NONE) finish_moveresize(false, false);
                enqueue_shortcut_cmd('L');
                break;
            }

            /* Priority 2: Active non-blocking Alt+Tab state machine */
            if (alttab_state.active) {
                if (ks == XK_Tab) {
                    start_alttab_hud();
                } else if (ks == XK_Escape) {
                    finish_alttab(false);
                } else if (ks == XK_Return) {
                    finish_alttab(true);
                }
                break;
            }

            /* Priority 3: Active drag/resize — allow Escape cancel and media/screenshot keys */
            if (mr_state.mode != MR_NONE) {
                if (ks == XK_Escape) {
                    finish_moveresize(false, true);
                } else if (ks == XF86XK_AudioRaiseVolume || ks == XF86XK_AudioLowerVolume || ks == XF86XK_AudioMute) {
                    char ch = (ks == XF86XK_AudioRaiseVolume) ? '+' : (ks == XF86XK_AudioLowerVolume) ? '-' : 'M';
                    enqueue_shortcut_cmd(ch);
                } else if (ks == XK_Print) {
                    enqueue_shortcut_cmd((mods & ControlMask) ? 'F' : 'P');
                }
                break;
            }

            if ((mods & Mod1Mask) && ks == XK_Return) {
                if (fork() == 0) {
                    execlp("openapp", "openapp", "Terminal", NULL);
                    execlp("xterm", "xterm", "-title", "Terminal", NULL);
                    _exit(1);
                }
            } else if ((mods & Mod1Mask) && ks == XK_Tab) {
                start_alttab_hud();
            } else if ((mods & Mod1Mask) && ks == XK_F11) {
                if (focused_client != NULL) {
                    client_set_fullscreen(focused_client, !focused_client->is_fullscreen);
                }
            } else if ((mods & ControlMask) && (mods & Mod1Mask) &&
                       (ks == XK_Left || ks == XK_Right || ks == XK_Up)) {
                if (focused_client != NULL) {
                    int mx = 0, my = 0, mw = 0, mh = 0;
                    bool is_prim = true;
                    get_monitor_for_point(focused_client->x + focused_client->w / 2,
                                          focused_client->y + focused_client->h / 2,
                                          &mx, &my, &mw, &mh, &is_prim);
                    int bar_h = is_prim ? 26 : 0;
                    if (ks == XK_Up) {
                        client_toggle_maximize(focused_client);
                    } else if (ks == XK_Left) {
                        focused_client->is_maximized = false;
                        client_move(focused_client, mx, my + bar_h);
                        client_resize(focused_client, mw / 2 - 2 * BORDER_WIDTH, mh - bar_h - TITLEBAR_HEIGHT - BORDER_WIDTH);
                    } else if (ks == XK_Right) {
                        focused_client->is_maximized = false;
                        client_move(focused_client, mx + mw / 2, my + bar_h);
                        client_resize(focused_client, mw - mw / 2 - 2 * BORDER_WIDTH, mh - bar_h - TITLEBAR_HEIGHT - BORDER_WIDTH);
                    }
                }
            } else if ((mods & ControlMask) && (mods & Mod1Mask) &&
                       (ks == XK_1 || ks == XK_2 || ks == XK_3 || ks == XK_4)) {
                switch_desktop((int)(ks - XK_1));
            } else if ((mods & ControlMask) && ks == XK_space) {
                enqueue_shortcut_cmd('S');
            } else if (ks == XK_Print) {
                enqueue_shortcut_cmd((mods & ControlMask) ? 'F' : 'P');
            } else if (ks == XF86XK_AudioRaiseVolume || ks == XF86XK_AudioLowerVolume || ks == XF86XK_AudioMute) {
                char ch = (ks == XF86XK_AudioRaiseVolume) ? '+' : (ks == XF86XK_AudioLowerVolume) ? '-' : 'M';
                enqueue_shortcut_cmd(ch);
            } else if ((mods & Mod1Mask) && (mods & ShiftMask) &&
                       (ks == XK_q || ks == XK_Q)) {
                running = false;
            } else if ((mods & Mod1Mask) &&
                       (ks == XK_q || ks == XK_h || ks == XK_n || ks == XK_w)) {
                if (focused_client != NULL) {
                    XEvent fwd = *ev;
                    fwd.xkey.window = focused_client->win;
                    XSendEvent(dpy, focused_client->win, True, KeyPressMask, &fwd);
                } else {
                    char ch = (ks == XK_q) ? 'q' : (ks == XK_h) ? 'h' : (ks == XK_n) ? 'n' : 'w';
                    enqueue_shortcut_cmd(ch);
                }
            }
            break;
        }

        case EnterNotify: {
            /* İsteğe bağlı: Focus-follows-mouse veya click-to-focus */
            break;
        }
    }
}
