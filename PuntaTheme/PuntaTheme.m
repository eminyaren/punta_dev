#import "PuntaTheme.h"
#import "../PuntaKit/PuntaScreen.h"
#import "../PuntaKit/PuntaLocalize.h"
#import "../PuntaKit/PuntaSecurity.h"
#import "../PuntaKit/PuntaThemeTokens.h"
#import <objc/runtime.h>
#include <unistd.h>

static NSColor *puntaThemeAccentColor(CGFloat alpha);
static NSColor *puntaThemeContrastTextColor(NSColor *bg);

/* ============================================================================
 * Global Sağ Tık Bağlam Menüsü (Tüm GNUstep Uygulamaları İçin)
 * Tıkla-Aç, Basılı Tutma Gerektirmez, Ekran Sınırlarına Hizalanır
 * ============================================================================ */
@interface PuntaGlobalPopupWindow : NSWindow
@end

@implementation PuntaGlobalPopupWindow
- (BOOL) canBecomeKeyWindow  { return YES; }
- (BOOL) canBecomeMainWindow { return NO; }
- (void) orderOut: (id)sender
{
    if ([[self contentView] respondsToSelector: @selector(closeSubmenu)]) {
        [[self contentView] performSelector: @selector(closeSubmenu)];
    }
    [super orderOut: sender];
}
- (void) windowDidResignKey: (NSNotification *)n
{
    [self orderOut: nil];
}
@end

@implementation NSTextField (PuntaLabelNoSelect)
- (void) punta_setEditable: (BOOL)flag
{
    [self punta_setEditable: flag];
    if (!flag && ![self isBezeled] && ![self drawsBackground]) {
        [self setSelectable: NO];
    }
}
@end

/* GNUstep'in geçici yerel menü (NSMenuPanel) ve AppIcon (NSIconWindow)
 * pencerelerinin açılışta 50 ms görünüp kaybolmasını X11'e map olmadan engelle. */
@implementation NSWindow (PuntaSuppressTransient)
- (void) punta_orderWindow: (NSWindowOrderingMode)place relativeTo: (NSInteger)otherWin
{
    if (place != NSWindowOut) {
        static Class sMenuPanelCls = Nil;
        static Class sIconWinCls = Nil;
        static BOOL sLookedUp = NO;
        if (!sLookedUp) {
            sLookedUp = YES;
            sMenuPanelCls = NSClassFromString(@"NSMenuPanel");
            sIconWinCls = NSClassFromString(@"NSIconWindow");
        }
        if ((sMenuPanelCls && [self isKindOfClass: sMenuPanelCls]) ||
            (sIconWinCls && [self isKindOfClass: sIconWinCls])) {
            return;
        }
    }
    [self punta_orderWindow: place relativeTo: otherWin];
}
@end

@interface PuntaGlobalPopupView : NSView
{
    NSMenu        *menu;
    NSInteger      hoverIdx;
    id             ownerWin;
    NSPopUpButton *popUpBtn;
    PuntaGlobalPopupWindow *subPopupWin;
    NSInteger      openSubIdx;
    NSTimer       *subHoverTimer;
    NSInteger      pendingSubIdx;
    NSPoint        lastSubMousePt;
    NSTimeInterval subSafeUntil;
    CGFloat        scrollY;
    CGFloat        contentH;
    NSMutableString *typeBuf;
    NSTimeInterval lastTypeTime;
}
- (id) initWithFrame: (NSRect)f menu: (NSMenu *)m ownerWin: (id)w popUp: (NSPopUpButton *)pb;
- (void) closeSubmenu;
- (CGFloat) yForIdx: (NSInteger)targetIdx;
- (NSInteger) idxAtY: (CGFloat)py;
@end

static PuntaGlobalPopupWindow *gActivePopupWin = nil;
static NSTimeInterval gLastPopupOpenTime = 0;

@implementation PuntaGlobalPopupView

- (id) initWithFrame: (NSRect)f menu: (NSMenu *)m ownerWin: (id)w popUp: (NSPopUpButton *)pb
{
    self = [super initWithFrame: f];
    if (self) {
        menu = [m retain];
        hoverIdx = pb ? [pb indexOfSelectedItem] : -1;
        ownerWin = w;
        popUpBtn = [pb retain];
        openSubIdx = -1;
        pendingSubIdx = -1;
        typeBuf = [[NSMutableString alloc] init];
        contentH = 8.0;
        NSArray *items = [menu itemArray];
        NSUInteger i;
        for (i = 0; i < [items count]; i++) {
            contentH += [[items objectAtIndex: i] isSeparatorItem] ? 7.0 : 22.0;
        }
        if (hoverIdx >= 0 && contentH > f.size.height) {
            CGFloat selY = 4.0;
            for (i = 0; i < [items count] && (NSInteger)i < hoverIdx; i++) {
                selY += [[items objectAtIndex: i] isSeparatorItem] ? 7.0 : 22.0;
            }
            scrollY = selY - f.size.height * 0.4;
            CGFloat maxS = contentH - f.size.height;
            if (scrollY < 0) scrollY = 0;
            if (scrollY > maxS) scrollY = maxS;
        }
    }
    return self;
}

- (void) closeSubmenu
{
    if (subHoverTimer) { [subHoverTimer invalidate]; subHoverTimer = nil; }
    pendingSubIdx = -1;
    if (subPopupWin) {
        [subPopupWin orderOut: nil];
        RELEASE(subPopupWin);
    }
    openSubIdx = -1;
}

- (void) dealloc
{
    [self closeSubmenu];
    RELEASE(typeBuf);
    RELEASE(popUpBtn);
    RELEASE(menu);
    [super dealloc];
}
- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }
- (BOOL) acceptsFirstResponder { return YES; }

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.94 green: 0.94 blue: 0.96 alpha: 1.0] set];
    NSRectFill(b);
    [[NSColor colorWithCalibratedRed: 0.25 green: 0.25 blue: 0.30 alpha: 1.0] set];
    NSFrameRect(b);

    NSDictionary *norm = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 12.0], NSFontAttributeName,
        [NSColor colorWithCalibratedRed: 0.10 green: 0.10 blue: 0.12 alpha: 1.0], NSForegroundColorAttributeName, nil];
    NSDictionary *dis = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 12.0], NSFontAttributeName,
        [NSColor colorWithCalibratedRed: 0.55 green: 0.55 blue: 0.60 alpha: 1.0], NSForegroundColorAttributeName, nil];
    NSDictionary *hl = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 12.0], NSFontAttributeName,
        puntaThemeContrastTextColor(puntaThemeAccentColor(1.0)), NSForegroundColorAttributeName, nil];

    NSArray *items = [menu itemArray];
    CGFloat y = 4.0 - scrollY;
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        NSMenuItem *it = [items objectAtIndex: i];
        CGFloat ih = [it isSeparatorItem] ? 7.0 : 22.0;
        if (y + ih < 0) { y += ih; continue; }
        if (y > b.size.height) break;
        if ([it isSeparatorItem]) {
            [[NSColor colorWithCalibratedRed: 0.72 green: 0.72 blue: 0.76 alpha: 1.0] set];
            NSRectFill(NSMakeRect(6.0, y + 3.0, b.size.width - 12.0, 1.0));
            y += 7.0;
            continue;
        }
        NSRect rr = NSMakeRect(2.0, y, b.size.width - 4.0, 22.0);
        BOOL en = [it isEnabled];
        BOOL isH = (en && (NSInteger)i == hoverIdx);
        if (isH) {
            [puntaThemeAccentColor(1.0) set];
            NSRectFill(rr);
        }
        NSDictionary *danger = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 12.0], NSFontAttributeName,
            [NSColor colorWithCalibratedRed: 0.72 green: 0.12 blue: 0.12 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSDictionary *keyAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 11.0], NSFontAttributeName,
            [NSColor colorWithCalibratedRed: 0.48 green: 0.48 blue: 0.54 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSString *rawT = [it title] ? [it title] : @"";
        NSString *t = PUNTAL(rawT, rawT);
        if (popUpBtn && (NSInteger)i == [popUpBtn indexOfSelectedItem]) {
            t = [NSString stringWithFormat: @"✓ %@", t];
        }
        BOOL isDanger = ([t rangeOfString: @"Permanently"].location != NSNotFound ||
                         [t rangeOfString: @"Empty Trash"].location != NSNotFound ||
                         [t rangeOfString: @"Force Quit"].location != NSNotFound);
        [t drawAtPoint: NSMakePoint(12.0, y + 3.0)
        withAttributes: (isH ? hl : (en ? (isDanger ? danger : norm) : dis))];
        if ([it hasSubmenu]) {
            NSDictionary *sa = (isH ? hl : (en ? norm : dis));
            NSColor *ac = [sa objectForKey: NSForegroundColorAttributeName];
            if (!ac) ac = [NSColor blackColor];
            [ac setFill];
            CGFloat ax = b.size.width - 14.0;
            CGFloat ay = y + 11.0;
            NSBezierPath *tri = [NSBezierPath bezierPath];
            [tri moveToPoint: NSMakePoint(ax, ay - 4.0)];
            [tri lineToPoint: NSMakePoint(ax + 5.0, ay)];
            [tri lineToPoint: NSMakePoint(ax, ay + 4.0)];
            [tri closePath];
            [tri fill];
        } else if ([[it keyEquivalent] length] > 0) {
            NSString *ke = [NSString stringWithFormat: @"Ctrl+%@", [[it keyEquivalent] uppercaseString]];
            CGFloat kw = [ke sizeWithAttributes: keyAttrs].width;
            [ke drawAtPoint: NSMakePoint(b.size.width - kw - 10.0, y + 4.0)
             withAttributes: (isH ? hl : keyAttrs)];
        }
        y += 22.0;
    }
    if (contentH > b.size.height) {
        CGFloat maxS = contentH - b.size.height;
        CGFloat trackH = b.size.height - 8.0;
        CGFloat thumbH = (b.size.height / contentH) * trackH;
        if (thumbH < 24.0) thumbH = 24.0;
        CGFloat thumbY = 4.0 + (scrollY / maxS) * (trackH - thumbH);
        [[NSColor colorWithCalibratedRed: 0.86 green: 0.86 blue: 0.90 alpha: 1.0] set];
        NSRectFill(NSMakeRect(b.size.width - 11.0, 2.0, 9.0, b.size.height - 4.0));
        [[NSColor colorWithCalibratedRed: 0.45 green: 0.48 blue: 0.56 alpha: 0.90] set];
        NSRectFill(NSMakeRect(b.size.width - 10.0, thumbY, 7.0, thumbH));
    }
}

- (void) ensureIdxVisible: (NSInteger)idx
{
    CGFloat vh = [self bounds].size.height;
    if (contentH <= vh || idx < 0) return;
    CGFloat iy = [self yForIdx: idx];
    if (iy < scrollY) scrollY = iy;
    else if (iy + 24.0 > scrollY + vh) scrollY = iy + 24.0 - vh;
    CGFloat maxS = contentH - vh;
    if (scrollY < 0) scrollY = 0;
    if (scrollY > maxS) scrollY = maxS;
}

- (void) scrollWheel: (NSEvent *)ev
{
    CGFloat vh = [self bounds].size.height;
    if (contentH <= vh) return;
    CGFloat dy = [ev deltaY];
    scrollY -= dy * 28.0;
    CGFloat maxS = contentH - vh;
    if (scrollY < 0) scrollY = 0;
    if (scrollY > maxS) scrollY = maxS;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    hoverIdx = [self idxAtY: pt.y];
    [self setNeedsDisplay: YES];
}

- (void) activateIndex: (NSInteger)idx
{
    [self closeSubmenu];
    [ownerWin orderOut: nil];
    if (gActivePopupWin && gActivePopupWin != ownerWin) {
        [gActivePopupWin orderOut: nil];
    }
    if (popUpBtn) {
        if (idx >= 0 && idx < [popUpBtn numberOfItems]) {
            [popUpBtn selectItemAtIndex: idx];
            if ([popUpBtn action] != NULL) {
                [NSApp sendAction: [popUpBtn action] to: [popUpBtn target] from: popUpBtn];
            }
        }
        return;
    }
    if (idx >= 0 && idx < [menu numberOfItems]) {
        NSMenuItem *it = [menu itemAtIndex: idx];
        if ([it isEnabled] && [it action] != NULL) {
            [NSApp sendAction: [it action] to: [it target] from: it];
        }
    }
}

- (void) keyDown: (NSEvent *)ev
{
    NSString *chars = [ev characters];
    if (!chars || [chars length] == 0) return;
    unichar ch = [chars characterAtIndex: 0];
    NSInteger cnt = [menu numberOfItems];
    if (ch == 27) {
        [self closeSubmenu];
        [ownerWin orderOut: nil];
        return;
    }
    if (ch == '\r' || ch == '\n') {
        if (hoverIdx >= 0 && hoverIdx < cnt) [self activateIndex: hoverIdx];
        return;
    }
    if (ch == NSUpArrowFunctionKey || ch == NSDownArrowFunctionKey ||
        ch == NSPageUpFunctionKey || ch == NSPageDownFunctionKey) {
        NSInteger step = (ch == NSUpArrowFunctionKey) ? -1 :
                         (ch == NSDownArrowFunctionKey) ? 1 :
                         (ch == NSPageUpFunctionKey) ? -10 : 10;
        NSInteger ni = (hoverIdx < 0) ? 0 : (hoverIdx + step);
        if (ni < 0) ni = 0;
        if (ni >= cnt) ni = cnt - 1;
        while (ni >= 0 && ni < cnt && [[menu itemAtIndex: ni] isSeparatorItem]) {
            ni += (step < 0) ? -1 : 1;
        }
        if (ni >= 0 && ni < cnt) {
            hoverIdx = ni;
            [self ensureIdxVisible: hoverIdx];
            [self setNeedsDisplay: YES];
        }
        return;
    }
    if (ch >= 32 && ch < 127) {
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - lastTypeTime > 1.0) [typeBuf setString: @""];
        lastTypeTime = now;
        [typeBuf appendString: [chars lowercaseString]];
        NSInteger i;
        for (i = 0; i < cnt; i++) {
            NSString *t = [[[menu itemAtIndex: i] title] lowercaseString];
            if ([t hasPrefix: typeBuf] || [t rangeOfString: typeBuf].location != NSNotFound) {
                hoverIdx = i;
                [self ensureIdxVisible: hoverIdx];
                [self setNeedsDisplay: YES];
                break;
            }
        }
    }
}

- (NSInteger) idxAtY: (CGFloat)py
{
    NSArray *items = [menu itemArray];
    CGFloat y = 4.0;
    CGFloat adjY = py + scrollY;
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        NSMenuItem *it = [items objectAtIndex: i];
        if ([it isSeparatorItem]) { y += 7.0; continue; }
        if (adjY >= y && adjY < y + 22.0) return (NSInteger)i;
        y += 22.0;
    }
    return -1;
}

- (CGFloat) yForIdx: (NSInteger)targetIdx
{
    NSArray *items = [menu itemArray];
    CGFloat y = 4.0;
    NSUInteger i;
    for (i = 0; i < [items count] && (NSInteger)i < targetIdx; i++) {
        NSMenuItem *it = [items objectAtIndex: i];
        y += [it isSeparatorItem] ? 7.0 : 22.0;
    }
    return y;
}

- (void) onSubHoverTimer: (NSTimer *)tm
{
    subHoverTimer = nil;
    if (!ownerWin || ![(NSWindow *)ownerWin isVisible]) return;
    if (pendingSubIdx < 0 || pendingSubIdx >= [menu numberOfItems]) return;
    NSMenuItem *it = [menu itemAtIndex: pendingSubIdx];
    if (![it hasSubmenu] || ![it isEnabled]) return;
    if (openSubIdx == pendingSubIdx && subPopupWin) return;
    [self closeSubmenu];
    NSMenu *sub = [it submenu];
    NSArray *sItems = [sub itemArray];
    if ([sItems count] == 0) return;

    CGFloat sw = 180.0, sh = 8.0;
    NSDictionary *attrs = [NSDictionary dictionaryWithObject: [NSFont systemFontOfSize: 12.0] forKey: NSFontAttributeName];
    NSUInteger i;
    for (i = 0; i < [sItems count]; i++) {
        NSMenuItem *si = [sItems objectAtIndex: i];
        if ([si isSeparatorItem]) { sh += 7.0; continue; }
        CGFloat w = [[si title] sizeWithAttributes: attrs].width + 44.0;
        if (w > sw) sw = w;
        sh += 22.0;
    }
    NSRect parentFrame = [(NSWindow *)ownerWin frame];
    NSRect sr = puntaLiveVisibleFrame();
    CGFloat itemY = [self yForIdx: pendingSubIdx];
    CGFloat sx = NSMaxX(parentFrame) - 2.0;
    if (sx + sw > NSMaxX(sr) - 4.0) sx = parentFrame.origin.x - sw + 2.0;
    CGFloat sy = NSMaxY(parentFrame) - itemY - sh;
    if (sy < NSMinY(sr) + 4.0) sy = NSMinY(sr) + 4.0;
    if (sy + sh > NSMaxY(sr) - 4.0) sy = NSMaxY(sr) - sh - 4.0;

    subPopupWin = [[PuntaGlobalPopupWindow alloc]
        initWithContentRect: NSMakeRect(sx, sy, sw, sh)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [subPopupWin setLevel: NSMainMenuWindowLevel + 11];
    [subPopupWin setHasShadow: YES];
    PuntaGlobalPopupView *spv = [[[PuntaGlobalPopupView alloc]
        initWithFrame: NSMakeRect(0, 0, sw, sh) menu: sub ownerWin: subPopupWin popUp: nil] autorelease];
    [subPopupWin setContentView: spv];
    [subPopupWin setAcceptsMouseMovedEvents: YES];
    [subPopupWin orderFrontRegardless];
    openSubIdx = pendingSubIdx;
    subSafeUntil = [NSDate timeIntervalSinceReferenceDate] + 0.25;
}

- (void) mouseMoved: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger ni = [self idxAtY: pt.y];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];

    /* Safe Triangle: alt menü açıkken imleç alt menüye doğru yatay kayıyorsa hemen kapatma */
    if (subPopupWin && openSubIdx >= 0 && ni != openSubIdx &&
        (pt.x > lastSubMousePt.x + 1.5 || now < subSafeUntil)) {
        lastSubMousePt = pt;
        return;
    }
    lastSubMousePt = pt;

    if (ni != hoverIdx) {
        hoverIdx = ni;
        [self setNeedsDisplay: YES];
        if (subHoverTimer) { [subHoverTimer invalidate]; subHoverTimer = nil; }
        if (ni >= 0 && ni < [menu numberOfItems] && [[menu itemAtIndex: ni] hasSubmenu]) {
            pendingSubIdx = ni;
            subHoverTimer = [NSTimer scheduledTimerWithTimeInterval: 0.12
                                                             target: self
                                                           selector: @selector(onSubHoverTimer:)
                                                           userInfo: nil
                                                            repeats: NO];
        } else if (subPopupWin) {
            [self closeSubmenu];
        }
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSRect b = [self bounds];
    if (contentH > b.size.height && pt.x >= b.size.width - 14.0) {
        CGFloat frac = (pt.y - 4.0) / (b.size.height - 8.0);
        if (frac < 0.0) frac = 0.0;
        if (frac > 1.0) frac = 1.0;
        scrollY = frac * (contentH - b.size.height);
        [self setNeedsDisplay: YES];
        return;
    }
    NSInteger idx = [self idxAtY: pt.y];
    [self activateIndex: idx];
}

@end

@implementation NSMenu (PuntaGlobalPopup)

+ (void) punta_popUpContextMenu: (NSMenu *)menu
                    withEvent: (NSEvent *)event
                      forView: (NSView *)view
{
    if (gActivePopupWin) {
        [gActivePopupWin orderOut: nil];
        RELEASE(gActivePopupWin);
        gActivePopupWin = nil;
    }
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaCloseAllMenus"
                      object: [[NSProcessInfo processInfo] processName]];
    if (!menu || menu == [NSApp mainMenu] || [menu numberOfItems] == 0) return;

    [menu update];
    NSArray *items = [menu itemArray];
    CGFloat w = 160.0, h = 8.0;
    NSDictionary *attrs = [NSDictionary dictionaryWithObject: [NSFont systemFontOfSize: 12.0]
                                                      forKey: NSFontAttributeName];
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        NSMenuItem *it = [items objectAtIndex: i];
        if ([it isSeparatorItem]) {
            h += 7.0;
        } else {
            h += 22.0;
            NSString *lt = PUNTAL([it title], [it title]);
            NSSize sz = [lt sizeWithAttributes: attrs];
            if (sz.width + 30.0 > w) w = sz.width + 30.0;
        }
    }

    NSPoint sp = (event && [event window])
        ? [[event window] convertBaseToScreen: [event locationInWindow]]
        : [NSEvent mouseLocation];
    BOOL isPrimMon = YES;
    NSRect sr = puntaMonitorFrameForPoint(sp, &isPrimMon);
    CGFloat minY = NSMinY(sr) + (isPrimMon ? 88.0 : 8.0);
    CGFloat maxY = NSMaxY(sr) - (isPrimMon ? 28.0 : 8.0);
    CGFloat maxH = sr.size.height - (isPrimMon ? 124.0 : 24.0);
    if (maxH < 200.0) maxH = 200.0;
    if (h > maxH) { h = maxH; w += 14.0; }
    CGFloat mx = sp.x;
    CGFloat my = sp.y - h;
    if (mx + w > NSMaxX(sr) - 6.0) mx = NSMaxX(sr) - w - 6.0;
    if (mx < NSMinX(sr) + 6.0) mx = NSMinX(sr) + 6.0;
    if (my < minY) {
        my = (sp.y < minY) ? minY : sp.y;
    }
    if (my + h > maxY) my = maxY - h;
    if (my < minY) my = minY;

    gActivePopupWin = [[PuntaGlobalPopupWindow alloc]
        initWithContentRect: NSMakeRect(mx, my, w, h)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [gActivePopupWin setLevel: NSMainMenuWindowLevel + 10];
    [gActivePopupWin setAcceptsMouseMovedEvents: YES];
    [gActivePopupWin setDelegate: gActivePopupWin];

    PuntaGlobalPopupView *pv = [[[PuntaGlobalPopupView alloc]
        initWithFrame: NSMakeRect(0, 0, w, h) menu: menu ownerWin: gActivePopupWin popUp: nil] autorelease];
    [gActivePopupWin setContentView: pv];
    gLastPopupOpenTime = [NSDate timeIntervalSinceReferenceDate];
    [NSApp activateIgnoringOtherApps: YES];
    [gActivePopupWin makeKeyAndOrderFront: nil];
    [gActivePopupWin makeFirstResponder: pv];
    [gActivePopupWin orderFrontRegardless];
}

@end

@implementation NSPopUpButton (PuntaClickPopup)

- (void) punta_popUpMouseDown: (NSEvent *)event
{
    if (![self isEnabled] || [self numberOfItems] == 0) return;

    if (gActivePopupWin && [gActivePopupWin isVisible]) {
        [gActivePopupWin orderOut: nil];
        RELEASE(gActivePopupWin);
        gActivePopupWin = nil;
        return;
    }

    NSMenu *menu = [self menu];
    if (!menu) return;
    [menu update];

    NSArray *items = [menu itemArray];
    CGFloat w = [self bounds].size.width;
    if (w < 120.0) w = 120.0;
    CGFloat h = 8.0;
    NSDictionary *attrs = [NSDictionary dictionaryWithObject: [NSFont systemFontOfSize: 12.0]
                                                      forKey: NSFontAttributeName];
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        NSMenuItem *it = [items objectAtIndex: i];
        if ([it isSeparatorItem]) {
            h += 7.0;
        } else {
            h += 22.0;
            NSString *lt = PUNTAL([it title], [it title]);
            NSSize sz = [lt sizeWithAttributes: attrs];
            if (sz.width + 36.0 > w) w = sz.width + 36.0;
        }
    }

    NSRect btnBounds = [self bounds];
    CGFloat btnH = btnBounds.size.height;
    NSPoint winPt = [self convertPoint: NSMakePoint(0.0, [self isFlipped] ? btnH : 0.0) toView: nil];
    NSPoint sp = [[self window] convertBaseToScreen: winPt];
    BOOL isPrimMon = YES;
    NSRect sr = puntaMonitorFrameForPoint(sp, &isPrimMon);
    CGFloat minY = NSMinY(sr) + (isPrimMon ? 88.0 : 8.0);
    CGFloat maxY = NSMaxY(sr) - (isPrimMon ? 28.0 : 8.0);
    CGFloat mx = sp.x;
    CGFloat spaceBelow = (sp.y - 2.0) - minY;
    CGFloat spaceAbove = maxY - (sp.y + btnH + 2.0);
    CGFloat my;
    if (spaceBelow >= h) {
        my = sp.y - h - 2.0;
    } else if (spaceAbove >= spaceBelow) {
        if (h > spaceAbove && spaceAbove >= 110.0) { h = floor(spaceAbove); w += 14.0; }
        my = sp.y + btnH + 2.0;
        if (my + h > maxY) my = maxY - h;
    } else {
        if (h > spaceBelow && spaceBelow >= 110.0) { h = floor(spaceBelow); w += 14.0; }
        my = sp.y - h - 2.0;
    }
    if (mx + w > NSMaxX(sr) - 6.0) mx = NSMaxX(sr) - w - 6.0;
    if (mx < NSMinX(sr) + 6.0) mx = NSMinX(sr) + 6.0;
    if (my + h > maxY) my = maxY - h;
    if (my < minY) my = minY;

    gActivePopupWin = [[PuntaGlobalPopupWindow alloc]
        initWithContentRect: NSMakeRect(mx, my, w, h)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [gActivePopupWin setLevel: NSMainMenuWindowLevel + 10];
    [gActivePopupWin setAcceptsMouseMovedEvents: YES];
    [gActivePopupWin setDelegate: gActivePopupWin];

    PuntaGlobalPopupView *pv = [[[PuntaGlobalPopupView alloc]
        initWithFrame: NSMakeRect(0, 0, w, h) menu: menu ownerWin: gActivePopupWin popUp: self] autorelease];
    [gActivePopupWin setContentView: pv];
    gLastPopupOpenTime = [NSDate timeIntervalSinceReferenceDate];
    [NSApp activateIgnoringOtherApps: YES];
    [gActivePopupWin makeKeyAndOrderFront: nil];
    [gActivePopupWin makeFirstResponder: pv];
    [gActivePopupWin orderFrontRegardless];
}

@end

static NSColor *puntaThemeAccentColor(CGFloat alpha)
{
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaDesktopColor"];
    if (!hex || ![hex hasPrefix: @"#"] || [hex length] != 7) {
        return [NSColor colorWithCalibratedRed: 0.22 green: 0.44 blue: 0.74 alpha: alpha];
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
    return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: alpha];
}

static NSColor *puntaThemeContrastTextColor(NSColor *bg)
{
    NSColor *rgb = [bg colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
    if (!rgb) return [NSColor whiteColor];
    CGFloat lum = 0.299 * [rgb redComponent] + 0.587 * [rgb greenComponent] + 0.114 * [rgb blueComponent];
    if (lum < 0.55) {
        return [NSColor whiteColor];
    }
    return [NSColor colorWithCalibratedRed: 0.10 green: 0.10 blue: 0.14 alpha: 1.0];
}

static NSBezierPath *puntaRoundedRectPath(NSRect r, CGFloat rad)
{
    NSBezierPath *p = [NSBezierPath bezierPath];
    CGFloat maxR = MIN(r.size.width, r.size.height) * 0.5;
    if (rad > maxR) rad = maxR;
    if (rad < 0.5) {
        [p appendBezierPathWithRect: r];
        return p;
    }
    CGFloat minX = NSMinX(r), midX = NSMidX(r), maxX = NSMaxX(r);
    CGFloat minY = NSMinY(r), midY = NSMidY(r), maxY = NSMaxY(r);
    [p moveToPoint: NSMakePoint(minX, midY)];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(minX, maxY) toPoint: NSMakePoint(midX, maxY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(maxX, maxY) toPoint: NSMakePoint(maxX, midY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(maxX, minY) toPoint: NSMakePoint(midX, minY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(minX, minY) toPoint: NSMakePoint(minX, midY) radius: rad];
    [p closePath];
    return p;
}

@interface NSScroller (PuntaFlatScroller)
- (void) punta_drawKnob;
- (void) punta_drawKnobSlotInRect: (NSRect)slotRect highlight: (BOOL)flag;
- (void) punta_drawArrow: (NSScrollerArrow)whichArrow highlight: (BOOL)flag;
@end

@implementation NSScroller (PuntaFlatScroller)

- (void) punta_drawKnobSlotInRect: (NSRect)slotRect highlight: (BOOL)flag
{
    [[NSColor colorWithCalibratedWhite: 0.93 alpha: 1.0] setFill];
    NSRectFill(slotRect);
    [[NSColor colorWithCalibratedWhite: 0.80 alpha: 1.0] setStroke];
    [NSBezierPath strokeRect: NSInsetRect(slotRect, 0.5, 0.5)];
}

- (void) punta_drawKnob
{
    NSRect kr = [self rectForPart: NSScrollerKnob];
    if (NSIsEmptyRect(kr)) return;
    NSRect pill = NSInsetRect(kr, 2.5, 2.5);
    if (pill.size.width < 4.0 || pill.size.height < 4.0) pill = kr;
    CGFloat rad = MIN(pill.size.width, pill.size.height) * 0.45;
    NSBezierPath *p = puntaRoundedRectPath(pill, rad);
    [[NSColor colorWithCalibratedWhite: 0.72 alpha: 1.0] setFill];
    [p fill];
    [[NSColor colorWithCalibratedWhite: 0.50 alpha: 1.0] setStroke];
    [p setLineWidth: 1.0];
    [p stroke];
}

- (void) punta_drawArrow: (NSScrollerArrow)whichArrow highlight: (BOOL)flag
{
    NSScrollerPart part = (whichArrow == NSScrollerDecrementArrow)
        ? NSScrollerDecrementLine : NSScrollerIncrementLine;
    NSRect ar = [self rectForPart: part];
    if (NSIsEmptyRect(ar)) return;

    [[NSColor colorWithCalibratedWhite: (flag ? 0.82 : 0.93) alpha: 1.0] setFill];
    NSRectFill(ar);
    [[NSColor colorWithCalibratedWhite: 0.80 alpha: 1.0] setStroke];
    [NSBezierPath strokeRect: NSInsetRect(ar, 0.5, 0.5)];

    BOOL horiz = (ar.size.width > ar.size.height) ? NO : NO;
    NSRect b = [self bounds];
    horiz = (b.size.width > b.size.height);

    CGFloat cx = NSMidX(ar), cy = NSMidY(ar);
    NSBezierPath *tri = [NSBezierPath bezierPath];
    CGFloat s = 3.2;
    if (horiz) {
        if (whichArrow == NSScrollerDecrementArrow) {
            [tri moveToPoint: NSMakePoint(cx - s, cy)];
            [tri lineToPoint: NSMakePoint(cx + s * 0.7, cy - s)];
            [tri lineToPoint: NSMakePoint(cx + s * 0.7, cy + s)];
        } else {
            [tri moveToPoint: NSMakePoint(cx + s, cy)];
            [tri lineToPoint: NSMakePoint(cx - s * 0.7, cy - s)];
            [tri lineToPoint: NSMakePoint(cx - s * 0.7, cy + s)];
        }
    } else {
        BOOL flipped = [self isFlipped];
        BOOL up = (whichArrow == NSScrollerDecrementArrow);
        if ((up && flipped) || (!up && !flipped)) {
            [tri moveToPoint: NSMakePoint(cx, cy - s)];
            [tri lineToPoint: NSMakePoint(cx - s, cy + s * 0.7)];
            [tri lineToPoint: NSMakePoint(cx + s, cy + s * 0.7)];
        } else {
            [tri moveToPoint: NSMakePoint(cx, cy + s)];
            [tri lineToPoint: NSMakePoint(cx - s, cy - s * 0.7)];
            [tri lineToPoint: NSMakePoint(cx + s, cy - s * 0.7)];
        }
    }
    [tri closePath];
    [[NSColor colorWithCalibratedWhite: (flag ? 0.12 : 0.35) alpha: 1.0] setFill];
    [tri fill];
}

@end

@interface NSCell (PuntaFlatControls)
- (void) punta_cellDrawWithFrame: (NSRect)cellFrame inView: (NSView *)controlView;
@end

@implementation NSCell (PuntaFlatControls)
- (void) punta_cellDrawWithFrame: (NSRect)cellFrame inView: (NSView *)controlView
{
    if (![self isKindOfClass: [NSButtonCell class]]) {
        [self punta_cellDrawWithFrame: cellFrame inView: controlView];
        return;
    }

    /* 1. Flat modern NSPopUpButtonCell (single title + crisp chevron-down, no 90s hooked arrow) */
    if ([self isKindOfClass: [NSPopUpButtonCell class]]) {
        NSPopUpButtonCell *pc = (NSPopUpButtonCell *)self;
        NSRect r = NSInsetRect(cellFrame, 1.0, 1.0);
        if (r.size.width < 6.0 || r.size.height < 6.0) r = cellFrame;
        NSBezierPath *bg = puntaRoundedRectPath(r, PUNTA_RADIUS_CONTROL);
        BOOL enabled = [pc isEnabled];
        BOOL pressed = [pc isHighlighted];

        NSColor *fill = !enabled ? puntaColorToolbarBg()
                      : pressed  ? puntaColorControlPressedBg()
                                 : puntaColorControlBg();
        [fill setFill];
        [bg fill];
        [(enabled ? puntaColorBorder() : puntaColorHairline()) setStroke];
        [bg setLineWidth: 1.0];
        [bg stroke];

        NSMenuItem *sel = [pc selectedItem];
        NSString *title = sel ? [sel title] : [pc stringValue];
        NSColor *fg = enabled ? puntaColorTextPrimary() : puntaColorTextDisabled();
        if (title && [title length] > 0) {
            NSFont *f = [pc font] ? [pc font] : [NSFont systemFontOfSize: 12.0];
            NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
            [ps setLineBreakMode: NSLineBreakByTruncatingTail];
            NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
                f, NSFontAttributeName,
                fg, NSForegroundColorAttributeName,
                ps, NSParagraphStyleAttributeName, nil];
            NSSize sz = [title sizeWithAttributes: attrs];
            CGFloat tx = cellFrame.origin.x + 8.0;
            CGFloat ty = cellFrame.origin.y + floor((cellFrame.size.height - sz.height) * 0.5);
            CGFloat maxW = MAX(10.0, cellFrame.size.width - 28.0);
            [title drawInRect: NSMakeRect(tx, ty, maxW, sz.height + 2.0) withAttributes: attrs];
        }

        BOOL flipped = [controlView isFlipped];
        CGFloat cx = NSMaxX(cellFrame) - 12.0;
        CGFloat cy = NSMidY(cellFrame);
        CGFloat dy = flipped ? 2.5 : -2.5;
        NSBezierPath *chev = [NSBezierPath bezierPath];
        [chev setLineWidth: 1.5];
        [chev setLineCapStyle: NSRoundLineCapStyle];
        [chev setLineJoinStyle: NSRoundLineJoinStyle];
        [chev moveToPoint: NSMakePoint(cx - 3.5, cy - dy)];
        [chev lineToPoint: NSMakePoint(cx,       cy + dy)];
        [chev lineToPoint: NSMakePoint(cx + 3.5, cy - dy)];
        [(enabled ? puntaColorTextSecondary() : puntaColorTextDisabled()) setStroke];
        [chev stroke];
        return;
    }

    /* 2. Flat modern NSSwitchButton (checkbox) and NSRadioButton */
    NSButtonCell *bc = (NSButtonCell *)self;
    BOOL isSwitch = NO;
    BOOL isRadio = NO;
    if (![bc isBordered]) {
        NSString *in1 = [[bc image] name];
        NSString *in2 = [[bc alternateImage] name];
        if ((in1 && [in1 rangeOfString: @"Switch"].location != NSNotFound) ||
            (in2 && [in2 rangeOfString: @"Switch"].location != NSNotFound)) {
            isSwitch = YES;
        } else if ((in1 && [in1 rangeOfString: @"Radio"].location != NSNotFound) ||
                   (in2 && [in2 rangeOfString: @"Radio"].location != NSNotFound)) {
            isRadio = YES;
        }
    }
    if (!isSwitch && !isRadio) {
        [self punta_cellDrawWithFrame: cellFrame inView: controlView];
        return;
    }

    BOOL enabled = [bc isEnabled];
    BOOL on = ([bc state] == NSOnState);
    BOOL flipped = [controlView isFlipped];
    CGFloat boxSz = 14.0;
    CGFloat bx = cellFrame.origin.x + 2.0;
    CGFloat by = cellFrame.origin.y + floor((cellFrame.size.height - boxSz) * 0.5);
    NSRect boxR = NSMakeRect(bx, by, boxSz, boxSz);
    NSColor *accent = puntaThemeAccentColor(1.0);

    if (isSwitch) {
        NSBezierPath *bp = puntaRoundedRectPath(boxR, 3.0);
        if (on && enabled) {
            [accent setFill];
            [bp fill];
            [[accent shadowWithLevel: 0.15] setStroke];
        } else {
            [(enabled ? puntaColorControlBg() : puntaColorToolbarBg()) setFill];
            [bp fill];
            [(enabled ? puntaColorBorder() : puntaColorHairline()) setStroke];
        }
        [bp setLineWidth: 1.0];
        [bp stroke];

        if (on) {
            NSColor *chk = enabled ? puntaContrastTextColor(accent) : puntaColorTextDisabled();
            [chk setStroke];
            NSBezierPath *ck = [NSBezierPath bezierPath];
            [ck setLineWidth: 1.8];
            [ck setLineCapStyle: NSRoundLineCapStyle];
            [ck setLineJoinStyle: NSRoundLineJoinStyle];
            if (flipped) {
                [ck moveToPoint: NSMakePoint(bx + 3.2, by + 7.2)];
                [ck lineToPoint: NSMakePoint(bx + 6.0, by + 10.2)];
                [ck lineToPoint: NSMakePoint(bx + 10.8, by + 4.2)];
            } else {
                [ck moveToPoint: NSMakePoint(bx + 3.2, by + 6.8)];
                [ck lineToPoint: NSMakePoint(bx + 6.0, by + 3.8)];
                [ck lineToPoint: NSMakePoint(bx + 10.8, by + 9.8)];
            }
            [ck stroke];
        }
    } else {
        NSBezierPath *bp = [NSBezierPath bezierPathWithOvalInRect: boxR];
        if (on && enabled) {
            [accent setFill];
            [bp fill];
            [[accent shadowWithLevel: 0.15] setStroke];
        } else {
            [(enabled ? puntaColorControlBg() : puntaColorToolbarBg()) setFill];
            [bp fill];
            [(enabled ? puntaColorBorder() : puntaColorHairline()) setStroke];
        }
        [bp setLineWidth: 1.0];
        [bp stroke];
        if (on) {
            NSColor *dot = enabled ? puntaContrastTextColor(accent) : puntaColorTextDisabled();
            [dot setFill];
            [[NSBezierPath bezierPathWithOvalInRect: NSInsetRect(boxR, 4.0, 4.0)] fill];
        }
    }

    NSString *title = [bc title];
    if (title && [title length] > 0) {
        NSFont *f = [bc font] ? [bc font] : [NSFont systemFontOfSize: 12.0];
        NSColor *fg = enabled ? puntaColorTextPrimary() : puntaColorTextDisabled();
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            f, NSFontAttributeName, fg, NSForegroundColorAttributeName, nil];
        NSSize sz = [title sizeWithAttributes: attrs];
        CGFloat tx = bx + boxSz + 6.0;
        CGFloat ty = cellFrame.origin.y + floor((cellFrame.size.height - sz.height) * 0.5);
        [title drawAtPoint: NSMakePoint(tx, ty) withAttributes: attrs];
    }
}
@end

@interface NSSliderCell (PuntaSliderTheme)
- (void) punta_drawBarInside: (NSRect)rect flipped: (BOOL)flipped;
- (void) punta_drawKnob: (NSRect)knobRect;
@end

@implementation NSSliderCell (PuntaSliderTheme)

- (void) punta_drawBarInside: (NSRect)rect flipped: (BOOL)flipped
{
    BOOL horiz = (rect.size.width >= rect.size.height);
    double minV = [self minValue];
    double maxV = [self maxValue];
    double val  = [self doubleValue];
    double frac = (maxV > minV) ? ((val - minV) / (maxV - minV)) : 0.0;
    if (frac < 0.0) frac = 0.0;
    if (frac > 1.0) frac = 1.0;

    if (horiz) {
        CGFloat trackH = 6.0;
        CGFloat padX = 6.0;
        CGFloat trackW = (rect.size.width > padX * 2.0) ? (rect.size.width - padX * 2.0) : rect.size.width;
        CGFloat trackX = rect.origin.x + ((rect.size.width > padX * 2.0) ? padX : 0.0);
        CGFloat trackY = rect.origin.y + floor((rect.size.height - trackH) * 0.5);
        NSRect trackR = NSMakeRect(trackX, trackY, trackW, trackH);
        NSBezierPath *tp = [NSBezierPath bezierPathWithRoundedRect: trackR xRadius: 3.0 yRadius: 3.0];
        [[NSColor colorWithCalibratedWhite: 0.86 alpha: 1.0] setFill];
        [tp fill];

        CGFloat fillW = floor(trackW * frac);
        if (fillW > 2.0) {
            NSRect fillR = NSMakeRect(trackX, trackY, fillW, trackH);
            NSBezierPath *fp = [NSBezierPath bezierPathWithRoundedRect: fillR xRadius: 3.0 yRadius: 3.0];
            [puntaThemeAccentColor(1.0) setFill];
            [fp fill];
        }
        [puntaColorBorder() setStroke];
        [tp setLineWidth: 1.0];
        [tp stroke];
    } else {
        CGFloat trackW = 6.0;
        CGFloat padY = 6.0;
        CGFloat trackH = (rect.size.height > padY * 2.0) ? (rect.size.height - padY * 2.0) : rect.size.height;
        CGFloat trackY = rect.origin.y + ((rect.size.height > padY * 2.0) ? padY : 0.0);
        CGFloat trackX = rect.origin.x + floor((rect.size.width - trackW) * 0.5);
        NSRect trackR = NSMakeRect(trackX, trackY, trackW, trackH);
        NSBezierPath *tp = [NSBezierPath bezierPathWithRoundedRect: trackR xRadius: 3.0 yRadius: 3.0];
        [[NSColor colorWithCalibratedWhite: 0.86 alpha: 1.0] setFill];
        [tp fill];

        CGFloat fillH = floor(trackH * frac);
        if (fillH > 2.0) {
            CGFloat fy = flipped ? (trackY + trackH - fillH) : trackY;
            NSRect fillR = NSMakeRect(trackX, fy, trackW, fillH);
            NSBezierPath *fp = [NSBezierPath bezierPathWithRoundedRect: fillR xRadius: 3.0 yRadius: 3.0];
            [puntaThemeAccentColor(1.0) setFill];
            [fp fill];
        }
        [puntaColorBorder() setStroke];
        [tp setLineWidth: 1.0];
        [tp stroke];
    }
}

- (void) punta_drawKnob: (NSRect)knobRect
{
    CGFloat kw = (knobRect.size.width < 12.0) ? 14.0 : ((knobRect.size.width > 18.0) ? 14.0 : knobRect.size.width);
    CGFloat kh = (knobRect.size.height < 14.0) ? 16.0 : ((knobRect.size.height > 20.0) ? 18.0 : knobRect.size.height);
    CGFloat kx = floor(NSMidX(knobRect) - kw * 0.5) + 0.5;
    CGFloat ky = floor(NSMidY(knobRect) - kh * 0.5) + 0.5;
    NSRect kr = NSMakeRect(kx, ky, kw - 1.0, kh - 1.0);
    NSBezierPath *kp = [NSBezierPath bezierPathWithRoundedRect: kr xRadius: 3.0 yRadius: 3.0];
    [[NSColor colorWithCalibratedWhite: ([self isEnabled] ? 0.96 : 0.88) alpha: 1.0] setFill];
    [kp fill];
    [[NSColor colorWithCalibratedWhite: ([self isEnabled] ? 0.28 : 0.55) alpha: 1.0] setStroke];
    [kp setLineWidth: 1.0];
    [kp stroke];

    [[NSColor colorWithCalibratedWhite: 0.55 alpha: 1.0] setStroke];
    CGFloat cx = floor(NSMidX(kr)) + 0.5;
    [NSBezierPath strokeLineFromPoint: NSMakePoint(cx - 2.0, ky + 3.5) toPoint: NSMakePoint(cx - 2.0, ky + kh - 4.5)];
    [NSBezierPath strokeLineFromPoint: NSMakePoint(cx + 2.0, ky + 3.5) toPoint: NSMakePoint(cx + 2.0, ky + kh - 4.5)];
}

@end

extern void PuntaInstallFileDialogs(void);

@interface NSApplication (PuntaInfoPanel)
- (void) punta_orderFrontStandardInfoPanelWithOptions: (NSDictionary *)options;
- (void) punta_orderFrontStandardAboutPanelWithOptions: (NSDictionary *)options;
@end

@implementation NSApplication (PuntaInfoPanel)

static void puntaShowPuntaInfoPanel(NSDictionary *options)
{
    static NSPanel *infoPanel = nil;
    if (infoPanel) {
        [infoPanel orderOut: nil];
        [infoPanel release];
        infoPanel = nil;
    }

    NSBundle *mb = [NSBundle mainBundle];
    NSDictionary *info = [mb infoDictionary];
    NSString *proc = [[NSProcessInfo processInfo] processName];
    NSString *dispName = [options objectForKey: @"ApplicationName"];
    if (!dispName || [dispName length] == 0) dispName = [info objectForKey: @"ApplicationName"];
    if (!dispName || [dispName length] == 0) dispName = proc;
    if ([dispName isEqualToString: @"Lighthouse"] || [proc isEqualToString: @"Lighthouse"] ||
        [dispName isEqualToString: @"PuntaFinder"] || [proc isEqualToString: @"PuntaFinder"]) {
        dispName = PUNTAL(@"Lighthouse", @"Lighthouse");
    } else if ([dispName isEqualToString: @"Settings"] || [proc isEqualToString: @"Settings"] ||
               [dispName isEqualToString: @"PuntaSettings"] || [proc isEqualToString: @"PuntaSettings"]) {
        dispName = PUNTAL(@"System Settings", @"System Settings");
    } else {
        dispName = puntaFriendlyAppName(dispName);
    }

    NSString *desc = [options objectForKey: @"ApplicationDescription"];
    if (!desc) desc = [info objectForKey: @"ApplicationDescription"];
    if (!desc || [desc length] == 0) desc = @"Punta Operating System Application";

    NSString *ver = [options objectForKey: @"ApplicationVersion"];
    if (!ver) ver = [info objectForKey: @"ApplicationRelease"];
    if (!ver || [ver length] == 0) ver = @"1.0";

    NSImage *icon = nil;
    NSFileManager *fm = [NSFileManager defaultManager];
    if (([proc isEqualToString: @"Lighthouse"] || [proc isEqualToString: @"PuntaFinder"]) &&
        [fm fileExistsAtPath: @"/Library/Icons/96x96/file_manager.png"]) {
        icon = [[[NSImage alloc] initWithContentsOfFile: @"/Library/Icons/96x96/file_manager.png"] autorelease];
    } else if (([proc isEqualToString: @"Settings"] || [proc isEqualToString: @"PuntaSettings"]) &&
               [fm fileExistsAtPath: @"/Library/Icons/96x96/settings.png"]) {
        icon = [[[NSImage alloc] initWithContentsOfFile: @"/Library/Icons/96x96/settings.png"] autorelease];
    }
    if (!icon) {
        NSString *nsIcon = [info objectForKey: @"NSIcon"];
        NSString *resDir = [mb resourcePath];
        if (nsIcon && [nsIcon length] > 0 && resDir) {
            NSString *ip = [resDir stringByAppendingPathComponent: nsIcon];
            if ([fm fileExistsAtPath: ip]) {
                icon = [[[NSImage alloc] initWithContentsOfFile: ip] autorelease];
            }
        }
    }
    if (!icon && [fm fileExistsAtPath: @"/Library/Icons/96x96/punta_emblem.png"]) {
        icon = [[[NSImage alloc] initWithContentsOfFile: @"/Library/Icons/96x96/punta_emblem.png"] autorelease];
    }
    if (icon) [icon setCacheMode: NSImageCacheNever];

    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 360.0, h = 210.0;
    infoPanel = [[NSPanel alloc]
        initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - h / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [infoPanel setTitle: [NSString stringWithFormat: @"%@ — %@", PUNTAL(@"Info", @"Info"), dispName]];
    [infoPanel setReleasedWhenClosed: NO];

    NSView *cv = [infoPanel contentView];
    if (icon) {
        NSImageView *iv = [[[NSImageView alloc] initWithFrame: NSMakeRect((w - 64.0) / 2.0, h - 78.0, 64.0, 64.0)] autorelease];
        [iv setImage: icon];
        [iv setImageScaling: NSImageScaleProportionallyUpOrDown];
        [cv addSubview: iv];
    }

    NSTextField *nameLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, h - 110, w - 32, 26)] autorelease];
    [nameLbl setStringValue: dispName];
    [nameLbl setFont: [NSFont boldSystemFontOfSize: 16.0]];
    [nameLbl setAlignment: NSCenterTextAlignment];
    [nameLbl setBezeled: NO]; [nameLbl setDrawsBackground: NO]; [nameLbl setEditable: NO];
    [cv addSubview: nameLbl];

    NSTextField *verLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, h - 130, w - 32, 18)] autorelease];
    [verLbl setStringValue: [NSString stringWithFormat: @"Punta OS · v%@", ver]];
    [verLbl setFont: [NSFont systemFontOfSize: 11.0]];
    [verLbl setTextColor: [NSColor colorWithCalibratedWhite: 0.35 alpha: 1.0]];
    [verLbl setAlignment: NSCenterTextAlignment];
    [verLbl setBezeled: NO]; [verLbl setDrawsBackground: NO]; [verLbl setEditable: NO];
    [cv addSubview: verLbl];

    NSTextField *descLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, h - 166, w - 32, 32)] autorelease];
    [descLbl setStringValue: desc];
    [descLbl setFont: [NSFont systemFontOfSize: 11.5]];
    [descLbl setAlignment: NSCenterTextAlignment];
    [descLbl setBezeled: NO]; [descLbl setDrawsBackground: NO]; [descLbl setEditable: NO];
    [cv addSubview: descLbl];

    NSTextField *copyLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 12, w - 32, 18)] autorelease];
    [copyLbl setStringValue: PUNTAL(@"© 2026 Punta Operating System", @"© 2026 Punta Operating System")];
    [copyLbl setFont: [NSFont systemFontOfSize: 10.0]];
    [copyLbl setTextColor: [NSColor colorWithCalibratedWhite: 0.45 alpha: 1.0]];
    [copyLbl setAlignment: NSCenterTextAlignment];
    [copyLbl setBezeled: NO]; [copyLbl setDrawsBackground: NO]; [copyLbl setEditable: NO];
    [cv addSubview: copyLbl];

    [infoPanel makeKeyAndOrderFront: nil];
}

- (void) punta_orderFrontStandardInfoPanelWithOptions: (NSDictionary *)options
{
    puntaShowPuntaInfoPanel(options);
}

- (void) punta_orderFrontStandardAboutPanelWithOptions: (NSDictionary *)options
{
    puntaShowPuntaInfoPanel(options);
}

@end

@implementation PuntaTheme

- (void) activate
{
    [super activate];

    NSString *procName = [[NSProcessInfo processInfo] processName];
    isMenuClient = !([procName isEqualToString: @"MenuServer"] ||
                     [procName isEqualToString: @"Dock"] ||
                     [procName isEqualToString: @"PuntaMenuServer"] ||
                     [procName isEqualToString: @"PuntaDock"]);

    [[NSUserDefaults standardUserDefaults]
        setObject: @"NSWindows95InterfaceStyle"
           forKey: @"NSScrollViewInterfaceStyle"];

    static BOOL popupSwizzled = NO;
    if (!popupSwizzled) {
        popupSwizzled = YES;
        Method origM = class_getClassMethod([NSMenu class], @selector(popUpContextMenu:withEvent:forView:));
        Method newM  = class_getClassMethod([NSMenu class], @selector(punta_popUpContextMenu:withEvent:forView:));
        if (origM && newM) {
            method_exchangeImplementations(origM, newM);
        }
        Method origPop = class_getInstanceMethod([NSPopUpButton class], @selector(mouseDown:));
        Method newPop  = class_getInstanceMethod([NSPopUpButton class], @selector(punta_popUpMouseDown:));
        if (origPop && newPop) {
            method_exchangeImplementations(origPop, newPop);
        }

        Method origKnob = class_getInstanceMethod([NSScroller class], @selector(drawKnob));
        Method newKnob  = class_getInstanceMethod([NSScroller class], @selector(punta_drawKnob));
        if (origKnob && newKnob) {
            method_exchangeImplementations(origKnob, newKnob);
        }
        Method origSlot = class_getInstanceMethod([NSScroller class], @selector(drawKnobSlotInRect:highlight:));
        Method newSlot  = class_getInstanceMethod([NSScroller class], @selector(punta_drawKnobSlotInRect:highlight:));
        if (origSlot && newSlot) {
            method_exchangeImplementations(origSlot, newSlot);
        }
        Method origArr = class_getInstanceMethod([NSScroller class], @selector(drawArrow:highlight:));
        Method newArr  = class_getInstanceMethod([NSScroller class], @selector(punta_drawArrow:highlight:));
        if (origArr && newArr) {
            method_exchangeImplementations(origArr, newArr);
        }
        Method origSBar = class_getInstanceMethod([NSSliderCell class], @selector(drawBarInside:flipped:));
        Method newSBar  = class_getInstanceMethod([NSSliderCell class], @selector(punta_drawBarInside:flipped:));
        if (origSBar && newSBar) {
            method_exchangeImplementations(origSBar, newSBar);
        }
        Method origSKnob = class_getInstanceMethod([NSSliderCell class], @selector(drawKnob:));
        Method newSKnob  = class_getInstanceMethod([NSSliderCell class], @selector(punta_drawKnob:));
        if (origSKnob && newSKnob) {
            method_exchangeImplementations(origSKnob, newSKnob);
        }
        Method origCellDraw = class_getInstanceMethod([NSCell class], @selector(drawWithFrame:inView:));
        Method newCellDraw  = class_getInstanceMethod([NSCell class], @selector(punta_cellDrawWithFrame:inView:));
        if (origCellDraw && newCellDraw) {
            method_exchangeImplementations(origCellDraw, newCellDraw);
        }
        Method origOrd = class_getInstanceMethod([NSWindow class], @selector(orderWindow:relativeTo:));
        Method newOrd  = class_getInstanceMethod([NSWindow class], @selector(punta_orderWindow:relativeTo:));
        if (origOrd && newOrd) {
            method_exchangeImplementations(origOrd, newOrd);
        }
        Method origEd = class_getInstanceMethod([NSTextField class], @selector(setEditable:));
        Method newEd  = class_getInstanceMethod([NSTextField class], @selector(punta_setEditable:));
        if (origEd && newEd) {
            method_exchangeImplementations(origEd, newEd);
        }
        Method origInfo = class_getInstanceMethod([NSApplication class], @selector(orderFrontStandardInfoPanelWithOptions:));
        Method newInfo  = class_getInstanceMethod([NSApplication class], @selector(punta_orderFrontStandardInfoPanelWithOptions:));
        if (origInfo && newInfo) {
            method_exchangeImplementations(origInfo, newInfo);
        }
        Method origAbout = class_getInstanceMethod([NSApplication class], @selector(orderFrontStandardAboutPanelWithOptions:));
        Method newAbout  = class_getInstanceMethod([NSApplication class], @selector(punta_orderFrontStandardAboutPanelWithOptions:));
        if (origAbout && newAbout) {
            method_exchangeImplementations(origAbout, newAbout);
        }
        PuntaInstallFileDialogs();
    }

    if (!observersRegistered) {
        observersRegistered = YES;
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        if (isMenuClient) {
            [nc addObserver: self
                   selector: @selector(_appDidActivate:)
                       name: NSApplicationDidFinishLaunchingNotification
                     object: nil];
            [nc addObserver: self
                   selector: @selector(_appDidActivate:)
                       name: NSApplicationDidBecomeActiveNotification
                     object: nil];
            [nc addObserver: self
                   selector: @selector(_appDidResignActive:)
                       name: NSApplicationDidResignActiveNotification
                     object: nil];
            [nc addObserver: self
                   selector: @selector(_appDidActivate:)
                       name: NSWindowDidBecomeKeyNotification
                     object: nil];
            [nc addObserver: self
                   selector: @selector(_appDidActivate:)
                       name: NSWindowDidBecomeMainNotification
                     object: nil];
            [nc addObserver: self
                   selector: @selector(_onSelectionChanged:)
                       name: NSTextViewDidChangeSelectionNotification
                     object: nil];

            /* Uygulama kapanınca PuntaMenuServer'a bildir */
            [nc addObserver: self
                   selector: @selector(_appWillTerminate:)
                       name: NSApplicationWillTerminateNotification
                     object: nil];
            [[NSDistributedNotificationCenter defaultCenter]
                addObserver: self
                   selector: @selector(_appDidActivate:)
                       name: @"PuntaMenuServerReady"
                     object: nil];
            [[NSDistributedNotificationCenter defaultCenter]
                addObserver: self
                   selector: @selector(_onRequestMenuExport:)
                       name: @"PuntaRequestMenuExport"
                     object: [[NSProcessInfo processInfo] processName]];
            [[NSDistributedNotificationCenter defaultCenter]
                addObserver: self
                   selector: @selector(_onRequestMenuExport:)
                       name: @"PuntaRequestMenuExport"
                     object: [NSString stringWithFormat: @"%d", (int)getpid()]];
        }
        [nc addObserver: self
               selector: @selector(_closeGlobalPopup:)
                   name: NSApplicationDidResignActiveNotification
                 object: nil];
        [nc addObserver: self
               selector: @selector(_onWindowResignKey:)
                   name: NSWindowDidResignKeyNotification
                 object: nil];
        [[NSDistributedNotificationCenter defaultCenter]
            addObserver: self
               selector: @selector(_closeGlobalPopup:)
                   name: @"PuntaCloseAllMenus"
                 object: nil];

        /* Dock'tan tıklanınca gizli veya arkada kalmış uygulamayı öne getir ve odakla */
        [[NSDistributedNotificationCenter defaultCenter]
            addObserver: self
               selector: @selector(_onDockActivateApp:)
                   name: @"PuntaActivateApp"
                 object: procName];

        /* Dock sağ tuş menüsünden "Yeni Pencere" istendiğinde çalışan uygulamada pencere aç */
        [[NSDistributedNotificationCenter defaultCenter]
            addObserver: self
               selector: @selector(_onDockNewWindow:)
                   name: @"PuntaNewWindow"
                 object: procName];
        [[NSDistributedNotificationCenter defaultCenter]
            addObserver: self
               selector: @selector(_onDockNewWindow:)
                   name: @"PuntaNewWindow"
                 object: [NSString stringWithFormat: @"%d", (int)getpid()]];

        /* PuntaMenuServer sonradan hazır olursa aktif uygulamanın menüsünü yeniden gönder */
        [[NSDistributedNotificationCenter defaultCenter]
            addObserver: self
               selector: @selector(_onMenuServerReady:)
                   name: @"PuntaMenuServerReady"
                 object: nil];

        /* Global sürükle-bırak için pencere koordinatlarını paylaş ve bırakılan dosyayı aç */
        if (![procName isEqualToString: @"Lighthouse"] &&
            ![procName isEqualToString: @"Dock"] &&
            ![procName isEqualToString: @"MenuServer"] &&
            ![procName isEqualToString: @"Greeter"] &&
            ![procName isEqualToString: @"PuntaFinder"] &&
            ![procName isEqualToString: @"PuntaDock"] &&
            ![procName isEqualToString: @"PuntaMenuServer"] &&
            ![procName isEqualToString: @"PuntaGreeter"]) {
            [nc addObserver: self selector: @selector(_syncWindowRects:) name: NSApplicationDidFinishLaunchingNotification object: nil];
            [nc addObserver: self selector: @selector(_syncWindowRects:) name: NSWindowDidBecomeKeyNotification object: nil];
            [nc addObserver: self selector: @selector(_syncWindowRects:) name: NSWindowDidMoveNotification object: nil];
            [nc addObserver: self selector: @selector(_syncWindowRects:) name: NSWindowDidResizeNotification object: nil];
            [nc addObserver: self selector: @selector(_syncWindowRects:) name: NSWindowWillCloseNotification object: nil];
            [nc addObserver: self selector: @selector(_syncWindowRects:) name: NSWindowDidMiniaturizeNotification object: nil];
            [nc addObserver: self selector: @selector(_syncWindowRects:) name: NSWindowDidDeminiaturizeNotification object: nil];
            [nc addObserver: self selector: @selector(_syncWindowRects:) name: NSApplicationDidHideNotification object: nil];
            [nc addObserver: self selector: @selector(_syncWindowRects:) name: NSApplicationDidUnhideNotification object: nil];
            [[NSDistributedNotificationCenter defaultCenter]
                addObserver: self
                   selector: @selector(_onGlobalDropFiles:)
                       name: @"PuntaGlobalDropFiles"
                     object: [NSString stringWithFormat: @"%d", (int)getpid()]];
        }
    }
}

- (void) _closeGlobalPopup: (NSNotification *)notif
{
    if (([NSDate timeIntervalSinceReferenceDate] - gLastPopupOpenTime) < 0.25) {
        return;
    }
    if (gActivePopupWin) {
        [gActivePopupWin orderOut: nil];
    }
}

- (void) _onWindowResignKey: (NSNotification *)notif
{
    if (([NSDate timeIntervalSinceReferenceDate] - gLastPopupOpenTime) < 0.25) {
        return;
    }
    if (gActivePopupWin && [notif object] == gActivePopupWin) {
        [gActivePopupWin orderOut: nil];
    }
}

- (void) _appWillTerminate: (NSNotification *)notif
{
    NSString *procName = [[NSProcessInfo processInfo] processName];
    NSString *wpath = [NSString stringWithFormat: @"/tmp/punta_win_%d_%d.plist", (int)getuid(), (int)getpid()];
    unlink([wpath UTF8String]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaAppTerminated"
                      object: procName
                    userInfo: nil
          deliverImmediately: YES];
}

- (void) _syncWindowRects: (NSNotification *)notif
{
    if ([[notif name] isEqualToString: NSApplicationDidFinishLaunchingNotification]) {
        const char *coldEnv = getenv("PUNTA_COLD_DROP_REQ_ID");
        if (coldEnv && coldEnv[0] != '\0') {
            NSString *coldReqId = [NSString stringWithUTF8String: coldEnv];
            unsetenv("PUNTA_COLD_DROP_REQ_ID");
            NSString *rtDir = puntaRuntimeDir();
            NSString *reqPath = rtDir ? [rtDir stringByAppendingPathComponent:
                                 [NSString stringWithFormat: @"drop_req_%@.plist", coldReqId]] : nil;
            NSDictionary *reqDict = reqPath ? [NSDictionary dictionaryWithContentsOfFile: reqPath] : nil;
            if (reqPath) unlink([reqPath UTF8String]);
            if (reqDict) {
                NSString *dReqId = [reqDict objectForKey: @"reqId"];
                NSArray *dPaths = [reqDict objectForKey: @"paths"];
                if (dReqId && [dReqId isEqualToString: coldReqId] && dPaths && [dPaths count] > 0) {
                    [self _processDropPaths: dPaths forReqId: coldReqId];
                }
            }
        }
    }
    NSString *wpath = [NSString stringWithFormat: @"/tmp/punta_win_%d_%d.plist", (int)getuid(), (int)getpid()];
    NSWindow *closingWin = ([[notif name] isEqualToString: NSWindowWillCloseNotification]) ? [notif object] : nil;
    NSMutableArray *rects = [NSMutableArray array];
    NSArray *wins = [NSApp windows];
    NSUInteger i;
    for (i = 0; i < [wins count]; i++) {
        NSWindow *w = [wins objectAtIndex: i];
        if (w == closingWin) continue;
        if ([w isVisible] && ![w isMiniaturized] && ([w styleMask] & NSTitledWindowMask)) {
            NSRect f = [w frame];
            [rects addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                [NSNumber numberWithDouble: f.origin.x], @"x",
                [NSNumber numberWithDouble: f.origin.y], @"y",
                [NSNumber numberWithDouble: f.size.width], @"w",
                [NSNumber numberWithDouble: f.size.height], @"h",
                nil]];
        }
    }
    if ([rects count] == 0) {
        unlink([wpath UTF8String]);
    } else {
        unsigned long long myTicks = 0ULL;
        char myState = '\0';
        puntaReadProcStatAndTicks(getpid(), &myState, &myTicks);
        id del = [NSApp delegate];
        NSWindow *mw = [NSApp modalWindow];
        BOOL acceptsFiles = (del && ([del respondsToSelector: @selector(application:openFile:)] ||
                                     [del respondsToSelector: @selector(application:openFiles:)])) ||
                            (mw && [[mw delegate] respondsToSelector: @selector(puntaNavigateToDroppedFolder:)]);
        NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSNumber numberWithInt: (int)getpid()], @"pid",
            [NSNumber numberWithUnsignedLongLong: myTicks], @"startTicks",
            [NSNumber numberWithBool: acceptsFiles], @"acceptsFiles",
            [[NSProcessInfo processInfo] processName], @"proc",
            rects, @"rects",
            nil];
        [info writeToFile: wpath atomically: YES];
    }
}

- (void) _processDropPaths: (NSArray *)paths forReqId: (NSString *)reqId
{
    if (!paths || [paths count] == 0) return;

    [NSApp unhide: nil];
    [NSApp activateIgnoringOtherApps: YES];

    BOOL supported = NO;
    NSUInteger accepted = 0;
    NSMutableArray *failed = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];

    NSWindow *mw = [NSApp modalWindow];
    if (mw && [[mw delegate] respondsToSelector: @selector(puntaNavigateToDroppedFolder:)]) {
        supported = YES;
        NSString *first = [paths objectAtIndex: 0];
        if (first && [fm fileExistsAtPath: first]) {
            [mw makeKeyAndOrderFront: nil];
            [[mw delegate] performSelector: @selector(puntaNavigateToDroppedFolder:) withObject: first];
            accepted = 1;
        } else if (first) {
            [failed addObject: [first lastPathComponent]];
        }
        NSUInteger ri;
        for (ri = 1; ri < [paths count]; ri++) {
            [failed addObject: [[paths objectAtIndex: ri] lastPathComponent]];
        }
    } else {
        NSArray *wins = [NSApp windows];
        NSUInteger i;
        for (i = 0; i < [wins count]; i++) {
            NSWindow *w = [wins objectAtIndex: i];
            if ([w isVisible] && ([w styleMask] & NSTitledWindowMask)) {
                [w makeKeyAndOrderFront: nil];
                break;
            }
        }
        id del = [NSApp delegate];
        if (del && [del respondsToSelector: @selector(application:openFile:)]) {
            supported = YES;
            for (i = 0; i < [paths count]; i++) {
                NSString *p = [paths objectAtIndex: i];
                if (p && [fm isReadableFileAtPath: p] && [del application: NSApp openFile: p]) {
                    accepted++;
                } else {
                    [failed addObject: (p ? [p lastPathComponent] : @"?")];
                }
            }
        }
    }

    if (reqId && [reqId length] > 0) {
        unsigned long long myTicks = 0ULL;
        char myState = '\0';
        puntaReadProcStatAndTicks(getpid(), &myState, &myTicks);
        NSString *rtDir = puntaRuntimeDir();
        if (rtDir) {
            NSString *ackPath = [rtDir stringByAppendingPathComponent:
                                 [NSString stringWithFormat: @"drop_ack_%@.plist", reqId]];
            NSDictionary *ack = [NSDictionary dictionaryWithObjectsAndKeys:
                reqId, @"reqId",
                [NSNumber numberWithInt: (int)getpid()], @"pid",
                [NSNumber numberWithUnsignedLongLong: myTicks], @"startTicks",
                [NSNumber numberWithBool: supported], @"supported",
                [NSNumber numberWithUnsignedInteger: [paths count]], @"total",
                [NSNumber numberWithUnsignedInteger: accepted], @"accepted",
                failed, @"failed",
                nil];
            [ack writeToFile: ackPath atomically: YES];
        }
    }
}

- (void) _onGlobalDropFiles: (NSNotification *)notif
{
    NSArray *paths = [[notif userInfo] objectForKey: @"paths"];
    NSString *reqId = [[notif userInfo] objectForKey: @"reqId"];
    [self _processDropPaths: paths forReqId: reqId];
}

- (void) _onMenuServerReady: (NSNotification *)notif
{
    if ([NSApp isActive] || [NSApp keyWindow] != nil || [NSApp mainWindow] != nil) {
        [self exportCurrentMenu];
    }
}

- (void) _onSelectionChanged: (NSNotification *)notif
{
    if ([NSApp isActive]) {
        [NSObject cancelPreviousPerformRequestsWithTarget: self
                                                 selector: @selector(_exportCurrentMenuIfActive)
                                                   object: nil];
        [self performSelector: @selector(_exportCurrentMenuIfActive)
                   withObject: nil
                   afterDelay: 0.05];
    }
}

- (void) _onDockActivateApp: (NSNotification *)notif
{
    [NSApp unhide: nil];
    [NSApp activateIgnoringOtherApps: YES];

    NSArray *wins = [NSApp windows];
    NSUInteger i;
    NSWindow *fallbackWin = nil;
    BOOL raised = NO;
    for (i = 0; i < [wins count]; i++) {
        NSWindow *w = [wins objectAtIndex: i];
        if ([w styleMask] & NSTitledWindowMask) {
            if (!fallbackWin) fallbackWin = w;
            if ([w isMiniaturized]) {
                [w deminiaturize: nil];
                [w makeKeyAndOrderFront: nil];
                raised = YES;
                break;
            }
            if ([w isVisible]) {
                [w makeKeyAndOrderFront: nil];
                raised = YES;
                break;
            }
        }
    }
    if (!raised && fallbackWin) {
        [fallbackWin makeKeyAndOrderFront: nil];
    }
    [self exportCurrentMenu];
}

- (void) _onDockNewWindow: (NSNotification *)notif
{
    [NSApp unhide: nil];
    [NSApp activateIgnoringOtherApps: YES];
    id del = [NSApp delegate];
    if (del && [del respondsToSelector: @selector(actionNewFinderWindow:)]) {
        [del performSelector: @selector(actionNewFinderWindow:) withObject: nil];
    } else if (del && [del respondsToSelector: @selector(actionNewWindow:)]) {
        [del performSelector: @selector(actionNewWindow:) withObject: nil];
    } else {
        [NSApp sendAction: @selector(newDocument:) to: nil from: nil];
    }
    [self exportCurrentMenu];
}

- (void) dealloc
{
    if (observersRegistered) {
        [[NSNotificationCenter defaultCenter] removeObserver: self];
        [[NSDistributedNotificationCenter defaultCenter] removeObserver: self];
    }
    [menuSnapshot release];
    menuSnapshot = nil;
    [super dealloc];
}

- (void) _hideLocalMenuWindow
{
    if (!isMenuClient) return;
    NSMenu *mainMenu = [NSApp mainMenu];
    if (mainMenu) {
        NSWindow *mw = [mainMenu window];
        if (mw && [mw isVisible]) {
            [mw orderOut: nil];
        }
    }
}

- (void) _showLocalMenuWindow
{
    if (!isMenuClient) return;
    NSMenu *mainMenu = [NSApp mainMenu];
    if (mainMenu) {
        NSWindow *mw = [mainMenu window];
        if (mw && ![mw isVisible]) {
            [mw orderFront: nil];
        }
    }
}

- (NSArray *) _serializeMenu: (NSMenu *)menu depth: (int)depth pathPrefix: (NSString *)prefix snapshot: (NSMutableDictionary *)snap
{
    if (!menu || depth > 5) return nil;

    if (depth > 0) {
        [menu update];
    }

    NSMutableArray *result = [NSMutableArray array];
    NSArray *items = [menu itemArray];
    NSUInteger i, count = [items count];

    for (i = 0; i < count; i++) {
        NSMenuItem *item = [items objectAtIndex: i];
        NSMutableDictionary *dict = [NSMutableDictionary dictionary];
        NSString *pathKey = prefix
            ? [NSString stringWithFormat: @"%@/%lu", prefix, (unsigned long)i]
            : [NSString stringWithFormat: @"%lu", (unsigned long)i];

        if ([item isSeparatorItem]) {
            [dict setObject: [NSNumber numberWithBool: YES] forKey: @"separator"];
            [result addObject: dict];
            continue;
        }

        NSString *title = [item title];
        NSString *actStr = [item action] ? NSStringFromSelector([item action]) : @"";
        BOOL itemEnabled = [item isEnabled];
        id tgt = [item target];
        if (itemEnabled && tgt && [tgt respondsToSelector: @selector(validateMenuItem:)]) {
            itemEnabled = [tgt validateMenuItem: item];
        }
        [dict setObject: (title ? title : @"") forKey: @"title"];
        [dict setObject: [NSNumber numberWithBool: NO] forKey: @"separator"];
        [dict setObject: [NSNumber numberWithBool: itemEnabled] forKey: @"enabled"];
        [dict setObject: pathKey forKey: @"itemId"];
        [dict setObject: [NSNumber numberWithUnsignedInteger: menuRevision] forKey: @"rev"];

        if (snap) {
            [snap setObject: [NSDictionary dictionaryWithObjectsAndKeys:
                [NSValue valueWithPointer: item], @"ptr",
                (title ? title : @""), @"title",
                actStr, @"action",
                nil]
                     forKey: pathKey];
        }

        NSString *key = [item keyEquivalent];
        if (key && [key length] > 0) {
            [dict setObject: key forKey: @"key"];
        }

        if ([item hasSubmenu]) {
            NSArray *sub = [self _serializeMenu: [item submenu] depth: depth + 1 pathPrefix: pathKey snapshot: snap];
            if (sub) {
                [dict setObject: sub forKey: @"submenu"];
            }
        }

        [result addObject: dict];
    }

    return result;
}

- (void) _ensureStandardHideItemsInMenu: (NSMenu *)mainMenu appName: (NSString *)appName
{
    if (!mainMenu || [mainMenu numberOfItems] == 0) return;
    /* Remove any duplicate leading app menu item BEFORE serialization so snapshot indices match 1:1 */
    if ([mainMenu numberOfItems] >= 2) {
        NSMenuItem *m0 = [mainMenu itemAtIndex: 0];
        NSMenuItem *m1 = [mainMenu itemAtIndex: 1];
        if ([puntaFriendlyAppName([m0 title]) isEqualToString: puntaFriendlyAppName([m1 title])]) {
            if (![m0 hasSubmenu] || [[m0 submenu] numberOfItems] == 0) {
                [mainMenu removeItemAtIndex: 0];
            } else {
                [mainMenu removeItemAtIndex: 1];
            }
        }
    }
    NSMenuItem *first = [mainMenu itemAtIndex: 0];
    if (![first hasSubmenu]) return;
    NSMenu *sub = [first submenu];
    NSArray *items = [sub itemArray];
    NSUInteger i;
    NSString *dispName = puntaFriendlyAppName(appName);
    BOOL hasAbout = NO, hasHide = NO, hasQuit = NO;
    for (i = 0; i < [items count]; i++) {
        NSMenuItem *it = [items objectAtIndex: i];
        SEL act = [it action];
        if (sel_isEqual(act, @selector(orderFrontStandardAboutPanel:)) ||
            sel_isEqual(act, @selector(orderFrontStandardInfoPanel:)) ||
            sel_isEqual(act, @selector(actionAbout:))) {
            hasAbout = YES;
        }
        if (sel_isEqual(act, @selector(hide:))) hasHide = YES;
        if (sel_isEqual(act, @selector(terminate:))) hasQuit = YES;
    }
    if (hasAbout || hasHide || hasQuit) {
        [first setTitle: dispName];
    }

    if (!hasAbout) {
        NSMenuItem *aboutItem = [[[NSMenuItem alloc] initWithTitle: [NSString stringWithFormat: PUNTAL(@"AboutAppFmt", @"About %@"), dispName]
                                                            action: @selector(orderFrontStandardAboutPanel:)
                                                     keyEquivalent: @""] autorelease];
        [aboutItem setTarget: NSApp];
        [sub insertItem: [NSMenuItem separatorItem] atIndex: 0];
        [sub insertItem: aboutItem atIndex: 0];
        items = [sub itemArray];
    }

    if (!hasHide) {
        NSInteger insIdx = (NSInteger)[items count];
        for (i = 0; i < [items count]; i++) {
            if (sel_isEqual([[items objectAtIndex: i] action], @selector(terminate:))) {
                insIdx = (NSInteger)i;
                break;
            }
        }
        NSMenuItem *hideItem = [[[NSMenuItem alloc] initWithTitle: [NSString stringWithFormat: PUNTAL(@"HideAppFmt", @"Hide %@"), dispName]
                                                           action: @selector(hide:)
                                                    keyEquivalent: @"h"] autorelease];
        [hideItem setTarget: NSApp];
        NSMenuItem *hideOthers = [[[NSMenuItem alloc] initWithTitle: PUNTAL(@"HideOthers", @"Hide Others")
                                                             action: @selector(hideOtherApplications:)
                                                      keyEquivalent: @""] autorelease];
        [hideOthers setTarget: NSApp];
        NSMenuItem *showAll = [[[NSMenuItem alloc] initWithTitle: PUNTAL(@"ShowAll", @"Show All")
                                                          action: @selector(unhideAllApplications:)
                                                   keyEquivalent: @""] autorelease];
        [showAll setTarget: NSApp];
        [sub insertItem: [NSMenuItem separatorItem] atIndex: insIdx];
        [sub insertItem: showAll atIndex: insIdx];
        [sub insertItem: hideOthers atIndex: insIdx];
        [sub insertItem: hideItem atIndex: insIdx];
        if (insIdx > 0 && ![[sub itemAtIndex: insIdx - 1] isSeparatorItem]) {
            [sub insertItem: [NSMenuItem separatorItem] atIndex: insIdx];
        }
    }

    if (!hasQuit && ![appName isEqualToString: @"Lighthouse"] && ![appName isEqualToString: @"PuntaFinder"]) {
        NSMenuItem *quitItem = [[[NSMenuItem alloc] initWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), dispName]
                                                           action: @selector(terminate:)
                                                    keyEquivalent: @"q"] autorelease];
        [quitItem setTarget: NSApp];
        [sub addItem: quitItem];
    }
}

- (void) exportCurrentMenu
{
    if (!isMenuClient) return;

    NSMenu *mainMenu = [NSApp mainMenu];
    if (!mainMenu) return;

    NSString *appName = [[NSProcessInfo processInfo] processName];
    [self _ensureStandardHideItemsInMenu: mainMenu appName: appName];

    menuRevision += 1;
    NSMutableDictionary *snap = [[NSMutableDictionary alloc] init];
    NSArray *tree = [self _serializeMenu: mainMenu depth: 0 pathPrefix: nil snapshot: snap];
    if (!tree || [tree count] == 0) {
        [snap release];
        return;
    }
    [menuSnapshot release];
    menuSnapshot = snap;

    BOOL exported = NO;
    @try {
        id proxy = [NSConnection
            rootProxyForConnectionWithRegisteredName: Punta_MENU_SERVER_NAME
                                                host: @""
                                     usingNameServer: [NSMessagePortNameServer sharedInstance]];
        if (proxy == nil) {
            NSSocketPort *sp = (NSSocketPort *)[NSSocketPort portWithNumber: 17070
                                                                     onHost: [NSHost hostWithAddress: @"127.0.0.1"]
                                                               forceAddress: nil
                                                                   listener: NO];
            if (sp) {
                NSConnection *sc = [NSConnection connectionWithReceivePort: [NSSocketPort port] sendPort: sp];
                [sc setRequestTimeout: 0.4];
                [sc setReplyTimeout: 0.4];
                proxy = [sc rootProxy];
            }
        } else {
            NSConnection *conn = [proxy connectionForProxy];
            [conn setRequestTimeout: 0.4];
            [conn setReplyTimeout: 0.4];
        }
        if (proxy != nil) {
            [proxy setProtocolForProxy: @protocol(PuntaMenuServerProtocol)];
            [proxy closeMenus];
            [proxy setActiveAppName: appName menuTree: tree client: self];
            exported = YES;
        }
    } @catch (NSException *ex) {
        NSLog(@"PuntaTheme: Could not export menu to PuntaMenuServer: %@", ex);
    }

    if (exported) {
        [self _hideLocalMenuWindow];
    } else {
        [self _showLocalMenuWindow];
    }
}

- (void) _exportCurrentMenuIfActive
{
    if ([NSApp isActive] || [NSApp keyWindow] != nil) {
        [self exportCurrentMenu];
    }
}

- (void) _appDidResignActive: (NSNotification *)notif
{
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_exportCurrentMenuIfActive)
                                               object: nil];
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(exportCurrentMenu)
                                               object: nil];
}

- (void) _onRequestMenuExport: (NSNotification *)notif
{
    static NSTimeInterval lastReqExport = 0.0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if ((now - lastReqExport) < 0.12) return;
    lastReqExport = now;
    [self performSelector: @selector(exportCurrentMenu) withObject: nil afterDelay: 0.02];
}

- (void) _appDidActivate: (NSNotification *)notif
{
    NSArray *wins = [NSApp windows];
    NSUInteger i;
    for (i = 0; i < [wins count]; i++) {
        NSWindow *w = [wins objectAtIndex: i];
        if ([w isKindOfClass: [NSPanel class]] && [w hidesOnDeactivate]) {
            [w setHidesOnDeactivate: NO];
        }
    }
    [self exportCurrentMenu];
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_exportCurrentMenuIfActive)
                                               object: nil];
    [self performSelector: @selector(_exportCurrentMenuIfActive)
               withObject: nil
               afterDelay: 0.15];
}

/* PuntaMenuServer'dan gelen menü tıklamasını bu uygulamanın içinde yerel çalıştır */
- (oneway void) executeMenuItemAtPath: (bycopy NSArray *)indexPath
{
    NSMenu *menu = [NSApp mainMenu];
    NSMenuItem *targetItem = nil;
    NSMutableString *pathKey = [NSMutableString string];

    NSUInteger i, count = [indexPath count];
    for (i = 0; i < count; i++) {
        if (i > 0) [menu update];
        NSUInteger idx = [[indexPath objectAtIndex: i] unsignedIntegerValue];
        if (!menu || idx >= (NSUInteger)[menu numberOfItems]) {
            [self exportCurrentMenu];
            return;
        }
        if (i > 0) [pathKey appendString: @"/"];
        [pathKey appendFormat: @"%lu", (unsigned long)idx];
        targetItem = [menu itemAtIndex: idx];
        if (i + 1 < count) {
            menu = [targetItem submenu];
        }
    }

    if (!targetItem || [targetItem isSeparatorItem] || [targetItem action] == NULL) {
        return;
    }

    NSDictionary *expected = menuSnapshot ? [menuSnapshot objectForKey: pathKey] : nil;
    if (expected) {
        NSValue *expPtr = [expected objectForKey: @"ptr"];
        NSString *expTitle = [expected objectForKey: @"title"];
        NSString *expAct = [expected objectForKey: @"action"];
        NSString *curTitle = [targetItem title] ? [targetItem title] : @"";
        NSString *curAct = [targetItem action] ? NSStringFromSelector([targetItem action]) : @"";
        if (![expPtr isEqual: [NSValue valueWithPointer: targetItem]] ||
            ![expTitle isEqualToString: curTitle] ||
            ![expAct isEqualToString: curAct]) {
            [self exportCurrentMenu];
            return;
        }
    }

    id resolvedTarget = [NSApp targetForAction: [targetItem action]
                                            to: [targetItem target]
                                          from: targetItem];
    if (resolvedTarget) {
        if ([resolvedTarget respondsToSelector: @selector(validateMenuItem:)] &&
            ![resolvedTarget validateMenuItem: targetItem]) {
            [self exportCurrentMenu];
            return;
        }
        if ([resolvedTarget respondsToSelector: @selector(validateUserInterfaceItem:)] &&
            ![resolvedTarget validateUserInterfaceItem: (id<NSValidatedUserInterfaceItem>)targetItem]) {
            [self exportCurrentMenu];
            return;
        }
    }

    if (![targetItem isEnabled]) {
        [self exportCurrentMenu];
        return;
    }

    if (sel_isEqual([targetItem action], @selector(terminate:))) {
        [NSApp performSelector: @selector(terminate:)
                    withObject: targetItem
                    afterDelay: 0.01];
    } else {
        [NSApp sendAction: [targetItem action]
                       to: [targetItem target]
                     from: targetItem];
    }
}

/* ============================================================================
 * Modernize System 7 / Platinum Görsel Stil & Renkler
 * ============================================================================ */
- (CGFloat) menuBarHeight
{
    return 24.0;
}

- (NSColor *) menuItemBackgroundColor
{
    return [NSColor colorWithCalibratedRed: 0.93 green: 0.93 blue: 0.95 alpha: 1.0];
}

- (NSColor *) menuBorderColorForEdge: (NSRectEdge)edge isHorizontal: (BOOL)horizontal
{
    if (horizontal) {
        if (edge == NSMinYEdge) {
            return [NSColor colorWithCalibratedRed: 0.50 green: 0.50 blue: 0.55 alpha: 1.0];
        }
        return [NSColor clearColor];
    }
    return [NSColor colorWithCalibratedRed: 0.45 green: 0.45 blue: 0.50 alpha: 1.0];
}

- (NSColorList *) colors
{
    NSColorList *list = [super colors];
    if (list == nil) {
        list = [[[NSColorList alloc] initWithName: @"System"] autorelease];
    } else {
        NSColorList *copy = [[[NSColorList alloc] initWithName: @"System"] autorelease];
        NSEnumerator *e = [[list allKeys] objectEnumerator];
        NSString *key;
        while ((key = [e nextObject]) != nil) {
            [copy setColor: [list colorWithKey: key] forKey: key];
        }
        list = copy;
    }

    NSColor *bgPlatinum   = puntaColorWindowBg();
    NSColor *ctrlColor    = puntaColorToolbarBg();
    NSColor *ctrlBg       = puntaColorControlBg();
    NSColor *textDark     = puntaColorTextPrimary();
    NSColor *selBg        = puntaThemeAccentColor(1.0);
    NSColor *selFg        = puntaThemeContrastTextColor(selBg);
    NSColor *shadowLight  = puntaColorBorder();
    NSColor *shadowDark   = puntaColorTextSecondary();
    NSColor *hiLight      = puntaColorSurfaceBg();

    [list setColor: bgPlatinum  forKey: @"windowBackgroundColor"];
    [list setColor: ctrlColor   forKey: @"controlColor"];
    [list setColor: ctrlBg      forKey: @"controlBackgroundColor"];
    [list setColor: ctrlBg      forKey: @"textBackgroundColor"];
    [list setColor: textDark    forKey: @"textColor"];
    [list setColor: textDark    forKey: @"controlTextColor"];
    [list setColor: selBg       forKey: @"selectedControlColor"];
    [list setColor: selBg       forKey: @"selectedTextBackgroundColor"];
    [list setColor: selFg       forKey: @"selectedControlTextColor"];
    [list setColor: selFg       forKey: @"selectedTextColor"];
    [list setColor: selBg       forKey: @"selectedMenuItemColor"];
    [list setColor: selFg       forKey: @"selectedMenuItemTextColor"];
    [list setColor: selBg       forKey: @"alternateSelectedControlColor"];
    [list setColor: selFg       forKey: @"alternateSelectedControlTextColor"];
    [list setColor: shadowLight forKey: @"controlShadowColor"];
    [list setColor: shadowDark  forKey: @"controlDarkShadowColor"];
    [list setColor: hiLight     forKey: @"controlLightHighlightColor"];
    [list setColor: hiLight     forKey: @"controlHighlightColor"];
    [list setColor: bgPlatinum  forKey: @"scrollBarColor"];

    return list;
}

- (void) drawBorderAndBackgroundForMenuItemCell: (NSMenuItemCell *)cell
                                     withFrame: (NSRect)cellFrame
                                        inView: (NSView *)controlView
                                         state: (GSThemeControlState)state
                                  isHorizontal: (BOOL)isHorizontal
{
    if (isHorizontal) {
        return;
    }

    if ([[cell menuItem] isSeparatorItem]) {
        /* Yalnızca gerçek ayırıcı öğelerde ince, zarif bir çizgi çiz */
        [puntaColorSurfaceBg() set];
        NSRectFill(cellFrame);
        [puntaColorHairline() set];
        NSRectFill(NSMakeRect(cellFrame.origin.x + 6.0,
                              cellFrame.origin.y + (cellFrame.size.height / 2.0),
                              cellFrame.size.width - 12.0,
                              1.0));
        return;
    }

    if (state == GSThemeHighlightedState || state == GSThemeSelectedState) {
        [puntaThemeAccentColor(1.0) set];
        NSRectFill(cellFrame);
    } else {
        [puntaColorSurfaceBg() set];
        NSRectFill(cellFrame);
    }
}

- (void) drawButton: (NSRect)frame
                 in: (NSCell *)cell
               view: (NSView *)view
              style: (int)style
              state: (GSThemeControlState)state
{
    if ([cell isKindOfClass: [NSButtonCell class]] && ![(NSButtonCell *)cell isBordered]) {
        return;
    }

    NSRect r = NSInsetRect(frame, 1.0, 1.0);
    if (r.size.width < 4.0 || r.size.height < 4.0) r = frame;
    CGFloat rad = PUNTA_RADIUS_CONTROL;
    if (rad > MIN(r.size.width, r.size.height) * 0.45) {
        rad = MIN(r.size.width, r.size.height) * 0.45;
    }
    NSBezierPath *p = puntaRoundedRectPath(r, rad);

    BOOL enabled = [cell isEnabled];
    BOOL pressed = (state == GSThemeHighlightedState || state == GSThemeSelectedState);
    BOOL isDefault = ([cell isKindOfClass: [NSButtonCell class]] &&
                      [[(NSButtonCell *)cell keyEquivalent] isEqualToString: @"\r"]);

    if (!enabled) {
        [puntaColorToolbarBg() setFill];
    } else if (pressed) {
        if (isDefault || state == GSThemeSelectedState) {
            [puntaThemeAccentColor(0.24) setFill];
        } else {
            [puntaColorControlPressedBg() setFill];
        }
    } else if (isDefault) {
        [puntaThemeAccentColor(0.12) setFill];
    } else {
        [puntaColorControlBg() setFill];
    }
    [p fill];

    if (!enabled) {
        [puntaColorHairline() setStroke];
        [p setLineWidth: 1.0];
    } else if (isDefault || state == GSThemeSelectedState) {
        [puntaThemeAccentColor(0.85) setStroke];
        [p setLineWidth: 1.25];
    } else if (pressed) {
        [puntaColorTextSecondary() setStroke];
        [p setLineWidth: 1.0];
    } else {
        [puntaColorBorder() setStroke];
        [p setLineWidth: 1.0];
    }
    [p stroke];
}

- (void) drawBorderType: (NSBorderType)aType
                  frame: (NSRect)frame
                   view: (NSView *)view
{
    if (aType == NSNoBorder) return;
    if (aType == NSGrooveBorder) {
        [puntaColorHairline() set];
    } else {
        [puntaColorBorder() set];
    }
    NSFrameRectWithWidth(frame, 1.0);
}

- (void) drawTableHeaderCell: (NSTableHeaderCell *)cell
                   withFrame: (NSRect)cellFrame
                      inView: (NSView *)controlView
                       state: (GSThemeControlState)state
{
    if (state == GSThemeHighlightedState || state == GSThemeSelectedState) {
        [puntaThemeAccentColor(0.14) setFill];
    } else {
        [puntaColorTableHeaderBg() setFill];
    }
    NSRectFill(cellFrame);

    /* Subtle flat bottom and right hairlines (NSTableHeaderCell draws its own text once) */
    BOOL flipped = [controlView isFlipped];
    CGFloat botY = flipped ? (NSMaxY(cellFrame) - 1.0) : cellFrame.origin.y;
    [puntaColorHairline() setFill];
    NSRectFill(NSMakeRect(cellFrame.origin.x, botY, cellFrame.size.width, 1.0));
    NSRectFill(NSMakeRect(NSMaxX(cellFrame) - 1.0, cellFrame.origin.y + 3.0, 1.0, MAX(0.0, cellFrame.size.height - 6.0)));

    /* Ensure the header cell's single title draws in crisp dark secondary ink (never invisible white) */
    [cell setTextColor: (state == GSThemeHighlightedState || state == GSThemeSelectedState)
        ? puntaThemeAccentColor(1.0) : puntaColorTextSecondary()];
    [cell setFont: [NSFont boldSystemFontOfSize: 11.0]];
}

- (void) drawTabViewBezelRect: (NSRect)aRect
                  tabViewType: (NSTabViewType)type
                       inView: (NSView *)view
{
    NSRect r = NSInsetRect(aRect, 0.5, 0.5);
    NSBezierPath *box = puntaRoundedRectPath(r, PUNTA_RADIUS_CARD);
    [puntaColorSurfaceBg() setFill];
    [box fill];
    [puntaColorBorder() setStroke];
    [box setLineWidth: 1.0];
    [box stroke];
}

- (void) drawTabViewRect: (NSRect)rect
                  inView: (NSView *)view
               withItems: (NSArray *)items
            selectedItem: (NSTabViewItem *)item
{
    /* Let super compute & store each NSTabViewItem's internal _tabRect for accurate click hit-testing */
    [super drawTabViewRect: rect inView: view withItems: items selectedItem: item];

    if (![view isKindOfClass: [NSTabView class]]) return;
    NSTabView *tv = (NSTabView *)view;
    NSTabViewType type = [tv tabViewType];
    if (type == NSNoTabsNoBorder || type == NSNoTabsBezelBorder || type == NSNoTabsLineBorder) {
        return;
    }

    NSRect bounds = [tv bounds];
    NSRect bgRect = [self tabViewBackgroundRectForBounds: bounds tabViewType: type];

    /* Erase default slanted tab chrome */
    [puntaColorWindowBg() setFill];
    NSRectFill(bounds);

    /* Flat modern content card */
    [self drawTabViewBezelRect: bgRect tabViewType: type inView: view];

    NSColor *accent = puntaThemeAccentColor(1.0);
    BOOL flipped = [tv isFlipped];
    NSUInteger i, count = [items count];
    CGFloat prevMaxX = bgRect.origin.x + 2.0;

    for (i = 0; i < count; i++) {
        NSTabViewItem *it = [items objectAtIndex: i];
        NSRect tr = [it _tabRect];
        if (tr.size.width <= 2.0 || tr.size.height <= 2.0) continue;

        /* Expand into GNUstep's reserved side-cap space so short labels like "Ağ" have generous padding */
        NSString *lbl = [it label] ? [it label] : @"";
        BOOL isSel = (it == item);
        NSFont *f = isSel ? [NSFont boldSystemFontOfSize: 11.5] : [NSFont systemFontOfSize: 11.5];
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            f, NSFontAttributeName,
            (isSel ? puntaColorTextPrimary() : puntaColorTextSecondary()), NSForegroundColorAttributeName, nil];
        NSSize sz = [lbl sizeWithAttributes: attrs];

        CGFloat wantW = MAX(tr.size.width + 14.0, sz.width + 22.0);
        CGFloat x0 = floor(NSMidX(tr) - wantW * 0.5);
        if (x0 < prevMaxX + 3.0) x0 = prevMaxX + 3.0;
        CGFloat tabH = MAX(tr.size.height, 22.0);
        CGFloat tabY = flipped ? (NSMinY(bgRect) - tabH + 1.0) : (NSMaxY(bgRect) - 1.0);
        /* Clamp strictly inside bounds so the top 2px accent bar is NEVER clipped */
        if (flipped && tabY < NSMinY(bounds)) {
            tabH -= (NSMinY(bounds) - tabY);
            tabY = NSMinY(bounds);
        } else if (!flipped && tabY + tabH > NSMaxY(bounds)) {
            tabH = NSMaxY(bounds) - tabY;
        }
        NSRect tabR = NSMakeRect(x0, tabY, wantW, tabH);
        prevMaxX = NSMaxX(tabR);

        if (isSel) {
            [puntaColorSurfaceBg() setFill];
            NSRectFill(tabR);
            [puntaColorBorder() setFill];
            NSRectFill(NSMakeRect(NSMinX(tabR), NSMinY(tabR), 1.0, tabR.size.height));
            NSRectFill(NSMakeRect(NSMaxX(tabR) - 1.0, NSMinY(tabR), 1.0, tabR.size.height));
            [accent setFill];
            CGFloat barY = flipped ? NSMinY(tabR) : (NSMaxY(tabR) - 2.0);
            NSRectFill(NSMakeRect(NSMinX(tabR), barY, tabR.size.width, 2.0));
            /* Seamlessly merge active tab into content card */
            [puntaColorSurfaceBg() setFill];
            CGFloat seamY = flipped ? (NSMaxY(tabR) - 1.5) : (NSMinY(tabR) - 1.5);
            NSRectFill(NSMakeRect(NSMinX(tabR) + 1.0, seamY, MAX(0.0, tabR.size.width - 2.0), 3.0));
        } else {
            NSRect inR = NSMakeRect(tabR.origin.x, flipped ? (tabR.origin.y + 2.0) : tabR.origin.y, tabR.size.width, MAX(12.0, tabR.size.height - 2.0));
            [puntaColorTabInactiveBg() setFill];
            NSRectFill(inR);
            [puntaColorHairline() set];
            NSFrameRectWithWidth(inR, 1.0);
        }

        if ([lbl length] > 0) {
            CGFloat lx = NSMinX(tabR) + floor((tabR.size.width - sz.width) * 0.5);
            CGFloat ly = NSMinY(tabR) + floor((tabR.size.height - sz.height) * 0.5) + (isSel ? 1.0 : 0.0);
            [lbl drawAtPoint: NSMakePoint(lx, ly) withAttributes: attrs];
        }
    }
}

- (void) drawMenuRect: (NSRect)rect
               inView: (NSView *)view
         isHorizontal: (BOOL)horizontal
            itemCells: (NSArray *)itemCells
{
    /* İstemci uygulamaların kendi yatay menü çubuğu çizmesini engelle — hepsi PuntaMenuServer'da! */
    if (horizontal && isMenuClient) {
        [[view window] orderOut: nil];
        return;
    }

    NSRect bounds = [view bounds];
    [[NSColor colorWithCalibratedRed: 0.95 green: 0.95 blue: 0.97 alpha: 1.0] set];
    NSRectFill(bounds);

    [[NSColor colorWithCalibratedRed: 0.45 green: 0.45 blue: 0.50 alpha: 1.0] set];
    NSFrameRect(bounds);

    NSUInteger i, count = [itemCells count];
    NSMenuView *menuView = (NSMenuView *)view;
    for (i = 0; i < count; i++) {
        NSRect cellRect = [menuView rectOfItemAtIndex: i];
        if (NSIntersectsRect(rect, cellRect)) {
            NSMenuItemCell *cell = [itemCells objectAtIndex: i];
            [cell drawWithFrame: cellRect inView: view];
        }
    }
}

@end
