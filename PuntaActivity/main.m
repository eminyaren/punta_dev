#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaToolbar.h"
#include <stdio.h>
#include <stdlib.h>
#include <signal.h>
#include <unistd.h>

static NSColor *puntaActivityAccentColor(void)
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

@interface PuntaCleanTableView : NSTableView
@end

@implementation PuntaCleanTableView

- (void) drawGridInClipRect: (NSRect)clipRect
{
    /* Satır/sütun çizgileri çizilmez */
}

- (void) drawBackgroundInClipRect: (NSRect)clipRect
{
    [[NSColor whiteColor] setFill];
    NSRectFill(clipRect);

    CGFloat rh = [self rowHeight] + [self intercellSpacing].height;
    if (rh <= 0) rh = 18.0;
    NSInteger first = (NSInteger)floor(NSMinY(clipRect) / rh);
    NSInteger last  = (NSInteger)ceil(NSMaxY(clipRect) / rh);
    if (first < 0) first = 0;
    [[NSColor colorWithCalibratedRed: 0.95 green: 0.96 blue: 0.98 alpha: 1.0] setFill];
    NSInteger r;
    for (r = first; r <= last; r++) {
        if (r % 2 == 1) {
            NSRectFill(NSMakeRect(NSMinX(clipRect), r * rh, NSWidth(clipRect), rh));
        }
    }
}

- (void) highlightSelectionInClipRect: (NSRect)clipRect
{
    NSIndexSet *idxs = [self selectedRowIndexes];
    if (!idxs || [idxs count] == 0) return;
    [puntaActivityAccentColor() setFill];
    NSUInteger row = [idxs firstIndex];
    while (row != NSNotFound) {
        NSRect rr = [self rectOfRow: (NSInteger)row];
        if (NSIntersectsRect(rr, clipRect)) {
            NSRectFill(rr);
        }
        row = [idxs indexGreaterThanIndex: row];
    }
}

@end

static NSString *capAct(NSString *cmd)
{
    FILE *fp = popen([cmd UTF8String], "r");
    if (!fp) return @"";
    NSMutableData *d = [NSMutableData data];
    char buf[1024];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), fp)) > 0) [d appendBytes: buf length: n];
    pclose(fp);
    NSString *s = [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
    if (!s) {
        s = [[[NSString alloc] initWithData: d encoding: NSISOLatin1StringEncoding] autorelease];
    }
    return s ? s : @"";
}

@interface PuntaActivityApp : NSObject <NSTableViewDataSource, NSTableViewDelegate>
{
    NSWindow       *win;
    NSTextField    *summaryLbl;
    NSTableView    *tableView;
    NSMutableArray *procs;
    NSTimer        *timer;
    NSString       *sortCol;
    BOOL            sortAsc;
}
@end

typedef struct {
    NSString *col;
    BOOL      asc;
} PuntaActSortCtx;

static NSComparisonResult puntaActCompareRows(id a, id b, void *ctx)
{
    PuntaActSortCtx *s = (PuntaActSortCtx *)ctx;
    NSDictionary *da = (NSDictionary *)a;
    NSDictionary *db = (NSDictionary *)b;
    NSComparisonResult r = NSOrderedSame;
    if ([s->col isEqualToString: @"pid"]) {
        NSInteger va = [[da objectForKey: @"pidVal"] integerValue];
        NSInteger vb = [[db objectForKey: @"pidVal"] integerValue];
        r = (va < vb) ? NSOrderedAscending : ((va > vb) ? NSOrderedDescending : NSOrderedSame);
    } else if ([s->col isEqualToString: @"cpu"]) {
        double va = [[da objectForKey: @"cpuVal"] doubleValue];
        double vb = [[db objectForKey: @"cpuVal"] doubleValue];
        r = (va < vb) ? NSOrderedAscending : ((va > vb) ? NSOrderedDescending : NSOrderedSame);
    } else if ([s->col isEqualToString: @"mem"]) {
        double va = [[da objectForKey: @"rssVal"] doubleValue];
        double vb = [[db objectForKey: @"rssVal"] doubleValue];
        r = (va < vb) ? NSOrderedAscending : ((va > vb) ? NSOrderedDescending : NSOrderedSame);
    } else {
        NSString *sa = [da objectForKey: s->col] ?: @"";
        NSString *sb = [db objectForKey: s->col] ?: @"";
        r = [sa caseInsensitiveCompare: sb];
    }
    return s->asc ? r : (NSComparisonResult)(-r);
}

@implementation PuntaActivityApp

- (id) init
{
    self = [super init];
    if (self) {
        procs = [[NSMutableArray alloc] init];
        sortCol = [@"cpu" retain];
        sortAsc = NO;
    }
    return self;
}

- (void) dealloc
{
    [timer invalidate];
    RELEASE(sortCol);
    RELEASE(procs);
    RELEASE(win);
    [super dealloc];
}

- (NSString *) _titleForColId: (NSString *)cid
{
    if ([cid isEqualToString: @"pid"])  return @"PID";
    if ([cid isEqualToString: @"user"]) return PUNTAL(@"User", @"User");
    if ([cid isEqualToString: @"cpu"])  return PUNTAL(@"CPU %", @"CPU %");
    if ([cid isEqualToString: @"mem"])  return PUNTAL(@"Memory", @"Memory");
    return PUNTAL(@"Process", @"Process");
}

- (void) _updateSortHeaders
{
    NSArray *tcs = [tableView tableColumns];
    NSUInteger i;
    for (i = 0; i < [tcs count]; i++) {
        NSTableColumn *tc = [tcs objectAtIndex: i];
        NSString *cid = [tc identifier];
        NSString *base = [self _titleForColId: cid];
        if ([cid isEqualToString: sortCol]) {
            [[tc headerCell] setStringValue: [NSString stringWithFormat: @"%@ %@", base, (sortAsc ? @"▲" : @"▼")]];
        } else {
            [[tc headerCell] setStringValue: base];
        }
    }
    [[tableView headerView] setNeedsDisplay: YES];
}

- (void) _sortProcs
{
    PuntaActSortCtx ctx;
    ctx.col = sortCol ?: @"cpu";
    ctx.asc = sortAsc;
    [procs sortUsingFunction: puntaActCompareRows context: &ctx];
}

- (NSString *) _selectedPid
{
    NSInteger r = [tableView selectedRow];
    if (r >= 0 && r < (NSInteger)[procs count]) {
        return [[[[procs objectAtIndex: (NSUInteger)r] objectForKey: @"pid"] copy] autorelease];
    }
    return nil;
}

- (void) _restoreSelectionForPid: (NSString *)prevPid
{
    if (!prevPid) {
        [tableView deselectAll: nil];
        return;
    }
    NSUInteger i;
    for (i = 0; i < [procs count]; i++) {
        if ([[[procs objectAtIndex: i] objectForKey: @"pid"] isEqualToString: prevPid]) {
            [tableView selectRowIndexes: [NSIndexSet indexSetWithIndex: i] byExtendingSelection: NO];
            return;
        }
    }
    [tableView deselectAll: nil];
}

- (void) tableView: (NSTableView *)tv didClickTableColumn: (NSTableColumn *)tc
{
    (void)tv;
    NSString *cid = [tc identifier];
    if (!cid) return;
    NSString *prevPid = [self _selectedPid];
    if ([cid isEqualToString: sortCol]) {
        sortAsc = !sortAsc;
    } else {
        ASSIGN(sortCol, cid);
        sortAsc = ([cid isEqualToString: @"user"] || [cid isEqualToString: @"cmd"]);
    }
    [self _updateSortHeaders];
    [self _sortProcs];
    [tableView reloadData];
    [self _restoreSelectionForPid: prevPid];
}

- (void) reloadData
{
    NSString *mem = [capAct(@"free -m | awk '/Mem:/ {printf \"RAM: %s / %s MB\", $3, $2}'")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *load = [capAct(@"cut -d' ' -f1-3 /proc/loadavg 2>/dev/null")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    [summaryLbl setStringValue: [NSString stringWithFormat: @"%@    |    %@: %@", mem, PUNTAL(@"Load Avg", @"Load Avg"), load]];

    NSString *prevPid = [self _selectedPid];

    [procs removeAllObjects];
    pid_t selfPid = getpid();
    NSString *psOut = capAct(@"exec ps -eo pid=,ppid=,user=,pcpu=,rss=,stat=,comm= 2>/dev/null");
    NSArray *lines = [psOut componentsSeparatedByString: @"\n"];
    NSUInteger i;
    for (i = 0; i < [lines count]; i++) {
        NSString *ln = [[lines objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([ln length] == 0) continue;
        NSScanner *sc = [NSScanner scannerWithString: ln];
        NSString *pid = nil, *ppid = nil, *usr = nil, *cpu = nil, *rss = nil, *stat = nil, *cmd = nil;
        NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];
        if ([sc scanUpToCharactersFromSet: ws intoString: &pid] &&
            [sc scanUpToCharactersFromSet: ws intoString: &ppid] &&
            [sc scanUpToCharactersFromSet: ws intoString: &usr] &&
            [sc scanUpToCharactersFromSet: ws intoString: &cpu] &&
            [sc scanUpToCharactersFromSet: ws intoString: &rss] &&
            [sc scanUpToCharactersFromSet: ws intoString: &stat]) {
            if ([stat hasPrefix: @"Z"]) continue;
            NSUInteger loc = [sc scanLocation];
            cmd = (loc < [ln length]) ? [[ln substringFromIndex: loc] stringByTrimmingCharactersInSet: ws] : @"";
            /* Yalnızca Etkinlik Monitörü'nün kendi geçici ps alt sürecini atla */
            if ([cmd isEqualToString: @"ps"] && [ppid intValue] == (int)selfPid) continue;
            double mb = [rss doubleValue] / 1024.0;
            [procs addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                pid, @"pid",
                usr, @"user",
                cpu, @"cpu",
                [NSString stringWithFormat: @"%.1f MB", mb], @"mem",
                cmd, @"cmd",
                [NSNumber numberWithInteger: [pid integerValue]], @"pidVal",
                [NSNumber numberWithDouble: [cpu doubleValue]], @"cpuVal",
                [NSNumber numberWithDouble: [rss doubleValue]], @"rssVal", nil]];
        }
    }
    [self _sortProcs];
    [tableView reloadData];
    [self _restoreSelectionForPid: prevPid];
}

- (void) setupMenu
{
    NSString *appTitle = PUNTAL(@"Activity", @"Activity");
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: appTitle] autorelease];

    NSMenuItem *appItem = [mainMenu addItemWithTitle: appTitle action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: appTitle] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Info Panel...", @"Info Panel...") action: @selector(orderFrontStandardAboutPanel:) keyEquivalent: @""];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), PUNTAL(@"Activity", @"Activity")] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];

    NSMenuItem *fileItem = [mainMenu addItemWithTitle: PUNTAL(@"File", @"File") action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"File", @"File")] autorelease];
    [fileMenu addItemWithTitle: PUNTAL(@"Refresh Now", @"Refresh Now") action: @selector(onRefresh:) keyEquivalent: @"r"];
    [fileMenu addItemWithTitle: PUNTAL(@"Force Quit Selected", @"Force Quit Selected") action: @selector(onForceQuit:) keyEquivalent: @""];
    [fileItem setSubmenu: fileMenu];

    [NSApp setMainMenu: mainMenu];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
    [self setupMenu];

    NSRect sr = [[NSScreen mainScreen] frame];
    CGFloat w = 540.0, h = 400.0;
    win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect((sr.size.width - w) / 2.0, (sr.size.height - h) / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: PUNTAL(@"ActivityMonitorTitle", @"Activity Monitor")];
    [win setReleasedWhenClosed: NO];

    NSView *cv = [win contentView];

    PuntaToolbarView *bar = puntaMakeToolbar(NSMakeRect(0, h - PUNTA_TOOLBAR_HEIGHT, w, PUNTA_TOOLBAR_HEIGHT));
    [cv addSubview: bar];

    [bar addSubview: puntaToolbarIconButton(NSMakeRect(8, 5, 26, 26), @"refresh", PUNTAL(@"Refresh", @"Refresh"), self, @selector(onRefresh:))];
    [bar addSubview: puntaToolbarSeparator(38)];

    summaryLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(46, 9, w - 178, 18)] autorelease];
    [summaryLbl setFont: [NSFont boldSystemFontOfSize: 11.5]];
    [summaryLbl setBezeled: NO]; [summaryLbl setDrawsBackground: NO];
    [summaryLbl setBackgroundColor: [NSColor clearColor]];
    [summaryLbl setEditable: NO]; [summaryLbl setSelectable: NO];
    [summaryLbl setAutoresizingMask: NSViewWidthSizable];
    puntaConfigureStatusLabel(summaryLbl);
    [bar addSubview: summaryLbl];

    PuntaToolbarButton *fqBtn = puntaToolbarSubtleButton(NSMakeRect(w - 124, 5, 116, 26), PUNTAL(@"Force Quit", @"Force Quit"), PUNTAL(@"Force Quit", @"Force Quit"), self, @selector(onForceQuit:));
    [fqBtn setAutoresizingMask: NSViewMinXMargin];
    [bar addSubview: fqBtn];

    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, w, h - PUNTA_TOOLBAR_HEIGHT)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setHasHorizontalScroller: NO];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSNoBorder];
    [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    tableView = [[[PuntaCleanTableView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
    [tableView setDataSource: self];
    [tableView setDelegate: self];
    [tableView setDrawsGrid: NO];
    [tableView setGridStyleMask: NSTableViewGridNone];
    [tableView setRowHeight: 22.0];
    [tableView setIntercellSpacing: NSMakeSize(6, 2)];

    NSArray *cols = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"pid",  @"PID",                         [NSNumber numberWithDouble: 58.0],  nil],
        [NSArray arrayWithObjects: @"user", PUNTAL(@"User", @"User"),       [NSNumber numberWithDouble: 76.0],  nil],
        [NSArray arrayWithObjects: @"cpu",  PUNTAL(@"CPU %", @"CPU %"),     [NSNumber numberWithDouble: 66.0],  nil],
        [NSArray arrayWithObjects: @"mem",  PUNTAL(@"Memory", @"Memory"),   [NSNumber numberWithDouble: 80.0],  nil],
        [NSArray arrayWithObjects: @"cmd",  PUNTAL(@"Process", @"Process"), [NSNumber numberWithDouble: 196.0], nil],
        nil];
    NSUInteger i;
    for (i = 0; i < [cols count]; i++) {
        NSArray *c = [cols objectAtIndex: i];
        NSTableColumn *tc = [[[NSTableColumn alloc] initWithIdentifier: [c objectAtIndex: 0]] autorelease];
        [[tc headerCell] setStringValue: [c objectAtIndex: 1]];
        [tc setWidth: [[c objectAtIndex: 2] doubleValue]];
        [tableView addTableColumn: tc];
    }
    [self _updateSortHeaders];
    [sv setDocumentView: tableView];
    [cv addSubview: sv];

    [self reloadData];
    timer = [NSTimer scheduledTimerWithTimeInterval: 3.0 target: self selector: @selector(onTimer:) userInfo: nil repeats: YES];

    [win makeKeyAndOrderFront: nil];
}

- (void) onTimer: (NSTimer *)t { [self reloadData]; }
- (void) onRefresh: (id)sender { [self reloadData]; }

- (void) onForceQuit: (id)sender
{
    NSInteger r = [tableView selectedRow];
    if (r < 0 || r >= (NSInteger)[procs count]) return;
    pid_t pid = (pid_t)[[[procs objectAtIndex: (NSUInteger)r] objectForKey: @"pid"] intValue];
    if (pid <= 1 || pid == getpid()) return;
    if (kill(pid, SIGKILL) != 0) {
        NSString *cmd = [NSString stringWithFormat: @"SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A kill -9 %d >/dev/null 2>&1", (int)pid];
        system([cmd UTF8String]);
    }
    [self reloadData];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv { return (NSInteger)[procs count]; }

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)tc row: (NSInteger)r
{
    if (r < 0 || r >= (NSInteger)[procs count]) return @"";
    return [[procs objectAtIndex: (NSUInteger)r] objectForKey: [tc identifier]];
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell forTableColumn: (NSTableColumn *)tc row: (NSInteger)r
{
    if (![cell isKindOfClass: [NSTextFieldCell class]]) return;
    BOOL sel = [[tv selectedRowIndexes] containsIndex: (NSUInteger)r];
    if (sel) {
        NSColor *accRGB = [puntaActivityAccentColor() colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
        CGFloat lum = accRGB ? (0.299 * [accRGB redComponent] + 0.587 * [accRGB greenComponent] + 0.114 * [accRGB blueComponent]) : 0.4;
        [(NSTextFieldCell *)cell setTextColor: (lum < 0.55) ? [NSColor whiteColor] : [NSColor blackColor]];
    } else {
        [(NSTextFieldCell *)cell setTextColor: [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0]];
    }
}

- (void) actionNewWindow: (id)sender
{
    if (win) {
        [NSApp activateIgnoringOtherApps: YES];
        [win makeKeyAndOrderFront: nil];
    }
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app { return NO; }

@end

int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaActivity");
    [NSApplication sharedApplication];
    PuntaActivityApp *app = [[PuntaActivityApp alloc] init];
    [NSApp setDelegate: app];
    [NSApp run];
    [pool release];
    return 0;
}
