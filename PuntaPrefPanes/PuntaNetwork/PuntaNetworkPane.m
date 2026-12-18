#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../PuntaPrefIcon.h"
#import "../../PuntaKit/PuntaSecurity.h"
#import "../../PuntaKit/PuntaLocalize.h"
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static void runPrivNet(NSString *cmd)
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

static NSString *runNetCap(NSString *cmd)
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

static BOOL puntaHasBluetoothHardware(void)
{
    NSArray *list = [[NSFileManager defaultManager] directoryContentsAtPath: @"/sys/class/bluetooth"];
    return (list && [list count] > 0);
}

static BOOL puntaIsValidBtMac(NSString *mac)
{
    if (!mac || [mac length] != 17) return NO;
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString: @"0123456789ABCDEFabcdef:"];
    return ([[mac stringByTrimmingCharactersInSet: allowed] length] == 0);
}

@interface PuntaNetTableView : NSTableView
@end

@implementation PuntaNetTableView
- (void) highlightSelectionInClipRect: (NSRect)clipRect
{
    NSIndexSet *sel = [self selectedRowIndexes];
    if (!sel || [sel count] == 0) return;
    [[NSColor colorWithCalibratedRed: 0.22 green: 0.45 blue: 0.78 alpha: 1.0] setFill];
    NSUInteger row = [sel firstIndex];
    while (row != NSNotFound) {
        NSRect rr = [self rectOfRow: (NSInteger)row];
        if (NSIntersectsRect(rr, clipRect)) {
            NSRectFill(rr);
        }
        row = [sel indexGreaterThanIndex: row];
    }
}
@end

@interface PuntaNetworkPane : NSPreferencePane <NSTableViewDataSource, NSTableViewDelegate, NSTabViewDelegate>
{
    NSTableView    *ifaceTable;
    NSMutableArray *ifacesData;
    NSTextField    *connLabel;
    NSButton       *toggleIfBtn;
    NSTextField    *ipField;
    NSTextField    *gwField;
    NSTextField    *dnsField;
    NSTextField    *statusLabel;
    NSButton       *barNetBtn;

    /* Bluetooth tab */
    NSButton       *btPowerBtn;
    NSTableView    *btTable;
    NSMutableArray *btDevices;
    NSTextField    *btStatusLabel;
    NSButton       *btScanBtn;
    NSButton       *btConnBtn;
    NSButton       *btDiscBtn;
    NSButton       *btRemBtn;
    NSString       *lastBtSelectedMac;
}
- (void) reloadInterfaces;
- (void) reloadBluetooth;
@end

@implementation PuntaNetworkPane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.26, 0.48, 0.90); }

- (void) dealloc
{
    RELEASE(ifacesData);
    RELEASE(btDevices);
    RELEASE(lastBtSelectedMac);
    [super dealloc];
}

- (NSString *) selectedInterface
{
    NSInteger r = [ifaceTable selectedRow];
    if (r >= 0 && r < (NSInteger)[ifacesData count]) {
        return [[ifacesData objectAtIndex: (NSUInteger)r] objectForKey: @"name"];
    }
    return ([ifacesData count] > 0) ? [[ifacesData objectAtIndex: 0] objectForKey: @"name"] : @"eth0";
}

- (NSDictionary *) selectedBtDevice
{
    NSInteger r = [btTable selectedRow];
    if (r >= 0 && r < (NSInteger)[btDevices count]) {
        return [btDevices objectAtIndex: (NSUInteger)r];
    }
    return nil;
}

- (NSView *) loadMainView
{
    ifacesData = [[NSMutableArray alloc] init];
    btDevices  = [[NSMutableArray alloc] init];

    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 520, 340)] autorelease];
    NSTabView *tabs = [[[NSTabView alloc] initWithFrame: NSMakeRect(10, 10, 500, 322)] autorelease];
    [tabs setDelegate: self];
    [tabs setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    /* ========== Tab 1: Network ========== */
    NSTabViewItem *tNet = [[[NSTabViewItem alloc] initWithIdentifier: @"net"] autorelease];
    [tNet setLabel: PUNTAL(@"Network", @"Network")];
    NSView *vn = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 488, 286)] autorelease];

    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(10, 36, 146, 240)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSBezelBorder];
    ifaceTable = [[[NSTableView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
    [ifaceTable setDataSource: self];
    [ifaceTable setDelegate: self];
    [ifaceTable setRowHeight: 22.0];
    NSTableColumn *tc = [[[NSTableColumn alloc] initWithIdentifier: @"label"] autorelease];
    [[tc headerCell] setStringValue: PUNTAL(@"Interfaces", @"Interfaces")];
    [tc setEditable: NO];
    [tc setWidth: 140.0];
    [ifaceTable addTableColumn: tc];
    [sv setDocumentView: ifaceTable];
    [vn addSubview: sv];

    connLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(168, 254, 198, 22)] autorelease];
    [connLabel setFont: [NSFont boldSystemFontOfSize: 12.0]];
    [connLabel setBezeled: NO]; [connLabel setDrawsBackground: NO]; [connLabel setEditable: NO];
    [vn addSubview: connLabel];

    toggleIfBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(374, 252, 102, 26)] autorelease];
    [toggleIfBtn setTitle: PUNTAL(@"Turn Off", @"Turn Off")];
    [toggleIfBtn setTarget: self]; [toggleIfBtn setAction: @selector(onToggleInterface:)];
    [vn addSubview: toggleIfBtn];

    NSButton *dhcpBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(168, 218, 140, 26)] autorelease];
    [dhcpBtn setTitle: PUNTAL(@"Renew DHCP", @"Renew DHCP")];
    [dhcpBtn setTarget: self]; [dhcpBtn setAction: @selector(onRenewDHCP:)];
    [vn addSubview: dhcpBtn];

    NSButton *refBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(318, 218, 96, 26)] autorelease];
    [refBtn setTitle: PUNTAL(@"Refresh", @"Refresh")];
    [refBtn setTarget: self]; [refBtn setAction: @selector(onRefresh:)];
    [vn addSubview: refBtn];

    NSTextField *l1 = [[[NSTextField alloc] initWithFrame: NSMakeRect(168, 182, 86, 20)] autorelease];
    [l1 setStringValue: PUNTAL(@"IP / Prefix:", @"IP / Prefix:")];
    [l1 setBezeled: NO]; [l1 setDrawsBackground: NO]; [l1 setEditable: NO];
    [vn addSubview: l1];
    ipField = [[[NSTextField alloc] initWithFrame: NSMakeRect(258, 180, 218, 22)] autorelease];
    [ipField setStringValue: @"10.0.2.15/24"];
    [vn addSubview: ipField];

    NSTextField *l2 = [[[NSTextField alloc] initWithFrame: NSMakeRect(168, 150, 86, 20)] autorelease];
    [l2 setStringValue: PUNTAL(@"Gateway:", @"Gateway:")];
    [l2 setBezeled: NO]; [l2 setDrawsBackground: NO]; [l2 setEditable: NO];
    [vn addSubview: l2];
    gwField = [[[NSTextField alloc] initWithFrame: NSMakeRect(258, 148, 218, 22)] autorelease];
    [gwField setStringValue: @"10.0.2.2"];
    [vn addSubview: gwField];

    NSTextField *l3 = [[[NSTextField alloc] initWithFrame: NSMakeRect(168, 118, 86, 20)] autorelease];
    [l3 setStringValue: PUNTAL(@"DNS Server:", @"DNS Server:")];
    [l3 setBezeled: NO]; [l3 setDrawsBackground: NO]; [l3 setEditable: NO];
    [vn addSubview: l3];
    dnsField = [[[NSTextField alloc] initWithFrame: NSMakeRect(258, 116, 218, 22)] autorelease];
    [dnsField setStringValue: @"1.1.1.1"];
    [vn addSubview: dnsField];

    NSButton *applyBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(258, 82, 134, 26)] autorelease];
    [applyBtn setTitle: PUNTAL(@"Apply Static IP", @"Apply Static IP")];
    [applyBtn setTarget: self]; [applyBtn setAction: @selector(onApplyStatic:)];
    [vn addSubview: applyBtn];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(168, 36, 308, 40)] autorelease];
    [statusLabel setFont: [NSFont userFixedPitchFontOfSize: 10.0]];
    [statusLabel setBezeled: YES]; [statusLabel setEditable: NO];
    [vn addSubview: statusLabel];

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL showNet = ([ud objectForKey: @"PuntaShowNetworkInBar"] == nil) ? YES : [ud boolForKey: @"PuntaShowNetworkInBar"];
    barNetBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(10, 8, 300, 22)] autorelease];
    [barNetBtn setButtonType: NSSwitchButton];
    [barNetBtn setTitle: PUNTAL(@"Show Network status in menu bar", @"Show Network status in menu bar")];
    [barNetBtn setState: (showNet ? NSOnState : NSOffState)];
    [barNetBtn setTarget: self]; [barNetBtn setAction: @selector(onToggleBarNet:)];
    [vn addSubview: barNetBtn];

    [tNet setView: vn];
    [tabs addTabViewItem: tNet];

    /* ========== Tab 2: Bluetooth ========== */
    NSTabViewItem *tBt = [[[NSTabViewItem alloc] initWithIdentifier: @"bt"] autorelease];
    [tBt setLabel: PUNTAL(@"Bluetooth", @"Bluetooth")];
    NSView *vb = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 488, 286)] autorelease];

    btPowerBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(12, 254, 180, 22)] autorelease];
    [btPowerBtn setButtonType: NSSwitchButton];
    [btPowerBtn setTitle: PUNTAL(@"Enable Bluetooth", @"Enable Bluetooth")];
    [btPowerBtn setTarget: self]; [btPowerBtn setAction: @selector(onToggleBtPower:)];
    [vb addSubview: btPowerBtn];

    btScanBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(262, 250, 108, 26)] autorelease];
    [btScanBtn setTitle: PUNTAL(@"Scan Devices", @"Scan Devices")];
    [btScanBtn setTarget: self]; [btScanBtn setAction: @selector(onBtScan:)];
    [vb addSubview: btScanBtn];

    NSButton *btRefBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(378, 250, 96, 26)] autorelease];
    [btRefBtn setTitle: PUNTAL(@"Refresh", @"Refresh")];
    [btRefBtn setTarget: self]; [btRefBtn setAction: @selector(onBtRefresh:)];
    [vb addSubview: btRefBtn];

    NSScrollView *bsv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(12, 72, 462, 170)] autorelease];
    [bsv setHasVerticalScroller: YES];
    [bsv setHasHorizontalScroller: NO];
    [bsv setAutohidesScrollers: YES];
    [bsv setBorderType: NSBezelBorder];
    btTable = [[[PuntaNetTableView alloc] initWithFrame: NSMakeRect(0, 0, 444, 150)] autorelease];
    [btTable setDataSource: self];
    [btTable setDelegate: self];
    [btTable setTarget: self];
    [btTable setDoubleAction: @selector(onBtConnect:)];
    [btTable setRowHeight: 22.0];
    [btTable setIntercellSpacing: NSMakeSize(4, 2)];
    [btTable setAllowsMultipleSelection: NO];
    [btTable setAllowsColumnSelection: NO];
    [btTable setAllowsEmptySelection: NO];

    NSTableColumn *bcName = [[[NSTableColumn alloc] initWithIdentifier: @"btName"] autorelease];
    [[bcName headerCell] setStringValue: PUNTAL(@"Device", @"Device")];
    [bcName setEditable: NO];
    [bcName setWidth: 204.0];
    [btTable addTableColumn: bcName];

    NSTableColumn *bcMac = [[[NSTableColumn alloc] initWithIdentifier: @"btMac"] autorelease];
    [[bcMac headerCell] setStringValue: @"MAC"];
    [bcMac setEditable: NO];
    [bcMac setWidth: 132.0];
    [btTable addTableColumn: bcMac];

    NSTableColumn *bcSt = [[[NSTableColumn alloc] initWithIdentifier: @"btStatus"] autorelease];
    [[bcSt headerCell] setStringValue: PUNTAL(@"Status", @"Status")];
    [bcSt setEditable: NO];
    [bcSt setWidth: 102.0];
    [btTable addTableColumn: bcSt];

    [bsv setDocumentView: btTable];
    [vb addSubview: bsv];

    btConnBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(12, 38, 140, 26)] autorelease];
    [btConnBtn setTitle: PUNTAL(@"Pair & Connect", @"Pair & Connect")];
    [btConnBtn setTarget: self]; [btConnBtn setAction: @selector(onBtConnect:)];
    [vb addSubview: btConnBtn];

    btDiscBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(160, 38, 110, 26)] autorelease];
    [btDiscBtn setTitle: PUNTAL(@"Disconnect", @"Disconnect")];
    [btDiscBtn setTarget: self]; [btDiscBtn setAction: @selector(onBtDisconnect:)];
    [vb addSubview: btDiscBtn];

    btRemBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(278, 38, 96, 26)] autorelease];
    [btRemBtn setTitle: PUNTAL(@"Remove", @"Remove")];
    [btRemBtn setTarget: self]; [btRemBtn setAction: @selector(onBtRemove:)];
    [vb addSubview: btRemBtn];

    btStatusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(12, 10, 462, 20)] autorelease];
    [btStatusLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [btStatusLabel setBezeled: NO]; [btStatusLabel setDrawsBackground: NO]; [btStatusLabel setEditable: NO];
    [vb addSubview: btStatusLabel];

    [tBt setView: vb];
    [tabs addTabViewItem: tBt];

    [v addSubview: tabs];

    [self reloadInterfaces];
    [self reloadBluetooth];
    _mainView = [v retain];
    return v;
}

/* ==================== Network Logic ==================== */

- (void) updateSelectionDetails
{
    NSString *iface = [self selectedInterface];
    NSString *op = [runNetCap([NSString stringWithFormat: @"cat /sys/class/net/%@/operstate 2>/dev/null", iface])
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    BOOL up = ([op isEqualToString: @"up"] || [op isEqualToString: @"unknown"]);
    [connLabel setStringValue: [NSString stringWithFormat: @"%@ — %@", iface,
        (up ? PUNTAL(@"Connected", @"Connected") : PUNTAL(@"Disconnected", @"Disconnected"))]];
    [toggleIfBtn setTitle: (up ? PUNTAL(@"Turn Off", @"Turn Off") : PUNTAL(@"Turn On", @"Turn On"))];

    NSString *ip4 = [runNetCap([NSString stringWithFormat: @"ip -4 -o addr show dev %@ 2>/dev/null | awk '{print $4; exit}'", iface])
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([ip4 length] > 0) [ipField setStringValue: ip4];
    NSString *gw = [runNetCap(@"ip route 2>/dev/null | awk '/default/ {print $3; exit}'")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([gw length] > 0) [gwField setStringValue: gw];

    [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"NetIpGatewayFmt", @"IP: %@\nGateway: %@"),
        ([ip4 length] > 0 ? ip4 : PUNTAL(@"None", @"None")), ([gw length] > 0 ? gw : PUNTAL(@"None", @"None"))]];
}

- (void) reloadInterfaces
{
    NSString *prev = [self selectedInterface];
    [ifacesData removeAllObjects];
    NSString *ifaces = runNetCap(@"ls /sys/class/net 2>/dev/null | grep -v '^lo$'");
    NSArray *list = [ifaces componentsSeparatedByString: @"\n"];
    NSUInteger i;
    NSInteger selIdx = 0;
    for (i = 0; i < [list count]; i++) {
        NSString *s = [[list objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([s length] == 0) continue;
        NSString *op = [runNetCap([NSString stringWithFormat: @"cat /sys/class/net/%@/operstate 2>/dev/null", s])
            stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        BOOL up = ([op isEqualToString: @"up"] || [op isEqualToString: @"unknown"]);
        NSString *lbl = [NSString stringWithFormat: @"%@ %@", (up ? @"●" : @"○"), s];
        [ifacesData addObject: [NSDictionary dictionaryWithObjectsAndKeys: s, @"name", lbl, @"label", nil]];
        if ([s isEqualToString: prev]) selIdx = (NSInteger)([ifacesData count] - 1);
    }
    [ifaceTable reloadData];
    if ([ifacesData count] > 0) {
        [ifaceTable selectRowIndexes: [NSIndexSet indexSetWithIndex: (NSUInteger)selIdx] byExtendingSelection: NO];
    }
    [self updateSelectionDetails];
}

/* ==================== Bluetooth Logic ==================== */

- (void) _setBtButtonsEnabled: (BOOL)en
{
    BOOL hasDev = ([btDevices count] > 0);
    [btScanBtn setEnabled: en];
    [btConnBtn setEnabled: (en && hasDev)];
    [btDiscBtn setEnabled: (en && hasDev)];
    [btRemBtn setEnabled: (en && hasDev)];
}

- (void) _updateBtSelectionStatus
{
    NSDictionary *d = [self selectedBtDevice];
    if (d) {
        NSString *mac = [d objectForKey: @"btMac"];
        [lastBtSelectedMac release];
        lastBtSelectedMac = [mac copy];
        [btStatusLabel setStringValue: [NSString stringWithFormat: @"%@ (%@) — %@",
            [d objectForKey: @"btName"], mac, [d objectForKey: @"btStatus"]]];
    }
}

- (void) tabView: (NSTabView *)tv didSelectTabViewItem: (NSTabViewItem *)item
{
    if ([[item identifier] isEqual: @"bt"]) {
        [btTable tile];
        [btTable reloadData];
        [btTable setNeedsDisplay: YES];
    }
}

static BOOL gBtReloading = NO;

- (void) _btReloadWorker: (NSString *)statusMsg
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *showOut = runNetCap(@"timeout 2 bluetoothctl show 2>/dev/null");
    BOOL powered = ([showOut rangeOfString: @"Powered: yes"].location != NSNotFound);

    NSMutableSet *connectedMacs = [NSMutableSet set];
    NSMutableSet *pairedMacs = [NSMutableSet set];
    NSString *connOut = runNetCap(@"timeout 2 bluetoothctl devices Connected 2>/dev/null");
    NSArray *connLines = [connOut componentsSeparatedByString: @"\n"];
    NSUInteger i;
    for (i = 0; i < [connLines count]; i++) {
        NSString *ln = [[connLines objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([ln hasPrefix: @"Device "] && [ln length] >= 24) {
            NSString *mac = [[ln substringFromIndex: 7] substringToIndex: 17];
            if (puntaIsValidBtMac(mac)) [connectedMacs addObject: mac];
        }
    }
    NSString *pairOut = runNetCap(@"timeout 2 bluetoothctl devices Paired 2>/dev/null");
    NSArray *pairLines = [pairOut componentsSeparatedByString: @"\n"];
    for (i = 0; i < [pairLines count]; i++) {
        NSString *ln = [[pairLines objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([ln hasPrefix: @"Device "] && [ln length] >= 24) {
            NSString *mac = [[ln substringFromIndex: 7] substringToIndex: 17];
            if (puntaIsValidBtMac(mac)) [pairedMacs addObject: mac];
        }
    }

    NSString *allOut = runNetCap(@"timeout 2 bluetoothctl devices 2>/dev/null");
    NSArray *lines = [allOut componentsSeparatedByString: @"\n"];
    NSMutableArray *found = [NSMutableArray array];
    for (i = 0; i < [lines count]; i++) {
        NSString *ln = [[lines objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (![ln hasPrefix: @"Device "] || [ln length] < 24) continue;
        NSString *rest = [ln substringFromIndex: 7];
        NSString *mac  = [rest substringToIndex: 17];
        if (!puntaIsValidBtMac(mac)) continue;
        NSString *name = ([rest length] > 18) ? [rest substringFromIndex: 18] : mac;

        NSString *st = PUNTAL(@"Available", @"Available");
        if ([connectedMacs containsObject: mac]) {
            st = PUNTAL(@"Connected", @"Connected");
        } else if ([pairedMacs containsObject: mac]) {
            st = PUNTAL(@"Paired", @"Paired");
        }
        [found addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            name, @"btName", mac, @"btMac", st, @"btStatus", nil]];
    }

    NSMutableDictionary *res = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithBool: powered], @"powered",
        found, @"devices",
        nil];
    if (statusMsg && [statusMsg length] > 0) {
        [res setObject: statusMsg forKey: @"statusMsg"];
    }
    [self performSelectorOnMainThread: @selector(_btReloadFinished:) withObject: res waitUntilDone: NO];
    [pool release];
}

- (void) _btReloadFinished: (NSDictionary *)res
{
    gBtReloading = NO;
    BOOL powered = [[res objectForKey: @"powered"] boolValue];
    NSArray *found = [res objectForKey: @"devices"];
    NSString *statusMsg = [res objectForKey: @"statusMsg"];

    [btPowerBtn setEnabled: YES];
    [btPowerBtn setState: (powered ? NSOnState : NSOffState)];

    [btDevices removeAllObjects];
    NSInteger restoreRow = 0;
    NSUInteger i;
    for (i = 0; i < [found count]; i++) {
        NSDictionary *d = [found objectAtIndex: i];
        NSString *mac = [d objectForKey: @"btMac"];
        if (lastBtSelectedMac && mac && [mac isEqualToString: lastBtSelectedMac]) {
            restoreRow = (NSInteger)i;
        }
        [btDevices addObject: d];
    }

    [btTable tile];
    [btTable reloadData];
    if ([btDevices count] > 0) {
        if (restoreRow < 0 || restoreRow >= (NSInteger)[btDevices count]) restoreRow = 0;
        [btTable selectRowIndexes: [NSIndexSet indexSetWithIndex: (NSUInteger)restoreRow] byExtendingSelection: NO];
        [btTable setNeedsDisplay: YES];
    }
    [self _setBtButtonsEnabled: YES];
    if (statusMsg && [statusMsg length] > 0) {
        [btStatusLabel setStringValue: statusMsg];
    } else {
        [btStatusLabel setStringValue: powered
            ? [NSString stringWithFormat: PUNTAL(@"Bluetooth On — %lu device(s)", @"Bluetooth On — %lu device(s)"), (unsigned long)[btDevices count]]
            : PUNTAL(@"Bluetooth is turned off.", @"Bluetooth is turned off.")];
    }
}

- (void) reloadBluetoothWithStatus: (NSString *)statusMsg
{
    if (!puntaHasBluetoothHardware()) {
        [btDevices removeAllObjects];
        [btPowerBtn setState: NSOffState];
        [btPowerBtn setEnabled: NO];
        [self _setBtButtonsEnabled: NO];
        [btStatusLabel setStringValue: PUNTAL(@"No Bluetooth adapter detected.", @"No Bluetooth adapter detected.")];
        [btTable reloadData];
        return;
    }
    if (gBtReloading) return;
    gBtReloading = YES;
    [self _setBtButtonsEnabled: NO];
    [NSThread detachNewThreadSelector: @selector(_btReloadWorker:) toTarget: self withObject: statusMsg];
}

- (void) reloadBluetooth
{
    [self reloadBluetoothWithStatus: nil];
}

- (void) onToggleBtPower: (id)sender
{
    BOOL on = ([btPowerBtn state] == NSOnState);
    [self _setBtButtonsEnabled: NO];
    [NSThread detachNewThreadSelector: @selector(_btPowerWorker:) toTarget: self withObject: [NSNumber numberWithBool: on]];
}

- (void) _btPowerWorker: (NSNumber *)onNum
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    if ([onNum boolValue]) {
        system("rfkill unblock bluetooth >/dev/null 2>&1; timeout 2 bluetoothctl power on >/dev/null 2>&1");
    } else {
        system("timeout 2 bluetoothctl power off >/dev/null 2>&1");
    }
    [self performSelectorOnMainThread: @selector(reloadBluetooth) withObject: nil waitUntilDone: NO];
    [pool release];
}

- (void) _btScanWorker: (id)unused
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    system("rfkill unblock bluetooth >/dev/null 2>&1; timeout 2 bluetoothctl power on >/dev/null 2>&1; timeout 6 bluetoothctl --timeout 5 scan on >/dev/null 2>&1");
    [self performSelectorOnMainThread: @selector(_btScanFinished:) withObject: nil waitUntilDone: NO];
    [pool release];
}

- (void) _btScanFinished: (NSString *)msg
{
    [self reloadBluetoothWithStatus: msg];
}

- (void) onBtScan: (id)sender
{
    if (!puntaHasBluetoothHardware()) return;
    [self _setBtButtonsEnabled: NO];
    [btStatusLabel setStringValue: PUNTAL(@"Scanning for Bluetooth devices...", @"Scanning for Bluetooth devices...")];
    [NSThread detachNewThreadSelector: @selector(_btScanWorker:) toTarget: self withObject: nil];
}

- (void) onBtRefresh: (id)sender { [self reloadBluetooth]; }

- (void) _btConnectWorker: (NSDictionary *)info
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *mac  = [info objectForKey: @"mac"];
    NSString *name = [info objectForKey: @"name"];
    if (puntaIsValidBtMac(mac)) {
        /* Keep bluetoothctl interactive session open long enough for pair + trust + connect */
        NSString *cmd = [NSString stringWithFormat:
            @"rfkill unblock bluetooth >/dev/null 2>&1; "
            @"timeout 2 bluetoothctl power on >/dev/null 2>&1; "
            @"timeout 3 bluetoothctl trust %@ >/dev/null 2>&1; "
            @"(echo 'agent NoInputNoOutput'; echo 'default-agent'; echo 'pair %@'; sleep 5; echo 'connect %@'; sleep 4; echo 'quit') | timeout 16 bluetoothctl >/dev/null 2>&1; "
            @"timeout 6 bluetoothctl connect %@ >/dev/null 2>&1",
            mac, mac, mac, mac];
        system([cmd UTF8String]);

        NSString *check = runNetCap([NSString stringWithFormat: @"timeout 2 bluetoothctl info %@ 2>/dev/null", mac]);
        NSString *resultMsg = nil;
        if ([check rangeOfString: @"Connected: yes"].location != NSNotFound) {
            /* If this is a Bluetooth audio device, give PipeWire a moment to register the A2DP sink and route audio to it */
            NSString *macUnder = [mac stringByReplacingOccurrencesOfString: @":" withString: @"_"];
            NSString *sinkCmd = [NSString stringWithFormat:
                @"sleep 1.2; SINK=$(pactl list short sinks 2>/dev/null | awk '/bluez_output\\.%@/{print $2; exit}'); "
                @"[ -n \"$SINK\" ] && pactl set-default-sink \"$SINK\" >/dev/null 2>&1 || true", macUnder];
            system([sinkCmd UTF8String]);
            resultMsg = [NSString stringWithFormat: @"%@: %@", PUNTAL(@"Connected", @"Connected"), name];
        } else if ([check rangeOfString: @"Paired: yes"].location != NSNotFound) {
            resultMsg = [NSString stringWithFormat: @"%@: %@", PUNTAL(@"Paired", @"Paired"), name];
        } else {
            resultMsg = [NSString stringWithFormat: @"%@ (%@)", PUNTAL(@"Disconnected", @"Disconnected"), name];
        }
        [self performSelectorOnMainThread: @selector(_btScanFinished:) withObject: resultMsg waitUntilDone: NO];
    } else {
        [self performSelectorOnMainThread: @selector(_btScanFinished:) withObject: nil waitUntilDone: NO];
    }
    [pool release];
}

- (void) _btActionWorker: (NSString *)cmd
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    if (cmd && [cmd length] > 0) {
        system([cmd UTF8String]);
    }
    [self performSelectorOnMainThread: @selector(_btScanFinished:) withObject: nil waitUntilDone: NO];
    [pool release];
}

- (void) onBtConnect: (id)sender
{
    NSDictionary *d = [self selectedBtDevice];
    NSString *mac = d ? [d objectForKey: @"btMac"] : nil;
    NSString *name = d ? [d objectForKey: @"btName"] : mac;
    if (!puntaIsValidBtMac(mac)) return;
    [self _setBtButtonsEnabled: NO];
    [btStatusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Connecting to %@...", @"Connecting to %@..."), name]];
    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys: mac, @"mac", name, @"name", nil];
    [NSThread detachNewThreadSelector: @selector(_btConnectWorker:) toTarget: self withObject: info];
}

- (void) onBtDisconnect: (id)sender
{
    NSDictionary *d = [self selectedBtDevice];
    NSString *mac = d ? [d objectForKey: @"btMac"] : nil;
    if (!puntaIsValidBtMac(mac)) return;
    [self _setBtButtonsEnabled: NO];
    NSString *cmd = [NSString stringWithFormat: @"timeout 5 bluetoothctl disconnect %@ >/dev/null 2>&1", puntaShellQuote(mac)];
    [NSThread detachNewThreadSelector: @selector(_btActionWorker:) toTarget: self withObject: cmd];
}

- (void) onBtRemove: (id)sender
{
    NSDictionary *d = [self selectedBtDevice];
    NSString *mac = d ? [d objectForKey: @"btMac"] : nil;
    if (!puntaIsValidBtMac(mac)) return;
    [self _setBtButtonsEnabled: NO];
    NSString *cmd = [NSString stringWithFormat: @"timeout 5 bluetoothctl remove %@ >/dev/null 2>&1", puntaShellQuote(mac)];
    [NSThread detachNewThreadSelector: @selector(_btActionWorker:) toTarget: self withObject: cmd];
}

/* ==================== Table DataSource / Delegate ==================== */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
    if (tv == btTable) return (NSInteger)[btDevices count];
    return (NSInteger)[ifacesData count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)tc row: (NSInteger)r
{
    if (tv == btTable) {
        if (r < 0 || r >= (NSInteger)[btDevices count]) return @"";
        return [[btDevices objectAtIndex: (NSUInteger)r] objectForKey: [tc identifier]];
    }
    if (r < 0 || r >= (NSInteger)[ifacesData count]) return @"";
    return [[ifacesData objectAtIndex: (NSUInteger)r] objectForKey: @"label"];
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell forTableColumn: (NSTableColumn *)tc row: (NSInteger)r
{
    if (tv != btTable || ![cell isKindOfClass: [NSTextFieldCell class]]) return;
    BOOL sel = [[tv selectedRowIndexes] containsIndex: (NSUInteger)r];
    [(NSTextFieldCell *)cell setTextColor: sel ? [NSColor whiteColor] : [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0]];
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
    if ([n object] == ifaceTable) [self updateSelectionDetails];
    else if ([n object] == btTable) [self _updateBtSelectionStatus];
}

- (void) onRefresh: (id)sender { [self reloadInterfaces]; }

- (void) onToggleInterface: (id)sender
{
    NSString *iface = [self selectedInterface];
    BOOL turnOff = [[toggleIfBtn title] isEqualToString: PUNTAL(@"Turn Off", @"Turn Off")];
    runPrivNet([NSString stringWithFormat: @"ip link set %@ %@", iface, (turnOff ? @"down" : @"up")]);
    [self reloadInterfaces];
}

- (void) onRenewDHCP: (id)sender
{
    NSString *iface = [self selectedInterface];
    if (!iface) return;
    NSString *cmd = [NSString stringWithFormat:
        @"mkdir -p /etc/network/interfaces.d && "
        @"printf 'auto %@\\niface %@ inet dhcp\\n' > /etc/network/interfaces.d/punta-%@ && "
        @"ip link set %@ up; dhclient -r %@ 2>/dev/null; dhclient %@ 2>/dev/null",
        iface, iface, iface, iface, iface, iface];
    runPrivNet(cmd);
    [self reloadInterfaces];
}

- (void) onApplyStatic: (id)sender
{
    NSString *iface = [self selectedInterface];
    NSString *ip  = [[ipField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *gw  = [[gwField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *dns = [[dnsField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!iface || [ip length] == 0) return;

    NSCharacterSet *netAllowed = [NSCharacterSet characterSetWithCharactersInString: @"0123456789abcdefABCDEF.:/-_"];
    if ([[iface stringByTrimmingCharactersInSet: netAllowed] length] > 0 ||
        [[ip stringByTrimmingCharactersInSet: netAllowed] length] > 0 ||
        ([gw length] > 0 && [[gw stringByTrimmingCharactersInSet: netAllowed] length] > 0) ||
        ([dns length] > 0 && [[dns stringByTrimmingCharactersInSet: netAllowed] length] > 0)) {
        return;
    }

    NSMutableString *ifcfg = [NSMutableString stringWithFormat:
        @"auto %@\niface %@ inet static\n    address %@\n", iface, iface, ip];
    if ([gw length] > 0)  [ifcfg appendFormat: @"    gateway %@\n", gw];
    if ([dns length] > 0) [ifcfg appendFormat: @"    dns-nameservers %@\n", dns];

    NSString *qIface = puntaShellQuote(iface);
    NSString *qIp    = puntaShellQuote(ip);
    NSString *qCfg   = puntaShellQuote(ifcfg);
    NSString *qFile  = puntaShellQuote([@"/etc/network/interfaces.d/punta-" stringByAppendingString: iface]);
    NSMutableString *script = [NSMutableString stringWithFormat:
        @"mkdir -p /etc/network/interfaces.d && printf '%%s' %@ > %@ && "
        @"ip addr flush dev %@; ip addr add %@ dev %@; ip link set %@ up",
        qCfg, qFile, qIface, qIp, qIface, qIface];
    if ([gw length] > 0)  [script appendFormat: @"; ip route replace default via %@", puntaShellQuote(gw)];
    if ([dns length] > 0) [script appendFormat: @"; printf 'nameserver %%s\\n' %@ > /etc/resolv.conf", puntaShellQuote(dns)];
    runPrivNet(script);
    [self reloadInterfaces];
}

- (void) onToggleBarNet: (id)sender
{
    BOOL show = ([barNetBtn state] == NSOnState);
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaShowNetworkInBar %@ >/dev/null 2>&1", show ? @"YES" : @"NO"];
    system([cmd UTF8String]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaBarSettingsChanged" object: nil];
}

@end
