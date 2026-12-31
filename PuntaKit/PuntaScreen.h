#ifndef Punta_SCREEN_H
#define Punta_SCREEN_H

#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <fcntl.h>
#include <errno.h>
#include <sys/stat.h>
#include <unistd.h>

/* ============================================================================
 * PuntaKit Live Screen Geometry (Multi-Monitor Aware, Per-User Runtime Dir)
 * - puntaVirtualScreenFrame(): Full X11 virtual desktop bounding box across all
 *   connected monitors (used by PuntaFinder desktop canvas).
 * - puntaLiveScreenFrame(): Primary monitor geometry in GNUstep Cocoa coordinates
 *   (used by PuntaDock, PuntaMenuServer, PuntaGreeter, and centered windows so Dock
 *   and menu bar never split across two monitors).
 * ============================================================================ */
static inline bool puntaScreenVerifyOwnedDirFd(const char *path, uid_t uid, bool createIfMissing)
{
    if (!path || path[0] != '/') return false;
    struct stat st;
    if (lstat(path, &st) != 0) {
        if (!createIfMissing || errno != ENOENT) return false;
        if (mkdir(path, 0700) != 0 && errno != EEXIST) return false;
        if (lstat(path, &st) != 0) return false;
    }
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

static inline bool puntaScreenRuntimePath(char *buf, size_t sz, const char *name)
{
    if (!buf || sz == 0 || !name || name[0] == '\0') {
        if (buf && sz > 0) buf[0] = '\0';
        return false;
    }
    uid_t uid = getuid();
    const char *xdg = getenv("XDG_RUNTIME_DIR");
    char dir[256];
    bool ok = false;
    if (xdg && xdg[0] == '/' && strlen(xdg) < 200) {
        struct stat xst;
        int xfd = open(xdg, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        if (xfd >= 0) {
            bool xok = (fstat(xfd, &xst) == 0 && S_ISDIR(xst.st_mode) && xst.st_uid == uid);
            close(xfd);
            if (xok) {
                int dn = snprintf(dir, sizeof(dir), "%s/punta", xdg);
                if (dn > 0 && dn < (int)sizeof(dir) && puntaScreenVerifyOwnedDirFd(dir, uid, false)) {
                    ok = true;
                }
            }
        }
    }
    if (!ok) {
        int fn = snprintf(dir, sizeof(dir), "/tmp/punta-rt-%d", (int)uid);
        if (fn > 0 && fn < (int)sizeof(dir) && puntaScreenVerifyOwnedDirFd(dir, uid, false)) {
            ok = true;
        }
    }
    if (!ok) {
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

static inline NSRect puntaVirtualScreenFrame(void)
{
    NSRect cached = [[NSScreen mainScreen] frame];
    CGFloat lw = cached.size.width;
    CGFloat lh = cached.size.height;
    char path[256];
    if (puntaScreenRuntimePath(path, sizeof(path), "screen_size")) {
        FILE *fp = fopen(path, "r");
        if (fp) {
            int rw = 0, rh = 0;
            if (fscanf(fp, "%d %d", &rw, &rh) == 2 && rw >= 320 && rh >= 240) {
                lw = (CGFloat)rw;
                lh = (CGFloat)rh;
            }
            fclose(fp);
        }
    }
    return NSMakeRect(0.0, cached.size.height - lh, lw, lh);
}

static inline NSRect puntaLiveScreenFrame(void)
{
    NSRect cached = [[NSScreen mainScreen] frame];
    char path[256];
    if (puntaScreenRuntimePath(path, sizeof(path), "primary_screen")) {
        FILE *pfp = fopen(path, "r");
        if (pfp) {
            int px = 0, py = 0, pw = 0, ph = 0;
            if (fscanf(pfp, "%d %d %d %d", &px, &py, &pw, &ph) == 4 && pw >= 320 && ph >= 240) {
                fclose(pfp);
                /* X11 (px, py) top-left -> GNUstep Cocoa bottom-left */
                CGFloat cocoaY = cached.size.height - (CGFloat)(py + ph);
                return NSMakeRect((CGFloat)px, cocoaY, (CGFloat)pw, (CGFloat)ph);
            }
            fclose(pfp);
        }
    }
    return puntaVirtualScreenFrame();
}

static inline NSRect puntaMonitorFrameForPoint(NSPoint pt, BOOL *isPrimaryOut)
{
    NSRect cached = [[NSScreen mainScreen] frame];
    char path[256];
    if (puntaScreenRuntimePath(path, sizeof(path), "monitors")) {
        FILE *mfp = fopen(path, "r");
        if (mfp) {
            int mx = 0, my = 0, mw = 0, mh = 0, mp = 0;
            NSRect best = NSZeroRect;
            BOOL bestPrim = YES;
            BOOL found = NO;
            while (fscanf(mfp, "%d %d %d %d %d", &mx, &my, &mw, &mh, &mp) == 5) {
                if (mw < 320 || mh < 240) continue;
                CGFloat cocoaY = cached.size.height - (CGFloat)(my + mh);
                NSRect r = NSMakeRect((CGFloat)mx, cocoaY, (CGFloat)mw, (CGFloat)mh);
                if (!found || mp) {
                    best = r;
                    bestPrim = (mp != 0);
                }
                if (pt.x >= NSMinX(r) && pt.x < NSMaxX(r) &&
                    pt.y >= NSMinY(r) && pt.y < NSMaxY(r)) {
                    fclose(mfp);
                    if (isPrimaryOut) *isPrimaryOut = (mp != 0);
                    return r;
                }
                found = YES;
            }
            fclose(mfp);
            if (found) {
                if (isPrimaryOut) *isPrimaryOut = bestPrim;
                return best;
            }
        }
    }
    NSRect prim = puntaLiveScreenFrame();
    if (pt.x >= NSMinX(prim) && pt.x < NSMaxX(prim) &&
        pt.y >= NSMinY(prim) && pt.y < NSMaxY(prim)) {
        if (isPrimaryOut) *isPrimaryOut = YES;
        return prim;
    }
    if (isPrimaryOut) *isPrimaryOut = NO;
    return puntaVirtualScreenFrame();
}

static inline NSRect puntaActiveMonitorFrame(void)
{
    return puntaMonitorFrameForPoint([NSEvent mouseLocation], NULL);
}

static inline NSRect puntaLiveVisibleFrame(void)
{
    NSRect sr = puntaLiveScreenFrame();
    CGFloat barH = 24.0;
    return NSMakeRect(sr.origin.x, sr.origin.y, sr.size.width, MAX(100.0, sr.size.height - barH));
}

/* Frozen event-time X11 root coordinate for consistent cross-app/Dock DND hit testing (P47-05 / DND-26..27). */
typedef struct {
    NSPoint cocoaPt;
    int x11x;
    int x11y;
} PuntaRootDropPoint;

static inline NSPoint puntaScreenPointFromEvent(NSEvent *ev)
{
    if (!ev) return [NSEvent mouseLocation];
    NSWindow *w = [ev window];
    if (w) {
        return [w convertBaseToScreen: [ev locationInWindow]];
    }
    return [ev locationInWindow];
}

static inline void puntaScreenPointToX11Root(NSPoint sp, int *outX11X, int *outX11Y)
{
    NSRect vsr = puntaVirtualScreenFrame();
    CGFloat topY = NSMaxY(vsr);
    if (outX11X) *outX11X = (int)sp.x;
    if (outX11Y) *outX11Y = (int)(topY - sp.y);
}

static inline NSRect puntaCocoaRectToX11Root(NSRect r)
{
    NSRect vsr = puntaVirtualScreenFrame();
    CGFloat topY = NSMaxY(vsr);
    return NSMakeRect(r.origin.x, topY - NSMaxY(r), r.size.width, r.size.height);
}

static inline PuntaRootDropPoint puntaRootDropPointFromEvent(NSEvent *ev)
{
    PuntaRootDropPoint out;
    out.cocoaPt = puntaScreenPointFromEvent(ev);
    out.x11x = 0;
    out.x11y = 0;
    puntaScreenPointToX11Root(out.cocoaPt, &out.x11x, &out.x11y);
    return out;
}

#endif /* Punta_SCREEN_H */
