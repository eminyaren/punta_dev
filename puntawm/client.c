#include "puntawm.h"
#include <sys/stat.h>
#include <signal.h>
#include <errno.h>

static void update_fullscreen_state_file(void);
static unsigned long global_focus_seq = 0;

static void get_client_app_class(Window w, char *out, size_t out_sz) {
    if (!out || out_sz == 0) return;
    out[0] = '\0';
    XClassHint ch;
    memset(&ch, 0, sizeof(ch));
    if (XGetClassHint(dpy, w, &ch)) {
        const char *src = NULL;
        if (ch.res_class && ch.res_class[0] && strcmp(ch.res_class, "GNUstep") != 0) {
            src = ch.res_class;
        } else if (ch.res_name && ch.res_name[0]) {
            src = ch.res_name;
        } else if (ch.res_class && ch.res_class[0]) {
            src = ch.res_class;
        }
        if (src) snprintf(out, out_sz, "%s", src);
        if (ch.res_name) XFree(ch.res_name);
        if (ch.res_class) XFree(ch.res_class);
    }
}

static pid_t get_client_pid(Window w) {
    Atom net_pid = XInternAtom(dpy, "_NET_WM_PID", False);
    if (net_pid == None) return 0;
    Atom at = None;
    int af = 0;
    unsigned long ni = 0, ba = 0;
    unsigned char *prop = NULL;
    pid_t pid = 0;
    if (XGetWindowProperty(dpy, w, net_pid, 0, 1, False, XA_CARDINAL,
                           &at, &af, &ni, &ba, &prop) == Success && prop) {
        if (at == XA_CARDINAL && af == 32 && ni == 1) pid = (pid_t)(*(unsigned long *)prop);
        XFree(prop);
    }
    return pid;
}

Client *clients = NULL;
Client *focused_client = NULL;

Client *client_from_window(Window w) {
    for (Client *c = clients; c != NULL; c = c->next) {
        if (c->win == w) return c;
    }
    return NULL;
}

Client *client_from_frame(Window frame) {
    for (Client *c = clients; c != NULL; c = c->next) {
        if (c->frame == frame) return c;
    }
    return NULL;
}

Client *client_from_resize_win(Window rw) {
    for (Client *c = clients; c != NULL; c = c->next) {
        if (c->resize_win == rw) return c;
    }
    return NULL;
}

void update_client_name(Client *c) {
    if (!c || !c->win) return;

    Atom actual_type;
    int actual_format;
    unsigned long nitems, bytes_after;
    unsigned char *prop = NULL;

    /* 1. Önce _NET_WM_NAME (UTF-8) kontrol et */
    if (net_wm_name && utf8_string &&
        XGetWindowProperty(dpy, c->win, net_wm_name, 0, 512, False,
                           utf8_string, &actual_type, &actual_format,
                           &nitems, &bytes_after, &prop) == Success && prop) {
        if (c->name) free(c->name);
        c->name = strdup((char *)prop);
        XFree(prop);
        return;
    }

    /* 2. Bulunamazsa standart WM_NAME (Latin-1) kontrol et */
    char *name = NULL;
    if (XFetchName(dpy, c->win, &name) && name) {
        if (c->name) free(c->name);
        c->name = strdup(name);
        XFree(name);
        return;
    }

    /* 3. İkisi de yoksa */
    if (!c->name) {
        c->name = strdup("Untitled");
    }
}

void send_configure_notify(Client *c) {
    if (!c || !c->win) return;
    XConfigureEvent ce;
    memset(&ce, 0, sizeof(ce));
    ce.type = ConfigureNotify;
    ce.display = dpy;
    ce.event = c->win;
    ce.window = c->win;
    int bw = c->is_csd ? 0 : BORDER_WIDTH;
    int th = c->is_csd ? 0 : TITLEBAR_HEIGHT;
    ce.x = c->x + bw;
    ce.y = c->y + th;
    ce.width = c->w;
    ce.height = c->h;
    ce.border_width = 0;
    ce.above = None;
    ce.override_redirect = False;
    ce.send_event = True;
    XSendEvent(dpy, c->win, False, StructureNotifyMask, (XEvent *)&ce);
}

static void update_ewmh_client_list(void) {
    Atom cl_atom = XInternAtom(dpy, "_NET_CLIENT_LIST", False);
    int count = 0;
    for (Client *curr = clients; curr != NULL; curr = curr->next) count++;
    if (count == 0) {
        XChangeProperty(dpy, root, cl_atom, XA_WINDOW, 32, PropModeReplace, NULL, 0);
        return;
    }
    Window *arr = malloc((size_t)count * sizeof(Window));
    if (!arr) return;
    int n = 0;
    for (Client *curr = clients; curr != NULL && n < count; curr = curr->next) {
        arr[n++] = curr->win;
    }
    XChangeProperty(dpy, root, cl_atom, XA_WINDOW, 32,
                    PropModeReplace, (unsigned char *)arr, n);
    free(arr);
}

static void set_wm_state(Window w, long state) {
    Atom wm_state = XInternAtom(dpy, "WM_STATE", False);
    long data[2] = { state, None };
    XChangeProperty(dpy, w, wm_state, wm_state, 32,
                    PropModeReplace, (unsigned char *)data, 2);
}

void get_live_screen_size(int *sw, int *sh) {
    XWindowAttributes rwa;
    if (XGetWindowAttributes(dpy, root, &rwa)) {
        if (sw) *sw = rwa.width;
        if (sh) *sh = rwa.height;
    } else {
        if (sw) *sw = DisplayWidth(dpy, screen);
        if (sh) *sh = DisplayHeight(dpy, screen);
    }
}

static int get_dock_reserved_bottom(void) {
    char path[256];
    punta_runtime_path(path, sizeof(path), "dock_reserve");
    FILE *fp = fopen(path, "r");
    int res = 74;
    if (fp) {
        int val = 0;
        if (fscanf(fp, "%d", &val) == 1 && val >= 0 && val <= 200) res = val;
        fclose(fp);
    }
    return res;
}

static bool is_dock_bar_window(Window w, const XWindowAttributes *wa) {
    bool is_dock_cls = false;
    XClassHint ch;
    if (XGetClassHint(dpy, w, &ch)) {
        if ((ch.res_name && (strcmp(ch.res_name, "Dock") == 0 || strstr(ch.res_name, "PuntaDock"))) ||
            (ch.res_class && (strcmp(ch.res_class, "Dock") == 0 || strstr(ch.res_class, "PuntaDock")))) {
            is_dock_cls = true;
        }
        if (ch.res_name) XFree(ch.res_name);
        if (ch.res_class) XFree(ch.res_class);
    }
    if (!is_dock_cls) return false;
    char *wname = NULL;
    bool match = false;
    if (XFetchName(dpy, w, &wname) && wname) {
        if (strcmp(wname, "PuntaDockBar") == 0) match = true;
        XFree(wname);
    }
    if (!match && net_wm_name != None) {
        Atom at; int af; unsigned long ni, ba; unsigned char *prop = NULL;
        if (XGetWindowProperty(dpy, w, net_wm_name, 0, 64, False, AnyPropertyType,
                               &at, &af, &ni, &ba, &prop) == Success && prop) {
            if (strcmp((char *)prop, "PuntaDockBar") == 0) match = true;
            XFree(prop);
        }
    }
    if (!match && dock_win == None && wa &&
        wa->width >= 260 && wa->height >= 40 && wa->height <= 115) {
        match = true;
    }
    return match;
}

void client_manage(Window w) {
    XWindowAttributes wa;
    if (!XGetWindowAttributes(dpy, w, &wa) || wa.override_redirect) {
        return;
    }

    if (client_from_window(w)) return;

    int sw = 0, sh = 0;
    get_live_screen_size(&sw, &sh);

    /* 0. Üst Bar Koruması: Yalnızca PuntaMenuServer üst barına izin ver,
     *    diğer GNUstep uygulamalarının kendi yerel üst menülerini haritalama! */
    if (wa.y <= 5 && wa.height >= 18 && wa.height <= 32 && wa.width >= sw - 50) {
        XClassHint ch;
        bool is_menu_server = false;
        if (XGetClassHint(dpy, w, &ch)) {
            if ((ch.res_name && (strcmp(ch.res_name, "MenuServer") == 0 || strstr(ch.res_name, "PuntaMenuServer"))) ||
                (ch.res_class && (strcmp(ch.res_class, "MenuServer") == 0 || strstr(ch.res_class, "PuntaMenuServer")))) {
                is_menu_server = true;
            }
            if (ch.res_name) XFree(ch.res_name);
            if (ch.res_class) XFree(ch.res_class);
        }
        if (is_menu_server) {
            menu_server_win = w;
            XMapRaised(dpy, w);
        }
        return;
    }

    /* 1. GWorkspace Desktop Backdrop ve Tam Ekran Pencereler -> En alta gönder */
    if (wa.width >= sw - 10 && wa.height >= sh - 40) {
        desktop_win = w;
        XMoveResizeWindow(dpy, w, 0, 0, sw, sh);
        XMapWindow(dpy, w);
        XLowerWindow(dpy, w);
        return;
    }

    /* 1b. GWorkspace'in sağ kenardaki eski dock şeridini gizle (bizim PuntaDock'umuz var) */
    if (wa.x >= sw - 90 && wa.width <= 90 && wa.height >= 100) {
        XClassHint ch;
        bool is_gw_dock = false;
        if (XGetClassHint(dpy, w, &ch)) {
            if ((ch.res_name && strstr(ch.res_name, "GWorkspace")) ||
                (ch.res_class && strstr(ch.res_class, "GWorkspace"))) {
                is_gw_dock = true;
            }
            if (ch.res_name) XFree(ch.res_name);
            if (ch.res_class) XFree(ch.res_class);
        }
        if (is_gw_dock) {
            return;
        }
    }

    /* 2. _NET_WM_WINDOW_TYPE kontrolü — masaüstü/dock pencereleri çerçeveleme */
    bool detected_dialog = false;
    Atom net_wm_window_type     = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE", False);
    Atom type_desktop           = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DESKTOP", False);
    Atom type_dock              = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DOCK", False);
    Atom type_dialog            = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DIALOG", False);
    Atom type_splash            = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_SPLASH", False);
    Atom type_notification      = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_NOTIFICATION", False);
    Atom type_menu              = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_MENU", False);
    Atom type_popup_menu        = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_POPUP_MENU", False);
    Atom type_dropdown_menu     = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_DROPDOWN_MENU", False);
    Atom type_tooltip           = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_TOOLTIP", False);
    Atom type_toolbar           = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_TOOLBAR", False);

    Atom actual_type;
    int actual_format;
    unsigned long nitems, bytes_after;
    unsigned char *prop = NULL;

    if (XGetWindowProperty(dpy, w, net_wm_window_type, 0, 1, False, XA_ATOM,
                           &actual_type, &actual_format, &nitems,
                           &bytes_after, &prop) == Success && prop) {
        Atom win_type = *(Atom *)prop;
        XFree(prop);
        if (win_type == type_dialog) {
            detected_dialog = true;
        }
        if (win_type == type_desktop) {
            desktop_win = w;
            XMoveResizeWindow(dpy, w, 0, 0, sw, sh);
            XMapWindow(dpy, w);
            XLowerWindow(dpy, w);
            return;
        }
        if (win_type == type_dock) {
            if (is_dock_bar_window(w, &wa)) dock_win = w;
            XMapWindow(dpy, w);
            return;
        }
        if (win_type == type_splash  || win_type == type_notification ||
            win_type == type_menu    || win_type == type_popup_menu ||
            win_type == type_dropdown_menu || win_type == type_tooltip ||
            win_type == type_toolbar) {
            if (is_dock_bar_window(w, &wa)) dock_win = w;
            XMapRaised(dpy, w);
            return;
        }
    }

    /* 3. GNUstep resmi pencere özellikleri (_GNUSTEP_WM_ATTR) */
    Atom gnustep_attr = XInternAtom(dpy, "_GNUSTEP_WM_ATTR", False);
    if (gnustep_attr != None) {
        if (XGetWindowProperty(dpy, w, gnustep_attr, 0, 9, False, AnyPropertyType,
                               &actual_type, &actual_format, &nitems,
                               &bytes_after, &prop) == Success && prop) {
            if (actual_type != None && actual_format == 32 && nitems >= 2) {
                unsigned long *gs = (unsigned long *)prop;
                unsigned long style = gs[1]; /* window_style */
                long gs_level = (nitems >= 3) ? (long)gs[2] : 0;
                XFree(prop);
                prop = NULL;
                if (gs_level >= 3) {
                    detected_dialog = true; /* NSFloatingWindowLevel / modal panel */
                }
                /* NSDesktopWindowLevel (-1000) -> tüm çoklu ekranı kapla ve en alta gönder */
                if (gs_level <= -1000) {
                    desktop_win = w;
                    XMoveResizeWindow(dpy, w, 0, 0, sw, sh);
                    XMapWindow(dpy, w);
                    XLowerWindow(dpy, w);
                    return;
                }
                /* Eski NeXTSTEP 64x64 AppIcon (64) ve MiniWindow (128) kutucuklarını asla gösterme! */
                if ((style & 64) || (style & 128) ||
                    ((style & 1) == 0 && wa.width <= 68 && wa.height <= 68)) {
                    return;
                }
                /* NSTitledWindowMask = 1. Eğer başlık maskesi yoksa (panel/dock/popup) çerçeveleme */
                if ((style & 1) == 0) {
                    if (net_frame_extents != None) {
                        unsigned long zero_ext[4] = {0, 0, 0, 0};
                        XChangeProperty(dpy, w, net_frame_extents, XA_CARDINAL, 32,
                                        PropModeReplace, (unsigned char *)zero_ext, 4);
                    }
                    /* GNUstep styleoffsets() çerçevesiz (style=0) test penceresini ekran dışında aç */
                    if ((wa.x == 0 || wa.x == 100) && (wa.y == 0 || wa.y == 100) &&
                        wa.width >= 60 && wa.width <= 120 && wa.height >= 60 && wa.height <= 120) {
                        XMoveWindow(dpy, w, -2000, -2000);
                        XMapWindow(dpy, w);
                    } else {
                        if (is_dock_bar_window(w, &wa)) {
                            dock_win = w;
                        }
                        XMapRaised(dpy, w);
                    }
                    return;
                }
            } else {
                XFree(prop);
            }
        }
    }

    /* 4. Standart Motif dekorasyon kontrolü (_MOTIF_WM_HINTS) */
    bool detected_csd = false;
    Atom motif_hints = XInternAtom(dpy, "_MOTIF_WM_HINTS", False);
    if (motif_hints != None) {
        if (XGetWindowProperty(dpy, w, motif_hints, 0, 5, False, AnyPropertyType,
                               &actual_type, &actual_format, &nitems,
                               &bytes_after, &prop) == Success && prop) {
            if (actual_type != None && actual_format == 32 && nitems >= 3) {
                unsigned long *m = (unsigned long *)prop;
                if ((m[0] & 2) && m[2] == 0) {
                    XFree(prop);
                    prop = NULL;
                    /* GNUstep borderless popovers/splash stay unmanaged; Electron/GTK/Qt CSD
                     * app windows are managed framelessly so move/resize/minimize/maximize work! */
                    XClassHint ch;
                    memset(&ch, 0, sizeof(ch));
                    bool is_gnustep = false;
                    if (XGetClassHint(dpy, w, &ch)) {
                        if (ch.res_class && strcmp(ch.res_class, "GNUstep") == 0) is_gnustep = true;
                        if (ch.res_name) XFree(ch.res_name);
                        if (ch.res_class) XFree(ch.res_class);
                    }
                    if (is_gnustep || wa.width < 200 || wa.height < 120) {
                        XMapWindow(dpy, w);
                        return;
                    }
                    detected_csd = true;
                    prop = NULL;
                }
            }
            if (prop) XFree(prop);
        }
    }

    /* GNUstep styleoffsets() başlık ölçüm test penceresini (60..120px, başlıksız) ekranda gösterme */
    if (wa.width >= 60 && wa.width <= 120 && wa.height >= 60 && wa.height <= 120 &&
        (wa.x == 0 || wa.x == 100) && (wa.y == 0 || wa.y == 100)) {
        char *tn = NULL;
        bool has_title = (XFetchName(dpy, w, &tn) && tn && tn[0] != '\0' && strcmp(tn, "Untitled") != 0);
        if (tn) XFree(tn);
        if (!has_title) {
            if (net_frame_extents != None) {
                unsigned long ext[4] = {BORDER_WIDTH, BORDER_WIDTH, TITLEBAR_HEIGHT, BORDER_WIDTH};
                XChangeProperty(dpy, w, net_frame_extents, XA_CARDINAL, 32,
                                PropModeReplace, (unsigned char *)ext, 4);
            }
            XMoveWindow(dpy, w, -2000, -2000);
            XMapWindow(dpy, w);
            return;
        }
    }

    Client *c = calloc(1, sizeof(Client));
    if (!c) return;
    c->win = w;
    if (wa.x < -200 || wa.y < -200) {
        c->x = wa.x;
        c->y = wa.y;
    } else {
        c->x = wa.x > 0 ? wa.x : 60;
        c->y = wa.y > TITLEBAR_HEIGHT ? wa.y : 70;
    }
    c->w = wa.width > 20 ? wa.width : 450;
    c->h = wa.height > 20 ? wa.height : 300;
    c->is_shaded = false;
    c->is_maximized = false;
    c->is_active = false;
    c->is_dialog = detected_dialog;
    c->is_csd = detected_csd;
    c->pid = get_client_pid(c->win);
    get_client_app_class(c->win, c->wm_class, sizeof(c->wm_class));

    update_client_name(c);

    /* GNUstep XGServerWindow'un styleoffsets() test pencerelerini (0/100, 0/100, 60..120px Untitled)
     * ekranda göstermeden ekran dışında çerçevele (reparent + _NET_FRAME_EXTENTS çalışır). */
    if ((wa.x == 0 || wa.x == 100) && (wa.y == 0 || wa.y == 100) &&
        wa.width >= 60 && wa.width <= 120 && wa.height >= 60 && wa.height <= 120 &&
        strcmp(c->name, "Untitled") == 0) {
        c->x = -2000;
        c->y = -2000;
    }

    /* Çerçeve Penceresi Oluştur (CSD uygulamalar için 0 kenarlık / 0 başlık çubuğu) */
    int bw = c->is_csd ? 0 : BORDER_WIDTH;
    int th = c->is_csd ? 0 : TITLEBAR_HEIGHT;
    int fw = c->w + 2 * bw;
    int fh = c->h + th + bw;

    XSetWindowAttributes fwa;
    fwa.background_pixel = WhitePixel(dpy, screen);
    fwa.cursor = XCreateFontCursor(dpy, XC_left_ptr);
    fwa.event_mask = SubstructureRedirectMask | SubstructureNotifyMask |
                     ButtonPressMask | ButtonReleaseMask | PointerMotionMask |
                     ExposureMask | EnterWindowMask;

    c->frame = XCreateWindow(dpy, root, c->x, c->y, fw, fh, 0,
                             DefaultDepth(dpy, screen), InputOutput,
                             DefaultVisual(dpy, screen),
                             CWBackPixel | CWEventMask | CWCursor, &fwa);
    XFreeCursor(dpy, fwa.cursor);

    /* İstemci penceresinin kendi sınırını sıfırla */
    XSetWindowBorderWidth(dpy, c->win, 0);

    /* Olayları dinle */
    XSelectInput(dpy, c->win, PropertyChangeMask | StructureNotifyMask | FocusChangeMask);

    /* İstemci penceresini çerçeve içine al (Reparenting) */
    XReparentWindow(dpy, c->win, c->frame, bw, th);

    /* EWMH _NET_FRAME_EXTENTS bildir — GNUstep styleoffsets() beklemelerini ve probe pencerelerini önler */
    if (net_frame_extents != None) {
        unsigned long extents[4] = {
            (unsigned long)bw,
            (unsigned long)bw,
            (unsigned long)th,
            (unsigned long)bw
        };
        XChangeProperty(dpy, c->win, net_frame_extents, XA_CARDINAL, 32,
                        PropModeReplace, (unsigned char *)extents, 4);
    }

    c->desktop = current_desktop;
    if (net_wm_desktop != None) {
        unsigned long dsk = (unsigned long)c->desktop;
        XChangeProperty(dpy, c->win, net_wm_desktop, XA_CARDINAL, 32,
                        PropModeReplace, (unsigned char *)&dsk, 1);
    }
    c->transient_for = None;
    XGetTransientForHint(dpy, c->win, &c->transient_for);
    if (c->transient_for != None) {
        Client *parent = client_from_window(c->transient_for);
        if (parent) {
            int pmx = 0, pmy = 0, pmw = 0, pmh = 0;
            bool p_prim = true;
            get_monitor_for_point(parent->x + parent->w / 2, parent->y + parent->h / 2,
                                  &pmx, &pmy, &pmw, &pmh, &p_prim);
            int tx = parent->x + (parent->w - c->w) / 2;
            int ty = parent->y + TITLEBAR_HEIGHT + 20;
            if (tx < pmx + 8) tx = pmx + 8;
            if (tx + fw > pmx + pmw - 8) tx = pmx + pmw - fw - 8;
            if (ty < pmy + (p_prim ? 28 : 8)) ty = pmy + (p_prim ? 28 : 8);
            if (ty + fh > pmy + pmh - 8) ty = pmy + pmh - fh - 8;
            c->x = tx;
            c->y = ty;
            XMoveWindow(dpy, c->frame, c->x, c->y);
        }
    }

    /* İstemci penceresini çerçeve içine tam oturt */
    XResizeWindow(dpy, c->win, c->w, c->h);

    /* Sağ-alt köşe boyutlandırma tutamacı (CSD pencereler kendi kenarlarını yönetir) */
    if (!c->is_csd) {
        XSetWindowAttributes rwa;
        rwa.event_mask = ButtonPressMask;
        rwa.cursor = XCreateFontCursor(dpy, XC_bottom_right_corner);
        c->resize_win = XCreateWindow(dpy, c->frame,
                                      fw - GROW_BOX_SIZE, fh - GROW_BOX_SIZE,
                                      GROW_BOX_SIZE, GROW_BOX_SIZE, 0,
                                      CopyFromParent, InputOnly,
                                      CopyFromParent,
                                      CWEventMask | CWCursor, &rwa);
        XFreeCursor(dpy, rwa.cursor);
    } else {
        c->resize_win = None;
    }

    /* İstemciyi listeye ekle */
    c->next = clients;
    clients = c;
    update_ewmh_client_list();

    /* Pencereleri görünür yap */
    XMapWindow(dpy, c->frame);
    XMapWindow(dpy, c->win);
    if (c->resize_win != None) XMapRaised(dpy, c->resize_win);

    /* ICCCM Sentetik ConfigureNotify gönder — içerik çizimi tetiklenir */
    send_configure_notify(c);

    client_focus(c);
}

static void send_take_focus(Window w) {
    if (w == None || wm_protocols == None || wm_take_focus == None) return;

    Atom *protocols = NULL;
    int count = 0;
    bool supports_take_focus = false;

    if (XGetWMProtocols(dpy, w, &protocols, &count) && protocols) {
        for (int i = 0; i < count; i++) {
            if (protocols[i] == wm_take_focus) {
                supports_take_focus = true;
                break;
            }
        }
        XFree(protocols);
    }

    if (supports_take_focus) {
        XEvent ev;
        memset(&ev, 0, sizeof(ev));
        ev.type = ClientMessage;
        ev.xclient.window = w;
        ev.xclient.message_type = wm_protocols;
        ev.xclient.format = 32;
        ev.xclient.data.l[0] = wm_take_focus;
        ev.xclient.data.l[1] = CurrentTime;
        XSendEvent(dpy, w, False, NoEventMask, &ev);
    }
}

void client_unmanage(Client *c, bool window_alive) {
    if (!c) return;
    bool was_fs = c->is_fullscreen;
    c->is_fullscreen = false;
    if (was_fs) update_fullscreen_state_file();

    bool was_focused = (focused_client == c);
    char closed_cls[128] = {0};
    snprintf(closed_cls, sizeof(closed_cls), "%s", c->wm_class);
    if (closed_cls[0] == '\0' && window_alive) {
        get_client_app_class(c->win, closed_cls, sizeof(closed_cls));
    }
    Window closed_transient = c->transient_for;
    pid_t closed_pid = c->pid;
    bool closed_is_dialog = c->is_dialog;

    /* Listeden çıkar */
    if (clients == c) {
        clients = c->next;
    } else {
        Client *prev = clients;
        while (prev && prev->next != c) {
            prev = prev->next;
        }
        if (prev) prev->next = c->next;
    }

    if (focused_client == c) {
        focused_client = NULL;
        Window none_win = None;
        XChangeProperty(dpy, root, net_active_window, XA_WINDOW, 32,
                        PropModeReplace, (unsigned char *)&none_win, 1);
    }
    update_ewmh_client_list();

    /* Çerçeveyi yok etmeden önce canlı istemciyi root'a geri reparent et (X11 alt pencereyi öldürmesin) */
    if (window_alive) {
        int bw = c->is_csd ? 0 : BORDER_WIDTH;
        int th = c->is_csd ? 0 : TITLEBAR_HEIGHT;
        XGrabServer(dpy);
        XSelectInput(dpy, c->win, NoEventMask);
        XRemoveFromSaveSet(dpy, c->win);
        XReparentWindow(dpy, c->win, root, c->x + bw, c->y + th);
        XUngrabServer(dpy);
        XSync(dpy, False);
    }

    XDestroyWindow(dpy, c->frame);

    if (c->name) free(c->name);
    free(c);

    if (was_focused) {
        Client *next_focus = NULL;

        /* 1. Transient (modal/diyalog) pencere kapandıysa ebeveynine odaklan */
        if (closed_transient != None) {
            Client *parent = client_from_window(closed_transient);
            if (parent && !parent->is_minimized && parent->desktop == current_desktop) {
                next_focus = parent;
            }
        }

        /* 2. Aynı uygulamanın başka bir görünür penceresi varsa en son odaklanana geç */
        if (!next_focus && closed_cls[0] != '\0') {
            for (Client *curr = clients; curr != NULL; curr = curr->next) {
                if (curr->is_minimized || curr->desktop != current_desktop) continue;
                if (curr->wm_class[0] != '\0' && strcmp(curr->wm_class, closed_cls) == 0) {
                    if (!next_focus || curr->focus_seq >= next_focus->focus_seq) {
                        next_focus = curr;
                    }
                }
            }
        }

        /* 3. Kimlik doğrulama / geçici diyalog veya süreci sonlanan bir uygulama kapandıysa
         *    odağı önceki en son aktif pencereye geri ver */
        if (!next_focus) {
            bool is_ephemeral = closed_is_dialog || closed_transient != None ||
                                strcmp(closed_cls, "punta-askpass") == 0 ||
                                strcmp(closed_cls, "PuntaAuth") == 0;
            bool proc_exited = (closed_pid > 0 && kill(closed_pid, 0) != 0 && errno == ESRCH);
            if (is_ephemeral || proc_exited) {
                for (Client *curr = clients; curr != NULL; curr = curr->next) {
                    if (curr->is_minimized || curr->desktop != current_desktop) continue;
                    if (!next_focus || curr->focus_seq >= next_focus->focus_seq) {
                        next_focus = curr;
                    }
                }
            }
        }

        if (next_focus) {
            client_focus(next_focus);
        } else {
            /* macOS davranışı: çalışan uygulamanın son penceresi kapanınca odak
             * kullanıcı başka pencereye/masaüstüne tıklayana kadar üst barda kalır */
            XSetInputFocus(dpy, root, RevertToParent, CurrentTime);
        }
    }
}

void client_focus(Client *c) {
    if (c && c->is_minimized) {
        c->is_minimized = false;
        XMapWindow(dpy, c->frame);
        XMapWindow(dpy, c->win);
        if (c->resize_win != None && !c->is_shaded) XMapRaised(dpy, c->resize_win);
    }
    if (c) set_wm_state(c->win, NormalState);
    if (c) c->focus_seq = ++global_focus_seq;
    Client *old = focused_client;
    focused_client = c;

    for (Client *curr = clients; curr != NULL; curr = curr->next) {
        bool active = (curr == c);
        if (active) {
            XUngrabButton(dpy, Button1, AnyModifier, curr->frame);
        } else {
            /* Pasif pencerenin gövdesine tıklanınca öne getirip tıklamayı içeri aktar */
            XGrabButton(dpy, Button1, AnyModifier, curr->frame, True,
                        ButtonPressMask, GrabModeSync, GrabModeAsync, None, None);
        }
        if (curr->is_active != active) {
            curr->is_active = active;
            render_frame(curr);
        }
    }

    if (c) {
        XRaiseWindow(dpy, c->frame);
        /* Modal / transient çocuk pencereleri daima ebeveyninin üstünde tut */
        for (Client *ch = clients; ch != NULL; ch = ch->next) {
            if (ch != c && ch->transient_for == c->win && ch->desktop == current_desktop && !ch->is_minimized) {
                XRaiseWindow(dpy, ch->frame);
            }
        }
        if (desktop_win != None) XLowerWindow(dpy, desktop_win);
        bool hide_prim_bars = false;
        if (c->is_fullscreen) {
            int fmx = 0, fmy = 0, fmw = 0, fmh = 0;
            bool fis_prim = true;
            get_monitor_for_point(c->x + c->w / 2, c->y + c->h / 2, &fmx, &fmy, &fmw, &fmh, &fis_prim);
            hide_prim_bars = fis_prim;
        }
        if (!hide_prim_bars) {
            if (dock_win != None) XRaiseWindow(dpy, dock_win);
            if (menu_server_win != None) XRaiseWindow(dpy, menu_server_win);
        }
        XSetInputFocus(dpy, c->win, RevertToPointerRoot, CurrentTime);
        send_take_focus(c->win);

        /* EWMH _NET_ACTIVE_WINDOW güncelle */
        if (net_active_window) {
            XChangeProperty(dpy, root, net_active_window, XA_WINDOW, 32,
                            PropModeReplace, (unsigned char *)&c->win, 1);
        }
    } else if (old) {
        render_frame(old);
    }
}

void client_move(Client *c, int x, int y) {
    if (!c) return;
    int mx = 0, my = 0, mw = 0, mh = 0;
    bool is_prim = true;
    get_monitor_for_point(x + c->w / 2, y + 12, &mx, &my, &mw, &mh, &is_prim);
    int min_y = is_prim ? (my + 24) : my;
    if (y < min_y) y = min_y; /* Yalnızca birincil ekranda üst menü çubuğunun altına kaçmasını engelle */
    c->x = x;
    c->y = y;
    XMoveWindow(dpy, c->frame, x, y);
    send_configure_notify(c);
}

void client_resize(Client *c, int w, int h) {
    if (!c || c->is_shaded) return;
    XSizeHints sh;
    long supplied = 0;
    int min_w = 150, min_h = 80;
    if (XGetWMNormalHints(dpy, c->win, &sh, &supplied)) {
        if (supplied & PMinSize) {
            if (sh.min_width > min_w) min_w = sh.min_width;
            if (sh.min_height > min_h) min_h = sh.min_height;
        }
        if (supplied & PMaxSize) {
            if (sh.max_width >= min_w && w > sh.max_width) w = sh.max_width;
            if (sh.max_height >= min_h && h > sh.max_height) h = sh.max_height;
        }
    }
    if (w < min_w) w = min_w;
    if (h < min_h) h = min_h;

    c->w = w;
    c->h = h;

    int bw = c->is_csd ? 0 : BORDER_WIDTH;
    int th = c->is_csd ? 0 : TITLEBAR_HEIGHT;
    int fw = c->w + 2 * bw;
    int fh = c->h + th + bw;

    XResizeWindow(dpy, c->frame, fw, fh);
    XResizeWindow(dpy, c->win, c->w, c->h);
    if (c->resize_win != None) {
        XMoveWindow(dpy, c->resize_win, fw - GROW_BOX_SIZE, fh - GROW_BOX_SIZE);
        XRaiseWindow(dpy, c->resize_win);
    }
    send_configure_notify(c);
    render_frame(c);
}

void client_close(Client *c) {
    if (!c) return;

    /* ICCCM WM_DELETE_WINDOW protokolü ile nazikçe kapat */
    Atom *protocols = NULL;
    int count = 0;
    bool supports_delete = false;

    if (XGetWMProtocols(dpy, c->win, &protocols, &count) && protocols) {
        for (int i = 0; i < count; i++) {
            if (protocols[i] == wm_delete_window) {
                supports_delete = true;
                break;
            }
        }
        XFree(protocols);
    }

    if (supports_delete) {
        XEvent ev;
        memset(&ev, 0, sizeof(ev));
        ev.type = ClientMessage;
        ev.xclient.window = c->win;
        ev.xclient.message_type = wm_protocols;
        ev.xclient.format = 32;
        ev.xclient.data.l[0] = wm_delete_window;
        ev.xclient.data.l[1] = CurrentTime;
        XSendEvent(dpy, c->win, False, NoEventMask, &ev);
    } else {
        XKillClient(dpy, c->win);
    }
    XFlush(dpy);
}

void client_iconify(Client *c) {
    if (!c) return;
    c->is_minimized = true;
    set_wm_state(c->win, IconicState);
    XUnmapWindow(dpy, c->frame);
    if (focused_client == c) {
        Client *next = NULL;
        for (Client *curr = clients; curr != NULL; curr = curr->next) {
            if (!curr->is_minimized && curr != c && curr->desktop == current_desktop) {
                next = curr;
                break;
            }
        }
        if (next) {
            client_focus(next);
        } else {
            client_focus(NULL);
            Window none_win = None;
            if (net_active_window) {
                XChangeProperty(dpy, root, net_active_window, XA_WINDOW, 32,
                                PropModeReplace, (unsigned char *)&none_win, 1);
            }
            XSetInputFocus(dpy, root, RevertToPointerRoot, CurrentTime);
        }
    }
}

void client_toggle_shade(Client *c) {
    if (!c || c->is_csd) return;
    c->is_shaded = !c->is_shaded;

    int fw = c->w + 2 * BORDER_WIDTH;
    int fh = c->is_shaded ? TITLEBAR_HEIGHT : (c->h + TITLEBAR_HEIGHT + BORDER_WIDTH);

    if (c->is_shaded) {
        XUnmapWindow(dpy, c->win);
        if (c->resize_win != None) XUnmapWindow(dpy, c->resize_win);
    } else {
        XMapWindow(dpy, c->win);
        if (c->resize_win != None) XMapRaised(dpy, c->resize_win);
    }

    XResizeWindow(dpy, c->frame, fw, fh);
    render_frame(c);
}

void client_toggle_maximize(Client *c) {
    if (!c || c->is_shaded) return;

    int mx = 0, my = 0, mw = 0, mh = 0;
    bool is_prim = true;
    get_monitor_for_point(c->x + c->w / 2, c->y + c->h / 2, &mx, &my, &mw, &mh, &is_prim);
    int topbar_h = is_prim ? 24 : 0;
    int dock_h = is_prim ? get_dock_reserved_bottom() : 0;

    int bw = c->is_csd ? 0 : BORDER_WIDTH;
    int th = c->is_csd ? 0 : TITLEBAR_HEIGHT;
    if (!c->is_maximized) {
        c->save_x = c->x;
        c->save_y = c->y;
        c->save_w = c->w;
        c->save_h = c->h;

        int new_w = mw - 2 * bw;
        int new_h = mh - topbar_h - th - bw - dock_h;
        if (new_h < 120) new_h = 120;

        client_move(c, mx, my + topbar_h);
        client_resize(c, new_w, new_h);
        c->is_maximized = true;
        if (net_wm_state != None) {
            Atom st[2] = { net_wm_state_max_vert, net_wm_state_max_horz };
            XChangeProperty(dpy, c->win, net_wm_state, XA_ATOM, 32,
                            PropModeReplace, (unsigned char *)st, 2);
        }
    } else {
        client_move(c, c->save_x, c->save_y);
        client_resize(c, c->save_w, c->save_h);
        c->is_maximized = false;
        if (net_wm_state != None) {
            XDeleteProperty(dpy, c->win, net_wm_state);
        }
    }
}

static void update_fullscreen_state_file(void) {
    bool any_fs = false;
    for (Client *it = clients; it; it = it->next) {
        if (!it->is_fullscreen) continue;
        int mx = 0, my = 0, mw = 0, mh = 0;
        bool is_prim = true;
        get_monitor_for_point(it->x + it->w / 2, it->y + it->h / 2, &mx, &my, &mw, &mh, &is_prim);
        if (is_prim) { any_fs = true; break; }
    }
    if (any_fs) {
        if (menu_server_win != None) XUnmapWindow(dpy, menu_server_win);
        if (dock_win != None) XUnmapWindow(dpy, dock_win);
    } else {
        if (dock_win != None) XMapRaised(dpy, dock_win);
        if (menu_server_win != None) XMapRaised(dpy, menu_server_win);
    }
    const char *rt = getenv("XDG_RUNTIME_DIR");
    char dir[256], path[320];
    if (rt && rt[0]) {
        snprintf(dir, sizeof(dir), "%s/punta", rt);
    } else {
        snprintf(dir, sizeof(dir), "/tmp/punta-rt-%d", (int)getuid());
    }
    snprintf(path, sizeof(path), "%s/fullscreen_active", dir);
    if (any_fs) {
        mkdir(dir, 0700);
        FILE *f = fopen(path, "w");
        if (f) { fputs("1\n", f); fclose(f); }
    } else {
        unlink(path);
    }
}

void client_set_fullscreen(Client *c, bool fs) {
    if (!c || c->is_fullscreen == fs) return;
    int mx = 0, my = 0, mw = 0, mh = 0;
    bool is_prim = true;
    get_monitor_for_point(c->x + c->w / 2, c->y + c->h / 2, &mx, &my, &mw, &mh, &is_prim);

    if (fs) {
        c->fs_x = c->x;
        c->fs_y = c->y;
        c->fs_w = c->w;
        c->fs_h = c->h;
        c->is_fullscreen = true;
        c->is_shaded = false;
        c->x = mx;
        c->y = my;
        c->w = mw;
        c->h = mh;
        XMoveResizeWindow(dpy, c->frame, mx, my, mw, mh);
        XMoveResizeWindow(dpy, c->win, 0, 0, mw, mh);
        if (c->resize_win != None) XUnmapWindow(dpy, c->resize_win);
        XRaiseWindow(dpy, c->frame);
        XChangeProperty(dpy, c->win, net_wm_state, XA_ATOM, 32,
                        PropModeReplace, (unsigned char *)&net_wm_state_fullscreen, 1);
    } else {
        c->is_fullscreen = false;
        c->x = c->fs_x;
        c->y = c->fs_y;
        c->w = c->fs_w > 150 ? c->fs_w : 640;
        c->h = c->fs_h > 80  ? c->fs_h : 480;
        int bw = c->is_csd ? 0 : BORDER_WIDTH;
        int th = c->is_csd ? 0 : TITLEBAR_HEIGHT;
        int fw = c->w + 2 * bw;
        int fh = c->h + th + bw;
        XMoveResizeWindow(dpy, c->frame, c->x, c->y, fw, fh);
        XMoveResizeWindow(dpy, c->win, bw, th, c->w, c->h);
        if (c->resize_win != None) {
            XMoveWindow(dpy, c->resize_win, fw - GROW_BOX_SIZE, fh - GROW_BOX_SIZE);
            XMapRaised(dpy, c->resize_win);
        }
        XDeleteProperty(dpy, c->win, net_wm_state);
        render_frame(c);
        if (dock_win != None) XRaiseWindow(dpy, dock_win);
        if (menu_server_win != None) XRaiseWindow(dpy, menu_server_win);
    }
    update_fullscreen_state_file();
    send_configure_notify(c);
}

void switch_desktop(int target) {
    if (target < 0 || target >= NUM_DESKTOPS || target == current_desktop) return;
    current_desktop = target;
    unsigned long curdesk = (unsigned long)current_desktop;
    XChangeProperty(dpy, root, net_current_desktop, XA_CARDINAL, 32,
                    PropModeReplace, (unsigned char *)&curdesk, 1);

    Client *to_focus = NULL;
    for (Client *c = clients; c != NULL; c = c->next) {
        if (c->desktop == current_desktop) {
            if (!c->is_minimized) {
                XMapWindow(dpy, c->frame);
                if (!c->is_shaded) {
                    XMapWindow(dpy, c->win);
                    if (c->resize_win != None) XMapRaised(dpy, c->resize_win);
                }
                if (!to_focus) to_focus = c;
            }
        } else {
            XUnmapWindow(dpy, c->frame);
        }
    }
    if (to_focus) {
        client_focus(to_focus);
    } else {
        client_focus(NULL);
        Window none_win = None;
        if (net_active_window) {
            XChangeProperty(dpy, root, net_active_window, XA_WINDOW, 32,
                            PropModeReplace, (unsigned char *)&none_win, 1);
        }
        XSetInputFocus(dpy, root, RevertToPointerRoot, CurrentTime);
    }
}
