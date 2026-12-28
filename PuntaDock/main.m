#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaThemeTokens.h"
#import "../PuntaIcons/PuntaIconLoader.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <dirent.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/Xatom.h>

static void puntaDockLaunchDetached(NSString *target, NSString *extraArg)
{
    if (!target || [target length] == 0) return;
    const char *t = [target UTF8String];
    const char *e = (extraArg && [extraArg length] > 0) ? [extraArg UTF8String] : NULL;
    pid_t pid = fork();
    if (pid == 0) {
        setsid();
        pid_t pid2 = fork();
        if (pid2 == 0) {
            if (e) {
                execl("/usr/bin/openapp", "openapp", t, e, (char *)NULL);
            } else {
                execl("/usr/bin/openapp", "openapp", t, (char *)NULL);
            }
            _exit(127);
        }
        _exit(0);
    } else if (pid > 0) {
        waitpid(pid, NULL, 0);
    }
}

static NSArray *puntaWindowsForProcName(NSString *procName)
{
    NSMutableArray *res = [NSMutableArray array];
    if (!procName || [procName length] == 0) return res;
    Display *dpy = XOpenDisplay(NULL);
    if (!dpy) return res;
    Window root = DefaultRootWindow(dpy);
    Atom clAtom = XInternAtom(dpy, "_NET_CLIENT_LIST", False);
    Atom nmAtom = XInternAtom(dpy, "_NET_WM_NAME", False);
    Atom utf8   = XInternAtom(dpy, "UTF8_STRING", False);
    Atom wmSt   = XInternAtom(dpy, "WM_STATE", False);

    Atom actType; int actFmt; unsigned long nitems = 0, bytesAfter = 0;
    unsigned char *prop = NULL;
    if (XGetWindowProperty(dpy, root, clAtom, 0, 256, False, XA_WINDOW,
                           &actType, &actFmt, &nitems, &bytesAfter, &prop) == Success && prop) {
        Window *wins = (Window *)prop;
        NSString *lcProc = [procName lowercaseString];
        unsigned long i;
        for (i = 0; i < nitems; i++) {
            Window w = wins[i];
            XClassHint ch;
            memset(&ch, 0, sizeof(ch));
            NSString *cls = @"";
            NSString *ins = @"";
            if (XGetClassHint(dpy, w, &ch)) {
                if (ch.res_class) { cls = [NSString stringWithUTF8String: ch.res_class]; XFree(ch.res_class); }
                if (ch.res_name)  { ins = [NSString stringWithUTF8String: ch.res_name];  XFree(ch.res_name); }
            }
            NSString *lcCls = [cls lowercaseString];
            NSString *lcIns = [ins lowercaseString];
            BOOL match = ([lcCls rangeOfString: lcProc].location != NSNotFound ||
                          [lcIns rangeOfString: lcProc].location != NSNotFound ||
                          ([lcProc isEqualToString: @"terminal"] &&
                           ([lcCls isEqualToString: @"xterm"] || [lcIns isEqualToString: @"xterm"])));
            if (!match) continue;

            NSString *title = nil;
            unsigned char *tprop = NULL;
            Atom ttype; int tfmt; unsigned long tn = 0, tb = 0;
            if (XGetWindowProperty(dpy, w, nmAtom, 0, 256, False, utf8,
                                   &ttype, &tfmt, &tn, &tb, &tprop) == Success && tprop) {
                title = [NSString stringWithUTF8String: (const char *)tprop];
                XFree(tprop);
            } else {
                char *wn = NULL;
                if (XFetchName(dpy, w, &wn) && wn) {
                    title = [NSString stringWithUTF8String: wn];
                    XFree(wn);
                }
            }
            if (!title || [title length] == 0) title = procName;

            BOOL isMin = NO;
            unsigned char *sprop = NULL;
            if (wmSt != None && XGetWindowProperty(dpy, w, wmSt, 0, 2, False, wmSt,
                                                   &ttype, &tfmt, &tn, &tb, &sprop) == Success && sprop) {
                long *st = (long *)sprop;
                if (tn >= 1 && st[0] == IconicState) isMin = YES;
                XFree(sprop);
            }

            [res addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                [NSNumber numberWithUnsignedLong: (unsigned long)w], @"win",
                title, @"title",
                [NSNumber numberWithBool: isMin], @"minimized",
                nil]];
        }
        XFree(prop);
    }
    XCloseDisplay(dpy);
    return res;
}

static void puntaActivateXWindow(unsigned long wid)
{
    if (wid == 0) return;
    Display *dpy = XOpenDisplay(NULL);
    if (!dpy) return;
    Window root = DefaultRootWindow(dpy);
    Atom activeAtom = XInternAtom(dpy, "_NET_ACTIVE_WINDOW", False);
    XEvent ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = ClientMessage;
    ev.xclient.window = (Window)wid;
    ev.xclient.message_type = activeAtom;
    ev.xclient.format = 32;
    ev.xclient.data.l[0] = 2;
    ev.xclient.data.l[1] = CurrentTime;
    XSendEvent(dpy, root, False, SubstructureRedirectMask | SubstructureNotifyMask, &ev);
    XFlush(dpy);
    XCloseDisplay(dpy);
}

#define DOCK_HEIGHT     64.0
#define ITEM_WIDTH      64.0
#define ICON_SIZE       36.0
#define DOCK_PADDING_X  12.0
#define DOCK_MARGIN_Y   6.0

/* ============================================================================
 * Odak Çalmayan Dock Penceresi
 * ============================================================================ */
@interface PuntaDockWindow : NSWindow
@end

@implementation PuntaDockWindow
- (BOOL) canBecomeKeyWindow  { return YES; }
- (BOOL) canBecomeMainWindow { return NO; }
- (NSRect) constrainFrameRect: (NSRect)frameRect toScreen: (NSScreen *)screen
{
    return frameRect;
}
@end

/* ============================================================================
 * Tekil Dock Öğesi Modeli
 * ============================================================================ */
@interface DockItem : NSObject
{
    NSString *appName;
    NSString *procName;
    NSString *displayName;
    NSImage  *icon;
    BOOL      isRunning;
    BOOL      isPinned;
}
- (id) initWithAppName: (NSString *)name procName: (NSString *)pName displayName: (NSString *)label icon: (NSImage *)img;
- (NSString *) appName;
- (NSString *) procName;
- (NSString *) displayName;
- (NSImage *) icon;
- (BOOL) isRunning;
- (void) setIsRunning: (BOOL)flag;
- (BOOL) isPinned;
- (void) setIsPinned: (BOOL)flag;
@end

@implementation DockItem

- (id) initWithAppName: (NSString *)name procName: (NSString *)pName displayName: (NSString *)label icon: (NSImage *)img
{
    self = [super init];
    if (self) {
        ASSIGN(appName, name);
        ASSIGN(procName, pName);
        ASSIGN(displayName, label);
        ASSIGN(icon, img);
        isRunning = NO;
    }
    return self;
}

- (void) dealloc
{
    RELEASE(appName);
    RELEASE(procName);
    RELEASE(displayName);
    RELEASE(icon);
    [super dealloc];
}

- (NSString *) appName     { return appName; }
- (NSString *) procName    { return procName; }
- (NSString *) displayName { return displayName; }
- (NSImage *) icon         { return icon; }
- (BOOL) isRunning         { return isRunning; }
- (void) setIsRunning: (BOOL)flag { isRunning = flag; }
- (BOOL) isPinned          { return isPinned; }
- (void) setIsPinned: (BOOL)flag  { isPinned = flag; }

@end

@interface PuntaDockPopupWindow : NSWindow
@end
@implementation PuntaDockPopupWindow
- (BOOL) canBecomeKeyWindow  { return YES; }
- (BOOL) canBecomeMainWindow { return NO; }
- (void) windowDidResignKey: (NSNotification *)n { [self orderOut: nil]; }
@end

@interface PuntaDockPopupView : NSView
{
    NSArray   *items;
    NSInteger  hoverIdx;
    id         ownerWin;
}
- (id) initWithFrame: (NSRect)f items: (NSArray *)list ownerWin: (id)w;
@end

@implementation PuntaDockPopupView

- (id) initWithFrame: (NSRect)f items: (NSArray *)list ownerWin: (id)w
{
    self = [super initWithFrame: f];
    if (self) {
        items = [list retain];
        hoverIdx = -1;
        ownerWin = w;
    }
    return self;
}

- (void) dealloc { RELEASE(items); [super dealloc]; }
- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }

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
    NSDictionary *hl = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 12.0], NSFontAttributeName,
        [NSColor whiteColor], NSForegroundColorAttributeName, nil];

    CGFloat y = 4.0;
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        NSDictionary *it = [items objectAtIndex: i];
        if ([[it objectForKey: @"sep"] boolValue]) {
            [[NSColor colorWithCalibratedRed: 0.72 green: 0.72 blue: 0.76 alpha: 1.0] set];
            NSRectFill(NSMakeRect(6.0, y + 3.0, b.size.width - 12.0, 1.0));
            y += 7.0;
            continue;
        }
        NSRect rr = NSMakeRect(2.0, y, b.size.width - 4.0, 22.0);
        BOOL isH = ((NSInteger)i == hoverIdx);
        if (isH) {
            [[NSColor colorWithCalibratedRed: 0.22 green: 0.44 blue: 0.74 alpha: 1.0] set];
            NSRectFill(rr);
        }
        [[it objectForKey: @"title"] drawAtPoint: NSMakePoint(12.0, y + 3.0)
                                 withAttributes: (isH ? hl : norm)];
        y += 22.0;
    }
}

- (NSInteger) idxAtY: (CGFloat)py
{
    CGFloat y = 4.0;
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        NSDictionary *it = [items objectAtIndex: i];
        if ([[it objectForKey: @"sep"] boolValue]) { y += 7.0; continue; }
        if (py >= y && py < y + 22.0) return (NSInteger)i;
        y += 22.0;
    }
    return -1;
}

- (void) mouseMoved: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger ni = [self idxAtY: pt.y];
    if (ni != hoverIdx) { hoverIdx = ni; [self setNeedsDisplay: YES]; }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = [self idxAtY: pt.y];
    [ownerWin orderOut: nil];
    if (idx >= 0 && idx < (NSInteger)[items count]) {
        NSDictionary *it = [items objectAtIndex: (NSUInteger)idx];
        id tgt = [it objectForKey: @"target"];
        NSString *selStr = [it objectForKey: @"sel"];
        id obj = [it objectForKey: @"obj"];
        if (tgt && selStr) {
            [tgt performSelector: NSSelectorFromString(selStr) withObject: obj];
        }
    }
}

@end

/* ============================================================================
 * Dock Görünümü (Modernize System 7 / Platinum Çizim)
 * ============================================================================ */
@protocol PuntaDockViewDelegate
- (void) dockDidRequestSettings;
@end

@interface PuntaDockView : NSView
{
    NSArray  *items;
    NSInteger pressedIndex;
    NSInteger hoverIndex;
    CGFloat   iconSize;
    CGFloat   itemWidth;
    BOOL      showLabels;
    BOOL      trashFull;
    NSWindow *ctxWin;
    NSInteger ctxIndex;
    id        delegate;
    NSPoint   dragDownPt;
    BOOL      isReordering;
}
- (void) setItems: (NSArray *)newItems;
- (void) setDelegate: (id)del;
- (void) setIconSize: (CGFloat)sz itemWidth: (CGFloat)iw showLabels: (BOOL)lbls;
- (void) setTrashFull: (BOOL)full;
- (BOOL) isTrashFull;
- (void) setHoverIndex: (NSInteger)idx;
- (void) closeContextMenu;
@end

@implementation PuntaDockView

- (id) initWithFrame: (NSRect)frame
{
    self = [super initWithFrame: frame];
    if (self) {
        pressedIndex = -1;
        hoverIndex = -1;
        ctxIndex = -1;
        iconSize = ICON_SIZE;
        itemWidth = ITEM_WIDTH;
        showLabels = YES;
        [self registerForDraggedTypes: [NSArray arrayWithObject: NSFilenamesPboardType]];
    }
    return self;
}

- (void) dealloc
{
    RELEASE(items);
    [super dealloc];
}

- (void) setDelegate: (id)del { delegate = del; }

- (void) setIconSize: (CGFloat)sz itemWidth: (CGFloat)iw showLabels: (BOOL)lbls
{
    iconSize = sz;
    itemWidth = iw;
    showLabels = lbls;
    [self setNeedsDisplay: YES];
}

- (void) setTrashFull: (BOOL)full { trashFull = full; }
- (BOOL) isTrashFull { return trashFull; }

- (void) setHoverIndex: (NSInteger)idx
{
    if (hoverIndex != idx) {
        hoverIndex = idx;
        [self setNeedsDisplay: YES];
    }
}

- (void) setItems: (NSArray *)newItems
{
    ASSIGN(items, newItems);
    [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];

    /* 1. Flat-Platinum Dock Arka Planı (Düz, hafif şeffaf modern yüzey) */
    [puntaColorToolbarBg() setFill];
    NSRectFill(b);

    /* 2. Yumuşak 1px Flat-Platinum Çerçeve */
    [puntaColorBorder() set];
    NSFrameRectWithWidth(b, 1.0);
    [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.7] setFill];
    NSRectFill(NSMakeRect(1.0, b.size.height - 2.0, b.size.width - 2.0, 1.0));

    /* 3. Uygulama İkonları, Etiketleri ve Çalışıyor Noktaları */
    NSDictionary *labelAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 9.5], NSFontAttributeName,
        puntaColorTextPrimary(), NSForegroundColorAttributeName,
        nil];

    NSUInteger i, count = [items count];
    CGFloat iconY = showLabels ? 21.0 : 9.0;

    for (i = 0; i < count; i++) {
        DockItem *item = [items objectAtIndex: i];
        CGFloat x = DOCK_PADDING_X + (i * itemWidth);
        NSRect itemRect = NSMakeRect(x, 3.0, itemWidth, b.size.height - 6.0);

        if ((NSInteger)i == pressedIndex) {
            NSBezierPath *hp = [NSBezierPath bezierPathWithRoundedRect: NSInsetRect(itemRect, 2.0, 1.0) xRadius: 5.0 yRadius: 5.0];
            [puntaAccentColor(0.22) setFill];
            [hp fill];
            [puntaAccentColor(0.55) setStroke];
            [hp setLineWidth: 1.0];
            [hp stroke];
        } else if ((NSInteger)i == hoverIndex) {
            NSBezierPath *hp = [NSBezierPath bezierPathWithRoundedRect: NSInsetRect(itemRect, 2.0, 1.0) xRadius: 5.0 yRadius: 5.0];
            [puntaColorControlHoverBg() setFill];
            [hp fill];
            [puntaColorBorder() setStroke];
            [hp setLineWidth: 1.0];
            [hp stroke];
        }

        NSRect iconRect = NSMakeRect(x + (itemWidth - iconSize) / 2.0,
                                     iconY,
                                     iconSize,
                                     iconSize);
        if (([item icon] == nil) && ([[item procName] isEqualToString: @"Web"] || [[item procName] isEqualToString: @"PuntaWeb"])) {
            CGFloat s = iconSize / 36.0;
            CGFloat ox = iconRect.origin.x;
            CGFloat oy = iconRect.origin.y;
            NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:
                NSMakeRect(ox + 3.0 * s, oy + 3.0 * s, 30.0 * s, 30.0 * s)];
            [[NSColor colorWithCalibratedRed: 0.24 green: 0.48 blue: 0.78 alpha: 1.0] set];
            [circle fill];
            [[NSColor colorWithCalibratedRed: 0.12 green: 0.24 blue: 0.42 alpha: 1.0] set];
            [circle setLineWidth: 1.4];
            [circle stroke];
            [[NSColor colorWithCalibratedRed: 0.85 green: 0.93 blue: 1.0 alpha: 0.85] set];
            NSBezierPath *meridian = [NSBezierPath bezierPathWithOvalInRect:
                NSMakeRect(ox + 10.0 * s, oy + 3.5 * s, 16.0 * s, 29.0 * s)];
            [meridian setLineWidth: 1.0];
            [meridian stroke];
            NSBezierPath *eq = [NSBezierPath bezierPath];
            [eq moveToPoint: NSMakePoint(ox + 3.5 * s, oy + 18.0 * s)];
            [eq lineToPoint: NSMakePoint(ox + 32.5 * s, oy + 18.0 * s)];
            [eq moveToPoint: NSMakePoint(ox + 18.0 * s, oy + 3.5 * s)];
            [eq lineToPoint: NSMakePoint(ox + 18.0 * s, oy + 32.5 * s)];
            [eq setLineWidth: 1.0];
            [eq stroke];
        } else if ([[item procName] isEqualToString: @"PuntaTrash"]) {
            NSImage *trashIm = puntaLoadIconForSize((trashFull ? @"trash_full" : @"trash"), 96.0);
            if (!trashIm) trashIm = puntaLoadNamedIcon((trashFull ? @"desktop/trash_full" : @"desktop/trash"), NO);
            if (trashIm) {
                [trashIm drawInRect: iconRect
                           fromRect: NSZeroRect
                          operation: NSCompositeSourceOver
                           fraction: 1.0];
            } else {
                CGFloat s = iconSize / 36.0;
                CGFloat ox = iconRect.origin.x;
                CGFloat oy = iconRect.origin.y;
                if (trashFull) {
                    [[NSColor whiteColor] set];
                    NSRectFill(NSMakeRect(ox + 10.0 * s, oy + 26.0 * s, 7.0 * s, 8.0 * s));
                    NSRectFill(NSMakeRect(ox + 18.0 * s, oy + 26.0 * s, 8.0 * s, 9.0 * s));
                    [[NSColor colorWithCalibratedRed: 0.45 green: 0.48 blue: 0.54 alpha: 1.0] set];
                    NSFrameRect(NSMakeRect(ox + 10.0 * s, oy + 26.0 * s, 7.0 * s, 8.0 * s));
                    NSFrameRect(NSMakeRect(ox + 18.0 * s, oy + 26.0 * s, 8.0 * s, 9.0 * s));
                }
                [[NSColor colorWithCalibratedRed: 0.78 green: 0.80 blue: 0.84 alpha: 1.0] set];
                NSRectFill(NSMakeRect(ox + 8.0 * s, oy + 4.0 * s, 20.0 * s, 23.0 * s));
                [[NSColor colorWithCalibratedRed: 0.25 green: 0.27 blue: 0.32 alpha: 1.0] set];
                NSFrameRect(NSMakeRect(ox + 8.0 * s, oy + 4.0 * s, 20.0 * s, 23.0 * s));
                [[NSColor colorWithCalibratedRed: 0.86 green: 0.88 blue: 0.91 alpha: 1.0] set];
                NSRectFill(NSMakeRect(ox + 6.0 * s, oy + (trashFull ? 29.0 : 27.0) * s, 24.0 * s, 4.0 * s));
                [[NSColor colorWithCalibratedRed: 0.25 green: 0.27 blue: 0.32 alpha: 1.0] set];
                NSFrameRect(NSMakeRect(ox + 6.0 * s, oy + (trashFull ? 29.0 : 27.0) * s, 24.0 * s, 4.0 * s));
                NSFrameRect(NSMakeRect(ox + 14.0 * s, oy + (trashFull ? 33.0 : 31.0) * s, 8.0 * s, 3.0 * s));
                NSRectFill(NSMakeRect(ox + 13.0 * s, oy + 7.0 * s, 1.5 * s, 17.0 * s));
                NSRectFill(NSMakeRect(ox + 17.5 * s, oy + 7.0 * s, 1.5 * s, 17.0 * s));
                NSRectFill(NSMakeRect(ox + 22.0 * s, oy + 7.0 * s, 1.5 * s, 17.0 * s));
            }
        } else {
            NSImage *img = [item icon];
            if (img) {
                [img drawInRect: iconRect
                       fromRect: NSZeroRect
                      operation: NSCompositeSourceOver
                       fraction: 1.0];
            }
        }

        if (showLabels) {
            NSString *lbl = [item displayName];
            NSSize sz = [lbl sizeWithAttributes: labelAttrs];
            CGFloat lx = x + (itemWidth - sz.width) / 2.0;
            if (lx < x + 2.0) lx = x + 2.0;
            [lbl drawAtPoint: NSMakePoint(lx, 7.0) withAttributes: labelAttrs];
        }

        if ([item isRunning]) {
            NSRect dotRect = NSMakeRect(x + (itemWidth - 5.0) / 2.0, 2.5, 5.0, 3.0);
            [[NSColor colorWithCalibratedRed: 0.20 green: 0.42 blue: 0.75 alpha: 1.0] set];
            NSRectFill(dotRect);
        }
    }
}

- (NSInteger) indexAtPoint: (NSPoint)pt
{
    if (pt.x < DOCK_PADDING_X) return -1;
    NSInteger idx = (NSInteger)((pt.x - DOCK_PADDING_X) / itemWidth);
    if (idx >= 0 && idx < (NSInteger)[items count]) {
        return idx;
    }
    return -1;
}

- (BOOL) acceptsFirstMouse: (NSEvent *)theEvent
{
    return YES;
}

static DockItem *puntaDockItemFromSender(id obj)
{
    return [obj isKindOfClass: [NSMenuItem class]] ? (DockItem *)[obj representedObject] : (DockItem *)obj;
}

- (void) _activateDockItem: (DockItem *)item
{
    if (!item) return;
    NSString *pName = [item procName];
    NSString *target = [item appName];

    /* Gizlenmiş/küçültülmüş veya arka plandaki pencereleri X11/puntawm üzerinden öne getir */
    NSArray *wins = puntaWindowsForProcName(pName);
    unsigned long primaryWid = 0;
    NSUInteger wi;
    for (wi = 0; wi < [wins count]; wi++) {
        NSDictionary *wd = [wins objectAtIndex: wi];
        if ([[wd objectForKey: @"minimized"] boolValue]) {
            primaryWid = [[wd objectForKey: @"win"] unsignedLongValue];
            break;
        }
    }
    if (primaryWid == 0 && [wins count] > 0) {
        primaryWid = [[[wins objectAtIndex: 0] objectForKey: @"win"] unsignedLongValue];
    }
    for (wi = 0; wi < [wins count]; wi++) {
        unsigned long wid = [[[wins objectAtIndex: wi] objectForKey: @"win"] unsignedLongValue];
        if (wid != 0 && wid != primaryWid) {
            puntaActivateXWindow(wid);
        }
    }
    if (primaryWid != 0) puntaActivateXWindow(primaryWid);

    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaActivateApp"
                      object: pName];
    if (target && ![target hasPrefix: @"/"]) {
        [[NSWorkspace sharedWorkspace] launchApplication: pName];
    }
}

- (void) onContextBringToFront: (id)obj
{
    DockItem *item = puntaDockItemFromSender(obj);
    [self _activateDockItem: item];
}

static pid_t puntaFirstAlivePidForProcName(NSString *procName)
{
    if (!procName || [procName length] == 0) return 0;
    const char *want = [procName UTF8String];
    uid_t myUid = getuid();
    DIR *dir = opendir("/proc");
    if (!dir) return 0;
    pid_t found = 0;
    struct dirent *de;
    while ((de = readdir(dir)) != NULL) {
        if (de->d_name[0] < '0' || de->d_name[0] > '9') continue;
        pid_t pid = (pid_t)atoi(de->d_name);
        if (pid <= 0) continue;
        char pbuf[64];
        snprintf(pbuf, sizeof(pbuf), "/proc/%d", (int)pid);
        struct stat st;
        if (stat(pbuf, &st) != 0 || st.st_uid != myUid) continue;
        snprintf(pbuf, sizeof(pbuf), "/proc/%d/comm", (int)pid);
        FILE *cf = fopen(pbuf, "r");
        if (!cf) continue;
        char cbuf[64] = {0};
        BOOL match = (fgets(cbuf, sizeof(cbuf), cf) != NULL);
        fclose(cf);
        if (!match) continue;
        size_t len = strlen(cbuf);
        while (len > 0 && (cbuf[len - 1] == '\n' || cbuf[len - 1] == '\r')) cbuf[--len] = '\0';
        if (strcmp(cbuf, want) != 0) continue;
        snprintf(pbuf, sizeof(pbuf), "/proc/%d/stat", (int)pid);
        FILE *sf = fopen(pbuf, "r");
        if (sf) {
            char sbuf[256] = {0};
            if (fgets(sbuf, sizeof(sbuf), sf)) {
                char *rp = strrchr(sbuf, ')');
                if (rp && rp[1] == ' ' && rp[2] == 'Z') {
                    fclose(sf);
                    continue;
                }
            }
            fclose(sf);
        }
        found = pid;
        break;
    }
    closedir(dir);
    return found;
}

- (void) onContextNewWindow: (id)obj
{
    DockItem *item = puntaDockItemFromSender(obj);
    if (!item) return;
    if ([item isRunning]) {
        pid_t targetPid = puntaFirstAlivePidForProcName([item procName]);
        NSString *targetObj = (targetPid > 0)
            ? [NSString stringWithFormat: @"%d", (int)targetPid]
            : [item procName];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaNewWindow"
                          object: targetObj];
    } else {
        puntaDockLaunchDetached([item appName], nil);
    }
}

- (void) onContextTogglePin: (id)obj
{
    DockItem *item = puntaDockItemFromSender(obj);
    if (!item) return;
    [item setIsPinned: ![item isPinned]];
    NSMutableArray *pinned = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        DockItem *it = [items objectAtIndex: i];
        if ([it isPinned]) [pinned addObject: [it procName]];
    }
    [[NSUserDefaults standardUserDefaults] setObject: pinned forKey: @"DockPinnedApps"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void) onContextOpenTrash: (id)sender
{
    if (system("pgrep -x Lighthouse >/dev/null 2>&1") != 0) {
        NSString *finTarget = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"Lighthouse"];
        if (!finTarget) finTarget = @"/Library/CoreServices/Lighthouse.app";
        puntaDockLaunchDetached(finTarget, nil);
    }
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaOpenTrash"
                      object: nil];
}

- (void) onContextEmptyTrash: (id)sender
{
    BOOL allRemoved = puntaEmptyAllTrashes();
    [self setTrashFull: !allRemoved];
    [self setNeedsDisplay: YES];
}

- (void) onContextRunAsRoot: (id)obj
{
    DockItem *it = puntaDockItemFromSender(obj);
    NSString *target = [it appName];
    if (target && [target length] > 0) {
        [NSTask launchedTaskWithLaunchPath: @"/usr/local/bin/punta-run-as-root"
                                 arguments: [NSArray arrayWithObject: target]];
    }
}

- (void) onContextDockSettings: (id)sender
{
    if (delegate) {
        [delegate dockDidRequestSettings];
    }
}

- (void) closeContextMenu
{
    if (ctxWin) {
        [ctxWin orderOut: nil];
    }
    ctxIndex = -1;
}

- (void) rightMouseDown: (NSEvent *)event
{
    if (ctxWin) { [ctxWin orderOut: nil]; }
    if (delegate && [delegate respondsToSelector: @selector(hidePreviewWin)]) {
        [delegate performSelector: @selector(hidePreviewWin)];
    }
    NSPoint pt = [self convertPoint: [event locationInWindow] fromView: nil];
    NSInteger idx = [self indexAtPoint: pt];
    ctxIndex = idx;
    if (idx >= 0 && idx < (NSInteger)[items count]) {
        DockItem *item = [items objectAtIndex: idx];
        NSString *pName = [item procName];
        NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Dock"] autorelease];

        if ([pName isEqualToString: @"PuntaTrash"]) {
            [m setAutoenablesItems: NO];
            [[m addItemWithTitle: PUNTAL(@"Open Trash", @"Open Trash") action: @selector(onContextOpenTrash:) keyEquivalent: @""] setTarget: self];
            NSMenuItem *emi = [m addItemWithTitle: PUNTAL(@"Empty Trash", @"Empty Trash")
                                           action: (trashFull ? @selector(onContextEmptyTrash:) : NULL)
                                    keyEquivalent: @""];
            [emi setTarget: self];
            [emi setEnabled: trashFull];
            [m addItem: [NSMenuItem separatorItem]];
            [[m addItemWithTitle: PUNTAL(@"Dock Settings...", @"Dock Settings...") action: @selector(onContextDockSettings:) keyEquivalent: @""] setTarget: self];
        } else {
            if ([item isRunning]) {
                NSMenuItem *mi = [m addItemWithTitle: PUNTAL(@"Bring to Front", @"Bring to Front") action: @selector(onContextBringToFront:) keyEquivalent: @""];
                [mi setTarget: self]; [mi setRepresentedObject: item];
            }
            if (![pName isEqualToString: @"Settings"] && ![pName isEqualToString: @"PuntaSettings"] && ![pName isEqualToString: @"SystemPreferences"]) {
                NSMenuItem *mi = [m addItemWithTitle: PUNTAL(@"New Window", @"New Window") action: @selector(onContextNewWindow:) keyEquivalent: @""];
                [mi setTarget: self]; [mi setRepresentedObject: item];
            }
            NSMenuItem *mr = [m addItemWithTitle: PUNTAL(@"Run as Administrator...", @"Run as Administrator...") action: @selector(onContextRunAsRoot:) keyEquivalent: @""];
            [mr setTarget: self]; [mr setRepresentedObject: item];

            NSMenuItem *mp = [m addItemWithTitle: ([item isPinned] ? PUNTAL(@"Remove from Dock", @"Remove from Dock") : PUNTAL(@"Keep in Dock", @"Keep in Dock"))
                                          action: @selector(onContextTogglePin:)
                                   keyEquivalent: @""];
            [mp setTarget: self]; [mp setRepresentedObject: item];

            [m addItem: [NSMenuItem separatorItem]];
            [[m addItemWithTitle: PUNTAL(@"Dock Settings...", @"Dock Settings...") action: @selector(onContextDockSettings:) keyEquivalent: @""] setTarget: self];
        }
        [NSMenu popUpContextMenu: m withEvent: event forView: self];
        return;
    }
    if (delegate) {
        [delegate dockDidRequestSettings];
    }
}

- (void) mouseDown: (NSEvent *)event
{
    if (ctxWin) { [ctxWin orderOut: nil]; }
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaCloseAllMenus"
                      object: @"Dock"];
    NSPoint pt = [self convertPoint: [event locationInWindow] fromView: nil];
    pressedIndex = [self indexAtPoint: pt];
    dragDownPt = pt;
    isReordering = NO;
    [self setNeedsDisplay: YES];
}

- (void) mouseDragged: (NSEvent *)event
{
    if (pressedIndex < 0 || pressedIndex >= (NSInteger)[items count]) return;
    DockItem *pressedItem = [items objectAtIndex: (NSUInteger)pressedIndex];
    if ([[pressedItem procName] isEqualToString: @"PuntaTrash"]) return;

    NSPoint pt = [self convertPoint: [event locationInWindow] fromView: nil];
    if (!isReordering && fabs(pt.x - dragDownPt.x) < 12.0) return;
    isReordering = YES;

    NSInteger targetIdx = [self indexAtPoint: pt];
    if (targetIdx >= 0 && targetIdx < (NSInteger)[items count] && targetIdx != pressedIndex) {
        DockItem *tItem = [items objectAtIndex: (NSUInteger)targetIdx];
        if (![[tItem procName] isEqualToString: @"PuntaTrash"] && [items isKindOfClass: [NSMutableArray class]]) {
            NSMutableArray *mItems = (NSMutableArray *)items;
            [pressedItem retain];
            [mItems removeObjectAtIndex: (NSUInteger)pressedIndex];
            [mItems insertObject: pressedItem atIndex: (NSUInteger)targetIdx];
            [pressedItem release];
            pressedIndex = targetIdx;
            [self setNeedsDisplay: YES];
        }
    }
}

static pid_t puntaDockResolveSingleLivePid(NSString *procName)
{
    if (!procName || [procName length] == 0) return 0;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *prefix = [NSString stringWithFormat: @"punta_win_%d_", (int)getuid()];
    NSArray *tmpFiles = [fm directoryContentsAtPath: @"/tmp"];
    NSUInteger i;
    for (i = 0; i < [tmpFiles count]; i++) {
        NSString *fn = [tmpFiles objectAtIndex: i];
        if (![fn hasPrefix: prefix] || ![fn hasSuffix: @".plist"]) continue;
        NSString *full = [@"/tmp" stringByAppendingPathComponent: fn];
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile: full];
        if (!info) continue;
        NSString *p = [info objectForKey: @"proc"];
        pid_t pid = (pid_t)[[info objectForKey: @"pid"] intValue];
        if (pid > 0 && p && [p isEqualToString: procName] && kill(pid, 0) == 0) {
            return pid;
        }
    }
    NSString *cmd = [NSString stringWithFormat: @"pgrep -u %d -x %@ 2>/dev/null | head -n1",
                     (int)getuid(), puntaShellQuote(procName)];
    FILE *fp = popen([cmd UTF8String], "r");
    pid_t pid = 0;
    if (fp) {
        int v = 0;
        if (fscanf(fp, "%d", &v) == 1 && v > 0 && kill((pid_t)v, 0) == 0) pid = (pid_t)v;
        pclose(fp);
    }
    return pid;
}

- (NSDragOperation) _dragOpForInfo: (id<NSDraggingInfo>)sender
{
    NSPasteboard *pb = [sender draggingPasteboard];
    if (![[pb types] containsObject: NSFilenamesPboardType]) {
        return NSDragOperationNone;
    }
    NSPoint pt = [self convertPoint: [sender draggingLocation] fromView: nil];
    NSInteger idx = [self indexAtPoint: pt];
    if (idx != hoverIndex) {
        hoverIndex = idx;
        [self setNeedsDisplay: YES];
    }
    if (idx < 0 || idx >= (NSInteger)[items count]) {
        return NSDragOperationNone;
    }
    NSDragOperation srcMask = [sender draggingSourceOperationMask];
    DockItem *item = [items objectAtIndex: (NSUInteger)idx];
    if ([[item procName] isEqualToString: @"PuntaTrash"]) {
        return (srcMask & NSDragOperationMove) ? NSDragOperationMove : NSDragOperationNone;
    }
    if (srcMask & NSDragOperationCopy) return NSDragOperationCopy;
    if (srcMask & NSDragOperationGeneric) return NSDragOperationGeneric;
    if (srcMask & NSDragOperationLink) return NSDragOperationLink;
    return NSDragOperationNone;
}

- (NSDragOperation) draggingEntered: (id<NSDraggingInfo>)sender
{
    return [self _dragOpForInfo: sender];
}

- (NSDragOperation) draggingUpdated: (id<NSDraggingInfo>)sender
{
    return [self _dragOpForInfo: sender];
}

- (void) draggingExited: (id<NSDraggingInfo>)sender
{
    if (hoverIndex != -1) {
        hoverIndex = -1;
        [self setNeedsDisplay: YES];
    }
}

- (BOOL) performDragOperation: (id<NSDraggingInfo>)sender
{
    NSPoint pt = [self convertPoint: [sender draggingLocation] fromView: nil];
    NSInteger idx = [self indexAtPoint: pt];
    hoverIndex = -1;
    [self setNeedsDisplay: YES];

    if (idx < 0 || idx >= (NSInteger)[items count]) return NO;
    NSPasteboard *pb = [sender draggingPasteboard];
    NSArray *files = [pb propertyListForType: NSFilenamesPboardType];
    if (!files || [files count] == 0) return NO;

    NSDragOperation srcMask = [sender draggingSourceOperationMask];
    DockItem *item = [items objectAtIndex: (NSUInteger)idx];
    NSString *pName = [item procName];
    NSString *target = [item appName];

    /* Çöp Kutusu simgesine bırakılan dosyaları yalnızca Move izinliyse çöpe taşı */
    if ([pName isEqualToString: @"PuntaTrash"]) {
        if ((srcMask & NSDragOperationMove) == 0) return NO;
        BOOL anyMoved = NO;
        NSUInteger i;
        for (i = 0; i < [files count]; i++) {
            NSString *fp = [files objectAtIndex: i];
            if (puntaMoveToTrash(fp)) anyMoved = YES;
        }
        if (anyMoved) {
            [[NSDistributedNotificationCenter defaultCenter]
                postNotificationName: @"PuntaDesktopReload" object: nil];
        }
        return anyMoved;
    }

    if ((srcMask & (NSDragOperationCopy | NSDragOperationGeneric | NSDragOperationLink)) == 0) {
        return NO;
    }

    /* Uygulama çalışıyorsa yalnızca tek bir canlı PID'ye teslim et (process adı yayını yapma) */
    if ([item isRunning] && pName && [pName length] > 0) {
        pid_t targetPid = puntaDockResolveSingleLivePid(pName);
        if (targetPid > 0 && kill(targetPid, 0) == 0) {
            [[NSDistributedNotificationCenter defaultCenter]
                postNotificationName: @"PuntaGlobalDropFiles"
                              object: [NSString stringWithFormat: @"%d", (int)targetPid]
                            userInfo: [NSDictionary dictionaryWithObject: files forKey: @"paths"]];
            return YES;
        }
        return NO;
    }

    /* Uygulama çalışmıyorsa bırakılan dosyalarla birlikte doğrudan başlat ve sonucu döndür */
    NSString *launchTarget = (target && [target length] > 0) ? target : pName;
    if (!launchTarget || [launchTarget length] == 0) return NO;
    if (![[NSFileManager defaultManager] isExecutableFileAtPath: @"/usr/bin/openapp"]) return NO;
    NSMutableArray *args = [NSMutableArray arrayWithObject: launchTarget];
    [args addObjectsFromArray: files];
    @try {
        NSTask *t = [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp" arguments: args];
        return (t != nil);
    } @catch (NSException *ex) {
        return NO;
    }
}

- (void) mouseUp: (NSEvent *)event
{
    if (isReordering) {
        isReordering = NO;
        pressedIndex = -1;
        NSMutableArray *pinned = [NSMutableArray array];
        NSUInteger i;
        for (i = 0; i < [items count]; i++) {
            DockItem *it = [items objectAtIndex: i];
            if ([it isPinned]) [pinned addObject: [it procName]];
        }
        [[NSUserDefaults standardUserDefaults] setObject: pinned forKey: @"DockPinnedApps"];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [self setNeedsDisplay: YES];
        return;
    }
    NSPoint pt = [self convertPoint: [event locationInWindow] fromView: nil];
    NSInteger idx = [self indexAtPoint: pt];

    if (idx >= 0 && idx == pressedIndex) {
        DockItem *item = [items objectAtIndex: idx];
        NSString *pName = [item procName];
        NSString *target = [item appName];
        if ([pName isEqualToString: @"PuntaTrash"]) {
            if (system("pgrep -x Lighthouse >/dev/null 2>&1") != 0) {
                NSString *finTarget = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"Lighthouse"];
                if (!finTarget) finTarget = @"/Library/CoreServices/Lighthouse.app";
                puntaDockLaunchDetached(finTarget, nil);
            }
            [[NSDistributedNotificationCenter defaultCenter]
                postNotificationName: @"PuntaOpenTrash"
                              object: nil];
        } else if ([item isRunning]) {
            [self _activateDockItem: item];
        } else {
            puntaDockLaunchDetached(target, nil);
        }
    }

    pressedIndex = -1;
    [self setNeedsDisplay: YES];
}

@end

@interface PuntaDockPreviewView : NSView
{
    NSArray   *winItems;
    NSString  *appTitle;
    NSString  *procName;
    NSInteger  hoverRow;
    id         ownerWin;
}
- (id) initWithFrame: (NSRect)f title: (NSString *)t proc: (NSString *)p wins: (NSArray *)w ownerWin: (id)ow;
@end

@implementation PuntaDockPreviewView

- (id) initWithFrame: (NSRect)f title: (NSString *)t proc: (NSString *)p wins: (NSArray *)w ownerWin: (id)ow
{
    self = [super initWithFrame: f];
    if (self) {
        appTitle = [t copy];
        procName = [p copy];
        winItems = [w retain];
        hoverRow = -1;
        ownerWin = ow;
    }
    return self;
}

- (void) dealloc
{
    RELEASE(appTitle);
    RELEASE(procName);
    RELEASE(winItems);
    [super dealloc];
}

- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.94 green: 0.94 blue: 0.96 alpha: 1.0] set];
    NSRectFill(b);
    [[NSColor colorWithCalibratedRed: 0.30 green: 0.32 blue: 0.38 alpha: 1.0] set];
    NSFrameRect(b);

    NSDictionary *hdrAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont boldSystemFontOfSize: 11.0], NSFontAttributeName,
        [NSColor colorWithCalibratedRed: 0.20 green: 0.22 blue: 0.28 alpha: 1.0], NSForegroundColorAttributeName, nil];
    [appTitle drawAtPoint: NSMakePoint(10.0, 5.0) withAttributes: hdrAttrs];
    [[NSColor colorWithCalibratedRed: 0.72 green: 0.74 blue: 0.78 alpha: 1.0] set];
    NSRectFill(NSMakeRect(6.0, 23.0, b.size.width - 12.0, 1.0));

    NSDictionary *norm = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
        [NSColor colorWithCalibratedRed: 0.10 green: 0.10 blue: 0.14 alpha: 1.0], NSForegroundColorAttributeName, nil];
    NSDictionary *hl = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
        [NSColor whiteColor], NSForegroundColorAttributeName, nil];

    NSUInteger i;
    for (i = 0; i < [winItems count]; i++) {
        NSDictionary *wd = [winItems objectAtIndex: i];
        CGFloat ry = 26.0 + i * 24.0;
        NSRect rr = NSMakeRect(4.0, ry, b.size.width - 8.0, 22.0);
        BOOL isH = ((NSInteger)i == hoverRow);
        if (isH) {
            [[NSColor colorWithCalibratedRed: 0.22 green: 0.44 blue: 0.74 alpha: 1.0] set];
            NSRectFill(rr);
        }
        /* Mini pencere simgesi */
        [[NSColor whiteColor] set];
        NSRectFill(NSMakeRect(10.0, ry + 5.0, 14.0, 12.0));
        [[NSColor colorWithCalibratedRed: 0.25 green: 0.30 blue: 0.42 alpha: 1.0] set];
        NSFrameRect(NSMakeRect(10.0, ry + 5.0, 14.0, 12.0));
        NSRectFill(NSMakeRect(10.0, ry + 5.0, 14.0, 3.0));

        NSString *t = [wd objectForKey: @"title"];
        if ([[wd objectForKey: @"minimized"] boolValue]) {
            t = [NSString stringWithFormat: @"[Minimized] %@", t];
        }
        if ([t length] > 32) t = [[t substringToIndex: 29] stringByAppendingString: @"..."];
        [t drawAtPoint: NSMakePoint(30.0, ry + 3.0) withAttributes: (isH ? hl : norm)];
    }
}

- (void) mouseMoved: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = (pt.y >= 26.0) ? (NSInteger)((pt.y - 26.0) / 24.0) : -1;
    if (idx < 0 || idx >= (NSInteger)[winItems count]) idx = -1;
    if (idx != hoverRow) { hoverRow = idx; [self setNeedsDisplay: YES]; }
}

- (void) mouseUp: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = (pt.y >= 26.0) ? (NSInteger)((pt.y - 26.0) / 24.0) : -1;
    if (idx >= 0 && idx < (NSInteger)[winItems count]) {
        unsigned long wid = [[[winItems objectAtIndex: (NSUInteger)idx] objectForKey: @"win"] unsignedLongValue];
        [ownerWin orderOut: nil];
        if (wid != 0) {
            puntaActivateXWindow(wid);
        }
        if (procName) {
            [[NSDistributedNotificationCenter defaultCenter]
                postNotificationName: @"PuntaActivateApp"
                              object: procName];
        }
    }
}

@end

/* ============================================================================
 * Dock Denetleyicisi
 * ============================================================================ */
@interface PuntaDockController : NSObject <PuntaDockViewDelegate>
{
    PuntaDockWindow  *dockWin;
    PuntaDockView    *dockView;
    NSMutableArray *dockItems;
    NSTimer        *refreshTimer;
    NSTimer        *hoverTimer;
    NSWindow       *previewWin;
    NSInteger       lastHoverIdx;
    CGFloat         liveScreenW;
    CGFloat         liveScreenH;
    CGFloat         liveScreenOriginX;
    CGFloat         liveScreenOriginY;
    BOOL            cachedShowLabels;
    CGFloat         pendingLiveIconSz;
    BOOL            liveResizeScheduled;
    BOOL            isAutoHidden;
}
@end

@implementation PuntaDockController

static NSImage *loadUncachedBitmapIcon(NSString *appPath, NSWorkspace *ws)
{
    NSImage *src = nil;
    if (appPath) {
        NSString *bn = [[appPath lastPathComponent] stringByDeletingPathExtension];
        if ([bn isEqualToString: @"Lighthouse"] || [bn isEqualToString: @"PuntaFinder"]) {
            src = puntaLoadIconForSize(@"file_manager", 96.0);
        } else if ([bn isEqualToString: @"Settings"] || [bn isEqualToString: @"PuntaSettings"]) {
            src = puntaLoadIconForSize(@"settings", 96.0);
        }
        if (src) return src;
        NSString *plistPath = [appPath stringByAppendingPathComponent: @"Resources/Info-gnustep.plist"];
        NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile: plistPath];
        NSString *iconName = [plist objectForKey: @"NSIcon"];
        if (iconName && [iconName length] > 0) {
            NSString *iconPath = [[appPath stringByAppendingPathComponent: @"Resources"]
                                     stringByAppendingPathComponent: iconName];
            if ([[NSFileManager defaultManager] fileExistsAtPath: iconPath]) {
                src = [[[NSImage alloc] initWithContentsOfFile: iconPath] autorelease];
            }
        }
        if (!src && ws) {
            src = [ws iconForFile: appPath];
        }
    }
    if (!src) return nil;

    NSData *tiff = [src TIFFRepresentation];
    if (tiff) {
        NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData: tiff];
        if (rep) {
            NSImage *clean = [[[NSImage alloc] initWithSize: [rep size]] autorelease];
            [clean setCacheMode: NSImageCacheNever];
            [clean addRepresentation: rep];
            return clean;
        }
    }
    [src setCacheMode: NSImageCacheNever];
    return src;
}

- (void) loadApplications
{
    dockItems = [[NSMutableArray alloc] init];
    NSWorkspace *ws = [NSWorkspace sharedWorkspace];

    /* Küratörlü yerel uygulama listesi: [UygulamaAdı, GörünenAd] */
    NSArray *candidates = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"Lighthouse",        PUNTAL(@"Lighthouse", @"Lighthouse"), nil],
        [NSArray arrayWithObjects: @"Web",               @"Web",      nil],
        [NSArray arrayWithObjects: @"Terminal",          @"Terminal", nil],
        [NSArray arrayWithObjects: @"Settings",          PUNTAL(@"Settings", @"Settings"), nil],
        [NSArray arrayWithObjects: @"GNUMail",           @"Mail",     nil],
        [NSArray arrayWithObjects: @"Cynthiune",         @"Music",    nil],
        [NSArray arrayWithObjects: @"EdenMath",          @"Calc",     nil],
        nil];

    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *searchDirs = [NSArray arrayWithObjects:
        @"/Library/CoreServices",
        @"/Applications",
        @"/usr/local/lib/x86_64-linux-gnu/GNUstep/Applications",
        @"/usr/local/lib/GNUstep/Applications",
        @"/usr/local/lib64/GNUstep/Applications",
        @"/usr/lib/x86_64-linux-gnu/GNUstep/Applications",
        @"/usr/lib/GNUstep/Applications",
        @"/usr/lib64/GNUstep/Applications",
        @"/usr/GNUstep/Local/Applications",
        @"/usr/GNUstep/System/Applications",
        nil];

    NSString *gwIconPath = [ws fullPathForApplication: @"GWorkspace"];
    if (!gwIconPath) {
        NSUInteger d;
        for (d = 0; d < [searchDirs count]; d++) {
            NSString *cand = [[searchDirs objectAtIndex: d] stringByAppendingPathComponent: @"GWorkspace.app"];
            if ([fm fileExistsAtPath: cand]) { gwIconPath = cand; break; }
        }
    }

    NSUInteger i;
    for (i = 0; i < [candidates count]; i++) {
        NSArray  *pair  = [candidates objectAtIndex: i];
        NSString *name  = [pair objectAtIndex: 0];
        NSString *label = [pair objectAtIndex: 1];
        NSString *path  = [ws fullPathForApplication: name];

        if (path == nil) {
            NSUInteger d;
            for (d = 0; d < [searchDirs count]; d++) {
                NSString *cand = [[searchDirs objectAtIndex: d]
                    stringByAppendingPathComponent: [NSString stringWithFormat: @"%@.app", name]];
                if ([fm fileExistsAtPath: cand]) {
                    path = cand;
                    break;
                }
            }
        }
        if (path == nil && ([name isEqualToString: @"Web"] || [name isEqualToString: @"Lighthouse"])) {
            NSString *localPath = [name isEqualToString: @"Lighthouse"]
                ? @"/Library/CoreServices/Lighthouse.app"
                : [NSString stringWithFormat: @"/Applications/%@.app", name];
            if ([fm fileExistsAtPath: localPath]) {
                path = localPath;
            }
        }

        if (path != nil) {
            NSImage *icon = nil;
            if ([name isEqualToString: @"Web"]) {
                icon = puntaLoadIconForSize(@"app_web", 96.0);
                if (!icon) icon = loadUncachedBitmapIcon(path, ws);
            } else if ([name isEqualToString: @"Lighthouse"] && gwIconPath) {
                icon = loadUncachedBitmapIcon(gwIconPath, ws);
            } else {
                icon = loadUncachedBitmapIcon(path, ws);
            }
            DockItem *item = [[[DockItem alloc] initWithAppName: path
                                                       procName: name
                                                    displayName: label
                                                           icon: icon] autorelease];
            [item setIsPinned: YES];
            [dockItems addObject: item];
        }
    }

    /* Kullanıcının sonradan "Keep in Dock" ile sabitlediği ek uygulamaları geri yükle */
    NSArray *savedPinned = [[NSUserDefaults standardUserDefaults] arrayForKey: @"DockPinnedApps"];
    if ([savedPinned isKindOfClass: [NSArray class]]) {
        NSUInteger p;
        for (p = 0; p < [savedPinned count]; p++) {
            NSString *pName = [savedPinned objectAtIndex: p];
            if ([pName isEqualToString: @"PuntaTrash"]) continue;
            BOOL exists = NO;
            NSUInteger k;
            for (k = 0; k < [dockItems count]; k++) {
                if ([[[dockItems objectAtIndex: k] procName] isEqualToString: pName]) { exists = YES; break; }
            }
            if (exists) continue;
            NSString *pPath = [ws fullPathForApplication: pName];
            if (!pPath) {
                NSUInteger d;
                for (d = 0; d < [searchDirs count]; d++) {
                    NSString *cand = [[searchDirs objectAtIndex: d]
                        stringByAppendingPathComponent: [NSString stringWithFormat: @"%@.app", pName]];
                    if ([fm fileExistsAtPath: cand]) { pPath = cand; break; }
                }
            }
            if (pPath) {
                NSString *disp = [pName hasPrefix: @"Punta"] ? [pName substringFromIndex: 3] : pName;
                NSImage *icon = loadUncachedBitmapIcon(pPath, ws);
                DockItem *pi = [[[DockItem alloc] initWithAppName: pPath
                                                         procName: pName
                                                      displayName: disp
                                                             icon: icon] autorelease];
                [pi setIsPinned: YES];
                [dockItems addObject: pi];
            }
        }
    }

    /* En sağa Klasik Mac Çöp Kutusu (Trash) simgesi ekle */
    DockItem *trashIt = [[[DockItem alloc] initWithAppName: @"PuntaTrash"
                                                  procName: @"PuntaTrash"
                                               displayName: PUNTAL(@"DockTrash", @"Trash")
                                                      icon: nil] autorelease];
    [trashIt setIsPinned: YES];
    [dockItems addObject: trashIt];

    /* Hiçbiri bulunamazsa en azından GWorkspace ve Terminal ekle */
    if ([dockItems count] == 0) {
        NSImage *fallback = [NSImage imageNamed: @"GNUstep"];
        [dockItems addObject: [[[DockItem alloc] initWithAppName: @"GWorkspace"
                                                        procName: @"GWorkspace"
                                                     displayName: @"Finder"
                                                            icon: fallback] autorelease]];
        [dockItems addObject: [[[DockItem alloc] initWithAppName: @"Terminal"
                                                        procName: @"Terminal"
                                                     displayName: @"Terminal"
                                                            icon: fallback] autorelease]];
    }
}

- (void) updateRunningState
{
    NSUInteger i;
    BOOL layoutChanged = NO;
    BOOL stateChanged = NO;

    /* Dinamik uygulama ekleme/çıkarma: çalışan tüm GNUstep .app süreçlerini algıla */
    NSWorkspace *ws = [NSWorkspace sharedWorkspace];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *searchDirs = [NSArray arrayWithObjects:
        @"/Applications",
        @"/usr/local/lib/GNUstep/Applications",
        @"/usr/lib/GNUstep/Applications",
        @"/usr/lib/x86_64-linux-gnu/GNUstep/Applications",
        [NSHomeDirectory() stringByAppendingPathComponent: @"GNUstep/Applications"],
        nil];
    NSSet *ignoreProcs = [NSSet setWithObjects:
        @"MenuServer", @"Dock", @"Greeter", @"PuntaMenuServer", @"PuntaDock", @"PuntaGreeter", @"puntawm", @"gdnc", @"gpbs", @"lxpolkit", nil];

    NSMutableSet *seenProcs = [NSMutableSet set];
    BOOL psOk = NO;
    char psCmd[64];
    snprintf(psCmd, sizeof(psCmd), "ps -u %u -o stat=,comm= 2>/dev/null", (unsigned)getuid());
    FILE *pfp = popen(psCmd, "r");
    if (pfp) {
        char line[256];
        while (fgets(line, sizeof(line), pfp)) {
            size_t len = strlen(line);
            while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r' || line[len - 1] == ' ')) {
                line[--len] = '\0';
            }
            if (len == 0) continue;
            char *p = line;
            while (*p == ' ' || *p == '\t') p++;
            if (*p == '\0') continue;
            /* Zombi (Z) süreçleri çalışıyor sayma */
            if (*p == 'Z') continue;
            while (*p && *p != ' ' && *p != '\t') p++;
            while (*p == ' ' || *p == '\t') p++;
            if (*p == '\0') continue;
            NSString *app = [NSString stringWithUTF8String: p];
            if (!app || [ignoreProcs containsObject: app] || [seenProcs containsObject: app]) continue;
            [seenProcs addObject: app];

            BOOL inDock = NO;
            NSUInteger j;
            for (j = 0; j < [dockItems count]; j++) {
                if ([[[dockItems objectAtIndex: j] procName] isEqualToString: app]) {
                    inDock = YES;
                    break;
                }
            }
            if (inDock) continue;

            NSString *path = [ws fullPathForApplication: app];
            if (!path) {
                NSUInteger d;
                for (d = 0; d < [searchDirs count]; d++) {
                    NSString *cand = [[searchDirs objectAtIndex: d]
                        stringByAppendingPathComponent: [NSString stringWithFormat: @"%@.app", app]];
                    if ([fm fileExistsAtPath: cand]) { path = cand; break; }
                }
            }
            if (path) {
                NSString *disp = [app hasPrefix: @"Punta"] ? [app substringFromIndex: 3] : app;
                NSImage *icon = loadUncachedBitmapIcon(path, ws);
                DockItem *dyn = [[[DockItem alloc] initWithAppName: path
                                                          procName: app
                                                       displayName: disp
                                                              icon: icon] autorelease];
                [dyn setIsPinned: NO];
                [dyn setIsRunning: YES];
                NSUInteger ins = ([dockItems count] > 0) ? ([dockItems count] - 1) : 0;
                [dockItems insertObject: dyn atIndex: ins];
                layoutChanged = YES;
            }
        }
        int pstatus = pclose(pfp);
        psOk = (pstatus == 0 && [seenProcs count] > 0);
    }

    if (psOk) {
        for (i = [dockItems count]; i > 0; i--) {
            DockItem *item = [dockItems objectAtIndex: i - 1];
            NSString *pName = [item procName];
            BOOL alive = (pName && [pName length] > 0 && [seenProcs containsObject: pName]);
            if ([item isRunning] != alive) {
                [item setIsRunning: alive];
                stateChanged = YES;
            }
            if (!alive && ![item isPinned]) {
                [dockItems removeObjectAtIndex: i - 1];
                layoutChanged = YES;
            }
        }
    }

    if (layoutChanged) {
        [self applyDockLayout];
    }

    NSString *trashDir = [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/Trash/files"];
    NSArray *trashFiles = [[NSFileManager defaultManager] directoryContentsAtPath: trashDir];
    BOOL hasTrash = NO;
    for (i = 0; i < [trashFiles count]; i++) {
        if (![[trashFiles objectAtIndex: i] hasPrefix: @"."]) {
            hasTrash = YES;
            break;
        }
    }
    if (hasTrash != [dockView isTrashFull]) {
        [dockView setTrashFull: hasTrash];
        stateChanged = YES;
    }
    if (layoutChanged || stateChanged) {
        [dockView setNeedsDisplay: YES];
    }
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app
{
    return NO;
}

- (void) applyDockLayout
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    CGFloat iconSz = (CGFloat)[ud integerForKey: @"DockIconSize"];
    if (iconSz < 24.0 || iconSz > 72.0) iconSz = ICON_SIZE;
    BOOL showLbls = ![ud boolForKey: @"DockHideLabels"];

    CGFloat itemW = iconSz + 26.0;
    CGFloat dockH = iconSz + (showLbls ? 28.0 : 18.0);

    NSRect sr = puntaLiveScreenFrame();
    liveScreenOriginX = sr.origin.x;
    liveScreenOriginY = sr.origin.y;
    liveScreenW = sr.size.width;
    liveScreenH = sr.size.height;
    cachedShowLabels = showLbls;
    CGFloat sw = sr.size.width;
    CGFloat dockW = (DOCK_PADDING_X * 2.0) + ([dockItems count] * itemW);
    if (dockW > sw - 20.0 && [dockItems count] > 0) {
        itemW = floor((sw - 20.0 - (DOCK_PADDING_X * 2.0)) / (CGFloat)[dockItems count]);
        if (itemW < 34.0) itemW = 34.0;
        if (iconSz > itemW - 18.0) iconSz = MAX(20.0, itemW - 18.0);
        dockH = iconSz + (showLbls ? 28.0 : 18.0);
        dockW = (DOCK_PADDING_X * 2.0) + ([dockItems count] * itemW);
        if (dockW > sw - 20.0) dockW = sw - 20.0;
    }

    CGFloat dockX = sr.origin.x + floor((sw - dockW) / 2.0);
    CGFloat dockY = NSMinY(sr) + DOCK_MARGIN_Y;

    [dockWin setFrame: NSMakeRect(dockX, dockY, dockW, dockH) display: YES];
    [dockView setFrame: NSMakeRect(0.0, 0.0, dockW, dockH)];
    [dockView setIconSize: iconSz itemWidth: itemW showLabels: showLbls];
    if (!([[NSUserDefaults standardUserDefaults] boolForKey: @"DockAutoHide"] && isAutoHidden)) {
        [dockWin orderFrontRegardless];
    }

    /* Masaüstünden ve Finder'dan sürükle-bırak için Çöp Kutusu & tüm Dock ikon koordinatlarını kaydet */
    NSString *rtDir = puntaRuntimeDir();
    if ([dockItems count] > 0) {
        CGFloat tx = dockX + DOCK_PADDING_X + ([dockItems count] - 1) * itemW;
        NSString *trect = [NSString stringWithFormat: @"%.1f %.1f %.1f %.1f", tx, dockY, itemW, dockH];
        NSString *tpath = [rtDir stringByAppendingPathComponent: @"trash_rect"];
        [trect writeToFile: tpath atomically: YES encoding: NSUTF8StringEncoding error: nil];

        NSString *drect = [NSString stringWithFormat: @"%.1f %.1f %.1f %.1f", dockX, dockY, dockW, dockH];
        NSString *dpath = [rtDir stringByAppendingPathComponent: @"dock_rect"];
        [drect writeToFile: dpath atomically: YES encoding: NSUTF8StringEncoding error: nil];

        NSMutableArray *exportItems = [NSMutableArray arrayWithCapacity: [dockItems count]];
        NSUInteger di;
        for (di = 0; di < [dockItems count]; di++) {
            DockItem *dit = [dockItems objectAtIndex: di];
            CGFloat ix = dockX + DOCK_PADDING_X + di * itemW;
            BOOL isTr = [[dit procName] isEqualToString: @"PuntaTrash"];
            [exportItems addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                [NSNumber numberWithDouble: ix], @"x",
                [NSNumber numberWithDouble: dockY], @"y",
                [NSNumber numberWithDouble: itemW], @"w",
                [NSNumber numberWithDouble: dockH], @"h",
                ([dit appName] ?: @""), @"appName",
                ([dit procName] ?: @""), @"procName",
                [NSNumber numberWithBool: isTr], @"isTrash",
                nil]];
        }
        NSString *ipath = [rtDir stringByAppendingPathComponent: @"dock_items.plist"];
        [exportItems writeToFile: ipath atomically: YES];
    }

    /* puntawm tam ekran (Zoom) için güncel Dock alt payını yaz */
    BOOL autoHide = [[NSUserDefaults standardUserDefaults] boolForKey: @"DockAutoHide"];
    int reserveH = autoHide ? 6 : (int)(dockH + DOCK_MARGIN_Y + 4.0);
    NSString *rpath = [rtDir stringByAppendingPathComponent: @"dock_reserve"];
    [[NSString stringWithFormat: @"%d", reserveH]
        writeToFile: rpath atomically: YES encoding: NSUTF8StringEncoding error: nil];
}

- (void) onPickIconSize: (id)sender
{
    NSInteger sz = [sender tag];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger: sz forKey: @"DockIconSize"];
    [ud synchronize];
    [self applyDockLayout];
}

- (void) onToggleLabels: (id)sender
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool: ([sender state] == NSOffState) forKey: @"DockHideLabels"];
    [ud synchronize];
    [self applyDockLayout];
}

- (void) dockDidRequestSettings
{
    if (system("pgrep -x Settings >/dev/null 2>&1") == 0) {
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaActivateApp"
                          object: @"Settings"];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaOpenSettingsPane"
                          object: @"DesktopUI"];
    } else {
        puntaDockLaunchDetached(@"Settings", @"DesktopUI");
    }
}

- (void) applicationDidFinishLaunching: (NSNotification *)notif
{
    NSRect sr0 = [[NSScreen mainScreen] frame];
    liveScreenW = sr0.size.width;
    liveScreenH = sr0.size.height;
    [self loadApplications];

    dockWin = [[PuntaDockWindow alloc]
        initWithContentRect: NSMakeRect(0.0, DOCK_MARGIN_Y, 300.0, DOCK_HEIGHT)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [dockWin setTitle: @"PuntaDockBar"];
    [dockWin setLevel: NSMainMenuWindowLevel];

    dockView = [[PuntaDockView alloc] initWithFrame: NSMakeRect(0.0, 0.0, 300.0, DOCK_HEIGHT)];
    [dockView setDelegate: self];
    [dockView setItems: dockItems];
    [dockWin setContentView: dockView];

    [self applyDockLayout];
    [self updateRunningState];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onDockSettingsChanged:)
               name: @"PuntaDockSettingsChanged"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onDockLiveResize:)
               name: @"PuntaDockLiveResize"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onScreenResized:)
               name: @"PuntaScreenResized"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onCloseAllMenus:)
               name: @"PuntaCloseAllMenus"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onDockPinApp:)
               name: @"PuntaDockPinApp"
             object: nil];

    lastHoverIdx = -1;
    refreshTimer = [NSTimer scheduledTimerWithTimeInterval: 3.0
                                                    target: self
                                                  selector: @selector(tick:)
                                                  userInfo: nil
                                                   repeats: YES];
    hoverTimer = [NSTimer scheduledTimerWithTimeInterval: 0.20
                                                  target: self
                                                selector: @selector(checkHover:)
                                                userInfo: nil
                                                 repeats: YES];
}

- (void) hidePreviewWin
{
    if (previewWin && [previewWin isVisible]) {
        [previewWin orderOut: nil];
    }
    lastHoverIdx = -1;
}

- (void) checkHover: (NSTimer *)t
{
    /* Açık bir sağ tık / bağlam menüsü varken önizleme balonunu açıp odağı çalma */
    NSArray *appWins = [NSApp windows];
    NSUInteger wi;
    for (wi = 0; wi < [appWins count]; wi++) {
        NSWindow *aw = [appWins objectAtIndex: wi];
        if (aw != dockWin && aw != previewWin && [aw isVisible]) {
            [self hidePreviewWin];
            return;
        }
    }
    NSPoint mp = [NSEvent mouseLocation];
    static NSPoint prevMousePt = { -9999.0, -9999.0 };
    static int idleHoverSkips = 0;
    if (mp.x == prevMousePt.x && mp.y == prevMousePt.y && !isAutoHidden && lastHoverIdx == -1 && ++idleHoverSkips < 15) {
        return;
    }
    idleHoverSkips = 0;
    prevMousePt = mp;
    NSRect sr = puntaLiveScreenFrame();
    CGFloat sw = sr.size.width;
    CGFloat expectedDockY = NSMinY(sr) + DOCK_MARGIN_Y;

    NSRect df = [dockWin frame];
    CGFloat expectedDockX = sr.origin.x + floor((sw - df.size.width) * 0.5);
    if (!isAutoHidden && (fabs(df.origin.x - expectedDockX) > 2.0 || fabs(df.origin.y - expectedDockY) > 2.0)) {
        [dockWin setFrameOrigin: NSMakePoint(expectedDockX, expectedDockY)];
    }
    df.origin.x = expectedDockX;
    if (!isAutoHidden) df.origin.y = expectedDockY;

    BOOL autoHide = [[NSUserDefaults standardUserDefaults] boolForKey: @"DockAutoHide"];
    if (autoHide) {
        CGFloat bottomEdgeCocoaY = NSMinY(sr) + 12.0;
        NSRect triggerRect = NSMakeRect(df.origin.x, expectedDockY, df.size.width, df.size.height + 8.0);
        BOOL mouseAtBottom = (mp.y <= bottomEdgeCocoaY);
        BOOL mouseOnDock = (!isAutoHidden && NSPointInRect(mp, triggerRect));
        BOOL mouseOnPrev = (previewWin && [previewWin isVisible] && NSPointInRect(mp, [previewWin frame]));
        if (mouseAtBottom || mouseOnDock || mouseOnPrev) {
            if (isAutoHidden) {
                isAutoHidden = NO;
                [dockWin setFrameOrigin: NSMakePoint(df.origin.x, expectedDockY)];
                [dockWin orderFrontRegardless];
                df.origin.y = expectedDockY;
            }
        } else {
            if (!isAutoHidden) {
                isAutoHidden = YES;
                [self hidePreviewWin];
                [dockWin orderOut: nil];
            }
            return;
        }
    } else if (isAutoHidden) {
        isAutoHidden = NO;
        [dockWin setFrameOrigin: NSMakePoint(df.origin.x, expectedDockY)];
        [dockWin orderFrontRegardless];
        df.origin.y = expectedDockY;
    }
    if (previewWin && [previewWin isVisible] && NSPointInRect(mp, [previewWin frame])) {
        return;
    }
    if (!NSPointInRect(mp, df)) {
        [dockView setHoverIndex: -1];
        [self hidePreviewWin];
        return;
    }
    NSPoint localPt = NSMakePoint(mp.x - df.origin.x, mp.y - df.origin.y);
    NSInteger idx = [dockView indexAtPoint: localPt];
    [dockView setHoverIndex: idx];
    if (idx == lastHoverIdx) return;

    if (idx < 0 || idx >= (NSInteger)[dockItems count]) {
        [self hidePreviewWin];
        return;
    }
    DockItem *item = [dockItems objectAtIndex: (NSUInteger)idx];
    if (![item isRunning] || [[item procName] isEqualToString: @"PuntaTrash"]) {
        [self hidePreviewWin];
        return;
    }
    NSArray *wins = puntaWindowsForProcName([item procName]);
    if ([wins count] == 0) {
        [self hidePreviewWin];
        return;
    }

    lastHoverIdx = idx;
    CGFloat pw = 250.0;
    CGFloat ph = 30.0 + [wins count] * 24.0;
    CGFloat itemW = (df.size.width - DOCK_PADDING_X * 2.0) / (CGFloat)[dockItems count];
    CGFloat cx = df.origin.x + DOCK_PADDING_X + ((CGFloat)idx + 0.5) * itemW;
    CGFloat px = cx - pw / 2.0;
    if (px < 8.0) px = 8.0;
    if (px + pw > sw - 8.0) px = sw - pw - 8.0;
    CGFloat py = expectedDockY + df.size.height + 6.0;

    if (previewWin) { [previewWin orderOut: nil]; RELEASE(previewWin); previewWin = nil; }
    previewWin = [[PuntaDockPopupWindow alloc]
        initWithContentRect: NSMakeRect(px, py, pw, ph)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [previewWin setLevel: NSMainMenuWindowLevel + 4];
    [previewWin setAcceptsMouseMovedEvents: YES];
    PuntaDockPreviewView *pv = [[[PuntaDockPreviewView alloc]
        initWithFrame: NSMakeRect(0, 0, pw, ph)
                title: [item displayName]
                 proc: [item procName]
                 wins: wins
             ownerWin: previewWin] autorelease];
    [previewWin setContentView: pv];
    [previewWin orderFrontRegardless];
}

- (void) _onCloseAllMenus: (NSNotification *)notif
{
    if ([[notif object] isEqualToString: @"Dock"] || [[notif object] isEqualToString: @"PuntaDock"]) return;
    [dockView closeContextMenu];
}

- (void) _onDockPinApp: (NSNotification *)notif
{
    NSString *appPath = [notif object];
    if (!appPath || [appPath length] == 0) return;
    NSString *pName = [[appPath lastPathComponent] stringByDeletingPathExtension];
    if ([pName length] == 0 || [pName isEqualToString: @"PuntaTrash"]) return;

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableArray *pinned = [NSMutableArray arrayWithArray: ([ud arrayForKey: @"DockPinnedApps"] ?: [NSArray array])];
    if (![pinned containsObject: pName]) {
        [pinned addObject: pName];
        [ud setObject: pinned forKey: @"DockPinnedApps"];
        [ud synchronize];
    }
    RELEASE(dockItems);
    [self loadApplications];
    [dockView setItems: dockItems];
    [self applyDockLayout];
    [self updateRunningState];
}

- (void) _flushLiveResize
{
    liveResizeScheduled = NO;
    CGFloat iconSz = pendingLiveIconSz;
    if (iconSz < 24.0 || iconSz > 72.0 || !dockWin || !dockView) return;
    BOOL showLbls = cachedShowLabels;
    CGFloat sw = (liveScreenW > 300.0) ? liveScreenW : puntaLiveScreenFrame().size.width;
    CGFloat itemW = iconSz + 26.0;
    CGFloat dockH = iconSz + (showLbls ? 28.0 : 18.0);
    CGFloat dockW = (DOCK_PADDING_X * 2.0) + ([dockItems count] * itemW);
    if (dockW > sw - 20.0 && [dockItems count] > 0) {
        itemW = floor((sw - 20.0 - (DOCK_PADDING_X * 2.0)) / (CGFloat)[dockItems count]);
        if (itemW < 34.0) itemW = 34.0;
        if (iconSz > itemW - 18.0) iconSz = MAX(20.0, itemW - 18.0);
        dockH = iconSz + (showLbls ? 28.0 : 18.0);
        dockW = (DOCK_PADDING_X * 2.0) + ([dockItems count] * itemW);
        if (dockW > sw - 20.0) dockW = sw - 20.0;
    }
    CGFloat dockX = liveScreenOriginX + floor((sw - dockW) / 2.0);
    CGFloat dockY = liveScreenOriginY + DOCK_MARGIN_Y;
    [dockWin setFrame: NSMakeRect(dockX, dockY, dockW, dockH) display: YES];
    [dockView setFrame: NSMakeRect(0.0, 0.0, dockW, dockH)];
    [dockView setIconSize: iconSz itemWidth: itemW showLabels: showLbls];
}

- (void) _onDockLiveResize: (NSNotification *)notif
{
    NSString *obj = [notif object];
    int sz = obj ? [obj intValue] : 0;
    if (sz < 24 || sz > 72) return;
    pendingLiveIconSz = (CGFloat)sz;
    if (!liveResizeScheduled) {
        liveResizeScheduled = YES;
        [self performSelector: @selector(_flushLiveResize) withObject: nil afterDelay: 0.0];
    }
}

- (void) _onDockSettingsChanged: (NSNotification *)notif
{
    [NSUserDefaults resetStandardUserDefaults];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *obj = [notif object];
    if (obj && [obj intValue] >= 24 && [obj intValue] <= 72) {
        [ud setInteger: [obj intValue] forKey: @"DockIconSize"];
    }
    [ud synchronize];
    [self applyDockLayout];
}

- (void) _onScreenResized: (NSNotification *)notif
{
    (void)notif;
    [self applyDockLayout];
}

- (void) tick: (NSTimer *)t
{
    [self updateRunningState];
}

- (void) dealloc
{
    RELEASE(dockItems);
    RELEASE(dockView);
    RELEASE(dockWin);
    [super dealloc];
}

@end

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaDock");
    [NSApplication sharedApplication];

    PuntaDockController *ctrl = [[PuntaDockController alloc] init];
    [NSApp setDelegate: ctrl];
    [NSApp run];

    RELEASE(ctrl);
    RELEASE(pool);
    return 0;
}
