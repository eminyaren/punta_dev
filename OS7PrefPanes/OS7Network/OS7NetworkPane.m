#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../OS7PrefIcon.h"
#import "../../OS7Kit/OS7Security.h"
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static void runPrivNet(NSString *cmd)
{
    if (geteuid() == 0) {
        system([cmd UTF8String]);
    } else {
        NSString *q = os7ShellQuote(cmd);
        NSString *full = [NSString stringWithFormat:
            @"SUDO_ASKPASS=/usr/local/bin/os7-askpass sudo -A /bin/sh -c %@", q];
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

@interface OS7NetworkPane : NSPreferencePane <NSTableViewDataSource, NSTableViewDelegate>
{
    NSTableView   *ifaceTable;
    NSMutableArray *ifacesData;
    NSTextField   *connLabel;
    NSButton      *toggleIfBtn;
    NSTextField   *ipField;
    NSTextField   *gwField;
    NSTextField   *dnsField;
    NSTextField   *statusLabel;
    NSButton      *barNetBtn;
}
- (void) reloadInterfaces;
@end

@implementation OS7NetworkPane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makeOS7PaneIcon(0.26, 0.48, 0.90); }

- (void) dealloc { RELEASE(ifacesData); [super dealloc]; }

- (NSString *) selectedInterface
{
    NSInteger r = [ifaceTable selectedRow];
    if (r >= 0 && r < (NSInteger)[ifacesData count]) {
        return [[ifacesData objectAtIndex: (NSUInteger)r] objectForKey: @"name"];
    }
    return ([ifacesData count] > 0) ? [[ifacesData objectAtIndex: 0] objectForKey: @"name"] : @"eth0";
}

- (NSView *) loadMainView
{
    ifacesData = [[NSMutableArray alloc] init];
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 500, 320)] autorelease];

    /* Left Interface List */
    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(16, 46, 152, 256)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSBezelBorder];
    ifaceTable = [[[NSTableView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
    [ifaceTable setDataSource: self];
    [ifaceTable setDelegate: self];
    NSTableColumn *tc = [[[NSTableColumn alloc] initWithIdentifier: @"label"] autorelease];
    [[tc headerCell] setStringValue: @"Interfaces"];
    [tc setWidth: 146.0];
    [ifaceTable addTableColumn: tc];
    [sv setDocumentView: ifaceTable];
    [v addSubview: sv];

    /* Right Configuration Panel */
    connLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(182, 276, 195, 22)] autorelease];
    [connLabel setFont: [NSFont boldSystemFontOfSize: 12.5]];
    [connLabel setBezeled: NO]; [connLabel setDrawsBackground: NO]; [connLabel setEditable: NO];
    [v addSubview: connLabel];

    toggleIfBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(382, 274, 102, 26)] autorelease];
    [toggleIfBtn setTitle: @"Turn Off"];
    [toggleIfBtn setTarget: self]; [toggleIfBtn setAction: @selector(onToggleInterface:)];
    [v addSubview: toggleIfBtn];

    NSButton *dhcpBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(182, 238, 140, 26)] autorelease];
    [dhcpBtn setTitle: @"Renew DHCP"];
    [dhcpBtn setTarget: self]; [dhcpBtn setAction: @selector(onRenewDHCP:)];
    [v addSubview: dhcpBtn];

    NSButton *refBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(332, 238, 96, 26)] autorelease];
    [refBtn setTitle: @"Refresh"];
    [refBtn setTarget: self]; [refBtn setAction: @selector(onRefresh:)];
    [v addSubview: refBtn];

    NSTextField *l1 = [[[NSTextField alloc] initWithFrame: NSMakeRect(182, 200, 90, 20)] autorelease];
    [l1 setStringValue: @"IP / Prefix:"];
    [l1 setBezeled: NO]; [l1 setDrawsBackground: NO]; [l1 setEditable: NO];
    [v addSubview: l1];
    ipField = [[[NSTextField alloc] initWithFrame: NSMakeRect(276, 198, 208, 22)] autorelease];
    [ipField setStringValue: @"10.0.2.15/24"];
    [v addSubview: ipField];

    NSTextField *l2 = [[[NSTextField alloc] initWithFrame: NSMakeRect(182, 168, 90, 20)] autorelease];
    [l2 setStringValue: @"Gateway:"];
    [l2 setBezeled: NO]; [l2 setDrawsBackground: NO]; [l2 setEditable: NO];
    [v addSubview: l2];
    gwField = [[[NSTextField alloc] initWithFrame: NSMakeRect(276, 166, 208, 22)] autorelease];
    [gwField setStringValue: @"10.0.2.2"];
    [v addSubview: gwField];

    NSTextField *l3 = [[[NSTextField alloc] initWithFrame: NSMakeRect(182, 136, 90, 20)] autorelease];
    [l3 setStringValue: @"DNS Server:"];
    [l3 setBezeled: NO]; [l3 setDrawsBackground: NO]; [l3 setEditable: NO];
    [v addSubview: l3];
    dnsField = [[[NSTextField alloc] initWithFrame: NSMakeRect(276, 134, 208, 22)] autorelease];
    [dnsField setStringValue: @"1.1.1.1"];
    [v addSubview: dnsField];

    NSButton *applyBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(276, 98, 134, 26)] autorelease];
    [applyBtn setTitle: @"Apply Static IP"];
    [applyBtn setTarget: self]; [applyBtn setAction: @selector(onApplyStatic:)];
    [v addSubview: applyBtn];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(182, 46, 302, 44)] autorelease];
    [statusLabel setFont: [NSFont userFixedPitchFontOfSize: 10.0]];
    [statusLabel setBezeled: YES]; [statusLabel setEditable: NO];
    [v addSubview: statusLabel];

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL showNet = ([ud objectForKey: @"OS7ShowNetworkInBar"] == nil) ? YES : [ud boolForKey: @"OS7ShowNetworkInBar"];
    barNetBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 14, 280, 22)] autorelease];
    [barNetBtn setButtonType: NSSwitchButton];
    [barNetBtn setTitle: @"Show Network status in menu bar"];
    [barNetBtn setState: (showNet ? NSOnState : NSOffState)];
    [barNetBtn setTarget: self]; [barNetBtn setAction: @selector(onToggleBarNet:)];
    [v addSubview: barNetBtn];

    [self reloadInterfaces];
    _mainView = [v retain];
    return v;
}

- (void) updateSelectionDetails
{
    NSString *iface = [self selectedInterface];
    NSString *op = [runNetCap([NSString stringWithFormat: @"cat /sys/class/net/%@/operstate 2>/dev/null", iface])
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    BOOL up = ([op isEqualToString: @"up"] || [op isEqualToString: @"unknown"]);
    [connLabel setStringValue: [NSString stringWithFormat: @"%@ — %@", iface, (up ? @"Connected" : @"Disconnected")]];
    [toggleIfBtn setTitle: (up ? @"Turn Off" : @"Turn On")];

    NSString *ip4 = [runNetCap([NSString stringWithFormat: @"ip -4 -o addr show dev %@ 2>/dev/null | awk '{print $4; exit}'", iface])
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([ip4 length] > 0) [ipField setStringValue: ip4];
    NSString *gw = [runNetCap(@"ip route 2>/dev/null | awk '/default/ {print $3; exit}'")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([gw length] > 0) [gwField setStringValue: gw];

    [statusLabel setStringValue: [NSString stringWithFormat: @"IP: %@\nGateway: %@",
        ([ip4 length] > 0 ? ip4 : @"None"), ([gw length] > 0 ? gw : @"None")]];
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

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv { return (NSInteger)[ifacesData count]; }
- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)tc row: (NSInteger)r
{
    if (r < 0 || r >= (NSInteger)[ifacesData count]) return @"";
    return [[ifacesData objectAtIndex: (NSUInteger)r] objectForKey: @"label"];
}
- (void) tableViewSelectionDidChange: (NSNotification *)n { [self updateSelectionDetails]; }

- (void) onRefresh: (id)sender { [self reloadInterfaces]; }

- (void) onToggleInterface: (id)sender
{
    NSString *iface = [self selectedInterface];
    BOOL turnOff = [[toggleIfBtn title] isEqualToString: @"Turn Off"];
    runPrivNet([NSString stringWithFormat: @"ip link set %@ %@", iface, (turnOff ? @"down" : @"up")]);
    [self reloadInterfaces];
}

- (void) onRenewDHCP: (id)sender
{
    NSString *iface = [self selectedInterface];
    if (!iface) return;
    NSString *cmd = [NSString stringWithFormat:
        @"mkdir -p /etc/network/interfaces.d && "
        @"printf 'auto %@\\niface %@ inet dhcp\\n' > /etc/network/interfaces.d/os7-%@ && "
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

    NSString *qIface = os7ShellQuote(iface);
    NSString *qIp    = os7ShellQuote(ip);
    NSString *qCfg   = os7ShellQuote(ifcfg);
    NSString *qFile  = os7ShellQuote([@"/etc/network/interfaces.d/os7-" stringByAppendingString: iface]);
    NSMutableString *script = [NSMutableString stringWithFormat:
        @"mkdir -p /etc/network/interfaces.d && printf '%%s' %@ > %@ && "
        @"ip addr flush dev %@; ip addr add %@ dev %@; ip link set %@ up",
        qCfg, qFile, qIface, qIp, qIface, qIface];
    if ([gw length] > 0)  [script appendFormat: @"; ip route replace default via %@", os7ShellQuote(gw)];
    if ([dns length] > 0) [script appendFormat: @"; printf 'nameserver %%s\\n' %@ > /etc/resolv.conf", os7ShellQuote(dns)];
    runPrivNet(script);
    [self reloadInterfaces];
}

- (void) onToggleBarNet: (id)sender
{
    BOOL show = ([barNetBtn state] == NSOnState);
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain OS7ShowNetworkInBar %@ >/dev/null 2>&1", show ? @"YES" : @"NO"];
    system([cmd UTF8String]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"OS7BarSettingsChanged" object: nil];
}

@end
