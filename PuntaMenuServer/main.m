#import <AppKit/AppKit.h>

static NSColor *puntaMenuAccentColor(void)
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

#define Punta_HIGHLIGHT_COLOR puntaMenuAccentColor()
#import "PuntaMenuProtocol.h"
#import "../PuntaIcons/PuntaIconLoader.h"
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaSDK.h"
#import "../PuntaKit/PuntaToolbar.h"
#include <unistd.h>
#include <sys/wait.h>
#include <signal.h>
#include <errno.h>
#include <time.h>
#include <shadow.h>
#include <crypt.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/Xatom.h>
#include <X11/cursorfont.h>
#include <X11/keysym.h>

#define BAR_HEIGHT    24.0
#define SYS_WIDTH     34.0
#define CLOCK_WIDTH   68.0
#define ROW_HEIGHT    22.0
#define SEP_HEIGHT     9.0

@class PuntaMenuServerController;

/* ============================================================================
 * Pencere Alt Sınıfları
 * ============================================================================ */
@interface PuntaMenuBarWindow : NSWindow
@end

@implementation PuntaMenuBarWindow
- (BOOL) canBecomeKeyWindow  { return YES; }
- (BOOL) canBecomeMainWindow { return NO; }
@end

@interface PuntaDropdownWindow : NSWindow
@end

@implementation PuntaDropdownWindow
- (BOOL) canBecomeKeyWindow  { return YES; }
- (BOOL) canBecomeMainWindow { return NO; }
@end

/* ============================================================================
 * Özel Açılır Menü Görünümü (Tıkla-Aç, Açık Kalsın, Sıfır Kırpma, Alt Menü)
 * ============================================================================ */
@protocol PuntaDropdownDelegate
- (void) dropdownDidSelectItem: (NSDictionary *)item;
- (void) dropdownDidHoverSubmenu: (NSArray *)subNodes
                        basePath: (NSArray *)basePath
                      atScreenPt: (NSPoint)pt
                       fromLevel: (int)level;
- (void) dropdownRequestCloseAll;
- (void) dropdownRequestCloseSubmenuFromLevel: (int)level;
- (void) dropdownRequestSwitchTopMenu: (int)delta;
@end

@interface PuntaDropdownView : NSView
{
    NSArray    *items;
    NSArray    *basePath;
    int         level;
    NSInteger   hoveredIndex;
    NSInteger   openSubIndex;
    NSInteger   deferredHoverIndex;
    NSPoint     lastMousePt;
    NSTimeInterval subSafeUntil;
    id          delegate;
}
- (id) initWithFrame: (NSRect)frame
               items: (NSArray *)list
            basePath: (NSArray *)path
               level: (int)lvl
            delegate: (id)del;
- (void) selectFirstItem;
@end

@implementation PuntaDropdownView

- (id) initWithFrame: (NSRect)frame
               items: (NSArray *)list
            basePath: (NSArray *)path
               level: (int)lvl
            delegate: (id)del
{
    self = [super initWithFrame: frame];
    if (self) {
        ASSIGN(items, list);
        ASSIGN(basePath, path);
        level = lvl;
        delegate = del;
        hoveredIndex = -1;
        openSubIndex = -1;
        deferredHoverIndex = -1;
        lastMousePt = NSZeroPoint;
        subSafeUntil = 0.0;
    }
    return self;
}

- (void) dealloc
{
    [NSObject cancelPreviousPerformRequestsWithTarget: self];
    RELEASE(items);
    RELEASE(basePath);
    [super dealloc];
}

- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }
- (BOOL) acceptsFirstResponder           { return YES; }

- (CGFloat) _heightForItem: (NSDictionary *)node
{
    return [[node objectForKey: @"separator"] boolValue] ? SEP_HEIGHT : ROW_HEIGHT;
}

- (NSInteger) _indexAtPoint: (NSPoint)pt
{
    CGFloat y = [self bounds].size.height - 4.0;
    NSUInteger i, count = [items count];
    for (i = 0; i < count; i++) {
        CGFloat rh = [self _heightForItem: [items objectAtIndex: i]];
        if (pt.y <= y && pt.y >= y - rh) {
            return (NSInteger)i;
        }
        y -= rh;
    }
    return -1;
}

- (CGFloat) _topYForIndex: (NSUInteger)idx
{
    CGFloat y = [self bounds].size.height - 4.0;
    NSUInteger i;
    for (i = 0; i < idx && i < [items count]; i++) {
        y -= [self _heightForItem: [items objectAtIndex: i]];
    }
    return y;
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];

    /* 3D Platinum zemin + parlak üst/sol kenar + ince gölge çerçeve */
    [[NSColor colorWithCalibratedRed: 0.96 green: 0.96 blue: 0.98 alpha: 1.0] set];
    NSRectFill(b);
    [[NSColor whiteColor] set];
    NSRectFill(NSMakeRect(1.0, b.size.height - 2.0, b.size.width - 2.0, 1.0));
    NSRectFill(NSMakeRect(1.0, 1.0, 1.0, b.size.height - 2.0));
    [[NSColor colorWithCalibratedRed: 0.72 green: 0.74 blue: 0.78 alpha: 1.0] set];
    NSRectFill(NSMakeRect(1.0, 1.0, b.size.width - 2.0, 1.0));
    [[NSColor colorWithCalibratedRed: 0.36 green: 0.38 blue: 0.44 alpha: 1.0] set];
    NSFrameRect(b);

    NSFont *font = [NSFont systemFontOfSize: 12.0];
    NSDictionary *normalAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        font, NSFontAttributeName,
        [NSColor colorWithCalibratedRed: 0.10 green: 0.10 blue: 0.14 alpha: 1.0],
            NSForegroundColorAttributeName,
        nil];
    NSDictionary *hiAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        font, NSFontAttributeName,
        [NSColor whiteColor], NSForegroundColorAttributeName,
        nil];
    NSDictionary *dimAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        font, NSFontAttributeName,
        [NSColor colorWithCalibratedRed: 0.55 green: 0.55 blue: 0.60 alpha: 1.0],
            NSForegroundColorAttributeName,
        nil];

    CGFloat y = b.size.height - 4.0;
    NSUInteger i, count = [items count];

    for (i = 0; i < count; i++) {
        NSDictionary *node = [items objectAtIndex: i];
        BOOL isSep = [[node objectForKey: @"separator"] boolValue];
        CGFloat rh = isSep ? SEP_HEIGHT : ROW_HEIGHT;
        NSRect rowRect = NSMakeRect(1.0, y - rh, b.size.width - 2.0, rh);

        if (isSep) {
            [[NSColor colorWithCalibratedRed: 0.80 green: 0.80 blue: 0.85 alpha: 1.0] set];
            NSRectFill(NSMakeRect(8.0, y - (rh / 2.0), b.size.width - 16.0, 1.0));
            y -= rh;
            continue;
        }

        BOOL enabled = YES;
        NSNumber *enObj = [node objectForKey: @"enabled"];
        if (enObj != nil) enabled = [enObj boolValue];

        BOOL hi = ((NSInteger)i == hoveredIndex) && enabled;
        if (hi) {
            [puntaMenuAccentColor() set];
            NSRectFill(rowRect);
        }

        NSDictionary *attrs = !enabled ? dimAttrs : (hi ? hiAttrs : normalAttrs);
        NSString *rawTitle = [node objectForKey: @"title"];
        NSString *title = rawTitle ? PUNTAL(rawTitle, rawTitle) : @"";

        NSSize tsz = [title sizeWithAttributes: attrs];
        CGFloat ty = rowRect.origin.y + (rh - tsz.height) / 2.0 + 0.5;
        [title drawAtPoint: NSMakePoint(12.0, ty) withAttributes: attrs];

        /* Sağ tarafta alt menü oku veya klavye kısayolu */
        NSArray *sub = [node objectForKey: @"submenu"];
        NSString *key = [node objectForKey: @"key"];
        NSString *sc  = [node objectForKey: @"shortcut"];
        if (sub && [sub count] > 0) {
            NSColor *ac = [attrs objectForKey: NSForegroundColorAttributeName];
            if (!ac) ac = [NSColor blackColor];
            [ac setFill];
            CGFloat ax = b.size.width - 14.0;
            CGFloat ay = rowRect.origin.y + rh * 0.5;
            NSBezierPath *tri = [NSBezierPath bezierPath];
            [tri moveToPoint: NSMakePoint(ax, ay + 4.0)];
            [tri lineToPoint: NSMakePoint(ax + 5.0, ay)];
            [tri lineToPoint: NSMakePoint(ax, ay - 4.0)];
            [tri closePath];
            [tri fill];
        } else if (sc && [sc length] > 0) {
            NSDictionary *kAttrs = hi ? hiAttrs : dimAttrs;
            NSSize ksz = [sc sizeWithAttributes: kAttrs];
            [sc drawAtPoint: NSMakePoint(b.size.width - ksz.width - 12.0, ty) withAttributes: kAttrs];
        } else if (key && [key length] > 0) {
            NSString *kstr = [key isEqualToString: @" "]
                ? @"Space"
                : [NSString stringWithFormat: @"Ctrl+%@", [key uppercaseString]];
            NSDictionary *kAttrs = hi ? hiAttrs : dimAttrs;
            NSSize ksz = [kstr sizeWithAttributes: kAttrs];
            [kstr drawAtPoint: NSMakePoint(b.size.width - ksz.width - 12.0, ty) withAttributes: kAttrs];
        }

        y -= rh;
    }
}

- (void) _applyHoverIndex: (NSInteger)idx
{
    deferredHoverIndex = -1;
    if (idx == hoveredIndex) return;
    hoveredIndex = idx;
    [self setNeedsDisplay: YES];

    if (idx >= 0 && idx < (NSInteger)[items count]) {
        NSDictionary *node = [items objectAtIndex: (NSUInteger)idx];
        NSArray *sub = [node objectForKey: @"submenu"];
        if (sub && [sub count] > 0) {
            openSubIndex = idx;
            subSafeUntil = [NSDate timeIntervalSinceReferenceDate] + 0.22;
            NSArray *nextPath = [basePath arrayByAddingObject: [NSNumber numberWithInteger: idx]];
            NSRect wf = [[self window] frame];
            CGFloat topLocal = [self _topYForIndex: (NSUInteger)idx];
            NSPoint screenPt = NSMakePoint(wf.origin.x + wf.size.width - 2.0,
                                           wf.origin.y + topLocal + 4.0);
            [delegate dropdownDidHoverSubmenu: sub
                                     basePath: nextPath
                                   atScreenPt: screenPt
                                    fromLevel: level];
        } else {
            openSubIndex = -1;
            subSafeUntil = 0.0;
            [delegate dropdownDidHoverSubmenu: nil
                                     basePath: nil
                                   atScreenPt: NSZeroPoint
                                    fromLevel: level];
        }
    }
}

- (void) _commitDeferredHover
{
    if (deferredHoverIndex >= 0) {
        NSInteger targetIdx = deferredHoverIndex;
        deferredHoverIndex = -1;
        [self _applyHoverIndex: targetIdx];
    }
}

- (void) mouseMoved: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = [self _indexAtPoint: pt];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];

    /* Safe Triangle: alt menü açıkken imleç sağdaki alt menüye doğru çapraz geçiyorsa hemen kapatma */
    if (openSubIndex >= 0 && idx != openSubIndex &&
        (pt.x > lastMousePt.x + 1.5 || now < subSafeUntil)) {
        if (pt.x > lastMousePt.x + 1.5) {
            subSafeUntil = now + 0.22;
        }
        lastMousePt = pt;
        deferredHoverIndex = idx;
        [NSObject cancelPreviousPerformRequestsWithTarget: self
                                                 selector: @selector(_commitDeferredHover)
                                                   object: nil];
        [self performSelector: @selector(_commitDeferredHover)
                   withObject: nil
                   afterDelay: 0.22];
        return;
    }
    lastMousePt = pt;
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_commitDeferredHover)
                                               object: nil];
    [self _applyHoverIndex: idx];
}

- (BOOL) _isSelectableIndex: (NSInteger)idx
{
    if (idx < 0 || idx >= (NSInteger)[items count]) return NO;
    NSDictionary *node = [items objectAtIndex: (NSUInteger)idx];
    if ([[node objectForKey: @"separator"] boolValue]) return NO;
    NSNumber *enObj = [node objectForKey: @"enabled"];
    if (enObj != nil && ![enObj boolValue]) return NO;
    return YES;
}

- (void) selectFirstItem
{
    NSInteger i, cnt = (NSInteger)[items count];
    for (i = 0; i < cnt; i++) {
        if ([self _isSelectableIndex: i]) {
            hoveredIndex = i;
            [self setNeedsDisplay: YES];
            return;
        }
    }
}

- (void) _moveSelectionBy: (NSInteger)step
{
    NSInteger cnt = (NSInteger)[items count];
    if (cnt <= 0) return;
    NSInteger cur = hoveredIndex;
    if (cur < 0 || cur >= cnt) {
        cur = (step > 0) ? -1 : cnt;
    }
    NSInteger tried;
    for (tried = 0; tried < cnt; tried++) {
        cur = (cur + step + cnt) % cnt;
        if ([self _isSelectableIndex: cur]) {
            hoveredIndex = cur;
            [self setNeedsDisplay: YES];
            [delegate dropdownDidHoverSubmenu: nil
                                     basePath: nil
                                   atScreenPt: NSZeroPoint
                                    fromLevel: level];
            return;
        }
    }
}

- (BOOL) _openSubmenuAtIndex: (NSInteger)idx
{
    if (idx < 0 || idx >= (NSInteger)[items count]) return NO;
    NSDictionary *node = [items objectAtIndex: (NSUInteger)idx];
    NSArray *sub = [node objectForKey: @"submenu"];
    if (!sub || [sub count] == 0) return NO;
    NSArray *nextPath = [basePath arrayByAddingObject: [NSNumber numberWithInteger: idx]];
    NSRect wf = [[self window] frame];
    CGFloat topLocal = [self _topYForIndex: (NSUInteger)idx];
    NSPoint screenPt = NSMakePoint(wf.origin.x + wf.size.width - 2.0,
                                   wf.origin.y + topLocal + 4.0);
    [delegate dropdownDidHoverSubmenu: sub
                             basePath: nextPath
                           atScreenPt: screenPt
                            fromLevel: level];
    return YES;
}

- (void) _activateIndex: (NSInteger)idx
{
    if (![self _isSelectableIndex: idx]) return;
    NSDictionary *node = [items objectAtIndex: (NSUInteger)idx];
    NSArray *sub = [node objectForKey: @"submenu"];
    if (sub && [sub count] > 0) {
        [self _openSubmenuAtIndex: idx];
        return;
    }
    NSMutableDictionary *execInfo = [NSMutableDictionary dictionaryWithDictionary: node];
    if (basePath) {
        [execInfo setObject: [basePath arrayByAddingObject: [NSNumber numberWithInteger: idx]]
                     forKey: @"indexPath"];
    }
    [delegate dropdownDidSelectItem: execInfo];
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = [self _indexAtPoint: pt];
    if (idx < 0 || idx >= (NSInteger)[items count]) return;
    NSDictionary *node = [items objectAtIndex: (NSUInteger)idx];
    NSArray *sub = [node objectForKey: @"submenu"];
    if (sub && [sub count] > 0) return;
    [self _activateIndex: idx];
}

- (void) keyDown: (NSEvent *)ev
{
    NSString *ch = [ev charactersIgnoringModifiers];
    if (!ch || [ch length] == 0) ch = [ev characters];
    if (!ch || [ch length] == 0) return;
    unichar c = [ch characterAtIndex: 0];

    if (c == 0x1b) {
        [delegate dropdownRequestCloseAll];
    } else if (c == NSDownArrowFunctionKey) {
        [self _moveSelectionBy: 1];
    } else if (c == NSUpArrowFunctionKey) {
        [self _moveSelectionBy: -1];
    } else if (c == NSHomeFunctionKey) {
        hoveredIndex = -1;
        [self _moveSelectionBy: 1];
    } else if (c == NSEndFunctionKey) {
        hoveredIndex = (NSInteger)[items count];
        [self _moveSelectionBy: -1];
    } else if (c == NSRightArrowFunctionKey) {
        if (![self _openSubmenuAtIndex: hoveredIndex] && level == 0) {
            [delegate dropdownRequestSwitchTopMenu: 1];
        }
    } else if (c == NSLeftArrowFunctionKey) {
        if (level > 0) {
            [delegate dropdownRequestCloseSubmenuFromLevel: level];
        } else {
            [delegate dropdownRequestSwitchTopMenu: -1];
        }
    } else if (c == '\r' || c == '\n' || c == ' ') {
        if (hoveredIndex >= 0) {
            [self _activateIndex: hoveredIndex];
        }
    }
}

@end

/* ============================================================================
 * Tek Parça Üst Bar Görünümü (Sol ✦ + Aktif Uygulama Menüleri + Sağ Saat)
 * ============================================================================ */
@protocol PuntaMenuBarViewDelegate
- (void) menuBarDidClickIndex: (NSInteger)idx atX: (CGFloat)x;
- (void) menuBarDidHoverIndex: (NSInteger)idx atX: (CGFloat)x;
- (void) menuBarDidClickClockAtX: (CGFloat)x;
- (void) menuBarDidClickVolumeAtX: (CGFloat)x;
- (void) menuBarDidClickNetworkAtX: (CGFloat)x;
- (void) menuBarDidClickKeyboardAtX: (CGFloat)x;
- (void) menuBarDidClickBatteryAtX: (CGFloat)x;
- (void) menuBarDidClickStatusItem: (NSString *)itemId atX: (CGFloat)x;
- (void) menuBarDidClickBarSettingsAtX: (CGFloat)x;
@end

static int puntaReadBatteryPct(BOOL *hasBat, BOOL *charging)
{
    if (hasBat) *hasBat = NO;
    if (charging) *charging = NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *list = [fm directoryContentsAtPath: @"/sys/class/power_supply"];
    NSUInteger i;
    for (i = 0; i < [list count]; i++) {
        NSString *name = [list objectAtIndex: i];
        if ([name hasPrefix: @"BAT"]) {
            NSString *base = [@"/sys/class/power_supply" stringByAppendingPathComponent: name];
            NSString *cap = [NSString stringWithContentsOfFile: [base stringByAppendingPathComponent: @"capacity"]
                                                      encoding: NSUTF8StringEncoding error: nil];
            if (cap) {
                if (hasBat) *hasBat = YES;
                NSString *st = [NSString stringWithContentsOfFile: [base stringByAppendingPathComponent: @"status"]
                                                         encoding: NSUTF8StringEncoding error: nil];
                if (charging && st) {
                    NSString *trimmedSt = [st stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    if ([trimmedSt caseInsensitiveCompare: @"Charging"] == NSOrderedSame) {
                        *charging = YES;
                    }
                }
                return [cap intValue];
            }
        }
    }
    return 100;
}

static NSString *puntaDisplayAppName(NSString *raw)
{
    return puntaFriendlyAppName(raw);
}

static int puntaGetBacklightPct(BOOL *hasBL)
{
    if (hasBL) *hasBL = NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *list = [fm directoryContentsAtPath: @"/sys/class/backlight"];
    if ([list count] > 0) {
        NSString *base = [@"/sys/class/backlight" stringByAppendingPathComponent: [list objectAtIndex: 0]];
        NSString *cur = [NSString stringWithContentsOfFile: [base stringByAppendingPathComponent: @"brightness"] encoding: NSUTF8StringEncoding error: nil];
        NSString *mx  = [NSString stringWithContentsOfFile: [base stringByAppendingPathComponent: @"max_brightness"] encoding: NSUTF8StringEncoding error: nil];
        int c = [cur intValue], m = [mx intValue];
        if (m > 0) {
            if (hasBL) *hasBL = YES;
            return (c * 100) / m;
        }
    }
    NSInteger saved = [[NSUserDefaults standardUserDefaults] integerForKey: @"PuntaScreenBrightness"];
    if (saved >= 20 && saved <= 100) return (int)saved;
    return 100;
}

static void puntaSetBacklightPct(int pct)
{
    if (pct < 20) pct = 20;
    if (pct > 100) pct = 100;
    [[NSUserDefaults standardUserDefaults] setInteger: pct forKey: @"PuntaScreenBrightness"];
    [[NSUserDefaults standardUserDefaults] synchronize];

    NSArray *list = [[NSFileManager defaultManager] directoryContentsAtPath: @"/sys/class/backlight"];
    if ([list count] > 0) {
        NSString *cmd = [NSString stringWithFormat:
            @"for d in /sys/class/backlight/*; do "
             "[ -f \"$d/max_brightness\" ] || continue; "
             "M=$(cat \"$d/max_brightness\"); V=$((M * %d / 100)); "
             "echo \"$V\" > \"$d/brightness\" 2>/dev/null || "
             "printf '%%s\\n' \"$V\" | SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A tee \"$d/brightness\" >/dev/null 2>&1; "
             "break; done", pct];
        system([cmd UTF8String]);
    } else {
        double br = (double)pct / 100.0;
        NSString *cmd = [NSString stringWithFormat:
            @"for out in $(xrandr --query 2>/dev/null | awk '/ connected/{print $1}'); do "
             "xrandr --output \"$out\" --brightness %.2f 2>/dev/null; done", br];
        system([cmd UTF8String]);
    }
}

@interface PuntaMenuBarView : NSView
{
    NSArray   *topTitles;
    NSArray   *topRects;
    NSInteger  openIndex;
    NSString  *timeStr;
    CGFloat    clockRectX;
    BOOL       clockHighlighted;
    BOOL       isMuted;
    NSArray   *statusItems;
    id         delegate;
}
- (void) setDelegate: (id)del;
- (void) setTopTitles: (NSArray *)titles;
- (void) setStatusItems: (NSArray *)items;
- (void) setOpenIndex: (NSInteger)idx;
- (void) setClockHighlighted: (BOOL)flag;
- (void) setMuted: (BOOL)flag;
- (BOOL) isMuted;
- (void) updateClock;
- (NSInteger) topMenuCount;
- (CGFloat) originXForTopIndex: (NSInteger)idx;
@end

@implementation PuntaMenuBarView

- (id) initWithFrame: (NSRect)frame
{
    self = [super initWithFrame: frame];
    if (self) {
        openIndex = -1;
        [self updateClock];
    }
    return self;
}

- (void) dealloc
{
    RELEASE(topTitles);
    RELEASE(statusItems);
    RELEASE(topRects);
    RELEASE(timeStr);
    [super dealloc];
}

- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }
- (void) setDelegate: (id)del            { delegate = del; }

- (void) setOpenIndex: (NSInteger)idx
{
    openIndex = idx;
    [self setNeedsDisplay: YES];
}

- (NSInteger) topMenuCount
{
    return (NSInteger)[topRects count];
}

- (CGFloat) originXForTopIndex: (NSInteger)idx
{
    if (topRects && idx >= 0 && idx < (NSInteger)[topRects count]) {
        return [[topRects objectAtIndex: (NSUInteger)idx] rectValue].origin.x;
    }
    return 0.0;
}

- (void) setTopTitles: (NSArray *)titles
{
    ASSIGN(topTitles, titles);

    NSMutableArray *rects = [NSMutableArray array];
    /* 0. öğe: Sol Sistem Menüsü (✦) */
    [rects addObject: [NSValue valueWithRect: NSMakeRect(0.0, 1.0, SYS_WIDTH, BAR_HEIGHT - 1.0)]];

    CGFloat curX = SYS_WIDTH + 2.0;
    CGFloat maxX = [self bounds].size.width - CLOCK_WIDTH - 8.0;
    NSUInteger i, count = [titles count];

    for (i = 0; i < count; i++) {
        NSString *rawT = [titles objectAtIndex: i];
        NSString *t = (i == 0) ? puntaDisplayAppName(rawT) : PUNTAL(rawT, rawT);
        NSFont *f = (i == 0)
            ? [NSFont boldSystemFontOfSize: 12.0]
            : [NSFont systemFontOfSize: 12.0];
        NSDictionary *attrs = [NSDictionary dictionaryWithObject: f forKey: NSFontAttributeName];
        NSSize sz = [t sizeWithAttributes: attrs];
        CGFloat w = (CGFloat)((int)sz.width + 20);
        if (curX + w > maxX) break;
        [rects addObject: [NSValue valueWithRect: NSMakeRect(curX, 1.0, w, BAR_HEIGHT - 1.0)]];
        curX += w;
    }

    ASSIGN(topRects, rects);
    [self setNeedsDisplay: YES];
}

- (void) setClockHighlighted: (BOOL)flag
{
    clockHighlighted = flag;
    [self setNeedsDisplay: YES];
}

- (void) updateClock
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL showSec  = [ud boolForKey: @"ShowSeconds"];
    BOOL showDate = [ud boolForKey: @"ShowDate"];
    BOOL use12h   = [ud boolForKey: @"Use12Hour"];

    NSMutableString *fmt = [NSMutableString string];
    if (showDate) [fmt appendString: @"%d %b  "];
    if (use12h) {
        [fmt appendString: showSec ? @"%I:%M:%S %p" : @"%I:%M %p"];
    } else {
        [fmt appendString: showSec ? @"%H:%M:%S" : @"%H:%M"];
    }

    NSCalendarDate *cal = [[NSDate date] dateWithCalendarFormat: fmt timeZone: nil];
    NSString *newTime = [cal description];
    NSString *kb = [ud stringForKey: @"PuntaKeyboardLayout"];
    NSString *kbLbl = (kb && [kb length] > 0) ? [[kb uppercaseString] substringToIndex: MIN(2, [kb length])] : @"TR";
    BOOL hasBat = NO, charging = NO;
    int batPct = puntaReadBatteryPct(&hasBat, &charging);
    static NSString *lastKbLbl = nil;
    static int lastBatSig = -999;
    int batSig = hasBat ? (batPct * 2 + (charging ? 1 : 0)) : -1;
    BOOL changed = (!timeStr || ![newTime isEqualToString: timeStr] ||
                    !lastKbLbl || ![kbLbl isEqualToString: lastKbLbl] ||
                    batSig != lastBatSig);
    if (changed) {
        ASSIGN(timeStr, newTime);
        ASSIGN(lastKbLbl, kbLbl);
        lastBatSig = batSig;
        [self setNeedsDisplay: YES];
    }
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];

    /* 1. Modernize System 7 Üst Bar Gradyanı */
    NSColor *topColor = [NSColor colorWithCalibratedRed: 0.97 green: 0.97 blue: 0.99 alpha: 1.0];
    NSColor *botColor = [NSColor colorWithCalibratedRed: 0.85 green: 0.85 blue: 0.89 alpha: 1.0];
    NSGradient *grad = [[[NSGradient alloc] initWithStartingColor: botColor
                                                      endingColor: topColor] autorelease];
    [grad drawInRect: b angle: 90.0];

    /* Alt ince ayırıcı çizgi */
    [[NSColor colorWithCalibratedRed: 0.48 green: 0.48 blue: 0.54 alpha: 1.0] set];
    NSRectFill(NSMakeRect(0.0, 0.0, b.size.width, 1.0));

    /* 2. Sol Punta Sistem Menüsü Logosu */
    BOOL sysHi = (openIndex == 0);
    if (sysHi) {
        [puntaMenuAccentColor() set];
        NSRectFill(NSMakeRect(0.0, 1.0, SYS_WIDTH, BAR_HEIGHT - 1.0));
    }
    {
        NSImage *puntaLogo = puntaLoadNamedIcon(@"punta-menu", YES);
        if (!puntaLogo) puntaLogo = puntaLoadIconForSize(@"punta_emblem", 48.0);
        if (puntaLogo) {
            CGFloat lsz = 16.0;
            [puntaLogo drawInRect: NSMakeRect((SYS_WIDTH - lsz) / 2.0, (b.size.height - lsz) / 2.0, lsz, lsz)
                         fromRect: NSZeroRect
                        operation: NSCompositeSourceOver
                         fraction: 1.0];
        } else {
            CGFloat cx = SYS_WIDTH / 2.0;
            CGFloat cy = (b.size.height / 2.0) + 0.5;
            NSBezierPath *tri = [NSBezierPath bezierPath];
            [tri moveToPoint: NSMakePoint(cx, cy + 6.5)];
            [tri lineToPoint: NSMakePoint(cx + 6.5, cy - 5.5)];
            [tri lineToPoint: NSMakePoint(cx - 6.5, cy - 5.5)];
            [tri closePath];
            if (sysHi) [[NSColor whiteColor] set];
            else       [[NSColor colorWithCalibratedRed: 0.11 green: 0.16 blue: 0.27 alpha: 1.0] set];
            [tri fill];
        }
    }

    /* 3. Uygulama Menü Başlıkları */
    NSUInteger i, count = [topRects count];
    for (i = 1; i < count && (i - 1) < [topTitles count]; i++) {
        NSRect r = [[topRects objectAtIndex: i] rectValue];
        NSString *rawT = [topTitles objectAtIndex: i - 1];
        NSString *t = (i == 1) ? puntaDisplayAppName(rawT) : PUNTAL(rawT, rawT);
        BOOL hi = ((NSInteger)i == openIndex);

        if (hi) {
            [puntaMenuAccentColor() set];
            NSRectFill(r);
        }

        NSFont *f = (i == 1)
            ? [NSFont boldSystemFontOfSize: 12.0]
            : [NSFont systemFontOfSize: 12.0];
        NSColor *fg = hi
            ? [NSColor whiteColor]
            : [NSColor colorWithCalibratedRed: 0.10 green: 0.10 blue: 0.14 alpha: 1.0];
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            f, NSFontAttributeName, fg, NSForegroundColorAttributeName, nil];

        NSSize sz = [t sizeWithAttributes: attrs];
        [t drawAtPoint: NSMakePoint(r.origin.x + (r.size.width - sz.width) / 2.0,
                                    r.origin.y + (r.size.height - sz.height) / 2.0 + 0.5)
        withAttributes: attrs];
    }

    /* 4. Sağ Canlı Dijital Saat (Sağ/Sol tıklanabilir) */
    if (timeStr) {
        NSColor *clkFg = clockHighlighted
            ? [NSColor whiteColor]
            : [NSColor colorWithCalibratedRed: 0.10 green: 0.10 blue: 0.14 alpha: 1.0];
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 12.0], NSFontAttributeName,
            clkFg, NSForegroundColorAttributeName,
            nil];
        NSSize sz = [timeStr sizeWithAttributes: attrs];
        CGFloat clkW = sz.width + 20.0;
        clockRectX = b.size.width - clkW;

        if (clockHighlighted) {
            [puntaMenuAccentColor() set];
            NSRectFill(NSMakeRect(clockRectX, 1.0, clkW, BAR_HEIGHT - 1.0));
        }

        [timeStr drawAtPoint: NSMakePoint(b.size.width - sz.width - 10.0,
                                          (b.size.height - sz.height) / 2.0 + 0.5)
              withAttributes: attrs];

        NSColor *trayInk = puntaColorTextPrimary();

        /* Ses / Menu Extra ikonu (Saatin hemen solunda — unified Lucide) */
        CGFloat vx = clockRectX - 24.0;
        CGFloat vy = (b.size.height - 16.0) / 2.0;
        NSColor *volInk = isMuted
            ? [NSColor colorWithCalibratedRed: 0.78 green: 0.20 blue: 0.20 alpha: 1.0]
            : trayInk;
        if (!puntaDrawLucideGlyphCentered(isMuted ? @"volume-x" : @"volume-2",
                                          NSMakeRect(vx, vy, 16.0, 16.0), 14.5, volInk)) {
            NSImage *volSym = puntaLoadNamedIcon((isMuted ? @"volume-x" : @"volume-2"), YES);
            if (volSym) {
                [volSym drawInRect: NSMakeRect(vx, vy, 16.0, 16.0)
                          fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
            }
        }

        /* Ağ / Network Menu Extra ikonu (Ses ikonunun solunda — unified Lucide) */
        CGFloat nx = clockRectX - 48.0;
        CGFloat ny = (b.size.height - 16.0) / 2.0;
        if (!puntaDrawLucideGlyphCentered(@"wifi", NSMakeRect(nx, ny, 16.0, 16.0), 14.5, trayInk)) {
            NSImage *wifiSym = puntaLoadNamedIcon(@"wifi", YES);
            if (wifiSym) {
                [wifiSym drawInRect: NSMakeRect(nx, ny, 16.0, 16.0)
                           fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
            }
        }

        /* Klavye Düzeni Rozeti (TR / US — Flat-Platinum yuvarlatılmış rozet) */
        CGFloat kx = clockRectX - 78.0;
        NSString *kb = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaKeyboardLayout"];
        NSString *kbLbl = (kb && [kb length] > 0) ? [[kb uppercaseString] substringToIndex: MIN(2, [kb length])] : @"TR";
        NSRect kbR = NSMakeRect(kx, 4.0, 24.0, BAR_HEIGHT - 8.0);
        NSBezierPath *kbPath = _puntaRoundRect(NSInsetRect(kbR, 0.5, 0.5), 3.5);
        [puntaColorBorder() setStroke];
        [kbPath setLineWidth: 1.0];
        [kbPath stroke];
        NSDictionary *kbAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 9.5], NSFontAttributeName,
            trayInk, NSForegroundColorAttributeName, nil];
        NSSize ksz = [kbLbl sizeWithAttributes: kbAttrs];
        [kbLbl drawAtPoint: NSMakePoint(round(kx + (24.0 - ksz.width) / 2.0),
                                        round(4.0 + (kbR.size.height - ksz.height) / 2.0))
            withAttributes: kbAttrs];

        /* Güç / Pil Rozeti (Klavye rozetinin solunda — unified Lucide) */
        BOOL hasBat = NO, charging = NO;
        int batPct = puntaReadBatteryPct(&hasBat, &charging);
        if (hasBat) {
            CGFloat bx = clockRectX - 122.0;
            NSString *batIcon = charging ? @"battery-charging"
                              : (batPct >= 80 ? @"battery-full"
                              : (batPct >= 40 ? @"battery-medium"
                              : (batPct >= 15 ? @"battery-low" : @"battery")));
            NSColor *batColor = charging ? [NSColor colorWithCalibratedRed: 0.16 green: 0.62 blue: 0.26 alpha: 1.0]
                              : (batPct <= 20 ? [NSColor colorWithCalibratedRed: 0.80 green: 0.18 blue: 0.18 alpha: 1.0]
                              : trayInk);
            if (!puntaDrawLucideGlyphCentered(batIcon, NSMakeRect(bx, (b.size.height - 16.0) / 2.0, 18.0, 16.0), 15.0, batColor)) {
                CGFloat by = (b.size.height - 10.0) / 2.0;
                [trayInk set];
                NSFrameRect(NSMakeRect(bx, by, 18.0, 10.0));
                NSRectFill(NSMakeRect(bx + 18.0, by + 3.0, 2.0, 4.0));
                CGFloat fw = (14.0 * batPct) / 100.0;
                [batColor set];
                if (fw > 0) NSRectFill(NSMakeRect(bx + 2.0, by + 2.0, fw, 6.0));
            }
            NSString *bStr = [NSString stringWithFormat: @"%d%%", batPct];
            NSSize bsz = [bStr sizeWithAttributes: kbAttrs];
            [bStr drawAtPoint: NSMakePoint(bx + 20.0, round((b.size.height - bsz.height) / 2.0))
               withAttributes: kbAttrs];
        } else {
            /* AC Güç İkonu (Lucide plug — diğer tepsi ikonlarıyla aynı çizgi kalınlığı ve renkte) */
            CGFloat px = clockRectX - 104.0;
            CGFloat py = (b.size.height - 16.0) / 2.0;
            if (!puntaDrawLucideGlyphCentered(@"plug", NSMakeRect(px, py, 16.0, 16.0), 14.5, trayInk)) {
                NSImage *pwrSym = puntaLoadNamedIcon(@"pref_power", YES);
                if (pwrSym) {
                    [pwrSym drawInRect: NSMakeRect(px, py, 16.0, 16.0)
                              fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
                }
            }
        }

        /* Kayıtlı Punta Uygulama Durum Simgeleri (Status Items — Güç ikonunun solunda) */
        if (statusItems && [statusItems count] > 0) {
            CGFloat sx = clockRectX - 134.0;
            NSUInteger si;
            for (si = 0; si < [statusItems count]; si++) {
                NSDictionary *st = [statusItems objectAtIndex: si];
                NSImage *img = [st objectForKey: @"image"];
                NSString *stTitle = [st objectForKey: @"title"];
                if (img) {
                    [img drawInRect: NSMakeRect(sx + 3.0, (b.size.height - 16.0) / 2.0, 16.0, 16.0)
                           fromRect: NSZeroRect
                          operation: NSCompositeSourceOver
                           fraction: 1.0];
                } else if (stTitle && [stTitle length] > 0) {
                    NSString *shortT = ([stTitle length] > 2) ? [stTitle substringToIndex: 2] : stTitle;
                    NSRect stR = NSMakeRect(sx, 4.0, 22.0, BAR_HEIGHT - 8.0);
                    [[NSColor colorWithCalibratedRed: 0.78 green: 0.79 blue: 0.84 alpha: 1.0] set];
                    NSFrameRect(stR);
                    NSSize ssz = [shortT sizeWithAttributes: kbAttrs];
                    [shortT drawAtPoint: NSMakePoint(sx + (22.0 - ssz.width) / 2.0, 4.0 + (stR.size.height - ssz.height) / 2.0)
                         withAttributes: kbAttrs];
                }
                sx -= 26.0;
                if (sx < 220.0) break;
            }
        }
    }
}

- (NSInteger) _indexAtPoint: (NSPoint)pt outX: (CGFloat *)outX
{
    NSUInteger i, count = [topRects count];
    for (i = 0; i < count; i++) {
        NSRect r = [[topRects objectAtIndex: i] rectValue];
        if (pt.x >= r.origin.x && pt.x <= r.origin.x + r.size.width) {
            if (outX) *outX = r.origin.x;
            return (NSInteger)i;
        }
    }
    return -1;
}

- (void) setStatusItems: (NSArray *)items
{
    ASSIGN(statusItems, items);
    [self setNeedsDisplay: YES];
}

- (void) setMuted: (BOOL)flag { isMuted = flag; [self setNeedsDisplay: YES]; }
- (BOOL) isMuted { return isMuted; }

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    if (clockRectX > 0 && pt.x >= clockRectX) {
        if (delegate) [delegate menuBarDidClickClockAtX: clockRectX];
        return;
    }
    if (clockRectX > 30 && pt.x >= clockRectX - 28.0 && pt.x < clockRectX) {
        if (delegate) [delegate menuBarDidClickVolumeAtX: clockRectX - 110.0];
        return;
    }
    if (clockRectX > 56 && pt.x >= clockRectX - 54.0 && pt.x < clockRectX - 28.0) {
        if (delegate) [delegate menuBarDidClickNetworkAtX: clockRectX - 160.0];
        return;
    }
    if (clockRectX > 82 && pt.x >= clockRectX - 82.0 && pt.x < clockRectX - 54.0) {
        if (delegate) [delegate menuBarDidClickKeyboardAtX: clockRectX - 82.0];
        return;
    }
    if (clockRectX > 126 && pt.x >= clockRectX - 126.0 && pt.x < clockRectX - 82.0) {
        if (delegate) {
            [delegate menuBarDidClickBatteryAtX: clockRectX - 126.0];
            return;
        }
    }
    if (statusItems && [statusItems count] > 0) {
        CGFloat sx = clockRectX - 134.0;
        NSUInteger si;
        for (si = 0; si < [statusItems count]; si++) {
            if (pt.x >= sx && pt.x <= sx + 24.0) {
                NSString *itemId = [[statusItems objectAtIndex: si] objectForKey: @"itemId"];
                if (delegate && itemId) {
                    [delegate menuBarDidClickStatusItem: itemId atX: sx];
                    return;
                }
            }
            sx -= 26.0;
            if (sx < 220.0) break;
        }
    }
    CGFloat rx = 0.0;
    NSInteger idx = [self _indexAtPoint: pt outX: &rx];
    if (delegate) {
        [delegate menuBarDidClickIndex: idx atX: rx];
    }
}

- (void) rightMouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    if (clockRectX > 0 && pt.x >= clockRectX) {
        if (delegate) [delegate menuBarDidClickClockAtX: clockRectX];
        return;
    }
    /* Üst barın herhangi bir boş yerine sağ tıklayınca Bar Ayarları menüsünü aç */
    if (delegate) {
        [delegate menuBarDidClickBarSettingsAtX: pt.x];
    }
}

- (void) mouseMoved: (NSEvent *)ev
{
    if (openIndex < 0) return;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    CGFloat rx = 0.0;
    NSInteger idx = [self _indexAtPoint: pt outX: &rx];
    if (idx >= 0 && idx != openIndex && delegate) {
        [delegate menuBarDidHoverIndex: idx atX: rx];
    }
}

@end

/* ============================================================================
 * Ana Global Menü Sunucusu Denetleyicisi
 * ============================================================================ */
@interface PuntaRegionSelectView : NSView
{
    NSBitmapImageRep *snapRep;
    NSImage          *snapImg;
    NSPoint           startPt;
    NSPoint           curPt;
    BOOL              dragging;
    id                owner;
    SEL               doneSel;
}
- (id) initWithFrame: (NSRect)f rep: (NSBitmapImageRep *)rep owner: (id)o action: (SEL)s;
@end

@implementation PuntaRegionSelectView

- (id) initWithFrame: (NSRect)f rep: (NSBitmapImageRep *)rep owner: (id)o action: (SEL)s
{
    self = [super initWithFrame: f];
    if (self) {
        snapRep = [rep retain];
        snapImg = [[NSImage alloc] initWithSize: f.size];
        [snapImg addRepresentation: snapRep];
        owner = o;
        doneSel = s;
    }
    return self;
}

- (void) dealloc
{
    RELEASE(snapImg);
    RELEASE(snapRep);
    [super dealloc];
}

- (BOOL) isFlipped { return NO; }
- (BOOL) acceptsFirstResponder { return YES; }

- (NSRect) currentSelRect
{
    CGFloat x = startPt.x < curPt.x ? startPt.x : curPt.x;
    CGFloat y = startPt.y < curPt.y ? startPt.y : curPt.y;
    CGFloat w = fabs(curPt.x - startPt.x);
    CGFloat h = fabs(curPt.y - startPt.y);
    return NSMakeRect(x, y, w, h);
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [snapImg drawInRect: b fromRect: NSZeroRect operation: NSCompositeCopy fraction: 1.0];
    [[NSColor colorWithCalibratedWhite: 0.0 alpha: 0.30] set];
    NSRectFillUsingOperation(b, NSCompositeSourceOver);

    if (dragging) {
        NSRect r = [self currentSelRect];
        if (r.size.width > 2 && r.size.height > 2) {
            [snapImg drawInRect: r fromRect: r operation: NSCompositeCopy fraction: 1.0];
            [[NSColor whiteColor] set];
            NSFrameRectWithWidth(r, 1.5);
            NSString *sz = [NSString stringWithFormat: @"%dx%d", (int)r.size.width, (int)r.size.height];
            [sz drawAtPoint: NSMakePoint(r.origin.x + 6, r.origin.y + 6)
             withAttributes: [NSDictionary dictionaryWithObjectsAndKeys:
                 [NSFont boldSystemFontOfSize: 11.0], NSFontAttributeName,
                 [NSColor whiteColor], NSForegroundColorAttributeName, nil]];
        }
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    startPt = [self convertPoint: [ev locationInWindow] fromView: nil];
    curPt = startPt;
    dragging = YES;
    [self setNeedsDisplay: YES];
}

- (void) mouseDragged: (NSEvent *)ev
{
    if (!dragging) return;
    curPt = [self convertPoint: [ev locationInWindow] fromView: nil];
    [self setNeedsDisplay: YES];
}

- (void) mouseUp: (NSEvent *)ev
{
    if (!dragging) return;
    curPt = [self convertPoint: [ev locationInWindow] fromView: nil];
    dragging = NO;
    NSRect r = [self currentSelRect];
    NSRect b = [self bounds];
    NSWindow *w = [self window];
    [w orderOut: nil];
    [w close];
    if (r.size.width >= 8 && r.size.height >= 8) {
        /* Top-left X11/bitmap koordinatına çevir */
        NSRect topRect = NSMakeRect(r.origin.x, b.size.height - r.origin.y - r.size.height,
                                    r.size.width, r.size.height);
        NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
            snapRep, @"rep",
            [NSValue valueWithRect: topRect], @"rect", nil];
        [owner performSelector: doneSel withObject: info];
    }
}

- (void) rightMouseDown: (NSEvent *)ev
{
    NSWindow *w = [self window];
    [w orderOut: nil];
    [w close];
}

- (void) keyDown: (NSEvent *)ev
{
    if ([ev keyCode] == 53 || [[ev characters] isEqualToString: @"\033"]) {
        NSWindow *w = [self window];
        [w orderOut: nil];
        [w close];
    }
}

@end

@interface PuntaToastView : NSView
@end
@implementation PuntaToastView
- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.96 green: 0.96 blue: 0.98 alpha: 1.0] set];
    NSRectFill(b);
    [puntaMenuAccentColor() set];
    NSRectFill(NSMakeRect(0, 0, 5.0, b.size.height));
    [[NSColor colorWithCalibratedRed: 0.45 green: 0.46 blue: 0.52 alpha: 1.0] set];
    NSFrameRect(b);
}
@end

@interface PuntaSpotlightPanel : NSPanel
@end

@implementation PuntaSpotlightPanel
- (BOOL) canBecomeKeyWindow { return YES; }
- (BOOL) canBecomeMainWindow { return NO; }
@end

@interface PuntaSpotlightListView : NSView
{
    NSArray  *items;
    NSInteger selectedIndex;
    NSInteger scrollOffset;
    id        target;
    SEL       action;
}
- (void) setItems: (NSArray *)arr;
- (void) setSelectedIndex: (NSInteger)idx;
- (NSInteger) selectedIndex;
- (void) setTarget: (id)t action: (SEL)s;
@end

@implementation PuntaSpotlightListView

- (BOOL) isFlipped { return YES; }

- (id) initWithFrame: (NSRect)f
{
    self = [super initWithFrame: f];
    if (self) {
        selectedIndex = 0;
        scrollOffset = 0;
    }
    return self;
}

- (void) dealloc
{
    RELEASE(items);
    [super dealloc];
}

- (void) setItems: (NSArray *)arr
{
    ASSIGN(items, arr);
    scrollOffset = 0;
    [self setNeedsDisplay: YES];
}

- (void) setSelectedIndex: (NSInteger)idx
{
    selectedIndex = idx;
    NSInteger vis = (NSInteger)([self bounds].size.height / 30.0);
    if (vis < 1) vis = 1;
    if (selectedIndex < scrollOffset) {
        scrollOffset = selectedIndex;
    } else if (selectedIndex >= scrollOffset + vis) {
        scrollOffset = selectedIndex - vis + 1;
    }
    if (scrollOffset < 0) scrollOffset = 0;
    [self setNeedsDisplay: YES];
}

- (NSInteger) selectedIndex { return selectedIndex; }

- (void) setTarget: (id)t action: (SEL)s { target = t; action = s; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor whiteColor] setFill];
    NSRectFill(b);

    CGFloat rh = 30.0;
    NSColor *accent = puntaMenuAccentColor();
    NSColor *accRGB = [accent colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
    CGFloat lum = accRGB ? (0.299 * [accRGB redComponent] + 0.587 * [accRGB greenComponent] + 0.114 * [accRGB blueComponent]) : 0.4;
    NSColor *selTextCol = (lum < 0.55) ? [NSColor whiteColor] : [NSColor blackColor];
    NSColor *selSubCol  = (lum < 0.55) ? [NSColor colorWithCalibratedWhite: 0.90 alpha: 1.0]
                                       : [NSColor colorWithCalibratedWhite: 0.25 alpha: 1.0];

    NSUInteger cnt = [items count];
    NSInteger vis = (NSInteger)(b.size.height / rh) + 1;
    NSInteger row;
    for (row = 0; row < vis; row++) {
        NSInteger i = scrollOffset + row;
        if (i < 0 || i >= (NSInteger)cnt) break;
        NSRect rr = NSMakeRect(0, row * rh, b.size.width, rh);
        if (!NSIntersectsRect(dirty, rr)) continue;

        BOOL sel = (i == selectedIndex);
        if (sel) {
            [accent setFill];
            NSRectFill(rr);
        } else if (i % 2 == 1) {
            [[NSColor colorWithCalibratedRed: 0.95 green: 0.96 blue: 0.98 alpha: 1.0] setFill];
            NSRectFill(rr);
        }

        NSDictionary *d = [items objectAtIndex: (NSUInteger)i];
        NSImage *ico = [d objectForKey: @"icon"];
        if (ico && [[ico representations] count] > 0) {
            [ico drawInRect: NSMakeRect(12, rr.origin.y + 5, 20, 20)
                   fromRect: NSZeroRect
                  operation: NSCompositeSourceOver
                   fraction: 1.0];
        }

        NSString *title = [d objectForKey: @"title"];
        NSDictionary *tAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 12.5], NSFontAttributeName,
            (sel ? selTextCol : [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0]), NSForegroundColorAttributeName,
            nil];
        [title drawInRect: NSMakeRect(42, rr.origin.y + 7, b.size.width - 170, 18) withAttributes: tAttrs];

        NSString *kind = [d objectForKey: @"kind"];
        NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
        [ps setAlignment: NSRightTextAlignment];
        NSDictionary *kAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 11.0], NSFontAttributeName,
            (sel ? selSubCol : [NSColor colorWithCalibratedWhite: 0.48 alpha: 1.0]), NSForegroundColorAttributeName,
            ps, NSParagraphStyleAttributeName,
            nil];
        [kind drawInRect: NSMakeRect(b.size.width - 126, rr.origin.y + 8, 114, 16) withAttributes: kAttrs];
    }
}

- (void) scrollWheel: (NSEvent *)ev
{
    CGFloat dy = [ev deltaY];
    NSInteger vis = (NSInteger)([self bounds].size.height / 30.0);
    NSInteger maxOff = MAX(0, (NSInteger)[items count] - vis);
    if (dy < 0 && scrollOffset < maxOff) scrollOffset++;
    else if (dy > 0 && scrollOffset > 0) scrollOffset--;
    [self setNeedsDisplay: YES];
}

- (void) mouseMoved: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = scrollOffset + (NSInteger)(pt.y / 30.0);
    if (idx >= 0 && idx < (NSInteger)[items count] && idx != selectedIndex) {
        selectedIndex = idx;
        [self setNeedsDisplay: YES];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = scrollOffset + (NSInteger)(pt.y / 30.0);
    if (idx >= 0 && idx < (NSInteger)[items count]) {
        selectedIndex = idx;
        [self setNeedsDisplay: YES];
        if (target && action && [target respondsToSelector: action]) {
            [target performSelector: action withObject: self];
        }
    }
}

@end

@interface PuntaPopoverSlider : NSSlider
@end

@implementation PuntaPopoverSlider
- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    CGFloat knobW = 14.0;
    CGFloat knobH = MIN(18.0, b.size.height - 2.0);
    CGFloat trackX = knobW * 0.5;
    CGFloat trackW = MAX(10.0, b.size.width - knobW);
    CGFloat trackH = 6.0;
    CGFloat trackY = floor((b.size.height - trackH) * 0.5);

    double minV = [self minValue];
    double maxV = [self maxValue];
    double val  = [self doubleValue];
    double frac = (maxV > minV) ? ((val - minV) / (maxV - minV)) : 0.0;
    if (frac < 0.0) frac = 0.0;
    if (frac > 1.0) frac = 1.0;

    /* Recessed track */
    NSRect trackR = NSMakeRect(trackX, trackY, trackW, trackH);
    NSBezierPath *tp = [NSBezierPath bezierPathWithRoundedRect: trackR xRadius: 3.0 yRadius: 3.0];
    [[NSColor colorWithCalibratedWhite: 0.86 alpha: 1.0] setFill];
    [tp fill];

    /* Filled active portion */
    CGFloat fillW = floor(trackW * frac);
    if (fillW > 2.0) {
        NSRect fillR = NSMakeRect(trackX, trackY, fillW, trackH);
        NSBezierPath *fp = [NSBezierPath bezierPathWithRoundedRect: fillR xRadius: 3.0 yRadius: 3.0];
        [[NSColor colorWithCalibratedRed: 0.24 green: 0.48 blue: 0.80 alpha: 1.0] setFill];
        [fp fill];
    }

    [[NSColor colorWithCalibratedWhite: 0.45 alpha: 1.0] setStroke];
    [tp setLineWidth: 1.0];
    [tp stroke];

    /* High-contrast Platinum thumb knob */
    CGFloat knobX = floor(trackX + trackW * frac - knobW * 0.5);
    CGFloat knobY = floor((b.size.height - knobH) * 0.5);
    NSRect knobR = NSMakeRect(knobX + 0.5, knobY + 0.5, knobW - 1.0, knobH - 1.0);
    NSBezierPath *kp = [NSBezierPath bezierPathWithRoundedRect: knobR xRadius: 3.0 yRadius: 3.0];
    [[NSColor colorWithCalibratedWhite: 0.96 alpha: 1.0] setFill];
    [kp fill];
    [[NSColor colorWithCalibratedWhite: 0.28 alpha: 1.0] setStroke];
    [kp setLineWidth: 1.0];
    [kp stroke];

    /* Subtle grip lines inside knob */
    [[NSColor colorWithCalibratedWhite: 0.55 alpha: 1.0] setStroke];
    CGFloat cx = floor(NSMidX(knobR)) + 0.5;
    [NSBezierPath strokeLineFromPoint: NSMakePoint(cx - 2.0, knobY + 4.0) toPoint: NSMakePoint(cx - 2.0, knobY + knobH - 4.0)];
    [NSBezierPath strokeLineFromPoint: NSMakePoint(cx + 2.0, knobY + 4.0) toPoint: NSMakePoint(cx + 2.0, knobY + knobH - 4.0)];
}

- (void) _updateValueForEvent: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSRect b = [self bounds];
    CGFloat knobW = 14.0;
    CGFloat trackX = knobW * 0.5;
    CGFloat trackW = MAX(10.0, b.size.width - knobW);
    double frac = (pt.x - trackX) / trackW;
    if (frac < 0.0) frac = 0.0;
    if (frac > 1.0) frac = 1.0;
    double v = [self minValue] + frac * ([self maxValue] - [self minValue]);
    [self setDoubleValue: v];
    [self setNeedsDisplay: YES];
}

- (void) mouseDown: (NSEvent *)ev
{
    if (![self isEnabled]) return;
    [self _updateValueForEvent: ev];
    if ([self isContinuous]) {
        [self sendAction: [self action] to: [self target]];
    }
    NSEvent *next = nil;
    while ((next = [[self window] nextEventMatchingMask: NSLeftMouseUpMask | NSLeftMouseDraggedMask])) {
        [self _updateValueForEvent: next];
        if ([next type] == NSLeftMouseUp) break;
        if ([self isContinuous]) {
            [self sendAction: [self action] to: [self target]];
        }
    }
    [self sendAction: [self action] to: [self target]];
}
@end

@interface PuntaMenuServerController : NSObject <PuntaMenuServerProtocol, PuntaMenuBarViewDelegate, PuntaDropdownDelegate, NSTextFieldDelegate>
{
    PuntaMenuBarWindow *barWin;
    PuntaMenuBarView   *barView;
    NSMutableArray   *openDropdowns;
    NSWindow         *volWin;
    NSSlider         *volSlider;
    NSTextField      *volLabel;
    NSButton         *volMuteBtn;
    NSPopUpButton    *volOutPopup;
    NSMutableArray   *volSinks;
    NSSlider         *brightSlider;
    NSTextField      *brightLabel;
    NSWindow         *powerWin;
    NSTextField      *powerStatusLabel;
    NSTextField      *powerBrightLabel;
    NSSlider         *powerBrightSlider;
    NSMutableArray   *statusItems;
    NSInteger         openTopIndex;
    NSConnection     *serverConn;
    NSConnection     *sockConn;
    id<PuntaMenuClientProtocol> activeClient;
    NSString         *activeAppName;
    NSArray          *currentMenuTree;
    id<PuntaMenuClientProtocol> pendingClient;
    NSString         *pendingAppName;
    NSArray          *pendingMenuTree;
    NSDictionary     *pendingFocusInfo;
    Window            currentFocusedXWin;
    NSTimer          *clockTimer;
    NSWindow         *lockWin;
    NSSecureTextField *lockPassField;
    NSTextField      *lockErrLabel;
    BOOL              lockEngaged;
    BOOL              lockStateDegraded;
    unsigned long     lockEpoch;
    unsigned long     lockSecretToken;
    NSWindow         *confirmWin;
    NSString         *pendingPowerAction;
    NSTimer          *powerWaitTimer;
    int               powerWaitTicks;
    NSMutableArray   *clipHistory;
    NSInteger         lastPbCount;
    NSWindow         *clipWin;
    NSPopUpButton    *clipPopup;
    PuntaSpotlightPanel *spotWin;
    NSTextField      *spotField;
    PuntaSpotlightListView *spotListView;
    NSMutableArray   *spotAllItems;
    NSMutableArray   *spotResults;
    NSTimeInterval    spotOpenTime;
    NSMutableArray   *notifHistory;
}
@end

@implementation PuntaMenuServerController

- (id) init
{
    self = [super init];
    if (self) {
        openDropdowns = [[NSMutableArray alloc] init];
        openTopIndex = -1;
    }
    return self;
}

- (void) dealloc
{
    [clockTimer invalidate];
    RELEASE(openDropdowns);
    RELEASE(serverConn);
    RELEASE(sockConn);
    RELEASE(activeClient);
    RELEASE(activeAppName);
    RELEASE(currentMenuTree);
    RELEASE(pendingClient);
    RELEASE(pendingAppName);
    RELEASE(pendingMenuTree);
    RELEASE(pendingFocusInfo);
    RELEASE(barView);
    RELEASE(barWin);
    [super dealloc];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app
{
    return NO;
}

- (NSArray *) systemMenuItems
{
    return [NSArray arrayWithObjects:
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"About Punta...", @"About Punta..."), @"title", @"about", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Punta Search...", @"Search..."), @"title", @"spotlight", @"sysAction", @"Ctrl+Space", @"shortcut", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"System Settings...", @"System Settings..."), @"title", @"Settings", @"launchApp", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Bar & Clock Settings...", @"Bar & Clock Settings..."), @"title", @"barSettings", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Software Update...", @"Software Update..."), @"title", @"Software", @"launchApp", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Screenshot & Annotate", @"Screenshot & Annotate"), @"title", @"Screenshot", @"launchApp", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Take Screenshot", @"Take Screenshot"), @"title", @"screenshot", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Take Region Screenshot...", @"Take Region Screenshot..."), @"title", @"screenshotRegion", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Take Screenshot (3s Delay)", @"Take Screenshot (3s Delay)"), @"title", @"screenshotDelay", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Clipboard History...", @"Clipboard History..."), @"title", @"clipHistory", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Force Quit / Activity...", @"Force Quit / Activity..."), @"title", @"Activity", @"launchApp", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Lock Screen", @"Lock Screen"), @"title", @"lockScreen", @"sysAction", @"Ctrl+Alt+L", @"shortcut", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Log Out...", @"Log Out..."), @"title", @"logoutConfirm", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Restart...", @"Restart..."), @"title", @"restartConfirm", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Shut Down...", @"Shut Down..."), @"title", @"shutdownConfirm", @"sysAction", nil],
        nil];
}

- (NSArray *) clockMenuItems
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL sec  = [ud boolForKey: @"ShowSeconds"];
    BOOL date = [ud boolForKey: @"ShowDate"];
    BOOL h12  = [ud boolForKey: @"Use12Hour"];

    BOOL dnd = [[NSUserDefaults standardUserDefaults] boolForKey: @"PuntaDoNotDisturb"];
    NSMutableArray *arr = [NSMutableArray arrayWithObjects:
        [NSDictionary dictionaryWithObjectsAndKeys:
            [NSString stringWithFormat: @"%@%@", (sec ? @"✓ " : @"   "), PUNTAL(@"Show Seconds", @"Show Seconds")], @"title", @"toggleSeconds", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys:
            [NSString stringWithFormat: @"%@%@", (date ? @"✓ " : @"   "), PUNTAL(@"Show Date", @"Show Date")], @"title", @"toggleDate", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys:
            [NSString stringWithFormat: @"%@%@", (h12 ? @"✓ " : @"   "), PUNTAL(@"12-Hour Format", @"12-Hour Format")], @"title", @"toggle12Hour", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys:
            [NSString stringWithFormat: @"%@%@", (dnd ? @"✓ " : @"   "), PUNTAL(@"Do Not Disturb", @"Do Not Disturb")], @"title", @"toggleDND", @"sysAction", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Open Calendar...", @"Open Calendar..."), @"title", @"Calendar", @"launchApp", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Date & Time Settings...", @"Date & Time Settings..."), @"title", @"openSettingsDateTime", @"sysAction", nil],
        nil];
    if (notifHistory && [notifHistory count] > 0) {
        [arr addObject: [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil]];
        NSUInteger maxShow = [notifHistory count] > 6 ? 6 : [notifHistory count];
        NSUInteger ni;
        for (ni = 0; ni < maxShow; ni++) {
            NSDictionary *nd = [notifHistory objectAtIndex: ni];
            NSString *nt = [NSString stringWithFormat: @"%@ — %@: %@",
                [nd objectForKey: @"time"], [nd objectForKey: @"title"], [nd objectForKey: @"message"]];
            if ([nt length] > 58) nt = [[nt substringToIndex: 58] stringByAppendingString: @"..."];
            [arr addObject: [NSDictionary dictionaryWithObjectsAndKeys: nt, @"title", nil]];
        }
        [arr addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            PUNTAL(@"ClearNotifications", @"Clear Notifications"), @"title", @"clearNotifs", @"sysAction", nil]];
    }
    return arr;
}

- (void) closeDropdownsFromLevel: (int)minLevel
{
    if (minLevel == 0 && volWin) {
        [volWin orderOut: nil];
    }
    if (minLevel == 0 && powerWin) {
        [powerWin orderOut: nil];
    }
    while ((int)[openDropdowns count] > minLevel) {
        NSWindow *w = [openDropdowns lastObject];
        [w orderOut: nil];
        [openDropdowns removeLastObject];
    }
    if (minLevel == 0) {
        openTopIndex = -1;
        [barView setOpenIndex: -1];
        [barView setClockHighlighted: NO];
    }
}

- (void) openDropdownWithItems: (NSArray *)items
                      basePath: (NSArray *)basePath
                      atTopLeft: (NSPoint)topLeft
                         level: (int)lvl
{
    [self closeDropdownsFromLevel: lvl];
    if (!items || [items count] == 0) return;

    /* Genişlik ve yüksekliği sıfır kırpmayla hassas hesapla */
    NSFont *font = [NSFont systemFontOfSize: 12.0];
    NSDictionary *attrs = [NSDictionary dictionaryWithObject: font forKey: NSFontAttributeName];

    CGFloat maxW = 148.0;
    CGFloat totalH = 8.0;
    NSUInteger i, count = [items count];

    for (i = 0; i < count; i++) {
        NSDictionary *node = [items objectAtIndex: i];
        if ([[node objectForKey: @"separator"] boolValue]) {
            totalH += SEP_HEIGHT;
            continue;
        }
        totalH += ROW_HEIGHT;

        NSString *rawT = [node objectForKey: @"title"];
        NSString *t = rawT ? PUNTAL(rawT, rawT) : nil;
        CGFloat rowW = 24.0 + (t ? [t sizeWithAttributes: attrs].width : 0.0);

        NSArray *sub = [node objectForKey: @"submenu"];
        NSString *key = [node objectForKey: @"key"];
        if (sub && [sub count] > 0) {
            rowW += 26.0;
        } else if (key && [key length] > 0) {
            NSString *kstr = [key isEqualToString: @" "]
                ? @"Space"
                : [NSString stringWithFormat: @"Ctrl+%@", [key uppercaseString]];
            rowW += 22.0 + [kstr sizeWithAttributes: attrs].width;
        }
        if (rowW > maxW) maxW = rowW;
    }

    NSRect sr = puntaLiveScreenFrame();
    CGFloat x = topLeft.x;
    CGFloat y = topLeft.y - totalH;
    if (x + maxW > NSMaxX(sr) - 4.0) x = NSMaxX(sr) - maxW - 4.0;
    if (x < NSMinX(sr)) x = NSMinX(sr);
    if (y < NSMinY(sr) + 4.0) y = NSMinY(sr) + 4.0;

    PuntaDropdownWindow *dw = [[[PuntaDropdownWindow alloc]
        initWithContentRect: NSMakeRect(x, y, (CGFloat)((int)maxW + 4), totalH)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO] autorelease];
    [dw setLevel: NSMainMenuWindowLevel + 3 + lvl];
    [dw setAcceptsMouseMovedEvents: YES];

    PuntaDropdownView *dv = [[[PuntaDropdownView alloc]
        initWithFrame: NSMakeRect(0.0, 0.0, (CGFloat)((int)maxW + 4), totalH)
                items: items
             basePath: basePath
                level: lvl
             delegate: self] autorelease];
    [dw setContentView: dv];
    [dw makeKeyAndOrderFront: nil];
    [dw makeFirstResponder: dv];

    [openDropdowns addObject: dw];
}

- (void) openTopMenuAtIndex: (NSInteger)idx atX: (CGFloat)x
{
    NSRect sr = puntaLiveScreenFrame();
    NSPoint topLeft = NSMakePoint(x, NSMaxY(sr) - BAR_HEIGHT);

    if (idx == 0) {
        [self openDropdownWithItems: [self systemMenuItems]
                           basePath: nil
                          atTopLeft: topLeft
                              level: 0];
        openTopIndex = 0;
        [barView setOpenIndex: 0];
        return;
    }

    NSUInteger treeIdx = (NSUInteger)(idx - 1);
    if (currentMenuTree && treeIdx < [currentMenuTree count]) {
        NSDictionary *topNode = [currentMenuTree objectAtIndex: treeIdx];
        NSArray *sub = [topNode objectForKey: @"submenu"];
        [self openDropdownWithItems: sub
                           basePath: [NSArray arrayWithObject: [NSNumber numberWithUnsignedInteger: treeIdx]]
                          atTopLeft: topLeft
                              level: 0];
        openTopIndex = idx;
        [barView setOpenIndex: idx];
    }
}

/* PuntaMenuBarViewDelegate */
- (void) menuBarDidClickIndex: (NSInteger)idx atX: (CGFloat)x
{
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaCloseAllMenus"
                      object: @"PuntaMenuServer"];
    if (idx < 0 || idx == openTopIndex) {
        [self closeDropdownsFromLevel: 0];
    } else {
        [self openTopMenuAtIndex: idx atX: x];
    }
}

- (void) menuBarDidHoverIndex: (NSInteger)idx atX: (CGFloat)x
{
    if (openTopIndex >= 0 && idx >= 0 && idx != openTopIndex) {
        [self openTopMenuAtIndex: idx atX: x];
    }
}

- (void) menuBarDidClickClockAtX: (CGFloat)x
{
    if (openTopIndex == -99) {
        [self closeDropdownsFromLevel: 0];
        return;
    }
    NSRect sr = puntaLiveScreenFrame();
    [self openDropdownWithItems: [self clockMenuItems]
                       basePath: nil
                      atTopLeft: NSMakePoint(x, NSMaxY(sr) - BAR_HEIGHT)
                          level: 0];
    openTopIndex = -99;
    [barView setClockHighlighted: YES];
}

- (void) _applySystemVolume: (int)pct
{
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    NSString *cmd = [NSString stringWithFormat:
        @"((timeout 1 wpctl set-volume @DEFAULT_AUDIO_SINK@ %d%% && timeout 1 wpctl set-mute @DEFAULT_AUDIO_SINK@ 0) >/dev/null 2>&1 || "
        @"(timeout 1 pactl set-sink-volume @DEFAULT_SINK@ %d%% && timeout 1 pactl set-sink-mute @DEFAULT_SINK@ 0) >/dev/null 2>&1 || "
        @"timeout 1 amixer -q sset Master %d%% unmute >/dev/null 2>&1 || timeout 1 amixer -q sset PCM %d%% unmute >/dev/null 2>&1) &",
        pct, pct, pct, pct];
    system([cmd UTF8String]);
}

- (void) _applySystemMute: (BOOL)m
{
    system(m ? "(timeout 1 wpctl set-mute @DEFAULT_AUDIO_SINK@ 1 >/dev/null 2>&1 || timeout 1 pactl set-sink-mute @DEFAULT_SINK@ 1 >/dev/null 2>&1 || timeout 1 amixer -q sset Master mute >/dev/null 2>&1 || timeout 1 amixer -q sset PCM mute >/dev/null 2>&1) &"
             : "(timeout 1 wpctl set-mute @DEFAULT_AUDIO_SINK@ 0 >/dev/null 2>&1 || timeout 1 pactl set-sink-mute @DEFAULT_SINK@ 0 >/dev/null 2>&1 || timeout 1 amixer -q sset Master unmute >/dev/null 2>&1 || timeout 1 amixer -q sset PCM unmute >/dev/null 2>&1) &");
}

- (void) onVolumeSliderChanged: (id)sender
{
    int pct = [volSlider intValue];
    [volLabel setStringValue: [NSString stringWithFormat: @"Volume: %d%%", pct]];
    [self _applySystemVolume: pct];
    [barView setMuted: NO];
    [volMuteBtn setState: NSOffState];
}

- (void) onVolumeMuteToggle: (id)sender
{
    BOOL m = ([volMuteBtn state] == NSOnState);
    [barView setMuted: m];
    [self _applySystemMute: m];
}

- (void) _postOpenSettingsPane: (NSString *)pane
{
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaOpenSettingsPane"
                      object: pane];
}

- (void) _openSettingsPane: (NSString *)pane
{
    [self closeDropdownsFromLevel: 0];
    if (system("pgrep -x Settings >/dev/null 2>&1") == 0) {
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaActivateApp"
                          object: @"Settings"];
        if (pane && [pane length] > 0) {
            [self _postOpenSettingsPane: pane];
        }
    } else {
        NSArray *launchArgs = (pane && [pane length] > 0)
            ? [NSArray arrayWithObjects: @"Settings", pane, nil]
            : [NSArray arrayWithObject: @"Settings"];
        [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                 arguments: launchArgs];
        if (pane && [pane length] > 0) {
            [self performSelector: @selector(_postOpenSettingsPane:)
                       withObject: pane
                       afterDelay: 1.0];
        }
    }
}

- (void) onVolumeOpenSettings: (id)sender
{
    [self _openSettingsPane: @"Sound"];
}

- (void) onVolumeOutputChanged: (id)sender
{
    NSInteger idx = [volOutPopup indexOfSelectedItem];
    if (idx >= 0 && idx < (NSInteger)[volSinks count]) {
        NSString *sinkName = [volSinks objectAtIndex: (NSUInteger)idx];
        NSString *cmd = [NSString stringWithFormat:
            @"pactl set-default-sink '%@' >/dev/null 2>&1 || wpctl set-default '%@' >/dev/null 2>&1",
            sinkName, sinkName];
        system([cmd UTF8String]);
    }
}

- (void) onBrightSliderChanged: (id)sender
{
    int b = [brightSlider intValue];
    [brightLabel setStringValue: [NSString stringWithFormat: @"Brightness: %d%%", b]];
    puntaSetBacklightPct(b);
}

- (void) menuBarDidClickVolumeAtX: (CGFloat)x
{
    if (openTopIndex == -98) {
        [self closeDropdownsFromLevel: 0];
        return;
    }
    [self closeDropdownsFromLevel: 0];
    openTopIndex = -98;

    if (!volSinks) volSinks = [[NSMutableArray alloc] init];
    int curVol = volSlider ? [volSlider intValue] : 75;

    NSRect sr = puntaLiveScreenFrame();
    CGFloat pw = 230.0, ph = 154.0;
    CGFloat px = x - 70.0;
    if (px + pw > NSMaxX(sr) - 8.0) px = NSMaxX(sr) - pw - 8.0;
    if (px < NSMinX(sr) + 8.0) px = NSMinX(sr) + 8.0;
    CGFloat py = NSMaxY(sr) - BAR_HEIGHT - ph - 2.0;

    if (!volWin) {
        volWin = [[PuntaDropdownWindow alloc]
            initWithContentRect: NSMakeRect(px, py, pw, ph)
                      styleMask: NSBorderlessWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [volWin setLevel: NSMainMenuWindowLevel + 4];
        NSView *cv = [volWin contentView];

        volLabel = [[NSTextField alloc] initWithFrame: NSMakeRect(12, ph - 26, pw - 24, 18)];
        [volLabel setBezeled: NO]; [volLabel setDrawsBackground: NO]; [volLabel setEditable: NO];
        [volLabel setFont: [NSFont boldSystemFontOfSize: 11.5]];

        volSlider = [[PuntaPopoverSlider alloc] initWithFrame: NSMakeRect(12, ph - 50, pw - 24, 20)];
        [volSlider setMinValue: 0.0]; [volSlider setMaxValue: 100.0];
        [volSlider setContinuous: YES];
        [volSlider setTarget: self]; [volSlider setAction: @selector(onVolumeSliderChanged:)];

        volMuteBtn = [[NSButton alloc] initWithFrame: NSMakeRect(12, ph - 76, 90, 20)];
        [volMuteBtn setButtonType: NSSwitchButton];
        [volMuteBtn setTitle: PUNTAL(@"Mute", @"Mute")];
        [volMuteBtn setTarget: self]; [volMuteBtn setAction: @selector(onVolumeMuteToggle:)];

        volOutPopup = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(12, ph - 108, pw - 24, 24) pullsDown: NO];
        [volOutPopup setTarget: self];
        [volOutPopup setAction: @selector(onVolumeOutputChanged:)];

        NSButton *sndBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(12, 8, pw - 24, 24)] autorelease];
        [sndBtn setTitle: PUNTAL(@"Sound Settings...", @"Sound Settings...")];
        [sndBtn setTarget: self]; [sndBtn setAction: @selector(onVolumeOpenSettings:)];

        [cv addSubview: volLabel];
        [cv addSubview: volSlider];
        [cv addSubview: volMuteBtn];
        [cv addSubview: volOutPopup];
        [cv addSubview: sndBtn];
    } else {
        [volWin setFrame: NSMakeRect(px, py, pw, ph) display: YES];
    }

    if ([volOutPopup numberOfItems] == 0) {
        [volOutPopup addItemWithTitle: PUNTAL(@"Default Output", @"Default Output")];
        [volOutPopup setEnabled: NO];
    }

    [volSlider setIntValue: curVol];
    [volLabel setStringValue: [NSString stringWithFormat: @"Volume: %d%%", curVol]];
    [volMuteBtn setState: ([barView isMuted] ? NSOnState : NSOffState)];
    [volWin makeKeyAndOrderFront: nil];

    /* Query amixer / pactl asynchronously on a background thread so UI never freezes */
    [NSThread detachNewThreadSelector: @selector(_bgRefreshVolumePopover:) toTarget: self withObject: nil];
}

- (void) _bgRefreshVolumePopover: (id)unused
{
    (void)unused;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int curVol = -1;
    FILE *fp = popen("timeout 1 amixer get Master 2>/dev/null | grep -o '[0-9]*%' | head -n1 | tr -d '%'", "r");
    if (fp) {
        int v = 0;
        if (fscanf(fp, "%d", &v) == 1 && v >= 0 && v <= 100) curVol = v;
        pclose(fp);
    }

    NSMutableArray *sinks = [NSMutableArray array];
    NSMutableArray *sinkLabels = [NSMutableArray array];
    NSString *defSink = @"";
    FILE *dfp = popen("timeout 1 pactl get-default-sink 2>/dev/null", "r");
    if (dfp) {
        char dbuf[256];
        if (fgets(dbuf, sizeof(dbuf), dfp)) {
            defSink = [[NSString stringWithUTF8String: dbuf] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        }
        pclose(dfp);
    }
    FILE *sfp = popen("timeout 1 pactl list short sinks 2>/dev/null | awk '{print $2}'", "r");
    if (sfp) {
        char sline[256];
        while (fgets(sline, sizeof(sline), sfp)) {
            NSString *sn = [[NSString stringWithUTF8String: sline] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([sn length] > 0) {
                [sinks addObject: sn];
                [sinkLabels addObject: ([sn length] > 26 ? [sn substringToIndex: 26] : sn)];
            }
        }
        pclose(sfp);
    }

    NSDictionary *res = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithInt: curVol], @"vol",
        sinks, @"sinks",
        sinkLabels, @"labels",
        defSink, @"defSink",
        nil];
    [self performSelectorOnMainThread: @selector(_applyVolumeRefreshDict:) withObject: res waitUntilDone: NO];
    [pool release];
}

- (void) _applyVolumeRefreshDict: (NSDictionary *)res
{
    if (!res || !volWin) return;
    int curVol = [[res objectForKey: @"vol"] intValue];
    NSArray *sinks = [res objectForKey: @"sinks"];
    NSArray *sinkLabels = [res objectForKey: @"labels"];
    NSString *defSink = [res objectForKey: @"defSink"] ?: @"";

    if (!volSinks) volSinks = [[NSMutableArray alloc] init];
    [volSinks removeAllObjects];
    if (sinks) [volSinks addObjectsFromArray: sinks];

    [volOutPopup removeAllItems];
    if ([sinkLabels count] == 0) {
        [volOutPopup addItemWithTitle: PUNTAL(@"Default Output", @"Default Output")];
        [volOutPopup setEnabled: NO];
    } else {
        [volOutPopup setEnabled: YES];
        NSUInteger si;
        NSInteger selIdx = 0;
        for (si = 0; si < [sinkLabels count]; si++) {
            [volOutPopup addItemWithTitle: [sinkLabels objectAtIndex: si]];
            if ([[volSinks objectAtIndex: si] isEqualToString: defSink]) selIdx = (NSInteger)si;
        }
        [volOutPopup selectItemAtIndex: selIdx];
    }
    if (curVol >= 0 && curVol <= 100) {
        NSEvent *curEv = [NSApp currentEvent];
        NSEventType et = curEv ? [curEv type] : 0;
        BOOL userDragging = (et == NSLeftMouseDown || et == NSLeftMouseDragged);
        if (!userDragging) {
            [volSlider setIntValue: curVol];
            [volLabel setStringValue: [NSString stringWithFormat: @"Volume: %d%%", curVol]];
        }
    }
}

- (oneway void) registerStatusItem: (bycopy NSString *)itemId
                             title: (bycopy NSString *)title
                          iconPath: (bycopy NSString *)iconPath
                         menuItems: (bycopy NSArray *)menuItems
                            client: (id<PuntaStatusItemClientProtocol>)client
{
    if (!itemId || [itemId length] == 0) return;
    if (!statusItems) statusItems = [[NSMutableArray alloc] init];
    NSImage *img = nil;
    if (iconPath && [iconPath length] > 0 && [[NSFileManager defaultManager] fileExistsAtPath: iconPath]) {
        img = [[[NSImage alloc] initWithContentsOfFile: iconPath] autorelease];
    }
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        itemId, @"itemId",
        (title ? title : @""), @"title",
        (menuItems ? menuItems : [NSArray array]), @"menuItems",
        nil];
    if (img) [entry setObject: img forKey: @"image"];
    if (client) [entry setObject: client forKey: @"client"];

    NSUInteger idx;
    BOOL replaced = NO;
    for (idx = 0; idx < [statusItems count]; idx++) {
        if ([[[statusItems objectAtIndex: idx] objectForKey: @"itemId"] isEqualToString: itemId]) {
            [statusItems replaceObjectAtIndex: idx withObject: entry];
            replaced = YES;
            break;
        }
    }
    if (!replaced) [statusItems addObject: entry];
    [barView setStatusItems: [[statusItems copy] autorelease]];
}

- (oneway void) unregisterStatusItem: (bycopy NSString *)itemId
{
    if (!statusItems || !itemId) return;
    NSInteger idx;
    for (idx = (NSInteger)[statusItems count] - 1; idx >= 0; idx--) {
        if ([[[statusItems objectAtIndex: (NSUInteger)idx] objectForKey: @"itemId"] isEqualToString: itemId]) {
            [statusItems removeObjectAtIndex: (NSUInteger)idx];
        }
    }
    [barView setStatusItems: [[statusItems copy] autorelease]];
}

- (void) menuBarDidClickStatusItem: (NSString *)itemId atX: (CGFloat)x
{
    if (!statusItems || !itemId) return;
    if (openTopIndex == -200) {
        [self closeDropdownsFromLevel: 0];
        return;
    }
    NSDictionary *found = nil;
    NSUInteger i;
    for (i = 0; i < [statusItems count]; i++) {
        NSDictionary *st = [statusItems objectAtIndex: i];
        if ([[st objectForKey: @"itemId"] isEqualToString: itemId]) {
            found = st;
            break;
        }
    }
    if (!found) return;
    NSArray *rawItems = [found objectForKey: @"menuItems"];
    NSMutableArray *wrapped = [NSMutableArray array];
    for (i = 0; i < [rawItems count]; i++) {
        NSMutableDictionary *md = [NSMutableDictionary dictionaryWithDictionary: [rawItems objectAtIndex: i]];
        [md setObject: itemId forKey: @"statusItemId"];
        if (![md objectForKey: @"enabled"]) [md setObject: [NSNumber numberWithBool: YES] forKey: @"enabled"];
        [wrapped addObject: md];
    }
    if ([wrapped count] == 0) return;
    NSRect sr = puntaLiveScreenFrame();
    [self openDropdownWithItems: wrapped basePath: nil atTopLeft: NSMakePoint(x, NSMaxY(sr) - BAR_HEIGHT) level: 0];
    openTopIndex = -200;
}

- (void) onPowerBrightChanged: (id)sender
{
    int b = [powerBrightSlider intValue];
    [powerBrightLabel setStringValue: [NSString stringWithFormat: @"Screen Brightness: %d%%", b]];
    puntaSetBacklightPct(b);
}

- (void) onPowerSleepDisplay: (id)sender
{
    [self closeDropdownsFromLevel: 0];
    system("sleep 0.2 && xset dpms force off >/dev/null 2>&1 &");
}

- (void) onPowerLockScreen: (id)sender
{
    [self closeDropdownsFromLevel: 0];
    [self showLockScreen];
}

- (void) onPowerOpenSettings: (id)sender
{
    [self closeDropdownsFromLevel: 0];
    [self _openSettingsPane: @"Power"];
}

- (void) onPopoverRestart: (id)sender
{
    [self closeDropdownsFromLevel: 0];
    [self performSelector: @selector(confirmPowerAction:) withObject: @"restart" afterDelay: 0.05];
}

- (void) onPopoverShutdown: (id)sender
{
    [self closeDropdownsFromLevel: 0];
    [self performSelector: @selector(confirmPowerAction:) withObject: @"shutdown" afterDelay: 0.05];
}

- (void) menuBarDidClickBatteryAtX: (CGFloat)x
{
    if (openTopIndex == -94) {
        [self closeDropdownsFromLevel: 0];
        return;
    }
    [self closeDropdownsFromLevel: 0];
    openTopIndex = -94;

    BOOL hasBat = NO, charging = NO;
    int pct = puntaReadBatteryPct(&hasBat, &charging);
    BOOL hasBL = NO;
    int curBL = puntaGetBacklightPct(&hasBL);

    NSRect sr = puntaLiveScreenFrame();
    CGFloat pw = 244.0, ph = 204.0;
    CGFloat px = x - 60.0;
    if (px + pw > NSMaxX(sr) - 8.0) px = NSMaxX(sr) - pw - 8.0;
    if (px < NSMinX(sr) + 8.0) px = NSMinX(sr) + 8.0;
    CGFloat py = NSMaxY(sr) - BAR_HEIGHT - ph - 2.0;

    if (!powerWin) {
        powerWin = [[PuntaDropdownWindow alloc]
            initWithContentRect: NSMakeRect(px, py, pw, ph)
                      styleMask: NSBorderlessWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [powerWin setLevel: NSMainMenuWindowLevel + 4];
        NSView *cv = [powerWin contentView];

        powerStatusLabel = [[NSTextField alloc] initWithFrame: NSMakeRect(12, ph - 26, pw - 24, 18)];
        [powerStatusLabel setBezeled: NO]; [powerStatusLabel setDrawsBackground: NO]; [powerStatusLabel setEditable: NO];
        [powerStatusLabel setFont: [NSFont boldSystemFontOfSize: 11.5]];

        powerBrightLabel = [[NSTextField alloc] initWithFrame: NSMakeRect(12, ph - 54, pw - 24, 18)];
        [powerBrightLabel setBezeled: NO]; [powerBrightLabel setDrawsBackground: NO]; [powerBrightLabel setEditable: NO];
        [powerBrightLabel setFont: [NSFont systemFontOfSize: 11.0]];

        powerBrightSlider = [[PuntaPopoverSlider alloc] initWithFrame: NSMakeRect(12, ph - 78, pw - 24, 20)];
        [powerBrightSlider setMinValue: 20.0]; [powerBrightSlider setMaxValue: 100.0];
        [powerBrightSlider setContinuous: NO];
        [powerBrightSlider setTarget: self];
        [powerBrightSlider setAction: @selector(onPowerBrightChanged:)];

        NSBox *sep = [[[NSBox alloc] initWithFrame: NSMakeRect(12, ph - 90, pw - 24, 1)] autorelease];
        [sep setBoxType: NSBoxSeparator];

        NSButton *sleepBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(12, ph - 122, (pw - 30) / 2.0, 24)] autorelease];
        [sleepBtn setTitle: PUNTAL(@"Sleep Display", @"Sleep Display")];
        [sleepBtn setTarget: self]; [sleepBtn setAction: @selector(onPowerSleepDisplay:)];

        NSButton *lockBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(18 + (pw - 30) / 2.0, ph - 122, (pw - 30) / 2.0, 24)] autorelease];
        [lockBtn setTitle: PUNTAL(@"Lock Screen", @"Lock Screen")];
        [lockBtn setTarget: self]; [lockBtn setAction: @selector(onPowerLockScreen:)];

        NSButton *rstBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(12, ph - 152, (pw - 30) / 2.0, 24)] autorelease];
        [rstBtn setTitle: PUNTAL(@"Restart...", @"Restart...")];
        [rstBtn setTarget: self]; [rstBtn setAction: @selector(onPopoverRestart:)];

        NSButton *sdBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(18 + (pw - 30) / 2.0, ph - 152, (pw - 30) / 2.0, 24)] autorelease];
        [sdBtn setTitle: PUNTAL(@"Shut Down...", @"Shut Down...")];
        [sdBtn setTarget: self]; [sdBtn setAction: @selector(onPopoverShutdown:)];

        NSButton *pwrBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(12, 10, pw - 24, 26)] autorelease];
        [pwrBtn setTitle: PUNTAL(@"Power & Sleep Settings...", @"Power & Sleep Settings...")];
        [pwrBtn setTarget: self]; [pwrBtn setAction: @selector(onPowerOpenSettings:)];

        [cv addSubview: powerStatusLabel];
        [cv addSubview: powerBrightLabel];
        [cv addSubview: powerBrightSlider];
        [cv addSubview: sep];
        [cv addSubview: sleepBtn];
        [cv addSubview: lockBtn];
        [cv addSubview: rstBtn];
        [cv addSubview: sdBtn];
        [cv addSubview: pwrBtn];
    } else {
        [powerWin setFrame: NSMakeRect(px, py, pw, ph) display: YES];
    }

    NSString *st = hasBat
        ? [NSString stringWithFormat: @"Battery: %d%% (%@)", pct, (charging ? @"Charging" : @"On Battery")]
        : @"Power: AC Power (Plugged In)";
    [powerStatusLabel setStringValue: st];
    [powerBrightSlider setIntValue: curBL];
    [powerBrightLabel setStringValue: [NSString stringWithFormat: @"Screen Brightness: %d%%", curBL]];
    [powerWin makeKeyAndOrderFront: nil];
}

- (void) menuBarDidClickBarSettingsAtX: (CGFloat)x
{
    if (openTopIndex == -95) {
        [self closeDropdownsFromLevel: 0];
        return;
    }
    NSArray *items = [NSArray arrayWithObjects:
        [NSDictionary dictionaryWithObjectsAndKeys: @"Bar & Desktop UI Settings...", @"title", [NSNumber numberWithBool: YES], @"enabled", @"barSettings", @"sysAction", nil],
        nil];
    NSRect sr = puntaLiveScreenFrame();
    [self openDropdownWithItems: items
                       basePath: nil
                      atTopLeft: NSMakePoint(x, NSMaxY(sr) - BAR_HEIGHT)
                          level: 0];
    openTopIndex = -95;
}

- (void) menuBarDidClickKeyboardAtX: (CGFloat)x
{
    if (openTopIndex == -96) {
        [self closeDropdownsFromLevel: 0];
        return;
    }
    NSString *cur = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaKeyboardLayout"];
    if (!cur || [cur length] == 0) cur = @"tr";
    NSArray *layouts = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"tr", @"Turkish (TR)", nil],
        [NSArray arrayWithObjects: @"us", @"US English (US)", nil],
        [NSArray arrayWithObjects: @"de", @"German (DE)", nil],
        [NSArray arrayWithObjects: @"fr", @"French (FR)", nil],
        nil];
    NSMutableArray *items = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [layouts count]; i++) {
        NSArray *pair = [layouts objectAtIndex: i];
        NSString *code = [pair objectAtIndex: 0];
        NSString *name = [pair objectAtIndex: 1];
        BOOL active = [[cur lowercaseString] isEqualToString: code];
        [items addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            [NSString stringWithFormat: @"%@%@", active ? @"✓ " : @"   ", name], @"title",
            [NSNumber numberWithBool: YES], @"enabled",
            [@"kb:" stringByAppendingString: code], @"sysAction", nil]];
    }
    [items addObject: [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil]];
    [items addObject: [NSDictionary dictionaryWithObjectsAndKeys:
        @"Keyboard Settings...", @"title",
        [NSNumber numberWithBool: YES], @"enabled",
        @"openSettingsKeyboard", @"sysAction", nil]];

    NSRect sr = puntaLiveScreenFrame();
    [self openDropdownWithItems: items
                       basePath: nil
                      atTopLeft: NSMakePoint(x - 60.0, NSMaxY(sr) - BAR_HEIGHT)
                          level: 0];
    openTopIndex = -96;
}

- (void) menuBarDidClickNetworkAtX: (CGFloat)x
{
    if (openTopIndex == -97) {
        [self closeDropdownsFromLevel: 0];
        return;
    }
    NSMutableArray *initItems = [NSMutableArray arrayWithObjects:
        [NSDictionary dictionaryWithObjectsAndKeys: @"Checking network...", @"title", [NSNumber numberWithBool: NO], @"enabled", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil],
        [NSDictionary dictionaryWithObjectsAndKeys: @"Network Settings...", @"title", [NSNumber numberWithBool: YES], @"enabled", @"openSettingsNetwork", @"sysAction", nil],
        nil];
    NSRect sr = puntaLiveScreenFrame();
    [self openDropdownWithItems: initItems
                       basePath: nil
                      atTopLeft: NSMakePoint(x, NSMaxY(sr) - BAR_HEIGHT)
                          level: 0];
    openTopIndex = -97;
    [NSThread detachNewThreadSelector: @selector(_bgRefreshNetworkMenuAtXNum:)
                             toTarget: self
                           withObject: [NSNumber numberWithDouble: (double)x]];
}

- (void) _bgRefreshNetworkMenuAtXNum: (NSNumber *)xNum
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSMutableArray *items = [NSMutableArray array];
    FILE *fp = popen("timeout 1 ip -br addr 2>/dev/null | awk '$1 != \"lo\" {print $1\": \"$2\" \"$3}'", "r");
    BOOL anyIface = NO;
    if (fp) {
        char line[256];
        while (fgets(line, sizeof(line), fp)) {
            size_t len = strlen(line);
            if (len > 0 && line[len - 1] == '\n') line[len - 1] = '\0';
            if (strlen(line) > 0) {
                anyIface = YES;
                [items addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                    [NSString stringWithUTF8String: line], @"title",
                    [NSNumber numberWithBool: NO], @"enabled", nil]];
            }
        }
        pclose(fp);
    }
    if (!anyIface) {
        [items addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            @"Offline (No active interface)", @"title",
            [NSNumber numberWithBool: NO], @"enabled", nil]];
    }

    /* Wi-Fi ağları (nmcli varsa, tarama beklemeden önbellekten ve 1sn zaman aşımıyla; ':' içeren SSID destekli) */
    FILE *wfp = popen("timeout 1 nmcli -t -f IN-USE,SSID,SIGNAL dev wifi list --rescan no 2>/dev/null | head -n 6", "r");
    if (wfp) {
        char wline[256];
        BOOL addedHeader = NO;
        while (fgets(wline, sizeof(wline), wfp)) {
            size_t len = strlen(wline);
            if (len > 0 && wline[len - 1] == '\n') wline[len - 1] = '\0';
            NSString *ws = [NSString stringWithUTF8String: wline];
            NSRange firstCol = [ws rangeOfString: @":"];
            NSRange lastCol  = [ws rangeOfString: @":" options: NSBackwardsSearch];
            if (firstCol.location != NSNotFound && lastCol.location != NSNotFound && lastCol.location > firstCol.location) {
                NSString *inUseStr = [ws substringToIndex: firstCol.location];
                NSString *rawSsid  = [ws substringWithRange: NSMakeRange(firstCol.location + 1, lastCol.location - firstCol.location - 1)];
                NSString *ssid     = [rawSsid stringByReplacingOccurrencesOfString: @"\\:" withString: @":"];
                NSString *sig      = [ws substringFromIndex: lastCol.location + 1];
                if ([ssid length] > 0) {
                    if (!addedHeader) {
                        [items addObject: [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil]];
                        addedHeader = YES;
                    }
                    BOOL inUse = [inUseStr isEqualToString: @"*"];
                    NSString *ttl = [NSString stringWithFormat: @"%@%@ (%@%%)", inUse ? @"✓ " : @"   ", ssid, sig];
                    [items addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                        ttl, @"title",
                        [NSNumber numberWithBool: YES], @"enabled",
                        [@"wifi:" stringByAppendingString: ssid], @"sysAction", nil]];
                }
            }
        }
        pclose(wfp);
    }

    /* Bluetooth durumu (yalnızca /sys/class/bluetooth altında gerçek adaptör varsa ve 1sn zaman aşımıyla) */
    NSArray *btDevs = [[NSFileManager defaultManager] directoryContentsAtPath: @"/sys/class/bluetooth"];
    if (btDevs && [btDevs count] > 0) {
        FILE *bfp = popen("timeout 1 bluetoothctl --timeout 1 show </dev/null 2>/dev/null | grep -i 'Powered:'", "r");
        if (bfp) {
            char bline[128] = {0};
            if (fgets(bline, sizeof(bline), bfp)) {
                BOOL btOn = (strstr(bline, "yes") != NULL);
                [items addObject: [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil]];
                [items addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                    (btOn ? @"Bluetooth: On (Turn Off)" : @"Bluetooth: Off (Turn On)"), @"title",
                    [NSNumber numberWithBool: YES], @"enabled",
                    (btOn ? @"btOff" : @"btOn"), @"sysAction", nil]];
            }
            pclose(bfp);
        }
    }

    [items addObject: [NSDictionary dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES], @"separator", nil]];
    [items addObject: [NSDictionary dictionaryWithObjectsAndKeys: @"Network Settings...", @"title", [NSNumber numberWithBool: YES], @"enabled", @"openSettingsNetwork", @"sysAction", nil]];

    NSDictionary *payload = [NSDictionary dictionaryWithObjectsAndKeys:
        items, @"items",
        (xNum ? xNum : [NSNumber numberWithDouble: 0.0]), @"x",
        nil];
    [self performSelectorOnMainThread: @selector(_applyNetworkMenuDict:) withObject: payload waitUntilDone: NO];
    [pool release];
}

- (void) _applyNetworkMenuDict: (NSDictionary *)payload
{
    if (openTopIndex != -97 || !payload) return;
    NSArray *items = [payload objectForKey: @"items"];
    CGFloat x = (CGFloat)[[payload objectForKey: @"x"] doubleValue];
    if (!items || [items count] == 0) return;
    NSRect sr = puntaLiveScreenFrame();
    [self openDropdownWithItems: items
                       basePath: nil
                      atTopLeft: NSMakePoint(x, NSMaxY(sr) - BAR_HEIGHT)
                          level: 0];
    openTopIndex = -97;
}

/* PuntaDropdownDelegate */
- (void) dropdownDidHoverSubmenu: (NSArray *)subNodes
                        basePath: (NSArray *)basePath
                      atScreenPt: (NSPoint)pt
                       fromLevel: (int)lvl
{
    if (subNodes && [subNodes count] > 0) {
        [self openDropdownWithItems: subNodes
                           basePath: basePath
                          atTopLeft: pt
                              level: lvl + 1];
    } else {
        [self closeDropdownsFromLevel: lvl + 1];
    }
}

- (void) dropdownRequestCloseAll
{
    [self closeDropdownsFromLevel: 0];
}

- (void) dropdownRequestCloseSubmenuFromLevel: (int)lvl
{
    [self closeDropdownsFromLevel: lvl];
    if ([openDropdowns count] > 0) {
        NSWindow *parentWin = [openDropdowns lastObject];
        [parentWin makeKeyAndOrderFront: nil];
        [parentWin makeFirstResponder: [parentWin contentView]];
    }
}

- (void) dropdownRequestSwitchTopMenu: (int)delta
{
    if (openTopIndex < 0) return;
    NSInteger count = [barView topMenuCount];
    if (count <= 1) return;
    NSInteger nextIdx = (openTopIndex + delta + count) % count;
    [self openTopMenuAtIndex: nextIdx atX: [barView originXForTopIndex: nextIdx]];
    if ([openDropdowns count] > 0) {
        NSWindow *dw = [openDropdowns lastObject];
        NSView *cv = [dw contentView];
        if ([cv respondsToSelector: @selector(selectFirstItem)]) {
            [(PuntaDropdownView *)cv selectFirstItem];
        }
    }
}

- (void) _execRemotePath: (NSArray *)indexPath
{
    if (activeClient != nil && indexPath != nil) {
        @try {
            if ([activeClient isProxy]) {
                NSConnection *c = [(NSDistantObject *)activeClient connectionForProxy];
                [c setRequestTimeout: 0.4];
                [c setReplyTimeout: 0.4];
            }
            [activeClient executeMenuItemAtPath: indexPath];
        } @catch (NSException *ex) {
            puntaLog(@"PuntaMenuServer", @"Remote menu action failed: %@", ex);
            DESTROY(activeClient);
        }
    }
}

- (void) dropdownDidSelectItem: (NSDictionary *)item
{
    [self closeDropdownsFromLevel: 0];

    NSString *stItemId = [item objectForKey: @"statusItemId"];
    NSString *stActId  = [item objectForKey: @"actionId"];
    if (stItemId && stActId && statusItems) {
        NSUInteger si;
        for (si = 0; si < [statusItems count]; si++) {
            NSDictionary *st = [statusItems objectAtIndex: si];
            if ([[st objectForKey: @"itemId"] isEqualToString: stItemId]) {
                id<PuntaStatusItemClientProtocol> cli = [st objectForKey: @"client"];
                if (cli) {
                    @try {
                        if ([cli isProxy]) {
                            NSConnection *c = [(NSDistantObject *)cli connectionForProxy];
                            [c setRequestTimeout: 0.4];
                            [c setReplyTimeout: 0.4];
                        }
                        [cli statusItemSelectedAction: stItemId actionId: stActId];
                    } @catch (NSException *ex) {
                        [self unregisterStatusItem: stItemId];
                    }
                }
                break;
            }
        }
        return;
    }

    NSString *sysAct = [item objectForKey: @"sysAction"];
    if ([sysAct isEqualToString: @"about"]) {
        [self showAboutWindow];
        return;
    } else if ([sysAct isEqualToString: @"barSettings"]) {
        [self _openSettingsPane: @"DesktopUI"];
        return;
    } else if ([sysAct isEqualToString: @"toggleSeconds"]) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setBool: ![ud boolForKey: @"ShowSeconds"] forKey: @"ShowSeconds"];
        [ud synchronize];
        [barView updateClock];
        return;
    } else if ([sysAct isEqualToString: @"toggleDND"]) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setBool: ![ud boolForKey: @"PuntaDoNotDisturb"] forKey: @"PuntaDoNotDisturb"];
        [ud synchronize];
        return;
    } else if ([sysAct isEqualToString: @"clearNotifs"]) {
        [notifHistory removeAllObjects];
        return;
    } else if ([sysAct isEqualToString: @"toggleDate"]) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setBool: ![ud boolForKey: @"ShowDate"] forKey: @"ShowDate"];
        [ud synchronize];
        [barView updateClock];
        return;
    } else if ([sysAct isEqualToString: @"toggle12Hour"]) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setBool: ![ud boolForKey: @"Use12Hour"] forKey: @"Use12Hour"];
        [ud synchronize];
        [barView updateClock];
        return;
    } else if ([sysAct isEqualToString: @"toggleMute"]) {
        [barView setMuted: ![barView isMuted]];
        system("amixer -q sset Master toggle >/dev/null 2>&1 || amixer -q sset PCM toggle >/dev/null 2>&1");
        return;
    } else if ([sysAct hasPrefix: @"setVol"]) {
        int pct = [[sysAct substringFromIndex: 6] intValue];
        NSString *cmd = [NSString stringWithFormat:
            @"amixer -q sset Master %d%% unmute >/dev/null 2>&1 || amixer -q sset PCM %d%% unmute >/dev/null 2>&1", pct, pct];
        system([cmd UTF8String]);
        [barView setMuted: NO];
        return;
    } else if ([sysAct hasPrefix: @"wifi:"]) {
        NSString *ssid = [sysAct substringFromIndex: 5];
        NSString *cmd = [NSString stringWithFormat: @"nmcli dev wifi connect %@ >/dev/null 2>&1 &", puntaShellQuote(ssid)];
        system([cmd UTF8String]);
        [self showToastTitle: @"Wi-Fi" message: [NSString stringWithFormat: @"Connecting to %@...", ssid]];
        return;
    } else if ([sysAct hasPrefix: @"kb:"]) {
        NSString *code = [sysAct substringFromIndex: 3];
        NSString *cmd = [NSString stringWithFormat: @"setxkbmap %@ >/dev/null 2>&1", puntaShellQuote(code)];
        system([cmd UTF8String]);
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setObject: code forKey: @"PuntaKeyboardLayout"];
        [ud synchronize];
        [barView setNeedsDisplay: YES];
        [self showToastTitle: @"Keyboard Layout"
                     message: [NSString stringWithFormat: @"Switched to %@", [code uppercaseString]]];
        return;
    } else if ([sysAct isEqualToString: @"openSettingsKeyboard"]) {
        [self _openSettingsPane: @"Keyboard"];
        return;
    } else if ([sysAct isEqualToString: @"openSettingsDateTime"]) {
        [self _openSettingsPane: @"DateTime"];
        return;
    } else if ([sysAct isEqualToString: @"openSettingsNetwork"]) {
        [self _openSettingsPane: @"Network"];
        return;
    } else if ([sysAct isEqualToString: @"screenshot"]) {
        [self performSelector: @selector(takeScreenshotToDesktop) withObject: nil afterDelay: 0.15];
        return;
    } else if ([sysAct isEqualToString: @"screenshotRegion"]) {
        [self performSelector: @selector(startRegionScreenshot) withObject: nil afterDelay: 0.15];
        return;
    } else if ([sysAct isEqualToString: @"screenshotDelay"]) {
        [self performSelector: @selector(takeScreenshotToDesktop) withObject: nil afterDelay: 3.0];
        return;
    } else if ([sysAct isEqualToString: @"clipHistory"]) {
        [self showClipboardHistory];
        return;
    } else if ([sysAct isEqualToString: @"powerSettings"]) {
        [self _openSettingsPane: @"Power"];
        return;
    } else if ([sysAct isEqualToString: @"btOn"] || [sysAct isEqualToString: @"btOff"]) {
        BOOL on = [sysAct isEqualToString: @"btOn"];
        system(on ? "timeout 2 bluetoothctl power on </dev/null >/dev/null 2>&1 &" : "timeout 2 bluetoothctl power off </dev/null >/dev/null 2>&1 &");
        [self showToastTitle: @"Bluetooth" message: (on ? @"Turned On" : @"Turned Off")];
        return;
    } else if ([sysAct isEqualToString: @"spotlight"]) {
        [self performSelector: @selector(toggleSpotlight) withObject: nil afterDelay: 0.05];
        return;
    } else if ([sysAct isEqualToString: @"lockScreen"]) {
        [self showLockScreen];
        return;
    } else if ([sysAct isEqualToString: @"logoutConfirm"]) {
        [self performSelector: @selector(confirmPowerAction:) withObject: @"logout" afterDelay: 0.05];
        return;
    } else if ([sysAct isEqualToString: @"restartConfirm"]) {
        [self performSelector: @selector(confirmPowerAction:) withObject: @"restart" afterDelay: 0.05];
        return;
    } else if ([sysAct isEqualToString: @"shutdownConfirm"]) {
        [self performSelector: @selector(confirmPowerAction:) withObject: @"shutdown" afterDelay: 0.05];
        return;
    } else if ([sysAct isEqualToString: @"logout"]) {
        [self showPowerDialog];
        return;
    }

    NSString *launchApp = [item objectForKey: @"launchApp"];
    if (launchApp) {
        NSString *pName = [[launchApp lastPathComponent] stringByDeletingPathExtension];
        BOOL singleInstance = ([pName isEqualToString: @"Settings"] ||
                               [pName isEqualToString: @"SystemPreferences"] ||
                               [pName isEqualToString: @"Lighthouse"] ||
                               [pName isEqualToString: @"PuntaSettings"] ||
                               [pName isEqualToString: @"PuntaFinder"]);
        if (singleInstance) {
            NSString *chk = [NSString stringWithFormat: @"pgrep -u $(id -u) -x '%@' >/dev/null 2>&1", pName];
            if (system([chk UTF8String]) == 0) {
                [[NSDistributedNotificationCenter defaultCenter]
                    postNotificationName: @"PuntaActivateApp"
                                  object: pName];
                return;
            }
        }
        [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                 arguments: [NSArray arrayWithObject: launchApp]];
        return;
    }

    NSArray *indexPath = [item objectForKey: @"indexPath"];
    if (indexPath) {
        [self performSelector: @selector(_execRemotePath:)
                   withObject: indexPath
                   afterDelay: 0.01];
    }
}

- (void) onTogglePrefCheckbox: (id)sender
{
    NSString *key = [sender alternateTitle];
    if (!key) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool: ([sender state] == NSOnState) forKey: key];
    [ud synchronize];
    [barView updateClock];
}

- (void) onPickDesktopColor: (id)sender
{
    NSString *hex = [sender alternateTitle];
    if (hex) {
        [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xsetroot"
                                 arguments: [NSArray arrayWithObjects: @"-solid", hex, nil]];
    }
}

- (NSBitmapImageRep *) captureFullScreenRep
{
    Display *xdpy = XOpenDisplay(NULL);
    if (!xdpy) return nil;
    int scr = DefaultScreen(xdpy);
    Window rootWin = RootWindow(xdpy, scr);
    int w = DisplayWidth(xdpy, scr);
    int h = DisplayHeight(xdpy, scr);

    XImage *img = XGetImage(xdpy, rootWin, 0, 0, (unsigned int)w, (unsigned int)h, AllPlanes, ZPixmap);
    if (!img) {
        XCloseDisplay(xdpy);
        return nil;
    }

    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes: NULL
                      pixelsWide: w
                      pixelsHigh: h
                   bitsPerSample: 8
                 samplesPerPixel: 4
                        hasAlpha: YES
                        isPlanar: NO
                  colorSpaceName: NSCalibratedRGBColorSpace
                     bytesPerRow: w * 4
                    bitsPerPixel: 32] autorelease];

    unsigned char *dst = [rep bitmapData];
    unsigned long rm = img->red_mask   ? img->red_mask   : 0x00FF0000UL;
    unsigned long gm = img->green_mask ? img->green_mask : 0x0000FF00UL;
    unsigned long bm = img->blue_mask  ? img->blue_mask  : 0x000000FFUL;
    int x, y;
    for (y = 0; y < h; y++) {
        for (x = 0; x < w; x++) {
            unsigned long px = XGetPixel(img, x, y);
            unsigned char *d = dst + (y * w + x) * 4;
            d[0] = puntaXMaskExtract8(px, rm);
            d[1] = puntaXMaskExtract8(px, gm);
            d[2] = puntaXMaskExtract8(px, bm);
            d[3] = 255;
        }
    }
    XDestroyImage(img);
    XCloseDisplay(xdpy);
    return rep;
}

- (void) saveScreenshotRep: (NSBitmapImageRep *)rep
{
    if (!rep) return;
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    char fname[128];
    strftime(fname, sizeof(fname), "Screenshot_%Y%m%d_%H%M%S.png", tm_info);

    /* Stage capture in temporary session directory instead of cluttering Desktop;
     * Screenshot.app will only save to Desktop when the user clicks Save. */
    NSString *capDir = puntaRuntimePath(@"captures");
    if (!capDir) {
        puntaNotify(PUNTAL(@"OperationFailed", @"Operation failed."), @"Runtime directory unavailable for screenshot capture.");
        return;
    }
    [[NSFileManager defaultManager] createDirectoryAtPath: capDir
                              withIntermediateDirectories: YES
                                               attributes: nil
                                                    error: NULL];
    NSString *outPath = [capDir stringByAppendingPathComponent: [NSString stringWithUTF8String: fname]];
    NSData *png = [rep representationUsingType: NSPNGFileType properties: nil];
    if (png && [png writeToFile: outPath atomically: YES]) {
        [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                 arguments: [NSArray arrayWithObjects: @"Screenshot", @"--captured", outPath, nil]];
    }
}

- (void) finishRegionScreenshot: (NSDictionary *)info
{
    NSBitmapImageRep *srcRep = [info objectForKey: @"rep"];
    NSRect r = [[info objectForKey: @"rect"] rectValue];
    if (!srcRep) return;
    int sw = (int)[srcRep pixelsWide];
    int sh = (int)[srcRep pixelsHigh];
    int rx = (int)r.origin.x, ry = (int)r.origin.y;
    int rw = (int)r.size.width, rh = (int)r.size.height;
    if (rx < 0) rx = 0;
    if (ry < 0) ry = 0;
    if (rx + rw > sw) rw = sw - rx;
    if (ry + rh > sh) rh = sh - ry;
    if (rw <= 0 || rh <= 0) return;

    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes: NULL
                      pixelsWide: rw
                      pixelsHigh: rh
                   bitsPerSample: 8
                 samplesPerPixel: 4
                        hasAlpha: YES
                        isPlanar: NO
                  colorSpaceName: NSCalibratedRGBColorSpace
                     bytesPerRow: rw * 4
                    bitsPerPixel: 32] autorelease];
    unsigned char *src = [srcRep bitmapData];
    unsigned char *dst = [rep bitmapData];
    int y;
    for (y = 0; y < rh; y++) {
        memcpy(dst + y * rw * 4, src + ((ry + y) * sw + rx) * 4, (size_t)(rw * 4));
    }
    [self saveScreenshotRep: rep];
}

- (void) startRegionScreenshot
{
    Display *xdpy = XOpenDisplay(NULL);
    if (!xdpy) return;
    int scr = DefaultScreen(xdpy);
    Window root = RootWindow(xdpy, scr);

    Cursor cross = XCreateFontCursor(xdpy, XC_crosshair);
    if (XGrabPointer(xdpy, root, False,
                     ButtonPressMask | ButtonReleaseMask | PointerMotionMask,
                     GrabModeAsync, GrabModeAsync, root, cross, CurrentTime) != GrabSuccess) {
        XFreeCursor(xdpy, cross);
        XCloseDisplay(xdpy);
        return;
    }
    XGrabKeyboard(xdpy, root, False, GrabModeAsync, GrabModeAsync, CurrentTime);

    XGCValues gcv;
    gcv.function = GXxor;
    gcv.foreground = WhitePixel(xdpy, scr) ^ BlackPixel(xdpy, scr);
    if (gcv.foreground == 0) gcv.foreground = 0xFFFFFF;
    gcv.line_width = 2;
    gcv.subwindow_mode = IncludeInferiors;
    GC gc = XCreateGC(xdpy, root, GCFunction | GCForeground | GCLineWidth | GCSubwindowMode, &gcv);

    BOOL dragging = NO, drawn = NO, cancelled = NO, done = NO;
    int sx = 0, sy = 0, cx = 0, cy = 0;
    int lx = 0, ly = 0, lw = 0, lh = 0;

    while (!done && !cancelled) {
        XEvent ev;
        XNextEvent(xdpy, &ev);
        if (ev.type == KeyPress) {
            KeySym ks = XLookupKeysym(&ev.xkey, 0);
            if (ks == XK_Escape) cancelled = YES;
        } else if (ev.type == ButtonPress) {
            if (ev.xbutton.button == Button3) {
                cancelled = YES;
            } else if (ev.xbutton.button == Button1) {
                dragging = YES;
                sx = cx = ev.xbutton.x_root;
                sy = cy = ev.xbutton.y_root;
            }
        } else if (ev.type == MotionNotify && dragging) {
            if (drawn && lw > 0 && lh > 0) {
                XDrawRectangle(xdpy, root, gc, lx, ly, (unsigned int)lw, (unsigned int)lh);
                drawn = NO;
            }
            cx = ev.xmotion.x_root;
            cy = ev.xmotion.y_root;
            lx = sx < cx ? sx : cx;
            ly = sy < cy ? sy : cy;
            lw = abs(cx - sx);
            lh = abs(cy - sy);
            if (lw > 0 && lh > 0) {
                XDrawRectangle(xdpy, root, gc, lx, ly, (unsigned int)lw, (unsigned int)lh);
                drawn = YES;
            }
            XFlush(xdpy);
        } else if (ev.type == ButtonRelease && dragging && ev.xbutton.button == Button1) {
            cx = ev.xbutton.x_root;
            cy = ev.xbutton.y_root;
            done = YES;
        }
    }

    if (drawn && lw > 0 && lh > 0) {
        XDrawRectangle(xdpy, root, gc, lx, ly, (unsigned int)lw, (unsigned int)lh);
    }
    XFreeGC(xdpy, gc);
    XUngrabKeyboard(xdpy, CurrentTime);
    XUngrabPointer(xdpy, CurrentTime);
    XFreeCursor(xdpy, cross);
    XSync(xdpy, False);

    if (!cancelled) {
        int rx = sx < cx ? sx : cx;
        int ry = sy < cy ? sy : cy;
        int rw = abs(cx - sx);
        int rh = abs(cy - sy);
        int sw = DisplayWidth(xdpy, scr);
        int sh = DisplayHeight(xdpy, scr);
        if (rx < 0) rx = 0;
        if (ry < 0) ry = 0;
        if (rx + rw > sw) rw = sw - rx;
        if (ry + rh > sh) rh = sh - ry;
        if (rw >= 8 && rh >= 8) {
            XImage *img = XGetImage(xdpy, root, rx, ry, (unsigned int)rw, (unsigned int)rh, AllPlanes, ZPixmap);
            if (img) {
                NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
                    initWithBitmapDataPlanes: NULL
                                  pixelsWide: rw
                                  pixelsHigh: rh
                               bitsPerSample: 8
                             samplesPerPixel: 4
                                    hasAlpha: YES
                                    isPlanar: NO
                              colorSpaceName: NSCalibratedRGBColorSpace
                                 bytesPerRow: rw * 4
                                bitsPerPixel: 32] autorelease];
                unsigned char *dst = [rep bitmapData];
                unsigned long rm = img->red_mask   ? img->red_mask   : 0x00FF0000UL;
                unsigned long gm = img->green_mask ? img->green_mask : 0x0000FF00UL;
                unsigned long bm = img->blue_mask  ? img->blue_mask  : 0x000000FFUL;
                int x, y;
                for (y = 0; y < rh; y++) {
                    for (x = 0; x < rw; x++) {
                        unsigned long px = XGetPixel(img, x, y);
                        unsigned char *d = dst + (y * rw + x) * 4;
                        d[0] = puntaXMaskExtract8(px, rm);
                        d[1] = puntaXMaskExtract8(px, gm);
                        d[2] = puntaXMaskExtract8(px, bm);
                        d[3] = 255;
                    }
                }
                XDestroyImage(img);
                XCloseDisplay(xdpy);
                [self saveScreenshotRep: rep];
                return;
            }
        }
    }
    XCloseDisplay(xdpy);
}

- (void) takeScreenshotToDesktop
{
    [self saveScreenshotRep: [self captureFullScreenRep]];
}

- (void) onUnlockAttempt: (id)sender
{
    static int lockFailCount = 0;
    static time_t lockBlockedUntil = 0;
    time_t now = time(NULL);
    if (now < lockBlockedUntil) {
        long rem = (long)(lockBlockedUntil - now);
        [lockErrLabel setStringValue: [NSString stringWithFormat: @"Too many attempts. Try again in %lds.", rem]];
        [lockPassField setStringValue: @""];
        return;
    }

    NSString *entered = [lockPassField stringValue] ? [lockPassField stringValue] : @"";
    NSString *userName = NSUserName();
    const char *cuser = [userName UTF8String];
    const char *cpass = [entered UTF8String];
    BOOL ok = NO;

    if (geteuid() == 0) {
        struct spwd *sp = getspnam(cuser);
        if (sp && sp->sp_pwdp && sp->sp_pwdp[0] != '\0' &&
            sp->sp_pwdp[0] != '*' && sp->sp_pwdp[0] != '!') {
            char *enc = crypt(cpass, sp->sp_pwdp);
            if (enc && strcmp(enc, sp->sp_pwdp) == 0) {
                ok = YES;
            }
        }
    } else {
        const char *chkpwd = (access("/sbin/unix_chkpwd", X_OK) == 0)
            ? "/sbin/unix_chkpwd" : "/usr/bin/unix_chkpwd";
        int pfd[2];
        if (pipe(pfd) == 0) {
            pid_t pid = fork();
            if (pid == 0) {
                close(pfd[1]);
                dup2(pfd[0], STDIN_FILENO);
                close(pfd[0]);
                execl(chkpwd, "unix_chkpwd", cuser, "nonull", (char *)NULL);
                _exit(127);
            } else if (pid > 0) {
                close(pfd[0]);
                size_t len = strlen(cpass);
                if (len > 0) write(pfd[1], cpass, len);
                write(pfd[1], "\0", 1);
                close(pfd[1]);
                int st = 0;
                if (waitpid(pid, &st, 0) > 0 && WIFEXITED(st) && WEXITSTATUS(st) == 0) {
                    ok = YES;
                }
            } else {
                close(pfd[0]);
                close(pfd[1]);
            }
        }
    }

    if (ok) {
        lockFailCount = 0;
        lockBlockedUntil = 0;
        puntaClearAllRuntimeLockMarkers();
        [self _sendWMLockCommandEngage: NO markerOk: NO awaitAckMs: 250];
        lockEngaged = NO;
        lockStateDegraded = NO;
        lockSecretToken = 0;
        [lockWin orderOut: nil];
        RELEASE(lockWin);
        lockWin = nil;
        lockPassField = nil;
        lockErrLabel = nil;
    } else {
        lockFailCount++;
        if (lockFailCount >= 5) {
            lockBlockedUntil = time(NULL) + 15;
            lockFailCount = 0;
            [lockErrLabel setStringValue: PUNTAL(@"Too many failed attempts. Locked for 15s.", @"Too many failed attempts. Locked for 15s.")];
        } else {
            [lockErrLabel setStringValue: PUNTAL(@"Incorrect password. Try again.", @"Incorrect password. Try again.")];
        }
        [lockPassField setStringValue: @""];
    }
}

- (unsigned long) _generateLockToken
{
    unsigned long tok = 0;
    FILE *ur = fopen("/dev/urandom", "rb");
    if (ur) {
        if (fread(&tok, sizeof(tok), 1, ur) != 1) tok = 0;
        fclose(ur);
    }
    if (tok == 0) {
        tok = ((unsigned long)getpid() << 16) ^ (unsigned long)time(NULL) ^ 0xA5A5A5UL;
    }
    /* Keep within signed 32-bit positive range for XClientMessageEvent data.l[3] compatibility */
    tok &= 0x7FFFFFFFUL;
    if (tok == 0) tok = 1UL;
    return tok;
}

- (BOOL) _sendWMLockCommandEngage: (BOOL)engage markerOk: (BOOL)markerOk awaitAckMs: (int)waitMs
{
    Display *dpy = XOpenDisplay(NULL);
    if (!dpy) return NO;
    Window root = DefaultRootWindow(dpy);
    Atom cmdAtom = XInternAtom(dpy, "_PUNTA_LOCK_CMD", False);
    Atom ackAtom = XInternAtom(dpy, "_PUNTA_LOCK_WM_ACK", False);
    if (cmdAtom == None) {
        XCloseDisplay(dpy);
        return NO;
    }
    XEvent ev;
    memset(&ev, 0, sizeof(ev));
    ev.xclient.type = ClientMessage;
    ev.xclient.window = root;
    ev.xclient.message_type = cmdAtom;
    ev.xclient.format = 32;
    ev.xclient.data.l[0] = engage ? 1 : 0;
    ev.xclient.data.l[1] = (long)lockEpoch;
    ev.xclient.data.l[2] = markerOk ? 1 : 0;
    ev.xclient.data.l[3] = (long)lockSecretToken;
    XSendEvent(dpy, root, False, SubstructureRedirectMask | SubstructureNotifyMask, &ev);
    XSync(dpy, False);

    NSString *expectedPrefix = engage
        ? [NSString stringWithFormat: @"LOCKED:%lu:1", lockEpoch]
        : [NSString stringWithFormat: @"UNLOCKED:%lu", lockEpoch];
    BOOL fullOk = NO;
    int elapsed = 0;
    while (elapsed <= waitMs && ackAtom != None) {
        Atom actType = None;
        int actFmt = 0;
        unsigned long nitems = 0, bytesAfter = 0;
        unsigned char *data = NULL;
        if (XGetWindowProperty(dpy, root, ackAtom, 0, 32, False, XA_STRING,
                               &actType, &actFmt, &nitems, &bytesAfter, &data) == Success && data) {
            NSString *val = [NSString stringWithUTF8String: (const char *)data];
            XFree(data);
            if (val && [val isEqualToString: expectedPrefix]) {
                fullOk = YES;
                break;
            }
            if (val && engage && [val hasPrefix: [NSString stringWithFormat: @"DEGRADED:%lu:", lockEpoch]]) {
                fullOk = NO;
                break;
            }
        }
        if (elapsed >= waitMs) break;
        usleep(25000);
        elapsed += 25;
    }
    XCloseDisplay(dpy);
    return fullOk;
}

- (void) showLockScreen
{
    if (lockWin && [lockWin isVisible]) return;
    [self closeDropdownsFromLevel: 0];

    lockEngaged = YES;
    lockEpoch++;
    if (lockSecretToken == 0) lockSecretToken = [self _generateLockToken];
    int merr = 0;
    BOOL markerOk = puntaWriteRuntimeLockMarker(&merr);
    BOOL wmFullOk = [self _sendWMLockCommandEngage: YES markerOk: markerOk awaitAckMs: 400];
    lockStateDegraded = (!markerOk || !wmFullOk);
    if (lockStateDegraded) {
        puntaLog(@"PuntaMenuServer", @"WARNING: Screen lock engaged in DEGRADED state (markerOk=%d errno=%d wmAckOk=%d)",
                 (int)markerOk, merr, (int)wmFullOk);
    }

    NSRect vsr = puntaVirtualScreenFrame();
    NSRect sr = puntaLiveScreenFrame();
    lockWin = [[NSWindow alloc]
        initWithContentRect: vsr
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [lockWin setLevel: NSMainMenuWindowLevel + 10];
    [lockWin setBackgroundColor: [NSColor colorWithCalibratedRed: 0.22 green: 0.30 blue: 0.38 alpha: 1.0]];

    NSView *cv = [lockWin contentView];
    CGFloat bw = 370.0, bh = 212.0;
    CGFloat cardX = (sr.origin.x - vsr.origin.x) + (sr.size.width - bw) / 2.0;
    CGFloat cardY = (sr.origin.y - vsr.origin.y) + (sr.size.height - bh) / 2.0;
    NSBox *card = [[[NSBox alloc] initWithFrame: NSMakeRect(cardX, cardY, bw, bh)] autorelease];
    [card setTitle: PUNTAL(@"Punta — Screen Locked", @"Punta — Screen Locked")];
    NSView *bv = [card contentView];

    NSTextField *badge = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 144, bw - 48, 24)] autorelease];
    [badge setStringValue: PUNTAL(@"Punta Security", @"Punta Security")];
    [badge setFont: [NSFont boldSystemFontOfSize: 13.5]];
    [badge setTextColor: [NSColor colorWithCalibratedRed: 0.16 green: 0.34 blue: 0.58 alpha: 1.0]];
    [badge setBezeled: NO]; [badge setDrawsBackground: NO]; [badge setEditable: NO];

    NSTextField *lbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 114, bw - 48, 20)] autorelease];
    [lbl setStringValue: [NSString stringWithFormat: @"Account: %@  —  Enter password to unlock:", NSUserName()]];
    [lbl setFont: [NSFont systemFontOfSize: 11.5]];
    [lbl setBezeled: NO]; [lbl setDrawsBackground: NO]; [lbl setEditable: NO];

    lockPassField = [[[NSSecureTextField alloc] initWithFrame: NSMakeRect(16, 78, bw - 48, 26)] autorelease];
    [lockPassField setTarget: self];
    [lockPassField setAction: @selector(onUnlockAttempt:)];

    lockErrLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 38, bw - 48, 34)] autorelease];
    [lockErrLabel setTextColor: [NSColor colorWithCalibratedRed: 0.80 green: 0.12 blue: 0.12 alpha: 1.0]];
    [lockErrLabel setBezeled: NO]; [lockErrLabel setDrawsBackground: NO]; [lockErrLabel setEditable: NO];
    [lockErrLabel setFont: [NSFont systemFontOfSize: 10.0]];
    [[lockErrLabel cell] setWraps: YES];
    if (lockStateDegraded) {
        [lockErrLabel setStringValue: PUNTAL(@"LockStateDegradedMsg", @"Warning: lock state could not be fully synchronized. Keep screen locked until resolved.")];
    }

    NSButton *unlockBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(bw - 122, 12, 90, 28)] autorelease];
    [unlockBtn setTitle: PUNTAL(@"Unlock", @"Unlock")];
    [unlockBtn setKeyEquivalent: @"\r"];
    [unlockBtn setTarget: self]; [unlockBtn setAction: @selector(onUnlockAttempt:)];

    [bv addSubview: badge];
    [bv addSubview: lbl];
    [bv addSubview: lockPassField];
    [bv addSubview: lockErrLabel];
    [bv addSubview: unlockBtn];
    [cv addSubview: card];

    [NSApp activateIgnoringOtherApps: YES];
    [lockWin makeKeyAndOrderFront: nil];
    [lockWin makeFirstResponder: lockPassField];
}

static NSArray *puntaOpenUserAppList(void)
{
    NSMutableArray *res = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    Display *dpy = XOpenDisplay(NULL);
    if (!dpy) return res;

    Atom prop = XInternAtom(dpy, "_NET_CLIENT_LIST", False);
    Atom actualType;
    int actualFormat;
    unsigned long nitems = 0, bytesAfter = 0;
    unsigned char *data = NULL;
    if (XGetWindowProperty(dpy, DefaultRootWindow(dpy), prop, 0, 1024, False, XA_WINDOW,
                           &actualType, &actualFormat, &nitems, &bytesAfter, &data) == Success && data) {
        Window *wins = (Window *)data;
        unsigned long i;
        for (i = 0; i < nitems; i++) {
            XClassHint ch;
            if (XGetClassHint(dpy, wins[i], &ch)) {
                NSString *rname = ch.res_name  ? [NSString stringWithUTF8String: ch.res_name]  : nil;
                NSString *rcls  = ch.res_class ? [NSString stringWithUTF8String: ch.res_class] : nil;
                NSString *cname = (rname && [rname length] > 0) ? rname : rcls;
                if (ch.res_name) XFree(ch.res_name);
                if (ch.res_class) XFree(ch.res_class);
                if (cname && [cname length] > 0 &&
                    ![cname isEqualToString: @"MenuServer"] &&
                    ![cname isEqualToString: @"Dock"] &&
                    ![cname isEqualToString: @"Lighthouse"] &&
                    ![cname isEqualToString: @"Settings"] &&
                    ![cname isEqualToString: @"Activity"] &&
                    ![cname isEqualToString: @"Software"] &&
                    ![cname isEqualToString: @"Calendar"] &&
                    ![cname isEqualToString: @"PuntaMenuServer"] &&
                    ![cname isEqualToString: @"PuntaDock"] &&
                    ![cname isEqualToString: @"PuntaFinder"] &&
                    ![cname isEqualToString: @"puntawm"] &&
                    ![cname isEqualToString: @"GNUstep"] &&
                    ![seen containsObject: cname]) {
                    [seen addObject: cname];
                    [res addObject: cname];
                }
            }
        }
        XFree(data);
    }
    XCloseDisplay(dpy);

    /* Fallback: yalnızca kaydedilmemiş çalışma barındırabilecek kullanıcı uygulamalarını kontrol et */
    NSArray *knownApps = [NSArray arrayWithObjects:
        @"Notes", @"Screenshot", @"Web", @"Terminal",
        @"Preview", @"Archive", nil];
    NSUInteger k;
    uid_t uid = getuid();
    for (k = 0; k < [knownApps count]; k++) {
        NSString *aname = [knownApps objectAtIndex: k];
        if ([seen containsObject: aname]) continue;
        NSString *cmd = [NSString stringWithFormat: @"pgrep -u %u -x %@ >/dev/null 2>&1", (unsigned int)uid, aname];
        if (system([cmd UTF8String]) == 0) {
            [seen addObject: aname];
            [res addObject: aname];
        }
    }
    return res;
}

static void puntaSendGracefulCloseToApps(void)
{
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaGracefulTerminate"
                      object: nil];

    Display *dpy = XOpenDisplay(NULL);
    if (!dpy) return;
    Atom prop = XInternAtom(dpy, "_NET_CLIENT_LIST", False);
    Atom wmProt = XInternAtom(dpy, "WM_PROTOCOLS", False);
    Atom wmDel = XInternAtom(dpy, "WM_DELETE_WINDOW", False);
    Atom actualType;
    int actualFormat;
    unsigned long nitems = 0, bytesAfter = 0;
    unsigned char *data = NULL;
    if (XGetWindowProperty(dpy, DefaultRootWindow(dpy), prop, 0, 1024, False, XA_WINDOW,
                           &actualType, &actualFormat, &nitems, &bytesAfter, &data) == Success && data) {
        Window *wins = (Window *)data;
        unsigned long i;
        for (i = 0; i < nitems; i++) {
            XClassHint ch;
            BOOL isUserApp = NO;
            if (XGetClassHint(dpy, wins[i], &ch)) {
                NSString *rname = ch.res_name  ? [NSString stringWithUTF8String: ch.res_name]  : nil;
                NSString *rcls  = ch.res_class ? [NSString stringWithUTF8String: ch.res_class] : nil;
                NSString *cname = (rname && [rname length] > 0) ? rname : rcls;
                if (ch.res_name) XFree(ch.res_name);
                if (ch.res_class) XFree(ch.res_class);
                if (cname && ![cname isEqualToString: @"MenuServer"] &&
                    ![cname isEqualToString: @"Dock"] &&
                    ![cname isEqualToString: @"Lighthouse"] &&
                    ![cname isEqualToString: @"Notes"] &&
                    ![cname isEqualToString: @"Screenshot"] &&
                    ![cname isEqualToString: @"PuntaMenuServer"] &&
                    ![cname isEqualToString: @"PuntaDock"] &&
                    ![cname isEqualToString: @"PuntaFinder"] &&
                    ![cname isEqualToString: @"puntawm"] &&
                    ![cname isEqualToString: @"GNUstep"]) {
                    isUserApp = YES;
                }
            }
            if (isUserApp) {
                XEvent ev;
                memset(&ev, 0, sizeof(ev));
                ev.xclient.type = ClientMessage;
                ev.xclient.window = wins[i];
                ev.xclient.message_type = wmProt;
                ev.xclient.format = 32;
                ev.xclient.data.l[0] = (long)wmDel;
                ev.xclient.data.l[1] = CurrentTime;
                XSendEvent(dpy, wins[i], False, NoEventMask, &ev);
            }
        }
        XFree(data);
    }
    XFlush(dpy);
    XCloseDisplay(dpy);
}

- (void) onPowerLogOut: (id)sender
{
    system("pkill -u $(id -u) puntawm >/dev/null 2>&1");
}

- (void) onPowerRestart: (id)sender
{
    int rc = system("systemctl reboot --no-ask-password >/dev/null 2>&1 || sudo -n systemctl reboot >/dev/null 2>&1 || SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A systemctl reboot >/dev/null 2>&1");
    if (rc != 0) {
        [self showToastTitle: @"Restart Failed"
                     message: @"Authorization required."];
    }
}

- (void) onPowerShutDown: (id)sender
{
    int rc = system("systemctl poweroff --no-ask-password >/dev/null 2>&1 || sudo -n systemctl poweroff >/dev/null 2>&1 || SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A systemctl poweroff >/dev/null 2>&1");
    if (rc != 0) {
        [self showToastTitle: @"Shut Down Failed"
                     message: @"Authorization required."];
    }
}

- (void) onCopyClipItem: (id)sender
{
    NSInteger idx = [clipPopup indexOfSelectedItem];
    if (idx >= 0 && idx < (NSInteger)[clipHistory count]) {
        NSDictionary *entry = [clipHistory objectAtIndex: (NSUInteger)idx];
        NSString *tp = [entry objectForKey: @"type"];
        NSData *raw = [entry objectForKey: @"data"];
        NSPasteboard *pb = [NSPasteboard generalPasteboard];
        if (tp && raw) {
            [pb declareTypes: [NSArray arrayWithObject: tp] owner: nil];
            [pb setData: raw forType: tp];
        }
        [clipWin orderOut: nil];
    }
}

- (void) _captureClipboardNow
{
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    NSInteger cc = [pb changeCount];
    NSArray *types = [pb types];
    if (!types || [types count] == 0) return;

    NSString *chosenType = nil;
    NSData *chosenData = nil;
    NSString *label = nil;

    NSArray *textTypes = [NSArray arrayWithObjects:
        NSStringPboardType, @"public.utf8-plain-text", @"UTF8_STRING", @"STRING", @"TEXT", nil];
    NSUInteger ti;
    for (ti = 0; ti < [textTypes count]; ti++) {
        NSString *t = [textTypes objectAtIndex: ti];
        if ([types containsObject: t]) {
            NSString *s = [pb stringForType: t];
            if (s && [s length] > 0) {
                chosenType = t;
                chosenData = [pb dataForType: t];
                if (!chosenData) chosenData = [s dataUsingEncoding: NSUTF8StringEncoding];
                label = s;
                break;
            }
        }
    }

    if (!chosenData && [types containsObject: NSFilenamesPboardType]) {
        NSArray *files = [pb propertyListForType: NSFilenamesPboardType];
        NSData *d = [pb dataForType: NSFilenamesPboardType];
        if (files && [files count] > 0 && d) {
            chosenType = NSFilenamesPboardType;
            chosenData = d;
            label = [NSString stringWithFormat: @"[Files %lu] %@",
                     (unsigned long)[files count], [files componentsJoinedByString: @", "]];
        }
    }

    if (!chosenData) {
        for (ti = 0; ti < [types count]; ti++) {
            NSString *t = [types objectAtIndex: ti];
            NSData *d = [pb dataForType: t];
            if (d && [d length] > 0) {
                chosenType = t;
                chosenData = d;
                if ([t rangeOfString: @"image" options: NSCaseInsensitiveSearch].location != NSNotFound ||
                    [t isEqualToString: NSTIFFPboardType] || [t isEqualToString: @"public.tiff"] || [t isEqualToString: @"public.png"]) {
                    label = [NSString stringWithFormat: @"[Image: %@, %lu B]", t, (unsigned long)[d length]];
                } else {
                    NSString *asStr = [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
                    label = (asStr && [asStr length] > 0)
                        ? asStr
                        : [NSString stringWithFormat: @"[%@: %lu B]", t, (unsigned long)[d length]];
                }
                break;
            }
        }
    }

    if (!chosenType || !chosenData || !label) return;
    if (!clipHistory) clipHistory = [[NSMutableArray alloc] init];

    BOOL isDupTop = ([clipHistory count] > 0 &&
                     [[[clipHistory objectAtIndex: 0] objectForKey: @"data"] isEqualToData: chosenData] &&
                     [[[clipHistory objectAtIndex: 0] objectForKey: @"type"] isEqualToString: chosenType]);
    if (cc != lastPbCount || !isDupTop) {
        lastPbCount = cc;
        NSUInteger k;
        for (k = [clipHistory count]; k > 0; k--) {
            NSDictionary *ex = [clipHistory objectAtIndex: k - 1];
            if ([[ex objectForKey: @"data"] isEqualToData: chosenData] &&
                [[ex objectForKey: @"type"] isEqualToString: chosenType]) {
                [clipHistory removeObjectAtIndex: k - 1];
            }
        }
        [clipHistory insertObject: [NSDictionary dictionaryWithObjectsAndKeys:
            label, @"label", chosenType, @"type", chosenData, @"data", nil] atIndex: 0];
        if ([clipHistory count] > 15) [clipHistory removeLastObject];
    }
}

- (void) showClipboardHistory
{
    if (!clipHistory) clipHistory = [[NSMutableArray alloc] init];
    [self _captureClipboardNow];
    if (clipWin) {
        [clipWin orderOut: nil];
        RELEASE(clipWin);
        clipWin = nil;
        clipPopup = nil;
    }
    {
        NSRect sr = puntaLiveScreenFrame();
        CGFloat w = 400.0, h = 130.0;
        clipWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - h / 2.0, w, h)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [clipWin setTitle: PUNTAL(@"Clipboard History", @"Clipboard History")];
        [clipWin setReleasedWhenClosed: NO];
        NSView *cv = [clipWin contentView];

        clipPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(16, 66, w - 32, 26) pullsDown: NO] autorelease];
        [cv addSubview: clipPopup];

        NSButton *cpBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 136, 16, 120, 26)] autorelease];
        [cpBtn setTitle: PUNTAL(@"Copy Selected", @"Copy Selected")];
        [cpBtn setTarget: self]; [cpBtn setAction: @selector(onCopyClipItem:)];
        [cv addSubview: cpBtn];
    }
    [clipPopup removeAllItems];
    if ([clipHistory count] == 0) {
        [clipPopup addItemWithTitle: PUNTAL(@"(Clipboard history is empty)", @"(Clipboard history is empty)")];
    } else {
        NSUInteger i;
        for (i = 0; i < [clipHistory count]; i++) {
            NSString *s = [[clipHistory objectAtIndex: i] objectForKey: @"label"];
            if (!s) s = @"(Item)";
            NSString *disp = [[s stringByReplacingOccurrencesOfString: @"\n" withString: @" "] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
            if ([disp length] > 56) disp = [[disp substringToIndex: 56] stringByAppendingString: @"..."];
            [clipPopup addItemWithTitle: disp];
        }
    }
    [NSApp activateIgnoringOtherApps: YES];
    [clipWin makeKeyAndOrderFront: nil];
    [clipWin orderFrontRegardless];
}

- (void) onConfirmPowerCancel: (id)sender
{
    if (confirmWin) [confirmWin orderOut: nil];
}

- (void) onDlgLogOut: (id)sender   { [self confirmPowerAction: @"logout"]; }
- (void) onDlgRestart: (id)sender  { [self confirmPowerAction: @"restart"]; }
- (void) onDlgShutDown: (id)sender { [self confirmPowerAction: @"shutdown"]; }

- (void) _executePendingPowerAction: (NSString *)act
{
    if ([act isEqualToString: @"restart"]) {
        [self onPowerRestart: nil];
    } else if ([act isEqualToString: @"shutdown"]) {
        [self onPowerShutDown: nil];
    } else {
        [self onPowerLogOut: nil];
    }
}

- (void) _onPowerWaitTick: (NSTimer *)t
{
    NSArray *openApps = puntaOpenUserAppList();
    if ([openApps count] == 0) {
        [powerWaitTimer invalidate];
        powerWaitTimer = nil;
        NSString *act = [[pendingPowerAction copy] autorelease];
        [self _executePendingPowerAction: act];
        return;
    }
    powerWaitTicks++;
    if (powerWaitTicks >= 30) { /* 15 sn sonra hala açık uygulama varsa (Cancel edilmiş) iptal et */
        [powerWaitTimer invalidate];
        powerWaitTimer = nil;
        [self showToastTitle: @"Action Cancelled"
                     message: [NSString stringWithFormat: @"%@ prevented shutdown/restart (unsaved changes).",
                               [openApps componentsJoinedByString: @", "]]];
    }
}

- (void) onConfirmPowerProceed: (id)sender
{
    if (confirmWin) [confirmWin orderOut: nil];
    NSString *act = [[pendingPowerAction copy] autorelease];
    NSArray *openApps = puntaOpenUserAppList();
    if ([openApps count] > 0) {
        puntaSendGracefulCloseToApps();
        powerWaitTicks = 0;
        if (powerWaitTimer) [powerWaitTimer invalidate];
        powerWaitTimer = [NSTimer scheduledTimerWithTimeInterval: 0.5
                                                          target: self
                                                        selector: @selector(_onPowerWaitTick:)
                                                        userInfo: nil
                                                         repeats: YES];
        return;
    }
    [self _executePendingPowerAction: act];
}

- (void) onConfirmPowerForce: (id)sender
{
    if (confirmWin) [confirmWin orderOut: nil];
    if (powerWaitTimer) {
        [powerWaitTimer invalidate];
        powerWaitTimer = nil;
    }
    NSArray *openApps = puntaOpenUserAppList();
    uid_t uid = getuid();
    NSUInteger i;
    for (i = 0; i < [openApps count]; i++) {
        NSString *aname = [openApps objectAtIndex: i];
        NSString *cmd = [NSString stringWithFormat: @"pkill -9 -u %u -x %@ >/dev/null 2>&1",
            (unsigned int)uid, puntaShellQuote(aname)];
        system([cmd UTF8String]);
    }
    NSString *act = [[pendingPowerAction copy] autorelease];
    [self _executePendingPowerAction: act];
}

- (void) confirmPowerAction: (NSString *)kind
{
    if (confirmWin) {
        [confirmWin orderOut: nil];
        RELEASE(confirmWin);
        confirmWin = nil;
    }
    ASSIGN(pendingPowerAction, kind);

    NSString *title = PUNTAL(@"Punta Session", @"Punta Session");
    NSString *msg   = PUNTAL(@"Are you sure you want to log out?", @"Are you sure you want to log out?");
    NSString *okBtn = PUNTAL(@"Log Out", @"Log Out");

    if ([kind isEqualToString: @"restart"]) {
        title = PUNTAL(@"Restart Computer", @"Restart Computer");
        msg   = PUNTAL(@"Are you sure you want to restart the computer?", @"Are you sure you want to restart the computer?");
        okBtn = PUNTAL(@"Restart", @"Restart");
    } else if ([kind isEqualToString: @"shutdown"]) {
        title = PUNTAL(@"Shut Down Computer", @"Shut Down Computer");
        msg   = PUNTAL(@"Are you sure you want to shut down the computer?", @"Are you sure you want to shut down the computer?");
        okBtn = PUNTAL(@"Shut Down", @"Shut Down");
    }

    NSArray *openApps = puntaOpenUserAppList();
    if ([openApps count] > 0) {
        msg = [NSString stringWithFormat:
            @"%@\n\nOpen apps (%@) may have unsaved work. You will be prompted to save changes.",
            msg, [openApps componentsJoinedByString: @", "]];
    }

    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = ([openApps count] > 0) ? 436.0 : 400.0;
    CGFloat h = ([openApps count] > 0) ? 156.0 : 116.0;
    confirmWin = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - h / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [confirmWin setTitle: title];
    [confirmWin setReleasedWhenClosed: NO];
    [confirmWin setLevel: NSFloatingWindowLevel];

    NSView *cv = [confirmWin contentView];
    NSTextField *lbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 52, w - 40, h - 66)] autorelease];
    [lbl setStringValue: msg];
    [lbl setFont: [NSFont boldSystemFontOfSize: 12.0]];
    [lbl setBezeled: NO]; [lbl setDrawsBackground: NO]; [lbl setEditable: NO];
    [lbl setBackgroundColor: [NSColor clearColor]];
    [cv addSubview: lbl];

    if ([openApps count] > 0) {
        NSButton *bForce = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 16, 128, 26)] autorelease];
        [bForce setTitle: PUNTAL(@"Force Close", @"Force Close")];
        [bForce setTarget: self]; [bForce setAction: @selector(onConfirmPowerForce:)];
        [cv addSubview: bForce];
    }

    NSButton *bCancel = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 196, 16, 84, 26)] autorelease];
    [bCancel setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [bCancel setKeyEquivalent: @"\033"];
    [bCancel setTarget: self]; [bCancel setAction: @selector(onConfirmPowerCancel:)];
    [cv addSubview: bCancel];

    NSButton *bOk = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 104, 16, 88, 26)] autorelease];
    [bOk setTitle: okBtn];
    [bOk setKeyEquivalent: @"\r"];
    [bOk setTarget: self]; [bOk setAction: @selector(onConfirmPowerProceed:)];
    [cv addSubview: bOk];

    [NSApp activateIgnoringOtherApps: YES];
    [confirmWin makeKeyAndOrderFront: nil];
}

- (void) showPowerDialog
{
    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 380.0, h = 136.0;
    NSWindow *pw = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - h / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [pw setTitle: PUNTAL(@"Punta Session", @"Punta Session")];
    [pw setReleasedWhenClosed: YES];
    NSView *cv = [pw contentView];

    NSTextField *lbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, h - 54, w - 40, 34)] autorelease];
    [lbl setStringValue: PUNTAL(@"Are you sure you want to leave Punta?", @"Are you sure you want to leave Punta?")];
    [lbl setFont: [NSFont boldSystemFontOfSize: 12.0]];
    [lbl setBezeled: NO]; [lbl setDrawsBackground: NO]; [lbl setEditable: NO];
    [lbl setBackgroundColor: [NSColor clearColor]];
    [cv addSubview: lbl];

    NSButton *bCancel = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 16, 78, 26)] autorelease];
    [bCancel setTitle: PUNTAL(@"Cancel", @"Cancel")]; [bCancel setTarget: pw]; [bCancel setAction: @selector(performClose:)];

    NSButton *bOut = [[[NSButton alloc] initWithFrame: NSMakeRect(104, 16, 78, 26)] autorelease];
    [bOut setTitle: PUNTAL(@"Log Out", @"Log Out")]; [bOut setTarget: self]; [bOut setAction: @selector(onDlgLogOut:)];

    NSButton *bReb = [[[NSButton alloc] initWithFrame: NSMakeRect(192, 16, 78, 26)] autorelease];
    [bReb setTitle: PUNTAL(@"Restart", @"Restart")]; [bReb setTarget: self]; [bReb setAction: @selector(onDlgRestart:)];

    NSButton *bOff = [[[NSButton alloc] initWithFrame: NSMakeRect(280, 16, 84, 26)] autorelease];
    [bOff setTitle: PUNTAL(@"Shut Down", @"Shut Down")]; [bOff setTarget: self]; [bOff setAction: @selector(onDlgShutDown:)];

    [cv addSubview: bCancel];
    [cv addSubview: bOut];
    [cv addSubview: bReb];
    [cv addSubview: bOff];
    [pw makeKeyAndOrderFront: nil];
}

static int gActiveToastCount = 0;

- (void) _closeToastWin: (NSWindow *)tw
{
    if (gActiveToastCount > 0) gActiveToastCount--;
    [tw close];
}

- (void) showToastTitle: (NSString *)title message: (NSString *)msg
{
    if (!notifHistory) notifHistory = [[NSMutableArray alloc] init];
    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    [df setDateFormat: @"HH:mm"];
    [notifHistory insertObject: [NSDictionary dictionaryWithObjectsAndKeys:
        (title ? title : @"Punta OS"), @"title",
        (msg ? msg : @""), @"message",
        [df stringFromDate: [NSDate date]], @"time", nil] atIndex: 0];
    if ([notifHistory count] > 25) [notifHistory removeLastObject];

    if ([[NSUserDefaults standardUserDefaults] boolForKey: @"PuntaDoNotDisturb"]) {
        return;
    }
    /* Tam ekranda otomatik Rahatsız Etme (Auto-DND): geçmişe kaydedildi, popup bastırılır */
    NSString *rtDir = puntaRuntimeDir();
    NSString *fsFlag = rtDir ? [rtDir stringByAppendingPathComponent: @"fullscreen_active"] : nil;
    if (fsFlag && [[NSFileManager defaultManager] fileExistsAtPath: fsFlag]) {
        return;
    }

    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 290.0, h = 60.0;
    CGFloat y = NSMaxY(sr) - BAR_HEIGHT - h - 10.0 - (CGFloat)gActiveToastCount * (h + 8.0);
    if (y < NSMinY(sr) + 60.0) { gActiveToastCount = 0; y = NSMaxY(sr) - BAR_HEIGHT - h - 10.0; }
    gActiveToastCount++;

    NSWindow *tw = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(NSMaxX(sr) - w - 12.0, y, w, h)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [tw setLevel: NSMainMenuWindowLevel + 5];
    [tw setReleasedWhenClosed: YES];
    PuntaToastView *cv = [[[PuntaToastView alloc] initWithFrame: NSMakeRect(0, 0, w, h)] autorelease];
    [tw setContentView: cv];

    NSTextField *tl = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, h - 24, w - 24, 18)] autorelease];
    [tl setStringValue: (title ? title : @"Punta OS")];
    [tl setFont: [NSFont boldSystemFontOfSize: 11.5]];
    [tl setBezeled: NO]; [tl setDrawsBackground: NO]; [tl setEditable: NO];

    NSTextField *ml = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 8, w - 24, 24)] autorelease];
    [ml setStringValue: (msg ? msg : @"")];
    [ml setFont: [NSFont systemFontOfSize: 10.5]];
    [ml setBezeled: NO]; [ml setDrawsBackground: NO]; [ml setEditable: NO];

    [cv addSubview: tl];
    [cv addSubview: ml];
    [tw orderFrontRegardless];
    [self performSelector: @selector(_closeToastWin:) withObject: tw afterDelay: 3.5];
}

- (void) _onShowNotification: (NSNotification *)notif
{
    NSDictionary *ui = [notif userInfo];
    if (ui && [ui objectForKey: @"title"]) {
        [self showToastTitle: [ui objectForKey: @"title"]
                     message: ([ui objectForKey: @"message"] ? [ui objectForKey: @"message"] : @"")];
        return;
    }
    NSString *raw = [notif object];
    if (!raw || ![raw isKindOfClass: [NSString class]]) return;
    NSArray *parts = [raw componentsSeparatedByString: @"|"];
    NSString *t = ([parts count] > 0) ? [parts objectAtIndex: 0] : @"Punta OS";
    NSString *m = ([parts count] > 1) ? [parts objectAtIndex: 1] : @"";
    [self showToastTitle: t message: m];
}

- (NSArray *) _findKeyPath: (NSString *)key inItems: (NSArray *)items prefix: (NSArray *)prefix
{
    if (!items) return nil;
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        NSDictionary *node = [items objectAtIndex: i];
        NSArray *path = [prefix arrayByAddingObject: [NSNumber numberWithUnsignedInteger: i]];
        NSString *k = [node objectForKey: @"key"];
        if (k && [[k lowercaseString] isEqualToString: [key lowercaseString]]) {
            return path;
        }
        NSArray *sub = [node objectForKey: @"submenu"];
        if (sub) {
            NSArray *found = [self _findKeyPath: key inItems: sub prefix: path];
            if (found) return found;
        }
    }
    return nil;
}

- (void) triggerShortcutKey: (NSString *)key
{
    if (!currentMenuTree || !activeClient || !key) return;
    NSArray *path = [self _findKeyPath: key inItems: currentMenuTree prefix: [NSArray array]];
    if (path) {
        [self _execRemotePath: path];
    }
}

- (void) showBarSettingsWindow
{
    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 360.0, h = 235.0;
    NSWindow *sw = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - h / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [sw setTitle: PUNTAL(@"Bar & Desktop Settings", @"Bar & Desktop Settings")];
    [sw setReleasedWhenClosed: YES];

    NSView *cv = [sw contentView];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];

    NSTextField *hdr1 = [[[NSTextField alloc] initWithFrame: NSMakeRect(18.0, h - 34.0, w - 36.0, 20.0)] autorelease];
    [hdr1 setStringValue: PUNTAL(@"Top Bar Clock", @"Top Bar Clock")];
    [hdr1 setFont: [NSFont boldSystemFontOfSize: 12.5]];
    [hdr1 setBezeled: NO]; [hdr1 setDrawsBackground: NO]; [hdr1 setEditable: NO];
    [cv addSubview: hdr1];

    NSButton *cbSec = [[[NSButton alloc] initWithFrame: NSMakeRect(22.0, h - 62.0, 260.0, 22.0)] autorelease];
    [cbSec setButtonType: NSSwitchButton];
    [cbSec setTitle: PUNTAL(@"Show Seconds (HH:MM:SS)", @"Show Seconds (HH:MM:SS)")];
    [cbSec setAlternateTitle: @"ShowSeconds"];
    [cbSec setState: [ud boolForKey: @"ShowSeconds"] ? NSOnState : NSOffState];
    [cbSec setTarget: self]; [cbSec setAction: @selector(onTogglePrefCheckbox:)];
    [cv addSubview: cbSec];

    NSButton *cbDate = [[[NSButton alloc] initWithFrame: NSMakeRect(22.0, h - 88.0, 260.0, 22.0)] autorelease];
    [cbDate setButtonType: NSSwitchButton];
    [cbDate setTitle: PUNTAL(@"Show Date (24 Nov)", @"Show Date (24 Nov)")];
    [cbDate setAlternateTitle: @"ShowDate"];
    [cbDate setState: [ud boolForKey: @"ShowDate"] ? NSOnState : NSOffState];
    [cbDate setTarget: self]; [cbDate setAction: @selector(onTogglePrefCheckbox:)];
    [cv addSubview: cbDate];

    NSButton *cb12h = [[[NSButton alloc] initWithFrame: NSMakeRect(22.0, h - 114.0, 260.0, 22.0)] autorelease];
    [cb12h setButtonType: NSSwitchButton];
    [cb12h setTitle: PUNTAL(@"Use 12-Hour Clock (AM/PM)", @"Use 12-Hour Clock (AM/PM)")];
    [cb12h setAlternateTitle: @"Use12Hour"];
    [cb12h setState: [ud boolForKey: @"Use12Hour"] ? NSOnState : NSOffState];
    [cb12h setTarget: self]; [cb12h setAction: @selector(onTogglePrefCheckbox:)];
    [cv addSubview: cb12h];

    NSTextField *hdr2 = [[[NSTextField alloc] initWithFrame: NSMakeRect(18.0, h - 148.0, w - 36.0, 20.0)] autorelease];
    [hdr2 setStringValue: PUNTAL(@"Desktop Backdrop Color", @"Desktop Backdrop Color")];
    [hdr2 setFont: [NSFont boldSystemFontOfSize: 12.5]];
    [hdr2 setBezeled: NO]; [hdr2 setDrawsBackground: NO]; [hdr2 setEditable: NO];
    [cv addSubview: hdr2];

    NSArray *pal = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"Classic Blue", @"#4a6984", nil],
        [NSArray arrayWithObjects: @"Platinum",     @"#787b82", nil],
        [NSArray arrayWithObjects: @"Midnight",     @"#2d3e50", nil],
        [NSArray arrayWithObjects: @"Sage",         @"#4e6e62", nil],
        nil];
    NSUInteger i;
    for (i = 0; i < [pal count]; i++) {
        NSArray *p = [pal objectAtIndex: i];
        NSButton *cb = [[[NSButton alloc] initWithFrame: NSMakeRect(18.0 + i * 82.0, h - 180.0, 78.0, 26.0)] autorelease];
        [cb setTitle: [p objectAtIndex: 0]];
        [cb setAlternateTitle: [p objectAtIndex: 1]];
        [cb setTarget: self]; [cb setAction: @selector(onPickDesktopColor:)];
        [cv addSubview: cb];
    }

    NSButton *closeBtn = [[[NSButton alloc] initWithFrame: NSMakeRect((w - 84.0) / 2.0, 14.0, 84.0, 26.0)] autorelease];
    [closeBtn setTitle: PUNTAL(@"Close", @"Close")];
    [closeBtn setTarget: sw];
    [closeBtn setAction: @selector(performClose:)];
    [cv addSubview: closeBtn];

    [sw makeKeyAndOrderFront: nil];
}

- (void) showAboutWindow
{
    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 380.0, h = 220.0;
    NSWindow *aboutWin = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - h / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [aboutWin setTitle: PUNTAL(@"About Punta", @"About Punta")];
    [aboutWin setReleasedWhenClosed: YES];

    NSView *cv = [aboutWin contentView];
    NSImage *emblem = puntaLoadIconForSize(@"punta_emblem", 96.0);
    if (emblem) {
        NSImageView *iv = [[[NSImageView alloc] initWithFrame: NSMakeRect((w - 64.0) / 2.0, h - 76.0, 64.0, 64.0)] autorelease];
        [iv setImage: emblem];
        [iv setImageScaling: NSImageScaleProportionallyUpOrDown];
        [cv addSubview: iv];
    }

    NSTextField *titleLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20.0, h - 112.0, w - 40.0, 28.0)] autorelease];
    [titleLbl setStringValue: PUNTAL(@"Punta Operating System", @"Punta Operating System")];
    [titleLbl setFont: [NSFont boldSystemFontOfSize: 17.0]];
    [titleLbl setAlignment: NSCenterTextAlignment];
    [titleLbl setBezeled: NO]; [titleLbl setDrawsBackground: NO];
    [titleLbl setEditable: NO]; [titleLbl setSelectable: NO];

    NSTextField *infoLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20.0, 48.0, w - 40.0, 52.0)] autorelease];
    [infoLbl setStringValue: PUNTAL(@"Debian 13 (Trixie) · GNUstep · Punta Desktop\nLighthouse File Manager · Global Menu Bar · WPE WebKit", @"Debian 13 (Trixie) · GNUstep · Punta Desktop\nLighthouse File Manager · Global Menu Bar · WPE WebKit")];
    [infoLbl setFont: [NSFont systemFontOfSize: 11.5]];
    [infoLbl setAlignment: NSCenterTextAlignment];
    [infoLbl setBezeled: NO]; [infoLbl setDrawsBackground: NO];
    [infoLbl setEditable: NO]; [infoLbl setSelectable: NO];

    NSButton *okBtn = [[[NSButton alloc] initWithFrame: NSMakeRect((w - 84.0) / 2.0, 12.0, 84.0, 26.0)] autorelease];
    [okBtn setTitle: PUNTAL(@"OK", @"OK")];
    [okBtn setTarget: aboutWin];
    [okBtn setAction: @selector(performClose:)];

    [cv addSubview: titleLbl];
    [cv addSubview: infoLbl];
    [cv addSubview: okBtn];
    [aboutWin makeKeyAndOrderFront: nil];
}

/* Distributed Objects IPC */
- (void) _applyPendingMenu
{
    if (!pendingMenuTree) return;
    /* Verify pendingClient is still alive before publishing so dead/closing apps never overwrite active menu */
    if (pendingClient != nil) {
        BOOL alive = YES;
        @try {
            if ([pendingClient isProxy]) {
                NSConnection *c = [(NSDistantObject *)pendingClient connectionForProxy];
                if (![c isValid]) alive = NO;
            }
        } @catch (NSException *ex) {
            alive = NO;
        }
        if (!alive) {
            DESTROY(pendingClient);
            DESTROY(pendingAppName);
            DESTROY(pendingMenuTree);
            return;
        }
    }
    BOOL sameClient = (activeClient == pendingClient);
    if (!sameClient && activeClient != nil && pendingClient != nil) {
        @try {
            NSConnection *ac = [activeClient isProxy] ? [(NSDistantObject *)activeClient connectionForProxy] : nil;
            NSConnection *pc = [pendingClient isProxy] ? [(NSDistantObject *)pendingClient connectionForProxy] : nil;
            if (ac != nil && ![ac isValid]) {
                DESTROY(activeClient);
            } else if (ac != nil && ac == pc) {
                sameClient = YES;
            }
        } @catch (NSException *ex) {
            DESTROY(activeClient);
            sameClient = NO;
        }
    }
    if (sameClient && activeAppName && pendingAppName &&
        [activeAppName isEqualToString: pendingAppName] &&
        currentMenuTree && [currentMenuTree isEqual: pendingMenuTree]) {
        return;
    }
    [self closeDropdownsFromLevel: 0];

    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_applyFallbackFocusedApp)
                                               object: nil];
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_requestFocusSyncIfStale)
                                               object: nil];
    /* Publish client, app name, and menu tree together atomically */
    ASSIGN(activeClient, pendingClient);
    ASSIGN(activeAppName, pendingAppName);
    ASSIGN(currentMenuTree, pendingMenuTree);

    NSMutableArray *titles = [NSMutableArray array];
    NSUInteger i, count = [currentMenuTree count];
    for (i = 0; i < count; i++) {
        NSDictionary *top = [currentMenuTree objectAtIndex: i];
        NSString *t = [top objectForKey: @"title"];
        if (!t || [t length] == 0) t = (i == 0 && activeAppName) ? activeAppName : @"Menu";
        [titles addObject: t];
    }
    [barView setTopTitles: titles];
}

- (oneway void) setActiveAppName: (bycopy NSString *)appName
                        menuTree: (bycopy NSArray *)menuTree
                          client: (id<PuntaMenuClientProtocol>)client
{
    @try {
        if (client != nil && [client isProxy]) {
            NSConnection *c = [(NSDistantObject *)client connectionForProxy];
            [c setRequestTimeout: 0.5];
            [c setReplyTimeout: 0.5];
        }
        ASSIGN(pendingClient, client);
    } @catch (NSException *ex) {
        puntaLog(@"PuntaMenuServer", @"setActiveAppName client error: %@", ex);
        DESTROY(pendingClient);
    }
    ASSIGN(pendingAppName, appName);
    ASSIGN(pendingMenuTree, menuTree);

    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_applyPendingMenu)
                                               object: nil];
    [self performSelector: @selector(_applyPendingMenu)
               withObject: nil
               afterDelay: 0.03];
}

- (oneway void) closeMenus
{
    [self closeDropdownsFromLevel: 0];
}

- (void) applicationDidResignActive: (NSNotification *)notif
{
    [self closeDropdownsFromLevel: 0];
}

- (void) applicationDidFinishLaunching: (NSNotification *)notif
{
    NSRect sr = puntaLiveScreenFrame();
    barWin = [[PuntaMenuBarWindow alloc]
        initWithContentRect: NSMakeRect(0.0, NSMaxY(sr) - BAR_HEIGHT, sr.size.width, BAR_HEIGHT)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [barWin setLevel: NSMainMenuWindowLevel + 2];
    [barWin setAcceptsMouseMovedEvents: YES];

    barView = [[PuntaMenuBarView alloc] initWithFrame: NSMakeRect(0.0, 0.0, sr.size.width, BAR_HEIGHT)];
    [barView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [barView setDelegate: self];
    [barView setTopTitles: [NSArray array]];
    [barWin setContentView: barView];
    [barWin orderFrontRegardless];

    NSMessagePortNameServer *ns = [NSMessagePortNameServer sharedInstance];
    [ns removePortForName: Punta_MENU_SERVER_NAME];

    NSPort *port = [NSMessagePort port];
    serverConn = [[NSConnection alloc] initWithReceivePort: port sendPort: nil];
    [serverConn setRequestTimeout: 1.0];
    [serverConn setReplyTimeout: 1.0];
    [serverConn setRootObject: self];
    if (![serverConn registerName: Punta_MENU_SERVER_NAME withNameServer: ns]) {
        RELEASE(serverConn);
        RELEASE(sockConn);
        serverConn = [[NSConnection defaultConnection] retain];
        [serverConn setRequestTimeout: 1.0];
        [serverConn setReplyTimeout: 1.0];
        [serverConn setRootObject: self];
        [serverConn registerName: Punta_MENU_SERVER_NAME];
    }

    NSSocketPort *sp = (NSSocketPort *)[NSSocketPort portWithNumber: 17070
                                                             onHost: [NSHost hostWithAddress: @"127.0.0.1"]
                                                       forceAddress: @"127.0.0.1"
                                                           listener: YES];
    if (sp) {
        sockConn = [[NSConnection alloc] initWithReceivePort: sp sendPort: nil];
        [sockConn setRequestTimeout: 1.0];
        [sockConn setReplyTimeout: 1.0];
        [sockConn setRootObject: self];
    }

    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaMenuServerReady"
                      object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onBarSettingsChanged:)
               name: @"PuntaBarSettingsChanged"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onScreenResized:)
               name: @"PuntaScreenResized"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onAppTerminated:)
               name: @"PuntaAppTerminated"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onCloseAllMenus:)
               name: @"PuntaCloseAllMenus"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onShowNotification:)
               name: @"PuntaShowNotification"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onRequestCapture:)
               name: @"PuntaRequestCapture"
             object: nil];

    clockTimer = [NSTimer scheduledTimerWithTimeInterval: 0.25
                                                  target: self
                                                selector: @selector(tick:)
                                                userInfo: nil
                                                 repeats: YES];
}

- (void) _onRequestCapture: (NSNotification *)note
{
    NSString *mode = [note object];
    if ([mode isEqualToString: @"region"]) {
        [self performSelector: @selector(startRegionScreenshot) withObject: nil afterDelay: 0.25];
    } else if ([mode isEqualToString: @"delay"]) {
        [self performSelector: @selector(takeScreenshotToDesktop) withObject: nil afterDelay: 3.0];
    } else {
        [self performSelector: @selector(takeScreenshotToDesktop) withObject: nil afterDelay: 0.25];
    }
}

- (void) _onBarSettingsChanged: (NSNotification *)notif
{
    [[NSUserDefaults standardUserDefaults] synchronize];
    [barView updateClock];
    [barView setNeedsDisplay: YES];
}

- (void) _onScreenResized: (NSNotification *)notif
{
    (void)notif;
    [self closeDropdownsFromLevel: 0];
    NSRect sr = puntaLiveScreenFrame();
    if (sr.size.width > 300.0 && sr.size.height > 200.0) {
        [barWin setFrame: NSMakeRect(sr.origin.x, NSMaxY(sr) - BAR_HEIGHT, sr.size.width, BAR_HEIGHT) display: YES];
        [barView setFrame: NSMakeRect(0.0, 0.0, sr.size.width, BAR_HEIGHT)];
        [barView setNeedsDisplay: YES];
        [barWin orderFrontRegardless];
    }
}

- (void) _clearActiveMenu
{
    [self closeDropdownsFromLevel: 0];
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_applyFallbackFocusedApp)
                                               object: nil];
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_requestFocusSyncIfStale)
                                               object: nil];
    DESTROY(pendingFocusInfo);
    @try {
        DESTROY(activeClient);
    } @catch (NSException *ex) {
        activeClient = nil;
    }
    DESTROY(activeAppName);
    DESTROY(currentMenuTree);
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_applyPendingMenu)
                                               object: nil];
    DESTROY(pendingClient);
    DESTROY(pendingAppName);
    DESTROY(pendingMenuTree);
    [barView setTopTitles: [NSArray array]];
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaRequestFinderMenu"
                      object: nil];
}

- (void) _onCloseAllMenus: (NSNotification *)notif
{
    if ([[notif object] isEqualToString: @"MenuServer"] || [[notif object] isEqualToString: @"PuntaMenuServer"]) return;
    [self closeDropdownsFromLevel: 0];
}

- (void) _onAppTerminated: (NSNotification *)notif
{
    NSString *ended = [notif object];
    if (activeAppName && ended && [activeAppName isEqualToString: ended]) {
        [self _clearActiveMenu];
    }
}

- (void) _applyFallbackFocusedApp
{
    NSDictionary *info = pendingFocusInfo;
    if (!info) return;
    NSString *appName = [info objectForKey: @"proc"];
    NSNumber *pidNum  = [info objectForKey: @"pid"];
    NSNumber *winNum  = [info objectForKey: @"win"];
    if (!appName || [appName length] == 0) return;
    if (winNum && (Window)[winNum unsignedLongValue] != currentFocusedXWin) {
        /* Odak bu arada başka pencereye geçtiyse eski yedek başlığı yazma */
        return;
    }
    if (pidNum && [pidNum intValue] > 0 && kill((pid_t)[pidNum intValue], 0) != 0 && errno == ESRCH) {
        /* Süreç artık kapanmışsa eski yedek başlığı üst çubuğa yazma */
        return;
    }
    if (activeAppName && [activeAppName isEqualToString: appName]) return;
    ASSIGN(activeAppName, appName);
    ASSIGN(currentMenuTree, [NSArray array]);
    @try {
        DESTROY(activeClient);
    } @catch (NSException *ex) {
        activeClient = nil;
    }
    [barView setTopTitles: [NSArray arrayWithObject: appName]];
}

static int puntaMenuIgnoreX11Err(Display *d, XErrorEvent *e)
{
    (void)d; (void)e;
    return 0;
}

- (void) _requestFocusSyncIfStale
{
    NSDictionary *info = pendingFocusInfo;
    if (!info) return;
    NSString *procName = [info objectForKey: @"proc"];
    NSNumber *pidNum   = [info objectForKey: @"pid"];
    NSNumber *winNum   = [info objectForKey: @"win"];
    if (!procName || [procName length] == 0) return;
    if (winNum && (Window)[winNum unsignedLongValue] != currentFocusedXWin) return;
    if (pidNum && [pidNum intValue] > 0 && kill((pid_t)[pidNum intValue], 0) != 0 && errno == ESRCH) return;
    if (activeAppName && [activeAppName isEqualToString: procName] &&
        currentMenuTree && [currentMenuTree count] > 0) return;

    NSDistributedNotificationCenter *dnc = [NSDistributedNotificationCenter defaultCenter];
    if (pidNum && [pidNum intValue] > 0) {
        [dnc postNotificationName: @"PuntaRequestMenuExport"
                           object: [NSString stringWithFormat: @"%d", [pidNum intValue]]];
    } else {
        [dnc postNotificationName: @"PuntaRequestMenuExport" object: procName];
    }
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_applyFallbackFocusedApp)
                                               object: nil];
    [self performSelector: @selector(_applyFallbackFocusedApp)
               withObject: nil
               afterDelay: 0.25];
}

- (void) _syncActiveWindowFocus
{
    static Display *focusDpy = NULL;
    static Atom netActive = None;
    static Atom netPid = None;
    static Window lastWin = None;
    static NSString *lastWinProc = nil;
    static pid_t lastWinPid = 0;
    static Window lastMismatchWin = None;
    static NSString *lastMismatchApp = nil;
    static NSTimeInterval lastMismatchTime = 0.0;

    if (!focusDpy) {
        focusDpy = XOpenDisplay(NULL);
        if (!focusDpy) return;
        XSetErrorHandler(puntaMenuIgnoreX11Err);
        netActive = XInternAtom(focusDpy, "_NET_ACTIVE_WINDOW", False);
        netPid    = XInternAtom(focusDpy, "_NET_WM_PID", False);
    }

    Atom actType = None;
    int actFmt = 0;
    unsigned long nitems = 0, bytesAfter = 0;
    unsigned char *prop = NULL;
    Window activeWin = None;
    if (XGetWindowProperty(focusDpy, DefaultRootWindow(focusDpy), netActive,
                           0, 1, False, XA_WINDOW, &actType, &actFmt,
                           &nitems, &bytesAfter, &prop) == Success && prop) {
        if (nitems > 0) activeWin = *(Window *)prop;
        XFree(prop);
    }
    currentFocusedXWin = activeWin;

    if (activeWin == None) {
        if (lastWin != None && lastWinPid > 0 && kill(lastWinPid, 0) != 0 && errno == ESRCH) {
            NSString *deadProc = [lastWinProc retain];
            lastWin = None;
            lastWinPid = 0;
            ASSIGN(lastWinProc, nil);
            lastMismatchWin = None;
            ASSIGN(lastMismatchApp, nil);
            lastMismatchTime = 0.0;
            if (activeAppName && deadProc && [activeAppName isEqualToString: deadProc]) {
                [self _clearActiveMenu];
            }
            [deadProc release];
        }
        return;
    }

    if (activeWin == lastWin) {
        /* If another app (e.g. Fener closing a window or a closed app) left a stale menu
         * while activeWin is focused in puntawm, re-request the active window's menu! */
        if (lastWinProc && [lastWinProc length] > 0 &&
            (!activeAppName || ![activeAppName isEqualToString: lastWinProc])) {
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            if (lastMismatchWin != activeWin || !lastMismatchApp ||
                ![lastMismatchApp isEqualToString: (activeAppName ?: @"")] ||
                (now - lastMismatchTime) >= 1.5) {
                lastMismatchWin = activeWin;
                ASSIGN(lastMismatchApp, (activeAppName ?: @""));
                lastMismatchTime = now;
                NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
                    lastWinProc, @"proc",
                    [NSNumber numberWithInt: (int)lastWinPid], @"pid",
                    [NSNumber numberWithUnsignedLong: (unsigned long)activeWin], @"win",
                    nil];
                ASSIGN(pendingFocusInfo, info);
                [NSObject cancelPreviousPerformRequestsWithTarget: self
                                                         selector: @selector(_requestFocusSyncIfStale)
                                                           object: nil];
                [self performSelector: @selector(_requestFocusSyncIfStale)
                           withObject: nil
                           afterDelay: 0.12];
            }
        }
        return;
    }

    pid_t pid = 0;
    prop = NULL;
    if (XGetWindowProperty(focusDpy, activeWin, netPid,
                           0, 1, False, XA_CARDINAL, &actType, &actFmt,
                           &nitems, &bytesAfter, &prop) == Success && prop) {
        if (nitems > 0) pid = (pid_t)(*(unsigned long *)prop);
        XFree(prop);
    }

    NSString *procName = nil;
    if (pid > 0) {
        NSString *commPath = [NSString stringWithFormat: @"/proc/%d/comm", (int)pid];
        NSString *comm = [NSString stringWithContentsOfFile: commPath encoding: NSUTF8StringEncoding error: NULL];
        if (comm) {
            procName = [comm stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        }
    }
    if (!procName || [procName length] == 0) {
        XClassHint ch;
        memset(&ch, 0, sizeof(ch));
        if (XGetClassHint(focusDpy, activeWin, &ch)) {
            if (ch.res_class && ch.res_class[0] && strcmp(ch.res_class, "GNUstep") != 0) {
                procName = [NSString stringWithUTF8String: ch.res_class];
            } else if (ch.res_name && ch.res_name[0]) {
                procName = [NSString stringWithUTF8String: ch.res_name];
            }
            if (ch.res_name) XFree(ch.res_name);
            if (ch.res_class) XFree(ch.res_class);
        }
    }

    lastWin = activeWin;
    lastWinPid = pid;
    ASSIGN(lastWinProc, procName);
    lastMismatchWin = None;
    ASSIGN(lastMismatchApp, nil);
    lastMismatchTime = 0.0;
    if (!procName || [procName length] == 0) return;
    if ([procName isEqualToString: @"MenuServer"] ||
        [procName isEqualToString: @"Dock"] ||
        [procName isEqualToString: @"PuntaMenuServer"] ||
        [procName isEqualToString: @"PuntaDock"] ||
        [procName isEqualToString: @"puntawm"] ||
        [procName isEqualToString: @"picom"]) {
        ASSIGN(lastWinProc, nil);
        return;
    }

    if (!activeAppName || ![activeAppName isEqualToString: procName]) {
        NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
            procName, @"proc",
            [NSNumber numberWithInt: (int)pid], @"pid",
            [NSNumber numberWithUnsignedLong: (unsigned long)activeWin], @"win",
            nil];
        ASSIGN(pendingFocusInfo, info);
        [NSObject cancelPreviousPerformRequestsWithTarget: self
                                                 selector: @selector(_requestFocusSyncIfStale)
                                                   object: nil];
        [self performSelector: @selector(_requestFocusSyncIfStale)
                   withObject: nil
                   afterDelay: 0.18];
    }
}

- (void) tick: (NSTimer *)t
{
    static BOOL wasFsHidden = NO;
    NSString *rtDir = puntaRuntimeDir();
    /* P47-02 / MENU-17: Reconcile mid-lock runtime directory loss & recovery without dropping lock */
    if (lockEngaged) {
        NSString *lpath = rtDir ? [rtDir stringByAppendingPathComponent: @"screen_locked"] : nil;
        BOOL markerPresent = (lpath && access([lpath UTF8String], F_OK) == 0);
        if (!markerPresent) {
            if (rtDir != nil) {
                int rerr = 0;
                if (puntaWriteRuntimeLockMarker(&rerr) &&
                    [self _sendWMLockCommandEngage: YES markerOk: YES awaitAckMs: 120]) {
                    lockStateDegraded = NO;
                    if (lockErrLabel) [lockErrLabel setStringValue: @""];
                } else if (!lockStateDegraded) {
                    lockStateDegraded = YES;
                    [self _sendWMLockCommandEngage: YES markerOk: NO awaitAckMs: 60];
                    if (lockErrLabel) {
                        [lockErrLabel setStringValue: PUNTAL(@"LockStateDegradedMsg", @"Warning: lock state could not be fully synchronized. Keep screen locked until resolved.")];
                    }
                }
            } else if (!lockStateDegraded) {
                lockStateDegraded = YES;
                [self _sendWMLockCommandEngage: YES markerOk: NO awaitAckMs: 60];
                if (lockErrLabel) {
                    [lockErrLabel setStringValue: PUNTAL(@"LockStateDegradedMsg", @"Warning: lock state could not be fully synchronized. Keep screen locked until resolved.")];
                }
            }
        } else if (lockStateDegraded) {
            if ([self _sendWMLockCommandEngage: YES markerOk: YES awaitAckMs: 120]) {
                lockStateDegraded = NO;
                if (lockErrLabel) [lockErrLabel setStringValue: @""];
            }
        }
    }
    NSString *fsFlag = rtDir ? [rtDir stringByAppendingPathComponent: @"fullscreen_active"] : nil;
    BOOL fsNow = (fsFlag && access([fsFlag UTF8String], F_OK) == 0);
    if (fsNow != wasFsHidden) {
        wasFsHidden = fsNow;
        if (fsNow) {
            [self closeDropdownsFromLevel: 0];
            [barWin orderOut: nil];
        } else {
            [barWin orderFrontRegardless];
        }
    }
    [self _syncActiveWindowFocus];
    if (!fsNow) {
        [barView updateClock];
    }
    static int pbTick = 0;
    if (++pbTick >= 4) {
        pbTick = 0;
        /* Pano geçmişi kontrolü */
        [self _captureClipboardNow];

        /* Boşta kalınca otomatik ekran kilidi (X11 pointer + keymap) */
        static Display *idleDpy = NULL;
        static int prevX = -1, prevY = -1;
        static unsigned int prevMask = 0;
        static char prevKeys[32] = {0};
        static int idleSecs = 0;
        if (!idleDpy) idleDpy = XOpenDisplay(NULL);
        if (idleDpy && !(lockWin && [lockWin isVisible])) {
            Window rr, cr;
            int rx = 0, ry = 0, wx = 0, wy = 0;
            unsigned int mask = 0;
            char keys[32] = {0};
            XQueryPointer(idleDpy, DefaultRootWindow(idleDpy), &rr, &cr, &rx, &ry, &wx, &wy, &mask);
            XQueryKeymap(idleDpy, keys);
            if (rx == prevX && ry == prevY && mask == prevMask && memcmp(keys, prevKeys, 32) == 0) {
                idleSecs++;
            } else {
                prevX = rx; prevY = ry; prevMask = mask;
                memcpy(prevKeys, keys, 32);
                idleSecs = 0;
            }
            static int syncTick = 0;
            if (++syncTick >= 15) {
                syncTick = 0;
                [[NSUserDefaults standardUserDefaults] synchronize];
            }
            NSInteger lockMins = [[NSUserDefaults standardUserDefaults] integerForKey: @"PuntaIdleLockMins"];
            if (lockMins > 0 && idleSecs >= (int)(lockMins * 60)) {
                idleSecs = 0;
                [self showLockScreen];
            }
        } else {
            idleSecs = 0;
        }
    }
    /* 1. Dedicated atomic lock flag (never dropped even if shortcut queue was saturated) */
    NSString *lockReqPath = rtDir ? [rtDir stringByAppendingPathComponent: @"lock_requested"] : nil;
    if (lockReqPath && access([lockReqPath UTF8String], F_OK) == 0) {
        unlink([lockReqPath UTF8String]);
        [self showLockScreen];
    }

    /* 2. Ordered atomic shortcut queue (FIFO, zero overwrite between rapid keys) */
    NSString *qDir = rtDir ? [rtDir stringByAppendingPathComponent: @"shortcut_q"] : nil;
    NSArray *qFiles = qDir ? [[NSFileManager defaultManager] directoryContentsAtPath: qDir] : nil;
    if (qFiles && [qFiles count] > 0) {
        NSArray *sorted = [qFiles sortedArrayUsingSelector: @selector(compare:)];
        NSUInteger qi;
        for (qi = 0; qi < [sorted count]; qi++) {
            NSString *fn = [sorted objectAtIndex: qi];
            if (![fn hasSuffix: @".sc"] || [fn hasPrefix: @"."]) continue;
            NSString *full = [qDir stringByAppendingPathComponent: fn];
            FILE *sfp = fopen([full UTF8String], "r");
            char kch = '\0';
            if (sfp) {
                char kbuf[8] = {0};
                if (fgets(kbuf, sizeof(kbuf), sfp) != NULL) kch = kbuf[0];
                fclose(sfp);
            }
            unlink([full UTF8String]);
            if (kch != '\0') [self _dispatchShortcutChar: kch];
        }
    }

    /* 3. Legacy single-file fallback for backward compatibility */
    NSString *spath = rtDir ? [rtDir stringByAppendingPathComponent: @"shortcut"] : nil;
    FILE *sfp = spath ? fopen([spath UTF8String], "r") : NULL;
    if (sfp) {
        char kbuf[8] = {0};
        if (fgets(kbuf, sizeof(kbuf), sfp) == NULL) kbuf[0] = '\0';
        fclose(sfp);
        unlink([spath UTF8String]);
        if (kbuf[0] != '\0') [self _dispatchShortcutChar: kbuf[0]];
    }
    if (activeClient != nil) {
        @try {
            if (![[(NSDistantObject *)activeClient connectionForProxy] isValid]) {
                [self _clearActiveMenu];
            }
        } @catch (NSException *ex) {
            [self _clearActiveMenu];
        }
    }
    if (!fsNow && [openDropdowns count] == 0 && !(spotWin && [spotWin isVisible])) {
        [barWin orderFrontRegardless];
    }
}

- (void) _dispatchShortcutChar: (char)ch
{
    if (ch == 'L') {
        [self showLockScreen];
    } else if (ch == 'S') {
        [self toggleSpotlight];
    } else if (ch == 'P') {
        [self performSelector: @selector(startRegionScreenshot) withObject: nil afterDelay: 0.05];
    } else if (ch == 'F') {
        [self performSelector: @selector(takeScreenshotToDesktop) withObject: nil afterDelay: 0.05];
    } else if (ch == '+' || ch == '-' || ch == 'M') {
        if (ch == 'M') {
            BOOL m = ![barView isMuted];
            [barView setMuted: m];
            [self _applySystemMute: m];
            [self showToastTitle: @"Audio" message: (m ? @"Muted" : @"Unmuted")];
        } else {
            int step = (ch == '+') ? 5 : -5;
            int nv = (volSlider ? [volSlider intValue] : 75) + step;
            if (nv < 0) nv = 0;
            if (nv > 100) nv = 100;
            if (volSlider) [volSlider setIntValue: nv];
            [self _applySystemVolume: nv];
            [barView setMuted: NO];
            [self showToastTitle: @"Volume" message: [NSString stringWithFormat: @"%d%%", nv]];
        }
    } else {
        [self triggerShortcutKey: [NSString stringWithFormat: @"%c", ch]];
    }
}

/* ============================================================================
 * Spotlight Hızlı Başlatıcı (Ctrl+Space)
 * ============================================================================ */

- (void) rebuildSpotlightIndex
{
    if (!spotAllItems) spotAllItems = [[NSMutableArray alloc] init];
    [spotAllItems removeAllObjects];

    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableSet *seen = [NSMutableSet set];

    /* 1. Uygulamalar (/Applications & GNUstep Applications) */
    NSArray *appDirs = [NSArray arrayWithObjects:
        @"/Applications",
        @"/usr/local/lib/GNUstep/Applications",
        @"/usr/lib/GNUstep/Applications", nil];
    NSUInteger di;
    for (di = 0; di < [appDirs count]; di++) {
        NSString *dir = [appDirs objectAtIndex: di];
        NSArray *entries = [fm directoryContentsAtPath: dir];
        NSUInteger ei;
        for (ei = 0; ei < [entries count]; ei++) {
            NSString *fn = [entries objectAtIndex: ei];
            if (![fn hasSuffix: @".app"]) continue;
            NSString *name = [fn stringByDeletingPathExtension];
            if ([seen containsObject: name]) continue;
            [seen addObject: name];
            NSString *fullApp = [dir stringByAppendingPathComponent: fn];
            static NSMutableDictionary *sIconCache = nil;
            if (!sIconCache) sIconCache = [[NSMutableDictionary alloc] init];
            NSImage *ico = [sIconCache objectForKey: fullApp];
            if (!ico) {
                ico = [[NSWorkspace sharedWorkspace] iconForFile: fullApp];
                if (ico && [[ico representations] count] > 0) {
                    [sIconCache setObject: ico forKey: fullApp];
                } else {
                    ico = nil;
                }
            }
            NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                name, @"title",
                @"Application", @"kind",
                @"app", @"type",
                fullApp, @"path",
                nil];
            if (ico) [d setObject: ico forKey: @"icon"];
            [spotAllItems addObject: d];
        }
    }

    /* 2. Sistem Ayarları Panelleri (/Library/PreferencePanes) */
    NSArray *panes = [fm directoryContentsAtPath: @"/Library/PreferencePanes"];
    NSImage *prefIco = [[NSWorkspace sharedWorkspace] iconForFile: @"/Applications/Settings.app"];
    if (!prefIco || [[prefIco representations] count] == 0) prefIco = nil;
    NSUInteger pi;
    for (pi = 0; pi < [panes count]; pi++) {
        NSString *fn = [panes objectAtIndex: pi];
        if (![fn hasSuffix: @".prefPane"]) continue;
        NSString *name = [fn stringByDeletingPathExtension];
        NSString *label = [name hasPrefix: @"Punta"] ? [name substringFromIndex: 3] : name;
        NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            [NSString stringWithFormat: @"Settings: %@", label], @"title",
            @"Preference Pane", @"kind",
            @"pref", @"type",
            label, @"path",
            nil];
        if (prefIco) [d setObject: prefIco forKey: @"icon"];
        [spotAllItems addObject: d];
    }

    /* 3. Kullanıcı Dosyaları (Desktop, Documents, Downloads) */
    NSArray *userDirs = [NSArray arrayWithObjects:
        [NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"],
        [NSHomeDirectory() stringByAppendingPathComponent: @"Documents"],
        [NSHomeDirectory() stringByAppendingPathComponent: @"Downloads"], nil];
    for (di = 0; di < [userDirs count]; di++) {
        NSString *dir = [userDirs objectAtIndex: di];
        NSArray *entries = [fm directoryContentsAtPath: dir];
        NSUInteger ei;
        for (ei = 0; ei < [entries count] && [spotAllItems count] < 400; ei++) {
            NSString *fn = [entries objectAtIndex: ei];
            if ([fn hasPrefix: @"."]) continue;
            NSString *full = [dir stringByAppendingPathComponent: fn];
            BOOL isDir = NO;
            [fm fileExistsAtPath: full isDirectory: &isDir];
            NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                fn, @"title",
                (isDir ? @"Folder" : [dir lastPathComponent]), @"kind",
                (isDir ? @"dir" : @"file"), @"type",
                full, @"path",
                nil];
            [spotAllItems addObject: d];
        }
    }
}

static NSInteger puntaSpotCompareFrecency(id a, id b, void *ctx)
{
    double sa = [[(NSDictionary *)a objectForKey: @"_score"] doubleValue];
    double sb = [[(NSDictionary *)b objectForKey: @"_score"] doubleValue];
    if (sa > sb) return NSOrderedAscending;
    if (sa < sb) return NSOrderedDescending;
    return [[(NSDictionary *)a objectForKey: @"title"] caseInsensitiveCompare:
            [(NSDictionary *)b objectForKey: @"title"]];
}

- (void) filterSpotlightResults
{
    if (!spotResults) spotResults = [[NSMutableArray alloc] init];
    [spotResults removeAllObjects];
    NSString *q = [[spotField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSDictionary *frec = [[NSUserDefaults standardUserDefaults] dictionaryForKey: @"PuntaSpotlightFrecency"];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSMutableArray *matched = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [spotAllItems count]; i++) {
        NSDictionary *d = [spotAllItems objectAtIndex: i];
        NSString *t = [d objectForKey: @"title"];
        NSRange rng = ([q length] == 0) ? NSMakeRange(0, 0)
                                        : [t rangeOfString: q options: NSCaseInsensitiveSearch];
        if ([q length] == 0 || rng.location != NSNotFound) {
            double score = 0.0;
            if ([q length] > 0 && rng.location == 0) score += 500.0;
            NSString *p = [d objectForKey: @"path"];
            NSDictionary *fr = (frec && p) ? [frec objectForKey: p] : nil;
            if (fr) {
                double cnt = [[fr objectForKey: @"count"] doubleValue];
                double ts  = [[fr objectForKey: @"ts"] doubleValue];
                double ageHrs = MAX(0.0, (now - ts) / 3600.0);
                score += cnt * 100.0 + (200.0 / (1.0 + ageHrs));
            }
            NSMutableDictionary *md = [NSMutableDictionary dictionaryWithDictionary: d];
            [md setObject: [NSNumber numberWithDouble: score] forKey: @"_score"];
            [matched addObject: md];
        }
    }
    [matched sortUsingFunction: puntaSpotCompareFrecency context: NULL];
    NSUInteger lim = [matched count] > 24 ? 24 : [matched count];
    for (i = 0; i < lim; i++) {
        [spotResults addObject: [matched objectAtIndex: i]];
    }
    [spotListView setItems: spotResults];
    [spotListView setSelectedIndex: ([spotResults count] > 0 ? 0 : -1)];
}

- (void) closeSpotlight
{
    if (spotWin && [spotWin isVisible]) {
        [spotWin orderOut: nil];
    }
}

- (void) launchSpotlightSelection
{
    NSInteger row = [spotListView selectedIndex];
    if (row < 0 || row >= (NSInteger)[spotResults count]) return;
    NSDictionary *d = [spotResults objectAtIndex: (NSUInteger)row];
    NSString *type = [d objectForKey: @"type"];
    NSString *path = [d objectForKey: @"path"];
    [self closeSpotlight];

    if (path && [path length] > 0) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        NSMutableDictionary *frec = [NSMutableDictionary dictionaryWithDictionary:
            ([ud dictionaryForKey: @"PuntaSpotlightFrecency"] ?: [NSDictionary dictionary])];
        NSDictionary *old = [frec objectForKey: path];
        NSInteger cnt = old ? [[old objectForKey: @"count"] integerValue] + 1 : 1;
        [frec setObject: [NSDictionary dictionaryWithObjectsAndKeys:
            [NSNumber numberWithInteger: cnt], @"count",
            [NSNumber numberWithDouble: [NSDate timeIntervalSinceReferenceDate]], @"ts",
            nil] forKey: path];
        [ud setObject: frec forKey: @"PuntaSpotlightFrecency"];
        [ud synchronize];
    }

    if ([type isEqualToString: @"app"]) {
        if (![[NSWorkspace sharedWorkspace] launchApplication: path]) {
            [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                     arguments: [NSArray arrayWithObject: path]];
        }
    } else if ([type isEqualToString: @"pref"]) {
        [self _openSettingsPane: path];
    } else {
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaOpenPath"
                          object: path];
    }
}

- (void) toggleSpotlight
{
    if (spotWin && [spotWin isVisible]) {
        [self closeSpotlight];
        return;
    }
    [self closeDropdownsFromLevel: 0];
    [self rebuildSpotlightIndex];

    if (!spotWin) {
        NSRect sr = puntaLiveScreenFrame();
        CGFloat w = 540.0, h = 342.0;
        spotWin = [[PuntaSpotlightPanel alloc]
            initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMaxY(sr) - h - 100.0, w, h)
                      styleMask: NSBorderlessWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [spotWin setLevel: NSScreenSaverWindowLevel];
        [spotWin setAcceptsMouseMovedEvents: YES];
        [spotWin setDelegate: (id)self];

        NSView *cv = [spotWin contentView];
        NSBox *bg = [[[NSBox alloc] initWithFrame: NSMakeRect(0, 0, w, h)] autorelease];
        [bg setBoxType: NSBoxCustom];
        [bg setBorderType: NSNoBorder];
        [bg setFillColor: [NSColor whiteColor]];
        [bg setTitlePosition: NSNoTitle];
        [cv addSubview: bg];

        NSBox *hdrBg = [[[NSBox alloc] initWithFrame: NSMakeRect(0, h - 72, w, 72)] autorelease];
        [hdrBg setBoxType: NSBoxCustom];
        [hdrBg setBorderType: NSNoBorder];
        [hdrBg setFillColor: [NSColor colorWithCalibratedRed: 0.94 green: 0.95 blue: 0.97 alpha: 1.0]];
        [hdrBg setTitlePosition: NSNoTitle];
        [cv addSubview: hdrBg];

        NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, h - 24, 240, 16)] autorelease];
        [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
        [hdr setFont: [NSFont boldSystemFontOfSize: 11.5]];
        [hdr setTextColor: [NSColor colorWithCalibratedWhite: 0.28 alpha: 1.0]];
        [hdr setStringValue: PUNTAL(@"Punta Search", @"Punta Search")];
        [cv addSubview: hdr];

        NSTextField *hint = [[[NSTextField alloc] initWithFrame: NSMakeRect(w - 130, h - 24, 116, 16)] autorelease];
        [hint setBezeled: NO]; [hint setDrawsBackground: NO]; [hint setEditable: NO];
        [hint setAlignment: NSRightTextAlignment];
        [hint setFont: [NSFont systemFontOfSize: 10.5]];
        [hint setTextColor: [NSColor colorWithCalibratedWhite: 0.50 alpha: 1.0]];
        [hint setStringValue: @"Ctrl+Space"];
        [cv addSubview: hint];

        spotField = [[NSTextField alloc] initWithFrame: NSMakeRect(12, h - 62, w - 24, 28)];
        [spotField setFont: [NSFont systemFontOfSize: 15.0]];
        [spotField setBezeled: NO];
        [spotField setDrawsBackground: YES];
        [spotField setBackgroundColor: [NSColor whiteColor]];
        [spotField setDelegate: self];
        [cv addSubview: spotField];

        spotListView = [[PuntaSpotlightListView alloc] initWithFrame: NSMakeRect(0, 0, w, h - 72)];
        [spotListView setTarget: self action: @selector(launchSpotlightSelection)];
        [cv addSubview: spotListView];
    }

    {
        NSRect sr = puntaLiveScreenFrame();
        NSRect sf = [spotWin frame];
        CGFloat sy = NSMaxY(sr) - sf.size.height - 100.0;
        if (sy < NSMinY(sr) + 12.0) sy = NSMinY(sr) + 12.0;
        [spotWin setFrameOrigin: NSMakePoint(floor(NSMidX(sr) - sf.size.width / 2.0), floor(sy))];
    }

    [spotField setStringValue: @""];
    [self filterSpotlightResults];
    spotOpenTime = [NSDate timeIntervalSinceReferenceDate];
    [NSApp activateIgnoringOtherApps: YES];
    [spotWin orderFrontRegardless];
    [spotWin makeKeyAndOrderFront: nil];
    [spotWin makeFirstResponder: spotField];
}

- (void) windowDidResignKey: (NSNotification *)n
{
    if ([n object] == spotWin) {
        if (([NSDate timeIntervalSinceReferenceDate] - spotOpenTime) < 0.35) {
            return;
        }
        [self closeSpotlight];
    }
}

- (void) controlTextDidChange: (NSNotification *)n
{
    if ([n object] == spotField) {
        [self filterSpotlightResults];
    }
}

- (BOOL) control: (NSControl *)control textView: (NSTextView *)tv doCommandBySelector: (SEL)cmd
{
    if (control != spotField) return NO;
    if (cmd == @selector(insertNewline:)) {
        [self launchSpotlightSelection];
        return YES;
    }
    if (cmd == @selector(cancelOperation:)) {
        [self closeSpotlight];
        return YES;
    }
    if (cmd == @selector(moveDown:)) {
        NSInteger r = [spotListView selectedIndex];
        if (r + 1 < (NSInteger)[spotResults count]) {
            [spotListView setSelectedIndex: r + 1];
        }
        return YES;
    }
    if (cmd == @selector(moveUp:)) {
        NSInteger r = [spotListView selectedIndex];
        if (r > 0) {
            [spotListView setSelectedIndex: r - 1];
        }
        return YES;
    }
    return NO;
}

@end

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaMenuServer");
    [NSApplication sharedApplication];

    PuntaMenuServerController *ctrl = [[PuntaMenuServerController alloc] init];
    [NSApp setDelegate: ctrl];
    [NSApp run];

    RELEASE(ctrl);
    RELEASE(pool);
    return 0;
}
