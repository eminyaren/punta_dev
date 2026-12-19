#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#include <stdio.h>

@interface PuntaAskPassController : NSObject
{
    NSWindow          *win;
    NSSecureTextField *passField;
    NSString          *promptText;
    BOOL               accepted;
}
- (id) initWithPrompt: (NSString *)p;
- (BOOL) accepted;
- (NSString *) password;
@end

@implementation PuntaAskPassController

- (id) initWithPrompt: (NSString *)p
{
    self = [super init];
    if (self) {
        promptText = [p copy];
    }
    return self;
}

- (void) dealloc
{
    RELEASE(promptText);
    RELEASE(win);
    [super dealloc];
}

- (BOOL) accepted { return accepted; }
- (NSString *) password { return [passField stringValue] ? [passField stringValue] : @""; }

- (void) onCancel: (id)sender
{
    accepted = NO;
    [win orderOut: nil];
    [NSApp stop: nil];
}

- (void) onAuth: (id)sender
{
    accepted = YES;
    [win orderOut: nil];
    [NSApp stop: nil];
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    return YES;
}

- (void) applicationDidFinishLaunching: (NSNotification *)note
{
    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 400.0, h = 172.0;
    win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - h / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: PUNTAL(@"Administrator Authentication", @"Administrator Authentication")];
    [win setLevel: NSFloatingWindowLevel];

    NSView *cv = [win contentView];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(18, h - 38, w - 36, 22)] autorelease];
    [hdr setStringValue: PUNTAL(@"Punta — Authentication Required", @"Punta — Authentication Required")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setTextColor: [NSColor colorWithCalibratedRed: 0.11 green: 0.16 blue: 0.27 alpha: 1.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [cv addSubview: hdr];

    NSTextField *msg = [[[NSTextField alloc] initWithFrame: NSMakeRect(18, h - 76, w - 36, 34)] autorelease];
    [msg setStringValue: (promptText && [promptText length] > 0)
        ? promptText
        : PUNTAL(@"Enter your password to run with administrator privileges:", @"Enter your password to run with administrator privileges:")];
    [msg setFont: [NSFont systemFontOfSize: 11.0]];
    [msg setBezeled: NO]; [msg setDrawsBackground: NO]; [msg setEditable: NO];
    [cv addSubview: msg];

    NSTextField *plbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(18, 56, 72, 20)] autorelease];
    [plbl setStringValue: PUNTAL(@"Password:", @"Password:")];
    [plbl setBezeled: NO]; [plbl setDrawsBackground: NO]; [plbl setEditable: NO];
    [cv addSubview: plbl];

    passField = [[[NSSecureTextField alloc] initWithFrame: NSMakeRect(94, 54, w - 114, 24)] autorelease];
    [passField setTarget: self]; [passField setAction: @selector(onAuth:)];
    [cv addSubview: passField];

    NSButton *bCancel = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 208, 14, 86, 26)] autorelease];
    [bCancel setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [bCancel setKeyEquivalent: @"\033"];
    [bCancel setTarget: self]; [bCancel setAction: @selector(onCancel:)];
    [cv addSubview: bCancel];

    NSButton *bAuth = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 114, 14, 96, 26)] autorelease];
    [bAuth setTitle: PUNTAL(@"Authenticate", @"Authenticate")];
    [bAuth setKeyEquivalent: @"\r"];
    [bAuth setTarget: self]; [bAuth setAction: @selector(onAuth:)];
    [cv addSubview: bAuth];

    [NSApp activateIgnoringOtherApps: YES];
    [win makeKeyAndOrderFront: nil];
    [win makeFirstResponder: passField];
}

@end

int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaAuth");
    [NSApplication sharedApplication];
    NSString *prompt = (argc > 1) ? [NSString stringWithUTF8String: argv[1]] : nil;
    PuntaAskPassController *ctrl = [[PuntaAskPassController alloc] initWithPrompt: prompt];
    [NSApp setDelegate: ctrl];
    [NSApp run];

    int rc = 1;
    if ([ctrl accepted]) {
        printf("%s\n", [[ctrl password] UTF8String]);
        fflush(stdout);
        rc = 0;
    }
    [ctrl release];
    [pool release];
    return rc;
}
