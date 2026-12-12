#ifndef PUNTA_SDK_H
#define PUNTA_SDK_H

#import <AppKit/AppKit.h>
#import "OS7Kit.h"
#import "OS7Sound.h"
#import "../OS7Icons/OS7IconLoader.h"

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
    NSRect sr = os7LiveScreenFrame();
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
    [win setTitle: (title ? OS7L(title, title) : @"Punta App")];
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
    [[appMenu addItemWithTitle: OS7L(@"Info Panel...", @"Info Panel...")
                        action: @selector(orderFrontStandardInfoPanel:)
                 keyEquivalent: @""] setTarget: NSApp];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [[appMenu addItemWithTitle: [NSString stringWithFormat: @"%@ %@", OS7L(@"Quit", @"Quit"), name]
                        action: @selector(terminate:)
                 keyEquivalent: @"q"] setTarget: NSApp];
    [mainMenu setSubmenu: appMenu forItem: appItem];

    NSMenuItem *editItem = [mainMenu addItemWithTitle: OS7L(@"Edit", @"Edit") action: NULL keyEquivalent: @""];
    NSMenu *editMenu = [[[NSMenu alloc] initWithTitle: OS7L(@"Edit", @"Edit")] autorelease];
    [editMenu addItemWithTitle: OS7L(@"Cut", @"Cut") action: @selector(cut:) keyEquivalent: @"x"];
    [editMenu addItemWithTitle: OS7L(@"Copy", @"Copy") action: @selector(copy:) keyEquivalent: @"c"];
    [editMenu addItemWithTitle: OS7L(@"Paste", @"Paste") action: @selector(paste:) keyEquivalent: @"v"];
    [editMenu addItemWithTitle: OS7L(@"Select All", @"Select All") action: @selector(selectAll:) keyEquivalent: @"a"];
    [mainMenu setSubmenu: editMenu forItem: editItem];

    return mainMenu;
}

/* Localized informational alert dialog */
static inline void puntaAlert(NSString *title, NSString *message)
{
    NSRunAlertPanel(OS7L(title, title), @"%@", OS7L(@"OK", @"OK"), nil, nil,
                    OS7L(message, message));
}

/* Localized confirmation dialog (returns YES if primary button clicked) */
static inline BOOL puntaConfirm(NSString *title, NSString *message, NSString *okTitle)
{
    NSString *ok = (okTitle && [okTitle length] > 0) ? OS7L(okTitle, okTitle) : OS7L(@"OK", @"OK");
    NSInteger r = NSRunAlertPanel(OS7L(title, title), @"%@", ok, OS7L(@"Cancel", @"Cancel"), nil,
                                  OS7L(message, message));
    return (r == NSAlertDefaultReturn);
}

/* Post a desktop toast notification via OS7MenuServer */
static inline void puntaNotify(NSString *title, NSString *message)
{
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"OS7ShowNotification"
                      object: nil
                    userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                        (title ? OS7L(title, title) : @"Punta"), @"title",
                        (message ? OS7L(message, message) : @""), @"message",
                        nil]];
}

/* Standard Punta OS app bootstrap helper for main() */
static inline int puntaRunApp(id<NSApplicationDelegate> delegate, NSString *appName)
{
    os7InstallCrashLogger(appName ? appName : @"PuntaApp");
    [NSApplication sharedApplication];
    [NSApp setDelegate: delegate];
    if (![NSApp mainMenu]) {
        [NSApp setMainMenu: puntaStandardMainMenu(appName)];
    }
    [NSApp run];
    return 0;
}

#endif /* PUNTA_SDK_H */
