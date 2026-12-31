#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaSDK.h"
#import <GNUstepGUI/GSDisplayServer.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <X11/keysym.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>
#include <math.h>

static int gX11ProbeErr = 0;
static int puntaX11IgnoreErr(Display *d, XErrorEvent *e) { (void)d; (void)e; gX11ProbeErr = 1; return 0; }

static BOOL puntaIsValidX11Window(Display *dpy, Window w)
{
    if (!dpy || w == None || w > 0xFFFFFFFFUL) return NO;
    XWindowAttributes attr;
    gX11ProbeErr = 0;
    int (*oldHandler)(Display *, XErrorEvent *) = XSetErrorHandler(puntaX11IgnoreErr);
    Status st = XGetWindowAttributes(dpy, w, &attr);
    XSync(dpy, False);
    XSetErrorHandler(oldHandler);
    return (st != 0 && gX11ProbeErr == 0);
}

static Window puntaFindWindowByPidRecursive(Display *dpy, Window parent, Atom pidAtom, unsigned long targetPid)
{
    Window rootRet = None, parentRet = None, *children = NULL;
    unsigned int nchild = 0;
    if (!XQueryTree(dpy, parent, &rootRet, &parentRet, &children, &nchild)) return None;
    Window found = None;
    unsigned int i;
    for (i = 0; i < nchild && found == None; i++) {
        Atom actualType = None;
        int actualFmt = 0;
        unsigned long nitems = 0, bytesAfter = 0;
        unsigned char *prop = NULL;
        if (XGetWindowProperty(dpy, children[i], pidAtom, 0, 1, False, XA_CARDINAL,
                               &actualType, &actualFmt, &nitems, &bytesAfter, &prop) == Success && prop) {
            unsigned long wpid = *(unsigned long *)prop;
            XFree(prop);
            if (wpid == targetPid) {
                XWindowAttributes a;
                if (XGetWindowAttributes(dpy, children[i], &a) && a.width >= 200 && a.height >= 150) {
                    found = children[i];
                    break;
                }
            }
        }
        found = puntaFindWindowByPidRecursive(dpy, children[i], pidAtom, targetPid);
    }
    if (children) XFree(children);
    return found;
}

static Window puntaResolveX11Window(Display *dpy, NSWindow *nsWin)
{
    if (!dpy || !nsWin) return None;
    NSInteger wn = [nsWin windowNumber];
    if (wn > 0 && puntaIsValidX11Window(dpy, (Window)wn)) {
        return (Window)wn;
    }
    void *dev = [GSCurrentServer() windowDevice: (int)wn];
    if (dev) {
        Window cand = (Window)(uintptr_t)dev;
        if (puntaIsValidX11Window(dpy, cand)) return cand;
    }
    Atom pidAtom = XInternAtom(dpy, "_NET_WM_PID", True);
    if (pidAtom != None) {
        return puntaFindWindowByPidRecursive(dpy, DefaultRootWindow(dpy), pidAtom, (unsigned long)getpid());
    }
    return None;
}

static NSColor *puntaPlayerAccentColor(void)
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud synchronize];
    NSString *hex = [ud stringForKey: @"PuntaDesktopColor"];
    if (!hex || ![hex hasPrefix: @"#"] || [hex length] != 7) {
        return [NSColor colorWithCalibratedRed: 0.22 green: 0.44 blue: 0.74 alpha: 1.0];
    }
    unsigned int ri = 0, gi = 0, bi = 0;
    sscanf([hex UTF8String] + 1, "%02x%02x%02x", &ri, &gi, &bi);
    CGFloat r = ri / 255.0, g = gi / 255.0, b = bi / 255.0;
    CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
    if (lum > 0.62) {
        CGFloat k = 0.58 / lum;
        r *= k; g *= k; b *= k;
    } else if (lum < 0.15) {
        r += 0.12; g += 0.12; b += 0.15;
    }
    return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1.0];
}

typedef enum {
    PuntaIconRewind = 0,
    PuntaIconPlay,
    PuntaIconPause,
    PuntaIconForward,
    PuntaIconVolume,
    PuntaIconMuted,
    PuntaIconOpen,
    PuntaIconFullscreen,
    PuntaIconPlaylist,
    PuntaIconInfo
} PuntaMediaIconKind;

@interface PuntaMediaIconBtn : NSView
{
    PuntaMediaIconKind kind;
    BOOL hover;
    id   target;
    SEL  action;
}
- (id) initWithFrame: (NSRect)f kind: (PuntaMediaIconKind)k;
- (void) setKind: (PuntaMediaIconKind)k;
- (void) setTarget: (id)t action: (SEL)s;
@end

@implementation PuntaMediaIconBtn

- (id) initWithFrame: (NSRect)f kind: (PuntaMediaIconKind)k
{
    self = [super initWithFrame: f];
    if (self) kind = k;
    return self;
}

- (void) setKind: (PuntaMediaIconKind)k { kind = k; [self setNeedsDisplay: YES]; }
- (void) setTarget: (id)t action: (SEL)s { target = t; action = s; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    if (hover) {
        [[NSColor colorWithCalibratedWhite: 0.90 alpha: 1.0] setFill];
        [[NSBezierPath bezierPathWithRoundedRect: NSInsetRect(b, 2, 2) xRadius: 4 yRadius: 4] fill];
    }

    NSColor *fg = [NSColor colorWithCalibratedWhite: 0.16 alpha: 1.0];
    [fg setFill];
    [fg setStroke];

    CGFloat cx = NSMidX(b), cy = NSMidY(b);

    if (kind == PuntaIconPlay) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p moveToPoint: NSMakePoint(cx - 5, cy - 6)];
        [p lineToPoint: NSMakePoint(cx + 6, cy)];
        [p lineToPoint: NSMakePoint(cx - 5, cy + 6)];
        [p closePath];
        [p fill];
    } else if (kind == PuntaIconPause) {
        NSRectFill(NSMakeRect(cx - 5, cy - 6, 3.5, 12));
        NSRectFill(NSMakeRect(cx + 1.5, cy - 6, 3.5, 12));
    } else if (kind == PuntaIconRewind) {
        NSRectFill(NSMakeRect(cx - 7, cy - 5, 2, 10));
        NSBezierPath *p1 = [NSBezierPath bezierPath];
        [p1 moveToPoint: NSMakePoint(cx - 4, cy)];
        [p1 lineToPoint: NSMakePoint(cx + 2, cy - 5)];
        [p1 lineToPoint: NSMakePoint(cx + 2, cy + 5)];
        [p1 closePath];
        [p1 fill];
        NSBezierPath *p2 = [NSBezierPath bezierPath];
        [p2 moveToPoint: NSMakePoint(cx + 2, cy)];
        [p2 lineToPoint: NSMakePoint(cx + 8, cy - 5)];
        [p2 lineToPoint: NSMakePoint(cx + 8, cy + 5)];
        [p2 closePath];
        [p2 fill];
    } else if (kind == PuntaIconForward) {
        NSRectFill(NSMakeRect(cx + 5, cy - 5, 2, 10));
        NSBezierPath *p1 = [NSBezierPath bezierPath];
        [p1 moveToPoint: NSMakePoint(cx + 4, cy)];
        [p1 lineToPoint: NSMakePoint(cx - 2, cy - 5)];
        [p1 lineToPoint: NSMakePoint(cx - 2, cy + 5)];
        [p1 closePath];
        [p1 fill];
        NSBezierPath *p2 = [NSBezierPath bezierPath];
        [p2 moveToPoint: NSMakePoint(cx - 2, cy)];
        [p2 lineToPoint: NSMakePoint(cx - 8, cy - 5)];
        [p2 lineToPoint: NSMakePoint(cx - 8, cy + 5)];
        [p2 closePath];
        [p2 fill];
    } else if (kind == PuntaIconVolume || kind == PuntaIconMuted) {
        NSBezierPath *sp = [NSBezierPath bezierPath];
        [sp moveToPoint: NSMakePoint(cx - 7, cy - 2.5)];
        [sp lineToPoint: NSMakePoint(cx - 3.5, cy - 2.5)];
        [sp lineToPoint: NSMakePoint(cx + 1, cy - 6)];
        [sp lineToPoint: NSMakePoint(cx + 1, cy + 6)];
        [sp lineToPoint: NSMakePoint(cx - 3.5, cy + 2.5)];
        [sp lineToPoint: NSMakePoint(cx - 7, cy + 2.5)];
        [sp closePath];
        [sp fill];
        if (kind == PuntaIconVolume) {
            NSBezierPath *w1 = [NSBezierPath bezierPath];
            [w1 setLineWidth: 1.5];
            [w1 appendBezierPathWithArcWithCenter: NSMakePoint(cx + 1.5, cy) radius: 4.0 startAngle: -45 endAngle: 45];
            [w1 stroke];
            NSBezierPath *w2 = [NSBezierPath bezierPath];
            [w2 setLineWidth: 1.5];
            [w2 appendBezierPathWithArcWithCenter: NSMakePoint(cx + 1.5, cy) radius: 7.0 startAngle: -45 endAngle: 45];
            [w2 stroke];
        } else {
            NSBezierPath *x = [NSBezierPath bezierPath];
            [x setLineWidth: 1.6];
            [x moveToPoint: NSMakePoint(cx + 3, cy - 3)];
            [x lineToPoint: NSMakePoint(cx + 8, cy + 3)];
            [x moveToPoint: NSMakePoint(cx + 8, cy - 3)];
            [x lineToPoint: NSMakePoint(cx + 3, cy + 3)];
            [x stroke];
        }
    } else if (kind == PuntaIconOpen) {
        NSBezierPath *fld = [NSBezierPath bezierPath];
        [fld setLineWidth: 1.4];
        [fld moveToPoint: NSMakePoint(cx - 7, cy - 5)];
        [fld lineToPoint: NSMakePoint(cx + 7, cy - 5)];
        [fld lineToPoint: NSMakePoint(cx + 7, cy + 3)];
        [fld lineToPoint: NSMakePoint(cx - 1, cy + 3)];
        [fld lineToPoint: NSMakePoint(cx - 3, cy + 5)];
        [fld lineToPoint: NSMakePoint(cx - 7, cy + 5)];
        [fld closePath];
        [fld stroke];
    } else if (kind == PuntaIconFullscreen) {
        NSBezierPath *box = [NSBezierPath bezierPathWithRect: NSMakeRect(cx - 7, cy - 5, 14, 10)];
        [box setLineWidth: 1.5];
        [box stroke];
    } else if (kind == PuntaIconPlaylist) {
        NSRectFill(NSMakeRect(cx - 7, cy + 3.5, 14, 1.8));
        NSRectFill(NSMakeRect(cx - 7, cy - 0.9, 14, 1.8));
        NSRectFill(NSMakeRect(cx - 7, cy - 5.3, 10, 1.8));
    } else if (kind == PuntaIconInfo) {
        NSBezierPath *cir = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(cx - 7, cy - 7, 14, 14)];
        [cir setLineWidth: 1.4];
        [cir stroke];
        NSRectFill(NSMakeRect(cx - 1.0, cy + 2.2, 2.0, 2.0));
        NSRectFill(NSMakeRect(cx - 1.0, cy - 4.5, 2.0, 5.2));
    }
}

- (void) mouseEntered: (NSEvent *)ev { hover = YES; [self setNeedsDisplay: YES]; }
- (void) mouseExited: (NSEvent *)ev  { hover = NO;  [self setNeedsDisplay: YES]; }
- (void) mouseDown: (NSEvent *)ev
{
    if (target && action && [target respondsToSelector: action]) {
        [target performSelector: action withObject: self];
    }
}

@end

@interface PuntaFlatBar : NSView
{
    double fraction;
    BOOL   isVolume;
    id     target;
    SEL    action;
}
- (void) setVolumeMode: (BOOL)v;
- (void) setFraction: (double)f;
- (double) fraction;
- (void) setTarget: (id)t action: (SEL)s;
@end

@implementation PuntaFlatBar

- (void) setVolumeMode: (BOOL)v { isVolume = v; [self setNeedsDisplay: YES]; }
- (void) setFraction: (double)f
{
    if (f < 0.0) f = 0.0;
    if (f > 1.0) f = 1.0;
    fraction = f;
    [self setNeedsDisplay: YES];
}
- (double) fraction { return fraction; }
- (void) setTarget: (id)t action: (SEL)s { target = t; action = s; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    CGFloat midY = NSMidY(b);
    CGFloat trackH = isVolume ? 3.5 : 4.0;
    NSRect track = NSMakeRect(4, midY - trackH / 2.0, b.size.width - 8, trackH);

    [[NSColor colorWithCalibratedWhite: (isVolume ? 0.80 : 0.30) alpha: 1.0] setFill];
    NSRectFill(track);

    CGFloat fillW = track.size.width * fraction;
    if (fillW > 0) {
        [puntaPlayerAccentColor() setFill];
        NSRectFill(NSMakeRect(track.origin.x, track.origin.y, fillW, trackH));
    }

    CGFloat kx = track.origin.x + fillW;
    CGFloat kr = isVolume ? 5.0 : 5.5;
    NSBezierPath *knob = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(kx - kr, midY - kr, kr * 2, kr * 2)];
    [puntaPlayerAccentColor() setFill];
    [knob fill];
}

- (void) updateFromEvent: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    CGFloat w = [self bounds].size.width - 8;
    double f = (w > 0) ? (pt.x - 4.0) / w : 0.0;
    [self setFraction: f];
    if (target && action && [target respondsToSelector: action]) {
        [target performSelector: action withObject: self];
    }
}

- (void) mouseDown: (NSEvent *)ev    { [self updateFromEvent: ev]; }
- (void) mouseDragged: (NSEvent *)ev { [self updateFromEvent: ev]; }

@end

@interface PuntaPlayerWindow : NSWindow
{
    id keyHandler;
}
- (void) setKeyHandler: (id)h;
@end

@implementation PuntaPlayerWindow
- (void) setKeyHandler: (id)h { keyHandler = h; }
- (void) sendEvent: (NSEvent *)ev
{
    if ([ev type] == NSKeyDown && keyHandler) {
        NSString *ch = [ev charactersIgnoringModifiers];
        if ([ch length] > 0) {
            unichar c = [ch characterAtIndex: 0];
            if (c == ' ') {
                if ([keyHandler respondsToSelector: @selector(onPlayPause:)]) {
                    [keyHandler performSelector: @selector(onPlayPause:) withObject: nil];
                    return;
                }
            } else if (c == 0x1b) {
                if ([keyHandler respondsToSelector: @selector(onEscapeKey)]) {
                    [keyHandler performSelector: @selector(onEscapeKey)];
                    return;
                }
            } else if (c == 'f' || c == 'F') {
                if ([keyHandler respondsToSelector: @selector(onFullscreen:)]) {
                    [keyHandler performSelector: @selector(onFullscreen:) withObject: nil];
                    return;
                }
            } else if (c == NSLeftArrowFunctionKey) {
                if ([keyHandler respondsToSelector: @selector(onRewind:)]) {
                    [keyHandler performSelector: @selector(onRewind:) withObject: nil];
                    return;
                }
            } else if (c == NSRightArrowFunctionKey) {
                if ([keyHandler respondsToSelector: @selector(onForward:)]) {
                    [keyHandler performSelector: @selector(onForward:) withObject: nil];
                    return;
                }
            }
        }
    }
    [super sendEvent: ev];
}
@end

@interface PuntaStageView : NSView
{
    BOOL      showBigPlay;
    BOOL      audioMode;
    BOOL      audioPlaying;
    NSImage  *coverImage;
    NSString *trackTitle;
    NSString *trackSub;
    float     vuLevels[24];
    float     vuPeaks[24];
    float     vuPhase;
    id        target;
    SEL       action;
}
- (void) setShowBigPlay: (BOOL)s;
- (void) setAudioMode: (BOOL)a playing: (BOOL)p;
- (void) setCoverImage: (NSImage *)img title: (NSString *)t subtitle: (NSString *)sub;
- (void) stepVisualizer;
- (void) setTarget: (id)t action: (SEL)s;
@end

@implementation PuntaStageView

- (void) dealloc
{
    RELEASE(coverImage);
    RELEASE(trackTitle);
    RELEASE(trackSub);
    [super dealloc];
}

- (void) setShowBigPlay: (BOOL)s { showBigPlay = s; [self setNeedsDisplay: YES]; }
- (void) setAudioMode: (BOOL)a playing: (BOOL)p { audioMode = a; audioPlaying = p; [self setNeedsDisplay: YES]; }
- (void) setCoverImage: (NSImage *)img title: (NSString *)t subtitle: (NSString *)sub
{
    ASSIGN(coverImage, img);
    ASSIGN(trackTitle, t);
    ASSIGN(trackSub, sub);
    [self setNeedsDisplay: YES];
}

- (void) stepVisualizer
{
    if (!audioMode) return;
    vuPhase += 0.24f;
    int i;
    BOOL anyMoved = NO;
    for (i = 0; i < 24; i++) {
        float targetVal = 0.04f;
        if (audioPlaying) {
            float f1 = sinf(vuPhase * (1.1f + 0.13f * i) + i * 0.55f);
            float f2 = cosf(vuPhase * (0.7f + 0.19f * (23 - i)) - i * 0.31f);
            float f3 = sinf(vuPhase * 2.3f + i * 1.1f);
            float env = 1.0f - 0.35f * fabsf(((float)i - 11.5f) / 11.5f);
            targetVal = (0.28f + 0.32f * fabsf(f1) + 0.24f * fabsf(f2) + 0.16f * fabsf(f3)) * env;
            if (targetVal > 0.98f) targetVal = 0.98f;
        }
        float diff = targetVal - vuLevels[i];
        vuLevels[i] += diff * (diff > 0 ? 0.55f : 0.22f);
        if (vuLevels[i] > vuPeaks[i]) {
            vuPeaks[i] = vuLevels[i];
        } else {
            vuPeaks[i] -= 0.025f;
            if (vuPeaks[i] < vuLevels[i]) vuPeaks[i] = vuLevels[i];
        }
        if (vuLevels[i] > 0.05f || vuPeaks[i] > 0.05f) anyMoved = YES;
    }
    if (audioPlaying || anyMoved) {
        [self setNeedsDisplay: YES];
    }
}

- (void) setTarget: (id)t action: (SEL)s { target = t; action = s; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.10 green: 0.11 blue: 0.13 alpha: 1.0] setFill];
    NSRectFill(b);

    if (audioMode) {
        CGFloat cx = NSMidX(b);
        CGFloat vizH = MIN(88.0, b.size.height * 0.26);
        CGFloat coverSz = MIN(156.0, MAX(84.0, b.size.height - vizH - 94.0));
        CGFloat coverY = b.size.height - coverSz - 24.0;
        NSRect covRect = NSMakeRect(cx - coverSz * 0.5, coverY, coverSz, coverSz);

        /* Album Art / CD Cover */
        [[NSColor colorWithCalibratedRed: 0.16 green: 0.18 blue: 0.22 alpha: 1.0] setFill];
        [[NSBezierPath bezierPathWithRoundedRect: covRect xRadius: 8 yRadius: 8] fill];
        if (coverImage) {
            [coverImage drawInRect: NSInsetRect(covRect, 3, 3)
                          fromRect: NSZeroRect
                         operation: NSCompositeSourceOver
                          fraction: 1.0];
        } else {
            /* Crisp vector CD disc emblem when no embedded art exists */
            CGFloat dr = coverSz * 0.38;
            CGFloat dcx = NSMidX(covRect), dcy = NSMidY(covRect);
            [[NSColor colorWithCalibratedRed: 0.24 green: 0.27 blue: 0.33 alpha: 1.0] setFill];
            [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(dcx - dr, dcy - dr, dr * 2, dr * 2)] fill];
            [puntaPlayerAccentColor() setStroke];
            NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(dcx - dr * 0.68, dcy - dr * 0.68, dr * 1.36, dr * 1.36)];
            [ring setLineWidth: 2.0];
            [ring stroke];
            [[NSColor colorWithCalibratedRed: 0.10 green: 0.11 blue: 0.13 alpha: 1.0] setFill];
            [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(dcx - dr * 0.22, dcy - dr * 0.22, dr * 0.44, dr * 0.44)] fill];
        }
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.16] setStroke];
        [[NSBezierPath bezierPathWithRoundedRect: covRect xRadius: 8 yRadius: 8] stroke];

        /* Track Title & Artist/Album */
        NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
        [ps setAlignment: NSCenterTextAlignment];
        [ps setLineBreakMode: NSLineBreakByTruncatingTail];
        if (trackTitle && [trackTitle length] > 0) {
            NSDictionary *ta = [NSDictionary dictionaryWithObjectsAndKeys:
                [NSFont boldSystemFontOfSize: 13.5], NSFontAttributeName,
                [NSColor whiteColor], NSForegroundColorAttributeName,
                ps, NSParagraphStyleAttributeName, nil];
            [trackTitle drawInRect: NSMakeRect(16, coverY - 26.0, b.size.width - 32.0, 20.0) withAttributes: ta];
        }
        if (trackSub && [trackSub length] > 0) {
            NSDictionary *sa = [NSDictionary dictionaryWithObjectsAndKeys:
                [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
                [NSColor colorWithCalibratedWhite: 0.72 alpha: 1.0], NSForegroundColorAttributeName,
                ps, NSParagraphStyleAttributeName, nil];
            [trackSub drawInRect: NSMakeRect(16, coverY - 46.0, b.size.width - 32.0, 18.0) withAttributes: sa];
        }

        /* 24-Bar Animated Spectrum / VU-Meter */
        CGFloat padX = 24.0;
        CGFloat availW = b.size.width - padX * 2.0;
        if (availW > 80.0 && vizH > 20.0) {
            CGFloat slotW = availW / 24.0;
            CGFloat barW = MAX(3.0, slotW - 4.0);
            NSColor *acc = puntaPlayerAccentColor();
            NSColor *peakCol = [NSColor colorWithCalibratedWhite: 0.92 alpha: 0.90];
            int i;
            for (i = 0; i < 24; i++) {
                CGFloat bx = padX + i * slotW + (slotW - barW) * 0.5;
                CGFloat bh = MAX(3.0, vuLevels[i] * (vizH - 12.0));
                [acc setFill];
                NSRectFill(NSMakeRect(bx, 10.0, barW, bh));
                CGFloat py = 10.0 + vuPeaks[i] * (vizH - 12.0);
                [peakCol setFill];
                NSRectFill(NSMakeRect(bx, py + 1.0, barW, 2.5));
            }
        }
        return;
    }

    if (showBigPlay) {
        CGFloat cx = NSMidX(b), cy = NSMidY(b);
        CGFloat r = 34.0;
        [[NSColor colorWithCalibratedWhite: 0.30 alpha: 0.85] setFill];
        [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(cx - r, cy - r, r * 2, r * 2)] fill];

        [[NSColor whiteColor] setFill];
        NSBezierPath *tri = [NSBezierPath bezierPath];
        [tri moveToPoint: NSMakePoint(cx - 10, cy - 14)];
        [tri lineToPoint: NSMakePoint(cx + 16, cy)];
        [tri lineToPoint: NSMakePoint(cx - 10, cy + 14)];
        [tri closePath];
        [tri fill];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    if (target && action && [target respondsToSelector: action]) {
        [target performSelector: action withObject: self];
    }
}

@end

@interface PuntaDarkPanelView : NSView
@end

@implementation PuntaDarkPanelView
- (void) drawRect: (NSRect)dirty
{
    [[NSColor colorWithCalibratedRed: 0.11 green: 0.12 blue: 0.15 alpha: 1.0] setFill];
    NSRectFill([self bounds]);
}
@end

@interface PuntaPlaylistDivider : NSView
{
    BOOL dragging;
    id   delegate;
}
- (void) setDelegate: (id)d;
@end

@implementation PuntaPlaylistDivider
- (void) setDelegate: (id)d { delegate = d; }
- (void) resetCursorRects
{
    [self addCursorRect: [self bounds] cursor: [NSCursor resizeLeftRightCursor]];
}
- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.14 green: 0.15 blue: 0.18 alpha: 1.0] setFill];
    NSRectFill(b);
    [[NSColor colorWithCalibratedWhite: 1.0 alpha: (dragging ? 0.45 : 0.18)] setFill];
    CGFloat cy = NSMidY(b);
    NSRectFill(NSMakeRect(2.0, cy - 14.0, 2.0, 28.0));
}
- (void) mouseDown: (NSEvent *)ev { dragging = YES; [self setNeedsDisplay: YES]; }
- (void) mouseUp: (NSEvent *)ev
{
    dragging = NO;
    [self setNeedsDisplay: YES];
    if (delegate && [delegate respondsToSelector: @selector(playlistDividerFinishedDrag)]) {
        [delegate performSelector: @selector(playlistDividerFinishedDrag)];
    }
}
- (void) mouseDragged: (NSEvent *)ev
{
    if (!delegate || ![delegate respondsToSelector: @selector(playlistDividerDraggedToWindowX:)]) return;
    NSPoint p = [ev locationInWindow];
    [delegate performSelector: @selector(playlistDividerDraggedToWindowX:)
                   withObject: [NSNumber numberWithDouble: p.x]];
}
@end

@interface PuntaPlaylistListView : NSView
{
    NSArray   *items;
    NSInteger  playingIdx;
    NSInteger  selectedIdx;
    id         target;
    SEL        playAction;
}
- (void) setItems: (NSArray *)arr playingIndex: (NSInteger)pi selectedIndex: (NSInteger)si;
- (NSInteger) selectedIndex;
- (void) setTarget: (id)t playAction: (SEL)sel;
@end

@implementation PuntaPlaylistListView
- (BOOL) isFlipped { return YES; }
- (void) setTarget: (id)t playAction: (SEL)sel { target = t; playAction = sel; }
- (NSInteger) selectedIndex { return selectedIdx; }
- (void) setItems: (NSArray *)arr playingIndex: (NSInteger)pi selectedIndex: (NSInteger)si
{
    items = arr;
    playingIdx = pi;
    selectedIdx = si;
    CGFloat needH = (CGFloat)[items count] * 28.0 + 8.0;
    CGFloat minH = [self superview] ? [[self superview] bounds].size.height : 200.0;
    NSRect f = [self frame];
    CGFloat w = [self superview] ? [[self superview] bounds].size.width : f.size.width;
    [self setFrame: NSMakeRect(0, 0, w, MAX(minH, needH))];
    [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.11 green: 0.12 blue: 0.15 alpha: 1.0] setFill];
    NSRectFill(b);
    if (!items || [items count] == 0) {
        NSDictionary *ea = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 11.0], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.50 alpha: 1.0], NSForegroundColorAttributeName, nil];
        [PUNTAL(@"EmptyPlaylistHint", @"No tracks in playlist") drawAtPoint: NSMakePoint(12.0, 14.0) withAttributes: ea];
        return;
    }
    NSColor *acc = puntaPlayerAccentColor();
    NSDictionary *normAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
        [NSColor colorWithCalibratedWhite: 0.88 alpha: 1.0], NSForegroundColorAttributeName, nil];
    NSDictionary *playAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont boldSystemFontOfSize: 11.5], NSFontAttributeName,
        [NSColor whiteColor], NSForegroundColorAttributeName, nil];

    NSUInteger i, cnt = [items count];
    for (i = 0; i < cnt; i++) {
        CGFloat ry = 4.0 + (CGFloat)i * 28.0;
        if (ry + 28.0 < NSMinY(dirty) || ry > NSMaxY(dirty)) continue;
        NSRect rr = NSMakeRect(4.0, ry, b.size.width - 8.0, 26.0);
        BOOL isPlaying = ((NSInteger)i == playingIdx);
        BOOL isSel = ((NSInteger)i == selectedIdx);
        if (isPlaying) {
            [acc setFill];
            [[NSBezierPath bezierPathWithRoundedRect: rr xRadius: 5 yRadius: 5] fill];
        } else if (isSel) {
            [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.12] setFill];
            [[NSBezierPath bezierPathWithRoundedRect: rr xRadius: 5 yRadius: 5] fill];
        } else if (i % 2 == 1) {
            [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.03] setFill];
            NSRectFill(rr);
        }
        NSString *fn = [[items objectAtIndex: i] lastPathComponent];
        NSString *lbl = isPlaying ? [NSString stringWithFormat: @"▶  %@", fn]
                                  : [NSString stringWithFormat: @"%lu. %@", (unsigned long)(i + 1), fn];
        NSDictionary *a = isPlaying ? playAttrs : normAttrs;
        NSString *disp = puntaTruncateMiddle(lbl, MAX(40.0, rr.size.width - 16.0), a);
        [disp drawAtPoint: NSMakePoint(rr.origin.x + 8.0, ry + 5.0) withAttributes: a];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger r = (NSInteger)((pt.y - 4.0) / 28.0);
    if (r >= 0 && r < (NSInteger)[items count]) {
        selectedIdx = r;
        [self setNeedsDisplay: YES];
        if (target && playAction && [target respondsToSelector: playAction]) {
            [target performSelector: playAction withObject: [NSNumber numberWithInteger: r]];
        }
    }
}
@end

@interface PuntaPlayerApp : NSObject <NSApplicationDelegate>
{
    PuntaPlayerWindow    *mainWin;
    Display            *xDpy;
    Window              videoXid;
    PuntaStageView       *stageView;
    PuntaFlatBar         *seekBar;
    PuntaFlatBar         *volBar;
    NSTextField        *timeLabel;
    PuntaMediaIconBtn    *playBtn;
    PuntaMediaIconBtn    *muteBtn;
    PuntaPlaylistDivider *plDivider;
    PuntaDarkPanelView   *playlistPanel;
    NSPopUpButton      *savedListsPopup;
    NSScrollView       *playlistScroll;
    PuntaPlaylistListView *playlistView;
    NSButton           *addPlBtn;
    NSButton           *remPlBtn;
    NSButton           *savePlBtn;
    NSMutableArray     *playlist;
    NSInteger           playlistIdx;
    BOOL                playlistVisible;
    CGFloat             playlistWidth;

    NSTask          *mpvTask;
    NSString        *ipcSockPath;
    NSString        *coverTmpPath;
    NSString        *currentFile;
    NSTimer         *pollTimer;
    NSTimer         *vizTimer;
    NSTimeInterval   lastVideoClickTime;
    BOOL             isPaused;
    BOOL             isMuted;
    BOOL             isAudioOnly;
    BOOL             isFullscreen;
    BOOL             fsControlsVisible;
    BOOL             ipcErrorShown;
    NSTimeInterval   fsLastHoverTime;
    NSRect           savedWinFrame;
    double           durationSecs;
    double           posSecs;
}
@end

static BOOL puntaIsAudioFile(NSString *path)
{
    NSString *ext = [[path pathExtension] lowercaseString];
    return ([ext isEqualToString: @"mp3"] || [ext isEqualToString: @"wav"] ||
            [ext isEqualToString: @"ogg"] || [ext isEqualToString: @"flac"] ||
            [ext isEqualToString: @"m4a"] || [ext isEqualToString: @"aac"] ||
            [ext isEqualToString: @"opus"] || [ext isEqualToString: @"wma"]);
}

static NSString *puntaFmtTime(double secs)
{
    if (secs < 0) secs = 0;
    int s = (int)secs;
    int m = s / 60;
    int h = m / 60;
    if (h > 0) {
        return [NSString stringWithFormat: @"%d:%02d:%02d", h, m % 60, s % 60];
    }
    return [NSString stringWithFormat: @"%02d:%02d", m, s % 60];
}

@implementation PuntaPlayerApp

- (id) init
{
    self = [super init];
    if (self) {
        NSString *sock = puntaRuntimePath([NSString stringWithFormat: @"player-%d.sock", (int)getpid()]);
        NSString *cov  = puntaRuntimePath([NSString stringWithFormat: @"player-cover-%d.png", (int)getpid()]);
        ipcSockPath = (sock && puntaValidateUnixSocketPath(sock, NULL)) ? [sock retain] : nil;
        coverTmpPath = (cov && [cov length] > 0) ? [cov retain] : nil;
        playlist = [[NSMutableArray alloc] init];
        playlistIdx = -1;
        NSInteger savedW = [[NSUserDefaults standardUserDefaults] integerForKey: @"PuntaPlayerPlaylistWidth"];
        playlistWidth = (savedW >= 160 && savedW <= 420) ? (CGFloat)savedW : 240.0;
        isPaused = NO;
        isMuted = NO;
        durationSecs = 0;
        posSecs = 0;
    }
    return self;
}

- (void) dealloc
{
    [pollTimer invalidate];
    [vizTimer invalidate];
    if (mpvTask && [mpvTask isRunning]) {
        [mpvTask terminate];
    }
    if (xDpy) {
        if (videoXid != None) {
            XDestroyWindow(xDpy, videoXid);
            videoXid = None;
        }
        XCloseDisplay(xDpy);
        xDpy = NULL;
    }
    if (puntaValidateUnixSocketPath(ipcSockPath, NULL)) {
        unlink([ipcSockPath UTF8String]);
    }
    if (coverTmpPath && [coverTmpPath length] > 0) {
        unlink([coverTmpPath UTF8String]);
    }
    RELEASE(mpvTask);
    RELEASE(ipcSockPath);
    RELEASE(coverTmpPath);
    RELEASE(playlist);
    RELEASE(currentFile);
    [super dealloc];
}

- (BOOL) _resolveAndValidateRuntimePaths
{
    if (!puntaValidateUnixSocketPath(ipcSockPath, NULL)) {
        NSString *sock = puntaRuntimePath([NSString stringWithFormat: @"player-%d.sock", (int)getpid()]);
        RELEASE(ipcSockPath);
        ipcSockPath = (sock && puntaValidateUnixSocketPath(sock, NULL)) ? [sock retain] : nil;
    }
    if (!coverTmpPath || [coverTmpPath length] == 0) {
        NSString *cov = puntaRuntimePath([NSString stringWithFormat: @"player-cover-%d.png", (int)getpid()]);
        RELEASE(coverTmpPath);
        coverTmpPath = (cov && [cov length] > 0) ? [cov retain] : nil;
    }
    return puntaValidateUnixSocketPath(ipcSockPath, NULL);
}

- (NSString *) sendMpvCmd: (NSString *)jsonLine expectReply: (BOOL)needReply
{
    struct sockaddr_un addr;
    if (!puntaValidateUnixSocketPath(ipcSockPath, &addr)) {
        return nil;
    }
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return nil;

    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(fd);
        return nil;
    }

    NSData *d = [[jsonLine stringByAppendingString: @"\n"] dataUsingEncoding: NSUTF8StringEncoding];
    write(fd, [d bytes], [d length]);

    NSString *reply = nil;
    if (needReply) {
        struct timeval tv = {0, 80000};
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
        char buf[1024];
        ssize_t n = read(fd, buf, sizeof(buf) - 1);
        if (n > 0) {
            buf[n] = '\0';
            reply = [NSString stringWithUTF8String: buf];
        }
    }
    close(fd);
    return reply;
}

- (double) queryMpvDouble: (NSString *)prop
{
    NSString *cmd = [NSString stringWithFormat: @"{ \"command\": [\"get_property\", \"%@\"] }", prop];
    NSString *rep = [self sendMpvCmd: cmd expectReply: YES];
    if (!rep) return -1.0;
    NSRange r = [rep rangeOfString: @"\"data\":"];
    if (r.location == NSNotFound) return -1.0;
    NSString *sub = [[rep substringFromIndex: NSMaxRange(r)] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
    if ([sub hasPrefix: @"null"] || [sub hasPrefix: @"false"]) return -1.0;
    return [sub doubleValue];
}

- (BOOL) queryMpvBool: (NSString *)prop
{
    NSString *cmd = [NSString stringWithFormat: @"{ \"command\": [\"get_property\", \"%@\"] }", prop];
    NSString *rep = [self sendMpvCmd: cmd expectReply: YES];
    if (!rep) return NO;
    return ([rep rangeOfString: @"\"data\":true"].location != NSNotFound);
}

- (NSString *) queryMpvString: (NSString *)prop
{
    NSString *cmd = [NSString stringWithFormat: @"{ \"command\": [\"get_property\", \"%@\"] }", prop];
    NSString *rep = [self sendMpvCmd: cmd expectReply: YES];
    if (!rep) return nil;
    NSRange r = [rep rangeOfString: @"\"data\":\""];
    if (r.location == NSNotFound) return nil;
    NSString *sub = [rep substringFromIndex: NSMaxRange(r)];
    NSRange endR = [sub rangeOfString: @"\""];
    if (endR.location == NSNotFound) return nil;
    return [sub substringToIndex: endR.location];
}

- (void) ensureVideoChildWindow
{
    if (!xDpy) {
        xDpy = XOpenDisplay(NULL);
    }
    if (!xDpy || !mainWin) return;
    if (videoXid != None && puntaIsValidX11Window(xDpy, videoXid)) return;

    Window parentXid = puntaResolveX11Window(xDpy, mainWin);
    if (parentXid == None) return;

    NSRect cr = [[mainWin contentView] bounds];
    unsigned int vw = (cr.size.width > 100) ? (unsigned int)cr.size.width : 400;
    unsigned int vh = (cr.size.height > 132) ? (unsigned int)(cr.size.height - 52) : 200;

    videoXid = XCreateSimpleWindow(xDpy, parentXid, 0, 0, vw, vh, 0, 0, 0x181a1c);
    XSelectInput(xDpy, videoXid, ButtonPressMask | KeyPressMask);
    XFlush(xDpy);
}

- (void) ensureMpvRunning
{
    if (mpvTask && [mpvTask isRunning]) return;

    NSString *mpvBin = nil;
    if ([[NSFileManager defaultManager] isExecutableFileAtPath: @"/usr/bin/mpv"]) {
        mpvBin = @"/usr/bin/mpv";
    } else if ([[NSFileManager defaultManager] isExecutableFileAtPath: @"/usr/local/bin/mpv"]) {
        mpvBin = @"/usr/local/bin/mpv";
    }
    if (!mpvBin) {
        [mainWin setTitle: [NSString stringWithFormat: @"%@ — mpv not found", PUNTAL(@"Player", @"Player")]];
        return;
    }

    [self ensureVideoChildWindow];
    if (videoXid == None) return;

    if (![self _resolveAndValidateRuntimePaths]) {
        NSString *errMsg = PUNTAL(@"PlayerIPCError", @"Media player cannot start: runtime IPC socket path is unavailable or too long.");
        puntaLog(@"PuntaPlayer", @"ERROR: %@", errMsg);
        [mainWin setTitle: [NSString stringWithFormat: @"%@ — %@", PUNTAL(@"Player", @"Player"), errMsg]];
        [stageView setShowBigPlay: NO];
        [stageView setCoverImage: nil title: PUNTAL(@"Player", @"Player") subtitle: errMsg];
        if (!ipcErrorShown) {
            ipcErrorShown = YES;
            puntaNotify(PUNTAL(@"Player", @"Player"), errMsg);
        }
        return;
    }
    ipcErrorShown = NO;

    unlink([ipcSockPath UTF8String]);

    mpvTask = [[NSTask alloc] init];
    [mpvTask setLaunchPath: mpvBin];
    [mpvTask setArguments: [NSArray arrayWithObjects:
        @"--idle=yes",
        @"--no-terminal",
        @"--keep-open=yes",
        @"--force-window=yes",
        @"--osc=no",
        @"--osd-bar=no",
        @"--osd-level=0",
        @"--no-input-default-bindings",
        @"--no-input-cursor",
        @"--input-vo-keyboard=no",
        @"--vo=x11",
        @"--hwdec=no",
        @"--ao=pulse,pipewire,alsa",
        [NSString stringWithFormat: @"--wid=%lu", (unsigned long)videoXid],
        [NSString stringWithFormat: @"--input-ipc-server=%@", ipcSockPath],
        nil]];
    [mpvTask launch];

    int i;
    for (i = 0; i < 40; i++) {
        if ([[NSFileManager defaultManager] fileExistsAtPath: ipcSockPath]) break;
        usleep(50000);
    }
}

- (NSString *) _playlistsDir
{
    return puntaUserLibraryDir(@"Player/Playlists");
}

- (void) _reloadPlaylistUI
{
    if (playlistView) {
        [playlistView setItems: playlist playingIndex: playlistIdx selectedIndex: playlistIdx];
    }
}

- (void) _refreshSavedPlaylistsPopup
{
    if (!savedListsPopup) return;
    [savedListsPopup removeAllItems];
    [savedListsPopup addItemWithTitle: PUNTAL(@"SavedPlaylistsPlaceholder", @"Saved Playlists...")];
    NSArray *files = [[NSFileManager defaultManager] directoryContentsAtPath: [self _playlistsDir]];
    NSUInteger i;
    for (i = 0; i < [files count]; i++) {
        NSString *fn = [files objectAtIndex: i];
        if ([[fn lowercaseString] hasSuffix: @".m3u"]) {
            [savedListsPopup addItemWithTitle: [fn stringByDeletingPathExtension]];
        }
    }
}

- (void) playlistDividerDraggedToWindowX: (NSNumber *)xNum
{
    if (!mainWin || !playlistVisible || isFullscreen) return;
    CGFloat winW = [[mainWin contentView] bounds].size.width;
    CGFloat maxW = MIN(420.0, MAX(170.0, winW - 240.0));
    CGFloat newW = winW - (CGFloat)[xNum doubleValue];
    if (newW < 170.0) newW = 170.0;
    if (newW > maxW) newW = maxW;
    CGFloat rounded = floor(newW);
    if (fabs(rounded - playlistWidth) < 1.0) return;
    playlistWidth = rounded;
    [self syncVideoWindowFrame];
}

- (void) playlistDividerFinishedDrag
{
    [[NSUserDefaults standardUserDefaults] setInteger: (NSInteger)playlistWidth forKey: @"PuntaPlayerPlaylistWidth"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void) syncVideoWindowFrame
{
    if (!mainWin) return;
    NSView *cv = [mainWin contentView];
    NSRect cr = [cv bounds];
    CGFloat barH = (isFullscreen && !fsControlsVisible) ? 0.0 : 52.0;
    BOOL showPL = (playlistVisible && !isFullscreen && cr.size.width > 380.0);
    CGFloat divW = showPL ? 6.0 : 0.0;
    CGFloat plW = showPL ? MIN(playlistWidth, cr.size.width - 220.0) : 0.0;
    if (showPL && plW < 170.0) plW = 170.0;
    CGFloat stageW = MAX(100.0, cr.size.width - plW - divW);
    CGFloat stageH = MAX(40.0, cr.size.height - barH);
    CGFloat plH = MAX(40.0, cr.size.height - 52.0);

    [stageView setFrame: NSMakeRect(0, barH, stageW, stageH)];
    if (plDivider) {
        [plDivider setHidden: !showPL];
        if (showPL) {
            [plDivider setFrame: NSMakeRect(stageW, 52.0, divW, plH)];
        }
    }
    if (playlistPanel) {
        [playlistPanel setHidden: !showPL];
        if (showPL) {
            [playlistPanel setFrame: NSMakeRect(stageW + divW, 52.0, plW, plH)];
            if (savedListsPopup) {
                [savedListsPopup setFrame: NSMakeRect(8, plH - 32.0, MAX(40.0, plW - 16.0), 24.0)];
            }
            if (playlistScroll) {
                [playlistScroll setFrame: NSMakeRect(0, 36.0, plW, MAX(40.0, plH - 74.0))];
                [playlistScroll tile];
            }
            if (addPlBtn)  [addPlBtn setFrame: NSMakeRect(8, 6, 30, 24)];
            if (remPlBtn)  [remPlBtn setFrame: NSMakeRect(42, 6, 30, 24)];
            if (savePlBtn) [savePlBtn setFrame: NSMakeRect(MAX(78.0, plW - 86.0), 6, 78, 24)];
            [self _reloadPlaylistUI];
            [playlistPanel setNeedsDisplay: YES];
            if (savedListsPopup) [savedListsPopup setNeedsDisplay: YES];
            if (playlistScroll)  [playlistScroll setNeedsDisplay: YES];
            if (addPlBtn)  [addPlBtn setNeedsDisplay: YES];
            if (remPlBtn)  [remPlBtn setNeedsDisplay: YES];
            if (savePlBtn) [savePlBtn setNeedsDisplay: YES];
        }
    }
    [stageView setNeedsDisplay: YES];
    if (plDivider) [plDivider setNeedsDisplay: YES];
    [cv setNeedsDisplay: YES];
    [mainWin invalidateCursorRectsForView: plDivider];
    [mainWin displayIfNeeded];

    if (xDpy && videoXid != None) {
        unsigned int vw = (stageW > 100) ? (unsigned int)stageW : 100;
        unsigned int vh = (stageH > 40) ? (unsigned int)stageH : 80;
        XMoveResizeWindow(xDpy, videoXid, 0, 0, vw, vh);
        XFlush(xDpy);
    }
}

- (void) _loadCoverAndMetaForPath: (NSString *)path
{
    NSImage *cov = nil;
    NSFileManager *fm = [NSFileManager defaultManager];
    if (coverTmpPath && [coverTmpPath length] > 0) {
        unlink([coverTmpPath UTF8String]);
        /* Try extracting embedded album art via ffmpeg */
        NSString *cmd = [NSString stringWithFormat:
            @"ffmpeg -y -v error -i %@ -an -vcodec png -frames:v 1 %@ >/dev/null 2>&1",
            puntaShellQuote(path), puntaShellQuote(coverTmpPath)];
        if (system([cmd UTF8String]) == 0 && [fm fileExistsAtPath: coverTmpPath]) {
            cov = [[[NSImage alloc] initWithContentsOfFile: coverTmpPath] autorelease];
        }
    }
    /* Fallback: folder cover image */
    if (!cov) {
        NSString *dir = [path stringByDeletingLastPathComponent];
        NSArray *cands = [NSArray arrayWithObjects: @"cover.jpg", @"cover.png", @"folder.jpg", @"front.jpg", @"Cover.jpg", @"Folder.jpg", nil];
        NSUInteger i;
        for (i = 0; i < [cands count]; i++) {
            NSString *cp = [dir stringByAppendingPathComponent: [cands objectAtIndex: i]];
            if ([fm fileExistsAtPath: cp]) {
                cov = [[[NSImage alloc] initWithContentsOfFile: cp] autorelease];
                if (cov) break;
            }
        }
    }
    NSString *title = [self queryMpvString: @"metadata/by-key/title"];
    if (!title || [title length] == 0) title = [[path lastPathComponent] stringByDeletingPathExtension];
    NSString *artist = [self queryMpvString: @"metadata/by-key/artist"];
    NSString *album  = [self queryMpvString: @"metadata/by-key/album"];
    NSString *sub = @"";
    if (artist && [artist length] > 0 && album && [album length] > 0) {
        sub = [NSString stringWithFormat: @"%@ — %@", artist, album];
    } else if (artist && [artist length] > 0) {
        sub = artist;
    } else if (album && [album length] > 0) {
        sub = album;
    }
    [stageView setCoverImage: cov title: title subtitle: sub];
}

- (void) _playFileAtPath: (NSString *)path addToPlaylist: (BOOL)addPL
{
    if (!path || ![[NSFileManager defaultManager] fileExistsAtPath: path]) return;
    if (addPL) {
        NSUInteger existing = [playlist indexOfObject: path];
        if (existing == NSNotFound) {
            [playlist addObject: path];
            playlistIdx = (NSInteger)[playlist count] - 1;
        } else {
            playlistIdx = (NSInteger)existing;
        }
        [self _reloadPlaylistUI];
    }

    ASSIGN(currentFile, path);
    isAudioOnly = puntaIsAudioFile(path);
    [stageView setShowBigPlay: NO];
    [self ensureVideoChildWindow];
    [self syncVideoWindowFrame];
    if (xDpy && videoXid != None) {
        if (isAudioOnly) {
            XUnmapWindow(xDpy, videoXid);
        } else {
            XMapRaised(xDpy, videoXid);
        }
        XFlush(xDpy);
    }
    [self ensureMpvRunning];
    if (!mpvTask || ![mpvTask isRunning] || !puntaValidateUnixSocketPath(ipcSockPath, NULL)) {
        isPaused = YES;
        [playBtn setKind: PuntaIconPlay];
        return;
    }

    NSString *esc = [path stringByReplacingOccurrencesOfString: @"\\" withString: @"\\\\"];
    esc = [esc stringByReplacingOccurrencesOfString: @"\"" withString: @"\\\""];
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"loadfile\", \"%@\", \"replace\"] }", esc] expectReply: NO];
    [self sendMpvCmd: @"{ \"command\": [\"set_property\", \"pause\", false] }" expectReply: NO];
    isPaused = NO;
    [playBtn setKind: PuntaIconPause];
    [stageView setAudioMode: isAudioOnly playing: YES];
    [mainWin setTitle: [NSString stringWithFormat: @"%@ — %@", PUNTAL(@"Player", @"Player"), [path lastPathComponent]]];
    if (isAudioOnly) {
        [self performSelector: @selector(_loadCoverAndMetaForPath:) withObject: path afterDelay: 0.25];
    } else {
        [stageView setCoverImage: nil title: @"" subtitle: @""];
    }
}

- (void) openMediaFile: (NSString *)path
{
    [self _playFileAtPath: path addToPlaylist: YES];
}

- (void) onOpen: (id)sender
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setAllowsMultipleSelection: YES];
    [op setCanChooseDirectories: NO];
    if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
        NSArray *files = [op filenames];
        [playlist removeAllObjects];
        [playlist addObjectsFromArray: files];
        playlistIdx = 0;
        [self _reloadPlaylistUI];
        if ([files count] > 1 && !playlistVisible) {
            playlistVisible = YES;
            [self syncVideoWindowFrame];
        }
        [self _playFileAtPath: [files objectAtIndex: 0] addToPlaylist: NO];
    }
}

- (void) onAddToPlaylist: (id)sender
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setAllowsMultipleSelection: YES];
    [op setCanChooseDirectories: NO];
    if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
        BOOL wasEmpty = ([playlist count] == 0);
        NSArray *files = [op filenames];
        NSUInteger i;
        for (i = 0; i < [files count]; i++) {
            NSString *f = [files objectAtIndex: i];
            if ([playlist indexOfObject: f] == NSNotFound) {
                [playlist addObject: f];
            }
        }
        [self _reloadPlaylistUI];
        if (!playlistVisible) {
            playlistVisible = YES;
            [self syncVideoWindowFrame];
        }
        if (wasEmpty && [playlist count] > 0) {
            playlistIdx = 0;
            [self _playFileAtPath: [playlist objectAtIndex: 0] addToPlaylist: NO];
        }
    }
}

- (void) onRemoveSelectedTrack: (id)sender
{
    NSInteger r = playlistView ? [playlistView selectedIndex] : -1;
    if (r < 0 || r >= (NSInteger)[playlist count]) return;
    [playlist removeObjectAtIndex: (NSUInteger)r];
    if (playlistIdx == r) {
        if ([playlist count] == 0) {
            playlistIdx = -1;
            [self onStop: nil];
        } else {
            if (playlistIdx >= (NSInteger)[playlist count]) playlistIdx = (NSInteger)[playlist count] - 1;
            [self _playFileAtPath: [playlist objectAtIndex: (NSUInteger)playlistIdx] addToPlaylist: NO];
        }
    } else if (r < playlistIdx) {
        playlistIdx--;
    }
    [self _reloadPlaylistUI];
}

- (void) _plDlgOK: (id)s     { [NSApp stopModalWithCode: NSOKButton]; }
- (void) _plDlgCancel: (id)s { [NSApp stopModalWithCode: NSCancelButton]; }

- (void) onSavePlaylist: (id)sender
{
    if ([playlist count] == 0) {
        NSRunAlertPanel(PUNTAL(@"SavePlaylistTitle", @"Save Playlist"),
                        PUNTAL(@"EmptyPlaylistHint", @"No tracks in playlist"),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return;
    }
    NSWindow *dlg = [[[NSWindow alloc]
        initWithContentRect: NSMakeRect(0, 0, 340, 126)
                  styleMask: NSTitledWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO] autorelease];
    [dlg setTitle: PUNTAL(@"SavePlaylistTitle", @"Save Playlist")];
    NSView *dcv = [dlg contentView];

    NSTextField *lbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 86, 308, 22)] autorelease];
    [lbl setStringValue: PUNTAL(@"PlaylistNamePrompt", @"Playlist name:")];
    [lbl setBezeled: NO]; [lbl setDrawsBackground: NO]; [lbl setEditable: NO];
    [dcv addSubview: lbl];

    NSTextField *tf = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 54, 308, 24)] autorelease];
    [tf setStringValue: PUNTAL(@"My Playlist", @"My Playlist")];
    [dcv addSubview: tf];

    NSButton *cb = [[[NSButton alloc] initWithFrame: NSMakeRect(148, 14, 84, 26)] autorelease];
    [cb setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [cb setTarget: self]; [cb setAction: @selector(_plDlgCancel:)];
    [dcv addSubview: cb];

    NSButton *ob = [[[NSButton alloc] initWithFrame: NSMakeRect(240, 14, 84, 26)] autorelease];
    [ob setTitle: PUNTAL(@"SaveBtn", @"Save")];
    [ob setKeyEquivalent: @"\r"];
    [ob setTarget: self]; [ob setAction: @selector(_plDlgOK:)];
    [dcv addSubview: ob];

    [dlg center];
    [dlg makeFirstResponder: tf];
    NSInteger res = [NSApp runModalForWindow: dlg];
    NSString *name = (res == NSOKButton)
        ? [[tf stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]]
        : nil;
    [dlg orderOut: nil];
    if (!name || [name length] == 0) return;

    name = [name stringByReplacingOccurrencesOfString: @"/" withString: @"-"];
    NSString *dst = [[self _playlistsDir] stringByAppendingPathComponent: [name stringByAppendingString: @".m3u"]];
    NSMutableString *m3u = [NSMutableString stringWithString: @"#EXTM3U\n"];
    NSUInteger i;
    for (i = 0; i < [playlist count]; i++) {
        [m3u appendFormat: @"%@\n", [playlist objectAtIndex: i]];
    }
    [m3u writeToFile: dst atomically: YES encoding: NSUTF8StringEncoding error: NULL];
    [self _refreshSavedPlaylistsPopup];
    [savedListsPopup selectItemWithTitle: name];
}

- (void) onSelectSavedPlaylist: (id)sender
{
    NSInteger idx = [savedListsPopup indexOfSelectedItem];
    if (idx <= 0) return;
    NSString *name = [savedListsPopup titleOfSelectedItem];
    NSString *src = [[self _playlistsDir] stringByAppendingPathComponent: [name stringByAppendingString: @".m3u"]];
    NSString *txt = [NSString stringWithContentsOfFile: src encoding: NSUTF8StringEncoding error: NULL];
    if (!txt) return;
    NSArray *lines = [txt componentsSeparatedByString: @"\n"];
    NSMutableArray *loaded = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSUInteger i;
    for (i = 0; i < [lines count]; i++) {
        NSString *ln = [[lines objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([ln length] == 0 || [ln hasPrefix: @"#"]) continue;
        if ([fm fileExistsAtPath: ln]) [loaded addObject: ln];
    }
    if ([loaded count] > 0) {
        [playlist removeAllObjects];
        [playlist addObjectsFromArray: loaded];
        playlistIdx = 0;
        [self _reloadPlaylistUI];
        [self _playFileAtPath: [playlist objectAtIndex: 0] addToPlaylist: NO];
    }
}

- (void) onTogglePlaylist: (id)sender
{
    playlistVisible = !playlistVisible;
    if (playlistVisible) [self _refreshSavedPlaylistsPopup];
    [self syncVideoWindowFrame];
}

- (void) onPrevTrack: (id)sender
{
    if ([playlist count] <= 1) { [self onRewind: sender]; return; }
    if (playlistIdx > 0) playlistIdx--;
    else playlistIdx = (NSInteger)[playlist count] - 1;
    [self _reloadPlaylistUI];
    [self _playFileAtPath: [playlist objectAtIndex: (NSUInteger)playlistIdx] addToPlaylist: NO];
}

- (void) onNextTrack: (id)sender
{
    if ([playlist count] <= 1) { [self onForward: sender]; return; }
    if (playlistIdx + 1 < (NSInteger)[playlist count]) playlistIdx++;
    else playlistIdx = 0;
    [self _reloadPlaylistUI];
    [self _playFileAtPath: [playlist objectAtIndex: (NSUInteger)playlistIdx] addToPlaylist: NO];
}

- (void) onShowMediaInfo: (id)sender
{
    if (!currentFile) {
        NSRunAlertPanel(PUNTAL(@"MediaInfoTitle", @"Media Information"),
                        PUNTAL(@"NoMediaLoaded", @"No media file is currently loaded."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return;
    }
    NSString *vCodec = [self queryMpvString: @"video-codec"] ?: @"—";
    NSString *aCodec = [self queryMpvString: @"audio-codec-name"] ?: @"—";
    double vw = [self queryMpvDouble: @"video-params/w"];
    double vh = [self queryMpvDouble: @"video-params/h"];
    double sr = [self queryMpvDouble: @"audio-params/samplerate"];
    NSString *artist = [self queryMpvString: @"metadata/by-key/artist"];
    NSString *album  = [self queryMpvString: @"metadata/by-key/album"];

    NSMutableString *info = [NSMutableString string];
    [info appendFormat: @"%@: %@\n", PUNTAL(@"FileLabel", @"File"), [currentFile lastPathComponent]];
    [info appendFormat: @"%@: %@\n", PUNTAL(@"DurationLabel", @"Duration"), puntaFmtTime(durationSecs)];
    if (artist && [artist length] > 0) [info appendFormat: @"%@: %@\n", PUNTAL(@"ArtistLabel", @"Artist"), artist];
    if (album && [album length] > 0)   [info appendFormat: @"%@: %@\n", PUNTAL(@"AlbumLabel", @"Album"), album];
    if (vw > 0 && vh > 0) {
        [info appendFormat: @"%@: %.0fx%.0f (%@)\n", PUNTAL(@"VideoLabel", @"Video"), vw, vh, vCodec];
    }
    if (sr > 0) {
        [info appendFormat: @"%@: %@ (%.0f Hz)", PUNTAL(@"AudioLabel", @"Audio"), aCodec, sr];
    } else {
        [info appendFormat: @"%@: %@", PUNTAL(@"AudioLabel", @"Audio"), aCodec];
    }
    NSRunAlertPanel(PUNTAL(@"MediaInfoTitle", @"Media Information"), info, PUNTAL(@"OK", @"OK"), nil, nil);
}

- (void) onEscapeKey
{
    if (isFullscreen) [self onFullscreen: nil];
}

- (void) onPlayPause: (id)sender
{
    if (!currentFile) {
        [self onOpen: nil];
        return;
    }
    isPaused = !isPaused;
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"set_property\", \"pause\", %@] }",
                       isPaused ? @"true" : @"false"]
         expectReply: NO];
    [playBtn setKind: (isPaused ? PuntaIconPlay : PuntaIconPause)];
    [stageView setAudioMode: isAudioOnly playing: !isPaused];
}

- (void) onStop: (id)sender
{
    [self sendMpvCmd: @"{ \"command\": [\"stop\"] }" expectReply: NO];
    isPaused = YES;
    isAudioOnly = NO;
    [playBtn setKind: PuntaIconPlay];
    [seekBar setFraction: 0.0];
    [timeLabel setStringValue: @"00:00 / 00:00"];
    if (xDpy && videoXid != None) {
        XUnmapWindow(xDpy, videoXid);
        XFlush(xDpy);
    }
    [stageView setAudioMode: NO playing: NO];
    [stageView setShowBigPlay: YES];
}

- (void) onRewind: (id)sender
{
    [self sendMpvCmd: @"{ \"command\": [\"seek\", -10, \"relative\"] }" expectReply: NO];
}

- (void) onForward: (id)sender
{
    [self sendMpvCmd: @"{ \"command\": [\"seek\", 10, \"relative\"] }" expectReply: NO];
}

- (void) onSeek: (id)sender
{
    if (durationSecs <= 0) return;
    double target = [seekBar fraction] * durationSecs;
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"seek\", %.2f, \"absolute\"] }", target]
         expectReply: NO];
}

- (void) onVolume: (id)sender
{
    int v = (int)([volBar fraction] * 100.0);
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"set_property\", \"volume\", %d] }", v]
         expectReply: NO];
}

- (void) onMute: (id)sender
{
    isMuted = !isMuted;
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"set_property\", \"mute\", %@] }",
                       isMuted ? @"true" : @"false"]
         expectReply: NO];
    [muteBtn setKind: (isMuted ? PuntaIconMuted : PuntaIconVolume)];
}

- (void) onFullscreen: (id)sender
{
    if (!xDpy) xDpy = XOpenDisplay(NULL);
    Window mw = puntaResolveX11Window(xDpy, mainWin);
    if (xDpy && mw != None) {
        isFullscreen = !isFullscreen;
        fsControlsVisible = !isFullscreen;
        fsLastHoverTime = [NSDate timeIntervalSinceReferenceDate];
        Atom wmState = XInternAtom(xDpy, "_NET_WM_STATE", False);
        Atom fsAtom  = XInternAtom(xDpy, "_NET_WM_STATE_FULLSCREEN", False);
        XEvent ev;
        memset(&ev, 0, sizeof(ev));
        ev.xclient.type = ClientMessage;
        ev.xclient.window = mw;
        ev.xclient.message_type = wmState;
        ev.xclient.format = 32;
        ev.xclient.data.l[0] = isFullscreen ? 1 : 0; /* _NET_WM_STATE_ADD / REMOVE */
        ev.xclient.data.l[1] = (long)fsAtom;
        ev.xclient.data.l[2] = 0;
        ev.xclient.data.l[3] = 1;
        XSendEvent(xDpy, DefaultRootWindow(xDpy), False,
                   SubstructureRedirectMask | SubstructureNotifyMask, &ev);
        XFlush(xDpy);
        [self performSelector: @selector(syncVideoWindowFrame) withObject: nil afterDelay: 0.08];
        return;
    }
    if (!isFullscreen) {
        savedWinFrame = [mainWin frame];
        NSRect sr = puntaLiveScreenFrame();
        [mainWin setFrame: NSMakeRect(sr.origin.x, sr.origin.y, sr.size.width, sr.size.height) display: YES];
        isFullscreen = YES;
        fsControlsVisible = NO;
    } else {
        [mainWin setFrame: savedWinFrame display: YES];
        isFullscreen = NO;
        fsControlsVisible = YES;
    }
    [self syncVideoWindowFrame];
}

- (void) onVizAndXEventTick: (NSTimer *)t
{
    if (xDpy && videoXid != None) {
        while (XPending(xDpy) > 0) {
            XEvent xev;
            XNextEvent(xDpy, &xev);
            if (xev.type == ButtonPress && xev.xbutton.button == 1) {
                [NSApp activateIgnoringOtherApps: YES];
                [mainWin makeKeyAndOrderFront: nil];
                NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
                if ((now - lastVideoClickTime) < 0.35) {
                    lastVideoClickTime = 0.0;
                    [self onFullscreen: nil];
                } else {
                    lastVideoClickTime = now;
                    [self onPlayPause: nil];
                }
            } else if (xev.type == KeyPress) {
                KeySym ks = XLookupKeysym(&xev.xkey, 0);
                if (ks == XK_space) {
                    [self onPlayPause: nil];
                } else if (ks == XK_Escape) {
                    [self onEscapeKey];
                } else if (ks == XK_f || ks == XK_F) {
                    [self onFullscreen: nil];
                } else if (ks == XK_Left) {
                    [self onRewind: nil];
                } else if (ks == XK_Right) {
                    [self onForward: nil];
                }
            }
        }
    }
    if (isAudioOnly) {
        [stageView stepVisualizer];
    }
}

- (void) onPollTick: (NSTimer *)t
{
    if (isFullscreen) {
        NSPoint mp = [NSEvent mouseLocation];
        NSRect wf = [mainWin frame];
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        BOOL nearBottom = (mp.y <= wf.origin.y + 64.0 &&
                           mp.x >= wf.origin.x && mp.x <= NSMaxX(wf));
        if (nearBottom) {
            fsLastHoverTime = now;
            if (!fsControlsVisible) {
                fsControlsVisible = YES;
                [self syncVideoWindowFrame];
            }
        } else if (fsControlsVisible && (now - fsLastHoverTime) >= 2.0) {
            fsControlsVisible = NO;
            [self syncVideoWindowFrame];
        }
    }
    if (!mpvTask || ![mpvTask isRunning] || !currentFile) return;
    double d = [self queryMpvDouble: @"duration"];
    double p = [self queryMpvDouble: @"time-pos"];
    if (d > 0) durationSecs = d;
    if (p >= 0) posSecs = p;
    if (durationSecs > 0) {
        [seekBar setFraction: (posSecs / durationSecs)];
        [timeLabel setStringValue: [NSString stringWithFormat: @"%@ / %@", puntaFmtTime(posSecs), puntaFmtTime(durationSecs)]];
    }
    if (!isPaused && [playlist count] > 1 && [self queryMpvBool: @"eof-reached"]) {
        if (playlistIdx + 1 < (NSInteger)[playlist count]) {
            [self onNextTrack: nil];
        }
    }
}

- (void) setupMenu
{
    NSString *appTitle = PUNTAL(@"Player", @"Player");
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: appTitle] autorelease];

    NSMenuItem *appItem = [mainMenu addItemWithTitle: appTitle action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: appTitle] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Info Panel...", @"Info Panel...") action: @selector(orderFrontStandardInfoPanel:) keyEquivalent: @""];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), appTitle] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];

    NSMenuItem *fileItem = [mainMenu addItemWithTitle: PUNTAL(@"File", @"File") action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"File", @"File")] autorelease];
    [[fileMenu addItemWithTitle: PUNTAL(@"OpenMedia", @"Open Media...") action: @selector(onOpen:) keyEquivalent: @"o"] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"AddToPlaylist", @"Add to Playlist...") action: @selector(onAddToPlaylist:) keyEquivalent: @"O"] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"SavePlaylistMenu", @"Save Playlist...") action: @selector(onSavePlaylist:) keyEquivalent: @"s"] setTarget: self];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [[fileMenu addItemWithTitle: PUNTAL(@"MediaInfoMenu", @"Media Information...") action: @selector(onShowMediaInfo:) keyEquivalent: @"i"] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"TogglePlaylist", @"Show / Hide Playlist") action: @selector(onTogglePlaylist:) keyEquivalent: @"l"] setTarget: self];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [fileMenu addItemWithTitle: PUNTAL(@"Close Window", @"Close Window") action: @selector(performClose:) keyEquivalent: @"w"];
    [fileItem setSubmenu: fileMenu];

    NSMenuItem *playItem = [mainMenu addItemWithTitle: PUNTAL(@"Playback", @"Playback") action: NULL keyEquivalent: @""];
    NSMenu *playMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Playback", @"Playback")] autorelease];
    [[playMenu addItemWithTitle: PUNTAL(@"PlayPause", @"Play / Pause") action: @selector(onPlayPause:) keyEquivalent: @" "] setTarget: self];
    [[playMenu addItemWithTitle: PUNTAL(@"Stop", @"Stop") action: @selector(onStop:) keyEquivalent: @""] setTarget: self];
    [[playMenu addItemWithTitle: PUNTAL(@"PrevTrack", @"Previous Track") action: @selector(onPrevTrack:) keyEquivalent: @""] setTarget: self];
    [[playMenu addItemWithTitle: PUNTAL(@"NextTrack", @"Next Track") action: @selector(onNextTrack:) keyEquivalent: @""] setTarget: self];
    [playMenu addItem: [NSMenuItem separatorItem]];
    [[playMenu addItemWithTitle: PUNTAL(@"Rewind10s", @"Rewind 10s") action: @selector(onRewind:) keyEquivalent: @""] setTarget: self];
    [[playMenu addItemWithTitle: PUNTAL(@"Forward10s", @"Forward 10s") action: @selector(onForward:) keyEquivalent: @""] setTarget: self];
    [playMenu addItem: [NSMenuItem separatorItem]];
    [[playMenu addItemWithTitle: PUNTAL(@"Mute", @"Mute") action: @selector(onMute:) keyEquivalent: @"m"] setTarget: self];
    [[playMenu addItemWithTitle: PUNTAL(@"ToggleFullscreen", @"Toggle Fullscreen") action: @selector(onFullscreen:) keyEquivalent: @"f"] setTarget: self];
    [playItem setSubmenu: playMenu];

    [NSApp setMainMenu: mainMenu];
}

- (void) windowDidMove: (NSNotification *)n  { [self syncVideoWindowFrame]; }
- (void) windowDidResize: (NSNotification *)n { [self syncVideoWindowFrame]; }

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    [self openMediaFile: filename];
    return YES;
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
    [self setupMenu];

    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 680.0, h = 440.0;
    mainWin = [[PuntaPlayerWindow alloc]
        initWithContentRect: NSMakeRect(sr.origin.x + (sr.size.width - w) / 2.0,
                                        sr.origin.y + (sr.size.height - h) / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [mainWin setKeyHandler: self];
    [mainWin setTitle: PUNTAL(@"Player", @"Player")];
    [mainWin setReleasedWhenClosed: NO];
    [mainWin setMinSize: NSMakeSize(440, 280)];
    [mainWin setDelegate: (id)self];

    NSView *cv = [mainWin contentView];

    /* Koyu video sahnesi (ekranın üst kısmını tam kaplar, dosya yoksa ortada Play simgesi) */
    stageView = [[[PuntaStageView alloc] initWithFrame: NSMakeRect(0, 52, w, h - 52)] autorelease];
    [stageView setShowBigPlay: YES];
    [stageView setTarget: self action: @selector(onPlayPause:)];
    [stageView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [cv addSubview: stageView];

    /* Sürüklenebilir genişlik ayırıcı (6px) */
    plDivider = [[PuntaPlaylistDivider alloc] initWithFrame: NSMakeRect(w - playlistWidth - 6, 52, 6, h - 52)];
    [plDivider setDelegate: self];
    [plDivider setAutoresizingMask: NSViewMinXMargin | NSViewHeightSizable];
    [plDivider setHidden: YES];
    [cv addSubview: plDivider];

    /* Sağda estetik karanlık Oynatma Listesi paneli (kayıtlı listeler + parça listesi + alt araç çubuğu) */
    playlistPanel = [[PuntaDarkPanelView alloc] initWithFrame: NSMakeRect(w - playlistWidth, 52, playlistWidth, h - 52)];
    [playlistPanel setAutoresizingMask: NSViewNotSizable];
    [playlistPanel setHidden: YES];

    CGFloat pw = playlistWidth, ph = h - 52;

    savedListsPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(8, ph - 32, pw - 16, 24) pullsDown: NO] autorelease];
    [savedListsPopup setTarget: self];
    [savedListsPopup setAction: @selector(onSelectSavedPlaylist:)];
    [savedListsPopup setAutoresizingMask: NSViewNotSizable];
    [playlistPanel addSubview: savedListsPopup];
    [self _refreshSavedPlaylistsPopup];

    playlistScroll = [[NSScrollView alloc] initWithFrame: NSMakeRect(0, 36, pw, MAX(40.0, ph - 74.0))];
    [playlistScroll setHasVerticalScroller: YES];
    [playlistScroll setBorderType: NSNoBorder];
    [playlistScroll setDrawsBackground: YES];
    [playlistScroll setBackgroundColor: [NSColor colorWithCalibratedRed: 0.11 green: 0.12 blue: 0.15 alpha: 1.0]];
    [playlistScroll setAutoresizingMask: NSViewNotSizable];

    playlistView = [[[PuntaPlaylistListView alloc] initWithFrame: NSMakeRect(0, 0, pw - 16, MAX(40.0, ph - 74.0))] autorelease];
    [playlistView setTarget: self playAction: @selector(onPlaylistClick:)];
    [playlistView setAutoresizingMask: NSViewWidthSizable];
    [playlistScroll setDocumentView: playlistView];
    [playlistPanel addSubview: playlistScroll];

    addPlBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(8, 6, 30, 24)] autorelease];
    [addPlBtn setTitle: @"+"];
    [addPlBtn setTarget: self]; [addPlBtn setAction: @selector(onAddToPlaylist:)];
    [addPlBtn setAutoresizingMask: NSViewNotSizable];
    [playlistPanel addSubview: addPlBtn];

    remPlBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(42, 6, 30, 24)] autorelease];
    [remPlBtn setTitle: @"-"];
    [remPlBtn setTarget: self]; [remPlBtn setAction: @selector(onRemoveSelectedTrack:)];
    [remPlBtn setAutoresizingMask: NSViewNotSizable];
    [playlistPanel addSubview: remPlBtn];

    savePlBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(pw - 86, 6, 78, 24)] autorelease];
    [savePlBtn setTitle: PUNTAL(@"SaveBtn", @"Save")];
    [savePlBtn setTarget: self]; [savePlBtn setAction: @selector(onSavePlaylist:)];
    [savePlBtn setAutoresizingMask: NSViewNotSizable];
    [playlistPanel addSubview: savePlBtn];

    [cv addSubview: playlistPanel];

    /* Alt beyaz kontrol şeridi (40px) + üstünde tam genişlikte 12px ilerleme çubuğu */
    NSBox *ctrlBar = [[[NSBox alloc] initWithFrame: NSMakeRect(0, 0, w, 40)] autorelease];
    [ctrlBar setBoxType: NSBoxCustom];
    [ctrlBar setBorderType: NSNoBorder];
    [ctrlBar setFillColor: [NSColor whiteColor]];
    [ctrlBar setTitlePosition: NSNoTitle];
    [ctrlBar setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
    [cv addSubview: ctrlBar];

    seekBar = [[[PuntaFlatBar alloc] initWithFrame: NSMakeRect(0, 40, w, 12)] autorelease];
    [seekBar setVolumeMode: NO];
    [seekBar setFraction: 0.0];
    [seekBar setTarget: self action: @selector(onSeek:)];
    [seekBar setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
    [cv addSubview: seekBar];

    /* Sol simgesel kontrol grubu: |<   >   >|   Ses + Ses Çubuğu */
    PuntaMediaIconBtn *rewBtn = [[[PuntaMediaIconBtn alloc] initWithFrame: NSMakeRect(12, 6, 28, 28) kind: PuntaIconRewind] autorelease];
    [rewBtn setTarget: self action: @selector(onPrevTrack:)];
    [cv addSubview: rewBtn];

    playBtn = [[[PuntaMediaIconBtn alloc] initWithFrame: NSMakeRect(46, 6, 28, 28) kind: PuntaIconPlay] autorelease];
    [playBtn setTarget: self action: @selector(onPlayPause:)];
    [cv addSubview: playBtn];

    PuntaMediaIconBtn *fwdBtn = [[[PuntaMediaIconBtn alloc] initWithFrame: NSMakeRect(80, 6, 28, 28) kind: PuntaIconForward] autorelease];
    [fwdBtn setTarget: self action: @selector(onNextTrack:)];
    [cv addSubview: fwdBtn];

    muteBtn = [[[PuntaMediaIconBtn alloc] initWithFrame: NSMakeRect(124, 6, 28, 28) kind: PuntaIconVolume] autorelease];
    [muteBtn setTarget: self action: @selector(onMute:)];
    [cv addSubview: muteBtn];

    volBar = [[[PuntaFlatBar alloc] initWithFrame: NSMakeRect(156, 11, 76, 18)] autorelease];
    [volBar setVolumeMode: YES];
    [volBar setFraction: 0.85];
    [volBar setTarget: self action: @selector(onVolume:)];
    [cv addSubview: volBar];

    /* Sağ grup: Süre + Bilgi + Oynatma Listesi + Dosya Aç + Tam Ekran */
    timeLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(w - 248, 11, 108, 18)] autorelease];
    [timeLabel setBezeled: NO]; [timeLabel setDrawsBackground: NO];
    [timeLabel setEditable: NO]; [timeLabel setSelectable: NO];
    [timeLabel setAlignment: NSRightTextAlignment];
    [timeLabel setFont: [NSFont systemFontOfSize: 11.5]];
    [timeLabel setTextColor: [NSColor colorWithCalibratedWhite: 0.22 alpha: 1.0]];
    [timeLabel setStringValue: @"00:00 / 00:00"];
    [timeLabel setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [cv addSubview: timeLabel];

    PuntaMediaIconBtn *infoBtn = [[[PuntaMediaIconBtn alloc] initWithFrame: NSMakeRect(w - 132, 6, 28, 28) kind: PuntaIconInfo] autorelease];
    [infoBtn setTarget: self action: @selector(onShowMediaInfo:)];
    [infoBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [cv addSubview: infoBtn];

    PuntaMediaIconBtn *plBtn = [[[PuntaMediaIconBtn alloc] initWithFrame: NSMakeRect(w - 100, 6, 28, 28) kind: PuntaIconPlaylist] autorelease];
    [plBtn setTarget: self action: @selector(onTogglePlaylist:)];
    [plBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [cv addSubview: plBtn];

    PuntaMediaIconBtn *openBtn = [[[PuntaMediaIconBtn alloc] initWithFrame: NSMakeRect(w - 68, 6, 28, 28) kind: PuntaIconOpen] autorelease];
    [openBtn setTarget: self action: @selector(onOpen:)];
    [openBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [cv addSubview: openBtn];

    PuntaMediaIconBtn *fsBtn = [[[PuntaMediaIconBtn alloc] initWithFrame: NSMakeRect(w - 36, 6, 28, 28) kind: PuntaIconFullscreen] autorelease];
    [fsBtn setTarget: self action: @selector(onFullscreen:)];
    [fsBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [cv addSubview: fsBtn];

    [mainWin makeKeyAndOrderFront: nil];
    [self ensureVideoChildWindow];

    pollTimer = [NSTimer scheduledTimerWithTimeInterval: 0.4
                                                 target: self
                                               selector: @selector(onPollTick:)
                                               userInfo: nil
                                                repeats: YES];
    vizTimer = [NSTimer scheduledTimerWithTimeInterval: 0.08
                                                target: self
                                              selector: @selector(onVizAndXEventTick:)
                                              userInfo: nil
                                               repeats: YES];

    NSArray *args = [[NSProcessInfo processInfo] arguments];
    if ([args count] > 1) {
        NSMutableArray *initFiles = [NSMutableArray array];
        NSUInteger ai;
        for (ai = 1; ai < [args count]; ai++) {
            NSString *arg = [args objectAtIndex: ai];
            if (![arg hasPrefix: @"-"] && [[NSFileManager defaultManager] fileExistsAtPath: arg]) {
                [initFiles addObject: arg];
            }
        }
        if ([initFiles count] > 0) {
            [playlist addObjectsFromArray: initFiles];
            playlistIdx = 0;
            [self _reloadPlaylistUI];
            if ([initFiles count] > 1) {
                playlistVisible = YES;
                [self syncVideoWindowFrame];
            }
            [self _playFileAtPath: [initFiles objectAtIndex: 0] addToPlaylist: NO];
        }
    }
}

- (void) onPlaylistClick: (NSNumber *)rowNum
{
    NSInteger r = [rowNum integerValue];
    if (r >= 0 && r < (NSInteger)[playlist count] && r != playlistIdx) {
        playlistIdx = r;
        [self _reloadPlaylistUI];
        [self _playFileAtPath: [playlist objectAtIndex: (NSUInteger)r] addToPlaylist: NO];
    }
}

- (void) actionNewWindow: (id)sender
{
    if (mainWin) {
        [NSApp activateIgnoringOtherApps: YES];
        [mainWin makeKeyAndOrderFront: nil];
    }
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)app { return NO; }

@end

int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaPlayer");
    [NSApplication sharedApplication];
    PuntaPlayerApp *app = [[PuntaPlayerApp alloc] init];
    [NSApp setDelegate: app];
    [NSApp run];
    [pool release];
    return 0;
}
