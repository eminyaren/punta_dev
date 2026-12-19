#ifndef PUNTA_TOOLBAR_H
#define PUNTA_TOOLBAR_H

#import <AppKit/AppKit.h>
#import "PuntaThemeTokens.h"
#import "PuntaTextFit.h"
#include <stdio.h>
#include <math.h>

/* ============================================================================
 * Punta OS Flat-Platinum Unified Toolbar, Vector Icons & Status Bar API
 *
 * Built on PuntaThemeTokens.h so future system themes apply automatically.
 * ============================================================================ */

static inline NSBezierPath *_puntaRoundRect(NSRect r, CGFloat rad)
{
    NSBezierPath *p = [NSBezierPath bezierPath];
    CGFloat maxR = MIN(r.size.width, r.size.height) * 0.5;
    if (rad > maxR) rad = maxR;
    if (rad < 0.5) {
        [p appendBezierPathWithRect: r];
        return p;
    }
    CGFloat minX = NSMinX(r), midX = NSMidX(r), maxX = NSMaxX(r);
    CGFloat minY = NSMinY(r), midY = NSMidY(r), maxY = NSMaxY(r);
    [p moveToPoint: NSMakePoint(minX, midY)];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(minX, maxY) toPoint: NSMakePoint(midX, maxY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(maxX, maxY) toPoint: NSMakePoint(maxX, midY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(maxX, minY) toPoint: NSMakePoint(midX, minY) radius: rad];
    [p appendBezierPathWithArcFromPoint: NSMakePoint(minX, minY) toPoint: NSMakePoint(minX, midY) radius: rad];
    [p closePath];
    return p;
}

/* Official Lucide icon font lookup (PuntaFonts/lucide.ttf -> /Library/Fonts/lucide.ttf) */
static inline NSFont *puntaLucideFont(CGFloat pt)
{
    NSFont *f = [NSFont fontWithName: @"lucide" size: pt];
    if (!f) f = [NSFont fontWithName: @"Lucide" size: pt];
    return f;
}

static inline NSString *puntaLucideGlyph(NSString *name)
{
    if (!name) return nil;
    unichar ch = 0;
    if ([name isEqualToString: @"back"])                                      ch = 0xe06e; /* chevron-left */
    else if ([name isEqualToString: @"forward"])                              ch = 0xe06f; /* chevron-right */
    else if ([name isEqualToString: @"up"])                                   ch = 0xe04a; /* arrow-up */
    else if ([name isEqualToString: @"reload"] || [name isEqualToString: @"refresh"]) ch = 0xe145; /* refresh-cw */
    else if ([name isEqualToString: @"stop"] || [name isEqualToString: @"close"])     ch = 0xe1b2; /* x */
    else if ([name isEqualToString: @"home"])                                 ch = 0xe0f5; /* home */
    else if ([name isEqualToString: @"open"])                                 ch = 0xe247; /* folder-open */
    else if ([name isEqualToString: @"folder"])                               ch = 0xe0d7; /* folder */
    else if ([name isEqualToString: @"new"])                                  ch = 0xe0c9; /* file-plus */
    else if ([name isEqualToString: @"save"])                                 ch = 0xe14d; /* save */
    else if ([name isEqualToString: @"add"] || [name isEqualToString: @"create"])     ch = 0xe13d; /* plus */
    else if ([name isEqualToString: @"remove"])                               ch = 0xe11c; /* minus */
    else if ([name isEqualToString: @"zoom-in"])                              ch = 0xe1b6; /* zoom-in */
    else if ([name isEqualToString: @"zoom-out"])                             ch = 0xe1b7; /* zoom-out */
    else if ([name isEqualToString: @"fit"])                                  ch = 0xe257; /* scan */
    else if ([name isEqualToString: @"rotate-left"])                          ch = 0xe148; /* rotate-ccw */
    else if ([name isEqualToString: @"rotate-right"])                         ch = 0xe149; /* rotate-cw */
    else if ([name isEqualToString: @"downloads"] || [name isEqualToString: @"extract-here"]) ch = 0xe0b2; /* download */
    else if ([name isEqualToString: @"extract-to"])                           ch = 0xe337; /* folder-output */
    else if ([name isEqualToString: @"cut"])                                  ch = 0xe14e; /* scissors */
    else if ([name isEqualToString: @"copy"])                                 ch = 0xe09e; /* copy */
    else if ([name isEqualToString: @"paste"])                                ch = 0xe085; /* clipboard */
    else if ([name isEqualToString: @"undo"])                                 ch = 0xe2a1; /* undo-2 */
    else if ([name isEqualToString: @"sidebar"])                              ch = 0xe12a; /* panel-left */
    else if ([name isEqualToString: @"theme"])                                ch = 0xe2b2; /* sun-moon */
    else if ([name isEqualToString: @"trash"])                                ch = 0xe18e; /* trash-2 */
    else if ([name isEqualToString: @"search"])                               ch = 0xe151; /* search */
    else if ([name isEqualToString: @"star"])                                 ch = 0xe176; /* star */
    else if ([name isEqualToString: @"info"])                                 ch = 0xe0f9; /* info */
    else if ([name isEqualToString: @"calendar"])                             ch = 0xe063; /* calendar */
    else if ([name isEqualToString: @"screen"] || [name isEqualToString: @"full"])    ch = 0xe11d; /* monitor */
    else if ([name isEqualToString: @"region"] || [name isEqualToString: @"crop"])    ch = 0xe0ab; /* crop */
    else if ([name isEqualToString: @"timer"])                                ch = 0xe1e0; /* timer */
    else if ([name isEqualToString: @"chevron-up"])                           ch = 0xe070; /* chevron-up */
    else if ([name isEqualToString: @"chevron-down"])                         ch = 0xe06d; /* chevron-down */
    else if ([name isEqualToString: @"layout-grid"] || [name isEqualToString: @"view-icons"]) ch = 0xe0ff; /* layout-grid */
    else if ([name isEqualToString: @"list"] || [name isEqualToString: @"view-list"])         ch = 0xe106; /* list */
    else if ([name isEqualToString: @"table-properties"] || [name isEqualToString: @"view-detailed"]) ch = 0xe4db; /* table-properties */
    else if ([name isEqualToString: @"layout-list"])                          ch = 0xe1d9; /* layout-list */
    else if ([name isEqualToString: @"columns-3"] || [name isEqualToString: @"view-columns"]) ch = 0xe099; /* columns-3 */
    else if ([name isEqualToString: @"folder-plus"])                          ch = 0xe0d9; /* folder-plus */
    else if ([name isEqualToString: @"volume-2"])                             ch = 0xe1ab; /* volume-2 */
    else if ([name isEqualToString: @"volume-1"])                             ch = 0xe1aa; /* volume-1 */
    else if ([name isEqualToString: @"volume-x"])                             ch = 0xe1ac; /* volume-x */
    else if ([name isEqualToString: @"wifi"])                                 ch = 0xe1ae; /* wifi */
    else if ([name isEqualToString: @"wifi-off"])                             ch = 0xe1af; /* wifi-off */
    else if ([name isEqualToString: @"plug"])                                 ch = 0xe37f; /* plug */
    else if ([name isEqualToString: @"power"])                                ch = 0xe140; /* power */
    else if ([name isEqualToString: @"battery"])                              ch = 0xe053; /* battery */
    else if ([name isEqualToString: @"battery-charging"])                     ch = 0xe054; /* battery-charging */
    else if ([name isEqualToString: @"battery-full"])                         ch = 0xe055; /* battery-full */
    else if ([name isEqualToString: @"battery-low"])                          ch = 0xe056; /* battery-low */
    else if ([name isEqualToString: @"battery-medium"])                       ch = 0xe057; /* battery-medium */
    if (ch == 0) return nil;
    return [NSString stringWithCharacters: &ch length: 1];
}

static inline BOOL puntaDrawLucideGlyphCentered(NSString *name, NSRect rect, CGFloat pt, NSColor *color)
{
    NSString *glyph = puntaLucideGlyph(name);
    NSFont *lf = glyph ? puntaLucideFont(pt) : nil;
    if (!glyph || !lf) return NO;
    NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
        lf, NSFontAttributeName,
        color ? color : puntaColorTextPrimary(), NSForegroundColorAttributeName,
        nil];
    NSSize gsz = [glyph sizeWithAttributes: attrs];
    [glyph drawAtPoint: NSMakePoint(round(NSMidX(rect) - gsz.width / 2.0),
                                    round(NSMidY(rect) - gsz.height / 2.0))
        withAttributes: attrs];
    return YES;
}

/* Crisp 1.75 px stroke monochrome vector icon renderer (fallback when Lucide font unavailable) */
static inline NSImage *puntaVectorIcon(NSString *name, NSColor *color, CGFloat px)
{
    if (px < 10.0) px = 16.0;
    NSColor *ink = color ? color : [NSColor colorWithCalibratedRed: 0.17 green: 0.17 blue: 0.20 alpha: 1.0];
    NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(px, px)] autorelease];
    [img lockFocus];
    [[NSColor clearColor] set];
    NSRectFill(NSMakeRect(0, 0, px, px));

    NSAffineTransform *xf = [NSAffineTransform transform];
    [xf scaleBy: px / 24.0];
    [xf concat];

    [ink setStroke];
    [ink setFill];

    NSBezierPath *p = [NSBezierPath bezierPath];
    [p setLineWidth: 1.85];
    [p setLineCapStyle: NSRoundLineCapStyle];
    [p setLineJoinStyle: NSRoundLineJoinStyle];

    /* Coordinate system: GNUstep bottom-left origin (y=0 bottom, y=24 top) */
    if ([name isEqualToString: @"back"]) {
        [p moveToPoint: NSMakePoint(15.0, 19.0)];
        [p lineToPoint: NSMakePoint(8.5, 12.0)];
        [p lineToPoint: NSMakePoint(15.0, 5.0)];
    } else if ([name isEqualToString: @"forward"]) {
        [p moveToPoint: NSMakePoint(9.0, 19.0)];
        [p lineToPoint: NSMakePoint(15.5, 12.0)];
        [p lineToPoint: NSMakePoint(9.0, 5.0)];
    } else if ([name isEqualToString: @"up"]) {
        [p moveToPoint: NSMakePoint(12.0, 5.0)];
        [p lineToPoint: NSMakePoint(12.0, 19.0)];
        [p moveToPoint: NSMakePoint(6.5, 13.5)];
        [p lineToPoint: NSMakePoint(12.0, 19.0)];
        [p lineToPoint: NSMakePoint(17.5, 13.5)];
    } else if ([name isEqualToString: @"reload"] || [name isEqualToString: @"refresh"]) {
        [p appendBezierPathWithArcWithCenter: NSMakePoint(12.0, 12.0) radius: 7.5 startAngle: 45.0 endAngle: 350.0 clockwise: NO];
        [p moveToPoint: NSMakePoint(17.0, 19.5)];
        [p lineToPoint: NSMakePoint(17.5, 15.0)];
        [p lineToPoint: NSMakePoint(13.0, 15.5)];
    } else if ([name isEqualToString: @"stop"] || [name isEqualToString: @"close"]) {
        [p moveToPoint: NSMakePoint(6.5, 6.5)];
        [p lineToPoint: NSMakePoint(17.5, 17.5)];
        [p moveToPoint: NSMakePoint(17.5, 6.5)];
        [p lineToPoint: NSMakePoint(6.5, 17.5)];
    } else if ([name isEqualToString: @"home"]) {
        [p moveToPoint: NSMakePoint(3.5, 12.5)];
        [p lineToPoint: NSMakePoint(12.0, 20.0)];
        [p lineToPoint: NSMakePoint(20.5, 12.5)];
        [p moveToPoint: NSMakePoint(6.0, 14.0)];
        [p lineToPoint: NSMakePoint(6.0, 4.5)];
        [p lineToPoint: NSMakePoint(18.0, 4.5)];
        [p lineToPoint: NSMakePoint(18.0, 14.0)];
    } else if ([name isEqualToString: @"open"] || [name isEqualToString: @"folder"]) {
        [p moveToPoint: NSMakePoint(3.5, 6.0)];
        [p lineToPoint: NSMakePoint(3.5, 17.5)];
        [p lineToPoint: NSMakePoint(9.5, 17.5)];
        [p lineToPoint: NSMakePoint(11.5, 15.5)];
        [p lineToPoint: NSMakePoint(20.5, 15.5)];
        [p lineToPoint: NSMakePoint(20.5, 6.0)];
        [p closePath];
    } else if ([name isEqualToString: @"new"]) {
        [p moveToPoint: NSMakePoint(6.0, 3.5)];
        [p lineToPoint: NSMakePoint(6.0, 20.5)];
        [p lineToPoint: NSMakePoint(14.0, 20.5)];
        [p lineToPoint: NSMakePoint(18.5, 16.0)];
        [p lineToPoint: NSMakePoint(18.5, 3.5)];
        [p closePath];
        [p moveToPoint: NSMakePoint(12.0, 7.5)];
        [p lineToPoint: NSMakePoint(12.0, 13.5)];
        [p moveToPoint: NSMakePoint(9.0, 10.5)];
        [p lineToPoint: NSMakePoint(15.0, 10.5)];
    } else if ([name isEqualToString: @"save"]) {
        [p moveToPoint: NSMakePoint(4.5, 4.5)];
        [p lineToPoint: NSMakePoint(4.5, 19.5)];
        [p lineToPoint: NSMakePoint(16.0, 19.5)];
        [p lineToPoint: NSMakePoint(19.5, 16.0)];
        [p lineToPoint: NSMakePoint(19.5, 4.5)];
        [p closePath];
        [p moveToPoint: NSMakePoint(8.0, 19.5)];
        [p lineToPoint: NSMakePoint(8.0, 14.5)];
        [p lineToPoint: NSMakePoint(15.0, 14.5)];
        [p lineToPoint: NSMakePoint(15.0, 19.5)];
        [p moveToPoint: NSMakePoint(7.5, 4.5)];
        [p lineToPoint: NSMakePoint(7.5, 10.5)];
        [p lineToPoint: NSMakePoint(16.5, 10.5)];
        [p lineToPoint: NSMakePoint(16.5, 4.5)];
    } else if ([name isEqualToString: @"add"] || [name isEqualToString: @"create"] || [name isEqualToString: @"zoom-in"]) {
        [p moveToPoint: NSMakePoint(12.0, 5.5)];
        [p lineToPoint: NSMakePoint(12.0, 18.5)];
        [p moveToPoint: NSMakePoint(5.5, 12.0)];
        [p lineToPoint: NSMakePoint(18.5, 12.0)];
    } else if ([name isEqualToString: @"remove"] || [name isEqualToString: @"zoom-out"]) {
        [p moveToPoint: NSMakePoint(5.5, 12.0)];
        [p lineToPoint: NSMakePoint(18.5, 12.0)];
    } else if ([name isEqualToString: @"fit"]) {
        /* Four corner brackets */
        [p moveToPoint: NSMakePoint(4.5, 15.0)]; [p lineToPoint: NSMakePoint(4.5, 19.5)]; [p lineToPoint: NSMakePoint(9.0, 19.5)];
        [p moveToPoint: NSMakePoint(15.0, 19.5)]; [p lineToPoint: NSMakePoint(19.5, 19.5)]; [p lineToPoint: NSMakePoint(19.5, 15.0)];
        [p moveToPoint: NSMakePoint(4.5, 9.0)]; [p lineToPoint: NSMakePoint(4.5, 4.5)]; [p lineToPoint: NSMakePoint(9.0, 4.5)];
        [p moveToPoint: NSMakePoint(15.0, 4.5)]; [p lineToPoint: NSMakePoint(19.5, 4.5)]; [p lineToPoint: NSMakePoint(19.5, 9.0)];
    } else if ([name isEqualToString: @"rotate-left"]) {
        [p appendBezierPathWithArcWithCenter: NSMakePoint(12.5, 11.5) radius: 7.0 startAngle: 145.0 endAngle: 410.0 clockwise: NO];
        [p moveToPoint: NSMakePoint(5.5, 19.0)];
        [p lineToPoint: NSMakePoint(6.0, 14.5)];
        [p lineToPoint: NSMakePoint(10.5, 15.5)];
    } else if ([name isEqualToString: @"rotate-right"]) {
        [p appendBezierPathWithArcWithCenter: NSMakePoint(11.5, 11.5) radius: 7.0 startAngle: 35.0 endAngle: 130.0 clockwise: YES];
        [p moveToPoint: NSMakePoint(18.5, 19.0)];
        [p lineToPoint: NSMakePoint(18.0, 14.5)];
        [p lineToPoint: NSMakePoint(13.5, 15.5)];
    } else if ([name isEqualToString: @"downloads"] || [name isEqualToString: @"extract-here"]) {
        [p moveToPoint: NSMakePoint(12.0, 20.0)];
        [p lineToPoint: NSMakePoint(12.0, 8.5)];
        [p moveToPoint: NSMakePoint(7.5, 13.0)];
        [p lineToPoint: NSMakePoint(12.0, 8.5)];
        [p lineToPoint: NSMakePoint(16.5, 13.0)];
        [p moveToPoint: NSMakePoint(4.5, 4.5)];
        [p lineToPoint: NSMakePoint(19.5, 4.5)];
    } else if ([name isEqualToString: @"extract-to"]) {
        [p moveToPoint: NSMakePoint(13.5, 20.0)];
        [p lineToPoint: NSMakePoint(20.0, 20.0)];
        [p lineToPoint: NSMakePoint(20.0, 13.5)];
        [p moveToPoint: NSMakePoint(10.5, 10.5)];
        [p lineToPoint: NSMakePoint(20.0, 20.0)];
        [p moveToPoint: NSMakePoint(18.0, 10.0)];
        [p lineToPoint: NSMakePoint(18.0, 4.5)];
        [p lineToPoint: NSMakePoint(4.5, 4.5)];
        [p lineToPoint: NSMakePoint(4.5, 18.0)];
        [p lineToPoint: NSMakePoint(10.0, 18.0)];
    } else if ([name isEqualToString: @"cut"]) {
        [p appendBezierPathWithOvalInRect: NSMakeRect(4.0, 15.0, 4.5, 4.5)];
        [p appendBezierPathWithOvalInRect: NSMakeRect(4.0, 4.5, 4.5, 4.5)];
        [p moveToPoint: NSMakePoint(8.2, 6.8)]; [p lineToPoint: NSMakePoint(19.5, 18.5)];
        [p moveToPoint: NSMakePoint(8.2, 17.2)]; [p lineToPoint: NSMakePoint(19.5, 5.5)];
    } else if ([name isEqualToString: @"copy"]) {
        [p appendBezierPathWithRect: NSMakeRect(9.0, 4.0, 10.5, 11.5)];
        [p moveToPoint: NSMakePoint(6.5, 9.0)];
        [p lineToPoint: NSMakePoint(4.5, 9.0)];
        [p lineToPoint: NSMakePoint(4.5, 20.0)];
        [p lineToPoint: NSMakePoint(15.0, 20.0)];
        [p lineToPoint: NSMakePoint(15.0, 18.0)];
    } else if ([name isEqualToString: @"paste"]) {
        [p appendBezierPathWithRect: NSMakeRect(5.0, 3.5, 14.0, 15.5)];
        [p appendBezierPathWithRect: NSMakeRect(8.5, 17.5, 7.0, 3.0)];
    } else if ([name isEqualToString: @"undo"]) {
        [p moveToPoint: NSMakePoint(4.5, 15.5)];
        [p lineToPoint: NSMakePoint(8.5, 19.5)];
        [p moveToPoint: NSMakePoint(4.5, 15.5)];
        [p lineToPoint: NSMakePoint(8.5, 11.5)];
        [p moveToPoint: NSMakePoint(5.0, 15.5)];
        [p lineToPoint: NSMakePoint(14.5, 15.5)];
        [p appendBezierPathWithArcWithCenter: NSMakePoint(14.5, 10.5) radius: 5.0 startAngle: 90.0 endAngle: -90.0 clockwise: YES];
        [p lineToPoint: NSMakePoint(11.0, 5.5)];
    } else if ([name isEqualToString: @"sidebar"]) {
        [p appendBezierPathWithRect: NSMakeRect(3.5, 4.5, 17.0, 15.0)];
        [p moveToPoint: NSMakePoint(9.0, 4.5)];
        [p lineToPoint: NSMakePoint(9.0, 19.5)];
    } else if ([name isEqualToString: @"trash"]) {
        [p moveToPoint: NSMakePoint(4.0, 18.0)]; [p lineToPoint: NSMakePoint(20.0, 18.0)];
        [p moveToPoint: NSMakePoint(9.0, 18.0)]; [p lineToPoint: NSMakePoint(9.0, 20.5)];
        [p lineToPoint: NSMakePoint(15.0, 20.5)]; [p lineToPoint: NSMakePoint(15.0, 18.0)];
        [p moveToPoint: NSMakePoint(6.5, 18.0)]; [p lineToPoint: NSMakePoint(7.5, 4.5)];
        [p lineToPoint: NSMakePoint(16.5, 4.5)]; [p lineToPoint: NSMakePoint(17.5, 18.0)];
    } else if ([name isEqualToString: @"search"]) {
        [p appendBezierPathWithOvalInRect: NSMakeRect(4.5, 7.5, 11.5, 11.5)];
        [p moveToPoint: NSMakePoint(14.8, 9.2)];
        [p lineToPoint: NSMakePoint(20.0, 4.0)];
    } else if ([name isEqualToString: @"star"]) {
        int i;
        for (i = 0; i < 10; i++) {
            double ang = (90.0 + i * 36.0) * M_PI / 180.0;
            double rad = (i % 2 == 0) ? 8.5 : 3.8;
            NSPoint pt = NSMakePoint(12.0 + rad * cos(ang), 12.0 + rad * sin(ang));
            if (i == 0) [p moveToPoint: pt]; else [p lineToPoint: pt];
        }
        [p closePath];
    } else if ([name isEqualToString: @"info"]) {
        [p appendBezierPathWithOvalInRect: NSMakeRect(4.0, 4.0, 16.0, 16.0)];
        [p moveToPoint: NSMakePoint(12.0, 8.0)]; [p lineToPoint: NSMakePoint(12.0, 12.5)];
        [p moveToPoint: NSMakePoint(12.0, 15.8)]; [p lineToPoint: NSMakePoint(12.0, 16.2)];
    } else if ([name isEqualToString: @"calendar"]) {
        [p appendBezierPathWithRect: NSMakeRect(4.0, 4.0, 16.0, 14.5)];
        [p moveToPoint: NSMakePoint(4.0, 14.0)]; [p lineToPoint: NSMakePoint(20.0, 14.0)];
        [p moveToPoint: NSMakePoint(8.5, 18.5)]; [p lineToPoint: NSMakePoint(8.5, 20.5)];
        [p moveToPoint: NSMakePoint(15.5, 18.5)]; [p lineToPoint: NSMakePoint(15.5, 20.5)];
    } else {
        /* Fallback neutral dot */
        [p appendBezierPathWithOvalInRect: NSMakeRect(8.5, 8.5, 7.0, 7.0)];
    }

    [p stroke];
    [img unlockFocus];
    return img;
}

typedef enum {
    PuntaToolbarBtnFlat = 0,
    PuntaToolbarBtnSubtle = 1,
    PuntaToolbarBtnPrimary = 2
} PuntaToolbarBtnStyle;

@interface PuntaToolbarButton : NSButton
{
    NSString *_iconName;
    PuntaToolbarBtnStyle _btnStyle;
    BOOL _hovered;
    BOOL _activeToggle;
    NSTrackingRectTag _trackTag;
}
- (void) setIconName: (NSString *)name;
- (void) setBtnStyle: (PuntaToolbarBtnStyle)style;
- (void) setActiveToggle: (BOOL)active;
- (BOOL) isActiveToggle;
@end

@interface PuntaToolbarView : NSView
@end

@interface PuntaToolbarSeparator : NSView
@end

@interface PuntaStatusBarView : NSView
{
    NSTextField *_leftLabel;
    NSTextField *_rightLabel;
}
- (NSTextField *) leftLabel;
- (NSTextField *) rightLabel;
- (void) setLeftText: (NSString *)text tooltip: (NSString *)tip;
- (void) setRightText: (NSString *)text;
@end

#ifndef PUNTA_TOOLBAR_DECL_ONLY

@implementation PuntaToolbarButton

- (id) initWithFrame: (NSRect)frame
{
    self = [super initWithFrame: frame];
    if (self) {
        [self setBordered: NO];
        [self setBezelStyle: NSRoundedBezelStyle];
        [self setFont: [NSFont systemFontOfSize: 12.0]];
        _trackTag = 0;
    }
    return self;
}

- (void) dealloc
{
    if (_trackTag != 0) [self removeTrackingRect: _trackTag];
    [_iconName release];
    [super dealloc];
}

- (void) _updateTracking
{
    if (_trackTag != 0) {
        [self removeTrackingRect: _trackTag];
        _trackTag = 0;
    }
    if ([self window]) {
        _trackTag = [self addTrackingRect: [self bounds] owner: self userData: NULL assumeInside: NO];
    }
}

- (void) viewDidMoveToWindow { [super viewDidMoveToWindow]; [self _updateTracking]; }
- (void) setFrameSize: (NSSize)sz { [super setFrameSize: sz]; [self _updateTracking]; }
- (void) mouseEntered: (NSEvent *)ev { _hovered = YES; [self setNeedsDisplay: YES]; }
- (void) mouseExited: (NSEvent *)ev { _hovered = NO; [self setNeedsDisplay: YES]; }

- (void) setIconName: (NSString *)name
{
    [_iconName autorelease];
    _iconName = [name copy];
    [self setNeedsDisplay: YES];
}

- (void) setBtnStyle: (PuntaToolbarBtnStyle)style
{
    _btnStyle = style;
    [self setNeedsDisplay: YES];
}

- (void) setActiveToggle: (BOOL)active
{
    _activeToggle = active;
    [self setNeedsDisplay: YES];
}

- (BOOL) isActiveToggle { return _activeToggle; }

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    NSRect r = NSInsetRect(b, 0.5, 0.5);
    NSBezierPath *bg = _puntaRoundRect(r, 4.0);
    BOOL enabled = [self isEnabled];
    BOOL pressed = [[self cell] isHighlighted];
    NSColor *accent = puntaAccentColor(1.0);
    NSColor *fg = nil;

    if (_btnStyle == PuntaToolbarBtnPrimary) {
        NSColor *fill = enabled ? (pressed ? [accent shadowWithLevel: 0.22] : (_hovered ? [accent shadowWithLevel: 0.10] : accent))
                                : [NSColor colorWithCalibratedWhite: 0.80 alpha: 1.0];
        [fill setFill];
        [bg fill];
        [[fill shadowWithLevel: 0.18] setStroke];
        [bg setLineWidth: 1.0];
        [bg stroke];
        fg = enabled ? puntaContrastTextColor(fill) : [NSColor colorWithCalibratedWhite: 0.52 alpha: 1.0];
    } else if (_activeToggle) {
        [puntaAccentColor(pressed ? 0.24 : 0.15) setFill];
        [bg fill];
        [puntaAccentColor(0.42) setStroke];
        [bg setLineWidth: 1.0];
        [bg stroke];
        fg = enabled ? accent : [NSColor colorWithCalibratedWhite: 0.55 alpha: 1.0];
    } else if (_btnStyle == PuntaToolbarBtnSubtle) {
        NSColor *fill = !enabled ? puntaColorToolbarBg()
                      : pressed  ? puntaColorControlPressedBg()
                      : _hovered ? puntaColorControlHoverBg()
                                 : puntaColorControlBg();
        [fill setFill];
        [bg fill];
        [puntaColorBorder() setStroke];
        [bg setLineWidth: 1.0];
        [bg stroke];
        fg = enabled ? puntaColorTextPrimary() : puntaColorTextDisabled();
    } else {
        /* Flat iconic button: transparent at rest, crisp flat fill on hover/press */
        if (enabled && (pressed || _hovered)) {
            NSColor *fill = pressed ? puntaColorControlPressedBg() : puntaColorControlHoverBg();
            [fill setFill];
            [bg fill];
            [puntaColorBorder() setStroke];
            [bg setLineWidth: 1.0];
            [bg stroke];
        }
        fg = enabled ? puntaColorTextPrimary() : puntaColorTextDisabled();
    }

    NSString *title = [self title];
    BOOL hasTitle = (title && [title length] > 0);
    BOOL hasIcon = (_iconName && [_iconName length] > 0);
    CGFloat icoSz = 15.0;
    NSFont *icoFont = hasIcon ? puntaLucideFont(icoSz) : nil;
    NSString *glyph = (icoFont && hasIcon) ? puntaLucideGlyph(_iconName) : nil;

    if (hasIcon && !hasTitle) {
        if (glyph) {
            NSDictionary *gAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                icoFont, NSFontAttributeName, fg, NSForegroundColorAttributeName, nil];
            NSSize gsz = [glyph sizeWithAttributes: gAttrs];
            [glyph drawAtPoint: NSMakePoint(floor((b.size.width - gsz.width) * 0.5),
                                            floor((b.size.height - gsz.height) * 0.5))
                withAttributes: gAttrs];
        } else {
            NSImage *im = puntaVectorIcon(_iconName, fg, icoSz);
            CGFloat ix = floor((b.size.width - icoSz) * 0.5);
            CGFloat iy = floor((b.size.height - icoSz) * 0.5);
            NSGraphicsContext *ctx = [NSGraphicsContext currentContext];
            [ctx saveGraphicsState];
            if ([self isFlipped]) {
                NSAffineTransform *xf = [NSAffineTransform transform];
                [xf translateXBy: 0.0 yBy: b.size.height];
                [xf scaleXBy: 1.0 yBy: -1.0];
                [xf concat];
            }
            [im drawInRect: NSMakeRect(ix, iy, icoSz, icoSz) fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
            [ctx restoreGraphicsState];
        }
    } else if (hasIcon && hasTitle) {
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [self font] ? [self font] : [NSFont systemFontOfSize: 12.0], NSFontAttributeName,
            fg, NSForegroundColorAttributeName, nil];
        NSSize tsz = [title sizeWithAttributes: attrs];
        CGFloat gap = 5.0;
        CGFloat iconW = icoSz;
        NSDictionary *gAttrs = nil;
        NSSize gsz = NSMakeSize(icoSz, icoSz);
        if (glyph) {
            gAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                icoFont, NSFontAttributeName, fg, NSForegroundColorAttributeName, nil];
            gsz = [glyph sizeWithAttributes: gAttrs];
            iconW = gsz.width;
        }
        CGFloat total = iconW + gap + tsz.width;
        CGFloat x0 = floor((b.size.width - total) * 0.5);
        if (x0 < 6.0) x0 = 6.0;
        if (glyph) {
            [glyph drawAtPoint: NSMakePoint(x0, floor((b.size.height - gsz.height) * 0.5)) withAttributes: gAttrs];
        } else {
            NSImage *im = puntaVectorIcon(_iconName, fg, icoSz);
            NSGraphicsContext *ctx = [NSGraphicsContext currentContext];
            [ctx saveGraphicsState];
            if ([self isFlipped]) {
                NSAffineTransform *xf = [NSAffineTransform transform];
                [xf translateXBy: 0.0 yBy: b.size.height];
                [xf scaleXBy: 1.0 yBy: -1.0];
                [xf concat];
            }
            [im drawInRect: NSMakeRect(x0, floor((b.size.height - icoSz) * 0.5), icoSz, icoSz)
                  fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
            [ctx restoreGraphicsState];
        }
        [title drawAtPoint: NSMakePoint(x0 + iconW + gap, floor((b.size.height - tsz.height) * 0.5))
            withAttributes: attrs];
    } else if (hasTitle) {
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [self font] ? [self font] : [NSFont systemFontOfSize: 12.0], NSFontAttributeName,
            fg, NSForegroundColorAttributeName, nil];
        NSSize tsz = [title sizeWithAttributes: attrs];
        [title drawAtPoint: NSMakePoint(floor((b.size.width - tsz.width) * 0.5), floor((b.size.height - tsz.height) * 0.5))
            withAttributes: attrs];
    }
}

@end

@implementation PuntaToolbarView

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [puntaColorToolbarBg() setFill];
    NSRectFill(b);
    [puntaColorHairline() setFill];
    NSRectFill(NSMakeRect(0, 0, b.size.width, 1.0));
}

@end

@implementation PuntaToolbarSeparator

- (void) drawRect: (NSRect)dirtyRect
{
    [puntaColorSeparator() setFill];
    NSRectFill([self bounds]);
}

@end

@implementation PuntaStatusBarView

- (id) initWithFrame: (NSRect)frame
{
    self = [super initWithFrame: frame];
    if (self) {
        CGFloat w = frame.size.width;
        _leftLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(10.0, 3.0, MAX(80.0, w * 0.62 - 14.0), 17.0)] autorelease];
        [_leftLabel setFont: [NSFont systemFontOfSize: 11.0]];
        [_leftLabel setTextColor: [NSColor colorWithCalibratedRed: 0.34 green: 0.34 blue: 0.39 alpha: 1.0]];
        [_leftLabel setBezeled: NO]; [_leftLabel setDrawsBackground: NO]; [_leftLabel setEditable: NO];
        [_leftLabel setAutoresizingMask: NSViewWidthSizable];
        puntaConfigureStatusLabel(_leftLabel);
        [self addSubview: _leftLabel];

        _rightLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(MAX(90.0, w * 0.62), 3.0, MAX(60.0, w * 0.38 - 10.0), 17.0)] autorelease];
        [_rightLabel setFont: [NSFont systemFontOfSize: 11.0]];
        [_rightLabel setTextColor: [NSColor colorWithCalibratedRed: 0.34 green: 0.34 blue: 0.39 alpha: 1.0]];
        [_rightLabel setAlignment: NSRightTextAlignment];
        [_rightLabel setBezeled: NO]; [_rightLabel setDrawsBackground: NO]; [_rightLabel setEditable: NO];
        [_rightLabel setAutoresizingMask: NSViewMinXMargin];
        puntaConfigureStatusLabel(_rightLabel);
        [self addSubview: _rightLabel];
    }
    return self;
}

- (NSTextField *) leftLabel { return _leftLabel; }
- (NSTextField *) rightLabel { return _rightLabel; }

- (void) setLeftText: (NSString *)text tooltip: (NSString *)tip
{
    puntaSetStatusText(_leftLabel, text, tip);
}

- (void) setRightText: (NSString *)text
{
    puntaSetStatusText(_rightLabel, text, text);
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [puntaColorToolbarBg() setFill];
    NSRectFill(b);
    [puntaColorHairline() setFill];
    NSRectFill(NSMakeRect(0, b.size.height - 1.0, b.size.width, 1.0));
}

@end

#endif /* PUNTA_TOOLBAR_DECL_ONLY */

/* Convenience factory functions */
static inline PuntaToolbarView *puntaMakeToolbar(NSRect frame)
{
    PuntaToolbarView *tb = [[[PuntaToolbarView alloc] initWithFrame: frame] autorelease];
    [tb setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    return tb;
}

static inline PuntaToolbarSeparator *puntaToolbarSeparator(CGFloat x)
{
    return [[[PuntaToolbarSeparator alloc] initWithFrame: NSMakeRect(x, 9.0, 1.0, 18.0)] autorelease];
}

static inline PuntaToolbarButton *puntaToolbarIconButton(NSRect frame, NSString *iconName, NSString *tooltip, id target, SEL action)
{
    PuntaToolbarButton *b = [[[PuntaToolbarButton alloc] initWithFrame: frame] autorelease];
    [b setTitle: @""];
    [b setIconName: iconName];
    [b setBtnStyle: PuntaToolbarBtnFlat];
    if (tooltip) [b setToolTip: tooltip];
    [b setTarget: target];
    [b setAction: action];
    return b;
}

static inline PuntaToolbarButton *puntaToolbarSubtleButton(NSRect frame, NSString *title, NSString *tooltip, id target, SEL action)
{
    PuntaToolbarButton *b = [[[PuntaToolbarButton alloc] initWithFrame: frame] autorelease];
    [b setTitle: title ? title : @""];
    [b setBtnStyle: PuntaToolbarBtnSubtle];
    if (tooltip) [b setToolTip: tooltip];
    [b setTarget: target];
    [b setAction: action];
    return b;
}

static inline PuntaToolbarButton *puntaToolbarPrimaryButton(NSRect frame, NSString *iconName, NSString *title, NSString *tooltip, id target, SEL action)
{
    PuntaToolbarButton *b = [[[PuntaToolbarButton alloc] initWithFrame: frame] autorelease];
    [b setTitle: title ? title : @""];
    if (iconName) [b setIconName: iconName];
    [b setBtnStyle: PuntaToolbarBtnPrimary];
    if (tooltip) [b setToolTip: tooltip];
    [b setTarget: target];
    [b setAction: action];
    return b;
}

static inline PuntaStatusBarView *puntaMakeStatusBar(NSRect frame)
{
    PuntaStatusBarView *sb = [[[PuntaStatusBarView alloc] initWithFrame: frame] autorelease];
    [sb setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
    return sb;
}

#endif /* PUNTA_TOOLBAR_H */
