#import <PuntaKit/PuntaSDK.h>

@interface HelloPuntaController : NSObject <NSApplicationDelegate>
{
    NSWindow *win;
    NSTextField *statusLabel;
}
@end

@implementation HelloPuntaController

- (void) applicationDidFinishLaunching: (NSNotification *)notif
{
    win = puntaStandardWindow(@"HelloPunta", 480.0, 280.0);
    NSView *cv = [win contentView];

    NSTextField *title = [[[NSTextField alloc] initWithFrame: NSMakeRect(24, 190, 432, 34)] autorelease];
    [title setStringValue: @"Punta OS Native SDK Demo"];
    [title setAlignment: NSCenterTextAlignment];
    [title setFont: [NSFont boldSystemFontOfSize: 16.0]];
    [title setBezeled: NO]; [title setDrawsBackground: NO]; [title setEditable: NO];
    [title setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: title];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(24, 146, 432, 24)] autorelease];
    [statusLabel setStringValue: @"Built with PuntaKit / PuntaSDK.h"];
    [statusLabel setAlignment: NSCenterTextAlignment];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    [statusLabel setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: statusLabel];

    NSButton *toastBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(76, 76, 150, 30)] autorelease];
    [toastBtn setTitle: @"Notification"];
    [toastBtn setTarget: self]; [toastBtn setAction: @selector(onToast:)];
    [cv addSubview: toastBtn];

    NSButton *openBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(254, 76, 150, 30)] autorelease];
    [openBtn setTitle: PUNTAL(@"Open", @"Open")];
    [openBtn setTarget: self]; [openBtn setAction: @selector(onOpenFile:)];
    [cv addSubview: openBtn];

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
        [statusLabel setStringValue: [p lastPathComponent]];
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
