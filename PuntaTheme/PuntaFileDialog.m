#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaScreen.h"
#import "../PuntaKit/PuntaLocalize.h"
#import <objc/runtime.h>

static NSColor *puntaDlgAccentColor(CGFloat alpha)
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

static NSImage *puntaDlgBitmapIcon(BOOL isDir)
{
    static NSImage *folderImg = nil;
    static NSImage *fileImg = nil;
    if (isDir && folderImg) return folderImg;
    if (!isDir && fileImg) return fileImg;

    NSString *puntaPath = isDir ? @"/Library/Icons/48x48/folder.png" : @"/Library/Icons/48x48/file.png";
    if ([[NSFileManager defaultManager] fileExistsAtPath: puntaPath]) {
        NSImage *pim = [[NSImage alloc] initWithContentsOfFile: puntaPath];
        if (pim) {
            [pim setScalesWhenResized: YES];
            [pim setSize: NSMakeSize(16.0, 16.0)];
            [pim setCacheMode: NSImageCacheNever];
            if (isDir) folderImg = pim; else fileImg = pim;
            return pim;
        }
    }

    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes: NULL
                      pixelsWide: 16
                      pixelsHigh: 16
                   bitsPerSample: 8
                 samplesPerPixel: 4
                        hasAlpha: YES
                        isPlanar: NO
                  colorSpaceName: NSCalibratedRGBColorSpace
                     bytesPerRow: 16 * 4
                    bitsPerPixel: 32] autorelease];
    unsigned char *px = [rep bitmapData];
    if (px) {
        memset(px, 0, 16 * 16 * 4);
        int x, y;
        if (isDir) {
            for (y = 2; y <= 12; y++) {
                for (x = 1; x <= 14; x++) {
                    if (y <= 3 && x > 6) continue;
                    unsigned char *p = px + (y * 16 + x) * 4;
                    BOOL border = (x == 1 || x == 14 || y == 12 || (y == 2 && x <= 6) || (y == 4 && x > 6));
                    if (border) { p[0] = 64; p[1] = 107; p[2] = 158; p[3] = 255; }
                    else if (y <= 4) { p[0] = 92; p[1] = 148; p[2] = 209; p[3] = 255; }
                    else { p[0] = 117; p[1] = 171; p[2] = 227; p[3] = 255; }
                }
            }
        } else {
            for (y = 1; y <= 14; y++) {
                for (x = 3; x <= 12; x++) {
                    if (y <= 3 && x >= 10 + (3 - y)) continue;
                    unsigned char *p = px + (y * 16 + x) * 4;
                    BOOL border = (x == 3 || x == 12 || y == 1 || y == 14);
                    if (border) { p[0] = 110; p[1] = 115; p[2] = 125; p[3] = 255; }
                    else if ((y == 5 || y == 8 || y == 11) && x >= 5 && x <= 10) {
                        p[0] = 170; p[1] = 175; p[2] = 185; p[3] = 255;
                    } else {
                        p[0] = 255; p[1] = 255; p[2] = 255; p[3] = 255;
                    }
                }
            }
        }
    }
    NSImage *im = [[NSImage alloc] initWithSize: NSMakeSize(16, 16)];
    [im addRepresentation: rep];
    [im setCacheMode: NSImageCacheNever];
    if (isDir) { folderImg = im; return folderImg; }
    fileImg = im;
    return fileImg;
}

static void puntaDrawMiniFolder(NSRect r, BOOL isDisk)
{
    CGFloat x = r.origin.x, y = r.origin.y, w = r.size.width, h = r.size.height;
    if (isDisk) {
        [[NSColor colorWithCalibratedWhite: 0.65 alpha: 1.0] setFill];
        NSRectFill(NSMakeRect(x + 2, y + 3, w - 4, h - 6));
        [[NSColor colorWithCalibratedWhite: 0.35 alpha: 1.0] setStroke];
        [NSBezierPath strokeRect: NSMakeRect(x + 2.5, y + 3.5, w - 5, h - 7)];
    } else {
        [[NSColor colorWithCalibratedRed: 0.36 green: 0.58 blue: 0.82 alpha: 1.0] setFill];
        NSRectFill(NSMakeRect(x + 1, y + 2, w * 0.42, 3));
        [[NSColor colorWithCalibratedRed: 0.46 green: 0.67 blue: 0.89 alpha: 1.0] setFill];
        NSRectFill(NSMakeRect(x + 1, y + 4, w - 2, h - 6));
        [[NSColor colorWithCalibratedRed: 0.25 green: 0.42 blue: 0.62 alpha: 1.0] setStroke];
        [NSBezierPath strokeRect: NSMakeRect(x + 1.5, y + 4.5, w - 3, h - 7)];
    }
}

/* Finder-style Places Sidebar View (no table grid lines, icons on right) */
@interface PuntaDlgSidebarView : NSView
{
    NSArray *places;
    NSString *activePath;
    id target;
    SEL action;
}
- (void) setPlaces: (NSArray *)p;
- (void) setActivePath: (NSString *)p;
- (void) setTarget: (id)t action: (SEL)a;
@end

@implementation PuntaDlgSidebarView
- (BOOL) isFlipped { return YES; }
- (void) dealloc { [places release]; [activePath release]; [super dealloc]; }
- (void) setPlaces: (NSArray *)p { [places autorelease]; places = [p copy]; [self setNeedsDisplay: YES]; }
- (void) setActivePath: (NSString *)p { [activePath autorelease]; activePath = [p copy]; [self setNeedsDisplay: YES]; }
- (void) setTarget: (id)t action: (SEL)a { target = t; action = a; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.90 green: 0.91 blue: 0.94 alpha: 1.0] setFill];
    NSRectFill(b);
    [[NSColor colorWithCalibratedWhite: 0.78 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(b.size.width - 1.0, 0, 1.0, b.size.height));

    CGFloat y = 8.0;
    NSUInteger i;
    for (i = 0; i < [places count]; i++) {
        NSDictionary *p = [places objectAtIndex: i];
        NSString *name = [p objectForKey: @"name"];
        NSString *path = [p objectForKey: @"path"];
        BOOL isDisk = [[p objectForKey: @"kind"] isEqualToString: @"disk"];
        BOOL sel = (activePath && [activePath isEqualToString: path]);
        NSRect row = NSMakeRect(6, y, b.size.width - 13, 24);
        if (sel) {
            [puntaDlgAccentColor(1.0) setFill];
            NSRectFill(row);
        }
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            sel ? [NSFont boldSystemFontOfSize: 11.5] : [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
            sel ? [NSColor whiteColor] : [NSColor colorWithCalibratedWhite: 0.14 alpha: 1.0], NSForegroundColorAttributeName,
            nil];
        NSString *dispName = puntaTruncateMiddle(name, MAX(30.0, b.size.width - 46.0), attrs);
        [dispName drawAtPoint: NSMakePoint(14, y + 4) withAttributes: attrs];
        puntaDrawMiniFolder(NSMakeRect(b.size.width - 26, y + 5, 14, 14), isDisk);
        y += 26.0;
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = (NSInteger)((pt.y - 8.0) / 26.0);
    if (idx >= 0 && idx < (NSInteger)[places count]) {
        NSString *p = [[places objectAtIndex: (NSUInteger)idx] objectForKey: @"path"];
        if (target && action) [target performSelector: action withObject: p];
    }
}
@end

@interface PuntaDlgTableView : NSTableView
{
    NSInteger lastDlgRow;
    NSTimeInterval lastDlgTime;
}
@end

@implementation PuntaDlgTableView
- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger row = [self rowAtPoint: pt];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    BOOL isDbl = (row >= 0) && (([ev clickCount] >= 2) || (row == lastDlgRow && (now - lastDlgTime) < puntaDoubleClickInterval()));
    lastDlgRow = row;
    lastDlgTime = now;

    if (row >= 0) {
        [self selectRowIndexes: [NSIndexSet indexSetWithIndex: (NSUInteger)row] byExtendingSelection: NO];
    }
    if (isDbl && [self target] && [self doubleAction]) {
        [[self target] performSelector: [self doubleAction] withObject: self];
        return;
    }
    [super mouseDown: ev];
}

- (void) highlightSelectionInClipRect: (NSRect)clipRect
{
    NSIndexSet *rows = [self selectedRowIndexes];
    NSUInteger row = [rows firstIndex];
    while (row != NSNotFound) {
        NSRect rr = [self rectOfRow: (NSInteger)row];
        if (NSIntersectsRect(rr, clipRect)) {
            [puntaDlgAccentColor(1.0) setFill];
            NSRectFill(rr);
        }
        row = [rows indexGreaterThanIndex: row];
    }
}
@end

@interface PuntaFileDialogRunner : NSObject <NSTableViewDataSource, NSTableViewDelegate>
{
@public
    BOOL isSaveMode;
    BOOL canChooseFiles;
    BOOL canChooseDirectories;
    BOOL allowsMultiple;
    NSString *title;
    NSString *requiredExt;
    NSArray *allowedTypes;
    NSString *currentDir;
    NSString *initialFile;
    NSMutableArray *resultFilenames;

    NSPanel *panel;
    NSTextField *pathField;
    NSSearchField *searchField;
    PuntaDlgSidebarView *sidebar;
    PuntaDlgTableView *filesTable;
    NSTextField *nameField;

    NSMutableArray *places;
    NSMutableArray *entries;
    NSMutableArray *history;
}
- (NSInteger) runModal;
@end

@implementation PuntaFileDialogRunner
- (id) init
{
    self = [super init];
    if (self) {
        canChooseFiles = YES;
        canChooseDirectories = NO;
        allowsMultiple = NO;
        resultFilenames = [[NSMutableArray alloc] init];
        places = [[NSMutableArray alloc] init];
        entries = [[NSMutableArray alloc] init];
        history = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void) dealloc
{
    [title release];
    [requiredExt release];
    [allowedTypes release];
    [currentDir release];
    [initialFile release];
    [resultFilenames release];
    [places release];
    [entries release];
    [history release];
    [searchField setDelegate: nil];
    [pathField setTarget: nil];
    [filesTable setDataSource: nil];
    [filesTable setDelegate: nil];
    [panel setDelegate: nil];
    [panel orderOut: nil];
    [panel autorelease];
    panel = nil;
    [super dealloc];
}

- (void) _buildPlaces
{
    [places removeAllObjects];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *home = NSHomeDirectory();
    [places addObject: [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Home", @"Home"), @"name", home, @"path", @"folder", @"kind", nil]];
    if ([fm fileExistsAtPath: @"/Applications"]) {
        [places addObject: [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Applications", @"Applications"), @"name", @"/Applications", @"path", @"folder", @"kind", nil]];
    }
    [places addObject: [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Desktop", @"Desktop"), @"name", [home stringByAppendingPathComponent: @"Desktop"], @"path", @"folder", @"kind", nil]];
    [places addObject: [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Downloads", @"Downloads"), @"name", [home stringByAppendingPathComponent: @"Downloads"], @"path", @"folder", @"kind", nil]];
    [places addObject: [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Documents", @"Documents"), @"name", [home stringByAppendingPathComponent: @"Documents"], @"path", @"folder", @"kind", nil]];
    if ([fm fileExistsAtPath: @"/Volumes"]) {
        NSArray *vols = [fm directoryContentsAtPath: @"/Volumes"];
        NSUInteger vi;
        for (vi = 0; vi < [vols count]; vi++) {
            NSString *vn = [vols objectAtIndex: vi];
            if ([vn hasPrefix: @"."]) continue;
            NSString *vp = [@"/Volumes" stringByAppendingPathComponent: vn];
            [places addObject: [NSDictionary dictionaryWithObjectsAndKeys: vn, @"name", vp, @"path", @"disk", @"kind", nil]];
        }
    }
    [places addObject: [NSDictionary dictionaryWithObjectsAndKeys: PUNTAL(@"Root Disk", @"Root Disk"), @"name", @"/", @"path", @"disk", @"kind", nil]];
    [sidebar setPlaces: places];
}

- (void) _loadDirectory: (NSString *)dir pushHistory: (BOOL)push
{
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (!dir || ![fm fileExistsAtPath: dir isDirectory: &isDir] || !isDir) {
        dir = NSHomeDirectory();
    }
    if (push && currentDir && ![currentDir isEqualToString: dir]) {
        [history addObject: currentDir];
    }
    [currentDir autorelease];
    currentDir = [dir copy];
    [pathField setStringValue: currentDir];
    [sidebar setActivePath: currentDir];

    [entries removeAllObjects];
    NSArray *raw = [fm contentsOfDirectoryAtPath: currentDir error: NULL];
    NSArray *sorted = [raw sortedArrayUsingSelector: @selector(localizedCaseInsensitiveCompare:)];
    NSString *q = searchField ? [[searchField stringValue] stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";

    NSMutableArray *dirs = [NSMutableArray array];
    NSMutableArray *files = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [sorted count]; i++) {
        NSString *fn = [sorted objectAtIndex: i];
        if ([fn hasPrefix: @"."]) continue;
        if (getuid() != 0 && [currentDir isEqualToString: @"/"]) {
            static NSSet *hiddenRoot = nil;
            if (!hiddenRoot) {
                hiddenRoot = [[NSSet alloc] initWithObjects:
                    @"bin", @"boot", @"dev", @"etc", @"home", @"lib", @"lib32", @"lib64", @"libx32",
                    @"lost+found", @"media", @"mnt", @"opt", @"proc", @"root", @"run", @"sbin",
                    @"srv", @"sys", @"tmp", @"usr", @"var", @"vmlinuz", @"vmlinuz.old",
                    @"initrd.img", @"initrd.img.old", @"swapfile", nil];
            }
            if ([hiddenRoot containsObject: fn]) continue;
        }
        if ([q length] > 0 && [fn rangeOfString: q options: NSCaseInsensitiveSearch].location == NSNotFound) continue;

        NSString *full = [currentDir stringByAppendingPathComponent: fn];
        BOOL subIsDir = NO;
        [fm fileExistsAtPath: full isDirectory: &subIsDir];

        if (subIsDir) {
            [dirs addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                fn, @"name", full, @"path", [NSNumber numberWithBool: YES], @"isDir", @"--", @"sizeStr", @"Folder", @"kindStr", nil]];
        } else if (canChooseFiles || isSaveMode) {
            if (allowedTypes && [allowedTypes count] > 0) {
                NSString *ext = [[fn pathExtension] lowercaseString];
                BOOL match = NO;
                NSUInteger t;
                for (t = 0; t < [allowedTypes count]; t++) {
                    if ([[[allowedTypes objectAtIndex: t] lowercaseString] isEqualToString: ext]) { match = YES; break; }
                }
                if (!match) continue;
            }
            NSDictionary *attrs = [fm attributesOfItemAtPath: full error: NULL];
            unsigned long long bytes = [[attrs objectForKey: NSFileSize] unsignedLongLongValue];
            NSString *sz = (bytes < 1024) ? [NSString stringWithFormat: @"%llu B", bytes]
                : (bytes < 1048576 ? [NSString stringWithFormat: @"%.1f KB", bytes / 1024.0]
                                   : [NSString stringWithFormat: @"%.1f MB", bytes / 1048576.0]);
            NSString *kd = [[fn pathExtension] length] > 0 ? [[fn pathExtension] uppercaseString] : @"File";
            [files addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                fn, @"name", full, @"path", [NSNumber numberWithBool: NO], @"isDir", sz, @"sizeStr", kd, @"kindStr", nil]];
        }
    }
    [entries addObjectsFromArray: dirs];
    [entries addObjectsFromArray: files];
    [filesTable reloadData];
    [filesTable deselectAll: nil];
}

- (void) onBack: (id)sender
{
    if ([history count] > 0) {
        NSString *prev = [[[history lastObject] retain] autorelease];
        [history removeLastObject];
        [self _loadDirectory: prev pushHistory: NO];
    }
}

- (void) onUp: (id)sender
{
    if (currentDir && ![currentDir isEqualToString: @"/"]) {
        [self _loadDirectory: [currentDir stringByDeletingLastPathComponent] pushHistory: YES];
    }
}

- (void) onPathEnter: (id)sender { [self _loadDirectory: [pathField stringValue] pushHistory: YES]; }
- (void) onSearchBtn: (id)sender { [self _loadDirectory: currentDir pushHistory: NO]; }
- (void) controlTextDidChange: (NSNotification *)note
{
    if ([note object] == searchField) [self _loadDirectory: currentDir pushHistory: NO];
}
- (void) onPlaceSelected: (NSString *)p { [self _loadDirectory: p pushHistory: YES]; }

- (void) puntaNavigateToDroppedFolder: (NSString *)path
{
    if (!path || [path length] == 0) return;
    BOOL isDir = NO;
    if ([[NSFileManager defaultManager] fileExistsAtPath: path isDirectory: &isDir]) {
        NSString *dir = isDir ? path : [path stringByDeletingLastPathComponent];
        [self _loadDirectory: dir pushHistory: YES];
    }
}

- (void) onFileDoubleClick: (id)sender
{
    NSInteger row = [filesTable selectedRow];
    if (row < 0) row = [filesTable clickedRow];
    if (row < 0 || row >= (NSInteger)[entries count]) return;
    NSDictionary *d = [entries objectAtIndex: (NSUInteger)row];
    if ([[d objectForKey: @"isDir"] boolValue]) {
        [self _loadDirectory: [d objectForKey: @"path"] pushHistory: YES];
    } else {
        [self onOK: nil];
    }
}

- (void) onNewFolder: (id)sender
{
    if (!currentDir || [currentDir length] == 0) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *baseName = PUNTAL(@"Untitled Folder", @"Untitled Folder");
    NSString *defName = baseName;
    int idx = 2;
    while ([fm fileExistsAtPath: [currentDir stringByAppendingPathComponent: defName]]) {
        defName = [NSString stringWithFormat: @"%@ %d", baseName, idx++];
    }

    NSTextField *tf = [[[NSTextField alloc] initWithFrame: NSMakeRect(0, 0, 260, 24)] autorelease];
    [tf setStringValue: defName];
    if (!puntaRunModalAccessoryDialog(PUNTAL(@"New Folder", @"New Folder"),
                                    PUNTAL(@"Enter a name for the new folder:", @"Enter a name for the new folder:"),
                                    PUNTAL(@"Create", @"Create"),
                                    PUNTAL(@"Cancel", @"Cancel"),
                                    tf)) {
        return;
    }

    NSString *nm = [[tf stringValue] stringByTrimmingCharactersInSet:
                    [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([nm length] == 0 || [nm isEqualToString: @"."] || [nm isEqualToString: @".."] ||
        [nm rangeOfString: @"/"].location != NSNotFound) {
        NSRunAlertPanel(PUNTAL(@"Invalid Name", @"Invalid Name"),
                        PUNTAL(@"\"%@\" is not a valid file or folder name.", @"\"%@\" is not a valid file or folder name."),
                        PUNTAL(@"OK", @"OK"), nil, nil, nm ? nm : @"");
        return;
    }

    NSString *newPath = [currentDir stringByAppendingPathComponent: nm];
    if ([fm fileExistsAtPath: newPath]) {
        NSRunAlertPanel(PUNTAL(@"Name Already Exists", @"Name Already Exists"),
                        PUNTAL(@"An item named \"%@\" already exists in this folder.", @"An item named \"%@\" already exists in this folder."),
                        PUNTAL(@"OK", @"OK"), nil, nil, nm);
        return;
    }

    NSError *err = nil;
    if (![fm createDirectoryAtPath: newPath withIntermediateDirectories: NO attributes: nil error: &err]) {
        NSRunAlertPanel(PUNTAL(@"Could Not Create Folder", @"Could Not Create Folder"),
                        PUNTAL(@"Could not create \"%@\". Check folder permissions.", @"Could not create \"%@\". Check folder permissions."),
                        PUNTAL(@"OK", @"OK"), nil, nil, nm);
        return;
    }
    [self _loadDirectory: newPath pushHistory: YES];
}

- (void) onCancel: (id)sender
{
    [resultFilenames removeAllObjects];
    [NSApp stopModalWithCode: NSCancelButton];
}

- (void) onOK: (id)sender
{
    [resultFilenames removeAllObjects];
    if (isSaveMode) {
        NSString *nm = [[nameField stringValue] stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([nm length] == 0) return;
        if ([nm isEqualToString: @"."] || [nm isEqualToString: @".."] ||
            [nm rangeOfString: @"/"].location != NSNotFound) {
            NSRunAlertPanel(PUNTAL(@"Invalid Name", @"Invalid Name"),
                            PUNTAL(@"\"%@\" is not a valid file or folder name.", @"\"%@\" is not a valid file or folder name."),
                            PUNTAL(@"OK", @"OK"), nil, nil, nm);
            return;
        }
        if (requiredExt && [requiredExt length] > 0 &&
            ![[[nm pathExtension] lowercaseString] isEqualToString: [requiredExt lowercaseString]]) {
            nm = [nm stringByAppendingPathExtension: requiredExt];
        }
        NSString *fullPath = [currentDir stringByAppendingPathComponent: nm];
        BOOL targetIsDir = NO;
        if ([[NSFileManager defaultManager] fileExistsAtPath: fullPath isDirectory: &targetIsDir]) {
            if (targetIsDir) {
                NSRunAlertPanel(PUNTAL(@"Name Already Exists", @"Name Already Exists"),
                                PUNTAL(@"A folder named \"%@\" already exists in this location.", @"A folder named \"%@\" already exists in this location."),
                                PUNTAL(@"OK", @"OK"), nil, nil, nm);
                return;
            }
            NSInteger rep = NSRunAlertPanel(PUNTAL(@"Replace Existing File", @"Replace Existing File"),
                                            PUNTAL(@"\"%@\" already exists in \"%@\". Do you want to replace it?", @"\"%@\" already exists in \"%@\". Do you want to replace it?"),
                                            PUNTAL(@"Replace", @"Replace"),
                                            PUNTAL(@"Cancel", @"Cancel"),
                                            nil, nm, [currentDir lastPathComponent]);
            if (rep != NSAlertDefaultReturn) return;
        }
        [resultFilenames addObject: fullPath];
        [NSApp stopModalWithCode: NSOKButton];
        return;
    }

    NSIndexSet *rows = [filesTable selectedRowIndexes];
    NSUInteger row = [rows firstIndex];
    while (row != NSNotFound) {
        if (row < [entries count]) {
            NSDictionary *d = [entries objectAtIndex: row];
            BOOL isDir = [[d objectForKey: @"isDir"] boolValue];
            if ((isDir && canChooseDirectories) || (!isDir && canChooseFiles)) {
                [resultFilenames addObject: [d objectForKey: @"path"]];
            } else if (isDir && [rows count] == 1 && !canChooseDirectories) {
                [self _loadDirectory: [d objectForKey: @"path"] pushHistory: YES];
                return;
            }
        }
        row = [rows indexGreaterThanIndex: row];
    }

    if ([resultFilenames count] == 0 && canChooseDirectories && currentDir) {
        [resultFilenames addObject: currentDir];
    }
    if ([resultFilenames count] > 0) {
        [NSApp stopModalWithCode: NSOKButton];
    }
}

- (BOOL) windowShouldClose: (id)sender
{
    [self onCancel: nil];
    return YES;
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
    return (NSInteger)[entries count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    if (row < 0 || row >= (NSInteger)[entries count]) return @"";
    NSDictionary *d = [entries objectAtIndex: (NSUInteger)row];
    NSString *cid = [col identifier];
    if ([cid isEqualToString: @"icon"]) {
        return puntaDlgBitmapIcon([[d objectForKey: @"isDir"] boolValue]);
    }
    if ([cid isEqualToString: @"size"]) return [d objectForKey: @"sizeStr"];
    if ([cid isEqualToString: @"kind"]) return [d objectForKey: @"kindStr"];
    return [d objectForKey: @"name"];
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell forTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    if ([cell isKindOfClass: [NSTextFieldCell class]]) {
        BOOL sel = [tv isRowSelected: row];
        [(NSTextFieldCell *)cell setDrawsBackground: NO];
        [(NSTextFieldCell *)cell setTextColor: (sel ? [NSColor whiteColor] : [NSColor colorWithCalibratedWhite: 0.10 alpha: 1.0])];
    }
}

- (void) tableViewSelectionDidChange: (NSNotification *)note
{
    if ([note object] == filesTable) {
        NSInteger row = [filesTable selectedRow];
        if (row >= 0 && row < (NSInteger)[entries count]) {
            NSDictionary *d = [entries objectAtIndex: (NSUInteger)row];
            if (![[d objectForKey: @"isDir"] boolValue] || canChooseDirectories) {
                [nameField setStringValue: [d objectForKey: @"name"]];
            }
        }
    }
}

- (NSDragOperation) draggingEntered: (id<NSDraggingInfo>)sender
{
    NSPasteboard *pb = [sender draggingPasteboard];
    if ([[pb types] containsObject: NSFilenamesPboardType]) {
        return NSDragOperationCopy;
    }
    return NSDragOperationNone;
}

- (BOOL) performDragOperation: (id<NSDraggingInfo>)sender
{
    NSPasteboard *pb = [sender draggingPasteboard];
    NSArray *files = [pb propertyListForType: NSFilenamesPboardType];
    if (files && [files count] > 0) {
        NSString *p = [files objectAtIndex: 0];
        BOOL isDir = NO;
        if ([[NSFileManager defaultManager] fileExistsAtPath: p isDirectory: &isDir]) {
            NSString *targetDir = isDir ? p : [p stringByDeletingLastPathComponent];
            [self _loadDirectory: targetDir pushHistory: YES];
            if (!isDir && isSaveMode && nameField) {
                [nameField setStringValue: [p lastPathComponent]];
            }
            return YES;
        }
    }
    return NO;
}

- (NSInteger) runModal
{
    [[self retain] autorelease];
    NSInteger code = NSCancelButton;
    @try {
        NSRect sr = puntaLiveScreenFrame();
        CGFloat pw = 680.0, ph = 440.0;
        panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(floor(NSMidX(sr) - pw * 0.5), floor(NSMidY(sr) - ph * 0.5), pw, ph)
                                           styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                                             backing: NSBackingStoreBuffered
                                               defer: NO];
        [panel setReleasedWhenClosed: NO];
        [panel setTitle: title ? PUNTAL(title, title) : (isSaveMode ? PUNTAL(@"Save", @"Save") : PUNTAL(@"Open", @"Open"))];
        [panel setBackgroundColor: [NSColor colorWithCalibratedRed: 0.92 green: 0.92 blue: 0.94 alpha: 1.0]];
        [panel setDelegate: (id<NSWindowDelegate>)self];
        [panel registerForDraggedTypes: [NSArray arrayWithObject: NSFilenamesPboardType]];

        NSView *cv = [panel contentView];

        /* Finder-style top toolbar */
        NSView *tb = [[[NSView alloc] initWithFrame: NSMakeRect(0, 404, 680, 36)] autorelease];
        [tb setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
        [cv addSubview: tb];

        NSButton *backBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(8, 6, 26, 24)] autorelease];
        [backBtn setBordered: NO]; [backBtn setTitle: @"<"];
        [backBtn setFont: [NSFont boldSystemFontOfSize: 13.0]];
        [backBtn setTarget: self]; [backBtn setAction: @selector(onBack:)];
        [tb addSubview: backBtn];

        NSButton *upBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(36, 6, 26, 24)] autorelease];
        [upBtn setBordered: NO]; [upBtn setTitle: @"^"];
        [upBtn setFont: [NSFont boldSystemFontOfSize: 13.0]];
        [upBtn setTarget: self]; [upBtn setAction: @selector(onUp:)];
        [tb addSubview: upBtn];

        pathField = [[[NSTextField alloc] initWithFrame: NSMakeRect(68, 6, 444, 24)] autorelease];
        [pathField setTarget: self]; [pathField setAction: @selector(onPathEnter:)];
        [pathField setAutoresizingMask: NSViewWidthSizable];
        [tb addSubview: pathField];

        searchField = [[[NSSearchField alloc] initWithFrame: NSMakeRect(520, 6, 126, 24)] autorelease];
        [searchField setDelegate: (id<NSTextFieldDelegate>)self];
        [[searchField cell] setPlaceholderString: PUNTAL(@"Search...", @"Search...")];
        [searchField setAutoresizingMask: NSViewMinXMargin];
        [tb addSubview: searchField];

        NSButton *sBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(648, 6, 24, 24)] autorelease];
        [sBtn setBordered: NO]; [sBtn setTitle: @"Q"];
        [sBtn setFont: [NSFont boldSystemFontOfSize: 12.0]];
        [sBtn setTarget: self]; [sBtn setAction: @selector(onSearchBtn:)];
        [sBtn setAutoresizingMask: NSViewMinXMargin];
        [tb addSubview: sBtn];

        NSBox *sep = [[[NSBox alloc] initWithFrame: NSMakeRect(0, 0, 680, 1)] autorelease];
        [sep setBoxType: NSBoxSeparator];
        [sep setAutoresizingMask: NSViewWidthSizable];
        [tb addSubview: sep];

        /* Left Sidebar (Finder style) */
        sidebar = [[[PuntaDlgSidebarView alloc] initWithFrame: NSMakeRect(0, 44, 146, 360)] autorelease];
        [sidebar setTarget: self action: @selector(onPlaceSelected:)];
        [sidebar setAutoresizingMask: NSViewHeightSizable];
        [cv addSubview: sidebar];
        [self _buildPlaces];

        /* Right Content (Gridless PuntaDlgTableView with bitmap icons + Details) */
        NSScrollView *fsv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(146, 44, 534, 360)] autorelease];
        [fsv setHasVerticalScroller: YES];
        [fsv setAutohidesScrollers: YES];
        [fsv setBorderType: NSNoBorder];
        [fsv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

        filesTable = [[[PuntaDlgTableView alloc] initWithFrame: NSMakeRect(0, 0, 520, 360)] autorelease];
        [filesTable setGridStyleMask: NSTableViewGridNone];
        NSTableColumn *fIconCol = [[[NSTableColumn alloc] initWithIdentifier: @"icon"] autorelease];
        [fIconCol setWidth: 22];
        [[fIconCol headerCell] setStringValue: @""];
        [fIconCol setDataCell: [[[NSImageCell alloc] init] autorelease]];
        [filesTable addTableColumn: fIconCol];

        NSTableColumn *fNameCol = [[[NSTableColumn alloc] initWithIdentifier: @"name"] autorelease];
        [fNameCol setWidth: 330];
        [[fNameCol headerCell] setStringValue: PUNTAL(@"Name", @"Name")];
        [filesTable addTableColumn: fNameCol];

        NSTableColumn *fSizeCol = [[[NSTableColumn alloc] initWithIdentifier: @"size"] autorelease];
        [fSizeCol setWidth: 80];
        [[fSizeCol headerCell] setStringValue: PUNTAL(@"Size", @"Size")];
        [filesTable addTableColumn: fSizeCol];

        NSTableColumn *fKindCol = [[[NSTableColumn alloc] initWithIdentifier: @"kind"] autorelease];
        [fKindCol setWidth: 74];
        [[fKindCol headerCell] setStringValue: PUNTAL(@"Kind", @"Kind")];
        [filesTable addTableColumn: fKindCol];

        [filesTable setDataSource: self];
        [filesTable setDelegate: self];
        [filesTable setAllowsMultipleSelection: allowsMultiple];
        [filesTable setTarget: self];
        [filesTable setDoubleAction: @selector(onFileDoubleClick:)];
        [filesTable setRowHeight: 22.0];
        [fsv setDocumentView: filesTable];
        [cv addSubview: fsv];

        /* Bottom bar */
        NSBox *botSep = [[[NSBox alloc] initWithFrame: NSMakeRect(0, 43, 680, 1)] autorelease];
        [botSep setBoxType: NSBoxSeparator];
        [botSep setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
        [cv addSubview: botSep];

        NSTextField *nl = [[[NSTextField alloc] initWithFrame: NSMakeRect(12, 12, 46, 18)] autorelease];
        [nl setStringValue: PUNTAL(@"Name:", @"Name:")];
        [nl setBezeled: NO]; [nl setDrawsBackground: NO]; [nl setEditable: NO];
        [nl setAutoresizingMask: NSViewMaxYMargin];
        [cv addSubview: nl];

        BOOL showNewFolder = (isSaveMode || canChooseDirectories);
        CGFloat nameW = showNewFolder ? 314.0 : 426.0;
        nameField = [[[NSTextField alloc] initWithFrame: NSMakeRect(60, 10, nameW, 24)] autorelease];
        if (initialFile) [nameField setStringValue: initialFile];
        [nameField setEditable: isSaveMode];
        [nameField setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
        [cv addSubview: nameField];

        if (showNewFolder) {
            NSButton *nfBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(382, 9, 106, 26)] autorelease];
            [nfBtn setTitle: PUNTAL(@"New Folder", @"New Folder")];
            [nfBtn setTarget: self]; [nfBtn setAction: @selector(onNewFolder:)];
            [nfBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
            [cv addSubview: nfBtn];
        }

        NSButton *cancelBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(496, 9, 82, 26)] autorelease];
        [cancelBtn setTitle: PUNTAL(@"Cancel", @"Cancel")];
        [cancelBtn setKeyEquivalent: @"\033"];
        [cancelBtn setTarget: self]; [cancelBtn setAction: @selector(onCancel:)];
        [cancelBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
        [cv addSubview: cancelBtn];

        NSButton *okBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(586, 9, 82, 26)] autorelease];
        [okBtn setTitle: isSaveMode ? PUNTAL(@"Save", @"Save") : PUNTAL(@"Open", @"Open")];
        [okBtn setKeyEquivalent: @"\r"];
        [okBtn setTarget: self]; [okBtn setAction: @selector(onOK:)];
        [okBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
        [cv addSubview: okBtn];

        [self _loadDirectory: (currentDir ? currentDir : NSHomeDirectory()) pushHistory: NO];

        [panel center];
        [panel makeKeyAndOrderFront: nil];
        code = [NSApp runModalForWindow: panel];
        [panel orderOut: nil];
        [panel setDelegate: nil];
    } @catch (NSException *ex) {
        NSLog(@"PuntaFileDialog exception: %@", ex);
    }
    return code;
}
@end

/* Drop-in replacements for +[NSSavePanel savePanel] and +[NSOpenPanel openPanel] */
@interface PuntaPanelProxy : NSObject
{
@public
    PuntaFileDialogRunner *runner;
}
@end

@implementation PuntaPanelProxy
- (id) initAsSave: (BOOL)save
{
    self = [super init];
    if (self) {
        runner = [[PuntaFileDialogRunner alloc] init];
        runner->isSaveMode = save;
    }
    return self;
}
- (void) dealloc { [runner release]; [super dealloc]; }

- (void) setCanChooseFiles: (BOOL)f { runner->canChooseFiles = f; }
- (BOOL) canChooseFiles { return runner->canChooseFiles; }
- (void) setCanChooseDirectories: (BOOL)d { runner->canChooseDirectories = d; }
- (BOOL) canChooseDirectories { return runner->canChooseDirectories; }
- (void) setAllowsMultipleSelection: (BOOL)m { runner->allowsMultiple = m; }
- (BOOL) allowsMultipleSelection { return runner->allowsMultiple; }
- (void) setTitle: (NSString *)t { [runner->title autorelease]; runner->title = [t copy]; }
- (void) setPrompt: (NSString *)p {}
- (void) setMessage: (NSString *)m {}
- (void) setRequiredFileType: (NSString *)t { [runner->requiredExt autorelease]; runner->requiredExt = [t copy]; }
- (void) setAllowedFileTypes: (NSArray *)types { [runner->allowedTypes autorelease]; runner->allowedTypes = [types copy]; }
- (void) setDirectory: (NSString *)d { [runner->currentDir autorelease]; runner->currentDir = [d copy]; }
- (void) setDirectoryURL: (NSURL *)u { if (u) [self setDirectory: [u path]]; }
- (void) setNameFieldStringValue: (NSString *)n { [runner->initialFile autorelease]; runner->initialFile = [n copy]; }

- (NSInteger) runModal { return [runner runModal]; }

- (NSInteger) runModalForTypes: (NSArray *)types
{
    [runner->allowedTypes autorelease];
    runner->allowedTypes = [types copy];
    return [runner runModal];
}

- (NSInteger) runModalForDirectory: (NSString *)dir file: (NSString *)file
{
    if (dir) { [runner->currentDir autorelease]; runner->currentDir = [dir copy]; }
    if (file) { [runner->initialFile autorelease]; runner->initialFile = [file copy]; }
    return [runner runModal];
}

- (NSInteger) runModalForDirectory: (NSString *)dir file: (NSString *)file types: (NSArray *)types
{
    if (dir) { [runner->currentDir autorelease]; runner->currentDir = [dir copy]; }
    if (file) { [runner->initialFile autorelease]; runner->initialFile = [file copy]; }
    [runner->allowedTypes autorelease];
    runner->allowedTypes = [types copy];
    return [runner runModal];
}

- (NSArray *) filenames { return runner->resultFilenames; }
- (NSString *) filename { return [runner->resultFilenames count] > 0 ? [runner->resultFilenames objectAtIndex: 0] : nil; }
- (NSString *) directory { return runner->currentDir; }
- (NSURL *) URL { NSString *f = [self filename]; return f ? [NSURL fileURLWithPath: f] : nil; }
- (NSArray *) URLs
{
    NSMutableArray *arr = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [runner->resultFilenames count]; i++) {
        [arr addObject: [NSURL fileURLWithPath: [runner->resultFilenames objectAtIndex: i]]];
    }
    return arr;
}

- (NSMethodSignature *) methodSignatureForSelector: (SEL)sel
{
    NSMethodSignature *sig = [super methodSignatureForSelector: sel];
    if (!sig) sig = [NSOpenPanel instanceMethodSignatureForSelector: sel];
    if (!sig) sig = [NSSavePanel instanceMethodSignatureForSelector: sel];
    return sig;
}

- (void) forwardInvocation: (NSInvocation *)inv
{
    /* No-op fallback for any unimplemented NSSavePanel/NSOpenPanel setter */
}
@end

@interface NSSavePanel (PuntaCustomDialogs)
+ (id) punta_savePanel;
@end

@implementation NSSavePanel (PuntaCustomDialogs)
+ (id) punta_savePanel
{
    return [[[PuntaPanelProxy alloc] initAsSave: YES] autorelease];
}
@end

@interface NSOpenPanel (PuntaCustomDialogs)
+ (id) punta_openPanel;
@end

@implementation NSOpenPanel (PuntaCustomDialogs)
+ (id) punta_openPanel
{
    return [[[PuntaPanelProxy alloc] initAsSave: NO] autorelease];
}
@end

void PuntaInstallFileDialogs(void)
{
    static BOOL installed = NO;
    if (installed) return;
    installed = YES;
    Method origOpen = class_getClassMethod([NSOpenPanel class], @selector(openPanel));
    Method newOpen  = class_getClassMethod([NSOpenPanel class], @selector(punta_openPanel));
    if (origOpen && newOpen) method_exchangeImplementations(origOpen, newOpen);

    Method origSave = class_getClassMethod([NSSavePanel class], @selector(savePanel));
    Method newSave  = class_getClassMethod([NSSavePanel class], @selector(punta_savePanel));
    if (origSave && newSave) method_exchangeImplementations(origSave, newSave);
}
