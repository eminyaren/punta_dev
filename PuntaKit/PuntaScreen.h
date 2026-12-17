#ifndef Punta_SCREEN_H
#define Punta_SCREEN_H

#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

/* ============================================================================
 * PuntaKit Live Screen Geometry (Multi-Monitor Aware, Per-User Runtime Dir)
 * - puntaVirtualScreenFrame(): Full X11 virtual desktop bounding box across all
 *   connected monitors (used by PuntaFinder desktop canvas).
 * - puntaLiveScreenFrame(): Primary monitor geometry in GNUstep Cocoa coordinates
 *   (used by PuntaDock, PuntaMenuServer, PuntaGreeter, and centered windows so Dock
 *   and menu bar never split across two monitors).
 * ============================================================================ */
static inline void puntaScreenRuntimePath(char *buf, size_t sz, const char *name)
{
    const char *xdg = getenv("XDG_RUNTIME_DIR");
    if (xdg && xdg[0] == '/') {
        snprintf(buf, sz, "%s/punta/%s", xdg, name);
    } else {
        snprintf(buf, sz, "/tmp/punta-rt-%d/%s", (int)getuid(), name);
    }
}

static inline NSRect puntaVirtualScreenFrame(void)
{
    NSRect cached = [[NSScreen mainScreen] frame];
    CGFloat lw = cached.size.width;
    CGFloat lh = cached.size.height;
    char path[256];
    puntaScreenRuntimePath(path, sizeof(path), "screen_size");
    FILE *fp = fopen(path, "r");
    if (fp) {
        int rw = 0, rh = 0;
        if (fscanf(fp, "%d %d", &rw, &rh) == 2 && rw >= 320 && rh >= 240) {
            lw = (CGFloat)rw;
            lh = (CGFloat)rh;
        }
        fclose(fp);
    }
    return NSMakeRect(0.0, cached.size.height - lh, lw, lh);
}

static inline NSRect puntaLiveScreenFrame(void)
{
    NSRect cached = [[NSScreen mainScreen] frame];
    char path[256];
    puntaScreenRuntimePath(path, sizeof(path), "primary_screen");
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
    return puntaVirtualScreenFrame();
}

static inline NSRect puntaLiveVisibleFrame(void)
{
    NSRect sr = puntaLiveScreenFrame();
    CGFloat barH = 24.0;
    return NSMakeRect(sr.origin.x, sr.origin.y, sr.size.width, MAX(100.0, sr.size.height - barH));
}

#endif /* Punta_SCREEN_H */
