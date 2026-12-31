#ifndef PuntaWM_H
#define PuntaWM_H

#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/Xatom.h>
#include <X11/keysym.h>
#include <X11/cursorfont.h>
#include <X11/extensions/Xrandr.h>
#include <cairo.h>
#include <cairo-xlib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <signal.h>
#include <limits.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#define TITLEBAR_HEIGHT 26
#define BORDER_WIDTH 1
#define BUTTON_SIZE 14
#define BUTTON_MARGIN 6
#define GROW_BOX_SIZE 16

/* Renk Paleti (Modernize Edilmiş System 7) */
#define COLOR_ACTIVE_BG_R 0.94
#define COLOR_ACTIVE_BG_G 0.94
#define COLOR_ACTIVE_BG_B 0.96

#define COLOR_INACTIVE_BG_R 0.90
#define COLOR_INACTIVE_BG_G 0.90
#define COLOR_INACTIVE_BG_B 0.92

#define COLOR_PINSTRIPE_R 0.76
#define COLOR_PINSTRIPE_G 0.76
#define COLOR_PINSTRIPE_B 0.80

#define COLOR_TEXT_ACTIVE_R 0.10
#define COLOR_TEXT_ACTIVE_G 0.10
#define COLOR_TEXT_ACTIVE_B 0.12

#define COLOR_TEXT_INACTIVE_R 0.55
#define COLOR_TEXT_INACTIVE_G 0.55
#define COLOR_TEXT_INACTIVE_B 0.58

#define COLOR_BORDER_R 0.15
#define COLOR_BORDER_G 0.15
#define COLOR_BORDER_B 0.18

typedef struct Client Client;

struct Client {
    Window win;
    Window frame;
    Window resize_win;
    int x, y, w, h;
    int save_x, save_y, save_w, save_h;
    char *name;
    bool is_active;
    bool is_shaded;
    bool is_maximized;
    bool is_minimized;
    bool is_fullscreen;
    int fs_x, fs_y, fs_w, fs_h;
    int desktop;
    Window transient_for;
    pid_t pid;
    char wm_class[128];
    bool is_dialog;
    bool is_csd;
    unsigned long focus_seq;
    Client *next;
};

#define NUM_DESKTOPS 4

/* Global Bağlam */
extern Display *dpy;
extern Window root;
extern Window gnustep_menubar;
extern Window menu_server_win;
extern Window desktop_win;
extern Window dock_win;
extern int screen;
extern volatile sig_atomic_t running;
extern Client *clients;
extern Client *focused_client;
extern Atom wm_protocols;
extern Atom wm_delete_window;
extern Atom wm_take_focus;
extern Atom net_supported;
extern Atom net_active_window;
extern Atom net_wm_name;
extern Atom net_frame_extents;
extern Atom net_wm_state;
extern Atom net_wm_state_fullscreen;
extern Atom net_wm_state_max_vert;
extern Atom net_wm_state_max_horz;
extern Atom net_wm_state_hidden;
extern Atom net_wm_state_modal;
extern Atom net_wm_moveresize;
extern Atom net_number_of_desktops;
extern Atom net_current_desktop;
extern Atom net_wm_desktop;
extern Atom utf8_string;
extern int current_desktop;
extern int randr_event_base;

/* Fonksiyon Tanımları */
void client_manage(Window w);
void client_unmanage(Client *c, bool window_alive);
void update_client_name(Client *c);
void send_configure_notify(Client *c);
void client_focus(Client *c);
void client_move(Client *c, int x, int y);
void client_resize(Client *c, int w, int h);
void client_close(Client *c);
void client_toggle_shade(Client *c);
void client_toggle_maximize(Client *c);
void client_set_fullscreen(Client *c, bool fs);
void client_iconify(Client *c);
void switch_desktop(int target);
Client *client_from_window(Window w);
Client *client_from_frame(Window frame);
Client *client_from_resize_win(Window rw);

void render_frame(Client *c);
void handle_event(XEvent *ev);
void get_live_screen_size(int *sw, int *sh);
void handle_screen_resize(int nw, int nh);
void get_monitor_for_point(int cx, int cy, int *mx, int *my, int *mw, int *mh, bool *is_primary);
void setup_atoms(void);

void puntawm_housekeeping_tick(void);
bool puntawm_is_session_locked(void);

static inline bool punta_verify_owned_dir_fd(const char *path, uid_t uid, bool create_if_missing) {
    if (!path || path[0] != '/') return false;
    struct stat st;
    if (lstat(path, &st) != 0) {
        if (!create_if_missing || errno != ENOENT) return false;
        if (mkdir(path, 0700) != 0 && errno != EEXIST) return false;
        if (lstat(path, &st) != 0) return false;
    }
    /* Never chmod/fchmod if path is not a real directory owned by uid (P46-04 / MENU-14) */
    if (!S_ISDIR(st.st_mode) || S_ISLNK(st.st_mode) || st.st_uid != uid) {
        return false;
    }
    int dfd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (dfd < 0) return false;
    if (fstat(dfd, &st) != 0 || !S_ISDIR(st.st_mode) || st.st_uid != uid) {
        close(dfd);
        return false;
    }
    if ((st.st_mode & 0777) != 0700) {
        if (fchmod(dfd, 0700) != 0) {
            close(dfd);
            return false;
        }
        if (fstat(dfd, &st) != 0 || (st.st_mode & 0700) != 0700) {
            close(dfd);
            return false;
        }
    }
    close(dfd);
    return (access(path, R_OK | W_OK | X_OK) == 0);
}

static inline bool punta_runtime_dir(char *dir, size_t sz) {
    if (!dir || sz < 32) return false;
    uid_t uid = getuid();
    const char *xdg = getenv("XDG_RUNTIME_DIR");
    if (xdg && xdg[0] == '/' && strlen(xdg) < 200) {
        struct stat xst;
        int xfd = open(xdg, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        if (xfd >= 0) {
            bool xok = (fstat(xfd, &xst) == 0 && S_ISDIR(xst.st_mode) && xst.st_uid == uid);
            close(xfd);
            if (xok) {
                int dn = snprintf(dir, sz, "%s/punta", xdg);
                if (dn > 0 && dn < (int)sz && punta_verify_owned_dir_fd(dir, uid, true)) {
                    return true;
                }
            }
        }
    }
    int fn = snprintf(dir, sz, "/tmp/punta-rt-%d", (int)uid);
    if (fn > 0 && fn < (int)sz && punta_verify_owned_dir_fd(dir, uid, true)) {
        return true;
    }
    dir[0] = '\0';
    return false;
}

static inline bool punta_runtime_path(char *buf, size_t sz, const char *name) {
    if (!buf || sz == 0 || !name || name[0] == '\0') return false;
    char dir[256];
    if (!punta_runtime_dir(dir, sizeof(dir))) {
        buf[0] = '\0';
        return false;
    }
    int n = snprintf(buf, sz, "%s/%s", dir, name);
    if (n <= 0 || n >= (int)sz) {
        buf[0] = '\0';
        return false;
    }
    return true;
}

#endif /* PuntaWM_H */
