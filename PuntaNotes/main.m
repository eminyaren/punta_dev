#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaSDK.h"

/* ============================================================================
 * PuntaNotes — Tablı, Satır Numaralı, Sözdizimi Renklendirmeli ve Temalı Editör
 * ============================================================================ */

typedef enum {
    PuntaThemeLight = 0,
    PuntaThemeDark = 1,
    PuntaThemeSolarizedLight = 2,
    PuntaThemeSolarizedDark = 3
} PuntaNotesTheme;

typedef struct {
    NSColor *bg;
    NSColor *fg;
    NSColor *gutterBg;
    NSColor *gutterFg;
    NSColor *barBg;
    NSColor *barFg;
    NSColor *border;
    NSColor *kw;
    NSColor *str;
    NSColor *cmt;
    NSColor *num;
    NSColor *pre;
} PuntaThemePalette;

static PuntaThemePalette puntaPaletteForTheme(PuntaNotesTheme t)
{
    PuntaThemePalette p;
    if (t == PuntaThemeDark) {
        p.bg       = [NSColor colorWithCalibratedRed: 0.11 green: 0.12 blue: 0.15 alpha: 1.0];
        p.fg       = [NSColor colorWithCalibratedRed: 0.88 green: 0.90 blue: 0.94 alpha: 1.0];
        p.gutterBg = [NSColor colorWithCalibratedRed: 0.09 green: 0.10 blue: 0.12 alpha: 1.0];
        p.gutterFg = [NSColor colorWithCalibratedRed: 0.45 green: 0.48 blue: 0.56 alpha: 1.0];
        p.barBg    = [NSColor colorWithCalibratedRed: 0.15 green: 0.16 blue: 0.20 alpha: 1.0];
        p.barFg    = [NSColor colorWithCalibratedRed: 0.85 green: 0.88 blue: 0.92 alpha: 1.0];
        p.border   = [NSColor colorWithCalibratedRed: 0.24 green: 0.26 blue: 0.32 alpha: 1.0];
        p.kw       = [NSColor colorWithCalibratedRed: 0.55 green: 0.76 blue: 0.98 alpha: 1.0];
        p.str      = [NSColor colorWithCalibratedRed: 0.62 green: 0.86 blue: 0.56 alpha: 1.0];
        p.cmt      = [NSColor colorWithCalibratedRed: 0.48 green: 0.54 blue: 0.60 alpha: 1.0];
        p.num      = [NSColor colorWithCalibratedRed: 0.92 green: 0.72 blue: 0.44 alpha: 1.0];
        p.pre      = [NSColor colorWithCalibratedRed: 0.86 green: 0.56 blue: 0.88 alpha: 1.0];
    } else if (t == PuntaThemeSolarizedLight) {
        p.bg       = [NSColor colorWithCalibratedRed: 0.99 green: 0.96 blue: 0.89 alpha: 1.0];
        p.fg       = [NSColor colorWithCalibratedRed: 0.35 green: 0.43 blue: 0.46 alpha: 1.0];
        p.gutterBg = [NSColor colorWithCalibratedRed: 0.93 green: 0.91 blue: 0.84 alpha: 1.0];
        p.gutterFg = [NSColor colorWithCalibratedRed: 0.58 green: 0.63 blue: 0.63 alpha: 1.0];
        p.barBg    = [NSColor colorWithCalibratedRed: 0.93 green: 0.91 blue: 0.84 alpha: 1.0];
        p.barFg    = [NSColor colorWithCalibratedRed: 0.35 green: 0.43 blue: 0.46 alpha: 1.0];
        p.border   = [NSColor colorWithCalibratedRed: 0.82 green: 0.79 blue: 0.72 alpha: 1.0];
        p.kw       = [NSColor colorWithCalibratedRed: 0.15 green: 0.55 blue: 0.82 alpha: 1.0];
        p.str      = [NSColor colorWithCalibratedRed: 0.16 green: 0.63 blue: 0.60 alpha: 1.0];
        p.cmt      = [NSColor colorWithCalibratedRed: 0.58 green: 0.63 blue: 0.63 alpha: 1.0];
        p.num      = [NSColor colorWithCalibratedRed: 0.83 green: 0.21 blue: 0.51 alpha: 1.0];
        p.pre      = [NSColor colorWithCalibratedRed: 0.80 green: 0.29 blue: 0.09 alpha: 1.0];
    } else if (t == PuntaThemeSolarizedDark) {
        p.bg       = [NSColor colorWithCalibratedRed: 0.00 green: 0.17 blue: 0.21 alpha: 1.0];
        p.fg       = [NSColor colorWithCalibratedRed: 0.58 green: 0.63 blue: 0.63 alpha: 1.0];
        p.gutterBg = [NSColor colorWithCalibratedRed: 0.03 green: 0.21 blue: 0.26 alpha: 1.0];
        p.gutterFg = [NSColor colorWithCalibratedRed: 0.40 green: 0.48 blue: 0.51 alpha: 1.0];
        p.barBg    = [NSColor colorWithCalibratedRed: 0.03 green: 0.21 blue: 0.26 alpha: 1.0];
        p.barFg    = [NSColor colorWithCalibratedRed: 0.68 green: 0.73 blue: 0.73 alpha: 1.0];
        p.border   = [NSColor colorWithCalibratedRed: 0.08 green: 0.28 blue: 0.34 alpha: 1.0];
        p.kw       = [NSColor colorWithCalibratedRed: 0.15 green: 0.55 blue: 0.82 alpha: 1.0];
        p.str      = [NSColor colorWithCalibratedRed: 0.16 green: 0.63 blue: 0.60 alpha: 1.0];
        p.cmt      = [NSColor colorWithCalibratedRed: 0.35 green: 0.43 blue: 0.46 alpha: 1.0];
        p.num      = [NSColor colorWithCalibratedRed: 0.83 green: 0.21 blue: 0.51 alpha: 1.0];
        p.pre      = [NSColor colorWithCalibratedRed: 0.80 green: 0.29 blue: 0.09 alpha: 1.0];
    } else {
        p.bg       = [NSColor whiteColor];
        p.fg       = [NSColor colorWithCalibratedRed: 0.12 green: 0.12 blue: 0.14 alpha: 1.0];
        p.gutterBg = [NSColor colorWithCalibratedRed: 0.95 green: 0.95 blue: 0.97 alpha: 1.0];
        p.gutterFg = [NSColor colorWithCalibratedRed: 0.52 green: 0.54 blue: 0.60 alpha: 1.0];
        p.barBg    = [NSColor colorWithCalibratedRed: 0.91 green: 0.91 blue: 0.94 alpha: 1.0];
        p.barFg    = [NSColor colorWithCalibratedRed: 0.14 green: 0.14 blue: 0.18 alpha: 1.0];
        p.border   = [NSColor colorWithCalibratedRed: 0.74 green: 0.74 blue: 0.78 alpha: 1.0];
        p.kw       = [NSColor colorWithCalibratedRed: 0.10 green: 0.34 blue: 0.76 alpha: 1.0];
        p.str      = [NSColor colorWithCalibratedRed: 0.12 green: 0.52 blue: 0.22 alpha: 1.0];
        p.cmt      = [NSColor colorWithCalibratedRed: 0.48 green: 0.52 blue: 0.56 alpha: 1.0];
        p.num      = [NSColor colorWithCalibratedRed: 0.72 green: 0.26 blue: 0.08 alpha: 1.0];
        p.pre      = [NSColor colorWithCalibratedRed: 0.55 green: 0.16 blue: 0.62 alpha: 1.0];
    }
    return p;
}

/* ============================================================================
 * Simgesel Araç Çubuğu Düğmesi
 * ============================================================================ */
@interface PuntaNotesIconBtn : NSView
{
    int   kind; /* 0:New, 1:Open, 2:Save, 3:Cut, 4:Copy, 5:Paste, 6:Undo, 7:Theme */
    id    target;
    SEL   action;
    BOOL  hover;
    BOOL  pressed;
}
- (id) initWithFrame: (NSRect)f kind: (int)k target: (id)t action: (SEL)a;
@end

@implementation PuntaNotesIconBtn

- (id) initWithFrame: (NSRect)f kind: (int)k target: (id)t action: (SEL)a
{
    self = [super initWithFrame: f];
    if (self) { kind = k; target = t; action = a; }
    return self;
}

- (void) mouseDown: (NSEvent *)ev { pressed = YES; [self setNeedsDisplay: YES]; }
- (void) mouseUp: (NSEvent *)ev
{
    pressed = NO;
    [self setNeedsDisplay: YES];
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    if (NSPointInRect(pt, [self bounds]) && target && action) {
        [target performSelector: action withObject: self];
    }
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    if (pressed) {
        [[NSColor colorWithCalibratedWhite: 0.5 alpha: 0.28] set];
        NSRectFillUsingOperation(b, NSCompositeSourceOver);
    }
    [[NSColor colorWithCalibratedRed: 0.58 green: 0.58 blue: 0.64 alpha: 0.45] set];
    NSFrameRect(b);

    NSColor *ink = [NSColor colorWithCalibratedRed: 0.22 green: 0.26 blue: 0.34 alpha: 1.0];
    NSColor *acc = [NSColor colorWithCalibratedRed: 0.22 green: 0.46 blue: 0.78 alpha: 1.0];
    CGFloat w = b.size.width, h = b.size.height;
    CGFloat cx = w / 2.0, cy = h / 2.0;

    if (kind == 0) { /* New */
        [ink set];
        NSFrameRect(NSMakeRect(cx - 5, cy - 6, 10, 12));
        [acc set];
        NSRectFill(NSMakeRect(cx - 3, cy - 0.8, 6, 1.6));
        NSRectFill(NSMakeRect(cx - 0.8, cy - 3, 1.6, 6));
    } else if (kind == 1) { /* Open */
        [acc set];
        NSRectFill(NSMakeRect(cx - 7, cy + 2, 5, 3));
        NSRectFill(NSMakeRect(cx - 7, cy - 5, 14, 8));
        [ink set];
        NSFrameRect(NSMakeRect(cx - 7, cy - 5, 14, 8));
    } else if (kind == 2) { /* Save */
        [acc set];
        NSRectFill(NSMakeRect(cx - 6, cy - 6, 12, 12));
        [[NSColor whiteColor] set];
        NSRectFill(NSMakeRect(cx - 3, cy + 1, 6, 4));
        NSRectFill(NSMakeRect(cx - 4, cy - 5, 8, 4));
        [ink set];
        NSFrameRect(NSMakeRect(cx - 6, cy - 6, 12, 12));
    } else if (kind == 3) { /* Cut */
        [ink set];
        NSFrameRect(NSMakeRect(cx - 5, cy - 5, 4, 4));
        NSFrameRect(NSMakeRect(cx + 1, cy - 5, 4, 4));
        [NSBezierPath strokeLineFromPoint: NSMakePoint(cx - 2, cy - 1) toPoint: NSMakePoint(cx + 4, cy + 6)];
        [NSBezierPath strokeLineFromPoint: NSMakePoint(cx + 2, cy - 1) toPoint: NSMakePoint(cx - 4, cy + 6)];
    } else if (kind == 4) { /* Copy */
        [[NSColor whiteColor] set];
        NSRectFill(NSMakeRect(cx - 5, cy - 3, 8, 9));
        [ink set];
        NSFrameRect(NSMakeRect(cx - 5, cy - 3, 8, 9));
        [[NSColor whiteColor] set];
        NSRectFill(NSMakeRect(cx - 2, cy - 6, 8, 9));
        [ink set];
        NSFrameRect(NSMakeRect(cx - 2, cy - 6, 8, 9));
    } else if (kind == 5) { /* Paste */
        [ink set];
        NSFrameRect(NSMakeRect(cx - 5, cy - 6, 10, 11));
        [acc set];
        NSRectFill(NSMakeRect(cx - 3, cy + 3, 6, 3));
    } else if (kind == 6) { /* Undo */
        [ink set];
        [NSBezierPath strokeLineFromPoint: NSMakePoint(cx - 5, cy + 1) toPoint: NSMakePoint(cx + 4, cy + 1)];
        [NSBezierPath strokeLineFromPoint: NSMakePoint(cx + 4, cy + 1) toPoint: NSMakePoint(cx + 4, cy - 4)];
        [NSBezierPath strokeLineFromPoint: NSMakePoint(cx - 5, cy + 1) toPoint: NSMakePoint(cx - 1, cy + 4)];
        [NSBezierPath strokeLineFromPoint: NSMakePoint(cx - 5, cy + 1) toPoint: NSMakePoint(cx - 1, cy - 2)];
    } else if (kind == 7) { /* Theme */
        [ink set];
        NSFrameRect(NSMakeRect(cx - 6, cy - 6, 12, 12));
        [acc set];
        NSRectFill(NSMakeRect(cx - 5, cy - 5, 5, 10));
    }
}
@end

/* ============================================================================
 * Sekme Düğmesi (Tab Button)
 * ============================================================================ */
@interface PuntaNotesTabBtn : NSView
{
    NSString *label;
    BOOL      active;
    BOOL      addBtn;
    NSInteger index;
    id        target;
    SEL       action;
    SEL       closeAction;
}
- (id) initWithFrame: (NSRect)f label: (NSString *)l active: (BOOL)act index: (NSInteger)idx addBtn: (BOOL)ab target: (id)t action: (SEL)a closeAction: (SEL)ca;
@end

@implementation PuntaNotesTabBtn
- (id) initWithFrame: (NSRect)f label: (NSString *)l active: (BOOL)act index: (NSInteger)idx addBtn: (BOOL)ab target: (id)t action: (SEL)a closeAction: (SEL)ca
{
    self = [super initWithFrame: f];
    if (self) {
        ASSIGN(label, l);
        active = act;
        index = idx;
        addBtn = ab;
        target = t;
        action = a;
        closeAction = ca;
        [self setTag: idx];
    }
    return self;
}
- (NSInteger) tag { return index; }
- (void) setTag: (NSInteger)t { index = t; }
- (void) dealloc { RELEASE(label); [super dealloc]; }

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSRect b = [self bounds];
    if (!addBtn && closeAction && pt.x >= b.size.width - 18.0) {
        [target performSelector: closeAction withObject: self];
        return;
    }
    if (target && action) [target performSelector: action withObject: self];
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    if (addBtn) {
        [puntaColorTabInactiveBg() setFill];
        NSRectFill(b);
        [puntaColorHairline() set];
        NSFrameRectWithWidth(b, 1.0);
    } else if (active) {
        [puntaColorSurfaceBg() setFill];
        NSRectFill(b);
        [puntaColorBorder() setFill];
        NSRectFill(NSMakeRect(0, 0, 1.0, b.size.height));
        NSRectFill(NSMakeRect(b.size.width - 1.0, 0, 1.0, b.size.height));
        [puntaAccentColor(1.0) setFill];
        NSRectFill(NSMakeRect(0, b.size.height - 2.0, b.size.width, 2.0));
    } else {
        [puntaColorTabInactiveBg() setFill];
        NSRectFill(b);
        [puntaColorHairline() set];
        NSFrameRectWithWidth(b, 1.0);
    }

    NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
        (active ? [NSFont boldSystemFontOfSize: 11.0] : [NSFont systemFontOfSize: 11.0]), NSFontAttributeName,
        (active ? puntaColorTextPrimary() : puntaColorTextSecondary()), NSForegroundColorAttributeName, nil];
    NSString *txt = label ? label : @"";
    if (!addBtn && [txt length] > 16) txt = [[txt substringToIndex: 13] stringByAppendingString: @"..."];
    NSSize sz = [txt sizeWithAttributes: attrs];
    CGFloat tx = addBtn ? floor((b.size.width - sz.width) / 2.0) : 8.0;
    [txt drawAtPoint: NSMakePoint(tx, floor((b.size.height - sz.height) / 2.0)) withAttributes: attrs];

    if (!addBtn && closeAction) {
        NSDictionary *xAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 10.5], NSFontAttributeName,
            puntaColorTextSecondary(), NSForegroundColorAttributeName, nil];
        [@"×" drawAtPoint: NSMakePoint(b.size.width - 14.0, floor((b.size.height - 12.0) / 2.0)) withAttributes: xAttrs];
    }
}
@end

/* ============================================================================
 * Satır Numarası Şeridi (Line Number Gutter)
 * ============================================================================ */
@interface PuntaLineNumberView : NSView
{
    NSTextView    *textView;
    NSScrollView  *scrollView;
    PuntaNotesTheme  theme;
}
- (void) setTextView: (NSTextView *)tv scrollView: (NSScrollView *)sv;
- (void) setTheme: (PuntaNotesTheme)t;
@end

@implementation PuntaLineNumberView

- (BOOL) isFlipped { return YES; }

- (void) setTextView: (NSTextView *)tv scrollView: (NSScrollView *)sv
{
    textView = tv;
    scrollView = sv;
    [self setNeedsDisplay: YES];
}

- (void) setTheme: (PuntaNotesTheme)t
{
    theme = t;
    [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    PuntaThemePalette pal = puntaPaletteForTheme(theme);
    [pal.gutterBg set];
    NSRectFill(b);
    [pal.border set];
    NSRectFill(NSMakeRect(b.size.width - 1.0, 0.0, 1.0, b.size.height));

    if (!textView || !scrollView) return;
    NSLayoutManager *lm = [textView layoutManager];
    NSTextContainer *tc = [textView textContainer];
    NSString *str = [textView string];
    if (!lm || !tc || !str) return;

    NSRect visRect = [[scrollView contentView] bounds];
    NSRange glyphRange = [lm glyphRangeForBoundingRect: visRect inTextContainer: tc];
    NSRange charRange = [lm characterRangeForGlyphRange: glyphRange actualGlyphRange: NULL];

    /* Görünen ilk karakterden önceki satır sayısını bul */
    NSUInteger lineNum = 1;
    NSUInteger i;
    NSUInteger limit = charRange.location;
    if (limit > [str length]) limit = [str length];
    for (i = 0; i < limit; i++) {
        if ([str characterAtIndex: i] == '\n') lineNum++;
    }

    NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont userFixedPitchFontOfSize: 11.0], NSFontAttributeName,
        pal.gutterFg, NSForegroundColorAttributeName, nil];

    CGFloat insetY = [textView textContainerInset].height;
    NSUInteger idx = charRange.location;
    NSUInteger endIdx = NSMaxRange(charRange);
    if (endIdx > [str length]) endIdx = [str length];

    if ([str length] == 0) {
        NSString *ns = @"1";
        NSSize sz = [ns sizeWithAttributes: attrs];
        [ns drawAtPoint: NSMakePoint(b.size.width - sz.width - 6.0, insetY) withAttributes: attrs];
        return;
    }

    while (idx < endIdx) {
        NSRange lineRange = [str lineRangeForRange: NSMakeRange(idx, 0)];
        NSRange gRange = [lm glyphRangeForCharacterRange: NSMakeRange(lineRange.location, 1) actualCharacterRange: NULL];
        if (gRange.location != NSNotFound && gRange.length > 0) {
            NSRect lr = [lm lineFragmentRectForGlyphAtIndex: gRange.location effectiveRange: NULL];
            CGFloat dy = lr.origin.y + insetY - visRect.origin.y;
            if (dy + lr.size.height >= 0 && dy <= b.size.height) {
                NSString *ns = [NSString stringWithFormat: @"%lu", (unsigned long)lineNum];
                NSSize sz = [ns sizeWithAttributes: attrs];
                [ns drawAtPoint: NSMakePoint(b.size.width - sz.width - 6.0, dy + 1.0) withAttributes: attrs];
            }
        }
        lineNum++;
        idx = NSMaxRange(lineRange);
        if (idx == lineRange.location) break;
    }

    /* Sonda boş yeni satır varsa son satır numarasını çiz */
    if ([str length] > 0 && [str characterAtIndex: [str length] - 1] == '\n') {
        NSRect er = [lm extraLineFragmentRect];
        if (er.size.height > 0) {
            CGFloat dy = er.origin.y + insetY - visRect.origin.y;
            if (dy >= 0 && dy <= b.size.height) {
                NSString *ns = [NSString stringWithFormat: @"%lu", (unsigned long)lineNum];
                NSSize sz = [ns sizeWithAttributes: attrs];
                [ns drawAtPoint: NSMakePoint(b.size.width - sz.width - 6.0, dy + 1.0) withAttributes: attrs];
            }
        }
    }
}
@end

/* ============================================================================
 * Ana Uygulama Denetleyicisi
 * ============================================================================ */
@interface PuntaNotesApp : NSObject
{
    NSWindow          *win;
    NSView            *toolbar;
    NSView            *tabBar;
    PuntaLineNumberView *gutter;
    NSScrollView      *scrollView;
    NSTextView        *textView;
    NSTextField       *pathLabel;

    NSMutableArray    *tabs; /* @[ @{title, path, text, dirty, selLoc} ] */
    NSInteger          activeTab;
    PuntaNotesTheme      theme;
    CGFloat            fontSize;
    BOOL               isSwitchingTab;
}
- (BOOL) openFileAtPath: (NSString *)path;
@end

@implementation PuntaNotesApp

- (void) dealloc
{
    [[NSDistributedNotificationCenter defaultCenter] removeObserver: self];
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    RELEASE(tabs);
    RELEASE(win);
    [super dealloc];
}

- (BOOL) isCodePath: (NSString *)path text: (NSString *)txt
{
    if (path && [path length] > 0) {
        NSString *ext = [[path pathExtension] lowercaseString];
        NSArray *codeExts = [NSArray arrayWithObjects:
            @"m", @"h", @"c", @"cpp", @"cc", @"py", @"sh", @"bash", @"zsh",
            @"js", @"ts", @"json", @"html", @"htm", @"xml", @"css",
            @"plist", @"conf", @"makefile", nil];
        if ([codeExts containsObject: ext]) return YES;
        if ([[[path lastPathComponent] lowercaseString] isEqualToString: @"gnumakefile"] ||
            [[[path lastPathComponent] lowercaseString] isEqualToString: @"makefile"]) return YES;
    }
    if (txt && [txt hasPrefix: @"#!"]) return YES;
    return NO;
}

- (void) applySyntaxHighlight
{
    NSTextStorage *ts = [textView textStorage];
    NSString *str = [ts string];
    NSUInteger len = [str length];
    if (len == 0) return;

    PuntaThemePalette pal = puntaPaletteForTheme(theme);
    NSMutableDictionary *tab = (activeTab >= 0 && activeTab < (NSInteger)[tabs count])
        ? [tabs objectAtIndex: (NSUInteger)activeTab] : nil;
    NSString *path = [tab objectForKey: @"path"];

    [ts beginEditing];
    [ts addAttribute: NSForegroundColorAttributeName value: pal.fg range: NSMakeRange(0, len)];
    [ts addAttribute: NSFontAttributeName value: [NSFont userFixedPitchFontOfSize: fontSize] range: NSMakeRange(0, len)];

    if (![self isCodePath: path text: str]) {
        [ts endEditing];
        return;
    }

    static NSSet *kwSet = nil;
    if (!kwSet) {
        kwSet = [[NSSet alloc] initWithObjects:
            @"if", @"else", @"for", @"while", @"do", @"switch", @"case", @"default",
            @"break", @"continue", @"return", @"void", @"int", @"char", @"float", @"double",
            @"long", @"short", @"unsigned", @"signed", @"const", @"static", @"struct",
            @"typedef", @"enum", @"sizeof", @"BOOL", @"YES", @"NO", @"nil", @"NULL",
            @"id", @"self", @"super", @"def", @"class", @"import", @"from", @"as",
            @"True", @"False", @"None", @"try", @"except", @"finally", @"with", @"in",
            @"and", @"or", @"not", @"lambda", @"yield", @"function", @"var", @"let",
            @"then", @"fi", @"elif", @"esac", @"done", @"local", @"export", @"echo",
            @"NSString", @"NSArray", @"NSDictionary", @"NSInteger", @"NSUInteger", @"CGFloat",
            nil];
    }

    NSString *ext = path ? [[path pathExtension] lowercaseString] : @"";
    BOOL hashComment = ([ext isEqualToString: @"py"] || [ext isEqualToString: @"sh"] ||
                        [ext isEqualToString: @"bash"] || [ext isEqualToString: @"conf"] ||
                        [str hasPrefix: @"#!"]);

    NSUInteger i = 0;
    while (i < len) {
        unichar c = [str characterAtIndex: i];

        /* Blok yorum */
        if (c == '/' && i + 1 < len && [str characterAtIndex: i + 1] == '*') {
            NSUInteger start = i;
            i += 2;
            while (i + 1 < len && !([str characterAtIndex: i] == '*' && [str characterAtIndex: i + 1] == '/')) i++;
            i = (i + 1 < len) ? i + 2 : len;
            [ts addAttribute: NSForegroundColorAttributeName value: pal.cmt range: NSMakeRange(start, i - start)];
            continue;
        }
        /* Satır yorumu // veya # */
        if ((c == '/' && i + 1 < len && [str characterAtIndex: i + 1] == '/') ||
            (hashComment && c == '#')) {
            NSUInteger start = i;
            while (i < len && [str characterAtIndex: i] != '\n') i++;
            [ts addAttribute: NSForegroundColorAttributeName value: pal.cmt range: NSMakeRange(start, i - start)];
            continue;
        }
        /* Önişlemci veya @direktif */
        if ((!hashComment && c == '#') || (c == '@' && i + 1 < len && isalpha([str characterAtIndex: i + 1]))) {
            NSUInteger start = i;
            i++;
            while (i < len && (isalnum([str characterAtIndex: i]) || [str characterAtIndex: i] == '_')) i++;
            [ts addAttribute: NSForegroundColorAttributeName value: pal.pre range: NSMakeRange(start, i - start)];
            continue;
        }
        /* String literal */
        if (c == '"' || c == '\'') {
            unichar q = c;
            NSUInteger start = i;
            i++;
            while (i < len) {
                unichar sc = [str characterAtIndex: i];
                if (sc == '\\') { i += 2; continue; }
                if (sc == q || sc == '\n') { i++; break; }
                i++;
            }
            [ts addAttribute: NSForegroundColorAttributeName value: pal.str range: NSMakeRange(start, i - start)];
            continue;
        }
        /* Sayı */
        if (isdigit(c)) {
            NSUInteger start = i;
            while (i < len && (isalnum([str characterAtIndex: i]) || [str characterAtIndex: i] == '.')) i++;
            [ts addAttribute: NSForegroundColorAttributeName value: pal.num range: NSMakeRange(start, i - start)];
            continue;
        }
        /* Tanımlayıcı / Anahtar kelime */
        if (isalpha(c) || c == '_') {
            NSUInteger start = i;
            while (i < len && (isalnum([str characterAtIndex: i]) || [str characterAtIndex: i] == '_')) i++;
            NSString *word = [str substringWithRange: NSMakeRange(start, i - start)];
            if ([kwSet containsObject: word]) {
                [ts addAttribute: NSForegroundColorAttributeName value: pal.kw range: NSMakeRange(start, i - start)];
            }
            continue;
        }
        i++;
    }
    [ts endEditing];
}

- (void) applyThemeToUI
{
    PuntaThemePalette pal = puntaPaletteForTheme(theme);
    [textView setBackgroundColor: pal.bg];
    [textView setInsertionPointColor: pal.fg];
    [textView setTextColor: pal.fg];
    [scrollView setBackgroundColor: pal.bg];
    [gutter setTheme: theme];
    [pathLabel setTextColor: pal.barFg];
    [self applySyntaxHighlight];
    [gutter setNeedsDisplay: YES];
}

- (void) rebuildTabBar
{
    NSArray *subs = [NSArray arrayWithArray: [tabBar subviews]];
    NSUInteger i;
    for (i = 0; i < [subs count]; i++) [[subs objectAtIndex: i] removeFromSuperview];

    CGFloat bx = 4.0;
    for (i = 0; i < [tabs count]; i++) {
        NSDictionary *t = [tabs objectAtIndex: i];
        BOOL act = ((NSInteger)i == activeTab);
        BOOL dirty = [[t objectForKey: @"dirty"] boolValue];
        NSString *ttl = [t objectForKey: @"title"];
        if (dirty) ttl = [ttl stringByAppendingString: @" *"];
        SEL csel = ([tabs count] > 1) ? @selector(onCloseTabBtn:) : NULL;
        PuntaNotesTabBtn *tb = [[[PuntaNotesTabBtn alloc]
            initWithFrame: NSMakeRect(bx, 1, 126, 22)
                    label: ttl
                   active: act
                    index: (NSInteger)i
                   addBtn: NO
                   target: self
                   action: @selector(onSelectTab:)
              closeAction: csel] autorelease];
        [tabBar addSubview: tb];
        bx += 129.0;
    }
    PuntaNotesTabBtn *addB = [[[PuntaNotesTabBtn alloc]
        initWithFrame: NSMakeRect(bx, 1, 24, 22)
                label: @"+"
               active: NO
                index: -1
               addBtn: YES
               target: self
               action: @selector(onNew:)
          closeAction: NULL] autorelease];
    [tabBar addSubview: addB];
}

- (void) saveCurrentTabState
{
    if (activeTab < 0 || activeTab >= (NSInteger)[tabs count] || !textView) return;
    NSMutableDictionary *t = [tabs objectAtIndex: (NSUInteger)activeTab];
    NSString *curStr = [textView string] ? [textView string] : @"";
    [t setObject: [NSString stringWithString: curStr] forKey: @"text"];
    [t setObject: [NSNumber numberWithUnsignedInteger: [textView selectedRange].location] forKey: @"selLoc"];
}

- (void) loadTabAtIndex: (NSInteger)idx
{
    if (idx < 0 || idx >= (NSInteger)[tabs count]) return;
    activeTab = idx;
    NSMutableDictionary *t = [tabs objectAtIndex: (NSUInteger)idx];
    isSwitchingTab = YES;
    NSString *txt = [t objectForKey: @"text"];
    [textView setString: (txt ? txt : @"")];
    NSUInteger loc = [[t objectForKey: @"selLoc"] unsignedIntegerValue];
    if (loc > [txt length]) loc = [txt length];
    [textView setSelectedRange: NSMakeRange(loc, 0)];
    isSwitchingTab = NO;

    NSString *p = [t objectForKey: @"path"];
    NSString *ttl = [t objectForKey: @"title"];
    [win setTitle: [NSString stringWithFormat: @"%@ — %@", PUNTAL(@"Notes", @"Notes"), ttl]];
    [pathLabel setStringValue: (p ? p : @"Untitled")];
    [self applySyntaxHighlight];
    [self rebuildTabBar];
    [gutter setNeedsDisplay: YES];
}

- (void) setupMenu
{
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"Notes"] autorelease];

    NSMenuItem *appItem = [mainMenu addItemWithTitle: @"Notes" action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Notes"] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Info Panel...", @"Info Panel...") action: @selector(orderFrontStandardAboutPanel:) keyEquivalent: @""];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: PUNTAL(@"Quit PuntaNotes", @"Quit PuntaNotes") action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];

    NSMenuItem *fileItem = [mainMenu addItemWithTitle: PUNTAL(@"File", @"File") action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"File", @"File")] autorelease];
    [fileMenu addItemWithTitle: PUNTAL(@"New Tab", @"New Tab") action: @selector(onNew:) keyEquivalent: @"n"];
    [fileMenu addItemWithTitle: PUNTAL(@"Open...", @"Open...") action: @selector(onOpen:) keyEquivalent: @"o"];
    [fileMenu addItemWithTitle: PUNTAL(@"Save", @"Save") action: @selector(onSave:) keyEquivalent: @"s"];
    [fileMenu addItemWithTitle: PUNTAL(@"Save As...", @"Save As...") action: @selector(onSaveAs:) keyEquivalent: @"S"];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [fileMenu addItemWithTitle: PUNTAL(@"Print...", @"Print...") action: @selector(onPrint:) keyEquivalent: @"p"];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [fileMenu addItemWithTitle: PUNTAL(@"Close Tab", @"Close Tab") action: @selector(onCloseCurrentTab:) keyEquivalent: @"w"];
    [fileItem setSubmenu: fileMenu];

    NSMenuItem *editItem = [mainMenu addItemWithTitle: PUNTAL(@"Edit", @"Edit") action: NULL keyEquivalent: @""];
    NSMenu *editMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Edit", @"Edit")] autorelease];
    [editMenu addItemWithTitle: PUNTAL(@"Undo", @"Undo") action: @selector(undo:) keyEquivalent: @"z"];
    [editMenu addItem: [NSMenuItem separatorItem]];
    [editMenu addItemWithTitle: PUNTAL(@"Cut", @"Cut") action: @selector(cut:) keyEquivalent: @"x"];
    [editMenu addItemWithTitle: PUNTAL(@"Copy", @"Copy") action: @selector(copy:) keyEquivalent: @"c"];
    [editMenu addItemWithTitle: PUNTAL(@"Paste", @"Paste") action: @selector(paste:) keyEquivalent: @"v"];
    [editMenu addItemWithTitle: PUNTAL(@"Select All", @"Select All") action: @selector(selectAll:) keyEquivalent: @"a"];
    [editItem setSubmenu: editMenu];

    NSMenuItem *viewItem = [mainMenu addItemWithTitle: PUNTAL(@"View", @"View") action: NULL keyEquivalent: @""];
    NSMenu *viewMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"View", @"View")] autorelease];
    [[viewMenu addItemWithTitle: PUNTAL(@"Theme: Light", @"Theme: Light") action: @selector(onThemeLight:) keyEquivalent: @""] setTarget: self];
    [[viewMenu addItemWithTitle: PUNTAL(@"Theme: Dark", @"Theme: Dark") action: @selector(onThemeDark:) keyEquivalent: @""] setTarget: self];
    [[viewMenu addItemWithTitle: PUNTAL(@"Theme: Solarized Light", @"Theme: Solarized Light") action: @selector(onThemeSolLight:) keyEquivalent: @""] setTarget: self];
    [[viewMenu addItemWithTitle: PUNTAL(@"Theme: Solarized Dark", @"Theme: Solarized Dark") action: @selector(onThemeSolDark:) keyEquivalent: @""] setTarget: self];
    [viewMenu addItem: [NSMenuItem separatorItem]];
    [[viewMenu addItemWithTitle: PUNTAL(@"Larger Font", @"Larger Font") action: @selector(onFontPlus:) keyEquivalent: @"="] setTarget: self];
    [[viewMenu addItemWithTitle: PUNTAL(@"Smaller Font", @"Smaller Font") action: @selector(onFontMinus:) keyEquivalent: @"-"] setTarget: self];
    [viewItem setSubmenu: viewMenu];

    [NSApp setMainMenu: mainMenu];
}

- (void) buildWindow
{
    if (win) return;
    tabs = [[NSMutableArray alloc] init];
    [tabs addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
        PUNTAL(@"Untitled", @"Untitled"), @"title", @"", @"text", [NSNumber numberWithBool: NO], @"dirty",
        [NSNumber numberWithUnsignedInteger: 0], @"selLoc", nil]];
    activeTab = 0;

    NSInteger savedTheme = [[NSUserDefaults standardUserDefaults] integerForKey: @"PuntaNotesTheme"];
    if (savedTheme >= 0 && savedTheme <= 3) theme = (PuntaNotesTheme)savedTheme;
    fontSize = 12.0;

    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 680.0, h = 480.0;
    win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(floor(NSMidX(sr) - w / 2.0), floor(NSMidY(sr) - h / 2.0), w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: [NSString stringWithFormat: @"%@ — %@", PUNTAL(@"Notes", @"Notes"), PUNTAL(@"Untitled", @"Untitled")]];
    [win setReleasedWhenClosed: NO];
    [win setDelegate: self];

    NSView *cv = [win contentView];

    /* Üst Simgesel Araç Çubuğu (36px — PuntaToolbar) */
    toolbar = puntaMakeToolbar(NSMakeRect(0, h - PUNTA_TOOLBAR_HEIGHT, w, PUNTA_TOOLBAR_HEIGHT));
    [cv addSubview: toolbar];

    CGFloat bx = 8.0;
    [toolbar addSubview: puntaToolbarIconButton(NSMakeRect(bx, 5, 26, 26), @"new", PUNTAL(@"New Tab", @"New Tab"), self, @selector(onNew:))];
    bx += 29.0;
    [toolbar addSubview: puntaToolbarIconButton(NSMakeRect(bx, 5, 26, 26), @"open", PUNTAL(@"Open...", @"Open..."), self, @selector(onOpen:))];
    bx += 29.0;
    [toolbar addSubview: puntaToolbarIconButton(NSMakeRect(bx, 5, 26, 26), @"save", PUNTAL(@"Save", @"Save"), self, @selector(onSave:))];
    bx += 32.0;
    [toolbar addSubview: puntaToolbarSeparator(bx)];
    bx += 7.0;
    [toolbar addSubview: puntaToolbarIconButton(NSMakeRect(bx, 5, 26, 26), @"cut", PUNTAL(@"Cut", @"Cut"), self, @selector(onCutBtn:))];
    bx += 29.0;
    [toolbar addSubview: puntaToolbarIconButton(NSMakeRect(bx, 5, 26, 26), @"copy", PUNTAL(@"Copy", @"Copy"), self, @selector(onCopyBtn:))];
    bx += 29.0;
    [toolbar addSubview: puntaToolbarIconButton(NSMakeRect(bx, 5, 26, 26), @"paste", PUNTAL(@"Paste", @"Paste"), self, @selector(onPasteBtn:))];
    bx += 29.0;
    [toolbar addSubview: puntaToolbarIconButton(NSMakeRect(bx, 5, 26, 26), @"undo", PUNTAL(@"Undo", @"Undo"), self, @selector(onUndoBtn:))];
    bx += 32.0;
    [toolbar addSubview: puntaToolbarSeparator(bx)];
    bx += 7.0;
    [toolbar addSubview: puntaToolbarIconButton(NSMakeRect(bx, 5, 26, 26), @"theme", PUNTAL(@"Switch Theme", @"Switch Theme"), self, @selector(onCycleTheme:))];
    bx += 34.0;

    pathLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(bx, 9, w - bx - 10, 18)] autorelease];
    [pathLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [pathLabel setTextColor: [NSColor colorWithCalibratedRed: 0.36 green: 0.36 blue: 0.42 alpha: 1.0]];
    [pathLabel setAlignment: NSRightTextAlignment];
    [pathLabel setBezeled: NO]; [pathLabel setDrawsBackground: NO]; [pathLabel setEditable: NO];
    [pathLabel setAutoresizingMask: NSViewWidthSizable];
    puntaConfigureStatusLabel(pathLabel);
    puntaSetStatusText(pathLabel, PUNTAL(@"Untitled", @"Untitled"), PUNTAL(@"Untitled", @"Untitled"));
    [toolbar addSubview: pathLabel];

    /* Sekme Çubuğu (24px) */
    tabBar = [[[NSView alloc] initWithFrame: NSMakeRect(0, h - PUNTA_TOOLBAR_HEIGHT - 24.0, w, 24.0)] autorelease];
    [tabBar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: tabBar];
    [self rebuildTabBar];

    /* Satır Numarası Şeridi (40px sol) + İnce Çerçevesiz Editör Alanı */
    CGFloat gutterW = 40.0;
    CGFloat bodyH = h - PUNTA_TOOLBAR_HEIGHT - 24.0;

    scrollView = [[[NSScrollView alloc] initWithFrame: NSMakeRect(gutterW, 0, w - gutterW, bodyH)] autorelease];
    [scrollView setHasVerticalScroller: YES];
    [scrollView setHasHorizontalScroller: NO];
    [scrollView setAutohidesScrollers: YES];
    [scrollView setBorderType: NSNoBorder];
    [scrollView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    textView = [[[NSTextView alloc] initWithFrame: [[scrollView contentView] bounds]] autorelease];
    [textView setMinSize: NSMakeSize(0.0, bodyH)];
    [textView setMaxSize: NSMakeSize(1e7, 1e7)];
    [textView setVerticallyResizable: YES];
    [textView setHorizontallyResizable: NO];
    [textView setAutoresizingMask: NSViewWidthSizable];
    [[textView textContainer] setWidthTracksTextView: YES];
    [textView setFont: [NSFont userFixedPitchFontOfSize: fontSize]];
    [textView setDelegate: self];

    [scrollView setDocumentView: textView];
    [cv addSubview: scrollView];

    gutter = [[[PuntaLineNumberView alloc] initWithFrame: NSMakeRect(0, 0, gutterW, bodyH)] autorelease];
    [gutter setAutoresizingMask: NSViewHeightSizable];
    [gutter setTextView: textView scrollView: scrollView];
    [cv addSubview: gutter];

    [[scrollView contentView] setPostsBoundsChangedNotifications: YES];
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(onScrollChanged:)
                                                 name: NSViewBoundsDidChangeNotification
                                               object: [scrollView contentView]];

    [self applyThemeToUI];
    [win makeKeyAndOrderFront: nil];
    [win makeFirstResponder: textView];
}

- (void) onScrollChanged: (NSNotification *)n
{
    [gutter setNeedsDisplay: YES];
}

- (void) textDidChange: (NSNotification *)n
{
    if (isSwitchingTab) return;
    if (activeTab >= 0 && activeTab < (NSInteger)[tabs count]) {
        NSMutableDictionary *t = [tabs objectAtIndex: (NSUInteger)activeTab];
        if (![[t objectForKey: @"dirty"] boolValue]) {
            [t setObject: [NSNumber numberWithBool: YES] forKey: @"dirty"];
            [self rebuildTabBar];
        }
    }
    [self applySyntaxHighlight];
    [gutter setNeedsDisplay: YES];
}

- (BOOL) openFileAtPath: (NSString *)path
{
    [self buildWindow];
    if (!path || [path length] == 0) return NO;

    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath: path isDirectory: &isDir] || isDir) {
        return NO;
    }

    /* Zaten açık bir sekme varsa ona geç */
    NSUInteger i;
    for (i = 0; i < [tabs count]; i++) {
        NSString *tp = [[tabs objectAtIndex: i] objectForKey: @"path"];
        if (tp && [tp isEqualToString: path]) {
            [self saveCurrentTabState];
            [self loadTabAtIndex: (NSInteger)i];
            return YES;
        }
    }

    NSString *txt = [NSString stringWithContentsOfFile: path encoding: NSUTF8StringEncoding error: nil];
    if (!txt) txt = [NSString stringWithContentsOfFile: path encoding: NSISOLatin1StringEncoding error: nil];
    if (!txt) return NO;

    [self saveCurrentTabState];

    /* Boş ve kaydedilmemiş tek "Untitled" sekme varsa onu kullan */
    NSMutableDictionary *cur = [tabs objectAtIndex: (NSUInteger)activeTab];
    if ([tabs count] == 1 && ![cur objectForKey: @"path"] &&
        [[cur objectForKey: @"text"] length] == 0 && ![[cur objectForKey: @"dirty"] boolValue]) {
        [cur setObject: [path lastPathComponent] forKey: @"title"];
        [cur setObject: path forKey: @"path"];
        [cur setObject: txt forKey: @"text"];
        [cur setObject: [NSNumber numberWithBool: NO] forKey: @"dirty"];
        [cur setObject: [NSNumber numberWithUnsignedInteger: 0] forKey: @"selLoc"];
        [self loadTabAtIndex: activeTab];
        return YES;
    }

    NSMutableDictionary *nt = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        [path lastPathComponent], @"title",
        path, @"path",
        txt, @"text",
        [NSNumber numberWithBool: NO], @"dirty",
        [NSNumber numberWithUnsignedInteger: 0], @"selLoc", nil];
    [tabs addObject: nt];
    [self loadTabAtIndex: (NSInteger)([tabs count] - 1)];
    [NSApp activateIgnoringOtherApps: YES];
    [win makeKeyAndOrderFront: nil];
    return YES;
}

- (void) _drainPendingOpenRequestsFromNotification: (NSNotification *)notif
{
    NSString *unqueuedReqId = nil;
    NSArray *reqs = puntaDrainAndConsumeHandoffNotification(@"PuntaNotes", notif, &unqueuedReqId);
    NSUInteger i;
    BOOL handledAny = NO;
    BOOL unqueuedOk = NO;
    NSMutableArray *failedNames = [NSMutableArray array];
    for (i = 0; i < [reqs count]; i++) {
        NSString *p = [reqs objectAtIndex: i];
        handledAny = YES;
        BOOL isLastUnqueued = (unqueuedReqId != nil && i + 1 == [reqs count]);
        if ([p length] > 0) {
            BOOL ok = ([[NSFileManager defaultManager] fileExistsAtPath: p] && [self openFileAtPath: p]);
            if (isLastUnqueued) unqueuedOk = ok;
            if (!ok) {
                puntaLog(@"PuntaNotes", @"ERROR: Could not open handoff file %@", p);
                [failedNames addObject: [p lastPathComponent]];
            }
        } else {
            [self buildWindow];
            if (isLastUnqueued) unqueuedOk = YES;
        }
    }
    if (unqueuedReqId != nil) {
        puntaPostHandoffAck(@"PuntaNotes", unqueuedReqId, unqueuedOk);
    }
    if ([failedNames count] > 0) {
        puntaNotify(@"OperationFailed", [failedNames componentsJoinedByString: @", "]);
    }
    if (handledAny || notif != nil) {
        [NSApp activateIgnoringOtherApps: YES];
        [win makeKeyAndOrderFront: nil];
    }
}

- (void) _onRemoteOpenFile: (NSNotification *)n
{
    [self _drainPendingOpenRequestsFromNotification: n];
}

- (void) _onGracefulTerminate: (NSNotification *)n
{
    [NSApp activateIgnoringOtherApps: YES];
    [NSApp terminate: nil];
}

static NSArray *gNotesLocalLaunchPaths = nil;

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
    [self setupMenu];
    [self buildWindow];
    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onGracefulTerminate:)
               name: @"PuntaGracefulTerminate"
             object: nil];
    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onRemoteOpenFile:)
               name: @"PuntaNotesOpenFile"
             object: nil];

    /* Open only paths owned by this primary instance (excludes items already handed off pre-takeover).
     * Report any previously failed / unreadable items explicitly (P46-06 / SYS-23). */
    NSMutableArray *failedLaunchNames = [NSMutableArray array];
    NSUInteger ai;
    for (ai = 0; ai < [gNotesLocalLaunchPaths count]; ai++) {
        NSString *p = [gNotesLocalLaunchPaths objectAtIndex: ai];
        if (!p || [p length] == 0) continue;
        if (![[NSFileManager defaultManager] fileExistsAtPath: p] || ![self openFileAtPath: p]) {
            puntaLog(@"PuntaNotes", @"ERROR: Could not open launch file %@", p);
            [failedLaunchNames addObject: [p lastPathComponent]];
        }
    }
    if ([failedLaunchNames count] > 0) {
        puntaNotify(@"OperationFailed", [failedLaunchNames componentsJoinedByString: @", "]);
    }
    /* Soğuk başlangıç sırasında ikinci süreçten gelen istekleri kaybetme */
    [self _drainPendingOpenRequestsFromNotification: nil];
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    return [self openFileAtPath: filename];
}

- (void) onSelectTab: (id)sender
{
    NSInteger idx = [sender tag];
    if (idx != activeTab && idx >= 0 && idx < (NSInteger)[tabs count]) {
        [self saveCurrentTabState];
        [self loadTabAtIndex: idx];
    }
}

- (BOOL) saveTabSyncAtIndex: (NSInteger)idx
{
    if (idx < 0 || idx >= (NSInteger)[tabs count]) return NO;
    [self saveCurrentTabState];
    NSMutableDictionary *t = [tabs objectAtIndex: (NSUInteger)idx];
    NSString *p = [t objectForKey: @"path"];
    if (!p) {
        if (idx != activeTab) [self loadTabAtIndex: idx];
        NSSavePanel *sp = [NSSavePanel savePanel];
        if ([sp runModal] != NSOKButton) return NO;
        p = [sp filename];
        if (!p || [p length] == 0) return NO;
        [t setObject: p forKey: @"path"];
        [t setObject: [p lastPathComponent] forKey: @"title"];
        [win setTitle: [NSString stringWithFormat: @"%@ — %@", PUNTAL(@"Notes", @"Notes"), [p lastPathComponent]]];
        [pathLabel setStringValue: p];
    }
    NSString *txt = [t objectForKey: @"text"] ? [t objectForKey: @"text"] : @"";
    if ([txt writeToFile: p atomically: YES encoding: NSUTF8StringEncoding error: nil]) {
        [t setObject: [NSNumber numberWithBool: NO] forKey: @"dirty"];
        [self rebuildTabBar];
        return YES;
    }
    return NO;
}

- (BOOL) confirmCloseTabAtIndex: (NSInteger)idx
{
    if (idx < 0 || idx >= (NSInteger)[tabs count]) return YES;
    [self saveCurrentTabState];
    NSDictionary *t = [tabs objectAtIndex: (NSUInteger)idx];
    if (![[t objectForKey: @"dirty"] boolValue]) return YES;
    if (![t objectForKey: @"path"] && [[t objectForKey: @"text"] length] == 0) return YES;

    if (idx != activeTab) [self loadTabAtIndex: idx];
    NSString *ttl = [t objectForKey: @"title"] ? [t objectForKey: @"title"] : @"Untitled";
    NSInteger r = NSRunAlertPanel(PUNTAL(@"Unsaved Changes", @"Unsaved Changes"),
                                  PUNTAL(@"Save changes to \"%@\" before closing?", @"Save changes to \"%@\" before closing?"),
                                  PUNTAL(@"Save", @"Save"),
                                  PUNTAL(@"Don't Save", @"Don't Save"),
                                  PUNTAL(@"Cancel", @"Cancel"), ttl);
    if (r == NSAlertDefaultReturn) {
        return [self saveTabSyncAtIndex: idx];
    } else if (r == NSAlertAlternateReturn) {
        return YES;
    }
    return NO;
}

- (BOOL) confirmCloseAllTabs
{
    NSInteger i;
    for (i = 0; i < (NSInteger)[tabs count]; i++) {
        if (![self confirmCloseTabAtIndex: i]) return NO;
    }
    return YES;
}

- (void) closeTabAtIndex: (NSInteger)idx
{
    if (![self confirmCloseTabAtIndex: idx]) return;
    if ([tabs count] <= 1) {
        NSMutableDictionary *t = [tabs objectAtIndex: 0];
        [t setObject: @"Untitled" forKey: @"title"];
        [t removeObjectForKey: @"path"];
        [t setObject: @"" forKey: @"text"];
        [t setObject: [NSNumber numberWithBool: NO] forKey: @"dirty"];
        [t setObject: [NSNumber numberWithUnsignedInteger: 0] forKey: @"selLoc"];
        [self loadTabAtIndex: 0];
        return;
    }
    [tabs removeObjectAtIndex: (NSUInteger)idx];
    if (activeTab >= (NSInteger)[tabs count]) activeTab = (NSInteger)[tabs count] - 1;
    [self loadTabAtIndex: activeTab];
}

- (void) onCloseTabBtn: (id)sender     { [self closeTabAtIndex: [sender tag]]; }
- (void) onCloseCurrentTab: (id)sender { [self closeTabAtIndex: activeTab]; }

- (void) onNew: (id)sender
{
    [self buildWindow];
    [self saveCurrentTabState];
    NSMutableDictionary *nt = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        @"Untitled", @"title", @"", @"text", [NSNumber numberWithBool: NO], @"dirty",
        [NSNumber numberWithUnsignedInteger: 0], @"selLoc", nil];
    [tabs addObject: nt];
    [self loadTabAtIndex: (NSInteger)([tabs count] - 1)];
}

- (void) _doOpenModal
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
        [self openFileAtPath: [[op filenames] objectAtIndex: 0]];
    }
}

- (void) onOpen: (id)sender
{
    [self performSelector: @selector(_doOpenModal) withObject: nil afterDelay: 0.01];
}

- (void) onSave: (id)sender
{
    if (activeTab < 0 || activeTab >= (NSInteger)[tabs count]) return;
    NSMutableDictionary *t = [tabs objectAtIndex: (NSUInteger)activeTab];
    NSString *p = [t objectForKey: @"path"];
    if (!p) {
        [self onSaveAs: sender];
        return;
    }
    NSString *txt = [textView string] ? [textView string] : @"";
    if ([txt writeToFile: p atomically: YES encoding: NSUTF8StringEncoding error: nil]) {
        [t setObject: [NSNumber numberWithBool: NO] forKey: @"dirty"];
        [self rebuildTabBar];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaShowNotification"
                          object: nil
                        userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                            @"File Saved", @"title",
                            [p lastPathComponent], @"message", nil]];
    }
}

- (void) _doSaveAsModal
{
    NSSavePanel *sp = [NSSavePanel savePanel];
    if ([sp runModal] == NSOKButton) {
        NSMutableDictionary *t = [tabs objectAtIndex: (NSUInteger)activeTab];
        NSString *p = [sp filename];
        [t setObject: p forKey: @"path"];
        [t setObject: [p lastPathComponent] forKey: @"title"];
        [win setTitle: [NSString stringWithFormat: @"%@ — %@", PUNTAL(@"Notes", @"Notes"), [p lastPathComponent]]];
        [pathLabel setStringValue: p];
        [self onSave: nil];
        [self applySyntaxHighlight];
    }
}

- (void) onSaveAs: (id)sender
{
    [self performSelector: @selector(_doSaveAsModal) withObject: nil afterDelay: 0.01];
}

- (void) onCutBtn: (id)sender   { [textView cut: sender]; }
- (void) onPrint: (id)sender
{
    NSString *pr = puntaSelectCUPSPrinter(PUNTAL(@"Print Document", @"Print Document"));
    if (!pr || [pr length] == 0) return;

    NSString *rtDir = puntaRuntimeDir();
    NSString *tmpPath = [rtDir stringByAppendingPathComponent: [NSString stringWithFormat: @"notes_print_%d.txt", (int)getpid()]];
    NSString *logPath = [rtDir stringByAppendingPathComponent: @"print.log"];
    [[textView string] writeToFile: tmpPath atomically: YES encoding: NSUTF8StringEncoding error: nil];
    NSString *cmd = [NSString stringWithFormat: @"lp -d %@ -- %@ >%@ 2>&1",
        puntaShellQuote(pr), puntaShellQuote(tmpPath), puntaShellQuote(logPath)];
    int rc = system([cmd UTF8String]);
    unlink([tmpPath UTF8String]);
    if (rc != 0) {
        NSString *err = [NSString stringWithContentsOfFile: logPath encoding: NSUTF8StringEncoding error: nil];
        NSRunAlertPanel(PUNTAL(@"Print Error", @"Print Error"), @"%@", PUNTAL(@"OK", @"OK"), nil, nil, (err ? err : PUNTAL(@"lp failed.", @"lp failed.")));
    }
}

- (void) onCopyBtn: (id)sender  { [textView copy: sender]; }
- (void) onPasteBtn: (id)sender { [textView paste: sender]; }
- (void) onUndoBtn: (id)sender  { [[textView undoManager] undo]; }

- (void) setThemeValue: (PuntaNotesTheme)t
{
    theme = t;
    [[NSUserDefaults standardUserDefaults] setInteger: (NSInteger)t forKey: @"PuntaNotesTheme"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self applyThemeToUI];
}

- (void) onCycleTheme: (id)sender    { [self setThemeValue: (PuntaNotesTheme)((theme + 1) % 4)]; }
- (void) onThemeLight: (id)sender    { [self setThemeValue: PuntaThemeLight]; }
- (void) onThemeDark: (id)sender     { [self setThemeValue: PuntaThemeDark]; }
- (void) onThemeSolLight: (id)sender { [self setThemeValue: PuntaThemeSolarizedLight]; }
- (void) onThemeSolDark: (id)sender  { [self setThemeValue: PuntaThemeSolarizedDark]; }

- (void) onFontPlus: (id)sender
{
    if (fontSize < 24.0) fontSize += 1.0;
    [self applyThemeToUI];
}

- (void) onFontMinus: (id)sender
{
    if (fontSize > 9.0) fontSize -= 1.0;
    [self applyThemeToUI];
}

- (BOOL) windowShouldClose: (id)sender
{
    return [self confirmCloseAllTabs];
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)sender
{
    return [self confirmCloseAllTabs] ? NSTerminateNow : NSTerminateCancel;
}

- (void) actionNewWindow: (id)sender
{
    if (win && [win isVisible]) {
        [self onNew: sender];
    } else {
        [self buildWindow];
    }
    [NSApp activateIgnoringOtherApps: YES];
    [win makeKeyAndOrderFront: nil];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app { return NO; }

@end

int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSMutableArray *argPaths = [NSMutableArray array];
    int i;
    for (i = 1; i < argc; i++) {
        if (!argv[i] || argv[i][0] == '-') continue;
        NSString *p = puntaResolveAbsolutePath([NSString stringWithUTF8String: argv[i]]);
        if ([p length] > 0) [argPaths addObject: p];
    }
    NSArray *localPayloads = nil;
    PuntaHandoffResult hres = puntaAcquireSingleInstanceBatchEx(@"PuntaNotes", @"PuntaNotesOpenFile", argPaths, &localPayloads);
    if (hres == PuntaHandoffLockError || hres == PuntaHandoffFailed) {
        puntaLog(@"PuntaNotes", @"ERROR: Single-instance lock/handoff failed (code=%d)", (int)hres);
        fprintf(stderr, "PuntaNotes: ERROR: Single-instance lock/handoff failed (code=%d)\n", (int)hres);
        [pool release];
        return 1;
    }
    if (hres != PuntaHandoffPrimaryAcquired) {
        [pool release];
        return 0;
    }
    gNotesLocalLaunchPaths = [localPayloads retain];
    puntaInstallCrashLogger(@"PuntaNotes");
    [NSApplication sharedApplication];
    PuntaNotesApp *app = [[PuntaNotesApp alloc] init];
    [NSApp setDelegate: app];
    [NSApp run];
    [pool release];
    return 0;
}
