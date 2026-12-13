#import <AppKit/AppKit.h>
#import "../OS7Kit/OS7Kit.h"
#import <GNUstepGUI/GSDisplayServer.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>

static NSColor *os7PlayerAccentColor(void)
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud synchronize];
    NSString *hex = [ud stringForKey: @"OS7DesktopColor"];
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

typedef enum {
    OS7IconRewind = 0,
    OS7IconPlay,
    OS7IconPause,
    OS7IconForward,
    OS7IconVolume,
    OS7IconMuted,
    OS7IconOpen,
    OS7IconFullscreen
} OS7MediaIconKind;

@interface OS7MediaIconBtn : NSView
{
    OS7MediaIconKind kind;
    BOOL hover;
    id   target;
    SEL  action;
}
- (id) initWithFrame: (NSRect)f kind: (OS7MediaIconKind)k;
- (void) setKind: (OS7MediaIconKind)k;
- (void) setTarget: (id)t action: (SEL)s;
@end

@implementation OS7MediaIconBtn

- (id) initWithFrame: (NSRect)f kind: (OS7MediaIconKind)k
{
    self = [super initWithFrame: f];
    if (self) kind = k;
    return self;
}

- (void) setKind: (OS7MediaIconKind)k { kind = k; [self setNeedsDisplay: YES]; }
- (void) setTarget: (id)t action: (SEL)s { target = t; action = s; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    if (hover) {
        [[NSColor colorWithCalibratedWhite: 0.90 alpha: 1.0] setFill];
        [[NSBezierPath bezierPathWithRoundedRect: NSInsetRect(b, 2, 2) xRadius: 4 yRadius: 4] fill];
    }

    NSColor *fg = [NSColor colorWithCalibratedWhite: 0.16 alpha: 1.0];
    [fg setFill];
    [fg setStroke];

    CGFloat cx = NSMidX(b), cy = NSMidY(b);

    if (kind == OS7IconPlay) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p moveToPoint: NSMakePoint(cx - 5, cy - 6)];
        [p lineToPoint: NSMakePoint(cx + 6, cy)];
        [p lineToPoint: NSMakePoint(cx - 5, cy + 6)];
        [p closePath];
        [p fill];
    } else if (kind == OS7IconPause) {
        NSRectFill(NSMakeRect(cx - 5, cy - 6, 3.5, 12));
        NSRectFill(NSMakeRect(cx + 1.5, cy - 6, 3.5, 12));
    } else if (kind == OS7IconRewind) {
        NSRectFill(NSMakeRect(cx - 7, cy - 5, 2, 10));
        NSBezierPath *p1 = [NSBezierPath bezierPath];
        [p1 moveToPoint: NSMakePoint(cx - 4, cy)];
        [p1 lineToPoint: NSMakePoint(cx + 2, cy - 5)];
        [p1 lineToPoint: NSMakePoint(cx + 2, cy + 5)];
        [p1 closePath];
        [p1 fill];
        NSBezierPath *p2 = [NSBezierPath bezierPath];
        [p2 moveToPoint: NSMakePoint(cx + 2, cy)];
        [p2 lineToPoint: NSMakePoint(cx + 8, cy - 5)];
        [p2 lineToPoint: NSMakePoint(cx + 8, cy + 5)];
        [p2 closePath];
        [p2 fill];
    } else if (kind == OS7IconForward) {
        NSRectFill(NSMakeRect(cx + 5, cy - 5, 2, 10));
        NSBezierPath *p1 = [NSBezierPath bezierPath];
        [p1 moveToPoint: NSMakePoint(cx + 4, cy)];
        [p1 lineToPoint: NSMakePoint(cx - 2, cy - 5)];
        [p1 lineToPoint: NSMakePoint(cx - 2, cy + 5)];
        [p1 closePath];
        [p1 fill];
        NSBezierPath *p2 = [NSBezierPath bezierPath];
        [p2 moveToPoint: NSMakePoint(cx - 2, cy)];
        [p2 lineToPoint: NSMakePoint(cx - 8, cy - 5)];
        [p2 lineToPoint: NSMakePoint(cx - 8, cy + 5)];
        [p2 closePath];
        [p2 fill];
    } else if (kind == OS7IconVolume || kind == OS7IconMuted) {
        NSBezierPath *sp = [NSBezierPath bezierPath];
        [sp moveToPoint: NSMakePoint(cx - 7, cy - 2.5)];
        [sp lineToPoint: NSMakePoint(cx - 3.5, cy - 2.5)];
        [sp lineToPoint: NSMakePoint(cx + 1, cy - 6)];
        [sp lineToPoint: NSMakePoint(cx + 1, cy + 6)];
        [sp lineToPoint: NSMakePoint(cx - 3.5, cy + 2.5)];
        [sp lineToPoint: NSMakePoint(cx - 7, cy + 2.5)];
        [sp closePath];
        [sp fill];
        if (kind == OS7IconVolume) {
            NSBezierPath *w1 = [NSBezierPath bezierPath];
            [w1 setLineWidth: 1.5];
            [w1 appendBezierPathWithArcWithCenter: NSMakePoint(cx + 1.5, cy) radius: 4.0 startAngle: -45 endAngle: 45];
            [w1 stroke];
            NSBezierPath *w2 = [NSBezierPath bezierPath];
            [w2 setLineWidth: 1.5];
            [w2 appendBezierPathWithArcWithCenter: NSMakePoint(cx + 1.5, cy) radius: 7.0 startAngle: -45 endAngle: 45];
            [w2 stroke];
        } else {
            NSBezierPath *x = [NSBezierPath bezierPath];
            [x setLineWidth: 1.6];
            [x moveToPoint: NSMakePoint(cx + 3, cy - 3)];
            [x lineToPoint: NSMakePoint(cx + 8, cy + 3)];
            [x moveToPoint: NSMakePoint(cx + 8, cy - 3)];
            [x lineToPoint: NSMakePoint(cx + 3, cy + 3)];
            [x stroke];
        }
    } else if (kind == OS7IconOpen) {
        NSBezierPath *fld = [NSBezierPath bezierPath];
        [fld setLineWidth: 1.4];
        [fld moveToPoint: NSMakePoint(cx - 7, cy - 5)];
        [fld lineToPoint: NSMakePoint(cx + 7, cy - 5)];
        [fld lineToPoint: NSMakePoint(cx + 7, cy + 3)];
        [fld lineToPoint: NSMakePoint(cx - 1, cy + 3)];
        [fld lineToPoint: NSMakePoint(cx - 3, cy + 5)];
        [fld lineToPoint: NSMakePoint(cx - 7, cy + 5)];
        [fld closePath];
        [fld stroke];
    } else if (kind == OS7IconFullscreen) {
        NSBezierPath *box = [NSBezierPath bezierPathWithRect: NSMakeRect(cx - 7, cy - 5, 14, 10)];
        [box setLineWidth: 1.5];
        [box stroke];
    }
}

- (void) mouseEntered: (NSEvent *)ev { hover = YES; [self setNeedsDisplay: YES]; }
- (void) mouseExited: (NSEvent *)ev  { hover = NO;  [self setNeedsDisplay: YES]; }
- (void) mouseDown: (NSEvent *)ev
{
    if (target && action && [target respondsToSelector: action]) {
        [target performSelector: action withObject: self];
    }
}

@end

@interface OS7FlatBar : NSView
{
    double fraction;
    BOOL   isVolume;
    id     target;
    SEL    action;
}
- (void) setVolumeMode: (BOOL)v;
- (void) setFraction: (double)f;
- (double) fraction;
- (void) setTarget: (id)t action: (SEL)s;
@end

@implementation OS7FlatBar

- (void) setVolumeMode: (BOOL)v { isVolume = v; [self setNeedsDisplay: YES]; }
- (void) setFraction: (double)f
{
    if (f < 0.0) f = 0.0;
    if (f > 1.0) f = 1.0;
    fraction = f;
    [self setNeedsDisplay: YES];
}
- (double) fraction { return fraction; }
- (void) setTarget: (id)t action: (SEL)s { target = t; action = s; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    CGFloat midY = NSMidY(b);
    CGFloat trackH = isVolume ? 3.5 : 4.0;
    NSRect track = NSMakeRect(4, midY - trackH / 2.0, b.size.width - 8, trackH);

    [[NSColor colorWithCalibratedWhite: (isVolume ? 0.80 : 0.30) alpha: 1.0] setFill];
    NSRectFill(track);

    CGFloat fillW = track.size.width * fraction;
    if (fillW > 0) {
        [os7PlayerAccentColor() setFill];
        NSRectFill(NSMakeRect(track.origin.x, track.origin.y, fillW, trackH));
    }

    CGFloat kx = track.origin.x + fillW;
    CGFloat kr = isVolume ? 5.0 : 5.5;
    NSBezierPath *knob = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(kx - kr, midY - kr, kr * 2, kr * 2)];
    [os7PlayerAccentColor() setFill];
    [knob fill];
}

- (void) updateFromEvent: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    CGFloat w = [self bounds].size.width - 8;
    double f = (w > 0) ? (pt.x - 4.0) / w : 0.0;
    [self setFraction: f];
    if (target && action && [target respondsToSelector: action]) {
        [target performSelector: action withObject: self];
    }
}

- (void) mouseDown: (NSEvent *)ev    { [self updateFromEvent: ev]; }
- (void) mouseDragged: (NSEvent *)ev { [self updateFromEvent: ev]; }

@end

@interface OS7StageView : NSView
{
    BOOL showBigPlay;
    id   target;
    SEL  action;
}
- (void) setShowBigPlay: (BOOL)s;
- (void) setTarget: (id)t action: (SEL)s;
@end

@implementation OS7StageView

- (void) setShowBigPlay: (BOOL)s { showBigPlay = s; [self setNeedsDisplay: YES]; }
- (void) setTarget: (id)t action: (SEL)s { target = t; action = s; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.11 green: 0.12 blue: 0.13 alpha: 1.0] setFill];
    NSRectFill(b);

    if (showBigPlay) {
        CGFloat cx = NSMidX(b), cy = NSMidY(b);
        CGFloat r = 34.0;
        [[NSColor colorWithCalibratedWhite: 0.30 alpha: 0.85] setFill];
        [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(cx - r, cy - r, r * 2, r * 2)] fill];

        [[NSColor whiteColor] setFill];
        NSBezierPath *tri = [NSBezierPath bezierPath];
        [tri moveToPoint: NSMakePoint(cx - 10, cy - 14)];
        [tri lineToPoint: NSMakePoint(cx + 16, cy)];
        [tri lineToPoint: NSMakePoint(cx - 10, cy + 14)];
        [tri closePath];
        [tri fill];
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    if (target && action && [target respondsToSelector: action]) {
        [target performSelector: action withObject: self];
    }
}

@end

@interface OS7PlayerApp : NSObject <NSApplicationDelegate>
{
    NSWindow        *mainWin;
    NSWindow        *videoWin;
    OS7StageView    *stageView;
    OS7FlatBar      *seekBar;
    OS7FlatBar      *volBar;
    NSTextField     *timeLabel;
    OS7MediaIconBtn *playBtn;
    OS7MediaIconBtn *muteBtn;

    NSTask          *mpvTask;
    NSString        *ipcSockPath;
    NSString        *currentFile;
    NSTimer         *pollTimer;
    BOOL             isPaused;
    BOOL             isMuted;
    BOOL             isFullscreen;
    NSRect           savedWinFrame;
    double           durationSecs;
    double           posSecs;
}
@end

static NSString *os7FmtTime(double secs)
{
    if (secs < 0) secs = 0;
    int s = (int)secs;
    int m = s / 60;
    int h = m / 60;
    if (h > 0) {
        return [NSString stringWithFormat: @"%d:%02d:%02d", h, m % 60, s % 60];
    }
    return [NSString stringWithFormat: @"%02d:%02d", m, s % 60];
}

@implementation OS7PlayerApp

- (id) init
{
    self = [super init];
    if (self) {
        ipcSockPath = [[os7RuntimeDir() stringByAppendingPathComponent:
            [NSString stringWithFormat: @"player-%d.sock", (int)getpid()]] retain];
        isPaused = NO;
        isMuted = NO;
        durationSecs = 0;
        posSecs = 0;
    }
    return self;
}

- (void) dealloc
{
    [pollTimer invalidate];
    if (mpvTask && [mpvTask isRunning]) {
        [mpvTask terminate];
    }
    unlink([ipcSockPath UTF8String]);
    RELEASE(mpvTask);
    RELEASE(ipcSockPath);
    RELEASE(currentFile);
    [super dealloc];
}

- (NSString *) sendMpvCmd: (NSString *)jsonLine expectReply: (BOOL)needReply
{
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return nil;

    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    strncpy(addr.sun_path, [ipcSockPath UTF8String], sizeof(addr.sun_path) - 1);

    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(fd);
        return nil;
    }

    NSData *d = [[jsonLine stringByAppendingString: @"\n"] dataUsingEncoding: NSUTF8StringEncoding];
    write(fd, [d bytes], [d length]);

    NSString *reply = nil;
    if (needReply) {
        struct timeval tv = {0, 80000};
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
        char buf[1024];
        ssize_t n = read(fd, buf, sizeof(buf) - 1);
        if (n > 0) {
            buf[n] = '\0';
            reply = [NSString stringWithUTF8String: buf];
        }
    }
    close(fd);
    return reply;
}

- (double) queryMpvDouble: (NSString *)prop
{
    NSString *cmd = [NSString stringWithFormat: @"{ \"command\": [\"get_property\", \"%@\"] }", prop];
    NSString *rep = [self sendMpvCmd: cmd expectReply: YES];
    if (!rep) return -1.0;
    NSRange r = [rep rangeOfString: @"\"data\":"];
    if (r.location == NSNotFound) return -1.0;
    NSString *sub = [[rep substringFromIndex: NSMaxRange(r)] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
    if ([sub hasPrefix: @"null"] || [sub hasPrefix: @"false"]) return -1.0;
    return [sub doubleValue];
}

- (void) ensureMpvRunning
{
    if (mpvTask && [mpvTask isRunning]) return;

    NSString *mpvBin = nil;
    if ([[NSFileManager defaultManager] isExecutableFileAtPath: @"/usr/bin/mpv"]) {
        mpvBin = @"/usr/bin/mpv";
    } else if ([[NSFileManager defaultManager] isExecutableFileAtPath: @"/usr/local/bin/mpv"]) {
        mpvBin = @"/usr/local/bin/mpv";
    }
    if (!mpvBin) {
        [mainWin setTitle: [NSString stringWithFormat: @"%@ — mpv not found", OS7L(@"Player", @"Player")]];
        return;
    }

    unlink([ipcSockPath UTF8String]);
    unsigned long wid = (unsigned long)(uintptr_t)[GSCurrentServer() windowDevice: [videoWin windowNumber]];

    mpvTask = [[NSTask alloc] init];
    [mpvTask setLaunchPath: mpvBin];
    [mpvTask setArguments: [NSArray arrayWithObjects:
        @"--idle=yes",
        @"--no-terminal",
        @"--keep-open=yes",
        @"--force-window=yes",
        @"--vo=x11",
        @"--hwdec=no",
        @"--ao=pulse,pipewire,alsa",
        [NSString stringWithFormat: @"--wid=%lu", wid],
        [NSString stringWithFormat: @"--input-ipc-server=%@", ipcSockPath],
        nil]];
    [mpvTask launch];

    int i;
    for (i = 0; i < 40; i++) {
        if ([[NSFileManager defaultManager] fileExistsAtPath: ipcSockPath]) break;
        usleep(50000);
    }
}

- (void) syncVideoWindowFrame
{
    if (!mainWin || !videoWin) return;
    NSRect f = [mainWin frame];
    NSRect cr = [NSWindow contentRectForFrameRect: f styleMask: [mainWin styleMask]];
    NSRect vr = NSMakeRect(cr.origin.x, cr.origin.y + 52, cr.size.width, cr.size.height - 52);
    if (vr.size.width < 100) vr.size.width = 100;
    if (vr.size.height < 80) vr.size.height = 80;
    [videoWin setFrame: vr display: YES];
}

- (void) openMediaFile: (NSString *)path
{
    if (!path || ![[NSFileManager defaultManager] fileExistsAtPath: path]) return;
    ASSIGN(currentFile, path);
    [stageView setShowBigPlay: NO];
    [videoWin orderFront: nil];
    [self syncVideoWindowFrame];
    [self ensureMpvRunning];

    NSString *esc = [path stringByReplacingOccurrencesOfString: @"\\" withString: @"\\\\"];
    esc = [esc stringByReplacingOccurrencesOfString: @"\"" withString: @"\\\""];
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"loadfile\", \"%@\", \"replace\"] }", esc] expectReply: NO];
    [self sendMpvCmd: @"{ \"command\": [\"set_property\", \"pause\", false] }" expectReply: NO];
    isPaused = NO;
    [playBtn setKind: OS7IconPause];
    [mainWin setTitle: [NSString stringWithFormat: @"%@ — %@", OS7L(@"Player", @"Player"), [path lastPathComponent]]];
}

- (void) onOpen: (id)sender
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setAllowsMultipleSelection: NO];
    [op setCanChooseDirectories: NO];
    if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
        [self openMediaFile: [[op filenames] objectAtIndex: 0]];
    }
}

- (void) onPlayPause: (id)sender
{
    if (!currentFile) {
        [self onOpen: nil];
        return;
    }
    isPaused = !isPaused;
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"set_property\", \"pause\", %@] }",
                       isPaused ? @"true" : @"false"]
         expectReply: NO];
    [playBtn setKind: (isPaused ? OS7IconPlay : OS7IconPause)];
}

- (void) onStop: (id)sender
{
    [self sendMpvCmd: @"{ \"command\": [\"stop\"] }" expectReply: NO];
    isPaused = YES;
    [playBtn setKind: OS7IconPlay];
    [seekBar setFraction: 0.0];
    [timeLabel setStringValue: @"00:00 / 00:00"];
    [videoWin orderOut: nil];
    [stageView setShowBigPlay: YES];
}

- (void) onRewind: (id)sender
{
    [self sendMpvCmd: @"{ \"command\": [\"seek\", -10, \"relative\"] }" expectReply: NO];
}

- (void) onForward: (id)sender
{
    [self sendMpvCmd: @"{ \"command\": [\"seek\", 10, \"relative\"] }" expectReply: NO];
}

- (void) onSeek: (id)sender
{
    if (durationSecs <= 0) return;
    double target = [seekBar fraction] * durationSecs;
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"seek\", %.2f, \"absolute\"] }", target]
         expectReply: NO];
}

- (void) onVolume: (id)sender
{
    int v = (int)([volBar fraction] * 100.0);
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"set_property\", \"volume\", %d] }", v]
         expectReply: NO];
}

- (void) onMute: (id)sender
{
    isMuted = !isMuted;
    [self sendMpvCmd: [NSString stringWithFormat: @"{ \"command\": [\"set_property\", \"mute\", %@] }",
                       isMuted ? @"true" : @"false"]
         expectReply: NO];
    [muteBtn setKind: (isMuted ? OS7IconMuted : OS7IconVolume)];
}

- (void) onFullscreen: (id)sender
{
    if (!isFullscreen) {
        savedWinFrame = [mainWin frame];
        NSRect sr = [[NSScreen mainScreen] frame];
        [mainWin setFrame: NSMakeRect(0, 0, sr.size.width, sr.size.height - 24) display: YES];
        isFullscreen = YES;
    } else {
        [mainWin setFrame: savedWinFrame display: YES];
        isFullscreen = NO;
    }
    [self syncVideoWindowFrame];
}

- (void) onPollTick: (NSTimer *)t
{
    if (!mpvTask || ![mpvTask isRunning] || !currentFile) return;
    double d = [self queryMpvDouble: @"duration"];
    double p = [self queryMpvDouble: @"time-pos"];
    if (d > 0) durationSecs = d;
    if (p >= 0) posSecs = p;
    if (durationSecs > 0) {
        [seekBar setFraction: (posSecs / durationSecs)];
        [timeLabel setStringValue: [NSString stringWithFormat: @"%@ / %@", os7FmtTime(posSecs), os7FmtTime(durationSecs)]];
    }
}

- (void) setupMenu
{
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"OS7Player"] autorelease];

    NSMenuItem *appItem = [mainMenu addItemWithTitle: @"OS7Player" action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"OS7Player"] autorelease];
    [appMenu addItemWithTitle: @"Info Panel..." action: @selector(orderFrontStandardInfoPanel:) keyEquivalent: @""];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: OS7L(@"QuitAppFmt", @"Quit %@"), OS7L(@"Player", @"Player")] action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];

    NSMenuItem *fileItem = [mainMenu addItemWithTitle: @"File" action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: @"File"] autorelease];
    [[fileMenu addItemWithTitle: @"Open Media..." action: @selector(onOpen:) keyEquivalent: @"o"] setTarget: self];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [fileMenu addItemWithTitle: @"Close Window" action: @selector(performClose:) keyEquivalent: @"w"];
    [fileItem setSubmenu: fileMenu];

    NSMenuItem *playItem = [mainMenu addItemWithTitle: @"Playback" action: NULL keyEquivalent: @""];
    NSMenu *playMenu = [[[NSMenu alloc] initWithTitle: @"Playback"] autorelease];
    [[playMenu addItemWithTitle: @"Play / Pause" action: @selector(onPlayPause:) keyEquivalent: @" "] setTarget: self];
    [[playMenu addItemWithTitle: @"Stop" action: @selector(onStop:) keyEquivalent: @""] setTarget: self];
    [[playMenu addItemWithTitle: @"Rewind 10s" action: @selector(onRewind:) keyEquivalent: @""] setTarget: self];
    [[playMenu addItemWithTitle: @"Forward 10s" action: @selector(onForward:) keyEquivalent: @""] setTarget: self];
    [playMenu addItem: [NSMenuItem separatorItem]];
    [[playMenu addItemWithTitle: @"Mute" action: @selector(onMute:) keyEquivalent: @"m"] setTarget: self];
    [[playMenu addItemWithTitle: @"Toggle Fullscreen" action: @selector(onFullscreen:) keyEquivalent: @"f"] setTarget: self];
    [playItem setSubmenu: playMenu];

    [NSApp setMainMenu: mainMenu];
}

- (void) windowDidMove: (NSNotification *)n  { [self syncVideoWindowFrame]; }
- (void) windowDidResize: (NSNotification *)n { [self syncVideoWindowFrame]; }

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    [self openMediaFile: filename];
    return YES;
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
    [self setupMenu];

    NSRect sr = [[NSScreen mainScreen] frame];
    CGFloat w = 640.0, h = 420.0;
    mainWin = [[NSWindow alloc]
        initWithContentRect: NSMakeRect((sr.size.width - w) / 2.0, (sr.size.height - h) / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [mainWin setTitle: OS7L(@"Player", @"Player")];
    [mainWin setReleasedWhenClosed: NO];
    [mainWin setMinSize: NSMakeSize(400, 260)];
    [mainWin setDelegate: (id)self];

    NSView *cv = [mainWin contentView];

    /* Koyu video sahnesi (ekranın üst kısmını tam kaplar, dosya yoksa ortada Play simgesi) */
    stageView = [[[OS7StageView alloc] initWithFrame: NSMakeRect(0, 52, w, h - 52)] autorelease];
    [stageView setShowBigPlay: YES];
    [stageView setTarget: self action: @selector(onPlayPause:)];
    [stageView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [cv addSubview: stageView];

    /* Alt beyaz kontrol şeridi (40px) + üstünde tam genişlikte 12px ilerleme çubuğu */
    NSBox *ctrlBar = [[[NSBox alloc] initWithFrame: NSMakeRect(0, 0, w, 40)] autorelease];
    [ctrlBar setBoxType: NSBoxCustom];
    [ctrlBar setBorderType: NSNoBorder];
    [ctrlBar setFillColor: [NSColor whiteColor]];
    [ctrlBar setTitlePosition: NSNoTitle];
    [ctrlBar setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
    [cv addSubview: ctrlBar];

    seekBar = [[[OS7FlatBar alloc] initWithFrame: NSMakeRect(0, 40, w, 12)] autorelease];
    [seekBar setVolumeMode: NO];
    [seekBar setFraction: 0.0];
    [seekBar setTarget: self action: @selector(onSeek:)];
    [seekBar setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
    [cv addSubview: seekBar];

    /* Sol simgesel kontrol grubu: |<   >   >|   Ses + Ses Çubuğu */
    OS7MediaIconBtn *rewBtn = [[[OS7MediaIconBtn alloc] initWithFrame: NSMakeRect(12, 6, 28, 28) kind: OS7IconRewind] autorelease];
    [rewBtn setTarget: self action: @selector(onRewind:)];
    [cv addSubview: rewBtn];

    playBtn = [[[OS7MediaIconBtn alloc] initWithFrame: NSMakeRect(46, 6, 28, 28) kind: OS7IconPlay] autorelease];
    [playBtn setTarget: self action: @selector(onPlayPause:)];
    [cv addSubview: playBtn];

    OS7MediaIconBtn *fwdBtn = [[[OS7MediaIconBtn alloc] initWithFrame: NSMakeRect(80, 6, 28, 28) kind: OS7IconForward] autorelease];
    [fwdBtn setTarget: self action: @selector(onForward:)];
    [cv addSubview: fwdBtn];

    muteBtn = [[[OS7MediaIconBtn alloc] initWithFrame: NSMakeRect(124, 6, 28, 28) kind: OS7IconVolume] autorelease];
    [muteBtn setTarget: self action: @selector(onMute:)];
    [cv addSubview: muteBtn];

    volBar = [[[OS7FlatBar alloc] initWithFrame: NSMakeRect(156, 11, 76, 18)] autorelease];
    [volBar setVolumeMode: YES];
    [volBar setFraction: 0.85];
    [volBar setTarget: self action: @selector(onVolume:)];
    [cv addSubview: volBar];

    /* Sağ grup: Süre + Dosya Aç + Tam Ekran */
    timeLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(w - 184, 11, 108, 18)] autorelease];
    [timeLabel setBezeled: NO]; [timeLabel setDrawsBackground: NO];
    [timeLabel setEditable: NO]; [timeLabel setSelectable: NO];
    [timeLabel setAlignment: NSRightTextAlignment];
    [timeLabel setFont: [NSFont systemFontOfSize: 11.5]];
    [timeLabel setTextColor: [NSColor colorWithCalibratedWhite: 0.22 alpha: 1.0]];
    [timeLabel setStringValue: @"00:00 / 00:00"];
    [timeLabel setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [cv addSubview: timeLabel];

    OS7MediaIconBtn *openBtn = [[[OS7MediaIconBtn alloc] initWithFrame: NSMakeRect(w - 68, 6, 28, 28) kind: OS7IconOpen] autorelease];
    [openBtn setTarget: self action: @selector(onOpen:)];
    [openBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [cv addSubview: openBtn];

    OS7MediaIconBtn *fsBtn = [[[OS7MediaIconBtn alloc] initWithFrame: NSMakeRect(w - 36, 6, 28, 28) kind: OS7IconFullscreen] autorelease];
    [fsBtn setTarget: self action: @selector(onFullscreen:)];
    [fsBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [cv addSubview: fsBtn];

    videoWin = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(0, 0, 200, 150)
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [videoWin setBackgroundColor: [NSColor colorWithCalibratedWhite: 0.08 alpha: 1.0]];
    [mainWin addChildWindow: videoWin ordered: NSWindowAbove];
    [videoWin orderOut: nil];

    [mainWin makeKeyAndOrderFront: nil];

    pollTimer = [NSTimer scheduledTimerWithTimeInterval: 0.4
                                                 target: self
                                               selector: @selector(onPollTick:)
                                               userInfo: nil
                                                repeats: YES];

    NSArray *args = [[NSProcessInfo processInfo] arguments];
    if ([args count] > 1) {
        NSString *arg = [args objectAtIndex: 1];
        if (![arg hasPrefix: @"-"]) {
            [self openMediaFile: arg];
        }
    }
}

- (void) actionNewWindow: (id)sender
{
    if (mainWin) {
        [NSApp activateIgnoringOtherApps: YES];
        [mainWin makeKeyAndOrderFront: nil];
    }
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)app { return NO; }

@end

int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    os7InstallCrashLogger(@"OS7Player");
    [NSApplication sharedApplication];
    OS7PlayerApp *app = [[OS7PlayerApp alloc] init];
    [NSApp setDelegate: app];
    [NSApp run];
    [pool release];
    return 0;
}
