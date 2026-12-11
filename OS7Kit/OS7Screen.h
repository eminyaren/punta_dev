#ifndef OS7_SCREEN_H
#define OS7_SCREEN_H

#import <AppKit/AppKit.h>
#include <stdio.h>

/* ============================================================================
 * OS7Kit Live Screen Geometry (immune to stale GNUstep NSScreen after xrandr)
 * Reads live screen size published by os7wm in /tmp/os7_screen_size and returns
 * an NSRect in GNUstep's Cocoa coordinate space:
 *   NSMinY(sr) == bottom edge of live screen
 *   NSMaxY(sr) == top edge of live screen
 *   NSMinX(sr) == 0, NSMaxX(sr) == live width
 * ============================================================================ */
static inline NSRect os7LiveScreenFrame(void)
{
    NSRect cached = [[NSScreen mainScreen] frame];
    CGFloat lw = cached.size.width;
    CGFloat lh = cached.size.height;
    FILE *fp = fopen("/tmp/os7_screen_size", "r");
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

static inline NSRect os7LiveVisibleFrame(void)
{
    NSRect sr = os7LiveScreenFrame();
    CGFloat barH = 24.0;
    return NSMakeRect(sr.origin.x, sr.origin.y, sr.size.width, MAX(100.0, sr.size.height - barH));
}

#endif /* OS7_SCREEN_H */
