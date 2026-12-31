#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaToolbar.h"

static NSString *capArch(NSString *cmd, int *exitCode)
{
    NSTask *t = [[[NSTask alloc] init] autorelease];
    [t setLaunchPath: @"/bin/sh"];
    [t setArguments: [NSArray arrayWithObjects: @"-c", cmd, nil]];
    NSPipe *p = [NSPipe pipe];
    [t setStandardOutput: p];
    [t setStandardError: p];
    @try {
        [t launch];
        NSData *d = [[p fileHandleForReading] readDataToEndOfFile];
        [t waitUntilExit];
        if (exitCode) *exitCode = [t terminationStatus];
        return [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
    } @catch (NSException *e) {
        if (exitCode) *exitCode = -1;
        return @"";
    }
}

@interface PuntaArchiveController : NSObject <NSTableViewDataSource, NSTableViewDelegate>
{
    NSWindow *window;
    NSTableView *tableView;
    NSPopUpButton *formatPopup;
    PuntaStatusBarView *statusBar;
    NSMutableArray *entries;
    NSString *currentArchive;
}
- (BOOL) openArchiveAtPath: (NSString *)path;
@end

@implementation PuntaArchiveController

- (void) dealloc
{
    [entries release];
    [currentArchive release];
    [window release];
    [super dealloc];
}

- (BOOL) openArchiveAtPath: (NSString *)path
{
    if (!path || ![[NSFileManager defaultManager] isReadableFileAtPath: path]) return NO;
    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath: path isDirectory: &isDir] || isDir) return NO;
    [currentArchive autorelease];
    currentArchive = [path copy];
    [entries removeAllObjects];

    NSString *low = [path lowercaseString];
    NSString *qPath = puntaShellQuote(path);
    int rc = 0;
    NSString *out = @"";
    if ([low hasSuffix: @".zip"]) {
        out = capArch([NSString stringWithFormat: @"unzip -Z1 -- %@ 2>/dev/null", qPath], &rc);
    } else if ([low hasSuffix: @".rar"]) {
        out = capArch([NSString stringWithFormat: @"unrar lb -- %@ 2>/dev/null || 7z l -ba -- %@ 2>/dev/null || bsdtar -tf %@ 2>/dev/null", qPath, qPath, qPath], &rc);
    } else if ([low hasSuffix: @".7z"]) {
        out = capArch([NSString stringWithFormat: @"7z l -ba -- %@ 2>/dev/null || bsdtar -tf %@ 2>/dev/null", qPath, qPath], &rc);
    } else {
        out = capArch([NSString stringWithFormat: @"tar -tf %@ 2>/dev/null || bsdtar -tf %@ 2>/dev/null", qPath, qPath], &rc);
    }
    if (rc != 0) {
        [currentArchive release];
        currentArchive = nil;
        [tableView reloadData];
        return NO;
    }

    NSArray *lines = [out componentsSeparatedByString: @"\n"];
    NSUInteger i;
    for (i = 0; i < [lines count]; i++) {
        NSString *l = [[lines objectAtIndex: i] stringByTrimmingCharactersInSet:
                       [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([l length] > 0) [entries addObject: l];
    }

    [tableView reloadData];
    [window setTitle: [NSString stringWithFormat: @"%@ — %@", [path lastPathComponent], PUNTAL(@"Archive", @"Archive")]];
    [statusBar setLeftText: [path lastPathComponent] tooltip: path];
    [statusBar setRightText: [NSString stringWithFormat: PUNTAL(@"ArchiveItemsFmt", @"%lu item(s)"), (unsigned long)[entries count]]];
    [window makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];
    return YES;
}

- (void) _extractToDir: (NSString *)destDir
{
    if (!currentArchive || !destDir) return;
    /* Zip-slip / path traversal koruması: arşiv üyelerini açmadan önce doğrula */
    NSUInteger ei;
    for (ei = 0; ei < [entries count]; ei++) {
        NSString *mem = [entries objectAtIndex: ei];
        if (!puntaIsSafeArchiveMember(mem)) {
            [statusBar setLeftText: PUNTAL(@"Blocked unsafe archive path (path traversal detected)", @"Blocked unsafe archive path (path traversal detected)") tooltip: nil];
            NSRunAlertPanel(PUNTAL(@"Unsafe Archive", @"Unsafe Archive"),
                            PUNTAL(@"Archive contains an unsafe path (%@) and was blocked.", @"Archive contains an unsafe path (%@) and was blocked."),
                            PUNTAL(@"OK", @"OK"), nil, nil, mem);
            return;
        }
    }
    [[NSFileManager defaultManager] createDirectoryAtPath: destDir
                              withIntermediateDirectories: YES
                                               attributes: nil
                                                    error: NULL];
    NSString *low = [currentArchive lowercaseString];
    NSString *qArc = puntaShellQuote(currentArchive);
    NSString *qDst = puntaShellQuote(destDir);
    NSString *qDstSlash = puntaShellQuote([destDir stringByAppendingString: @"/"]);
    NSString *qOptO = puntaShellQuote([@"-o" stringByAppendingString: destDir]);
    NSString *cmd = nil;
    if ([low hasSuffix: @".zip"]) {
        cmd = [NSString stringWithFormat: @"unzip -o -- %@ -d %@ >/dev/null 2>&1", qArc, qDst];
    } else if ([low hasSuffix: @".rar"]) {
        cmd = [NSString stringWithFormat: @"(unrar x -o+ -- %@ %@ || bsdtar -xf %@ -C %@ || 7z x -y %@ -- %@) >/dev/null 2>&1",
               qArc, qDstSlash, qArc, qDst, qOptO, qArc];
    } else if ([low hasSuffix: @".7z"]) {
        cmd = [NSString stringWithFormat: @"(7z x -y %@ -- %@ || bsdtar -xf %@ -C %@) >/dev/null 2>&1",
               qOptO, qArc, qArc, qDst];
    } else {
        cmd = [NSString stringWithFormat: @"tar -xf %@ -C %@ >/dev/null 2>&1 || bsdtar -xf %@ -C %@ >/dev/null 2>&1",
               qArc, qDst, qArc, qDst];
    }

    int rc = 0;
    capArch(cmd, &rc);
    if (rc == 0) {
        NSString *msg = [NSString stringWithFormat: PUNTAL(@"ExtractedToFmt", @"Extracted to %@"), [destDir lastPathComponent]];
        [statusBar setLeftText: msg tooltip: destDir];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaShowNotification"
                          object: nil
                        userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                            PUNTAL(@"Archive Extracted", @"Archive Extracted"), @"title",
                            [destDir lastPathComponent], @"message", nil]];
    } else {
        [statusBar setLeftText: PUNTAL(@"Extraction failed (check if unrar/7z/unzip is installed)", @"Extraction failed (check if unrar/7z/unzip is installed)") tooltip: nil];
    }
}

- (void) _doOpenModal
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setAllowsMultipleSelection: NO];
    [op setCanChooseFiles: YES];
    [op setCanChooseDirectories: NO];
    NSArray *types = [NSArray arrayWithObjects: @"zip", @"tar", @"gz", @"tgz", @"bz2", @"xz", @"rar", @"7z", nil];
    if ([op runModalForDirectory: NSHomeDirectory() file: nil types: types] == NSOKButton && [[op filenames] count] > 0) {
        [self openArchiveAtPath: [[op filenames] objectAtIndex: 0]];
    }
}

- (void) onOpen: (id)sender
{
    [self performSelector: @selector(_doOpenModal) withObject: nil afterDelay: 0.01];
}

- (void) onExtractHere: (id)sender
{
    if (!currentArchive) return;
    NSString *parent = [currentArchive stringByDeletingLastPathComponent];
    NSString *base = [[currentArchive lastPathComponent] stringByDeletingPathExtension];
    if ([base hasSuffix: @".tar"]) base = [base stringByDeletingPathExtension];
    [self _extractToDir: [parent stringByAppendingPathComponent: base]];
}

- (void) _doExtractToModal
{
    if (!currentArchive) return;
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setCanChooseFiles: NO];
    [op setCanChooseDirectories: YES];
    [op setAllowsMultipleSelection: NO];
    if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
        [self _extractToDir: [[op filenames] objectAtIndex: 0]];
    }
}

- (void) onExtractTo: (id)sender
{
    [self performSelector: @selector(_doExtractToModal) withObject: nil afterDelay: 0.01];
}

- (void) _doCreateArchiveModal
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setCanChooseFiles: YES];
    [op setCanChooseDirectories: YES];
    [op setAllowsMultipleSelection: YES];
    if ([op runModal] != NSOKButton || [[op filenames] count] == 0) return;

    NSArray *picked = [op filenames];
    NSString *first = [picked objectAtIndex: 0];
    NSString *parent = [first stringByDeletingLastPathComponent];
    NSInteger fmt = [formatPopup indexOfSelectedItem];
    NSString *ext = @"zip";
    if (fmt == 1) ext = @"tar.gz";
    else if (fmt == 2) ext = @"tar.xz";
    else if (fmt == 3) ext = @"7z";

    NSSavePanel *sp = [NSSavePanel savePanel];
    NSString *defName = [NSString stringWithFormat: @"%@.%@", [first lastPathComponent], ext];
    if ([sp runModalForDirectory: parent file: defName] != NSOKButton) return;
    NSString *outPath = [sp filename];

    NSMutableArray *relNames = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [picked count]; i++) {
        [relNames addObject: puntaShellQuote([[picked objectAtIndex: i] lastPathComponent])];
    }
    NSString *joined = [relNames componentsJoinedByString: @" "];
    NSString *qParent = puntaShellQuote(parent);
    NSString *qOut = puntaShellQuote(outPath);
    NSString *cmd = nil;
    if (fmt == 0) {
        cmd = [NSString stringWithFormat: @"cd -- %@ && zip -r -- %@ %@ >/dev/null 2>&1", qParent, qOut, joined];
    } else if (fmt == 1) {
        cmd = [NSString stringWithFormat: @"cd -- %@ && tar -czf %@ -- %@ >/dev/null 2>&1", qParent, qOut, joined];
    } else if (fmt == 2) {
        cmd = [NSString stringWithFormat: @"cd -- %@ && tar -cJf %@ -- %@ >/dev/null 2>&1", qParent, qOut, joined];
    } else {
        cmd = [NSString stringWithFormat: @"cd -- %@ && 7z a -- %@ %@ >/dev/null 2>&1", qParent, qOut, joined];
    }

    int rc = 0;
    capArch(cmd, &rc);
    if (rc == 0) {
        [self openArchiveAtPath: outPath];
        [statusBar setLeftText: [NSString stringWithFormat: PUNTAL(@"CreatedArchiveFmt", @"Created %@"), [outPath lastPathComponent]] tooltip: outPath];
    } else {
        [statusBar setLeftText: PUNTAL(@"Compression failed", @"Compression failed") tooltip: nil];
    }
}

- (void) onCreateArchive: (id)sender
{
    [self performSelector: @selector(_doCreateArchiveModal) withObject: nil afterDelay: 0.01];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv { return (NSInteger)[entries count]; }

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    if (row < 0 || row >= (NSInteger)[entries count]) return @"";
    return [entries objectAtIndex: (NSUInteger)row];
}

- (void) applicationDidFinishLaunching: (NSNotification *)note
{
    entries = [[NSMutableArray alloc] init];

    window = [[NSWindow alloc] initWithContentRect: NSMakeRect(160, 120, 660, 440)
                                         styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                                           backing: NSBackingStoreBuffered
                                             defer: NO];
    [window setReleasedWhenClosed: NO];
    [window setTitle: PUNTAL(@"Archive", @"Archive")];

    NSView *cv = [window contentView];
    PuntaToolbarView *bar = puntaMakeToolbar(NSMakeRect(0, 440 - PUNTA_TOOLBAR_HEIGHT, 660, PUNTA_TOOLBAR_HEIGHT));
    [cv addSubview: bar];

    CGFloat x = 8.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"open", PUNTAL(@"Open Archive...", @"Open Archive..."), self, @selector(onOpen:))];
    x += 29.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"extract-here", PUNTAL(@"Extract Here", @"Extract Here"), self, @selector(onExtractHere:))];
    x += 29.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"extract-to", PUNTAL(@"Extract To...", @"Extract To..."), self, @selector(onExtractTo:))];
    x += 32.0;
    [bar addSubview: puntaToolbarSeparator(x)];
    x += 8.0;
    [bar addSubview: puntaToolbarPrimaryButton(NSMakeRect(x, 5, 88, 26), @"create", PUNTAL(@"Create", @"Create"), PUNTAL(@"Create Archive...", @"Create Archive..."), self, @selector(onCreateArchive:))];

    formatPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(660 - 126, 5, 118, 26) pullsDown: NO] autorelease];
    [formatPopup setAutoresizingMask: NSViewMinXMargin];
    [formatPopup addItemsWithTitles: [NSArray arrayWithObjects: @"ZIP (.zip)", @"TAR.GZ (.tar.gz)", @"TAR.XZ (.tar.xz)", @"7Z (.7z)", nil]];
    [bar addSubview: formatPopup];

    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, PUNTA_STATUSBAR_HEIGHT, 660, 440 - PUNTA_TOOLBAR_HEIGHT - PUNTA_STATUSBAR_HEIGHT)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSNoBorder];
    [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    tableView = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 640, 380)] autorelease];
    NSTableColumn *col = [[[NSTableColumn alloc] initWithIdentifier: @"name"] autorelease];
    [[col headerCell] setStringValue: PUNTAL(@"Archive Contents", @"Archive Contents")];
    [col setWidth: 620];
    [tableView addTableColumn: col];
    [tableView setDataSource: self];
    [tableView setDelegate: self];
    [sv setDocumentView: tableView];
    [cv addSubview: sv];

    statusBar = puntaMakeStatusBar(NSMakeRect(0, 0, 660, PUNTA_STATUSBAR_HEIGHT));
    [statusBar setLeftText: PUNTAL(@"Open an archive or click Create Archive... to compress files.", @"Open an archive or click Create Archive... to compress files.") tooltip: nil];
    [cv addSubview: statusBar];

    NSUInteger i;

    [window makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];

    NSArray *args = [[NSProcessInfo processInfo] arguments];
    for (i = 1; i < [args count]; i++) {
        NSString *a = [args objectAtIndex: i];
        if (![a hasPrefix: @"-"] && [[NSFileManager defaultManager] fileExistsAtPath: a]) {
            [self openArchiveAtPath: a];
            break;
        }
    }
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    return [self openArchiveAtPath: filename];
}

- (void) actionNewWindow: (id)sender
{
    if (window) {
        [NSApp activateIgnoringOtherApps: YES];
        [window makeKeyAndOrderFront: nil];
    }
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app { return NO; }
@end

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaArchive");
    NSApplication *app = [NSApplication sharedApplication];

    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"MainMenu"] autorelease];
    NSMenuItem *appItem = [[[NSMenuItem alloc] initWithTitle: @"Archive" action: NULL keyEquivalent: @""] autorelease];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Archive"] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Open Archive...", @"Open Archive...") action: @selector(onOpen:) keyEquivalent: @"o"];
    [appMenu addItemWithTitle: PUNTAL(@"Create Archive...", @"Create Archive...") action: @selector(onCreateArchive:) keyEquivalent: @"n"];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), PUNTAL(@"Archive", @"Archive")] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];
    [mainMenu addItem: appItem];
    [app setMainMenu: mainMenu];

    PuntaArchiveController *ctrl = [[PuntaArchiveController alloc] init];
    [app setDelegate: (id<NSApplicationDelegate>)ctrl];
    [app run];
    [ctrl release];
    [pool release];
    return 0;
}
