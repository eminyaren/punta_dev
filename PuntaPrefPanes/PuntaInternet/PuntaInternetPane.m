#import "../../PuntaKit/PuntaLocalize.h"
#import <AppKit/AppKit.h>
#import <PreferencePanes/NSPreferencePane.h>

static NSString *capNet(NSString *cmd)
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

static NSString *resolveDesktopIcon(NSString *iconName)
{
    if (!iconName || [iconName length] == 0) return nil;
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([iconName hasPrefix: @"/"] && [fm fileExistsAtPath: iconName]) return iconName;

    NSArray *exts = [NSArray arrayWithObjects: @"", @".png", @".tiff", @".xpm", @".svg", nil];
    NSArray *bases = [NSArray arrayWithObjects:
        @"/usr/share/icons/hicolor/48x48/apps",
        @"/usr/share/icons/hicolor/64x64/apps",
        @"/usr/share/icons/hicolor/32x32/apps",
        @"/usr/share/icons/hicolor/scalable/apps",
        @"/usr/share/pixmaps",
        nil];
    NSUInteger b, e;
    for (b = 0; b < [bases count]; b++) {
        NSString *dir = [bases objectAtIndex: b];
        for (e = 0; e < [exts count]; e++) {
            NSString *cand = [dir stringByAppendingPathComponent:
                              [iconName stringByAppendingString: [exts objectAtIndex: e]]];
            if ([fm fileExistsAtPath: cand]) return cand;
        }
    }
    return nil;
}

@interface PuntaInternetPane : NSPreferencePane
{
    NSPopUpButton *browserPopup;
    NSImageView *iconView;
    NSTextField *infoLabel;
    NSMutableArray *browsers;
}
@end

@implementation PuntaInternetPane
- (void) dealloc
{
    [browsers release];
    [super dealloc];
}

- (void) _discoverBrowsers
{
    [browsers removeAllObjects];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableSet *seen = [NSMutableSet set];

    /* 1. GNUstep native apps (PuntaWeb and any app declaring http/https URL schemes) */
    NSArray *appDirs = [NSArray arrayWithObjects:
        @"/usr/local/lib/GNUstep/Applications",
        @"/usr/lib/GNUstep/Applications",
        @"/usr/lib/x86_64-linux-gnu/GNUstep/Applications",
        @"/usr/GNUstep/Local/Applications",
        @"/usr/GNUstep/System/Applications",
        [NSHomeDirectory() stringByAppendingPathComponent: @"GNUstep/Applications"],
        nil];

    NSUInteger d;
    for (d = 0; d < [appDirs count]; d++) {
        NSString *dir = [appDirs objectAtIndex: d];
        NSArray *items = [fm contentsOfDirectoryAtPath: dir error: NULL];
        if (!items) continue;
        NSUInteger i;
        for (i = 0; i < [items count]; i++) {
            NSString *item = [items objectAtIndex: i];
            if (![[item pathExtension] isEqualToString: @"app"]) continue;
            NSString *appName = [item stringByDeletingPathExtension];
            if ([seen containsObject: appName]) continue;

            NSString *appPath = [dir stringByAppendingPathComponent: item];
            NSBundle *b = [NSBundle bundleWithPath: appPath];
            NSDictionary *info = [b infoDictionary];
            BOOL isBrowser = ([appName isEqualToString: @"Web"] || [appName isEqualToString: @"PuntaWeb"]);

            if (!isBrowser && info) {
                NSArray *urlTypes = [info objectForKey: @"CFBundleURLTypes"];
                if ([urlTypes isKindOfClass: [NSArray class]]) {
                    NSUInteger u;
                    for (u = 0; u < [urlTypes count]; u++) {
                        NSDictionary *ut = [urlTypes objectAtIndex: u];
                        NSArray *schemes = [ut objectForKey: @"CFBundleURLSchemes"];
                        if ([schemes isKindOfClass: [NSArray class]] &&
                            ([schemes containsObject: @"http"] || [schemes containsObject: @"https"])) {
                            isBrowser = YES;
                            break;
                        }
                    }
                }
            }
            if (!isBrowser) continue;
            [seen addObject: appName];

            NSString *disp = [info objectForKey: @"ApplicationName"];
            if (!disp || [disp length] == 0) disp = appName;

            NSString *iconFile = [info objectForKey: @"NSIcon"];
            if (!iconFile || [iconFile length] == 0) iconFile = [appName stringByAppendingString: @".tiff"];
            NSString *iconPath = [[b resourcePath] stringByAppendingPathComponent: iconFile];
            if (![fm fileExistsAtPath: iconPath]) {
                iconPath = [[self bundle] pathForImageResource: @"icon.tiff"];
            }

            [browsers addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
                disp, @"name",
                appName, @"id",
                @"gnustep", @"kind",
                iconPath ? iconPath : @"", @"iconPath",
                nil]];
        }
    }

    /* 2. Freedesktop .desktop WebBrowsers (for any installed Linux/future browsers) */
    NSArray *deskDirs = [NSArray arrayWithObjects:
        @"/usr/share/applications",
        @"/usr/local/share/applications",
        [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/applications"],
        nil];

    for (d = 0; d < [deskDirs count]; d++) {
        NSString *dir = [deskDirs objectAtIndex: d];
        NSArray *items = [fm contentsOfDirectoryAtPath: dir error: NULL];
        if (!items) continue;
        NSUInteger i;
        for (i = 0; i < [items count]; i++) {
            NSString *fn = [items objectAtIndex: i];
            if (![[fn pathExtension] isEqualToString: @"desktop"]) continue;
            if ([[fn lowercaseString] isEqualToString: @"puntaweb.desktop"]) continue;
            if ([seen containsObject: fn]) continue;

            NSString *full = [dir stringByAppendingPathComponent: fn];
            NSString *txt = [NSString stringWithContentsOfFile: full encoding: NSUTF8StringEncoding error: NULL];
            if (!txt) continue;

            BOOL isWeb = NO;
            BOOL noDisplay = NO;
            NSString *name = nil;
            NSString *icon = nil;
            NSArray *lines = [txt componentsSeparatedByString: @"\n"];
            NSUInteger l;
            for (l = 0; l < [lines count]; l++) {
                NSString *line = [lines objectAtIndex: l];
                if ([line hasPrefix: @"NoDisplay=true"] || [line hasPrefix: @"Hidden=true"]) {
                    noDisplay = YES;
                } else if ([line hasPrefix: @"Name="] && !name) {
                    name = [line substringFromIndex: 5];
                } else if ([line hasPrefix: @"Icon="] && !icon) {
                    icon = [line substringFromIndex: 5];
                } else if ([line hasPrefix: @"Categories="] &&
                           [line rangeOfString: @"WebBrowser"].location != NSNotFound) {
                    isWeb = YES;
                } else if ([line hasPrefix: @"MimeType="] &&
                           [line rangeOfString: @"x-scheme-handler/http"].location != NSNotFound) {
                    isWeb = YES;
                }
            }
            if (!isWeb || noDisplay || !name || [name length] == 0) continue;
            [seen addObject: fn];

            NSString *iconPath = resolveDesktopIcon(icon);
            if (!iconPath) iconPath = [[self bundle] pathForImageResource: @"icon.tiff"];

            [browsers addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
                name, @"name",
                fn, @"id",
                @"desktop", @"kind",
                iconPath ? iconPath : @"", @"iconPath",
                nil]];
        }
    }
}

- (void) _syncSelectedIcon
{
    NSInteger idx = [browserPopup indexOfSelectedItem];
    if (idx < 0 || idx >= (NSInteger)[browsers count]) return;
    NSDictionary *d = [browsers objectAtIndex: (NSUInteger)idx];
    NSString *ip = [d objectForKey: @"iconPath"];
    NSImage *im = nil;
    if (ip && [ip length] > 0 && [[NSFileManager defaultManager] fileExistsAtPath: ip]) {
        im = [[[NSImage alloc] initWithContentsOfFile: ip] autorelease];
    }
    if (!im) {
        im = [[[NSImage alloc] initWithContentsOfFile: [[self bundle] pathForImageResource: @"icon.tiff"]] autorelease];
    }
    if (im) {
        [im setCacheMode: NSImageCacheNever];
        [im setSize: NSMakeSize(44, 44)];
        [iconView setImage: im];
    }
    [infoLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Active: %@ (%@)", @"Active: %@ (%@)"),
        [d objectForKey: @"name"], [d objectForKey: @"id"]]];
}

- (NSView *) loadMainView
{
    if (_mainView) return _mainView;
    browsers = [[NSMutableArray alloc] init];
    [self _discoverBrowsers];

    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 520, 220)] autorelease];

    NSBox *box = [[[NSBox alloc] initWithFrame: NSMakeRect(20, 82, 396, 108)] autorelease];
    [box setTitle: PUNTAL(@"Default Web Browser", @"Default Web Browser")];
    [box setTitleFont: [NSFont boldSystemFontOfSize: 12.0]];
    [v addSubview: box];

    browserPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(18, 42, 356, 28) pullsDown: NO] autorelease];
    [browserPopup setTarget: self];
    [browserPopup setAction: @selector(onSelectBrowser:)];
    [box addSubview: browserPopup];

    infoLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(18, 14, 356, 18)] autorelease];
    [infoLabel setFont: [NSFont systemFontOfSize: 10.5]];
    [infoLabel setTextColor: [NSColor darkGrayColor]];
    [infoLabel setBezeled: NO]; [infoLabel setDrawsBackground: NO]; [infoLabel setEditable: NO];
    [box addSubview: infoLabel];

    NSBox *iconBox = [[[NSBox alloc] initWithFrame: NSMakeRect(428, 98, 72, 72)] autorelease];
    [iconBox setTitlePosition: NSNoTitle];
    [v addSubview: iconBox];

    iconView = [[[NSImageView alloc] initWithFrame: NSMakeRect(10, 10, 50, 50)] autorelease];
    [iconView setImageScaling: NSScaleProportionally];
    [iconBox addSubview: iconView];

    NSUInteger i;
    for (i = 0; i < [browsers count]; i++) {
        [browserPopup addItemWithTitle: [[browsers objectAtIndex: i] objectForKey: @"name"]];
    }

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud synchronize];
    NSString *cur = [ud stringForKey: @"PuntaDefaultBrowser"];
    if (!cur || [cur length] == 0) cur = @"Web";

    NSInteger selIdx = 0;
    for (i = 0; i < [browsers count]; i++) {
        NSDictionary *d = [browsers objectAtIndex: i];
        if ([[d objectForKey: @"id"] isEqualToString: cur] ||
            [[d objectForKey: @"name"] isEqualToString: cur]) {
            selIdx = (NSInteger)i;
            break;
        }
    }
    if ([browserPopup numberOfItems] > 0) {
        [browserPopup selectItemAtIndex: selIdx];
        [self _syncSelectedIcon];
    }

    NSTextField *hint = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 34, 480, 32)] autorelease];
    [hint setStringValue: PUNTAL(@"Newly installed GNUstep or desktop web browsers appear here automatically.", @"Newly installed GNUstep or desktop web browsers appear here automatically.")];
    [hint setFont: [NSFont systemFontOfSize: 11.0]];
    [hint setTextColor: [NSColor darkGrayColor]];
    [hint setBezeled: NO]; [hint setDrawsBackground: NO]; [hint setEditable: NO];
    [v addSubview: hint];

    _mainView = [v retain];
    return v;
}

- (void) onSelectBrowser: (id)sender
{
    NSInteger idx = [browserPopup indexOfSelectedItem];
    if (idx < 0 || idx >= (NSInteger)[browsers count]) return;
    NSDictionary *d = [browsers objectAtIndex: (NSUInteger)idx];
    NSString *bid = [d objectForKey: @"id"];
    NSString *kind = [d objectForKey: @"kind"];

    capNet([NSString stringWithFormat: @"defaults write NSGlobalDomain PuntaDefaultBrowser '%@'", bid]);
    capNet([NSString stringWithFormat: @"defaults write NSGlobalDomain GSWebBrowser '%@'", bid]);

    if ([kind isEqualToString: @"desktop"]) {
        capNet([NSString stringWithFormat: @"xdg-settings set default-web-browser '%@' >/dev/null 2>&1", bid]);
        capNet([NSString stringWithFormat: @"xdg-mime default '%@' x-scheme-handler/http x-scheme-handler/https >/dev/null 2>&1", bid]);
    } else if ([bid isEqualToString: @"Web"] || [bid isEqualToString: @"PuntaWeb"]) {
        NSString *appDir = [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/applications"];
        [[NSFileManager defaultManager] createDirectoryAtPath: appDir withIntermediateDirectories: YES attributes: nil error: NULL];
        NSString *deskPath = [appDir stringByAppendingPathComponent: @"punta-web.desktop"];
        NSString *desk = @"[Desktop Entry]\nType=Application\nName=Web\nExec=openapp Web %u\nCategories=Network;WebBrowser;\nMimeType=x-scheme-handler/http;x-scheme-handler/https;\n";
        [desk writeToFile: deskPath atomically: YES encoding: NSUTF8StringEncoding error: NULL];
        capNet(@"xdg-mime default punta-web.desktop x-scheme-handler/http x-scheme-handler/https >/dev/null 2>&1");
    }

    [self _syncSelectedIcon];
}
@end
