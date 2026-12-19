#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaToolbar.h"
#include <stdio.h>

static NSColor *puntaCalAccentColor(void)
{
    [[NSUserDefaults standardUserDefaults] synchronize];
    return puntaAccentColor(1.0);
}

static int puntaDaysInMonth(int y, int m)
{
    static const int d[12] = {31,28,31,30,31,30,31,31,30,31,30,31};
    int days = d[m - 1];
    if (m == 2 && ((y % 4 == 0 && y % 100 != 0) || (y % 400 == 0))) days = 29;
    return days;
}

static int puntaWeekdayMonFirst(int y, int m, int day)
{
    /* Sakamoto algorithm: 0=Sun..6=Sat -> convert to 0=Mon..6=Sun */
    static const int t[] = {0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4};
    int yy = y;
    if (m < 3) yy -= 1;
    int w = (yy + yy/4 - yy/100 + yy/400 + t[m-1] + day) % 7;
    return (w + 6) % 7;
}

@interface PuntaCalendarGridView : NSView
{
    int year, month, selDay;
    int todayY, todayM, todayD;
    NSDictionary *eventsByDate;
    id target;
    SEL action;
}
- (void) setYear: (int)y month: (int)m selectedDay: (int)d;
- (void) setTodayY: (int)y m: (int)m d: (int)d;
- (void) setEventsByDate: (NSDictionary *)dict;
- (void) setTarget: (id)t action: (SEL)s;
- (int) selectedDay;
@end

@implementation PuntaCalendarGridView

- (BOOL) isFlipped { return YES; }

- (void) setYear: (int)y month: (int)m selectedDay: (int)d
{
    year = y; month = m; selDay = d;
    [self setNeedsDisplay: YES];
}

- (void) setTodayY: (int)y m: (int)m d: (int)d
{
    todayY = y; todayM = m; todayD = d;
}

- (void) setEventsByDate: (NSDictionary *)dict
{
    ASSIGN(eventsByDate, dict);
    [self setNeedsDisplay: YES];
}

- (void) setTarget: (id)t action: (SEL)s { target = t; action = s; }
- (int) selectedDay { return selDay; }

- (void) dealloc { RELEASE(eventsByDate); [super dealloc]; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor whiteColor] setFill];
    NSRectFill(b);

    NSArray *wdays = [NSArray arrayWithObjects:
        PUNTAL(@"CalMon", @"Mon"), PUNTAL(@"CalTue", @"Tue"), PUNTAL(@"CalWed", @"Wed"),
        PUNTAL(@"CalThu", @"Thu"), PUNTAL(@"CalFri", @"Fri"), PUNTAL(@"CalSat", @"Sat"),
        PUNTAL(@"CalSun", @"Sun"), nil];
    CGFloat cw = b.size.width / 7.0;
    CGFloat hdrH = 24.0;
    CGFloat ch = (b.size.height - hdrH) / 6.0;

    [[NSColor colorWithCalibratedRed: 0.941 green: 0.941 blue: 0.957 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(0, 0, b.size.width, hdrH));
    [[NSColor colorWithCalibratedRed: 0.855 green: 0.855 blue: 0.886 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(0, hdrH - 1.0, b.size.width, 1.0));

    NSMutableParagraphStyle *cps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    [cps setAlignment: NSCenterTextAlignment];
    NSDictionary *hAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont boldSystemFontOfSize: 11.0], NSFontAttributeName,
        [NSColor colorWithCalibratedWhite: 0.30 alpha: 1.0], NSForegroundColorAttributeName,
        cps, NSParagraphStyleAttributeName, nil];

    int i;
    for (i = 0; i < 7; i++) {
        [[wdays objectAtIndex: (NSUInteger)i] drawInRect: NSMakeRect(i * cw, 4, cw, 16) withAttributes: hAttrs];
    }

    int startCol = puntaWeekdayMonFirst(year, month, 1);
    int totalDays = puntaDaysInMonth(year, month);
    NSColor *accent = puntaCalAccentColor();

    int d;
    for (d = 1; d <= totalDays; d++) {
        int slot = startCol + (d - 1);
        int row = slot / 7;
        int col = slot % 7;
        NSRect cell = NSMakeRect(col * cw + 2, hdrH + row * ch + 2, cw - 4, ch - 4);

        BOOL isSel = (d == selDay);
        BOOL isToday = (year == todayY && month == todayM && d == todayD);

        if (isSel) {
            [accent setFill];
            [[NSBezierPath bezierPathWithRoundedRect: cell xRadius: 5 yRadius: 5] fill];
        } else if (isToday) {
            [[NSColor colorWithCalibratedRed: 0.90 green: 0.93 blue: 0.98 alpha: 1.0] setFill];
            [[NSBezierPath bezierPathWithRoundedRect: cell xRadius: 5 yRadius: 5] fill];
            [accent setStroke];
            [[NSBezierPath bezierPathWithRoundedRect: NSInsetRect(cell, 0.5, 0.5) xRadius: 5 yRadius: 5] stroke];
        }

        NSString *key = [NSString stringWithFormat: @"%04d-%02d-%02d", year, month, d];
        NSArray *evList = [eventsByDate objectForKey: key];

        NSColor *tc = isSel ? puntaContrastTextColor(accent) : [NSColor colorWithCalibratedWhite: 0.15 alpha: 1.0];
        NSDictionary *dAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            (isToday || isSel ? [NSFont boldSystemFontOfSize: 12.5] : [NSFont systemFontOfSize: 12.5]), NSFontAttributeName,
            tc, NSForegroundColorAttributeName,
            cps, NSParagraphStyleAttributeName, nil];
        [[NSString stringWithFormat: @"%d", d] drawInRect: NSMakeRect(cell.origin.x, cell.origin.y + 8, cell.size.width, 18)
                                          withAttributes: dAttrs];

        if (evList && [evList count] > 0) {
            [(isSel ? [NSColor whiteColor] : accent) setFill];
            [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(NSMidX(cell) - 3, cell.origin.y + cell.size.height - 10, 6, 6)] fill];
        }
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSRect b = [self bounds];
    CGFloat hdrH = 24.0;
    if (pt.y < hdrH) return;
    CGFloat cw = b.size.width / 7.0;
    CGFloat ch = (b.size.height - hdrH) / 6.0;
    int col = (int)(pt.x / cw);
    int row = (int)((pt.y - hdrH) / ch);
    int slot = row * 7 + col;
    int startCol = puntaWeekdayMonFirst(year, month, 1);
    int d = slot - startCol + 1;
    int totalDays = puntaDaysInMonth(year, month);
    if (d >= 1 && d <= totalDays) {
        selDay = d;
        [self setNeedsDisplay: YES];
        if (target && action && [target respondsToSelector: action]) {
            [target performSelector: action withObject: self];
        }
    }
}

@end

@interface PuntaCalendarApp : NSObject <NSApplicationDelegate, NSTableViewDataSource, NSTableViewDelegate>
{
    NSWindow            *mainWin;
    NSTextField         *monthLabel;
    NSTextField         *dayHeader;
    PuntaCalendarGridView *gridView;
    NSTableView         *evTable;
    NSTextField         *timeField;
    NSTextField         *titleField;

    NSMutableDictionary *allEvents;
    NSMutableArray      *dayEvents;
    int                  curYear, curMonth, curDay;
}
@end

@implementation PuntaCalendarApp

- (NSString *) eventsFilePath
{
    return [puntaUserLibraryDir(@"Preferences") stringByAppendingPathComponent: @"PuntaCalendarEvents.plist"];
}

- (void) loadEvents
{
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile: [self eventsFilePath]];
    allEvents = d ? [[NSMutableDictionary alloc] initWithDictionary: d] : [[NSMutableDictionary alloc] init];
}

- (void) saveEvents
{
    [allEvents writeToFile: [self eventsFilePath] atomically: YES];
}

- (void) refreshUI
{
    NSArray *mNames = [NSArray arrayWithObjects:
        PUNTAL(@"CalMonth1", @"January"), PUNTAL(@"CalMonth2", @"February"),
        PUNTAL(@"CalMonth3", @"March"), PUNTAL(@"CalMonth4", @"April"),
        PUNTAL(@"CalMonth5", @"May"), PUNTAL(@"CalMonth6", @"June"),
        PUNTAL(@"CalMonth7", @"July"), PUNTAL(@"CalMonth8", @"August"),
        PUNTAL(@"CalMonth9", @"September"), PUNTAL(@"CalMonth10", @"October"),
        PUNTAL(@"CalMonth11", @"November"), PUNTAL(@"CalMonth12", @"December"), nil];
    NSString *mName = (curMonth >= 1 && curMonth <= 12) ? [mNames objectAtIndex: (NSUInteger)(curMonth - 1)] : @"";
    [monthLabel setStringValue: [NSString stringWithFormat: @"%@ %d", mName, curYear]];
    [dayHeader setStringValue: [NSString stringWithFormat: @"%02d %@ %d", curDay, mName, curYear]];
    [gridView setYear: curYear month: curMonth selectedDay: curDay];
    [gridView setEventsByDate: allEvents];

    NSString *key = [NSString stringWithFormat: @"%04d-%02d-%02d", curYear, curMonth, curDay];
    NSArray *arr = [allEvents objectForKey: key];
    [dayEvents removeAllObjects];
    if (arr) [dayEvents addObjectsFromArray: arr];
    [evTable reloadData];
}

- (void) onGridClick: (id)sender
{
    curDay = [gridView selectedDay];
    [self refreshUI];
}

- (void) onPrevMonth: (id)sender
{
    if (--curMonth < 1) { curMonth = 12; curYear--; }
    int maxD = puntaDaysInMonth(curYear, curMonth);
    if (curDay > maxD) curDay = maxD;
    [self refreshUI];
}

- (void) onNextMonth: (id)sender
{
    if (++curMonth > 12) { curMonth = 1; curYear++; }
    int maxD = puntaDaysInMonth(curYear, curMonth);
    if (curDay > maxD) curDay = maxD;
    [self refreshUI];
}

- (void) onToday: (id)sender
{
    NSCalendarDate *now = [NSCalendarDate calendarDate];
    curYear = (int)[now yearOfCommonEra];
    curMonth = (int)[now monthOfYear];
    curDay = (int)[now dayOfMonth];
    [self refreshUI];
}

- (void) onAddEvent: (id)sender
{
    NSString *title = [[titleField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([title length] == 0) return;
    NSString *tm = [[timeField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([tm length] == 0) tm = PUNTAL(@"All Day", @"All Day");

    NSString *key = [NSString stringWithFormat: @"%04d-%02d-%02d", curYear, curMonth, curDay];
    NSMutableArray *arr = [NSMutableArray arrayWithArray: ([allEvents objectForKey: key] ?: [NSArray array])];
    [arr addObject: [NSDictionary dictionaryWithObjectsAndKeys: tm, @"time", title, @"title", nil]];
    [allEvents setObject: arr forKey: key];
    [self saveEvents];
    [titleField setStringValue: @""];
    [self refreshUI];
}

- (void) onDeleteEvent: (id)sender
{
    NSInteger r = [evTable selectedRow];
    if (r < 0 || r >= (NSInteger)[dayEvents count]) return;
    NSString *key = [NSString stringWithFormat: @"%04d-%02d-%02d", curYear, curMonth, curDay];
    NSMutableArray *arr = [NSMutableArray arrayWithArray: ([allEvents objectForKey: key] ?: [NSArray array])];
    if (r < (NSInteger)[arr count]) {
        [arr removeObjectAtIndex: (NSUInteger)r];
        if ([arr count] == 0) [allEvents removeObjectForKey: key];
        else [allEvents setObject: arr forKey: key];
        [self saveEvents];
        [self refreshUI];
    }
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv { return (NSInteger)[dayEvents count]; }
- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    if (row < 0 || row >= (NSInteger)[dayEvents count]) return @"";
    return [[dayEvents objectAtIndex: (NSUInteger)row] objectForKey: [col identifier]];
}

- (void) setupMenu
{
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"Calendar"] autorelease];
    NSMenuItem *appItem = [mainMenu addItemWithTitle: @"Calendar" action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Calendar"] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Info Panel...", @"Info Panel...") action: @selector(orderFrontStandardInfoPanel:) keyEquivalent: @""];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), PUNTAL(@"Calendar", @"Calendar")] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];

    NSMenuItem *fileItem = [mainMenu addItemWithTitle: PUNTAL(@"File", @"File") action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"File", @"File")] autorelease];
    [[fileMenu addItemWithTitle: PUNTAL(@"Go to Today", @"Go to Today") action: @selector(onToday:) keyEquivalent: @"t"] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"Close Window", @"Close Window") action: @selector(performClose:) keyEquivalent: @"w"] setTarget: self];
    [fileItem setSubmenu: fileMenu];

    [NSApp setMainMenu: mainMenu];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
    [self setupMenu];
    [self loadEvents];
    dayEvents = [[NSMutableArray alloc] init];

    NSCalendarDate *now = [NSCalendarDate calendarDate];
    curYear = (int)[now yearOfCommonEra];
    curMonth = (int)[now monthOfYear];
    curDay = (int)[now dayOfMonth];

    NSRect sr = [[NSScreen mainScreen] frame];
    CGFloat w = 680.0, h = 440.0;
    mainWin = [[NSWindow alloc]
        initWithContentRect: NSMakeRect((sr.size.width - w) / 2.0, (sr.size.height - h) / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [mainWin setTitle: PUNTAL(@"Calendar", @"Calendar")];
    [mainWin setReleasedWhenClosed: NO];
    NSView *cv = [mainWin contentView];
    PuntaToolbarView *bar = puntaMakeToolbar(NSMakeRect(0, h - PUNTA_TOOLBAR_HEIGHT, w, PUNTA_TOOLBAR_HEIGHT));
    [cv addSubview: bar];

    CGFloat tx = 8.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(tx, 5, 26, 26), @"back", PUNTAL(@"Previous Month", @"Previous Month"), self, @selector(onPrevMonth:))];
    tx += 29.0;
    [bar addSubview: puntaToolbarSubtleButton(NSMakeRect(tx, 5, 64, 26), PUNTAL(@"Today", @"Today"), PUNTAL(@"Go to Today", @"Go to Today"), self, @selector(onToday:))];
    tx += 67.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(tx, 5, 26, 26), @"forward", PUNTAL(@"Next Month", @"Next Month"), self, @selector(onNextMonth:))];
    tx += 34.0;

    monthLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(tx, 8, 220, 20)] autorelease];
    [monthLabel setBezeled: NO]; [monthLabel setDrawsBackground: NO];
    [monthLabel setEditable: NO]; [monthLabel setSelectable: NO];
    [monthLabel setFont: [NSFont boldSystemFontOfSize: 13.5]];
    [bar addSubview: monthLabel];

    dayHeader = [[[NSTextField alloc] initWithFrame: NSMakeRect(w - 258, 9, 246, 18)] autorelease];
    [dayHeader setBezeled: NO]; [dayHeader setDrawsBackground: NO];
    [dayHeader setEditable: NO]; [dayHeader setSelectable: NO];
    [dayHeader setAlignment: NSRightTextAlignment];
    [dayHeader setTextColor: [NSColor colorWithCalibratedRed: 0.34 green: 0.34 blue: 0.40 alpha: 1.0]];
    [dayHeader setFont: [NSFont boldSystemFontOfSize: 12.0]];
    [bar addSubview: dayHeader];

    gridView = [[[PuntaCalendarGridView alloc] initWithFrame: NSMakeRect(12, 12, 382, h - PUNTA_TOOLBAR_HEIGHT - 24)] autorelease];
    [gridView setTodayY: curYear m: curMonth d: curDay];
    [gridView setTarget: self action: @selector(onGridClick:)];
    [cv addSubview: gridView];

    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(408, 84, 260, h - PUNTA_TOOLBAR_HEIGHT - 96)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSLineBorder];

    evTable = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 258, h - PUNTA_TOOLBAR_HEIGHT - 98)] autorelease];
    [evTable setDataSource: self];
    [evTable setDelegate: self];
    [evTable setDrawsGrid: NO];
    [evTable setGridStyleMask: NSTableViewGridNone];
    [evTable setRowHeight: 22.0];

    NSTableColumn *cTime = [[[NSTableColumn alloc] initWithIdentifier: @"time"] autorelease];
    [[cTime headerCell] setStringValue: PUNTAL(@"Time", @"Time")];
    [cTime setWidth: 64];
    [evTable addTableColumn: cTime];

    NSTableColumn *cTit = [[[NSTableColumn alloc] initWithIdentifier: @"title"] autorelease];
    [[cTit headerCell] setStringValue: PUNTAL(@"Event", @"Event")];
    [cTit setWidth: 184];
    [evTable addTableColumn: cTit];

    [sv setDocumentView: evTable];
    [cv addSubview: sv];

    timeField = [[[NSTextField alloc] initWithFrame: NSMakeRect(408, 48, 64, 26)] autorelease];
    [timeField setStringValue: @"09:00"];
    [cv addSubview: timeField];

    titleField = [[[NSTextField alloc] initWithFrame: NSMakeRect(478, 48, 190, 26)] autorelease];
    [titleField setTarget: self]; [titleField setAction: @selector(onAddEvent:)];
    [cv addSubview: titleField];

    PuntaToolbarButton *addBtn = puntaToolbarPrimaryButton(NSMakeRect(408, 14, 224, 26), @"add", PUNTAL(@"Add Event", @"Add Event"), PUNTAL(@"Add Event", @"Add Event"), self, @selector(onAddEvent:));
    [addBtn setKeyEquivalent: @"\r"];
    [cv addSubview: addBtn];

    PuntaToolbarButton *delBtn = puntaToolbarIconButton(NSMakeRect(638, 14, 30, 26), @"trash", PUNTAL(@"Delete", @"Delete"), self, @selector(onDeleteEvent:));
    [delBtn setBtnStyle: PuntaToolbarBtnSubtle];
    [cv addSubview: delBtn];

    [self refreshUI];
    [mainWin makeKeyAndOrderFront: nil];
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
    puntaInstallCrashLogger(@"PuntaCalendar");
    [NSApplication sharedApplication];
    PuntaCalendarApp *app = [[PuntaCalendarApp alloc] init];
    [NSApp setDelegate: app];
    [NSApp run];
    [pool release];
    return 0;
}
