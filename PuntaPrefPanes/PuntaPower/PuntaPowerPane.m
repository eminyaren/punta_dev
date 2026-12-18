#import "../../PuntaKit/PuntaLocalize.h"
#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../PuntaPrefIcon.h"
#include <stdio.h>

@interface PuntaPowerPane : NSPreferencePane
{
    NSPopUpButton *sleepPopup;
    NSPopUpButton *lockPopup;
    NSTextField   *statusLabel;
}
@end

@implementation PuntaPowerPane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.92, 0.66, 0.14); }

- (NSView *) loadMainView
{
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 500, 320)] autorelease];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 276, 460, 22)] autorelease];
    [hdr setStringValue: PUNTAL(@"Energy Saver & Display Sleep (DPMS)", @"Energy Saver & Display Sleep (DPMS)")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v addSubview: hdr];

    NSTextField *l1 = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 236, 170, 20)] autorelease];
    [l1 setStringValue: PUNTAL(@"Turn display off after:", @"Turn display off after:")];
    [l1 setBezeled: NO]; [l1 setDrawsBackground: NO]; [l1 setEditable: NO];
    [v addSubview: l1];

    sleepPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(195, 234, 160, 24) pullsDown: NO] autorelease];
    [sleepPopup addItemsWithTitles: [NSArray arrayWithObjects:
        @"Never", @"5 Minutes", @"10 Minutes", @"30 Minutes", @"60 Minutes", nil]];
    NSInteger saved = [[NSUserDefaults standardUserDefaults] integerForKey: @"PuntaDisplaySleepMins"];
    if (saved == 5)       [sleepPopup selectItemWithTitle: @"5 Minutes"];
    else if (saved == 10) [sleepPopup selectItemWithTitle: @"10 Minutes"];
    else if (saved == 30) [sleepPopup selectItemWithTitle: @"30 Minutes"];
    else if (saved == 60) [sleepPopup selectItemWithTitle: @"60 Minutes"];
    else                  [sleepPopup selectItemWithTitle: @"Never"];
    [v addSubview: sleepPopup];

    NSButton *applyBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(365, 233, 100, 26)] autorelease];
    [applyBtn setTitle: PUNTAL(@"Apply", @"Apply")];
    [applyBtn setTarget: self]; [applyBtn setAction: @selector(onApplySleep:)];
    [v addSubview: applyBtn];

    NSButton *offBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 180, 180, 28)] autorelease];
    [offBtn setTitle: PUNTAL(@"Turn Display Off Now", @"Turn Display Off Now")];
    [offBtn setTarget: self]; [offBtn setAction: @selector(onDisplayOffNow:)];
    [v addSubview: offBtn];

    NSTextField *l2 = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 134, 170, 20)] autorelease];
    [l2 setStringValue: PUNTAL(@"Auto-lock screen after:", @"Auto-lock screen after:")];
    [l2 setBezeled: NO]; [l2 setDrawsBackground: NO]; [l2 setEditable: NO];
    [v addSubview: l2];

    lockPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(195, 132, 160, 24) pullsDown: NO] autorelease];
    [lockPopup addItemsWithTitles: [NSArray arrayWithObjects:
        @"Never", @"1 Minute", @"5 Minutes", @"15 Minutes", @"30 Minutes", nil]];
    NSInteger savedLock = [[NSUserDefaults standardUserDefaults] integerForKey: @"PuntaIdleLockMins"];
    if (savedLock == 1)       [lockPopup selectItemWithTitle: @"1 Minute"];
    else if (savedLock == 5)  [lockPopup selectItemWithTitle: @"5 Minutes"];
    else if (savedLock == 15) [lockPopup selectItemWithTitle: @"15 Minutes"];
    else if (savedLock == 30) [lockPopup selectItemWithTitle: @"30 Minutes"];
    else                      [lockPopup selectItemWithTitle: @"Never"];
    [v addSubview: lockPopup];

    NSButton *lockApply = [[[NSButton alloc] initWithFrame: NSMakeRect(365, 131, 100, 26)] autorelease];
    [lockApply setTitle: PUNTAL(@"Apply", @"Apply")];
    [lockApply setTarget: self]; [lockApply setAction: @selector(onApplyIdleLock:)];
    [v addSubview: lockApply];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 74, 460, 24)] autorelease];
    [statusLabel setStringValue: PUNTAL(@"DPMS settings apply immediately to X11 session.", @"DPMS settings apply immediately to X11 session.")];
    [statusLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    [v addSubview: statusLabel];

    _mainView = [v retain];
    return v;
}

- (void) onApplySleep: (id)sender
{
    NSString *sel = [sleepPopup titleOfSelectedItem];
    int mins = 0;
    if ([sel hasPrefix: @"5"]) mins = 5;
    else if ([sel hasPrefix: @"10"]) mins = 10;
    else if ([sel hasPrefix: @"30"]) mins = 30;
    else if ([sel hasPrefix: @"60"]) mins = 60;

    if (mins == 0) {
        system("xset s off -dpms >/dev/null 2>&1");
        [statusLabel setStringValue: PUNTAL(@"Display sleep disabled (Never).", @"Display sleep disabled (Never).")];
    } else {
        int sec = mins * 60;
        NSString *cmd = [NSString stringWithFormat: @"xset s %d +dpms dpms %d %d %d >/dev/null 2>&1",
                         sec, sec, sec + 60, sec + 120];
        system([cmd UTF8String]);
        [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Display will sleep after %d minutes.", @"Display will sleep after %d minutes."), mins]];
    }
    NSString *dcmd = [NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaDisplaySleepMins -int %d >/dev/null 2>&1", mins];
    system([dcmd UTF8String]);
}

- (void) onApplyIdleLock: (id)sender
{
    NSString *sel = [lockPopup titleOfSelectedItem];
    int mins = 0;
    if ([sel hasPrefix: @"15"]) mins = 15;
    else if ([sel hasPrefix: @"1 "]) mins = 1;
    else if ([sel hasPrefix: @"5 "]) mins = 5;
    else if ([sel hasPrefix: @"30"]) mins = 30;
    NSString *dcmd = [NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaIdleLockMins -int %d >/dev/null 2>&1", mins];
    system([dcmd UTF8String]);
    [statusLabel setStringValue: (mins == 0)
        ? @"Auto-lock disabled (Never)."
        : [NSString stringWithFormat: PUNTAL(@"Screen will auto-lock after %d min idle.", @"Screen will auto-lock after %d min idle."), mins]];
}

- (void) onDisplayOffNow: (id)sender
{
    system("sleep 0.5 && xset dpms force off >/dev/null 2>&1 &");
}

@end
