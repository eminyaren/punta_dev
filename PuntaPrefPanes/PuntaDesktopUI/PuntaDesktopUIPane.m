#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../../PuntaKit/PuntaKit.h"
#import "../PuntaPrefIcon.h"
#include <stdio.h>
#include <stdlib.h>

static void writeDomainVal(NSString *domain, NSString *key, id val)
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:
        ([ud persistentDomainForName: domain] ?: [NSDictionary dictionary])];
    if (val) [d setObject: val forKey: key];
    [ud setPersistentDomain: d forName: domain];
    [ud synchronize];
}

static void writeBoolDef(NSString *domain, NSString *key, BOOL val)
{
    writeDomainVal(domain, key, [NSNumber numberWithBool: val]);
}

@interface PuntaDesktopUIPane : NSPreferencePane
{
    NSSlider      *sizeSlider;
    NSTextField   *sizeLabel;
    NSPopUpButton *dblPopup;
    int            lastDockSize;
    NSTimeInterval lastLiveSendTime;
}
@end

@implementation PuntaDesktopUIPane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.18, 0.36, 0.85); }

- (int) _readSavedDockSize
{
    [NSUserDefaults resetStandardUserDefaults];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud synchronize];
    NSDictionary *dockDom = [ud persistentDomainForName: @"Dock"];
    int curSz = [[dockDom objectForKey: @"DockIconSize"] intValue];
    if (curSz < 28 || curSz > 72) curSz = 40;
    return curSz;
}

- (void) willSelect
{
    if (sizeSlider && sizeLabel) {
        int curSz = [self _readSavedDockSize];
        lastDockSize = curSz;
        [sizeSlider setIntValue: curSz];
        [sizeLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"DockIconSizeFmt", @"Dock Icon Size: %d px"), curSz]];
    }
}

- (NSView *) loadMainView
{
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 500, 320)] autorelease];
    NSTabView *tabs = [[[NSTabView alloc] initWithFrame: NSMakeRect(12, 12, 476, 296)] autorelease];

    [NSUserDefaults resetStandardUserDefaults];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud synchronize];
    NSDictionary *dockDom = [ud persistentDomainForName: @"Dock"];
    NSDictionary *barDom  = [ud persistentDomainForName: @"MenuServer"];

    /* Tab 1: Dock & Windows */
    NSTabViewItem *t1 = [[[NSTabViewItem alloc] initWithIdentifier: @"dock"] autorelease];
    [t1 setLabel: PUNTAL(@"Dock & Windows", @"Dock & Windows")];
    NSView *v1 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 260)] autorelease];

    int curSz = [[dockDom objectForKey: @"DockIconSize"] intValue];
    if (curSz < 28 || curSz > 72) curSz = 40;
    lastDockSize = curSz;

    sizeLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 212, 195, 20)] autorelease];
    [sizeLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"DockIconSizeFmt", @"Dock Icon Size: %d px"), curSz]];
    [sizeLabel setBezeled: NO]; [sizeLabel setDrawsBackground: NO]; [sizeLabel setEditable: NO];
    [v1 addSubview: sizeLabel];

    sizeSlider = [[[NSSlider alloc] initWithFrame: NSMakeRect(220, 208, 220, 24)] autorelease];
    [sizeSlider setMinValue: 28.0]; [sizeSlider setMaxValue: 72.0];
    [sizeSlider setIntValue: curSz];
    [sizeSlider setContinuous: YES];
    [sizeSlider setTarget: self]; [sizeSlider setAction: @selector(onDockSizeSlider:)];
    [v1 addSubview: sizeSlider];

    NSTextField *dl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 166, 256, 20)] autorelease];
    [dl setStringValue: PUNTAL(@"Double-click a window's title bar to:", @"Double-click a window's title bar to:")];
    [dl setBezeled: NO]; [dl setDrawsBackground: NO]; [dl setEditable: NO];
    [v1 addSubview: dl];

    dblPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(280, 164, 168, 24) pullsDown: NO] autorelease];
    [dblPopup addItemsWithTitles: [NSArray arrayWithObjects:
        PUNTAL(@"WindowShade", @"WindowShade"),
        PUNTAL(@"Zoom (Maximize)", @"Zoom (Maximize)"), nil]];
    NSString *dblCur = [ud stringForKey: @"PuntaTitlebarDblClick"];
    if ([dblCur isEqualToString: @"zoom"]) [dblPopup selectItemAtIndex: 1];
    [dblPopup setTarget: self]; [dblPopup setAction: @selector(onDblChanged:)];
    [v1 addSubview: dblPopup];

    NSButton *cbAutoHide = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 124, 340, 22)] autorelease];
    [cbAutoHide setButtonType: NSSwitchButton];
    [cbAutoHide setTitle: PUNTAL(@"Automatically hide and show the Dock", @"Automatically hide and show the Dock")];
    [cbAutoHide setState: ([[dockDom objectForKey: @"DockAutoHide"] boolValue] ? NSOnState : NSOffState)];
    [cbAutoHide setTarget: self]; [cbAutoHide setAction: @selector(onDockAutoHide:)];
    [v1 addSubview: cbAutoHide];

    NSButton *cbLbl = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 94, 340, 22)] autorelease];
    [cbLbl setButtonType: NSSwitchButton];
    [cbLbl setTitle: PUNTAL(@"Hide application labels in Dock", @"Hide application labels in Dock")];
    [cbLbl setState: ([[dockDom objectForKey: @"DockHideLabels"] boolValue] ? NSOnState : NSOffState)];
    [cbLbl setTarget: self]; [cbLbl setAction: @selector(onDockLabels:)];
    [v1 addSubview: cbLbl];

    [t1 setView: v1];
    [tabs addTabViewItem: t1];

    /* Tab 2: Menu Bar */
    NSTabViewItem *t2 = [[[NSTabViewItem alloc] initWithIdentifier: @"bar"] autorelease];
    [t2 setLabel: PUNTAL(@"Menu Bar", @"Menu Bar")];
    NSView *v2 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 260)] autorelease];

    NSArray *barToggles = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: PUNTAL(@"Show Seconds in Clock", @"Show Seconds in Clock"), @"ShowSeconds", [NSNumber numberWithBool: [[barDom objectForKey: @"ShowSeconds"] boolValue]], nil],
        [NSArray arrayWithObjects: PUNTAL(@"Show Date in Menu Bar", @"Show Date in Menu Bar"), @"ShowDate",    [NSNumber numberWithBool: [[barDom objectForKey: @"ShowDate"] boolValue]], nil],
        [NSArray arrayWithObjects: PUNTAL(@"Use 12-Hour Format", @"Use 12-Hour Format"),       @"Use12Hour",   [NSNumber numberWithBool: [[barDom objectForKey: @"Use12Hour"] boolValue]], nil],
        nil];
    NSUInteger i;
    for (i = 0; i < [barToggles count]; i++) {
        NSArray *it = [barToggles objectAtIndex: i];
        NSButton *cb = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 200 - i * 32, 300, 22)] autorelease];
        [cb setButtonType: NSSwitchButton];
        [cb setTitle: [it objectAtIndex: 0]];
        [cb setTag: (NSInteger)i];
        [cb setState: ([[it objectAtIndex: 2] boolValue] ? NSOnState : NSOffState)];
        [cb setTarget: self]; [cb setAction: @selector(onBarToggle:)];
        [v2 addSubview: cb];
    }

    [t2 setView: v2];
    [tabs addTabViewItem: t2];

    /* Tab 3: Desktop (Masaüstü Öğeleri) */
    NSTabViewItem *t3 = [[[NSTabViewItem alloc] initWithIdentifier: @"desktop"] autorelease];
    [t3 setLabel: PUNTAL(@"Desktop", @"Desktop")];
    NSView *v3 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 260)] autorelease];

    NSTextField *dHdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 224, 420, 20)] autorelease];
    [dHdr setStringValue: PUNTAL(@"Show these items on the Desktop:", @"Show these items on the Desktop:")];
    [dHdr setFont: [NSFont boldSystemFontOfSize: 12.0]];
    [dHdr setBezeled: NO]; [dHdr setDrawsBackground: NO]; [dHdr setEditable: NO];
    [v3 addSubview: dHdr];

    NSArray *deskToggles = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: PUNTAL(@"Hard Disks (Root Disk)", @"Hard Disks (Root Disk)"),           @"ShowDisks",        [NSNumber numberWithBool: puntaDesktopPrefBool(@"ShowDisks", YES)], nil],
        [NSArray arrayWithObjects: PUNTAL(@"Removable Media (USB / CD)", @"Removable Media (USB / CD)"),   @"ShowRemovable",    [NSNumber numberWithBool: puntaDesktopPrefBool(@"ShowRemovable", YES)], nil],
        [NSArray arrayWithObjects: PUNTAL(@"Home Folder", @"Home Folder"),                                 @"ShowHome",         [NSNumber numberWithBool: puntaDesktopPrefBool(@"ShowHome", YES)], nil],
        [NSArray arrayWithObjects: PUNTAL(@"Applications Folder", @"Applications Folder"),                 @"ShowApplications", [NSNumber numberWithBool: puntaDesktopPrefBool(@"ShowApplications", YES)], nil],
        [NSArray arrayWithObjects: PUNTAL(@"Trash", @"Trash"),                                             @"ShowTrash",        [NSNumber numberWithBool: puntaDesktopPrefBool(@"ShowTrash", YES)], nil],
        nil];
    for (i = 0; i < [deskToggles count]; i++) {
        NSArray *it = [deskToggles objectAtIndex: i];
        NSButton *cb = [[[NSButton alloc] initWithFrame: NSMakeRect(24, 188 - i * 32, 360, 22)] autorelease];
        [cb setButtonType: NSSwitchButton];
        [cb setTitle: [it objectAtIndex: 0]];
        [cb setTag: (NSInteger)i];
        [cb setState: ([[it objectAtIndex: 2] boolValue] ? NSOnState : NSOffState)];
        [cb setTarget: self]; [cb setAction: @selector(onDesktopToggle:)];
        [v3 addSubview: cb];
    }

    [t3 setView: v3];
    [tabs addTabViewItem: t3];

    [v addSubview: tabs];
    _mainView = [v retain];
    return v;
}

- (void) onDesktopToggle: (id)sender
{
    NSArray *keys = [NSArray arrayWithObjects: @"ShowDisks", @"ShowRemovable", @"ShowHome", @"ShowApplications", @"ShowTrash", nil];
    NSInteger idx = [sender tag];
    if (idx < 0 || idx >= (NSInteger)[keys count]) return;
    puntaSetDesktopPrefBool([keys objectAtIndex: (NSUInteger)idx], ([sender state] == NSOnState));
}

- (void) onBarToggle: (id)sender
{
    NSArray *keys = [NSArray arrayWithObjects: @"ShowSeconds", @"ShowDate", @"Use12Hour", nil];
    NSInteger idx = [sender tag];
    if (idx < 0 || idx >= (NSInteger)[keys count]) return;
    writeBoolDef(@"MenuServer", [keys objectAtIndex: (NSUInteger)idx], ([sender state] == NSOnState));
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaBarSettingsChanged" object: nil];
}

- (void) _applyPendingDockSize
{
    int sz = lastDockSize;
    writeDomainVal(@"Dock", @"DockIconSize", [NSNumber numberWithInt: sz]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDockSettingsChanged"
                      object: [NSString stringWithFormat: @"%d", sz]];
}

- (void) onDockSizeSlider: (id)sender
{
    int sz = [sizeSlider intValue];
    [sizeLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"DockIconSizeFmt", @"Dock Icon Size: %d px"), sz]];
    if (sz == lastDockSize) return;
    lastDockSize = sz;

    /* Real-time zero-disk-I/O live preview to Dock (throttled to ~60 FPS) */
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - lastLiveSendTime >= 0.016) {
        lastLiveSendTime = now;
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaDockLiveResize"
                          object: [NSString stringWithFormat: @"%d", sz]
                        userInfo: nil
              deliverImmediately: YES];
    }

    /* Persist to disk & update runtime layout files once drag settles */
    [NSObject cancelPreviousPerformRequestsWithTarget: self
                                             selector: @selector(_applyPendingDockSize)
                                               object: nil];
    [self performSelector: @selector(_applyPendingDockSize)
               withObject: nil
               afterDelay: 0.15];
}

- (void) onDockAutoHide: (id)sender
{
    writeBoolDef(@"Dock", @"DockAutoHide", ([sender state] == NSOnState));
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDockSettingsChanged" object: nil];
}

- (void) onDockLabels: (id)sender
{
    writeBoolDef(@"Dock", @"DockHideLabels", ([sender state] == NSOnState));
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDockSettingsChanged" object: nil];
}

- (void) onDblChanged: (id)sender
{
    BOOL zoom = ([dblPopup indexOfSelectedItem] == 1);
    NSString *val = zoom ? @"zoom" : @"shade";
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaTitlebarDblClick '%@' >/dev/null 2>&1", val];
    system([cmd UTF8String]);
    NSString *rtPath = [puntaRuntimeDir() stringByAppendingPathComponent: @"titlebar_dblclick"];
    [[val stringByAppendingString: @"\n"] writeToFile: rtPath atomically: YES encoding: NSUTF8StringEncoding error: NULL];
}

@end
