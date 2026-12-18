#import "../../PuntaKit/PuntaLocalize.h"
#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../../PuntaKit/PuntaSecurity.h"
#import "../../PuntaKit/PuntaSound.h"
#import "../PuntaPrefIcon.h"
#include <stdio.h>
#include <stdlib.h>

static NSString *capSnd(NSString *cmd)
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

@interface PuntaSoundPane : NSPreferencePane
{
    NSSlider    *volSlider;
    NSTextField *volLabel;
    NSButton    *muteBtn;
    NSSlider    *micSlider;
    NSTextField *micLabel;
    NSButton    *uiSndBtn;
    NSButton    *barVolBtn;
    NSPopUpButton *alertPopup;
    NSPopUpButton *outPopup;
    NSMutableArray *outSinks;
}
@end

@implementation PuntaSoundPane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.88, 0.22, 0.22); }

- (NSView *) loadMainView
{
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 500, 320)] autorelease];

    int cur = 75;
    FILE *fp = popen("amixer get Master 2>/dev/null | grep -o '[0-9]*%' | head -n1 | tr -d '%'", "r");
    if (fp) {
        int val = 0;
        if (fscanf(fp, "%d", &val) == 1 && val >= 0 && val <= 100) cur = val;
        pclose(fp);
    }

    NSTabView *tabs = [[[NSTabView alloc] initWithFrame: NSMakeRect(12, 72, 476, 236)] autorelease];

    /* Tab 1: Sound Effects */
    NSTabViewItem *t1 = [[[NSTabViewItem alloc] initWithIdentifier: @"fx"] autorelease];
    [t1 setLabel: PUNTAL(@"Sound Effects", @"Sound Effects")];
    NSView *v1 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 200)] autorelease];

    NSTextField *al = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 160, 120, 20)] autorelease];
    [al setStringValue: PUNTAL(@"Alert sound:", @"Alert sound:")];
    [al setBezeled: NO]; [al setDrawsBackground: NO]; [al setEditable: NO];
    [v1 addSubview: al];

    alertPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(140, 158, 170, 24) pullsDown: NO] autorelease];
    [alertPopup addItemsWithTitles: [NSArray arrayWithObjects:
        PUNTAL(@"Classic Beep", @"Classic Beep"), PUNTAL(@"Platinum Chime", @"Platinum Chime"), PUNTAL(@"Soft Click", @"Soft Click"), nil]];
    NSString *savedAlert = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaAlertSound"];
    if (savedAlert && [alertPopup indexOfItemWithTitle: savedAlert] >= 0) {
        [alertPopup selectItemWithTitle: savedAlert];
    }
    [alertPopup setTarget: self];
    [alertPopup setAction: @selector(onSelectAlertSound:)];
    [v1 addSubview: alertPopup];

    NSButton *testBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(322, 157, 110, 26)] autorelease];
    [testBtn setTitle: PUNTAL(@"Test Sound", @"Test Sound")];
    [testBtn setTarget: self]; [testBtn setAction: @selector(onTest:)];
    [v1 addSubview: testBtn];

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    uiSndBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 114, 320, 22)] autorelease];
    [uiSndBtn setButtonType: NSSwitchButton];
    [uiSndBtn setTitle: PUNTAL(@"Play user interface sound effects", @"Play user interface sound effects")];
    [uiSndBtn setState: ([ud boolForKey: @"PuntaPlayUISounds"] ? NSOnState : NSOffState)];
    [uiSndBtn setTarget: self]; [uiSndBtn setAction: @selector(onToggleUISounds:)];
    [v1 addSubview: uiSndBtn];

    barVolBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 84, 320, 22)] autorelease];
    [barVolBtn setButtonType: NSSwitchButton];
    [barVolBtn setTitle: PUNTAL(@"Show volume in menu bar", @"Show volume in menu bar")];
    BOOL showVol = ([ud objectForKey: @"PuntaShowVolumeInBar"] == nil) ? YES : [ud boolForKey: @"PuntaShowVolumeInBar"];
    [barVolBtn setState: (showVol ? NSOnState : NSOffState)];
    [barVolBtn setTarget: self]; [barVolBtn setAction: @selector(onToggleBarVol:)];
    [v1 addSubview: barVolBtn];

    [t1 setView: v1];
    [tabs addTabViewItem: t1];

    /* Tab 2: Output */
    NSTabViewItem *t2 = [[[NSTabViewItem alloc] initWithIdentifier: @"out"] autorelease];
    [t2 setLabel: PUNTAL(@"Output", @"Output")];
    NSView *v2 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 200)] autorelease];

    NSTextField *odLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 162, 120, 20)] autorelease];
    [odLbl setStringValue: PUNTAL(@"Output device:", @"Output device:")];
    [odLbl setBezeled: NO]; [odLbl setDrawsBackground: NO]; [odLbl setEditable: NO];
    [v2 addSubview: odLbl];

    outPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(136, 160, 308, 24) pullsDown: NO] autorelease];
    [outPopup setTarget: self]; [outPopup setAction: @selector(onSelectOutputSink:)];
    [v2 addSubview: outPopup];

    outSinks = [[NSMutableArray alloc] init];
    NSString *defSink = [capSnd(@"pactl get-default-sink 2>/dev/null") stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *sList = capSnd(@"pactl list short sinks 2>/dev/null | awk '{print $2}'");
    NSArray *sLines = [sList componentsSeparatedByString: @"\n"];
    NSUInteger si;
    NSInteger selIdx = 0;
    for (si = 0; si < [sLines count]; si++) {
        NSString *sn = [[sLines objectAtIndex: si] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([sn length] > 0) {
            [outSinks addObject: sn];
            [outPopup addItemWithTitle: sn];
            if ([sn isEqualToString: defSink]) selIdx = (NSInteger)[outSinks count] - 1;
        }
    }
    if ([outSinks count] == 0) {
        [outPopup addItemWithTitle: PUNTAL(@"Default ALSA / PipeWire Output", @"Default ALSA / PipeWire Output")];
        [outPopup setEnabled: NO];
    } else {
        [outPopup selectItemAtIndex: selIdx];
    }

    NSString *outDevs = capSnd(@"aplay -l 2>/dev/null | grep '^card '");
    if ([outDevs length] == 0) outDevs = @"Default ALSA Output (intel-hda / PCM)";
    NSTextField *ol = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 16, 428, 134)] autorelease];
    [ol setStringValue: [NSString stringWithFormat: PUNTAL(@"Detected Hardware Devices:\n\n%@", @"Detected Hardware Devices:\n\n%@"), outDevs]];
    [ol setFont: [NSFont userFixedPitchFontOfSize: 10.5]];
    [ol setBezeled: YES]; [ol setEditable: NO];
    [v2 addSubview: ol];
    [t2 setView: v2];
    [tabs addTabViewItem: t2];

    /* Tab 3: Input */
    NSTabViewItem *t3 = [[[NSTabViewItem alloc] initWithIdentifier: @"in"] autorelease];
    [t3 setLabel: PUNTAL(@"Input", @"Input")];
    NSView *v3 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 200)] autorelease];
    NSString *inDevs = capSnd(@"arecord -l 2>/dev/null | grep '^card '");
    if ([inDevs length] == 0) inDevs = @"Default Capture Device";
    NSTextField *il = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 86, 428, 96)] autorelease];
    [il setStringValue: [NSString stringWithFormat: PUNTAL(@"Detected Input Devices:\n\n%@", @"Detected Input Devices:\n\n%@"), inDevs]];
    [il setFont: [NSFont userFixedPitchFontOfSize: 10.5]];
    [il setBezeled: YES]; [il setEditable: NO];
    [v3 addSubview: il];

    micLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 52, 200, 20)] autorelease];
    [micLabel setStringValue: PUNTAL(@"Input volume: 70%", @"Input volume: 70%")];
    [micLabel setBezeled: NO]; [micLabel setDrawsBackground: NO]; [micLabel setEditable: NO];
    [v3 addSubview: micLabel];

    micSlider = [[[NSSlider alloc] initWithFrame: NSMakeRect(16, 22, 320, 24)] autorelease];
    [micSlider setMinValue: 0.0]; [micSlider setMaxValue: 100.0];
    [micSlider setIntValue: 70];
    [micSlider setTarget: self]; [micSlider setAction: @selector(onMicSlide:)];
    [v3 addSubview: micSlider];

    [t3 setView: v3];
    [tabs addTabViewItem: t3];

    [v addSubview: tabs];

    /* Bottom Output Volume bar (always visible) */
    volLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 42, 160, 20)] autorelease];
    [volLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Output volume: %d%%", @"Output volume: %d%%"), cur]];
    [volLabel setBezeled: NO]; [volLabel setDrawsBackground: NO]; [volLabel setEditable: NO];
    [v addSubview: volLabel];

    volSlider = [[[NSSlider alloc] initWithFrame: NSMakeRect(184, 38, 210, 24)] autorelease];
    [volSlider setMinValue: 0.0]; [volSlider setMaxValue: 100.0];
    [volSlider setIntValue: cur];
    [volSlider setContinuous: YES];
    [volSlider setTarget: self]; [volSlider setAction: @selector(onSlide:)];
    [v addSubview: volSlider];

    muteBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(404, 38, 76, 24)] autorelease];
    [muteBtn setButtonType: NSSwitchButton];
    [muteBtn setTitle: PUNTAL(@"Mute", @"Mute")];
    [muteBtn setTarget: self]; [muteBtn setAction: @selector(onMute:)];
    [v addSubview: muteBtn];

    _mainView = [v retain];
    return v;
}

- (void) onSlide: (id)sender
{
    int pct = [volSlider intValue];
    [volLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Output volume: %d%%", @"Output volume: %d%%"), pct]];
    NSString *cmd = [NSString stringWithFormat:
        @"amixer -q sset Master %d%% unmute >/dev/null 2>&1 || amixer -q sset PCM %d%% unmute >/dev/null 2>&1", pct, pct];
    system([cmd UTF8String]);
    [muteBtn setState: NSOffState];
}

- (void) onMicSlide: (id)sender
{
    int pct = [micSlider intValue];
    [micLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"InputVolumePctFmt", @"Input volume: %d%%"), pct]];
    NSString *cmd = [NSString stringWithFormat: @"amixer -q sset Capture %d%% >/dev/null 2>&1", pct];
    system([cmd UTF8String]);
}

- (void) onMute: (id)sender
{
    BOOL m = ([muteBtn state] == NSOnState);
    system(m ? "amixer -q sset Master mute >/dev/null 2>&1 || amixer -q sset PCM mute >/dev/null 2>&1"
             : "amixer -q sset Master unmute >/dev/null 2>&1 || amixer -q sset PCM unmute >/dev/null 2>&1");
}

- (void) onToggleUISounds: (id)sender
{
    BOOL en = ([uiSndBtn state] == NSOnState);
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaPlayUISounds %@ >/dev/null 2>&1", en ? @"YES" : @"NO"];
    system([cmd UTF8String]);
}

- (void) onToggleBarVol: (id)sender
{
    BOOL show = ([barVolBtn state] == NSOnState);
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaShowVolumeInBar %@ >/dev/null 2>&1", show ? @"YES" : @"NO"];
    system([cmd UTF8String]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaBarSettingsChanged" object: nil];
}

- (void) onSelectOutputSink: (id)sender
{
    NSInteger idx = [outPopup indexOfSelectedItem];
    if (idx >= 0 && idx < (NSInteger)[outSinks count]) {
        NSString *sn = [outSinks objectAtIndex: (NSUInteger)idx];
        NSString *q = puntaShellQuote(sn);
        NSString *cmd = [NSString stringWithFormat:
            @"pactl set-default-sink %@ >/dev/null 2>&1 || wpctl set-default %@ >/dev/null 2>&1", q, q];
        system([cmd UTF8String]);
    }
}

- (NSString *) _canonicalAlertSoundName
{
    NSInteger idx = [alertPopup indexOfSelectedItem];
    if (idx == 1) return @"Platinum Chime";
    if (idx == 2) return @"Soft Click";
    return @"Classic Beep";
}

- (void) onSelectAlertSound: (id)sender
{
    NSString *title = [self _canonicalAlertSoundName];
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaAlertSound %@ >/dev/null 2>&1", puntaShellQuote(title)];
    system([cmd UTF8String]);
    puntaPlayAlertSound(title);
}

- (void) onTest: (id)sender
{
    puntaPlayAlertSound([self _canonicalAlertSoundName]);
}

@end
