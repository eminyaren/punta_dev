#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import <math.h>
#include <signal.h>
#include <execinfo.h>
#include <unistd.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/cursorfont.h>

static void punta_shot_segv(int sig)
{
    void *arr[24];
    int n = backtrace(arr, 24);
    backtrace_symbols_fd(arr, n, STDERR_FILENO);
    _exit(1);
}

@interface PuntaShotSymButton : NSButton
{
    NSString *_sym;
    BOOL _pressed;
}
- (void) setSymbolName: (NSString *)s;
@end

@implementation PuntaShotSymButton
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
    [p setLineWidth: 1.5];

    if ([_sym isEqualToString: @"full"]) {
        [p appendBezierPathWithRect: NSMakeRect(cx - 8, cy - 4, 16, 11)];
        [p moveToPoint: NSMakePoint(cx - 4, cy - 7)]; [p lineToPoint: NSMakePoint(cx + 4, cy - 7)];
        [p moveToPoint: NSMakePoint(cx, cy - 4)]; [p lineToPoint: NSMakePoint(cx, cy - 7)];
        [p stroke];
    } else if ([_sym isEqualToString: @"region"]) {
        CGFloat dash[2] = {2.5, 2.0};
        [p setLineDash: dash count: 2 phase: 0];
        [p appendBezierPathWithRect: NSMakeRect(cx - 7, cy - 5, 14, 10)];
        [p stroke];
    } else if ([_sym isEqualToString: @"delay"]) {
        NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 10.5], NSFontAttributeName, fg, NSForegroundColorAttributeName, nil];
        [@"3s" drawAtPoint: NSMakePoint(cx - 6, cy - 6) withAttributes: a];
    } else if ([_sym isEqualToString: @"open"]) {
        [[NSColor colorWithCalibratedRed: 0.36 green: 0.58 blue: 0.82 alpha: 1.0] setFill];
        NSRectFill(NSMakeRect(cx - 8, cy + 3, 6, 3));
        [[NSColor colorWithCalibratedRed: 0.46 green: 0.67 blue: 0.89 alpha: 1.0] setFill];
        NSRectFill(NSMakeRect(cx - 8, cy - 6, 16, 10));
        [[NSColor colorWithCalibratedRed: 0.25 green: 0.42 blue: 0.62 alpha: 1.0] setStroke];
        [NSBezierPath strokeRect: NSMakeRect(cx - 8, cy - 6, 16, 10)];
    } else if ([_sym isEqualToString: @"undo"]) {
        [p appendBezierPathWithArcWithCenter: NSMakePoint(cx + 1, cy) radius: 5.5 startAngle: 0 endAngle: 230 clockwise: NO];
        [p stroke];
        NSBezierPath *ar = [NSBezierPath bezierPath];
        [ar moveToPoint: NSMakePoint(cx - 6, cy + 1)];
        [ar lineToPoint: NSMakePoint(cx - 3, cy - 4)];
        [ar lineToPoint: NSMakePoint(cx, cy + 1)];
        [ar closePath]; [ar fill];
    } else if ([_sym isEqualToString: @"clear"]) {
        [p moveToPoint: NSMakePoint(cx - 5, cy - 5)]; [p lineToPoint: NSMakePoint(cx + 5, cy + 5)];
        [p moveToPoint: NSMakePoint(cx + 5, cy - 5)]; [p lineToPoint: NSMakePoint(cx - 5, cy + 5)];
        [p stroke];
    } else if ([_sym isEqualToString: @"copy"]) {
        [p appendBezierPathWithRect: NSMakeRect(cx - 6, cy - 3, 8, 9)];
        [p appendBezierPathWithRect: NSMakeRect(cx - 2, cy - 6, 8, 9)];
        [p stroke];
    } else if ([_sym isEqualToString: @"save"]) {
        [p moveToPoint: NSMakePoint(cx, cy + 7)]; [p lineToPoint: NSMakePoint(cx, cy - 2)];
        [p moveToPoint: NSMakePoint(cx - 4, cy + 2)]; [p lineToPoint: NSMakePoint(cx, cy - 2)]; [p lineToPoint: NSMakePoint(cx + 4, cy + 2)];
        [p moveToPoint: NSMakePoint(cx - 7, cy - 3)]; [p lineToPoint: NSMakePoint(cx - 7, cy - 6)];
        [p lineToPoint: NSMakePoint(cx + 7, cy - 6)]; [p lineToPoint: NSMakePoint(cx + 7, cy - 3)];
        [p stroke];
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

typedef enum {
    PuntaToolPen = 0,
    PuntaToolRect,
    PuntaToolArrow,
    PuntaToolHighlight,
    PuntaToolText
} PuntaToolKind;

@interface PuntaAnnotItem : NSObject
{
@public
    PuntaToolKind kind;
    NSColor *color;
    NSMutableArray *points; /* NSValue of NSPoint in image coords */
    NSPoint p1;
    NSPoint p2;
    NSString *text;
}
@end

@implementation PuntaAnnotItem
- (id) init
{
    self = [super init];
    if (self) points = [[NSMutableArray alloc] init];
    return self;
}
- (void) dealloc
{
    [color release];
    [points release];
    [text release];
    [super dealloc];
}
@end

@interface PuntaAnnotCanvas : NSView
{
    NSImage *baseImage;
    NSMutableArray *items;
    PuntaAnnotItem *activeItem;
    PuntaToolKind currentTool;
    NSColor *currentColor;
    CGFloat scale;
    NSTextField *inlineField;
    NSPoint inlinePt;
}
- (void) setBaseImage: (NSImage *)img;
- (NSImage *) baseImage;
- (void) setTool: (PuntaToolKind)t;
- (void) setAnnotColor: (NSColor *)c;
- (void) undoLast;
- (void) clearAll;
- (NSUInteger) itemCount;
- (NSData *) renderedPNGData;
@end

@implementation PuntaAnnotCanvas
- (NSUInteger) itemCount { return [items count]; }
- (id) initWithFrame: (NSRect)f
{
    self = [super initWithFrame: f];
    if (self) {
        items = [[NSMutableArray alloc] init];
        currentColor = [[NSColor colorWithCalibratedRed: 0.88 green: 0.16 blue: 0.16 alpha: 1.0] retain];
        scale = 1.0;
    }
    return self;
}

- (void) dealloc
{
    [inlineField removeFromSuperview];
    [inlineField release];
    [baseImage release];
    [items release];
    [activeItem release];
    [currentColor release];
    [super dealloc];
}

- (void) setBaseImage: (NSImage *)img
{
    [baseImage autorelease];
    baseImage = [img retain];
    if (baseImage) [baseImage setCacheMode: NSImageCacheNever];
    [items removeAllObjects];
    [self setNeedsDisplay: YES];
}
- (NSImage *) baseImage { return baseImage; }
- (void) setTool: (PuntaToolKind)t { currentTool = t; }
- (void) setAnnotColor: (NSColor *)c { [currentColor autorelease]; currentColor = [c retain]; }

- (void) undoLast
{
    if ([items count] > 0) {
        [items removeLastObject];
        [self setNeedsDisplay: YES];
    }
}

- (void) clearAll
{
    [items removeAllObjects];
    [self setNeedsDisplay: YES];
}

- (void) _drawItem: (PuntaAnnotItem *)it
{
    if (!it || !it->color) return;
    if (it->kind == PuntaToolPen || it->kind == PuntaToolHighlight) {
        if ([it->points count] < 2) return;
        NSBezierPath *bp = [NSBezierPath bezierPath];
        [bp setLineCapStyle: NSRoundLineCapStyle];
        [bp setLineJoinStyle: NSRoundLineJoinStyle];
        if (it->kind == PuntaToolHighlight) {
            [[it->color colorWithAlphaComponent: 0.35] setStroke];
            [bp setLineWidth: 14.0];
        } else {
            [it->color setStroke];
            [bp setLineWidth: 3.0];
        }
        [bp moveToPoint: [[it->points objectAtIndex: 0] pointValue]];
        NSUInteger i;
        for (i = 1; i < [it->points count]; i++) {
            [bp lineToPoint: [[it->points objectAtIndex: i] pointValue]];
        }
        [bp stroke];
    } else if (it->kind == PuntaToolRect) {
        CGFloat x = MIN(it->p1.x, it->p2.x);
        CGFloat y = MIN(it->p1.y, it->p2.y);
        CGFloat w = fabs(it->p2.x - it->p1.x);
        CGFloat h = fabs(it->p2.y - it->p1.y);
        NSBezierPath *bp = [NSBezierPath bezierPathWithRect: NSMakeRect(x, y, w, h)];
        [bp setLineWidth: 3.0];
        [it->color setStroke];
        [bp stroke];
    } else if (it->kind == PuntaToolArrow) {
        [it->color setStroke];
        [it->color setFill];
        NSBezierPath *bp = [NSBezierPath bezierPath];
        [bp setLineWidth: 3.0];
        [bp moveToPoint: it->p1];
        [bp lineToPoint: it->p2];
        [bp stroke];

        double ang = atan2(it->p2.y - it->p1.y, it->p2.x - it->p1.x);
        double len = 14.0;
        NSPoint a1 = NSMakePoint(it->p2.x - len * cos(ang - 0.45), it->p2.y - len * sin(ang - 0.45));
        NSPoint a2 = NSMakePoint(it->p2.x - len * cos(ang + 0.45), it->p2.y - len * sin(ang + 0.45));
        NSBezierPath *head = [NSBezierPath bezierPath];
        [head moveToPoint: it->p2];
        [head lineToPoint: a1];
        [head lineToPoint: a2];
        [head closePath];
        [head fill];
    } else if (it->kind == PuntaToolText && it->text && [it->text length] > 0) {
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 15.0], NSFontAttributeName,
            it->color, NSForegroundColorAttributeName,
            nil];
        NSSize ts = [it->text sizeWithAttributes: attrs];
        NSRect bg = NSMakeRect(it->p1.x - 4, it->p1.y - 2, ts.width + 8, ts.height + 4);
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.85] setFill];
        NSRectFill(bg);
        [it->color setStroke];
        [NSBezierPath strokeRect: bg];
        [it->text drawAtPoint: it->p1 withAttributes: attrs];
    }
}

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedWhite: 0.88 alpha: 1.0] setFill];
    NSRectFill(b);
    if (!baseImage) return;

    NSSize sz = [baseImage size];
    [baseImage drawInRect: NSMakeRect(0, 0, sz.width, sz.height)
                 fromRect: NSZeroRect
                operation: NSCompositeSourceOver
                 fraction: 1.0];

    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        [self _drawItem: [items objectAtIndex: i]];
    }
    if (activeItem) [self _drawItem: activeItem];
}

- (void) onCommitInlineText: (id)sender
{
    if (!inlineField) return;
    NSString *txt = [[inlineField stringValue] stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([txt length] > 0) {
        PuntaAnnotItem *it = [[[PuntaAnnotItem alloc] init] autorelease];
        it->kind = PuntaToolText;
        it->color = [currentColor retain];
        it->p1 = inlinePt;
        it->text = [txt copy];
        [items addObject: it];
    }
    [inlineField removeFromSuperview];
    [inlineField release];
    inlineField = nil;
    [self setNeedsDisplay: YES];
}

- (void) mouseDown: (NSEvent *)ev
{
    if (!baseImage) return;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];

    if (currentTool == PuntaToolText) {
        if (inlineField) {
            [self onCommitInlineText: inlineField];
        }
        inlinePt = pt;
        inlineField = [[NSTextField alloc] initWithFrame: NSMakeRect(pt.x, pt.y - 12.0, 220.0, 24.0)];
        [inlineField setFont: [NSFont boldSystemFontOfSize: 14.0]];
        [inlineField setTextColor: currentColor];
        [inlineField setBackgroundColor: [NSColor whiteColor]];
        [inlineField setDrawsBackground: YES];
        [inlineField setBezeled: YES];
        [inlineField setTarget: self];
        [inlineField setAction: @selector(onCommitInlineText:)];
        [self addSubview: inlineField];
        [[self window] makeFirstResponder: inlineField];
        return;
    }

    [activeItem release];
    activeItem = [[PuntaAnnotItem alloc] init];
    activeItem->kind = currentTool;
    activeItem->color = [currentColor retain];
    activeItem->p1 = pt;
    activeItem->p2 = pt;
    [activeItem->points addObject: [NSValue valueWithPoint: pt]];
    [self setNeedsDisplay: YES];
}

- (void) mouseDragged: (NSEvent *)ev
{
    if (!activeItem) return;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    activeItem->p2 = pt;
    if (activeItem->kind == PuntaToolPen || activeItem->kind == PuntaToolHighlight) {
        [activeItem->points addObject: [NSValue valueWithPoint: pt]];
    }
    [self setNeedsDisplay: YES];
}

- (void) mouseUp: (NSEvent *)ev
{
    if (!activeItem) return;
    [items addObject: activeItem];
    [activeItem release];
    activeItem = nil;
    [self setNeedsDisplay: YES];
}

- (NSData *) renderedPNGData
{
    if (!baseImage) return nil;
    if (inlineField) [self onCommitInlineText: nil];
    NSBitmapImageRep *rep = [self bitmapImageRepForCachingDisplayInRect: [self bounds]];
    if (!rep) return nil;
    [self cacheDisplayInRect: [self bounds] toBitmapImageRep: rep];
    return [rep representationUsingType: NSPNGFileType properties: nil];
}
@end

@interface PuntaScreenshotController : NSObject
{
    NSWindow *window;
    NSScrollView *scrollView;
    PuntaAnnotCanvas *canvas;
    NSPopUpButton *toolPopup;
    NSPopUpButton *colorPopup;
    NSTextField *statusLabel;
    NSString *lastCapturePath;
    NSUInteger savedAnnotCount;
}
- (void) loadImageAtPath: (NSString *)path;
@end

@implementation PuntaScreenshotController
- (void) dealloc
{
    [lastCapturePath release];
    [window release];
    [super dealloc];
}

- (void) loadImageAtPath: (NSString *)path
{
    if (!path || ![[NSFileManager defaultManager] fileExistsAtPath: path]) return;
    NSImage *img = [[[NSImage alloc] initWithContentsOfFile: path] autorelease];
    if (!img) return;

    [lastCapturePath autorelease];
    lastCapturePath = [path copy];

    NSSize sz = [img size];
    [canvas setFrame: NSMakeRect(0, 0, sz.width, sz.height)];
    [canvas setBaseImage: img];
    savedAnnotCount = 0;
    [statusLabel setStringValue: [NSString stringWithFormat: @"%@ (%.0f × %.0f)", [path lastPathComponent], sz.width, sz.height]];
    [window makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];
}

static NSImage *puntaCaptureX11Rect(Display *xdpy, Window root, int rx, int ry, int rw, int rh)
{
    if (!xdpy || rw <= 0 || rh <= 0) return nil;
    XImage *xi = XGetImage(xdpy, root, rx, ry, (unsigned int)rw, (unsigned int)rh, AllPlanes, ZPixmap);
    if (!xi) return nil;

    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes: NULL
                      pixelsWide: rw
                      pixelsHigh: rh
                   bitsPerSample: 8
                 samplesPerPixel: 4
                        hasAlpha: YES
                        isPlanar: NO
                  colorSpaceName: NSCalibratedRGBColorSpace
                     bytesPerRow: rw * 4
                    bitsPerPixel: 32] autorelease];
    unsigned char *dst = [rep bitmapData];
    if (dst) {
        int x, y;
        for (y = 0; y < rh; y++) {
            for (x = 0; x < rw; x++) {
                unsigned long px = XGetPixel(xi, x, y);
                unsigned char *d = dst + (y * rw + x) * 4;
                d[0] = (unsigned char)((px >> 16) & 0xFF);
                d[1] = (unsigned char)((px >> 8) & 0xFF);
                d[2] = (unsigned char)(px & 0xFF);
                d[3] = 255;
            }
        }
    }
    XDestroyImage(xi);
    NSImage *im = [[[NSImage alloc] initWithSize: NSMakeSize(rw, rh)] autorelease];
    [im addRepresentation: rep];
    [im setCacheMode: NSImageCacheNever];
    return im;
}

- (void) _runCaptureMode: (NSString *)mode
{
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaRequestCapture"
                      object: (mode ? mode : @"full")];
    [NSApp terminate: nil];
}

- (void) onCaptureFull: (id)sender
{
    [self performSelector: @selector(_runCaptureMode:) withObject: @"full" afterDelay: 0.08];
}
- (void) onCaptureRegion: (id)sender
{
    [self performSelector: @selector(_runCaptureMode:) withObject: @"region" afterDelay: 0.08];
}
- (void) onCaptureDelay: (id)sender
{
    [self performSelector: @selector(_runCaptureMode:) withObject: @"delay" afterDelay: 0.08];
}

- (void) _doOpenModal
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setAllowsMultipleSelection: NO];
    [op setCanChooseFiles: YES];
    [op setCanChooseDirectories: NO];
    NSArray *types = [NSArray arrayWithObjects: @"png", @"jpg", @"jpeg", @"tiff", @"bmp", nil];
    if ([op runModalForDirectory: [NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"]
                            file: nil
                           types: types] == NSOKButton && [[op filenames] count] > 0) {
        [self loadImageAtPath: [[op filenames] objectAtIndex: 0]];
    }
}

- (void) onOpen: (id)sender
{
    [self performSelector: @selector(_doOpenModal) withObject: nil afterDelay: 0.01];
}

- (void) onChangeTool: (id)sender
{
    [canvas setTool: (PuntaToolKind)[toolPopup indexOfSelectedItem]];
}

- (void) onChangeColor: (id)sender
{
    NSInteger idx = [colorPopup indexOfSelectedItem];
    NSColor *c = [NSColor redColor];
    if (idx == 0) c = [NSColor colorWithCalibratedRed: 0.88 green: 0.16 blue: 0.16 alpha: 1.0];
    else if (idx == 1) c = [NSColor colorWithCalibratedRed: 0.16 green: 0.44 blue: 0.85 alpha: 1.0];
    else if (idx == 2) c = [NSColor colorWithCalibratedRed: 0.95 green: 0.80 blue: 0.10 alpha: 1.0];
    else if (idx == 3) c = [NSColor colorWithCalibratedRed: 0.16 green: 0.65 blue: 0.28 alpha: 1.0];
    else if (idx == 4) c = [NSColor blackColor];
    [canvas setAnnotColor: c];
}

- (void) onUndo: (id)sender  { [canvas undoLast]; }
- (void) onClear: (id)sender { [canvas clearAll]; }

- (void) onCopy: (id)sender
{
    NSData *png = [canvas renderedPNGData];
    if (!png) return;
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb declareTypes: [NSArray arrayWithObject: NSTIFFPboardType] owner: nil];
    NSImage *im = [[[NSImage alloc] initWithData: png] autorelease];
    if (im) [pb setData: [im TIFFRepresentation] forType: NSTIFFPboardType];
    [statusLabel setStringValue: PUNTAL(@"Copied annotated image to clipboard", @"Copied annotated image to clipboard")];
}

- (BOOL) _doSaveModal
{
    NSData *png = [canvas renderedPNGData];
    if (!png) {
        NSRunAlertPanel(PUNTAL(@"Save Failed", @"Save Failed"),
                        PUNTAL(@"Could not render screenshot image data.", @"Could not render screenshot image data."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return NO;
    }
    NSSavePanel *sp = [NSSavePanel savePanel];
    [sp setRequiredFileType: @"png"];
    if ([sp runModalForDirectory: [NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"]
                            file: @"Screenshot.png"] == NSOKButton) {
        NSString *dst = [sp filename];
        if (![png writeToFile: dst atomically: YES]) {
            NSRunAlertPanel(PUNTAL(@"Save Failed", @"Save Failed"),
                            PUNTAL(@"Could not write \"%@\". Check permissions and disk space.", @"Could not write \"%@\". Check permissions and disk space."),
                            PUNTAL(@"OK", @"OK"), nil, nil, [dst lastPathComponent]);
            [statusLabel setStringValue: PUNTAL(@"Save failed", @"Save failed")];
            return NO;
        }
        savedAnnotCount = [canvas itemCount];
        [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Saved: %@", @"Saved: %@"), [dst lastPathComponent]]];
        return YES;
    }
    return NO;
}

- (void) onSave: (id)sender
{
    [self performSelector: @selector(_doSaveModal) withObject: nil afterDelay: 0.01];
}

- (void) _onGracefulTerminate: (NSNotification *)n
{
    [NSApp activateIgnoringOtherApps: YES];
    [NSApp terminate: nil];
}

- (void) applicationDidFinishLaunching: (NSNotification *)note
{
    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onGracefulTerminate:)
               name: @"PuntaGracefulTerminate"
             object: nil];
    window = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 90, 840, 560)
                                         styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                                           backing: NSBackingStoreBuffered
                                             defer: NO];
    [window setTitle: PUNTAL(@"Screenshot", @"Screenshot")];
    [window setReleasedWhenClosed: NO];
    [window setDelegate: self];

    NSView *cv = [window contentView];
    NSView *bar = [[[NSView alloc] initWithFrame: NSMakeRect(0, 520, 840, 40)] autorelease];
    [bar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: bar];

    CGFloat x = 8.0;
    NSArray *capBtns = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"Full",    @"onCaptureFull:",   [NSNumber numberWithDouble: 48], nil],
        [NSArray arrayWithObjects: @"Region",  @"onCaptureRegion:", [NSNumber numberWithDouble: 60], nil],
        [NSArray arrayWithObjects: @"3s",      @"onCaptureDelay:",  [NSNumber numberWithDouble: 36], nil],
        [NSArray arrayWithObjects: @"Open...", @"onOpen:",          [NSNumber numberWithDouble: 62], nil],
        nil];
    NSUInteger i;
    for (i = 0; i < [capBtns count]; i++) {
        NSArray *b = [capBtns objectAtIndex: i];
        CGFloat w = [[b objectAtIndex: 2] doubleValue];
        NSButton *btn = [[[NSButton alloc] initWithFrame: NSMakeRect(x, 7, w, 26)] autorelease];
        [btn setTitle: [b objectAtIndex: 0]];
        [btn setTarget: self];
        [btn setAction: NSSelectorFromString([b objectAtIndex: 1])];
        [bar addSubview: btn];
        x += w + 5.0;
    }

    toolPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(x + 4, 7, 92, 26) pullsDown: NO] autorelease];
    [toolPopup addItemsWithTitles: [NSArray arrayWithObjects: @"Pen", @"Rect", @"Arrow", @"Highlight", @"Text Note", nil]];
    [toolPopup setTarget: self]; [toolPopup setAction: @selector(onChangeTool:)];
    [bar addSubview: toolPopup];
    x += 102.0;

    colorPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(x, 7, 76, 26) pullsDown: NO] autorelease];
    [colorPopup addItemsWithTitles: [NSArray arrayWithObjects: @"Red", @"Blue", @"Yellow", @"Green", @"Black", nil]];
    [colorPopup setTarget: self]; [colorPopup setAction: @selector(onChangeColor:)];
    [bar addSubview: colorPopup];
    x += 82.0;

    NSArray *actBtns = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"Undo",    @"onUndo:",  [NSNumber numberWithDouble: 52], nil],
        [NSArray arrayWithObjects: @"Clear",   @"onClear:", [NSNumber numberWithDouble: 52], nil],
        [NSArray arrayWithObjects: @"Copy",    @"onCopy:",  [NSNumber numberWithDouble: 52], nil],
        [NSArray arrayWithObjects: @"Save...", @"onSave:",  [NSNumber numberWithDouble: 64], nil],
        nil];
    for (i = 0; i < [actBtns count]; i++) {
        NSArray *b = [actBtns objectAtIndex: i];
        CGFloat w = [[b objectAtIndex: 2] doubleValue];
        NSButton *btn = [[[NSButton alloc] initWithFrame: NSMakeRect(x, 7, w, 26)] autorelease];
        [btn setTitle: [b objectAtIndex: 0]];
        [btn setTarget: self];
        [btn setAction: NSSelectorFromString([b objectAtIndex: 1])];
        [bar addSubview: btn];
        x += w + 5.0;
    }

    scrollView = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 24, 840, 496)] autorelease];
    [scrollView setHasVerticalScroller: YES];
    [scrollView setHasHorizontalScroller: YES];
    [scrollView setAutohidesScrollers: YES];
    [scrollView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    canvas = [[[PuntaAnnotCanvas alloc] initWithFrame: NSMakeRect(0, 0, 840, 496)] autorelease];
    [scrollView setDocumentView: canvas];
    [cv addSubview: scrollView];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(10, 4, 820, 16)] autorelease];
    [statusLabel setStringValue: PUNTAL(@"Choose Full, Region, 3s Delay, or Open an image to annotate.", @"Choose Full, Region, 3s Delay, or Open an image to annotate.")];
    [statusLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    [statusLabel setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
    [cv addSubview: statusLabel];

    [window makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];

    NSArray *args = [[NSProcessInfo processInfo] arguments];
    for (i = 1; i < [args count]; i++) {
        NSString *a = [args objectAtIndex: i];
        if ([a isEqualToString: @"--full"]) {
            [self performSelector: @selector(_runCaptureMode:) withObject: @"full" afterDelay: 0.15];
            break;
        } else if ([a isEqualToString: @"--region"]) {
            [self performSelector: @selector(_runCaptureMode:) withObject: @"region" afterDelay: 0.15];
            break;
        } else if ([a isEqualToString: @"--delay"]) {
            [self performSelector: @selector(_runCaptureMode:) withObject: @"delay" afterDelay: 0.15];
            break;
        } else if (![a hasPrefix: @"-"] && [[NSFileManager defaultManager] fileExistsAtPath: a]) {
            [self performSelector: @selector(loadImageAtPath:) withObject: a afterDelay: 0.10];
            break;
        }
    }
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    [self loadImageAtPath: filename];
    return YES;
}

- (BOOL) confirmClose
{
    if ([canvas itemCount] == savedAnnotCount || ![canvas renderedPNGData]) return YES;
    NSInteger r = NSRunAlertPanel(PUNTAL(@"Unsaved Screenshot", @"Unsaved Screenshot"),
                                  PUNTAL(@"Save changes to this screenshot before closing?", @"Save changes to this screenshot before closing?"),
                                  PUNTAL(@"Save", @"Save"),
                                  PUNTAL(@"Don't Save", @"Don't Save"),
                                  PUNTAL(@"Cancel", @"Cancel"));
    if (r == NSAlertDefaultReturn) return [self _doSaveModal];
    if (r == NSAlertAlternateReturn) return YES;
    return NO;
}

- (BOOL) windowShouldClose: (id)sender { return [self confirmClose]; }
- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)app
{
    return [self confirmClose] ? NSTerminateNow : NSTerminateCancel;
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
    signal(SIGSEGV, punta_shot_segv);
    signal(SIGABRT, punta_shot_segv);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaScreenshot");
    NSApplication *app = [NSApplication sharedApplication];

    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"MainMenu"] autorelease];
    NSMenuItem *appItem = [[[NSMenuItem alloc] initWithTitle: @"Screenshot" action: NULL keyEquivalent: @""] autorelease];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Screenshot"] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Full Screen", @"Full Screen") action: @selector(onCaptureFull:) keyEquivalent: @""];
    [appMenu addItemWithTitle: PUNTAL(@"Select Region...", @"Select Region...") action: @selector(onCaptureRegion:) keyEquivalent: @""];
    [appMenu addItemWithTitle: PUNTAL(@"Save...", @"Save...") action: @selector(onSave:) keyEquivalent: @"s"];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), PUNTAL(@"Screenshot", @"Screenshot")] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];
    [mainMenu addItem: appItem];
    [app setMainMenu: mainMenu];

    PuntaScreenshotController *ctrl = [[PuntaScreenshotController alloc] init];
    [app setDelegate: (id<NSApplicationDelegate>)ctrl];
    [app run];
    [ctrl release];
    [pool release];
    return 0;
}
