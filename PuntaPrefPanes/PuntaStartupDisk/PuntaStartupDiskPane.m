#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../PuntaPrefIcon.h"
#import "../../PuntaKit/PuntaSecurity.h"
#import "../../PuntaKit/PuntaLocalize.h"
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static NSString *sdRunCap(NSString *cmd)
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

static void sdRunPriv(NSString *cmd)
{
    if (geteuid() == 0) {
        system([cmd UTF8String]);
    } else {
        NSString *q = puntaShellQuote(cmd);
        NSString *full = [NSString stringWithFormat:
            @"SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A /bin/sh -c %@", q];
        system([full UTF8String]);
    }
}

@interface PuntaStartupDiskTable : NSTableView
@end

@implementation PuntaStartupDiskTable
- (void) highlightSelectionInClipRect: (NSRect)clipRect
{
    NSIndexSet *sel = [self selectedRowIndexes];
    if (!sel || [sel count] == 0) return;
    [[NSColor colorWithCalibratedRed: 0.22 green: 0.45 blue: 0.78 alpha: 1.0] setFill];
    NSUInteger row = [sel firstIndex];
    while (row != NSNotFound) {
        NSRect rr = [self rectOfRow: (NSInteger)row];
        if (NSIntersectsRect(rr, clipRect)) NSRectFill(rr);
        row = [sel indexGreaterThanIndex: row];
    }
}
@end

@interface PuntaStartupDiskPane : NSPreferencePane <NSTableViewDataSource, NSTableViewDelegate>
{
    NSTableView    *bootTable;
    NSMutableArray *entries; /* @[ @{name, kind, target, detail} ] */
    NSTextField    *infoLabel;
    NSTextField    *statusLabel;
    NSButton       *restartBtn;
    NSButton       *defaultBtn;
}
- (void) reloadBootEntries;
@end

@implementation PuntaStartupDiskPane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.28, 0.56, 0.42); }

- (void) dealloc
{
    RELEASE(entries);
    [super dealloc];
}

- (NSDictionary *) selectedEntry
{
    NSInteger r = [bootTable selectedRow];
    if (r >= 0 && r < (NSInteger)[entries count]) {
        return [entries objectAtIndex: (NSUInteger)r];
    }
    return nil;
}

- (void) reloadBootEntries
{
    [entries removeAllObjects];
    BOOL isUEFI = [[NSFileManager defaultManager] fileExistsAtPath: @"/sys/firmware/efi"];
    BOOL hasRecovery = ([[NSFileManager defaultManager] fileExistsAtPath: @"/etc/grub.d/42_punta_recovery"] ||
                        [[sdRunCap(@"blkid -L PUNTA_RECOVERY 2>/dev/null")
                            stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] length] > 0);

    /* 1. Punta OS (Primary GRUB entry) */
    [entries addObject: [NSDictionary dictionaryWithObjectsAndKeys:
        @"Punta OS", @"name",
        @"grub", @"kind",
        @"0", @"target",
        PUNTAL(@"InstalledSystem", @"Installed System (GRUB)"), @"detail",
        nil]];

    /* 2. Punta Recovery (if present) */
    if (hasRecovery) {
        [entries addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            @"Punta OS Recovery", @"name",
            @"grub", @"kind",
            @"punta-recovery", @"target",
            PUNTAL(@"OfflineRecoveryPartition", @"Offline Recovery Partition (~2 GB)"), @"detail",
            nil]];
    }

    /* 3. UEFI Boot Entries via efibootmgr */
    if (isUEFI) {
        NSString *efiOut = sdRunCap(@"efibootmgr 2>/dev/null");
        NSArray *lines = [efiOut componentsSeparatedByString: @"\n"];
        NSUInteger i;
        for (i = 0; i < [lines count]; i++) {
            NSString *ln = [[lines objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (![ln hasPrefix: @"Boot"] || [ln length] < 10) continue;
            unichar c4 = [ln characterAtIndex: 4];
            if (!((c4 >= '0' && c4 <= '9') || (c4 >= 'A' && c4 <= 'F') || (c4 >= 'a' && c4 <= 'f'))) continue;
            NSString *bootNum = [ln substringWithRange: NSMakeRange(4, 4)];
            NSRange sp = [ln rangeOfString: @" "];
            if (sp.location == NSNotFound) continue;
            NSString *rest = [[ln substringFromIndex: sp.location + 1]
                stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            NSRange tab = [rest rangeOfString: @"\t"];
            NSString *label = (tab.location != NSNotFound) ? [rest substringToIndex: tab.location] : rest;
            if ([label length] == 0) continue;
            [entries addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                label, @"name",
                @"efi", @"kind",
                bootNum, @"target",
                [NSString stringWithFormat: @"UEFI Boot%@", bootNum], @"detail",
                nil]];
        }
    }

    [bootTable reloadData];
    if ([entries count] > 0) {
        [bootTable selectRowIndexes: [NSIndexSet indexSetWithIndex: 0] byExtendingSelection: NO];
    }
    [restartBtn setEnabled: ([entries count] > 0)];
    [defaultBtn setEnabled: ([entries count] > 0)];

    [infoLabel setStringValue: [NSString stringWithFormat: @"%@: %@   |   %@: %@",
        PUNTAL(@"Firmware", @"Firmware"), (isUEFI ? @"UEFI" : @"BIOS"),
        PUNTAL(@"PuntaRecovery", @"Punta Recovery"),
        (hasRecovery ? PUNTAL(@"Installed", @"Installed") : PUNTAL(@"NotInstalled", @"Not Installed"))]];
}

- (NSView *) loadMainView
{
    entries = [[NSMutableArray alloc] init];
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 520, 340)] autorelease];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 304, 480, 22)] autorelease];
    [hdr setStringValue: PUNTAL(@"StartupDiskHeader", @"Select the system you want to use to start up your computer:")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 12.5]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v addSubview: hdr];

    infoLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 280, 480, 18)] autorelease];
    [infoLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [infoLabel setTextColor: [NSColor darkGrayColor]];
    [infoLabel setBezeled: NO]; [infoLabel setDrawsBackground: NO]; [infoLabel setEditable: NO];
    [v addSubview: infoLabel];

    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(20, 86, 480, 184)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSBezelBorder];

    bootTable = [[[PuntaStartupDiskTable alloc] initWithFrame: NSMakeRect(0, 0, 462, 168)] autorelease];
    [bootTable setDataSource: self];
    [bootTable setDelegate: self];
    [bootTable setRowHeight: 24.0];
    [bootTable setAllowsMultipleSelection: NO];
    [bootTable setAllowsColumnSelection: NO];
    [bootTable setAllowsEmptySelection: NO];

    NSTableColumn *cName = [[[NSTableColumn alloc] initWithIdentifier: @"name"] autorelease];
    [[cName headerCell] setStringValue: PUNTAL(@"StartupSystem", @"System")];
    [cName setEditable: NO];
    [cName setWidth: 230.0];
    [bootTable addTableColumn: cName];

    NSTableColumn *cDet = [[[NSTableColumn alloc] initWithIdentifier: @"detail"] autorelease];
    [[cDet headerCell] setStringValue: PUNTAL(@"Details", @"Details")];
    [cDet setEditable: NO];
    [cDet setWidth: 226.0];
    [bootTable addTableColumn: cDet];

    [sv setDocumentView: bootTable];
    [v addSubview: sv];

    restartBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 46, 196, 28)] autorelease];
    [restartBtn setTitle: PUNTAL(@"RestartIntoSelected", @"Restart into Selected...")];
    [restartBtn setTarget: self]; [restartBtn setAction: @selector(onRestartInto:)];
    [v addSubview: restartBtn];

    defaultBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(226, 46, 164, 28)] autorelease];
    [defaultBtn setTitle: PUNTAL(@"SetAsDefault", @"Set as Default")];
    [defaultBtn setTarget: self]; [defaultBtn setAction: @selector(onSetDefault:)];
    [v addSubview: defaultBtn];

    NSButton *refBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(400, 46, 100, 28)] autorelease];
    [refBtn setTitle: PUNTAL(@"Refresh", @"Refresh")];
    [refBtn setTarget: self]; [refBtn setAction: @selector(onRefresh:)];
    [v addSubview: refBtn];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 14, 480, 20)] autorelease];
    [statusLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    [v addSubview: statusLabel];

    [self reloadBootEntries];
    _mainView = [v retain];
    return v;
}

- (void) onRefresh: (id)sender { [self reloadBootEntries]; }

- (void) onSetDefault: (id)sender
{
    NSDictionary *d = [self selectedEntry];
    if (!d) return;
    NSString *kind   = [d objectForKey: @"kind"];
    NSString *target = [d objectForKey: @"target"];
    NSString *name   = [d objectForKey: @"name"];

    if ([kind isEqualToString: @"efi"]) {
        sdRunPriv([NSString stringWithFormat: @"efibootmgr -o %@ >/dev/null 2>&1", puntaShellQuote(target)]);
    } else {
        sdRunPriv([NSString stringWithFormat: @"grub-set-default %@ >/dev/null 2>&1", puntaShellQuote(target)]);
    }
    [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"DefaultStartupSetFmt", @"Default startup disk set to: %@"), name]];
}

- (void) onRestartInto: (id)sender
{
    NSDictionary *d = [self selectedEntry];
    if (!d) return;
    NSString *kind   = [d objectForKey: @"kind"];
    NSString *target = [d objectForKey: @"target"];
    NSString *name   = [d objectForKey: @"name"];

    NSInteger ans = NSRunAlertPanel(
        PUNTAL(@"RestartConfirmTitle", @"Restart Computer?"),
        [NSString stringWithFormat: PUNTAL(@"RestartIntoConfirmFmt", @"Your computer will restart directly into \"%@\". Continue?"), name],
        PUNTAL(@"RestartNow", @"Restart Now"),
        PUNTAL(@"Cancel", @"Cancel"),
        nil);
    if (ans != NSAlertDefaultReturn) return;

    if ([kind isEqualToString: @"efi"]) {
        sdRunPriv([NSString stringWithFormat: @"efibootmgr -n %@ >/dev/null 2>&1 && systemctl reboot", puntaShellQuote(target)]);
    } else {
        sdRunPriv([NSString stringWithFormat: @"grub-reboot %@ >/dev/null 2>&1 && systemctl reboot", puntaShellQuote(target)]);
    }
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv { return (NSInteger)[entries count]; }

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)tc row: (NSInteger)r
{
    if (r < 0 || r >= (NSInteger)[entries count]) return @"";
    return [[entries objectAtIndex: (NSUInteger)r] objectForKey: [tc identifier]];
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell forTableColumn: (NSTableColumn *)tc row: (NSInteger)r
{
    if (![cell isKindOfClass: [NSTextFieldCell class]]) return;
    BOOL sel = [[tv selectedRowIndexes] containsIndex: (NSUInteger)r];
    [(NSTextFieldCell *)cell setTextColor: sel ? [NSColor whiteColor] : [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0]];
}

@end
