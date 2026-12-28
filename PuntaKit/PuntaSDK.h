#ifndef PUNTA_SDK_H
#define PUNTA_SDK_H

#import <AppKit/AppKit.h>
#include <fcntl.h>
#include <sys/file.h>
#import "PuntaKit.h"
#import "PuntaSound.h"
#import "PuntaTextFit.h"
#import "PuntaToolbar.h"
#import "../PuntaIcons/PuntaIconLoader.h"

/* ============================================================================
 * Punta OS Developer SDK Umbrella Header
 * Provides high-level helpers for building native Punta OS (.app) applications
 * with automatic theme, global menu bar, crash logging, localization, and
 * standard dialogs.
 * ============================================================================ */

#define PUNTA_SDK_VERSION @"1.0"

/* Create a centered standard Punta OS window respecting the live screen & menu bar */
static inline NSWindow *puntaStandardWindow(NSString *title, CGFloat w, CGFloat h)
{
    NSRect sr = puntaActiveMonitorFrame();
    if (w > sr.size.width - 24.0) w = sr.size.width - 24.0;
    if (h > sr.size.height - 64.0) h = sr.size.height - 64.0;
    CGFloat x = floor(NSMidX(sr) - w * 0.5);
    CGFloat y = floor(NSMidY(sr) - h * 0.5);
    NSWindow *win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(x, y, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask |
                             NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: (title ? PUNTAL(title, title) : @"Punta App")];
    [win setMinSize: NSMakeSize(320.0, 220.0)];
    return win;
}

/* Build a standard Punta OS application menu with Info Panel + Quit */
static inline NSMenu *puntaStandardMainMenu(NSString *appName)
{
    NSString *name = (appName && [appName length] > 0) ? appName : [[NSProcessInfo processInfo] processName];
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: name] autorelease];

    NSMenuItem *appItem = [mainMenu addItemWithTitle: name action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: name] autorelease];
    [[appMenu addItemWithTitle: PUNTAL(@"Info Panel...", @"Info Panel...")
                        action: @selector(orderFrontStandardInfoPanel:)
                 keyEquivalent: @""] setTarget: NSApp];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [[appMenu addItemWithTitle: [NSString stringWithFormat: @"%@ %@", PUNTAL(@"Quit", @"Quit"), name]
                        action: @selector(terminate:)
                 keyEquivalent: @"q"] setTarget: NSApp];
    [mainMenu setSubmenu: appMenu forItem: appItem];

    NSMenuItem *editItem = [mainMenu addItemWithTitle: PUNTAL(@"Edit", @"Edit") action: NULL keyEquivalent: @""];
    NSMenu *editMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Edit", @"Edit")] autorelease];
    [editMenu addItemWithTitle: PUNTAL(@"Cut", @"Cut") action: @selector(cut:) keyEquivalent: @"x"];
    [editMenu addItemWithTitle: PUNTAL(@"Copy", @"Copy") action: @selector(copy:) keyEquivalent: @"c"];
    [editMenu addItemWithTitle: PUNTAL(@"Paste", @"Paste") action: @selector(paste:) keyEquivalent: @"v"];
    [editMenu addItemWithTitle: PUNTAL(@"Select All", @"Select All") action: @selector(selectAll:) keyEquivalent: @"a"];
    [mainMenu setSubmenu: editMenu forItem: editItem];

    return mainMenu;
}

/* Localized informational alert dialog */
static inline void puntaAlert(NSString *title, NSString *message)
{
    NSRunAlertPanel(PUNTAL(title, title), @"%@", PUNTAL(@"OK", @"OK"), nil, nil,
                    PUNTAL(message, message));
}

/* Localized confirmation dialog (returns YES if primary button clicked) */
static inline BOOL puntaConfirm(NSString *title, NSString *message, NSString *okTitle)
{
    NSString *ok = (okTitle && [okTitle length] > 0) ? PUNTAL(okTitle, okTitle) : PUNTAL(@"OK", @"OK");
    NSInteger r = NSRunAlertPanel(PUNTAL(title, title), @"%@", ok, PUNTAL(@"Cancel", @"Cancel"), nil,
                                  PUNTAL(message, message));
    return (r == NSAlertDefaultReturn);
}

/* Post a desktop toast notification via PuntaMenuServer */
static inline void puntaNotify(NSString *title, NSString *message)
{
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaShowNotification"
                      object: nil
                    userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                        (title ? PUNTAL(title, title) : @"Punta"), @"title",
                        (message ? PUNTAL(message, message) : @""), @"message",
                        nil]];
}

/* Resolve a possibly relative filesystem path against the caller's cwd. */
static inline NSString *puntaResolveAbsolutePath(NSString *rawPath)
{
    if (!rawPath || [rawPath length] == 0) return @"";
    if ([rawPath hasPrefix: @"/"]) return [rawPath stringByStandardizingPath];
    NSString *cwd = [[NSFileManager defaultManager] currentDirectoryPath];
    if (!cwd || [cwd length] == 0) return rawPath;
    return [[cwd stringByAppendingPathComponent: rawPath] stringByStandardizingPath];
}

/* Drain any queued single-instance handoff payloads written while the primary
 * process was starting up or busy. Returns payloads in FIFO order. */
static inline NSArray *puntaDrainSingleInstancePayloads(NSString *appId)
{
    if (!appId || [appId length] == 0) return [NSArray array];
    NSString *qDir = [puntaRuntimeDir() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"handoff_%@", appId]];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *entries = [fm directoryContentsAtPath: qDir];
    if (!entries || [entries count] == 0) return [NSArray array];
    NSArray *sorted = [entries sortedArrayUsingSelector: @selector(compare:)];
    NSMutableArray *out = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [sorted count]; i++) {
        NSString *fn = [sorted objectAtIndex: i];
        if (![fn hasSuffix: @".req"]) continue;
        NSString *fp = [qDir stringByAppendingPathComponent: fn];
        NSData *rawData = [NSData dataWithContentsOfFile: fp];
        if (rawData == nil) {
            NSString *badPath = [fp stringByAppendingString: @".bad"];
            rename([fp UTF8String], [badPath UTF8String]);
            puntaLog(appId, @"Single-instance handoff unreadable, moved to %@", [badPath lastPathComponent]);
            continue;
        }
        NSString *content = nil;
        if ([rawData length] == 0) {
            content = @"";
        } else {
            content = [[[NSString alloc] initWithData: rawData encoding: NSUTF8StringEncoding] autorelease];
        }
        if (content == nil) {
            NSString *badPath = [fp stringByAppendingString: @".bad"];
            rename([fp UTF8String], [badPath UTF8String]);
            puntaLog(appId, @"Single-instance handoff invalid UTF-8 (%lu bytes), moved to %@",
                     (unsigned long)[rawData length], [badPath lastPathComponent]);
            continue;
        }
        unlink([fp UTF8String]);
        [out addObject: content];
    }
    return out;
}

/* Single-instance lock: if another instance is already running, enqueue payload
 * atomically in runtime handoff dir, notify via NSDistributedNotificationCenter,
 * and return NO so the secondary process exits cleanly without losing cold-start opens. */
static inline BOOL puntaAcquireSingleInstance(NSString *appId, NSString *notifName, NSString *payload)
{
    if (!appId || [appId length] == 0) return YES;
    NSString *lockPath = [puntaRuntimeDir() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%@.lock", appId]];
    int fd = open([lockPath UTF8String], O_CREAT | O_RDWR | O_CLOEXEC, 0600);
    if (fd < 0) return YES;
    if (flock(fd, LOCK_EX | LOCK_NB) == 0) {
        /* Keep fd open for process lifetime; kernel releases flock automatically on exit/crash */
        return YES;
    }
    close(fd);

    NSString *safePayload = payload ? payload : @"";
    NSString *qDir = [puntaRuntimeDir() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"handoff_%@", appId]];
    mkdir([qDir UTF8String], 0700);
    struct timespec ts;
    memset(&ts, 0, sizeof(ts));
    clock_gettime(CLOCK_REALTIME, &ts);
    NSString *baseName = [NSString stringWithFormat: @"%012ld_%09ld_%d",
                          (long)ts.tv_sec, (long)ts.tv_nsec, (int)getpid()];
    NSString *tmpPath = [qDir stringByAppendingPathComponent: [baseName stringByAppendingString: @".tmp"]];
    NSString *reqPath = [qDir stringByAppendingPathComponent: [baseName stringByAppendingString: @".req"]];
    NSError *writeErr = nil;
    if ([safePayload writeToFile: tmpPath atomically: NO encoding: NSUTF8StringEncoding error: &writeErr]) {
        if (rename([tmpPath UTF8String], [reqPath UTF8String]) != 0) {
            unlink([tmpPath UTF8String]);
            puntaLog(appId, @"Single-instance handoff rename failed: %s", strerror(errno));
        }
    } else {
        puntaLog(appId, @"Single-instance handoff write failed: %@", writeErr);
    }

    if (notifName && [notifName length] > 0) {
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: notifName
                          object: safePayload
                        userInfo: nil
              deliverImmediately: YES];
        [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.08]];
    }
    return NO;
}

/* Standard Punta OS app bootstrap helper for main() */
static inline int puntaRunApp(id<NSApplicationDelegate> delegate, NSString *appName)
{
    puntaInstallCrashLogger(appName ? appName : @"PuntaApp");
    [NSApplication sharedApplication];
    [NSApp setDelegate: delegate];
    if (![NSApp mainMenu]) {
        [NSApp setMainMenu: puntaStandardMainMenu(appName)];
    }
    [NSApp run];
    return 0;
}

#endif /* PUNTA_SDK_H */
