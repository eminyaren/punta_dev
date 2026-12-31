#import <AppKit/AppKit.h>
#import <PreferencePanes/NSPreferencePane.h>
#import <limits.h>
#import <math.h>
#import "../../PuntaKit/PuntaLocalize.h"
#import "../../PuntaKit/PuntaSecurity.h"

static NSString *runCapWithStatus(NSString *cmd, int *outStatus)
{
    if (outStatus) *outStatus = -1;
    NSTask *t = [[[NSTask alloc] init] autorelease];
    [t setLaunchPath: @"/bin/sh"];
    [t setArguments: [NSArray arrayWithObjects: @"-c", cmd, nil]];
    NSPipe *p = [NSPipe pipe];
    [t setStandardOutput: p];
    [t setStandardError: p];
    @try {
        [t launch];
        NSData *d = [[p fileHandleForReading] readDataToEndOfFile];
        [t waitUntilExit];
        if (outStatus) *outStatus = [t terminationStatus];
        return [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
    } @catch (NSException *e) {
        if (outStatus) *outStatus = -1;
        return @"";
    }
}

static NSString *runCap(NSString *cmd)
{
    return runCapWithStatus(cmd, NULL);
}

@interface PuntaDispFlatButton : NSButton
{
    BOOL _pressed;
}
@end

@implementation PuntaDispFlatButton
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

@interface PuntaDisplayArrangeView : NSView
{
    NSMutableArray *_outputs;
    NSInteger _selectedIndex;
    id _target;
    SEL _selectAction;
    SEL _arrangeAction;
    NSMutableArray *_rects;
    BOOL _dragging;
    double _scale;
    double _originX;
    double _originY;
    double _drawnH;
    int _minX;
    int _minY;
}
- (void) setOutputs: (NSMutableArray *)outputs selectedIndex: (NSInteger)idx;
- (void) setTarget: (id)t selectAction: (SEL)sa arrangeAction: (SEL)aa;
@end

@implementation PuntaDisplayArrangeView
- (id) initWithFrame: (NSRect)f
{
    self = [super initWithFrame: f];
    if (self) {
        _outputs = nil;
        _selectedIndex = 0;
        _rects = [[NSMutableArray alloc] init];
        _dragging = NO;
        _scale = 0.08;
    }
    return self;
}

- (void) dealloc
{
    [_outputs release];
    [_rects release];
    [super dealloc];
}

- (void) setOutputs: (NSMutableArray *)outputs selectedIndex: (NSInteger)idx
{
    [_outputs release];
    _outputs = [outputs retain];
    _selectedIndex = idx;
    [self setNeedsDisplay: YES];
}

- (void) setTarget: (id)t selectAction: (SEL)sa arrangeAction: (SEL)aa
{
    _target = t;
    _selectAction = sa;
    _arrangeAction = aa;
}

- (void) _computeTransform
{
    NSRect b = [self bounds];
    NSUInteger count = [_outputs count];
    if (count == 0) return;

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
    double padTop = 14.0;
    double padBot = 30.0;
    double availW = b.size.width - padX * 2.0;
    double availH = b.size.height - padTop - padBot;
    double scale = availW / totalW;
    if (availH / totalH < scale) scale = availH / totalH;
    if (scale > 0.11) scale = 0.11;
    if (scale < 0.015) scale = 0.015;

    _scale = scale;
    _minX = minX;
    _minY = minY;
    double drawnW = totalW * scale;
    _drawnH = totalH * scale;
    _originX = (b.size.width - drawnW) * 0.5;
    _originY = padBot + (availH - _drawnH) * 0.5;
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
        [PUNTAL(@"No connected displays detected", @"No connected displays detected")
            drawAtPoint: NSMakePoint(16, b.size.height * 0.5 - 8) withAttributes: attrs];
        return;
    }

    if (!_dragging) {
        [self _computeTransform];
    }

    NSUInteger i;
    for (i = 0; i < count; i++) {
        NSDictionary *d = [_outputs objectAtIndex: i];
        int x = [[d objectForKey: @"x"] intValue];
        int y = [[d objectForKey: @"y"] intValue];
        int w = [[d objectForKey: @"w"] intValue];
        int h = [[d objectForKey: @"h"] intValue];
        if (w <= 0) w = 1024;
        if (h <= 0) h = 768;

        double rx = _originX + (x - _minX) * _scale;
        double rw = w * _scale;
        double rh = h * _scale;
        double ry = _originY + _drawnH - ((y - _minY) * _scale) - rh;
        if (rw < 38.0) rw = 38.0;
        if (rh < 28.0) rh = 28.0;
        NSRect r = NSMakeRect(floor(rx) + 2.0, floor(ry) + 2.0, floor(rw) - 4.0, floor(rh) - 4.0);
        [_rects addObject: [NSValue valueWithRect: r]];

        /* Subtle drop shadow */
        [[NSColor colorWithCalibratedWhite: 0.72 alpha: 1.0] setFill];
        NSRectFill(NSOffsetRect(r, 2.0, -2.0));

        BOOL sel = ((NSInteger)i == _selectedIndex);
        if (sel) {
            [[NSColor colorWithCalibratedRed: 0.24 green: 0.54 blue: 0.16 alpha: 1.0] setFill];
        } else {
            [[NSColor colorWithCalibratedRed: 0.36 green: 0.49 blue: 0.62 alpha: 1.0] setFill];
        }
        NSRectFill(r);

        /* Primary top menu bar indicator inside monitor box */
        if ([[d objectForKey: @"primary"] boolValue]) {
            [[NSColor colorWithCalibratedWhite: 0.96 alpha: 0.92] setFill];
            NSRectFill(NSMakeRect(r.origin.x + 1.0, NSMaxY(r) - 6.0, r.size.width - 2.0, 5.0));
        }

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
            [NSFont boldSystemFontOfSize: (rh < 42.0 ? 14.0 : 18.0)], NSFontAttributeName,
            [NSColor whiteColor], NSForegroundColorAttributeName, nil];
        NSSize ns = [numStr sizeWithAttributes: numAttrs];
        [numStr drawAtPoint: NSMakePoint(NSMidX(r) - ns.width * 0.5, NSMidY(r) - ns.height * 0.5)
             withAttributes: numAttrs];

        NSString *cap = [NSString stringWithFormat: @"%@%@",
                         [d objectForKey: @"name"],
                         [[d objectForKey: @"primary"] boolValue] ? @" *" : @""];
        NSDictionary *capAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 9.5], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.18 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSSize cs = [cap sizeWithAttributes: capAttrs];
        [cap drawAtPoint: NSMakePoint(NSMidX(r) - cs.width * 0.5, r.origin.y - 13.0)
          withAttributes: capAttrs];
    }

    if (count >= 2) {
        NSString *hint = PUNTAL(@"DragMonitorsHint", @"Drag monitors to arrange  •  * = Primary");
        NSDictionary *hAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 9.5], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.42 alpha: 1.0], NSForegroundColorAttributeName, nil];
        [hint drawAtPoint: NSMakePoint(8.0, 4.0) withAttributes: hAttrs];
    }
}

- (void) _snapOutputAtIndex: (NSInteger)idx
{
    NSUInteger count = [_outputs count];
    if (idx < 0 || (NSUInteger)idx >= count || count < 2) return;

    NSMutableDictionary *cur = [_outputs objectAtIndex: idx];
    int x = [[cur objectForKey: @"x"] intValue];
    int y = [[cur objectForKey: @"y"] intValue];
    int w = [[cur objectForKey: @"w"] intValue];
    int h = [[cur objectForKey: @"h"] intValue];
    if (w <= 0) w = 1024;
    if (h <= 0) h = 768;

    int snapTol = (int)(18.0 / (_scale > 0.01 ? _scale : 0.05));
    if (snapTol < 100) snapTol = 100;
    if (snapTol > 350) snapTol = 350;

    int bestDx = snapTol + 1;
    int bestDy = snapTol + 1;
    int snapX = x;
    int snapY = y;

    NSUInteger i;
    for (i = 0; i < count; i++) {
        if ((NSInteger)i == idx) continue;
        NSDictionary *o = [_outputs objectAtIndex: i];
        NSNumber *oAct = [o objectForKey: @"active"];
        if (oAct != nil && ![oAct boolValue]) continue;
        int ox = [[o objectForKey: @"x"] intValue];
        int oy = [[o objectForKey: @"y"] intValue];
        int ow = [[o objectForKey: @"w"] intValue];
        int oh = [[o objectForKey: @"h"] intValue];
        if (ow <= 0) ow = 1024;
        if (oh <= 0) oh = 768;

        int candX[5] = { ox + ow, ox - w, ox, ox + ow - w, ox + (ow - w) / 2 };
        int candY[5] = { oy + oh, oy - h, oy, oy + oh - h, oy + (oh - h) / 2 };
        int k;
        for (k = 0; k < 5; k++) {
            int d = abs(x - candX[k]);
            if (d < bestDx) { bestDx = d; snapX = candX[k]; }
            int dy = abs(y - candY[k]);
            if (dy < bestDy) { bestDy = dy; snapY = candY[k]; }
        }
    }

    if (bestDx <= snapTol) x = snapX;
    if (bestDy <= snapTol) y = snapY;

    [cur setObject: [NSNumber numberWithInt: x] forKey: @"x"];
    [cur setObject: [NSNumber numberWithInt: y] forKey: @"y"];
}

- (void) _resolveOverlapsAndNormalizeForIndex: (NSInteger)idx
{
    NSUInteger count = [_outputs count];
    if (count == 0) return;

    if (idx >= 0 && (NSUInteger)idx < count && count >= 2) {
        NSMutableDictionary *cur = [_outputs objectAtIndex: idx];
        int x = [[cur objectForKey: @"x"] intValue];
        int y = [[cur objectForKey: @"y"] intValue];
        int w = [[cur objectForKey: @"w"] intValue];
        int h = [[cur objectForKey: @"h"] intValue];
        if (w <= 0) w = 1024;
        if (h <= 0) h = 768;

        /* Push out of any accidental overlap unless user deliberately dropped almost exactly on top */
        NSUInteger pass, i;
        for (pass = 0; pass < 4; pass++) {
            BOOL pushed = NO;
            for (i = 0; i < count; i++) {
                if ((NSInteger)i == idx) continue;
                NSDictionary *o = [_outputs objectAtIndex: i];
                NSNumber *oAct = [o objectForKey: @"active"];
                if (oAct != nil && ![oAct boolValue]) continue;
                int ox = [[o objectForKey: @"x"] intValue];
                int oy = [[o objectForKey: @"y"] intValue];
                int ow = [[o objectForKey: @"w"] intValue];
                int oh = [[o objectForKey: @"h"] intValue];
                if (ow <= 0) ow = 1024;
                if (oh <= 0) oh = 768;

                int ovX = (x + w < ox + ow ? x + w : ox + ow) - (x > ox ? x : ox);
                int ovY = (y + h < oy + oh ? y + h : oy + oh) - (y > oy ? y : oy);
                if (ovX > 0 && ovY > 0) {
                    int pushLeft  = (x + w) - ox;
                    int pushRight = (ox + ow) - x;
                    int pushUp    = (y + h) - oy;
                    int pushDown  = (oy + oh) - y;
                    int minPush = pushLeft;
                    int dir = 0;
                    if (pushRight < minPush) { minPush = pushRight; dir = 1; }
                    if (pushUp < minPush)    { minPush = pushUp;    dir = 2; }
                    if (pushDown < minPush)  { minPush = pushDown;  dir = 3; }
                    if (dir == 0) x = ox - w;
                    else if (dir == 1) x = ox + ow;
                    else if (dir == 2) y = oy - h;
                    else y = oy + oh;
                    pushed = YES;
                }
            }
            if (!pushed) break;
        }
        [cur setObject: [NSNumber numberWithInt: x] forKey: @"x"];
        [cur setObject: [NSNumber numberWithInt: y] forKey: @"y"];
    }

    /* Normalize active outputs so bounding box starts at (0, 0) for xrandr */
    int minX = INT_MAX, minY = INT_MAX;
    NSUInteger i;
    for (i = 0; i < count; i++) {
        NSDictionary *d = [_outputs objectAtIndex: i];
        NSNumber *actNum = [d objectForKey: @"active"];
        if (actNum != nil && ![actNum boolValue]) continue;
        int x = [[d objectForKey: @"x"] intValue];
        int y = [[d objectForKey: @"y"] intValue];
        if (x < minX) minX = x;
        if (y < minY) minY = y;
    }
    if (minX != INT_MAX && minY != INT_MAX && (minX != 0 || minY != 0)) {
        for (i = 0; i < count; i++) {
            NSMutableDictionary *d = [_outputs objectAtIndex: i];
            NSNumber *actNum = [d objectForKey: @"active"];
            if (actNum != nil && ![actNum boolValue]) continue;
            int x = [[d objectForKey: @"x"] intValue] - minX;
            int y = [[d objectForKey: @"y"] intValue] - minY;
            [d setObject: [NSNumber numberWithInt: x] forKey: @"x"];
            [d setObject: [NSNumber numberWithInt: y] forKey: @"y"];
        }
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint startPt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger hit = -1;
    NSInteger i;
    for (i = (NSInteger)[_rects count] - 1; i >= 0; i--) {
        NSRect r = [[_rects objectAtIndex: i] rectValue];
        if (NSPointInRect(startPt, r)) {
            hit = i;
            break;
        }
    }
    if (hit < 0) return;

    _selectedIndex = hit;
    [self setNeedsDisplay: YES];
    if (_target && _selectAction && [_target respondsToSelector: _selectAction]) {
        [_target performSelector: _selectAction withObject: [NSNumber numberWithInteger: _selectedIndex]];
    }

    if ([_outputs count] < 2) return;

    NSMutableDictionary *cur = [_outputs objectAtIndex: hit];
    int origX = [[cur objectForKey: @"x"] intValue];
    int origY = [[cur objectForKey: @"y"] intValue];
    BOOL moved = NO;
    _dragging = YES;

    NSEvent *next = nil;
    while ((next = [[self window] nextEventMatchingMask: NSLeftMouseUpMask | NSLeftMouseDraggedMask])) {
        if ([next type] == NSLeftMouseUp) break;
        NSPoint pt = [self convertPoint: [next locationInWindow] fromView: nil];
        double dx = pt.x - startPt.x;
        double dy = pt.y - startPt.y;
        if (!moved && (fabs(dx) > 4.0 || fabs(dy) > 4.0)) {
            moved = YES;
        }
        if (moved && _scale > 0.001) {
            int newX = origX + (int)lround(dx / _scale);
            int newY = origY - (int)lround(dy / _scale);
            [cur setObject: [NSNumber numberWithInt: newX] forKey: @"x"];
            [cur setObject: [NSNumber numberWithInt: newY] forKey: @"y"];
            [self _snapOutputAtIndex: hit];
            [self setNeedsDisplay: YES];
        }
    }

    _dragging = NO;
    if (moved) {
        [self _resolveOverlapsAndNormalizeForIndex: hit];
        [self setNeedsDisplay: YES];
        if (_target && _arrangeAction && [_target respondsToSelector: _arrangeAction]) {
            [_target performSelector: _arrangeAction withObject: nil];
        }
    } else {
        [self setNeedsDisplay: YES];
    }
}
@end

@interface PuntaDisplayPane : NSPreferencePane
{
    PuntaDisplayArrangeView *arrangeView;
    NSTextField *selectedLabel;
    NSPopUpButton *resPopup;
    NSPopUpButton *rotPopup;
    NSPopUpButton *hzPopup;
    NSButton *extendBtn;
    NSButton *mirrorBtn;
    NSButton *primaryBtn;
    NSMutableArray *outputs;
    NSInteger selectedIndex;
    NSView *confirmBox;
    NSTextField *confirmLabel;
    NSTimer *confirmTimer;
    NSInteger confirmSecondsLeft;
    NSArray *prevLayoutSnapshot;
    NSString *pendingSummary;
    NSString *prevSummary;
}
- (void) onRevertResolution: (id)sender;
@end

@implementation PuntaDisplayPane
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
    [prevLayoutSnapshot release];
    [pendingSummary release];
    [prevSummary release];
    [outputs release];
    [super dealloc];
}

- (NSArray *) _snapshotOutputs
{
    NSMutableArray *snap = [NSMutableArray arrayWithCapacity: [outputs count]];
    NSUInteger i;
    for (i = 0; i < [outputs count]; i++) {
        NSDictionary *d = [outputs objectAtIndex: i];
        [snap addObject: [NSMutableDictionary dictionaryWithDictionary: d]];
    }
    return snap;
}

- (BOOL) _isVerifiedHardwareLayout: (NSArray *)layout
{
    if (!layout || [layout count] == 0) return NO;
    BOOL hasActiveOutput = NO;
    NSUInteger i;
    for (i = 0; i < [layout count]; i++) {
        NSDictionary *d = [layout objectAtIndex: i];
        if (![d isKindOfClass: [NSDictionary class]]) return NO;
        if ([[d objectForKey: @"isPlaceholder"] boolValue]) return NO;
        NSString *nm = [d objectForKey: @"name"];
        if (!nm || [nm length] == 0) return NO;
        NSNumber *actNum = [d objectForKey: @"active"];
        BOOL isActive = (actNum == nil) ? YES : [actNum boolValue];
        if (isActive) {
            int w = [[d objectForKey: @"w"] intValue];
            int h = [[d objectForKey: @"h"] intValue];
            if (w >= 320 && h >= 240) {
                hasActiveOutput = YES;
            }
        }
    }
    return hasActiveOutput;
}

- (NSMutableArray *) _queryXrandrOutputsWithStatus: (int *)outStatus
{
    int xrStatus = -1;
    NSString *xr = runCapWithStatus(@"xrandr --query", &xrStatus);
    if (outStatus) *outStatus = xrStatus;
    NSMutableArray *parsed = [NSMutableArray array];
    NSArray *lines = [xr ? xr : @"" componentsSeparatedByString: @"\n"];
    NSMutableDictionary *cur = nil;
    NSUInteger i;
    for (i = 0; i < [lines count]; i++) {
        NSString *line = [lines objectAtIndex: i];
        if ([line rangeOfString: @" connected"].location != NSNotFound) {
            NSArray *parts = [line componentsSeparatedByString: @" "];
            NSString *name = [parts count] > 0 ? [parts objectAtIndex: 0] : @"";
            if ([name length] == 0) {
                cur = nil;
                continue;
            }
            BOOL isPrimary = ([line rangeOfString: @" primary "].location != NSNotFound);
            int x = 0, y = 0, w = 0, h = 0;
            BOOL hasGeom = NO;
            NSString *rot = @"normal";
            NSUInteger p;
            for (p = 1; p < [parts count]; p++) {
                NSString *tok = [parts objectAtIndex: p];
                if (!hasGeom &&
                    [tok rangeOfString: @"x"].location != NSNotFound &&
                    [tok rangeOfString: @"+"].location != NSNotFound) {
                    NSArray *plus = [tok componentsSeparatedByString: @"+"];
                    if ([plus count] >= 3) {
                        NSArray *wh = [[plus objectAtIndex: 0] componentsSeparatedByString: @"x"];
                        int pw = 0, ph = 0;
                        if ([wh count] == 2) {
                            pw = [[wh objectAtIndex: 0] intValue];
                            ph = [[wh objectAtIndex: 1] intValue];
                        }
                        if (pw >= 320 && ph >= 240) {
                            w = pw;
                            h = ph;
                            x = [[plus objectAtIndex: 1] intValue];
                            y = [[plus objectAtIndex: 2] intValue];
                            hasGeom = YES;
                            if (p + 1 < [parts count]) {
                                NSString *nextTok = [parts objectAtIndex: p + 1];
                                if ([nextTok isEqualToString: @"left"] ||
                                    [nextTok isEqualToString: @"right"] ||
                                    [nextTok isEqualToString: @"inverted"]) {
                                    rot = nextTok;
                                }
                            }
                        }
                    }
                    break;
                }
            }
            cur = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                name, @"name",
                [NSNumber numberWithBool: isPrimary], @"primary",
                [NSNumber numberWithBool: hasGeom], @"active",
                [NSNumber numberWithInt: x], @"x",
                [NSNumber numberWithInt: y], @"y",
                [NSNumber numberWithInt: w], @"w",
                [NSNumber numberWithInt: h], @"h",
                rot, @"rotate",
                @"", @"rate",
                [NSMutableArray array], @"modes",
                [NSMutableDictionary dictionary], @"modeRates",
                @"", @"currentMode",
                [NSNumber numberWithBool: NO], @"isPlaceholder",
                nil];
            [parsed addObject: cur];
        } else if ([line rangeOfString: @" disconnected"].location != NSNotFound) {
            cur = nil;
        } else if (cur && [line hasPrefix: @"  "]) {
            NSString *trim = [line stringByTrimmingCharactersInSet:
                              [NSCharacterSet whitespaceCharacterSet]];
            NSArray *rawParts = [trim componentsSeparatedByCharactersInSet:
                                 [NSCharacterSet whitespaceCharacterSet]];
            NSMutableArray *parts = [NSMutableArray array];
            NSUInteger pi;
            for (pi = 0; pi < [rawParts count]; pi++) {
                NSString *tok = [rawParts objectAtIndex: pi];
                if ([tok length] > 0) [parts addObject: tok];
            }
            if ([parts count] > 0) {
                NSString *m = [parts objectAtIndex: 0];
                if ([m rangeOfString: @"x"].location != NSNotFound) {
                    NSMutableArray *modes = [cur objectForKey: @"modes"];
                    NSMutableDictionary *modeRates = [cur objectForKey: @"modeRates"];
                    if (![modes containsObject: m]) [modes addObject: m];
                    NSMutableArray *ratesForMode = [modeRates objectForKey: m];
                    if (!ratesForMode) {
                        ratesForMode = [NSMutableArray array];
                        [modeRates setObject: ratesForMode forKey: m];
                    }
                    for (pi = 1; pi < [parts count]; pi++) {
                        NSString *tok = [parts objectAtIndex: pi];
                        BOOL isActive = ([tok rangeOfString: @"*"].location != NSNotFound);
                        NSString *cleanRate = [tok stringByReplacingOccurrencesOfString: @"*" withString: @""];
                        cleanRate = [cleanRate stringByReplacingOccurrencesOfString: @"+" withString: @""];
                        if ([cleanRate length] == 0) continue;
                        double hz = [cleanRate doubleValue];
                        if (hz >= 20.0 && hz <= 500.0) {
                            if (![ratesForMode containsObject: cleanRate]) {
                                [ratesForMode addObject: cleanRate];
                            }
                            if (isActive && [[cur objectForKey: @"active"] boolValue]) {
                                [cur setObject: m forKey: @"currentMode"];
                                [cur setObject: cleanRate forKey: @"rate"];
                            }
                        }
                    }
                }
            }
        }
    }
    return parsed;
}

- (BOOL) _scanXrandr
{
    int xrStatus = -1;
    NSMutableArray *parsed = [self _queryXrandrOutputsWithStatus: &xrStatus];
    if (xrStatus == 0 && [self _isVerifiedHardwareLayout: parsed]) {
        [outputs setArray: parsed];
        if (selectedIndex < 0 || selectedIndex >= (NSInteger)[outputs count]) {
            selectedIndex = 0;
        }
        return YES;
    }
    /* Failed query or zero connected displays: preserve last verified hardware list if available */
    if (![self _isVerifiedHardwareLayout: outputs] && [outputs count] == 0) {
        [outputs addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
            @"Virtual-1", @"name",
            [NSNumber numberWithBool: YES], @"primary",
            [NSNumber numberWithInt: 0], @"x",
            [NSNumber numberWithInt: 0], @"y",
            [NSNumber numberWithInt: 1024], @"w",
            [NSNumber numberWithInt: 768], @"h",
            @"normal", @"rotate",
            @"", @"rate",
            [NSMutableArray arrayWithObjects: @"1920x1080", @"1600x900", @"1440x900", @"1280x800", @"1024x768", nil], @"modes",
            [NSMutableDictionary dictionary], @"modeRates",
            @"1024x768", @"currentMode",
            [NSNumber numberWithBool: YES], @"isPlaceholder",
            nil]];
    }
    if (selectedIndex < 0 || selectedIndex >= (NSInteger)[outputs count]) {
        selectedIndex = 0;
    }
    return NO;
}

- (void) _syncHzPopupForOutput: (NSDictionary *)d mode: (NSString *)mode
{
    if (!hzPopup) return;
    [hzPopup removeAllItems];
    [hzPopup addItemWithTitle: PUNTAL(@"Auto Hz", @"Auto Hz")];

    NSDictionary *modeRates = [d objectForKey: @"modeRates"];
    NSArray *rates = (mode && modeRates) ? [modeRates objectForKey: mode] : nil;
    if (rates && [rates count] > 0) {
        NSUInteger ri;
        for (ri = 0; ri < [rates count]; ri++) {
            NSString *r = [rates objectAtIndex: ri];
            [hzPopup addItemWithTitle: [NSString stringWithFormat: @"%@ Hz", r]];
        }
    } else {
        [hzPopup addItemsWithTitles: [NSArray arrayWithObjects: @"60 Hz", @"75 Hz", @"120 Hz", @"144 Hz", nil]];
    }

    NSString *curRate = [d objectForKey: @"rate"];
    if (curRate && [curRate length] > 0) {
        NSString *exactTitle = [NSString stringWithFormat: @"%@ Hz", curRate];
        if ([hzPopup itemWithTitle: exactTitle]) {
            [hzPopup selectItemWithTitle: exactTitle];
        } else {
            double targetHz = [curRate doubleValue];
            NSInteger bestIdx = 0;
            double bestDiff = 0.05;
            NSInteger ti, tc = [hzPopup numberOfItems];
            for (ti = 1; ti < tc; ti++) {
                NSString *itTitle = [hzPopup itemTitleAtIndex: ti];
                double val = [itTitle doubleValue];
                double diff = fabs(val - targetHz);
                if (diff <= bestDiff) {
                    bestDiff = diff;
                    bestIdx = ti;
                }
            }
            [hzPopup selectItemAtIndex: bestIdx];
        }
    } else {
        [hzPopup selectItemAtIndex: 0];
    }
}

- (void) onModePopupChanged: (id)sender
{
    (void)sender;
    if ([outputs count] == 0) return;
    NSDictionary *d = [outputs objectAtIndex: selectedIndex];
    NSString *selMode = [resPopup titleOfSelectedItem];
    [self _syncHzPopupForOutput: d mode: selMode];
}

- (BOOL) _isOutputActive: (NSDictionary *)d
{
    if (!d) return NO;
    NSNumber *actNum = [d objectForKey: @"active"];
    return (actNum == nil) ? YES : [actNum boolValue];
}

- (NSUInteger) _activeOutputCount
{
    NSUInteger cnt = 0, i;
    for (i = 0; i < [outputs count]; i++) {
        if ([self _isOutputActive: [outputs objectAtIndex: i]]) cnt++;
    }
    return cnt;
}

- (void) _syncControlsForSelection
{
    if ([outputs count] == 0) return;
    NSDictionary *d = [outputs objectAtIndex: selectedIndex];
    NSString *name = [d objectForKey: @"name"];
    int x = [[d objectForKey: @"x"] intValue];
    int y = [[d objectForKey: @"y"] intValue];
    int w = [[d objectForKey: @"w"] intValue];
    int h = [[d objectForKey: @"h"] intValue];
    BOOL prim = [[d objectForKey: @"primary"] boolValue];
    BOOL selActive = [self _isOutputActive: d];

    [selectedLabel setStringValue: [NSString stringWithFormat:
        @"Display %ld/%lu — %@ (%dx%d @ %d,%d)%@%@",
        (long)(selectedIndex + 1), (unsigned long)[outputs count],
        name, w, h, x, y,
        prim ? @"  [Primary]" : @"",
        selActive ? @"" : PUNTAL(@"DisplayInactiveTag", @"  [Off]")]];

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
    [self _syncHzPopupForOutput: d mode: [resPopup titleOfSelectedItem]];

    NSString *rot = [d objectForKey: @"rotate"];
    if ([rot isEqualToString: @"left"]) [rotPopup selectItemAtIndex: 1];
    else if ([rot isEqualToString: @"inverted"]) [rotPopup selectItemAtIndex: 2];
    else if ([rot isEqualToString: @"right"]) [rotPopup selectItemAtIndex: 3];
    else [rotPopup selectItemAtIndex: 0];

    BOOL multiActive = ([self _activeOutputCount] >= 2);
    [extendBtn setEnabled: multiActive];
    [mirrorBtn setEnabled: multiActive];
    [primaryBtn setEnabled: (selActive && !prim)];

    [arrangeView setOutputs: outputs selectedIndex: selectedIndex];
}

- (NSView *) loadMainView
{
    if (_mainView) return _mainView;
    outputs = [[NSMutableArray alloc] init];
    selectedIndex = 0;
    [self _scanXrandr];

    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 520, 356)] autorelease];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 322, 480, 20)] autorelease];
    [hdr setStringValue: PUNTAL(@"Monitors & Arrangement", @"Monitors & Arrangement")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v addSubview: hdr];

    arrangeView = [[[PuntaDisplayArrangeView alloc] initWithFrame: NSMakeRect(20, 166, 480, 150)] autorelease];
    [arrangeView setTarget: self
              selectAction: @selector(onSelectDisplay:)
             arrangeAction: @selector(onArrangementDragged:)];
    [v addSubview: arrangeView];

    selectedLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 140, 480, 18)] autorelease];
    [selectedLabel setFont: [NSFont systemFontOfSize: 11.5]];
    [selectedLabel setBezeled: NO]; [selectedLabel setDrawsBackground: NO]; [selectedLabel setEditable: NO];
    [v addSubview: selectedLabel];

    extendBtn = [[[PuntaDispFlatButton alloc] initWithFrame: NSMakeRect(20, 106, 114, 26)] autorelease];
    [extendBtn setTitle: PUNTAL(@"Extend Row", @"Extend Row")];
    [extendBtn setTarget: self]; [extendBtn setAction: @selector(onExtendRow:)];
    [v addSubview: extendBtn];

    mirrorBtn = [[[PuntaDispFlatButton alloc] initWithFrame: NSMakeRect(142, 106, 114, 26)] autorelease];
    [mirrorBtn setTitle: PUNTAL(@"Mirror", @"Mirror")];
    [mirrorBtn setTarget: self]; [mirrorBtn setAction: @selector(onArrangeMirror:)];
    [v addSubview: mirrorBtn];

    primaryBtn = [[[PuntaDispFlatButton alloc] initWithFrame: NSMakeRect(264, 106, 124, 26)] autorelease];
    [primaryBtn setTitle: PUNTAL(@"Set Primary", @"Set Primary")];
    [primaryBtn setTarget: self]; [primaryBtn setAction: @selector(onSetPrimary:)];
    [v addSubview: primaryBtn];

    PuntaDispFlatButton *refBtn = [[[PuntaDispFlatButton alloc] initWithFrame: NSMakeRect(396, 106, 104, 26)] autorelease];
    [refBtn setTitle: PUNTAL(@"Detect", @"Detect")];
    [refBtn setTarget: self]; [refBtn setAction: @selector(onRefresh:)];
    [v addSubview: refBtn];

    NSTextField *t1 = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 72, 360, 20)] autorelease];
    [t1 setStringValue: PUNTAL(@"Resolution, Rotation & Refresh Rate", @"Resolution, Rotation & Refresh Rate")];
    [t1 setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [t1 setBezeled: NO]; [t1 setDrawsBackground: NO]; [t1 setEditable: NO];
    [v addSubview: t1];

    resPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(20, 38, 140, 26) pullsDown: NO] autorelease];
    [resPopup setTarget: self];
    [resPopup setAction: @selector(onModePopupChanged:)];
    [v addSubview: resPopup];

    rotPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(168, 38, 106, 26) pullsDown: NO] autorelease];
    [rotPopup addItemsWithTitles: [NSArray arrayWithObjects:
        PUNTAL(@"Normal", @"Normal"), PUNTAL(@"90° Left", @"90° Left"), @"180°", PUNTAL(@"270° Right", @"270° Right"), nil]];
    [v addSubview: rotPopup];

    hzPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(282, 38, 92, 26) pullsDown: NO] autorelease];
    [hzPopup addItemsWithTitles: [NSArray arrayWithObjects: PUNTAL(@"Auto Hz", @"Auto Hz"), @"60 Hz", @"75 Hz", @"120 Hz", @"144 Hz", nil]];
    [v addSubview: hzPopup];

    PuntaDispFlatButton *applyBtn = [[[PuntaDispFlatButton alloc] initWithFrame: NSMakeRect(384, 38, 116, 26)] autorelease];
    [applyBtn setTitle: PUNTAL(@"Apply", @"Apply")];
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

- (void) _publishScreenBoundsFromLayout: (NSArray *)layout
{
    if (![self _isVerifiedHardwareLayout: layout]) return;
    int maxX = 0, maxY = 0;
    int px = 0, py = 0, pw = 0, ph = 0;
    BOOL foundPrim = NO;
    NSUInteger i;
    for (i = 0; i < [layout count]; i++) {
        NSDictionary *d = [layout objectAtIndex: i];
        NSNumber *actNum = [d objectForKey: @"active"];
        BOOL isActive = (actNum == nil) ? YES : [actNum boolValue];
        if (!isActive) continue;
        int x = [[d objectForKey: @"x"] intValue];
        int y = [[d objectForKey: @"y"] intValue];
        int w = [[d objectForKey: @"w"] intValue];
        int h = [[d objectForKey: @"h"] intValue];
        if (w < 320 || h < 240) continue;
        if (x + w > maxX) maxX = x + w;
        if (y + h > maxY) maxY = y + h;
        if ([[d objectForKey: @"primary"] boolValue] || !foundPrim) {
            px = x; py = y; pw = w; ph = h;
            if ([[d objectForKey: @"primary"] boolValue]) foundPrim = YES;
        }
    }
    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir) return;
    if (maxX >= 320 && maxY >= 240) {
        NSString *szStr = [NSString stringWithFormat: @"%d %d\n", maxX, maxY];
        [szStr writeToFile: [rtDir stringByAppendingPathComponent: @"screen_size"]
                atomically: YES encoding: NSUTF8StringEncoding error: NULL];
    }
    if (pw >= 320 && ph >= 240) {
        NSString *pStr = [NSString stringWithFormat: @"%d %d %d %d\n", px, py, pw, ph];
        [pStr writeToFile: [rtDir stringByAppendingPathComponent: @"primary_screen"]
               atomically: YES encoding: NSUTF8StringEncoding error: NULL];
    }
    NSMutableString *monBuf = [NSMutableString string];
    for (i = 0; i < [layout count]; i++) {
        NSDictionary *d = [layout objectAtIndex: i];
        NSNumber *actNum = [d objectForKey: @"active"];
        if (actNum != nil && ![actNum boolValue]) continue;
        int x = [[d objectForKey: @"x"] intValue];
        int y = [[d objectForKey: @"y"] intValue];
        int w = [[d objectForKey: @"w"] intValue];
        int h = [[d objectForKey: @"h"] intValue];
        int isP = [[d objectForKey: @"primary"] boolValue] ? 1 : 0;
        if (w >= 320 && h >= 240) {
            [monBuf appendFormat: @"%d %d %d %d %d\n", x, y, w, h, isP];
        }
    }
    if ([monBuf length] > 0) {
        [monBuf writeToFile: [rtDir stringByAppendingPathComponent: @"monitors"]
                 atomically: YES encoding: NSUTF8StringEncoding error: NULL];
    }
}

- (BOOL) _applyLayout: (NSArray *)layout
{
    if (!layout || [layout count] == 0) return NO;

    NSMutableArray *args = [NSMutableArray array];
    NSMutableArray *fallbackArgs = [NSMutableArray array];
    BOOL hasRate = NO;
    NSUInteger i;
    for (i = 0; i < [layout count]; i++) {
        NSDictionary *d = [layout objectAtIndex: i];
        NSString *name = [d objectForKey: @"name"];
        if (!name || [name length] == 0) continue;
        NSNumber *actNum = [d objectForKey: @"active"];
        BOOL isActive = (actNum == nil) ? YES : [actNum boolValue];

        [args addObject: @"--output"]; [args addObject: name];
        [fallbackArgs addObject: @"--output"]; [fallbackArgs addObject: name];

        if (!isActive) {
            /* Preserve disabled connected outputs explicitly instead of turning them on via --auto (P45-04 / SYS-15) */
            [args addObject: @"--off"];
            [fallbackArgs addObject: @"--off"];
            continue;
        }

        NSString *mode = [d objectForKey: @"currentMode"];
        int x = [[d objectForKey: @"x"] intValue];
        int y = [[d objectForKey: @"y"] intValue];
        if (x < 0) x = 0;
        if (y < 0) y = 0;
        NSString *rot = [d objectForKey: @"rotate"];
        if (!rot || [rot length] == 0) rot = @"normal";
        NSString *rate = [d objectForKey: @"rate"];
        BOOL prim = [[d objectForKey: @"primary"] boolValue];

        NSString *posStr = [NSString stringWithFormat: @"%dx%d", x, y];

        if (mode && [mode length] > 0) {
            [args addObject: @"--mode"]; [args addObject: mode];
            [fallbackArgs addObject: @"--mode"]; [fallbackArgs addObject: mode];
        } else {
            [args addObject: @"--auto"];
            [fallbackArgs addObject: @"--auto"];
        }

        [args addObject: @"--pos"]; [args addObject: posStr];
        [fallbackArgs addObject: @"--pos"]; [fallbackArgs addObject: posStr];

        [args addObject: @"--rotate"]; [args addObject: rot];
        [fallbackArgs addObject: @"--rotate"]; [fallbackArgs addObject: rot];

        if (rate && [rate length] > 0) {
            [args addObject: @"--rate"]; [args addObject: rate];
            hasRate = YES;
        }
        if (prim) {
            [args addObject: @"--primary"];
            [fallbackArgs addObject: @"--primary"];
        }
    }
    if ([args count] == 0) return NO;

    BOOL appliedOk = NO;
    @try {
        NSTask *xr = [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xrandr" arguments: args];
        [xr waitUntilExit];
        if ([xr terminationStatus] == 0) {
            appliedOk = YES;
        } else if (hasRate) {
            NSTask *xr2 = [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xrandr" arguments: fallbackArgs];
            [xr2 waitUntilExit];
            if ([xr2 terminationStatus] == 0) {
                appliedOk = YES;
            }
        }
    } @catch (NSException *ex) {
        appliedOk = NO;
    }

    /* Always re-query actual active XRandR geometry; only publish verified hardware state */
    BOOL scanOk = [self _scanXrandr];
    if (appliedOk && scanOk) {
        [self _publishScreenBoundsFromLayout: outputs];
        return YES;
    }
    [self _syncControlsForSelection];
    return NO;
}

- (void) _saveFullLayout: (NSArray *)layout
{
    if (![self _isVerifiedHardwareLayout: layout]) return;

    NSMutableString *conf = [NSMutableString stringWithString:
        @"# Punta OS Multi-Monitor Layout\n# output|mode|x|y|rotate|rate|primary\n"];
    NSMutableArray *serialized = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [layout count]; i++) {
        NSDictionary *d = [layout objectAtIndex: i];
        NSString *name = [d objectForKey: @"name"] ?: @"";
        NSNumber *actNum = [d objectForKey: @"active"];
        BOOL isActive = (actNum == nil) ? YES : [actNum boolValue];
        NSString *mode = isActive ? ([d objectForKey: @"currentMode"] ?: @"") : @"off";
        int x = isActive ? [[d objectForKey: @"x"] intValue] : 0;
        int y = isActive ? [[d objectForKey: @"y"] intValue] : 0;
        NSString *rot = isActive ? ([d objectForKey: @"rotate"] ?: @"normal") : @"normal";
        NSString *rate = isActive ? ([d objectForKey: @"rate"] ?: @"") : @"";
        int prim = (isActive && [[d objectForKey: @"primary"] boolValue]) ? 1 : 0;
        NSString *line = [NSString stringWithFormat: @"%@|%@|%d|%d|%@|%@|%d",
                          name, mode, x, y, rot, rate, prim];
        [conf appendFormat: @"%@\n", line];
        [serialized addObject: line];
    }

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject: serialized forKey: @"PuntaDisplayLayout"];
    /* Also keep legacy single-output keys synced to active primary monitor */
    NSDictionary *pOut = nil;
    for (i = 0; i < [layout count]; i++) {
        NSDictionary *cand = [layout objectAtIndex: i];
        NSNumber *actNum = [cand objectForKey: @"active"];
        BOOL isActive = (actNum == nil) ? YES : [actNum boolValue];
        if (!isActive) continue;
        if (!pOut) pOut = cand;
        if ([[cand objectForKey: @"primary"] boolValue]) {
            pOut = cand;
            break;
        }
    }
    if (!pOut) pOut = [layout objectAtIndex: 0];
    [ud setObject: ([pOut objectForKey: @"name"] ?: @"") forKey: @"PuntaDisplayOutput"];
    [ud setObject: ([pOut objectForKey: @"currentMode"] ?: @"") forKey: @"PuntaDisplayMode"];
    [ud setObject: ([pOut objectForKey: @"rotate"] ?: @"normal") forKey: @"PuntaDisplayRotate"];
    [ud setObject: ([pOut objectForKey: @"rate"] ?: @"") forKey: @"PuntaDisplayRate"];
    [ud synchronize];

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *userPrefDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Library/Preferences"];
    [fm createDirectoryAtPath: userPrefDir withIntermediateDirectories: YES attributes: nil error: NULL];
    [conf writeToFile: [userPrefDir stringByAppendingPathComponent: @"displays.conf"]
           atomically: YES encoding: NSUTF8StringEncoding error: NULL];

    [fm createDirectoryAtPath: @"/Library/Preferences" withIntermediateDirectories: YES attributes: nil error: NULL];
    [conf writeToFile: @"/Library/Preferences/displays.conf"
           atomically: YES encoding: NSUTF8StringEncoding error: NULL];
}

- (void) _finishResChange: (NSString *)mode
{
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaDesktopColor"];
    if (!hex || [hex length] < 4) hex = @"#4a6984";
    [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xsetroot"
                             arguments: [NSArray arrayWithObjects: @"-solid", hex, nil]];

    if ([self _scanXrandr]) {
        [self _publishScreenBoundsFromLayout: outputs];
    }

    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaScreenResized" object: mode];

    [self _syncControlsForSelection];
    [self _recacheAllWindows];
}

- (void) onSelectDisplay: (NSNumber *)idxNum
{
    selectedIndex = [idxNum integerValue];
    [self _syncControlsForSelection];
}

- (void) onArrangementDragged: (id)sender
{
    if ([self _applyLayout: outputs]) {
        [self _saveFullLayout: outputs];
        [self performSelector: @selector(_finishResChange:) withObject: @"arrange" afterDelay: 0.30];
    }
}

- (void) onRefresh: (id)sender
{
    [self _scanXrandr];
    [self _syncControlsForSelection];
}

- (void) onExtendRow: (id)sender
{
    if ([self _activeOutputCount] < 2) return;
    int curX = 0;
    NSUInteger i;
    for (i = 0; i < [outputs count]; i++) {
        NSMutableDictionary *d = [outputs objectAtIndex: i];
        /* P46-08 / SYS-26: Only active outputs reserve horizontal space */
        if (![self _isOutputActive: d]) {
            [d setObject: [NSNumber numberWithInt: 0] forKey: @"x"];
            [d setObject: [NSNumber numberWithInt: 0] forKey: @"y"];
            continue;
        }
        int w = [[d objectForKey: @"w"] intValue];
        if (w < 320) continue;
        [d setObject: [NSNumber numberWithInt: curX] forKey: @"x"];
        [d setObject: [NSNumber numberWithInt: 0] forKey: @"y"];
        curX += w;
    }
    if ([self _applyLayout: outputs]) {
        [self _saveFullLayout: outputs];
        [self performSelector: @selector(_finishResChange:) withObject: @"extend" afterDelay: 0.30];
    }
}

- (void) onArrangeMirror: (id)sender
{
    if ([self _activeOutputCount] < 2) {
        NSRunAlertPanel(PUNTAL(@"Punta Display", @"Display"),
                        PUNTAL(@"DisplayMirrorNeedsTwoActiveMsg", @"At least two active displays are required for mirroring. Enable the disabled display with Apply first."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return;
    }
    NSUInteger i;
    for (i = 0; i < [outputs count]; i++) {
        NSMutableDictionary *d = [outputs objectAtIndex: i];
        if (![self _isOutputActive: d]) continue;
        [d setObject: [NSNumber numberWithInt: 0] forKey: @"x"];
        [d setObject: [NSNumber numberWithInt: 0] forKey: @"y"];
    }
    if ([self _applyLayout: outputs]) {
        [self _saveFullLayout: outputs];
        [self performSelector: @selector(_finishResChange:) withObject: @"mirror" afterDelay: 0.30];
    }
}

- (void) onSetPrimary: (id)sender
{
    if ([outputs count] == 0 || selectedIndex < 0 || selectedIndex >= (NSInteger)[outputs count]) return;
    NSDictionary *selOut = [outputs objectAtIndex: (NSUInteger)selectedIndex];
    if (![self _isOutputActive: selOut]) {
        /* P46-08 / SYS-27: Refuse setting an inactive output as primary without explicit activation */
        NSRunAlertPanel(PUNTAL(@"Punta Display", @"Display"),
                        PUNTAL(@"DisplayInactivePrimaryMsg", @"Enable this display with Apply before setting it as Primary."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return;
    }
    NSUInteger i;
    for (i = 0; i < [outputs count]; i++) {
        NSMutableDictionary *d = [outputs objectAtIndex: i];
        [d setObject: [NSNumber numberWithBool: ((NSInteger)i == selectedIndex)] forKey: @"primary"];
    }
    if ([self _applyLayout: outputs]) {
        [self _saveFullLayout: outputs];
        [self performSelector: @selector(_finishResChange:) withObject: @"primary" afterDelay: 0.30];
    }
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
    NSString *fmt = PUNTAL(@"KeepResolutionFmt", @"Keep resolution %@? Reverting to %@ in %lds...");
    [confirmLabel setStringValue: [NSString stringWithFormat: fmt,
        pendingSummary ?: @"", prevSummary ?: @"", (long)confirmSecondsLeft]];
}

- (void) onKeepResolution: (id)sender
{
    [self _closeConfirmPanel];
    [self _saveFullLayout: outputs];
}

- (void) onRevertResolution: (id)sender
{
    [self _closeConfirmPanel];
    BOOL revOk = NO;
    int qStatus = -1;
    NSMutableArray *liveConnected = [self _queryXrandrOutputsWithStatus: &qStatus];
    BOOL hasConnected = (qStatus == 0 && [liveConnected count] > 0);
    if (prevLayoutSnapshot && [self _isVerifiedHardwareLayout: prevLayoutSnapshot] && hasConnected) {
        NSMutableSet *liveNames = [NSMutableSet set];
        NSUInteger li;
        for (li = 0; li < [liveConnected count]; li++) {
            NSString *nm = [[liveConnected objectAtIndex: li] objectForKey: @"name"];
            if (nm && [nm length] > 0) [liveNames addObject: nm];
        }
        BOOL allStillConnected = YES;
        for (li = 0; li < [prevLayoutSnapshot count]; li++) {
            NSString *nm = [[prevLayoutSnapshot objectAtIndex: li] objectForKey: @"name"];
            if (!nm || ![liveNames containsObject: nm]) {
                allStillConnected = NO;
                break;
            }
        }
        if (allStillConnected) {
            revOk = [self _applyLayout: prevLayoutSnapshot] && [self _isVerifiedHardwareLayout: outputs];
        }
    }
    if (revOk) {
        [self performSelector: @selector(_finishResChange:) withObject: (prevSummary ?: @"revert") afterDelay: 0.35];
        return;
    }

    /* Fallback (SYS-16): try safe --auto layout and verify at least one active geometry exists */
    BOOL autoRecovered = NO;
    if (hasConnected) {
        NSMutableArray *autoArgs = [NSMutableArray array];
        NSString *prevName = nil;
        NSString *firstName = nil;
        NSUInteger ai;
        for (ai = 0; ai < [liveConnected count]; ai++) {
            NSString *nm = [[liveConnected objectAtIndex: ai] objectForKey: @"name"];
            if (!nm || [nm length] == 0) continue;
            if (!firstName) firstName = nm;
            [autoArgs addObject: @"--output"]; [autoArgs addObject: nm];
            [autoArgs addObject: @"--auto"];
            if (!prevName) {
                [autoArgs addObject: @"--pos"]; [autoArgs addObject: @"0x0"];
                [autoArgs addObject: @"--rotate"]; [autoArgs addObject: @"normal"];
                [autoArgs addObject: @"--primary"];
            } else {
                [autoArgs addObject: @"--right-of"]; [autoArgs addObject: prevName];
            }
            prevName = nm;
        }
        if ([autoArgs count] > 0) {
            @try {
                NSTask *xrAuto = [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xrandr" arguments: autoArgs];
                [xrAuto waitUntilExit];
                if ([xrAuto terminationStatus] == 0 && [self _scanXrandr] &&
                    [self _isVerifiedHardwareLayout: outputs]) {
                    autoRecovered = YES;
                }
            } @catch (NSException *ex) {
            }
        }
        if (!autoRecovered && firstName) {
            NSArray *singleArgs = [NSArray arrayWithObjects:
                @"--output", firstName, @"--auto", @"--pos", @"0x0",
                @"--rotate", @"normal", @"--primary", nil];
            @try {
                NSTask *xrOne = [NSTask launchedTaskWithLaunchPath: @"/usr/bin/xrandr" arguments: singleArgs];
                [xrOne waitUntilExit];
                if ([xrOne terminationStatus] == 0 && [self _scanXrandr] &&
                    [self _isVerifiedHardwareLayout: outputs]) {
                    autoRecovered = YES;
                }
            } @catch (NSException *ex) {
            }
        }
    }

    NSRunAlertPanel(PUNTAL(@"Punta Display", @"Display"),
                    PUNTAL(@"OperationFailed", @"Operation failed."),
                    PUNTAL(@"OK", @"OK"), nil, nil);
    if (autoRecovered) {
        [self _publishScreenBoundsFromLayout: outputs];
        NSString *actualMode = @"revert";
        NSUInteger oi;
        for (oi = 0; oi < [outputs count]; oi++) {
            NSDictionary *od = [outputs objectAtIndex: oi];
            if ([[od objectForKey: @"active"] boolValue]) {
                NSString *cm = [od objectForKey: @"currentMode"];
                if (cm && [cm length] > 0) actualMode = cm;
                if ([[od objectForKey: @"primary"] boolValue]) break;
            }
        }
        [self performSelector: @selector(_finishResChange:) withObject: actualMode afterDelay: 0.35];
    } else {
        /* Never publish prevSummary when recovery failed to establish any active output */
        [self _syncControlsForSelection];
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

    PuntaDispFlatButton *revertBtn = [[[PuntaDispFlatButton alloc] initWithFrame: NSMakeRect(262.0, 10.0, 96.0, 26.0)] autorelease];
    [revertBtn setTitle: PUNTAL(@"Revert", @"Revert")];
    [revertBtn setTarget: self];
    [revertBtn setAction: @selector(onRevertResolution:)];
    [cv addSubview: revertBtn];

    PuntaDispFlatButton *keepBtn = [[[PuntaDispFlatButton alloc] initWithFrame: NSMakeRect(368.0, 10.0, 96.0, 26.0)] autorelease];
    [keepBtn setTitle: PUNTAL(@"Keep", @"Keep")];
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
    NSMutableDictionary *curOut = [outputs objectAtIndex: selectedIndex];

    NSString *rotSel = [rotPopup titleOfSelectedItem];
    NSString *rot = @"normal";
    if ([rotSel hasPrefix: @"90"]) rot = @"left";
    else if ([rotSel hasPrefix: @"180"]) rot = @"inverted";
    else if ([rotSel hasPrefix: @"270"]) rot = @"right";

    NSString *rateVal = @"";
    if ([hzPopup indexOfSelectedItem] > 0) {
        NSString *hzSel = [hzPopup titleOfSelectedItem];
        if (hzSel && [hzSel length] > 0) {
            NSString *num = [hzSel stringByReplacingOccurrencesOfString: @" Hz" withString: @""];
            num = [num stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
            if ([num doubleValue] >= 20.0 && [num doubleValue] <= 500.0) {
                rateVal = num;
            }
        }
    }

    NSString *curMode = [curOut objectForKey: @"currentMode"];
    if (!curMode || [curMode length] == 0) {
        curMode = [NSString stringWithFormat: @"%dx%d",
                   [[curOut objectForKey: @"w"] intValue],
                   [[curOut objectForKey: @"h"] intValue]];
    }
    NSString *curRot = [curOut objectForKey: @"rotate"] ?: @"normal";

    [prevLayoutSnapshot release];
    prevLayoutSnapshot = [[self _snapshotOutputs] retain];
    [prevSummary release];    prevSummary = [curMode copy];
    [pendingSummary release]; pendingSummary = [mode copy];

    int mw = 0, mh = 0;
    if (sscanf([mode UTF8String], "%dx%d", &mw, &mh) == 2 && mw >= 320 && mh >= 240) {
        if ([rot isEqualToString: @"left"] || [rot isEqualToString: @"right"]) {
            int tmp = mw; mw = mh; mh = tmp;
        }
        [curOut setObject: [NSNumber numberWithInt: mw] forKey: @"w"];
        [curOut setObject: [NSNumber numberWithInt: mh] forKey: @"h"];
    }
    [curOut setObject: [NSNumber numberWithBool: YES] forKey: @"active"];
    [curOut setObject: mode forKey: @"currentMode"];
    [curOut setObject: rot forKey: @"rotate"];
    [curOut setObject: rateVal forKey: @"rate"];

    if (![self _applyLayout: outputs]) {
        /* Both primary and fallback xrandr failed: keep last working saved config intact */
        return;
    }
    [self performSelector: @selector(_finishResChange:) withObject: mode afterDelay: 0.35];

    if (![mode isEqualToString: curMode] || ![rot isEqualToString: curRot]) {
        [self performSelector: @selector(_showConfirmPanel) withObject: nil afterDelay: 0.45];
    } else {
        [self _saveFullLayout: outputs];
    }
}
@end
