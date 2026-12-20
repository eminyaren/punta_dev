#import "../../PuntaKit/PuntaLocalize.h"
#import <AppKit/AppKit.h>
#include <sys/stat.h>
#include <unistd.h>
#include <stdio.h>
#import <PreferencePanes/NSPreferencePane.h>

static NSString *capWp(NSString *cmd)
{
    NSTask *t = [[[NSTask alloc] init] autorelease];
    [t setLaunchPath: @"/bin/sh"];
    [t setArguments: [NSArray arrayWithObjects: @"-c", cmd, nil]];
    NSPipe *p = [NSPipe pipe];
    [t setStandardOutput: p];
    [t setStandardError: [NSPipe pipe]];
    @try {
        [t launch];
        NSData *d = [[p fileHandleForReading] readDataToEndOfFile];
        [t waitUntilExit];
        return [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
    } @catch (NSException *e) {
        return @"";
    }
}

static NSColor *colorFromHexWp(NSString *hex)
{
    if (!hex || ![hex hasPrefix: @"#"] || [hex length] != 7) {
        return [NSColor colorWithCalibratedRed: 0.29 green: 0.41 blue: 0.52 alpha: 1.0];
    }
    unsigned int r = 0, g = 0, b = 0;
    sscanf([hex UTF8String] + 1, "%02x%02x%02x", &r, &g, &b);
    return [NSColor colorWithCalibratedRed: r / 255.0 green: g / 255.0 blue: b / 255.0 alpha: 1.0];
}

static NSString *hexFromColorWp(NSColor *col)
{
    NSColor *rgb = [col colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
    if (!rgb) return @"#4a6984";
    int r = (int)round([rgb redComponent] * 255.0);
    int g = (int)round([rgb greenComponent] * 255.0);
    int b = (int)round([rgb blueComponent] * 255.0);
    if (r < 0) r = 0;
    if (r > 255) r = 255;
    if (g < 0) g = 0;
    if (g > 255) g = 255;
    if (b < 0) b = 0;
    if (b > 255) b = 255;
    return [NSString stringWithFormat: @"#%02x%02x%02x", r, g, b];
}

static NSString *defaultCustomPattern(void)
{
    /* Classic checkerboard-cross Mac OS 7 style 8x8 pattern */
    return @"10001000"
           @"01010101"
           @"00100010"
           @"01010101"
           @"10001000"
           @"01010101"
           @"00100010"
           @"01010101";
}

/* Clean flat Platinum button */
@interface PuntaWpFlatButton : NSButton
{
    BOOL _pressed;
}
@end

@implementation PuntaWpFlatButton
- (void) drawRect: (NSRect)dirty
{
    NSRect b = NSInsetRect([self bounds], 0.5, 0.5);
    CGFloat rad = 5.0;
    NSBezierPath *p = [NSBezierPath bezierPath];
    CGFloat minX = NSMinX(b), midX = NSMidX(b), maxX = NSMaxX(b);
    CGFloat minY = NSMinY(b), midY = NSMidY(b), maxY = NSMaxY(b);
    [p moveToPoint: NSMakePoint(minX, midY)];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(minX, maxY) toPoint: NSMakePoint(midX, maxY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(maxX, maxY) toPoint: NSMakePoint(maxX, midY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(maxX, minY) toPoint: NSMakePoint(midX, minY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(minX, minY) toPoint: NSMakePoint(minX, midY) radius: rad];
    [p closePath];

    BOOL en = [self isEnabled];
    if (_pressed && en) {
        [[NSColor colorWithCalibratedWhite: 0.82 alpha: 1.0] setFill];
    } else {
        [[NSColor colorWithCalibratedWhite: (en ? 0.96 : 0.91) alpha: 1.0] setFill];
    }
    [p fill];

    [[NSColor colorWithCalibratedWhite: (en ? 0.48 : 0.75) alpha: 1.0] setStroke];
    [p setLineWidth: 1.0];
    [p stroke];

    NSString *t = [self title];
    if (t && [t length] > 0) {
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [self font] ? [self font] : [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
            en ? [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0] : [NSColor grayColor], NSForegroundColorAttributeName,
            nil];
        NSSize ts = [t sizeWithAttributes: attrs];
        [t drawAtPoint: NSMakePoint(floor((b.size.width - ts.width) * 0.5),
                                    floor((b.size.height - ts.height) * 0.5))
        withAttributes: attrs];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    if (![self isEnabled]) return;
    _pressed = YES;
    [self setNeedsDisplay: YES];
    NSEvent *next = nil;
    while ((next = [[self window] nextEventMatchingMask: NSLeftMouseUpMask | NSLeftMouseDraggedMask])) {
        if ([next type] == NSLeftMouseUp) break;
    }
    _pressed = NO;
    [self setNeedsDisplay: YES];
    NSPoint pt = [self convertPoint: [next locationInWindow] fromView: nil];
    if (NSPointInRect(pt, [self bounds])) {
        [self sendAction: [self action] to: [self target]];
    }
}
@end

/* Clickable color swatch */
@interface PuntaColorSwatch : NSView
{
    NSString *_hex;
    BOOL _selected;
    id _target;
    SEL _action;
}
- (void) setHex: (NSString *)hex;
- (NSString *) hex;
- (void) setSelected: (BOOL)sel;
- (void) setTarget: (id)t action: (SEL)a;
@end

@implementation PuntaColorSwatch
- (void) dealloc { [_hex release]; [super dealloc]; }
- (void) setHex: (NSString *)hex { [_hex autorelease]; _hex = [hex copy]; [self setNeedsDisplay: YES]; }
- (NSString *) hex { return _hex; }
- (void) setSelected: (BOOL)sel { _selected = sel; [self setNeedsDisplay: YES]; }
- (void) setTarget: (id)t action: (SEL)a { _target = t; _action = a; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    NSRect inner = NSInsetRect(b, 3.0, 3.0);
    [colorFromHexWp(_hex) setFill];
    NSRectFill(inner);

    [[NSColor colorWithCalibratedWhite: 0.35 alpha: 1.0] setStroke];
    [NSBezierPath strokeRect: NSInsetRect(inner, 0.5, 0.5)];

    if (_selected) {
        [[NSColor blackColor] setStroke];
        NSBezierPath *bp = [NSBezierPath bezierPathWithRect: NSInsetRect(b, 1.0, 1.0)];
        [bp setLineWidth: 2.0];
        [bp stroke];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    if (_target && _action) [_target performSelector: _action withObject: self];
}
@end

/* Iconic pattern thumbnail button */
@interface PuntaPatternThumb : NSView
{
    NSString *_mode;
    NSString *_label;
    NSString *_hex;
    NSString *_customPat;
    BOOL _selected;
    id _target;
    SEL _action;
}
- (void) setMode: (NSString *)m label: (NSString *)lbl;
- (NSString *) mode;
- (void) setHex: (NSString *)hex customPattern: (NSString *)pat selected: (BOOL)sel;
- (void) setTarget: (id)t action: (SEL)a;
@end

@implementation PuntaPatternThumb
- (void) dealloc { [_mode release]; [_label release]; [_hex release]; [_customPat release]; [super dealloc]; }
- (void) setMode: (NSString *)m label: (NSString *)lbl
{
    [_mode autorelease]; _mode = [m copy];
    [_label autorelease]; _label = [lbl copy];
}
- (NSString *) mode { return _mode; }
- (void) setHex: (NSString *)hex customPattern: (NSString *)pat selected: (BOOL)sel
{
    [_hex autorelease]; _hex = [hex copy];
    [_customPat autorelease]; _customPat = [pat copy];
    _selected = sel;
    [self setNeedsDisplay: YES];
}
- (void) setTarget: (id)t action: (SEL)a { _target = t; _action = a; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    NSRect box = NSMakeRect(4, 16, b.size.width - 8, b.size.height - 20);
    [colorFromHexWp(_hex) setFill];
    NSRectFill(box);

    if ([_mode isEqualToString: @"dots"]) {
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.35] setFill];
        CGFloat x, y;
        for (y = box.origin.y + 3; y < NSMaxY(box); y += 6) {
            for (x = box.origin.x + 3; x < NSMaxX(box); x += 6) {
                NSRectFill(NSMakeRect(x, y, 1.5, 1.5));
            }
        }
    } else if ([_mode isEqualToString: @"grid"]) {
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.28] setFill];
        CGFloat x, y;
        for (x = box.origin.x + 8; x < NSMaxX(box); x += 10) NSRectFill(NSMakeRect(x, box.origin.y, 1, box.size.height));
        for (y = box.origin.y + 8; y < NSMaxY(box); y += 10) NSRectFill(NSMakeRect(box.origin.x, y, box.size.width, 1));
    } else if ([_mode isEqualToString: @"stripes"]) {
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.25] setFill];
        CGFloat y;
        for (y = box.origin.y + 2; y < NSMaxY(box); y += 5) NSRectFill(NSMakeRect(box.origin.x, y, box.size.width, 2));
    } else if ([_mode isEqualToString: @"custom"]) {
        NSString *p = (_customPat && [_customPat length] >= 64) ? _customPat : defaultCustomPattern();
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.38] setFill];
        CGFloat px, py;
        for (py = box.origin.y; py < NSMaxY(box); py += 2) {
            int row = ((int)((py - box.origin.y) / 2)) % 8;
            for (px = box.origin.x; px < NSMaxX(box); px += 2) {
                int col = ((int)((px - box.origin.x) / 2)) % 8;
                if ([p characterAtIndex: row * 8 + col] == '1') {
                    NSRectFill(NSMakeRect(px, py, 2, 2));
                }
            }
        }
    }

    if (_selected) {
        [[NSColor blackColor] setStroke];
        NSBezierPath *bp = [NSBezierPath bezierPathWithRect: NSInsetRect(box, 1.0, 1.0)];
        [bp setLineWidth: 2.0];
        [bp stroke];
    } else {
        [[NSColor colorWithCalibratedWhite: 0.45 alpha: 1.0] setStroke];
        [NSBezierPath strokeRect: NSInsetRect(box, 0.5, 0.5)];
    }

    if (_label) {
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            _selected ? [NSFont boldSystemFontOfSize: 10.0] : [NSFont systemFontOfSize: 10.0], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.15 alpha: 1.0], NSForegroundColorAttributeName,
            nil];
        NSSize ts = [_label sizeWithAttributes: attrs];
        [_label drawAtPoint: NSMakePoint(floor((b.size.width - ts.width) * 0.5), 1.0)
             withAttributes: attrs];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    if (_target && _action) [_target performSelector: _action withObject: self];
}
@end

/* Classic Mac 8x8 multi-color pixel pattern editor */
@interface PuntaPatternEditorView : NSView
{
    NSMutableArray *_cellColors; /* 64 entries: @"" or @"#rrggbb" */
    NSString *_bgHex;
    NSString *_brushHex;
    id _target;
    SEL _action;
    NSString *_dragColor;
}
- (void) setPatternString: (NSString *)pat colorsString: (NSString *)cols bgHex: (NSString *)hex;
- (void) setBrushHex: (NSString *)hex;
- (NSString *) patternString;
- (NSString *) colorsString;
- (void) setTarget: (id)t action: (SEL)a;
- (void) clearPattern;
- (void) invertPattern;
@end

@implementation PuntaPatternEditorView
- (id) initWithFrame: (NSRect)f
{
    self = [super initWithFrame: f];
    if (self) {
        _cellColors = [[NSMutableArray alloc] initWithCapacity: 64];
        _brushHex = [@"#f0f0f0" copy];
        [self setPatternString: defaultCustomPattern() colorsString: nil bgHex: @"#4a6984"];
    }
    return self;
}
- (void) dealloc
{
    [_cellColors release];
    [_bgHex release];
    [_brushHex release];
    [_dragColor release];
    [super dealloc];
}

- (void) setBrushHex: (NSString *)hex
{
    [_brushHex autorelease];
    _brushHex = [hex copy];
}

- (void) setPatternString: (NSString *)pat colorsString: (NSString *)cols bgHex: (NSString *)hex
{
    [_bgHex autorelease];
    _bgHex = [hex copy];
    [_cellColors removeAllObjects];
    NSArray *parts = (cols && [cols length] > 0) ? [cols componentsSeparatedByString: @","] : nil;
    NSString *src = (pat && [pat length] >= 64) ? pat : defaultCustomPattern();
    int i;
    for (i = 0; i < 64; i++) {
        if (parts && i < (int)[parts count]) {
            [_cellColors addObject: [parts objectAtIndex: (NSUInteger)i]];
        } else {
            [_cellColors addObject: ([src characterAtIndex: (NSUInteger)i] == '1') ? _brushHex : @""];
        }
    }
    [self setNeedsDisplay: YES];
}

- (NSString *) patternString
{
    unichar buf[64];
    int i;
    for (i = 0; i < 64; i++) {
        NSString *c = (i < (int)[_cellColors count]) ? [_cellColors objectAtIndex: (NSUInteger)i] : @"";
        buf[i] = ([c length] > 0) ? '1' : '0';
    }
    return [NSString stringWithCharacters: buf length: 64];
}

- (NSString *) colorsString
{
    return [_cellColors componentsJoinedByString: @","];
}

- (void) setTarget: (id)t action: (SEL)a { _target = t; _action = a; }

- (void) clearPattern
{
    int i;
    for (i = 0; i < 64; i++) [_cellColors replaceObjectAtIndex: (NSUInteger)i withObject: @""];
    [self setNeedsDisplay: YES];
    if (_target && _action) [_target performSelector: _action withObject: self];
}

- (void) invertPattern
{
    int i;
    for (i = 0; i < 64; i++) {
        NSString *cur = [_cellColors objectAtIndex: (NSUInteger)i];
        [_cellColors replaceObjectAtIndex: (NSUInteger)i withObject: ([cur length] > 0 ? @"" : _brushHex)];
    }
    [self setNeedsDisplay: YES];
    if (_target && _action) [_target performSelector: _action withObject: self];
}

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    CGFloat cw = b.size.width / 8.0;
    CGFloat ch = b.size.height / 8.0;
    NSColor *bg = colorFromHexWp(_bgHex);

    int r, c;
    for (r = 0; r < 8; r++) {
        for (c = 0; c < 8; c++) {
            NSRect cell = NSMakeRect(c * cw, (7 - r) * ch, cw, ch);
            NSString *chx = [_cellColors objectAtIndex: (NSUInteger)(r * 8 + c)];
            if ([chx length] > 0) {
                [colorFromHexWp(chx) setFill];
            } else {
                [bg setFill];
            }
            NSRectFill(cell);
            [[NSColor colorWithCalibratedWhite: 0.35 alpha: 0.45] setStroke];
            [NSBezierPath strokeRect: NSInsetRect(cell, 0.5, 0.5)];
        }
    }
    [[NSColor colorWithCalibratedWhite: 0.25 alpha: 1.0] setStroke];
    [NSBezierPath strokeRect: NSInsetRect(b, 0.5, 0.5)];
}

- (void) _paintAtPoint: (NSPoint)pt colorHex: (NSString *)col
{
    NSRect b = [self bounds];
    if (!NSPointInRect(pt, b)) return;
    int c = (int)(pt.x / (b.size.width / 8.0));
    int r = 7 - (int)(pt.y / (b.size.height / 8.0));
    if (c < 0) c = 0;
    if (c > 7) c = 7;
    if (r < 0) r = 0;
    if (r > 7) r = 7;
    NSUInteger idx = (NSUInteger)(r * 8 + c);
    if (![[_cellColors objectAtIndex: idx] isEqualToString: col]) {
        [_cellColors replaceObjectAtIndex: idx withObject: col];
        [self setNeedsDisplay: YES];
        if (_target && _action) [_target performSelector: _action withObject: self];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSRect b = [self bounds];
    int c = (int)(pt.x / (b.size.width / 8.0));
    int r = 7 - (int)(pt.y / (b.size.height / 8.0));
    if (c < 0 || c > 7 || r < 0 || r > 7) return;
    NSString *cur = [_cellColors objectAtIndex: (NSUInteger)(r * 8 + c)];
    [_dragColor autorelease];
    _dragColor = [[cur isEqualToString: _brushHex] ? @"" : _brushHex copy];
    [self _paintAtPoint: pt colorHex: _dragColor];
}

- (void) mouseDragged: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    [self _paintAtPoint: pt colorHex: _dragColor];
}

- (void) rightMouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    [_dragColor autorelease];
    _dragColor = [@"" copy];
    [self _paintAtPoint: pt colorHex: _dragColor];
}

- (void) rightMouseDragged: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    [self _paintAtPoint: pt colorHex: _dragColor];
}
@end

/* Scrollable list row: left thumbnail + right filename */
@interface PuntaWallpaperListDocView : NSView
@end
@implementation PuntaWallpaperListDocView
- (BOOL) isFlipped { return YES; }
@end

@interface PuntaWallpaperThumb : NSView
{
    NSString *_path;
    NSString *_title;
    BOOL _isUser;
    NSImage *_thumbImage;
    BOOL _selected;
    id _target;
    SEL _action;
}
- (void) setPath: (NSString *)p title: (NSString *)t isUser: (BOOL)u;
- (NSString *) path;
- (BOOL) isUser;
- (void) setSelected: (BOOL)sel;
- (void) setTarget: (id)t action: (SEL)a;
@end

static NSMutableDictionary *gWpThumbCache = nil;
static NSString *gWpPrevCachedKey  = nil;
static NSImage  *gWpPrevCachedImg  = nil;
static unsigned long long gWpCacheGen = 0;

static NSString *puntaWpCacheKeyForPath(NSString *p)
{
    if (!p || [p length] == 0) return @"";
    struct stat st;
    if (stat([p UTF8String], &st) == 0) {
        return [NSString stringWithFormat: @"%@|%lld.%09ld|%lld|%llu",
                p, (long long)st.st_mtim.tv_sec, (long)st.st_mtim.tv_nsec,
                (long long)st.st_size, (unsigned long long)st.st_ino];
    }
    return p;
}

static void puntaWpInvalidateCaches(void)
{
    gWpCacheGen++;
    [gWpThumbCache removeAllObjects];
    [gWpPrevCachedKey release]; gWpPrevCachedKey = nil;
    [gWpPrevCachedImg release]; gWpPrevCachedImg = nil;
}

@implementation PuntaWallpaperThumb
- (void) dealloc { [_path release]; [_title release]; [_thumbImage release]; [super dealloc]; }

- (void) _applyLoadedThumb: (NSDictionary *)info
{
    NSString *p = [info objectForKey: @"path"];
    NSString *k = [info objectForKey: @"key"];
    NSImage *im = [info objectForKey: @"img"];
    unsigned long long gen = [[info objectForKey: @"gen"] unsignedLongLongValue];
    if (!p || !k || !im || gen != gWpCacheGen) return;
    if (!gWpThumbCache) gWpThumbCache = [[NSMutableDictionary alloc] init];
    if ([gWpThumbCache count] >= 64) {
        [gWpThumbCache removeAllObjects];
    }
    [gWpThumbCache setObject: im forKey: k];
    if (_path && [_path isEqualToString: p] && [k isEqualToString: puntaWpCacheKeyForPath(_path)]) {
        [_thumbImage autorelease];
        _thumbImage = [im retain];
        [self setNeedsDisplay: YES];
    }
}

- (void) _bgLoadThumbForInfo: (NSDictionary *)req
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *p = [req objectForKey: @"path"];
    NSString *k = [req objectForKey: @"key"];
    NSNumber *genNum = [req objectForKey: @"gen"];
    NSImage *im = p ? [[[NSImage alloc] initWithContentsOfFile: p] autorelease] : nil;
    if (im && k && genNum) {
        [im setScalesWhenResized: YES];
        [im setSize: NSMakeSize(56.0, 34.0)];
        NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
            p, @"path", k, @"key", genNum, @"gen", im, @"img", nil];
        [self performSelectorOnMainThread: @selector(_applyLoadedThumb:) withObject: info waitUntilDone: NO];
    }
    [pool release];
}

- (void) setPath: (NSString *)p title: (NSString *)t isUser: (BOOL)u
{
    [_path autorelease]; _path = [p copy];
    [_title autorelease]; _title = [t copy];
    _isUser = u;
    [_thumbImage autorelease];
    _thumbImage = nil;
    if (p) {
        NSString *k = puntaWpCacheKeyForPath(p);
        NSImage *cached = gWpThumbCache ? [gWpThumbCache objectForKey: k] : nil;
        if (cached) {
            _thumbImage = [cached retain];
        } else {
            NSDictionary *req = [NSDictionary dictionaryWithObjectsAndKeys:
                p, @"path", k, @"key", [NSNumber numberWithUnsignedLongLong: gWpCacheGen], @"gen", nil];
            [NSThread detachNewThreadSelector: @selector(_bgLoadThumbForInfo:) toTarget: self withObject: req];
        }
    }
    [self setNeedsDisplay: YES];
}
- (NSString *) path { return _path; }
- (BOOL) isUser { return _isUser; }
- (void) setSelected: (BOOL)sel { _selected = sel; [self setNeedsDisplay: YES]; }
- (void) setTarget: (id)t action: (SEL)a { _target = t; _action = a; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    if (_selected) {
        NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaDesktopColor"];
        [colorFromHexWp(hex) setFill];
        NSRectFill(b);
    } else {
        [[NSColor whiteColor] setFill];
        NSRectFill(b);
    }

    NSRect box = NSMakeRect(8, 5, 56, b.size.height - 10);
    if (_thumbImage) {
        [_thumbImage drawInRect: box fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
    } else {
        [[NSColor darkGrayColor] setFill];
        NSRectFill(box);
    }
    [[NSColor colorWithCalibratedWhite: (_selected ? 0.90 : 0.45) alpha: 1.0] setStroke];
    [NSBezierPath strokeRect: box];

    if (_title) {
        NSString *disp = _isUser ? [NSString stringWithFormat: @"%@  [User]", _title] : _title;
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            (_selected ? [NSFont boldSystemFontOfSize: 11.5] : [NSFont systemFontOfSize: 11.5]), NSFontAttributeName,
            (_selected ? [NSColor whiteColor] : [NSColor colorWithCalibratedWhite: 0.14 alpha: 1.0]), NSForegroundColorAttributeName,
            nil];
        NSSize ts = [disp sizeWithAttributes: attrs];
        [disp drawAtPoint: NSMakePoint(74.0, floor((b.size.height - ts.height) * 0.5)) withAttributes: attrs];
    }

    [[NSColor colorWithCalibratedWhite: 0.88 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(0, 0, b.size.width, 1));
}

- (void) mouseDown: (NSEvent *)ev
{
    if (_target && _action) [_target performSelector: _action withObject: self];
}
@end

/* Live mini-desktop preview */
@interface PuntaWallpaperPreviewView : NSView
@end

@implementation PuntaWallpaperPreviewView
- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud synchronize];
    NSString *hex = [ud stringForKey: @"PuntaDesktopColor"];
    NSString *mode = [ud stringForKey: @"PuntaWallpaperMode"];
    if (!mode) mode = @"solid";
    NSString *imgPath = [ud stringForKey: @"PuntaWallpaperImage"];
    NSString *customPat = [ud stringForKey: @"PuntaCustomPattern"];
    NSString *customPatCols = [ud stringForKey: @"PuntaCustomPatternColors"];

    [colorFromHexWp(hex) setFill];
    NSRectFill(b);

    if ([mode isEqualToString: @"image"] && imgPath && [[NSFileManager defaultManager] fileExistsAtPath: imgPath]) {
        NSString *prevKey = puntaWpCacheKeyForPath(imgPath);
        if (!gWpPrevCachedKey || ![gWpPrevCachedKey isEqualToString: prevKey]) {
            [gWpPrevCachedKey release];
            [gWpPrevCachedImg release];
            gWpPrevCachedKey = [prevKey copy];
            gWpPrevCachedImg = [[NSImage alloc] initWithContentsOfFile: imgPath];
        }
        NSImage *im = gWpPrevCachedImg;
        NSString *fit = [ud stringForKey: @"PuntaWallpaperFit"];
        if (!fit || [fit length] == 0) fit = @"fill";
        if (im) {
            NSSize isz = [im size];
            if (isz.width <= 0 || isz.height <= 0 || [fit isEqualToString: @"stretch"]) {
                [im drawInRect: b fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
            } else if ([fit isEqualToString: @"tile"]) {
                CGFloat tw = MAX(16.0, isz.width * 0.12);
                CGFloat th = MAX(12.0, isz.height * 0.12);
                CGFloat tx, ty;
                for (ty = 0; ty < b.size.height; ty += th) {
                    for (tx = 0; tx < b.size.width; tx += tw) {
                        [im drawInRect: NSMakeRect(tx, ty, tw, th) fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
                    }
                }
            } else if ([fit isEqualToString: @"center"]) {
                CGFloat dw = isz.width * 0.15, dh = isz.height * 0.15;
                NSRect dst = NSMakeRect(b.origin.x + (b.size.width - dw) * 0.5,
                                        b.origin.y + (b.size.height - dh) * 0.5, dw, dh);
                [NSGraphicsContext saveGraphicsState];
                NSRectClip(b);
                [im drawInRect: dst fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
                [NSGraphicsContext restoreGraphicsState];
            } else if ([fit isEqualToString: @"fit"]) {
                CGFloat sc = (b.size.width / isz.width < b.size.height / isz.height) ? (b.size.width / isz.width) : (b.size.height / isz.height);
                CGFloat dw = isz.width * sc, dh = isz.height * sc;
                [im drawInRect: NSMakeRect(b.origin.x + (b.size.width - dw) * 0.5,
                                           b.origin.y + (b.size.height - dh) * 0.5, dw, dh)
                      fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
            } else { /* fill */
                CGFloat sc = (b.size.width / isz.width > b.size.height / isz.height) ? (b.size.width / isz.width) : (b.size.height / isz.height);
                CGFloat dw = isz.width * sc, dh = isz.height * sc;
                [NSGraphicsContext saveGraphicsState];
                NSRectClip(b);
                [im drawInRect: NSMakeRect(b.origin.x + (b.size.width - dw) * 0.5,
                                           b.origin.y + (b.size.height - dh) * 0.5, dw, dh)
                      fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
                [NSGraphicsContext restoreGraphicsState];
            }
        }
    } else if ([mode isEqualToString: @"dots"]) {
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.25] setFill];
        CGFloat x, y;
        for (y = 4; y < b.size.height; y += 8) {
            for (x = 4; x < b.size.width; x += 8) {
                NSRectFill(NSMakeRect(x, y, 1.5, 1.5));
            }
        }
    } else if ([mode isEqualToString: @"grid"]) {
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.18] setFill];
        CGFloat x, y;
        for (x = 0; x < b.size.width; x += 16) NSRectFill(NSMakeRect(x, 0, 1, b.size.height));
        for (y = 0; y < b.size.height; y += 16) NSRectFill(NSMakeRect(0, y, b.size.width, 1));
    } else if ([mode isEqualToString: @"stripes"]) {
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.16] setFill];
        CGFloat y;
        for (y = 0; y < b.size.height; y += 5) NSRectFill(NSMakeRect(0, y, b.size.width, 2));
    } else if ([mode isEqualToString: @"custom"]) {
        NSString *p = (customPat && [customPat length] >= 64) ? customPat : defaultCustomPattern();
        NSArray *cols = (customPatCols && [customPatCols length] > 0) ? [customPatCols componentsSeparatedByString: @","] : nil;
        CGFloat x, y;
        for (y = 0; y < b.size.height; y += 2) {
            int row = ((int)(y / 2)) % 8;
            for (x = 0; x < b.size.width; x += 2) {
                int col = ((int)(x / 2)) % 8;
                NSUInteger idx = (NSUInteger)(row * 8 + col);
                NSString *cellHex = (cols && idx < [cols count]) ? [cols objectAtIndex: idx] : @"";
                if ([cellHex length] >= 4) {
                    [colorFromHexWp(cellHex) setFill];
                    NSRectFill(NSMakeRect(x, y, 2, 2));
                } else if (!cols && [p characterAtIndex: idx] == '1') {
                    [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.28] setFill];
                    NSRectFill(NSMakeRect(x, y, 2, 2));
                }
            }
        }
    }

    /* Mini top menu bar + mini Platinum window */
    [[NSColor colorWithCalibratedWhite: 0.90 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(0, b.size.height - 11, b.size.width, 11));
    [[NSColor blackColor] setStroke];
    [NSBezierPath strokeRect: NSInsetRect(b, 0.5, 0.5)];

    NSRect mw = NSMakeRect(16, 18, 86, 56);
    [[NSColor colorWithCalibratedWhite: 0.93 alpha: 1.0] setFill];
    NSRectFill(mw);
    [[NSColor colorWithCalibratedWhite: 0.80 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(mw.origin.x, NSMaxY(mw) - 10, mw.size.width, 10));
    [[NSColor colorWithCalibratedWhite: 0.25 alpha: 1.0] setStroke];
    [NSBezierPath strokeRect: mw];
}
@end

@interface PuntaWallpaperPane : NSPreferencePane
{
    PuntaWallpaperPreviewView *preview;
    NSTextField *statusLabel;
    NSTextField *imagePathLabel;
    NSTextField *customImageLabel;
    NSTabView *tabView;
    NSPopUpButton *fitPopup;
    NSScrollView *wpScroll;
    PuntaWallpaperListDocView *wpListDoc;
    PuntaWpFlatButton *removeWpBtn;
    NSMutableArray *presetThumbs;
    NSMutableArray *colorSwatches;
    NSColorWell *customColorWell;
    NSColorWell *brushColorWell;
    NSMutableArray *patternThumbs;
    PuntaPatternEditorView *patEditor;
}
@end

@implementation PuntaWallpaperPane
- (void) dealloc
{
    [presetThumbs release];
    [colorSwatches release];
    [patternThumbs release];
    [super dealloc];
}

- (NSArray *) _fitKeys
{
    return [NSArray arrayWithObjects: @"fill", @"fit", @"stretch", @"center", @"tile", nil];
}

- (void) _refreshUI
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud synchronize];
    NSString *hex = [ud stringForKey: @"PuntaDesktopColor"];
    if (!hex || [hex length] < 4) hex = @"#4a6984";
    NSString *mode = [ud stringForKey: @"PuntaWallpaperMode"];
    if (!mode || [mode length] == 0) mode = @"solid";
    NSString *fit = [ud stringForKey: @"PuntaWallpaperFit"];
    if (!fit || [fit length] == 0) fit = @"fill";
    NSString *imgPath = [ud stringForKey: @"PuntaWallpaperImage"];
    NSString *pat = [ud stringForKey: @"PuntaCustomPattern"];
    if (!pat || [pat length] < 64) pat = defaultCustomPattern();
    NSString *patCols = [ud stringForKey: @"PuntaCustomPatternColors"];

    if ([mode isEqualToString: @"image"]) {
        [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"WpStyleImageBackdropFmt", @"Style: image (%@)  |  Backdrop: %@"), fit, hex]];
        NSString *fn = imgPath ? [imgPath lastPathComponent] : @"(None)";
        [imagePathLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"WpFileFmt", @"Wallpaper: %@"), fn]];
        [customImageLabel setStringValue: fn];
    } else {
        [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"WpColorStyleFmt", @"Color: %@  |  Style: %@"), hex, mode]];
        [imagePathLabel setStringValue: PUNTAL(@"Wallpaper: (Colors & Patterns mode)", @"Wallpaper: (Colors & Patterns mode)")];
        [customImageLabel setStringValue: imgPath ? [imgPath lastPathComponent] : @"No external image"];
    }

    NSUInteger fitIdx = [[self _fitKeys] indexOfObject: fit];
    if (fitIdx == NSNotFound) fitIdx = 0;
    [fitPopup selectItemAtIndex: (NSInteger)fitIdx];

    NSUInteger i;
    BOOL canRemove = NO;
    for (i = 0; i < [presetThumbs count]; i++) {
        PuntaWallpaperThumb *wt = [presetThumbs objectAtIndex: i];
        BOOL sel = ([mode isEqualToString: @"image"] && imgPath && [[wt path] isEqualToString: imgPath]);
        [wt setSelected: sel];
        if (sel && [wt isUser]) canRemove = YES;
    }
    if (removeWpBtn) [removeWpBtn setEnabled: canRemove];

    for (i = 0; i < [colorSwatches count]; i++) {
        PuntaColorSwatch *sw = [colorSwatches objectAtIndex: i];
        [sw setSelected: ([[sw hex] caseInsensitiveCompare: hex] == NSOrderedSame)];
    }
    [customColorWell setColor: colorFromHexWp(hex)];

    for (i = 0; i < [patternThumbs count]; i++) {
        PuntaPatternThumb *th = [patternThumbs objectAtIndex: i];
        [th setHex: hex customPattern: pat selected: [[th mode] isEqualToString: mode]];
    }
    [patEditor setPatternString: pat colorsString: patCols bgHex: hex];
    [preview setNeedsDisplay: YES];
}

- (void) _reloadWallpaperList
{
    if (!wpListDoc) return;
    NSArray *oldSubs = [[[wpListDoc subviews] copy] autorelease];
    NSUInteger k;
    for (k = 0; k < [oldSubs count]; k++) [[oldSubs objectAtIndex: k] removeFromSuperview];
    [presetThumbs removeAllObjects];

    NSBundle *bnd = [NSBundle bundleForClass: [self class]];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *userWpDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Library/Wallpapers"];
    [fm createDirectoryAtPath: userWpDir withIntermediateDirectories: YES attributes: nil error: NULL];

    NSMutableArray *entries = [NSMutableArray array];
    NSMutableSet *seenPaths = [NSMutableSet set];
    NSMutableSet *presetFileNames = [NSMutableSet set];

    NSArray *presetsMeta = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"wp_platinum_waves", @"Platinum Waves", nil],
        [NSArray arrayWithObjects: @"wp_punta_horizon",    @"Punta Horizon",    nil],
        [NSArray arrayWithObjects: @"wp_aqua_graphite",  @"Aqua Graphite",  nil],
        [NSArray arrayWithObjects: @"wp_emerald_grid",   @"Emerald Grid",   nil],
        [NSArray arrayWithObjects: @"wp_warm_sand",      @"Warm Sand",      nil],
        [NSArray arrayWithObjects: @"wp_night_aurora",   @"Night Aurora",   nil],
        nil];

    NSUInteger i;
    for (i = 0; i < [presetsMeta count]; i++) {
        NSArray *meta = [presetsMeta objectAtIndex: i];
        NSString *resName = [meta objectAtIndex: 0];
        NSString *title = [meta objectAtIndex: 1];
        NSString *fn = [NSString stringWithFormat: @"%@.png", resName];
        [presetFileNames addObject: fn];
        NSString *sysPath = [@"/Library/Wallpapers" stringByAppendingPathComponent: fn];
        NSString *usrPath = [userWpDir stringByAppendingPathComponent: fn];
        NSString *resPath = nil;
        if ([fm fileExistsAtPath: sysPath]) resPath = sysPath;
        else if ([fm fileExistsAtPath: usrPath]) resPath = usrPath;
        else resPath = [bnd pathForResource: resName ofType: @"png"];
        if (resPath && [fm fileExistsAtPath: resPath] && ![seenPaths containsObject: resPath]) {
            [seenPaths addObject: resPath];
            [entries addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                resPath, @"path", title, @"title", [NSNumber numberWithBool: NO], @"isUser", nil]];
        }
    }

    /* Extra system wallpapers in /Library/Wallpapers */
    NSArray *imgExts = [NSArray arrayWithObjects: @"png", @"jpg", @"jpeg", @"tiff", @"tif", @"bmp", @"gif", nil];
    NSArray *sysFiles = [fm directoryContentsAtPath: @"/Library/Wallpapers"];
    for (i = 0; i < [sysFiles count]; i++) {
        NSString *fn = [sysFiles objectAtIndex: i];
        if ([presetFileNames containsObject: fn]) continue;
        if (![imgExts containsObject: [[fn pathExtension] lowercaseString]]) continue;
        NSString *fp = [@"/Library/Wallpapers" stringByAppendingPathComponent: fn];
        if (![seenPaths containsObject: fp]) {
            [seenPaths addObject: fp];
            [entries addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                fp, @"path", fn, @"title", [NSNumber numberWithBool: NO], @"isUser", nil]];
        }
    }

    /* User-added wallpapers in ~/Library/Wallpapers */
    NSArray *userFiles = [fm directoryContentsAtPath: userWpDir];
    for (i = 0; i < [userFiles count]; i++) {
        NSString *fn = [userFiles objectAtIndex: i];
        if ([presetFileNames containsObject: fn]) continue;
        if (![imgExts containsObject: [[fn pathExtension] lowercaseString]]) continue;
        NSString *fp = [userWpDir stringByAppendingPathComponent: fn];
        if (![seenPaths containsObject: fp]) {
            [seenPaths addObject: fp];
            [entries addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                fp, @"path", fn, @"title", [NSNumber numberWithBool: YES], @"isUser", nil]];
        }
    }

    /* Currently active external wallpaper if not yet in folders */
    NSString *curImg = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWallpaperImage"];
    if (curImg && [curImg length] > 0 && [fm fileExistsAtPath: curImg] && ![seenPaths containsObject: curImg]) {
        [seenPaths addObject: curImg];
        [entries addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            curImg, @"path", [curImg lastPathComponent], @"title", [NSNumber numberWithBool: NO], @"isUser", nil]];
    }

    CGFloat rowH = 44.0;
    CGFloat listW = 478.0;
    CGFloat docH = (CGFloat)[entries count] * rowH;
    if (docH < 186.0) docH = 186.0;
    [wpListDoc setFrame: NSMakeRect(0, 0, listW, docH)];

    for (i = 0; i < [entries count]; i++) {
        NSDictionary *e = [entries objectAtIndex: i];
        PuntaWallpaperThumb *wt = [[[PuntaWallpaperThumb alloc] initWithFrame: NSMakeRect(0, (CGFloat)i * rowH, listW, rowH)] autorelease];
        [wt setPath: [e objectForKey: @"path"]
              title: [e objectForKey: @"title"]
             isUser: [[e objectForKey: @"isUser"] boolValue]];
        [wt setTarget: self action: @selector(onPickPresetWallpaper:)];
        [presetThumbs addObject: wt];
        [wpListDoc addSubview: wt];
    }
}

- (NSView *) loadMainView
{
    if (_mainView) return _mainView;
    presetThumbs = [[NSMutableArray alloc] init];
    colorSwatches = [[NSMutableArray alloc] init];
    patternThumbs = [[NSMutableArray alloc] init];

    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 560, 418)] autorelease];

    /* Top Shared Live Preview */
    preview = [[[PuntaWallpaperPreviewView alloc] initWithFrame: NSMakeRect(20, 298, 196, 108)] autorelease];
    [v addSubview: preview];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(234, 384, 300, 20)] autorelease];
    [hdr setStringValue: PUNTAL(@"Desktop Preview", @"Desktop Preview")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v addSubview: hdr];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(234, 358, 306, 18)] autorelease];
    [statusLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [statusLabel setTextColor: [NSColor darkGrayColor]];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    [v addSubview: statusLabel];

    imagePathLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(234, 336, 306, 18)] autorelease];
    [imagePathLabel setFont: [NSFont systemFontOfSize: 10.5]];
    [imagePathLabel setTextColor: [NSColor colorWithCalibratedWhite: 0.35 alpha: 1.0]];
    [imagePathLabel setBezeled: NO]; [imagePathLabel setDrawsBackground: NO]; [imagePathLabel setEditable: NO];
    [v addSubview: imagePathLabel];

    NSTextField *tipLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(234, 304, 306, 22)] autorelease];
    [tipLbl setStringValue: PUNTAL(@"Choose a preset wallpaper, custom image, or color/pattern tab below.", @"Choose a preset wallpaper, custom image, or color/pattern tab below.")];
    [tipLbl setFont: [NSFont systemFontOfSize: 10.0]];
    [tipLbl setTextColor: [NSColor colorWithCalibratedWhite: 0.45 alpha: 1.0]];
    [tipLbl setBezeled: NO]; [tipLbl setDrawsBackground: NO]; [tipLbl setEditable: NO];
    [v addSubview: tipLbl];

    /* Two-Tab Container */
    tabView = [[[NSTabView alloc] initWithFrame: NSMakeRect(16, 12, 528, 276)] autorelease];
    [v addSubview: tabView];

    /* TAB 1: Wallpapers (List view: thumbnail left + filename right) */
    NSTabViewItem *wpTab = [[[NSTabViewItem alloc] initWithIdentifier: @"wallpapers"] autorelease];
    [wpTab setLabel: PUNTAL(@"Wallpapers", @"Wallpapers")];
    NSView *wpView = [wpTab view];

    wpScroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(16, 44, 496, 186)] autorelease];
    [wpScroll setHasVerticalScroller: YES];
    [wpScroll setAutohidesScrollers: YES];
    [wpScroll setBorderType: NSBezelBorder];
    wpListDoc = [[[PuntaWallpaperListDocView alloc] initWithFrame: NSMakeRect(0, 0, 478, 186)] autorelease];
    [wpScroll setDocumentView: wpListDoc];
    [wpView addSubview: wpScroll];

    [self _reloadWallpaperList];

    NSTextField *fitLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 12, 28, 18)] autorelease];
    [fitLbl setStringValue: PUNTAL(@"Fit:", @"Fit:")];
    [fitLbl setFont: [NSFont boldSystemFontOfSize: 11.0]];
    [fitLbl setBezeled: NO]; [fitLbl setDrawsBackground: NO]; [fitLbl setEditable: NO];
    [wpView addSubview: fitLbl];

    fitPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(44, 9, 106, 24) pullsDown: NO] autorelease];
    [fitPopup addItemsWithTitles: [NSArray arrayWithObjects: @"Fill Screen", @"Fit Screen", @"Stretch", @"Center", @"Tile", nil]];
    [fitPopup setTarget: self];
    [fitPopup setAction: @selector(onPickFitMode:)];
    [wpView addSubview: fitPopup];

    PuntaWpFlatButton *imgBtn = [[[PuntaWpFlatButton alloc] initWithFrame: NSMakeRect(160, 8, 118, 26)] autorelease];
    [imgBtn setTitle: PUNTAL(@"Choose Image...", @"Choose Image...")];
    [imgBtn setTarget: self];
    [imgBtn setAction: @selector(onPickImage:)];
    [wpView addSubview: imgBtn];

    removeWpBtn = [[[PuntaWpFlatButton alloc] initWithFrame: NSMakeRect(284, 8, 76, 26)] autorelease];
    [removeWpBtn setTitle: PUNTAL(@"Remove", @"Remove")];
    [removeWpBtn setTarget: self];
    [removeWpBtn setAction: @selector(onRemoveWallpaper:)];
    [wpView addSubview: removeWpBtn];

    customImageLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(368, 12, 144, 18)] autorelease];
    [customImageLabel setFont: [NSFont systemFontOfSize: 10.0]];
    [customImageLabel setTextColor: [NSColor darkGrayColor]];
    [customImageLabel setBezeled: NO]; [customImageLabel setDrawsBackground: NO]; [customImageLabel setEditable: NO];
    [wpView addSubview: customImageLabel];

    [tabView addTabViewItem: wpTab];

    /* TAB 2: Colors & Patterns */
    NSTabViewItem *patTab = [[[NSTabViewItem alloc] initWithIdentifier: @"patterns"] autorelease];
    [patTab setLabel: PUNTAL(@"Colors & Patterns", @"Colors & Patterns")];
    NSView *patView = [patTab view];

    NSTextField *cLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 212, 200, 18)] autorelease];
    [cLbl setStringValue: PUNTAL(@"Backdrop Colors:", @"Backdrop Colors:")];
    [cLbl setFont: [NSFont boldSystemFontOfSize: 11.5]];
    [cLbl setBezeled: NO]; [cLbl setDrawsBackground: NO]; [cLbl setEditable: NO];
    [patView addSubview: cLbl];

    NSArray *presets = [NSArray arrayWithObjects:
        @"#4a6984", @"#3870b8", @"#7a7a7a", @"#2b3a4a", @"#3f5e4d",
        @"#5b5b66", @"#2f5d62", @"#c3544f", @"#6b4c7a", @"#9c6b30",
        nil];
    NSUInteger i;
    for (i = 0; i < [presets count]; i++) {
        NSString *hx = [presets objectAtIndex: i];
        CGFloat x = 16.0 + (i % 5) * 38.0;
        CGFloat y = 178.0 - (i / 5) * 34.0;
        PuntaColorSwatch *sw = [[[PuntaColorSwatch alloc] initWithFrame: NSMakeRect(x, y, 32, 28)] autorelease];
        [sw setHex: hx];
        [sw setTarget: self action: @selector(onPickSwatch:)];
        [colorSwatches addObject: sw];
        [patView addSubview: sw];
    }

    NSTextField *cwLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(222, 194, 110, 16)] autorelease];
    [cwLbl setStringValue: PUNTAL(@"Custom Color:", @"Custom Color:")];
    [cwLbl setFont: [NSFont systemFontOfSize: 11.0]];
    [cwLbl setBezeled: NO]; [cwLbl setDrawsBackground: NO]; [cwLbl setEditable: NO];
    [patView addSubview: cwLbl];

    customColorWell = [[[NSColorWell alloc] initWithFrame: NSMakeRect(222, 150, 56, 38)] autorelease];
    [customColorWell setTarget: self];
    [customColorWell setAction: @selector(onPickCustomColor:)];
    [patView addSubview: customColorWell];

    NSBox *sep = [[[NSBox alloc] initWithFrame: NSMakeRect(16, 134, 488, 1)] autorelease];
    [sep setBoxType: NSBoxSeparator];
    [patView addSubview: sep];

    NSTextField *pLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 108, 220, 18)] autorelease];
    [pLbl setStringValue: PUNTAL(@"Patterns:", @"Patterns:")];
    [pLbl setFont: [NSFont boldSystemFontOfSize: 11.5]];
    [pLbl setBezeled: NO]; [pLbl setDrawsBackground: NO]; [pLbl setEditable: NO];
    [patView addSubview: pLbl];

    NSArray *pats = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"Solid",   @"solid",   nil],
        [NSArray arrayWithObjects: @"Dots",    @"dots",    nil],
        [NSArray arrayWithObjects: @"Grid",    @"grid",    nil],
        [NSArray arrayWithObjects: @"Stripes", @"stripes", nil],
        [NSArray arrayWithObjects: @"Custom",  @"custom",  nil],
        nil];
    for (i = 0; i < [pats count]; i++) {
        NSArray *p = [pats objectAtIndex: i];
        CGFloat px = 16.0 + (i % 3) * 82.0;
        CGFloat py = 56.0 - (i / 3) * 50.0;
        PuntaPatternThumb *th = [[[PuntaPatternThumb alloc] initWithFrame: NSMakeRect(px, py, 74, 48)] autorelease];
        [th setMode: [p objectAtIndex: 1] label: [p objectAtIndex: 0]];
        [th setTarget: self action: @selector(onPickPatternThumb:)];
        [patternThumbs addObject: th];
        [patView addSubview: th];
    }

    NSTextField *edLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(276, 108, 220, 18)] autorelease];
    [edLbl setStringValue: PUNTAL(@"Custom 8x8 Pattern Editor:", @"Custom 8x8 Pattern Editor:")];
    [edLbl setFont: [NSFont boldSystemFontOfSize: 11.5]];
    [edLbl setBezeled: NO]; [edLbl setDrawsBackground: NO]; [edLbl setEditable: NO];
    [patView addSubview: edLbl];

    patEditor = [[[PuntaPatternEditorView alloc] initWithFrame: NSMakeRect(276, 8, 96, 96)] autorelease];
    [patEditor setTarget: self action: @selector(onCustomPatternEdited:)];
    [patView addSubview: patEditor];

    PuntaWpFlatButton *invBtn = [[[PuntaWpFlatButton alloc] initWithFrame: NSMakeRect(386, 80, 96, 24)] autorelease];
    [invBtn setTitle: PUNTAL(@"Invert", @"Invert")];
    [invBtn setTarget: patEditor];
    [invBtn setAction: @selector(invertPattern)];
    [patView addSubview: invBtn];

    PuntaWpFlatButton *clrBtn = [[[PuntaWpFlatButton alloc] initWithFrame: NSMakeRect(386, 50, 96, 24)] autorelease];
    [clrBtn setTitle: PUNTAL(@"Clear", @"Clear")];
    [clrBtn setTarget: patEditor];
    [clrBtn setAction: @selector(clearPattern)];
    [patView addSubview: clrBtn];

    NSTextField *brLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(386, 18, 48, 16)] autorelease];
    [brLbl setStringValue: PUNTAL(@"Brush:", @"Brush:")];
    [brLbl setFont: [NSFont systemFontOfSize: 10.5]];
    [brLbl setBezeled: NO]; [brLbl setDrawsBackground: NO]; [brLbl setEditable: NO];
    [patView addSubview: brLbl];

    brushColorWell = [[[NSColorWell alloc] initWithFrame: NSMakeRect(434, 10, 48, 32)] autorelease];
    [brushColorWell setColor: colorFromHexWp(@"#f0f0f0")];
    [brushColorWell setTarget: self];
    [brushColorWell setAction: @selector(onPickBrushColor:)];
    [patView addSubview: brushColorWell];

    [tabView addTabViewItem: patTab];

    NSString *curMode = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWallpaperMode"];
    if (curMode && ![curMode isEqualToString: @"image"]) {
        [tabView selectTabViewItemAtIndex: 1];
    }

    [self _refreshUI];
    _mainView = [v retain];
    return v;
}

- (void) _applyHexColor: (NSString *)hex
{
    if (!hex) return;
    [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xsetroot"
                             arguments: [NSArray arrayWithObjects: @"-solid", hex, nil]];
    capWp([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaDesktopColor '%@'", hex]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDesktopColorChanged" object: hex];
    [self _refreshUI];
}

- (void) onPickPresetWallpaper: (id)sender
{
    NSString *p = [(PuntaWallpaperThumb *)sender path];
    if (!p || [p length] == 0) return;
    capWp([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaWallpaperImage '%@'", p]);
    capWp(@"defaults write NSGlobalDomain PuntaWallpaperMode 'image'");
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDesktopColorChanged" object: @"image"];
    [self _refreshUI];
}

- (void) onPickFitMode: (id)sender
{
    NSInteger idx = [(NSPopUpButton *)sender indexOfSelectedItem];
    NSArray *keys = [self _fitKeys];
    if (idx < 0 || idx >= (NSInteger)[keys count]) idx = 0;
    NSString *fit = [keys objectAtIndex: (NSUInteger)idx];
    capWp([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaWallpaperFit '%@'", fit]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDesktopColorChanged" object: fit];
    [self _refreshUI];
}

- (void) onPickSwatch: (id)sender
{
    [self _applyHexColor: [(PuntaColorSwatch *)sender hex]];
}

- (void) onPickCustomColor: (id)sender
{
    NSString *hex = hexFromColorWp([(NSColorWell *)sender color]);
    [self _applyHexColor: hex];
}

- (void) onPickBrushColor: (id)sender
{
    NSString *hex = hexFromColorWp([(NSColorWell *)sender color]);
    [patEditor setBrushHex: hex];
}

- (void) onPickPatternThumb: (id)sender
{
    NSString *mode = [(PuntaPatternThumb *)sender mode];
    if (!mode) return;
    if ([mode isEqualToString: @"custom"]) {
        capWp([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaCustomPattern '%@'", [patEditor patternString]]);
        capWp([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaCustomPatternColors '%@'", [patEditor colorsString]]);
    }
    capWp([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaWallpaperMode '%@'", mode]);
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDesktopColorChanged" object: mode];
    [self _refreshUI];
}

- (void) onCustomPatternEdited: (id)sender
{
    NSString *pat = [patEditor patternString];
    NSString *cols = [patEditor colorsString];
    capWp([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaCustomPattern '%@'", pat]);
    capWp([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaCustomPatternColors '%@'", cols]);
    capWp(@"defaults write NSGlobalDomain PuntaWallpaperMode 'custom'");
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDesktopColorChanged" object: @"custom"];
    [self _refreshUI];
}

- (void) onPickImage: (id)sender
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setAllowsMultipleSelection: NO];
    [op setCanChooseFiles: YES];
    [op setCanChooseDirectories: NO];
    NSArray *types = [NSArray arrayWithObjects: @"png", @"jpg", @"jpeg", @"tiff", @"tif", @"bmp", @"gif", @"PNG", @"JPG", @"JPEG", nil];
    if ([op runModalForTypes: types] == NSOKButton && [[op filenames] count] > 0) {
        NSString *src = [[op filenames] objectAtIndex: 0];
        NSString *userWpDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Library/Wallpapers"];
        NSFileManager *fm = [NSFileManager defaultManager];
        [fm createDirectoryAtPath: userWpDir withIntermediateDirectories: YES attributes: nil error: NULL];
        NSString *dst = src;
        if (![src hasPrefix: [userWpDir stringByAppendingString: @"/"]] &&
            ![src hasPrefix: @"/Library/Wallpapers/"]) {
            dst = [userWpDir stringByAppendingPathComponent: [src lastPathComponent]];
            if (![src isEqualToString: dst]) {
                NSString *tmpDst = [dst stringByAppendingFormat: @".punta-tmp-%d", (int)getpid()];
                [fm removeItemAtPath: tmpDst error: NULL];
                BOOL copied = [fm copyItemAtPath: src toPath: tmpDst error: NULL];
                struct stat tst;
                if (copied && stat([tmpDst UTF8String], &tst) == 0 && tst.st_size > 0 &&
                    rename([tmpDst UTF8String], [dst UTF8String]) == 0) {
                    /* Atomik değiştirme başarılı; eski görsel ancak yenisi doğrulandığında değişti */
                } else {
                    [fm removeItemAtPath: tmpDst error: NULL];
                    return;
                }
            }
        }
        puntaWpInvalidateCaches();
        capWp([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaWallpaperImage '%@'", dst]);
        capWp(@"defaults write NSGlobalDomain PuntaWallpaperMode 'image'");
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaDesktopColorChanged" object: @"image"];
        [self _reloadWallpaperList];
        [self _refreshUI];
    }
}

- (void) onRemoveWallpaper: (id)sender
{
    NSString *curImg = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWallpaperImage"];
    NSString *userWpDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Library/Wallpapers"];
    if (!curImg || ![curImg hasPrefix: [userWpDir stringByAppendingString: @"/"]]) return;
    [[NSFileManager defaultManager] removeItemAtPath: curImg error: NULL];
    puntaWpInvalidateCaches();
    capWp(@"defaults write NSGlobalDomain PuntaWallpaperMode 'solid'");
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaDesktopColorChanged" object: @"solid"];
    [self _reloadWallpaperList];
    [self _refreshUI];
}
@end
