#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../../PuntaKit/PuntaKit.h"
#import "../PuntaPrefIcon.h"
#include <stdio.h>
#include <stdlib.h>

static void writeBoolDef(NSString *domain, NSString *key, BOOL val)
{
    NSString *cmd = [NSString stringWithFormat: @"defaults write %@ %@ %@ >/dev/null 2>&1",
                     domain, key, (val ? @"YES" : @"NO")];
    system([cmd UTF8String]);
}

@interface PuntaDesktopUIPane : NSPreferencePane
{
    NSSlider      *sizeSlider;
    NSTextField   *sizeLabel;
    NSPopUpButton *dblPopup;
}
@end

@implementation PuntaDesktopUIPane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.18, 0.36, 0.85); }

- (NSView *) loadMainView
{
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 500, 320)] autorelease];
    NSTabView *tabs = [[[NSTabView alloc] initWithFrame: NSMakeRect(12, 12, 476, 296)] autorelease];

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSDictionary *dockDom = [ud persistentDomainForName: @"Dock"];
    NSDictionary *barDom  = [ud persistentDomainForName: @"MenuServer"];

    /* Tab 1: Dock & Windows */
    NSTabViewItem *t1 = [[[NSTabViewItem alloc] initWithIdentifier: @"dock"] autorelease];
    [t1 setLabel: @"Dock & Windows"];
    NSView *v1 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 260)] autorelease];

    NSInteger curSz = [[dockDom objectForKey: @"DockIconSize"] integerValue];
    if (curSz < 24 || curSz > 72) curSz = 40;

    sizeLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 212, 180, 20)] autorelease];
    [sizeLabel setStringValue: [NSString stringWithFormat: @"Dock Icon Size: %ld px", (long)curSz]];
    [sizeLabel setBezeled: NO]; [sizeLabel setDrawsBackground: NO]; [sizeLabel setEditable: NO];
    [v1 addSubview: sizeLabel];

    sizeSlider = [[[NSSlider alloc] initWithFrame: NSMakeRect(200, 208, 220, 24)] autorelease];
    [sizeSlider setMinValue: 28.0]; [sizeSlider setMaxValue: 72.0];
    [sizeSlider setIntValue: (int)curSz];
    [sizeSlider setContinuous: NO];
    [sizeSlider setTarget: self]; [sizeSlider setAction: @selector(onDockSizeSlider:)];
    [v1 addSubview: sizeSlider];

    NSTextField *dl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 166, 210, 20)] autorelease];
    [dl setStringValue: @"Double-click a window's title bar to:"];
    [dl setBezeled: NO]; [dl setDrawsBackground: NO]; [dl setEditable: NO];
    [v1 addSubview: dl];

    dblPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(236, 164, 150, 24) pullsDown: NO] autorelease];
    [dblPopup addItemsWithTitles: [NSArray arrayWithObjects: @"WindowShade", @"Zoom (Maximize)", nil]];
    NSString *dblCur = [ud stringForKey: @"PuntaTitlebarDblClick"];
    if ([dblCur isEqualToString: @"zoom"]) [dblPopup selectItemAtIndex: 1];
    [dblPopup setTarget: self]; [dblPopup setAction: @selector(onDblChanged:)];
    [v1 addSubview: dblPopup];

    NSButton *cbAutoHide = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 124, 340, 22)] autorelease];
    [cbAutoHide setButtonType: NSSwitchButton];
    [cbAutoHide setTitle: @"Automatically hide and show the Dock"];
    [cbAutoHide setState: ([[dockDom objectForKey: @"DockAutoHide"] boolValue] ? NSOnState : NSOffState)];
    [cbAutoHide setTarget: self]; [cbAutoHide setAction: @selector(onDockAutoHide:)];
    [v1 addSubview: cbAutoHide];

    NSButton *cbLbl = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 94, 340, 22)] autorelease];
    [cbLbl setButtonType: NSSwitchButton];
    [cbLbl setTitle: @"Hide application labels in Dock"];
    [cbLbl setState: ([[dockDom objectForKey: @"DockHideLabels"] boolValue] ? NSOnState : NSOffState)];
    [cbLbl setTarget: self]; [cbLbl setAction: @selector(onDockLabels:)];
    [v1 addSubview: cbLbl];

    [t1 setView: v1];
    [tabs addTabViewItem: t1];

    /* Tab 2: Menu Bar */
    NSTabViewItem *t2 = [[[NSTabViewItem alloc] initWithIdentifier: @"bar"] autorelease];
    [t2 setLabel: @"Menu Bar"];
    NSView *v2 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 260)] autorelease];

    NSArray *barToggles = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"Show Seconds in Clock", @"ShowSeconds", [NSNumber numberWithBool: [[barDom objectForKey: @"ShowSeconds"] boolValue]], nil],
        [NSArray arrayWithObjects: @"Show Date in Menu Bar", @"ShowDate",    [NSNumber numberWithBool: [[barDom objectForKey: @"ShowDate"] boolValue]], nil],
        [NSArray arrayWithObjects: @"Use 12-Hour Format",    @"Use12Hour",   [NSNumber numberWithBool: [[barDom objectForKey: @"Use12Hour"] boolValue]], nil],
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

- (void) onDockSizeSlider: (id)sender
{
    int sz = [sizeSlider intValue];
    [sizeLabel setStringValue: [NSString stringWithFormat: @"Dock Icon Size: %d px", sz]];
    NSString *cmd = [NSString stringWithFormat: @"defaults write Dock DockIconSize %d >/dev/null 2>&1", sz];
    system([cmd UTF8String]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDockSettingsChanged"
                      object: [NSString stringWithFormat: @"%d", sz]];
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
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaTitlebarDblClick '%@' >/dev/null 2>&1",
        (zoom ? @"zoom" : @"shade")];
    system([cmd UTF8String]);
}

@end
