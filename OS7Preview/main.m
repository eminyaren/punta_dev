#import <AppKit/AppKit.h>
#import "../OS7Kit/OS7Kit.h"
#include <signal.h>
#include <execinfo.h>
#include <unistd.h>

static void os7_prev_segv(int sig)
{
    void *arr[24];
    int n = backtrace(arr, 24);
    backtrace_symbols_fd(arr, n, STDERR_FILENO);
    _exit(1);
}

@interface OS7PrevSymButton : NSButton
{
    NSString *_sym;
    BOOL _pressed;
}
- (void) setSymbolName: (NSString *)s;
@end

@implementation OS7PrevSymButton
- (void) dealloc { [_sym release]; [super dealloc]; }
- (void) setSymbolName: (NSString *)s { [_sym autorelease]; _sym = [s copy]; [self setNeedsDisplay: YES]; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    if (_pressed) {
        [[NSColor colorWithCalibratedWhite: 0.80 alpha: 1.0] setFill];
        NSRectFill(NSInsetRect(b, 1, 1));
    }
    NSColor *fg = [NSColor colorWithCalibratedWhite: 0.16 alpha: 1.0];
    [fg setStroke];
    [fg setFill];
    CGFloat cx = NSMidX(b), cy = NSMidY(b);
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p setLineWidth: 1.6];

    if ([_sym isEqualToString: @"open"]) {
        [[NSColor colorWithCalibratedRed: 0.36 green: 0.58 blue: 0.82 alpha: 1.0] setFill];
        NSRectFill(NSMakeRect(cx - 8, cy + 3, 6, 3));
        [[NSColor colorWithCalibratedRed: 0.46 green: 0.67 blue: 0.89 alpha: 1.0] setFill];
        NSRectFill(NSMakeRect(cx - 8, cy - 6, 16, 10));
        [[NSColor colorWithCalibratedRed: 0.25 green: 0.42 blue: 0.62 alpha: 1.0] setStroke];
        [NSBezierPath strokeRect: NSMakeRect(cx - 8, cy - 6, 16, 10)];
    } else if ([_sym isEqualToString: @"prev"]) {
        [p moveToPoint: NSMakePoint(cx + 3, cy + 5)];
        [p lineToPoint: NSMakePoint(cx - 4, cy)];
        [p lineToPoint: NSMakePoint(cx + 3, cy - 5)];
        [p stroke];
    } else if ([_sym isEqualToString: @"next"]) {
        [p moveToPoint: NSMakePoint(cx - 3, cy + 5)];
        [p lineToPoint: NSMakePoint(cx + 4, cy)];
        [p lineToPoint: NSMakePoint(cx - 3, cy - 5)];
        [p stroke];
    } else if ([_sym isEqualToString: @"zout"]) {
        [p appendBezierPathWithOvalInRect: NSMakeRect(cx - 6, cy - 4, 10, 10)];
        [p moveToPoint: NSMakePoint(cx + 2, cy - 2)];
        [p lineToPoint: NSMakePoint(cx + 7, cy - 7)];
        [p moveToPoint: NSMakePoint(cx - 4, cy + 1)];
        [p lineToPoint: NSMakePoint(cx + 2, cy + 1)];
        [p stroke];
    } else if ([_sym isEqualToString: @"zin"]) {
        [p appendBezierPathWithOvalInRect: NSMakeRect(cx - 6, cy - 4, 10, 10)];
        [p moveToPoint: NSMakePoint(cx + 2, cy - 2)];
        [p lineToPoint: NSMakePoint(cx + 7, cy - 7)];
        [p moveToPoint: NSMakePoint(cx - 4, cy + 1)];
        [p lineToPoint: NSMakePoint(cx + 2, cy + 1)];
        [p moveToPoint: NSMakePoint(cx - 1, cy - 2)];
        [p lineToPoint: NSMakePoint(cx - 1, cy + 4)];
        [p stroke];
    } else if ([_sym isEqualToString: @"fit"]) {
        [p moveToPoint: NSMakePoint(cx - 6, cy + 2)]; [p lineToPoint: NSMakePoint(cx - 6, cy + 6)]; [p lineToPoint: NSMakePoint(cx - 2, cy + 6)];
        [p moveToPoint: NSMakePoint(cx + 2, cy + 6)]; [p lineToPoint: NSMakePoint(cx + 6, cy + 6)]; [p lineToPoint: NSMakePoint(cx + 6, cy + 2)];
        [p moveToPoint: NSMakePoint(cx + 6, cy - 2)]; [p lineToPoint: NSMakePoint(cx + 6, cy - 6)]; [p lineToPoint: NSMakePoint(cx + 2, cy - 6)];
        [p moveToPoint: NSMakePoint(cx - 2, cy - 6)]; [p lineToPoint: NSMakePoint(cx - 6, cy - 6)]; [p lineToPoint: NSMakePoint(cx - 6, cy - 2)];
        [p stroke];
    } else if ([_sym isEqualToString: @"1to1"]) {
        NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 10.0], NSFontAttributeName, fg, NSForegroundColorAttributeName, nil];
        [@"1:1" drawAtPoint: NSMakePoint(cx - 8, cy - 6) withAttributes: a];
    } else if ([_sym isEqualToString: @"rotl"]) {
        [p appendBezierPathWithArcWithCenter: NSMakePoint(cx, cy) radius: 6 startAngle: 0 endAngle: 250 clockwise: NO];
        [p stroke];
        NSBezierPath *ar = [NSBezierPath bezierPath];
        [ar moveToPoint: NSMakePoint(cx - 7, cy + 1)];
        [ar lineToPoint: NSMakePoint(cx - 4, cy - 4)];
        [ar lineToPoint: NSMakePoint(cx - 1, cy + 1)];
        [ar closePath]; [ar fill];
    } else if ([_sym isEqualToString: @"rotr"]) {
        [p appendBezierPathWithArcWithCenter: NSMakePoint(cx, cy) radius: 6 startAngle: 180 endAngle: -70 clockwise: YES];
        [p stroke];
        NSBezierPath *ar = [NSBezierPath bezierPath];
        [ar moveToPoint: NSMakePoint(cx + 7, cy + 1)];
        [ar lineToPoint: NSMakePoint(cx + 4, cy - 4)];
        [ar lineToPoint: NSMakePoint(cx + 1, cy + 1)];
        [ar closePath]; [ar fill];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    _pressed = YES; [self setNeedsDisplay: YES];
    NSEvent *n = nil;
    while ((n = [[self window] nextEventMatchingMask: NSLeftMouseUpMask | NSLeftMouseDraggedMask])) {
        if ([n type] == NSLeftMouseUp) break;
    }
    _pressed = NO; [self setNeedsDisplay: YES];
    if (NSPointInRect([self convertPoint: [n locationInWindow] fromView: nil], [self bounds])) {
        [self sendAction: [self action] to: [self target]];
    }
}
@end

@interface OS7PreviewCanvas : NSView
{
    NSImage *image;
    CGFloat zoom;
    NSInteger rotationDeg;
}
- (void) setImage: (NSImage *)img;
- (NSImage *) image;
- (void) setZoom: (CGFloat)z;
- (CGFloat) zoom;
- (void) setRotationDeg: (NSInteger)deg;
- (NSInteger) rotationDeg;
@end

@implementation OS7PreviewCanvas
- (void) dealloc { [image release]; [super dealloc]; }

- (void) setImage: (NSImage *)img
{
    [image autorelease];
    image = [img retain];
    if (image) [image setCacheMode: NSImageCacheNever];
    [self setNeedsDisplay: YES];
}
- (NSImage *) image { return image; }
- (void) setZoom: (CGFloat)z { zoom = z; [self setNeedsDisplay: YES]; }
- (CGFloat) zoom { return zoom; }
- (void) setRotationDeg: (NSInteger)deg { rotationDeg = (deg % 360 + 360) % 360; [self setNeedsDisplay: YES]; }
- (NSInteger) rotationDeg { return rotationDeg; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedWhite: 0.90 alpha: 1.0] setFill];
    NSRectFill(b);
    if (!image) return;

    NSSize sz = [image size];
    CGFloat dw = sz.width * zoom;
    CGFloat dh = sz.height * zoom;

    NSGraphicsContext *ctx = [NSGraphicsContext currentContext];
    [ctx saveGraphicsState];
    NSAffineTransform *xf = [NSAffineTransform transform];
    [xf translateXBy: NSMidX(b) yBy: NSMidY(b)];
    if (rotationDeg != 0) [xf rotateByDegrees: (CGFloat)rotationDeg];
    [xf concat];

    NSRect dst = NSMakeRect(-dw * 0.5, -dh * 0.5, dw, dh);
    [image drawInRect: dst fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
    [ctx restoreGraphicsState];
}

- (void) rightMouseDown: (NSEvent *)ev
{
    id del = [[self window] delegate];
    if (!del) return;
    NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Preview"] autorelease];
    [[m addItemWithTitle: @"Zoom In" action: @selector(onZoomIn:) keyEquivalent: @""] setTarget: del];
    [[m addItemWithTitle: @"Zoom Out" action: @selector(onZoomOut:) keyEquivalent: @""] setTarget: del];
    [[m addItemWithTitle: @"Actual Size" action: @selector(onActualSize:) keyEquivalent: @""] setTarget: del];
    [m addItem: [NSMenuItem separatorItem]];
    [[m addItemWithTitle: @"Rotate Left" action: @selector(onRotateLeft:) keyEquivalent: @""] setTarget: del];
    [[m addItemWithTitle: @"Rotate Right" action: @selector(onRotateRight:) keyEquivalent: @""] setTarget: del];
    [NSMenu popUpContextMenu: m withEvent: ev forView: self];
}
@end

@interface OS7PreviewController : NSObject
{
    NSWindow *window;
    NSScrollView *scrollView;
    OS7PreviewCanvas *canvas;
    NSTextField *statusLabel;
    NSMutableArray *siblings;
    NSInteger currentIdx;
    NSString *currentPath;
}
- (void) openFileAtPath: (NSString *)path;
@end

@implementation OS7PreviewController

- (void) dealloc
{
    [siblings release];
    [currentPath release];
    [window release];
    [super dealloc];
}

- (void) _updateLayout
{
    NSImage *img = [canvas image];
    if (!img) {
        [statusLabel setStringValue: @"No image loaded"];
        return;
    }
    NSSize sz = [img size];
    CGFloat z = [canvas zoom];
    NSInteger deg = [canvas rotationDeg];
    BOOL swapped = (deg == 90 || deg == 270);
    CGFloat w = (swapped ? sz.height : sz.width) * z;
    CGFloat h = (swapped ? sz.width : sz.height) * z;
    NSSize vis = [scrollView contentSize];
    if (w < vis.width) w = vis.width;
    if (h < vis.height) h = vis.height;
    [canvas setFrame: NSMakeRect(0, 0, w, h)];
    [canvas setNeedsDisplay: YES];

    [statusLabel setStringValue: [NSString stringWithFormat:
        @"%@   —   %.0f × %.0f px   —   %.0f%%   (%ld / %lu)",
        currentPath ? [currentPath lastPathComponent] : @"",
        sz.width, sz.height, z * 100.0,
        (long)(currentIdx >= 0 ? currentIdx + 1 : 1),
        (unsigned long)([siblings count] > 0 ? [siblings count] : 1)]];
}

- (void) _scanSiblingsForPath: (NSString *)path
{
    [siblings removeAllObjects];
    currentIdx = -1;
    if (!path) return;
    NSString *dir = [path stringByDeletingLastPathComponent];
    NSArray *items = [[NSFileManager defaultManager] contentsOfDirectoryAtPath: dir error: NULL];
    NSSet *exts = [NSSet setWithObjects: @"png", @"jpg", @"jpeg", @"gif", @"tiff", @"tif", @"bmp", @"webp", nil];
    NSArray *sorted = [items sortedArrayUsingSelector: @selector(localizedCaseInsensitiveCompare:)];
    NSUInteger i;
    for (i = 0; i < [sorted count]; i++) {
        NSString *fn = [sorted objectAtIndex: i];
        if ([exts containsObject: [[fn pathExtension] lowercaseString]]) {
            NSString *full = [dir stringByAppendingPathComponent: fn];
            [siblings addObject: full];
            if ([full isEqualToString: path]) {
                currentIdx = (NSInteger)([siblings count] - 1);
            }
        }
    }
}

- (void) openFileAtPath: (NSString *)path
{
    if (!path || ![[NSFileManager defaultManager] fileExistsAtPath: path]) return;
    NSImage *img = [[[NSImage alloc] initWithContentsOfFile: path] autorelease];
    if (!img) return;

    [currentPath autorelease];
    currentPath = [path copy];
    [self _scanSiblingsForPath: path];

    [canvas setImage: img];
    [canvas setRotationDeg: 0];
    [window setTitle: [NSString stringWithFormat: @"%@ — %@", [path lastPathComponent], OS7L(@"Preview", @"Preview")]];
    [self onFit: nil];
    [window makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];
}

- (void) _doOpenModal
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setAllowsMultipleSelection: NO];
    [op setCanChooseFiles: YES];
    [op setCanChooseDirectories: NO];
    NSArray *types = [NSArray arrayWithObjects: @"png", @"jpg", @"jpeg", @"gif", @"tiff", @"tif", @"bmp", @"webp", nil];
    NSString *dir = currentPath ? [currentPath stringByDeletingLastPathComponent] : NSHomeDirectory();
    if ([op runModalForDirectory: dir file: nil types: types] == NSOKButton && [[op filenames] count] > 0) {
        [self openFileAtPath: [[op filenames] objectAtIndex: 0]];
    }
}

- (void) onOpen: (id)sender
{
    [self performSelector: @selector(_doOpenModal) withObject: nil afterDelay: 0.01];
}

- (void) onPrev: (id)sender
{
    if ([siblings count] < 2 || currentIdx < 0) return;
    NSInteger next = (currentIdx - 1 + (NSInteger)[siblings count]) % (NSInteger)[siblings count];
    [self openFileAtPath: [siblings objectAtIndex: (NSUInteger)next]];
}

- (void) onNext: (id)sender
{
    if ([siblings count] < 2 || currentIdx < 0) return;
    NSInteger next = (currentIdx + 1) % (NSInteger)[siblings count];
    [self openFileAtPath: [siblings objectAtIndex: (NSUInteger)next]];
}

- (void) onZoomIn: (id)sender
{
    CGFloat z = [canvas zoom] * 1.25;
    if (z > 8.0) z = 8.0;
    [canvas setZoom: z];
    [self _updateLayout];
}

- (void) onZoomOut: (id)sender
{
    CGFloat z = [canvas zoom] / 1.25;
    if (z < 0.1) z = 0.1;
    [canvas setZoom: z];
    [self _updateLayout];
}

- (void) onActualSize: (id)sender
{
    [canvas setZoom: 1.0];
    [self _updateLayout];
}

- (void) onFit: (id)sender
{
    NSImage *img = [canvas image];
    if (!img) return;
    NSSize sz = [img size];
    NSSize vis = [scrollView contentSize];
    if (sz.width <= 0 || sz.height <= 0) return;
    CGFloat z = MIN((vis.width - 16.0) / sz.width, (vis.height - 16.0) / sz.height);
    if (z > 1.0) z = 1.0;
    if (z < 0.1) z = 0.1;
    [canvas setZoom: z];
    [self _updateLayout];
}

- (void) onRotateLeft: (id)sender
{
    [canvas setRotationDeg: [canvas rotationDeg] + 90];
    [self _updateLayout];
}

- (void) onRotateRight: (id)sender
{
    [canvas setRotationDeg: [canvas rotationDeg] - 90];
    [self _updateLayout];
}

- (void) onPrint: (id)sender
{
    if (!currentPath || [currentPath length] == 0) return;
    NSMutableArray *printers = [NSMutableArray array];
    FILE *fp = popen("lpstat -p 2>/dev/null | awk '{print $2}'", "r");
    if (fp) {
        char line[256];
        while (fgets(line, sizeof(line), fp)) {
            NSString *p = [[NSString stringWithUTF8String: line]
                           stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([p length] > 0) [printers addObject: p];
        }
        pclose(fp);
    }
    if ([printers count] == 0) {
        NSRunAlertPanel(OS7L(@"Print (CUPS)", @"Print (CUPS)"),
                        OS7L(@"No CUPS printers found. Configure a printer in CUPS (http://localhost:631) first.", @"No CUPS printers found. Configure a printer in CUPS (http://localhost:631) first."),
                        OS7L(@"OK", @"OK"), nil, nil);
        return;
    }
    NSAlert *al = [NSAlert alertWithMessageText: OS7L(@"Print Image", @"Print Image")
                                  defaultButton: OS7L(@"Print", @"Print")
                                alternateButton: OS7L(@"Cancel", @"Cancel")
                                    otherButton: nil
                      informativeTextWithFormat: @"%@", OS7L(@"Select CUPS printer:", @"Select CUPS printer:")];
    NSPopUpButton *pop = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(0, 0, 260, 26) pullsDown: NO] autorelease];
    [pop addItemsWithTitles: printers];
    [al setAccessoryView: pop];
    if ([al runModal] != NSAlertDefaultReturn) return;

    NSString *pr = [pop titleOfSelectedItem];
    NSString *logPath = [os7RuntimeDir() stringByAppendingPathComponent: @"print.log"];
    NSString *cmd = [NSString stringWithFormat: @"lp -d %@ -- %@ >%@ 2>&1",
        os7ShellQuote(pr), os7ShellQuote(currentPath), os7ShellQuote(logPath)];
    if (system([cmd UTF8String]) != 0) {
        NSString *err = [NSString stringWithContentsOfFile: logPath encoding: NSUTF8StringEncoding error: nil];
        NSRunAlertPanel(OS7L(@"Print Error", @"Print Error"), @"%@", OS7L(@"OK", @"OK"), nil, nil, (err ? err : OS7L(@"lp failed.", @"lp failed.")));
    }
}

- (void) windowDidResize: (NSNotification *)note
{
    [self _updateLayout];
}

- (void) applicationDidFinishLaunching: (NSNotification *)note
{
    siblings = [[NSMutableArray alloc] init];
    currentIdx = -1;

    window = [[NSWindow alloc] initWithContentRect: NSMakeRect(120, 100, 760, 540)
                                         styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                                           backing: NSBackingStoreBuffered
                                             defer: NO];
    [window setReleasedWhenClosed: NO];
    [window setTitle: OS7L(@"Preview", @"Preview")];
    [window setDelegate: (id<NSWindowDelegate>)self];

    NSView *cv = [window contentView];
    NSView *bar = [[[NSView alloc] initWithFrame: NSMakeRect(0, 502, 760, 38)] autorelease];
    [bar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: bar];

    CGFloat x = 10.0;
    NSButton *openBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(x, 6, 70, 26)] autorelease];
    [openBtn setTitle: @"Open..."];
    [openBtn setTarget: self]; [openBtn setAction: @selector(onOpen:)];
    [bar addSubview: openBtn];
    x += 76.0;

    OS7PrevSymButton *prevBtn = [[[OS7PrevSymButton alloc] initWithFrame: NSMakeRect(x, 6, 28, 26)] autorelease];
    [prevBtn setSymbolName: @"prev"];
    [prevBtn setToolTip: @"Previous Image"];
    [prevBtn setTarget: self]; [prevBtn setAction: @selector(onPrev:)];
    [bar addSubview: prevBtn];
    x += 32.0;

    OS7PrevSymButton *nextBtn = [[[OS7PrevSymButton alloc] initWithFrame: NSMakeRect(x, 6, 28, 26)] autorelease];
    [nextBtn setSymbolName: @"next"];
    [nextBtn setToolTip: @"Next Image"];
    [nextBtn setTarget: self]; [nextBtn setAction: @selector(onNext:)];
    [bar addSubview: nextBtn];
    x += 38.0;

    NSArray *btns = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"-",      @"onZoomOut:",     [NSNumber numberWithDouble: 34], nil],
        [NSArray arrayWithObjects: @"100%",   @"onActualSize:",  [NSNumber numberWithDouble: 52], nil],
        [NSArray arrayWithObjects: @"Fit",    @"onFit:",         [NSNumber numberWithDouble: 46], nil],
        [NSArray arrayWithObjects: @"+",      @"onZoomIn:",      [NSNumber numberWithDouble: 34], nil],
        [NSArray arrayWithObjects: @"Rot L",  @"onRotateLeft:",  [NSNumber numberWithDouble: 54], nil],
        [NSArray arrayWithObjects: @"Rot R",  @"onRotateRight:", [NSNumber numberWithDouble: 54], nil],
        nil];
    NSUInteger i;
    for (i = 0; i < [btns count]; i++) {
        NSArray *b = [btns objectAtIndex: i];
        CGFloat w = [[b objectAtIndex: 2] doubleValue];
        NSButton *btn = [[[NSButton alloc] initWithFrame: NSMakeRect(x, 6, w, 26)] autorelease];
        [btn setTitle: [b objectAtIndex: 0]];
        [btn setTarget: self];
        [btn setAction: NSSelectorFromString([b objectAtIndex: 1])];
        [bar addSubview: btn];
        x += w + 6.0;
    }

    scrollView = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 24, 760, 478)] autorelease];
    [scrollView setHasVerticalScroller: YES];
    [scrollView setHasHorizontalScroller: YES];
    [scrollView setAutohidesScrollers: YES];
    [scrollView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    canvas = [[[OS7PreviewCanvas alloc] initWithFrame: NSMakeRect(0, 0, 760, 478)] autorelease];
    [scrollView setDocumentView: canvas];
    [cv addSubview: scrollView];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(10, 4, 740, 16)] autorelease];
    [statusLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    [statusLabel setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
    [cv addSubview: statusLabel];

    [window makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];

    NSArray *args = [[NSProcessInfo processInfo] arguments];
    for (i = 1; i < [args count]; i++) {
        NSString *a = [args objectAtIndex: i];
        if (![a hasPrefix: @"-"] && [[NSFileManager defaultManager] fileExistsAtPath: a]) {
            [self openFileAtPath: a];
            break;
        }
    }
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    [self openFileAtPath: filename];
    return YES;
}

- (void) actionNewWindow: (id)sender
{
    if (window) {
        [NSApp activateIgnoringOtherApps: YES];
        [window makeKeyAndOrderFront: nil];
    }
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app { return NO; }
@end

int main(int argc, const char **argv)
{
    signal(SIGSEGV, os7_prev_segv);
    signal(SIGABRT, os7_prev_segv);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    os7InstallCrashLogger(@"OS7Preview");
    NSApplication *app = [NSApplication sharedApplication];

    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"MainMenu"] autorelease];
    NSMenuItem *appItem = [[[NSMenuItem alloc] initWithTitle: @"OS7Preview" action: NULL keyEquivalent: @""] autorelease];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"OS7Preview"] autorelease];
    [appMenu addItemWithTitle: @"Open..." action: @selector(onOpen:) keyEquivalent: @"o"];
    [appMenu addItemWithTitle: @"Print..." action: @selector(onPrint:) keyEquivalent: @"p"];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: OS7L(@"QuitAppFmt", @"Quit %@"), OS7L(@"Preview", @"Preview")] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];
    [mainMenu addItem: appItem];
    [app setMainMenu: mainMenu];

    OS7PreviewController *ctrl = [[OS7PreviewController alloc] init];
    [app setDelegate: (id<NSApplicationDelegate>)ctrl];
    [app run];
    [ctrl release];
    [pool release];
    return 0;
}
