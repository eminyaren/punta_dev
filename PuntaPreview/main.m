#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaToolbar.h"
#include <signal.h>
#include <execinfo.h>
#include <unistd.h>

static void punta_prev_segv(int sig)
{
    void *arr[24];
    int n = backtrace(arr, 24);
    backtrace_symbols_fd(arr, n, STDERR_FILENO);
    _exit(1);
}

@interface PuntaPreviewCanvas : NSView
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

@implementation PuntaPreviewCanvas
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
    [[m addItemWithTitle: PUNTAL(@"Zoom In", @"Zoom In") action: @selector(onZoomIn:) keyEquivalent: @""] setTarget: del];
    [[m addItemWithTitle: PUNTAL(@"Zoom Out", @"Zoom Out") action: @selector(onZoomOut:) keyEquivalent: @""] setTarget: del];
    [[m addItemWithTitle: PUNTAL(@"Actual Size", @"Actual Size") action: @selector(onActualSize:) keyEquivalent: @""] setTarget: del];
    [m addItem: [NSMenuItem separatorItem]];
    [[m addItemWithTitle: PUNTAL(@"Rotate Left", @"Rotate Left") action: @selector(onRotateLeft:) keyEquivalent: @""] setTarget: del];
    [[m addItemWithTitle: PUNTAL(@"Rotate Right", @"Rotate Right") action: @selector(onRotateRight:) keyEquivalent: @""] setTarget: del];
    [NSMenu popUpContextMenu: m withEvent: ev forView: self];
}
@end

@interface PuntaPreviewController : NSObject
{
    NSWindow *window;
    NSScrollView *scrollView;
    PuntaPreviewCanvas *canvas;
    PuntaStatusBarView *statusBar;
    PuntaToolbarButton *fitBtn;
    NSMutableArray *siblings;
    NSInteger currentIdx;
    NSString *currentPath;
}
- (BOOL) openFileAtPath: (NSString *)path;
@end

@implementation PuntaPreviewController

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
        [statusBar setLeftText: PUNTAL(@"No image loaded", @"No image loaded") tooltip: nil];
        [statusBar setRightText: @""];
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

    NSString *fname = currentPath ? [currentPath lastPathComponent] : @"";
    [statusBar setLeftText: fname tooltip: currentPath ? currentPath : fname];
    [statusBar setRightText: [NSString stringWithFormat:
        @"%.0f × %.0f px · %.0f%%  (%ld / %lu)",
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

- (BOOL) openFileAtPath: (NSString *)path
{
    if (!path || ![[NSFileManager defaultManager] fileExistsAtPath: path]) return NO;
    NSImage *img = [[[NSImage alloc] initWithContentsOfFile: path] autorelease];
    if (!img) return NO;

    [currentPath autorelease];
    currentPath = [path copy];
    [self _scanSiblingsForPath: path];

    [canvas setImage: img];
    [canvas setRotationDeg: 0];
    [window setTitle: [NSString stringWithFormat: @"%@ — %@", [path lastPathComponent], PUNTAL(@"Preview", @"Preview")]];
    [self onFit: nil];
    [window makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];
    return YES;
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
    NSString *pr = puntaSelectCUPSPrinter(PUNTAL(@"Print Image", @"Print Image"));
    if (!pr || [pr length] == 0) return;

    NSString *logPath = puntaRuntimePath(@"print.log");
    NSString *cmd = logPath
        ? [NSString stringWithFormat: @"lp -d %@ -- %@ >%@ 2>&1",
           puntaShellQuote(pr), puntaShellQuote(currentPath), puntaShellQuote(logPath)]
        : [NSString stringWithFormat: @"lp -d %@ -- %@ >/dev/null 2>&1",
           puntaShellQuote(pr), puntaShellQuote(currentPath)];
    if (system([cmd UTF8String]) != 0) {
        NSString *err = logPath ? [NSString stringWithContentsOfFile: logPath encoding: NSUTF8StringEncoding error: nil] : nil;
        NSRunAlertPanel(PUNTAL(@"Print Error", @"Print Error"), @"%@", PUNTAL(@"OK", @"OK"), nil, nil, (err ? err : PUNTAL(@"lp failed.", @"lp failed.")));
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
    [window setTitle: PUNTAL(@"Preview", @"Preview")];
    [window setDelegate: (id<NSWindowDelegate>)self];

    NSView *cv = [window contentView];
    PuntaToolbarView *bar = puntaMakeToolbar(NSMakeRect(0, 540 - PUNTA_TOOLBAR_HEIGHT, 760, PUNTA_TOOLBAR_HEIGHT));
    [cv addSubview: bar];

    CGFloat x = 8.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"open", PUNTAL(@"Open Image...", @"Open Image..."), self, @selector(onOpen:))];
    x += 30.0;
    [bar addSubview: puntaToolbarSeparator(x)];
    x += 7.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"back", PUNTAL(@"Previous Image", @"Previous Image"), self, @selector(onPrev:))];
    x += 29.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"forward", PUNTAL(@"Next Image", @"Next Image"), self, @selector(onNext:))];
    x += 32.0;
    [bar addSubview: puntaToolbarSeparator(x)];
    x += 7.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"zoom-out", PUNTAL(@"Zoom Out", @"Zoom Out"), self, @selector(onZoomOut:))];
    x += 29.0;
    [bar addSubview: puntaToolbarSubtleButton(NSMakeRect(x, 5, 48, 26), @"100%", PUNTAL(@"Actual Size", @"Actual Size"), self, @selector(onActualSize:))];
    x += 51.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"zoom-in", PUNTAL(@"Zoom In", @"Zoom In"), self, @selector(onZoomIn:))];
    x += 29.0;
    fitBtn = puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"fit", PUNTAL(@"Fit to Window", @"Fit to Window"), self, @selector(onFit:));
    [bar addSubview: fitBtn];
    x += 32.0;
    [bar addSubview: puntaToolbarSeparator(x)];
    x += 7.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"rotate-left", PUNTAL(@"Rotate Left", @"Rotate Left"), self, @selector(onRotateLeft:))];
    x += 29.0;
    [bar addSubview: puntaToolbarIconButton(NSMakeRect(x, 5, 26, 26), @"rotate-right", PUNTAL(@"Rotate Right", @"Rotate Right"), self, @selector(onRotateRight:))];

    scrollView = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, PUNTA_STATUSBAR_HEIGHT, 760, 540 - PUNTA_TOOLBAR_HEIGHT - PUNTA_STATUSBAR_HEIGHT)] autorelease];
    [scrollView setHasVerticalScroller: YES];
    [scrollView setHasHorizontalScroller: YES];
    [scrollView setAutohidesScrollers: YES];
    [scrollView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    canvas = [[[PuntaPreviewCanvas alloc] initWithFrame: NSMakeRect(0, 0, 760, 540 - PUNTA_TOOLBAR_HEIGHT - PUNTA_STATUSBAR_HEIGHT)] autorelease];
    [scrollView setDocumentView: canvas];
    [cv addSubview: scrollView];

    statusBar = puntaMakeStatusBar(NSMakeRect(0, 0, 760, PUNTA_STATUSBAR_HEIGHT));
    [statusBar setLeftText: PUNTAL(@"No image loaded", @"No image loaded") tooltip: nil];
    [cv addSubview: statusBar];

    NSUInteger i;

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
    return [self openFileAtPath: filename];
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
    signal(SIGSEGV, punta_prev_segv);
    signal(SIGABRT, punta_prev_segv);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaPreview");
    NSApplication *app = [NSApplication sharedApplication];

    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"MainMenu"] autorelease];
    NSMenuItem *appItem = [[[NSMenuItem alloc] initWithTitle: @"Preview" action: NULL keyEquivalent: @""] autorelease];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Preview"] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Open...", @"Open...") action: @selector(onOpen:) keyEquivalent: @"o"];
    [appMenu addItemWithTitle: PUNTAL(@"Print...", @"Print...") action: @selector(onPrint:) keyEquivalent: @"p"];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), PUNTAL(@"Preview", @"Preview")] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];
    [mainMenu addItem: appItem];
    [app setMainMenu: mainMenu];

    PuntaPreviewController *ctrl = [[PuntaPreviewController alloc] init];
    [app setDelegate: (id<NSApplicationDelegate>)ctrl];
    [app run];
    [ctrl release];
    [pool release];
    return 0;
}
