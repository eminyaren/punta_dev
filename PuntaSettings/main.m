#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import <PreferencePanes/NSPreferencePane.h>

@interface PuntaPaneEntry : NSObject
{
@public
    NSString *path;
    NSString *label;
    NSString *category;
    NSBundle *bundle;
    NSPreferencePane *instance;
    NSImage *icon;
}
@end

@implementation PuntaPaneEntry
- (void) dealloc
{
    [path release];
    [label release];
    [category release];
    [bundle release];
    [instance release];
    [icon release];
    [super dealloc];
}
@end

static NSInteger comparePaneEntries(id a, id b, void *ctx)
{
    PuntaPaneEntry *pa = (PuntaPaneEntry *)a;
    PuntaPaneEntry *pb = (PuntaPaneEntry *)b;
    return [pa->label localizedCaseInsensitiveCompare: pb->label];
}

@interface PuntaFlippedView : NSView
@end

@implementation PuntaFlippedView
- (BOOL) isFlipped { return YES; }
@end

@interface PuntaSetFlatButton : NSButton
{
    BOOL _pressed;
}
@end

@implementation PuntaSetFlatButton
- (void) drawRect: (NSRect)dirty
{
    NSRect b = NSInsetRect([self bounds], 0.5, 0.5);
    CGFloat rad = 5.0;
    NSBezierPath *p = [NSBezierPath bezierPath];
    CGFloat minX = NSMinX(b), midX = NSMidX(b), maxX = NSMaxX(b);
    CGFloat minY = NSMinY(b), midY = NSMidY(b), maxY = NSMaxY(b);
    [p moveToPoint: NSMakePoint(minX, midY)];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(minX, maxY) toPoint: NSMakePoint(midX, maxY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(maxX, maxY) toPoint: NSMakePoint(maxX, midY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(maxX, minY) toPoint: NSMakePoint(midX, minY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(minX, minY) toPoint: NSMakePoint(minX, midY) radius: rad];
    [p closePath];

    BOOL en = [self isEnabled];
    if (_pressed && en) {
        [[NSColor colorWithCalibratedWhite: 0.82 alpha: 1.0] setFill];
    } else {
        [[NSColor colorWithCalibratedWhite: (en ? 0.96 : 0.91) alpha: 1.0] setFill];
    }
    [p fill];

    [[NSColor colorWithCalibratedWhite: (en ? 0.48 : 0.78) alpha: 1.0] setStroke];
    [p setLineWidth: 1.0];
    [p stroke];

    NSString *t = [self title];
    if (t && [t length] > 0) {
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [self font] ? [self font] : [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
            en ? [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0] : [NSColor grayColor], NSForegroundColorAttributeName,
            nil];
        NSSize ts = [t sizeWithAttributes: attrs];
        [t drawAtPoint: NSMakePoint(floor((b.size.width - ts.width) * 0.5),
                                    floor((b.size.height - ts.height) * 0.5))
        withAttributes: attrs];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    if (![self isEnabled]) return;
    _pressed = YES;
    [self setNeedsDisplay: YES];
    NSEvent *next = nil;
    while ((next = [[self window] nextEventMatchingMask: NSLeftMouseUpMask | NSLeftMouseDraggedMask])) {
        if ([next type] == NSLeftMouseUp) break;
    }
    _pressed = NO;
    [self setNeedsDisplay: YES];
    NSPoint pt = [self convertPoint: [next locationInWindow] fromView: nil];
    if (NSPointInRect(pt, [self bounds])) {
        [self sendAction: [self action] to: [self target]];
    }
}
@end

@interface PuntaSettingsController : NSObject
{
    NSWindow *window;
    NSView *toolbarBar;
    NSButton *showAllBtn;
    NSTextField *titleLabel;
    NSSearchField *searchField;
    NSView *contentHost;
    NSScrollView *gridScroll;
    PuntaFlippedView *gridDoc;

    NSMutableArray *allPanes;
    NSArray *categoryOrder;
    PuntaPaneEntry *activeEntry;
    CGFloat overviewHeight;
}
- (void) showAll: (id)sender;
@end

static NSImage *uncachedImageFromPath(NSString *p)
{
    if (!p || ![[NSFileManager defaultManager] fileExistsAtPath: p]) return nil;
    NSImage *im = [[[NSImage alloc] initWithContentsOfFile: p] autorelease];
    if (!im) return nil;
    [im setCacheMode: NSImageCacheNever];
    return im;
}

static NSString *categoryForPaneLabel(NSString *label, NSString *bundleName)
{
    NSString *l = [label lowercaseString];
    NSString *b = [bundleName lowercaseString];

    if ([l rangeOfString: @"wallpaper"].location != NSNotFound ||
        [l rangeOfString: @"bar & dock"].location != NSNotFound ||
        [b rangeOfString: @"desktopui"].location != NSNotFound ||
        [l rangeOfString: @"theme"].location != NSNotFound ||
        [l rangeOfString: @"font"].location != NSNotFound ||
        [l rangeOfString: @"color"].location != NSNotFound) {
        return @"Appearance & Desktop";
    }
    if ([l rangeOfString: @"display"].location != NSNotFound ||
        [l rangeOfString: @"keyboard"].location != NSNotFound ||
        [l rangeOfString: @"mouse"].location != NSNotFound ||
        [l rangeOfString: @"sound"].location != NSNotFound ||
        [l rangeOfString: @"power"].location != NSNotFound ||
        [l rangeOfString: @"modifier"].location != NSNotFound) {
        return @"Hardware";
    }
    if ([l rangeOfString: @"network"].location != NSNotFound ||
        [l rangeOfString: @"internet"].location != NSNotFound) {
        return @"Internet & Network";
    }
    return @"System & Users";
}

@implementation PuntaSettingsController

- (void) dealloc
{
    [[NSDistributedNotificationCenter defaultCenter] removeObserver: self];
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    [allPanes release];
    [categoryOrder release];
    [window release];
    [super dealloc];
}

- (void) _discoverPanes
{
    [allPanes removeAllObjects];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableSet *seenNames = [NSMutableSet set];

    NSArray *dirs = [NSArray arrayWithObjects:
        @"/Library/PreferencePanes",
        [NSHomeDirectory() stringByAppendingPathComponent: @"Library/PreferencePanes"],
        [NSHomeDirectory() stringByAppendingPathComponent: @"Library/Bundles"],
        @"/usr/local/lib/GNUstep/PreferencePanes",
        @"/usr/local/lib/GNUstep/Bundles",
        @"/usr/lib/GNUstep/PreferencePanes",
        @"/usr/lib/GNUstep/Bundles",
        @"/usr/lib/x86_64-linux-gnu/GNUstep/PreferencePanes",
        @"/usr/lib/x86_64-linux-gnu/GNUstep/Bundles",
        @"/usr/share/GNUstep/PreferencePanes",
        @"/usr/share/GNUstep/Bundles",
        nil];

    NSUInteger d;
    for (d = 0; d < [dirs count]; d++) {
        NSString *dir = [dirs objectAtIndex: d];
        NSArray *items = [fm contentsOfDirectoryAtPath: dir error: NULL];
        if (!items) continue;
        NSUInteger i;
        for (i = 0; i < [items count]; i++) {
            NSString *item = [items objectAtIndex: i];
            if (![[item pathExtension] isEqualToString: @"prefPane"]) continue;
            if ([item isEqualToString: @"Internet.prefPane"] ||
                [item isEqualToString: @"Time.prefPane"] ||
                [item isEqualToString: @"TimeZone.prefPane"]) continue;
            if ([seenNames containsObject: item]) continue;
            [seenNames addObject: item];

            NSString *fullPath = [dir stringByAppendingPathComponent: item];
            NSBundle *bundle = [NSBundle bundleWithPath: fullPath];
            if (!bundle) continue;

            NSDictionary *info = [bundle infoDictionary];
            NSString *label = [info objectForKey: @"NSPrefPaneIconLabel"];
            if (!label || [label length] == 0) {
                label = [info objectForKey: @"CFBundleName"];
            }
            if (!label || [label length] == 0) {
                label = [item stringByDeletingPathExtension];
            }
            if (![item hasPrefix: @"Punta"] &&
                ([label isEqualToString: @"Internet"] ||
                 [label isEqualToString: @"Date & Time"] ||
                 [label isEqualToString: @"Fonts"])) {
                continue;
            }

            NSString *iconName = [info objectForKey: @"NSPrefPaneIconFile"];
            if (!iconName || [iconName length] == 0) iconName = [info objectForKey: @"NSIcon"];
            NSImage *icon = nil;
            NSString *resDir = [bundle resourcePath];
            if (iconName && [iconName length] > 0) {
                icon = uncachedImageFromPath([resDir stringByAppendingPathComponent: iconName]);
                if (!icon) {
                    NSString *p = [bundle pathForImageResource: iconName];
                    if (p) icon = uncachedImageFromPath(p);
                }
            }
            if (!icon) {
                icon = uncachedImageFromPath([resDir stringByAppendingPathComponent: @"icon.tiff"]);
            }
            if (!icon) {
                icon = uncachedImageFromPath([resDir stringByAppendingPathComponent: @"icon.png"]);
            }
            if (!icon) {
                icon = [NSImage imageNamed: @"NSApplicationIcon"];
                [icon setCacheMode: NSImageCacheNever];
            }
            if (icon) {
                [icon setSize: NSMakeSize(42, 42)];
            }

            PuntaPaneEntry *entry = [[[PuntaPaneEntry alloc] init] autorelease];
            entry->path = [fullPath retain];
            entry->label = [label retain];
            entry->category = [categoryForPaneLabel(label, [item stringByDeletingPathExtension]) retain];
            entry->bundle = [bundle retain];
            entry->icon = [icon retain];
            [allPanes addObject: entry];
        }
    }

    [allPanes sortUsingFunction: comparePaneEntries context: NULL];
}

static const CGFloat kSettingsFixedWidth = 620.0;
static const CGFloat kSettingsToolbarH   = 46.0;

- (void) _resizeWindowToContentWidth: (CGFloat)targetW height: (CGFloat)targetH
{
    if (!window) return;
    CGFloat winH = targetH + kSettingsToolbarH;
    NSRect wf = [window frame];
    NSRect newWf = [window frameRectForContentRect: NSMakeRect(0, 0, targetW, winH)];
    newWf.origin.x = wf.origin.x;
    newWf.origin.y = wf.origin.y + (wf.size.height - newWf.size.height);

    NSScreen *scr = [window screen] ? [window screen] : [NSScreen mainScreen];
    if (scr) {
        NSRect vf = [scr visibleFrame];
        if (newWf.origin.y < vf.origin.y + 8.0) {
            newWf.origin.y = vf.origin.y + 8.0;
        }
        if (NSMaxY(newWf) > NSMaxY(vf)) {
            newWf.origin.y = NSMaxY(vf) - newWf.size.height;
        }
    }

    [window setMinSize: newWf.size];
    [window setMaxSize: newWf.size];
    [window setFrame: newWf display: YES];

    [toolbarBar setFrame: NSMakeRect(0, targetH, targetW, kSettingsToolbarH)];
    [contentHost setFrame: NSMakeRect(0, 0, targetW, targetH)];
}

- (CGFloat) _rebuildGridWithFilter: (NSString *)query
{
    NSArray *subs = [[gridDoc subviews] copy];
    NSUInteger i;
    for (i = 0; i < [subs count]; i++) {
        [[subs objectAtIndex: i] removeFromSuperview];
    }
    [subs release];

    NSString *q = query ? [query stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    BOOL filtering = ([q length] > 0);

    CGFloat docW = kSettingsFixedWidth;
    CGFloat y = 12.0;
    CGFloat colW = 116.0;
    CGFloat rowH = 84.0;
    NSInteger cols = 5;
    CGFloat leftPad = floor((docW - cols * colW) * 0.5);

    NSUInteger c;
    for (c = 0; c < [categoryOrder count]; c++) {
        NSString *cat = [categoryOrder objectAtIndex: c];
        NSMutableArray *indices = [NSMutableArray array];
        for (i = 0; i < [allPanes count]; i++) {
            PuntaPaneEntry *e = [allPanes objectAtIndex: i];
            if (![e->category isEqualToString: cat]) continue;
            if (filtering && [e->label rangeOfString: q options: NSCaseInsensitiveSearch].location == NSNotFound) {
                continue;
            }
            [indices addObject: [NSNumber numberWithUnsignedInteger: i]];
        }
        if ([indices count] == 0) continue;

        /* Category header */
        NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(leftPad, y, docW - leftPad * 2.0, 20)] autorelease];
        [hdr setStringValue: PUNTAL(cat, cat)];
        [hdr setFont: [NSFont boldSystemFontOfSize: 12.5]];
        [hdr setTextColor: [NSColor colorWithCalibratedWhite: 0.18 alpha: 1.0]];
        [hdr setBezeled: NO];
        [hdr setDrawsBackground: NO];
        [hdr setEditable: NO];
        [gridDoc addSubview: hdr];
        y += 22.0;

        NSBox *sep = [[[NSBox alloc] initWithFrame: NSMakeRect(leftPad, y, docW - leftPad * 2.0, 1)] autorelease];
        [sep setBoxType: NSBoxSeparator];
        [gridDoc addSubview: sep];
        y += 8.0;

        NSInteger idx;
        for (idx = 0; idx < (NSInteger)[indices count]; idx++) {
            NSUInteger globalIdx = [[indices objectAtIndex: idx] unsignedIntegerValue];
            PuntaPaneEntry *e = [allPanes objectAtIndex: globalIdx];
            NSInteger col = idx % cols;
            NSInteger row = idx / cols;
            CGFloat bx = leftPad + col * colW;
            CGFloat by = y + row * rowH;

            NSButton *btn = [[[NSButton alloc] initWithFrame: NSMakeRect(bx, by, colW - 6.0, rowH - 6.0)] autorelease];
            [btn setBordered: NO];
            [btn setButtonType: NSMomentaryChangeButton];
            [btn setImagePosition: NSImageAbove];
            [btn setImage: e->icon];
            [btn setTitle: PUNTAL(e->label, e->label)];
            [btn setFont: [NSFont systemFontOfSize: 11.0]];
            [btn setTag: (NSInteger)globalIdx];
            [btn setTarget: self];
            [btn setAction: @selector(onSelectPaneButton:)];
            [gridDoc addSubview: btn];
        }

        NSInteger rows = ((NSInteger)[indices count] + cols - 1) / cols;
        y += rows * rowH + 10.0;
    }

    CGFloat naturalH = y + 8.0;
    if (!filtering) {
        overviewHeight = (naturalH > 360.0) ? naturalH : 360.0;
    }
    CGFloat visH = [gridScroll frame].size.height;
    BOOL needVScroll = (naturalH > visH + 2.0);
    [gridScroll setHasVerticalScroller: needVScroll];
    [gridScroll setHasHorizontalScroller: NO];
    [gridScroll tile];
    CGFloat finalW = [gridScroll contentSize].width;
    CGFloat docH = needVScroll ? naturalH : [gridScroll contentSize].height;
    [gridDoc setFrame: NSMakeRect(0, 0, finalW, docH)];
    [gridDoc setNeedsDisplay: YES];
    return naturalH;
}

- (void) _openEntry: (PuntaPaneEntry *)entry
{
    if (!entry) return;
    if (activeEntry && activeEntry->instance) {
        [activeEntry->instance willUnselect];
        [activeEntry->instance didUnselect];
    }
    if (!entry->instance) {
        NSError *loadErr = nil;
        if (![entry->bundle isLoaded]) {
            [entry->bundle loadAndReturnError: &loadErr];
        }
        Class cls = [entry->bundle principalClass];
        if (!cls) {
            NSString *pCls = [[entry->bundle infoDictionary] objectForKey: @"NSPrincipalClass"];
            if (pCls) cls = NSClassFromString(pCls);
        }
        if (cls) {
            entry->instance = [[cls alloc] initWithBundle: entry->bundle];
        } else {
            NSLog(@"PuntaSettings: failed to load principalClass for %@ (%@)", entry->path, loadErr);
            NSRunAlertPanel(PUNTAL(@"Settings Error", @"Settings Error"),
                            PUNTAL(@"Could not load pane %@: %@", @"Could not load pane %@: %@"),
                            PUNTAL(@"OK", @"OK"), nil, nil,
                            entry->label,
                            loadErr ? [loadErr localizedDescription] : @"principalClass is nil");
            return;
        }
    }
    if (!entry->instance) return;

    NSView *pv = nil;
    @try {
        pv = [entry->instance loadMainView];
    } @catch (NSException *ex) {
        NSRunAlertPanel(PUNTAL(@"Settings Error", @"Settings Error"),
                        PUNTAL(@"The pane \"%@\" encountered an error while loading: %@", @"The pane \"%@\" encountered an error while loading: %@"),
                        PUNTAL(@"OK", @"OK"), nil, nil, entry->label, [ex reason]);
        return;
    }
    if (!pv) {
        NSLog(@"PuntaSettings: loadMainView returned nil for %@", entry->path);
        return;
    }
    puntaLocalizeViewTree(pv);

    activeEntry = entry;
    [showAllBtn setEnabled: YES];
    [searchField setHidden: YES];
    [titleLabel setStringValue: PUNTAL(entry->label, entry->label)];
    [window setTitle: [NSString stringWithFormat: @"%@ — %@", PUNTAL(@"System Settings", @"System Settings"), PUNTAL(entry->label, entry->label)]];

    [gridScroll setHidden: YES];
    NSArray *subs = [[contentHost subviews] copy];
    NSUInteger i;
    for (i = 0; i < [subs count]; i++) {
        NSView *sv = [subs objectAtIndex: i];
        if (sv != gridScroll) [sv removeFromSuperview];
    }
    [subs release];

    NSSize pSize = [pv frame].size;
    CGFloat targetW = (pSize.width > kSettingsFixedWidth) ? pSize.width : kSettingsFixedWidth;
    CGFloat targetH = (pSize.height > 200.0) ? (pSize.height + 12.0) : 212.0;

    [self _resizeWindowToContentWidth: targetW height: targetH];

    CGFloat px = floor((targetW - pSize.width) * 0.5);
    CGFloat py = floor((targetH - pSize.height) * 0.5);
    [pv setAutoresizingMask: NSViewNotSizable];
    [pv setFrameOrigin: NSMakePoint(px > 0 ? px : 0, py > 0 ? py : 0)];

    @try {
        [entry->instance willSelect];
        [contentHost addSubview: pv];
        [entry->instance didSelect];
    } @catch (NSException *ex) {
        NSLog(@"PuntaSettings: exception in willSelect/didSelect for %@: %@", entry->label, ex);
    }
}

- (void) onSelectPaneButton: (id)sender
{
    NSInteger idx = [sender tag];
    if (idx >= 0 && idx < (NSInteger)[allPanes count]) {
        [self _openEntry: [allPanes objectAtIndex: (NSUInteger)idx]];
    }
}

- (void) showAll: (id)sender
{
    if (activeEntry && activeEntry->instance) {
        [activeEntry->instance willUnselect];
        [activeEntry->instance didUnselect];
        activeEntry = nil;
    }
    NSArray *subs = [[contentHost subviews] copy];
    NSUInteger i;
    for (i = 0; i < [subs count]; i++) {
        NSView *sv = [subs objectAtIndex: i];
        if (sv != gridScroll) [sv removeFromSuperview];
    }
    [subs release];

    [showAllBtn setEnabled: NO];
    [searchField setHidden: NO];
    [titleLabel setStringValue: PUNTAL(@"System Settings", @"System Settings")];
    [window setTitle: PUNTAL(@"System Settings", @"System Settings")];

    CGFloat targetW = kSettingsFixedWidth;
    CGFloat targetH = (overviewHeight > 360.0) ? overviewHeight : 516.0;
    [self _resizeWindowToContentWidth: targetW height: targetH];
    [gridScroll setFrame: NSMakeRect(0, 0, targetW, targetH)];
    [gridScroll setHidden: NO];
    [self _rebuildGridWithFilter: [searchField stringValue]];
}

- (void) controlTextDidChange: (NSNotification *)note
{
    if ([note object] == searchField) {
        [self _rebuildGridWithFilter: [searchField stringValue]];
    }
}

- (void) _onScreenResized: (NSNotification *)note
{
    NSUInteger i;
    for (i = 0; i < [allPanes count]; i++) {
        PuntaPaneEntry *e = [allPanes objectAtIndex: i];
        if (e->icon) [e->icon recache];
    }
    if (![gridScroll isHidden]) {
        [self _rebuildGridWithFilter: [searchField stringValue]];
    }
    [window display];
}

- (void) _onOpenNamedPane: (NSNotification *)note
{
    NSString *target = [note object];
    if (!target || [target length] == 0) return;
    NSUInteger i;
    for (i = 0; i < [allPanes count]; i++) {
        PuntaPaneEntry *e = [allPanes objectAtIndex: i];
        if ([e->label rangeOfString: target options: NSCaseInsensitiveSearch].location != NSNotFound ||
            [[e->path lastPathComponent] rangeOfString: target options: NSCaseInsensitiveSearch].location != NSNotFound) {
            [self _openEntry: e];
            [window makeKeyAndOrderFront: nil];
            [NSApp activateIgnoringOtherApps: YES];
            return;
        }
    }
}

- (void) applicationDidFinishLaunching: (NSNotification *)note
{
    allPanes = [[NSMutableArray alloc] init];
    categoryOrder = [[NSArray arrayWithObjects:
        @"Appearance & Desktop",
        @"Hardware",
        @"Internet & Network",
        @"System & Users",
        nil] retain];

    [self _discoverPanes];

    NSRect wf = NSMakeRect(140, 120, kSettingsFixedWidth, 562.0);
    window = [[NSWindow alloc] initWithContentRect: wf
                                         styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask
                                           backing: NSBackingStoreBuffered
                                             defer: NO];
    [window setTitle: PUNTAL(@"System Settings", @"System Settings")];
    [window setReleasedWhenClosed: NO];

    NSView *cv = [window contentView];

    /* Top Platinum toolbar */
    toolbarBar = [[[NSView alloc] initWithFrame: NSMakeRect(0, 516.0, kSettingsFixedWidth, kSettingsToolbarH)] autorelease];
    [toolbarBar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: toolbarBar];

    showAllBtn = [[PuntaSetFlatButton alloc] initWithFrame: NSMakeRect(12, 10, 116, 26)];
    [showAllBtn setTitle: PUNTAL(@"< Show All", @"< Show All")];
    [showAllBtn setTarget: self];
    [showAllBtn setAction: @selector(showAll:)];
    [showAllBtn setEnabled: NO];
    [toolbarBar addSubview: showAllBtn];

    titleLabel = [[NSTextField alloc] initWithFrame: NSMakeRect(136, 12, 260, 20)];
    [titleLabel setStringValue: PUNTAL(@"System Settings", @"System Settings")];
    [titleLabel setFont: [NSFont boldSystemFontOfSize: 13.5]];
    [titleLabel setBezeled: NO];
    [titleLabel setDrawsBackground: NO];
    [[titleLabel cell] setDrawsBackground: NO];
    [titleLabel setBackgroundColor: [NSColor clearColor]];
    [titleLabel setEditable: NO];
    [titleLabel setSelectable: NO];
    [toolbarBar addSubview: titleLabel];

    searchField = [[NSSearchField alloc] initWithFrame: NSMakeRect(428, 10, 180, 24)];
    [searchField setAutoresizingMask: NSViewMinXMargin];
    [searchField setDelegate: (id<NSTextFieldDelegate>)self];
    [[searchField cell] setPlaceholderString: PUNTAL(@"Search settings...", @"Search settings...")];
    [toolbarBar addSubview: searchField];

    NSBox *topSep = [[[NSBox alloc] initWithFrame: NSMakeRect(0, 0, kSettingsFixedWidth, 1)] autorelease];
    [topSep setBoxType: NSBoxSeparator];
    [topSep setAutoresizingMask: NSViewWidthSizable];
    [toolbarBar addSubview: topSep];

    contentHost = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, kSettingsFixedWidth, 516.0)] autorelease];
    [contentHost setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [cv addSubview: contentHost];

    gridScroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, kSettingsFixedWidth, 516.0)] autorelease];
    [gridScroll setHasVerticalScroller: NO];
    [gridScroll setHasHorizontalScroller: NO];
    [gridScroll setAutohidesScrollers: YES];
    [gridScroll setBorderType: NSNoBorder];
    [gridScroll setDrawsBackground: YES];
    [gridScroll setBackgroundColor: [NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0]];
    [gridScroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    gridDoc = [[[PuntaFlippedView alloc] initWithFrame: NSMakeRect(0, 0, kSettingsFixedWidth, 516.0)] autorelease];
    [gridDoc setAutoresizingMask: NSViewWidthSizable];
    [gridScroll setDocumentView: gridDoc];
    [contentHost addSubview: gridScroll];

    CGFloat initH = [self _rebuildGridWithFilter: @""];
    if (initH > 360.0) {
        [self _resizeWindowToContentWidth: kSettingsFixedWidth height: initH];
        [gridScroll setFrame: NSMakeRect(0, 0, kSettingsFixedWidth, initH)];
        [self _rebuildGridWithFilter: @""];
    }

    [[NSDistributedNotificationCenter defaultCenter] addObserver: self
                                                        selector: @selector(_onScreenResized:)
                                                            name: @"PuntaScreenResized"
                                                          object: nil];
    [[NSDistributedNotificationCenter defaultCenter] addObserver: self
                                                        selector: @selector(_onOpenNamedPane:)
                                                            name: @"PuntaOpenSettingsPane"
                                                          object: nil];
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(_onScreenResized:)
                                                 name: NSApplicationDidChangeScreenParametersNotification
                                               object: nil];

    [window makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];

    NSArray *args = [[NSProcessInfo processInfo] arguments];
    if ([args count] > 1) {
        NSString *paneArg = [args objectAtIndex: 1];
        if (paneArg && [paneArg length] > 0 && ![paneArg hasPrefix: @"-"]) {
            [self _onOpenNamedPane: [NSNotification notificationWithName: @"PuntaOpenSettingsPane" object: paneArg]];
        }
    }
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    if (filename && [filename length] > 0) {
        [self _onOpenNamedPane: [NSNotification notificationWithName: @"PuntaOpenSettingsPane"
                                                              object: [filename lastPathComponent]]];
    }
    return YES;
}

- (void) actionNewWindow: (id)sender
{
    if (window) {
        [NSApp activateIgnoringOtherApps: YES];
        [window makeKeyAndOrderFront: nil];
    }
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app
{
    return YES;
}
@end

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaSettings");
    NSApplication *app = [NSApplication sharedApplication];

    NSString *appTitle = PUNTAL(@"Settings", @"Settings");
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"MainMenu"] autorelease];
    NSMenuItem *appItem = [[[NSMenuItem alloc] initWithTitle: appTitle action: NULL keyEquivalent: @""] autorelease];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: appTitle] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Show All", @"Show All") action: @selector(showAll:) keyEquivalent: @"a"];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: PUNTAL(@"Quit System Settings", @"Quit System Settings") action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];
    [mainMenu addItem: appItem];
    [app setMainMenu: mainMenu];

    PuntaSettingsController *ctrl = [[PuntaSettingsController alloc] init];
    [app setDelegate: (id<NSApplicationDelegate>)ctrl];
    [app run];
    [ctrl release];
    [pool release];
    return 0;
}
