#import "../../PuntaKit/PuntaLocalize.h"
#import <AppKit/AppKit.h>
#import <PreferencePanes/NSPreferencePane.h>
#import "../../PuntaKit/PuntaSecurity.h"
#import <time.h>
#include <unistd.h>

static NSString *capDT(NSString *cmd, int *exitCode)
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

static NSString *gLastDTError = nil;

static int runPrivDT(NSString *subcmd)
{
    int rc = 1;
    NSString *out = nil;
    [gLastDTError release];
    gLastDTError = nil;

    capDT([NSString stringWithFormat: @"sudo -n %@ >/dev/null 2>&1", subcmd], &rc);
    if (rc == 0) return 0;

    const char *ask = (access("/usr/local/bin/punta-askpass", X_OK) == 0) ? "/usr/local/bin/punta-askpass"
                    : (access("/usr/bin/punta-askpass", X_OK) == 0) ? "/usr/bin/punta-askpass" : NULL;
    if (ask) {
        out = capDT([NSString stringWithFormat: @"SUDO_ASKPASS='%s' sudo -A %@", ask, subcmd], &rc);
        if (rc == 0) return 0;
    } else {
        out = capDT(subcmd, &rc);
        if (rc == 0) return 0;
    }
    if (out && [out length] > 0) {
        gLastDTError = [[out stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] retain];
    }
    return rc;
}

@interface PuntaDateTimePane : NSPreferencePane
{
    NSTextField *liveClockLabel;
    NSButton *ntpCheck;
    NSTextField *dateField;
    NSTextField *timeField;
    NSButton *applyTimeBtn;
    NSPopUpButton *tzPopup;
    NSButton *applyTzBtn;
    NSTextField *statusLabel;
    NSTimer *clockTimer;
}
@end

@implementation PuntaDateTimePane

- (void) dealloc
{
    [clockTimer invalidate];
    [clockTimer release];
    [super dealloc];
}

- (void) _updateClock: (NSTimer *)t
{
    time_t raw = time(NULL);
    struct tm *tmInfo = localtime(&raw);
    char buf[96];
    if (tmInfo && strftime(buf, sizeof(buf), "%Y-%m-%d   %H:%M:%S   (%Z)", tmInfo) > 0) {
        [liveClockLabel setStringValue: [NSString stringWithUTF8String: buf]];
    }
}

- (void) _refreshState
{
    int rc = 0;
    NSString *showOut = capDT(@"timedatectl show -p NTP -p Timezone 2>/dev/null", &rc);
    BOOL ntpOn = NO;
    NSString *curTz = nil;
    NSArray *lines = [showOut componentsSeparatedByString: @"\n"];
    NSUInteger li;
    for (li = 0; li < [lines count]; li++) {
        NSString *ln = [[lines objectAtIndex: li] stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([ln hasPrefix: @"NTP="]) {
            NSString *val = [ln substringFromIndex: 4];
            ntpOn = ([val isEqualToString: @"yes"] || [val isEqualToString: @"1"]);
        } else if ([ln hasPrefix: @"Timezone="]) {
            curTz = [ln substringFromIndex: 9];
        }
    }
    [ntpCheck setState: (ntpOn ? NSOnState : NSOffState)];

    [dateField setEnabled: !ntpOn];
    [timeField setEnabled: !ntpOn];
    [applyTimeBtn setEnabled: !ntpOn];

    time_t raw = time(NULL);
    struct tm *tmInfo = localtime(&raw);
    char dbuf[32], tbuf[32];
    if (tmInfo) {
        strftime(dbuf, sizeof(dbuf), "%Y-%m-%d", tmInfo);
        strftime(tbuf, sizeof(tbuf), "%H:%M:%S", tmInfo);
        [dateField setStringValue: [NSString stringWithUTF8String: dbuf]];
        [timeField setStringValue: [NSString stringWithUTF8String: tbuf]];
    }

    if (!curTz || [curTz length] == 0) {
        NSString *tzFile = [NSString stringWithContentsOfFile: @"/etc/timezone" encoding: NSUTF8StringEncoding error: NULL];
        curTz = tzFile ? [tzFile stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] : nil;
    }
    if (curTz && [curTz length] > 0) {
        if (![tzPopup itemWithTitle: curTz]) {
            [tzPopup addItemWithTitle: curTz];
        }
        [tzPopup selectItemWithTitle: curTz];
    }
    [self _updateClock: nil];
}

- (NSView *) loadMainView
{
    if (_mainView) return _mainView;
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 520, 310)] autorelease];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 276, 480, 20)] autorelease];
    [hdr setStringValue: PUNTAL(@"System Date, Time & Time Zone", @"System Date, Time & Time Zone")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v addSubview: hdr];

    liveClockLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 244, 480, 24)] autorelease];
    [liveClockLabel setFont: [NSFont boldSystemFontOfSize: 16.0]];
    [liveClockLabel setTextColor: [NSColor colorWithCalibratedRed: 0.14 green: 0.30 blue: 0.50 alpha: 1.0]];
    [liveClockLabel setBezeled: NO]; [liveClockLabel setDrawsBackground: NO]; [liveClockLabel setEditable: NO];
    [v addSubview: liveClockLabel];

    ntpCheck = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 208, 420, 22)] autorelease];
    [ntpCheck setButtonType: NSSwitchButton];
    [ntpCheck setTitle: PUNTAL(@"Set date and time automatically (Internet NTP sync)", @"Set date and time automatically (Internet NTP sync)")];
    [ntpCheck setTarget: self];
    [ntpCheck setAction: @selector(onToggleNTP:)];
    [v addSubview: ntpCheck];

    NSBox *dtBox = [[[NSBox alloc] initWithFrame: NSMakeRect(20, 122, 480, 76)] autorelease];
    [dtBox setTitle: PUNTAL(@"Manual Date & Time", @"Manual Date & Time")];
    [dtBox setTitleFont: [NSFont boldSystemFontOfSize: 11.5]];
    [v addSubview: dtBox];

    NSTextField *dl = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 18, 42, 18)] autorelease];
    [dl setStringValue: PUNTAL(@"Date:", @"Date:")];
    [dl setBezeled: NO]; [dl setDrawsBackground: NO]; [dl setEditable: NO];
    [dtBox addSubview: dl];

    dateField = [[[NSTextField alloc] initWithFrame: NSMakeRect(58, 15, 112, 24)] autorelease];
    [dtBox addSubview: dateField];

    NSTextField *tl = [[[NSTextField alloc] initWithFrame: NSMakeRect(182, 18, 44, 18)] autorelease];
    [tl setStringValue: PUNTAL(@"Time:", @"Time:")];
    [tl setBezeled: NO]; [tl setDrawsBackground: NO]; [tl setEditable: NO];
    [dtBox addSubview: tl];

    timeField = [[[NSTextField alloc] initWithFrame: NSMakeRect(228, 15, 96, 24)] autorelease];
    [dtBox addSubview: timeField];

    applyTimeBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(338, 14, 126, 26)] autorelease];
    [applyTimeBtn setTitle: PUNTAL(@"Apply Date & Time", @"Apply Date & Time")];
    [applyTimeBtn setTarget: self];
    [applyTimeBtn setAction: @selector(onApplyDateTime:)];
    [dtBox addSubview: applyTimeBtn];

    NSBox *tzBox = [[[NSBox alloc] initWithFrame: NSMakeRect(20, 40, 480, 72)] autorelease];
    [tzBox setTitle: PUNTAL(@"Time Zone", @"Time Zone")];
    [tzBox setTitleFont: [NSFont boldSystemFontOfSize: 11.5]];
    [v addSubview: tzBox];

    tzPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(14, 14, 310, 26) pullsDown: NO] autorelease];
    [tzBox addSubview: tzPopup];

    /* Fast O(N) timezone load from union of zone.tab + zone1970.tab (avoids O(N^2) addItemWithTitle:) */
    NSMutableSet *zoneSet = [NSMutableSet setWithObject: @"UTC"];
    NSArray *tabPaths = [NSArray arrayWithObjects:
        @"/usr/share/zoneinfo/zone.tab",
        @"/usr/share/zoneinfo/zone1970.tab",
        nil];
    NSUInteger ti;
    for (ti = 0; ti < [tabPaths count]; ti++) {
        NSString *tabTxt = [NSString stringWithContentsOfFile: [tabPaths objectAtIndex: ti]
                                                     encoding: NSUTF8StringEncoding
                                                        error: NULL];
        if (!tabTxt || [tabTxt length] == 0) continue;
        NSArray *tLines = [tabTxt componentsSeparatedByString: @"\n"];
        NSUInteger i;
        for (i = 0; i < [tLines count]; i++) {
            NSString *ln = [tLines objectAtIndex: i];
            if ([ln length] == 0 || [ln hasPrefix: @"#"]) continue;
            NSArray *cols = [ln componentsSeparatedByString: @"\t"];
            if ([cols count] >= 3) {
                NSString *z = [[cols objectAtIndex: 2] stringByTrimmingCharactersInSet:
                               [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if ([z length] > 0) [zoneSet addObject: z];
            }
        }
    }
    if ([zoneSet count] <= 1) {
        [zoneSet addObjectsFromArray: [NSArray arrayWithObjects:
            @"UTC", @"Europe/Istanbul", @"Europe/London", @"Europe/Berlin",
            @"America/New_York", @"America/Los_Angeles", @"Asia/Tokyo", nil]];
    }
    NSArray *sortedZones = [[zoneSet allObjects] sortedArrayUsingSelector: @selector(compare:)];
    NSMenu *tzMenu = [[[NSMenu alloc] initWithTitle: @""] autorelease];
    NSUInteger zi;
    for (zi = 0; zi < [sortedZones count]; zi++) {
        [tzMenu addItemWithTitle: [sortedZones objectAtIndex: zi] action: NULL keyEquivalent: @""];
    }
    [tzPopup setMenu: tzMenu];

    applyTzBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(338, 14, 126, 26)] autorelease];
    [applyTzBtn setTitle: PUNTAL(@"Apply Time Zone", @"Apply Time Zone")];
    [applyTzBtn setTarget: self];
    [applyTzBtn setAction: @selector(onApplyTimezone:)];
    [tzBox addSubview: applyTzBtn];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 12, 480, 18)] autorelease];
    [statusLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [statusLabel setTextColor: [NSColor darkGrayColor]];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    [v addSubview: statusLabel];

    [self _refreshState];

    clockTimer = [[NSTimer scheduledTimerWithTimeInterval: 1.0
                                                  target: self
                                                selector: @selector(_updateClock:)
                                                userInfo: nil
                                                 repeats: YES] retain];

    _mainView = [v retain];
    return v;
}

- (void) onToggleNTP: (id)sender
{
    BOOL wantOn = ([ntpCheck state] == NSOnState);
    int rc = runPrivDT(wantOn ? @"timedatectl set-ntp true" : @"timedatectl set-ntp false");
    if (rc == 0) {
        [statusLabel setStringValue: wantOn
            ? @"Internet time sync (NTP) enabled."
            : @"Internet time sync (NTP) disabled. You can now set date & time manually."];
    } else {
        [statusLabel setStringValue: gLastDTError ? gLastDTError : @"Permission denied or failed to toggle NTP."];
    }
    [self _refreshState];
}

- (void) onApplyDateTime: (id)sender
{
    NSString *d = [[dateField stringValue] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *t = [[timeField stringValue] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSCharacterSet *dtAllowed = [NSCharacterSet characterSetWithCharactersInString: @"0123456789-:"];
    if ([d length] < 8 || [t length] < 5 ||
        [[d stringByTrimmingCharactersInSet: dtAllowed] length] > 0 ||
        [[t stringByTrimmingCharactersInSet: dtAllowed] length] > 0) {
        [statusLabel setStringValue: PUNTAL(@"Format must be YYYY-MM-DD and HH:MM:SS", @"Format must be YYYY-MM-DD and HH:MM:SS")];
        return;
    }
    NSString *cmd = [NSString stringWithFormat: @"timedatectl set-time %@",
        puntaShellQuote([NSString stringWithFormat: @"%@ %@", d, t])];
    int rc = runPrivDT(cmd);
    if (rc == 0) {
        [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Date & time updated to %@ %@", @"Date & time updated to %@ %@"), d, t]];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaMenuBarConfigChanged" object: nil];
    } else {
        [statusLabel setStringValue: PUNTAL(@"Failed to set date & time (disable NTP first or check format).", @"Failed to set date & time (disable NTP first or check format).")];
    }
    [self _refreshState];
}

- (void) onApplyTimezone: (id)sender
{
    NSString *tz = [tzPopup titleOfSelectedItem];
    if (!tz || [tz length] == 0) return;
    int rc = runPrivDT([NSString stringWithFormat: @"timedatectl set-timezone '%@'", tz]);
    if (rc == 0) {
        [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Time zone set to %@", @"Time zone set to %@"), tz]];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaMenuBarConfigChanged" object: nil];
    } else {
        [statusLabel setStringValue: gLastDTError ? gLastDTError : @"Failed to set time zone."];
    }
    [self _refreshState];
}
@end
