#import <PuntaKit/PuntaSDK.h>

@interface HelloPuntaController : NSObject <NSApplicationDelegate>
{
    NSWindow *win;
    PuntaStatusBarView *statusBar;
}
@end

@implementation HelloPuntaController

- (void) applicationDidFinishLaunching: (NSNotification *)notif
{
    win = puntaStandardWindow(@"HelloPunta", 520.0, 300.0);
    NSView *cv = [win contentView];
    CGFloat w = [cv bounds].size.width;
    CGFloat h = [cv bounds].size.height;

    /* Standard 36 px Flat-Platinum Toolbar */
    PuntaToolbarView *bar = puntaMakeToolbar(NSMakeRect(0, h - PUNTA_TOOLBAR_HEIGHT, w, PUNTA_TOOLBAR_HEIGHT));
    [cv addSubview: bar];
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(8, 5, 26, 26), @"open", PUNTAL(@"Open...", @"Open..."), self, @selector(onOpenFile:))];
    [bar addSubview: puntaToolbarSeparator(38)];
    [bar addSubview: puntaToolbarPrimaryButton(NSMakeRect(46, 5, 118, 26), @"info", PUNTAL(@"Notification", @"Notification"), PUNTAL(@"Notification", @"Notification"), self, @selector(onToast:))];

    NSTextField *title = [[[NSTextField alloc] initWithFrame: NSMakeRect(24, h * 0.5 + 4, w - 48, 30)] autorelease];
    [title setStringValue: @"Punta OS Native SDK Demo"];
    [title setAlignment: NSCenterTextAlignment];
    [title setFont: [NSFont boldSystemFontOfSize: 16.0]];
    [title setBezeled: NO]; [title setDrawsBackground: NO]; [title setEditable: NO];
    [title setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: title];

    NSTextField *sub = [[[NSTextField alloc] initWithFrame: NSMakeRect(24, h * 0.5 - 24, w - 48, 22)] autorelease];
    [sub setStringValue: @"Built with PuntaKit / PuntaSDK.h (Flat-Platinum UI)"];
    [sub setAlignment: NSCenterTextAlignment];
    [sub setTextColor: [NSColor colorWithCalibratedRed: 0.36 green: 0.36 blue: 0.42 alpha: 1.0]];
    [sub setBezeled: NO]; [sub setDrawsBackground: NO]; [sub setEditable: NO];
    [sub setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: sub];

    /* Standard 24 px Status Bar with Hover Tooltip */
    statusBar = puntaMakeStatusBar(NSMakeRect(0, 0, w, PUNTA_STATUSBAR_HEIGHT));
    [statusBar setLeftText: @"Ready" tooltip: nil];
    [cv addSubview: statusBar];

    [win makeKeyAndOrderFront: nil];
}

- (void) onToast: (id)sender
{
    puntaNotify(@"HelloPunta", @"Punta SDK notification test succeeded.");
}

- (void) _doOpenModal
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
        NSString *p = [[op filenames] objectAtIndex: 0];
        [statusBar setLeftText: [p lastPathComponent] tooltip: p];
    }
}

- (void) onOpenFile: (id)sender
{
    [self performSelector: @selector(_doOpenModal) withObject: nil afterDelay: 0.01];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app
{
    return YES;
}

@end

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    HelloPuntaController *ctrl = [[HelloPuntaController alloc] init];
    int rc = puntaRunApp(ctrl, @"HelloPunta");
    [ctrl release];
    [pool release];
    return rc;
}
