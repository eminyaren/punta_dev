#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#include <stdio.h>
#include <unistd.h>

@interface PuntaSoftwareApp : NSObject <NSApplicationDelegate, NSTableViewDataSource, NSTableViewDelegate>
{
    NSWindow            *mainWin;
    NSTextField         *headlineLabel;
    NSTextField         *subLabel;
    NSProgressIndicator *progBar;
    NSButton            *checkBtn;
    NSButton            *updateBtn;
    NSButton            *detailsBtn;
    NSScrollView        *listScroll;
    NSTableView         *updTable;
    NSScrollView        *logScroll;
    NSTextView          *logView;

    NSMutableArray      *updates;
    BOOL                 busy;
    BOOL                 showDetails;
}
@end

@implementation PuntaSoftwareApp

- (id) init
{
    self = [super init];
    if (self) {
        updates = [[NSMutableArray alloc] init];
        showDetails = NO;
    }
    return self;
}

- (void) dealloc
{
    RELEASE(updates);
    [super dealloc];
}

- (void) appendLog: (NSString *)txt
{
    if (!txt || [txt length] == 0) return;
    NSAttributedString *as = [[[NSAttributedString alloc] initWithString: txt] autorelease];
    [[logView textStorage] appendAttributedString: as];
    [logView scrollRangeToVisible: NSMakeRange([[logView string] length], 0)];
}

- (void) scanUpgradablePackages
{
    [updates removeAllObjects];
    FILE *fp = popen("apt-get -s upgrade 2>/dev/null | grep '^Inst '", "r");
    if (fp) {
        char line[1024];
        while (fgets(line, sizeof(line), fp)) {
            NSString *s = [[NSString stringWithUTF8String: line]
                           stringByTrimmingCharactersInSet: [NSCharacterSet newlineCharacterSet]];
            NSArray *parts = [s componentsSeparatedByString: @" "];
            if ([parts count] >= 2) {
                NSString *pkg = [parts objectAtIndex: 1];
                NSString *ver = @"Update";
                NSRange lb = [s rangeOfString: @"("];
                NSRange rb = [s rangeOfString: @")"];
                if (lb.location != NSNotFound && rb.location != NSNotFound && rb.location > lb.location) {
                    ver = [s substringWithRange: NSMakeRange(lb.location + 1, rb.location - lb.location - 1)];
                }
                [updates addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                    pkg, @"name",
                    ver, @"version",
                    nil]];
            }
        }
        pclose(fp);
    }
    [updTable reloadData];
}

- (void) refreshStatusUI
{
    NSUInteger cnt = [updates count];
    if (cnt == 0) {
        [headlineLabel setStringValue: PUNTAL(@"PuntaUpToDate", @"Punta OS is up to date")];
        [subLabel setStringValue: PUNTAL(@"Base system components and GNUstep runtime are current.", @"Base system components and GNUstep runtime are current.")];
        [updateBtn setEnabled: NO];
        [listScroll setHidden: YES];
    } else {
        [headlineLabel setStringValue: [NSString stringWithFormat: @"%lu System %@ Available",
            (unsigned long)cnt, (cnt == 1 ? @"Update" : @"Updates")]];
        [subLabel setStringValue: PUNTAL(@"Base Debian 13 & GNUstep infrastructure updates are ready to install.", @"Base Debian 13 & GNUstep infrastructure updates are ready to install.")];
        [updateBtn setEnabled: !busy];
        [listScroll setHidden: NO];
    }
}

- (void) runPrivilegedTask: (NSArray *)args mode: (NSString *)mode label: (NSString *)msg
{
    if (busy) return;
    busy = YES;
    [checkBtn setEnabled: NO];
    [updateBtn setEnabled: NO];
    [headlineLabel setStringValue: msg];
    [subLabel setStringValue: PUNTAL(@"Please wait...", @"Please wait...")];
    [progBar setHidden: NO];
    [progBar setIndeterminate: YES];
    [progBar startAnimation: nil];
    [self appendLog: [NSString stringWithFormat: @"\n=== %@ ===\n", msg]];

    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
        args, @"args",
        mode, @"mode",
        nil];
    [NSThread detachNewThreadSelector: @selector(workerMain:) toTarget: self withObject: info];
}

- (void) workerMain: (NSDictionary *)info
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSArray *args = [info objectForKey: @"args"];
    NSString *mode = [info objectForKey: @"mode"];

    NSTask *task = [[NSTask alloc] init];
    NSMutableDictionary *env = [NSMutableDictionary dictionaryWithDictionary: [[NSProcessInfo processInfo] environment]];
    [env setObject: @"/usr/local/bin/punta-askpass" forKey: @"SUDO_ASKPASS"];
    [env setObject: @"noninteractive" forKey: @"DEBIAN_FRONTEND"];
    [task setEnvironment: env];

    NSMutableArray *fullArgs = [NSMutableArray array];
    if (geteuid() == 0) {
        NSUInteger i;
        [task setLaunchPath: [args objectAtIndex: 0]];
        for (i = 1; i < [args count]; i++) {
            [fullArgs addObject: [args objectAtIndex: i]];
        }
    } else {
        [task setLaunchPath: @"/usr/bin/sudo"];
        [fullArgs addObject: @"-A"];
        [fullArgs addObjectsFromArray: args];
    }
    [task setArguments: fullArgs];

    NSPipe *pipe = [NSPipe pipe];
    [task setStandardOutput: pipe];
    [task setStandardError: pipe];
    NSFileHandle *fh = [pipe fileHandleForReading];

    int rc = 1;
    @try {
        [task launch];
        NSData *data;
        while ((data = [fh availableData]) && [data length] > 0) {
            NSString *chunk = [[[NSString alloc] initWithData: data encoding: NSUTF8StringEncoding] autorelease];
            if (chunk) {
                [self performSelectorOnMainThread: @selector(appendLog:) withObject: chunk waitUntilDone: NO];
            }
        }
        [task waitUntilExit];
        rc = [task terminationStatus];
    } @catch (NSException *ex) {
        [self performSelectorOnMainThread: @selector(appendLog:)
                               withObject: [NSString stringWithFormat: @"Error: %@\n", [ex reason]]
                            waitUntilDone: NO];
    }
    RELEASE(task);

    NSDictionary *res = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithInt: rc], @"rc",
        mode, @"mode",
        nil];
    [self performSelectorOnMainThread: @selector(workerDone:) withObject: res waitUntilDone: NO];
    [pool release];
}

- (void) workerDone: (NSDictionary *)res
{
    busy = NO;
    [progBar stopAnimation: nil];
    [progBar setHidden: YES];
    [checkBtn setEnabled: YES];

    int rc = [[res objectForKey: @"rc"] intValue];
    NSString *mode = [res objectForKey: @"mode"];
    [self appendLog: (rc == 0) ? @"[Completed]\n" : [NSString stringWithFormat: @"[Failed with code %d]\n", rc]];

    [self scanUpgradablePackages];
    [self refreshStatusUI];
    if (rc != 0 && [mode isEqualToString: @"check"]) {
        [subLabel setStringValue: PUNTAL(@"Could not refresh update catalog (check network or permissions).", @"Could not refresh update catalog (check network or permissions).")];
    }
}

- (void) onCheckUpdates: (id)sender
{
    [self runPrivilegedTask: [NSArray arrayWithObjects: @"/usr/bin/apt-get", @"update", nil]
                       mode: @"check"
                      label: @"Checking for Updates..."];
}

- (void) onInstallUpdates: (id)sender
{
    [self runPrivilegedTask: [NSArray arrayWithObjects: @"/usr/bin/apt-get", @"upgrade", @"-y", nil]
                       mode: @"upgrade"
                      label: @"Installing System Updates..."];
}

- (void) onToggleDetails: (id)sender
{
    showDetails = !showDetails;
    [detailsBtn setTitle: (showDetails ? @"Hide Details" : @"Details...")];
    [logScroll setHidden: !showDetails];
}

- (void) installDebAtPath: (NSString *)path
{
    if (!path || ![[NSFileManager defaultManager] fileExistsAtPath: path]) return;
    [self runPrivilegedTask: [NSArray arrayWithObjects: @"/usr/bin/apt-get", @"install", @"-y", path, nil]
                       mode: @"deb"
                      label: [NSString stringWithFormat: @"Installing %@...", [path lastPathComponent]]];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
    return (NSInteger)[updates count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    if (row < 0 || row >= (NSInteger)[updates count]) return @"";
    return [[updates objectAtIndex: (NSUInteger)row] objectForKey: [col identifier]];
}

- (void) setupMenu
{
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"Software"] autorelease];

    NSMenuItem *appItem = [mainMenu addItemWithTitle: @"Software" action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Software"] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Info Panel...", @"Info Panel...") action: @selector(orderFrontStandardInfoPanel:) keyEquivalent: @""];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), PUNTAL(@"Software", @"Software")] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];

    NSMenuItem *fileItem = [mainMenu addItemWithTitle: PUNTAL(@"File", @"File") action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"File", @"File")] autorelease];
    [[fileMenu addItemWithTitle: PUNTAL(@"Check for Updates", @"Check for Updates") action: @selector(onCheckUpdates:) keyEquivalent: @"r"] setTarget: self];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [fileMenu addItemWithTitle: PUNTAL(@"Close Window", @"Close Window") action: @selector(performClose:) keyEquivalent: @"w"];
    [fileItem setSubmenu: fileMenu];

    [NSApp setMainMenu: mainMenu];
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    [self installDebAtPath: filename];
    return YES;
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
    [self setupMenu];

    NSRect sr = [[NSScreen mainScreen] frame];
    CGFloat w = 520.0, h = 340.0;
    mainWin = [[NSWindow alloc]
        initWithContentRect: NSMakeRect((sr.size.width - w) / 2.0, (sr.size.height - h) / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [mainWin setTitle: PUNTAL(@"Software Update", @"Software Update")];
    [mainWin setReleasedWhenClosed: NO];

    NSView *cv = [mainWin contentView];

    NSImageView *iv = [[[NSImageView alloc] initWithFrame: NSMakeRect(22, h - 74, 48, 48)] autorelease];
    NSImage *appIco = [NSApp applicationIconImage];
    if (appIco) [iv setImage: appIco];
    [cv addSubview: iv];

    headlineLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(84, h - 46, w - 104, 24)] autorelease];
    [headlineLabel setBezeled: NO]; [headlineLabel setDrawsBackground: NO];
    [headlineLabel setEditable: NO]; [headlineLabel setSelectable: NO];
    [headlineLabel setFont: [NSFont boldSystemFontOfSize: 15.0]];
    [cv addSubview: headlineLabel];

    subLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(84, h - 68, w - 104, 18)] autorelease];
    [subLabel setBezeled: NO]; [subLabel setDrawsBackground: NO];
    [subLabel setEditable: NO]; [subLabel setSelectable: NO];
    [subLabel setFont: [NSFont systemFontOfSize: 11.5]];
    [subLabel setTextColor: [NSColor colorWithCalibratedWhite: 0.35 alpha: 1.0]];
    [cv addSubview: subLabel];

    progBar = [[[NSProgressIndicator alloc] initWithFrame: NSMakeRect(22, h - 94, w - 44, 14)] autorelease];
    [progBar setHidden: YES];
    [cv addSubview: progBar];

    listScroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(22, 54, w - 44, h - 156)] autorelease];
    [listScroll setHasVerticalScroller: YES];
    [listScroll setAutohidesScrollers: YES];
    [listScroll setBorderType: NSBezelBorder];

    updTable = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, w - 46, h - 158)] autorelease];
    [updTable setDataSource: self];
    [updTable setDelegate: self];
    [updTable setDrawsGrid: NO];
    [updTable setGridStyleMask: NSTableViewGridNone];
    [updTable setRowHeight: 22.0];

    NSTableColumn *cName = [[[NSTableColumn alloc] initWithIdentifier: @"name"] autorelease];
    [[cName headerCell] setStringValue: PUNTAL(@"Component", @"Component")];
    [cName setWidth: 230];
    [updTable addTableColumn: cName];

    NSTableColumn *cVer = [[[NSTableColumn alloc] initWithIdentifier: @"version"] autorelease];
    [[cVer headerCell] setStringValue: PUNTAL(@"Update", @"Update")];
    [cVer setWidth: 220];
    [updTable addTableColumn: cVer];

    [listScroll setDocumentView: updTable];
    [cv addSubview: listScroll];

    logScroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(22, 54, w - 44, h - 156)] autorelease];
    [logScroll setHasVerticalScroller: YES];
    [logScroll setAutohidesScrollers: YES];
    [logScroll setBorderType: NSBezelBorder];
    [logScroll setHidden: YES];

    logView = [[[NSTextView alloc] initWithFrame: NSMakeRect(0, 0, w - 46, h - 158)] autorelease];
    [logView setEditable: NO];
    [logView setFont: [NSFont userFixedPitchFontOfSize: 10.0]];
    [logScroll setDocumentView: logView];
    [cv addSubview: logScroll];

    detailsBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(22, 14, 92, 26)] autorelease];
    [detailsBtn setTitle: PUNTAL(@"Details...", @"Details...")];
    [detailsBtn setTarget: self]; [detailsBtn setAction: @selector(onToggleDetails:)];
    [cv addSubview: detailsBtn];

    checkBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 252, 14, 126, 26)] autorelease];
    [checkBtn setTitle: PUNTAL(@"Check Now", @"Check Now")];
    [checkBtn setTarget: self]; [checkBtn setAction: @selector(onCheckUpdates:)];
    [cv addSubview: checkBtn];

    updateBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 118, 14, 96, 26)] autorelease];
    [updateBtn setTitle: PUNTAL(@"Update Now", @"Update Now")];
    [updateBtn setKeyEquivalent: @"\r"];
    [updateBtn setTarget: self]; [updateBtn setAction: @selector(onInstallUpdates:)];
    [cv addSubview: updateBtn];

    [self scanUpgradablePackages];
    [self refreshStatusUI];
    [mainWin makeKeyAndOrderFront: nil];

    NSArray *args = [[NSProcessInfo processInfo] arguments];
    if ([args count] > 1) {
        NSString *arg = [args objectAtIndex: 1];
        if (![arg hasPrefix: @"-"]) {
            [self installDebAtPath: arg];
        }
    }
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
    puntaInstallCrashLogger(@"PuntaSoftware");
    [NSApplication sharedApplication];
    PuntaSoftwareApp *app = [[PuntaSoftwareApp alloc] init];
    [NSApp setDelegate: app];
    [NSApp run];
    [pool release];
    return 0;
}
