#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <pwd.h>
#include <shadow.h>
#include <crypt.h>
#include <time.h>

static NSColor *puntaGreeterAccentColor(void)
{
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaDesktopColor"];
    if (!hex || ![hex hasPrefix: @"#"] || [hex length] != 7) {
        return [NSColor colorWithCalibratedRed: 0.22 green: 0.44 blue: 0.74 alpha: 1.0];
    }
    unsigned int ri = 0, gi = 0, bi = 0;
    sscanf([hex UTF8String] + 1, "%02x%02x%02x", &ri, &gi, &bi);
    CGFloat r = ri / 255.0, g = gi / 255.0, b = bi / 255.0;
    CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
    if (lum > 0.62) {
        CGFloat k = 0.58 / lum;
        r *= k; g *= k; b *= k;
    } else if (lum < 0.15) {
        r += 0.12; g += 0.12; b += 0.15;
    }
    return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1.0];
}

@interface PuntaGreeterWindow : NSWindow
@end
@implementation PuntaGreeterWindow
- (BOOL) canBecomeKeyWindow  { return YES; }
- (BOOL) canBecomeMainWindow { return YES; }
@end

/* ============================================================================
 * Çerçevesiz Ana Kart Arka Planı
 * ============================================================================ */
@interface PuntaGreeterCardView : NSView
@end
@implementation PuntaGreeterCardView
- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.92 green: 0.92 blue: 0.94 alpha: 1.0] set];
    NSRectFill(b);
    [[NSColor colorWithCalibratedRed: 0.35 green: 0.36 blue: 0.42 alpha: 1.0] set];
    NSFrameRect(b);
    [[NSColor colorWithCalibratedRed: 0.99 green: 0.99 blue: 1.0 alpha: 0.9] set];
    NSFrameRect(NSInsetRect(b, 1.0, 1.0));
}
@end

/* ============================================================================
 * Yatay Kullanıcı Kartları Seçim Alanı
 * ============================================================================ */
@interface PuntaUserStripView : NSView
{
    NSMutableArray *users; /* @[ @{name, home, avatar} ] */
    NSInteger       selectedIdx;
    id              target;
    SEL             action;
}
- (void) setUsers: (NSArray *)list selectedIndex: (NSInteger)idx;
- (void) setTarget: (id)t action: (SEL)a;
- (NSString *) selectedUsername;
@end

@implementation PuntaUserStripView

- (id) initWithFrame: (NSRect)f
{
    self = [super initWithFrame: f];
    if (self) {
        users = [[NSMutableArray alloc] init];
        selectedIdx = 0;
    }
    return self;
}

- (void) dealloc
{
    RELEASE(users);
    [super dealloc];
}

- (void) setTarget: (id)t action: (SEL)a { target = t; action = a; }

- (NSString *) selectedUsername
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[users count]) {
        return [[users objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"name"];
    }
    return nil;
}

- (void) setUsers: (NSArray *)list selectedIndex: (NSInteger)idx
{
    [users removeAllObjects];
    [users addObjectsFromArray: list];
    selectedIdx = idx;

    CGFloat cardW = 104.0, gap = 14.0;
    CGFloat needW = (CGFloat)[users count] * cardW + ((CGFloat)[users count] + 1.0) * gap;
    NSSize superSz = [self superview] ? [[self superview] bounds].size : NSMakeSize(420.0, 118.0);
    if (needW < superSz.width) needW = superSz.width;
    [self setFrameSize: NSMakeSize(needW, superSz.height)];
    [self setNeedsDisplay: YES];
}

- (CGFloat) startXForCards
{
    CGFloat cardW = 104.0, gap = 14.0;
    CGFloat totalCardsW = (CGFloat)[users count] * cardW + MAX(0, (NSInteger)[users count] - 1) * gap;
    CGFloat w = [self bounds].size.width;
    if (totalCardsW < w - 24.0) return (w - totalCardsW) / 2.0;
    return 14.0;
}

- (void) selectIndex: (NSInteger)idx
{
    if ([users count] == 0) return;
    if (idx < 0) idx = 0;
    if (idx >= (NSInteger)[users count]) idx = (NSInteger)[users count] - 1;
    selectedIdx = idx;
    CGFloat cardW = 104.0, gap = 14.0;
    CGFloat sx = [self startXForCards];
    CGFloat cx = sx + (CGFloat)selectedIdx * (cardW + gap);
    NSRect cr = NSMakeRect(MAX(0.0, cx - 14.0), 0.0, cardW + 28.0, [self bounds].size.height);
    [self scrollRectToVisible: cr];
    [self setNeedsDisplay: YES];
    if (target && action) [target performSelector: action withObject: self];
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    CGFloat cardW = 104.0, gap = 14.0;
    CGFloat sx = [self startXForCards];
    NSUInteger i;
    for (i = 0; i < [users count]; i++) {
        CGFloat cx = sx + (CGFloat)i * (cardW + gap);
        NSRect cr = NSMakeRect(cx, 6.0, cardW, [self bounds].size.height - 12.0);
        if (NSPointInRect(pt, cr)) {
            [self selectIndex: (NSInteger)i];
            break;
        }
    }
}

- (void) scrollWheel: (NSEvent *)ev
{
    if ([users count] <= 1) return;
    CGFloat d = [ev deltaY];
    if (fabs(d) < 0.01) d = [ev deltaX];
    if (d > 0.01) {
        [self selectIndex: selectedIdx - 1];
    } else if (d < -0.01) {
        [self selectIndex: selectedIdx + 1];
    }
}

- (void) drawAvatarInRect: (NSRect)r image: (NSImage *)img selected: (BOOL)sel
{
    [[NSColor colorWithCalibratedRed: 0.98 green: 0.98 blue: 0.99 alpha: 1.0] set];
    NSRectFill(r);

    if (img) {
        [img drawInRect: NSInsetRect(r, 2.0, 2.0)
               fromRect: NSZeroRect
              operation: NSCompositeSourceOver
               fraction: 1.0];
    } else {
        /* Vektörel klasik kullanıcı profil simgesi */
        [[NSColor colorWithCalibratedRed: 0.86 green: 0.89 blue: 0.94 alpha: 1.0] set];
        NSRectFill(NSInsetRect(r, 2.0, 2.0));

        NSColor *sil = sel ? puntaGreeterAccentColor()
                           : [NSColor colorWithCalibratedRed: 0.42 green: 0.48 blue: 0.58 alpha: 1.0];
        [sil set];
        CGFloat cx = NSMidX(r), cy = NSMidY(r);
        NSBezierPath *head = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(cx - 11.0, cy + 2.0, 22.0, 22.0)];
        [head fill];
        NSBezierPath *body = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(cx - 20.0, r.origin.y + 4.0, 40.0, 24.0)];
        [body fill];
    }

    if (sel) {
        [puntaGreeterAccentColor() set];
        NSFrameRectWithWidth(r, 2.0);
    } else {
        [[NSColor colorWithCalibratedRed: 0.66 green: 0.68 blue: 0.74 alpha: 1.0] set];
        NSFrameRect(r);
    }
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.96 green: 0.96 blue: 0.98 alpha: 1.0] set];
    NSRectFill(b);

    CGFloat cardW = 104.0, gap = 14.0;
    CGFloat sx = [self startXForCards];
    NSColor *acc = puntaGreeterAccentColor();

    NSUInteger i;
    for (i = 0; i < [users count]; i++) {
        NSDictionary *u = [users objectAtIndex: i];
        BOOL sel = ((NSInteger)i == selectedIdx);
        CGFloat cx = sx + (CGFloat)i * (cardW + gap);
        NSRect cardR = NSMakeRect(cx, 6.0, cardW, b.size.height - 12.0);

        if (sel) {
            [[acc colorWithAlphaComponent: 0.14] set];
            NSRectFillUsingOperation(cardR, NSCompositeSourceOver);
            [acc set];
            NSFrameRectWithWidth(cardR, 1.5);
        }

        NSRect avR = NSMakeRect(cx + (cardW - 68.0) / 2.0, cardR.origin.y + 26.0, 68.0, 68.0);
        [self drawAvatarInRect: avR image: [u objectForKey: @"avatar"] selected: sel];

        NSString *nm = [u objectForKey: @"name"];
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            (sel ? [NSFont boldSystemFontOfSize: 11.5] : [NSFont systemFontOfSize: 11.5]), NSFontAttributeName,
            (sel ? acc : [NSColor colorWithCalibratedRed: 0.16 green: 0.16 blue: 0.20 alpha: 1.0]), NSForegroundColorAttributeName, nil];
        NSSize sz = [nm sizeWithAttributes: attrs];
        CGFloat tx = cx + (cardW - sz.width) / 2.0;
        if (tx < cx + 4.0) tx = cx + 4.0;
        [nm drawAtPoint: NSMakePoint(tx, cardR.origin.y + 5.0) withAttributes: attrs];
    }
}

@end

/* ============================================================================
 * Ana Greeter Denetleyicisi
 * ============================================================================ */
@interface PuntaGreeterController : NSObject
{
    PuntaGreeterWindow  *loginWin;
    PuntaUserStripView  *userStrip;
    NSSecureTextField *passField;
    NSTextField       *promptLabel;
    NSTextField       *errLabel;
}
@end

@implementation PuntaGreeterController

- (void) loadUsersIntoStrip
{
    NSMutableArray *list = [NSMutableArray array];
    NSInteger selIdx = 0;
    NSInteger firstNormalIdx = -1;
    NSFileManager *fm = [NSFileManager defaultManager];

    setpwent();
    struct passwd *pw;
    while ((pw = getpwent()) != NULL) {
        if (pw->pw_uid == 0 || (pw->pw_uid >= 1000 && pw->pw_uid < 65534)) {
            NSString *u = [NSString stringWithUTF8String: pw->pw_name];
            NSString *home = pw->pw_dir ? [NSString stringWithUTF8String: pw->pw_dir] : @"";
            NSImage *av = nil;
            NSArray *cands = [NSArray arrayWithObjects:
                [NSString stringWithFormat: @"/Library/UserPictures/%@.png", u],
                [NSString stringWithFormat: @"/Library/UserPictures/%@.jpg", u],
                [home stringByAppendingPathComponent: @".punta_avatar.png"],
                [home stringByAppendingPathComponent: @".face"], nil];
            NSUInteger ci;
            for (ci = 0; ci < [cands count]; ci++) {
                NSString *ap = [cands objectAtIndex: ci];
                if ([fm fileExistsAtPath: ap]) {
                    av = [[[NSImage alloc] initWithContentsOfFile: ap] autorelease];
                    if (av) break;
                }
            }
            NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                u, @"name", home, @"home", nil];
            if (av) [d setObject: av forKey: @"avatar"];
            if (firstNormalIdx < 0 && pw->pw_uid >= 1000) firstNormalIdx = (NSInteger)[list count];
            [list addObject: d];
        }
    }
    endpwent();

    if (firstNormalIdx >= 0) selIdx = firstNormalIdx;
    [userStrip setUsers: list selectedIndex: selIdx];
}

- (void) onUserSelected: (id)sender
{
    NSString *u = [userStrip selectedUsername];
    if (u) {
        [promptLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"EnterPasswordFmt", @"Enter password for \"%@\":"), u]];
    }
    [errLabel setStringValue: @""];
    [passField setStringValue: @""];
    [loginWin makeFirstResponder: passField];
}

- (void) applicationDidFinishLaunching: (NSNotification *)note
{
    NSRect sr = [[NSScreen mainScreen] frame];

    CGFloat w = 460.0, h = 344.0;
    loginWin = [[PuntaGreeterWindow alloc]
        initWithContentRect: NSMakeRect((sr.size.width - w) / 2.0,
                                        (sr.size.height - h) / 2.0, w, h)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [loginWin setLevel: NSNormalWindowLevel + 5];

    PuntaGreeterCardView *cv = [[[PuntaGreeterCardView alloc] initWithFrame: NSMakeRect(0, 0, w, h)] autorelease];
    [loginWin setContentView: cv];

    /* Üst Başlık: Punta Logosu + Adı */
    NSImage *puntaEmblem = [[[NSImage alloc] initWithContentsOfFile: @"/Library/Icons/96x96/punta_emblem.png"] autorelease];
    if (puntaEmblem) {
        [puntaEmblem setCacheMode: NSImageCacheNever];
        NSImageView *logoIv = [[[NSImageView alloc] initWithFrame: NSMakeRect((w / 2.0) - 56.0, h - 42.0, 26.0, 26.0)] autorelease];
        [logoIv setImage: puntaEmblem];
        [logoIv setImageScaling: NSImageScaleProportionallyUpOrDown];
        [cv addSubview: logoIv];
    }
    NSTextField *brand = [[[NSTextField alloc] initWithFrame: NSMakeRect((puntaEmblem ? (w / 2.0) - 24.0 : 20.0), h - 42.0, (puntaEmblem ? 120.0 : w - 40.0), 26.0)] autorelease];
    [brand setStringValue: @"Punta"];
    [brand setAlignment: (puntaEmblem ? NSLeftTextAlignment : NSCenterTextAlignment)];
    [brand setFont: [NSFont boldSystemFontOfSize: 18.0]];
    [brand setTextColor: [NSColor colorWithCalibratedRed: 0.11 green: 0.16 blue: 0.27 alpha: 1.0]];
    [brand setBezeled: NO]; [brand setDrawsBackground: NO]; [brand setEditable: NO];
    [cv addSubview: brand];

    /* Yatay Kullanıcı Kartları Alanı (Sığmazsa yatay kaydırma çubuğu çıkar) */
    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(18, h - 184, w - 36, 132)] autorelease];
    [sv setHasHorizontalScroller: YES];
    [sv setHasVerticalScroller: NO];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSLineBorder];

    userStrip = [[[PuntaUserStripView alloc] initWithFrame: NSMakeRect(0, 0, w - 38, 130)] autorelease];
    [userStrip setTarget: self action: @selector(onUserSelected:)];
    [sv setDocumentView: userStrip];
    [cv addSubview: sv];
    [self loadUsersIntoStrip];

    /* Ortalanmış Şifre Alanı */
    promptLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 126, w - 40, 18)] autorelease];
    [promptLabel setAlignment: NSCenterTextAlignment];
    [promptLabel setFont: [NSFont systemFontOfSize: 11.5]];
    [promptLabel setBezeled: NO]; [promptLabel setDrawsBackground: NO]; [promptLabel setEditable: NO];
    NSString *selU = [userStrip selectedUsername];
    [promptLabel setStringValue: selU
        ? [NSString stringWithFormat: PUNTAL(@"EnterPasswordFmt", @"Enter password for \"%@\":"), selU]
        : PUNTAL(@"Select a user:", @"Select a user:")];
    [cv addSubview: promptLabel];

    CGFloat pwW = 240.0;
    passField = [[[NSSecureTextField alloc] initWithFrame: NSMakeRect((w - pwW) / 2.0, 94, pwW, 25)] autorelease];
    [passField setTarget: self];
    [passField setAction: @selector(onLogin:)];
    [cv addSubview: passField];

    errLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 68, w - 40, 18)] autorelease];
    [errLabel setAlignment: NSCenterTextAlignment];
    [errLabel setTextColor: [NSColor colorWithCalibratedRed: 0.78 green: 0.12 blue: 0.12 alpha: 1.0]];
    [errLabel setFont: [NSFont systemFontOfSize: 10.5]];
    [errLabel setBezeled: NO]; [errLabel setDrawsBackground: NO]; [errLabel setEditable: NO];
    [cv addSubview: errLabel];

    /* Alt Butonlar */
    NSButton *rebootBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 20, 112, 26)] autorelease];
    [rebootBtn setTitle: PUNTAL(@"Restart", @"Restart")];
    [rebootBtn setTarget: self]; [rebootBtn setAction: @selector(onRestart:)];
    [cv addSubview: rebootBtn];

    NSButton *shutBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(140, 20, 96, 26)] autorelease];
    [shutBtn setTitle: PUNTAL(@"Shut Down", @"Shut Down")];
    [shutBtn setTarget: self]; [shutBtn setAction: @selector(onShutDown:)];
    [cv addSubview: shutBtn];

    NSButton *loginBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 114, 20, 94, 26)] autorelease];
    [loginBtn setTitle: PUNTAL(@"Log In", @"Log In")];
    [loginBtn setKeyEquivalent: @"\r"];
    [loginBtn setTarget: self]; [loginBtn setAction: @selector(onLogin:)];
    [cv addSubview: loginBtn];

    [NSApp activateIgnoringOtherApps: YES];
    [loginWin makeKeyAndOrderFront: nil];
    [loginWin makeFirstResponder: passField];
}

- (void) onLogin: (id)sender
{
    static int loginFailCount = 0;
    static time_t loginBlockedUntil = 0;
    time_t now = time(NULL);
    if (now < loginBlockedUntil) {
        long rem = (long)(loginBlockedUntil - now);
        [errLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"TooManyWaitFmt", @"Too many attempts. Wait %lds..."), rem]];
        [passField setStringValue: @""];
        return;
    }

    NSString *user = [userStrip selectedUsername];
    NSString *pass = [passField stringValue] ? [passField stringValue] : @"";
    if (!user || [user length] == 0) return;

    BOOL ok = NO;
    struct spwd *sp = getspnam([user UTF8String]);
    if (sp && sp->sp_pwdp && sp->sp_pwdp[0] != '\0' &&
        sp->sp_pwdp[0] != '*' && sp->sp_pwdp[0] != '!') {
        char *enc = crypt([pass UTF8String], sp->sp_pwdp);
        if (enc && strcmp(enc, sp->sp_pwdp) == 0) ok = YES;
    }

    if (ok) {
        loginFailCount = 0;
        loginBlockedUntil = 0;
        [user writeToFile: @"/run/punta-next-user"
               atomically: YES
                 encoding: NSUTF8StringEncoding
                    error: nil];
        [NSApp terminate: nil];
    } else {
        loginFailCount++;
        if (loginFailCount >= 5) {
            loginBlockedUntil = time(NULL) + 10;
            loginFailCount = 0;
            [errLabel setStringValue: PUNTAL(@"Too many failed attempts. Please wait 10s.", @"Too many failed attempts. Please wait 10s.")];
        } else {
            [errLabel setStringValue: PUNTAL(@"Incorrect password or locked account.", @"Incorrect password or locked account.")];
        }
        [passField setStringValue: @""];
        [loginWin makeFirstResponder: passField];
    }
}

- (void) onRestart: (id)sender
{
    NSInteger res = NSRunAlertPanel(PUNTAL(@"Restart Computer", @"Restart Computer"),
                                    PUNTAL(@"Are you sure you want to restart the computer?", @"Are you sure you want to restart the computer?"),
                                    PUNTAL(@"Cancel", @"Cancel"), PUNTAL(@"Restart", @"Restart"), nil);
    if (res == NSAlertAlternateReturn) {
        system("systemctl reboot >/dev/null 2>&1 || reboot");
    }
}

- (void) onShutDown: (id)sender
{
    NSInteger res = NSRunAlertPanel(PUNTAL(@"Shut Down Computer", @"Shut Down Computer"),
                                    PUNTAL(@"Are you sure you want to shut down the computer?", @"Are you sure you want to shut down the computer?"),
                                    PUNTAL(@"Cancel", @"Cancel"), PUNTAL(@"Shut Down", @"Shut Down"), nil);
    if (res == NSAlertAlternateReturn) {
        system("systemctl poweroff >/dev/null 2>&1 || poweroff");
    }
}

@end

int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaGreeter");
    [NSApplication sharedApplication];
    PuntaGreeterController *ctrl = [[PuntaGreeterController alloc] init];
    [NSApp setDelegate: ctrl];
    [NSApp run];
    [pool release];
    return 0;
}
