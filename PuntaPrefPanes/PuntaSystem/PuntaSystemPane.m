#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../../PuntaKit/PuntaSecurity.h"
#import "../../PuntaKit/PuntaLocalize.h"
#import "../PuntaPrefIcon.h"
#include <stdio.h>
#include <sys/statvfs.h>
#include <sys/utsname.h>

static NSString *capSys(NSString *cmd)
{
    FILE *fp = popen([cmd UTF8String], "r");
    if (!fp) return @"";
    NSMutableData *d = [NSMutableData data];
    char buf[512];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), fp)) > 0) [d appendBytes: buf length: n];
    pclose(fp);
    return [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
}

@interface PuntaSystemPane : NSPreferencePane <NSTableViewDataSource, NSTableViewDelegate>
{
    NSButton *cbWeb;
    NSButton *cbTerm;
    NSButton *cbPrefs;

    NSTableView *diskTable;
    NSMutableArray *diskEntries;
    NSTextField *diskStatusLabel;
    NSButton *mountBtn;
    NSButton *unmountBtn;
    NSButton *formatBtn;
}
@end

@implementation PuntaSystemPane

- (void) dealloc
{
    [diskEntries release];
    [super dealloc];
}

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.18, 0.56, 0.62); }

static NSString *puntaParseLsblkField(NSString *line, NSString *key)
{
    NSString *pat = [NSString stringWithFormat: @"%@=\"", key];
    NSRange r = [line rangeOfString: pat];
    if (r.location == NSNotFound) return @"";
    NSUInteger start = NSMaxRange(r);
    NSRange endR = [line rangeOfString: @"\"" options: 0 range: NSMakeRange(start, [line length] - start)];
    if (endR.location == NSNotFound) return @"";
    return [line substringWithRange: NSMakeRange(start, endR.location - start)];
}

- (void) _reloadDisks
{
    [diskEntries removeAllObjects];
    NSString *out = capSys(@"lsblk -P -n -o NAME,SIZE,FSTYPE,MOUNTPOINT,TYPE 2>/dev/null");
    NSArray *lines = [out componentsSeparatedByString: @"\n"];
    NSUInteger i;
    for (i = 0; i < [lines count]; i++) {
        NSString *ln = [lines objectAtIndex: i];
        if ([ln length] < 5) continue;
        NSString *name = puntaParseLsblkField(ln, @"NAME");
        NSString *size = puntaParseLsblkField(ln, @"SIZE");
        NSString *fs   = puntaParseLsblkField(ln, @"FSTYPE");
        NSString *mnt  = puntaParseLsblkField(ln, @"MOUNTPOINT");
        NSString *typ  = puntaParseLsblkField(ln, @"TYPE");
        if ([name hasPrefix: @"loop"] || [name hasPrefix: @"zram"]) continue;
        if (![typ isEqualToString: @"part"] && ![typ isEqualToString: @"disk"]) continue;
        if ([typ isEqualToString: @"disk"] && [fs length] == 0 && [mnt length] == 0) continue;

        [diskEntries addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            [@"/dev/" stringByAppendingString: name], @"dev",
            size, @"size",
            ([fs length] > 0 ? fs : @"-"), @"fs",
            ([mnt length] > 0 ? mnt : @"(Unmounted)"), @"mount",
            [NSNumber numberWithBool: ([mnt length] > 0)], @"mounted",
            nil]];
    }
    [diskTable reloadData];
    [self _updateDiskButtons];
}

- (void) _updateDiskButtons
{
    NSInteger row = [diskTable selectedRow];
    if (row < 0 || row >= (NSInteger)[diskEntries count]) {
        [mountBtn setEnabled: NO];
        [unmountBtn setEnabled: NO];
        [formatBtn setEnabled: NO];
        return;
    }
    NSDictionary *d = [diskEntries objectAtIndex: (NSUInteger)row];
    BOOL mounted = [[d objectForKey: @"mounted"] boolValue];
    NSString *mnt = [d objectForKey: @"mount"];
    BOOL isRoot = ([mnt isEqualToString: @"/"] || [mnt isEqualToString: @"/boot"] || [mnt isEqualToString: @"/boot/efi"]);
    [mountBtn setEnabled: !mounted];
    [unmountBtn setEnabled: (mounted && !isRoot)];
    [formatBtn setEnabled: !isRoot];
}

- (NSView *) loadMainView
{
    if (_mainView) return _mainView;
    diskEntries = [[NSMutableArray alloc] init];

    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 540, 360)] autorelease];
    NSTabView *tabs = [[[NSTabView alloc] initWithFrame: NSMakeRect(12, 10, 516, 340)] autorelease];
    [v addSubview: tabs];

    /* TAB 1: Overview & Startup */
    NSTabViewItem *t1 = [[[NSTabViewItem alloc] initWithIdentifier: @"overview"] autorelease];
    [t1 setLabel: PUNTAL(@"Overview & Startup", @"Overview & Startup")];
    NSView *v1 = [t1 view];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 268, 460, 22)] autorelease];
    [hdr setStringValue: PUNTAL(@"Punta OS System Overview", @"Punta OS System Overview")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v1 addSubview: hdr];

    struct utsname uts;
    uname(&uts);
    NSString *cpu = [capSys(@"grep -m1 'model name' /proc/cpuinfo 2>/dev/null | cut -d: -f2")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *ram = [capSys(@"free -m | awk '/Mem:/ {printf \"%s MB / %s MB\", $3, $2}'")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];

    struct statvfs st;
    NSString *diskStr = @"N/A";
    if (statvfs("/", &st) == 0) {
        double tot = (double)st.f_blocks * st.f_frsize / (1024.0 * 1024.0 * 1024.0);
        double avail = (double)st.f_bavail * st.f_frsize / (1024.0 * 1024.0);
        diskStr = [NSString stringWithFormat: @"%.2f GB total (%.1f MB free)", tot, avail];
    }

    NSTextField *info = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 174, 468, 86)] autorelease];
    [info setStringValue: [NSString stringWithFormat:
        @"OS: Punta OS (Debian 13 Trixie)\nKernel: %s\nCPU: %@\nMemory: %@\nRoot Disk (/): %@",
        uts.release, ([cpu length] > 0 ? cpu : @"x86_64"), ram, diskStr]];
    [info setBezeled: YES]; [info setEditable: NO];
    [info setFont: [NSFont systemFontOfSize: 11.0]];
    [v1 addSubview: info];

    NSTextField *h2 = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 138, 460, 22)] autorelease];
    [h2 setStringValue: PUNTAL(@"Startup Applications (on Punta Session Launch)", @"Startup Applications (on Punta Session Launch)")];
    [h2 setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [h2 setBezeled: NO]; [h2 setDrawsBackground: NO]; [h2 setEditable: NO];
    [v1 addSubview: h2];

    NSString *saved = capSys(@"defaults read NSGlobalDomain PuntaStartupApps 2>/dev/null");

    cbWeb = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 108, 240, 22)] autorelease];
    [cbWeb setButtonType: NSSwitchButton]; [cbWeb setTitle: PUNTAL(@"Launch Web Browser", @"Launch Web Browser")];
    [cbWeb setState: ([saved rangeOfString: @"Web"].location != NSNotFound ? NSOnState : NSOffState)];
    [cbWeb setTarget: self]; [cbWeb setAction: @selector(onToggleStartup:)];
    [v1 addSubview: cbWeb];

    cbTerm = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 82, 240, 22)] autorelease];
    [cbTerm setButtonType: NSSwitchButton]; [cbTerm setTitle: PUNTAL(@"Launch Terminal", @"Launch Terminal")];
    [cbTerm setState: ([saved rangeOfString: @"Terminal"].location != NSNotFound ? NSOnState : NSOffState)];
    [cbTerm setTarget: self]; [cbTerm setAction: @selector(onToggleStartup:)];
    [v1 addSubview: cbTerm];

    cbPrefs = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 56, 240, 22)] autorelease];
    [cbPrefs setButtonType: NSSwitchButton]; [cbPrefs setTitle: PUNTAL(@"Launch System Settings", @"Launch System Settings")];
    [cbPrefs setState: (([saved rangeOfString: @"Settings"].location != NSNotFound || [saved rangeOfString: @"SystemPreferences"].location != NSNotFound) ? NSOnState : NSOffState)];
    [cbPrefs setTarget: self]; [cbPrefs setAction: @selector(onToggleStartup:)];
    [v1 addSubview: cbPrefs];
    [tabs addTabViewItem: t1];

    /* TAB 2: Disks & Volumes */
    NSTabViewItem *t2 = [[[NSTabViewItem alloc] initWithIdentifier: @"disks"] autorelease];
    [t2 setLabel: PUNTAL(@"Disks & Volumes", @"Disks & Volumes")];
    NSView *v2 = [t2 view];

    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(14, 72, 474, 218)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSBezelBorder];

    diskTable = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 456, 218)] autorelease];
    NSArray *cols = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"dev", PUNTAL(@"Device", @"Device"), [NSNumber numberWithDouble: 110.0], nil],
        [NSArray arrayWithObjects: @"size", PUNTAL(@"Size", @"Size"), [NSNumber numberWithDouble: 68.0], nil],
        [NSArray arrayWithObjects: @"fs", PUNTAL(@"Format", @"Format"), [NSNumber numberWithDouble: 72.0], nil],
        [NSArray arrayWithObjects: @"mount", PUNTAL(@"Mount Point", @"Mount Point"), [NSNumber numberWithDouble: 196.0], nil],
        nil];
    NSUInteger ci;
    for (ci = 0; ci < [cols count]; ci++) {
        NSArray *cd = [cols objectAtIndex: ci];
        NSTableColumn *tc = [[[NSTableColumn alloc] initWithIdentifier: [cd objectAtIndex: 0]] autorelease];
        [[tc headerCell] setStringValue: [cd objectAtIndex: 1]];
        [tc setWidth: [[cd objectAtIndex: 2] doubleValue]];
        [diskTable addTableColumn: tc];
    }
    [diskTable setDataSource: self];
    [diskTable setDelegate: self];
    [diskTable setAllowsEmptySelection: NO];
    [diskTable setRowHeight: 20.0];
    [sv setDocumentView: diskTable];
    [v2 addSubview: sv];

    mountBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(14, 34, 86, 26)] autorelease];
    [mountBtn setTitle: PUNTAL(@"Mount", @"Mount")];
    [mountBtn setTarget: self]; [mountBtn setAction: @selector(onMountDisk:)];
    [v2 addSubview: mountBtn];

    unmountBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(108, 34, 96, 26)] autorelease];
    [unmountBtn setTitle: PUNTAL(@"Unmount", @"Unmount")];
    [unmountBtn setTarget: self]; [unmountBtn setAction: @selector(onUnmountDisk:)];
    [v2 addSubview: unmountBtn];

    formatBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(212, 34, 96, 26)] autorelease];
    [formatBtn setTitle: PUNTAL(@"Format...", @"Format...")];
    [formatBtn setTarget: self]; [formatBtn setAction: @selector(onFormatDisk:)];
    [v2 addSubview: formatBtn];

    NSButton *refBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(402, 34, 86, 26)] autorelease];
    [refBtn setTitle: PUNTAL(@"Refresh", @"Refresh")];
    [refBtn setTarget: self]; [refBtn setAction: @selector(onRefreshDisks:)];
    [v2 addSubview: refBtn];

    diskStatusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 8, 474, 18)] autorelease];
    [diskStatusLabel setFont: [NSFont systemFontOfSize: 10.5]];
    [diskStatusLabel setTextColor: [NSColor darkGrayColor]];
    [diskStatusLabel setBezeled: NO]; [diskStatusLabel setDrawsBackground: NO]; [diskStatusLabel setEditable: NO];
    [v2 addSubview: diskStatusLabel];

    [tabs addTabViewItem: t2];
    [self _reloadDisks];

    _mainView = [v retain];
    return v;
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
    return (NSInteger)[diskEntries count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    if (row < 0 || row >= (NSInteger)[diskEntries count]) return @"";
    return [[diskEntries objectAtIndex: (NSUInteger)row] objectForKey: [col identifier]];
}

- (void) tableViewSelectionDidChange: (NSNotification *)note
{
    [self _updateDiskButtons];
}

- (void) onRefreshDisks: (id)sender { [self _reloadDisks]; }

- (NSDictionary *) _selectedDisk
{
    NSInteger row = [diskTable selectedRow];
    if (row < 0 || row >= (NSInteger)[diskEntries count]) return nil;
    return [diskEntries objectAtIndex: (NSUInteger)row];
}

- (void) onMountDisk: (id)sender
{
    NSDictionary *d = [self _selectedDisk];
    if (!d) return;
    NSString *dev = [d objectForKey: @"dev"];
    NSString *qDev = puntaShellQuote(dev);
    int rc = system([[NSString stringWithFormat: @"udisksctl mount -b %@ >/dev/null 2>&1", qDev] UTF8String]);
    if (rc != 0) {
        NSString *volDir = [@"/Volumes" stringByAppendingPathComponent: [dev lastPathComponent]];
        NSString *qVol = puntaShellQuote(volDir);
        rc = puntaRunPrivileged([NSString stringWithFormat: @"mkdir -p %@ && mount -- %@ %@", qVol, qDev, qVol]);
    }
    [diskStatusLabel setStringValue: (rc == 0)
        ? [NSString stringWithFormat: PUNTAL(@"Mounted %@", @"Mounted %@"), dev]
        : [NSString stringWithFormat: PUNTAL(@"Failed to mount %@", @"Failed to mount %@"), dev]];
    [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaDesktopReload" object: nil];
    [self _reloadDisks];
}

- (void) onUnmountDisk: (id)sender
{
    NSDictionary *d = [self _selectedDisk];
    if (!d) return;
    NSString *dev = [d objectForKey: @"dev"];
    NSString *mnt = [d objectForKey: @"mount"];
    if ([mnt isEqualToString: @"/"] || [mnt isEqualToString: @"/boot"]) return;
    NSString *qDev = puntaShellQuote(dev);
    int rc = system([[NSString stringWithFormat: @"udisksctl unmount -b %@ >/dev/null 2>&1", qDev] UTF8String]);
    if (rc != 0) {
        rc = puntaRunPrivileged([NSString stringWithFormat: @"umount -- %@", qDev]);
    }
    [diskStatusLabel setStringValue: (rc == 0)
        ? [NSString stringWithFormat: PUNTAL(@"Unmounted %@", @"Unmounted %@"), dev]
        : [NSString stringWithFormat: PUNTAL(@"Failed to unmount %@ (device busy?)", @"Failed to unmount %@ (device busy?)"), dev]];
    [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaDesktopReload" object: nil];
    [self _reloadDisks];
}

- (void) onFormatDisk: (id)sender
{
    NSDictionary *d = [self _selectedDisk];
    if (!d) return;
    NSString *dev = [d objectForKey: @"dev"];
    NSString *mnt = [d objectForKey: @"mount"];
    if ([mnt isEqualToString: @"/"] || [mnt isEqualToString: @"/boot"] || [mnt isEqualToString: @"/boot/efi"]) {
        NSRunAlertPanel(PUNTAL(@"Protected System Disk", @"Protected System Disk"),
                        PUNTAL(@"Cannot format the active system partition (%@).", @"Cannot format the active system partition (%@)."),
                        PUNTAL(@"OK", @"OK"), nil, nil, dev);
        return;
    }
    NSInteger fsChoice = NSRunAlertPanel(PUNTAL(@"Format Volume", @"Format Volume"),
                                         PUNTAL(@"Erase ALL data on %@ (%@)? Choose filesystem format:", @"Erase ALL data on %@ (%@)? Choose filesystem format:"),
                                         PUNTAL(@"Format ext4", @"Format ext4"),
                                         PUNTAL(@"Format FAT32", @"Format FAT32"),
                                         PUNTAL(@"Cancel", @"Cancel"),
                                         dev, [d objectForKey: @"size"]);
    if (fsChoice != NSAlertDefaultReturn && fsChoice != NSAlertAlternateReturn) return;
    NSString *mkfs = (fsChoice == NSAlertAlternateReturn) ? @"mkfs.vfat -F 32" : @"mkfs.ext4 -F";
    NSString *qDev = puntaShellQuote(dev);
    int rc = puntaRunPrivileged([NSString stringWithFormat: @"umount -- %@ >/dev/null 2>&1 || true; %@ %@", qDev, mkfs, qDev]);
    [diskStatusLabel setStringValue: (rc == 0)
        ? [NSString stringWithFormat: PUNTAL(@"FormattedSuccessFmt", @"Formatted %@ successfully"), dev]
        : [NSString stringWithFormat: PUNTAL(@"FormatFailedFmt", @"Format failed on %@"), dev]];
    [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaDesktopReload" object: nil];
    [self _reloadDisks];
}

- (void) onToggleStartup: (id)sender
{
    NSMutableArray *list = [NSMutableArray array];
    if ([cbWeb state] == NSOnState)   [list addObject: @"Web"];
    if ([cbTerm state] == NSOnState)  [list addObject: @"Terminal"];
    if ([cbPrefs state] == NSOnState) [list addObject: @"Settings"];
    NSString *joined = [list componentsJoinedByString: @","];
    NSString *cmd = [NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaStartupApps '%@' >/dev/null 2>&1", joined];
    system([cmd UTF8String]);
}

@end
