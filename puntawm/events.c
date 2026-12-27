#include "puntawm.h"
#include <sys/stat.h>
#include <X11/XF86keysym.h>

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
    FILE *fp = popen("xrandr --query 2>/dev/null", "r");
    if (!fp) return;
    char line[512];
    bool found_primary = false;
    while (fgets(line, sizeof(line), fp)) {
        if (!strstr(line, " connected")) continue;
        bool is_primary = (strstr(line, " primary ") != NULL);
        /* Match WxH+X+Y token */
        char *p = line;
        while (*p) {
            int w = 0, h = 0, x = 0, y = 0;
            if (sscanf(p, "%dx%d+%d+%d", &w, &h, &x, &y) == 4 && w >= 320 && h >= 240) {
                if (num_monitors < 16) {
                    monitors[num_monitors].x = x;
                    monitors[num_monitors].y = y;
                    monitors[num_monitors].w = w;
                    monitors[num_monitors].h = h;
                    monitors[num_monitors].is_primary = is_primary;
                    num_monitors++;
                }
                if (is_primary || (!found_primary && num_monitors == 1)) {
                    *px = x; *py = y; *pw = w; *ph = h;
                    if (is_primary) found_primary = true;
                }
                break;
            }
            while (*p && *p != ' ') p++;
            while (*p == ' ') p++;
        }
    }
    pclose(fp);
    if (num_monitors > 0 && !found_primary) {
        monitors[0].is_primary = true;
    }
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
        char dir[256], s_tmp[300], s_dst[280], p_tmp[300], p_dst[280];
        const char *xdg = getenv("XDG_RUNTIME_DIR");
        if (xdg && xdg[0] == '/') {
            snprintf(dir, sizeof(dir), "%s/punta", xdg);
        } else {
            snprintf(dir, sizeof(dir), "/tmp/punta-rt-%d", (int)getuid());
        }
        mkdir(dir, 0700);
        punta_runtime_path(s_dst, sizeof(s_dst), "screen_size");
        snprintf(s_tmp, sizeof(s_tmp), "%s.tmp", s_dst);
        FILE *sfp = fopen(s_tmp, "w");
        if (sfp) {
            fprintf(sfp, "%d %d\n", nw, nh);
            fclose(sfp);
            rename(s_tmp, s_dst);
        }
        punta_runtime_path(p_dst, sizeof(p_dst), "primary_screen");
        snprintf(p_tmp, sizeof(p_tmp), "%s.tmp", p_dst);
        FILE *pfp = fopen(p_tmp, "w");
        if (pfp) {
            fprintf(pfp, "%d %d %d %d\n", px, py, pw, ph);
            fclose(pfp);
            rename(p_tmp, p_dst);
        }
        char m_dst[280], m_tmp[300];
        punta_runtime_path(m_dst, sizeof(m_dst), "monitors");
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
        int max_w = nw - 2 * BORDER_WIDTH;
        int max_h = nh - 24 - TITLEBAR_HEIGHT - BORDER_WIDTH;
        bool need_resize = false;
        int new_w = c->w, new_h = c->h;
        if (new_w > max_w && max_w > 150) { new_w = max_w; need_resize = true; }
        if (new_h > max_h && max_h > 80)  { new_h = max_h; need_resize = true; }
        if (need_resize) client_resize(c, new_w, new_h);

        int nx = c->x, ny = c->y;
        int fw = c->w + 2 * BORDER_WIDTH;
        int fh = c->is_shaded ? TITLEBAR_HEIGHT : (c->h + TITLEBAR_HEIGHT + BORDER_WIDTH);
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

static void handle_interactive_move(Client *c, int start_x, int start_y) {
    XGrabPointer(dpy, root, False,
                 ButtonReleaseMask | PointerMotionMask,
                 GrabModeAsync, GrabModeAsync,
                 None, None, CurrentTime);

    int orig_x = c->x;
    int orig_y = c->y;
    int release_x = start_x;
    int release_y = start_y;
    XEvent ev;

    while (1) {
        XMaskEvent(dpy, ButtonReleaseMask | PointerMotionMask, &ev);
        if (ev.type == MotionNotify) {
            while (XCheckMaskEvent(dpy, PointerMotionMask, &ev)) {}
            int dx = ev.xmotion.x_root - start_x;
            int dy = ev.xmotion.y_root - start_y;
            client_move(c, orig_x + dx, orig_y + dy);
        } else if (ev.type == ButtonRelease) {
            release_x = ev.xbutton.x_root;
            release_y = ev.xbutton.y_root;
            break;
        }
    }

    XUngrabPointer(dpy, CurrentTime);

    int mx = 0, my = 0, mw = 0, mh = 0;
    bool is_prim = true;
    get_monitor_for_point(release_x, release_y, &mx, &my, &mw, &mh, &is_prim);
    int bar_h = is_prim ? 24 : 0;
    if (release_x <= mx + 3) {
        client_move(c, mx, my + bar_h);
        client_resize(c, mw / 2 - 2 * BORDER_WIDTH, mh - bar_h - TITLEBAR_HEIGHT - BORDER_WIDTH);
    } else if (release_x >= mx + mw - 4) {
        client_move(c, mx + mw / 2, my + bar_h);
        client_resize(c, mw - mw / 2 - 2 * BORDER_WIDTH, mh - bar_h - TITLEBAR_HEIGHT - BORDER_WIDTH);
    } else if (release_y <= my + bar_h + 2) {
        if (!c->is_maximized) client_toggle_maximize(c);
    }
}

static void show_alttab_hud(void) {
    if (!clients) return;
    int count = 0;
    for (Client *c = clients; c != NULL; c = c->next) count++;
    if (count == 0) return;

    Client *sel = (focused_client && focused_client->next) ? focused_client->next : clients;
    int sw = 0, sh = 0;
    get_live_screen_size(&sw, &sh);
    int w = 340;
    int row_h = 26;
    int h = 16 + count * row_h;
    int hx = (sw - w) / 2;
    int hy = (sh - h) / 2;

    XSetWindowAttributes swa;
    swa.override_redirect = True;
    swa.background_pixel = WhitePixel(dpy, screen);
    Window hud = XCreateWindow(dpy, root, hx, hy, w, h, 1,
                               DefaultDepth(dpy, screen), InputOutput,
                               DefaultVisual(dpy, screen),
                               CWOverrideRedirect | CWBackPixel, &swa);
    XMapRaised(dpy, hud);
    XGrabKeyboard(dpy, root, True, GrabModeAsync, GrabModeAsync, CurrentTime);

    while (1) {
        cairo_surface_t *surf = cairo_xlib_surface_create(dpy, hud, DefaultVisual(dpy, screen), w, h);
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

        XEvent kev;
        XMaskEvent(dpy, KeyPressMask | KeyReleaseMask, &kev);
        if (kev.type == KeyRelease) {
            KeySym rks = XLookupKeysym(&kev.xkey, 0);
            if (rks == XK_Alt_L || rks == XK_Alt_R || rks == XK_Meta_L || rks == XK_Meta_R) {
                break;
            }
        } else if (kev.type == KeyPress) {
            KeySym pks = XLookupKeysym(&kev.xkey, 0);
            if (pks == XK_Tab) {
                sel = (sel && sel->next) ? sel->next : clients;
            } else if (pks == XK_Escape) {
                sel = focused_client;
                break;
            } else if (pks == XK_Return) {
                break;
            }
        }
    }

    XUngrabKeyboard(dpy, CurrentTime);
    XDestroyWindow(dpy, hud);
    if (sel) client_focus(sel);
}

static void handle_interactive_resize(Client *c, int start_x, int start_y) {
    if (c->is_shaded) return;

    XGrabPointer(dpy, root, False,
                 ButtonReleaseMask | PointerMotionMask,
                 GrabModeAsync, GrabModeAsync,
                 None, None, CurrentTime);

    int orig_w = c->w;
    int orig_h = c->h;
    XEvent ev;

    Time last_resize_time = 0;
    int pending_w = orig_w;
    int pending_h = orig_h;
    bool has_pending_resize = false;

    while (1) {
        XMaskEvent(dpy, ButtonReleaseMask | PointerMotionMask, &ev);
        if (ev.type == MotionNotify) {
            while (XCheckMaskEvent(dpy, PointerMotionMask, &ev)) {}
            int dx = ev.xmotion.x_root - start_x;
            int dy = ev.xmotion.y_root - start_y;
            pending_w = orig_w + dx;
            pending_h = orig_h + dy;
            if (last_resize_time == 0 || (ev.xmotion.time - last_resize_time) >= 28) {
                last_resize_time = ev.xmotion.time;
                has_pending_resize = false;
                client_resize(c, pending_w, pending_h);
            } else {
                has_pending_resize = true;
            }
        } else if (ev.type == ButtonRelease) {
            if (has_pending_resize) {
                client_resize(c, pending_w, pending_h);
            }
            break;
        }
    }

    XUngrabPointer(dpy, CurrentTime);
}

void handle_event(XEvent *ev) {
    if (randr_event_base >= 0 &&
        (ev->type == randr_event_base + RRScreenChangeNotify ||
         ev->type == randr_event_base + RRNotify)) {
        XRRUpdateConfiguration(ev);
        int sw = 0, sh = 0;
        get_live_screen_size(&sw, &sh);
        if (sw > 0 && sh > 0) {
            handle_screen_resize(sw, sh);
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
                }
            }
            break;
        }

        case DestroyNotify: {
            Window dw = ev->xdestroywindow.window;
            if (dw == dock_win) dock_win = None;
            if (dw == menu_server_win) menu_server_win = None;
            if (dw == desktop_win) desktop_win = None;
            Client *c = client_from_window(dw);
            if (c) {
                client_unmanage(c, false);
            }
            break;
        }

        case UnmapNotify: {
            Client *c = client_from_window(ev->xunmap.window);
            if (c && !c->is_shaded && !c->is_minimized) {
                client_unmanage(c, true);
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
            }
            break;
        }

        case Expose: {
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
            }
            break;
        }

        case ButtonPress: {
            XButtonEvent *be = &ev->xbutton;
            Client *rc = client_from_resize_win(be->window);
            if (rc) {
                XAllowEvents(dpy, AsyncPointer, be->time);
                client_focus(rc);
                handle_interactive_resize(rc, be->x_root, be->y_root);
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

            int fw = c->w + 2 * BORDER_WIDTH;
            int fh = c->is_shaded ? TITLEBAR_HEIGHT : (c->h + TITLEBAR_HEIGHT + BORDER_WIDTH);
            int fx = on_frame ? be->x : (be->x + BORDER_WIDTH);
            int fy = on_frame ? be->y : (be->y + TITLEBAR_HEIGHT);

            /* Başlık çubuğuna tıklama kontrolü */
            if (on_frame && fy <= TITLEBAR_HEIGHT) {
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
                if (be->time - last_click_time < 300 && last_click_win == be->window) {
                    bool do_zoom = false;
                    FILE *dfp = popen("defaults read NSGlobalDomain PuntaTitlebarDblClick 2>/dev/null", "r");
                    if (dfp) {
                        char buf[64] = {0};
                        if (fgets(buf, sizeof(buf), dfp) && strstr(buf, "zoom")) do_zoom = true;
                        pclose(dfp);
                    }
                    if (do_zoom) client_toggle_maximize(c);
                    else         client_toggle_shade(c);
                    last_click_time = 0;
                    return;
                }
                last_click_time = be->time;
                last_click_win = be->window;

                /* 5. Pencereyi Sürükleme */
                handle_interactive_move(c, be->x_root, be->y_root);
            }
            /* Sağ Alt Köşe (Grow Box) veya Sağ/Alt Kenar -> Boyutlandırma */
            else if (!c->is_shaded &&
                     ((fx >= (fw - GROW_BOX_SIZE) && fy >= (fh - GROW_BOX_SIZE)) ||
                      fx >= (fw - 6) || fy >= (fh - 6))) {
                XAllowEvents(dpy, AsyncPointer, be->time);
                client_focus(c);
                handle_interactive_resize(c, be->x_root, be->y_root);
            }
            /* Pencere gövdesine tıklama -> Öne getir, tıklamayı uygulamaya ilet! */
            else {
                client_focus(c);
                XAllowEvents(dpy, ReplayPointer, be->time);
            }
            break;
        }

        case ClientMessage: {
            Atom wm_change_state = XInternAtom(dpy, "WM_CHANGE_STATE", False);
            if (ev->xclient.message_type == net_active_window) {
                Window w = ev->xclient.window;
                Client *c = client_from_window(w);
                if (c) {
                    XMapWindow(dpy, c->frame);
                    XMapWindow(dpy, c->win);
                    client_focus(c);
                } else if (w != None && w != root) {
                    /* Çerçevesiz GNUstep pencerelerine (PuntaBar, PuntaDock vb.) odak ver */
                    XSetInputFocus(dpy, w, RevertToPointerRoot, CurrentTime);
                }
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
                Client *c = client_from_window(ev->xclient.window);
                long dir = ev->xclient.data.l[2];
                if (c && dir != 11 && !c->is_fullscreen) {
                    int start_rx = (int)ev->xclient.data.l[0];
                    int start_ry = (int)ev->xclient.data.l[1];
                    int orig_x = c->x, orig_y = c->y, orig_w = c->w, orig_h = c->h;
                    client_focus(c);
                    XUngrabPointer(dpy, CurrentTime);
                    if (XGrabPointer(dpy, root, False,
                                     ButtonReleaseMask | PointerMotionMask,
                                     GrabModeAsync, GrabModeAsync, None, None,
                                     CurrentTime) == GrabSuccess) {
                        XEvent mev;
                        bool done = false;
                        while (!done) {
                            XNextEvent(dpy, &mev);
                            if (mev.type == MotionNotify) {
                                while (XCheckMaskEvent(dpy, PointerMotionMask, &mev)) {}
                                int dx = mev.xmotion.x_root - start_rx;
                                int dy = mev.xmotion.y_root - start_ry;
                                if (dir == 8) { /* _NET_WM_MOVERESIZE_MOVE */
                                    if (c->is_maximized) {
                                        client_toggle_maximize(c);
                                        orig_x = mev.xmotion.x_root - c->w / 2;
                                        orig_y = mev.xmotion.y_root - 16;
                                        start_rx = mev.xmotion.x_root;
                                        start_ry = mev.xmotion.y_root;
                                        dx = 0; dy = 0;
                                    }
                                    client_move(c, orig_x + dx, orig_y + dy);
                                } else {
                                    int nx = orig_x, ny = orig_y, nw = orig_w, nh = orig_h;
                                    if (dir == 0 || dir == 6 || dir == 7) { nx = orig_x + dx; nw = orig_w - dx; }
                                    if (dir == 2 || dir == 3 || dir == 4) { nw = orig_w + dx; }
                                    if (dir == 0 || dir == 1 || dir == 2) { ny = orig_y + dy; nh = orig_h - dy; }
                                    if (dir == 4 || dir == 5 || dir == 6) { nh = orig_h + dy; }
                                    if (nw < 200) { if (nx != orig_x) nx -= (200 - nw); nw = 200; }
                                    if (nh < 120) { if (ny != orig_y) ny -= (120 - nh); nh = 120; }
                                    c->is_maximized = false;
                                    if (nx != c->x || ny != c->y) client_move(c, nx, ny);
                                    client_resize(c, nw, nh);
                                }
                            } else if (mev.type == ButtonRelease) {
                                done = true;
                            }
                        }
                        XUngrabPointer(dpy, CurrentTime);
                    }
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

        case KeyPress: {
            char lpath[256];
            const char *xdg = getenv("XDG_RUNTIME_DIR");
            if (xdg && xdg[0] == '/') {
                snprintf(lpath, sizeof(lpath), "%s/punta/screen_locked", xdg);
            } else {
                snprintf(lpath, sizeof(lpath), "/tmp/punta-rt-%d/screen_locked", (int)getuid());
            }
            if (access(lpath, F_OK) == 0) {
                break;
            }
            KeySym ks = XLookupKeysym(&ev->xkey, 0);
            if ((ev->xkey.state & Mod1Mask) && ks == XK_Return) {
                if (fork() == 0) {
                    execlp("openapp", "openapp", "Terminal", NULL);
                    execlp("xterm", "xterm", "-title", "Terminal", NULL);
                    _exit(1);
                }
            } else if ((ev->xkey.state & Mod1Mask) && ks == XK_Tab) {
                show_alttab_hud();
            } else if ((ev->xkey.state & Mod1Mask) && ks == XK_F11) {
                if (focused_client != NULL) {
                    client_set_fullscreen(focused_client, !focused_client->is_fullscreen);
                }
            } else if ((ev->xkey.state & ControlMask) && (ev->xkey.state & Mod1Mask) &&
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
            } else if ((ev->xkey.state & ControlMask) && (ev->xkey.state & Mod1Mask) &&
                       (ks == XK_1 || ks == XK_2 || ks == XK_3 || ks == XK_4)) {
                switch_desktop((int)(ks - XK_1));
            } else if ((ev->xkey.state & ControlMask) && (ev->xkey.state & Mod1Mask) &&
                       (ks == XK_l || ks == XK_L)) {
                char spath[256]; punta_runtime_path(spath, sizeof(spath), "shortcut");
                FILE *fp = fopen(spath, "w");
                if (fp) { fputc('L', fp); fclose(fp); }
            } else if ((ev->xkey.state & ControlMask) && ks == XK_space) {
                char spath[256]; punta_runtime_path(spath, sizeof(spath), "shortcut");
                FILE *fp = fopen(spath, "w");
                if (fp) { fputc('S', fp); fclose(fp); }
            } else if (ks == XK_Print) {
                char spath[256]; punta_runtime_path(spath, sizeof(spath), "shortcut");
                FILE *fp = fopen(spath, "w");
                if (fp) { fputc((ev->xkey.state & ControlMask) ? 'F' : 'P', fp); fclose(fp); }
            } else if (ks == XF86XK_AudioRaiseVolume || ks == XF86XK_AudioLowerVolume || ks == XF86XK_AudioMute) {
                char ch = (ks == XF86XK_AudioRaiseVolume) ? '+' : (ks == XF86XK_AudioLowerVolume) ? '-' : 'M';
                char spath[256]; punta_runtime_path(spath, sizeof(spath), "shortcut");
                FILE *fp = fopen(spath, "w");
                if (fp) { fputc(ch, fp); fclose(fp); }
            } else if ((ev->xkey.state & Mod1Mask) && (ev->xkey.state & ShiftMask) &&
                       (ks == XK_q || ks == XK_Q)) {
                running = false;
            } else if ((ev->xkey.state & Mod1Mask) &&
                       (ks == XK_q || ks == XK_h || ks == XK_n || ks == XK_w)) {
                if (focused_client != NULL) {
                    XEvent fwd = *ev;
                    fwd.xkey.window = focused_client->win;
                    XSendEvent(dpy, focused_client->win, True, KeyPressMask, &fwd);
                } else {
                    char ch = (ks == XK_q) ? 'q' : (ks == XK_h) ? 'h' : (ks == XK_n) ? 'n' : 'w';
                    char spath[256]; punta_runtime_path(spath, sizeof(spath), "shortcut");
                    FILE *fp = fopen(spath, "w");
                    if (fp) { fputc(ch, fp); fclose(fp); }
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
