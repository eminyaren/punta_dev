#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaThemeTokens.h"
#import "PuntaTermSession.h"
#include <math.h>

static NSColor *colorFromUInt(unsigned int c)
{
    CGFloat r = ((c >> 16) & 0xFF) / 255.0;
    CGFloat g = ((c >> 8)  & 0xFF) / 255.0;
    CGFloat b = (c & 0xFF) / 255.0;
    return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1.0];
}

@class PuntaTermWindowController;

@interface PuntaTermView : NSView
{
    PuntaTermSession *session;
    NSFont         *font;
    CGFloat         cellW;
    CGFloat         cellH;
    NSInteger       scrollOffset;
    BOOL            darkMode;

    BOOL            selecting;
    int             selStartCol, selStartRow;
    int             selEndCol, selEndRow;
    BOOL            hasSelection;

    PuntaTermWindowController *winCtrl;
}
- (void) setSession: (PuntaTermSession *)s;
- (PuntaTermSession *) session;
- (void) setWinCtrl: (PuntaTermWindowController *)wc;
- (void) setFontSize: (CGFloat)sz;
- (CGFloat) fontSize;
- (void) setDarkMode: (BOOL)dm;
- (BOOL) darkMode;
- (void) setScrollOffset: (NSInteger)off;
- (NSInteger) scrollOffset;
- (void) syncSessionSize;
- (NSString *) selectedText;
- (void) copySelection: (id)sender;
- (void) pasteClipboard: (id)sender;
@end

@interface PuntaTermWindowController : NSObject <PuntaTermSessionDelegate>
{
    NSWindow       *win;
    NSView         *tabBar;
    PuntaTermView    *termView;
    NSScroller     *scroller;
    NSMutableArray *sessions;
    NSInteger       activeTab;
    CGFloat         fontSize;
    BOOL            darkMode;
}
- (void) newTab: (id)sender;
- (void) closeActiveTab: (id)sender;
- (void) updateScroller;
- (void) rebuildTabBar;
- (PuntaTermView *) termView;
- (NSWindow *) window;
@end

@implementation PuntaTermView

- (id) initWithFrame: (NSRect)f
{
    self = [super initWithFrame: f];
    if (self) {
        darkMode = YES;
        [self setFontSize: 13.0];
    }
    return self;
}

- (void) dealloc
{
    RELEASE(font);
    [super dealloc];
}

- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstResponder { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }

- (void) setWinCtrl: (PuntaTermWindowController *)wc { winCtrl = wc; }
- (void) setSession: (PuntaTermSession *)s
{
    session = s;
    scrollOffset = 0;
    hasSelection = NO;
    [self syncSessionSize];
    [self setNeedsDisplay: YES];
}
- (PuntaTermSession *) session { return session; }

- (void) setFontSize: (CGFloat)sz
{
    if (sz < 9.0) sz = 9.0;
    if (sz > 26.0) sz = 26.0;
    NSFont *f = nil;
    NSArray *cands = [NSArray arrayWithObjects:
        @"JetBrainsMono-Regular", @"JetBrains Mono",
        @"FiraCode-Regular", @"Fira Code",
        @"DejaVuSansMono", @"DejaVu Sans Mono",
        @"LiberationMono", @"Courier", nil];
    NSUInteger ci;
    for (ci = 0; ci < [cands count] && !f; ci++) {
        f = [NSFont fontWithName: [cands objectAtIndex: ci] size: sz];
    }
    if (!f) f = [NSFont userFixedPitchFontOfSize: sz];
    ASSIGN(font, f);
    NSDictionary *attrs = [NSDictionary dictionaryWithObject: font forKey: NSFontAttributeName];
    NSSize m = [@"MMMMMMMMMM" sizeWithAttributes: attrs];
    cellW = floor((m.width / 10.0) + 0.5);
    if (cellW < 6.0) cellW = 8.0;
    cellH = ceil(sz * 1.38);
    if (cellH < 12.0) cellH = 16.0;
    [self syncSessionSize];
    [self setNeedsDisplay: YES];
}

- (CGFloat) fontSize { return [font pointSize]; }
- (void) setDarkMode: (BOOL)dm { darkMode = dm; [self setNeedsDisplay: YES]; }
- (BOOL) darkMode { return darkMode; }
- (NSInteger) scrollOffset { return scrollOffset; }

- (void) setScrollOffset: (NSInteger)off
{
    NSInteger maxOff = session ? (NSInteger)[session scrollbackCount] : 0;
    if (off < 0) off = 0;
    if (off > maxOff) off = maxOff;
    scrollOffset = off;
    [self setNeedsDisplay: YES];
}

- (void) syncSessionSize
{
    if (!session) return;
    NSRect b = [self bounds];
    int c = (int)floor((b.size.width - 8.0) / cellW);
    int r = (int)floor((b.size.height - 8.0) / cellH);
    if (c < 20) c = 20;
    if (r < 5) r = 5;
    [session resizeCols: c rows: r];
}

- (void) setFrameSize: (NSSize)sz
{
    [super setFrameSize: sz];
    [self syncSessionSize];
}

- (void) resizeWithOldSuperviewSize: (NSSize)oldSize
{
    [super resizeWithOldSuperviewSize: oldSize];
    [self syncSessionSize];
}

- (void) viewDidMoveToWindow
{
    [super viewDidMoveToWindow];
    [self syncSessionSize];
}

- (BOOL) isCellSelectedAtCol: (int)c row: (int)r
{
    if (!hasSelection) return NO;
    int sc = selStartCol, sr = selStartRow, ec = selEndCol, er = selEndRow;
    if (sr > er || (sr == er && sc > ec)) {
        int tc = sc, tr = sr; sc = ec; sr = er; ec = tc; er = tr;
    }
    if (r < sr || r > er) return NO;
    if (r == sr && c < sc) return NO;
    if (r == er && c > ec) return NO;
    return YES;
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    NSColor *defBg = darkMode
        ? [NSColor colorWithCalibratedRed: 0.11 green: 0.13 blue: 0.16 alpha: 1.0]
        : [NSColor colorWithCalibratedRed: 0.98 green: 0.98 blue: 0.99 alpha: 1.0];
    NSColor *defFg = darkMode
        ? [NSColor colorWithCalibratedRed: 0.86 green: 0.88 blue: 0.92 alpha: 1.0]
        : [NSColor colorWithCalibratedRed: 0.10 green: 0.11 blue: 0.14 alpha: 1.0];

    [defBg set];
    NSRectFill(b);
    if (!session) return;

    int rows = [session rows];
    int cols = [session cols];
    int curX = [session curX];
    int curY = [session curY];
    BOOL showCur = ([session cursorVisible] && scrollOffset == 0);

    int r, c;
    for (r = 0; r < rows; r++) {
        int rowCols = 0;
        const PuntaTermCell *cells = [session rowCellsAtDisplayRow: r scrollOffset: scrollOffset outCols: &rowCols];
        if (!cells) continue;
        CGFloat py = 4.0 + r * cellH;
        for (c = 0; c < cols && c < rowCols; c++) {
            PuntaTermCell cell = cells[c];
            CGFloat px = 4.0 + c * cellW;
            NSRect cr = NSMakeRect(px, py, cellW, cellH);

            BOOL rev = ((cell.attrs & 2) != 0);
            BOOL sel = [self isCellSelectedAtCol: c row: r];
            BOOL isCur = (showCur && r == curY && c == curX);

            NSColor *fg = (cell.fg == 0xFFFFFFFFU) ? defFg : colorFromUInt(cell.fg);
            NSColor *bg = (cell.bg == 0xFFFFFFFFU) ? defBg : colorFromUInt(cell.bg);
            if (rev) { NSColor *tmp = fg; fg = bg; bg = tmp; }

            if (sel) {
                [[NSColor colorWithCalibratedRed: 0.24 green: 0.46 blue: 0.78 alpha: 1.0] set];
                NSRectFill(cr);
                fg = [NSColor whiteColor];
            } else if (isCur) {
                [[NSColor colorWithCalibratedRed: 0.38 green: 0.68 blue: 0.94 alpha: 0.90] set];
                NSRectFill(cr);
                fg = [NSColor blackColor];
            } else if (cell.bg != 0xFFFFFFFFU || rev) {
                [bg set];
                NSRectFill(cr);
            }

            if (cell.ch > ' ') {
                NSString *s = [NSString stringWithCharacters: &cell.ch length: 1];
                NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
                    font, NSFontAttributeName,
                    fg, NSForegroundColorAttributeName, nil];
                [s drawAtPoint: NSMakePoint(px, py + 1.0) withAttributes: attrs];
            }
        }
    }
}

- (void) keyDown: (NSEvent *)ev
{
    if (!session) return;
    NSString *chars = [ev charactersIgnoringModifiers];
    NSUInteger mods = [ev modifierFlags];
    scrollOffset = 0;
    [winCtrl updateScroller];

    if ([chars length] > 0) {
        unichar ch = [chars characterAtIndex: 0];
        BOOL app = [session appCursorKeys];

        if (ch == NSUpArrowFunctionKey)    { [session sendString: (app ? @"\033OA" : @"\033[A")]; return; }
        if (ch == NSDownArrowFunctionKey)  { [session sendString: (app ? @"\033OB" : @"\033[B")]; return; }
        if (ch == NSRightArrowFunctionKey) { [session sendString: (app ? @"\033OC" : @"\033[C")]; return; }
        if (ch == NSLeftArrowFunctionKey)  { [session sendString: (app ? @"\033OD" : @"\033[D")]; return; }
        if (ch == NSHomeFunctionKey)       { [session sendString: @"\033[H"]; return; }
        if (ch == NSEndFunctionKey)        { [session sendString: @"\033[F"]; return; }
        if (ch == NSPageUpFunctionKey)     { [session sendString: @"\033[5~"]; return; }
        if (ch == NSPageDownFunctionKey)   { [session sendString: @"\033[6~"]; return; }
        if (ch == NSDeleteFunctionKey)     { [session sendString: @"\033[3~"]; return; }
        if (ch == 0x7F || ch == 0x08)      { char bs = 0x7F; [session sendBytes: &bs length: 1]; return; }
        if (ch == '\r' || ch == '\n')      { char cr = '\r'; [session sendBytes: &cr length: 1]; return; }

        if ((mods & (NSCommandKeyMask | NSControlKeyMask)) && (mods & NSShiftKeyMask)) {
            if (ch == 'c' || ch == 'C') { [self copySelection: nil]; return; }
            if (ch == 'v' || ch == 'V') { [self pasteClipboard: nil]; return; }
        }
        if ((mods & (NSCommandKeyMask | NSControlKeyMask)) && ch >= 'a' && ch <= 'z') {
            char ctrl = (char)(ch - 'a' + 1);
            [session sendBytes: &ctrl length: 1];
            return;
        }
        if ((mods & (NSCommandKeyMask | NSControlKeyMask)) && ch >= 'A' && ch <= 'Z') {
            char ctrl = (char)(ch - 'A' + 1);
            [session sendBytes: &ctrl length: 1];
            return;
        }
    }
    NSString *typed = [ev characters];
    if (typed && [typed length] > 0) {
        [session sendString: typed];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    [[self window] makeFirstResponder: self];
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    selStartCol = (int)((pt.x - 4.0) / cellW);
    selStartRow = (int)((pt.y - 4.0) / cellH);
    selEndCol = selStartCol;
    selEndRow = selStartRow;
    selecting = YES;
    hasSelection = NO;
    [self setNeedsDisplay: YES];
}

- (void) mouseDragged: (NSEvent *)ev
{
    if (!selecting) return;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    selEndCol = (int)((pt.x - 4.0) / cellW);
    selEndRow = (int)((pt.y - 4.0) / cellH);
    hasSelection = YES;
    [self setNeedsDisplay: YES];
}

- (void) mouseUp: (NSEvent *)ev
{
    selecting = NO;
}

- (void) scrollWheel: (NSEvent *)ev
{
    CGFloat dy = [ev deltaY];
    int step = (dy > 0) ? 3 : -3;
    [self setScrollOffset: scrollOffset + step];
    [winCtrl updateScroller];
}

- (NSString *) selectedText
{
    if (!hasSelection || !session) return @"";
    int rows = [session rows];
    int cols = [session cols];
    NSMutableString *out = [NSMutableString string];
    int r, c;
    for (r = 0; r < rows; r++) {
        int rowCols = 0;
        const PuntaTermCell *cells = [session rowCellsAtDisplayRow: r scrollOffset: scrollOffset outCols: &rowCols];
        if (!cells) continue;
        NSMutableString *line = [NSMutableString string];
        BOOL any = NO;
        for (c = 0; c < cols && c < rowCols; c++) {
            if ([self isCellSelectedAtCol: c row: r]) {
                any = YES;
                unichar ch = cells[c].ch ? cells[c].ch : ' ';
                [line appendFormat: @"%C", ch];
            }
        }
        if (any) {
            NSString *trimmed = [line stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
            if ([out length] > 0) [out appendString: @"\n"];
            [out appendString: trimmed];
        }
    }
    return out;
}

- (void) copySelection: (id)sender
{
    NSString *s = [self selectedText];
    if ([s length] > 0) {
        NSPasteboard *pb = [NSPasteboard generalPasteboard];
        [pb declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
        [pb setString: s forType: NSStringPboardType];
    }
}

- (void) pasteClipboard: (id)sender
{
    NSString *s = [[NSPasteboard generalPasteboard] stringForType: NSStringPboardType];
    if (s && [s length] > 0) {
        [session sendString: s];
    }
}

- (void) otherMouseDown: (NSEvent *)ev
{
    [[self window] makeFirstResponder: self];
    [self pasteClipboard: nil];
}

- (void) rightMouseDown: (NSEvent *)ev
{
    NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Terminal"] autorelease];
    [m addItemWithTitle: PUNTAL(@"Copy", @"Copy") action: @selector(copySelection:) keyEquivalent: @""];
    [m addItemWithTitle: PUNTAL(@"Paste", @"Paste") action: @selector(pasteClipboard:) keyEquivalent: @""];
    [m addItem: [NSMenuItem separatorItem]];
    [m addItemWithTitle: PUNTAL(@"Clear", @"Clear") action: @selector(clearTerm:) keyEquivalent: @""];
    [NSMenu popUpContextMenu: m withEvent: ev forView: self];
}

- (void) clearTerm: (id)sender
{
    [session clearScrollbackAndScreen];
    scrollOffset = 0;
    [winCtrl updateScroller];
}

@end

@interface PuntaFlatTabButton : NSView
{
    NSString *label;
    BOOL      active;
    BOOL      isAddBtn;
    NSInteger tabIndex;
    id        target;
    SEL       action;
    SEL       closeAction;
}
- (id) initWithFrame: (NSRect)f label: (NSString *)l active: (BOOL)act index: (NSInteger)idx addBtn: (BOOL)isAdd target: (id)t action: (SEL)a closeAction: (SEL)ca;
- (NSInteger) tag;
@end

@implementation PuntaFlatTabButton

- (id) initWithFrame: (NSRect)f label: (NSString *)l active: (BOOL)act index: (NSInteger)idx addBtn: (BOOL)isAdd target: (id)t action: (SEL)a closeAction: (SEL)ca
{
    self = [super initWithFrame: f];
    if (self) {
        label = [l copy];
        active = act;
        tabIndex = idx;
        isAddBtn = isAdd;
        target = t;
        action = a;
        closeAction = ca;
    }
    return self;
}

- (void) dealloc { RELEASE(label); [super dealloc]; }
- (NSInteger) tag { return tabIndex; }
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    if (isAddBtn) {
        [puntaColorTabInactiveBg() setFill];
        NSRectFill(b);
        [puntaColorHairline() set];
        NSFrameRectWithWidth(b, 1.0);
        [puntaColorTextSecondary() setFill];
        CGFloat cx = b.size.width / 2.0, cy = b.size.height / 2.0;
        NSRectFill(NSMakeRect(cx - 4.5, cy - 0.8, 9.0, 1.6));
        NSRectFill(NSMakeRect(cx - 0.8, cy - 4.5, 1.6, 9.0));
        return;
    }

    if (active) {
        [puntaColorSurfaceBg() setFill];
        NSRectFill(b);
        [puntaColorBorder() setFill];
        NSRectFill(NSMakeRect(0, 0, 1.0, b.size.height));
        NSRectFill(NSMakeRect(b.size.width - 1.0, 0, 1.0, b.size.height));
        [puntaAccentColor(1.0) setFill];
        NSRectFill(NSMakeRect(0, b.size.height - 2.0, b.size.width, 2.0));
    } else {
        [puntaColorTabInactiveBg() setFill];
        NSRectFill(b);
        [puntaColorHairline() set];
        NSFrameRectWithWidth(b, 1.0);
    }

    NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
        (active ? [NSFont boldSystemFontOfSize: 11.5] : [NSFont systemFontOfSize: 11.5]), NSFontAttributeName,
        (active ? puntaColorTextPrimary() : puntaColorTextSecondary()), NSForegroundColorAttributeName,
        nil];
    NSSize sz = [label sizeWithAttributes: attrs];
    [label drawAtPoint: NSMakePoint(10.0, floor((b.size.height - sz.height) / 2.0)) withAttributes: attrs];

    if (closeAction != NULL) {
        NSDictionary *xAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 11.0], NSFontAttributeName,
            puntaColorTextSecondary(), NSForegroundColorAttributeName,
            nil];
        [@"×" drawAtPoint: NSMakePoint(b.size.width - 16.0, floor((b.size.height - sz.height) / 2.0)) withAttributes: xAttrs];
    }
}

- (void) mouseUp: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSRect b = [self bounds];
    if (!NSPointInRect(pt, b)) return;
    if (!isAddBtn && closeAction != NULL && pt.x >= b.size.width - 20.0) {
        [target performSelector: closeAction withObject: self];
    } else if (target && action) {
        [target performSelector: action withObject: self];
    }
}

@end

@implementation PuntaTermWindowController

- (id) init
{
    return [self initWithWorkingDirectory: nil];
}

- (id) initWithWorkingDirectory: (NSString *)cwd
{
    self = [super init];
    if (self) {
        sessions = [[NSMutableArray alloc] init];
        fontSize = 13.0;
        darkMode = YES;
        [self buildWindow];
        [self newTabWithWorkingDirectory: cwd];
    }
    return self;
}

- (void) dealloc
{
    NSUInteger i;
    for (i = 0; i < [sessions count]; i++) {
        [[sessions objectAtIndex: i] closeSession];
    }
    RELEASE(sessions);
    RELEASE(win);
    [super dealloc];
}

- (PuntaTermView *) termView { return termView; }
- (NSWindow *) window { return win; }

- (void) buildWindow
{
    NSRect sr = [[NSScreen mainScreen] frame];
    CGFloat w = 720.0, h = 460.0;
    win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect((sr.size.width - w) / 2.0, (sr.size.height - h) / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: @"Terminal"];
    [win setDelegate: self];

    NSView *cv = [win contentView];

    tabBar = [[[NSView alloc] initWithFrame: NSMakeRect(0, h - 26, w, 26)] autorelease];
    [tabBar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: tabBar];

    scroller = [[[NSScroller alloc] initWithFrame: NSMakeRect(w - 16, 0, 16, h - 26)] autorelease];
    [scroller setAutoresizingMask: NSViewMinXMargin | NSViewHeightSizable];
    [scroller setTarget: self];
    [scroller setAction: @selector(onScroll:)];
    [cv addSubview: scroller];

    termView = [[[PuntaTermView alloc] initWithFrame: NSMakeRect(0, 0, w - 16, h - 26)] autorelease];
    [termView setWinCtrl: self];
    [termView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [cv addSubview: termView];

    [win makeKeyAndOrderFront: nil];
    [win makeFirstResponder: termView];
}

- (void) onCloseTabButton: (id)sender
{
    NSInteger idx = [sender tag];
    if ([sessions count] <= 1) {
        [win performClose: nil];
        return;
    }
    if (idx >= 0 && idx < (NSInteger)[sessions count]) {
        PuntaTermSession *s = [sessions objectAtIndex: (NSUInteger)idx];
        [s closeSession];
        [sessions removeObjectAtIndex: (NSUInteger)idx];
        if (activeTab >= (NSInteger)[sessions count]) activeTab = (NSInteger)[sessions count] - 1;
        [termView setSession: [sessions objectAtIndex: (NSUInteger)activeTab]];
        [self rebuildTabBar];
        [self updateScroller];
    }
}

- (void) rebuildTabBar
{
    NSArray *subs = [NSArray arrayWithArray: [tabBar subviews]];
    NSUInteger i;
    for (i = 0; i < [subs count]; i++) [[subs objectAtIndex: i] removeFromSuperview];

    CGFloat bx = 4.0;
    for (i = 0; i < [sessions count]; i++) {
        BOOL act = ((NSInteger)i == activeTab);
        NSString *lbl = [NSString stringWithFormat: @"Tab %lu", (unsigned long)(i + 1)];
        SEL csel = ([sessions count] > 1) ? @selector(onCloseTabButton:) : NULL;
        PuntaFlatTabButton *tb = [[[PuntaFlatTabButton alloc]
            initWithFrame: NSMakeRect(bx, 2, 108, 22)
                    label: lbl
                   active: act
                    index: (NSInteger)i
                   addBtn: NO
                   target: self
                   action: @selector(onSelectTab:)
              closeAction: csel] autorelease];
        [tabBar addSubview: tb];
        bx += 112.0;
    }

    PuntaFlatTabButton *addBtn = [[[PuntaFlatTabButton alloc]
        initWithFrame: NSMakeRect(bx, 2, 26, 22)
                label: @"+"
               active: NO
                index: -1
               addBtn: YES
               target: self
               action: @selector(newTab:)
          closeAction: NULL] autorelease];
    [tabBar addSubview: addBtn];
}

- (void) updateScroller
{
    PuntaTermSession *s = [termView session];
    if (!s) return;
    NSUInteger sb = [s scrollbackCount];
    if (sb == 0) {
        [scroller setFloatValue: 1.0 knobProportion: 1.0];
        [scroller setEnabled: NO];
        return;
    }
    [scroller setEnabled: YES];
    CGFloat total = (CGFloat)(sb + (NSUInteger)[s rows]);
    CGFloat prop = (CGFloat)[s rows] / total;
    CGFloat val = 1.0 - ((CGFloat)[termView scrollOffset] / (CGFloat)sb);
    [scroller setFloatValue: val knobProportion: prop];
}

- (void) onScroll: (id)sender
{
    PuntaTermSession *s = [termView session];
    if (!s) return;
    NSUInteger sb = [s scrollbackCount];
    NSInteger off = (NSInteger)round((1.0 - [scroller floatValue]) * (CGFloat)sb);
    [termView setScrollOffset: off];
    [self updateScroller];
}

- (void) onSelectTab: (id)sender
{
    NSInteger idx = [sender tag];
    if (idx >= 0 && idx < (NSInteger)[sessions count]) {
        activeTab = idx;
        [termView setSession: [sessions objectAtIndex: (NSUInteger)idx]];
        [self rebuildTabBar];
        [self updateScroller];
        [win makeFirstResponder: termView];
    }
}

- (void) windowDidResize: (NSNotification *)n
{
    [termView syncSessionSize];
    [self updateScroller];
}

- (void) newTab: (id)sender
{
    [self newTabWithWorkingDirectory: nil];
}

- (void) newTabWithWorkingDirectory: (NSString *)cwd
{
    PuntaTermSession *s = [[[PuntaTermSession alloc] initWithCols: 80 rows: 24 workingDirectory: cwd] autorelease];
    [s setDelegate: self];
    [sessions addObject: s];
    activeTab = (NSInteger)([sessions count] - 1);
    [termView setSession: s];
    [self rebuildTabBar];
    [self updateScroller];
    [win makeFirstResponder: termView];
}

- (void) closeActiveTab: (id)sender
{
    if ([sessions count] <= 1) {
        [win performClose: nil];
        return;
    }
    PuntaTermSession *s = [sessions objectAtIndex: (NSUInteger)activeTab];
    [s closeSession];
    [sessions removeObjectAtIndex: (NSUInteger)activeTab];
    if (activeTab >= (NSInteger)[sessions count]) activeTab = (NSInteger)[sessions count] - 1;
    [termView setSession: [sessions objectAtIndex: (NSUInteger)activeTab]];
    [self rebuildTabBar];
    [self updateScroller];
}

- (void) termSessionDidUpdate: (id)session
{
    if (session == [termView session]) {
        [termView setNeedsDisplay: YES];
        [self updateScroller];
    }
}

- (void) termSessionDidExit: (id)session
{
    NSUInteger idx = [sessions indexOfObject: session];
    if (idx != NSNotFound) {
        if ([sessions count] <= 1) {
            [win close];
        } else {
            [sessions removeObjectAtIndex: idx];
            if (activeTab >= (NSInteger)[sessions count]) activeTab = (NSInteger)[sessions count] - 1;
            [termView setSession: [sessions objectAtIndex: (NSUInteger)activeTab]];
            [self rebuildTabBar];
        }
    }
}

@end

@interface PuntaTerminalApp : NSObject
{
    NSMutableArray *winCtrls;
}
@end

@implementation PuntaTerminalApp

- (id) init
{
    self = [super init];
    if (self) winCtrls = [[NSMutableArray alloc] init];
    return self;
}

- (void) dealloc { RELEASE(winCtrls); [super dealloc]; }

- (PuntaTermWindowController *) activeCtrl
{
    NSWindow *kw = [NSApp keyWindow];
    NSUInteger i;
    for (i = 0; i < [winCtrls count]; i++) {
        PuntaTermWindowController *c = [winCtrls objectAtIndex: i];
        if ([c window] == kw) return c;
    }
    return ([winCtrls count] > 0) ? [winCtrls objectAtIndex: 0] : nil;
}

- (void) setupMenu
{
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"Terminal"] autorelease];

    NSMenuItem *appItem = [mainMenu addItemWithTitle: @"Terminal" action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Terminal"] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Info Panel...", @"Info Panel...") action: @selector(orderFrontStandardAboutPanel:) keyEquivalent: @""];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), @"Terminal"] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];

    NSMenuItem *fileItem = [mainMenu addItemWithTitle: PUNTAL(@"File", @"File") action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"File", @"File")] autorelease];
    [fileMenu addItemWithTitle: PUNTAL(@"New Window", @"New Window") action: @selector(onNewWindow:) keyEquivalent: @"n"];
    [fileMenu addItemWithTitle: PUNTAL(@"New Tab", @"New Tab") action: @selector(onNewTab:) keyEquivalent: @"t"];
    [fileMenu addItemWithTitle: PUNTAL(@"Close Tab", @"Close Tab") action: @selector(onCloseTab:) keyEquivalent: @"w"];
    [fileItem setSubmenu: fileMenu];

    NSMenuItem *editItem = [mainMenu addItemWithTitle: PUNTAL(@"Edit", @"Edit") action: NULL keyEquivalent: @""];
    NSMenu *editMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Edit", @"Edit")] autorelease];
    [editMenu addItemWithTitle: PUNTAL(@"Copy", @"Copy") action: @selector(onCopy:) keyEquivalent: @"C"];
    [editMenu addItemWithTitle: PUNTAL(@"Paste", @"Paste") action: @selector(onPaste:) keyEquivalent: @"V"];
    [editMenu addItemWithTitle: PUNTAL(@"Clear", @"Clear") action: @selector(onClear:) keyEquivalent: @"k"];
    [editItem setSubmenu: editMenu];

    NSMenuItem *viewItem = [mainMenu addItemWithTitle: PUNTAL(@"View", @"View") action: NULL keyEquivalent: @""];
    NSMenu *viewMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"View", @"View")] autorelease];
    [viewMenu addItemWithTitle: PUNTAL(@"Larger Font", @"Larger Font") action: @selector(onLargerFont:) keyEquivalent: @"+"];
    [viewMenu addItemWithTitle: PUNTAL(@"Smaller Font", @"Smaller Font") action: @selector(onSmallerFont:) keyEquivalent: @"-"];
    [viewMenu addItemWithTitle: PUNTAL(@"Toggle Dark / Light", @"Toggle Dark / Light") action: @selector(onToggleTheme:) keyEquivalent: @""];
    [viewItem setSubmenu: viewMenu];

    [NSApp setMainMenu: mainMenu];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
    [self setupMenu];
    const char *envCwd = getenv("PUNTA_TERM_CWD");
    NSString *initCwd = (envCwd && envCwd[0]) ? [NSString stringWithUTF8String: envCwd] : nil;
    unsetenv("PUNTA_TERM_CWD");
    if (initCwd) {
        PuntaTermWindowController *c = [[[PuntaTermWindowController alloc] initWithWorkingDirectory: initCwd] autorelease];
        [winCtrls addObject: c];
    } else {
        [self onNewWindow: nil];
    }
    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(onOpenTerminalAtPath:)
               name: @"PuntaOpenTerminalAtPath"
             object: nil];
}

- (void) onOpenTerminalAtPath: (NSNotification *)note
{
    NSString *dir = [note object];
    if (![dir isKindOfClass: [NSString class]] || ![dir length]) return;
    PuntaTermWindowController *c = [[[PuntaTermWindowController alloc] initWithWorkingDirectory: dir] autorelease];
    [winCtrls addObject: c];
    [NSApp activateIgnoringOtherApps: YES];
    [[c window] makeKeyAndOrderFront: nil];
}

- (void) onNewWindow: (id)sender
{
    PuntaTermWindowController *c = [[[PuntaTermWindowController alloc] init] autorelease];
    [winCtrls addObject: c];
}

- (void) actionNewWindow: (id)sender
{
    [self onNewWindow: sender];
}

- (void) onNewTab: (id)sender    { [[self activeCtrl] newTab: sender]; }
- (void) onCloseTab: (id)sender  { [[self activeCtrl] closeActiveTab: sender]; }
- (void) onCopy: (id)sender      { [[[self activeCtrl] termView] copySelection: sender]; }
- (void) onPaste: (id)sender     { [[[self activeCtrl] termView] pasteClipboard: sender]; }
- (void) onClear: (id)sender     { [[[self activeCtrl] termView] clearTerm: sender]; }

- (void) onLargerFont: (id)sender
{
    PuntaTermView *tv = [[self activeCtrl] termView];
    [tv setFontSize: [tv fontSize] + 2.0];
}

- (void) onSmallerFont: (id)sender
{
    PuntaTermView *tv = [[self activeCtrl] termView];
    [tv setFontSize: [tv fontSize] - 2.0];
}

- (void) onToggleTheme: (id)sender
{
    PuntaTermView *tv = [[self activeCtrl] termView];
    [tv setDarkMode: ![tv darkMode]];
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    if (!filename || [filename length] == 0) return NO;
    PuntaTermView *tv = [[self activeCtrl] termView];
    if (tv) {
        NSString *esc = [filename stringByReplacingOccurrencesOfString: @"'" withString: @"'\\''"];
        NSString *quoted = [NSString stringWithFormat: @"'%@' ", esc];
        [[tv session] sendString: quoted];
        return YES;
    }
    return NO;
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app { return NO; }

@end

int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaTerminal");
    [NSApplication sharedApplication];
    PuntaTerminalApp *app = [[PuntaTerminalApp alloc] init];
    [NSApp setDelegate: app];
    [NSApp run];
    [pool release];
    return 0;
}
