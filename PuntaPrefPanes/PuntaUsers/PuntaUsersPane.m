#import "../../PuntaKit/PuntaLocalize.h"
#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "../PuntaPrefIcon.h"
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <pwd.h>
#include <grp.h>

static NSString *capUsers(NSString *cmd)
{
    FILE *fp = popen([cmd UTF8String], "r");
    if (!fp) return @"";
    NSMutableData *d = [NSMutableData data];
    char buf[512];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), fp)) > 0) [d appendBytes: buf length: n];
    pclose(fp);
    return [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
}

static BOOL isValidUnixUsername(NSString *u)
{
    if ([u length] == 0 || [u length] > 32) return NO;
    NSUInteger i;
    for (i = 0; i < [u length]; i++) {
        unichar c = [u characterAtIndex: i];
        BOOL ok = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' || c == '-';
        if (i == 0 && (c >= '0' && c <= '9')) ok = NO;
        if (!ok) return NO;
    }
    return YES;
}

static int runPrivilegedCmd(NSString *cmd)
{
    if (geteuid() == 0) {
        return system([cmd UTF8String]);
    }
    NSString *esc = [cmd stringByReplacingOccurrencesOfString: @"'" withString: @"'\"'\"'"];
    const char *ask = (access("/usr/local/bin/punta-askpass", X_OK) == 0) ? "/usr/local/bin/punta-askpass"
                    : (access("/usr/bin/punta-askpass", X_OK) == 0) ? "/usr/bin/punta-askpass" : NULL;
    if (ask) {
        NSString *full = [NSString stringWithFormat: @"sudo -n /bin/sh -c '%@' >/dev/null 2>&1 || SUDO_ASKPASS='%s' sudo -A /bin/sh -c '%@'", esc, ask, esc];
        return system([full UTF8String]);
    }
    NSString *full = [NSString stringWithFormat: @"sudo -n /bin/sh -c '%@' >/dev/null 2>&1", esc];
    return system([full UTF8String]);
}

static BOOL passwordHasInvalidChars(NSString *pw)
{
    if (!pw) return NO;
    return ([pw rangeOfCharacterFromSet: [NSCharacterSet newlineCharacterSet]].location != NSNotFound);
}

/* Pass username:password strictly over stdin to chpasswd (never in shell command or process argv) */
static int runPrivilegedChpasswd(NSString *user, NSString *pw)
{
    if (!user || !isValidUnixUsername(user) || !pw || [pw length] == 0) return -1;
    if (passwordHasInvalidChars(pw)) return -1;

    NSString *cmd = nil;
    if (geteuid() == 0) {
        cmd = @"/usr/sbin/chpasswd";
    } else if (system("sudo -n true >/dev/null 2>&1") == 0) {
        cmd = @"sudo -n /usr/sbin/chpasswd";
    } else {
        const char *ask = (access("/usr/local/bin/punta-askpass", X_OK) == 0) ? "/usr/local/bin/punta-askpass"
                        : (access("/usr/bin/punta-askpass", X_OK) == 0) ? "/usr/bin/punta-askpass" : NULL;
        if (ask) {
            cmd = [NSString stringWithFormat: @"SUDO_ASKPASS='%s' sudo -A /usr/sbin/chpasswd", ask];
        } else {
            cmd = @"sudo -n /usr/sbin/chpasswd";
        }
    }
    FILE *fp = popen([cmd UTF8String], "w");
    if (!fp) return -1;
    fprintf(fp, "%s:%s\n", [user UTF8String], [pw UTF8String]);
    fflush(fp);
    return pclose(fp);
}

@interface PuntaUsersPane : NSPreferencePane
{
    NSPopUpButton      *userPopup;
    NSTextField        *detailLabel;
    NSImageView        *avatarView;
    NSSecureTextField  *chgPassField;
    NSButton           *adminCheck;
    NSButton           *delBtn;
    NSTextField        *newUserField;
    NSSecureTextField  *newPassField;
    NSButton           *newAdminCheck;
    NSPopUpButton      *autoLoginPopup;
    NSTextField        *statusLabel;
}
- (void) reloadUsers;
@end

@implementation PuntaUsersPane

- (NSString *) mainNibName { return nil; }
- (NSImage *) icon { return makePuntaPaneIcon(0.32, 0.45, 0.78); }

- (NSView *) loadMainView
{
    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 520, 368)] autorelease];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 334, 480, 22)] autorelease];
    [hdr setStringValue: PUNTAL(@"Users & Groups", @"Users & Groups")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v addSubview: hdr];

    NSTextField *ulbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 298, 86, 20)] autorelease];
    [ulbl setStringValue: PUNTAL(@"Account:", @"Account:")];
    [ulbl setBezeled: NO]; [ulbl setDrawsBackground: NO]; [ulbl setEditable: NO];
    [v addSubview: ulbl];

    userPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(108, 296, 206, 24) pullsDown: NO] autorelease];
    [userPopup setTarget: self]; [userPopup setAction: @selector(onUserChanged:)];
    [v addSubview: userPopup];

    NSButton *refBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(324, 295, 84, 26)] autorelease];
    [refBtn setTitle: PUNTAL(@"Refresh", @"Refresh")];
    [refBtn setTarget: self]; [refBtn setAction: @selector(onRefresh:)];
    [v addSubview: refBtn];

    delBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(416, 295, 84, 26)] autorelease];
    [delBtn setTitle: PUNTAL(@"Delete", @"Delete")];
    [delBtn setTarget: self]; [delBtn setAction: @selector(onDeleteUser:)];
    [v addSubview: delBtn];

    detailLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 244, 386, 42)] autorelease];
    [detailLabel setFont: [NSFont systemFontOfSize: 11.0]];
    [detailLabel setBezeled: YES]; [detailLabel setEditable: NO];
    [v addSubview: detailLabel];

    avatarView = [[[NSImageView alloc] initWithFrame: NSMakeRect(424, 224, 68, 62)] autorelease];
    [avatarView setImageFrameStyle: NSImageFrameGrayBezel];
    [avatarView setImageScaling: NSImageScaleProportionallyUpOrDown];
    [v addSubview: avatarView];

    NSButton *picBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(418, 194, 80, 24)] autorelease];
    [picBtn setTitle: PUNTAL(@"Picture...", @"Picture...")];
    [picBtn setTarget: self]; [picBtn setAction: @selector(onChangePicture:)];
    [v addSubview: picBtn];

    NSTextField *plbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 210, 96, 20)] autorelease];
    [plbl setStringValue: PUNTAL(@"New Password:", @"New Password:")];
    [plbl setBezeled: NO]; [plbl setDrawsBackground: NO]; [plbl setEditable: NO];
    [v addSubview: plbl];

    chgPassField = [[[NSSecureTextField alloc] initWithFrame: NSMakeRect(118, 208, 160, 22)] autorelease];
    [v addSubview: chgPassField];

    NSButton *chgBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(286, 206, 120, 26)] autorelease];
    [chgBtn setTitle: PUNTAL(@"Set Password", @"Set Password")];
    [chgBtn setTarget: self]; [chgBtn setAction: @selector(onSetPassword:)];
    [v addSubview: chgBtn];

    adminCheck = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 176, 260, 22)] autorelease];
    [adminCheck setButtonType: NSSwitchButton];
    [adminCheck setTitle: PUNTAL(@"Allow user to administer (sudo)", @"Allow user to administer (sudo)")];
    [adminCheck setTarget: self]; [adminCheck setAction: @selector(onToggleAdmin:)];
    [v addSubview: adminCheck];

    NSBox *addBox = [[[NSBox alloc] initWithFrame: NSMakeRect(20, 66, 480, 98)] autorelease];
    [addBox setTitle: PUNTAL(@"Create New User", @"Create New User")];
    NSView *bv = [addBox contentView];

    NSTextField *nl1 = [[[NSTextField alloc] initWithFrame: NSMakeRect(10, 46, 72, 18)] autorelease];
    [nl1 setStringValue: PUNTAL(@"Username:", @"Username:")];
    [nl1 setBezeled: NO]; [nl1 setDrawsBackground: NO]; [nl1 setEditable: NO];
    [bv addSubview: nl1];

    newUserField = [[[NSTextField alloc] initWithFrame: NSMakeRect(84, 44, 136, 22)] autorelease];
    [bv addSubview: newUserField];

    NSTextField *nl2 = [[[NSTextField alloc] initWithFrame: NSMakeRect(228, 46, 68, 18)] autorelease];
    [nl2 setStringValue: PUNTAL(@"Password:", @"Password:")];
    [nl2 setBezeled: NO]; [nl2 setDrawsBackground: NO]; [nl2 setEditable: NO];
    [bv addSubview: nl2];

    newPassField = [[[NSSecureTextField alloc] initWithFrame: NSMakeRect(298, 44, 156, 22)] autorelease];
    [bv addSubview: newPassField];

    newAdminCheck = [[[NSButton alloc] initWithFrame: NSMakeRect(10, 12, 220, 22)] autorelease];
    [newAdminCheck setButtonType: NSSwitchButton];
    [newAdminCheck setTitle: PUNTAL(@"Administrator (sudo)", @"Administrator (sudo)")];
    [bv addSubview: newAdminCheck];

    NSButton *addBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(348, 10, 106, 26)] autorelease];
    [addBtn setTitle: PUNTAL(@"Add User", @"Add User")];
    [addBtn setTarget: self]; [addBtn setAction: @selector(onAddUser:)];
    [bv addSubview: addBtn];

    [v addSubview: addBox];

    NSTextField *albl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 34, 150, 20)] autorelease];
    [albl setStringValue: PUNTAL(@"Automatically log in as:", @"Automatically log in as:")];
    [albl setBezeled: NO]; [albl setDrawsBackground: NO]; [albl setEditable: NO];
    [v addSubview: albl];

    autoLoginPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(174, 32, 170, 24) pullsDown: NO] autorelease];
    [autoLoginPopup setTarget: self]; [autoLoginPopup setAction: @selector(onAutoLoginChanged:)];
    [v addSubview: autoLoginPopup];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, 8, 480, 20)] autorelease];
    [statusLabel setFont: [NSFont systemFontOfSize: 10.5]];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    puntaConfigureStatusLabel(statusLabel);
    puntaSetStatusText(statusLabel,
        [NSString stringWithFormat: PUNTAL(@"SignedInAsFmt", @"Signed in as: %@ (uid=%d)"), puntaShortDisplayName(NSUserName(), 14), (int)geteuid()],
        [NSString stringWithFormat: PUNTAL(@"SignedInAsFmt", @"Signed in as: %@ (uid=%d)"), NSUserName(), (int)geteuid()]);
    [v addSubview: statusLabel];

    [self reloadUsers];
    _mainView = [v retain];
    return v;
}

- (void) updateDetails
{
    NSString *sel = [userPopup titleOfSelectedItem];
    if (!sel || [sel length] == 0) return;

    struct passwd *pw = getpwnam([sel UTF8String]);
    NSString *groups = [capUsers([NSString stringWithFormat: @"id -nG '%@' 2>/dev/null", sel])
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    BOOL isAdmin = ([sel isEqualToString: @"root"] ||
                    [[groups componentsSeparatedByString: @" "] containsObject: @"sudo"]);

    if (pw) {
        [detailLabel setStringValue: [NSString stringWithFormat:
            @"UID: %d   Home: %s   Shell: %s\nGroups: %@",
            (int)pw->pw_uid, pw->pw_dir, pw->pw_shell,
            ([groups length] > 0 ? groups : @"-")]];
    } else {
        [detailLabel setStringValue: PUNTAL(@"User information unavailable.", @"User information unavailable.")];
    }

    [adminCheck setState: (isAdmin ? NSOnState : NSOffState)];
    [adminCheck setEnabled: ![sel isEqualToString: @"root"]];
    [delBtn setEnabled: (![sel isEqualToString: @"root"] && ![sel isEqualToString: NSUserName()])];

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *homeStr = (pw && pw->pw_dir) ? [NSString stringWithUTF8String: pw->pw_dir] : @"";
    NSArray *cands = [NSArray arrayWithObjects:
        [homeStr stringByAppendingPathComponent: @".punta_avatar.png"],
        [NSString stringWithFormat: @"/Library/UserPictures/%@.png", sel],
        [NSString stringWithFormat: @"/Library/UserPictures/%@.jpg", sel],
        [homeStr stringByAppendingPathComponent: @".face"], nil];
    NSImage *av = nil;
    NSUInteger ci;
    for (ci = 0; ci < [cands count]; ci++) {
        NSString *ap = [cands objectAtIndex: ci];
        if ([fm fileExistsAtPath: ap]) {
            av = [[[NSImage alloc] initWithContentsOfFile: ap] autorelease];
            if (av) break;
        }
    }
    [avatarView setImage: av];
}

- (void) reloadUsers
{
    NSString *prev = [userPopup titleOfSelectedItem];
    [userPopup removeAllItems];

    setpwent();
    struct passwd *pw;
    [autoLoginPopup removeAllItems];
    [autoLoginPopup addItemWithTitle: PUNTAL(@"Off (Login Screen)", @"Off (Login Screen)")];
    while ((pw = getpwent()) != NULL) {
        if (pw->pw_uid == 0 || (pw->pw_uid >= 1000 && pw->pw_uid < 65534)) {
            NSString *un = [NSString stringWithUTF8String: pw->pw_name];
            [userPopup addItemWithTitle: un];
            [autoLoginPopup addItemWithTitle: un];
        }
    }
    endpwent();

    NSString *curAuto = [[NSString stringWithContentsOfFile: @"/etc/punta-autologin" encoding: NSUTF8StringEncoding error: nil]
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (curAuto && [curAuto length] > 0 && [autoLoginPopup itemWithTitle: curAuto]) {
        [autoLoginPopup selectItemWithTitle: curAuto];
    } else {
        [autoLoginPopup selectItemAtIndex: 0];
    }

    if (prev && [userPopup itemWithTitle: prev]) {
        [userPopup selectItemWithTitle: prev];
    }
    [self updateDetails];
}

- (void) onAutoLoginChanged: (id)sender
{
    NSString *sel = [autoLoginPopup titleOfSelectedItem];
    if ([autoLoginPopup indexOfSelectedItem] <= 0 || !sel) {
        int rc = runPrivilegedCmd(@"rm -f /etc/punta-autologin");
        puntaSetStatusText(statusLabel, (rc == 0)
            ? PUNTAL(@"AutoLoginDisabledMsg", @"Auto-login disabled (Greeter active).")
            : PUNTAL(@"AuthFailedMsg", @"Authorization failed."), nil);
    } else if (isValidUnixUsername(sel)) {
        NSString *cmd = [NSString stringWithFormat: @"printf '%%s\\n' '%@' > /etc/punta-autologin", sel];
        int rc = runPrivilegedCmd(cmd);
        puntaSetStatusText(statusLabel, (rc == 0)
            ? [NSString stringWithFormat: PUNTAL(@"AutoLoginSetFmt", @"Auto-login set to %@."), puntaShortDisplayName(sel, 14)]
            : PUNTAL(@"AuthFailedMsg", @"Authorization failed."),
            (rc == 0) ? [NSString stringWithFormat: PUNTAL(@"AutoLoginSetFmt", @"Auto-login set to %@."), sel] : nil);
    }
}

- (void) onRefresh: (id)sender { [self reloadUsers]; }
- (void) onUserChanged: (id)sender { [self updateDetails]; }

static NSImage *makePresetAvatar(int idx)
{
    static const CGFloat bg[8][3] = {
        {0.25, 0.46, 0.72}, {0.22, 0.58, 0.48}, {0.68, 0.36, 0.32}, {0.46, 0.36, 0.68},
        {0.78, 0.56, 0.22}, {0.28, 0.34, 0.42}, {0.20, 0.54, 0.74}, {0.42, 0.58, 0.28}
    };
    int k = idx & 7;
    NSImage *im = [[[NSImage alloc] initWithSize: NSMakeSize(64, 64)] autorelease];
    [im lockFocus];
    [[NSColor colorWithCalibratedRed: bg[k][0] green: bg[k][1] blue: bg[k][2] alpha: 1.0] set];
    NSRectFill(NSMakeRect(0, 0, 64, 64));
    [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.90] set];
    if (k == 0 || k == 4) {
        /* Classic person silhouette */
        [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(20, 34, 24, 24)] fill];
        [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(10, -8, 44, 38)] fill];
    } else if (k == 1 || k == 5) {
        /* Classic Mac Happy face */
        [NSBezierPath strokeRect: NSMakeRect(14, 12, 36, 42)];
        NSRectFill(NSMakeRect(23, 38, 4, 6));
        NSRectFill(NSMakeRect(37, 38, 4, 6));
        NSRectFill(NSMakeRect(30, 28, 4, 10));
        NSRectFill(NSMakeRect(24, 21, 16, 3));
    } else if (k == 2 || k == 6) {
        /* Mountain / landscape */
        NSBezierPath *m = [NSBezierPath bezierPath];
        [m moveToPoint: NSMakePoint(4, 10)];
        [m lineToPoint: NSMakePoint(24, 42)];
        [m lineToPoint: NSMakePoint(38, 24)];
        [m lineToPoint: NSMakePoint(48, 36)];
        [m lineToPoint: NSMakePoint(60, 10)];
        [m closePath];
        [m fill];
        [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(42, 44, 10, 10)] fill];
    } else {
        /* Star / diamond emblem */
        NSBezierPath *d = [NSBezierPath bezierPath];
        [d moveToPoint: NSMakePoint(32, 54)];
        [d lineToPoint: NSMakePoint(52, 32)];
        [d lineToPoint: NSMakePoint(32, 10)];
        [d lineToPoint: NSMakePoint(12, 32)];
        [d closePath];
        [d fill];
    }
    [im unlockFocus];
    return im;
}

- (void) _onPickAvatarPreset: (id)sender
{
    [NSApp stopModalWithCode: 100 + (int)[sender tag]];
}
- (void) _onPickAvatarFile: (id)sender { [NSApp stopModalWithCode: 2]; }
- (void) _onPickAvatarCancel: (id)sender { [NSApp stopModalWithCode: 0]; }

static BOOL isReadableImageFile(NSString *path)
{
    if (!path || [path length] == 0) return NO;
    NSImage *img = [[[NSImage alloc] initWithContentsOfFile: path] autorelease];
    return (img != nil && [img size].width > 0 && [img size].height > 0);
}

/* Read src bytes (dereferencing symlinks into an independent regular file), write to a sibling
 * temp file, verify it loads as an image, then atomically replace dest.
 * Never removes or modifies dest on failure. */
static BOOL installLocalAvatarFile(NSString *src, NSString *dest)
{
    if (!src || !dest || [src length] == 0 || [dest length] == 0) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSData *data = [NSData dataWithContentsOfFile: src];
    if (!data || [data length] == 0) return NO;
    NSString *dir = [dest stringByDeletingLastPathComponent];
    NSString *tmpPath = [dir stringByAppendingPathComponent:
        [NSString stringWithFormat: @".punta_avatar.tmp.%d.png", (int)getpid()]];
    [fm removeItemAtPath: tmpPath error: NULL];
    if (![data writeToFile: tmpPath atomically: NO]) {
        [fm removeItemAtPath: tmpPath error: NULL];
        return NO;
    }
    if (!isReadableImageFile(tmpPath)) {
        [fm removeItemAtPath: tmpPath error: NULL];
        return NO;
    }
    if (rename([tmpPath fileSystemRepresentation], [dest fileSystemRepresentation]) != 0) {
        [fm removeItemAtPath: tmpPath error: NULL];
        return NO;
    }
    return YES;
}

- (void) _installPicturePath: (NSString *)src forUser: (NSString *)sel
{
    if (!src || !sel || !isValidUnixUsername(sel)) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([sel isEqualToString: NSUserName()]) {
        NSString *userAv = [NSHomeDirectory() stringByAppendingPathComponent: @".punta_avatar.png"];
        if (installLocalAvatarFile(src, userAv)) {
            [self updateDetails];
            puntaSetStatusText(statusLabel,
                [NSString stringWithFormat: PUNTAL(@"PictureUpdatedFmt", @"Picture updated for %@."), puntaShortDisplayName(sel, 14)],
                [NSString stringWithFormat: PUNTAL(@"PictureUpdatedFmt", @"Picture updated for %@."), sel]);
            return;
        }
        if (![fm isReadableFileAtPath: src] || !isReadableImageFile(src)) {
            [self updateDetails];
            puntaSetStatusText(statusLabel, PUNTAL(@"PictureInvalidOrUnreadableMsg", @"Failed to update picture (selected image could not be read)."), nil);
            return;
        }
    } else if (![fm isReadableFileAtPath: src] || !isReadableImageFile(src)) {
        [self updateDetails];
        puntaSetStatusText(statusLabel, PUNTAL(@"PictureInvalidOrUnreadableMsg", @"Failed to update picture (selected image could not be read)."), nil);
        return;
    }
    NSString *escSrc = [src stringByReplacingOccurrencesOfString: @"'" withString: @"'\"'\"'"];
    NSString *dst = [NSString stringWithFormat: @"/Library/UserPictures/%@.png", sel];
    NSString *tmpDst = [NSString stringWithFormat: @"/Library/UserPictures/.%@.tmp.%d.png", sel, (int)getpid()];
    NSString *cmd = [NSString stringWithFormat:
        @"mkdir -p /Library/UserPictures && chmod 755 /Library/UserPictures && "
        @"rm -f '%@' && { cp -Lf '%@' '%@' && chmod 644 '%@' && mv -f '%@' '%@' || { rm -f '%@'; exit 1; }; }",
        tmpDst, escSrc, tmpDst, tmpDst, tmpDst, dst, tmpDst];
    int rc = runPrivilegedCmd(cmd);
    [self updateDetails];
    if (rc == 0) {
        BOOL hasLocalOverride = NO;
        struct passwd *pw = getpwnam([sel UTF8String]);
        if (pw && pw->pw_dir) {
            NSString *localAv = [[NSString stringWithUTF8String: pw->pw_dir]
                stringByAppendingPathComponent: @".punta_avatar.png"];
            if ([fm fileExistsAtPath: localAv] && isReadableImageFile(localAv)) {
                hasLocalOverride = YES;
            }
        }
        puntaSetStatusText(statusLabel,
            hasLocalOverride
                ? [NSString stringWithFormat: PUNTAL(@"PictureUpdatedSystemLocalOverrideFmt", @"%@: System picture saved; local picture is shown."), puntaShortDisplayName(sel, 14)]
                : [NSString stringWithFormat: PUNTAL(@"PictureUpdatedSystemFmt", @"Picture updated for %@ (/Library/UserPictures)."), puntaShortDisplayName(sel, 14)],
            hasLocalOverride
                ? [NSString stringWithFormat: PUNTAL(@"PictureUpdatedSystemLocalOverrideFmt", @"%@: System picture saved; local picture is shown."), sel]
                : [NSString stringWithFormat: PUNTAL(@"PictureUpdatedSystemFmt", @"Picture updated for %@ (/Library/UserPictures)."), sel]);
    } else {
        puntaSetStatusText(statusLabel, PUNTAL(@"PictureUpdateFailedMsg", @"Failed to update picture (authorization required)."), nil);
    }
}

- (NSArray *) _presetPicturePaths
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *dirs = [NSArray arrayWithObjects:
        @"/Library/UserPictures/presets",
        nil];
    NSMutableArray *res = [NSMutableArray array];
    NSMutableSet *seenNames = [NSMutableSet set];
    NSUInteger di;
    for (di = 0; di < [dirs count]; di++) {
        NSString *dir = [dirs objectAtIndex: di];
        NSArray *files = [fm directoryContentsAtPath: dir];
        NSArray *sorted = files ? [files sortedArrayUsingSelector: @selector(localizedCaseInsensitiveCompare:)] : nil;
        NSUInteger fi;
        for (fi = 0; fi < [sorted count]; fi++) {
            NSString *fn = [sorted objectAtIndex: fi];
            NSString *ext = [[fn pathExtension] lowercaseString];
            if (!([ext isEqualToString: @"png"] || [ext isEqualToString: @"jpg"] || [ext isEqualToString: @"jpeg"])) continue;
            if ([seenNames containsObject: fn]) continue;
            [seenNames addObject: fn];
            [res addObject: [dir stringByAppendingPathComponent: fn]];
        }
    }
    return res;
}

- (void) onChangePicture: (id)sender
{
    NSString *sel = [userPopup titleOfSelectedItem];
    if (!sel || !isValidUnixUsername(sel)) return;

    NSArray *presets = [self _presetPicturePaths];
    int count = ([presets count] > 0) ? (int)[presets count] : 8;
    int cols = (count <= 6) ? 3 : 4;
    int rows = (count + cols - 1) / cols;
    if (rows < 1) rows = 1;
    CGFloat w = (cols == 3) ? 316.0 : 340.0;
    CGFloat h = 92.0 + rows * 76.0;

    NSPanel *p = [[[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, w, h)
                                             styleMask: NSTitledWindowMask
                                               backing: NSBackingStoreBuffered
                                                 defer: NO] autorelease];
    [p setReleasedWhenClosed: NO];
    [p setTitle: [NSString stringWithFormat: PUNTAL(@"PictureForUserFmt", @"Picture for %@"), sel]];
    NSView *pv = [p contentView];

    NSTextField *lbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, h - 32, w - 32, 18)] autorelease];
    [lbl setStringValue: PUNTAL(@"Choose a preset picture or select an image file:", @"Choose a preset picture or select an image file:")];
    [lbl setBezeled: NO]; [lbl setDrawsBackground: NO]; [lbl setEditable: NO];
    [lbl setFont: [NSFont systemFontOfSize: 11.5]];
    [pv addSubview: lbl];

    int i;
    for (i = 0; i < count; i++) {
        int r = i / cols;
        int c = i % cols;
        CGFloat x = 22.0 + c * ((w - 44.0 - 68.0) / (cols > 1 ? (cols - 1) : 1));
        CGFloat y = h - 46.0 - (r + 1) * 74.0;
        NSButton *b = [[[NSButton alloc] initWithFrame: NSMakeRect(x, y, 68, 64)] autorelease];
        NSImage *im = nil;
        if ([presets count] > 0) {
            NSImage *raw = [[[NSImage alloc] initWithContentsOfFile: [presets objectAtIndex: (NSUInteger)i]] autorelease];
            if (raw) {
                im = [[[NSImage alloc] initWithSize: NSMakeSize(56, 56)] autorelease];
                [im lockFocus];
                [raw drawInRect: NSMakeRect(0, 0, 56, 56) fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
                [im unlockFocus];
            }
        } else {
            im = makePresetAvatar(i);
        }
        [b setImage: im];
        [b setImagePosition: NSImageOnly];
        [b setTag: i];
        [b setTarget: self];
        [b setAction: @selector(_onPickAvatarPreset:)];
        [pv addSubview: b];
    }

    NSButton *fileBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 10, 128, 26)] autorelease];
    [fileBtn setTitle: PUNTAL(@"Choose Image...", @"Choose Image...")];
    [fileBtn setTarget: self]; [fileBtn setAction: @selector(_onPickAvatarFile:)];
    [pv addSubview: fileBtn];

    NSButton *canBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 96, 10, 80, 26)] autorelease];
    [canBtn setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [canBtn setKeyEquivalent: @"\033"];
    [canBtn setTarget: self]; [canBtn setAction: @selector(_onPickAvatarCancel:)];
    [pv addSubview: canBtn];

    [p center];
    [p makeKeyAndOrderFront: nil];
    NSInteger res = [NSApp runModalForWindow: p];
    [p orderOut: nil];

    if (res >= 100 && res < 100 + count) {
        int idx = (int)(res - 100);
        if ([presets count] > 0) {
            [self _installPicturePath: [presets objectAtIndex: (NSUInteger)idx] forUser: sel];
        } else {
            NSImage *im = makePresetAvatar(idx);
            NSData *tiff = [im TIFFRepresentation];
            NSBitmapImageRep *rep = tiff ? [NSBitmapImageRep imageRepWithData: tiff] : nil;
            NSData *png = rep ? [rep representationUsingType: NSPNGFileType properties: nil] : nil;
            NSString *tmpPath = [NSTemporaryDirectory() stringByAppendingPathComponent:
                [NSString stringWithFormat: @"punta_preset_avatar_%d.png", (int)getpid()]];
            if (png && [png writeToFile: tmpPath atomically: YES]) {
                [self _installPicturePath: tmpPath forUser: sel];
                [[NSFileManager defaultManager] removeItemAtPath: tmpPath error: NULL];
            }
        }
    } else if (res == 2) {
        NSOpenPanel *op = [NSOpenPanel openPanel];
        [op setAllowsMultipleSelection: NO];
        [op setCanChooseFiles: YES];
        [op setCanChooseDirectories: NO];
        if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
            [self _installPicturePath: [[op filenames] objectAtIndex: 0] forUser: sel];
        }
    }
}

- (void) onSetPassword: (id)sender
{
    NSString *sel = [userPopup titleOfSelectedItem];
    NSString *pw = [chgPassField stringValue] ? [chgPassField stringValue] : @"";
    if (!sel || !isValidUnixUsername(sel) || [pw length] == 0) {
        puntaSetStatusText(statusLabel, PUNTAL(@"Enter a non-empty password first.", @"Enter a non-empty password first."), nil);
        return;
    }
    if (passwordHasInvalidChars(pw)) {
        puntaSetStatusText(statusLabel, PUNTAL(@"PasswordNoNewlineMsg", @"Password cannot contain line breaks."), nil);
        return;
    }
    int rc = runPrivilegedChpasswd(sel, pw);
    [chgPassField setStringValue: @""];
    puntaSetStatusText(statusLabel, (rc == 0)
        ? [NSString stringWithFormat: PUNTAL(@"PasswordUpdatedFmt", @"Password updated for %@."), puntaShortDisplayName(sel, 14)]
        : PUNTAL(@"PasswordUpdateFailedMsg", @"Failed to update password (authorization required)."),
        (rc == 0) ? [NSString stringWithFormat: PUNTAL(@"PasswordUpdatedFmt", @"Password updated for %@."), sel] : nil);
}

- (void) onToggleAdmin: (id)sender
{
    NSString *sel = [userPopup titleOfSelectedItem];
    if (!sel || !isValidUnixUsername(sel) || [sel isEqualToString: @"root"]) return;
    BOOL makeAdmin = ([adminCheck state] == NSOnState);
    NSString *cmd = makeAdmin
        ? [NSString stringWithFormat: @"usermod -aG sudo '%@'", sel]
        : [NSString stringWithFormat: @"gpasswd -d '%@' sudo", sel];
    int rc = runPrivilegedCmd(cmd);
    [self updateDetails];
    puntaSetStatusText(statusLabel, (rc == 0)
        ? [NSString stringWithFormat: PUNTAL(@"SudoUpdatedFmt", @"Updated sudo role for %@."), puntaShortDisplayName(sel, 14)]
        : PUNTAL(@"SudoUpdateFailedMsg", @"Failed to update sudo role."),
        (rc == 0) ? [NSString stringWithFormat: PUNTAL(@"SudoUpdatedFmt", @"Updated sudo role for %@."), sel] : nil);
}

- (void) onDeleteUser: (id)sender
{
    NSString *sel = [userPopup titleOfSelectedItem];
    if (!sel || !isValidUnixUsername(sel) || [sel isEqualToString: @"root"] || [sel isEqualToString: NSUserName()]) return;
    struct passwd *pw = getpwnam([sel UTF8String]);
    NSString *homeDir = (pw && pw->pw_dir) ? [NSString stringWithUTF8String: pw->pw_dir]
                                           : [NSString stringWithFormat: @"/Users/%@", sel];
    /* Default button is Cancel; explicitly show account & home directory and allow keeping home files */
    NSString *delMsg = [NSString stringWithFormat:
        PUNTAL(@"DeleteUserConfirmFmt", @"Account '%@' (home folder: %@) will be deleted. Choose whether to keep or permanently remove the home folder."),
        sel, homeDir];
    NSInteger ans = NSRunAlertPanel(
        PUNTAL(@"DeleteUserConfirmTitle", @"Delete User Account?"),
        @"%@",
        PUNTAL(@"Cancel", @"Cancel"),
        PUNTAL(@"DeleteAccountKeepHome", @"Delete Account (Keep Home)"),
        PUNTAL(@"DeleteAccountAndHome", @"Delete Account & Home"),
        delMsg);
    if (ans != NSAlertAlternateReturn && ans != NSAlertOtherReturn) return;
    BOOL removeHome = (ans == NSAlertOtherReturn);
    NSString *cmd = removeHome
        ? [NSString stringWithFormat: @"userdel -r '%@'", sel]
        : [NSString stringWithFormat: @"userdel '%@'", sel];
    int rc = runPrivilegedCmd(cmd);
    [self reloadUsers];
    puntaSetStatusText(statusLabel, (rc == 0)
        ? [NSString stringWithFormat: PUNTAL(@"DeletedUserFmt", @"Deleted user %@."), puntaShortDisplayName(sel, 14)]
        : PUNTAL(@"DeleteUserFailedMsg", @"Failed to delete user."),
        (rc == 0) ? [NSString stringWithFormat: PUNTAL(@"DeletedUserFmt", @"Deleted user %@."), sel] : nil);
}

- (void) onAddUser: (id)sender
{
    NSString *u = [[newUserField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *p = [newPassField stringValue] ? [newPassField stringValue] : @"";
    if (!isValidUnixUsername(u)) {
        puntaSetStatusText(statusLabel, PUNTAL(@"Invalid username (use lowercase letters, digits, _ or -).", @"Invalid username (use lowercase letters, digits, _ or -)."), nil);
        return;
    }
    if ([p length] > 0 && passwordHasInvalidChars(p)) {
        puntaSetStatusText(statusLabel, PUNTAL(@"PasswordNoNewlineMsg", @"Password cannot contain line breaks."), nil);
        return;
    }
    NSString *groups = ([newAdminCheck state] == NSOnState) ? @"-G sudo,audio,video,render" : @"-G audio,video,render";
    NSString *cmd = [NSString stringWithFormat: @"useradd -m -s /bin/bash %@ '%@'", groups, u];
    int addRc = runPrivilegedCmd(cmd);
    if (addRc != 0) {
        puntaSetStatusText(statusLabel, PUNTAL(@"Failed to create user.", @"Failed to create user."), nil);
        return;
    }
    int pwRc = 0;
    if ([p length] > 0) {
        pwRc = runPrivilegedChpasswd(u, p);
    }
    [newUserField setStringValue: @""];
    [newPassField setStringValue: @""];
    [self reloadUsers];
    [userPopup selectItemWithTitle: u];
    [self updateDetails];
    if (pwRc == 0) {
        puntaSetStatusText(statusLabel,
            [NSString stringWithFormat: PUNTAL(@"CreatedUserFmt", @"Created user %@."), puntaShortDisplayName(u, 14)],
            [NSString stringWithFormat: PUNTAL(@"CreatedUserFmt", @"Created user %@."), u]);
    } else {
        puntaSetStatusText(statusLabel,
            [NSString stringWithFormat: PUNTAL(@"CreatedUserPasswordFailedFmt", @"Created %@, but password failed. Set it above."), puntaShortDisplayName(u, 14)],
            [NSString stringWithFormat: PUNTAL(@"CreatedUserPasswordFailedFmt", @"Created %@, but password failed. Set it above."), u]);
    }
}

@end
