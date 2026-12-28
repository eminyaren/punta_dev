#import "../../PuntaKit/PuntaLocalize.h"
#import "../../PuntaKit/PuntaSecurity.h"
#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../PuntaPrefIcon.h"
#include <stdio.h>
#include <stdlib.h>

@interface PuntaMousePane : NSPreferencePane
{
    NSButton    *naturalBtn;
    NSSlider    *speedSlider;
    NSTextField *speedLabel;
    NSSlider    *dblSlider;
    NSTextField *dblLabel;
    NSButton    *leftRadio;
    NSButton    *rightRadio;
}
@end

@implementation PuntaMousePane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.92, 0.34, 0.56); }

- (void) applyPointerMap
{
    BOOL leftHand = ([rightRadio state] == NSOnState);
    BOOL natural  = ([naturalBtn state] == NSOnState);
    int b1 = leftHand ? 3 : 1;
    int b3 = leftHand ? 1 : 3;
    int b4 = natural ? 5 : 4;
    int b5 = natural ? 4 : 5;

    /* Query actual button count from xmodmap -pp so mice with >5 buttons never fail with BadValue */
    int nButtons = 5;
    FILE *fp = popen("xmodmap -pp 2>/dev/null", "r");
    if (fp) {
        char line[256];
        while (fgets(line, sizeof(line), fp)) {
            int n = 0;
            if (sscanf(line, "There are %d pointer buttons defined.", &n) == 1 && n >= 5 && n <= 32) {
                nButtons = n;
                break;
            }
        }
        pclose(fp);
    }

    NSMutableString *mapStr = [NSMutableString stringWithFormat: @"%d 2 %d %d %d", b1, b3, b4, b5];
    int bi;
    for (bi = 6; bi <= nButtons; bi++) {
        [mapStr appendFormat: @" %d", bi];
    }
    NSString *cmd = [NSString stringWithFormat: @"xmodmap -e 'pointer = %@' >/dev/null 2>&1", mapStr];
    system([cmd UTF8String]);
}

- (NSView *) loadMainView
{
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 500, 320)] autorelease];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 282, 460, 22)] autorelease];
    [hdr setStringValue: PUNTAL(@"Mouse & Pointer", @"Mouse & Pointer")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v addSubview: hdr];

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL natSaved = [ud boolForKey: @"PuntaNaturalScroll"];
    BOOL lhSaved  = [ud boolForKey: @"PuntaMouseLeftHanded"];
    NSInteger spSaved = [ud integerForKey: @"PuntaPointerSpeed"];
    if (spSaved < 1 || spSaved > 6) spSaved = 2;
    NSInteger dcSaved = [ud integerForKey: @"PuntaDoubleClickMs"];
    if (dcSaved < 250 || dcSaved > 900) dcSaved = 550;

    naturalBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 246, 280, 22)] autorelease];
    [naturalBtn setButtonType: NSSwitchButton];
    [naturalBtn setTitle: PUNTAL(@"Scroll direction: Natural", @"Scroll direction: Natural")];
    [naturalBtn setState: (natSaved ? NSOnState : NSOffState)];
    [naturalBtn setTarget: self]; [naturalBtn setAction: @selector(onNaturalChanged:)];
    [v addSubview: naturalBtn];

    speedLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 206, 210, 20)] autorelease];
    [speedLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Tracking speed: %ldx", @"Tracking speed: %ldx"), (long)spSaved]];
    [speedLabel setBezeled: NO]; [speedLabel setDrawsBackground: NO]; [speedLabel setEditable: NO];
    [v addSubview: speedLabel];

    speedSlider = [[[NSSlider alloc] initWithFrame: NSMakeRect(20, 178, 210, 24)] autorelease];
    [speedSlider setMinValue: 1.0]; [speedSlider setMaxValue: 6.0];
    [speedSlider setIntValue: (int)spSaved];
    [speedSlider setContinuous: NO];
    [speedSlider setTarget: self]; [speedSlider setAction: @selector(onSpeedChanged:)];
    [v addSubview: speedSlider];

    dblLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(260, 206, 220, 20)] autorelease];
    [dblLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Double-Click speed: %ld ms", @"Double-Click speed: %ld ms"), (long)dcSaved]];
    [dblLabel setBezeled: NO]; [dblLabel setDrawsBackground: NO]; [dblLabel setEditable: NO];
    [v addSubview: dblLabel];

    dblSlider = [[[NSSlider alloc] initWithFrame: NSMakeRect(260, 178, 210, 24)] autorelease];
    [dblSlider setMinValue: 250.0]; [dblSlider setMaxValue: 900.0];
    [dblSlider setIntValue: (int)dcSaved];
    [dblSlider setContinuous: NO];
    [dblSlider setTarget: self]; [dblSlider setAction: @selector(onDblChanged:)];
    [v addSubview: dblSlider];

    NSBox *btnBox = [[[NSBox alloc] initWithFrame: NSMakeRect(20, 56, 240, 102)] autorelease];
    [btnBox setTitle: PUNTAL(@"Primary mouse button", @"Primary mouse button")];
    NSView *bv = [btnBox contentView];

    leftRadio = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 42, 180, 22)] autorelease];
    [leftRadio setButtonType: NSRadioButton];
    [leftRadio setTitle: PUNTAL(@"Left (Standard)", @"Left (Standard)")];
    [leftRadio setState: (!lhSaved ? NSOnState : NSOffState)];
    [leftRadio setTarget: self]; [leftRadio setAction: @selector(onPrimaryChanged:)];
    [bv addSubview: leftRadio];

    rightRadio = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 14, 180, 22)] autorelease];
    [rightRadio setButtonType: NSRadioButton];
    [rightRadio setTitle: PUNTAL(@"Right (Left-Handed)", @"Right (Left-Handed)")];
    [rightRadio setState: (lhSaved ? NSOnState : NSOffState)];
    [rightRadio setTarget: self]; [rightRadio setAction: @selector(onPrimaryChanged:)];
    [bv addSubview: rightRadio];

    [v addSubview: btnBox];

    _mainView = [v retain];
    return v;
}

- (void) onNaturalChanged: (id)sender
{
    BOOL nat = ([naturalBtn state] == NSOnState);
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaNaturalScroll %@ >/dev/null 2>&1", nat ? @"YES" : @"NO"];
    system([cmd UTF8String]);
    [self applyPointerMap];
}

- (void) onSpeedChanged: (id)sender
{
    int sp = [speedSlider intValue];
    [speedLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Tracking speed: %dx", @"Tracking speed: %dx"), sp]];
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaPointerSpeed -int %d && xset m %d 4 >/dev/null 2>&1", sp, sp];
    system([cmd UTF8String]);
}

- (void) onDblChanged: (id)sender
{
    int ms = [dblSlider intValue];
    [dblLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Double-Click speed: %d ms", @"Double-Click speed: %d ms"), ms]];
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaDoubleClickMs -int %d >/dev/null 2>&1", ms];
    system([cmd UTF8String]);
    NSString *rtPath = [puntaRuntimeDir() stringByAppendingPathComponent: @"double_click_ms"];
    [[NSString stringWithFormat: @"%d\n", ms] writeToFile: rtPath atomically: YES encoding: NSUTF8StringEncoding error: NULL];
}

- (void) onPrimaryChanged: (id)sender
{
    BOOL isRight = (sender == rightRadio);
    [leftRadio setState: (!isRight ? NSOnState : NSOffState)];
    [rightRadio setState: (isRight ? NSOnState : NSOffState)];
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaMouseLeftHanded %@ >/dev/null 2>&1", isRight ? @"YES" : @"NO"];
    system([cmd UTF8String]);
    [self applyPointerMap];
}

@end
