#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaToolbar.h"
#import "PuntaCEFBridge.h"

#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <math.h>
#include <unistd.h>

#define TOOLBAR_HEIGHT  36.0
#define BMBAR_HEIGHT    24.0
#define TABBAR_HEIGHT   26.0
#define FINDBAR_HEIGHT  28.0
#define HEADER_HEIGHT   (TOOLBAR_HEIGHT + BMBAR_HEIGHT + TABBAR_HEIGHT)
#define HOME_URL        @"https://duckduckgo.com"

static NSString *puntaWebHomeURL(void)
{
    NSString *h = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWebHomePage"];
    return (h && [h length] > 0) ? h : HOME_URL;
}

static NSString *puntaWebDownloadDir(void)
{
    NSString *d = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWebDownloadDir"];
    if (!d || [d length] == 0) {
        d = [NSHomeDirectory() stringByAppendingPathComponent: @"Downloads"];
    }
    [[NSFileManager defaultManager] createDirectoryAtPath: d
                              withIntermediateDirectories: YES
                                               attributes: nil
                                                    error: NULL];
    return d;
}

static NSString *puntaWebPrefsDir(void)
{
    return puntaUserLibraryDir(@"Preferences");
}

static NSString *puntaWebCacheDir(void)
{
    return puntaUserLibraryDir(@"Caches/PuntaWeb");
}

static unsigned int puntaSystemRAMMB(void)
{
    static unsigned int cachedMB = 0;
    if (cachedMB == 0) {
        long pages = sysconf(_SC_PHYS_PAGES);
        long pageSz = sysconf(_SC_PAGE_SIZE);
        cachedMB = 2048;
        if (pages > 0 && pageSz > 0) {
            unsigned long long bytes = (unsigned long long)pages * (unsigned long long)pageSz;
            cachedMB = (unsigned int)(bytes / (1024ULL * 1024ULL));
            if (cachedMB < 128) cachedMB = 512;
        }
    }
    return cachedMB;
}

/* ============================================================================
 * PuntaTabBarView: Modernize System 7 Sekme Şeridi + İlerleme Çubuğu
 * ============================================================================ */
@protocol PuntaTabBarDelegate
- (void) tabBarDidSelectIndex: (NSUInteger)index;
- (void) tabBarDidCloseIndex: (NSUInteger)index;
- (void) tabBarDidRequestNewTab;
@end

@interface PuntaTabBarView : NSView
{
    NSArray    *tabs;
    NSUInteger  activeIndex;
    double      progress;
    id          delegate;
}
- (void) setDelegate: (id)del;
- (void) setTabs: (NSArray *)list activeIndex: (NSUInteger)idx progress: (double)prog;
@end

@implementation PuntaTabBarView

- (void) setDelegate: (id)del { delegate = del; }

- (void) setTabs: (NSArray *)list activeIndex: (NSUInteger)idx progress: (double)prog
{
    ASSIGN(tabs, list);
    activeIndex = idx;
    progress = prog;
    [self setNeedsDisplay: YES];
}

- (void) dealloc
{
    RELEASE(tabs);
    [super dealloc];
}

- (CGFloat) _tabWidth
{
    NSUInteger count = [tabs count];
    if (count == 0) return 140.0;
    CGFloat avail = [self bounds].size.width - 34.0;
    CGFloat w = avail / (CGFloat)count;
    if (w > 180.0) w = 180.0;
    if (w < 80.0)  w = 80.0;
    return w;
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];

    /* Sekme barı arka planı (Flat-Platinum) */
    [puntaColorTabBarBg() setFill];
    NSRectFill(b);

    /* Alt ince ayırıcı */
    [puntaColorHairline() setFill];
    NSRectFill(NSMakeRect(0.0, 0.0, b.size.width, 1.0));

    CGFloat tw = [self _tabWidth];
    NSUInteger i, count = [tabs count];

    NSDictionary *activeAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont boldSystemFontOfSize: 11.0], NSFontAttributeName,
        puntaColorTextPrimary(), NSForegroundColorAttributeName,
        nil];
    NSDictionary *idleAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.0], NSFontAttributeName,
        puntaColorTextSecondary(), NSForegroundColorAttributeName,
        nil];

    for (i = 0; i < count; i++) {
        PuntaWebView *wv = [tabs objectAtIndex: i];
        CGFloat x = 4.0 + (i * (tw + 2.0));
        NSRect tr = NSMakeRect(x, 1.0, tw, b.size.height - 3.0);

        if (i == activeIndex) {
            [puntaColorSurfaceBg() setFill];
            NSRectFill(NSMakeRect(tr.origin.x, 0.0, tr.size.width, tr.size.height + 1.0));
            [puntaColorBorder() setFill];
            NSRectFill(NSMakeRect(tr.origin.x, 0.0, 1.0, tr.size.height + 1.0));
            NSRectFill(NSMakeRect(NSMaxX(tr) - 1.0, 0.0, 1.0, tr.size.height + 1.0));
            [puntaAccentColor(1.0) setFill];
            NSRectFill(NSMakeRect(tr.origin.x, NSMaxY(tr) - 1.0, tr.size.width, 2.0));
        } else {
            [puntaColorTabInactiveBg() setFill];
            NSRectFill(tr);
            [puntaColorHairline() set];
            NSFrameRectWithWidth(tr, 1.0);
        }

        /* Sekme başlığı */
        NSString *t = [wv currentTitle];
        if (!t || [t length] == 0) t = PUNTAL(@"New Tab", @"New Tab");
        NSString *prefix = @"";
        if ([wv isPrivate]) prefix = @"[P] ";
        if ([wv isMuted])   prefix = [prefix stringByAppendingString: @"[M] "];
        NSString *fullT = [prefix stringByAppendingString: t];
        if ([fullT length] > 18) {
            fullT = [[fullT substringToIndex: 16] stringByAppendingString: @".."];
        }
        NSDictionary *attrs = (i == activeIndex) ? activeAttrs : idleAttrs;
        [fullT drawAtPoint: NSMakePoint(x + 8.0, 6.0) withAttributes: attrs];

        /* Kapatma '×' simgesi */
        [@"×" drawAtPoint: NSMakePoint(x + tw - 14.0, 6.0) withAttributes: idleAttrs];
    }

    /* Yeni Sekme '+' Butonu */
    CGFloat plusX = 4.0 + (count * (tw + 2.0)) + 2.0;
    NSRect plusRect = NSMakeRect(plusX, 3.0, 22.0, b.size.height - 6.0);
    [puntaColorTabInactiveBg() setFill];
    NSRectFill(plusRect);
    [puntaColorHairline() set];
    NSFrameRectWithWidth(plusRect, 1.0);
    [@"+" drawAtPoint: NSMakePoint(plusX + 7.0, 5.0) withAttributes: activeAttrs];

    /* İnce Canlı Vurgu Renkli Sayfa Yükleme İlerleme Çubuğu */
    if (progress > 0.01 && progress < 0.99) {
        [puntaAccentColor(1.0) setFill];
        NSRectFill(NSMakeRect(0.0, 0.0, b.size.width * (CGFloat)progress, 2.5));
    }
}

- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    CGFloat tw = [self _tabWidth];
    NSUInteger i, count = [tabs count];

    /* '+' Butonu kontrolü */
    CGFloat plusX = 4.0 + (count * (tw + 2.0)) + 2.0;
    if (pt.x >= plusX && pt.x <= plusX + 24.0) {
        if (delegate) [delegate tabBarDidRequestNewTab];
        return;
    }

    for (i = 0; i < count; i++) {
        CGFloat x = 4.0 + (i * (tw + 2.0));
        if (pt.x >= x && pt.x <= x + tw) {
            if (pt.x >= x + tw - 18.0 && count > 1) {
                if (delegate) [delegate tabBarDidCloseIndex: i];
            } else {
                if (delegate) [delegate tabBarDidSelectIndex: i];
            }
            return;
        }
    }
}

@end

/* ============================================================================
 * Simgesel Araç Çubuğu Düğmesi (PuntaWebToolBtn) & İndirme Açılır Paneli
 * ============================================================================ */
typedef enum {
    PuntaWebBtnBack = 0,
    PuntaWebBtnForward,
    PuntaWebBtnReload,
    PuntaWebBtnStop,
    PuntaWebBtnHome,
    PuntaWebBtnSecHTTPS,
    PuntaWebBtnSecHTTP,
    PuntaWebBtnSecLocal,
    PuntaWebBtnStarEmpty,
    PuntaWebBtnStarFilled,
    PuntaWebBtnGo,
    PuntaWebBtnSound,
    PuntaWebBtnMuted,
    PuntaWebBtnDownloads
} PuntaWebBtnKind;

static NSColor *puntaWebAccentColor(void)
{
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaDesktopColor"];
    if (!hex || ![hex hasPrefix: @"#"] || [hex length] != 7) {
        return [NSColor colorWithCalibratedRed: 0.22 green: 0.44 blue: 0.74 alpha: 1.0];
    }
    unsigned int ri = 0, gi = 0, bi = 0;
    sscanf([hex UTF8String] + 1, "%02x%02x%02x", &ri, &gi, &bi);
    CGFloat r = ri / 255.0, g = gi / 255.0, b = bi / 255.0;
    CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
    if (lum > 0.62) { CGFloat k = 0.58 / lum; r *= k; g *= k; b *= k; }
    else if (lum < 0.15) { r += 0.12; g += 0.12; b += 0.15; }
    return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1.0];
}

@interface PuntaWebToolBtn : NSView
{
    PuntaWebBtnKind kind;
    BOOL          pressed;
    double        dlProgress;
    NSInteger     dlActiveCount;
    id            target;
    SEL           action;
}
- (id) initWithFrame: (NSRect)f kind: (PuntaWebBtnKind)k target: (id)t action: (SEL)s;
- (void) setKind: (PuntaWebBtnKind)k;
- (void) setDownloadProgress: (double)prog activeCount: (NSInteger)cnt;
@end

@implementation PuntaWebToolBtn

- (id) initWithFrame: (NSRect)f kind: (PuntaWebBtnKind)k target: (id)t action: (SEL)s
{
    self = [super initWithFrame: f];
    if (self) {
        kind = k;
        target = t;
        action = s;
        dlProgress = 0.0;
        dlActiveCount = 0;
    }
    return self;
}

- (void) setKind: (PuntaWebBtnKind)k { kind = k; [self setNeedsDisplay: YES]; }

- (void) setDownloadProgress: (double)prog activeCount: (NSInteger)cnt
{
    dlProgress = prog;
    dlActiveCount = cnt;
    [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    NSRect pill = NSInsetRect(b, 0.5, 0.5);
    if (pressed) {
        NSBezierPath *bg = _puntaRoundRect(pill, PUNTA_RADIUS_CONTROL);
        [puntaColorControlPressedBg() setFill];
        [bg fill];
        [puntaColorBorder() setStroke];
        [bg setLineWidth: 1.0];
        [bg stroke];
    }

    CGFloat cx = NSMidX(b), cy = NSMidY(b);
    NSColor *fg = puntaColorTextPrimary();
    NSString *lucideName = nil;
    if (kind == PuntaWebBtnBack)         lucideName = @"back";
    else if (kind == PuntaWebBtnForward) lucideName = @"forward";
    else if (kind == PuntaWebBtnReload)  lucideName = @"reload";
    else if (kind == PuntaWebBtnStop)    lucideName = @"stop";
    else if (kind == PuntaWebBtnHome)    lucideName = @"home";
    else if (kind == PuntaWebBtnStarEmpty) lucideName = @"star";
    else if (kind == PuntaWebBtnDownloads && dlActiveCount <= 0) lucideName = @"downloads";

    if (lucideName) {
        NSFont *lf = puntaLucideFont(15.0);
        NSString *g = lf ? puntaLucideGlyph(lucideName) : nil;
        if (g) {
            NSDictionary *ga = [NSDictionary dictionaryWithObjectsAndKeys:
                lf, NSFontAttributeName, fg, NSForegroundColorAttributeName, nil];
            NSSize gsz = [g sizeWithAttributes: ga];
            [g drawAtPoint: NSMakePoint(floor((b.size.width - gsz.width) * 0.5),
                                        floor((b.size.height - gsz.height) * 0.5))
            withAttributes: ga];
            return;
        }
    }

    [fg setStroke];
    [fg setFill];

    if (kind == PuntaWebBtnBack) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p setLineWidth: 1.8]; [p setLineCapStyle: NSRoundLineCapStyle]; [p setLineJoinStyle: NSRoundLineJoinStyle];
        [p moveToPoint: NSMakePoint(cx + 3.0, cy + 5.0)];
        [p lineToPoint: NSMakePoint(cx - 3.0, cy)];
        [p lineToPoint: NSMakePoint(cx + 3.0, cy - 5.0)];
        [p stroke];
    } else if (kind == PuntaWebBtnForward) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p setLineWidth: 1.8]; [p setLineCapStyle: NSRoundLineCapStyle]; [p setLineJoinStyle: NSRoundLineJoinStyle];
        [p moveToPoint: NSMakePoint(cx - 3.0, cy + 5.0)];
        [p lineToPoint: NSMakePoint(cx + 3.0, cy)];
        [p lineToPoint: NSMakePoint(cx - 3.0, cy - 5.0)];
        [p stroke];
    } else if (kind == PuntaWebBtnReload) {
        NSBezierPath *arc = [NSBezierPath bezierPath];
        [arc setLineWidth: 1.6]; [arc setLineCapStyle: NSRoundLineCapStyle];
        [arc appendBezierPathWithArcWithCenter: NSMakePoint(cx, cy) radius: 5.2 startAngle: 55.0 endAngle: 335.0 clockwise: NO];
        [arc stroke];
        NSBezierPath *ah = [NSBezierPath bezierPath];
        [ah moveToPoint: NSMakePoint(cx + 2.0, cy + 6.5)];
        [ah lineToPoint: NSMakePoint(cx + 6.2, cy + 5.0)];
        [ah lineToPoint: NSMakePoint(cx + 3.2, cy + 1.8)];
        [ah closePath];
        [ah fill];
    } else if (kind == PuntaWebBtnStop) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p setLineWidth: 1.7]; [p setLineCapStyle: NSRoundLineCapStyle];
        [p moveToPoint: NSMakePoint(cx - 4.5, cy - 4.5)];
        [p lineToPoint: NSMakePoint(cx + 4.5, cy + 4.5)];
        [p moveToPoint: NSMakePoint(cx + 4.5, cy - 4.5)];
        [p lineToPoint: NSMakePoint(cx - 4.5, cy + 4.5)];
        [p stroke];
    } else if (kind == PuntaWebBtnHome) {
        NSBezierPath *roof = [NSBezierPath bezierPath];
        [roof setLineWidth: 1.5]; [roof setLineCapStyle: NSRoundLineCapStyle]; [roof setLineJoinStyle: NSRoundLineJoinStyle];
        [roof moveToPoint: NSMakePoint(cx - 6.5, cy + 0.5)];
        [roof lineToPoint: NSMakePoint(cx, cy + 6.0)];
        [roof lineToPoint: NSMakePoint(cx + 6.5, cy + 0.5)];
        [roof stroke];
        NSBezierPath *body = [NSBezierPath bezierPath];
        [body setLineWidth: 1.4]; [body setLineJoinStyle: NSRoundLineJoinStyle];
        [body moveToPoint: NSMakePoint(cx - 4.5, cy + 1.5)];
        [body lineToPoint: NSMakePoint(cx - 4.5, cy - 5.5)];
        [body lineToPoint: NSMakePoint(cx + 4.5, cy - 5.5)];
        [body lineToPoint: NSMakePoint(cx + 4.5, cy + 1.5)];
        [body stroke];
        NSRectFill(NSMakeRect(cx - 1.5, cy - 5.5, 3.0, 4.0));
    } else if (kind == PuntaWebBtnSecHTTPS || kind == PuntaWebBtnSecHTTP || kind == PuntaWebBtnSecLocal) {
        if (kind == PuntaWebBtnSecHTTPS) {
            [[NSColor colorWithCalibratedRed: 0.14 green: 0.56 blue: 0.28 alpha: 1.0] setFill];
            [[NSColor colorWithCalibratedRed: 0.14 green: 0.56 blue: 0.28 alpha: 1.0] setStroke];
            NSBezierPath *sh = [NSBezierPath bezierPath];
            [sh setLineWidth: 1.6];
            [sh appendBezierPathWithArcWithCenter: NSMakePoint(cx, cy + 2.0) radius: 3.2 startAngle: 0 endAngle: 180 clockwise: NO];
            [sh stroke];
            [[NSBezierPath bezierPathWithRoundedRect: NSMakeRect(cx - 5.0, cy - 5.5, 10.0, 7.5) xRadius: 1.5 yRadius: 1.5] fill];
        } else if (kind == PuntaWebBtnSecHTTP) {
            [[NSColor colorWithCalibratedRed: 0.78 green: 0.44 blue: 0.10 alpha: 1.0] setStroke];
            [[NSColor colorWithCalibratedRed: 0.78 green: 0.44 blue: 0.10 alpha: 1.0] setFill];
            NSBezierPath *tri = [NSBezierPath bezierPath];
            [tri setLineWidth: 1.5]; [tri setLineJoinStyle: NSRoundLineJoinStyle];
            [tri moveToPoint: NSMakePoint(cx, cy + 6.0)];
            [tri lineToPoint: NSMakePoint(cx - 6.0, cy - 5.0)];
            [tri lineToPoint: NSMakePoint(cx + 6.0, cy - 5.0)];
            [tri closePath];
            [tri stroke];
            NSRectFill(NSMakeRect(cx - 0.8, cy - 1.2, 1.6, 4.2));
            NSRectFill(NSMakeRect(cx - 0.8, cy - 3.6, 1.6, 1.6));
        } else {
            [[NSColor colorWithCalibratedWhite: 0.42 alpha: 1.0] setStroke];
            [[NSColor colorWithCalibratedWhite: 0.42 alpha: 1.0] setFill];
            NSBezierPath *cir = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(cx - 5.5, cy - 5.5, 11.0, 11.0)];
            [cir setLineWidth: 1.4];
            [cir stroke];
            NSRectFill(NSMakeRect(cx - 0.8, cy + 1.8, 1.6, 1.6));
            NSRectFill(NSMakeRect(cx - 0.8, cy - 3.6, 1.6, 4.2));
        }
    } else if (kind == PuntaWebBtnStarEmpty || kind == PuntaWebBtnStarFilled) {
        NSBezierPath *st = [NSBezierPath bezierPath];
        int i;
        for (i = 0; i < 10; i++) {
            double ang = (90.0 + i * 36.0) * 3.14159265 / 180.0;
            double rad = (i % 2 == 0) ? 6.2 : 2.7;
            NSPoint pt = NSMakePoint(cx + cos(ang) * rad, cy + sin(ang) * rad);
            if (i == 0) [st moveToPoint: pt];
            else [st lineToPoint: pt];
        }
        [st closePath];
        if (kind == PuntaWebBtnStarFilled) {
            [puntaWebAccentColor() setFill];
            [st fill];
        } else {
            [st setLineWidth: 1.3];
            [st stroke];
        }
    } else if (kind == PuntaWebBtnGo) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p setLineWidth: 1.8]; [p setLineCapStyle: NSRoundLineCapStyle]; [p setLineJoinStyle: NSRoundLineJoinStyle];
        [p moveToPoint: NSMakePoint(cx - 5.0, cy)];
        [p lineToPoint: NSMakePoint(cx + 4.5, cy)];
        [p moveToPoint: NSMakePoint(cx + 0.5, cy + 4.2)];
        [p lineToPoint: NSMakePoint(cx + 5.0, cy)];
        [p lineToPoint: NSMakePoint(cx + 0.5, cy - 4.2)];
        [p stroke];
    } else if (kind == PuntaWebBtnSound || kind == PuntaWebBtnMuted) {
        NSBezierPath *sp = [NSBezierPath bezierPath];
        [sp moveToPoint: NSMakePoint(cx - 6.0, cy - 2.2)];
        [sp lineToPoint: NSMakePoint(cx - 3.0, cy - 2.2)];
        [sp lineToPoint: NSMakePoint(cx + 0.5, cy - 5.2)];
        [sp lineToPoint: NSMakePoint(cx + 0.5, cy + 5.2)];
        [sp lineToPoint: NSMakePoint(cx - 3.0, cy + 2.2)];
        [sp lineToPoint: NSMakePoint(cx - 6.0, cy + 2.2)];
        [sp closePath];
        [sp fill];
        if (kind == PuntaWebBtnSound) {
            NSBezierPath *w1 = [NSBezierPath bezierPath];
            [w1 setLineWidth: 1.3];
            [w1 appendBezierPathWithArcWithCenter: NSMakePoint(cx + 1.0, cy) radius: 3.4 startAngle: -45 endAngle: 45];
            [w1 stroke];
            NSBezierPath *w2 = [NSBezierPath bezierPath];
            [w2 setLineWidth: 1.3];
            [w2 appendBezierPathWithArcWithCenter: NSMakePoint(cx + 1.0, cy) radius: 6.0 startAngle: -45 endAngle: 45];
            [w2 stroke];
        } else {
            [[NSColor colorWithCalibratedRed: 0.78 green: 0.18 blue: 0.18 alpha: 1.0] setStroke];
            NSBezierPath *x = [NSBezierPath bezierPath];
            [x setLineWidth: 1.6];
            [x moveToPoint: NSMakePoint(cx + 2.5, cy - 2.8)];
            [x lineToPoint: NSMakePoint(cx + 7.0, cy + 2.8)];
            [x moveToPoint: NSMakePoint(cx + 7.0, cy - 2.8)];
            [x lineToPoint: NSMakePoint(cx + 2.5, cy + 2.8)];
            [x stroke];
        }
    } else if (kind == PuntaWebBtnDownloads) {
        NSColor *ic = (dlActiveCount > 0) ? puntaWebAccentColor() : fg;
        [ic setStroke];
        [ic setFill];
        NSBezierPath *arr = [NSBezierPath bezierPath];
        [arr setLineWidth: 1.7]; [arr setLineCapStyle: NSRoundLineCapStyle]; [arr setLineJoinStyle: NSRoundLineJoinStyle];
        [arr moveToPoint: NSMakePoint(cx, cy + 5.8)];
        [arr lineToPoint: NSMakePoint(cx, cy - 2.2)];
        [arr moveToPoint: NSMakePoint(cx - 3.6, cy + 1.2)];
        [arr lineToPoint: NSMakePoint(cx, cy - 2.6)];
        [arr lineToPoint: NSMakePoint(cx + 3.6, cy + 1.2)];
        [arr stroke];
        NSBezierPath *tray = [NSBezierPath bezierPath];
        [tray setLineWidth: 1.5]; [tray setLineCapStyle: NSRoundLineCapStyle];
        [tray moveToPoint: NSMakePoint(cx - 5.5, cy - 3.2)];
        [tray lineToPoint: NSMakePoint(cx - 5.5, cy - 5.4)];
        [tray lineToPoint: NSMakePoint(cx + 5.5, cy - 5.4)];
        [tray lineToPoint: NSMakePoint(cx + 5.5, cy - 3.2)];
        [tray stroke];

        if (dlActiveCount > 0) {
            CGFloat pw = (b.size.width - 6.0) * MAX(0.08, MIN(1.0, dlProgress));
            [puntaWebAccentColor() setFill];
            NSRectFill(NSMakeRect(3.0, 2.0, pw, 2.5));
        }
    }
}

- (void) mouseDown: (NSEvent *)ev { pressed = YES; [self setNeedsDisplay: YES]; }
- (void) mouseUp: (NSEvent *)ev
{
    BOOL inside = NSPointInRect([self convertPoint: [ev locationInWindow] fromView: nil], [self bounds]);
    pressed = NO;
    [self setNeedsDisplay: YES];
    if (inside && target && action && [target respondsToSelector: action]) {
        [target performSelector: action withObject: self];
    }
}
@end

@interface PuntaWebPopoverWindow : NSWindow
@end

@implementation PuntaWebPopoverWindow
- (BOOL) canBecomeKeyWindow  { return YES; }
- (BOOL) canBecomeMainWindow { return NO; }
@end

@interface PuntaWebDownloadsPopoverView : NSView
{
    id delegate;
}
- (void) setDelegate: (id)d;
@end

@implementation PuntaWebDownloadsPopoverView
- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }
- (BOOL) acceptsFirstResponder { return YES; }
- (void) setDelegate: (id)d { delegate = d; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor whiteColor] setFill];
    NSRectFill(b);
    [[NSColor colorWithCalibratedWhite: 0.55 alpha: 1.0] setStroke];
    NSFrameRect(b);

    /* Başlık */
    [[NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(1, 1, b.size.width - 2, 28));
    [[NSColor colorWithCalibratedWhite: 0.82 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(1, 29, b.size.width - 2, 1));
    NSDictionary *hdrA = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont boldSystemFontOfSize: 11.5], NSFontAttributeName,
        [NSColor colorWithCalibratedWhite: 0.15 alpha: 1.0], NSForegroundColorAttributeName, nil];
    [PUNTAL(@"Downloads", @"Downloads") drawAtPoint: NSMakePoint(12, 7) withAttributes: hdrA];

    NSArray *dls = puntaCEFDownloadsList();
    NSUInteger cnt = dls ? MIN((NSUInteger)5, [dls count]) : 0;
    if (cnt == 0) {
        NSDictionary *ea = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.48 alpha: 1.0], NSForegroundColorAttributeName, nil];
        [PUNTAL(@"NoDownloadsMsg", @"No downloads") drawAtPoint: NSMakePoint(14, 48) withAttributes: ea];
    } else {
        NSDictionary *fnA = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 11.5], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSDictionary *stA = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 10.0], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.42 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSColor *acc = puntaWebAccentColor();
        NSUInteger i;
        for (i = 0; i < cnt; i++) {
            NSDictionary *d = [dls objectAtIndex: i];
            CGFloat ry = 32.0 + (CGFloat)i * 54.0;
            if (i > 0) {
                [[NSColor colorWithCalibratedWhite: 0.90 alpha: 1.0] setFill];
                NSRectFill(NSMakeRect(10, ry, b.size.width - 20, 1));
            }
            NSString *fn = [d objectForKey: @"filename"] ?: @"download";
            NSString *st = [d objectForKey: @"status"] ?: @"";
            double prog  = [[d objectForKey: @"progress"] doubleValue];
            long long recB = [[d objectForKey: @"receivedBytes"] longLongValue];
            long long totB = [[d objectForKey: @"totalBytes"] longLongValue];
            long long spdB = [[d objectForKey: @"speed"] longLongValue];
            BOOL isActive = ([st isEqualToString: @"Downloading"] || [st isEqualToString: @"Starting"]);
            BOOL isPaused = ([st isEqualToString: @"Paused"] || [st isEqualToString: @"Interrupted"]);

            NSString *dispFn = puntaTruncateMiddle(fn, b.size.width - 108.0, fnA);
            [dispFn drawAtPoint: NSMakePoint(12, ry + 6) withAttributes: fnA];

            NSString *stDisp = st;
            if (isActive) {
                NSString *base = [NSString stringWithFormat: PUNTAL(@"DownloadingPctFmt", @"Downloading — %d%%"), (int)(prog * 100.0)];
                if (totB > 0) {
                    NSString *spdStr = (spdB >= 1048576)
                        ? [NSString stringWithFormat: @"%.1f MB/s", (double)spdB / 1048576.0]
                        : [NSString stringWithFormat: @"%.0f KB/s", (double)spdB / 1024.0];
                    stDisp = [NSString stringWithFormat: @"%@ (%.1f/%.1f MB • %@)", base,
                              (double)recB / 1048576.0, (double)totB / 1048576.0, spdStr];
                } else if (recB > 0) {
                    stDisp = [NSString stringWithFormat: @"%@ (%.1f MB)", base, (double)recB / 1048576.0];
                } else {
                    stDisp = base;
                }
            } else if ([st isEqualToString: @"Paused"]) {
                stDisp = [NSString stringWithFormat: PUNTAL(@"PausedPctFmt", @"Paused — %d%%"), (int)(prog * 100.0)];
            } else if ([st isEqualToString: @"Interrupted"]) {
                stDisp = PUNTAL(@"Interrupted", @"Interrupted");
            } else if ([st isEqualToString: @"Completed"]) {
                stDisp = PUNTAL(@"Completed", @"Completed");
            } else if ([st isEqualToString: @"Cancelled"]) {
                stDisp = PUNTAL(@"Cancelled", @"Cancelled");
            }
            stDisp = puntaTruncateMiddle(stDisp, b.size.width - 108.0, stA);
            [stDisp drawAtPoint: NSMakePoint(12, ry + 23) withAttributes: stA];

            if (isActive || isPaused) {
                NSRect tr = NSMakeRect(12, ry + 41, b.size.width - 108.0, 4.5);
                [[NSColor colorWithCalibratedWhite: 0.86 alpha: 1.0] setFill];
                NSRectFill(tr);
                [(isPaused ? [NSColor colorWithCalibratedWhite: 0.55 alpha: 1.0] : acc) setFill];
                NSRectFill(NSMakeRect(tr.origin.x, tr.origin.y, tr.size.width * MAX(0.0, MIN(1.0, prog)), tr.size.height));
            }

            /* Sağdaki satır içi simge düğmeleri: [Duraklat/Devam] [İptal] veya [Klasör] */
            CGFloat btnY = ry + 14.0;
            if (isActive || isPaused) {
                /* Pause / Resume düğmesi (w - 86, 24x24) */
                NSRect pb = NSMakeRect(b.size.width - 86.0, btnY, 24.0, 24.0);
                [[NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0] setFill];
                [[NSBezierPath bezierPathWithRoundedRect: pb xRadius: 4 yRadius: 4] fill];
                [[NSColor colorWithCalibratedWhite: 0.78 alpha: 1.0] setStroke];
                [[NSBezierPath bezierPathWithRoundedRect: pb xRadius: 4 yRadius: 4] stroke];
                [[NSColor colorWithCalibratedWhite: 0.22 alpha: 1.0] setFill];
                if (isPaused) {
                    NSBezierPath *tri = [NSBezierPath bezierPath];
                    [tri moveToPoint: NSMakePoint(NSMidX(pb) - 3.5, NSMidY(pb) - 4.5)];
                    [tri lineToPoint: NSMakePoint(NSMidX(pb) + 4.5, NSMidY(pb))];
                    [tri lineToPoint: NSMakePoint(NSMidX(pb) - 3.5, NSMidY(pb) + 4.5)];
                    [tri closePath];
                    [tri fill];
                } else {
                    NSRectFill(NSMakeRect(NSMidX(pb) - 3.8, NSMidY(pb) - 4.5, 2.5, 9.0));
                    NSRectFill(NSMakeRect(NSMidX(pb) + 1.3, NSMidY(pb) - 4.5, 2.5, 9.0));
                }

                /* Cancel düğmesi (w - 58, 24x24) */
                NSRect cb = NSMakeRect(b.size.width - 58.0, btnY, 24.0, 24.0);
                [[NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0] setFill];
                [[NSBezierPath bezierPathWithRoundedRect: cb xRadius: 4 yRadius: 4] fill];
                [[NSColor colorWithCalibratedWhite: 0.78 alpha: 1.0] setStroke];
                [[NSBezierPath bezierPathWithRoundedRect: cb xRadius: 4 yRadius: 4] stroke];
                [[NSColor colorWithCalibratedRed: 0.76 green: 0.20 blue: 0.20 alpha: 1.0] setStroke];
                NSBezierPath *xp = [NSBezierPath bezierPath];
                [xp setLineWidth: 1.6];
                [xp moveToPoint: NSMakePoint(NSMidX(cb) - 4, NSMidY(cb) - 4)];
                [xp lineToPoint: NSMakePoint(NSMidX(cb) + 4, NSMidY(cb) + 4)];
                [xp moveToPoint: NSMakePoint(NSMidX(cb) + 4, NSMidY(cb) - 4)];
                [xp lineToPoint: NSMakePoint(NSMidX(cb) - 4, NSMidY(cb) + 4)];
                [xp stroke];
            }

            /* Klasör simgesi (w - 30, 24x24) — her satırda doğrudan klasöre git */
            NSRect fb = NSMakeRect(b.size.width - 30.0, btnY, 24.0, 24.0);
            [[NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0] setFill];
            [[NSBezierPath bezierPathWithRoundedRect: fb xRadius: 4 yRadius: 4] fill];
            [[NSColor colorWithCalibratedWhite: 0.78 alpha: 1.0] setStroke];
            [[NSBezierPath bezierPathWithRoundedRect: fb xRadius: 4 yRadius: 4] stroke];
            [[NSColor colorWithCalibratedWhite: 0.24 alpha: 1.0] setStroke];
            NSBezierPath *fld = [NSBezierPath bezierPath];
            [fld setLineWidth: 1.3];
            CGFloat fx = NSMidX(fb), fy = NSMidY(fb);
            [fld moveToPoint: NSMakePoint(fx - 5.5, fy + 4.0)];
            [fld lineToPoint: NSMakePoint(fx + 5.5, fy + 4.0)];
            [fld lineToPoint: NSMakePoint(fx + 5.5, fy - 2.5)];
            [fld lineToPoint: NSMakePoint(fx - 0.5, fy - 2.5)];
            [fld lineToPoint: NSMakePoint(fx - 2.2, fy - 4.2)];
            [fld lineToPoint: NSMakePoint(fx - 5.5, fy - 4.2)];
            [fld closePath];
            [fld stroke];
        }
    }

    /* Alt Çubuk: Klasörü Aç | Tüm İndirmeler... */
    CGFloat fy = b.size.height - 34.0;
    [[NSColor colorWithCalibratedWhite: 0.95 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(1, fy, b.size.width - 2, 33));
    [[NSColor colorWithCalibratedWhite: 0.84 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(1, fy, b.size.width - 2, 1));
    NSDictionary *footA = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.0], NSFontAttributeName,
        puntaWebAccentColor(), NSForegroundColorAttributeName, nil];
    [PUNTAL(@"Open Folder", @"Open Folder") drawAtPoint: NSMakePoint(12, fy + 9) withAttributes: footA];
    [PUNTAL(@"AllDownloadsLink", @"All Downloads...") drawAtPoint: NSMakePoint(b.size.width - 118, fy + 9) withAttributes: footA];
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSRect b = [self bounds];
    CGFloat fy = b.size.height - 34.0;
    if (pt.y >= fy) {
        if (pt.x < b.size.width * 0.5) {
            if (delegate && [delegate respondsToSelector: @selector(popoverOpenDownloadsFolder)]) {
                [delegate performSelector: @selector(popoverOpenDownloadsFolder)];
            }
        } else {
            if (delegate && [delegate respondsToSelector: @selector(popoverShowAllDownloads)]) {
                [delegate performSelector: @selector(popoverShowAllDownloads)];
            }
        }
        return;
    }
    NSArray *dls = puntaCEFDownloadsList();
    NSUInteger cnt = dls ? MIN((NSUInteger)5, [dls count]) : 0;
    if (pt.y >= 32.0 && cnt > 0) {
        NSInteger row = (NSInteger)((pt.y - 32.0) / 54.0);
        if (row >= 0 && (NSUInteger)row < cnt) {
            NSDictionary *d = [dls objectAtIndex: (NSUInteger)row];
            NSString *st = [d objectForKey: @"status"] ?: @"";
            BOOL isActive = ([st isEqualToString: @"Downloading"] || [st isEqualToString: @"Starting"]);
            BOOL isPaused = ([st isEqualToString: @"Paused"] || [st isEqualToString: @"Interrupted"]);
            if (pt.x >= b.size.width - 32.0) {
                if (delegate && [delegate respondsToSelector: @selector(popoverRevealDownloadAtIndex:)]) {
                    [delegate performSelector: @selector(popoverRevealDownloadAtIndex:) withObject: [NSNumber numberWithInteger: row]];
                }
            } else if ((isActive || isPaused) && pt.x >= b.size.width - 60.0 && pt.x < b.size.width - 32.0) {
                if (delegate && [delegate respondsToSelector: @selector(popoverCancelDownloadAtIndex:)]) {
                    [delegate performSelector: @selector(popoverCancelDownloadAtIndex:) withObject: [NSNumber numberWithInteger: row]];
                }
            } else if ((isActive || isPaused) && pt.x >= b.size.width - 88.0 && pt.x < b.size.width - 60.0) {
                if (delegate && [delegate respondsToSelector: @selector(popoverPauseResumeDownloadAtIndex:)]) {
                    [delegate performSelector: @selector(popoverPauseResumeDownloadAtIndex:) withObject: [NSNumber numberWithInteger: row]];
                }
            }
        }
    }
}
@end

/* ============================================================================
 * Ana Tarayıcı Denetleyicisi (Sekmeler + Yer İmleri + Geçmiş + İndirmeler + Bul + Gizlilik)
 * ============================================================================ */
@interface PuntaFirstClickButton : NSButton
@end
@implementation PuntaFirstClickButton
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }
@end

@interface PuntaFirstClickTextField : NSTextField
@end
@implementation PuntaFirstClickTextField
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }
@end

@interface PuntaWebController : NSObject <PuntaWebViewDelegate, PuntaTabBarDelegate, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate>
{
    NSWindow       *win;
    NSTextField    *urlField;
    PuntaWebToolBtn  *secBtn;
    PuntaWebToolBtn  *muteBtn;
    PuntaWebToolBtn  *bookmarkBtn;
    PuntaWebToolBtn  *dlBtn;
    NSWindow       *dlPopoverWin;
    PuntaWebDownloadsPopoverView *dlPopoverView;
    NSView         *bmBarView;
    PuntaTabBarView  *tabBar;
    NSView         *findBar;
    NSTextField    *findField;
    NSTextField    *findMatchLabel;
    BOOL            findBarVisible;
    NSView         *webContainer;
    NSMutableArray *tabs;
    NSMutableArray *detachedDownloadTabs;
    NSUInteger      activeTabIndex;
    NSMutableArray *closedTabURLs;

    NSMutableArray *bookmarks;
    NSMenu         *bookmarksMenu;
    NSMutableArray *historyList;
    NSMenu         *historyMenu;
    NSMenu         *searchEngineMenu;
    NSString       *lastRecordedURL;

    /* Açılır URL Önerileri */
    NSWindow       *suggestWin;
    NSTableView    *suggestTable;
    NSMutableArray *suggestItems;

    /* Yardımcı Pencereler: Geçmiş, İndirmeler, Yer İmleri, JS Konsol */
    NSWindow       *historyWin;
    NSTableView    *historyTable;
    NSTextField    *historyFilterField;
    NSMutableArray *filteredHistory;

    NSWindow       *downloadsWin;
    NSTableView    *downloadsTable;

    NSWindow       *bmWin;
    NSTableView    *bmTable;

    NSWindow       *consoleWin;
    NSTextView     *consoleText;
    NSTextField    *consoleInput;

    NSWindow       *settingsWin;
    NSTextField    *setHomeField;
    NSPopUpButton  *setEnginePopup;
    NSTextField    *setDlField;
    NSButton       *setAskDlCheck;
    NSPopUpButton  *setCookiePopup;
    NSButton       *setJSCheck;
    NSButton       *setStorageCheck;
    NSButton       *setHistCheck;
    NSTimer        *cefPumpTimer;
    BOOL            isHTML5Fullscreen;
    PuntaWebView   *fullscreenTab;
}
- (void) ensureMainWindow;
- (void) actionNewWindow: (id)sender;
- (void) _layoutWebContainer;
- (void) _exitHTML5FullscreenNotifyDOM: (BOOL)notifyDOM;
@end

@implementation PuntaWebController

- (NSString *) bookmarksFilePath
{
    return [puntaWebPrefsDir() stringByAppendingPathComponent: @"PuntaWebBookmarks.plist"];
}

- (NSString *) historyFilePath
{
    return [puntaWebPrefsDir() stringByAppendingPathComponent: @"PuntaWebHistory.plist"];
}

- (void) loadBookmarks
{
    NSArray *saved = [NSArray arrayWithContentsOfFile: [self bookmarksFilePath]];
    if (saved && [saved count] > 0) {
        bookmarks = [[NSMutableArray alloc] initWithArray: saved];
    } else {
        bookmarks = [[NSMutableArray alloc] initWithObjects:
            [NSDictionary dictionaryWithObjectsAndKeys: @"DuckDuckGo", @"title", @"https://duckduckgo.com", @"url", nil],
            [NSDictionary dictionaryWithObjectsAndKeys: @"YouTube",    @"title", @"https://www.youtube.com", @"url", nil],
            [NSDictionary dictionaryWithObjectsAndKeys: @"Wikipedia",  @"title", @"https://tr.wikipedia.org", @"url", nil],
            [NSDictionary dictionaryWithObjectsAndKeys: @"Google",     @"title", @"https://www.google.com", @"url", nil],
            nil];
        [bookmarks writeToFile: [self bookmarksFilePath] atomically: YES];
    }
}

- (void) loadHistory
{
    NSArray *saved = [NSArray arrayWithContentsOfFile: [self historyFilePath]];
    historyList = saved ? [[NSMutableArray alloc] initWithArray: saved] : [[NSMutableArray alloc] init];
    filteredHistory = [[NSMutableArray alloc] initWithArray: historyList];
}

- (void) recordHistoryURL: (NSString *)url title: (NSString *)title
{
    if ([[NSUserDefaults standardUserDefaults] boolForKey: @"PuntaWebDisableHistory"]) return;
    if (!url || [url length] == 0) return;
    if ([url isEqualToString: @"about:blank"]) return;
    if (lastRecordedURL && [lastRecordedURL isEqualToString: url]) return;
    ASSIGN(lastRecordedURL, url);

    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    [df setDateFormat: @"yyyy-MM-dd HH:mm"];
    NSString *ts = [df stringFromDate: [NSDate date]];
    NSDictionary *entry = [NSDictionary dictionaryWithObjectsAndKeys:
        (title && [title length] > 0 ? title : url), @"title",
        url, @"url",
        (ts ? ts : @""), @"date",
        nil];
    [historyList insertObject: entry atIndex: 0];
    if ([historyList count] > 400) [historyList removeLastObject];
    [historyList writeToFile: [self historyFilePath] atomically: YES];
    [self rebuildHistoryMenu];
    if (historyWin && [historyWin isVisible]) [self refreshHistoryFilter];
}

- (void) rebuildBookmarksBar
{
    if (!bmBarView) return;
    NSArray *subs = [[bmBarView subviews] copy];
    NSUInteger si;
    for (si = 0; si < [subs count]; si++) {
        [[subs objectAtIndex: si] removeFromSuperview];
    }
    [subs release];

    CGFloat bx = 8.0;
    CGFloat maxW = [bmBarView bounds].size.width - 12.0;
    NSUInteger i;
    for (i = 0; i < [bookmarks count]; i++) {
        NSDictionary *bm = [bookmarks objectAtIndex: i];
        NSString *t = [bm objectForKey: @"title"];
        if ([t length] > 18) t = [[t substringToIndex: 16] stringByAppendingString: @".."];
        CGFloat bw = 20.0 + [t sizeWithAttributes: [NSDictionary dictionaryWithObject: [NSFont systemFontOfSize: 10.5] forKey: NSFontAttributeName]].width;
        if (bw < 52.0) bw = 52.0;
        if (bx + bw > maxW) break;
        PuntaFirstClickButton *btn = [[[PuntaFirstClickButton alloc] initWithFrame: NSMakeRect(bx, 2.0, bw, 20.0)] autorelease];
        [btn setTitle: t];
        [btn setFont: [NSFont systemFontOfSize: 10.5]];
        [btn setTag: (NSInteger)i];
        [btn setTarget: self];
        [btn setAction: @selector(actionOpenBookmarkBar:)];
        [bmBarView addSubview: btn];
        bx += bw + 4.0;
    }
    [bmBarView setNeedsDisplay: YES];
}

- (void) rebuildBookmarksMenu
{
    if (!bookmarksMenu) return;
    while ([bookmarksMenu numberOfItems] > 3) {
        [bookmarksMenu removeItemAtIndex: 3];
    }

    NSUInteger i;
    for (i = 0; i < [bookmarks count]; i++) {
        NSDictionary *bm = [bookmarks objectAtIndex: i];
        NSString *t = [bm objectForKey: @"title"];
        NSString *u = [bm objectForKey: @"url"];
        NSMenuItem *it = [bookmarksMenu addItemWithTitle: (t ? t : u)
                                                  action: @selector(actionOpenBookmark:)
                                           keyEquivalent: @""];
        [it setTarget: self];
        [it setRepresentedObject: u];
    }
    [self rebuildBookmarksBar];
}

- (void) rebuildHistoryMenu
{
    if (!historyMenu) return;
    while ([historyMenu numberOfItems] > 7) {
        [historyMenu removeItemAtIndex: 7];
    }
    NSUInteger maxRecent = MIN((NSUInteger)10, [historyList count]);
    NSUInteger i;
    for (i = 0; i < maxRecent; i++) {
        NSDictionary *h = [historyList objectAtIndex: i];
        NSString *t = [h objectForKey: @"title"];
        if ([t length] > 38) t = [[t substringToIndex: 35] stringByAppendingString: @"..."];
        NSMenuItem *it = [historyMenu addItemWithTitle: t action: @selector(actionOpenBookmark:) keyEquivalent: @""];
        [it setTarget: self];
        [it setRepresentedObject: [h objectForKey: @"url"]];
    }
}

- (void) rebuildSearchEngineMenu
{
    if (!searchEngineMenu) return;
    NSString *cur = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWebSearchEngine"];
    if (!cur || [cur length] == 0) cur = @"DuckDuckGo";
    NSInteger i;
    for (i = 0; i < [searchEngineMenu numberOfItems]; i++) {
        NSMenuItem *it = [searchEngineMenu itemAtIndex: i];
        [it setState: ([[it title] isEqualToString: cur] ? NSOnState : NSOffState)];
    }
}

- (BOOL) isURIBookmarked: (NSString *)uri
{
    if (!uri || [uri length] == 0) return NO;
    NSUInteger i;
    for (i = 0; i < [bookmarks count]; i++) {
        if ([[[bookmarks objectAtIndex: i] objectForKey: @"url"] isEqualToString: uri]) {
            return YES;
        }
    }
    return NO;
}

- (void) setupMenu
{
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"Web"] autorelease];

    /* Web */
    NSMenuItem *appItem = [mainMenu addItemWithTitle: @"Web" action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Web"] autorelease];

    NSMenuItem *engItem = [appMenu addItemWithTitle: PUNTAL(@"Search Engine", @"Search Engine") action: NULL keyEquivalent: @""];
    searchEngineMenu = [[NSMenu alloc] initWithTitle: PUNTAL(@"Search Engine", @"Search Engine")];
    NSArray *engines = [NSArray arrayWithObjects: @"DuckDuckGo", @"Google", @"Wikipedia", @"Bing", nil];
    NSUInteger ei;
    for (ei = 0; ei < [engines count]; ei++) {
        NSMenuItem *mit = [searchEngineMenu addItemWithTitle: [engines objectAtIndex: ei]
                                                      action: @selector(actionSetSearchEngine:)
                                               keyEquivalent: @""];
        [mit setTarget: self];
    }
    [self rebuildSearchEngineMenu];
    [appMenu setSubmenu: searchEngineMenu forItem: engItem];
    [appMenu addItemWithTitle: PUNTAL(@"Settings...", @"Settings...") action: @selector(actionShowSettings:) keyEquivalent: @","];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), @"Web"] action: @selector(terminate:) keyEquivalent: @"q"];
    [mainMenu setSubmenu: appMenu forItem: appItem];

    /* File */
    NSMenuItem *fileItem = [mainMenu addItemWithTitle: PUNTAL(@"File", @"File") action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"File", @"File")] autorelease];
    [fileMenu addItemWithTitle: PUNTAL(@"New Window", @"New Window")       action: @selector(actionNewWindow:)     keyEquivalent: @"n"];
    [fileMenu addItemWithTitle: PUNTAL(@"New Tab", @"New Tab")          action: @selector(actionNewTab:)        keyEquivalent: @"t"];
    [fileMenu addItemWithTitle: PUNTAL(@"New Private Tab", @"New Private Tab")  action: @selector(actionNewPrivateTab:) keyEquivalent: @"N"];
    [fileMenu addItemWithTitle: PUNTAL(@"Close Tab", @"Close Tab")        action: @selector(actionCloseTab:)      keyEquivalent: @"w"];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [fileMenu addItemWithTitle: PUNTAL(@"Open Location...", @"Open Location...") action: @selector(actionFocusURL:)      keyEquivalent: @"l"];
    [fileMenu addItemWithTitle: PUNTAL(@"Save Page As...", @"Save Page As...")  action: @selector(actionSavePage:)      keyEquivalent: @"s"];
    [fileMenu addItemWithTitle: PUNTAL(@"Print...", @"Print...")         action: @selector(actionPrintPage:)     keyEquivalent: @"p"];
    [mainMenu setSubmenu: fileMenu forItem: fileItem];

    /* Edit */
    NSMenuItem *editItem = [mainMenu addItemWithTitle: PUNTAL(@"Edit", @"Edit") action: NULL keyEquivalent: @""];
    NSMenu *editMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Edit", @"Edit")] autorelease];
    [editMenu addItemWithTitle: PUNTAL(@"Cut", @"Cut")             action: @selector(actionCut:)       keyEquivalent: @"x"];
    [editMenu addItemWithTitle: PUNTAL(@"Copy", @"Copy")            action: @selector(actionCopy:)      keyEquivalent: @"c"];
    [editMenu addItemWithTitle: PUNTAL(@"Paste", @"Paste")           action: @selector(actionPaste:)     keyEquivalent: @"v"];
    [editMenu addItem: [NSMenuItem separatorItem]];
    [editMenu addItemWithTitle: PUNTAL(@"Select All", @"Select All")      action: @selector(actionSelectAll:) keyEquivalent: @"a"];
    [editMenu addItem: [NSMenuItem separatorItem]];
    [editMenu addItemWithTitle: PUNTAL(@"Find in Page...", @"Find in Page...") action: @selector(actionShowFind:)  keyEquivalent: @"f"];
    [mainMenu setSubmenu: editMenu forItem: editItem];

    /* View */
    NSMenuItem *viewItem = [mainMenu addItemWithTitle: PUNTAL(@"View", @"View") action: NULL keyEquivalent: @""];
    NSMenu *viewMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"View", @"View")] autorelease];
    [viewMenu addItemWithTitle: PUNTAL(@"Reload Page", @"Reload Page")              action: @selector(actionReload:)        keyEquivalent: @"r"];
    [viewMenu addItemWithTitle: PUNTAL(@"Stop Loading", @"Stop Loading")             action: @selector(actionStop:)          keyEquivalent: @"."];
    [viewMenu addItemWithTitle: PUNTAL(@"Mute / Unmute Tab", @"Mute / Unmute Tab")        action: @selector(actionToggleMute:)    keyEquivalent: @"m"];
    [viewMenu addItem: [NSMenuItem separatorItem]];
    [viewMenu addItemWithTitle: PUNTAL(@"Zoom In", @"Zoom In")                  action: @selector(actionZoomIn:)        keyEquivalent: @"+"];
    [viewMenu addItemWithTitle: PUNTAL(@"Zoom Out", @"Zoom Out")                 action: @selector(actionZoomOut:)       keyEquivalent: @"-"];
    [viewMenu addItemWithTitle: PUNTAL(@"Actual Size", @"Actual Size")              action: @selector(actionZoomReset:)     keyEquivalent: @"0"];
    [viewMenu addItem: [NSMenuItem separatorItem]];
    [[viewMenu addItemWithTitle: PUNTAL(@"Downloads...", @"Downloads...")             action: @selector(actionShowDownloads:) keyEquivalent: @"j"] setTarget: self];
    [[viewMenu addItemWithTitle: PUNTAL(@"View Page Source", @"View Page Source")         action: @selector(actionViewSource:)    keyEquivalent: @"u"] setTarget: self];
    [[viewMenu addItemWithTitle: PUNTAL(@"Developer JS Console...", @"Developer JS Console...")  action: @selector(actionShowConsole:)   keyEquivalent: @"I"] setTarget: self];
    [mainMenu setSubmenu: viewMenu forItem: viewItem];

    /* History */
    NSMenuItem *histItem = [mainMenu addItemWithTitle: PUNTAL(@"History", @"History") action: NULL keyEquivalent: @""];
    historyMenu = [[NSMenu alloc] initWithTitle: PUNTAL(@"History", @"History")];
    [historyMenu addItemWithTitle: PUNTAL(@"Back", @"Back")                    action: @selector(actionBack:)            keyEquivalent: @"["];
    [historyMenu addItemWithTitle: PUNTAL(@"Forward", @"Forward")                 action: @selector(actionForward:)         keyEquivalent: @"]"];
    [historyMenu addItemWithTitle: PUNTAL(@"Home", @"Home")                    action: @selector(actionHome:)            keyEquivalent: @"H"];
    [historyMenu addItemWithTitle: PUNTAL(@"Reopen Closed Tab", @"Reopen Closed Tab")       action: @selector(actionReopenClosedTab:) keyEquivalent: @"T"];
    [historyMenu addItem: [NSMenuItem separatorItem]];
    [[historyMenu addItemWithTitle: PUNTAL(@"Show Full History...", @"Show Full History...")    action: @selector(actionShowHistory:)     keyEquivalent: @"h"] setTarget: self];
    [[historyMenu addItemWithTitle: PUNTAL(@"Clear Browsing Data...", @"Clear Browsing Data...")  action: @selector(actionClearBrowsingData:) keyEquivalent: @""] setTarget: self];
    [self rebuildHistoryMenu];
    [mainMenu setSubmenu: historyMenu forItem: histItem];

    /* Bookmarks */
    NSMenuItem *bmItem = [mainMenu addItemWithTitle: PUNTAL(@"Bookmarks", @"Bookmarks") action: NULL keyEquivalent: @""];
    bookmarksMenu = [[NSMenu alloc] initWithTitle: PUNTAL(@"Bookmarks", @"Bookmarks")];
    [[bookmarksMenu addItemWithTitle: PUNTAL(@"Bookmark This Page", @"Bookmark This Page") action: @selector(actionToggleBookmark:)  keyEquivalent: @"d"] setTarget: self];
    [[bookmarksMenu addItemWithTitle: PUNTAL(@"Manage Bookmarks...", @"Manage Bookmarks...")  action: @selector(actionManageBookmarks:) keyEquivalent: @""] setTarget: self];
    [bookmarksMenu addItem: [NSMenuItem separatorItem]];
    [self rebuildBookmarksMenu];
    [mainMenu setSubmenu: bookmarksMenu forItem: bmItem];

    [NSApp setMainMenu: mainMenu];
}

- (PuntaWebView *) activeWebView
{
    if ([tabs count] == 0) return nil;
    if (activeTabIndex >= [tabs count]) activeTabIndex = [tabs count] - 1;
    return [tabs objectAtIndex: activeTabIndex];
}

- (void) syncUIWithActiveTab
{
    PuntaWebView *wv = [self activeWebView];
    if (!wv) return;

    NSString *uri = [wv currentURI];
    NSString *title = [wv currentTitle];
    if (urlField) {
        NSString *dispURI = (uri && [uri length] > 0) ? uri : @"";
        if (![[urlField stringValue] isEqualToString: dispURI]) {
            [urlField setStringValue: dispURI];
        }
        [urlField setNeedsDisplay: YES];
        [urlField displayIfNeeded];
    }
    if (secBtn) {
        if ([uri hasPrefix: @"https://"]) {
            [secBtn setKind: PuntaWebBtnSecHTTPS];
            [secBtn setToolTip: PUNTAL(@"Secure HTTPS connection", @"Secure HTTPS connection")];
        } else if ([uri hasPrefix: @"http://"]) {
            [secBtn setKind: PuntaWebBtnSecHTTP];
            [secBtn setToolTip: PUNTAL(@"Not secure (unencrypted HTTP)", @"Not secure (unencrypted HTTP)")];
        } else {
            [secBtn setKind: PuntaWebBtnSecLocal];
            [secBtn setToolTip: PUNTAL(@"Local / internal page", @"Local / internal page")];
        }
    }
    if (muteBtn) {
        [muteBtn setKind: ([wv isMuted] ? PuntaWebBtnMuted : PuntaWebBtnSound)];
        [muteBtn setToolTip: ([wv isMuted] ? @"Unmute Tab" : @"Mute Tab")];
    }
    [win setTitle: [NSString stringWithFormat: @"%@%@ — Web",
        ([wv isPrivate] ? @"[Private] " : @""),
        (title ? title : @"Web")]];
    [bookmarkBtn setKind: ([self isURIBookmarked: uri] ? PuntaWebBtnStarFilled : PuntaWebBtnStarEmpty)];
    [tabBar setTabs: tabs activeIndex: activeTabIndex progress: [wv loadProgress]];
}

- (void) selectTabAtIndex: (NSUInteger)idx
{
    if (idx >= [tabs count]) return;
    if (isHTML5Fullscreen && fullscreenTab && [tabs objectAtIndex: idx] != fullscreenTab) {
        [self _exitHTML5FullscreenNotifyDOM: YES];
    }
    activeTabIndex = idx;

    NSUInteger i;
    for (i = 0; i < [tabs count]; i++) {
        PuntaWebView *wv = [tabs objectAtIndex: i];
        BOOL isAct = (i == activeTabIndex);
        [wv setHidden: !isAct];
        [wv setTabActive: isAct];
        if (isAct) {
            [wv setFrame: [webContainer bounds]];
            [win makeFirstResponder: wv];
        }
    }
    [self _layoutWebContainer];
    [self syncUIWithActiveTab];
}

- (void) addNewTabWithURL: (NSString *)url ephemeral: (BOOL)priv
{
    PuntaWebView *wv = [[[PuntaWebView alloc] initWithFrame: [webContainer bounds] ephemeral: priv] autorelease];
    [wv setDelegate: self];
    [wv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [webContainer addSubview: wv];
    [tabs addObject: wv];

    [wv loadURLString: (url ? url : HOME_URL)];
    [self selectTabAtIndex: [tabs count] - 1];
}

- (void) addNewTabWithURL: (NSString *)url
{
    [self addNewTabWithURL: url ephemeral: NO];
}

- (void) _detachTabForBackgroundDownload: (PuntaWebView *)wv
{
    if (!wv) return;
    [wv setTabActive: NO];
    [wv setHidden: YES];
    [wv setDelegate: nil];
    [wv findFinish];
    [wv removeFromSuperview];
    if (![detachedDownloadTabs containsObject: wv]) {
        [detachedDownloadTabs addObject: wv];
    }
}

- (void) _cleanupFinishedDetachedDownloadTabs
{
    if (!detachedDownloadTabs || [detachedDownloadTabs count] == 0) return;
    NSInteger i;
    for (i = (NSInteger)[detachedDownloadTabs count] - 1; i >= 0; i--) {
        PuntaWebView *wv = [detachedDownloadTabs objectAtIndex: (NSUInteger)i];
        if (![wv hasActiveDownload]) {
            [wv shutdown];
            [detachedDownloadTabs removeObjectAtIndex: (NSUInteger)i];
        }
    }
}

- (void) webViewDidStartDownloadFromBlankTab: (PuntaWebView *)wv
{
    if (!wv || [tabs count] <= 1) return;
    NSUInteger idx = [tabs indexOfObject: wv];
    if (idx == NSNotFound) return;
    [self _detachTabForBackgroundDownload: wv];
    [tabs removeObjectAtIndex: idx];
    if (idx < activeTabIndex && activeTabIndex > 0) {
        activeTabIndex--;
    } else if (activeTabIndex >= [tabs count]) {
        activeTabIndex = [tabs count] - 1;
    }
    [self selectTabAtIndex: activeTabIndex];
}

- (void) closeTabAtIndex: (NSUInteger)idx
{
    if ([tabs count] <= 1 || idx >= [tabs count]) return;
    PuntaWebView *wv = [[[tabs objectAtIndex: idx] retain] autorelease];
    NSString *u = [wv currentURI];
    if (![wv isPrivate] && u && [u length] > 0) {
        [closedTabURLs addObject: u];
        if ([closedTabURLs count] > 20) [closedTabURLs removeObjectAtIndex: 0];
    }
    if (isHTML5Fullscreen && wv == fullscreenTab) {
        [self _exitHTML5FullscreenNotifyDOM: YES];
    }
    if ([win firstResponder] == wv) {
        [win makeFirstResponder: nil];
    }
    if ([wv hasActiveDownload]) {
        /* Keep browser alive in background so active/paused downloads are NEVER cancelled on tab close */
        [self _detachTabForBackgroundDownload: wv];
    } else {
        [wv setDelegate: nil];
        [wv findFinish];
        [wv removeFromSuperview];
        [wv shutdown];
    }
    [tabs removeObjectAtIndex: idx];

    if (idx < activeTabIndex && activeTabIndex > 0) {
        activeTabIndex--;
    } else if (activeTabIndex >= [tabs count]) {
        activeTabIndex = [tabs count] - 1;
    }
    [self selectTabAtIndex: activeTabIndex];
}

- (void) _exitHTML5FullscreenNotifyDOM: (BOOL)notifyDOM
{
    if (!isHTML5Fullscreen) return;
    PuntaWebView *prevFsTab = fullscreenTab;
    isHTML5Fullscreen = NO;
    fullscreenTab = nil;
    if (notifyDOM && prevFsTab) {
        [prevFsTab exitDOMFullscreen];
    }
    if (!win) return;
    NSArray *subs = [[win contentView] subviews];
    NSUInteger si;
    for (si = 0; si < [subs count]; si++) {
        NSView *sv = [subs objectAtIndex: si];
        if (sv == webContainer) continue;
        if (sv == findBar) {
            [sv setHidden: !findBarVisible];
        } else {
            [sv setHidden: NO];
        }
    }
    puntaWebSetWindowFullscreen(win, NO);
    [self _layoutWebContainer];
}

- (void) webView: (PuntaWebView *)wv didChangeFullscreen: (BOOL)fs
{
    if (!win) return;
    if (fs) {
        if (wv != [self activeWebView]) return;
        fullscreenTab = wv;
        if (isHTML5Fullscreen) return;
        isHTML5Fullscreen = YES;
        NSArray *subs = [[win contentView] subviews];
        NSUInteger si;
        for (si = 0; si < [subs count]; si++) {
            NSView *sv = [subs objectAtIndex: si];
            if (sv == webContainer) continue;
            [sv setHidden: YES];
        }
        puntaWebSetWindowFullscreen(win, YES);
        [self _layoutWebContainer];
    } else {
        if (!isHTML5Fullscreen) return;
        if (fullscreenTab && wv != fullscreenTab) return;
        [self _exitHTML5FullscreenNotifyDOM: NO];
    }
}

- (void) _layoutWebContainer
{
    NSRect b = [[win contentView] bounds];
    if (isHTML5Fullscreen) {
        [findBar setHidden: YES];
        [webContainer setFrame: b];
        [[self activeWebView] setFrame: [webContainer bounds]];
        if (win) {
            [[self activeWebView] syncHostWindow: win x: 0 y: 0 w: (int)b.size.width h: (int)b.size.height];
        }
        return;
    }
    CGFloat topY = b.size.height - HEADER_HEIGHT;
    if (findBarVisible) {
        [findBar setFrame: NSMakeRect(0.0, topY - FINDBAR_HEIGHT, b.size.width, FINDBAR_HEIGHT)];
        [findBar setHidden: NO];
        [webContainer setFrame: NSMakeRect(0.0, 0.0, b.size.width, topY - FINDBAR_HEIGHT)];
    } else {
        [findBar setHidden: YES];
        [webContainer setFrame: NSMakeRect(0.0, 0.0, b.size.width, topY)];
    }
    [[self activeWebView] setFrame: [webContainer bounds]];
    if (win) {
        int ex = 0;
        int ey = (int)(HEADER_HEIGHT + (findBarVisible ? FINDBAR_HEIGHT : 0.0));
        int ew = (int)[webContainer bounds].size.width;
        int eh = (int)[webContainer bounds].size.height;
        /* Sync inactive tabs first (kept lowered) so they never peek out on resize/findBar,
         * then sync active tab last so it stays raised on top! */
        NSUInteger ti;
        PuntaWebView *actWV = [self activeWebView];
        int inactiveX = (actWV && [actWV hasContextError]) ? -(ew + 256) : ex;
        for (ti = 0; ti < [tabs count]; ti++) {
            PuntaWebView *tw = [tabs objectAtIndex: ti];
            if (tw == actWV || [tw isSleeping]) continue;
            [tw syncHostWindow: win x: inactiveX y: ey w: ew h: eh];
        }
        [actWV syncHostWindow: win x: ex y: ey w: ew h: eh];
        if (actWV && [actWV hasContextError]) {
            [actWV setNeedsDisplay: YES];
        }
    }
}

- (void) _pumpCEF: (NSTimer *)t
{
    (void)t;
    puntaCEFDoMessageLoopWork();
}

- (void) _sleepIdleTabs: (NSTimer *)t
{
    if ([tabs count] <= 1) return;
    unsigned int ramMB = puntaSystemRAMMB();
    BOOL lowRAM = (ramMB <= 1024);
    NSTimeInterval idleLimit = lowRAM ? 25.0 : 180.0;
    NSUInteger keepWarm = lowRAM ? 1 : 3;
    if (!lowRAM && [tabs count] <= keepWarm) return;

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSUInteger i;
    for (i = 0; i < [tabs count]; i++) {
        if (i == activeTabIndex) continue;
        PuntaWebView *wv = [tabs objectAtIndex: i];
        if (![wv isSleeping] && (now - [wv lastActiveTime]) >= idleLimit) {
            [wv suspendToSleep];
        }
    }
}

- (void) applicationDidFinishLaunching: (NSNotification *)notif
{
    tabs = [[NSMutableArray alloc] init];
    detachedDownloadTabs = [[NSMutableArray alloc] init];
    closedTabURLs = [[NSMutableArray alloc] init];
    suggestItems = [[NSMutableArray alloc] init];
    puntaCEFSetDownloadObserver(self, @selector(webViewDownloadsUpdated));

    cefPumpTimer = [NSTimer scheduledTimerWithTimeInterval: 0.033
                                                    target: self
                                                  selector: @selector(_pumpCEF:)
                                                  userInfo: nil
                                                   repeats: YES];
    [[NSRunLoop currentRunLoop] addTimer: cefPumpTimer forMode: NSEventTrackingRunLoopMode];

    [NSTimer scheduledTimerWithTimeInterval: 15.0
                                     target: self
                                   selector: @selector(_sleepIdleTabs:)
                                   userInfo: nil
                                    repeats: YES];

    [self loadBookmarks];
    [self loadHistory];
    [self setupMenu];
    [self ensureMainWindow];
}

- (void) ensureMainWindow
{
    if (win) {
        [NSApp activateIgnoringOtherApps: YES];
        [win makeKeyAndOrderFront: nil];
        return;
    }

    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 920.0, h = 640.0;
    if (w > sr.size.width - 20.0) w = sr.size.width - 20.0;
    if (h > sr.size.height - 60.0) h = sr.size.height - 60.0;
    win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(floor(NSMidX(sr) - w * 0.5), floor(NSMidY(sr) - h * 0.5), w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask |
                             NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: @"Web"];
    [win setMinSize: NSMakeSize(560.0, 360.0)];
    [win setAcceptsMouseMovedEvents: YES];
    [win setReleasedWhenClosed: YES];
    [win setDelegate: (id)self];

    NSView *cv = [win contentView];
    CGFloat ty = h - TOOLBAR_HEIGHT + 5.0;

    /* Simgesel Araç Çubuğu Butonları */
    PuntaWebToolBtn *backBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(8.0, ty, 26.0, 26.0)
                                                              kind: PuntaWebBtnBack target: self action: @selector(actionBack:)] autorelease];
    [backBtn setToolTip: PUNTAL(@"Back", @"Back")];
    [backBtn setAutoresizingMask: NSViewMinYMargin];

    PuntaWebToolBtn *fwdBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(36.0, ty, 26.0, 26.0)
                                                             kind: PuntaWebBtnForward target: self action: @selector(actionForward:)] autorelease];
    [fwdBtn setToolTip: PUNTAL(@"Forward", @"Forward")];
    [fwdBtn setAutoresizingMask: NSViewMinYMargin];

    PuntaWebToolBtn *relBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(64.0, ty, 26.0, 26.0)
                                                             kind: PuntaWebBtnReload target: self action: @selector(actionReload:)] autorelease];
    [relBtn setToolTip: PUNTAL(@"Reload", @"Reload")];
    [relBtn setAutoresizingMask: NSViewMinYMargin];

    PuntaWebToolBtn *stopBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(92.0, ty, 26.0, 26.0)
                                                              kind: PuntaWebBtnStop target: self action: @selector(actionStop:)] autorelease];
    [stopBtn setToolTip: PUNTAL(@"Stop", @"Stop")];
    [stopBtn setAutoresizingMask: NSViewMinYMargin];

    PuntaWebToolBtn *homeBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(120.0, ty, 26.0, 26.0)
                                                              kind: PuntaWebBtnHome target: self action: @selector(actionHome:)] autorelease];
    [homeBtn setToolTip: PUNTAL(@"Home", @"Home")];
    [homeBtn setAutoresizingMask: NSViewMinYMargin];

    /* HTTPS Güvenlik Kilidi */
    secBtn = [[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(150.0, ty, 26.0, 26.0)
                                             kind: PuntaWebBtnSecHTTPS target: self action: @selector(actionShowSecurityInfo:)];
    [secBtn setToolTip: @"HTTPS"];
    [secBtn setAutoresizingMask: NSViewMinYMargin];

    /* Adres Çubuğu */
    urlField = [[PuntaFirstClickTextField alloc] initWithFrame: NSMakeRect(180.0, ty + 1.0, w - 306.0, 24.0)];
    [urlField setStringValue: HOME_URL];
    [urlField setTarget: self];
    [urlField setAction: @selector(actionGo:)];
    [urlField setDelegate: self];
    [urlField setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

    /* Yer İmi, Git, Ses, İndirmeler (Simgesel) */
    bookmarkBtn = [[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(w - 122.0, ty, 26.0, 26.0)
                                                  kind: PuntaWebBtnStarEmpty target: self action: @selector(actionToggleBookmark:)];
    [bookmarkBtn setToolTip: PUNTAL(@"Bookmark", @"Bookmark")];
    [bookmarkBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    PuntaWebToolBtn *goBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(w - 94.0, ty, 26.0, 26.0)
                                                            kind: PuntaWebBtnGo target: self action: @selector(actionGo:)] autorelease];
    [goBtn setToolTip: PUNTAL(@"Go", @"Go")];
    [goBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    muteBtn = [[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(w - 64.0, ty, 26.0, 26.0)
                                              kind: PuntaWebBtnSound target: self action: @selector(actionToggleMute:)];
    [muteBtn setToolTip: PUNTAL(@"Mute / Unmute", @"Mute / Unmute")];
    [muteBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    dlBtn = [[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(w - 34.0, ty, 26.0, 26.0)
                                            kind: PuntaWebBtnDownloads target: self action: @selector(actionToggleDownloadsPopover:)];
    [dlBtn setToolTip: PUNTAL(@"Downloads (Ctrl+J)", @"Downloads (Ctrl+J)")];
    [dlBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    /* Yer İmi Çubuğu */
    bmBarView = [[NSView alloc] initWithFrame: NSMakeRect(0.0, h - TOOLBAR_HEIGHT - BMBAR_HEIGHT, w, BMBAR_HEIGHT)];
    [bmBarView setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

    /* Sekme Çubuğu */
    tabBar = [[PuntaTabBarView alloc] initWithFrame: NSMakeRect(0.0, h - HEADER_HEIGHT, w, TABBAR_HEIGHT)];
    [tabBar setDelegate: self];
    [tabBar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

    /* Sayfa İçi Arama Çubuğu (Find Bar) */
    findBar = [[NSView alloc] initWithFrame: NSMakeRect(0.0, h - HEADER_HEIGHT - FINDBAR_HEIGHT, w, FINDBAR_HEIGHT)];
    [findBar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [findBar setHidden: YES];

    NSTextField *flbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(10.0, 5.0, 38.0, 18.0)] autorelease];
    [flbl setStringValue: PUNTAL(@"Find:", @"Find:")]; [flbl setBezeled: NO]; [flbl setDrawsBackground: NO]; [flbl setEditable: NO];
    findField = [[PuntaFirstClickTextField alloc] initWithFrame: NSMakeRect(50.0, 3.0, 220.0, 22.0)];
    [findField setTarget: self]; [findField setAction: @selector(actionFindNext:)];
    [findField setDelegate: self];

    NSButton *fPrev = [[[NSButton alloc] initWithFrame: NSMakeRect(276.0, 3.0, 28.0, 22.0)] autorelease];
    [fPrev setTitle: @"<"]; [fPrev setTarget: self]; [fPrev setAction: @selector(actionFindPrev:)];
    NSButton *fNext = [[[NSButton alloc] initWithFrame: NSMakeRect(306.0, 3.0, 28.0, 22.0)] autorelease];
    [fNext setTitle: @">"]; [fNext setTarget: self]; [fNext setAction: @selector(actionFindNext:)];
    findMatchLabel = [[NSTextField alloc] initWithFrame: NSMakeRect(342.0, 5.0, 120.0, 18.0)];
    [findMatchLabel setStringValue: @""]; [findMatchLabel setBezeled: NO]; [findMatchLabel setDrawsBackground: NO]; [findMatchLabel setEditable: NO];
    NSButton *fClose = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 34.0, 3.0, 26.0, 22.0)] autorelease];
    [fClose setTitle: @"X"]; [fClose setTarget: self]; [fClose setAction: @selector(actionCloseFind:)];
    [fClose setAutoresizingMask: NSViewMinXMargin];

    [findBar addSubview: flbl];
    [findBar addSubview: findField];
    [findBar addSubview: fPrev];
    [findBar addSubview: fNext];
    [findBar addSubview: findMatchLabel];
    [findBar addSubview: fClose];

    /* Web İçerik Kapsayıcısı */
    webContainer = [[NSView alloc] initWithFrame: NSMakeRect(0.0, 0.0, w, h - HEADER_HEIGHT)];
    [webContainer setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    [cv addSubview: backBtn];
    [cv addSubview: fwdBtn];
    [cv addSubview: relBtn];
    [cv addSubview: stopBtn];
    [cv addSubview: homeBtn];
    [cv addSubview: secBtn];
    [cv addSubview: urlField];
    [cv addSubview: bookmarkBtn];
    [cv addSubview: goBtn];
    [cv addSubview: muteBtn];
    [cv addSubview: dlBtn];
    [cv addSubview: bmBarView];
    [cv addSubview: tabBar];
    [cv addSubview: findBar];
    [cv addSubview: webContainer];

    [self rebuildBookmarksBar];
    [win makeKeyAndOrderFront: nil];
    [self performSelector: @selector(_openInitialTabsAfterMap) withObject: nil afterDelay: 0.05];
}

- (void) _openInitialTabsAfterMap
{
    if (!win || [tabs count] > 0) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSArray *recTabs = [ud arrayForKey: @"PuntaWebRecoveryTabs"];
    NSInteger recAct = [ud integerForKey: @"PuntaWebRecoveryActive"];
    if (recTabs && [recTabs count] > 0) {
        [ud removeObjectForKey: @"PuntaWebRecoveryTabs"];
        [ud removeObjectForKey: @"PuntaWebRecoveryActive"];
        [ud synchronize];
        NSUInteger ri;
        for (ri = 0; ri < [recTabs count]; ri++) {
            NSString *u = [recTabs objectAtIndex: ri];
            if ([u isKindOfClass: [NSString class]] && [u length] > 0) {
                [self addNewTabWithURL: u ephemeral: NO];
            }
        }
        if ([tabs count] == 0) {
            [self addNewTabWithURL: puntaWebHomeURL() ephemeral: NO];
        } else if (recAct >= 0 && (NSUInteger)recAct < [tabs count]) {
            [self selectTabAtIndex: (NSUInteger)recAct];
        }
    } else {
        [self addNewTabWithURL: puntaWebHomeURL() ephemeral: NO];
    }
}

- (void) windowDidResize: (NSNotification *)notif
{
    if ([notif object] == win) {
        [self rebuildBookmarksBar];
        [self _layoutWebContainer];
    }
}

/* Delegate Çağrıları */
- (void) webViewDidUpdate: (PuntaWebView *)wv
{
    if (wv == [self activeWebView]) {
        [self syncUIWithActiveTab];
    } else {
        [tabBar setTabs: tabs activeIndex: activeTabIndex progress: [[self activeWebView] loadProgress]];
    }
    if (![wv isPrivate] && [wv loadProgress] >= 0.99) {
        [self recordHistoryURL: [wv currentURI] title: [wv currentTitle]];
    }
}

- (void) webView: (PuntaWebView *)wv openNewTabWithURL: (NSString *)url
{
    [self addNewTabWithURL: url ephemeral: [wv isPrivate]];
}

- (void) webViewDownloadStatus: (NSString *)statusText
{
    [win setTitle: [NSString stringWithFormat: @"%@ — Web", statusText]];
}

- (void) _syncDownloadIndicator
{
    NSInteger activeCnt = 0;
    double sumProg = 0.0;
    NSMutableArray *dls = puntaCEFDownloadsList();
    if (dls) {
        NSUInteger i;
        for (i = 0; i < [dls count]; i++) {
            NSDictionary *d = [dls objectAtIndex: i];
            NSString *st = [d objectForKey: @"status"] ?: @"";
            if ([st isEqualToString: @"Downloading"] || [st isEqualToString: @"Starting"]) {
                activeCnt++;
                sumProg += [[d objectForKey: @"progress"] doubleValue];
            }
        }
    }
    if (dlBtn) {
        [dlBtn setDownloadProgress: (activeCnt > 0 ? (sumProg / (double)activeCnt) : 0.0)
                       activeCount: activeCnt];
    }
    if (dlPopoverView && dlPopoverWin && [dlPopoverWin isVisible]) {
        [dlPopoverView setNeedsDisplay: YES];
    }
}

- (void) closeDownloadsPopover
{
    if (dlPopoverWin) {
        [dlPopoverWin orderOut: nil];
    }
}

- (void) actionToggleDownloadsPopover: (id)sender
{
    if (dlPopoverWin && [dlPopoverWin isVisible]) {
        [self closeDownloadsPopover];
        return;
    }
    NSMutableArray *dls = puntaCEFDownloadsList();
    NSUInteger cnt = dls ? MIN((NSUInteger)5, [dls count]) : 0;
    CGFloat popW = 340.0;
    CGFloat popH = (cnt == 0) ? 116.0 : (66.0 + (CGFloat)cnt * 54.0);
    NSRect wf = [win frame];
    NSRect bf = dlBtn ? [dlBtn frame] : NSMakeRect(wf.size.width - 34.0, wf.size.height - 30.0, 26.0, 26.0);
    CGFloat px = wf.origin.x + NSMaxX(bf) - popW;
    CGFloat py = wf.origin.y + bf.origin.y - popH - 4.0;
    NSRect sr = puntaLiveScreenFrame();
    if (px < sr.origin.x + 6.0) px = sr.origin.x + 6.0;
    if (py < sr.origin.y + 6.0) py = sr.origin.y + 6.0;

    if (!dlPopoverWin) {
        dlPopoverWin = [[PuntaWebPopoverWindow alloc]
            initWithContentRect: NSMakeRect(px, py, popW, popH)
                      styleMask: NSBorderlessWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [dlPopoverWin setLevel: NSPopUpMenuWindowLevel];
        [dlPopoverWin setReleasedWhenClosed: NO];
        [dlPopoverWin setDelegate: self];
        dlPopoverView = [[PuntaWebDownloadsPopoverView alloc] initWithFrame: NSMakeRect(0, 0, popW, popH)];
        [dlPopoverView setDelegate: self];
        [dlPopoverWin setContentView: dlPopoverView];
    } else {
        [dlPopoverWin setFrame: NSMakeRect(px, py, popW, popH) display: NO];
        [dlPopoverView setFrame: NSMakeRect(0, 0, popW, popH)];
    }
    [dlPopoverView setNeedsDisplay: YES];
    [dlPopoverWin makeKeyAndOrderFront: nil];
}

- (void) popoverOpenDownloadsFolder
{
    [self closeDownloadsPopover];
    [self actionRevealDownloadsDir: nil];
}

- (void) popoverRevealDownloadAtIndex: (NSNumber *)idxNum
{
    [self closeDownloadsPopover];
    NSInteger r = [idxNum integerValue];
    NSString *targetDir = nil;
    NSMutableArray *dls = puntaCEFDownloadsList();
    if (dls && r >= 0 && r < (NSInteger)[dls count]) {
        NSString *p = [[dls objectAtIndex: (NSUInteger)r] objectForKey: @"path"];
        if (p && [p length] > 0) {
            targetDir = [p stringByDeletingLastPathComponent];
        }
    }
    if (!targetDir || [targetDir length] == 0) {
        [self actionRevealDownloadsDir: nil];
        return;
    }
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaOpenPath"
                      object: targetDir];
}

- (void) popoverShowAllDownloads
{
    [self closeDownloadsPopover];
    [self actionShowDownloads: nil];
}

- (void) popoverCancelDownloadAtIndex: (NSNumber *)idxNum
{
    NSInteger r = [idxNum integerValue];
    NSMutableArray *dls = puntaCEFDownloadsList();
    if (dls && r >= 0 && r < (NSInteger)[dls count]) {
        puntaCEFCancelDownloadAtIndex((NSUInteger)r);
        [self _syncDownloadIndicator];
        if (downloadsTable) [downloadsTable reloadData];
    }
}

- (void) popoverPauseResumeDownloadAtIndex: (NSNumber *)idxNum
{
    NSInteger r = [idxNum integerValue];
    NSMutableArray *dls = puntaCEFDownloadsList();
    if (!dls || r < 0 || r >= (NSInteger)[dls count]) return;
    NSMutableDictionary *d = [dls objectAtIndex: (NSUInteger)r];
    NSString *st = [d objectForKey: @"status"] ?: @"";
    if ([st isEqualToString: @"Downloading"] || [st isEqualToString: @"Starting"]) {
        puntaCEFPauseDownloadAtIndex((NSUInteger)r);
    } else if ([st isEqualToString: @"Paused"] || [st isEqualToString: @"Interrupted"]) {
        if ([d objectForKey: @"cefCancelPtr"]) {
            puntaCEFResumeDownloadAtIndex((NSUInteger)r);
        } else {
            NSString *u = [d objectForKey: @"url"];
            PuntaWebView *wv = [self activeWebView];
            if (u && [u length] > 0 && wv) {
                [dls removeObjectAtIndex: (NSUInteger)r];
                [wv downloadURI: u];
            }
        }
    }
    [self _syncDownloadIndicator];
    if (downloadsTable) [downloadsTable reloadData];
}

- (void) windowDidResignKey: (NSNotification *)note
{
    if ([note object] == dlPopoverWin) {
        [self closeDownloadsPopover];
    }
}

- (void) webViewDownloadStarted
{
    [self _syncDownloadIndicator];
}

- (void) webViewDownloadsUpdated
{
    static NSUInteger lastDlCount = 0;
    [self _cleanupFinishedDetachedDownloadTabs];
    [self _syncDownloadIndicator];
    if (downloadsTable) [downloadsTable reloadData];
    NSMutableArray *dls = puntaCEFDownloadsList();
    NSUInteger curCnt = dls ? [dls count] : 0;
    if (curCnt > lastDlCount && win && (!dlPopoverWin || ![dlPopoverWin isVisible])) {
        [self actionToggleDownloadsPopover: nil];
    }
    lastDlCount = curCnt;
}

- (void) webView: (PuntaWebView *)wv didUpdateFindMatches: (int)count
{
    if (wv == [self activeWebView] && findMatchLabel) {
        [findMatchLabel setStringValue: [NSString stringWithFormat: @"%d matches", count]];
    }
}

- (void) webView: (PuntaWebView *)wv didReceiveConsoleLog: (NSString *)msg
{
    (void)wv;
    if (consoleText) {
        NSString *line = [NSString stringWithFormat: @"< %@\n", (msg ? msg : @"")];
        NSTextStorage *ts = [consoleText textStorage];
        [ts appendAttributedString: [[[NSAttributedString alloc] initWithString: line] autorelease]];
        [consoleText scrollRangeToVisible: NSMakeRange([ts length], 0)];
    }
}

- (void) webView: (PuntaWebView *)wv didFinishSourceHTML: (NSString *)html action: (NSString *)act
{
    if ([act isEqualToString: @"save"]) {
        NSSavePanel *sp = [NSSavePanel savePanel];
        [sp setAllowedFileTypes: [NSArray arrayWithObject: @"html"]];
        if ([sp runModal] == NSOKButton && [sp filename]) {
            [(html ? html : @"") writeToFile: [sp filename] atomically: YES encoding: NSUTF8StringEncoding error: NULL];
        }
    } else if ([act isEqualToString: @"print"]) {
        NSString *tmpHtml = puntaRuntimePath(@"web_print.html");
        if (!tmpHtml) {
            NSRunAlertPanel(PUNTAL(@"Print Page", @"Print Page"),
                            @"%@", PUNTAL(@"OK", @"OK"), nil, nil,
                            @"Runtime directory unavailable for print export.");
            return;
        }
        [(html ? html : @"") writeToFile: tmpHtml atomically: YES encoding: NSUTF8StringEncoding error: NULL];
        NSAlert *al = [[[NSAlert alloc] init] autorelease];
        [al setMessageText: PUNTAL(@"Print Page", @"Print Page")];
        [al setInformativeText: [NSString stringWithFormat: @"Page exported to %@.\nSend to default CUPS printer?", tmpHtml]];
        [al addButtonWithTitle: @"Print (CUPS)"];
        [al addButtonWithTitle: @"Cancel"];
        if ([al runModal] == NSAlertFirstButtonReturn) {
            NSString *cmd = [NSString stringWithFormat: @"lp -- %@ >/dev/null 2>&1 &", puntaShellQuote(tmpHtml)];
            system([cmd UTF8String]);
        }
    } else {
        NSWindow *sw = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(120, 120, 680, 480)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [sw setTitle: [NSString stringWithFormat: @"Page Source — %@", ([wv currentURI] ?: @"")]];
        [sw setReleasedWhenClosed: YES];
        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: [[sw contentView] bounds]] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        NSTextView *tv = [[[NSTextView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
        [tv setEditable: NO];
        [tv setFont: [NSFont userFixedPitchFontOfSize: 11.5]];
        [tv setString: (html ? html : @"")];
        [sv setDocumentView: tv];
        [[sw contentView] addSubview: sv];
        [sw makeKeyAndOrderFront: nil];
    }
}

- (void) webViewShortcutAction: (NSString *)actName arg: (NSInteger)arg
{
    if ([actName isEqualToString: @"find"]) [self actionShowFind: nil];
    else if ([actName isEqualToString: @"history"]) [self actionShowHistory: nil];
    else if ([actName isEqualToString: @"downloads"]) [self actionShowDownloads: nil];
    else if ([actName isEqualToString: @"source"]) [self actionViewSource: nil];
    else if ([actName isEqualToString: @"save"]) [self actionSavePage: nil];
    else if ([actName isEqualToString: @"print"]) [self actionPrintPage: nil];
    else if ([actName isEqualToString: @"console"]) [self actionShowConsole: nil];
    else if ([actName isEqualToString: @"reopenTab"]) [self actionReopenClosedTab: nil];
    else if ([actName isEqualToString: @"privateTab"]) [self actionNewPrivateTab: nil];
    else if ([actName isEqualToString: @"reload"]) [self actionReload: nil];
    else if ([actName isEqualToString: @"exitFullscreen"]) [self _exitHTML5FullscreenNotifyDOM: YES];
    else if ([actName isEqualToString: @"nextTab"] && [tabs count] > 1) {
        [self selectTabAtIndex: (activeTabIndex + 1) % [tabs count]];
    } else if ([actName isEqualToString: @"prevTab"] && [tabs count] > 1) {
        [self selectTabAtIndex: (activeTabIndex == 0 ? [tabs count] - 1 : activeTabIndex - 1)];
    } else if ([actName isEqualToString: @"selectTab"] && arg >= 0 && arg < (NSInteger)[tabs count]) {
        [self selectTabAtIndex: (NSUInteger)arg];
    }
}

/* URL Otomatik Öneri & Find Bar Metin Değişimi */
- (void) controlTextDidChange: (NSNotification *)notif
{
    id obj = [notif object];
    if (obj == findField) {
        [[self activeWebView] findText: [findField stringValue]];
        return;
    }
    if (obj == historyFilterField) {
        [self refreshHistoryFilter];
        return;
    }
    if (obj == urlField) {
        NSString *q = [[urlField stringValue] lowercaseString];
        [suggestItems removeAllObjects];
        if ([q length] >= 1) {
            NSMutableSet *seen = [NSMutableSet set];
            NSUInteger i;
            for (i = 0; i < [bookmarks count] && [suggestItems count] < 8; i++) {
                NSDictionary *b = [bookmarks objectAtIndex: i];
                NSString *u = [b objectForKey: @"url"];
                NSString *t = [b objectForKey: @"title"];
                if (([[u lowercaseString] rangeOfString: q].location != NSNotFound ||
                     [[t lowercaseString] rangeOfString: q].location != NSNotFound) &&
                    ![seen containsObject: u]) {
                    [seen addObject: u];
                    [suggestItems addObject: b];
                }
            }
            for (i = 0; i < [historyList count] && [suggestItems count] < 10; i++) {
                NSDictionary *h = [historyList objectAtIndex: i];
                NSString *u = [h objectForKey: @"url"];
                NSString *t = [h objectForKey: @"title"];
                if (([[u lowercaseString] rangeOfString: q].location != NSNotFound ||
                     [[t lowercaseString] rangeOfString: q].location != NSNotFound) &&
                    ![seen containsObject: u]) {
                    [seen addObject: u];
                    [suggestItems addObject: h];
                }
            }
        }
        if ([suggestItems count] > 0) {
            NSRect ur = [urlField frame];
            NSPoint pt = [win convertBaseToScreen: ur.origin];
            CGFloat sh = MIN(180.0, (CGFloat)[suggestItems count] * 22.0 + 4.0);
            if (!suggestWin) {
                suggestWin = [[NSWindow alloc]
                    initWithContentRect: NSMakeRect(pt.x, pt.y - sh, ur.size.width, sh)
                              styleMask: NSBorderlessWindowMask
                                backing: NSBackingStoreBuffered
                                  defer: NO];
                [suggestWin setLevel: NSFloatingWindowLevel];
                NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: [[suggestWin contentView] bounds]] autorelease];
                [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
                suggestTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
                [suggestTable setTag: 101];
                [suggestTable setHeaderView: nil];
                NSTableColumn *col = [[[NSTableColumn alloc] initWithIdentifier: @"s"] autorelease];
                [col setWidth: ur.size.width - 6.0];
                [suggestTable addTableColumn: col];
                [suggestTable setDataSource: self];
                [suggestTable setDelegate: self];
                [suggestTable setTarget: self];
                [suggestTable setAction: @selector(onPickSuggestion:)];
                [sv setDocumentView: suggestTable];
                [[suggestWin contentView] addSubview: sv];
            } else {
                [suggestWin setFrame: NSMakeRect(pt.x, pt.y - sh, ur.size.width, sh) display: YES];
            }
            [suggestTable reloadData];
            [suggestWin orderFront: nil];
        } else if (suggestWin) {
            [suggestWin orderOut: nil];
        }
    }
}

- (void) controlTextDidEndEditing: (NSNotification *)notif
{
    if ([notif object] == urlField && suggestWin) {
        [suggestWin performSelector: @selector(orderOut:) withObject: nil afterDelay: 0.15];
    }
}

- (void) onPickSuggestion: (id)sender
{
    NSInteger r = [suggestTable clickedRow];
    if (r < 0) r = [suggestTable selectedRow];
    if (r >= 0 && r < (NSInteger)[suggestItems count]) {
        NSString *u = [[suggestItems objectAtIndex: (NSUInteger)r] objectForKey: @"url"];
        [suggestWin orderOut: nil];
        if (u) [[self activeWebView] loadURLString: u];
    }
}

- (void) tabBarDidSelectIndex: (NSUInteger)index { [self selectTabAtIndex: index]; }
- (void) tabBarDidCloseIndex: (NSUInteger)index  { [self closeTabAtIndex: index]; }
- (void) tabBarDidRequestNewTab                  { [self addNewTabWithURL: HOME_URL ephemeral: NO]; }

/* Menü & Buton İşlemleri */
- (void) actionGo: (id)sender
{
    if (suggestWin) [suggestWin orderOut: nil];
    PuntaWebView *wv = [self activeWebView];
    [wv loadURLString: [urlField stringValue]];
    if (win && wv) {
        [win makeFirstResponder: wv];
        [wv focusBrowser];
    }
}
- (void) actionBack: (id)sender       { [[self activeWebView] goBack]; }
- (void) actionForward: (id)sender    { [[self activeWebView] goForward]; }
- (void) actionReload: (id)sender     { [[self activeWebView] reload]; }
- (void) actionStop: (id)sender       { [[self activeWebView] stopLoading]; }
- (void) actionHome: (id)sender       { [[self activeWebView] loadURLString: puntaWebHomeURL()]; }
- (void) actionToggleMute: (id)sender { [[self activeWebView] toggleMute]; }
- (void) actionNewWindow: (id)sender
{
    if (!win) {
        [self ensureMainWindow];
        return;
    }
    NSString *webApp = [[NSBundle mainBundle] bundlePath];
    if (!webApp || ![webApp hasSuffix: @".app"]) {
        webApp = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"Web"];
    }
    if (!webApp || [webApp length] == 0) webApp = @"/Applications/Web.app";
    @try {
        [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                 arguments: [NSArray arrayWithObject: webApp]];
    } @catch (NSException *ex) {
        puntaLog(@"PuntaWeb", @"actionNewWindow launch failed for %@: %@", webApp, ex);
    }
}
- (void) actionNewTab: (id)sender        { [self addNewTabWithURL: puntaWebHomeURL() ephemeral: NO]; }
- (void) actionNewPrivateTab: (id)sender { [self addNewTabWithURL: puntaWebHomeURL() ephemeral: YES]; }
- (void) actionCloseTab: (id)sender      { [self closeTabAtIndex: activeTabIndex]; }
- (void) actionReopenClosedTab: (id)sender
{
    if ([closedTabURLs count] > 0) {
        NSString *u = [[[closedTabURLs lastObject] retain] autorelease];
        [closedTabURLs removeLastObject];
        [self addNewTabWithURL: u ephemeral: NO];
    }
}
- (void) actionFocusURL: (id)sender   { [win makeFirstResponder: urlField]; }
- (void) actionZoomIn: (id)sender     { [[self activeWebView] zoomIn]; }
- (void) actionZoomOut: (id)sender    { [[self activeWebView] zoomOut]; }
- (void) actionZoomReset: (id)sender  { [[self activeWebView] zoomReset]; }

- (void) actionShowFind: (id)sender
{
    findBarVisible = YES;
    [self _layoutWebContainer];
    [win makeFirstResponder: findField];
}
- (void) actionFindNext: (id)sender  { [[self activeWebView] findNext]; }
- (void) actionFindPrev: (id)sender  { [[self activeWebView] findPrevious]; }
- (void) actionCloseFind: (id)sender
{
    findBarVisible = NO;
    [[self activeWebView] findFinish];
    [self _layoutWebContainer];
}

- (void) actionShowSecurityInfo: (id)sender
{
    NSString *u = [[self activeWebView] currentURI];
    BOOL isSec = [u hasPrefix: @"https://"];
    NSAlert *al = [[[NSAlert alloc] init] autorelease];
    [al setMessageText: (isSec ? @"Connection is Secure (HTTPS)" : @"Connection Not Encrypted")];
    [al setInformativeText: [NSString stringWithFormat: @"Address: %@", (u ?: @"")]];
    [al addButtonWithTitle: @"OK"];
    [al runModal];
}

- (void) actionSetSearchEngine: (id)sender
{
    NSString *t = [sender title];
    if (t) {
        [[NSUserDefaults standardUserDefaults] setObject: t forKey: @"PuntaWebSearchEngine"];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [self rebuildSearchEngineMenu];
    }
}

- (void) actionSavePage: (id)sender   { [[self activeWebView] requestPageSourceForAction: @"save"]; }
- (void) actionPrintPage: (id)sender  { [[self activeWebView] requestPageSourceForAction: @"print"]; }
- (void) actionViewSource: (id)sender { [[self activeWebView] requestPageSourceForAction: @"source"]; }

- (void) actionShowConsole: (id)sender
{
    if (!consoleWin) {
        consoleWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(160, 100, 600, 340)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [consoleWin setTitle: PUNTAL(@"Developer JS Console — Web", @"Developer JS Console — Web")];
        NSView *cv = [consoleWin contentView];
        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 34, 600, 306)] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        consoleText = [[NSTextView alloc] initWithFrame: [[sv contentView] bounds]];
        [consoleText setEditable: NO];
        [consoleText setFont: [NSFont userFixedPitchFontOfSize: 11.5]];
        [sv setDocumentView: consoleText];
        consoleInput = [[NSTextField alloc] initWithFrame: NSMakeRect(8, 6, 510, 22)];
        [consoleInput setTarget: self]; [consoleInput setAction: @selector(actionRunConsoleJS:)];
        [consoleInput setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
        NSButton *runBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(524, 5, 68, 24)] autorelease];
        [runBtn setTitle: PUNTAL(@"Run", @"Run")]; [runBtn setTarget: self]; [runBtn setAction: @selector(actionRunConsoleJS:)];
        [runBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
        [cv addSubview: sv]; [cv addSubview: consoleInput]; [cv addSubview: runBtn];
    }
    [consoleWin makeKeyAndOrderFront: nil];
    [consoleWin makeFirstResponder: consoleInput];
}

- (void) actionRunConsoleJS: (id)sender
{
    NSString *js = [consoleInput stringValue];
    if (!js || [js length] == 0) return;
    NSString *line = [NSString stringWithFormat: @"> %@\n", js];
    [[consoleText textStorage] appendAttributedString: [[[NSAttributedString alloc] initWithString: line] autorelease]];
    [consoleInput setStringValue: @""];
    [[self activeWebView] evalJavaScript: js];
}

/* Geçmiş Penceresi */
- (void) refreshHistoryFilter
{
    [filteredHistory removeAllObjects];
    NSString *q = historyFilterField ? [[historyFilterField stringValue] lowercaseString] : @"";
    NSUInteger i;
    for (i = 0; i < [historyList count]; i++) {
        NSDictionary *h = [historyList objectAtIndex: i];
        if ([q length] == 0 ||
            [[[h objectForKey: @"title"] lowercaseString] rangeOfString: q].location != NSNotFound ||
            [[[h objectForKey: @"url"] lowercaseString] rangeOfString: q].location != NSNotFound) {
            [filteredHistory addObject: h];
        }
    }
    if (historyTable) [historyTable reloadData];
}

- (void) actionShowHistory: (id)sender
{
    if (!historyWin) {
        historyWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(140, 140, 620, 420)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [historyWin setTitle: PUNTAL(@"History — Web", @"History — Web")];
        NSView *cv = [historyWin contentView];
        historyFilterField = [[NSTextField alloc] initWithFrame: NSMakeRect(10, 386, 480, 22)];
        [historyFilterField setDelegate: self];
        [historyFilterField setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
        NSButton *clrBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(500, 384, 110, 26)] autorelease];
        [clrBtn setTitle: PUNTAL(@"Clear History", @"Clear History")]; [clrBtn setTarget: self]; [clrBtn setAction: @selector(actionClearHistory:)];
        [clrBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(10, 10, 600, 368)] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        historyTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
        [historyTable setTag: 102];
        NSTableColumn *c1 = [[[NSTableColumn alloc] initWithIdentifier: @"date"] autorelease];
        [c1 setWidth: 118.0]; [[c1 headerCell] setStringValue: PUNTAL(@"Date", @"Date")];
        NSTableColumn *c2 = [[[NSTableColumn alloc] initWithIdentifier: @"title"] autorelease];
        [c2 setWidth: 210.0]; [[c2 headerCell] setStringValue: PUNTAL(@"Title", @"Title")];
        NSTableColumn *c3 = [[[NSTableColumn alloc] initWithIdentifier: @"url"] autorelease];
        [c3 setWidth: 250.0]; [[c3 headerCell] setStringValue: @"URL"];
        [historyTable addTableColumn: c1]; [historyTable addTableColumn: c2]; [historyTable addTableColumn: c3];
        [historyTable setDataSource: self]; [historyTable setDelegate: self];
        [historyTable setDoubleAction: @selector(actionOpenHistoryRow:)];
        [historyTable setTarget: self];
        [sv setDocumentView: historyTable];
        [cv addSubview: historyFilterField]; [cv addSubview: clrBtn]; [cv addSubview: sv];
    }
    [self refreshHistoryFilter];
    [historyWin makeKeyAndOrderFront: nil];
}

- (void) actionOpenHistoryRow: (id)sender
{
    NSInteger r = [historyTable clickedRow];
    if (r >= 0 && r < (NSInteger)[filteredHistory count]) {
        NSString *u = [[filteredHistory objectAtIndex: (NSUInteger)r] objectForKey: @"url"];
        if (u) [self addNewTabWithURL: u ephemeral: NO];
    }
}

- (void) actionClearHistory: (id)sender
{
    [historyList removeAllObjects];
    [historyList writeToFile: [self historyFilePath] atomically: YES];
    [self rebuildHistoryMenu];
    [self refreshHistoryFilter];
}

- (void) actionClearBrowsingData: (id)sender
{
    NSAlert *al = [[[NSAlert alloc] init] autorelease];
    [al setMessageText: PUNTAL(@"Clear Browsing Data", @"Clear Browsing Data")];
    [al setInformativeText: PUNTAL(@"This will clear cookies, cache, local storage and browsing history.", @"This will clear cookies, cache, local storage and browsing history.")];
    [al addButtonWithTitle: @"Clear All"];
    [al addButtonWithTitle: @"Cancel"];
    if ([al runModal] == NSAlertFirstButtonReturn) {
        [self actionClearHistory: nil];
        puntaCEFClearBrowsingData();
    }
}

/* Tarayıcı Ayarları Penceresi (General / Privacy & Security / History & Data) */
- (void) _syncSettingsWindow
{
    if (!settingsWin) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [setHomeField setStringValue: puntaWebHomeURL()];
    NSString *eng = [ud stringForKey: @"PuntaWebSearchEngine"];
    if (!eng || ![setEnginePopup itemWithTitle: eng]) eng = @"DuckDuckGo";
    [setEnginePopup selectItemWithTitle: eng];
    [setDlField setStringValue: puntaWebDownloadDir()];
    [setAskDlCheck setState: ([ud boolForKey: @"PuntaWebAskDownload"] ? NSOnState : NSOffState)];

    NSInteger cpol = [ud integerForKey: @"PuntaWebCookiePolicy"];
    if (cpol < 0 || cpol > 2) cpol = 0;
    [setCookiePopup selectItemAtIndex: cpol];
    [setJSCheck setState: (![ud boolForKey: @"PuntaWebDisableJS"] ? NSOnState : NSOffState)];
    [setStorageCheck setState: (![ud boolForKey: @"PuntaWebDisableStorage"] ? NSOnState : NSOffState)];
    [setHistCheck setState: (![ud boolForKey: @"PuntaWebDisableHistory"] ? NSOnState : NSOffState)];
}

- (void) actionShowSettings: (id)sender
{
    if (!settingsWin) {
        CGFloat sw = 500.0, sh = 340.0;
        settingsWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(160, 140, sw, sh)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [settingsWin setTitle: PUNTAL(@"Settings — Web", @"Settings — Web")];
        NSView *cv = [settingsWin contentView];

        NSTabView *tv = [[[NSTabView alloc] initWithFrame: NSMakeRect(12, 46, sw - 24, sh - 58)] autorelease];
        [cv addSubview: tv];

        /* TAB 1: General */
        NSTabViewItem *t1 = [[[NSTabViewItem alloc] initWithIdentifier: @"gen"] autorelease];
        [t1 setLabel: PUNTAL(@"General", @"General")];
        NSView *v1 = [t1 view];

        NSTextField *hl = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 206, 120, 18)] autorelease];
        [hl setStringValue: PUNTAL(@"Home Page:", @"Home Page:")]; [hl setBezeled: NO]; [hl setDrawsBackground: NO]; [hl setEditable: NO];
        setHomeField = [[NSTextField alloc] initWithFrame: NSMakeRect(140, 204, 224, 22)];
        NSButton *curBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(370, 202, 86, 26)] autorelease];
        [curBtn setTitle: PUNTAL(@"Use Current", @"Use Current")]; [curBtn setTarget: self]; [curBtn setAction: @selector(actionSettingsUseCurrentHome:)];

        NSTextField *el = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 168, 120, 18)] autorelease];
        [el setStringValue: PUNTAL(@"Search Engine:", @"Search Engine:")]; [el setBezeled: NO]; [el setDrawsBackground: NO]; [el setEditable: NO];
        setEnginePopup = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(140, 165, 180, 24) pullsDown: NO];
        [setEnginePopup addItemsWithTitles: [NSArray arrayWithObjects: @"DuckDuckGo", @"Google", @"Wikipedia", @"Bing", nil]];

        NSTextField *dl = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 126, 120, 18)] autorelease];
        [dl setStringValue: PUNTAL(@"Downloads Folder:", @"Downloads Folder:")]; [dl setBezeled: NO]; [dl setDrawsBackground: NO]; [dl setEditable: NO];
        setDlField = [[NSTextField alloc] initWithFrame: NSMakeRect(140, 124, 224, 22)];
        NSButton *chBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(370, 122, 86, 26)] autorelease];
        [chBtn setTitle: PUNTAL(@"Choose...", @"Choose...")]; [chBtn setTarget: self]; [chBtn setAction: @selector(actionSettingsChooseDlDir:)];

        setAskDlCheck = [[NSButton alloc] initWithFrame: NSMakeRect(140, 88, 300, 22)];
        [setAskDlCheck setButtonType: NSSwitchButton];
        [setAskDlCheck setTitle: PUNTAL(@"Always ask where to save each file", @"Always ask where to save each file")];

        [v1 addSubview: hl]; [v1 addSubview: setHomeField]; [v1 addSubview: curBtn];
        [v1 addSubview: el]; [v1 addSubview: setEnginePopup];
        [v1 addSubview: dl]; [v1 addSubview: setDlField]; [v1 addSubview: chBtn];
        [v1 addSubview: setAskDlCheck];
        [tv addTabViewItem: t1];

        /* TAB 2: Privacy & Security */
        NSTabViewItem *t2 = [[[NSTabViewItem alloc] initWithIdentifier: @"priv"] autorelease];
        [t2 setLabel: PUNTAL(@"Privacy & Security", @"Privacy & Security")];
        NSView *v2 = [t2 view];

        NSTextField *cl = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 206, 120, 18)] autorelease];
        [cl setStringValue: PUNTAL(@"Cookies Policy:", @"Cookies Policy:")]; [cl setBezeled: NO]; [cl setDrawsBackground: NO]; [cl setEditable: NO];
        setCookiePopup = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(140, 203, 240, 24) pullsDown: NO];
        [setCookiePopup addItemsWithTitles: [NSArray arrayWithObjects:
            @"Accept All Cookies", @"Block Third-Party Cookies", @"Block All Cookies", nil]];

        setJSCheck = [[NSButton alloc] initWithFrame: NSMakeRect(14, 164, 340, 22)];
        [setJSCheck setButtonType: NSSwitchButton];
        [setJSCheck setTitle: PUNTAL(@"Enable JavaScript (recommended for modern sites)", @"Enable JavaScript (recommended for modern sites)")];

        setStorageCheck = [[NSButton alloc] initWithFrame: NSMakeRect(14, 134, 340, 22)];
        [setStorageCheck setButtonType: NSSwitchButton];
        [setStorageCheck setTitle: PUNTAL(@"Enable HTML5 Local Storage & Web Databases", @"Enable HTML5 Local Storage & Web Databases")];

        NSButton *clrCacheBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(14, 80, 170, 26)] autorelease];
        [clrCacheBtn setTitle: PUNTAL(@"Clear Cookies & Cache", @"Clear Cookies & Cache")]; [clrCacheBtn setTarget: self]; [clrCacheBtn setAction: @selector(actionSettingsClearCookiesCache:)];
        NSButton *clrAllBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(194, 80, 170, 26)] autorelease];
        [clrAllBtn setTitle: PUNTAL(@"Clear All Data...", @"Clear All Data...")]; [clrAllBtn setTarget: self]; [clrAllBtn setAction: @selector(actionClearBrowsingData:)];

        [v2 addSubview: cl]; [v2 addSubview: setCookiePopup];
        [v2 addSubview: setJSCheck]; [v2 addSubview: setStorageCheck];
        [v2 addSubview: clrCacheBtn]; [v2 addSubview: clrAllBtn];
        [tv addTabViewItem: t2];

        /* TAB 3: History & Bookmarks */
        NSTabViewItem *t3 = [[[NSTabViewItem alloc] initWithIdentifier: @"hist"] autorelease];
        [t3 setLabel: PUNTAL(@"History & Bookmarks", @"History & Bookmarks")];
        NSView *v3 = [t3 view];

        setHistCheck = [[NSButton alloc] initWithFrame: NSMakeRect(14, 198, 340, 22)];
        [setHistCheck setButtonType: NSSwitchButton];
        [setHistCheck setTitle: PUNTAL(@"Record browsing history", @"Record browsing history")];

        NSButton *ohBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(14, 146, 170, 26)] autorelease];
        [ohBtn setTitle: PUNTAL(@"History Manager...", @"History Manager...")]; [ohBtn setTarget: self]; [ohBtn setAction: @selector(actionShowHistory:)];
        NSButton *obBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(194, 146, 170, 26)] autorelease];
        [obBtn setTitle: PUNTAL(@"Bookmarks Manager...", @"Bookmarks Manager...")]; [obBtn setTarget: self]; [obBtn setAction: @selector(actionManageBookmarks:)];
        NSButton *odBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(14, 108, 170, 26)] autorelease];
        [odBtn setTitle: PUNTAL(@"Downloads...", @"Downloads...")]; [odBtn setTarget: self]; [odBtn setAction: @selector(actionShowDownloads:)];
        NSButton *chistBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(194, 108, 170, 26)] autorelease];
        [chistBtn setTitle: PUNTAL(@"Clear History", @"Clear History")]; [chistBtn setTarget: self]; [chistBtn setAction: @selector(actionClearHistory:)];

        [v3 addSubview: setHistCheck];
        [v3 addSubview: ohBtn]; [v3 addSubview: obBtn];
        [v3 addSubview: odBtn]; [v3 addSubview: chistBtn];
        [tv addTabViewItem: t3];

        NSButton *applyBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(sw - 124, 10, 112, 28)] autorelease];
        [applyBtn setTitle: PUNTAL(@"Save & Apply", @"Save & Apply")]; [applyBtn setTarget: self]; [applyBtn setAction: @selector(actionSaveBrowserSettings:)];
        [cv addSubview: applyBtn];
    }
    [self _syncSettingsWindow];
    [settingsWin makeKeyAndOrderFront: nil];
}

- (void) actionSettingsUseCurrentHome: (id)sender
{
    NSString *u = [[self activeWebView] currentURI];
    if (u && [u length] > 0) [setHomeField setStringValue: u];
}

- (void) actionSettingsChooseDlDir: (id)sender
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setCanChooseFiles: NO];
    [op setCanChooseDirectories: YES];
    if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
        [setDlField setStringValue: [[op filenames] objectAtIndex: 0]];
    }
}

- (void) actionSettingsClearCookiesCache: (id)sender
{
    puntaCEFClearBrowsingData();
    NSAlert *al = [[[NSAlert alloc] init] autorelease];
    [al setMessageText: PUNTAL(@"Cookies & Cache Cleared", @"Cookies & Cache Cleared")];
    [al setInformativeText: PUNTAL(@"All stored cookies, cache and site data have been cleared.", @"All stored cookies, cache and site data have been cleared.")];
    [al addButtonWithTitle: @"OK"];
    [al runModal];
}

- (void) actionSaveBrowserSettings: (id)sender
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *hp = [[setHomeField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([hp length] > 0) [ud setObject: hp forKey: @"PuntaWebHomePage"];
    NSString *eng = [setEnginePopup titleOfSelectedItem];
    if (eng) [ud setObject: eng forKey: @"PuntaWebSearchEngine"];
    NSString *dl = [[setDlField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([dl length] > 0) [ud setObject: dl forKey: @"PuntaWebDownloadDir"];
    [ud setBool: ([setAskDlCheck state] == NSOnState) forKey: @"PuntaWebAskDownload"];
    [ud setInteger: [setCookiePopup indexOfSelectedItem] forKey: @"PuntaWebCookiePolicy"];
    [ud setBool: ([setJSCheck state] != NSOnState) forKey: @"PuntaWebDisableJS"];
    [ud setBool: ([setStorageCheck state] != NSOnState) forKey: @"PuntaWebDisableStorage"];
    [ud setBool: ([setHistCheck state] != NSOnState) forKey: @"PuntaWebDisableHistory"];
    [ud synchronize];

    [self rebuildSearchEngineMenu];
    NSUInteger i;
    for (i = 0; i < [tabs count]; i++) {
        [[tabs objectAtIndex: i] applySettingsToWebView];
    }
    [settingsWin orderOut: nil];
}

/* İndirmeler Penceresi */
- (void) actionShowDownloads: (id)sender
{
    if (downloadsWin && ![downloadsWin isVisible]) {
        [downloadsWin setDelegate: nil];
        [downloadsWin close];
        downloadsWin = nil;
        downloadsTable = nil;
    }
    if (!downloadsWin) {
        NSRect sr = puntaLiveScreenFrame();
        CGFloat dw = 560.0, dh = 320.0;
        downloadsWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(floor(NSMidX(sr) - dw * 0.5), floor(NSMidY(sr) - dh * 0.5), dw, dh)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [downloadsWin setTitle: PUNTAL(@"Downloads — Web", @"Downloads — Web")];
        [downloadsWin setReleasedWhenClosed: YES];
        [downloadsWin setDelegate: self];
        NSView *cv = [downloadsWin contentView];
        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(10, 44, 540, 266)] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        downloadsTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
        [downloadsTable setTag: 103];
        NSTableColumn *c1 = [[[NSTableColumn alloc] initWithIdentifier: @"file"] autorelease];
        [c1 setWidth: 230.0]; [[c1 headerCell] setStringValue: PUNTAL(@"File", @"File")];
        NSTableColumn *c2 = [[[NSTableColumn alloc] initWithIdentifier: @"status"] autorelease];
        [c2 setWidth: 180.0]; [[c2 headerCell] setStringValue: PUNTAL(@"Status", @"Status")];
        NSTableColumn *c3 = [[[NSTableColumn alloc] initWithIdentifier: @"prog"] autorelease];
        [c3 setWidth: 90.0]; [[c3 headerCell] setStringValue: PUNTAL(@"Progress", @"Progress")];
        [downloadsTable addTableColumn: c1]; [downloadsTable addTableColumn: c2]; [downloadsTable addTableColumn: c3];
        [downloadsTable setDataSource: self]; [downloadsTable setDelegate: self];
        [sv setDocumentView: downloadsTable];

        NSButton *openBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(10, 10, 120, 26)] autorelease];
        [openBtn setTitle: PUNTAL(@"Open Folder", @"Open Folder")]; [openBtn setTarget: self]; [openBtn setAction: @selector(actionRevealDownloadsDir:)];
        NSButton *prBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(138, 10, 148, 26)] autorelease];
        [prBtn setTitle: PUNTAL(@"Pause / Resume", @"Pause / Resume")]; [prBtn setTarget: self]; [prBtn setAction: @selector(actionPauseResumeDownload:)];
        NSButton *canBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(294, 10, 124, 26)] autorelease];
        [canBtn setTitle: PUNTAL(@"Cancel Selected", @"Cancel Selected")]; [canBtn setTarget: self]; [canBtn setAction: @selector(actionCancelDownload:)];
        [cv addSubview: sv]; [cv addSubview: openBtn]; [cv addSubview: prBtn]; [cv addSubview: canBtn];
    }
    if (downloadsTable) [downloadsTable reloadData];
    [NSApp activateIgnoringOtherApps: YES];
    [downloadsWin makeKeyAndOrderFront: nil];
    [downloadsWin orderFrontRegardless];
}

- (void) actionPauseResumeDownload: (id)sender
{
    NSInteger r = downloadsTable ? [downloadsTable selectedRow] : -1;
    if (r >= 0) {
        [self popoverPauseResumeDownloadAtIndex: [NSNumber numberWithInteger: r]];
    }
}

- (void) actionRevealDownloadsDir: (id)sender
{
    @try {
        NSString *dlDir = puntaWebDownloadDir();
        [[NSFileManager defaultManager] createDirectoryAtPath: dlDir
                                  withIntermediateDirectories: YES
                                                   attributes: nil
                                                        error: NULL];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaOpenPath"
                          object: dlDir];
    } @catch (NSException *ex) {
        NSLog(@"PuntaWeb actionRevealDownloadsDir exception: %@ - %@", [ex name], [ex reason]);
    }
}

- (void) actionCancelDownload: (id)sender
{
    NSInteger r = downloadsTable ? [downloadsTable selectedRow] : -1;
    NSMutableArray *dls = puntaCEFDownloadsList();
    if (dls && r >= 0 && r < (NSInteger)[dls count]) {
        puntaCEFCancelDownloadAtIndex((NSUInteger)r);
        [downloadsTable reloadData];
    }
}

/* Yer İmleri Yöneticisi */
- (void) actionManageBookmarks: (id)sender
{
    if (!bmWin) {
        bmWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(180, 160, 560, 340)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [bmWin setTitle: PUNTAL(@"Bookmarks Manager — Web", @"Bookmarks Manager — Web")];
        [bmWin setReleasedWhenClosed: YES];
        [bmWin setDelegate: self];
        NSView *cv = [bmWin contentView];
        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(10, 44, 540, 286)] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        bmTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
        [bmTable setTag: 104];
        NSTableColumn *c1 = [[[NSTableColumn alloc] initWithIdentifier: @"title"] autorelease];
        [c1 setWidth: 200.0]; [[c1 headerCell] setStringValue: PUNTAL(@"Title", @"Title")];
        NSTableColumn *c2 = [[[NSTableColumn alloc] initWithIdentifier: @"url"] autorelease];
        [c2 setWidth: 310.0]; [[c2 headerCell] setStringValue: @"URL"];
        [bmTable addTableColumn: c1]; [bmTable addTableColumn: c2];
        [bmTable setDataSource: self]; [bmTable setDelegate: self];
        [bmTable setDoubleAction: @selector(actionOpenBookmarkRow:)];
        [bmTable setTarget: self];
        [sv setDocumentView: bmTable];

        NSButton *delBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(10, 10, 120, 26)] autorelease];
        [delBtn setTitle: PUNTAL(@"Delete Selected", @"Delete Selected")]; [delBtn setTarget: self]; [delBtn setAction: @selector(actionDeleteBookmarkRow:)];
        [cv addSubview: sv]; [cv addSubview: delBtn];
    }
    [bmTable reloadData];
    [bmWin makeKeyAndOrderFront: nil];
}

- (void) actionOpenBookmarkRow: (id)sender
{
    NSInteger r = [bmTable clickedRow];
    if (r >= 0 && r < (NSInteger)[bookmarks count]) {
        NSString *u = [[bookmarks objectAtIndex: (NSUInteger)r] objectForKey: @"url"];
        if (u) [[self activeWebView] loadURLString: u];
    }
}

- (void) actionDeleteBookmarkRow: (id)sender
{
    NSInteger r = [bmTable selectedRow];
    if (r >= 0 && r < (NSInteger)[bookmarks count]) {
        [bookmarks removeObjectAtIndex: (NSUInteger)r];
        [bookmarks writeToFile: [self bookmarksFilePath] atomically: YES];
        [self rebuildBookmarksMenu];
        [bmTable reloadData];
        [self syncUIWithActiveTab];
    }
}

/* NSTableView DataSource */
- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
    if (tv == suggestTable) return (NSInteger)[suggestItems count];
    if (tv == historyTable) return (NSInteger)[filteredHistory count];
    if (tv == downloadsTable) {
        NSMutableArray *dls = puntaCEFDownloadsList();
        return dls ? (NSInteger)[dls count] : 0;
    }
    if (tv == bmTable) return (NSInteger)[bookmarks count];
    return 0;
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    NSString *cid = [col identifier];
    if (tv == suggestTable && row >= 0 && row < (NSInteger)[suggestItems count]) {
        NSDictionary *d = [suggestItems objectAtIndex: (NSUInteger)row];
        return [NSString stringWithFormat: @"%@ — %@", ([d objectForKey: @"title"] ?: @""), ([d objectForKey: @"url"] ?: @"")];
    }
    if (tv == historyTable && row >= 0 && row < (NSInteger)[filteredHistory count]) {
        return ([[filteredHistory objectAtIndex: (NSUInteger)row] objectForKey: cid] ?: @"");
    }
    if (tv == downloadsTable) {
        NSMutableArray *dls = puntaCEFDownloadsList();
        if (dls && row >= 0 && row < (NSInteger)[dls count]) {
            NSDictionary *d = [dls objectAtIndex: (NSUInteger)row];
            if ([cid isEqualToString: @"file"]) return ([d objectForKey: @"filename"] ?: @"");
            if ([cid isEqualToString: @"status"]) return ([d objectForKey: @"status"] ?: @"");
            if ([cid isEqualToString: @"prog"]) {
                int pct = (int)([[d objectForKey: @"progress"] doubleValue] * 100.0);
                return [NSString stringWithFormat: @"%d%%", pct];
            }
        }
    }
    if (tv == bmTable && row >= 0 && row < (NSInteger)[bookmarks count]) {
        return ([[bookmarks objectAtIndex: (NSUInteger)row] objectForKey: cid] ?: @"");
    }
    return @"";
}

- (void) actionCut: (id)sender
{
    id fr = [win firstResponder];
    if ([fr isKindOfClass: [NSText class]]) [fr cut: sender];
    else [[self activeWebView] cutToPasteboard];
}
- (void) actionCopy: (id)sender
{
    id fr = [win firstResponder];
    if ([fr isKindOfClass: [NSText class]]) [fr copy: sender];
    else [[self activeWebView] copyToPasteboard];
}
- (void) actionPaste: (id)sender
{
    id fr = [win firstResponder];
    if ([fr isKindOfClass: [NSText class]]) [fr paste: sender];
    else [[self activeWebView] pasteFromPasteboard];
}
- (void) actionSelectAll: (id)sender
{
    id fr = [win firstResponder];
    if ([fr isKindOfClass: [NSText class]]) [fr selectAll: sender];
    else [[self activeWebView] execEditCommand: "SelectAll"];
}

- (void) actionOpenBookmark: (id)sender
{
    NSString *url = [sender representedObject];
    if (url) [[self activeWebView] loadURLString: url];
}

- (void) actionOpenBookmarkBar: (id)sender
{
    NSInteger idx = [sender tag];
    if (idx >= 0 && idx < (NSInteger)[bookmarks count]) {
        NSString *u = [[bookmarks objectAtIndex: (NSUInteger)idx] objectForKey: @"url"];
        if (u) [[self activeWebView] loadURLString: u];
    }
}

- (void) actionToggleBookmark: (id)sender
{
    PuntaWebView *wv = [self activeWebView];
    if (!wv) return;
    NSString *uri = [wv currentURI];
    NSString *title = [wv currentTitle];
    if (!uri || [uri length] == 0) return;

    NSUInteger i;
    for (i = 0; i < [bookmarks count]; i++) {
        if ([[[bookmarks objectAtIndex: i] objectForKey: @"url"] isEqualToString: uri]) {
            [bookmarks removeObjectAtIndex: i];
            [bookmarks writeToFile: [self bookmarksFilePath] atomically: YES];
            [self rebuildBookmarksMenu];
            if (bmTable) [bmTable reloadData];
            [self syncUIWithActiveTab];
            return;
        }
    }

    [bookmarks addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                           (title && [title length] > 0 ? title : uri), @"title",
                           uri, @"url", nil]];
    [bookmarks writeToFile: [self bookmarksFilePath] atomically: YES];
    [self rebuildBookmarksMenu];
    if (bmTable) [bmTable reloadData];
    [self syncUIWithActiveTab];
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    if (!filename || [filename length] == 0) return NO;
    [self addNewTabWithURL: [NSString stringWithFormat: @"file://%@", filename] ephemeral: NO];
    return YES;
}

- (void) windowWillClose: (NSNotification *)notif
{
    id closed = [notif object];
    if (closed == downloadsWin) {
        downloadsWin = nil;
        downloadsTable = nil;
    } else if (closed == bmWin) {
        bmWin = nil;
        bmTable = nil;
    } else if (closed == historyWin) {
        historyWin = nil;
        historyTable = nil;
        historyFilterField = nil;
    } else if (closed == win) {
        NSUInteger ti;
        for (ti = 0; ti < [tabs count]; ti++) {
            [[tabs objectAtIndex: ti] shutdown];
        }
        [tabs removeAllObjects];
        activeTabIndex = -1;
        isHTML5Fullscreen = NO;
        fullscreenTab = nil;
        win = nil;
        webContainer = nil;
        tabBar = nil;
        bmBarView = nil;
        findBar = nil;
    }
}

- (void) applicationWillTerminate: (NSNotification *)notif
{
    (void)notif;
    if (cefPumpTimer) {
        [cefPumpTimer invalidate];
        cefPumpTimer = nil;
    }
    NSUInteger ti;
    for (ti = 0; ti < [tabs count]; ti++) {
        [[tabs objectAtIndex: ti] shutdown];
    }
    [tabs removeAllObjects];
    for (ti = 0; ti < [detachedDownloadTabs count]; ti++) {
        [[detachedDownloadTabs objectAtIndex: ti] shutdown];
    }
    [detachedDownloadTabs removeAllObjects];
    puntaCEFCancelAllDownloads();
    if (!puntaCEFShutdown()) {
        puntaLog(@"PuntaWeb", @"ERROR: CEF shutdown failed (%@)", puntaCEFShutdownDiagnostic());
        _exit(2);
    }
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app
{
    return NO;
}

- (void) actionAbout: (id)sender
{
    [NSApp orderFrontStandardAboutPanel: sender];
}

@end

static void puntaWebUncaughtException(NSException *ex)
{
    NSLog(@"PuntaWeb Uncaught Exception: %@ — %@ (%@)", [ex name], [ex reason], [ex callStackSymbols]);
}

static NSString *puntaWebCEFResourcesDir(void)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *bundleCef = [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent: @"Resources/cef"];
    if ([fm fileExistsAtPath: [bundleCef stringByAppendingPathComponent: @"icudtl.dat"]]) {
        return bundleCef;
    }
    NSString *appCef = @"/Applications/Web.app/Resources/cef";
    if ([fm fileExistsAtPath: [appCef stringByAppendingPathComponent: @"icudtl.dat"]]) {
        return appCef;
    }
    return bundleCef;
}

int main(int argc, const char **argv)
{
    /* CEF subprocess (renderer / GPU / utility / network) MUST run before GNUstep NSApplication! */
    int cefSubRc = puntaCEFBootstrap(argc, (char **)argv);
    if (cefSubRc >= 0) {
        return cefSubRc;
    }

    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaWeb");
    NSSetUncaughtExceptionHandler(puntaWebUncaughtException);

    NSString *cefResDir = puntaWebCEFResourcesDir();
    if (!puntaCEFInitialize(argc, (char **)argv, puntaWebCacheDir(), cefResDir, puntaWebDownloadDir())) {
        puntaLog(@"PuntaWeb", @"FATAL: puntaCEFInitialize failed (cefResDir=%@)", cefResDir);
        RELEASE(pool);
        return 1;
    }

    [NSApplication sharedApplication];

    PuntaWebController *ctrl = [[PuntaWebController alloc] init];
    [NSApp setDelegate: ctrl];
    [NSApp run];

    BOOL cefShutdownOk = puntaCEFShutdown();
    if (!cefShutdownOk) {
        puntaLog(@"PuntaWeb", @"ERROR: CEF shutdown failed (%@)", puntaCEFShutdownDiagnostic());
    }
    RELEASE(ctrl);
    RELEASE(pool);
    return cefShutdownOk ? 0 : 2;
}
