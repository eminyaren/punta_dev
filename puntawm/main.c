#include "puntawm.h"
#include <X11/cursorfont.h>
#include <X11/XF86keysym.h>
#include <signal.h>
#include <sys/select.h>

Display *dpy = NULL;
Window root = None;
Window gnustep_menubar = None;
Window menu_server_win = None;
Window desktop_win = None;
Window dock_win = None;
int screen = 0;

Atom wm_protocols = None;
Atom wm_delete_window = None;
Atom wm_take_focus = None;
Atom net_supported = None;
Atom net_active_window = None;
Atom net_wm_name = None;
Atom net_frame_extents = None;
Atom net_wm_state = None;
Atom net_wm_state_fullscreen = None;
Atom net_wm_state_max_vert = None;
Atom net_wm_state_max_horz = None;
Atom net_wm_state_hidden = None;
Atom net_wm_state_modal = None;
Atom net_wm_moveresize = None;
Atom net_number_of_desktops = None;
Atom net_current_desktop = None;
Atom net_wm_desktop = None;
Atom utf8_string = None;
int current_desktop = 0;
int randr_event_base = -1;

volatile sig_atomic_t running = 1;

static int x_error_handler(Display *d, XErrorEvent *ee) {
    /* X11 istemcileri aniden kapandığında WM'in çökmesini engelle */
    if (ee->error_code == BadWindow ||
        ee->error_code == BadDrawable ||
        ee->error_code == BadMatch) {
        return 0;
    }
    fprintf(stderr, "[puntawm] X11 Hatası yakalandı: kod=%d, request_code=%d\n",
            ee->error_code, ee->request_code);
    return 0;
}

static int x_init_error_handler(Display *d, XErrorEvent *ee) {
    fprintf(stderr, "[puntawm] HATA: Başka bir pencere yöneticisi zaten çalışıyor!\n");
    exit(1);
    return 0;
}

static void sig_handler(int sig) {
    (void)sig;
    running = 0;
}

void setup_atoms(void) {
    wm_protocols = XInternAtom(dpy, "WM_PROTOCOLS", False);
    wm_delete_window = XInternAtom(dpy, "WM_DELETE_WINDOW", False);
    wm_take_focus = XInternAtom(dpy, "WM_TAKE_FOCUS", False);
    net_supported = XInternAtom(dpy, "_NET_SUPPORTED", False);
    net_active_window = XInternAtom(dpy, "_NET_ACTIVE_WINDOW", False);
    net_wm_name = XInternAtom(dpy, "_NET_WM_NAME", False);
    net_frame_extents = XInternAtom(dpy, "_NET_FRAME_EXTENTS", False);
    net_wm_state = XInternAtom(dpy, "_NET_WM_STATE", False);
    net_wm_state_fullscreen = XInternAtom(dpy, "_NET_WM_STATE_FULLSCREEN", False);
    net_wm_state_max_vert = XInternAtom(dpy, "_NET_WM_STATE_MAXIMIZED_VERT", False);
    net_wm_state_max_horz = XInternAtom(dpy, "_NET_WM_STATE_MAXIMIZED_HORZ", False);
    net_wm_state_hidden = XInternAtom(dpy, "_NET_WM_STATE_HIDDEN", False);
    net_wm_state_modal = XInternAtom(dpy, "_NET_WM_STATE_MODAL", False);
    net_wm_moveresize = XInternAtom(dpy, "_NET_WM_MOVERESIZE", False);
    net_number_of_desktops = XInternAtom(dpy, "_NET_NUMBER_OF_DESKTOPS", False);
    net_current_desktop = XInternAtom(dpy, "_NET_CURRENT_DESKTOP", False);
    net_wm_desktop = XInternAtom(dpy, "_NET_WM_DESKTOP", False);
    utf8_string = XInternAtom(dpy, "UTF8_STRING", False);

    Atom net_client_list = XInternAtom(dpy, "_NET_CLIENT_LIST", False);
    Atom supported[] = {
        net_supported,
        net_active_window,
        net_wm_name,
        net_frame_extents,
        net_client_list,
        net_wm_state,
        net_wm_state_fullscreen,
        net_wm_state_max_vert,
        net_wm_state_max_horz,
        net_wm_state_hidden,
        net_wm_moveresize,
        net_number_of_desktops,
        net_current_desktop,
        net_wm_desktop,
        wm_delete_window
    };

    XChangeProperty(dpy, root, net_supported, XA_ATOM, 32,
                    PropModeReplace, (unsigned char *)supported,
                    sizeof(supported) / sizeof(Atom));

    unsigned long ndesk = NUM_DESKTOPS;
    unsigned long curdesk = 0;
    XChangeProperty(dpy, root, net_number_of_desktops, XA_CARDINAL, 32,
                    PropModeReplace, (unsigned char *)&ndesk, 1);
    XChangeProperty(dpy, root, net_current_desktop, XA_CARDINAL, 32,
                    PropModeReplace, (unsigned char *)&curdesk, 1);
}

static void scan_existing_windows(void) {
    unsigned int nwins;
    Window d1, d2, *wins = NULL;
    XWindowAttributes wa;

    if (XQueryTree(dpy, root, &d1, &d2, &wins, &nwins) && wins) {
        for (unsigned int i = 0; i < nwins; i++) {
            if (XGetWindowAttributes(dpy, wins[i], &wa) &&
                !wa.override_redirect &&
                wa.map_state == IsViewable) {
                client_manage(wins[i]);
            }
        }
        XFree(wins);
    }
}

int main(int argc, char **argv) {
    signal(SIGINT, sig_handler);
    signal(SIGTERM, sig_handler);

    dpy = XOpenDisplay(NULL);
    if (!dpy) {
        fprintf(stderr, "[puntawm] X Display bağlantısı açılamadı!\n");
        return 1;
    }

    screen = DefaultScreen(dpy);
    root = RootWindow(dpy, screen);

    /* Başka bir pencere yöneticisi var mı kontrol et */
    XSetErrorHandler(x_init_error_handler);
    XSelectInput(dpy, root, SubstructureRedirectMask | SubstructureNotifyMask |
                            StructureNotifyMask | ButtonPressMask);
    XSync(dpy, False);

    /* Normal hata yakalayıcıya dön */
    XSetErrorHandler(x_error_handler);

    /* Varsayılan ok fare imlecini hemen ayarla */
    Cursor default_cursor = XCreateFontCursor(dpy, XC_left_ptr);
    XDefineCursor(dpy, root, default_cursor);

    {
        int sw = 0, sh = 0;
        get_live_screen_size(&sw, &sh);
        handle_screen_resize(sw, sh);
    }
    setup_atoms();
    scan_existing_windows();

    /* Global kısayollar: Alt+Enter, Alt+Tab, Alt+Shift+Q ve GNUstep Alt+Q/H/N/W */
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_Return), Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_Tab), Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_F11), Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_q), Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_h), Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_n), Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_w), Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_q), Mod1Mask | ShiftMask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_l), ControlMask | Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_Left), ControlMask | Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_Right), ControlMask | Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    XGrabKey(dpy, XKeysymToKeycode(dpy, XK_Up), ControlMask | Mod1Mask, root,
             True, GrabModeAsync, GrabModeAsync);
    {
        KeySym desk_keys[] = { XK_1, XK_2, XK_3, XK_4 };
        for (int di = 0; di < NUM_DESKTOPS; di++) {
            KeyCode kc = XKeysymToKeycode(dpy, desk_keys[di]);
            if (kc) XGrabKey(dpy, kc, ControlMask | Mod1Mask, root, True, GrabModeAsync, GrabModeAsync);
        }
    }
    {
        KeyCode sp = XKeysymToKeycode(dpy, XK_space);
        unsigned int locks[] = { 0, Mod2Mask, LockMask, Mod2Mask | LockMask };
        for (int li = 0; li < 4; li++) {
            XGrabKey(dpy, sp, ControlMask | locks[li], root,
                     True, GrabModeAsync, GrabModeAsync);
        }
    }
    {
        KeySym extras[] = { XK_Print, XF86XK_AudioRaiseVolume, XF86XK_AudioLowerVolume, XF86XK_AudioMute };
        for (int ei = 0; ei < 4; ei++) {
            KeyCode kc = XKeysymToKeycode(dpy, extras[ei]);
            if (kc) XGrabKey(dpy, kc, AnyModifier, root, True, GrabModeAsync, GrabModeAsync);
        }
    }

    printf("============================================================\n");
    printf("  PuntaWM (Modernized System 7 Window Manager) Başlatıldı     \n");
    printf("  Vektörel Cairo Pinstripe Motoru Aktif                     \n");
    printf("============================================================\n");

    int randr_err_base = 0;
    if (XRRQueryExtension(dpy, &randr_event_base, &randr_err_base)) {
        XRRSelectInput(dpy, root,
                       RRScreenChangeNotifyMask | RRCrtcChangeNotifyMask | RROutputChangeNotifyMask);
    } else {
        randr_event_base = -1;
    }

    int last_sw = 0, last_sh = 0;
    get_live_screen_size(&last_sw, &last_sh);
    int xfd = ConnectionNumber(dpy);
    XEvent ev;
    while (running) {
        while (XPending(dpy) > 0) {
            XNextEvent(dpy, &ev);
            handle_event(&ev);
        }
        XFlush(dpy);
        if (XPending(dpy) > 0) continue;

        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(xfd, &fds);
        struct timeval tv = { 0, 300000 };
        int sel = select(xfd + 1, &fds, NULL, NULL, &tv);
        if (sel == 0) {
            int cur_w = 0, cur_h = 0;
            get_live_screen_size(&cur_w, &cur_h);
            if (cur_w > 0 && cur_h > 0 && (cur_w != last_sw || cur_h != last_sh)) {
                last_sw = cur_w;
                last_sh = cur_h;
                handle_screen_resize(cur_w, cur_h);
            }
        }
    }

    /* Kapanış temizliği */
    while (clients) {
        client_unmanage(clients, true);
    }

    XCloseDisplay(dpy);
    return 0;
}
