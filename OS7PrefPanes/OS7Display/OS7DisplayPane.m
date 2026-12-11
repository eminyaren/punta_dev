#import <AppKit/AppKit.h>
#import <PreferencePanes/NSPreferencePane.h>
#import "../../OS7Kit/OS7Localize.h"

static NSString *runCap(NSString *cmd)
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

@interface OS7DispFlatButton : NSButton
{
    BOOL _pressed;
}
@end

@implementation OS7DispFlatButton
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

@interface OS7DisplayArrangeView : NSView
{
    NSArray *_outputs;
    NSInteger _selectedIndex;
    id _target;
    SEL _action;
    NSMutableArray *_rects;
}
- (void) setOutputs: (NSArray *)outputs selectedIndex: (NSInteger)idx;
- (void) setTarget: (id)t action: (SEL)a;
@end

@implementation OS7DisplayArrangeView
- (id) initWithFrame: (NSRect)f
{
    self = [super initWithFrame: f];
    if (self) {
        _outputs = nil;
        _selectedIndex = 0;
        _rects = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void) dealloc
{
    [_outputs release];
    [_rects release];
    [super dealloc];
}

- (void) setOutputs: (NSArray *)outputs selectedIndex: (NSInteger)idx
{
    [_outputs release];
    _outputs = [outputs retain];
    _selectedIndex = idx;
    [self setNeedsDisplay: YES];
}

- (void) setTarget: (id)t action: (SEL)a
{
    _target = t;
    _action = a;
}

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0] setFill];
    NSRectFill(b);
    [[NSColor colorWithCalibratedWhite: 0.65 alpha: 1.0] setStroke];
    [NSBezierPath strokeRect: NSInsetRect(b, 0.5, 0.5)];

    [_rects removeAllObjects];
    NSUInteger count = [_outputs count];
    if (count == 0) {
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 12.0], NSFontAttributeName,
            [NSColor darkGrayColor], NSForegroundColorAttributeName, nil];
        [@"No connected displays detected" drawAtPoint: NSMakePoint(16, b.size.height * 0.5 - 8)
                                         withAttributes: attrs];
        return;
    }

    int minX = INT_MAX, minY = INT_MAX, maxX = INT_MIN, maxY = INT_MIN;
    NSUInteger i;
    for (i = 0; i < count; i++) {
        NSDictionary *d = [_outputs objectAtIndex: i];
        int x = [[d objectForKey: @"x"] intValue];
        int y = [[d objectForKey: @"y"] intValue];
        int w = [[d objectForKey: @"w"] intValue];
        int h = [[d objectForKey: @"h"] intValue];
        if (w <= 0) w = 1024;
        if (h <= 0) h = 768;
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x + w > maxX) maxX = x + w;
        if (y + h > maxY) maxY = y + h;
    }

    double totalW = (double)(maxX - minX);
    double totalH = (double)(maxY - minY);
    if (totalW < 1.0) totalW = 1024.0;
    if (totalH < 1.0) totalH = 768.0;

    double padX = 24.0;
    double padTop = 18.0;
    double padBot = 28.0;
    double availW = b.size.width - padX * 2.0;
    double availH = b.size.height - padTop - padBot;
    double scale = availW / totalW;
    if (availH / totalH < scale) scale = availH / totalH;
    if (scale > 0.14) scale = 0.14;

    double drawnW = totalW * scale;
    double drawnH = totalH * scale;
    double originX = (b.size.width - drawnW) * 0.5;
    double originY = padBot + (availH - drawnH) * 0.5;

    for (i = 0; i < count; i++) {
        NSDictionary *d = [_outputs objectAtIndex: i];
        int x = [[d objectForKey: @"x"] intValue];
        int y = [[d objectForKey: @"y"] intValue];
        int w = [[d objectForKey: @"w"] intValue];
        int h = [[d objectForKey: @"h"] intValue];
        if (w <= 0) w = 1024;
        if (h <= 0) h = 768;

        double rx = originX + (x - minX) * scale;
        double rw = w * scale;
        double rh = h * scale;
        double ry = originY + drawnH - ((y - minY) * scale) - rh;
        if (rw < 44.0) rw = 44.0;
        if (rh < 32.0) rh = 32.0;
        NSRect r = NSMakeRect(floor(rx) + 2.0, floor(ry) + 2.0, floor(rw) - 4.0, floor(rh) - 4.0);
        [_rects addObject: [NSValue valueWithRect: r]];

        /* Subtle drop shadow */
        [[NSColor colorWithCalibratedWhite: 0.72 alpha: 1.0] setFill];
        NSRectFill(NSOffsetRect(r, 2.0, -2.0));

        BOOL sel = ((NSInteger)i == _selectedIndex);
        if (sel) {
            [[NSColor colorWithCalibratedRed: 0.28 green: 0.58 blue: 0.14 alpha: 1.0] setFill];
        } else {
            [[NSColor colorWithCalibratedRed: 0.36 green: 0.49 blue: 0.62 alpha: 1.0] setFill];
        }
        NSRectFill(r);

        if (sel) {
            [[NSColor blackColor] setStroke];
            NSBezierPath *bp = [NSBezierPath bezierPathWithRect: NSInsetRect(r, 1.0, 1.0)];
            [bp setLineWidth: 2.0];
            [bp stroke];
        } else {
            [[NSColor colorWithCalibratedWhite: 0.2 alpha: 1.0] setStroke];
            [NSBezierPath strokeRect: NSInsetRect(r, 0.5, 0.5)];
        }

        NSString *numStr = [NSString stringWithFormat: @"%lu", (unsigned long)(i + 1)];
        NSDictionary *numAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 20.0], NSFontAttributeName,
            [NSColor whiteColor], NSForegroundColorAttributeName, nil];
        NSSize ns = [numStr sizeWithAttributes: numAttrs];
        [numStr drawAtPoint: NSMakePoint(NSMidX(r) - ns.width * 0.5, NSMidY(r) - ns.height * 0.5)
             withAttributes: numAttrs];

        NSString *cap = [NSString stringWithFormat: @"%@ (%dx%d)%@",
                         [d objectForKey: @"name"], w, h,
                         [[d objectForKey: @"primary"] boolValue] ? @" *" : @""];
        NSDictionary *capAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 10.0], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.2 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSSize cs = [cap sizeWithAttributes: capAttrs];
        [cap drawAtPoint: NSMakePoint(NSMidX(r) - cs.width * 0.5, r.origin.y - 15.0)
          withAttributes: capAttrs];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSUInteger i;
    for (i = 0; i < [_rects count]; i++) {
        NSRect r = [[_rects objectAtIndex: i] rectValue];
        if (NSPointInRect(pt, r)) {
            _selectedIndex = (NSInteger)i;
            [self setNeedsDisplay: YES];
            if (_target && _action && [_target respondsToSelector: _action]) {
                [_target performSelector: _action withObject: [NSNumber numberWithInteger: _selectedIndex]];
            }
            return;
        }
    }
}
@end

@interface OS7DisplayPane : NSPreferencePane
{
    OS7DisplayArrangeView *arrangeView;
    NSTextField *selectedLabel;
    NSPopUpButton *resPopup;
    NSPopUpButton *rotPopup;
    NSPopUpButton *hzPopup;
    NSButton *leftBtn;
    NSButton *rightBtn;
    NSButton *mirrorBtn;
    NSButton *primaryBtn;
    NSMutableArray *outputs;
    NSInteger selectedIndex;
    NSView *confirmBox;
    NSTextField *confirmLabel;
    NSTimer *confirmTimer;
    NSInteger confirmSecondsLeft;
    NSString *prevOutput;
    NSString *prevMode;
    NSString *prevRot;
    NSString *prevRate;
    NSString *pendingOutput;
    NSString *pendingMode;
    NSString *pendingRot;
    NSString *pendingRate;
}
- (void) onRevertResolution: (id)sender;
@end

@implementation OS7DisplayPane
- (void) dealloc
{
    if (confirmTimer) {
        [confirmTimer invalidate];
        confirmTimer = nil;
    }
    if (confirmBox) {
        [confirmBox removeFromSuperview];
        [confirmBox release];
        confirmBox = nil;
    }
    [prevOutput release];
    [prevMode release];
    [prevRot release];
    [prevRate release];
    [pendingOutput release];
    [pendingMode release];
    [pendingRot release];
    [pendingRate release];
    [outputs release];
    [super dealloc];
}

- (void) _scanXrandr
{
    [outputs removeAllObjects];
    NSString *xr = runCap(@"xrandr --query");
    NSArray *lines = [xr componentsSeparatedByString: @"\n"];
    NSMutableDictionary *cur = nil;
    NSUInteger i;
    for (i = 0; i < [lines count]; i++) {
        NSString *line = [lines objectAtIndex: i];
        if ([line rangeOfString: @" connected"].location != NSNotFound) {
            NSArray *parts = [line componentsSeparatedByString: @" "];
            NSString *name = [parts count] > 0 ? [parts objectAtIndex: 0] : @"Virtual-1";
            BOOL isPrimary = ([line rangeOfString: @" primary "].location != NSNotFound);
            int x = 0, y = 0, w = 1024, h = 768;
            NSUInteger p;
            for (p = 1; p < [parts count]; p++) {
                NSString *tok = [parts objectAtIndex: p];
                if ([tok rangeOfString: @"x"].location != NSNotFound &&
                    [tok rangeOfString: @"+"].location != NSNotFound) {
                    NSArray *plus = [tok componentsSeparatedByString: @"+"];
                    if ([plus count] >= 3) {
                        NSArray *wh = [[plus objectAtIndex: 0] componentsSeparatedByString: @"x"];
                        if ([wh count] == 2) {
                            w = [[wh objectAtIndex: 0] intValue];
                            h = [[wh objectAtIndex: 1] intValue];
                        }
                        x = [[plus objectAtIndex: 1] intValue];
                        y = [[plus objectAtIndex: 2] intValue];
                    }
                    break;
                }
            }
            cur = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                name, @"name",
                [NSNumber numberWithBool: isPrimary], @"primary",
                [NSNumber numberWithInt: x], @"x",
                [NSNumber numberWithInt: y], @"y",
                [NSNumber numberWithInt: w], @"w",
                [NSNumber numberWithInt: h], @"h",
                [NSMutableArray array], @"modes",
                @"", @"currentMode",
                nil];
            [outputs addObject: cur];
        } else if ([line rangeOfString: @" disconnected"].location != NSNotFound) {
            cur = nil;
        } else if (cur && [line hasPrefix: @"   "]) {
            NSString *trim = [line stringByTrimmingCharactersInSet:
                              [NSCharacterSet whitespaceCharacterSet]];
            NSArray *parts = [trim componentsSeparatedByString: @" "];
            if ([parts count] > 0) {
                NSString *m = [parts objectAtIndex: 0];
                if ([m rangeOfString: @"x"].location != NSNotFound) {
                    NSMutableArray *modes = [cur objectForKey: @"modes"];
                    if (![modes containsObject: m]) [modes addObject: m];
                    if ([line rangeOfString: @"*"].location != NSNotFound) {
                        [cur setObject: m forKey: @"currentMode"];
                    }
                }
            }
        }
    }
    if ([outputs count] == 0) {
        [outputs addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
            @"Virtual-1", @"name",
            [NSNumber numberWithBool: YES], @"primary",
            [NSNumber numberWithInt: 0], @"x",
            [NSNumber numberWithInt: 0], @"y",
            [NSNumber numberWithInt: 1024], @"w",
            [NSNumber numberWithInt: 768], @"h",
            [NSMutableArray arrayWithObjects: @"1920x1080", @"1600x900", @"1440x900", @"1280x800", @"1024x768", nil], @"modes",
            @"1024x768", @"currentMode",
            nil]];
    }
    if (selectedIndex < 0 || selectedIndex >= (NSInteger)[outputs count]) {
        selectedIndex = 0;
    }
}

- (void) _syncControlsForSelection
{
    if ([outputs count] == 0) return;
    NSDictionary *d = [outputs objectAtIndex: selectedIndex];
    NSString *name = [d objectForKey: @"name"];
    int w = [[d objectForKey: @"w"] intValue];
    int h = [[d objectForKey: @"h"] intValue];
    BOOL prim = [[d objectForKey: @"primary"] boolValue];

    [selectedLabel setStringValue: [NSString stringWithFormat:
        @"Selected: Display %ld — %@ (%dx%d)%@",
        (long)(selectedIndex + 1), name, w, h, prim ? @"  [Primary]" : @""]];

    [resPopup removeAllItems];
    NSArray *modes = [d objectForKey: @"modes"];
    NSUInteger i;
    for (i = 0; i < [modes count]; i++) {
        [resPopup addItemWithTitle: [modes objectAtIndex: i]];
    }
    NSString *curMode = [d objectForKey: @"currentMode"];
    if (curMode && [curMode length] > 0 && [resPopup itemWithTitle: curMode]) {
        [resPopup selectItemWithTitle: curMode];
    }

    BOOL multi = ([outputs count] >= 2);
    [leftBtn setEnabled: multi];
    [rightBtn setEnabled: multi];
    [mirrorBtn setEnabled: multi];
    [primaryBtn setEnabled: !prim];

    [arrangeView setOutputs: outputs selectedIndex: selectedIndex];
}

- (NSView *) loadMainView
{
    if (_mainView) return _mainView;
    outputs = [[NSMutableArray alloc] init];
    selectedIndex = 0;
    [self _scanXrandr];

    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 520, 340)] autorelease];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 306, 480, 20)] autorelease];
    [hdr setStringValue: @"Monitors & Arrangement"];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v addSubview: hdr];

    arrangeView = [[[OS7DisplayArrangeView alloc] initWithFrame: NSMakeRect(20, 166, 480, 134)] autorelease];
    [arrangeView setTarget: self action: @selector(onSelectDisplay:)];
    [v addSubview: arrangeView];

    selectedLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 140, 480, 18)] autorelease];
    [selectedLabel setFont: [NSFont systemFontOfSize: 11.5]];
    [selectedLabel setBezeled: NO]; [selectedLabel setDrawsBackground: NO]; [selectedLabel setEditable: NO];
    [v addSubview: selectedLabel];

    leftBtn = [[[OS7DispFlatButton alloc] initWithFrame: NSMakeRect(20, 106, 94, 26)] autorelease];
    [leftBtn setTitle: @"< Left Of"];
    [leftBtn setTarget: self]; [leftBtn setAction: @selector(onArrangeLeft:)];
    [v addSubview: leftBtn];

    rightBtn = [[[OS7DispFlatButton alloc] initWithFrame: NSMakeRect(120, 106, 94, 26)] autorelease];
    [rightBtn setTitle: @"Right Of >"];
    [rightBtn setTarget: self]; [rightBtn setAction: @selector(onArrangeRight:)];
    [v addSubview: rightBtn];

    mirrorBtn = [[[OS7DispFlatButton alloc] initWithFrame: NSMakeRect(220, 106, 94, 26)] autorelease];
    [mirrorBtn setTitle: @"Mirror"];
    [mirrorBtn setTarget: self]; [mirrorBtn setAction: @selector(onArrangeMirror:)];
    [v addSubview: mirrorBtn];

    primaryBtn = [[[OS7DispFlatButton alloc] initWithFrame: NSMakeRect(320, 106, 94, 26)] autorelease];
    [primaryBtn setTitle: @"Set Primary"];
    [primaryBtn setTarget: self]; [primaryBtn setAction: @selector(onSetPrimary:)];
    [v addSubview: primaryBtn];

    OS7DispFlatButton *refBtn = [[[OS7DispFlatButton alloc] initWithFrame: NSMakeRect(420, 106, 80, 26)] autorelease];
    [refBtn setTitle: @"Detect"];
    [refBtn setTarget: self]; [refBtn setAction: @selector(onRefresh:)];
    [v addSubview: refBtn];

    NSTextField *t1 = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 72, 320, 20)] autorelease];
    [t1 setStringValue: @"Resolution, Rotation & Refresh Rate"];
    [t1 setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [t1 setBezeled: NO]; [t1 setDrawsBackground: NO]; [t1 setEditable: NO];
    [v addSubview: t1];

    resPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(20, 38, 140, 26) pullsDown: NO] autorelease];
    [v addSubview: resPopup];

    rotPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(168, 38, 106, 26) pullsDown: NO] autorelease];
    [rotPopup addItemsWithTitles: [NSArray arrayWithObjects: @"Normal", @"90° Left", @"180°", @"270° Right", nil]];
    [v addSubview: rotPopup];

    hzPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(282, 38, 92, 26) pullsDown: NO] autorelease];
    [hzPopup addItemsWithTitles: [NSArray arrayWithObjects: @"Auto Hz", @"60 Hz", @"75 Hz", nil]];
    [v addSubview: hzPopup];

    OS7DispFlatButton *applyBtn = [[[OS7DispFlatButton alloc] initWithFrame: NSMakeRect(384, 38, 116, 26)] autorelease];
    [applyBtn setTitle: @"Apply"];
    [applyBtn setTarget: self]; [applyBtn setAction: @selector(onApplyRes:)];
    [v addSubview: applyBtn];

    [self _syncControlsForSelection];

    _mainView = [v retain];
    return v;
}

- (void) _recacheAllWindows
{
    NSArray *wins = [NSApp windows];
    NSUInteger i;
    for (i = 0; i < [wins count]; i++) {
        NSWindow *w = [wins objectAtIndex: i];
        [[w contentView] setNeedsDisplay: YES];
        [w display];
    }
}

- (void) didUnselect
{
    [super didUnselect];
    if (confirmTimer) {
        [self onRevertResolution: nil];
    }
    [self performSelector: @selector(_recacheAllWindows) withObject: nil afterDelay: 0.05];
}

- (void) _finishResChange: (NSString *)mode
{
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"OS7DesktopColor"];
    if (!hex || [hex length] < 4) hex = @"#4a6984";
    [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xsetroot"
                             arguments: [NSArray arrayWithObjects: @"-solid", hex, nil]];

    /* Trigger a clean X11 expose/refresh without tearing down picom mid-redraw */
    runCap(@"command -v xrefresh >/dev/null 2>&1 && xrefresh >/dev/null 2>&1 || true");

    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"OS7ScreenResized" object: mode];

    [self _scanXrandr];
    [self _syncControlsForSelection];
    [self _recacheAllWindows];
}

- (void) onSelectDisplay: (NSNumber *)idxNum
{
    selectedIndex = [idxNum integerValue];
    [self _syncControlsForSelection];
}

- (void) onRefresh: (id)sender
{
    [self _scanXrandr];
    [self _syncControlsForSelection];
}

- (NSString *) _otherOutputName
{
    if ([outputs count] < 2) return nil;
    NSInteger other = (selectedIndex == 0) ? 1 : 0;
    return [[outputs objectAtIndex: other] objectForKey: @"name"];
}

- (void) _applyArrangeFlag: (NSString *)flag
{
    if ([outputs count] < 2) return;
    NSString *sel = [[outputs objectAtIndex: selectedIndex] objectForKey: @"name"];
    NSString *other = [self _otherOutputName];
    if (!sel || !other) return;
    [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xrandr"
                             arguments: [NSArray arrayWithObjects:
                                         @"--output", sel, @"--auto", flag, other, nil]];
    [self performSelector: @selector(_finishResChange:) withObject: @"arrange" afterDelay: 0.35];
}

- (void) onArrangeLeft: (id)sender   { [self _applyArrangeFlag: @"--left-of"]; }
- (void) onArrangeRight: (id)sender  { [self _applyArrangeFlag: @"--right-of"]; }
- (void) onArrangeMirror: (id)sender { [self _applyArrangeFlag: @"--same-as"]; }

- (void) onSetPrimary: (id)sender
{
    if ([outputs count] == 0) return;
    NSString *sel = [[outputs objectAtIndex: selectedIndex] objectForKey: @"name"];
    if (!sel) return;
    [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xrandr"
                             arguments: [NSArray arrayWithObjects: @"--output", sel, @"--primary", nil]];
    [self performSelector: @selector(_finishResChange:) withObject: @"primary" afterDelay: 0.35];
}

- (void) _applyXrandrOutput: (NSString *)outName mode: (NSString *)mode rotate: (NSString *)rot rate: (NSString *)rate
{
    if (!outName || !mode) return;
    if (!rot || [rot length] == 0) rot = @"normal";
    NSMutableArray *args = [NSMutableArray arrayWithObjects: @"--output", outName, @"--mode", mode, @"--rotate", rot, nil];
    if (rate && [rate length] > 0) {
        [args addObject: @"--rate"];
        [args addObject: rate];
    }
    NSTask *xr = [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xrandr" arguments: args];
    [xr waitUntilExit];
    if ([xr terminationStatus] != 0 && [args count] > 6) {
        NSArray *fallback = [NSArray arrayWithObjects: @"--output", outName, @"--mode", mode, @"--rotate", rot, nil];
        NSTask *xr2 = [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xrandr" arguments: fallback];
        [xr2 waitUntilExit];
    }
    int mw = 0, mh = 0;
    if (sscanf([mode UTF8String], "%dx%d", &mw, &mh) == 2 && mw >= 320 && mh >= 240) {
        if ([rot isEqualToString: @"left"] || [rot isEqualToString: @"right"]) {
            int tmp = mw; mw = mh; mh = tmp;
        }
        NSString *szStr = [NSString stringWithFormat: @"%d %d\n", mw, mh];
        [szStr writeToFile: @"/tmp/os7_screen_size" atomically: YES encoding: NSUTF8StringEncoding error: NULL];
    }
}

- (void) _saveDisplayOutput: (NSString *)outName mode: (NSString *)mode rotate: (NSString *)rot rate: (NSString *)rate
{
    if (!outName || !mode) return;
    if (!rot) rot = @"normal";
    if (!rate) rate = @"";
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject: outName forKey: @"OS7DisplayOutput"];
    [ud setObject: mode forKey: @"OS7DisplayMode"];
    [ud setObject: rot forKey: @"OS7DisplayRotate"];
    [ud setObject: rate forKey: @"OS7DisplayRate"];
    [ud synchronize];

    NSString *conf = [NSString stringWithFormat:
        @"output=%@\nmode=%@\nrotate=%@\nrate=%@\n", outName, mode, rot, rate];
    [[NSFileManager defaultManager] createDirectoryAtPath: @"/Library/Preferences"
                              withIntermediateDirectories: YES
                                               attributes: nil
                                                    error: NULL];
    [conf writeToFile: @"/Library/Preferences/display.conf"
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
}

- (void) _closeConfirmPanel
{
    if (confirmTimer) {
        [confirmTimer invalidate];
        confirmTimer = nil;
    }
    if (confirmBox) {
        [confirmBox removeFromSuperview];
        [confirmBox release];
        confirmBox = nil;
        confirmLabel = nil;
    }
}

- (void) _updateConfirmLabel
{
    if (!confirmLabel) return;
    NSString *fmt = OS7L(@"KeepResolutionFmt", @"Keep resolution %@? Reverting to %@ in %lds...");
    [confirmLabel setStringValue: [NSString stringWithFormat: fmt,
        pendingMode ?: @"", prevMode ?: @"", (long)confirmSecondsLeft]];
}

- (void) onKeepResolution: (id)sender
{
    [self _closeConfirmPanel];
    [self _saveDisplayOutput: pendingOutput mode: pendingMode rotate: pendingRot rate: pendingRate];
}

- (void) onRevertResolution: (id)sender
{
    [self _closeConfirmPanel];
    if (prevOutput && prevMode) {
        [self _applyXrandrOutput: prevOutput mode: prevMode rotate: prevRot rate: prevRate];
        [self performSelector: @selector(_finishResChange:) withObject: prevMode afterDelay: 0.35];
    }
}

- (void) _onConfirmTick: (NSTimer *)t
{
    confirmSecondsLeft--;
    if (confirmSecondsLeft <= 0) {
        [self onRevertResolution: nil];
        return;
    }
    [self _updateConfirmLabel];
}

- (void) _showConfirmPanel
{
    [self _closeConfirmPanel];
    if (![self mainView]) return;
    confirmSecondsLeft = 15;

    NSBox *box = [[NSBox alloc] initWithFrame: NSMakeRect(20.0, 12.0, 480.0, 82.0)];
    [box setBoxType: NSBoxCustom];
    [box setBorderType: NSLineBorder];
    [box setFillColor: [NSColor colorWithCalibratedRed: 0.96 green: 0.95 blue: 0.86 alpha: 1.0]];
    [box setBorderColor: [NSColor colorWithCalibratedWhite: 0.35 alpha: 1.0]];
    [box setBorderWidth: 1.5];
    [box setTitlePosition: NSNoTitle];
    confirmBox = box;

    NSView *cv = [box contentView];
    confirmLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(12.0, 42.0, 452.0, 24.0)] autorelease];
    [confirmLabel setEditable: NO];
    [confirmLabel setSelectable: NO];
    [confirmLabel setBezeled: NO];
    [confirmLabel setDrawsBackground: NO];
    [confirmLabel setFont: [NSFont boldSystemFontOfSize: 12.0]];
    [self _updateConfirmLabel];
    [cv addSubview: confirmLabel];

    OS7DispFlatButton *revertBtn = [[[OS7DispFlatButton alloc] initWithFrame: NSMakeRect(262.0, 10.0, 96.0, 26.0)] autorelease];
    [revertBtn setTitle: OS7L(@"Revert", @"Revert")];
    [revertBtn setTarget: self];
    [revertBtn setAction: @selector(onRevertResolution:)];
    [cv addSubview: revertBtn];

    OS7DispFlatButton *keepBtn = [[[OS7DispFlatButton alloc] initWithFrame: NSMakeRect(368.0, 10.0, 96.0, 26.0)] autorelease];
    [keepBtn setTitle: OS7L(@"Keep", @"Keep")];
    [keepBtn setTarget: self];
    [keepBtn setAction: @selector(onKeepResolution:)];
    [cv addSubview: keepBtn];

    [[self mainView] addSubview: confirmBox];
    [[[self mainView] window] makeKeyAndOrderFront: nil];
    confirmTimer = [NSTimer scheduledTimerWithTimeInterval: 1.0
                                                    target: self
                                                  selector: @selector(_onConfirmTick:)
                                                  userInfo: nil
                                                   repeats: YES];
}

- (void) onApplyRes: (id)sender
{
    if (confirmTimer) return;
    if ([outputs count] == 0) return;
    NSString *mode = [resPopup titleOfSelectedItem];
    if (!mode) return;
    NSDictionary *curOut = [outputs objectAtIndex: selectedIndex];
    NSString *out = [curOut objectForKey: @"name"];
    if (!out) out = @"Virtual-1";
    NSString *rotSel = [rotPopup titleOfSelectedItem];
    NSString *rot = @"normal";
    if ([rotSel hasPrefix: @"90"]) rot = @"left";
    else if ([rotSel hasPrefix: @"180"]) rot = @"inverted";
    else if ([rotSel hasPrefix: @"270"]) rot = @"right";

    NSString *hzSel = [hzPopup titleOfSelectedItem];
    NSString *rateVal = @"";
    if ([hzSel hasPrefix: @"60"]) rateVal = @"60";
    else if ([hzSel hasPrefix: @"75"]) rateVal = @"75";

    NSString *curMode = [curOut objectForKey: @"currentMode"];
    if (!curMode || [curMode length] == 0) {
        curMode = [NSString stringWithFormat: @"%dx%d",
                   [[curOut objectForKey: @"w"] intValue],
                   [[curOut objectForKey: @"h"] intValue]];
    }
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *curRot = [ud stringForKey: @"OS7DisplayRotate"];
    if (!curRot || [curRot length] == 0) curRot = @"normal";
    NSString *curRate = [ud stringForKey: @"OS7DisplayRate"];
    if (!curRate) curRate = @"";

    [prevOutput release]; prevOutput = [out copy];
    [prevMode release];   prevMode = [curMode copy];
    [prevRot release];    prevRot = [curRot copy];
    [prevRate release];   prevRate = [curRate copy];

    [pendingOutput release]; pendingOutput = [out copy];
    [pendingMode release];   pendingMode = [mode copy];
    [pendingRot release];    pendingRot = [rot copy];
    [pendingRate release];   pendingRate = [rateVal copy];

    [self _applyXrandrOutput: out mode: mode rotate: rot rate: rateVal];
    [self performSelector: @selector(_finishResChange:) withObject: mode afterDelay: 0.35];

    if (![mode isEqualToString: curMode] || ![rot isEqualToString: curRot]) {
        [self performSelector: @selector(_showConfirmPanel) withObject: nil afterDelay: 0.45];
    } else {
        [self _saveDisplayOutput: out mode: mode rotate: rot rate: rateVal];
    }
}
@end
