#import "../../PuntaKit/PuntaLocalize.h"
#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../../PuntaKit/PuntaSecurity.h"
#import "../PuntaPrefIcon.h"
#include <stdio.h>
#include <stdlib.h>

@interface PuntaKeyboardPane : NSPreferencePane
{
    NSPopUpButton *layoutPopup;
    NSPopUpButton *langPopup;
    NSSlider      *rateSlider;
    NSTextField   *rateLabel;
    NSSlider      *delaySlider;
    NSTextField   *delayLabel;
    NSButton      *barKbCheck;
}
@end

@implementation PuntaKeyboardPane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.32, 0.62, 0.14); }

- (void) applyRepeatSettings
{
    int r = [rateSlider intValue];
    int d = [delaySlider intValue];
    [rateLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Key Repeat: %d cps", @"Key Repeat: %d cps"), r]];
    [delayLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Delay Until Repeat: %d ms", @"Delay Until Repeat: %d ms"), d]];
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaKeyRepeatRate -int %d && "
        @"defaults write NSGlobalDomain PuntaKeyRepeatDelay -int %d && "
        @"xset r rate %d %d >/dev/null 2>&1", r, d, d, r];
    system([cmd UTF8String]);
}

- (NSView *) loadMainView
{
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 500, 320)] autorelease];

    NSTabView *tabs = [[[NSTabView alloc] initWithFrame: NSMakeRect(12, 12, 476, 296)] autorelease];

    /* Tab 1: Keyboard */
    NSTabViewItem *t1 = [[[NSTabViewItem alloc] initWithIdentifier: @"kb"] autorelease];
    [t1 setLabel: PUNTAL(@"Keyboard", @"Keyboard")];
    NSView *v1 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 260)] autorelease];

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSInteger savedRate = [ud integerForKey: @"PuntaKeyRepeatRate"];
    if (savedRate < 10 || savedRate > 60) savedRate = 30;
    NSInteger savedDelay = [ud integerForKey: @"PuntaKeyRepeatDelay"];
    if (savedDelay < 150 || savedDelay > 800) savedDelay = 260;

    rateLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 206, 200, 20)] autorelease];
    [rateLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Key Repeat: %ld cps", @"Key Repeat: %ld cps"), (long)savedRate]];
    [rateLabel setBezeled: NO]; [rateLabel setDrawsBackground: NO]; [rateLabel setEditable: NO];
    [v1 addSubview: rateLabel];

    rateSlider = [[[NSSlider alloc] initWithFrame: NSMakeRect(20, 176, 195, 24)] autorelease];
    [rateSlider setMinValue: 10.0]; [rateSlider setMaxValue: 60.0];
    [rateSlider setIntValue: (int)savedRate];
    [rateSlider setContinuous: NO];
    [rateSlider setTarget: self]; [rateSlider setAction: @selector(onRepeatChanged:)];
    [v1 addSubview: rateSlider];

    delayLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(240, 206, 210, 20)] autorelease];
    [delayLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Delay Until Repeat: %ld ms", @"Delay Until Repeat: %ld ms"), (long)savedDelay]];
    [delayLabel setBezeled: NO]; [delayLabel setDrawsBackground: NO]; [delayLabel setEditable: NO];
    [v1 addSubview: delayLabel];

    delaySlider = [[[NSSlider alloc] initWithFrame: NSMakeRect(240, 176, 195, 24)] autorelease];
    [delaySlider setMinValue: 150.0]; [delaySlider setMaxValue: 800.0];
    [delaySlider setIntValue: (int)savedDelay];
    [delaySlider setContinuous: NO];
    [delaySlider setTarget: self]; [delaySlider setAction: @selector(onRepeatChanged:)];
    [v1 addSubview: delaySlider];

    barKbCheck = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 126, 320, 22)] autorelease];
    [barKbCheck setButtonType: NSSwitchButton];
    [barKbCheck setTitle: PUNTAL(@"Show keyboard indicator in menu bar", @"Show keyboard indicator in menu bar")];
    [barKbCheck setState: ([ud boolForKey: @"PuntaShowKeyboardInBar"] ? NSOnState : NSOffState)];
    [barKbCheck setTarget: self]; [barKbCheck setAction: @selector(onToggleBarKb:)];
    [v1 addSubview: barKbCheck];

    [t1 setView: v1];
    [tabs addTabViewItem: t1];

    /* Tab 2: Language & Input */
    NSTabViewItem *t2 = [[[NSTabViewItem alloc] initWithIdentifier: @"input"] autorelease];
    [t2 setLabel: PUNTAL(@"Language & Input", @"Language & Input")];
    NSView *v2 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 260)] autorelease];

    NSTextField *l1 = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 200, 120, 20)] autorelease];
    [l1 setStringValue: PUNTAL(@"Primary Layout:", @"Primary Layout:")];
    [l1 setBezeled: NO]; [l1 setDrawsBackground: NO]; [l1 setEditable: NO];
    [v2 addSubview: l1];

    layoutPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(142, 198, 190, 24) pullsDown: NO] autorelease];
    [layoutPopup addItemsWithTitles: [NSArray arrayWithObjects:
        @"tr (Turkish Q)", @"us (English US)", @"de (German)", @"fr (French)", @"gb (UK)", nil]];
    NSString *savedLayout = [ud stringForKey: @"PuntaKeyboardLayout"];
    if (savedLayout) {
        NSInteger k;
        for (k = 0; k < [layoutPopup numberOfItems]; k++) {
            if ([[layoutPopup itemTitleAtIndex: k] hasPrefix: savedLayout]) {
                [layoutPopup selectItemAtIndex: k];
                break;
            }
        }
    }
    [v2 addSubview: layoutPopup];

    NSButton *applyBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(342, 197, 100, 26)] autorelease];
    [applyBtn setTitle: PUNTAL(@"Apply", @"Apply")];
    [applyBtn setTarget: self]; [applyBtn setAction: @selector(onApplyLayout:)];
    [v2 addSubview: applyBtn];

    NSTextField *hint = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 140, 420, 40)] autorelease];
    [hint setStringValue: PUNTAL(@"Selected layout is saved to NSGlobalDomain and applied automatically at login.", @"Selected layout is saved to NSGlobalDomain and applied automatically at login.")];
    [hint setFont: [NSFont systemFontOfSize: 11.0]];
    [hint setBezeled: NO]; [hint setDrawsBackground: NO]; [hint setEditable: NO];
    [v2 addSubview: hint];

    NSTextField *l2 = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 96, 120, 20)] autorelease];
    [l2 setStringValue: PUNTAL(@"System Language:", @"System Language:")];
    [l2 setBezeled: NO]; [l2 setDrawsBackground: NO]; [l2 setEditable: NO];
    [v2 addSubview: l2];

    langPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(142, 94, 190, 24) pullsDown: NO] autorelease];
    [langPopup addItemsWithTitles: [NSArray arrayWithObjects: @"en (English)", @"tr (Türkçe)", nil]];
    NSString *savedLang = [ud stringForKey: @"PuntaLanguage"];
    if (savedLang && [[savedLang lowercaseString] hasPrefix: @"tr"]) {
        [langPopup selectItemAtIndex: 1];
    } else {
        [langPopup selectItemAtIndex: 0];
    }
    [v2 addSubview: langPopup];

    NSButton *langBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(342, 93, 100, 26)] autorelease];
    [langBtn setTitle: PUNTAL(@"Apply", @"Apply")];
    [langBtn setTarget: self]; [langBtn setAction: @selector(onApplyLanguage:)];
    [v2 addSubview: langBtn];

    NSTextField *langHint = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 44, 420, 40)] autorelease];
    [langHint setStringValue: PUNTAL(@"Language tables are loaded from /Library/Localization/. Reopen apps or log out to apply everywhere.", @"Language tables are loaded from /Library/Localization/. Reopen apps or log out to apply everywhere.")];
    [langHint setFont: [NSFont systemFontOfSize: 11.0]];
    [langHint setBezeled: NO]; [langHint setDrawsBackground: NO]; [langHint setEditable: NO];
    [v2 addSubview: langHint];

    [t2 setView: v2];
    [tabs addTabViewItem: t2];

    /* Tab 3: Shortcuts */
    NSTabViewItem *t3 = [[[NSTabViewItem alloc] initWithIdentifier: @"short"] autorelease];
    [t3 setLabel: PUNTAL(@"Shortcuts", @"Shortcuts")];
    NSView *v3 = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 460, 260)] autorelease];

    NSTextField *scList = [[[NSTextField alloc] initWithFrame: NSMakeRect(18, 24, 424, 210)] autorelease];
    [scList setStringValue:
        @"Global Punta OS Shortcuts:\n\n"
        @"  Alt + Tab            Switch between open windows\n"
        @"  Ctrl + Alt + L       Lock Screen immediately\n"
        @"  Alt + Q              Quit active application\n"
        @"  Alt + H              Hide active application\n"
        @"  Alt + N / W          New / Close window\n"
        @"  Alt + Enter          Launch Terminal\n"
        @"  Alt + Shift + Q      Exit Window Manager"];
    [scList setFont: [NSFont userFixedPitchFontOfSize: 11.0]];
    [scList setBezeled: YES]; [scList setEditable: NO];
    [v3 addSubview: scList];

    [t3 setView: v3];
    [tabs addTabViewItem: t3];

    [v addSubview: tabs];
    _mainView = [v retain];
    return v;
}

- (void) onApplyLayout: (id)sender
{
    NSString *sel = [layoutPopup titleOfSelectedItem];
    if (!sel) return;
    NSString *code = [[sel componentsSeparatedByString: @" "] objectAtIndex: 0];
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaKeyboardLayout '%@' && setxkbmap %@ >/dev/null 2>&1", code, code];
    system([cmd UTF8String]);
}

- (void) onApplyLanguage: (id)sender
{
    NSString *sel = [langPopup titleOfSelectedItem];
    if (!sel) return;
    NSString *code = [[sel componentsSeparatedByString: @" "] objectAtIndex: 0];
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaLanguage %@ >/dev/null 2>&1", puntaShellQuote(code)];
    system([cmd UTF8String]);
    BOOL wroteSys = [code writeToFile: @"/Library/Preferences/language.conf"
                           atomically: YES
                             encoding: NSUTF8StringEncoding
                                error: NULL];
    if (!wroteSys) {
        puntaRunPrivileged([NSString stringWithFormat:
            @"mkdir -p /Library/Preferences && printf '%%s\\n' %@ > /Library/Preferences/language.conf && chmod 644 /Library/Preferences/language.conf",
            puntaShellQuote(code)]);
    }
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaLanguageChanged" object: code];
}

- (void) onRepeatChanged: (id)sender
{
    [self applyRepeatSettings];
}

- (void) onToggleBarKb: (id)sender
{
    BOOL show = ([barKbCheck state] == NSOnState);
    NSString *cmd = [NSString stringWithFormat:
        @"defaults write NSGlobalDomain PuntaShowKeyboardInBar %@ >/dev/null 2>&1", show ? @"YES" : @"NO"];
    system([cmd UTF8String]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaBarSettingsChanged" object: nil];
}

@end
