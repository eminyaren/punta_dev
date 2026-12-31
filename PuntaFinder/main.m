#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import "../PuntaMenuServer/PuntaMenuProtocol.h"
#import "../PuntaIcons/PuntaIconLoader.h"
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaToolbar.h"
#include <stdio.h>
#include <math.h>
#include <unistd.h>
#include <pwd.h>
#include <grp.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/statvfs.h>

static BOOL gPuntaDesktopFocused = NO;
static NSMutableArray *gPuntaClipboardPaths = nil;
static BOOL gPuntaClipboardIsCut = NO;

static NSInteger compareAppDicts(id a, id b, void *ctx)
{
    return [[(NSDictionary *)a objectForKey: @"name"]
            localizedCaseInsensitiveCompare: [(NSDictionary *)b objectForKey: @"name"]];
}

static void puntaDrawWrappedLabel(NSString *text, NSRect box, NSDictionary *attrs, CGFloat lineH, BOOL flipped)
{
    if (!text || [text length] == 0) return;
    NSMutableArray *lines = [NSMutableArray arrayWithCapacity: 3];
    NSUInteger len = [text length];
    NSUInteger idx = 0;
    CGFloat maxW = box.size.width;

    while (idx < len && [lines count] < 3) {
        NSString *rem = [text substringFromIndex: idx];
        if ([rem sizeWithAttributes: attrs].width <= maxW) {
            [lines addObject: rem];
            idx = len;
            break;
        }
        if ([lines count] == 2) {
            NSUInteger end = len;
            while (end > idx + 1) {
                NSString *cand = [[text substringWithRange: NSMakeRange(idx, end - idx)]
                                  stringByAppendingString: @"..."];
                if ([cand sizeWithAttributes: attrs].width <= maxW) {
                    [lines addObject: cand];
                    break;
                }
                end--;
            }
            if ([lines count] < 3) {
                [lines addObject: [[text substringWithRange: NSMakeRange(idx, 1)]
                                   stringByAppendingString: @"..."]];
            }
            break;
        } else {
            NSUInteger k = 1;
            NSUInteger bestBreak = 0;
            while (idx + k <= len) {
                NSString *sub = [text substringWithRange: NSMakeRange(idx, k)];
                if ([sub sizeWithAttributes: attrs].width > maxW) {
                    if (k > 1) k--;
                    break;
                }
                unichar ch = [text characterAtIndex: idx + k - 1];
                if (ch == ' ' || ch == '_' || ch == '-' || ch == '.') {
                    bestBreak = k;
                }
                if (idx + k == len) break;
                k++;
            }
            if (bestBreak > 1 && bestBreak < k) k = bestBreak;
            NSString *line = [text substringWithRange: NSMakeRange(idx, k)];
            if ([line hasSuffix: @" "] && [line length] > 1) {
                line = [line substringToIndex: [line length] - 1];
            }
            [lines addObject: line];
            idx += k;
            while (idx < len && [text characterAtIndex: idx] == ' ') idx++;
        }
    }

    NSUInteger li;
    for (li = 0; li < [lines count]; li++) {
        NSString *ln = [lines objectAtIndex: li];
        NSSize sz = [ln sizeWithAttributes: attrs];
        CGFloat lx = box.origin.x + (box.size.width - sz.width) / 2.0;
        if (lx < box.origin.x) lx = box.origin.x;
        CGFloat ly = flipped
            ? (box.origin.y + (CGFloat)li * lineH)
            : (box.origin.y + box.size.height - lineH - (CGFloat)li * lineH);
        [ln drawAtPoint: NSMakePoint(lx, ly) withAttributes: attrs];
    }
}

#define WIN_W        760.0
#define WIN_H        490.0
#define SIDEBAR_W    150.0
#define TOOLBAR_H     36.0
#define STATUS_H      22.0

static BOOL puntaIsBundlePackageName(NSString *name)
{
    if (!name || [name length] == 0) return NO;
    NSString *low = [name lowercaseString];
    return [low hasSuffix: @".app"] || [low hasSuffix: @".prefpane"] ||
           [low hasSuffix: @".theme"] || [low hasSuffix: @".bundle"] ||
           [low hasSuffix: @".rtfd"];
}

static BOOL puntaEntryIsApp(NSDictionary *it)
{
    if (!it) return NO;
    if ([[it objectForKey: @"isApp"] boolValue]) return YES;
    if (![[it objectForKey: @"isDir"] boolValue]) return NO;
    NSString *nm = [it objectForKey: @"name"];
    if (!nm) nm = [[it objectForKey: @"fullPath"] lastPathComponent];
    return (nm && [[nm lowercaseString] hasSuffix: @".app"]);
}

static BOOL puntaEntryIsPackage(NSDictionary *it)
{
    if (!it) return NO;
    if (puntaEntryIsApp(it) || [[it objectForKey: @"isPackage"] boolValue]) return YES;
    if (![[it objectForKey: @"isDir"] boolValue]) return NO;
    NSString *nm = [it objectForKey: @"name"];
    if (!nm) nm = [[it objectForKey: @"fullPath"] lastPathComponent];
    return puntaIsBundlePackageName(nm);
}

static NSString *formatBytes(unsigned long long bytes)
{
    if (bytes < 1024ULL) return [NSString stringWithFormat: @"%llu B", bytes];
    if (bytes < 1024ULL * 1024ULL) return [NSString stringWithFormat: @"%.1f KB", (double)bytes / 1024.0];
    if (bytes < 1024ULL * 1024ULL * 1024ULL) return [NSString stringWithFormat: @"%.1f MB", (double)bytes / (1024.0 * 1024.0)];
    return [NSString stringWithFormat: @"%.2f GB", (double)bytes / (1024.0 * 1024.0 * 1024.0)];
}

/* puntaAccentColor(CGFloat alpha) is provided globally by PuntaThemeTokens.h via PuntaToolbar.h */

/* ============================================================================
 * Yüzen Sürükleme Hayalet Penceresi (Cross-window / Desktop Drag Ghost)
 * ============================================================================ */
static NSImage *puntaLoadImageThumbnail(NSString *path)
{
    return puntaRequestCachedThumbnail(path);
}

static NSImage *puntaLoadBundleIcon(NSString *appPath)
{
    if (!appPath) return nil;
    NSString *bn = [[appPath lastPathComponent] stringByDeletingPathExtension];
    if ([bn isEqualToString: @"Lighthouse"] || [bn isEqualToString: @"PuntaFinder"]) {
        NSImage *im = puntaLoadIconForSize(@"file_manager", 96.0);
        if (im) return im;
    } else if ([bn isEqualToString: @"Settings"] || [bn isEqualToString: @"PuntaSettings"]) {
        NSImage *im = puntaLoadIconForSize(@"settings", 96.0);
        if (im) return im;
    }
    static NSMutableDictionary *cache = nil;
    if (!cache) cache = [[NSMutableDictionary alloc] init];
    id cached = [cache objectForKey: appPath];
    if (cached) return ([cached isKindOfClass: [NSImage class]]) ? cached : nil;

    NSBundle *b = [NSBundle bundleWithPath: appPath];
    NSString *iconName = [[b infoDictionary] objectForKey: @"NSIcon"];
    NSString *resDir = [b resourcePath];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *iconPath = nil;
    if (iconName && [iconName length] > 0 && resDir) {
        NSString *p = [resDir stringByAppendingPathComponent: iconName];
        if ([fm fileExistsAtPath: p]) iconPath = p;
    }
    if (!iconPath && resDir) {
        NSString *base = [[appPath lastPathComponent] stringByDeletingPathExtension];
        NSString *p1 = [resDir stringByAppendingPathComponent: [base stringByAppendingString: @".tiff"]];
        NSString *p2 = [resDir stringByAppendingPathComponent: [base stringByAppendingString: @".png"]];
        if ([fm fileExistsAtPath: p1]) iconPath = p1;
        else if ([fm fileExistsAtPath: p2]) iconPath = p2;
    }
    NSImage *im = iconPath ? [[[NSImage alloc] initWithContentsOfFile: iconPath] autorelease] : nil;
    if (im) {
        [im setCacheMode: NSImageCacheNever];
        [cache setObject: im forKey: appPath];
        return im;
    }
    [cache setObject: [NSNull null] forKey: appPath];
    return nil;
}

static void puntaDrawMiniIconForEntry(NSDictionary *it, NSRect r)
{
    BOOL isDir = [[it objectForKey: @"isDir"] boolValue];
    BOOL isApp = puntaEntryIsApp(it);
    CGFloat ox = r.origin.x, oy = r.origin.y, w = r.size.width, h = r.size.height;

    if (isApp) {
        NSImage *appIcon = puntaLoadBundleIcon([it objectForKey: @"fullPath"]);
        if (!appIcon) appIcon = puntaLoadIconForSize(@"app", w);
        if (appIcon) {
            puntaDrawImageInFlippedRect(appIcon, NSMakeRect(ox + w * 0.06, oy + h * 0.06, w * 0.88, h * 0.88));
        } else {
            [[NSColor colorWithCalibratedRed: 0.30 green: 0.54 blue: 0.85 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ox + w * 0.12, oy + h * 0.14, w * 0.76, h * 0.72));
            [[NSColor colorWithCalibratedRed: 0.14 green: 0.24 blue: 0.42 alpha: 1.0] set];
            NSFrameRect(NSMakeRect(ox + w * 0.12, oy + h * 0.14, w * 0.76, h * 0.72));
            [[NSColor whiteColor] set];
            NSRectFill(NSMakeRect(ox + w * 0.25, oy + h * 0.34, w * 0.50, h * 0.36));
        }
    } else if (isDir) {
        NSImage *dirIm = puntaLoadFileTypeIcon([it objectForKey: @"fullPath"], YES, w);
        if (!dirIm) dirIm = puntaLoadNamedIcon(@"desktop/folder", NO);
        if (dirIm) {
            puntaDrawImageInFlippedRect(dirIm, NSMakeRect(ox + w * 0.06, oy + h * 0.06, w * 0.88, h * 0.88));
        } else {
            [[NSColor colorWithCalibratedRed: 0.45 green: 0.67 blue: 0.90 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ox + w * 0.10, oy + h * 0.16, w * 0.34, h * 0.14));
            NSRectFill(NSMakeRect(ox + w * 0.10, oy + h * 0.26, w * 0.80, h * 0.58));
            [[NSColor colorWithCalibratedRed: 0.18 green: 0.32 blue: 0.52 alpha: 1.0] set];
            NSFrameRect(NSMakeRect(ox + w * 0.10, oy + h * 0.26, w * 0.80, h * 0.58));
        }
    } else {
        NSString *fullP = [it objectForKey: @"fullPath"];
        NSString *ext = [[[it objectForKey: @"name"] pathExtension] lowercaseString];
        NSImage *fileIm = nil;
        if ([ext isEqualToString: @"png"] || [ext isEqualToString: @"jpg"] ||
            [ext isEqualToString: @"jpeg"] || [ext isEqualToString: @"gif"] ||
            [ext isEqualToString: @"tiff"] || [ext isEqualToString: @"bmp"]) {
            fileIm = puntaLoadImageThumbnail(fullP);
        }
        if (!fileIm) fileIm = puntaLoadFileTypeIcon(fullP, NO, w);
        if (!fileIm) fileIm = puntaLoadNamedIcon(@"desktop/file", NO);
        if (fileIm) {
            puntaDrawImageInFlippedRect(fileIm, NSMakeRect(ox + w * 0.08, oy + h * 0.08, w * 0.84, h * 0.84));
        } else {
            [[NSColor whiteColor] set];
            NSRectFill(NSMakeRect(ox + w * 0.20, oy + h * 0.12, w * 0.60, h * 0.76));
            [[NSColor colorWithCalibratedRed: 0.30 green: 0.32 blue: 0.38 alpha: 1.0] set];
            NSFrameRect(NSMakeRect(ox + w * 0.20, oy + h * 0.12, w * 0.60, h * 0.76));
        }
    }
    if (puntaIsSymlinkPath([it objectForKey: @"fullPath"])) {
        puntaDrawSymlinkBadgeInRect(NSMakeRect(ox, oy, w, h), YES);
    }
}

@interface PuntaDragGhostView : NSView
{
    NSDictionary *entry;
}
- (void) setEntry: (NSDictionary *)it;
@end

@implementation PuntaDragGhostView
- (BOOL) isFlipped { return YES; }
- (void) setEntry: (NSDictionary *)it { ASSIGN(entry, it); [self setNeedsDisplay: YES]; }
- (void) dealloc { RELEASE(entry); [super dealloc]; }
- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [[NSColor clearColor] set];
    NSRectFill(b);
    if (!entry) return;

    [puntaAccentColor(0.32) set];
    NSRectFillUsingOperation(b, NSCompositeSourceOver);

    puntaDrawMiniIconForEntry(entry, NSMakeRect(26.0, 6.0, 44.0, 44.0));
    NSDictionary *selAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
        [NSColor whiteColor], NSForegroundColorAttributeName, nil];
    puntaDrawWrappedLabel([entry objectForKey: @"name"], NSMakeRect(2.0, 52.0, 92.0, 42.0), selAttrs, 13.0, YES);
}
@end

static PuntaTransferMode puntaTransferModeFromEvent(NSEvent *ev)
{
    if (!ev) return PuntaTransferDefault;
    NSUInteger fl = [ev modifierFlags];
    if ((fl & NSAlternateKeyMask) && (fl & NSControlKeyMask)) return PuntaTransferSymlink;
    if (fl & NSAlternateKeyMask) return PuntaTransferForceCopy;
    return PuntaTransferDefault;
}

static BOOL puntaMoveToTrashPath(NSString *src)
{
    return puntaMoveToTrash(src);
}

static BOOL puntaPutBackTrashItem(NSString *trashedPath)
{
    if (puntaTrashPutBackItem(trashedPath, NULL)) {
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaTrashChanged" object: nil];
        return YES;
    }
    return NO;
}

@interface PuntaGetInfoWin : NSWindow
{
@public
    NSString *infoPath;
    BOOL isDir;
    NSTextField *permLabel;
    NSButton *recCb;
    NSButton *permChecks[9];
}
@end
@implementation PuntaGetInfoWin
- (void) dealloc
{
    [infoPath release];
    [super dealloc];
}
- (void) onCloseBtn: (id)sender { [self close]; }
- (mode_t) _computedMode
{
    static const mode_t bits[9] = {
        S_IRUSR, S_IWUSR, S_IXUSR,
        S_IRGRP, S_IWGRP, S_IXGRP,
        S_IROTH, S_IWOTH, S_IXOTH
    };
    mode_t m = 0;
    int i;
    for (i = 0; i < 9; i++) {
        if (permChecks[i] && [permChecks[i] state] == NSOnState) m |= bits[i];
    }
    return m;
}
- (void) _refreshPermLabel: (mode_t)m
{
    char p[10];
    p[0] = (m & S_IRUSR) ? 'r' : '-';
    p[1] = (m & S_IWUSR) ? 'w' : '-';
    p[2] = (m & S_IXUSR) ? 'x' : '-';
    p[3] = (m & S_IRGRP) ? 'r' : '-';
    p[4] = (m & S_IWGRP) ? 'w' : '-';
    p[5] = (m & S_IXGRP) ? 'x' : '-';
    p[6] = (m & S_IROTH) ? 'r' : '-';
    p[7] = (m & S_IWOTH) ? 'w' : '-';
    p[8] = (m & S_IXOTH) ? 'x' : '-';
    p[9] = '\0';
    [permLabel setStringValue: [NSString stringWithFormat: @"%s  (0%o)", p, (unsigned int)(m & 07777)]];
}
- (void) onPermToggled: (id)sender
{
    [self _refreshPermLabel: [self _computedMode]];
}
- (void) onApplyPerms: (id)sender
{
    mode_t m = [self _computedMode];
    BOOL rec = (isDir && recCb && [recCb state] == NSOnState);
    if (puntaSetPathPermissions(infoPath, m, rec)) {
        [self _refreshPermLabel: m];
    } else {
        NSRunAlertPanel(PUNTAL(@"Permission Error", @"Permission Error"),
                        PUNTAL(@"Could not update permissions for \"%@\".", @"Could not update permissions for \"%@\"."),
                        PUNTAL(@"OK", @"OK"), nil, nil, [infoPath lastPathComponent]);
    }
}
@end

static void puntaShowGetInfoForPath(NSString *path)
{
    if (!path || [path length] == 0) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath: path isDirectory: &isDir]) return;

    struct stat st;
    memset(&st, 0, sizeof(st));
    lstat([path UTF8String], &st);

    BOOL isVolume = ([path isEqualToString: @"/"] ||
                     [path isEqualToString: @"/mnt/puntashare"]);
    if (!isVolume && isDir) {
        NSString *parentPath = [path stringByDeletingLastPathComponent];
        struct stat pst;
        if (parentPath && [parentPath length] > 0 && lstat([parentPath UTF8String], &pst) == 0) {
            if (pst.st_dev != st.st_dev) {
                isVolume = YES;
            }
        }
    }

    unsigned long long totalBytes = 0;
    NSUInteger itemCount = 0;
    NSString *sizeStr = nil;
    NSString *volCapStr = nil, *volAvailStr = nil, *volUsedStr = nil;
    if (isVolume) {
        struct statvfs vfs;
        if (statvfs([path UTF8String], &vfs) == 0) {
            unsigned long long cap = (unsigned long long)vfs.f_blocks * (unsigned long long)vfs.f_frsize;
            unsigned long long avail = (unsigned long long)vfs.f_bavail * (unsigned long long)vfs.f_frsize;
            unsigned long long used = (cap > avail) ? (cap - avail) : 0;
            volCapStr   = puntaFormatBytes(cap);
            volAvailStr = puntaFormatBytes(avail);
            volUsedStr  = puntaFormatBytes(used);
        } else {
            volCapStr = PUNTAL(@"Unknown", @"Unknown");
            volAvailStr = PUNTAL(@"Unknown", @"Unknown");
            volUsedStr = PUNTAL(@"Unknown", @"Unknown");
        }
    } else {
        [PuntaCopyJob measurePath: path bytes: &totalBytes items: &itemCount];
        NSUInteger enclosedItems = (isDir && itemCount > 0) ? (itemCount - 1) : itemCount;
        sizeStr = isDir
            ? [NSString stringWithFormat: PUNTAL(@"FolderSizeFmt", @"%@ (%llu bytes, %lu items)"), puntaFormatBytes(totalBytes), totalBytes, (unsigned long)enclosedItems]
            : [NSString stringWithFormat: PUNTAL(@"FileSizeFmt", @"%@ (%llu bytes)"), puntaFormatBytes(totalBytes), totalBytes];
    }

    NSString *kind = PUNTAL(@"Document", @"Document");
    if (isVolume) kind = PUNTAL(@"Volume / Disk", @"Volume / Disk");
    else if (S_ISLNK(st.st_mode)) kind = PUNTAL(@"Symbolic Link", @"Symbolic Link");
    else if ([path hasSuffix: @".app"]) kind = PUNTAL(@"Application", @"Application");
    else if (isDir) kind = PUNTAL(@"Folder", @"Folder");
    else {
        NSString *ext = [[path pathExtension] uppercaseString];
        if ([ext length] > 0) kind = [NSString stringWithFormat: PUNTAL(@"ExtFileFmt", @"%@ File"), ext];
    }

    struct passwd *pw = getpwuid(st.st_uid);
    struct group  *gr = getgrgid(st.st_gid);
    NSString *ownerStr = [NSString stringWithFormat: @"%s : %s",
                          pw ? pw->pw_name : "unknown",
                          gr ? gr->gr_name : "unknown"];

    mode_t m = st.st_mode;
    char perms[10];
    perms[0] = (m & S_IRUSR) ? 'r' : '-';
    perms[1] = (m & S_IWUSR) ? 'w' : '-';
    perms[2] = (m & S_IXUSR) ? 'x' : '-';
    perms[3] = (m & S_IRGRP) ? 'r' : '-';
    perms[4] = (m & S_IWGRP) ? 'w' : '-';
    perms[5] = (m & S_IXGRP) ? 'x' : '-';
    perms[6] = (m & S_IROTH) ? 'r' : '-';
    perms[7] = (m & S_IWOTH) ? 'w' : '-';
    perms[8] = (m & S_IXOTH) ? 'x' : '-';
    perms[9] = '\0';
    NSString *permStr = [NSString stringWithFormat: @"%s  (0%o)", perms, (unsigned int)(m & 07777)];

    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    [df setDateFormat: @"yyyy-MM-dd HH:mm:ss"];
    NSDate *modDate = [NSDate dateWithTimeIntervalSince1970: (NSTimeInterval)st.st_mtime];
    NSString *modStr = [df stringFromDate: modDate];

    NSRect sr = puntaActiveMonitorFrame();
    CGFloat w = 440.0, h = (isVolume ? 336.0 : 290.0) + 132.0;
    PuntaGetInfoWin *iw = [[PuntaGetInfoWin alloc]
        initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - h / 2.0, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    iw->infoPath = [path copy];
    iw->isDir = isDir;
    [iw setTitle: [NSString stringWithFormat: PUNTAL(@"InfoWinTitleFmt", @"%@ Info"), [path lastPathComponent]]];

    NSView *cv = [iw contentView];
    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, h - 38, w - 32, 22)] autorelease];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO];
    [hdr setEditable: NO]; [hdr setSelectable: NO];
    [hdr setFont: [NSFont boldSystemFontOfSize: 14.0]];
    [hdr setStringValue: [path lastPathComponent]];
    [cv addSubview: hdr];

    NSString *permRowTitle = PUNTAL(@"Permissions:", @"Permissions:");
    NSMutableArray *rows = [NSMutableArray array];
    [rows addObject: [NSArray arrayWithObjects: PUNTAL(@"Kind:", @"Kind:"), kind, nil]];
    if (isVolume) {
        [rows addObject: [NSArray arrayWithObjects: PUNTAL(@"Capacity:", @"Capacity:"), volCapStr, nil]];
        [rows addObject: [NSArray arrayWithObjects: PUNTAL(@"Available:", @"Available:"), volAvailStr, nil]];
        [rows addObject: [NSArray arrayWithObjects: PUNTAL(@"Used:", @"Used:"), volUsedStr, nil]];
    } else {
        [rows addObject: [NSArray arrayWithObjects: PUNTAL(@"Size:", @"Size:"), sizeStr, nil]];
    }
    [rows addObject: [NSArray arrayWithObjects: PUNTAL(@"Where:", @"Where:"), [path stringByDeletingLastPathComponent], nil]];
    [rows addObject: [NSArray arrayWithObjects: PUNTAL(@"Modified:", @"Modified:"), modStr, nil]];
    [rows addObject: [NSArray arrayWithObjects: PUNTAL(@"Owner:", @"Owner:"), ownerStr, nil]];
    [rows addObject: [NSArray arrayWithObjects: permRowTitle, permStr, nil]];

    CGFloat ry = h - 72.0;
    NSUInteger ri;
    for (ri = 0; ri < [rows count]; ri++) {
        NSArray *pair = [rows objectAtIndex: ri];
        NSTextField *kl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, ry, 96, 18)] autorelease];
        [kl setBezeled: NO]; [kl setDrawsBackground: NO];
        [kl setEditable: NO]; [kl setSelectable: NO];
        [kl setAlignment: NSRightTextAlignment];
        [kl setFont: [NSFont boldSystemFontOfSize: 11.5]];
        [kl setTextColor: [NSColor colorWithCalibratedWhite: 0.35 alpha: 1.0]];
        [kl setStringValue: [pair objectAtIndex: 0]];
        [cv addSubview: kl];

        NSTextField *vl = [[[NSTextField alloc] initWithFrame: NSMakeRect(120, ry, w - 136, 18)] autorelease];
        [vl setBezeled: NO]; [vl setDrawsBackground: NO];
        [vl setEditable: NO]; [vl setSelectable: NO];
        [vl setFont: [NSFont systemFontOfSize: 11.5]];
        [vl setStringValue: [pair objectAtIndex: 1]];
        [cv addSubview: vl];
        if ([[pair objectAtIndex: 0] isEqualToString: permRowTitle]) {
            iw->permLabel = vl;
        }
        ry -= 26.0;
    }

    /* Interactive Permissions Matrix */
    NSBox *permBox = [[[NSBox alloc] initWithFrame: NSMakeRect(16, 48, w - 32, 118)] autorelease];
    [permBox setTitle: PUNTAL(@"Sharing & Permissions", @"Sharing & Permissions")];
    [permBox setTitleFont: [NSFont boldSystemFontOfSize: 11.0]];
    [cv addSubview: permBox];

    NSArray *whoLabels = [NSArray arrayWithObjects:
        PUNTAL(@"Owner:", @"Owner:"),
        PUNTAL(@"Group:", @"Group:"),
        PUNTAL(@"Others:", @"Others:"), nil];
    NSArray *permNames = [NSArray arrayWithObjects:
        PUNTAL(@"Read", @"Read"),
        PUNTAL(@"Write", @"Write"),
        PUNTAL(@"Exec", @"Exec"), nil];
    static const mode_t bitMask[9] = {
        S_IRUSR, S_IWUSR, S_IXUSR,
        S_IRGRP, S_IWGRP, S_IXGRP,
        S_IROTH, S_IWOTH, S_IXOTH
    };
    int rIdx, cIdx;
    for (rIdx = 0; rIdx < 3; rIdx++) {
        CGFloat py = 74.0 - rIdx * 22.0;
        NSTextField *wl = [[[NSTextField alloc] initWithFrame: NSMakeRect(12, py, 70, 18)] autorelease];
        [wl setBezeled: NO]; [wl setDrawsBackground: NO]; [wl setEditable: NO];
        [wl setFont: [NSFont boldSystemFontOfSize: 10.5]];
        [wl setStringValue: [whoLabels objectAtIndex: rIdx]];
        [permBox addSubview: wl];
        for (cIdx = 0; cIdx < 3; cIdx++) {
            int bi = rIdx * 3 + cIdx;
            NSButton *cb = [[[NSButton alloc] initWithFrame: NSMakeRect(86 + cIdx * 84, py - 1, 80, 20)] autorelease];
            [cb setButtonType: NSSwitchButton];
            [cb setTitle: [permNames objectAtIndex: cIdx]];
            [cb setFont: [NSFont systemFontOfSize: 10.5]];
            [cb setState: ((m & bitMask[bi]) ? NSOnState : NSOffState)];
            [cb setTarget: iw];
            [cb setAction: @selector(onPermToggled:)];
            iw->permChecks[bi] = cb;
            [permBox addSubview: cb];
        }
    }
    if (isDir) {
        iw->recCb = [[[NSButton alloc] initWithFrame: NSMakeRect(12, 6, 224, 20)] autorelease];
        [iw->recCb setButtonType: NSSwitchButton];
        [iw->recCb setTitle: PUNTAL(@"Apply to enclosed items", @"Apply to enclosed items")];
        [iw->recCb setFont: [NSFont systemFontOfSize: 10.0]];
        [iw->recCb setState: NSOffState];
        [permBox addSubview: iw->recCb];
    }
    NSButton *applyBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 116, 4, 72, 22)] autorelease];
    [applyBtn setTitle: PUNTAL(@"Apply", @"Apply")];
    [applyBtn setTarget: iw];
    [applyBtn setAction: @selector(onApplyPerms:)];
    [permBox addSubview: applyBtn];

    NSButton *okBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 96, 14, 80, 26)] autorelease];
    [okBtn setTitle: PUNTAL(@"OK", @"OK")];
    [okBtn setKeyEquivalent: @"\r"];
    [okBtn setTarget: iw];
    [okBtn setAction: @selector(onCloseBtn:)];
    [cv addSubview: okBtn];

    [NSApp activateIgnoringOtherApps: YES];
    [iw makeKeyAndOrderFront: nil];
    [iw orderFrontRegardless];
}

static BOOL puntaEjectMountPath(NSString *p)
{
    if (!p || [p isEqualToString: @"/"]) return NO;
    [[NSNotificationCenter defaultCenter] postNotificationName: @"PuntaWillEjectMount" object: p];
    NSString *qp = puntaShellQuote(p);
    NSString *ejFile = puntaRuntimePath(@"ejected_devs");
    NSString *recordEj = @"";
    NSString *revertEj = @"";
    if (ejFile) {
        NSString *qEj = puntaShellQuote(ejFile);
        recordEj = [NSString stringWithFormat:
            @"if [ -n \"$DEV\" ]; then grep -qxF \"$DEV\" %@ 2>/dev/null || printf '%%s\\n' \"$DEV\" >> %@; fi; ",
            qEj, qEj];
        revertEj = [NSString stringWithFormat:
            @"if [ -n \"$DEV\" ] && [ -f %@ ]; then grep -vxF \"$DEV\" %@ > %@.tmp 2>/dev/null && mv -f %@.tmp %@ || true; fi; ",
            qEj, qEj, qEj, qEj, qEj];
    }
    NSString *cmd = [NSString stringWithFormat:
        @"DEV=$(findmnt -no SOURCE --target %@ 2>/dev/null); "
         "%@"
         "if [ -n \"$DEV\" ] && command -v udisksctl >/dev/null 2>&1; then "
         "  udisksctl unmount -b \"$DEV\" --no-user-interaction >/dev/null 2>&1 || true; "
         "fi; "
         "if mountpoint -q %@ 2>/dev/null; then "
         "  umount -- %@ >/dev/null 2>&1 || SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A umount -- %@ >/dev/null 2>&1 || true; "
         "fi; "
         "if ! mountpoint -q %@ 2>/dev/null; then "
         "  if [ -n \"$DEV\" ]; then "
         "    case \"$DEV\" in "
         "      /dev/sr*|/dev/cdrom*) eject \"$DEV\" >/dev/null 2>&1 || true ;; "
         "      *) PK=$(lsblk -no PKNAME \"$DEV\" 2>/dev/null | head -n1); "
         "         [ -n \"$PK\" ] && udisksctl power-off -b \"/dev/$PK\" --no-user-interaction >/dev/null 2>&1 || true ;; "
         "    esac; "
         "  fi; "
         "  exit 0; "
         "else "
         "  %@"
         "  exit 1; "
         "fi",
         qp, recordEj, qp, qp, qp, qp, revertEj];
    int rc = system([cmd UTF8String]);
    if (rc == 0) {
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaShowNotification"
                          object: nil
                        userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                            PUNTAL(@"Ejected", @"Ejected"), @"title",
                            [NSString stringWithFormat: PUNTAL(@"%@ safely ejected", @"%@ safely ejected"), [p lastPathComponent]], @"message", nil]];
        return YES;
    }
    NSRunAlertPanel(PUNTAL(@"Cannot Unmount Disk", @"Cannot Unmount Disk"),
                    PUNTAL(@"\"%@\" is currently in use or could not be unmounted.", @"\"%@\" is currently in use or could not be unmounted."),
                    PUNTAL(@"OK", @"OK"), nil, nil, [p lastPathComponent]);
    return NO;
}

static BOOL puntaHasExternalTargetAtScreenPoint(NSPoint sp)
{
    return puntaHasExternalDropTargetAtPoint(sp);
}

static PuntaDropOutcome puntaHandleExternalTargetDropAtRootPoint(NSArray *srcPaths, BOOL isDisk, PuntaRootDropPoint pt)
{
    PuntaDropOutcome dockOut = puntaHandleDockDropAtRootPoint(srcPaths, isDisk, pt, puntaEjectMountPath);
    if (dockOut != PuntaDropNoTarget) return dockOut;
    if (!isDisk) {
        return puntaHandleExternalAppDropAtRootPoint(srcPaths, pt);
    }
    return PuntaDropNoTarget;
}

static PuntaDropOutcome puntaHandleExternalTargetDrop(NSArray *srcPaths, BOOL isDisk, NSPoint sp)
{
    PuntaRootDropPoint pt;
    pt.cocoaPt = sp;
    puntaScreenPointToX11Root(sp, &pt.x11x, &pt.x11y);
    return puntaHandleExternalTargetDropAtRootPoint(srcPaths, isDisk, pt);
}

static NSWindow *gDragGhostWin = nil;
static PuntaDragGhostView *gDragGhostView = nil;

static void puntaUpdateDragGhost(NSDictionary *entry, NSPoint sp)
{
    if (!gDragGhostWin) {
        gDragGhostWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(sp.x - 48.0, sp.y - 48.0, 96.0, 96.0)
                      styleMask: NSBorderlessWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [gDragGhostWin setLevel: NSMainMenuWindowLevel + 6];
        [gDragGhostWin setIgnoresMouseEvents: YES];
        [gDragGhostWin setOpaque: NO];
        [gDragGhostWin setBackgroundColor: [NSColor clearColor]];
        [gDragGhostWin setAlphaValue: 0.72];
        [gDragGhostWin setReleasedWhenClosed: NO];
        gDragGhostView = [[PuntaDragGhostView alloc] initWithFrame: NSMakeRect(0, 0, 96.0, 96.0)];
        [gDragGhostWin setContentView: gDragGhostView];
    }
    [gDragGhostView setEntry: entry];
    [gDragGhostWin setFrameOrigin: NSMakePoint(sp.x - 48.0, sp.y - 48.0)];
    [gDragGhostWin orderFrontRegardless];
    puntaRegisterDragGhostWindow(gDragGhostWin);
}

static void puntaHideDragGhost(void)
{
    if (gDragGhostWin) [gDragGhostWin orderOut: nil];
}

/* ============================================================================
 * Sol Yerler Kenar Çubuğu (Places & Trash Sidebar)
 * ============================================================================ */
@protocol PuntaFinderSidebarDelegate
- (void) sidebarDidSelectPath: (NSString *)path;
- (void) sidebarAddCurrentToFavorites;
- (void) sidebarChooseFavoriteFolder;
- (void) sidebarRemoveFavoritePath: (NSString *)path;
@end

@interface PuntaFinderSidebar : NSView
{
    NSArray         *places; /* @[ @[label, path, kind], ... ] */
    NSInteger        selectedIndex;
    NSInteger        dropTargetIndex;
    NSMutableSet    *collapsedSections;
    id               delegate;
}
- (void) setPlaces: (NSArray *)list;
- (void) setDelegate: (id)del;
- (void) highlightPath: (NSString *)path;
- (NSInteger) indexAtWindowPoint: (NSPoint)winPt;
- (NSString *) pathAtIndex: (NSInteger)idx;
- (void) setDropTargetIndex: (NSInteger)idx;
@end

@implementation PuntaFinderSidebar

- (id) initWithFrame: (NSRect)frame
{
    self = [super initWithFrame: frame];
    if (self) {
        selectedIndex = -1;
        dropTargetIndex = -1;
        NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey: @"PuntaSidebarCollapsed"];
        collapsedSections = [[NSMutableSet alloc] initWithArray: (saved ? saved : [NSArray array])];
    }
    return self;
}

- (BOOL) _isSectionEntry: (NSArray *)entry
{
    return ([entry count] >= 3 && [[entry objectAtIndex: 2] isEqualToString: @"section"]);
}

- (NSInteger) _indexAtLocalY: (CGFloat)py
{
    CGFloat y = [self bounds].size.height - 8.0;
    NSString *curSec = nil;
    NSUInteger i, count = [places count];
    for (i = 0; i < count; i++) {
        NSArray *entry = [places objectAtIndex: i];
        if ([self _isSectionEntry: entry]) {
            curSec = [entry objectAtIndex: 1];
            CGFloat rh = 22.0;
            if (py <= y && py >= y - rh) return (NSInteger)i;
            y -= rh;
        } else {
            if (curSec && [collapsedSections containsObject: curSec]) continue;
            CGFloat rh = 38.0;
            if (py <= y && py >= y - rh) return (NSInteger)i;
            y -= rh;
        }
    }
    return -1;
}

- (void) setPlaces: (NSArray *)list { ASSIGN(places, list); [self setNeedsDisplay: YES]; }
- (void) setDelegate: (id)del       { delegate = del; }
- (void) setDropTargetIndex: (NSInteger)idx { if (dropTargetIndex != idx) { dropTargetIndex = idx; [self setNeedsDisplay: YES]; } }

- (NSInteger) indexAtWindowPoint: (NSPoint)winPt
{
    NSPoint pt = [self convertPoint: winPt fromView: nil];
    NSRect b = [self bounds];
    if (!NSPointInRect(pt, b)) return -1;
    NSInteger idx = [self _indexAtLocalY: pt.y];
    if (idx >= 0 && [self _isSectionEntry: [places objectAtIndex: (NSUInteger)idx]]) return -1;
    return idx;
}

- (NSString *) pathAtIndex: (NSInteger)idx
{
    if (idx < 0 || idx >= (NSInteger)[places count]) return nil;
    NSArray *entry = [places objectAtIndex: (NSUInteger)idx];
    if ([self _isSectionEntry: entry]) return nil;
    return [entry objectAtIndex: 1];
}

- (void) dealloc { RELEASE(places); RELEASE(collapsedSections); [super dealloc]; }

- (void) highlightPath: (NSString *)path
{
    selectedIndex = -1;
    NSUInteger i;
    for (i = 0; i < [places count]; i++) {
        NSString *p = [[places objectAtIndex: i] objectAtIndex: 1];
        if ([p isEqualToString: path]) {
            selectedIndex = (NSInteger)i;
            break;
        }
    }
    [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedRed: 0.88 green: 0.88 blue: 0.91 alpha: 1.0] set];
    NSRectFill(b);

    [[NSColor colorWithCalibratedRed: 0.62 green: 0.62 blue: 0.68 alpha: 1.0] set];
    NSRectFill(NSMakeRect(b.size.width - 1.0, 0.0, 1.0, b.size.height));

    NSUInteger i, count = [places count];
    CGFloat y = b.size.height - 8.0;
    NSString *curSec = nil;

    for (i = 0; i < count; i++) {
        NSArray *entry = [places objectAtIndex: i];
        if ([self _isSectionEntry: entry]) {
            curSec = [entry objectAtIndex: 1];
            BOOL collapsed = [collapsedSections containsObject: curSec];
            CGFloat rh = 22.0;
            NSRect hr = NSMakeRect(8.0, y - rh, b.size.width - 17.0, rh);
            NSDictionary *hAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                [NSFont boldSystemFontOfSize: 10.0], NSFontAttributeName,
                [NSColor colorWithCalibratedRed: 0.40 green: 0.42 blue: 0.48 alpha: 1.0], NSForegroundColorAttributeName,
                nil];
            NSString *secTitle = [entry objectAtIndex: 0];
            NSImage *chev = puntaLoadNamedIcon((collapsed ? @"chevron-right" : @"chevron-down"), YES);
            if (chev) {
                [chev drawInRect: NSMakeRect(hr.origin.x + 2.0, hr.origin.y + 5.0, 12.0, 12.0)
                        fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
            } else {
                NSBezierPath *tri = [NSBezierPath bezierPath];
                CGFloat tx = hr.origin.x + 5.0, ty = hr.origin.y + 11.0;
                if (collapsed) {
                    [tri moveToPoint: NSMakePoint(tx, ty + 3.5)];
                    [tri lineToPoint: NSMakePoint(tx + 5.0, ty)];
                    [tri lineToPoint: NSMakePoint(tx, ty - 3.5)];
                } else {
                    [tri moveToPoint: NSMakePoint(tx - 1.5, ty + 2.0)];
                    [tri lineToPoint: NSMakePoint(tx + 5.5, ty + 2.0)];
                    [tri lineToPoint: NSMakePoint(tx + 2.0, ty - 3.0)];
                }
                [tri closePath];
                [[NSColor colorWithCalibratedRed: 0.40 green: 0.42 blue: 0.48 alpha: 1.0] set];
                [tri fill];
            }
            [secTitle drawAtPoint: NSMakePoint(hr.origin.x + 17.0, hr.origin.y + 4.0)
                   withAttributes: hAttrs];
            y -= rh;
            continue;
        }
        if (curSec && [collapsedSections containsObject: curSec]) continue;

        CGFloat rowH = 38.0;
        NSRect rr = NSMakeRect(8.0, y - rowH, b.size.width - 17.0, rowH - 2.0);
        BOOL sel = ((NSInteger)i == selectedIndex);
        if (sel) {
            [puntaAccentColor(1.0) set];
            NSRectFill(rr);
        } else if ((NSInteger)i == dropTargetIndex) {
            [puntaAccentColor(0.32) set];
            NSRectFill(rr);
            [puntaAccentColor(0.95) set];
            NSFrameRectWithWidth(rr, 1.5);
        }

        NSFont *f = [NSFont boldSystemFontOfSize: 12.0];
        NSColor *fg = sel
            ? [NSColor whiteColor]
            : [NSColor colorWithCalibratedRed: 0.14 green: 0.14 blue: 0.18 alpha: 1.0];
        NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
            f, NSFontAttributeName, fg, NSForegroundColorAttributeName, nil];

        NSString *lbl = [[places objectAtIndex: i] objectAtIndex: 0];
        NSString *kind = ([[places objectAtIndex: i] count] >= 3) ? [[places objectAtIndex: i] objectAtIndex: 2] : @"folder";
        if ([lbl length] > 14) lbl = [[lbl substringToIndex: 12] stringByAppendingString: @".."];
        NSSize sz = [lbl sizeWithAttributes: attrs];
        [lbl drawAtPoint: NSMakePoint(rr.origin.x + 8.0, rr.origin.y + (rr.size.height - sz.height) / 2.0)
          withAttributes: attrs];

        /* Sağ tarafta simge (32x32 Punta ikonları) */
        CGFloat ix = rr.origin.x + rr.size.width - 36.0;
        CGFloat iy = rr.origin.y + (rr.size.height - 32.0) / 2.0;
        NSString *sbPath = ([[places objectAtIndex: i] count] >= 2) ? [[places objectAtIndex: i] objectAtIndex: 1] : @"";
        NSImage *sbIcon = nil;
        if ([kind isEqualToString: @"trash"]) {
            NSString *tp = [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/Trash/files"];
            NSArray *tc = [[NSFileManager defaultManager] directoryContentsAtPath: tp];
            sbIcon = puntaLoadIconForSize((tc && [tc count] > 0) ? @"trash_full" : @"trash", 48.0);
        } else if ([kind isEqualToString: @"disk"] || [kind isEqualToString: @"optical"]) {
            NSString *vIcon = puntaVolumeIconNameForPath(sbPath);
            if (!vIcon) vIcon = [sbPath isEqualToString: @"/"] ? @"hdd" : @"usb_hdd";
            sbIcon = puntaLoadIconForSize(vIcon, 48.0);
        } else if ([kind isEqualToString: @"share"]) {
            sbIcon = puntaLoadIconForSize(@"nas", 48.0);
        } else {
            sbIcon = puntaLoadFileTypeIcon(sbPath, YES, 48.0);
        }
        if (!sbIcon) {
            NSString *sbName = ([kind isEqualToString: @"fav"] || [kind isEqualToString: @"apps"]) ? @"folder" : kind;
            sbIcon = puntaLoadNamedIcon([NSString stringWithFormat: @"desktop/%@", sbName], NO);
        }
        if (sbIcon) {
            [sbIcon drawInRect: NSMakeRect(ix, iy, 32.0, 32.0)
                      fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
        } else if ([kind isEqualToString: @"disk"] || [kind isEqualToString: @"share"]) {
            [[NSColor colorWithCalibratedRed: 0.84 green: 0.86 blue: 0.90 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ix, iy + 2, 13, 9));
            [[NSColor colorWithCalibratedRed: 0.20 green: 0.24 blue: 0.32 alpha: 1.0] set];
            NSFrameRect(NSMakeRect(ix, iy + 2, 13, 9));
            [[NSColor colorWithCalibratedRed: 0.25 green: 0.75 blue: 0.35 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ix + 9, iy + 4, 2, 2));
        } else if ([kind isEqualToString: @"trash"]) {
            [[NSColor colorWithCalibratedRed: 0.28 green: 0.30 blue: 0.36 alpha: 1.0] set];
            NSFrameRect(NSMakeRect(ix + 2, iy + 1, 9, 9));
            NSRectFill(NSMakeRect(ix + 1, iy + 10, 11, 2));
        } else if ([kind isEqualToString: @"home"]) {
            [[NSColor colorWithCalibratedRed: 0.28 green: 0.50 blue: 0.80 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ix + 2, iy + 1, 9, 7));
            NSRectFill(NSMakeRect(ix + 1, iy + 8, 11, 3));
        } else if ([kind isEqualToString: @"fav"]) {
            [[NSColor colorWithCalibratedRed: 0.92 green: 0.68 blue: 0.16 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ix + 1, iy + 2, 11, 8));
            NSRectFill(NSMakeRect(ix + 1, iy + 10, 5, 2));
            [[NSColor colorWithCalibratedRed: 0.55 green: 0.38 blue: 0.08 alpha: 1.0] set];
            NSFrameRect(NSMakeRect(ix + 1, iy + 2, 11, 8));
        } else {
            [[NSColor colorWithCalibratedRed: 0.42 green: 0.65 blue: 0.90 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ix + 1, iy + 2, 11, 8));
            NSRectFill(NSMakeRect(ix + 1, iy + 10, 5, 2));
            [[NSColor colorWithCalibratedRed: 0.18 green: 0.32 blue: 0.52 alpha: 1.0] set];
            NSFrameRect(NSMakeRect(ix + 1, iy + 2, 11, 8));
        }

        y -= rowH;
    }
}

- (void) rightMouseDown: (NSEvent *)ev
{
    gPuntaDesktopFocused = NO;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = [self _indexAtLocalY: pt.y];
    NSString *clickedPath = nil;
    NSString *clickedKind = nil;
    NSString *clickedLabel = nil;
    if (idx >= 0 && idx < (NSInteger)[places count]) {
        NSArray *entry = [places objectAtIndex: (NSUInteger)idx];
        if (![self _isSectionEntry: entry] && [entry count] >= 3) {
            clickedLabel = [entry objectAtIndex: 0];
            clickedPath  = [entry objectAtIndex: 1];
            clickedKind  = [entry objectAtIndex: 2];
        }
    }

    NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Sidebar"] autorelease];
    if (clickedPath && [clickedPath length] > 0) {
        NSMenuItem *oMi = [m addItemWithTitle: PUNTAL(@"Open", @"Open") action: @selector(onSideOpen:) keyEquivalent: @""];
        [oMi setTarget: self]; [oMi setRepresentedObject: clickedPath];

        NSMenuItem *iMi = [m addItemWithTitle: PUNTAL(@"Get Info", @"Get Info") action: @selector(onSideGetInfo:) keyEquivalent: @""];
        [iMi setTarget: self]; [iMi setRepresentedObject: clickedPath];

        if ([clickedKind isEqualToString: @"disk"] && ![clickedPath isEqualToString: @"/"]) {
            NSString *ejTitle = [NSString stringWithFormat: @"%@ \"%@\"",
                PUNTAL(@"Eject", @"Eject"), (clickedLabel ?: [clickedPath lastPathComponent])];
            NSMenuItem *eMi = [m addItemWithTitle: ejTitle action: @selector(onSideEject:) keyEquivalent: @""];
            [eMi setTarget: self]; [eMi setRepresentedObject: clickedPath];
        } else if ([clickedKind isEqualToString: @"trash"]) {
            NSMenuItem *tMi = [m addItemWithTitle: PUNTAL(@"Empty Trash...", @"Empty Trash...") action: @selector(actionEmptyTrashGlobal:) keyEquivalent: @""];
            [tMi setTarget: delegate];
        }
        [m addItem: [NSMenuItem separatorItem]];
    }

    NSMenuItem *a1 = [m addItemWithTitle: PUNTAL(@"Add Current Folder to Favorites", @"Add Current Folder to Favorites") action: @selector(onSideAddCur:) keyEquivalent: @""];
    [a1 setTarget: self];
    NSMenuItem *a2 = [m addItemWithTitle: PUNTAL(@"Choose Favorite Folder...", @"Choose Favorite Folder...") action: @selector(onSideChoose:) keyEquivalent: @""];
    [a2 setTarget: self];
    if (clickedPath && [clickedKind isEqualToString: @"fav"]) {
        [m addItem: [NSMenuItem separatorItem]];
        NSMenuItem *a3 = [m addItemWithTitle: PUNTAL(@"Remove from Favorites", @"Remove from Favorites") action: @selector(onSideRem:) keyEquivalent: @""];
        [a3 setTarget: self];
        [a3 setRepresentedObject: clickedPath];
    }
    [NSMenu popUpContextMenu: m withEvent: ev forView: self];
}

- (void) onSideOpen: (id)s
{
    NSString *p = [s representedObject];
    if (p && delegate) [delegate sidebarDidSelectPath: p];
}
- (void) onSideGetInfo: (id)s
{
    NSString *p = [s representedObject];
    if (p) puntaShowGetInfoForPath(p);
}
- (void) onSideEject: (id)s
{
    NSString *p = [s representedObject];
    if (p && puntaEjectMountPath(p)) {
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaDesktopReload" object: nil];
        if (delegate && [delegate respondsToSelector: @selector(actionRefresh:)]) {
            [delegate performSelector: @selector(actionRefresh:) withObject: nil];
        }
    }
}
- (void) onSideAddCur: (id)s  { if (delegate) [delegate sidebarAddCurrentToFavorites]; }
- (void) onSideChoose: (id)s  { if (delegate) [delegate sidebarChooseFavoriteFolder]; }
- (void) onSideRem: (id)s     { if (delegate) [delegate sidebarRemoveFavoritePath: [s representedObject]]; }

- (void) mouseDown: (NSEvent *)ev
{
    gPuntaDesktopFocused = NO;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSInteger idx = [self _indexAtLocalY: pt.y];
    if (idx < 0 || idx >= (NSInteger)[places count]) return;
    NSArray *entry = [places objectAtIndex: (NSUInteger)idx];
    if ([self _isSectionEntry: entry]) {
        NSString *secKey = [entry objectAtIndex: 1];
        if ([collapsedSections containsObject: secKey]) [collapsedSections removeObject: secKey];
        else [collapsedSections addObject: secKey];
        [[NSUserDefaults standardUserDefaults] setObject: [collapsedSections allObjects] forKey: @"PuntaSidebarCollapsed"];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [self setNeedsDisplay: YES];
        return;
    }
    selectedIndex = idx;
    [self setNeedsDisplay: YES];
    NSString *p = [entry objectAtIndex: 1];
    if (delegate) [delegate sidebarDidSelectPath: p];
}

@end

/* ============================================================================
 * Masaüstü Yüzeyi (PuntaDesktopWindow + PuntaDesktopView)
 * ============================================================================ */
@protocol PuntaDesktopDelegate
- (void) desktopOpenPath: (NSString *)path;
- (void) desktopOpenWithPath: (NSString *)path;
- (void) desktopCopyPaths: (NSArray *)paths isCut: (BOOL)cut;
- (void) desktopPasteToDesktop;
- (void) desktopNewFolder;
- (void) desktopNewFinderWindow;
- (void) desktopChangeBackground;
- (void) desktopOpenPreferences;
@end

@interface PuntaDesktopWindow : NSWindow
@end

@implementation PuntaDesktopWindow
- (BOOL) canBecomeKeyWindow  { return YES; }
- (BOOL) canBecomeMainWindow { return NO; }
- (NSRect) constrainFrameRect: (NSRect)frameRect toScreen: (NSScreen *)screen
{
    return frameRect;
}
@end

@interface PuntaDesktopView : NSView
{
    NSMutableArray     *deskItems; /* @[ @{title, path, kind, rect} ] */
    NSInteger           selectedIdx;
    NSInteger           dropTargetIdx;
    NSMutableIndexSet  *selectedIndices;
    NSInteger           lastClickIdx;
    NSTimeInterval      lastClickTime;
    BOOL                isDraggingIcon;
    BOOL                pendingSingleSelect;
    BOOL                isMarquee;
    NSPoint             marqueeStart;
    NSPoint             marqueeCur;
    NSPoint             dragOffset;
    NSColor            *bgColor;
    NSImage            *cachedWpImg;
    NSString           *cachedWpPath;
    id                  delegate;
    NSString           *lastMountsSig;
    NSTimer            *mountTimer;
    PuntaDirWatcher      *deskWatcher;
    BOOL                pendingReload;
    NSTextField        *inlineEditField;
    NSInteger           inlineEditIdx;
}
- (void) setDelegate: (id)del;
- (void) updateBgColorFromDefaults;
- (void) reloadDesktopItems;
- (void) setDropTargetIndex: (NSInteger)idx;
- (NSInteger) dropTargetIndexForScreenPoint: (NSPoint)sp;
- (BOOL) handleExternalDropOfPaths: (NSArray *)paths atScreenPoint: (NSPoint)sp withMode: (PuntaTransferMode)tMode;
- (BOOL) handleExternalDropOfPaths: (NSArray *)paths atScreenPoint: (NSPoint)sp;
- (BOOL) handleExternalDropOfPath: (NSString *)src atScreenPoint: (NSPoint)sp;
- (NSString *) selectedPath;
@end

@implementation PuntaDesktopView

- (id) initWithFrame: (NSRect)frame
{
    self = [super initWithFrame: frame];
    if (self) {
        deskItems = [[NSMutableArray alloc] init];
        selectedIndices = [[NSMutableIndexSet alloc] init];
        selectedIdx = -1;
        dropTargetIdx = -1;
        inlineEditIdx = -1;
        [self updateBgColorFromDefaults];
        [self reloadDesktopItems];
        mountTimer = [NSTimer scheduledTimerWithTimeInterval: 3.0
                                                      target: self
                                                    selector: @selector(onCheckMounts:)
                                                    userInfo: nil
                                                     repeats: YES];
        NSString *deskDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"];
        deskWatcher = [[PuntaDirWatcher watchPath: deskDir target: self action: @selector(onDesktopDirChanged:)] retain];
        [[NSNotificationCenter defaultCenter] addObserver: self
                                                 selector: @selector(onThumbnailReady:)
                                                     name: @"PuntaThumbnailReady"
                                                   object: nil];
    }
    return self;
}

- (void) onThumbnailReady: (NSNotification *)note
{
    [self setNeedsDisplay: YES];
}

- (void) onDesktopDirChanged: (NSString *)path
{
    if (isMarquee || isDraggingIcon) {
        pendingReload = YES;
        return;
    }
    [self reloadDesktopItems];
}

- (void) dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    [deskWatcher invalidate];
    RELEASE(deskWatcher);
    RELEASE(inlineEditField);
    [mountTimer invalidate];
    RELEASE(lastMountsSig);
    RELEASE(selectedIndices);
    RELEASE(deskItems);
    RELEASE(bgColor);
    DESTROY(cachedWpImg);
    DESTROY(cachedWpPath);
    [super dealloc];
}

- (void) setDelegate: (id)del { delegate = del; }

- (void) updateBgColorFromDefaults
{
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaDesktopColor"];
    if (!hex || [hex length] < 7 || ![hex hasPrefix: @"#"]) {
        hex = @"#4a6984";
    }
    unsigned int r = 0x4a, g = 0x69, b = 0x84;
    sscanf([hex UTF8String], "#%02x%02x%02x", &r, &g, &b);
    ASSIGN(bgColor, [NSColor colorWithCalibratedRed: r / 255.0
                                              green: g / 255.0
                                               blue: b / 255.0
                                              alpha: 1.0]);
    DESTROY(cachedWpImg);
    DESTROY(cachedWpPath);
    [self setNeedsDisplay: YES];
}

static NSInteger sortDesktopByTitle(id a, id b, void *ctx)
{
    return [[a objectForKey: @"title"] caseInsensitiveCompare: [b objectForKey: @"title"]];
}

static BOOL puntaIsVisibleUserMount(NSString *mp, NSString *fs)
{
    if (!mp || [mp length] == 0) return NO;
    if (!([mp hasPrefix: @"/Volumes/"] || [mp hasPrefix: @"/media/"] ||
          [mp hasPrefix: @"/run/media/"] || [mp hasPrefix: @"/mnt/"])) return NO;
    if ([mp isEqualToString: @"/mnt/puntashare"] || [mp hasPrefix: @"/mnt/punta-"]) return NO;
    NSString *fl = fs ? [fs lowercaseString] : @"";
    if ([fl isEqualToString: @"proc"] || [fl isEqualToString: @"sysfs"] ||
        [fl isEqualToString: @"devtmpfs"] || [fl isEqualToString: @"devpts"] ||
        [fl isEqualToString: @"tmpfs"] || [fl isEqualToString: @"efivarfs"] ||
        [fl isEqualToString: @"squashfs"] || [fl isEqualToString: @"overlay"] ||
        [fl isEqualToString: @"autofs"] || [fl hasPrefix: @"cgroup"]) return NO;
    return YES;
}

static NSString *computeMountsSignature(void)
{
    NSString *m = [NSString stringWithContentsOfFile: @"/proc/mounts" encoding: NSUTF8StringEncoding error: nil];
    return m ? m : @"";
}

- (void) onCheckMounts: (NSTimer *)t
{
    NSString *sig = computeMountsSignature();
    if (!lastMountsSig || ![lastMountsSig isEqualToString: sig]) {
        ASSIGN(lastMountsSig, sig);
        [self reloadDesktopItems];
        [[NSNotificationCenter defaultCenter] postNotificationName: @"PuntaMountsChanged" object: nil];
    }
}

- (void) reloadDesktopItems
{
    ASSIGN(lastMountsSig, computeMountsSignature());
    NSMutableDictionary *prevRects = [NSMutableDictionary dictionary];
    NSUInteger i;
    for (i = 0; i < [deskItems count]; i++) {
        NSDictionary *old = [deskItems objectAtIndex: i];
        NSValue *cv = [old objectForKey: @"customRect"];
        if (cv && [old objectForKey: @"title"]) {
            [prevRects setObject: cv forKey: [old objectForKey: @"title"]];
        }
    }

    [deskItems removeAllObjects];
    NSString *home = NSHomeDirectory();
    NSString *deskDir = [home stringByAppendingPathComponent: @"Desktop"];
    NSString *trashDir = [home stringByAppendingPathComponent: @".local/share/Trash/files"];

    NSMutableArray *fixed = [NSMutableArray array];
    if (puntaDesktopPrefBool(@"ShowDisks", YES)) {
        [fixed addObject: [NSArray arrayWithObjects: @"Root Disk", @"/", @"disk", nil]];
    }
    if (puntaDesktopPrefBool(@"ShowApplications", YES)) {
        [fixed addObject: [NSArray arrayWithObjects: @"Applications", @"/Applications", @"folder", nil]];
    }
    if ([puntaMountPointForPath(@"/mnt/puntashare") isEqualToString: @"/mnt/puntashare"]) {
        [fixed addObject: [NSArray arrayWithObjects: @"Punta Share", @"/mnt/puntashare", @"share", nil]];
    }
    if (puntaDesktopPrefBool(@"ShowHome", YES)) {
        [fixed addObject: [NSArray arrayWithObjects: @"Home", home, @"home", nil]];
    }
    if (puntaDesktopPrefBool(@"ShowTrash", YES)) {
        [fixed addObject: [NSArray arrayWithObjects: @"Trash", trashDir, @"trash", nil]];
    }

    /* Takılı USB / çıkarılabilir, optik (CD/DVD) veya ek diskleri /proc/mounts üzerinden algıla */
    if (puntaDesktopPrefBool(@"ShowRemovable", YES)) {
        NSString *mounts = computeMountsSignature();
        NSArray *mLines = [mounts componentsSeparatedByString: @"\n"];
        NSUInteger insertAt = (puntaDesktopPrefBool(@"ShowDisks", YES) && [fixed count] > 0) ? 1 : 0;
        for (i = 0; i < [mLines count]; i++) {
            NSArray *cols = [[mLines objectAtIndex: i] componentsSeparatedByString: @" "];
            if ([cols count] < 3) continue;
            NSString *dev = [cols objectAtIndex: 0];
            NSString *mp  = [[cols objectAtIndex: 1] stringByReplacingOccurrencesOfString: @"\\040" withString: @" "];
            NSString *fs  = [[cols objectAtIndex: 2] lowercaseString];
            if (puntaIsVisibleUserMount(mp, fs)) {
                NSString *lbl = [mp lastPathComponent];
                if ([lbl length] == 0) lbl = @"Volume";
                BOOL isOptical = ([dev hasPrefix: @"/dev/sr"] || [dev hasPrefix: @"/dev/cdrom"] ||
                                  [fs isEqualToString: @"iso9660"] || [fs isEqualToString: @"udf"]);
                [fixed insertObject: [NSArray arrayWithObjects: lbl, mp, (isOptical ? @"optical" : @"disk"), nil] atIndex: insertAt];
            }
        }
    }

    for (i = 0; i < [fixed count]; i++) {
        NSArray *p = [fixed objectAtIndex: i];
        NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            [p objectAtIndex: 0], @"title",
            [p objectAtIndex: 1], @"path",
            [p objectAtIndex: 2], @"kind",
            nil];
        NSValue *cv = [prevRects objectForKey: [p objectAtIndex: 0]];
        if (cv) [d setObject: cv forKey: @"customRect"];
        [deskItems addObject: d];
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *names = [fm directoryContentsAtPath: deskDir];
    for (i = 0; i < [names count]; i++) {
        NSString *n = [names objectAtIndex: i];
        if ([n hasPrefix: @"."]) continue;
        NSString *full = [deskDir stringByAppendingPathComponent: n];
        BOOL isDir = NO;
        [fm fileExistsAtPath: full isDirectory: &isDir];
        NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            n, @"title",
            full, @"path",
            (isDir ? @"folder" : @"file"), @"kind",
            nil];
        NSValue *cv = [prevRects objectForKey: n];
        if (cv) [d setObject: cv forKey: @"customRect"];
        [deskItems addObject: d];
    }
    if ([[NSUserDefaults standardUserDefaults] boolForKey: @"PuntaDesktopSortedByName"]) {
        [deskItems sortUsingFunction: sortDesktopByTitle context: NULL];
    }
    [self setNeedsDisplay: YES];
}

- (void) drawIconKind: (NSString *)kind path: (NSString *)path inRect: (NSRect)r
{
    NSString *k = kind ? kind : @"file";
    NSImage *customIcon = nil;
    if ([k isEqualToString: @"trash"]) {
        NSString *tp = [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/Trash/files"];
        NSArray *tc = [[NSFileManager defaultManager] directoryContentsAtPath: tp];
        customIcon = puntaLoadIconForSize((tc && [tc count] > 0) ? @"trash_full" : @"trash", 96.0);
    } else if ([k isEqualToString: @"optical"]) {
        customIcon = puntaLoadIconForSize(@"cd_rom", 96.0);
        if (!customIcon) customIcon = puntaLoadIconForSize(@"cdrom", 96.0);
        if (!customIcon) customIcon = puntaLoadIconForSize(@"optical", 96.0);
        if (!customIcon) customIcon = puntaLoadIconForSize(@"dvd", 96.0);
    } else if ([k isEqualToString: @"disk"]) {
        NSString *vIcon = puntaVolumeIconNameForPath(path);
        customIcon = puntaLoadIconForSize((vIcon ? vIcon : ([path isEqualToString: @"/"] ? @"hdd" : @"usb_hdd")), 96.0);
    } else if ([k isEqualToString: @"share"]) {
        customIcon = puntaLoadIconForSize(@"nas", 96.0);
    } else if ([k isEqualToString: @"home"] || [k isEqualToString: @"folder"] || [k isEqualToString: @"apps"]) {
        customIcon = puntaLoadFileTypeIcon(path, YES, 96.0);
    } else if ([k isEqualToString: @"app"]) {
        customIcon = puntaLoadBundleIcon(path);
        if (!customIcon) customIcon = puntaLoadIconForSize(@"app", 96.0);
    } else {
        customIcon = puntaLoadFileTypeIcon(path, NO, 96.0);
    }
    if (!customIcon) {
        customIcon = puntaLoadNamedIcon([NSString stringWithFormat: @"desktop/%@", k], NO);
    }
    if (customIcon) {
        [customIcon drawInRect: r fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
        if (puntaIsSymlinkPath(path)) {
            puntaDrawSymlinkBadgeInRect(r, NO);
        }
        return;
    }
    CGFloat ox = r.origin.x, oy = r.origin.y;
    if ([kind isEqualToString: @"optical"]) {
        /* Glossy 3D Platinum Optical CD/DVD Disc */
        CGFloat side = MIN(r.size.width, r.size.height) - 4.0;
        CGFloat dx = r.origin.x + (r.size.width - side) * 0.5;
        CGFloat dy = r.origin.y + (r.size.height - side) * 0.5;
        NSRect discR = NSMakeRect(dx, dy, side, side);
        /* Drop shadow */
        [[NSColor colorWithCalibratedWhite: 0.0 alpha: 0.24] setFill];
        [[NSBezierPath bezierPathWithOvalInRect: NSOffsetRect(discR, 2.0, -2.0)] fill];
        /* Metallic silver disc */
        [[NSColor colorWithCalibratedRed: 0.84 green: 0.87 blue: 0.92 alpha: 1.0] setFill];
        NSBezierPath *outer = [NSBezierPath bezierPathWithOvalInRect: discR];
        [outer fill];
        /* Subtle iridescent sheen wedges */
        [[NSColor colorWithCalibratedRed: 0.68 green: 0.82 blue: 0.98 alpha: 0.45] setFill];
        [[NSBezierPath bezierPathWithOvalInRect: NSInsetRect(discR, side * 0.10, side * 0.10)] fill];
        [[NSColor colorWithCalibratedRed: 0.92 green: 0.94 blue: 0.98 alpha: 0.65] setFill];
        [[NSBezierPath bezierPathWithOvalInRect: NSInsetRect(discR, side * 0.22, side * 0.22)] fill];
        /* Outer border */
        [[NSColor colorWithCalibratedWhite: 0.32 alpha: 1.0] setStroke];
        [outer setLineWidth: 1.2];
        [outer stroke];
        /* Inner hub ring + center hole */
        NSRect hubR = NSInsetRect(discR, side * 0.34, side * 0.34);
        [[NSColor colorWithCalibratedWhite: 0.72 alpha: 0.9] setFill];
        [[NSBezierPath bezierPathWithOvalInRect: hubR] fill];
        [[NSColor colorWithCalibratedWhite: 0.40 alpha: 1.0] setStroke];
        [[NSBezierPath bezierPathWithOvalInRect: hubR] stroke];
        NSRect holeR = NSInsetRect(discR, side * 0.42, side * 0.42);
        [[NSColor colorWithCalibratedRed: 0.29 green: 0.41 blue: 0.52 alpha: 1.0] setFill];
        [[NSBezierPath bezierPathWithOvalInRect: holeR] fill];
        [[NSColor colorWithCalibratedWhite: 0.28 alpha: 1.0] setStroke];
        [[NSBezierPath bezierPathWithOvalInRect: holeR] stroke];
        return;
    }
    if ([kind isEqualToString: @"disk"] || [kind isEqualToString: @"share"]) {
        /* 3D Platinum Disk / Share */
        [[NSColor colorWithCalibratedWhite: 0.0 alpha: 0.22] set];
        NSRectFillUsingOperation(NSMakeRect(ox + 8, oy + 4, 36, 26), NSCompositeSourceOver);
        [[NSColor colorWithCalibratedRed: 0.88 green: 0.90 blue: 0.94 alpha: 1.0] set];
        NSRectFill(NSMakeRect(ox + 6, oy + 6, 36, 26));
        [[NSColor whiteColor] set];
        NSRectFill(NSMakeRect(ox + 7, oy + 29, 34, 2));
        [[NSColor colorWithCalibratedRed: 0.72 green: 0.75 blue: 0.80 alpha: 1.0] set];
        NSRectFill(NSMakeRect(ox + 6, oy + 6, 36, 5));
        [[NSColor colorWithCalibratedRed: 0.22 green: 0.24 blue: 0.30 alpha: 1.0] set];
        NSFrameRect(NSMakeRect(ox + 6, oy + 6, 36, 26));
        if ([kind isEqualToString: @"share"]) {
            [[NSColor colorWithCalibratedRed: 0.24 green: 0.56 blue: 0.86 alpha: 1.0] set];
        } else {
            [[NSColor colorWithCalibratedRed: 0.28 green: 0.34 blue: 0.42 alpha: 1.0] set];
        }
        NSRectFill(NSMakeRect(ox + 10, oy + 14, 28, 4));
        [[NSColor colorWithCalibratedRed: 0.25 green: 0.78 blue: 0.36 alpha: 1.0] set];
        NSRectFill(NSMakeRect(ox + 35, oy + 9, 4, 3));
    } else if ([kind isEqualToString: @"trash"]) {
        [[NSColor colorWithCalibratedWhite: 0.0 alpha: 0.22] set];
        NSRectFillUsingOperation(NSMakeRect(ox + 14, oy + 2, 24, 26), NSCompositeSourceOver);
        [[NSColor colorWithCalibratedRed: 0.80 green: 0.82 blue: 0.86 alpha: 1.0] set];
        NSRectFill(NSMakeRect(ox + 12, oy + 4, 24, 25));
        [[NSColor colorWithCalibratedRed: 0.92 green: 0.94 blue: 0.97 alpha: 1.0] set];
        NSRectFill(NSMakeRect(ox + 13, oy + 5, 6, 23));
        [[NSColor colorWithCalibratedRed: 0.22 green: 0.24 blue: 0.30 alpha: 1.0] set];
        NSFrameRect(NSMakeRect(ox + 12, oy + 4, 24, 25));
        NSRectFill(NSMakeRect(ox + 9, oy + 29, 30, 4));
        NSRectFill(NSMakeRect(ox + 19, oy + 33, 10, 3));
        NSRectFill(NSMakeRect(ox + 17, oy + 8, 2, 17));
        NSRectFill(NSMakeRect(ox + 23, oy + 8, 2, 17));
        NSRectFill(NSMakeRect(ox + 29, oy + 8, 2, 17));
    } else if ([kind isEqualToString: @"file"]) {
        NSString *ext = path ? [[path pathExtension] lowercaseString] : @"";
        [[NSColor colorWithCalibratedWhite: 0.0 alpha: 0.22] set];
        NSRectFillUsingOperation(NSMakeRect(ox + 13, oy + 2, 24, 32), NSCompositeSourceOver);

        if ([ext isEqualToString: @"zip"] || [ext isEqualToString: @"gz"] ||
            [ext isEqualToString: @"tgz"] || [ext isEqualToString: @"bz2"] ||
            [ext isEqualToString: @"tar"]) {
            /* Arşiv paketi */
            [[NSColor colorWithCalibratedRed: 0.88 green: 0.72 blue: 0.42 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ox + 10, oy + 4, 28, 28));
            [[NSColor colorWithCalibratedRed: 0.46 green: 0.32 blue: 0.14 alpha: 1.0] set];
            NSFrameRect(NSMakeRect(ox + 10, oy + 4, 28, 28));
            NSRectFill(NSMakeRect(ox + 22, oy + 4, 4, 28));
            [[NSColor whiteColor] set];
            NSRectFill(NSMakeRect(ox + 23, oy + 8, 2, 4));
            NSRectFill(NSMakeRect(ox + 23, oy + 16, 2, 4));
            NSRectFill(NSMakeRect(ox + 23, oy + 24, 2, 4));
        } else {
            /* Köşesi kıvrık klasik Mac belge ikonu */
            [[NSColor whiteColor] set];
            NSRectFill(NSMakeRect(ox + 11, oy + 4, 24, 32));
            [[NSColor colorWithCalibratedRed: 0.85 green: 0.87 blue: 0.91 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ox + 28, oy + 29, 7, 7));
            [[NSColor colorWithCalibratedRed: 0.24 green: 0.26 blue: 0.32 alpha: 1.0] set];
            NSFrameRect(NSMakeRect(ox + 11, oy + 4, 24, 32));
            NSFrameRect(NSMakeRect(ox + 28, oy + 29, 7, 7));

            if ([ext isEqualToString: @"png"] || [ext isEqualToString: @"jpg"] ||
                [ext isEqualToString: @"jpeg"] || [ext isEqualToString: @"gif"] ||
                [ext isEqualToString: @"tiff"] || [ext isEqualToString: @"bmp"]) {
                /* Resim önizleme sembolü */
                [[NSColor colorWithCalibratedRed: 0.54 green: 0.78 blue: 0.96 alpha: 1.0] set];
                NSRectFill(NSMakeRect(ox + 14, oy + 10, 18, 16));
                [[NSColor colorWithCalibratedRed: 0.26 green: 0.62 blue: 0.34 alpha: 1.0] set];
                NSRectFill(NSMakeRect(ox + 14, oy + 10, 18, 6));
                [[NSColor colorWithCalibratedRed: 0.98 green: 0.82 blue: 0.24 alpha: 1.0] set];
                NSRectFill(NSMakeRect(ox + 26, oy + 20, 4, 4));
                [[NSColor colorWithCalibratedRed: 0.25 green: 0.35 blue: 0.50 alpha: 1.0] set];
                NSFrameRect(NSMakeRect(ox + 14, oy + 10, 18, 16));
            } else if ([ext isEqualToString: @"html"] || [ext isEqualToString: @"htm"]) {
                [[NSColor colorWithCalibratedRed: 0.20 green: 0.48 blue: 0.86 alpha: 1.0] set];
                NSRectFill(NSMakeRect(ox + 16, oy + 12, 14, 14));
                [[NSColor whiteColor] set];
                NSRectFill(NSMakeRect(ox + 18, oy + 18, 10, 2));
                NSRectFill(NSMakeRect(ox + 22, oy + 14, 2, 10));
            } else {
                [[NSColor colorWithCalibratedRed: 0.42 green: 0.52 blue: 0.68 alpha: 1.0] set];
                NSRectFill(NSMakeRect(ox + 15, oy + 24, 11, 2));
                [[NSColor colorWithCalibratedRed: 0.68 green: 0.72 blue: 0.78 alpha: 1.0] set];
                NSRectFill(NSMakeRect(ox + 15, oy + 19, 16, 2));
                NSRectFill(NSMakeRect(ox + 15, oy + 14, 16, 2));
                NSRectFill(NSMakeRect(ox + 15, oy + 9, 12, 2));
            }
        }
    } else {
        /* 3D Platinum Folder / Home */
        [[NSColor colorWithCalibratedWhite: 0.0 alpha: 0.22] set];
        NSRectFillUsingOperation(NSMakeRect(ox + 8, oy + 4, 36, 24), NSCompositeSourceOver);
        [[NSColor colorWithCalibratedRed: 0.42 green: 0.65 blue: 0.90 alpha: 1.0] set];
        NSRectFill(NSMakeRect(ox + 6, oy + 6, 36, 24));
        NSRectFill(NSMakeRect(ox + 6, oy + 30, 16, 5));
        [[NSColor colorWithCalibratedRed: 0.66 green: 0.82 blue: 0.98 alpha: 1.0] set];
        NSRectFill(NSMakeRect(ox + 7, oy + 27, 34, 2));
        [[NSColor colorWithCalibratedRed: 0.16 green: 0.28 blue: 0.46 alpha: 1.0] set];
        NSFrameRect(NSMakeRect(ox + 6, oy + 6, 36, 24));
        if ([kind isEqualToString: @"home"]) {
            [[NSColor whiteColor] set];
            NSRectFill(NSMakeRect(ox + 19, oy + 11, 10, 8));
            NSRectFill(NSMakeRect(ox + 17, oy + 19, 14, 3));
        }
    }
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [(bgColor ? bgColor : [NSColor colorWithCalibratedRed: 0.29 green: 0.41 blue: 0.52 alpha: 1.0]) set];
    NSRectFill(b);

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *wpMode = [ud stringForKey: @"PuntaWallpaperMode"];
    if ([wpMode isEqualToString: @"image"]) {
        NSString *imgPath = [ud stringForKey: @"PuntaWallpaperImage"];
        NSString *wpFit = [ud stringForKey: @"PuntaWallpaperFit"];
        if (!wpFit || [wpFit length] == 0) wpFit = @"fill";
        if (imgPath) {
            if (!cachedWpImg || !cachedWpPath || ![cachedWpPath isEqualToString: imgPath]) {
                ASSIGN(cachedWpPath, imgPath);
                DESTROY(cachedWpImg);
                cachedWpImg = [[NSImage alloc] initWithContentsOfFile: imgPath];
                if (cachedWpImg) [cachedWpImg setCacheMode: NSImageCacheNever];
            }
            NSImage *wpImg = cachedWpImg;
            if (wpImg) {
                NSSize isz = [wpImg size];
                if (isz.width <= 0 || isz.height <= 0 || [wpFit isEqualToString: @"stretch"]) {
                    NSRect clipD = NSIntersectionRect(b, dirtyRect);
                    if (isz.width > 0 && isz.height > 0 && !NSIsEmptyRect(clipD)) {
                        CGFloat sx = isz.width / b.size.width, sy = isz.height / b.size.height;
                        NSRect srcR = NSMakeRect(clipD.origin.x * sx, clipD.origin.y * sy,
                                                 clipD.size.width * sx, clipD.size.height * sy);
                        [wpImg drawInRect: clipD fromRect: srcR operation: NSCompositeSourceOver fraction: 1.0];
                    } else {
                        [wpImg drawInRect: b fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
                    }
                } else if ([wpFit isEqualToString: @"tile"]) {
                    CGFloat tx, ty;
                    for (ty = 0; ty < b.size.height; ty += isz.height) {
                        for (tx = 0; tx < b.size.width; tx += isz.width) {
                            [wpImg drawInRect: NSMakeRect(tx, ty, isz.width, isz.height)
                                     fromRect: NSZeroRect
                                    operation: NSCompositeSourceOver
                                     fraction: 1.0];
                        }
                    }
                } else if ([wpFit isEqualToString: @"center"]) {
                    NSRect dst = NSMakeRect(b.origin.x + (b.size.width - isz.width) * 0.5,
                                            b.origin.y + (b.size.height - isz.height) * 0.5,
                                            isz.width, isz.height);
                    [NSGraphicsContext saveGraphicsState];
                    NSRectClip(b);
                    [wpImg drawInRect: dst fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
                    [NSGraphicsContext restoreGraphicsState];
                } else if ([wpFit isEqualToString: @"fit"]) {
                    CGFloat sc = (b.size.width / isz.width < b.size.height / isz.height)
                                 ? (b.size.width / isz.width) : (b.size.height / isz.height);
                    CGFloat dw = isz.width * sc, dh = isz.height * sc;
                    NSRect dst = NSMakeRect(b.origin.x + (b.size.width - dw) * 0.5,
                                            b.origin.y + (b.size.height - dh) * 0.5,
                                            dw, dh);
                    [wpImg drawInRect: dst fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
                } else { /* fill */
                    CGFloat sc = (b.size.width / isz.width > b.size.height / isz.height)
                                 ? (b.size.width / isz.width) : (b.size.height / isz.height);
                    CGFloat dw = isz.width * sc, dh = isz.height * sc;
                    CGFloat ox = b.origin.x + (b.size.width - dw) * 0.5;
                    CGFloat oy = b.origin.y + (b.size.height - dh) * 0.5;
                    NSRect clipD = NSIntersectionRect(b, dirtyRect);
                    if (!NSIsEmptyRect(clipD)) {
                        NSRect srcR = NSMakeRect((clipD.origin.x - ox) / sc, (clipD.origin.y - oy) / sc,
                                                 clipD.size.width / sc, clipD.size.height / sc);
                        [wpImg drawInRect: clipD fromRect: srcR operation: NSCompositeSourceOver fraction: 1.0];
                    }
                }
            }
        }
    } else if ([wpMode isEqualToString: @"dots"]) {
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.14] set];
        CGFloat dx, dy;
        for (dy = 0; dy < b.size.height; dy += 8.0) {
            for (dx = 0; dx < b.size.width; dx += 8.0) {
                NSRectFill(NSMakeRect(dx, dy, 1.5, 1.5));
            }
        }
    } else if ([wpMode isEqualToString: @"grid"]) {
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.10] set];
        CGFloat gx, gy;
        for (gx = 0; gx < b.size.width; gx += 24.0) NSRectFill(NSMakeRect(gx, 0, 1.0, b.size.height));
        for (gy = 0; gy < b.size.height; gy += 24.0) NSRectFill(NSMakeRect(0, gy, b.size.width, 1.0));
    } else if ([wpMode isEqualToString: @"stripes"]) {
        [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.08] set];
        CGFloat sy;
        for (sy = 0; sy < b.size.height; sy += 6.0) NSRectFill(NSMakeRect(0, sy, b.size.width, 2.0));
    } else if ([wpMode isEqualToString: @"custom"]) {
        NSString *patCols = [ud stringForKey: @"PuntaCustomPatternColors"];
        NSString *pat = [ud stringForKey: @"PuntaCustomPattern"];
        if (!pat || [pat length] < 64) {
            pat = @"1000100001010101001000100101010110001000010101010010001001010101";
        }
        NSArray *colParts = (patCols && [patCols length] > 0) ? [patCols componentsSeparatedByString: @","] : nil;
        int row, col;
        for (row = 0; row < 8; row++) {
            for (col = 0; col < 8; col++) {
                int idx = row * 8 + col;
                NSColor *cellColor = nil;
                NSString *hx = (colParts && idx < (int)[colParts count]) ? [colParts objectAtIndex: (NSUInteger)idx] : nil;
                if (hx && [hx hasPrefix: @"#"] && [hx length] == 7) {
                    unsigned int ri = 0, gi = 0, bi = 0;
                    if (sscanf([hx UTF8String] + 1, "%02x%02x%02x", &ri, &gi, &bi) == 3) {
                        cellColor = [NSColor colorWithCalibratedRed: ri / 255.0 green: gi / 255.0 blue: bi / 255.0 alpha: 1.0];
                    }
                } else if (!colParts && [pat characterAtIndex: (NSUInteger)idx] == '1') {
                    cellColor = [NSColor colorWithCalibratedWhite: 1.0 alpha: 0.16];
                }
                if (cellColor) {
                    [cellColor set];
                    CGFloat ty, tx;
                    for (ty = row * 2.0; ty < b.size.height; ty += 16.0) {
                        for (tx = col * 2.0; tx < b.size.width; tx += 16.0) {
                            NSRectFill(NSMakeRect(tx, ty, 2.0, 2.0));
                        }
                    }
                }
            }
        }
    }

    CGFloat cellW = 96.0, cellH = 112.0;
    NSRect pr = puntaLiveScreenFrame();
    CGFloat startX = NSMaxX(pr) - cellW - 18.0;
    CGFloat startY = NSMaxY(pr) - 46.0 - cellH;
    if (startX < 12.0 || startX > b.size.width - cellW) startX = b.size.width - cellW - 18.0;
    if (startY < 76.0 || startY > b.size.height - cellH) startY = b.size.height - 46.0 - cellH;
    CGFloat x = startX, y = startY;
    NSDictionary *savedPos = [[NSUserDefaults standardUserDefaults] dictionaryForKey: @"PuntaDesktopIconPositions"];

    NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 10.5], NSFontAttributeName,
        [NSColor whiteColor], NSForegroundColorAttributeName,
        nil];

    NSUInteger i;
    for (i = 0; i < [deskItems count]; i++) {
        NSMutableDictionary *it = [deskItems objectAtIndex: i];
        NSValue *customVal = [it objectForKey: @"customRect"];
        NSRect cell;
        if (customVal) {
            cell = [customVal rectValue];
        } else {
            NSString *posStr = [savedPos objectForKey: [it objectForKey: @"title"]];
            CGFloat px = x, py = y;
            if (posStr) {
                float sx = 0, sy = 0;
                if (sscanf([posStr UTF8String], "%f,%f", &sx, &sy) == 2) {
                    if (sx >= 0.0f && sx <= (float)(b.size.width - cellW) &&
                        sy >= 76.0f && sy <= (float)(b.size.height - cellH)) {
                        px = (CGFloat)sx;
                        py = (CGFloat)sy;
                    }
                }
            }
            cell = NSMakeRect(px, py, cellW, cellH);
        }
        [it setObject: [NSValue valueWithRect: cell] forKey: @"rect"];

        if (NSIntersectsRect(cell, dirtyRect)) {
            if ((NSInteger)i == selectedIdx || [selectedIndices containsIndex: i]) {
                [[NSColor colorWithCalibratedRed: 0.12 green: 0.25 blue: 0.45 alpha: 0.55] set];
                NSRectFillUsingOperation(cell, NSCompositeSourceOver);
            } else if ((NSInteger)i == dropTargetIdx) {
                [puntaAccentColor(0.35) set];
                NSRectFillUsingOperation(cell, NSCompositeSourceOver);
                [[NSColor colorWithCalibratedRed: 0.85 green: 0.94 blue: 1.0 alpha: 0.95] set];
                NSFrameRectWithWidth(cell, 2.0);
            }

            NSString *itemPath = [it objectForKey: @"path"];
            BOOL isCutItem = (gPuntaClipboardIsCut && gPuntaClipboardPaths && itemPath &&
                              [gPuntaClipboardPaths containsObject: itemPath]);

            [self drawIconKind: [it objectForKey: @"kind"]
                          path: itemPath
                        inRect: NSMakeRect(cell.origin.x + (cellW - 64.0) / 2.0, cell.origin.y + 42.0, 64.0, 64.0)];

            if (isCutItem) {
                [[NSColor colorWithCalibratedWhite: 0.25 alpha: 0.45] set];
                NSRectFillUsingOperation(NSMakeRect(cell.origin.x + (cellW - 64.0) / 2.0, cell.origin.y + 42.0, 64.0, 64.0),
                                         NSCompositeSourceOver);
            }

            NSString *title = [it objectForKey: @"title"];
            puntaDrawWrappedLabel(title, NSMakeRect(cell.origin.x + 2.0, cell.origin.y + 2.0, cellW - 4.0, 38.0), attrs, 12.5, NO);
        }

        y -= (cellH + 8.0);
        if (y < 76.0) {
            y = startY;
            x -= (cellW + 12.0);
        }
    }

    if (isMarquee) {
        CGFloat mx = marqueeStart.x < marqueeCur.x ? marqueeStart.x : marqueeCur.x;
        CGFloat my = marqueeStart.y < marqueeCur.y ? marqueeStart.y : marqueeCur.y;
        CGFloat mw = fabs(marqueeCur.x - marqueeStart.x);
        CGFloat mh = fabs(marqueeCur.y - marqueeStart.y);
        NSRect mr = NSMakeRect(mx, my, mw, mh);
        [puntaAccentColor(0.22) set];
        NSRectFillUsingOperation(mr, NSCompositeSourceOver);
        [[NSColor colorWithCalibratedRed: 0.75 green: 0.88 blue: 1.0 alpha: 0.90] set];
        NSFrameRect(mr);
    }
}

- (NSInteger) itemIndexAtPoint: (NSPoint)pt
{
    NSUInteger i;
    for (i = 0; i < [deskItems count]; i++) {
        NSRect r = [[[deskItems objectAtIndex: i] objectForKey: @"rect"] rectValue];
        if (NSPointInRect(pt, r)) return (NSInteger)i;
    }
    return -1;
}

- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }

static void closePuntaMenusDirect(void)
{
    @try {
        id proxy = [NSConnection
            rootProxyForConnectionWithRegisteredName: Punta_MENU_SERVER_NAME
                                                host: @""
                                     usingNameServer: [NSMessagePortNameServer sharedInstance]];
        if (proxy) {
            [proxy setProtocolForProxy: @protocol(PuntaMenuServerProtocol)];
            [proxy closeMenus];
        }
    } @catch (NSException *ex) {
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaCloseAllMenus"
                      object: @"PuntaDesktop"];
    closePuntaMenusDirect();
    gPuntaDesktopFocused = YES;
    puntaActivateX11Window([self window]);
    [[self window] makeKeyWindow];
    [[self window] makeFirstResponder: self];
    [[self window] orderBack: nil];
    id theme = [GSTheme theme];
    if ([theme respondsToSelector: @selector(exportCurrentMenu)]) {
        [theme performSelector: @selector(exportCurrentMenu)];
    }

    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSRect dirtyDown = NSZeroRect;
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        dirtyDown = [[[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"rect"] rectValue];
    }
    if ([selectedIndices count] > 0) {
        NSUInteger si = [selectedIndices firstIndex];
        while (si != NSNotFound) {
            if (si < [deskItems count]) {
                NSRect sr = [[[deskItems objectAtIndex: si] objectForKey: @"rect"] rectValue];
                dirtyDown = NSIsEmptyRect(dirtyDown) ? sr : NSUnionRect(dirtyDown, sr);
            }
            si = [selectedIndices indexGreaterThanIndex: si];
        }
    }

    selectedIdx = [self itemIndexAtPoint: pt];
    isDraggingIcon = NO;
    isMarquee = NO;
    if (selectedIdx >= 0) {
        if ([ev modifierFlags] & NSShiftKeyMask) {
            [selectedIndices addIndex: (NSUInteger)selectedIdx];
            pendingSingleSelect = NO;
        } else if ([selectedIndices containsIndex: (NSUInteger)selectedIdx] && [selectedIndices count] > 1) {
            pendingSingleSelect = YES;
        } else {
            [selectedIndices removeAllIndexes];
            [selectedIndices addIndex: (NSUInteger)selectedIdx];
            pendingSingleSelect = NO;
        }
        NSRect r = [[[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"rect"] rectValue];
        dirtyDown = NSIsEmptyRect(dirtyDown) ? r : NSUnionRect(dirtyDown, r);
        dragOffset = NSMakePoint(pt.x - r.origin.x, pt.y - r.origin.y);
    } else {
        [selectedIndices removeAllIndexes];
        pendingSingleSelect = NO;
        isMarquee = YES;
        marqueeStart = pt;
        marqueeCur = pt;
    }
    if (!NSIsEmptyRect(dirtyDown)) {
        [self setNeedsDisplayInRect: NSInsetRect(dirtyDown, -4.0, -4.0)];
    }

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    BOOL isDbl = ([ev clickCount] >= 2) ||
                 (selectedIdx >= 0 && selectedIdx == lastClickIdx && (now - lastClickTime) < puntaDoubleClickInterval());
    lastClickIdx = selectedIdx;
    lastClickTime = now;

    if (isDbl && selectedIdx >= 0) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (delegate) [delegate desktopOpenPath: p];
    }
}

- (void) mouseDragged: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    if (isMarquee) {
        if (fabs(pt.x - marqueeCur.x) < 3.0 && fabs(pt.y - marqueeCur.y) < 3.0) return;
        CGFloat omx = marqueeStart.x < marqueeCur.x ? marqueeStart.x : marqueeCur.x;
        CGFloat omy = marqueeStart.y < marqueeCur.y ? marqueeStart.y : marqueeCur.y;
        NSRect oldMr = NSMakeRect(omx, omy, fabs(marqueeCur.x - marqueeStart.x), fabs(marqueeCur.y - marqueeStart.y));
        marqueeCur = pt;
        CGFloat mx = marqueeStart.x < marqueeCur.x ? marqueeStart.x : marqueeCur.x;
        CGFloat my = marqueeStart.y < marqueeCur.y ? marqueeStart.y : marqueeCur.y;
        NSRect mr = NSMakeRect(mx, my, fabs(marqueeCur.x - marqueeStart.x), fabs(marqueeCur.y - marqueeStart.y));
        [selectedIndices removeAllIndexes];
        selectedIdx = -1;
        NSUInteger i;
        NSRect dirty = NSInsetRect(NSUnionRect(oldMr, mr), -6.0, -6.0);
        for (i = 0; i < [deskItems count]; i++) {
            NSRect ir = [[[deskItems objectAtIndex: i] objectForKey: @"rect"] rectValue];
            if (NSIntersectsRect(mr, ir)) {
                [selectedIndices addIndex: i];
                if (selectedIdx < 0) selectedIdx = (NSInteger)i;
                dirty = NSUnionRect(dirty, NSInsetRect(ir, -4.0, -4.0));
            } else if (NSIntersectsRect(oldMr, ir)) {
                dirty = NSUnionRect(dirty, NSInsetRect(ir, -4.0, -4.0));
            }
        }
        [self setNeedsDisplayInRect: dirty];
        return;
    }
    if (selectedIdx < 0 || selectedIdx >= (NSInteger)[deskItems count]) return;
    isDraggingIcon = YES;
    NSMutableDictionary *it = [deskItems objectAtIndex: (NSUInteger)selectedIdx];
    NSString *dragKind = [it objectForKey: @"kind"];
    PuntaRootDropPoint dropPt = puntaRootDropPointFromEvent(ev);
    NSPoint sp = dropPt.cocoaPt;

    BOOL isDisk = (([dragKind isEqualToString: @"disk"] || [dragKind isEqualToString: @"share"]) &&
                   ![[it objectForKey: @"path"] isEqualToString: @"/"]);
    BOOL overExternal = puntaHasExternalDropTargetAtRootPoint(dropPt);
    if (!overExternal && ([dragKind isEqualToString: @"file"] || [dragKind isEqualToString: @"folder"])) {
        if (puntaFindInProcessDirectoryWindowAtRootPoint(dropPt, [self window]) != nil) {
            overExternal = YES;
        }
    }

    if (overExternal) {
        NSDictionary *ghostEntry = [NSDictionary dictionaryWithObjectsAndKeys:
            ([it objectForKey: @"title"] ?: @""), @"name",
            ([it objectForKey: @"path"] ?: @""), @"fullPath",
            [NSNumber numberWithBool: ([dragKind isEqualToString: @"folder"] || isDisk)], @"isDir",
            nil];
        puntaUpdateDragGhost(ghostEntry, sp);
        dropTargetIdx = -1;
        [self setNeedsDisplay: YES];
        return;
    }

    puntaHideDragGhost();
    NSRect b = [self bounds];
    CGFloat nx = pt.x - dragOffset.x;
    CGFloat ny = pt.y - dragOffset.y;
    if (nx < 4.0) nx = 4.0;
    if (ny < 4.0) ny = 4.0;
    if (nx > b.size.width - 86.0) nx = b.size.width - 86.0;
    if (ny > b.size.height - 102.0) ny = b.size.height - 102.0;

    NSRect oldR = [[it objectForKey: @"rect"] rectValue];
    CGFloat dx = nx - oldR.origin.x;
    CGFloat dy = ny - oldR.origin.y;
    if (fabs(dx) < 2.0 && fabs(dy) < 2.0) return;
    NSRect dirty = oldR;
    if ([selectedIndices count] > 1 && [selectedIndices containsIndex: (NSUInteger)selectedIdx]) {
        /* Grup sınırlarını koru ki alt/yan kenara gelince ikonlar iç içe geçmesin */
        CGFloat minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
        NSUInteger si = [selectedIndices firstIndex];
        while (si != NSNotFound) {
            NSRect sr = [[[deskItems objectAtIndex: si] objectForKey: @"rect"] rectValue];
            if (sr.origin.x < minX) minX = sr.origin.x;
            if (sr.origin.y < minY) minY = sr.origin.y;
            if (sr.origin.x > maxX) maxX = sr.origin.x;
            if (sr.origin.y > maxY) maxY = sr.origin.y;
            si = [selectedIndices indexGreaterThanIndex: si];
        }
        if (minX + dx < 4.0) dx = 4.0 - minX;
        if (minY + dy < 76.0) dy = 76.0 - minY;
        if (maxX + dx > b.size.width - 86.0) dx = (b.size.width - 86.0) - maxX;
        if (maxY + dy > b.size.height - 102.0) dy = (b.size.height - 102.0) - maxY;

        si = [selectedIndices firstIndex];
        while (si != NSNotFound) {
            NSMutableDictionary *sit = [deskItems objectAtIndex: si];
            NSRect sr = [[sit objectForKey: @"rect"] rectValue];
            dirty = NSUnionRect(dirty, sr);
            NSRect nr = NSMakeRect(sr.origin.x + dx, sr.origin.y + dy, 88.0, 96.0);
            [sit setObject: [NSValue valueWithRect: nr] forKey: @"customRect"];
            dirty = NSUnionRect(dirty, nr);
            si = [selectedIndices indexGreaterThanIndex: si];
        }
    } else {
        if (ny < 76.0) ny = 76.0;
        NSRect nr = NSMakeRect(nx, ny, 88.0, 96.0);
        [it setObject: [NSValue valueWithRect: nr] forKey: @"customRect"];
        dirty = NSUnionRect(dirty, nr);
    }

    NSInteger prevDrop = dropTargetIdx;
    dropTargetIdx = -1;
    if ([dragKind isEqualToString: @"file"] || [dragKind isEqualToString: @"folder"] || isDisk) {
        NSUInteger di;
        for (di = 0; di < [deskItems count]; di++) {
            if ((NSInteger)di == selectedIdx || [selectedIndices containsIndex: di]) continue;
            NSDictionary *tIt = [deskItems objectAtIndex: di];
            NSRect tr = [[tIt objectForKey: @"rect"] rectValue];
            if (!NSPointInRect(pt, tr)) continue;
            NSString *tk = [tIt objectForKey: @"kind"];
            NSString *tp = [tIt objectForKey: @"path"];
            if ([tk isEqualToString: @"trash"] ||
                (!isDisk && ([tk isEqualToString: @"folder"] || [tk isEqualToString: @"home"] ||
                             [tk isEqualToString: @"share"] || [tk isEqualToString: @"disk"] ||
                             [tp hasSuffix: @".app"]))) {
                dropTargetIdx = (NSInteger)di;
                break;
            }
        }
    }
    if (prevDrop >= 0 && prevDrop < (NSInteger)[deskItems count]) {
        dirty = NSUnionRect(dirty, [[[deskItems objectAtIndex: (NSUInteger)prevDrop] objectForKey: @"rect"] rectValue]);
    }
    if (dropTargetIdx >= 0 && dropTargetIdx < (NSInteger)[deskItems count]) {
        dirty = NSUnionRect(dirty, [[[deskItems objectAtIndex: (NSUInteger)dropTargetIdx] objectForKey: @"rect"] rectValue]);
    }
    [self setNeedsDisplayInRect: NSInsetRect(dirty, -6.0, -6.0)];
}

- (NSString *) selectedPath
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        return [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
    }
    return nil;
}

- (void) setDropTargetIndex: (NSInteger)idx
{
    if (dropTargetIdx != idx) {
        dropTargetIdx = idx;
        [self setNeedsDisplay: YES];
    }
}

- (NSInteger) dropTargetIndexForScreenPoint: (NSPoint)sp
{
    NSPoint winPt = [[self window] convertScreenToBase: sp];
    NSPoint dp = [self convertPoint: winPt fromView: nil];
    NSUInteger di;
    for (di = 0; di < [deskItems count]; di++) {
        NSDictionary *tIt = [deskItems objectAtIndex: di];
        NSRect tr = [[tIt objectForKey: @"rect"] rectValue];
        if (!NSPointInRect(dp, tr)) continue;
        NSString *tk = [tIt objectForKey: @"kind"];
        NSString *tp = [tIt objectForKey: @"path"];
        if ([tk isEqualToString: @"trash"] || [tk isEqualToString: @"folder"] ||
            [tk isEqualToString: @"home"] || [tk isEqualToString: @"share"] ||
            [tk isEqualToString: @"disk"] || [tp hasSuffix: @".app"]) {
            return (NSInteger)di;
        }
    }
    return -1;
}

- (BOOL) handleExternalDropOfPaths: (NSArray *)paths atScreenPoint: (NSPoint)sp withMode: (PuntaTransferMode)tMode
{
    if (!paths || [paths count] == 0) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    /* Hit-test ONCE before any reloadDesktopItems clears item rects */
    NSInteger idx = [self dropTargetIndexForScreenPoint: sp];
    if (idx >= 0 && idx < (NSInteger)[deskItems count]) {
        NSDictionary *targetIt = [deskItems objectAtIndex: (NSUInteger)idx];
        NSString *tKind = [targetIt objectForKey: @"kind"];
        NSString *tPath = [targetIt objectForKey: @"path"];
        if ([tKind isEqualToString: @"trash"]) {
            NSUInteger moved = 0;
            NSMutableArray *failed = [NSMutableArray array];
            NSUInteger pi;
            for (pi = 0; pi < [paths count]; pi++) {
                NSString *spth = [paths objectAtIndex: pi];
                if (puntaMoveToTrashPath(spth)) {
                    moved++;
                } else {
                    [failed addObject: (spth ? [spth lastPathComponent] : @"?")];
                }
            }
            if (moved > 0) [self reloadDesktopItems];
            if ([failed count] > 0) {
                puntaReportPartialDropFailure(moved, [paths count], failed);
            }
            return YES; /* Target matched: never fall through to Desktop folder */
        } else if ([tPath hasSuffix: @".app"]) {
            puntaDeliverDropToApp(tPath, nil, paths);
            return YES;
        } else if ([tKind isEqualToString: @"folder"] || [tKind isEqualToString: @"home"] ||
                   [tKind isEqualToString: @"share"] || [tKind isEqualToString: @"disk"]) {
            BOOL isDir = NO;
            if (tPath && [fm fileExistsAtPath: tPath isDirectory: &isDir] && isDir) {
                BOOL didCopy = NO;
                if (puntaTransferPathsToDirWithMode(paths, tPath, tMode, &didCopy)) {
                    [self reloadDesktopItems];
                    return YES;
                }
            }
            return YES; /* Target matched: lock target */
        }
    }
    NSString *deskDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"];
    BOOL didCopy = NO;
    if (puntaTransferPathsToDirWithMode(paths, deskDir, tMode, &didCopy)) {
        [self reloadDesktopItems];
        return YES;
    }
    return NO;
}

- (BOOL) handleExternalDropOfPaths: (NSArray *)paths atScreenPoint: (NSPoint)sp
{
    return [self handleExternalDropOfPaths: paths atScreenPoint: sp withMode: PuntaTransferDefault];
}

- (BOOL) handleExternalDropOfPath: (NSString *)src atScreenPoint: (NSPoint)sp
{
    if (!src) return NO;
    return [self handleExternalDropOfPaths: [NSArray arrayWithObject: src] atScreenPoint: sp withMode: PuntaTransferDefault];
}

- (void) mouseUp: (NSEvent *)ev
{
    dropTargetIdx = -1;
    if (isMarquee) {
        isMarquee = NO;
        [self setNeedsDisplay: YES];
        return;
    }
    if (!isDraggingIcon || selectedIdx < 0 || selectedIdx >= (NSInteger)[deskItems count]) {
        puntaHideDragGhost();
        if (!isDraggingIcon && pendingSingleSelect && selectedIdx >= 0) {
            [selectedIndices removeAllIndexes];
            [selectedIndices addIndex: (NSUInteger)selectedIdx];
            [self setNeedsDisplay: YES];
        }
        pendingSingleSelect = NO;
        return;
    }
    pendingSingleSelect = NO;
    puntaHideDragGhost();
    isDraggingIcon = NO;
    NSMutableDictionary *it = [deskItems objectAtIndex: (NSUInteger)selectedIdx];
    NSString *kind = [it objectForKey: @"kind"];
    NSString *src = [it objectForKey: @"path"];
    PuntaRootDropPoint dropPt = puntaRootDropPointFromEvent(ev);

    BOOL isDisk = (([kind isEqualToString: @"disk"] || [kind isEqualToString: @"share"]) &&
                   src && ![src isEqualToString: @"/"]);

    if (([kind isEqualToString: @"file"] || [kind isEqualToString: @"folder"] || isDisk) && src) {
        NSFileManager *fm = [NSFileManager defaultManager];

        NSMutableArray *dragPaths = [NSMutableArray array];
        if (!isDisk && [selectedIndices count] > 0 && [selectedIndices containsIndex: (NSUInteger)selectedIdx]) {
            NSUInteger si = [selectedIndices firstIndex];
            while (si != NSNotFound) {
                NSDictionary *sit = [deskItems objectAtIndex: si];
                NSString *sk = [sit objectForKey: @"kind"];
                NSString *spth = [sit objectForKey: @"path"];
                if (spth && ([sk isEqualToString: @"file"] || [sk isEqualToString: @"folder"])) {
                    [dragPaths addObject: spth];
                }
                si = [selectedIndices indexGreaterThanIndex: si];
            }
        }
        if ([dragPaths count] == 0) [dragPaths addObject: src];

        /* 0. Dock (Çöp / Uygulama / Pin) üzerine bırakıldı mı? (P45-01 / P47-05: tek dondurulmuş olay noktası!) */
        PuntaDropOutcome dockOut = puntaHandleDockDropAtRootPoint(dragPaths, isDisk, dropPt, puntaEjectMountPath);
        if (dockOut != PuntaDropNoTarget) {
            if (dockOut == PuntaDropCompleted || dockOut == PuntaDropPartial) {
                [self reloadDesktopItems];
            }
            return;
        }

        /* 1. Önce Z-sırasına göre en üstteki harici uygulama penceresini kontrol et */
        if (!isDisk) {
            PuntaDropOutcome extOut = puntaHandleExternalAppDropAtRootPoint(dragPaths, dropPt);
            if (extOut != PuntaDropNoTarget) {
                if (extOut == PuntaDropCompleted || extOut == PuntaDropPartial) {
                    [self reloadDesktopItems];
                }
                return;
            }
        }

        /* 1.5. Açık Finder penceresine (USB disk / klasör penceresi) bırakıldı mı? */
        PuntaTransferMode tMode = puntaTransferModeFromEvent(ev);
        if (!isDisk) {
            NSWindow *fw = puntaFindInProcessDirectoryWindowAtRootPoint(dropPt, [self window]);
            if (fw) {
                id del = [fw delegate];
                NSString *dstDir = [del currentDirectoryPath];
                BOOL didCopy = NO;
                BOOL anyOk = puntaTransferPathsToDirWithMode(dragPaths, dstDir, tMode, &didCopy);
                if (anyOk) {
                    [del reloadCurrentDirectory];
                    [self reloadDesktopItems];
                }
                return; /* Locked to topmost Finder window; never fall through to desktop */
            }
        }

        /* 2. Masaüstündeki Çöp Kutusu, Klasör veya başka bir Diske bırakıldı mı? */
        NSPoint dp = [self convertPoint: [ev locationInWindow] fromView: nil];
        NSUInteger di;
        for (di = 0; di < [deskItems count]; di++) {
            if ((NSInteger)di == selectedIdx || [selectedIndices containsIndex: di]) continue;
            NSDictionary *targetIt = [deskItems objectAtIndex: di];
            NSRect tr = [[targetIt objectForKey: @"rect"] rectValue];
            if (!NSPointInRect(dp, tr)) continue;

            NSString *tKind = [targetIt objectForKey: @"kind"];
            NSString *tPath = [targetIt objectForKey: @"path"];
            if ([tKind isEqualToString: @"trash"]) {
                if (isDisk) {
                    if (puntaEjectMountPath(src)) {
                        [self reloadDesktopItems];
                    }
                    return;
                }
                NSUInteger moved = 0;
                NSMutableArray *failed = [NSMutableArray array];
                NSUInteger pi;
                for (pi = 0; pi < [dragPaths count]; pi++) {
                    NSString *spth = [dragPaths objectAtIndex: pi];
                    if (puntaMoveToTrashPath(spth)) {
                        moved++;
                    } else {
                        [failed addObject: (spth ? [spth lastPathComponent] : @"?")];
                    }
                }
                if (moved > 0) [self reloadDesktopItems];
                if ([failed count] > 0) {
                    puntaReportPartialDropFailure(moved, [dragPaths count], failed);
                }
                return;
            } else if (!isDisk && [tPath hasSuffix: @".app"]) {
                puntaDeliverDropToApp(tPath, nil, dragPaths);
                [self reloadDesktopItems];
                return;
            } else if (!isDisk && ([tKind isEqualToString: @"folder"] || [tKind isEqualToString: @"home"] ||
                       [tKind isEqualToString: @"share"] || [tKind isEqualToString: @"disk"])) {
                BOOL isDir = NO;
                if (tPath && [fm fileExistsAtPath: tPath isDirectory: &isDir] && isDir) {
                    BOOL didCopy = NO;
                    BOOL anyOk = puntaTransferPathsToDirWithMode(dragPaths, tPath, tMode, &didCopy);
                    BOOL lastDidCopy = didCopy || (tMode == PuntaTransferForceCopy);
                    if (anyOk) {
                        [self reloadDesktopItems];
                        [[NSDistributedNotificationCenter defaultCenter]
                            postNotificationName: @"PuntaShowNotification"
                                          object: nil
                                        userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                                            (lastDidCopy ? @"Copied" : @"Moved"), @"title",
                                            [NSString stringWithFormat: @"%@ -> %@", [src lastPathComponent], [targetIt objectForKey: @"title"]], @"message", nil]];
                    }
                }
                return;
            }
        }
    }

    NSRect r = [[it objectForKey: @"rect"] rectValue];
    if (r.origin.y < 76.0) {
        r.origin.y = 76.0;
        [it setObject: [NSValue valueWithRect: r] forKey: @"customRect"];
        [self setNeedsDisplay: YES];
    }
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *saved = [NSMutableDictionary dictionaryWithDictionary:
        ([ud dictionaryForKey: @"PuntaDesktopIconPositions"] ?: [NSDictionary dictionary])];
    if ([selectedIndices count] > 1 && [selectedIndices containsIndex: (NSUInteger)selectedIdx]) {
        NSUInteger si = [selectedIndices firstIndex];
        while (si != NSNotFound) {
            NSMutableDictionary *sit = [deskItems objectAtIndex: si];
            NSRect sr = [[sit objectForKey: @"rect"] rectValue];
            if (sr.origin.y < 76.0) {
                sr.origin.y = 76.0;
                [sit setObject: [NSValue valueWithRect: sr] forKey: @"customRect"];
            }
            [saved setObject: [NSString stringWithFormat: @"%.0f,%.0f", sr.origin.x, sr.origin.y]
                      forKey: [sit objectForKey: @"title"]];
            si = [selectedIndices indexGreaterThanIndex: si];
        }
    } else {
        [saved setObject: [NSString stringWithFormat: @"%.0f,%.0f", r.origin.x, r.origin.y]
                  forKey: [it objectForKey: @"title"]];
    }
    [ud setObject: saved forKey: @"PuntaDesktopIconPositions"];
    [ud synchronize];
    if (pendingReload) {
        pendingReload = NO;
        [self reloadDesktopItems];
    }
}

- (void) onCtxSnapToGrid: (id)sender
{
    NSUInteger i;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *saved = [NSMutableDictionary dictionaryWithDictionary:
        ([ud dictionaryForKey: @"PuntaDesktopIconPositions"] ?: [NSDictionary dictionary])];
    for (i = 0; i < [deskItems count]; i++) {
        NSMutableDictionary *it = [deskItems objectAtIndex: i];
        NSValue *cv = [it objectForKey: @"customRect"];
        if (cv) {
            NSRect r = [cv rectValue];
            CGFloat sx = roundf((float)r.origin.x / 94.0f) * 94.0f;
            CGFloat sy = roundf((float)r.origin.y / 84.0f) * 84.0f;
            if (sy < 76.0) sy = 76.0;
            [it setObject: [NSValue valueWithRect: NSMakeRect(sx, sy, 88.0, 96.0)] forKey: @"customRect"];
            [saved setObject: [NSString stringWithFormat: @"%.0f,%.0f", sx, sy]
                      forKey: [it objectForKey: @"title"]];
        }
    }
    [ud setObject: saved forKey: @"PuntaDesktopIconPositions"];
    [ud synchronize];
    [self setNeedsDisplay: YES];
}

- (void) onCtxSortByName: (id)sender
{
    [self onCtxCleanUp: nil];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool: YES forKey: @"PuntaDesktopSortedByName"];
    [ud synchronize];
    [deskItems sortUsingFunction: sortDesktopByTitle context: NULL];
    [self setNeedsDisplay: YES];
}

- (void) clampOffscreenIcons
{
    NSRect b = [self bounds];
    if (b.size.width < 120.0 || b.size.height < 160.0) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *saved = [NSMutableDictionary dictionaryWithDictionary:
        ([ud dictionaryForKey: @"PuntaDesktopIconPositions"] ?: [NSDictionary dictionary])];
    BOOL changed = NO;
    NSUInteger i;
    for (i = 0; i < [deskItems count]; i++) {
        NSMutableDictionary *it = [deskItems objectAtIndex: i];
        NSValue *cv = [it objectForKey: @"customRect"];
        if (!cv) continue;
        NSRect r = [cv rectValue];
        CGFloat maxX = b.size.width - 96.0;
        CGFloat maxY = b.size.height - 110.0;
        CGFloat nx = r.origin.x, ny = r.origin.y;
        if (nx > maxX) nx = maxX;
        if (nx < 8.0)  nx = 8.0;
        if (ny > maxY) ny = maxY;
        if (ny < 76.0) ny = 76.0;
        if (nx != r.origin.x || ny != r.origin.y) {
            r.origin.x = nx; r.origin.y = ny;
            [it setObject: [NSValue valueWithRect: r] forKey: @"customRect"];
            [saved setObject: [NSString stringWithFormat: @"%.0f,%.0f", nx, ny]
                      forKey: [it objectForKey: @"title"]];
            changed = YES;
        }
    }
    if (changed) {
        [ud setObject: saved forKey: @"PuntaDesktopIconPositions"];
        [ud synchronize];
        [self setNeedsDisplay: YES];
    }
}

- (void) onCtxCleanUp: (id)sender
{
    NSUInteger i;
    for (i = 0; i < [deskItems count]; i++) {
        [[deskItems objectAtIndex: i] removeObjectForKey: @"customRect"];
    }
    [[NSUserDefaults standardUserDefaults] removeObjectForKey: @"PuntaDesktopIconPositions"];
    [[NSUserDefaults standardUserDefaults] setBool: NO forKey: @"PuntaDesktopSortedByName"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self setNeedsDisplay: YES];
}

- (void) rightMouseDown: (NSEvent *)ev
{
    closePuntaMenusDirect();
    gPuntaDesktopFocused = YES;
    puntaActivateX11Window([self window]);
    [[self window] makeKeyWindow];
    [[self window] makeFirstResponder: self];
    [[self window] orderBack: nil];
    id theme = [GSTheme theme];
    if ([theme respondsToSelector: @selector(exportCurrentMenu)]) {
        [theme performSelector: @selector(exportCurrentMenu)];
    }
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    selectedIdx = [self itemIndexAtPoint: pt];
    if (selectedIdx < 0 || ![selectedIndices containsIndex: (NSUInteger)selectedIdx]) {
        [selectedIndices removeAllIndexes];
        if (selectedIdx >= 0) [selectedIndices addIndex: (NSUInteger)selectedIdx];
    }
    [self setNeedsDisplay: YES];

    NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Desktop"] autorelease];
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSDictionary *selItem = [deskItems objectAtIndex: (NSUInteger)selectedIdx];
        NSString *kind = [selItem objectForKey: @"kind"];
        NSString *path = [selItem objectForKey: @"path"];

        if ([kind isEqualToString: @"trash"]) {
            [[m addItemWithTitle: PUNTAL(@"Open Trash", @"Open Trash") action: @selector(onCtxOpenSelected:) keyEquivalent: @""] setTarget: self];
            [[m addItemWithTitle: PUNTAL(@"Get Info", @"Get Info") action: @selector(onCtxGetInfo:) keyEquivalent: @""] setTarget: self];
            BOOL hasTrash = ([puntaAllTrashItemPaths() count] > 0);
            [m setAutoenablesItems: NO];
            NSMenuItem *emi = [m addItemWithTitle: PUNTAL(@"Empty Trash", @"Empty Trash") action: (hasTrash ? @selector(onCtxEmptyTrash:) : NULL) keyEquivalent: @""];
            [emi setTarget: self];
            [emi setEnabled: hasTrash];
        } else if ([kind isEqualToString: @"disk"] || [kind isEqualToString: @"optical"] || [kind isEqualToString: @"share"]) {
            [[m addItemWithTitle: PUNTAL(@"Open", @"Open") action: @selector(onCtxOpenSelected:) keyEquivalent: @""] setTarget: self];
            [[m addItemWithTitle: PUNTAL(@"Get Info", @"Get Info") action: @selector(onCtxGetInfo:) keyEquivalent: @""] setTarget: self];
            if (![path isEqualToString: @"/"]) {
                [[m addItemWithTitle: PUNTAL(@"Unmount / Eject", @"Unmount / Eject") action: @selector(onCtxUnmount:) keyEquivalent: @""] setTarget: self];
            }
        } else if ([kind isEqualToString: @"home"] || puntaIsProtectedPath(path)) {
            [[m addItemWithTitle: PUNTAL(@"Open", @"Open") action: @selector(onCtxOpenSelected:) keyEquivalent: @""] setTarget: self];
            [[m addItemWithTitle: PUNTAL(@"Get Info", @"Get Info") action: @selector(onCtxGetInfo:) keyEquivalent: @""] setTarget: self];
        } else {
            [[m addItemWithTitle: PUNTAL(@"Open", @"Open") action: @selector(onCtxOpenSelected:) keyEquivalent: @""] setTarget: self];
            if (puntaIsBundlePackageName(path)) {
                [[m addItemWithTitle: PUNTAL(@"Show Package Contents", @"Show Package Contents") action: @selector(onCtxShowPackage:) keyEquivalent: @""] setTarget: self];
                if ([[path lowercaseString] hasSuffix: @".app"]) {
                    [[m addItemWithTitle: PUNTAL(@"Run as Administrator...", @"Run as Administrator...") action: @selector(onCtxRunAsRoot:) keyEquivalent: @""] setTarget: self];
                }
            } else if ([kind isEqualToString: @"file"]) {
                [[m addItemWithTitle: PUNTAL(@"Open With...", @"Open With...") action: @selector(onCtxOpenWith:) keyEquivalent: @""] setTarget: self];
            }
            [[m addItemWithTitle: PUNTAL(@"Get Info", @"Get Info") action: @selector(onCtxGetInfo:) keyEquivalent: @""] setTarget: self];
            [m addItem: [NSMenuItem separatorItem]];
            [[m addItemWithTitle: PUNTAL(@"Copy", @"Copy") action: @selector(onCtxCopy:) keyEquivalent: @""] setTarget: self];
            [[m addItemWithTitle: PUNTAL(@"Cut", @"Cut") action: @selector(onCtxCut:) keyEquivalent: @""] setTarget: self];
            [[m addItemWithTitle: PUNTAL(@"Duplicate", @"Duplicate") action: @selector(onCtxDuplicate:) keyEquivalent: @""] setTarget: self];
            [[m addItemWithTitle: PUNTAL(@"Make Symlink", @"Make Symlink") action: @selector(onCtxMakeSymlink:) keyEquivalent: @""] setTarget: self];
            [[m addItemWithTitle: PUNTAL(@"Rename...", @"Rename...") action: @selector(onCtxRename:) keyEquivalent: @""] setTarget: self];
            if ([kind isEqualToString: @"file"] && puntaIsArchivePath(path)) {
                [[m addItemWithTitle: PUNTAL(@"Extract Here", @"Extract Here") action: @selector(onCtxExtractHere:) keyEquivalent: @""] setTarget: self];
            }
            [[m addItemWithTitle: PUNTAL(@"Compress (.tar.gz)", @"Compress (.tar.gz)") action: @selector(onCtxCompress:) keyEquivalent: @""] setTarget: self];
            [m addItem: [NSMenuItem separatorItem]];
            [[m addItemWithTitle: PUNTAL(@"Move to Trash", @"Move to Trash") action: @selector(onCtxTrash:) keyEquivalent: @""] setTarget: self];
            [[m addItemWithTitle: PUNTAL(@"Delete Permanently...", @"Delete Permanently...") action: @selector(onCtxPermanentDelete:) keyEquivalent: @""] setTarget: self];
        }
    } else {
        [[m addItemWithTitle: PUNTAL(@"New Lighthouse Window", @"New Lighthouse Window") action: @selector(onCtxNewWin:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Open Terminal Here", @"Open Terminal Here") action: @selector(onCtxOpenTerminal:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"New Folder on Desktop", @"New Folder on Desktop") action: @selector(onCtxNewFolder:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Paste", @"Paste") action: @selector(onCtxPaste:) keyEquivalent: @""] setTarget: self];
        [m addItem: [NSMenuItem separatorItem]];
        [[m addItemWithTitle: PUNTAL(@"Clean Up Desktop", @"Clean Up Desktop") action: @selector(onCtxCleanUp:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Snap to Grid", @"Snap to Grid") action: @selector(onCtxSnapToGrid:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Sort by Name", @"Sort by Name") action: @selector(onCtxSortByName:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Refresh Desktop", @"Refresh Desktop") action: @selector(onCtxRefresh:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Change Desktop Background...", @"Change Desktop Background...") action: @selector(onCtxBg:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Desktop Preferences...", @"Desktop Preferences...") action: @selector(onCtxDesktopPrefs:) keyEquivalent: @""] setTarget: self];
    }
    [NSMenu popUpContextMenu: m withEvent: ev forView: self];
}

- (NSArray *) selectedDesktopPaths
{
    NSMutableArray *paths = [NSMutableArray array];
    if ([selectedIndices count] > 0) {
        NSUInteger si = [selectedIndices firstIndex];
        while (si != NSNotFound) {
            if (si < [deskItems count]) {
                NSString *p = [[deskItems objectAtIndex: si] objectForKey: @"path"];
                NSString *k = [[deskItems objectAtIndex: si] objectForKey: @"kind"];
                if (p && !puntaIsProtectedPath(p) && ![k isEqualToString: @"trash"] && ![k isEqualToString: @"disk"] &&
                    ![k isEqualToString: @"home"] && ![k isEqualToString: @"share"]) {
                    [paths addObject: p];
                }
            }
            si = [selectedIndices indexGreaterThanIndex: si];
        }
    }
    if ([paths count] == 0 && selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (p) [paths addObject: p];
    }
    return paths;
}

- (void) onCtxCopy: (id)sender
{
    NSArray *paths = [self selectedDesktopPaths];
    if (delegate && [paths count] > 0) [delegate desktopCopyPaths: paths isCut: NO];
}

- (void) onCtxCut: (id)sender
{
    NSArray *paths = [self selectedDesktopPaths];
    if (delegate && [paths count] > 0) [delegate desktopCopyPaths: paths isCut: YES];
}

- (void) onCtxPaste: (id)sender
{
    if (delegate) [delegate desktopPasteToDesktop];
}

- (void) onCtxOpenTerminal: (id)sender
{
    NSString *deskDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"];
    puntaOpenTerminalAtPath(deskDir);
}

- (void) onCtxDuplicate: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (puntaDuplicatePath(p)) [self reloadDesktopItems];
    }
}

- (void) onCtxMakeSymlink: (id)sender
{
    NSArray *paths = [self selectedDesktopPaths];
    BOOL anyOk = NO;
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        NSString *p = [paths objectAtIndex: i];
        NSString *parent = [p stringByDeletingLastPathComponent];
        if (puntaTransferToDirWithMode(p, parent, PuntaTransferSymlink, NULL)) anyOk = YES;
    }
    if (anyOk) [self reloadDesktopItems];
}

- (void) onCtxPermanentDelete: (id)sender
{
    NSArray *paths = [self selectedDesktopPaths];
    if ([paths count] > 0 && puntaPermanentDeletePaths(paths)) {
        [self reloadDesktopItems];
    }
}

- (void) onCtxOpenSelected: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (delegate) [delegate desktopOpenPath: p];
    }
}

- (BOOL) acceptsFirstResponder { return YES; }

- (void) keyDown: (NSEvent *)ev
{
    NSString *chars = [ev characters];
    NSString *ign = [[ev charactersIgnoringModifiers] lowercaseString];
    NSUInteger flags = [ev modifierFlags];
    if (flags & (NSCommandKeyMask | NSControlKeyMask)) {
        if ([ign isEqualToString: @"c"]) {
            [self onCtxCopy: nil];
            return;
        }
        if ([ign isEqualToString: @"x"]) {
            [self onCtxCut: nil];
            return;
        }
        if ([ign isEqualToString: @"v"]) {
            [self onCtxPaste: nil];
            return;
        }
        if ([ign isEqualToString: @"z"]) {
            if (puntaPerformUndoLastAction()) [self reloadDesktopItems];
            return;
        }
        if ([ign isEqualToString: @"a"]) {
            [selectedIndices removeAllIndexes];
            NSUInteger i;
            for (i = 0; i < [deskItems count]; i++) [selectedIndices addIndex: i];
            if ([deskItems count] > 0) selectedIdx = 0;
            [self setNeedsDisplay: YES];
            return;
        }
    }
    if (!chars || [chars length] == 0 || [deskItems count] == 0) return;
    unichar ch = [chars characterAtIndex: 0];
    if (ch == '\r' || ch == '\n') {
        [self onCtxOpenSelected: nil];
        return;
    }
    if (ch == NSF2FunctionKey && selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        [self beginInlineRenameAtIndex: selectedIdx];
        return;
    }
    if (ch == 0x7f || ch == 0x08 || ch == NSDeleteFunctionKey) {
        if ([selectedIndices count] > 0) {
            NSMutableArray *toTrash = [NSMutableArray array];
            NSUInteger si = [selectedIndices firstIndex];
            while (si != NSNotFound) {
                NSDictionary *it = [deskItems objectAtIndex: si];
                NSString *k = [it objectForKey: @"kind"];
                NSString *p = [it objectForKey: @"path"];
                if (p && ([k isEqualToString: @"file"] || [k isEqualToString: @"folder"])) [toTrash addObject: p];
                si = [selectedIndices indexGreaterThanIndex: si];
            }
            if ([toTrash count] > 0) {
                if (flags & NSShiftKeyMask) {
                    if (puntaPermanentDeletePaths(toTrash)) [self reloadDesktopItems];
                } else {
                    NSUInteger ti;
                    for (ti = 0; ti < [toTrash count]; ti++) puntaMoveToTrashPath([toTrash objectAtIndex: ti]);
                    [self reloadDesktopItems];
                }
            }
        }
        return;
    }
    if (ch == ' ' && selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (p && delegate) [delegate desktopOpenPath: p];
        return;
    }
    if (ch == NSUpArrowFunctionKey || ch == NSDownArrowFunctionKey ||
        ch == NSLeftArrowFunctionKey || ch == NSRightArrowFunctionKey) {
        if (selectedIdx < 0) selectedIdx = 0;
        else if (ch == NSDownArrowFunctionKey || ch == NSRightArrowFunctionKey) {
            selectedIdx = (selectedIdx + 1) % (NSInteger)[deskItems count];
        } else {
            selectedIdx = (selectedIdx == 0) ? ((NSInteger)[deskItems count] - 1) : (selectedIdx - 1);
        }
        [selectedIndices removeAllIndexes];
        [selectedIndices addIndex: (NSUInteger)selectedIdx];
        [self setNeedsDisplay: YES];
    }
}

- (void) onCtxOpenWith: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (delegate) [delegate desktopOpenWithPath: p];
    }
}

- (void) onCtxShowPackage: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (p && delegate && [delegate respondsToSelector: @selector(openSeparateWindowAtPath:)]) {
            [delegate performSelector: @selector(openSeparateWindowAtPath:) withObject: p];
        }
    }
}

- (void) onCtxRunAsRoot: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (p && [p hasSuffix: @".app"]) {
            [NSTask launchedTaskWithLaunchPath: @"/usr/local/bin/punta-run-as-root"
                                     arguments: [NSArray arrayWithObject: p]];
        }
    }
}

- (void) onCtxEmptyTrash: (id)sender
{
    puntaEmptyAllTrashes();
    [self reloadDesktopItems];
}

- (void) onCtxUnmount: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (p && ![p isEqualToString: @"/"] && puntaEjectMountPath(p)) {
            [self reloadDesktopItems];
            [[NSNotificationCenter defaultCenter] postNotificationName: @"PuntaMountsChanged" object: nil];
        }
    }
}

- (void) onCtxExtractHere: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *src = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (puntaExtractArchiveHere(src)) {
            [self reloadDesktopItems];
        }
    }
}

- (void) onCtxCompress: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *src = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (puntaCompressPath(src)) {
            [self reloadDesktopItems];
            [[NSDistributedNotificationCenter defaultCenter]
                postNotificationName: @"PuntaShowNotification"
                              object: nil
                            userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                                @"Archive Created", @"title",
                                [[src lastPathComponent] stringByAppendingString: @".tar.gz"], @"message", nil]];
        }
    }
}

- (void) onCtxGetInfo: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        puntaShowGetInfoForPath(p);
    }
}

- (void) onCtxTrash: (id)sender
{
    NSMutableIndexSet *toTrash = [NSMutableIndexSet indexSet];
    if ([selectedIndices count] > 0) [toTrash addIndexes: selectedIndices];
    else if (selectedIdx >= 0) [toTrash addIndex: (NSUInteger)selectedIdx];

    NSUInteger i = [toTrash firstIndex];
    while (i != NSNotFound) {
        if (i < [deskItems count]) {
            NSDictionary *it = [deskItems objectAtIndex: i];
            NSString *k = [it objectForKey: @"kind"];
            if ([k isEqualToString: @"file"] || [k isEqualToString: @"folder"]) {
                puntaMoveToTrashPath([it objectForKey: @"path"]);
            }
        }
        i = [toTrash indexGreaterThanIndex: i];
    }
    selectedIdx = -1;
    [selectedIndices removeAllIndexes];
    [self reloadDesktopItems];
}

- (void) cancelInlineRename
{
    if (inlineEditField) {
        [inlineEditField removeFromSuperview];
        DESTROY(inlineEditField);
    }
    inlineEditIdx = -1;
}

- (void) commitInlineRename
{
    if (!inlineEditField || inlineEditIdx < 0 || inlineEditIdx >= (NSInteger)[deskItems count]) {
        [self cancelInlineRename];
        return;
    }
    NSString *src = [[deskItems objectAtIndex: (NSUInteger)inlineEditIdx] objectForKey: @"path"];
    NSString *newName = [inlineEditField stringValue];
    [self cancelInlineRename];
    if (puntaRenamePath(src, newName)) {
        [self reloadDesktopItems];
    }
}

- (void) beginInlineRenameAtIndex: (NSInteger)idx
{
    [self cancelInlineRename];
    if (idx < 0 || idx >= (NSInteger)[deskItems count]) return;
    NSDictionary *it = [deskItems objectAtIndex: (NSUInteger)idx];
    NSString *k = [it objectForKey: @"kind"];
    if (![k isEqualToString: @"file"] && ![k isEqualToString: @"folder"]) return;
    NSRect r = [[it objectForKey: @"rect"] rectValue];
    NSRect tfRect = NSMakeRect(r.origin.x - 4.0, r.origin.y + 4.0, r.size.width + 8.0, 22.0);
    inlineEditIdx = idx;
    inlineEditField = [[NSTextField alloc] initWithFrame: tfRect];
    [inlineEditField setStringValue: [[it objectForKey: @"path"] lastPathComponent]];
    [inlineEditField setFont: [NSFont systemFontOfSize: 11.0]];
    [inlineEditField setAlignment: NSCenterTextAlignment];
    [inlineEditField setDelegate: (id)self];
    [inlineEditField setTarget: self];
    [inlineEditField setAction: @selector(onInlineRenameEnter:)];
    [self addSubview: inlineEditField];
    [[self window] makeFirstResponder: inlineEditField];
    [inlineEditField selectText: nil];
}

- (void) onInlineRenameEnter: (id)sender { [self commitInlineRename]; }

- (void) controlTextDidEndEditing: (NSNotification *)note
{
    if ([note object] == inlineEditField) {
        [self commitInlineRename];
    }
}

- (BOOL) control: (NSControl *)ctrl textView: (NSTextView *)tv doCommandBySelector: (SEL)sel
{
    if (ctrl == inlineEditField && sel == @selector(cancelOperation:)) {
        [self cancelInlineRename];
        [[self window] makeFirstResponder: self];
        return YES;
    }
    return NO;
}

- (void) onCtxRename: (id)sender
{
    if (selectedIdx >= 0 && selectedIdx < (NSInteger)[deskItems count]) {
        NSString *p = [[deskItems objectAtIndex: (NSUInteger)selectedIdx] objectForKey: @"path"];
        if (puntaIsProtectedPath(p)) return;
        [self beginInlineRenameAtIndex: selectedIdx];
    }
}

- (void) onCtxNewWin: (id)sender      { if (delegate) [delegate desktopNewFinderWindow]; }
- (void) onCtxNewFolder: (id)sender   { if (delegate) [delegate desktopNewFolder]; }
- (void) onCtxRefresh: (id)sender     { [self reloadDesktopItems]; }
- (void) onCtxBg: (id)sender          { if (delegate) [delegate desktopChangeBackground]; }
- (void) onCtxDesktopPrefs: (id)sender{ if (delegate) [delegate desktopOpenPreferences]; }

@end

/* ============================================================================
 * Finder İçerik Görünümü (Icon View / List View / Detailed List)
 * ============================================================================ */
@protocol PuntaFinderCanvasDelegate
- (void) canvasDidDoubleClickIndex: (NSInteger)idx;
- (NSInteger) sortColumn;
- (BOOL) sortAscending;
- (BOOL) isInTrash;
@end

@interface PuntaFinderCanvasView : NSView
{
    NSArray             *entries;
    NSMutableDictionary *customPos;
    NSInteger            viewMode; /* 0 = Icons, 1 = List, 2 = Detailed List, 3 = Columns */
    NSInteger            selectedIndex;
    NSInteger            dropTargetIdx;
    NSMutableIndexSet   *selectedIndices;
    NSInteger            lastClickIdx;
    NSTimeInterval       lastClickTime;
    BOOL                 isDragging;
    BOOL                 pendingSingleSelect;
    BOOL                 isMarquee;
    NSPoint              marqueeStart;
    NSPoint              marqueeCur;
    NSPoint              dragPt;
    NSPoint              dragStartPt;
    NSPoint              dragOffset;
    id                   delegate;
    NSTextField         *inlineEditField;
    NSInteger            inlineEditIdx;
    /* Miller Columns (viewMode == 3) */
    NSMutableArray      *colPaths;
    NSMutableArray      *colEntries;
    NSMutableArray      *colSelections;
    NSInteger            activeCol;
    NSString            *colRootPath;
    BOOL                 inReloadData;
}
- (void) setEntries: (NSArray *)list;
- (void) setRootPath: (NSString *)path;
- (void) setViewMode: (NSInteger)mode;
- (NSInteger) viewMode;
- (void) setDelegate: (id)del;
- (NSInteger) selectedRow;
- (void) reloadData;
- (void) beginInlineRenameAtIndex: (NSInteger)idx;
@end

static PuntaDesktopView *puntaFindDesktopView(void)
{
    NSArray *wins = [NSApp windows];
    NSUInteger i;
    for (i = 0; i < [wins count]; i++) {
        NSView *cv = [[wins objectAtIndex: i] contentView];
        if ([cv isKindOfClass: [PuntaDesktopView class]]) return (PuntaDesktopView *)cv;
    }
    return nil;
}

static PuntaFinderSidebar *puntaFindSidebarInWindow(NSWindow *win)
{
    NSArray *subs = [[win contentView] subviews];
    NSUInteger i;
    for (i = 0; i < [subs count]; i++) {
        NSView *v = [subs objectAtIndex: i];
        if ([v isKindOfClass: [PuntaFinderSidebar class]]) return (PuntaFinderSidebar *)v;
    }
    return nil;
}

static NSArray *puntaLoadColumnEntries(NSString *dirPath)
{
    if (!dirPath || [dirPath length] == 0) return [NSArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *names = [fm directoryContentsAtPath: dirPath];
    BOOL showHid = [[NSUserDefaults standardUserDefaults] boolForKey: @"PuntaFinderShowHidden"];
    NSMutableArray *dirs = [NSMutableArray array];
    NSMutableArray *files = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [names count]; i++) {
        NSString *nm = [names objectAtIndex: i];
        if ([nm hasPrefix: @"."] && !showHid) continue;
        if (puntaIsHiddenSystemEntryInDir(dirPath, nm)) continue;
        NSString *fp = [dirPath stringByAppendingPathComponent: nm];
        BOOL isDir = NO;
        [fm fileExistsAtPath: fp isDirectory: &isDir];
        BOOL isApp = isDir && [[nm lowercaseString] hasSuffix: @".app"];
        BOOL isPkg = isDir && puntaIsBundlePackageName(nm);
        NSDictionary *attrs = [fm fileAttributesAtPath: fp traverseLink: NO];
        if (!attrs) continue;
        unsigned long long sz = [[attrs objectForKey: NSFileSize] unsignedLongLongValue];
        NSString *szStr = isDir ? @"--"
            : (sz >= 1048576ULL ? [NSString stringWithFormat: @"%.1f MB", (double)sz / 1048576.0]
            : (sz >= 1024ULL ? [NSString stringWithFormat: @"%.1f KB", (double)sz / 1024.0]
            : [NSString stringWithFormat: @"%llu B", sz]));
        NSString *tpStr = isApp ? PUNTAL(@"Application", @"Application")
            : (isDir ? PUNTAL(@"Folder", @"Folder")
            : ([[nm pathExtension] length] > 0 ? [NSString stringWithFormat: @"%@ %@", [[nm pathExtension] uppercaseString], PUNTAL(@"File", @"File")] : PUNTAL(@"Document", @"Document")));
        NSDate *modDate = [attrs objectForKey: NSFileModificationDate];
        NSDictionary *row = [NSDictionary dictionaryWithObjectsAndKeys:
            nm, @"name",
            fp, @"fullPath",
            [NSNumber numberWithBool: isDir], @"isDir",
            [NSNumber numberWithBool: isApp], @"isApp",
            [NSNumber numberWithBool: isPkg], @"isPackage",
            szStr, @"sizeStr",
            tpStr, @"typeStr",
            (modDate ? modDate : [NSDate date]), @"modDate",
            nil];
        if (isDir && !isPkg) [dirs addObject: row];
        else [files addObject: row];
    }
    [dirs sortUsingFunction: compareAppDicts context: NULL];
    [files sortUsingFunction: compareAppDicts context: NULL];
    [dirs addObjectsFromArray: files];
    return dirs;
}

@implementation PuntaFinderCanvasView

- (id) initWithFrame: (NSRect)frame
{
    self = [super initWithFrame: frame];
    if (self) {
        selectedIndex = -1;
        dropTargetIdx = -1;
        inlineEditIdx = -1;
        selectedIndices = [[NSMutableIndexSet alloc] init];
        lastClickIdx = -1;
        viewMode = 2; /* Varsayılan: Detailed List */
        customPos = [[NSMutableDictionary alloc] init];
        colPaths = [[NSMutableArray alloc] init];
        colEntries = [[NSMutableArray alloc] init];
        colSelections = [[NSMutableArray alloc] init];
        activeCol = 0;
    }
    return self;
}

- (void) dealloc
{
    RELEASE(inlineEditField);
    RELEASE(selectedIndices);
    RELEASE(customPos);
    RELEASE(colPaths);
    RELEASE(colEntries);
    RELEASE(colSelections);
    RELEASE(colRootPath);
    [super dealloc];
}

- (void) _resetColumnsFromRoot
{
    [colPaths removeAllObjects];
    [colEntries removeAllObjects];
    [colSelections removeAllObjects];
    activeCol = 0;
    if (colRootPath && [colRootPath length] > 0) {
        [colPaths addObject: colRootPath];
        [colEntries addObject: (entries ? [NSArray arrayWithArray: entries] : puntaLoadColumnEntries(colRootPath))];
        [colSelections addObject: [NSNumber numberWithInteger: -1]];
    }
}

- (NSDictionary *) _selectedColumnEntry
{
    if (viewMode != 3 || activeCol < 0 || activeCol >= (NSInteger)[colEntries count]) return nil;
    NSArray *list = [colEntries objectAtIndex: (NSUInteger)activeCol];
    NSInteger sel = [[colSelections objectAtIndex: (NSUInteger)activeCol] integerValue];
    if (sel < 0 || sel >= (NSInteger)[list count]) return nil;
    return [list objectAtIndex: (NSUInteger)sel];
}

- (void) _selectRow: (NSInteger)row inColumn: (NSInteger)col
{
    if (col < 0 || col >= (NSInteger)[colEntries count]) return;
    NSArray *list = [colEntries objectAtIndex: (NSUInteger)col];
    if (row < 0 || row >= (NSInteger)[list count]) return;
    activeCol = col;
    [colSelections replaceObjectAtIndex: (NSUInteger)col withObject: [NSNumber numberWithInteger: row]];
    /* Sağdaki eski sütunları temizle */
    while ((NSInteger)[colPaths count] > col + 1) {
        [colPaths removeLastObject];
        [colEntries removeLastObject];
        [colSelections removeLastObject];
    }
    NSDictionary *it = [list objectAtIndex: (NSUInteger)row];
    BOOL isDir = [[it objectForKey: @"isDir"] boolValue];
    BOOL isPkg = puntaEntryIsPackage(it);
    NSString *fp = [it objectForKey: @"fullPath"];
    if (isDir && !isPkg && fp) {
        [colPaths addObject: fp];
        [colEntries addObject: puntaLoadColumnEntries(fp)];
        [colSelections addObject: [NSNumber numberWithInteger: -1]];
    }
    NSString *activeDir = (isDir && !isPkg && fp) ? fp : [colPaths objectAtIndex: (NSUInteger)col];
    if (activeDir && delegate && [delegate respondsToSelector: @selector(canvasDidChangeColumnPath:)]) {
        [delegate performSelector: @selector(canvasDidChangeColumnPath:) withObject: activeDir];
    }
    [self reloadData];
    /* Yeni açılan sütun veya önizleme sağda kalsın diye yatay kaydır */
    CGFloat targetRight = (CGFloat)[colEntries count] * 210.0 + ((isDir && !isPkg) ? 0.0 : 230.0);
    [self scrollRectToVisible: NSMakeRect(MAX(0.0, targetRight - 220.0), 0.0, 220.0, 40.0)];
}

- (void) setRootPath: (NSString *)path
{
    ASSIGN(colRootPath, path);
    if (viewMode == 3) {
        [self _resetColumnsFromRoot];
    }
}

- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }
- (void) resizeWithOldSuperviewSize: (NSSize)oldSize
{
    [super resizeWithOldSuperviewSize: oldSize];
    [self reloadData];
}
- (void) setEntries: (NSArray *)list
{
    entries = list;
    if (viewMode == 3) [self _resetColumnsFromRoot];
    [self reloadData];
}
- (void) setDelegate: (id)del { delegate = del; }
- (NSInteger) selectedRow { return selectedIndex; }
- (NSArray *) selectedPaths
{
    if (viewMode == 3) {
        NSDictionary *it = [self _selectedColumnEntry];
        NSString *fp = it ? [it objectForKey: @"fullPath"] : nil;
        return fp ? [NSArray arrayWithObject: fp] : [NSArray array];
    }
    NSMutableArray *paths = [NSMutableArray array];
    if ([selectedIndices count] > 0) {
        NSUInteger si = [selectedIndices firstIndex];
        while (si != NSNotFound) {
            if (si < [entries count]) {
                NSString *fp = [[entries objectAtIndex: si] objectForKey: @"fullPath"];
                if (fp) [paths addObject: fp];
            }
            si = [selectedIndices indexGreaterThanIndex: si];
        }
    }
    if ([paths count] == 0 && selectedIndex >= 0 && selectedIndex < (NSInteger)[entries count]) {
        NSString *fp = [[entries objectAtIndex: (NSUInteger)selectedIndex] objectForKey: @"fullPath"];
        if (fp) [paths addObject: fp];
    }
    return paths;
}
- (NSInteger) viewMode { return viewMode; }

- (void) setViewMode: (NSInteger)mode
{
    viewMode = mode;
    NSScrollView *encSV = [self enclosingScrollView];
    BOOL wantH = (viewMode == 3);
    if (encSV && [encSV hasHorizontalScroller] != wantH) {
        [encSV setHasHorizontalScroller: wantH];
    }
    if (viewMode == 3) {
        [self _resetColumnsFromRoot];
    }
    [self reloadData];
}

- (void) reloadData
{
    if (inReloadData) return;
    inReloadData = YES;
    selectedIndex = -1;
    NSView *sv = [self superview];
    CGFloat minW = sv ? [sv bounds].size.width : 590.0;
    CGFloat minH = sv ? [sv bounds].size.height : 430.0;
    NSUInteger cnt = [entries count];
    CGFloat needW = minW;
    CGFloat needH = minH;

    if (viewMode == 0) {
        int cols = (int)((minW - 16.0) / 120.0);
        if (cols < 1) cols = 1;
        int rows = (int)((cnt + (NSUInteger)cols - 1) / (NSUInteger)cols);
        needH = rows * 124.0 + 24.0;
    } else if (viewMode == 1) {
        needH = cnt * 24.0 + 12.0;
    } else if (viewMode == 2) {
        needH = cnt * 24.0 + 30.0;
    } else if (viewMode == 3) {
        if ([colEntries count] == 0 && colRootPath) [self _resetColumnsFromRoot];
        NSDictionary *selIt = [self _selectedColumnEntry];
        BOOL hasPreview = (selIt && (![[selIt objectForKey: @"isDir"] boolValue] || puntaEntryIsPackage(selIt)));
        needW = (CGFloat)[colEntries count] * 210.0 + (hasPreview ? 230.0 : 0.0);
        if (needW < minW) needW = minW;
        NSUInteger maxRows = 0, ci;
        for (ci = 0; ci < [colEntries count]; ci++) {
            NSUInteger rc = [[colEntries objectAtIndex: ci] count];
            if (rc > maxRows) maxRows = rc;
        }
        needH = maxRows * 24.0 + 16.0;
    }
    if (needH < minH) needH = minH;
    NSSize curSz = [self frame].size;
    if (fabs(curSz.width - needW) > 0.5 || fabs(curSz.height - needH) > 0.5) {
        [self setFrameSize: NSMakeSize(needW, needH)];
    }
    [self setNeedsDisplay: YES];
    inReloadData = NO;
}

- (void) drawMiniIconForEntry: (NSDictionary *)it inRect: (NSRect)r
{
    puntaDrawMiniIconForEntry(it, r);
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    [[NSColor whiteColor] set];
    NSRectFill(b);

    NSUInteger i, cnt = [entries count];
    NSDictionary *textAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
        [NSColor colorWithCalibratedRed: 0.12 green: 0.12 blue: 0.16 alpha: 1.0], NSForegroundColorAttributeName,
        nil];
    NSDictionary *selAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
        [NSColor whiteColor], NSForegroundColorAttributeName,
        nil];
    NSDictionary *smallAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 10.5], NSFontAttributeName,
        [NSColor colorWithCalibratedRed: 0.35 green: 0.35 blue: 0.40 alpha: 1.0], NSForegroundColorAttributeName,
        nil];

    if (viewMode == 0) {
        /* Icon View (Büyük 68x68 Punta Simgeleri — O(visible) sanal çizim) */
        int cols = (int)((b.size.width - 16.0) / 120.0);
        if (cols < 1) cols = 1;
        NSUInteger startIdx = 0, endIdx = cnt;
        if ([customPos count] == 0 && cnt > 0) {
            NSInteger firstRow = (NSInteger)floor((NSMinY(dirtyRect) - 12.0) / 124.0);
            NSInteger lastRow  = (NSInteger)ceil((NSMaxY(dirtyRect) - 12.0) / 124.0);
            if (firstRow < 0) firstRow = 0;
            startIdx = (NSUInteger)firstRow * (NSUInteger)cols;
            if (startIdx > cnt) startIdx = cnt;
            NSUInteger calcEnd = (NSUInteger)(lastRow + 1) * (NSUInteger)cols;
            if (calcEnd < endIdx) endIdx = calcEnd;
        }
        for (i = startIdx; i < endIdx; i++) {
            NSDictionary *it = [entries objectAtIndex: i];
            int col = (int)(i % (NSUInteger)cols);
            int row = (int)(i / (NSUInteger)cols);
            CGFloat cx = 12.0 + col * 120.0;
            CGFloat cy = 12.0 + row * 124.0;
            NSValue *pv = [customPos objectForKey: [it objectForKey: @"fullPath"]];
            if (pv) {
                NSPoint p = [pv pointValue];
                cx = p.x; cy = p.y;
            }
            NSRect cell = NSMakeRect(cx, cy, 112.0, 116.0);
            if (!NSIntersectsRect(cell, dirtyRect)) continue;
            BOOL sel = ((NSInteger)i == selectedIndex || [selectedIndices containsIndex: i]);
            if (sel) {
                [puntaAccentColor(1.0) set];
                NSRectFill(cell);
            } else if ((NSInteger)i == dropTargetIdx) {
                [puntaAccentColor(0.25) set];
                NSRectFillUsingOperation(cell, NSCompositeSourceOver);
                [puntaAccentColor(0.95) set];
                NSFrameRectWithWidth(cell, 2.0);
            }
            [self drawMiniIconForEntry: it inRect: NSMakeRect(cx + 22.0, cy + 6.0, 68.0, 68.0)];
            NSString *nm = [it objectForKey: @"name"];
            if ([[nm lowercaseString] hasSuffix: @".app"]) nm = puntaFriendlyAppName(nm);
            puntaDrawWrappedLabel(nm, NSMakeRect(cx + 3.0, cy + 76.0, 106.0, 38.0), (sel ? selAttrs : textAttrs), 13.0, YES);
        }
    } else if (viewMode == 1) {
        /* List View — O(visible) sanal çizim */
        NSInteger sRow = (NSInteger)floor((NSMinY(dirtyRect) - 4.0) / 24.0);
        NSInteger eRow = (NSInteger)ceil((NSMaxY(dirtyRect) - 4.0) / 24.0) + 1;
        if (sRow < 0) sRow = 0;
        if (eRow < 0) eRow = 0;
        if ((NSUInteger)eRow > cnt) eRow = (NSInteger)cnt;
        for (i = (NSUInteger)sRow; i < (NSUInteger)eRow; i++) {
            CGFloat ry = 4.0 + i * 24.0;
            NSDictionary *it = [entries objectAtIndex: i];
            NSRect rr = NSMakeRect(0.0, ry, b.size.width, 24.0);
            BOOL sel = ((NSInteger)i == selectedIndex || [selectedIndices containsIndex: i]);
            if (sel) {
                [puntaAccentColor(1.0) set];
                NSRectFill(rr);
            } else if (i % 2 == 1) {
                [[NSColor colorWithCalibratedRed: 0.96 green: 0.96 blue: 0.98 alpha: 1.0] set];
                NSRectFill(rr);
            }
            [self drawMiniIconForEntry: it inRect: NSMakeRect(10.0, ry + 3.0, 18.0, 18.0)];
            NSDictionary *rowAttrs = sel ? selAttrs : textAttrs;
            NSString *rawNm = [it objectForKey: @"name"];
            if ([[rawNm lowercaseString] hasSuffix: @".app"]) rawNm = puntaFriendlyAppName(rawNm);
            NSString *dispName = puntaTruncateMiddle(rawNm, MAX(40.0, b.size.width - 46.0), rowAttrs);
            [dispName drawAtPoint: NSMakePoint(34.0, ry + 4.0) withAttributes: rowAttrs];
        }
    } else if (viewMode == 2) {
        /* Detailed List */
        [[NSColor colorWithCalibratedRed: 0.89 green: 0.89 blue: 0.92 alpha: 1.0] set];
        NSRectFill(NSMakeRect(0.0, 0.0, b.size.width, 22.0));
        [[NSColor colorWithCalibratedRed: 0.65 green: 0.65 blue: 0.70 alpha: 1.0] set];
        NSRectFill(NSMakeRect(0.0, 21.0, b.size.width, 1.0));

        NSDictionary *hdrAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 11.0], NSFontAttributeName,
            [NSColor colorWithCalibratedRed: 0.20 green: 0.20 blue: 0.25 alpha: 1.0], NSForegroundColorAttributeName,
            nil];
        NSInteger sc = [delegate respondsToSelector: @selector(sortColumn)] ? [delegate sortColumn] : 0;
        BOOL sa = [delegate respondsToSelector: @selector(sortAscending)] ? [delegate sortAscending] : YES;
        NSString *arr = sa ? @" ▲" : @" ▼";
        [(sc == 0 ? [@"Name" stringByAppendingString: arr] : @"Name") drawAtPoint: NSMakePoint(34.0, 3.0) withAttributes: hdrAttrs];
        [(sc == 1 ? [@"Size" stringByAppendingString: arr] : @"Size") drawAtPoint: NSMakePoint(b.size.width - 230.0, 3.0) withAttributes: hdrAttrs];
        [(sc == 2 ? [@"Kind" stringByAppendingString: arr] : @"Kind") drawAtPoint: NSMakePoint(b.size.width - 135.0, 3.0) withAttributes: hdrAttrs];

        CGFloat nameColW = MAX(40.0, (b.size.width - 242.0) - 34.0);
        NSInteger sRow = (NSInteger)floor((NSMinY(dirtyRect) - 22.0) / 24.0);
        NSInteger eRow = (NSInteger)ceil((NSMaxY(dirtyRect) - 22.0) / 24.0) + 1;
        if (sRow < 0) sRow = 0;
        if (eRow < 0) eRow = 0;
        if ((NSUInteger)eRow > cnt) eRow = (NSInteger)cnt;
        for (i = (NSUInteger)sRow; i < (NSUInteger)eRow; i++) {
            CGFloat ry = 22.0 + i * 24.0;
            NSDictionary *it = [entries objectAtIndex: i];
            NSRect rr = NSMakeRect(0.0, ry, b.size.width, 24.0);
            BOOL sel = ((NSInteger)i == selectedIndex || [selectedIndices containsIndex: i]);
            if (sel) {
                [puntaAccentColor(1.0) set];
                NSRectFill(rr);
            } else if (i % 2 == 1) {
                [[NSColor colorWithCalibratedRed: 0.96 green: 0.96 blue: 0.98 alpha: 1.0] set];
                NSRectFill(rr);
            }
            [self drawMiniIconForEntry: it inRect: NSMakeRect(10.0, ry + 3.0, 18.0, 18.0)];
            NSDictionary *rowAttrs = sel ? selAttrs : textAttrs;
            NSDictionary *metaAttrs = sel ? selAttrs : smallAttrs;
            NSString *rawNm = [it objectForKey: @"name"];
            if ([[rawNm lowercaseString] hasSuffix: @".app"]) rawNm = puntaFriendlyAppName(rawNm);
            NSString *dispName = puntaTruncateMiddle(rawNm, nameColW, rowAttrs);
            [dispName drawAtPoint: NSMakePoint(34.0, ry + 4.0) withAttributes: rowAttrs];
            [puntaTruncateMiddle([it objectForKey: @"sizeStr"], 86.0, metaAttrs)
                drawAtPoint: NSMakePoint(b.size.width - 230.0, ry + 4.0) withAttributes: metaAttrs];
            [puntaTruncateMiddle([it objectForKey: @"typeStr"], 124.0, metaAttrs)
                drawAtPoint: NSMakePoint(b.size.width - 135.0, ry + 4.0) withAttributes: metaAttrs];
        }
    } else if (viewMode == 3) {
        /* Column View (Miller Columns — Sütunlu Dolaşım) */
        CGFloat colW = 210.0;
        NSUInteger c, numCols = [colEntries count];
        for (c = 0; c < numCols; c++) {
            CGFloat ox = (CGFloat)c * colW;
            NSRect colRect = NSMakeRect(ox, 0.0, colW, b.size.height);
            if (!NSIntersectsRect(colRect, dirtyRect)) continue;
            [[NSColor whiteColor] set];
            NSRectFill(colRect);

            NSArray *list = [colEntries objectAtIndex: c];
            NSInteger sel = [[colSelections objectAtIndex: c] integerValue];
            NSUInteger r, rcnt = [list count];
            NSInteger sr = (NSInteger)floor((NSMinY(dirtyRect) - 4.0) / 24.0);
            NSInteger er = (NSInteger)ceil((NSMaxY(dirtyRect) - 4.0) / 24.0) + 1;
            if (sr < 0) sr = 0;
            if (er < 0) er = 0;
            if ((NSUInteger)er > rcnt) er = (NSInteger)rcnt;
            for (r = (NSUInteger)sr; r < (NSUInteger)er; r++) {
                CGFloat ry = 4.0 + (CGFloat)r * 24.0;
                NSDictionary *it = [list objectAtIndex: r];
                NSRect rr = NSMakeRect(ox + 2.0, ry, colW - 5.0, 23.0);
                BOOL isSel = ((NSInteger)r == sel);
                if (isSel) {
                    if ((NSInteger)c == activeCol) {
                        [puntaAccentColor(1.0) set];
                    } else {
                        [[NSColor colorWithCalibratedRed: 0.78 green: 0.80 blue: 0.84 alpha: 1.0] set];
                    }
                    NSRectFill(rr);
                }
                [self drawMiniIconForEntry: it inRect: NSMakeRect(ox + 6.0, ry + 3.0, 18.0, 18.0)];
                NSDictionary *rowAttrs = (isSel && (NSInteger)c == activeCol) ? selAttrs : textAttrs;
                NSString *rawNm = [it objectForKey: @"name"];
                if ([[rawNm lowercaseString] hasSuffix: @".app"]) rawNm = puntaFriendlyAppName(rawNm);
                NSString *nm = puntaTruncateMiddle(rawNm, colW - 48.0, rowAttrs);
                [nm drawAtPoint: NSMakePoint(ox + 28.0, ry + 4.0) withAttributes: rowAttrs];
                if ([[it objectForKey: @"isDir"] boolValue] && !puntaEntryIsPackage(it)) {
                    NSBezierPath *tri = [NSBezierPath bezierPath];
                    CGFloat tx = ox + colW - 14.0, ty = ry + 11.5;
                    [tri moveToPoint: NSMakePoint(tx, ty - 4.0)];
                    [tri lineToPoint: NSMakePoint(tx + 5.0, ty)];
                    [tri lineToPoint: NSMakePoint(tx, ty + 4.0)];
                    [tri closePath];
                    [(isSel && (NSInteger)c == activeCol) ? [NSColor whiteColor] : [NSColor colorWithCalibratedWhite: 0.42 alpha: 1.0] set];
                    [tri fill];
                }
            }
            /* Sütun ayırıcı dikey çizgi */
            [[NSColor colorWithCalibratedRed: 0.78 green: 0.79 blue: 0.83 alpha: 1.0] set];
            NSRectFill(NSMakeRect(ox + colW - 1.0, 0.0, 1.0, b.size.height));
        }

        /* Sağda Dosya / Paket Önizleme Sütunu (seçili öğe dosya veya .app/.prefPane paketi ise) */
        NSDictionary *prevIt = [self _selectedColumnEntry];
        if (prevIt && (![[prevIt objectForKey: @"isDir"] boolValue] || puntaEntryIsPackage(prevIt))) {
            CGFloat px = (CGFloat)numCols * colW;
            CGFloat pw = 230.0;
            [[NSColor colorWithCalibratedRed: 0.96 green: 0.96 blue: 0.98 alpha: 1.0] set];
            NSRectFill(NSMakeRect(px, 0.0, pw, b.size.height));

            /* Büyük 96x96 Punta simgesi veya resim küçük resmi */
            NSRect iconBox = NSMakeRect(px + (pw - 96.0) / 2.0, 22.0, 96.0, 96.0);
            [self drawMiniIconForEntry: prevIt inRect: iconBox];

            NSDictionary *boldAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                [NSFont boldSystemFontOfSize: 12.5], NSFontAttributeName,
                [NSColor colorWithCalibratedRed: 0.12 green: 0.12 blue: 0.16 alpha: 1.0], NSForegroundColorAttributeName,
                nil];
            NSString *prevTitle = [prevIt objectForKey: @"name"] ?: @"";
            if (puntaEntryIsApp(prevIt)) prevTitle = puntaFriendlyAppName(prevTitle);
            NSRect titleBox = NSMakeRect(px + 12.0, 128.0, pw - 24.0, 48.0);
            [NSGraphicsContext saveGraphicsState];
            [NSBezierPath clipRect: titleBox];
            puntaDrawWrappedLabel(prevTitle,
                                titleBox,
                                boldAttrs, 15.0, YES);
            [NSGraphicsContext restoreGraphicsState];

            [[NSColor colorWithCalibratedRed: 0.82 green: 0.83 blue: 0.87 alpha: 1.0] set];
            NSRectFill(NSMakeRect(px + 16.0, 184.0, pw - 32.0, 1.0));

            NSString *tp = [prevIt objectForKey: @"typeStr"] ?: PUNTAL(@"Document", @"Document");
            NSString *sz = [prevIt objectForKey: @"sizeStr"] ?: @"--";
            [[NSString stringWithFormat: @"%@ %@", PUNTAL(@"Kind:", @"Kind:"), tp] drawAtPoint: NSMakePoint(px + 16.0, 194.0) withAttributes: smallAttrs];
            [[NSString stringWithFormat: @"%@ %@", PUNTAL(@"Size:", @"Size:"), sz] drawAtPoint: NSMakePoint(px + 16.0, 212.0) withAttributes: smallAttrs];
            NSDate *md = [prevIt objectForKey: @"modDate"];
            if (md) {
                NSCalendarDate *cd = [md dateWithCalendarFormat: @"%Y-%m-%d %H:%M" timeZone: nil];
                [[NSString stringWithFormat: @"%@ %@", PUNTAL(@"Modified:", @"Modified:"), [cd description]]
                    drawAtPoint: NSMakePoint(px + 16.0, 230.0) withAttributes: smallAttrs];
            }
        }
    }

    if (isMarquee) {
        CGFloat mx = marqueeStart.x < marqueeCur.x ? marqueeStart.x : marqueeCur.x;
        CGFloat my = marqueeStart.y < marqueeCur.y ? marqueeStart.y : marqueeCur.y;
        NSRect mr = NSMakeRect(mx, my, fabs(marqueeCur.x - marqueeStart.x), fabs(marqueeCur.y - marqueeStart.y));
        [puntaAccentColor(0.20) set];
        NSRectFillUsingOperation(mr, NSCompositeSourceOver);
        [puntaAccentColor(0.85) set];
        NSFrameRect(mr);
    }
}

- (NSInteger) indexAtPoint: (NSPoint)pt
{
    NSUInteger cnt = [entries count];
    if (viewMode == 0) {
        int cols = (int)(([self bounds].size.width - 16.0) / 120.0);
        if (cols < 1) cols = 1;
        NSInteger i;
        for (i = (NSInteger)cnt - 1; i >= 0; i--) {
            NSDictionary *it = [entries objectAtIndex: (NSUInteger)i];
            int col = (int)(i % cols);
            int row = (int)(i / cols);
            CGFloat cx = 12.0 + col * 120.0;
            CGFloat cy = 12.0 + row * 124.0;
            NSValue *pv = [customPos objectForKey: [it objectForKey: @"fullPath"]];
            if (pv) { NSPoint p = [pv pointValue]; cx = p.x; cy = p.y; }
            if (NSPointInRect(pt, NSMakeRect(cx + 16.0, cy + 4.0, 80.0, 72.0)) ||
                NSPointInRect(pt, NSMakeRect(cx + 4.0, cy + 76.0, 104.0, 38.0))) return i;
        }
        return -1;
    } else if (viewMode == 1) {
        NSInteger idx = (NSInteger)((pt.y - 4.0) / 24.0);
        return (idx >= 0 && idx < (NSInteger)cnt) ? idx : -1;
    } else {
        if (pt.y < 22.0) return -1;
        NSInteger idx = (NSInteger)((pt.y - 22.0) / 24.0);
        return (idx >= 0 && idx < (NSInteger)cnt) ? idx : -1;
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    gPuntaDesktopFocused = NO;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    if (viewMode == 3) {
        NSInteger col = (NSInteger)(pt.x / 210.0);
        NSInteger row = (NSInteger)((pt.y - 4.0) / 24.0);
        if (col >= 0 && col < (NSInteger)[colEntries count]) {
            NSArray *list = [colEntries objectAtIndex: (NSUInteger)col];
            if (row >= 0 && row < (NSInteger)[list count]) {
                [self _selectRow: row inColumn: col];
                if ([ev clickCount] >= 2) {
                    NSDictionary *it = [list objectAtIndex: (NSUInteger)row];
                    NSString *fp = [it objectForKey: @"fullPath"];
                    BOOL isDir = [[it objectForKey: @"isDir"] boolValue];
                    BOOL isApp = puntaEntryIsApp(it);
                    if (fp && (!isDir || puntaEntryIsPackage(it))) {
                        if (isApp) {
                            puntaLaunchAppBundle(fp);
                        } else if (delegate && [delegate respondsToSelector: @selector(openFileByTypeAtPath:)]) {
                            [delegate performSelector: @selector(openFileByTypeAtPath:) withObject: fp];
                        }
                    }
                }
            }
        }
        [[self window] makeFirstResponder: self];
        return;
    }
    if (viewMode == 2 && pt.y < 22.0 && delegate && [delegate respondsToSelector: @selector(sortByColumn:)]) {
        NSRect b = [self bounds];
        NSInteger col = 0;
        if (pt.x >= b.size.width - 135.0) col = 2;
        else if (pt.x >= b.size.width - 230.0) col = 1;
        [delegate sortByColumn: col];
        return;
    }
    NSInteger prevIdx = selectedIndex;
    selectedIndex = [self indexAtPoint: pt];
    isDragging = NO;
    isMarquee = NO;
    dragStartPt = pt;
    dropTargetIdx = -1;
    if (selectedIndex >= 0) {
        NSUInteger mods = [ev modifierFlags];
        if (mods & (NSCommandKeyMask | NSControlKeyMask)) {
            if ([selectedIndices containsIndex: (NSUInteger)selectedIndex]) {
                [selectedIndices removeIndex: (NSUInteger)selectedIndex];
            } else {
                [selectedIndices addIndex: (NSUInteger)selectedIndex];
            }
            pendingSingleSelect = NO;
        } else if (mods & NSShiftKeyMask) {
            NSInteger a = (prevIdx >= 0) ? prevIdx : selectedIndex;
            NSInteger lo = (a < selectedIndex) ? a : selectedIndex;
            NSInteger hi = (a < selectedIndex) ? selectedIndex : a;
            if (lo < 0) lo = 0;
            if (hi >= (NSInteger)[entries count]) hi = (NSInteger)[entries count] - 1;
            [selectedIndices addIndexesInRange: NSMakeRange((NSUInteger)lo, (NSUInteger)(hi - lo + 1))];
            pendingSingleSelect = NO;
        } else if ([selectedIndices containsIndex: (NSUInteger)selectedIndex] && [selectedIndices count] > 1) {
            pendingSingleSelect = YES;
        } else {
            [selectedIndices removeAllIndexes];
            [selectedIndices addIndex: (NSUInteger)selectedIndex];
            pendingSingleSelect = NO;
        }
    } else {
        [selectedIndices removeAllIndexes];
        pendingSingleSelect = NO;
        isMarquee = YES;
        marqueeStart = pt;
        marqueeCur = pt;
    }
    if (viewMode == 0 && selectedIndex >= 0 && selectedIndex < (NSInteger)[entries count]) {
        NSDictionary *it = [entries objectAtIndex: (NSUInteger)selectedIndex];
        int cols = (int)(([self bounds].size.width - 16.0) / 120.0);
        if (cols < 1) cols = 1;
        CGFloat cx = 12.0 + (selectedIndex % cols) * 120.0;
        CGFloat cy = 12.0 + (selectedIndex / cols) * 124.0;
        NSValue *pv = [customPos objectForKey: [it objectForKey: @"fullPath"]];
        if (pv) { NSPoint p = [pv pointValue]; cx = p.x; cy = p.y; }
        dragOffset = NSMakePoint(pt.x - cx, pt.y - cy);
        dragPt = pt;
    }
    [self setNeedsDisplay: YES];

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    BOOL isDbl = ([ev clickCount] >= 2) ||
                 (selectedIndex >= 0 && selectedIndex == lastClickIdx && (now - lastClickTime) < puntaDoubleClickInterval());
    lastClickIdx = selectedIndex;
    lastClickTime = now;

    if (isDbl && selectedIndex >= 0 && delegate) {
        [delegate canvasDidDoubleClickIndex: selectedIndex];
    }
}

- (void) mouseDragged: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    if (isMarquee) {
        marqueeCur = pt;
        CGFloat mx = marqueeStart.x < marqueeCur.x ? marqueeStart.x : marqueeCur.x;
        CGFloat my = marqueeStart.y < marqueeCur.y ? marqueeStart.y : marqueeCur.y;
        NSRect mr = NSMakeRect(mx, my, fabs(marqueeCur.x - marqueeStart.x), fabs(marqueeCur.y - marqueeStart.y));
        [selectedIndices removeAllIndexes];
        selectedIndex = -1;
        NSUInteger cnt = [entries count];
        NSRect b = [self bounds];
        int cols = (int)((b.size.width - 16.0) / 120.0);
        if (cols < 1) cols = 1;
        NSUInteger i;
        for (i = 0; i < cnt; i++) {
            NSRect ir;
            if (viewMode == 0) {
                CGFloat cx = 12.0 + (i % (NSUInteger)cols) * 120.0;
                CGFloat cy = 12.0 + (i / (NSUInteger)cols) * 124.0;
                NSValue *pv = [customPos objectForKey: [[entries objectAtIndex: i] objectForKey: @"fullPath"]];
                if (pv) { NSPoint p = [pv pointValue]; cx = p.x; cy = p.y; }
                ir = NSMakeRect(cx, cy, 112.0, 116.0);
            } else if (viewMode == 1) {
                ir = NSMakeRect(0.0, 4.0 + i * 24.0, b.size.width, 24.0);
            } else {
                ir = NSMakeRect(0.0, 22.0 + i * 24.0, b.size.width, 24.0);
            }
            if (NSIntersectsRect(mr, ir)) {
                [selectedIndices addIndex: i];
                if (selectedIndex < 0) selectedIndex = (NSInteger)i;
            }
        }
        [self setNeedsDisplay: YES];
        return;
    }
    if (selectedIndex < 0 || selectedIndex >= (NSInteger)[entries count]) return;
    if (!isDragging && fabs(pt.x - dragStartPt.x) <= 4.0 && fabs(pt.y - dragStartPt.y) <= 4.0) return;
    isDragging = YES;
    dragPt = pt;
    dropTargetIdx = -1;

    NSPoint winPt = [ev locationInWindow];
    PuntaRootDropPoint dropPt = puntaRootDropPointFromEvent(ev);
    NSPoint sp = dropPt.cocoaPt;
    NSDictionary *dragItem = [entries objectAtIndex: (NSUInteger)selectedIndex];
    BOOL outsideWin = !puntaX11RootPointInWindow(dropPt, [self window]);

    PuntaFinderSidebar *sb = puntaFindSidebarInWindow([self window]);
    NSInteger sbIdx = sb ? [sb indexAtWindowPoint: winPt] : -1;
    if (sb) [sb setDropTargetIndex: sbIdx];

    PuntaDesktopView *dv = puntaFindDesktopView();
    if (dv) {
        [dv setDropTargetIndex: (outsideWin ? [dv dropTargetIndexForScreenPoint: sp] : -1)];
    }

    if (outsideWin || sbIdx >= 0 || viewMode != 0) {
        puntaUpdateDragGhost(dragItem, sp);
    } else {
        puntaUpdateDragGhost(dragItem, sp);
        NSInteger hover = [self indexAtPoint: pt];
        if (hover >= 0 && hover != selectedIndex && ![selectedIndices containsIndex: (NSUInteger)hover] && hover < (NSInteger)[entries count]) {
            NSDictionary *hItem = [entries objectAtIndex: (NSUInteger)hover];
            if ([[hItem objectForKey: @"isDir"] boolValue] ||
                [[hItem objectForKey: @"fullPath"] hasSuffix: @".app"]) {
                dropTargetIdx = hover;
            }
        }
    }
    [self setNeedsDisplay: YES];
}

- (void) mouseUp: (NSEvent *)ev
{
    puntaHideDragGhost();
    dropTargetIdx = -1;
    PuntaFinderSidebar *sb = puntaFindSidebarInWindow([self window]);
    if (sb) [sb setDropTargetIndex: -1];
    PuntaDesktopView *dv = puntaFindDesktopView();
    if (dv) [dv setDropTargetIndex: -1];

    if (isMarquee) {
        isMarquee = NO;
        [self setNeedsDisplay: YES];
        return;
    }
    if (!isDragging || selectedIndex < 0 || selectedIndex >= (NSInteger)[entries count]) {
        isDragging = NO;
        if (pendingSingleSelect && selectedIndex >= 0) {
            [selectedIndices removeAllIndexes];
            [selectedIndices addIndex: (NSUInteger)selectedIndex];
            [self setNeedsDisplay: YES];
        }
        pendingSingleSelect = NO;
        return;
    }
    pendingSingleSelect = NO;
    isDragging = NO;
    NSPoint winPt = [ev locationInWindow];
    NSPoint pt = [self convertPoint: winPt fromView: nil];
    PuntaRootDropPoint dropPt = puntaRootDropPointFromEvent(ev);
    NSPoint sp = dropPt.cocoaPt;
    NSDictionary *srcItem = [entries objectAtIndex: (NSUInteger)selectedIndex];
    NSString *srcPath = [srcItem objectForKey: @"fullPath"];

    NSMutableArray *dragPaths = [NSMutableArray array];
    if ([selectedIndices count] > 0 && [selectedIndices containsIndex: (NSUInteger)selectedIndex]) {
        NSUInteger si = [selectedIndices firstIndex];
        while (si != NSNotFound) {
            NSString *spth = [[entries objectAtIndex: si] objectForKey: @"fullPath"];
            if (spth) [dragPaths addObject: spth];
            si = [selectedIndices indexGreaterThanIndex: si];
        }
    }
    if ([dragPaths count] == 0 && srcPath) [dragPaths addObject: srcPath];

    /* 1. Kenar çubuğu (Sidebar) üzerine bırakıldı mı? */
    if (sb) {
        NSInteger sbIdx = [sb indexAtWindowPoint: winPt];
        if (sbIdx >= 0) {
            NSString *sbPath = [sb pathAtIndex: sbIdx];
            if ([sbPath isEqualToString: @"puntatrash://"]) {
                sbPath = [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/Trash/files"];
                [[NSFileManager defaultManager] createDirectoryAtPath: sbPath withIntermediateDirectories: YES attributes: nil error: NULL];
            }
            PuntaTransferMode tMode = puntaTransferModeFromEvent(ev);
            BOOL anyOk = NO;
            if ([[sb pathAtIndex: sbIdx] isEqualToString: @"puntatrash://"]) {
                NSUInteger pi;
                for (pi = 0; pi < [dragPaths count]; pi++) {
                    NSString *p = [dragPaths objectAtIndex: pi];
                    if (puntaMoveToTrashPath(p)) {
                        [customPos removeObjectForKey: p];
                        anyOk = YES;
                    }
                }
            } else {
                BOOL didCopy = NO;
                if (sbPath && puntaTransferPathsToDirWithMode(dragPaths, sbPath, tMode, &didCopy)) {
                    NSUInteger pi;
                    for (pi = 0; pi < [dragPaths count]; pi++) {
                        [customPos removeObjectForKey: [dragPaths objectAtIndex: pi]];
                    }
                    anyOk = YES;
                }
            }
            if (anyOk) {
                if (dv) [dv reloadDesktopItems];
                if ([delegate respondsToSelector: @selector(actionRefresh:)]) {
                    [delegate performSelector: @selector(actionRefresh:) withObject: nil];
                }
                return;
            }
        }
    }

    /* 2. Önce Z-sırasına göre en üstteki Dock veya harici uygulama penceresini kontrol et (P45-01 / P47-05: dondurulmuş olay noktası!) */
    if (!puntaX11RootPointInWindow(dropPt, [self window])) {
        PuntaDropOutcome extOut = puntaHandleExternalTargetDropAtRootPoint(dragPaths, NO, dropPt);
        if (extOut != PuntaDropNoTarget) {
            if (extOut == PuntaDropCompleted || extOut == PuntaDropPartial) {
                if (dv) [dv reloadDesktopItems];
                if ([delegate respondsToSelector: @selector(actionRefresh:)]) {
                    [delegate performSelector: @selector(actionRefresh:) withObject: nil];
                }
            }
            return;
        }
    }

    /* 2.5. Başka bir açık Finder penceresine bırakıldı mı? */
    if (!puntaX11RootPointInWindow(dropPt, [self window])) {
        NSWindow *fw = puntaFindInProcessDirectoryWindowAtRootPoint(dropPt, [self window]);
        if (fw) {
            id del = [fw delegate];
            NSString *dstDir = [del currentDirectoryPath];
            PuntaTransferMode tMode = puntaTransferModeFromEvent(ev);
            BOOL didCopy = NO;
            BOOL anyOk = puntaTransferPathsToDirWithMode(dragPaths, dstDir, tMode, &didCopy);
            if (anyOk) {
                NSUInteger pi;
                for (pi = 0; pi < [dragPaths count]; pi++) {
                    [customPos removeObjectForKey: [dragPaths objectAtIndex: pi]];
                }
                [del reloadCurrentDirectory];
                if ([delegate respondsToSelector: @selector(actionRefresh:)]) {
                    [delegate performSelector: @selector(actionRefresh:) withObject: nil];
                }
            }
            return;
        }
    }

    /* 3. Finder penceresi dışına (Masaüstü / Çöp / Klasör / Disk) bırakıldı mı? */
    if (!NSPointInRect(sp, [[self window] frame]) && dv) {
        PuntaTransferMode tMode = puntaTransferModeFromEvent(ev);
        if ([dv handleExternalDropOfPaths: dragPaths atScreenPoint: sp withMode: tMode]) {
            NSUInteger pi;
            for (pi = 0; pi < [dragPaths count]; pi++) {
                [customPos removeObjectForKey: [dragPaths objectAtIndex: pi]];
            }
            if ([delegate respondsToSelector: @selector(actionRefresh:)]) {
                [delegate performSelector: @selector(actionRefresh:) withObject: nil];
            }
            return;
        }
    }

    if (viewMode != 0 && !NSPointInRect(pt, [self bounds])) {
        [self setNeedsDisplay: YES];
        return;
    }

    NSInteger dropIdx = [self indexAtPoint: pt];
    if (dropIdx >= 0 && dropIdx != selectedIndex && ![selectedIndices containsIndex: (NSUInteger)dropIdx] && dropIdx < (NSInteger)[entries count]) {
        NSDictionary *dstItem = [entries objectAtIndex: (NSUInteger)dropIdx];
        NSString *dstDir = [dstItem objectForKey: @"fullPath"];
        if ([dstDir hasSuffix: @".app"]) {
            puntaDeliverDropToApp(dstDir, nil, dragPaths);
            [self setNeedsDisplay: YES];
            return;
        }
        if ([[dstItem objectForKey: @"isDir"] boolValue]) {
            PuntaTransferMode tMode = puntaTransferModeFromEvent(ev);
            BOOL didCopy = NO;
            BOOL anyOk = puntaTransferPathsToDirWithMode(dragPaths, dstDir, tMode, &didCopy);
            if (anyOk) {
                NSUInteger pi;
                for (pi = 0; pi < [dragPaths count]; pi++) {
                    [customPos removeObjectForKey: [dragPaths objectAtIndex: pi]];
                }
                if ([delegate respondsToSelector: @selector(actionRefresh:)]) {
                    [delegate performSelector: @selector(actionRefresh:) withObject: nil];
                }
            }
            return;
        }
    }

    if (viewMode != 0) {
        [self setNeedsDisplay: YES];
        return;
    }

    CGFloat nx = pt.x - dragOffset.x;
    CGFloat ny = pt.y - dragOffset.y;
    if (nx < 4.0) nx = 4.0;
    if (ny < 4.0) ny = 4.0;
    if ([selectedIndices count] > 1 && [selectedIndices containsIndex: (NSUInteger)selectedIndex]) {
        int cols = (int)(([self bounds].size.width - 16.0) / 120.0);
        if (cols < 1) cols = 1;
        NSValue *curVal = [customPos objectForKey: srcPath];
        CGFloat ox = curVal ? [curVal pointValue].x : (12.0 + (selectedIndex % cols) * 120.0);
        CGFloat oy = curVal ? [curVal pointValue].y : (12.0 + (selectedIndex / cols) * 124.0);
        CGFloat dx = nx - ox, dy = ny - oy;
        NSUInteger si = [selectedIndices firstIndex];
        while (si != NSNotFound) {
            NSString *spth = [[entries objectAtIndex: si] objectForKey: @"fullPath"];
            NSValue *sv = [customPos objectForKey: spth];
            CGFloat sx = sv ? [sv pointValue].x : (12.0 + ((NSInteger)si % cols) * 120.0);
            CGFloat sy = sv ? [sv pointValue].y : (12.0 + ((NSInteger)si / cols) * 124.0);
            CGFloat fx = sx + dx, fy = sy + dy;
            if (fx < 4.0) fx = 4.0;
            if (fy < 4.0) fy = 4.0;
            if (spth) [customPos setObject: [NSValue valueWithPoint: NSMakePoint(fx, fy)] forKey: spth];
            si = [selectedIndices indexGreaterThanIndex: si];
        }
    } else {
        [customPos setObject: [NSValue valueWithPoint: NSMakePoint(nx, ny)] forKey: srcPath];
    }
    [self setNeedsDisplay: YES];
}

- (BOOL) acceptsFirstResponder { return YES; }

- (void) keyDown: (NSEvent *)ev
{
    NSString *chars = [ev characters];
    NSString *ign = [[ev charactersIgnoringModifiers] lowercaseString];
    NSUInteger flags = [ev modifierFlags];
    if (flags & (NSCommandKeyMask | NSControlKeyMask)) {
        if ([ign isEqualToString: @"c"]) {
            if (delegate && [delegate respondsToSelector: @selector(actionCopy:)]) [delegate performSelector: @selector(actionCopy:) withObject: nil];
            return;
        }
        if ([ign isEqualToString: @"x"]) {
            if (delegate && [delegate respondsToSelector: @selector(actionCut:)]) [delegate performSelector: @selector(actionCut:) withObject: nil];
            return;
        }
        if ([ign isEqualToString: @"v"]) {
            if (delegate && [delegate respondsToSelector: @selector(actionPaste:)]) [delegate performSelector: @selector(actionPaste:) withObject: nil];
            return;
        }
        if ([ign isEqualToString: @"z"]) {
            if (puntaPerformUndoLastAction() && [delegate respondsToSelector: @selector(actionRefresh:)]) {
                [delegate performSelector: @selector(actionRefresh:) withObject: nil];
            }
            return;
        }
        if ([ign isEqualToString: @"a"]) {
            [selectedIndices removeAllIndexes];
            NSUInteger i;
            for (i = 0; i < [entries count]; i++) [selectedIndices addIndex: i];
            if ([entries count] > 0) selectedIndex = 0;
            [self setNeedsDisplay: YES];
            return;
        }
    }
    if (!chars || [chars length] == 0 || [entries count] == 0) return;
    unichar ch = [chars characterAtIndex: 0];
    if (viewMode == 3) {
        if (ch == '\r' || ch == '\n') {
            NSDictionary *it = [self _selectedColumnEntry];
            NSString *fp = it ? [it objectForKey: @"fullPath"] : nil;
            BOOL isDir = it ? [[it objectForKey: @"isDir"] boolValue] : NO;
            BOOL isApp = puntaEntryIsApp(it);
            if (fp && (!isDir || puntaEntryIsPackage(it))) {
                if (isApp) {
                    puntaLaunchAppBundle(fp);
                } else if (delegate && [delegate respondsToSelector: @selector(openFileByTypeAtPath:)]) {
                    [delegate performSelector: @selector(openFileByTypeAtPath:) withObject: fp];
                }
            }
            return;
        }
        if (ch == NSUpArrowFunctionKey || ch == NSDownArrowFunctionKey) {
            if (activeCol >= 0 && activeCol < (NSInteger)[colEntries count]) {
                NSArray *list = [colEntries objectAtIndex: (NSUInteger)activeCol];
                if ([list count] > 0) {
                    NSInteger cur = [[colSelections objectAtIndex: (NSUInteger)activeCol] integerValue];
                    NSInteger nxt = (cur < 0) ? 0 : (ch == NSDownArrowFunctionKey ? cur + 1 : cur - 1);
                    if (nxt < 0) nxt = 0;
                    if (nxt >= (NSInteger)[list count]) nxt = (NSInteger)[list count] - 1;
                    [self _selectRow: nxt inColumn: activeCol];
                }
            }
            return;
        }
        if (ch == NSRightArrowFunctionKey) {
            if (activeCol + 1 < (NSInteger)[colEntries count]) {
                NSArray *nextList = [colEntries objectAtIndex: (NSUInteger)(activeCol + 1)];
                if ([nextList count] > 0) [self _selectRow: 0 inColumn: activeCol + 1];
            }
            return;
        }
        if (ch == NSLeftArrowFunctionKey) {
            if (activeCol > 0) {
                activeCol--;
                if (activeCol < (NSInteger)[colPaths count] && delegate &&
                    [delegate respondsToSelector: @selector(canvasDidChangeColumnPath:)]) {
                    [delegate performSelector: @selector(canvasDidChangeColumnPath:)
                                   withObject: [colPaths objectAtIndex: (NSUInteger)activeCol]];
                }
                [self setNeedsDisplay: YES];
            }
            return;
        }
    }
    if (ch == '\r' || ch == '\n') {
        if (selectedIndex >= 0 && delegate) [delegate canvasDidDoubleClickIndex: selectedIndex];
        return;
    }
    if (ch == ' ' && selectedIndex >= 0 && selectedIndex < (NSInteger)[entries count]) {
        NSString *p = [[entries objectAtIndex: (NSUInteger)selectedIndex] objectForKey: @"fullPath"];
        if (p) {
            NSString *esc = [p stringByReplacingOccurrencesOfString: @"'" withString: @"'\"'\"'"];
            NSString *cmd = [NSString stringWithFormat: @"openapp Preview '%@' >/dev/null 2>&1 &", esc];
            system([cmd UTF8String]);
        }
        return;
    }
    if (ch == NSF2FunctionKey && selectedIndex >= 0 && selectedIndex < (NSInteger)[entries count]) {
        [self beginInlineRenameAtIndex: selectedIndex];
        return;
    }
    if (ch == 0x7f || ch == 0x08 || ch == NSDeleteFunctionKey) {
        NSArray *paths = [self selectedPaths];
        if ([paths count] > 0) {
            if (flags & NSShiftKeyMask) {
                if (puntaPermanentDeletePaths(paths) && [delegate respondsToSelector: @selector(actionRefresh:)]) {
                    [delegate performSelector: @selector(actionRefresh:) withObject: nil];
                }
            } else {
                NSUInteger pi;
                for (pi = 0; pi < [paths count]; pi++) puntaMoveToTrashPath([paths objectAtIndex: pi]);
                if ([delegate respondsToSelector: @selector(actionRefresh:)]) {
                    [delegate performSelector: @selector(actionRefresh:) withObject: nil];
                }
            }
        }
        return;
    }
    if (ch == NSUpArrowFunctionKey || ch == NSDownArrowFunctionKey ||
        ch == NSLeftArrowFunctionKey || ch == NSRightArrowFunctionKey) {
        int cols = (viewMode == 0) ? (int)(([self bounds].size.width - 16.0) / 120.0) : 1;
        if (cols < 1) cols = 1;
        NSInteger next = (selectedIndex < 0) ? 0 : selectedIndex;
        if (ch == NSRightArrowFunctionKey) next++;
        else if (ch == NSLeftArrowFunctionKey) next--;
        else if (ch == NSDownArrowFunctionKey) next += cols;
        else if (ch == NSUpArrowFunctionKey) next -= cols;
        if (next < 0) next = 0;
        if (next >= (NSInteger)[entries count]) next = (NSInteger)[entries count] - 1;
        selectedIndex = next;
        if (!(flags & NSShiftKeyMask)) [selectedIndices removeAllIndexes];
        [selectedIndices addIndex: (NSUInteger)selectedIndex];
        [self setNeedsDisplay: YES];
    }
}

- (void) onCanvasCleanUp: (id)sender
{
    [customPos removeAllObjects];
    [self reloadData];
}

- (void) onCanvasSnapToGrid: (id)sender
{
    NSArray *keys = [customPos allKeys];
    NSUInteger i;
    for (i = 0; i < [keys count]; i++) {
        NSString *k = [keys objectAtIndex: i];
        NSPoint p = [[customPos objectForKey: k] pointValue];
        CGFloat sx = 12.0 + roundf((float)(p.x - 12.0) / 120.0f) * 120.0f;
        CGFloat sy = 12.0 + roundf((float)(p.y - 12.0) / 124.0f) * 124.0f;
        if (sx < 12.0) sx = 12.0;
        if (sy < 12.0) sy = 12.0;
        [customPos setObject: [NSValue valueWithPoint: NSMakePoint(sx, sy)] forKey: k];
    }
    [self setNeedsDisplay: YES];
}

- (void) rightMouseDown: (NSEvent *)ev
{
    gPuntaDesktopFocused = NO;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSDictionary *ctxItem = nil;
    if (viewMode == 3) {
        NSInteger col = (NSInteger)(pt.x / 210.0);
        NSInteger row = (NSInteger)((pt.y - 4.0) / 24.0);
        if (col >= 0 && col < (NSInteger)[colEntries count]) {
            NSArray *list = [colEntries objectAtIndex: (NSUInteger)col];
            if (row >= 0 && row < (NSInteger)[list count]) {
                [self _selectRow: row inColumn: col];
                ctxItem = [list objectAtIndex: (NSUInteger)row];
            }
        }
    } else {
        selectedIndex = [self indexAtPoint: pt];
        if (selectedIndex < 0 || ![selectedIndices containsIndex: (NSUInteger)selectedIndex]) {
            [selectedIndices removeAllIndexes];
            if (selectedIndex >= 0) [selectedIndices addIndex: (NSUInteger)selectedIndex];
        }
        if (selectedIndex >= 0 && selectedIndex < (NSInteger)[entries count]) {
            ctxItem = [entries objectAtIndex: (NSUInteger)selectedIndex];
        }
        [self setNeedsDisplay: YES];
    }

    NSMenu *m = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Finder", @"Finder")] autorelease];
    if (ctxItem) {
        NSString *fp = [ctxItem objectForKey: @"fullPath"];
        BOOL isDir = [[ctxItem objectForKey: @"isDir"] boolValue];
        [[m addItemWithTitle: PUNTAL(@"Open", @"Open") action: @selector(onCanvasCtxOpen:) keyEquivalent: @""] setTarget: self];
        if (isDir && puntaIsBundlePackageName(fp)) {
            [[m addItemWithTitle: PUNTAL(@"Show Package Contents", @"Show Package Contents") action: @selector(onCanvasCtxShowPackage:) keyEquivalent: @""] setTarget: self];
            if ([[fp lowercaseString] hasSuffix: @".app"]) {
                [[m addItemWithTitle: PUNTAL(@"Run as Administrator...", @"Run as Administrator...") action: @selector(onCanvasCtxRunAsRoot:) keyEquivalent: @""] setTarget: self];
            }
        } else if (!isDir) {
            [[m addItemWithTitle: PUNTAL(@"Open With...", @"Open With...") action: @selector(actionOpenWithSelection:) keyEquivalent: @""] setTarget: delegate];
        } else if (!([delegate respondsToSelector: @selector(isInTrash)] && [delegate isInTrash])) {
            [[m addItemWithTitle: PUNTAL(@"Open Terminal Here", @"Open Terminal Here") action: @selector(onCanvasCtxOpenTerminal:) keyEquivalent: @""] setTarget: self];
        }
        [[m addItemWithTitle: PUNTAL(@"Get Info", @"Get Info") action: @selector(actionGetInfo:) keyEquivalent: @""] setTarget: delegate];
        BOOL inTrash = ([delegate respondsToSelector: @selector(isInTrash)] && [delegate isInTrash]);
        if (inTrash && puntaTrashItemIsTopLevel(fp)) {
            [[m addItemWithTitle: PUNTAL(@"Put Back", @"Put Back") action: @selector(actionPutBack:) keyEquivalent: @""] setTarget: delegate];
        }
        BOOL isProtected = puntaIsProtectedPath(fp);
        [m addItem: [NSMenuItem separatorItem]];
        if (!isProtected && !inTrash) {
            [[m addItemWithTitle: PUNTAL(@"Rename...", @"Rename...") action: @selector(actionRename:) keyEquivalent: @""] setTarget: delegate];
        }
        [[m addItemWithTitle: PUNTAL(@"Copy", @"Copy") action: @selector(actionCopy:) keyEquivalent: @""] setTarget: delegate];
        if (!isProtected) {
            [[m addItemWithTitle: PUNTAL(@"Cut", @"Cut") action: @selector(actionCut:) keyEquivalent: @""] setTarget: delegate];
            [[m addItemWithTitle: PUNTAL(@"Duplicate", @"Duplicate") action: @selector(actionDuplicate:) keyEquivalent: @""] setTarget: delegate];
        }
        [[m addItemWithTitle: PUNTAL(@"Make Symlink", @"Make Symlink") action: @selector(actionMakeSymlink:) keyEquivalent: @""] setTarget: delegate];
        if (!isDir && !inTrash && puntaIsArchivePath(fp)) {
            [[m addItemWithTitle: PUNTAL(@"Extract Here", @"Extract Here") action: @selector(actionExtractHere:) keyEquivalent: @""] setTarget: delegate];
        }
        [[m addItemWithTitle: PUNTAL(@"Compress (.tar.gz)", @"Compress (.tar.gz)") action: @selector(actionCompress:) keyEquivalent: @""] setTarget: delegate];
        if (!isProtected) {
            if (!inTrash) [[m addItemWithTitle: PUNTAL(@"Move to Trash", @"Move to Trash") action: @selector(actionTrashOrEmpty:) keyEquivalent: @""] setTarget: delegate];
            [[m addItemWithTitle: PUNTAL(@"Delete Permanently...", @"Delete Permanently...") action: @selector(actionPermanentDelete:) keyEquivalent: @""] setTarget: delegate];
        }
    } else {
        BOOL inTrash = ([delegate respondsToSelector: @selector(isInTrash)] && [delegate isInTrash]);
        if (!inTrash) {
            [[m addItemWithTitle: PUNTAL(@"New Folder", @"New Folder") action: @selector(actionNewFolder:) keyEquivalent: @""] setTarget: delegate];
            [[m addItemWithTitle: PUNTAL(@"Open Terminal Here", @"Open Terminal Here") action: @selector(actionOpenTerminalHere:) keyEquivalent: @""] setTarget: delegate];
        }
        if (!inTrash) [[m addItemWithTitle: PUNTAL(@"Paste", @"Paste") action: @selector(actionPaste:) keyEquivalent: @""] setTarget: delegate];
        [[m addItemWithTitle: PUNTAL(@"Get Info", @"Get Info") action: @selector(actionGetCurrentFolderInfo:) keyEquivalent: @""] setTarget: delegate];
        [m addItem: [NSMenuItem separatorItem]];
        if (viewMode == 0) {
            [[m addItemWithTitle: PUNTAL(@"Clean Up Icons", @"Clean Up Icons") action: @selector(onCanvasCleanUp:) keyEquivalent: @""] setTarget: self];
            [[m addItemWithTitle: PUNTAL(@"Snap to Grid", @"Snap to Grid") action: @selector(onCanvasSnapToGrid:) keyEquivalent: @""] setTarget: self];
        }
        [[m addItemWithTitle: PUNTAL(@"Refresh", @"Refresh") action: @selector(actionRefresh:) keyEquivalent: @""] setTarget: delegate];
    }
    [NSMenu popUpContextMenu: m withEvent: ev forView: self];
}

- (void) onCanvasCtxOpen: (id)sender
{
    if (viewMode == 3) {
        NSDictionary *it = [self _selectedColumnEntry];
        NSString *fp = it ? [it objectForKey: @"fullPath"] : nil;
        BOOL isDir = it ? [[it objectForKey: @"isDir"] boolValue] : NO;
        BOOL isApp = puntaEntryIsApp(it);
        BOOL isPkg = puntaEntryIsPackage(it);
        if (!fp) return;
        if (isApp) {
            puntaLaunchAppBundle(fp);
        } else if (isDir && !isPkg && delegate && [delegate respondsToSelector: @selector(navigateToPath:pushHistory:)]) {
            [delegate navigateToPath: fp pushHistory: YES];
        } else if (delegate && [delegate respondsToSelector: @selector(openFileByTypeAtPath:)]) {
            [delegate performSelector: @selector(openFileByTypeAtPath:) withObject: fp];
        }
        return;
    }
    if (selectedIndex >= 0 && delegate) {
        [delegate canvasDidDoubleClickIndex: selectedIndex];
    }
}

- (void) onCanvasCtxShowPackage: (id)sender
{
    NSString *fp = nil;
    if (viewMode == 3) {
        fp = [[self _selectedColumnEntry] objectForKey: @"fullPath"];
    } else if (selectedIndex >= 0 && selectedIndex < (NSInteger)[entries count]) {
        fp = [[entries objectAtIndex: (NSUInteger)selectedIndex] objectForKey: @"fullPath"];
    }
    if (fp && delegate && [delegate respondsToSelector: @selector(navigateToPath:pushHistory:)]) {
        [delegate navigateToPath: fp pushHistory: YES];
    }
}

- (void) onCanvasCtxOpenTerminal: (id)sender
{
    NSString *fp = nil;
    if (viewMode == 3) {
        fp = [[self _selectedColumnEntry] objectForKey: @"fullPath"];
    } else if (selectedIndex >= 0 && selectedIndex < (NSInteger)[entries count]) {
        fp = [[entries objectAtIndex: (NSUInteger)selectedIndex] objectForKey: @"fullPath"];
    }
    if (fp) puntaOpenTerminalAtPath(fp);
}

- (void) cancelInlineRename
{
    if (inlineEditField) {
        [inlineEditField removeFromSuperview];
        DESTROY(inlineEditField);
    }
    inlineEditIdx = -1;
}

- (void) commitInlineRename
{
    if (!inlineEditField || inlineEditIdx < 0 || inlineEditIdx >= (NSInteger)[entries count]) {
        [self cancelInlineRename];
        return;
    }
    NSString *src = [[entries objectAtIndex: (NSUInteger)inlineEditIdx] objectForKey: @"fullPath"];
    NSString *newName = [inlineEditField stringValue];
    [self cancelInlineRename];
    if (puntaRenamePath(src, newName)) {
        if ([delegate respondsToSelector: @selector(actionRefresh:)]) {
            [delegate performSelector: @selector(actionRefresh:) withObject: nil];
        }
    }
}

- (void) beginInlineRenameAtIndex: (NSInteger)idx
{
    [self cancelInlineRename];
    if ([delegate respondsToSelector: @selector(isInTrash)] && [delegate isInTrash]) return;
    if (idx < 0 || idx >= (NSInteger)[entries count]) return;
    NSDictionary *it = [entries objectAtIndex: (NSUInteger)idx];
    NSString *fp = [it objectForKey: @"fullPath"];
    if (!fp) return;
    NSRect tfRect;
    if (viewMode == 0) {
        int cols = (int)(([self bounds].size.width - 16.0) / 120.0);
        if (cols < 1) cols = 1;
        int col = (int)(idx % cols);
        int row = (int)(idx / cols);
        CGFloat cx = 12.0 + col * 120.0;
        CGFloat cy = 12.0 + row * 124.0;
        NSValue *pv = [customPos objectForKey: fp];
        if (pv) { NSPoint p = [pv pointValue]; cx = p.x; cy = p.y; }
        tfRect = NSMakeRect(cx + 2.0, cy + 76.0, 108.0, 22.0);
    } else {
        CGFloat topY = (viewMode == 2) ? 22.0 : 4.0;
        CGFloat ry = topY + idx * 24.0;
        tfRect = NSMakeRect(30.0, ry + 1.0, 260.0, 22.0);
    }
    inlineEditIdx = idx;
    inlineEditField = [[NSTextField alloc] initWithFrame: tfRect];
    [inlineEditField setStringValue: [fp lastPathComponent]];
    [inlineEditField setFont: [NSFont systemFontOfSize: 11.0]];
    [inlineEditField setAlignment: (viewMode == 0) ? NSCenterTextAlignment : NSLeftTextAlignment];
    [inlineEditField setDelegate: (id)self];
    [inlineEditField setTarget: self];
    [inlineEditField setAction: @selector(onCanvasInlineRenameEnter:)];
    [self addSubview: inlineEditField];
    [[self window] makeFirstResponder: inlineEditField];
    [inlineEditField selectText: nil];
}

- (void) onCanvasInlineRenameEnter: (id)sender { [self commitInlineRename]; }

- (void) controlTextDidEndEditing: (NSNotification *)note
{
    if ([note object] == inlineEditField) {
        [self commitInlineRename];
    }
}

- (BOOL) control: (NSControl *)ctrl textView: (NSTextView *)tv doCommandBySelector: (SEL)sel
{
    if (ctrl == inlineEditField && sel == @selector(cancelOperation:)) {
        [self cancelInlineRename];
        [[self window] makeFirstResponder: self];
        return YES;
    }
    return NO;
}

- (void) onCanvasCtxRunAsRoot: (id)sender
{
    NSString *fp = nil;
    if (viewMode == 3) {
        fp = [[self _selectedColumnEntry] objectForKey: @"fullPath"];
    } else if (selectedIndex >= 0 && selectedIndex < (NSInteger)[entries count]) {
        fp = [[entries objectAtIndex: (NSUInteger)selectedIndex] objectForKey: @"fullPath"];
    }
    if (fp && [fp hasSuffix: @".app"]) {
        [NSTask launchedTaskWithLaunchPath: @"/usr/local/bin/punta-run-as-root"
                                 arguments: [NSArray arrayWithObject: fp]];
    }
}

@end

/* ============================================================================
 * Ana Dosya Yöneticisi Denetleyicisi
 * ============================================================================ */
@interface PuntaFlatIconButton : NSView
{
    int  kind;
    id   target;
    SEL  action;
    BOOL pressed;
    BOOL hovered;
}
- (id) initWithFrame: (NSRect)f kind: (int)k target: (id)t action: (SEL)a;
- (void) setTitle: (NSString *)t;
- (void) setTarget: (id)t;
- (void) setAction: (SEL)a;
@end

@implementation PuntaFlatIconButton

- (id) initWithFrame: (NSRect)f kind: (int)k target: (id)t action: (SEL)a
{
    self = [super initWithFrame: f];
    if (self) {
        kind = k;
        target = t;
        action = a;
    }
    return self;
}

- (void) setTitle: (NSString *)t { [self setToolTip: t]; }
- (void) setTarget: (id)t { target = t; }
- (void) setAction: (SEL)a { action = a; }
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    if (pressed) {
        [puntaColorControlPressedBg() set];
        [_puntaRoundRect(NSInsetRect(b, 1.0, 1.0), 4.0) fill];
    } else if (hovered) {
        [puntaColorControlHoverBg() set];
        [_puntaRoundRect(NSInsetRect(b, 1.0, 1.0), 4.0) fill];
    }

    NSColor *ink = puntaColorTextPrimary();
    [ink set];
    CGFloat cx = b.size.width / 2.0, cy = b.size.height / 2.0;

    if (((kind >= 5 && kind <= 7) || kind == 10) && b.size.width > 30.0) {
        cx -= 6.0;
        NSRect chevR = NSMakeRect(b.size.width - 13.0, cy - 6.0, 11.0, 12.0);
        if (!puntaDrawLucideGlyphCentered(@"chevron-down", chevR, 11.0, ink)) {
            NSBezierPath *dp = [NSBezierPath bezierPath];
            [dp moveToPoint: NSMakePoint(b.size.width - 11.0, cy + 1.5)];
            [dp lineToPoint: NSMakePoint(b.size.width - 7.5, cy - 2.5)];
            [dp lineToPoint: NSMakePoint(b.size.width - 4.0, cy + 1.5)];
            [dp setLineWidth: 1.4]; [dp stroke];
        }
    }

    NSString *lucideName = nil;
    if (kind == 0) lucideName = @"back";
    else if (kind == 1) lucideName = @"forward";
    else if (kind == 2) lucideName = @"chevron-up";
    else if (kind == 3) lucideName = @"chevron-down";
    else if (kind == 4) lucideName = @"search";
    else if (kind == 5) lucideName = @"layout-grid";
    else if (kind == 6) lucideName = @"list";
    else if (kind == 7) lucideName = @"table-properties";
    else if (kind == 8) lucideName = @"folder-plus";
    else if (kind == 9) lucideName = @"trash";
    else if (kind == 10) lucideName = @"columns-3";
    if (lucideName) {
        CGFloat iconPt = (kind == 3) ? 13.0 : 15.0;
        if (puntaDrawLucideGlyphCentered(lucideName, NSMakeRect(cx - 8.0, cy - 8.0, 16.0, 16.0), iconPt, ink)) {
            return;
        }
    }

    NSString *symName = nil;
    if (kind == 0) symName = @"chevron-left";
    else if (kind == 1) symName = @"chevron-right";
    else if (kind == 2) symName = @"chevron-up";
    else if (kind == 4) symName = @"search";
    else if (kind == 5) symName = @"layout-grid";
    else if (kind == 6) symName = @"list";
    else if (kind == 8) symName = @"folder-plus";
    else if (kind == 9) symName = @"trash";
    if (symName) {
        NSImage *symIm = puntaLoadNamedIcon(symName, YES);
        if (symIm) {
            [symIm drawInRect: NSMakeRect(cx - 8.0, cy - 8.0, 16.0, 16.0)
                     fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
            return;
        }
    }

    if (kind == 0) { /* Back */
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p moveToPoint: NSMakePoint(cx + 3.0, cy + 5.0)];
        [p lineToPoint: NSMakePoint(cx - 4.0, cy)];
        [p lineToPoint: NSMakePoint(cx + 3.0, cy - 5.0)];
        [p setLineWidth: 1.8]; [p stroke];
    } else if (kind == 1) { /* Forward */
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p moveToPoint: NSMakePoint(cx - 3.0, cy + 5.0)];
        [p lineToPoint: NSMakePoint(cx + 4.0, cy)];
        [p lineToPoint: NSMakePoint(cx - 3.0, cy - 5.0)];
        [p setLineWidth: 1.8]; [p stroke];
    } else if (kind == 2) { /* Up */
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p moveToPoint: NSMakePoint(cx - 5.0, cy - 2.0)];
        [p lineToPoint: NSMakePoint(cx, cy + 4.0)];
        [p lineToPoint: NSMakePoint(cx + 5.0, cy - 2.0)];
        [p setLineWidth: 1.8]; [p stroke];
    } else if (kind == 3) { /* Dropdown v */
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p moveToPoint: NSMakePoint(cx - 4.0, cy + 2.0)];
        [p lineToPoint: NSMakePoint(cx, cy - 3.0)];
        [p lineToPoint: NSMakePoint(cx + 4.0, cy + 2.0)];
        [p setLineWidth: 1.6]; [p stroke];
    } else if (kind == 4) { /* Magnifier */
        NSBezierPath *c = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(cx - 5.5, cy - 2.5, 9.0, 9.0)];
        [c setLineWidth: 1.6]; [c stroke];
        NSBezierPath *h = [NSBezierPath bezierPath];
        [h moveToPoint: NSMakePoint(cx + 2.0, cy - 1.5)];
        [h lineToPoint: NSMakePoint(cx + 6.0, cy - 5.5)];
        [h setLineWidth: 1.8]; [h stroke];
    } else if (kind == 5) { /* Icon Grid */
        NSRectFill(NSMakeRect(cx - 6.0, cy + 1.5, 5.0, 5.0));
        NSRectFill(NSMakeRect(cx + 1.0, cy + 1.5, 5.0, 5.0));
        NSRectFill(NSMakeRect(cx - 6.0, cy - 5.5, 5.0, 5.0));
        NSRectFill(NSMakeRect(cx + 1.0, cy - 5.5, 5.0, 5.0));
    } else if (kind == 6) { /* List */
        NSRectFill(NSMakeRect(cx - 6.0, cy + 4.0, 12.0, 2.0));
        NSRectFill(NSMakeRect(cx - 6.0, cy - 1.0, 12.0, 2.0));
        NSRectFill(NSMakeRect(cx - 6.0, cy - 6.0, 12.0, 2.0));
    } else if (kind == 7) { /* Detailed */
        NSRectFill(NSMakeRect(cx - 7.0, cy + 4.0, 6.0, 2.0));
        NSRectFill(NSMakeRect(cx + 1.0, cy + 4.0, 6.0, 2.0));
        NSRectFill(NSMakeRect(cx - 7.0, cy - 1.0, 6.0, 2.0));
        NSRectFill(NSMakeRect(cx + 1.0, cy - 1.0, 6.0, 2.0));
        NSRectFill(NSMakeRect(cx - 7.0, cy - 6.0, 6.0, 2.0));
        NSRectFill(NSMakeRect(cx + 1.0, cy - 6.0, 6.0, 2.0));
    } else if (kind == 8) { /* New Folder */
        [[NSColor colorWithCalibratedRed: 0.36 green: 0.58 blue: 0.84 alpha: 1.0] set];
        NSRectFill(NSMakeRect(cx - 7.0, cy - 5.0, 14.0, 9.0));
        NSRectFill(NSMakeRect(cx - 7.0, cy + 4.0, 6.0, 2.5));
        [[NSColor whiteColor] set];
        NSRectFill(NSMakeRect(cx - 2.5, cy - 1.5, 5.0, 1.5));
        NSRectFill(NSMakeRect(cx - 0.75, cy - 3.25, 1.5, 5.0));
    } else if (kind == 9) { /* Trash */
        NSFrameRect(NSMakeRect(cx - 5.0, cy - 6.0, 10.0, 10.0));
        NSRectFill(NSMakeRect(cx - 6.5, cy + 4.0, 13.0, 2.0));
        NSRectFill(NSMakeRect(cx - 2.5, cy + 6.0, 5.0, 1.5));
        NSRectFill(NSMakeRect(cx - 2.5, cy - 4.0, 1.5, 6.0));
        NSRectFill(NSMakeRect(cx + 1.0, cy - 4.0, 1.5, 6.0));
    } else if (kind == 10) { /* Columns (3 sütun ikonu) */
        NSFrameRect(NSMakeRect(cx - 7.0, cy - 6.0, 14.0, 12.0));
        NSRectFill(NSMakeRect(cx - 2.5, cy - 6.0, 1.2, 12.0));
        NSRectFill(NSMakeRect(cx + 2.0, cy - 6.0, 1.2, 12.0));
    }
}

- (void) setKind: (int)k { kind = k; [self setNeedsDisplay: YES]; }
- (void) mouseDown: (NSEvent *)ev { pressed = YES; [self setNeedsDisplay: YES]; }
- (void) mouseUp: (NSEvent *)ev
{
    BOOL inside = NSPointInRect([self convertPoint: [ev locationInWindow] fromView: nil], [self bounds]);
    pressed = NO;
    [self setNeedsDisplay: YES];
    if (inside && target && action) {
        [target performSelector: action withObject: self];
    }
}

@end

@interface PuntaOpenWithTableDS : NSObject <NSTableViewDataSource, NSTableViewDelegate>
{
    NSArray *apps;
}
- (id) initWithApps: (NSArray *)list;
@end

@implementation PuntaOpenWithTableDS
- (id) initWithApps: (NSArray *)list
{
    self = [super init];
    if (self) { apps = [list retain]; }
    return self;
}
- (void) dealloc { RELEASE(apps); [super dealloc]; }
- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv { (void)tv; return apps ? (NSInteger)[apps count] : 0; }
- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    (void)tv;
    if (!apps || row < 0 || row >= (NSInteger)[apps count]) return nil;
    NSDictionary *ad = [apps objectAtIndex: (NSUInteger)row];
    if ([[col identifier] isEqualToString: @"icon"]) return [ad objectForKey: @"icon"];
    return [ad objectForKey: @"name"] ?: @"";
}
- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell forTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    (void)col;
    if ([cell isKindOfClass: [NSTextFieldCell class]]) {
        NSTextFieldCell *tc = (NSTextFieldCell *)cell;
        [tc setDrawsBackground: YES];
        if ([tv selectedRow] == row) {
            [tc setBackgroundColor: puntaAccentColor(1.0)];
            [tc setTextColor: [NSColor whiteColor]];
        } else {
            [tc setBackgroundColor: ((row % 2) == 1)
                ? [NSColor colorWithCalibratedWhite: 0.955 alpha: 1.0]
                : [NSColor whiteColor]];
            [tc setTextColor: [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0]];
        }
    }
}
@end

@interface PuntaFinderController : NSObject <PuntaFinderSidebarDelegate, PuntaDesktopDelegate, PuntaFinderCanvasDelegate>
{
    PuntaDesktopWindow    *desktopWin;
    PuntaDesktopView      *desktopView;
    NSWindow            *win;
    PuntaFinderSidebar    *sidebar;
    NSTextField         *pathField;
    NSTextField         *searchField;
    id                   trashBtn;
    NSButton            *emptyTrashBarBtn;
    id                   viewDropBtn;
    PuntaFinderCanvasView *tableView;
    NSTextField         *statusLabel;
    NSInteger            savedViewMode;
    NSInteger            sortCol;
    BOOL                 sortAsc;

    NSString         *currentPath;
    NSString         *trashPath;
    NSMutableArray   *clipboardPaths;
    BOOL              clipboardIsCut;
    NSMutableArray   *entries;      /* @[ @{ name, fullPath, isDir, sizeStr, typeStr }, ... ] */
    NSMutableArray   *backStack;
    NSMutableArray   *fwdStack;
    NSMutableArray   *childControllers;
    PuntaDirWatcher    *dirWatcher;
    NSUInteger        dirLoadGen;
    NSMenu           *viewMenuRef;
    BOOL              viewMenuIsDesktop;
}
- (PuntaFinderController *) _activeWindowController;
- (void) actionEmptyTrashGlobal: (id)sender;
@end

static PuntaFinderController *gPuntaLastActiveFinderCtrl = nil;

@implementation PuntaFinderController

- (id) init
{
    self = [super init];
    if (self) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        sortCol = [ud objectForKey: @"PuntaFinderSortCol"] ? [ud integerForKey: @"PuntaFinderSortCol"] : 0;
        sortAsc = [ud objectForKey: @"PuntaFinderSortAsc"] ? [ud boolForKey: @"PuntaFinderSortAsc"] : YES;
        savedViewMode = [ud objectForKey: @"PuntaFinderViewMode"] ? [ud integerForKey: @"PuntaFinderViewMode"] : 0;
        if (savedViewMode < 0 || savedViewMode > 3) savedViewMode = 0;
        [[NSNotificationCenter defaultCenter] addObserver: self
                                                 selector: @selector(onWillEjectMount:)
                                                     name: @"PuntaWillEjectMount"
                                                   object: nil];
        [[NSNotificationCenter defaultCenter] addObserver: self
                                                 selector: @selector(onMountsChanged:)
                                                     name: @"PuntaMountsChanged"
                                                   object: nil];
        [[NSNotificationCenter defaultCenter] addObserver: self
                                                 selector: @selector(onCopyJobFinished:)
                                                     name: @"PuntaCopyJobFinished"
                                                   object: nil];
        [[NSNotificationCenter defaultCenter] addObserver: self
                                                 selector: @selector(onThumbReady:)
                                                     name: @"PuntaThumbnailReady"
                                                   object: nil];
    }
    return self;
}

- (void) dealloc
{
    if (gPuntaLastActiveFinderCtrl == self) gPuntaLastActiveFinderCtrl = nil;
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    [dirWatcher invalidate];
    RELEASE(dirWatcher);
    RELEASE(currentPath);
    RELEASE(trashPath);
    RELEASE(clipboardPaths);
    RELEASE(entries);
    RELEASE(backStack);
    RELEASE(fwdStack);
    RELEASE(childControllers);
    RELEASE(desktopView);
    RELEASE(desktopWin);
    RELEASE(win);
    [super dealloc];
}

- (BOOL) isInTrash
{
    if (!currentPath || !trashPath) return NO;
    return ([currentPath isEqualToString: trashPath] ||
            [currentPath hasPrefix: [trashPath stringByAppendingString: @"/"]]);
}

- (NSString *) displayPathForPath: (NSString *)p
{
    if (!p) return @"";
    if (trashPath) {
        if ([p isEqualToString: trashPath]) return @"trash://";
        NSString *tpSlash = [trashPath stringByAppendingString: @"/"];
        if ([p hasPrefix: tpSlash]) {
            return [@"trash://" stringByAppendingString: [p substringFromIndex: [tpSlash length]]];
        }
    }
    return p;
}

- (void) onMountsChanged: (NSNotification *)note
{
    [self reloadSidebarPlaces];
}

- (void) reloadSidebarPlaces
{
    if (!sidebar) return;
    NSString *home = NSHomeDirectory();
    NSString *desk = [home stringByAppendingPathComponent: @"Desktop"];
    NSString *dl   = [home stringByAppendingPathComponent: @"Downloads"];
    NSString *docs = [home stringByAppendingPathComponent: @"Documents"];
    NSString *tp   = trashPath ? trashPath : [home stringByAppendingPathComponent: @".local/share/Trash/files"];

    NSMutableArray *list = [NSMutableArray array];

    /* 1. Diskler */
    [list addObject: [NSArray arrayWithObjects: @"DISKS", @"__section__:disks", @"section", nil]];
    [list addObject: [NSArray arrayWithObjects: @"Root Disk", @"/", @"disk", nil]];
    NSString *mounts = computeMountsSignature();
    NSArray *mLines = [mounts componentsSeparatedByString: @"\n"];
    NSUInteger i;
    for (i = 0; i < [mLines count]; i++) {
        NSArray *cols = [[mLines objectAtIndex: i] componentsSeparatedByString: @" "];
        if ([cols count] < 3) continue;
        NSString *mp = [[cols objectAtIndex: 1] stringByReplacingOccurrencesOfString: @"\\040" withString: @" "];
        NSString *fs = [cols objectAtIndex: 2];
        if (puntaIsVisibleUserMount(mp, fs)) {
            NSString *lbl = [mp lastPathComponent];
            if ([lbl length] == 0) lbl = @"Volume";
            [list addObject: [NSArray arrayWithObjects: lbl, mp, @"disk", nil]];
        }
    }

    /* 2. Klasörler */
    [list addObject: [NSArray arrayWithObjects: @"FOLDERS", @"__section__:folders", @"section", nil]];
    [list addObject: [NSArray arrayWithObjects: @"Home",         home,            @"home",   nil]];
    [list addObject: [NSArray arrayWithObjects: @"Desktop",      desk,            @"folder", nil]];
    [list addObject: [NSArray arrayWithObjects: @"Downloads",    dl,              @"folder", nil]];
    [list addObject: [NSArray arrayWithObjects: @"Documents",    docs,            @"folder", nil]];
    [list addObject: [NSArray arrayWithObjects: @"Applications", @"/Applications", @"folder", nil]];
    [list addObject: [NSArray arrayWithObjects: @"Trash",        tp,              @"trash",  nil]];

    /* 3. Ağ Paylaşımları (yalnızca gerçekten bağlıysa göster) */
    if ([puntaMountPointForPath(@"/mnt/puntashare") isEqualToString: @"/mnt/puntashare"]) {
        [list addObject: [NSArray arrayWithObjects: @"NETWORK", @"__section__:network", @"section", nil]];
        [list addObject: [NSArray arrayWithObjects: @"Punta Share", @"/mnt/puntashare", @"share", nil]];
    }

    /* 4. Favoriler */
    [list addObject: [NSArray arrayWithObjects: @"FAVORITES", @"__section__:favorites", @"section", nil]];
    NSArray *favs = [[NSUserDefaults standardUserDefaults] arrayForKey: @"PuntaFinderFavorites"];
    for (i = 0; i < [favs count]; i++) {
        NSString *fp = [favs objectAtIndex: i];
        if ([[NSFileManager defaultManager] fileExistsAtPath: fp]) {
            NSString *lbl = [fp lastPathComponent];
            if ([lbl length] == 0) lbl = fp;
            [list addObject: [NSArray arrayWithObjects: lbl, fp, @"fav", nil]];
        }
    }

    [sidebar setPlaces: list];
    [sidebar highlightPath: currentPath];
}

- (void) addFavoritePath: (NSString *)path
{
    if (!path || [path length] == 0) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableArray *favs = [NSMutableArray arrayWithArray: ([ud arrayForKey: @"PuntaFinderFavorites"] ?: [NSArray array])];
    if (![favs containsObject: path]) {
        [favs addObject: path];
        [ud setObject: favs forKey: @"PuntaFinderFavorites"];
        [ud synchronize];
        [self reloadSidebarPlaces];
    }
}

- (void) sidebarAddCurrentToFavorites { [self addFavoritePath: currentPath]; }

- (void) sidebarChooseFavoriteFolder
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setCanChooseFiles: NO];
    [op setCanChooseDirectories: YES];
    if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
        [self addFavoritePath: [[op filenames] objectAtIndex: 0]];
    }
}

- (void) sidebarRemoveFavoritePath: (NSString *)path
{
    if (!path) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableArray *favs = [NSMutableArray arrayWithArray: ([ud arrayForKey: @"PuntaFinderFavorites"] ?: [NSArray array])];
    [favs removeObject: path];
    [ud setObject: favs forKey: @"PuntaFinderFavorites"];
    [ud synchronize];
    [self reloadSidebarPlaces];
}

static NSMutableArray *puntaBuildDirectoryEntries(NSString *dirPath, NSArray *names, NSString *filter, BOOL showHidden)
{
    NSMutableArray *dirs = [NSMutableArray array];
    NSMutableArray *files = [NSMutableArray array];
    NSUInteger i, count = [names count];

    for (i = 0; i < count; i++) {
        NSString *name = [names objectAtIndex: i];
        if ([name hasPrefix: @"."] && !showHidden) continue;
        if (puntaIsHiddenSystemEntryInDir(dirPath, name)) continue;
        if ([filter length] > 0 && [name rangeOfString: filter options: NSCaseInsensitiveSearch].location == NSNotFound) {
            continue;
        }

        NSString *full = [dirPath stringByAppendingPathComponent: name];
        struct stat st;
        BOOL isDir = NO;
        unsigned long long sz = 0;
        if (stat([full UTF8String], &st) != 0 && lstat([full UTF8String], &st) != 0) continue;
        isDir = S_ISDIR(st.st_mode) ? YES : NO;
        sz = (unsigned long long)st.st_size;

        BOOL isApp = isDir && [[name lowercaseString] hasSuffix: @".app"];
        BOOL isPkg = isDir && puntaIsBundlePackageName(name);
        NSString *dispName = isDir
            ? (isApp ? [NSString stringWithFormat: @"[APP]  %@", name]
                     : [NSString stringWithFormat: @"[DIR]  %@", name])
            : [NSString stringWithFormat: @"       %@", name];

        NSString *typeStr = isApp ? PUNTAL(@"Application", @"Application")
            : (isDir ? PUNTAL(@"Folder", @"Folder")
                     : ([[name pathExtension] length] > 0
                        ? [NSString stringWithFormat: @"%@ %@", [[name pathExtension] uppercaseString], PUNTAL(@"File", @"File")]
                        : PUNTAL(@"File", @"File")));

        NSDate *modDate = [NSDate dateWithTimeIntervalSince1970: (NSTimeInterval)st.st_mtime];
        NSDictionary *row = [NSDictionary dictionaryWithObjectsAndKeys:
            name, @"name",
            dispName, @"displayName",
            full, @"fullPath",
            [NSNumber numberWithBool: isDir], @"isDir",
            [NSNumber numberWithBool: isApp], @"isApp",
            [NSNumber numberWithBool: isPkg], @"isPackage",
            [NSNumber numberWithUnsignedLongLong: (isDir ? 0ULL : sz)], @"sizeBytes",
            (isDir ? @"--" : formatBytes(sz)), @"sizeStr",
            typeStr, @"typeStr",
            modDate, @"modDate",
            nil];

        if (isDir) [dirs addObject: row];
        else       [files addObject: row];
    }

    NSMutableArray *combined = [NSMutableArray arrayWithCapacity: [dirs count] + [files count]];
    [combined addObjectsFromArray: dirs];
    [combined addObjectsFromArray: files];
    return combined;
}

- (void) _updateStatusBarCount
{
    NSString *freeStr = @"";
    struct statvfs st;
    if (statvfs([currentPath UTF8String], &st) == 0) {
        unsigned long long avail = (unsigned long long)st.f_bavail * (unsigned long long)st.f_frsize;
        freeStr = [NSString stringWithFormat: @"\n%@ available", formatBytes(avail)];
    }
    [statusLabel setStringValue: [NSString stringWithFormat: @"%lu items%@",
                                  (unsigned long)[entries count], freeStr]];
}

- (void) _bgLoadDirectoryWorker: (NSDictionary *)req
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSNumber *genNum   = [req objectForKey: @"gen"];
    NSString *dirPath  = [req objectForKey: @"path"];
    NSArray  *names    = [req objectForKey: @"names"];
    NSString *filter   = [req objectForKey: @"filter"];
    BOOL showHidden    = [[req objectForKey: @"showHidden"] boolValue];

    NSMutableArray *built = puntaBuildDirectoryEntries(dirPath, names, filter, showHidden);
    NSDictionary *res = [NSDictionary dictionaryWithObjectsAndKeys:
        genNum, @"gen",
        built, @"entries",
        nil];
    [self performSelectorOnMainThread: @selector(_finishAsyncDirLoad:)
                           withObject: res
                        waitUntilDone: NO];
    [pool release];
}

- (void) _finishAsyncDirLoad: (NSDictionary *)res
{
    NSUInteger gen = [[res objectForKey: @"gen"] unsignedIntegerValue];
    if (gen != dirLoadGen) return;

    NSArray *built = [res objectForKey: @"entries"];
    [entries removeAllObjects];
    if (built) [entries addObjectsFromArray: built];
    [self applyCurrentSort];
    [tableView reloadData];
    [self _updateStatusBarCount];
}

- (void) reloadCurrentDirectory
{
    if (!win) return;
    dirLoadGen += 1;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *names = [fm directoryContentsAtPath: currentPath];
    if (!names) names = [NSArray array];

    NSString *filter = searchField ? [[searchField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    BOOL showHidden = [[NSUserDefaults standardUserDefaults] boolForKey: @"PuntaFinderShowHidden"];

    [self reloadSidebarPlaces];
    [pathField setStringValue: [self displayPathForPath: currentPath]];
    [sidebar highlightPath: ([self isInTrash] && trashPath) ? trashPath : currentPath];
    [tableView setRootPath: currentPath];

    if ([self isInTrash]) {
        [trashBtn setTitle: PUNTAL(@"Empty Trash", @"Empty Trash")];
        [trashBtn setToolTip: PUNTAL(@"Empty Trash", @"Empty Trash")];
        [emptyTrashBarBtn setHidden: NO];
        [win setTitle: [NSString stringWithFormat: @"%@ — %@", PUNTAL(@"Trash", @"Trash"), PUNTAL(@"Lighthouse", @"Lighthouse")]];
    } else {
        [trashBtn setTitle: PUNTAL(@"Trash", @"Trash")];
        [trashBtn setToolTip: PUNTAL(@"Move to Trash", @"Move to Trash")];
        [emptyTrashBarBtn setHidden: YES];
        NSString *leaf = [currentPath lastPathComponent];
        if ([currentPath isEqualToString: @"/"]) leaf = @"Root Disk";
        [win setTitle: [NSString stringWithFormat: @"%@ — %@", leaf, PUNTAL(@"Lighthouse", @"Lighthouse")]];
    }

    if ([names count] > 200) {
        [entries removeAllObjects];
        [tableView reloadData];
        [statusLabel setStringValue: PUNTAL(@"Loading...", @"Loading...")];
        NSDictionary *req = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSNumber numberWithUnsignedInteger: dirLoadGen], @"gen",
            currentPath, @"path",
            names, @"names",
            filter, @"filter",
            [NSNumber numberWithBool: showHidden], @"showHidden",
            nil];
        [NSThread detachNewThreadSelector: @selector(_bgLoadDirectoryWorker:)
                                 toTarget: self
                               withObject: req];
        return;
    }

    NSMutableArray *built = puntaBuildDirectoryEntries(currentPath, names, filter, showHidden);
    [entries removeAllObjects];
    [entries addObjectsFromArray: built];
    [self applyCurrentSort];
    [tableView reloadData];
    [self _updateStatusBarCount];
}

static NSInteger compareFinderEntries(id a, id b, void *ctx)
{
    NSInteger *cfg = (NSInteger *)ctx;
    NSInteger col = cfg[0];
    BOOL asc = (cfg[1] != 0);
    NSComparisonResult r = NSOrderedSame;
    if (col == 1) {
        unsigned long long sa = [[a objectForKey: @"sizeBytes"] unsignedLongLongValue];
        unsigned long long sb = [[b objectForKey: @"sizeBytes"] unsignedLongLongValue];
        r = (sa < sb) ? NSOrderedAscending : ((sa > sb) ? NSOrderedDescending : NSOrderedSame);
    } else if (col == 2) {
        r = [[a objectForKey: @"typeStr"] caseInsensitiveCompare: [b objectForKey: @"typeStr"]];
    }
    if (r == NSOrderedSame) {
        r = [[a objectForKey: @"name"] caseInsensitiveCompare: [b objectForKey: @"name"]];
    }
    return asc ? r : (NSInteger)(-r);
}

- (NSString *) currentDirectoryPath { return currentPath; }

- (NSInteger) sortColumn { return sortCol; }
- (BOOL) sortAscending { return sortAsc; }

- (void) applyCurrentSort
{
    NSInteger cfg[2] = { sortCol, sortAsc ? 1 : 0 };
    [entries sortUsingFunction: compareFinderEntries context: cfg];
}

- (void) sortByColumn: (NSInteger)col
{
    if (sortCol == col) sortAsc = !sortAsc;
    else { sortCol = col; sortAsc = YES; }
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger: sortCol forKey: @"PuntaFinderSortCol"];
    [ud setBool: sortAsc forKey: @"PuntaFinderSortAsc"];
    [ud synchronize];
    [self applyCurrentSort];
    [tableView setEntries: entries];
}

- (void) onCopyJobFinished: (NSNotification *)note
{
    if (win && [win isVisible]) {
        [self reloadCurrentDirectory];
    }
}

- (void) onWatchedDirChanged: (NSString *)path
{
    if (win && [win isVisible] && currentPath && path && [currentPath isEqualToString: path]) {
        [self reloadCurrentDirectory];
    }
}

- (void) onThumbReady: (NSNotification *)note
{
    if (tableView) [tableView setNeedsDisplay: YES];
}

- (void) onWillEjectMount: (NSNotification *)note
{
    NSString *mp = [note object];
    if (!mp || !currentPath) return;
    NSString *normCur = [currentPath stringByStandardizingPath];
    NSString *normMp  = [mp stringByStandardizingPath];
    if ([normCur isEqualToString: normMp] ||
        [normCur hasPrefix: [normMp stringByAppendingString: @"/"]]) {
        if (win) {
            [self navigateToPath: NSHomeDirectory() pushHistory: YES];
        } else {
            ASSIGN(currentPath, NSHomeDirectory());
        }
    }
}

- (void) canvasDidChangeColumnPath: (NSString *)path
{
    if (!path || [path length] == 0) return;
    ASSIGN(currentPath, path);
    if (pathField) [pathField setStringValue: [self displayPathForPath: path]];
    if (win) {
        NSString *leaf = [path isEqualToString: @"/"] ? @"Root Disk" : [path lastPathComponent];
        [win setTitle: [NSString stringWithFormat: @"%@ — %@", leaf, PUNTAL(@"Lighthouse", @"Lighthouse")]];
    }
    if (sidebar && [sidebar respondsToSelector: @selector(selectPath:)]) {
        [sidebar selectPath: path];
    }
}

- (void) navigateToPath: (NSString *)path pushHistory: (BOOL)push
{
    if (!path || [path length] == 0) return;
    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath: path isDirectory: &isDir] || !isDir) {
        return;
    }
    if (push && currentPath && ![currentPath isEqualToString: path]) {
        [backStack addObject: currentPath];
        [fwdStack removeAllObjects];
    }
    ASSIGN(currentPath, path);
    if (!dirWatcher) {
        dirWatcher = [[PuntaDirWatcher watchPath: path target: self action: @selector(onWatchedDirChanged:)] retain];
    } else {
        [dirWatcher setPath: path];
    }
    if (!win) {
        [self ensureFinderWindow];
    }
    [self reloadCurrentDirectory];
}

/* NSTableView DataSource */
- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
    return (NSInteger)[entries count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    if (row < 0 || row >= (NSInteger)[entries count]) return @"";
    NSDictionary *item = [entries objectAtIndex: (NSUInteger)row];
    NSString *ident = [col identifier];
    if ([ident isEqualToString: @"name"]) return [item objectForKey: @"displayName"];
    if ([ident isEqualToString: @"size"]) return [item objectForKey: @"sizeStr"];
    if ([ident isEqualToString: @"type"]) return [item objectForKey: @"typeStr"];
    return @"";
}

/* Metin Dosyası Hızlı Önizleme Penceresi */
- (void) openTextPreviewForPath: (NSString *)path
{
    NSString *content = [NSString stringWithContentsOfFile: path];
    if (!content) {
        NSRunAlertPanel(PUNTAL(@"Lighthouse", @"Lighthouse"),
                        PUNTAL(@"Could not open this file as text.", @"Could not open this file as text."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return;
    }
    NSWindow *pw = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(160, 120, 560, 400)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [pw setTitle: [path lastPathComponent]];
    [pw setReleasedWhenClosed: YES];

    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, 560, 400)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setAutohidesScrollers: YES];
    [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    NSTextView *tv = [[[NSTextView alloc] initWithFrame: NSMakeRect(0, 0, 540, 400)] autorelease];
    [tv setFont: [NSFont userFixedPitchFontOfSize: 11.5]];
    [tv setString: content];
    [tv setEditable: NO];
    [sv setDocumentView: tv];

    [pw setContentView: sv];
    [pw makeKeyAndOrderFront: nil];
}

- (void) actionDoubleClickRow: (id)sender
{
    NSInteger row = [tableView selectedRow];
    if (row < 0 || row >= (NSInteger)[entries count]) return;
    NSDictionary *item = [entries objectAtIndex: (NSUInteger)row];
    NSString *full = [item objectForKey: @"fullPath"];
    BOOL isDir = [[item objectForKey: @"isDir"] boolValue];

    if (puntaEntryIsApp(item)) {
        puntaLaunchAppBundle(full);
        return;
    }
    if (isDir) {
        [self navigateToPath: full pushHistory: YES];
        return;
    }

    [self openFileByTypeAtPath: full];
}

/* Araç Çubuğu & Menü İşlemleri */
- (void) actionViewDropdown: (id)sender
{
    NSMenu *m = [[[NSMenu alloc] initWithTitle: PUNTAL(@"View", @"View")] autorelease];
    NSInteger cur = [tableView viewMode];
    NSMenuItem *i0 = [m addItemWithTitle: (cur == 0 ? @"✓ Icons" : @"   Icons")
                                  action: @selector(actionViewIcons:)
                           keyEquivalent: @""];
    NSMenuItem *i1 = [m addItemWithTitle: (cur == 1 ? @"✓ List" : @"   List")
                                  action: @selector(actionViewList:)
                           keyEquivalent: @""];
    NSMenuItem *i2 = [m addItemWithTitle: (cur == 2 ? @"✓ Detailed List" : @"   Detailed List")
                                  action: @selector(actionViewDetailed:)
                           keyEquivalent: @""];
    NSMenuItem *i3 = [m addItemWithTitle: (cur == 3 ? @"✓ Columns" : @"   Columns")
                                  action: @selector(actionViewColumns:)
                           keyEquivalent: @""];
    [i0 setTarget: self]; [i1 setTarget: self]; [i2 setTarget: self]; [i3 setTarget: self];
    NSPoint pt = [viewDropBtn convertPoint: NSMakePoint(0, 0) toView: nil];
    NSEvent *ev = [NSEvent mouseEventWithType: NSLeftMouseDown
                                     location: pt
                                modifierFlags: 0
                                    timestamp: 0
                                 windowNumber: [win windowNumber]
                                      context: nil
                                  eventNumber: 0
                                   clickCount: 1
                                     pressure: 1.0];
    [NSMenu popUpContextMenu: m withEvent: ev forView: viewDropBtn];
}

- (void) actionPickQuickPath: (id)sender
{
    NSString *p = [sender representedObject];
    if (p) [self navigateToPath: p pushHistory: YES];
}

- (void) actionPathDropdown: (id)sender
{
    NSMenu *m = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Paths", @"Paths")] autorelease];
    NSString *home = NSHomeDirectory();
    NSArray *quick = [NSArray arrayWithObjects:
        home,
        [home stringByAppendingPathComponent: @"Desktop"],
        [home stringByAppendingPathComponent: @"Documents"],
        [home stringByAppendingPathComponent: @"Downloads"],
        @"/mnt/puntashare",
        @"/",
        nil];
    NSMutableArray *seen = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [quick count]; i++) {
        NSString *p = [quick objectAtIndex: i];
        if (![seen containsObject: p]) {
            [seen addObject: p];
            NSMenuItem *it = [m addItemWithTitle: p action: @selector(actionPickQuickPath:) keyEquivalent: @""];
            [it setTarget: self]; [it setRepresentedObject: p];
        }
    }
    if ([backStack count] > 0) {
        [m addItem: [NSMenuItem separatorItem]];
        NSInteger k;
        for (k = (NSInteger)[backStack count] - 1; k >= 0 && [seen count] < 12; k--) {
            NSString *p = [backStack objectAtIndex: (NSUInteger)k];
            if (![seen containsObject: p]) {
                [seen addObject: p];
                NSMenuItem *it = [m addItemWithTitle: [self displayPathForPath: p] action: @selector(actionPickQuickPath:) keyEquivalent: @""];
                [it setTarget: self]; [it setRepresentedObject: p];
            }
        }
    }
    NSPoint pt = [pathField convertPoint: NSMakePoint(0, 0) toView: nil];
    NSEvent *ev = [NSEvent mouseEventWithType: NSLeftMouseDown
                                     location: pt
                                modifierFlags: 0
                                    timestamp: 0
                                 windowNumber: [win windowNumber]
                                      context: nil
                                  eventNumber: 0
                                   clickCount: 1
                                     pressure: 1.0];
    [NSMenu popUpContextMenu: m withEvent: ev forView: pathField];
}

- (void) actionBack: (id)sender
{
    if ([backStack count] == 0) return;
    NSString *prev = [[[backStack lastObject] retain] autorelease];
    [backStack removeLastObject];
    if (currentPath) [fwdStack addObject: currentPath];
    [self navigateToPath: prev pushHistory: NO];
}

- (void) actionForward: (id)sender
{
    if ([fwdStack count] == 0) return;
    NSString *next = [[[fwdStack lastObject] retain] autorelease];
    [fwdStack removeLastObject];
    if (currentPath) [backStack addObject: currentPath];
    [self navigateToPath: next pushHistory: NO];
}

- (void) actionUp: (id)sender
{
    if (!currentPath || [currentPath isEqualToString: @"/"]) return;
    /* Trash is a virtual root (trash://): never climb up into ~/.local/share/Trash */
    if (trashPath && [currentPath isEqualToString: trashPath]) return;
    [self navigateToPath: [currentPath stringByDeletingLastPathComponent] pushHistory: YES];
}

- (void) actionGoPath: (id)sender
{
    NSString *raw = [[pathField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trashPath && ([raw isEqualToString: @"trash://"] || [raw isEqualToString: @"trash:"])) {
        [self navigateToPath: trashPath pushHistory: YES];
        return;
    }
    if (trashPath && [raw hasPrefix: @"trash://"]) {
        NSString *sub = [raw substringFromIndex: 8];
        while ([sub hasPrefix: @"/"]) sub = [sub substringFromIndex: 1];
        NSString *candidate = ([sub length] > 0) ? [trashPath stringByAppendingPathComponent: sub] : trashPath;
        NSString *root = [trashPath stringByResolvingSymlinksInPath];
        NSString *resolved = [candidate stringByResolvingSymlinksInPath];
        if (![resolved isEqualToString: root] &&
            ![resolved hasPrefix: [root stringByAppendingString: @"/"]]) {
            [pathField setStringValue: [self displayPathForPath: currentPath]];
            return;
        }
        [self navigateToPath: resolved pushHistory: YES];
        return;
    }
    [self navigateToPath: raw pushHistory: YES];
}

- (void) actionNewFolder: (id)sender
{
    if ([self isInTrash]) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *base = @"New Folder";
    NSString *dest = [currentPath stringByAppendingPathComponent: base];
    int n = 2;
    while ([fm fileExistsAtPath: dest]) {
        dest = [currentPath stringByAppendingPathComponent:
                [NSString stringWithFormat: @"%@ %d", base, n++]];
    }
    [fm createDirectoryAtPath: dest attributes: nil];
    [self reloadCurrentDirectory];
}

- (void) actionTrashOrEmpty: (id)sender
{
    PuntaFinderController *ac = [self _activeWindowController] ?: self;
    if ([ac isInTrash]) {
        [ac actionEmptyTrashGlobal: sender];
        return;
    }

    NSArray *paths = [ac->tableView selectedPaths];
    if ([paths count] == 0) return;
    BOOL anyOk = NO;
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        if (puntaMoveToTrashPath([paths objectAtIndex: i])) anyOk = YES;
    }
    if (anyOk) {
        [ac reloadCurrentDirectory];
    }
}

- (PuntaFinderController *) _activeWindowController
{
    NSWindow *kw = [NSApp keyWindow];
    if (kw && kw == desktopWin) return nil;
    if (kw && [kw isVisible]) {
        if (kw == win) return self;
        NSUInteger i;
        for (i = 0; i < [childControllers count]; i++) {
            PuntaFinderController *c = [childControllers objectAtIndex: i];
            if (c && c->win == kw) return c;
        }
    }
    NSWindow *mw = [NSApp mainWindow];
    if (mw && mw != desktopWin && [mw isVisible]) {
        if (mw == win) return self;
        NSUInteger i;
        for (i = 0; i < [childControllers count]; i++) {
            PuntaFinderController *c = [childControllers objectAtIndex: i];
            if (c && c->win == mw) return c;
        }
    }
    if (!gPuntaDesktopFocused) {
        if (gPuntaLastActiveFinderCtrl) {
            if (gPuntaLastActiveFinderCtrl == self && win && [win isVisible]) {
                return self;
            }
            NSUInteger i;
            for (i = 0; i < [childControllers count]; i++) {
                PuntaFinderController *c = [childControllers objectAtIndex: i];
                if (c == gPuntaLastActiveFinderCtrl && c->win && [c->win isVisible]) {
                    return c;
                }
            }
        }
        NSInteger ri;
        for (ri = (NSInteger)[childControllers count] - 1; ri >= 0; ri--) {
            PuntaFinderController *c = [childControllers objectAtIndex: (NSUInteger)ri];
            if (c && c->win && [c->win isVisible]) return c;
        }
        if (win && [win isVisible]) return self;
    }
    return nil;
}

- (void) actionGetCurrentFolderInfo: (id)sender
{
    if (currentPath) puntaShowGetInfoForPath(currentPath);
}

- (void) actionOpenTerminalHere: (id)sender
{
    if (currentPath && ![self isInTrash]) {
        puntaOpenTerminalAtPath(currentPath);
    }
}

- (void) actionGetInfo: (id)sender
{
    PuntaFinderController *ac = [self _activeWindowController];
    if (ac) {
        NSArray *selPaths = ac->tableView ? [ac->tableView selectedPaths] : nil;
        if (selPaths && [selPaths count] > 0) {
            puntaShowGetInfoForPath([selPaths objectAtIndex: 0]);
        } else if (ac->currentPath) {
            puntaShowGetInfoForPath(ac->currentPath);
        }
        return;
    }
    if (desktopView && [desktopView selectedPath]) {
        puntaShowGetInfoForPath([desktopView selectedPath]);
    } else if (currentPath && win && [win isVisible]) {
        puntaShowGetInfoForPath(currentPath);
    } else {
        puntaShowGetInfoForPath([NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"]);
    }
}

- (void) actionPutBack: (id)sender
{
    PuntaFinderController *ac = [self _activeWindowController] ?: self;
    if (![ac isInTrash]) return;
    NSArray *paths = [ac->tableView selectedPaths];
    BOOL anyOk = NO;
    for (NSString *p in paths) {
        if (puntaPutBackTrashItem(p)) anyOk = YES;
    }
    if (anyOk) {
        if (![[NSFileManager defaultManager] fileExistsAtPath: ac->currentPath]) {
            [ac navigateToPath: ac->trashPath pushHistory: YES];
        } else {
            [ac reloadCurrentDirectory];
        }
        if (desktopView) [desktopView reloadDesktopItems];
    }
}

- (void) _onConnDlgOK: (id)sender     { [NSApp stopModalWithCode: NSOKButton]; }
- (void) _onConnDlgCancel: (id)sender { [NSApp stopModalWithCode: NSCancelButton]; }

- (void) actionConnectToServer: (id)sender
{
    [self performSelector: @selector(_runConnectToServerDialog) withObject: nil afterDelay: 0.02];
}

- (void) _runConnectToServerDialog
{
    [NSApp activateIgnoringOtherApps: YES];
    NSRect sr = puntaActiveMonitorFrame();
    CGFloat w = 440.0, h = 152.0;
    NSWindow *dlg = [[[NSWindow alloc]
        initWithContentRect: NSMakeRect(sr.origin.x + floor((sr.size.width - w) * 0.5),
                                        sr.origin.y + floor((sr.size.height - h) * 0.5), w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO] autorelease];
    [dlg setTitle: PUNTAL(@"Connect to Server", @"Connect to Server")];
    NSView *cv = [dlg contentView];

    NSTextField *lbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 98, w - 32, 36)] autorelease];
    [lbl setStringValue: PUNTAL(@"ConnectServerPrompt", @"Enter a server address (e.g. smb://server/share or sftp://user@host/path):")];
    [lbl setFont: [NSFont systemFontOfSize: 12.0]];
    [lbl setBezeled: NO]; [lbl setDrawsBackground: NO]; [lbl setEditable: NO]; [lbl setSelectable: NO];
    [cv addSubview: lbl];

    NSTextField *urlField = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 62, w - 32, 24)] autorelease];
    [urlField setStringValue: @"smb://"];
    [cv addSubview: urlField];

    NSButton *cancelB = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 200, 16, 86, 26)] autorelease];
    [cancelB setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [cancelB setTarget: self]; [cancelB setAction: @selector(_onConnDlgCancel:)];
    [cv addSubview: cancelB];

    NSButton *connB = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 106, 16, 90, 26)] autorelease];
    [connB setTitle: PUNTAL(@"Connect", @"Connect")];
    [connB setKeyEquivalent: @"\r"];
    [connB setTarget: self]; [connB setAction: @selector(_onConnDlgOK:)];
    [cv addSubview: connB];

    [dlg makeFirstResponder: urlField];
    [dlg makeKeyAndOrderFront: nil];
    NSInteger res = [NSApp runModalForWindow: dlg];
    NSString *url = (res == NSOKButton)
        ? [[urlField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]]
        : nil;
    [dlg orderOut: nil];
    if (!url || [url length] == 0) return;

    NSString *esc = puntaShellQuote(url);
    NSString *netDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Network"];
    [[NSFileManager defaultManager] createDirectoryAtPath: netDir withIntermediateDirectories: YES attributes: nil error: NULL];
    NSString *logPath = puntaRuntimePath(@"mount.log") ?: @"/dev/null";

    if (system("command -v gio >/dev/null 2>&1") == 0) {
        NSString *cmd = [NSString stringWithFormat: @"gio mount %@ >%@ 2>&1", esc, puntaShellQuote(logPath)];
        if (system([cmd UTF8String]) == 0) {
            NSString *gvfsDir = [NSString stringWithFormat: @"/run/user/%d/gvfs", (int)getuid()];
            NSArray *mpts = [[NSFileManager defaultManager] directoryContentsAtPath: gvfsDir];
            if ([mpts count] > 0) {
                [self ensureFinderWindow];
                [self navigateToPath: [gvfsDir stringByAppendingPathComponent: [mpts lastObject]] pushHistory: YES];
                return;
            }
        }
    }

    if ([url hasPrefix: @"sftp://"]) {
        NSString *rest = [url substringFromIndex: 7];
        NSString *hostPart = [[rest componentsSeparatedByString: @"/"] objectAtIndex: 0];
        NSString *mp = [netDir stringByAppendingPathComponent: hostPart];
        [[NSFileManager defaultManager] createDirectoryAtPath: mp withIntermediateDirectories: YES attributes: nil error: NULL];
        NSString *cmd = [NSString stringWithFormat: @"sshfs %@ %@ >%@ 2>&1",
                         puntaShellQuote([hostPart stringByAppendingString: @":"]), puntaShellQuote(mp), puntaShellQuote(logPath)];
        if (system([cmd UTF8String]) == 0) {
            [self ensureFinderWindow];
            [self navigateToPath: mp pushHistory: YES];
            return;
        }
    } else if ([url hasPrefix: @"smb://"]) {
        NSString *rest = [url substringFromIndex: 6];
        NSString *unc = [NSString stringWithFormat: @"//%@", rest];
        NSString *mpName = [rest stringByReplacingOccurrencesOfString: @"/" withString: @"_"];
        NSString *mp = [netDir stringByAppendingPathComponent: mpName];
        [[NSFileManager defaultManager] createDirectoryAtPath: mp withIntermediateDirectories: YES attributes: nil error: NULL];
        NSString *cmd = [NSString stringWithFormat:
            @"SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A mount -t cifs %@ %@ -o guest >%@ 2>&1",
            puntaShellQuote(unc), puntaShellQuote(mp), puntaShellQuote(logPath)];
        if (system([cmd UTF8String]) == 0) {
            [self ensureFinderWindow];
            [self navigateToPath: mp pushHistory: YES];
            return;
        }
    }

    NSString *errLog = [NSString stringWithContentsOfFile: logPath encoding: NSUTF8StringEncoding error: nil];
    NSRunAlertPanel(PUNTAL(@"Connect to Server", @"Connect to Server"),
                    PUNTAL(@"Could not connect to %@.\n%@", @"Could not connect to %@.\n%@"),
                    PUNTAL(@"OK", @"OK"), nil, nil,
                    url, (errLog ? errLog : PUNTAL(@"Ensure gvfs-backends, sshfs, or cifs-utils is installed.", @"Ensure gvfs-backends, sshfs, or cifs-utils is installed.")));
}

- (void) actionOpenTrash: (id)sender
{
    [self openSeparateWindowAtPath: trashPath];
}

- (void) actionEmptyTrashGlobal: (id)sender
{
    NSArray *items = puntaAllTrashItemPaths();
    if ([items count] == 0) {
        NSRunAlertPanel(PUNTAL(@"Empty Trash", @"Empty Trash"),
                        PUNTAL(@"The Trash is already empty.", @"The Trash is already empty."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return;
    }
    if (NSRunAlertPanel(PUNTAL(@"Empty Trash", @"Empty Trash"),
                        PUNTAL(@"Are you sure you want to permanently erase the %lu item(s) in the Trash?", @"Are you sure you want to permanently erase the %lu item(s) in the Trash?"),
                        PUNTAL(@"Cancel", @"Cancel"),
                        PUNTAL(@"Empty Trash", @"Empty Trash"), nil, (unsigned long)[items count]) == NSAlertAlternateReturn) {
        BOOL allRemoved = puntaEmptyAllTrashes();
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaTrashChanged" object: nil];
        if (desktopView) [desktopView reloadDesktopItems];
        PuntaFinderController *ac = [self _activeWindowController] ?: self;
        if ([ac isInTrash] && ![[NSFileManager defaultManager] fileExistsAtPath: ac->currentPath]) {
            [ac navigateToPath: ac->trashPath pushHistory: YES];
        } else {
            [ac reloadCurrentDirectory];
        }
        if (!allRemoved) {
            NSRunAlertPanel(PUNTAL(@"File Operation Error", @"File Operation Error"),
                            PUNTAL(@"OperationFailed", @"Operation failed."),
                            PUNTAL(@"OK", @"OK"), nil, nil);
        }
    }
}

- (NSWindow *) finderWindow { return win; }

- (void) setClipboardPaths: (NSArray *)paths isCut: (BOOL)isCut
{
    if (!paths || [paths count] == 0) return;
    if (!gPuntaClipboardPaths) gPuntaClipboardPaths = [[NSMutableArray alloc] init];
    [gPuntaClipboardPaths removeAllObjects];
    [gPuntaClipboardPaths addObjectsFromArray: paths];
    gPuntaClipboardIsCut = isCut;
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb declareTypes: [NSArray arrayWithObject: NSFilenamesPboardType] owner: nil];
    [pb setPropertyList: gPuntaClipboardPaths forType: NSFilenamesPboardType];
}

- (PuntaFinderController *) targetWindowControllerForEdit
{
    NSWindow *kw = [NSApp keyWindow];
    if (kw == win) return self;
    NSUInteger i;
    for (i = 0; i < [childControllers count]; i++) {
        PuntaFinderController *c = [childControllers objectAtIndex: i];
        if ([c finderWindow] == kw) return c;
    }
    return ([win isVisible] && [win isKeyWindow]) ? self : nil;
}

- (void) actionCopy: (id)sender
{
    if (gPuntaDesktopFocused && desktopView) {
        [self setClipboardPaths: [desktopView selectedDesktopPaths] isCut: NO];
        return;
    }
    PuntaFinderController *tc = [self targetWindowControllerForEdit];
    if (!tc && desktopView) {
        [self setClipboardPaths: [desktopView selectedDesktopPaths] isCut: NO];
        return;
    }
    if (!tc) tc = self;
    [self setClipboardPaths: [tc->tableView selectedPaths] isCut: NO];
}

- (void) actionCut: (id)sender
{
    if (gPuntaDesktopFocused && desktopView) {
        [self setClipboardPaths: [desktopView selectedDesktopPaths] isCut: YES];
        return;
    }
    PuntaFinderController *tc = [self targetWindowControllerForEdit];
    if (!tc && desktopView) {
        [self setClipboardPaths: [desktopView selectedDesktopPaths] isCut: YES];
        return;
    }
    if (!tc) tc = self;
    [self setClipboardPaths: [tc->tableView selectedPaths] isCut: YES];
}

- (void) refreshAfterCopy: (id)unused
{
    [self reloadCurrentDirectory];
    [desktopView reloadDesktopItems];
}

- (void) actionPaste: (id)sender
{
    if (gPuntaDesktopFocused) {
        [self desktopPasteToDesktop];
        return;
    }
    PuntaFinderController *tc = [self targetWindowControllerForEdit];
    if (!tc) {
        [self desktopPasteToDesktop];
        return;
    }
    NSString *dstDir = tc->currentPath;
    if (!dstDir || [tc isInTrash]) return;
    NSArray *sources = (gPuntaClipboardPaths && [gPuntaClipboardPaths count] > 0)
        ? gPuntaClipboardPaths
        : [[NSPasteboard generalPasteboard] propertyListForType: NSFilenamesPboardType];
    if (!sources || [sources count] == 0) return;

    BOOL anyOk = puntaPastePaths(sources, dstDir, gPuntaClipboardIsCut);
    if (gPuntaClipboardIsCut && anyOk) {
        [gPuntaClipboardPaths removeAllObjects];
        gPuntaClipboardIsCut = NO;
    }
    if (anyOk) {
        [tc reloadCurrentDirectory];
        [desktopView reloadDesktopItems];
    }
}

- (void) actionDuplicate: (id)sender
{
    NSArray *paths = [tableView selectedPaths];
    if ([paths count] == 0) return;
    BOOL anyOk = NO;
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        if (puntaDuplicatePath([paths objectAtIndex: i])) anyOk = YES;
    }
    if (anyOk) [self refreshAfterCopy: nil];
}

- (void) actionMakeSymlink: (id)sender
{
    NSArray *paths = [tableView selectedPaths];
    if ([paths count] == 0) return;
    BOOL anyOk = NO;
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        NSString *p = [paths objectAtIndex: i];
        NSString *parent = [p stringByDeletingLastPathComponent];
        if (puntaTransferToDirWithMode(p, parent, PuntaTransferSymlink, NULL)) anyOk = YES;
    }
    if (anyOk) [self refreshAfterCopy: nil];
}

- (void) actionPermanentDelete: (id)sender
{
    NSArray *paths = [tableView selectedPaths];
    if ([paths count] > 0 && puntaPermanentDeletePaths(paths)) {
        [self refreshAfterCopy: nil];
    }
}

- (void) actionExtractHere: (id)sender
{
    NSArray *paths = [tableView selectedPaths];
    if ([paths count] == 0) return;
    BOOL anyOk = NO;
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        NSString *p = [paths objectAtIndex: i];
        if (puntaIsArchivePath(p) && puntaExtractArchiveHere(p)) anyOk = YES;
    }
    if (anyOk) [self refreshAfterCopy: nil];
}

- (void) actionCompress: (id)sender
{
    NSArray *paths = [tableView selectedPaths];
    if ([paths count] == 0) return;
    BOOL anyOk = NO;
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        if (puntaCompressPath([paths objectAtIndex: i])) anyOk = YES;
    }
    if (anyOk) [self refreshAfterCopy: nil];
}

- (void) _applyViewMode: (NSInteger)mode
{
    PuntaFinderController *ac = [self _activeWindowController];
    if (!ac) ac = self;
    ac->savedViewMode = mode;
    [[NSUserDefaults standardUserDefaults] setInteger: mode forKey: @"PuntaFinderViewMode"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    if (mode == 3 && ac->tableView && ac->currentPath) {
        [ac->tableView setRootPath: ac->currentPath];
    }
    if (ac->tableView) [ac->tableView setViewMode: mode];
    if (ac->viewDropBtn) {
        int kind = (mode == 0) ? 5 : (mode == 1) ? 6 : (mode == 2) ? 7 : 10;
        [(PuntaFlatIconButton *)ac->viewDropBtn setKind: kind];
    }
}
- (void) actionViewIcons: (id)sender    { [self _applyViewMode: 0]; }
- (void) actionViewList: (id)sender     { [self _applyViewMode: 1]; }
- (void) actionViewDetailed: (id)sender { [self _applyViewMode: 2]; }
- (void) actionViewColumns: (id)sender  { [self _applyViewMode: 3]; }
- (void) actionToggleHiddenFiles: (id)sender
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL next = ![ud boolForKey: @"PuntaFinderShowHidden"];
    [ud setBool: next forKey: @"PuntaFinderShowHidden"];
    [ud synchronize];
    if ([sender respondsToSelector: @selector(setState:)]) {
        [sender setState: next ? NSOnState : NSOffState];
    }
    [self reloadCurrentDirectory];
    NSUInteger i;
    for (i = 0; i < [childControllers count]; i++) {
        PuntaFinderController *c = [childControllers objectAtIndex: i];
        if (c && c->win && [c->win isVisible]) [c reloadCurrentDirectory];
    }
    if (desktopView) [desktopView reloadDesktopItems];
}

- (void) canvasDidDoubleClickIndex: (NSInteger)row
{
    if (row < 0 || row >= (NSInteger)[entries count]) return;
    NSDictionary *item = [entries objectAtIndex: (NSUInteger)row];
    NSString *full = [item objectForKey: @"fullPath"];
    BOOL isDir = [[item objectForKey: @"isDir"] boolValue];

    if (puntaEntryIsApp(item)) {
        puntaLaunchAppBundle(full);
    } else if (isDir) {
        [self navigateToPath: full pushHistory: YES];
    } else {
        [self openFileByTypeAtPath: full];
    }
}

- (void) onOpenWithOK: (id)sender     { [NSApp stopModalWithCode: 1]; }
- (void) onOpenWithCancel: (id)sender { [NSApp stopModalWithCode: 0]; }

- (void) showOpenWithForPath: (NSString *)full defaultAlways: (BOOL)defAlways
{
    if (!full) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray *apps = [NSMutableArray array];
    NSSet *skipDaemons = [NSSet setWithObjects:
        @"Dock.app", @"Greeter.app", @"MenuServer.app", @"Auth.app",
        @"PuntaDock.app", @"PuntaGreeter.app", @"PuntaMenuServer.app", @"PuntaAuth.app", nil];
    NSArray *dirs = [NSArray arrayWithObjects:
        @"/Applications", @"/usr/local/lib/GNUstep/Applications", @"/usr/lib/GNUstep/Applications", nil];
    NSMutableSet *seen = [NSMutableSet set];
    NSUInteger d;
    for (d = 0; d < [dirs count]; d++) {
        NSString *dir = [dirs objectAtIndex: d];
        NSArray *items = [fm contentsOfDirectoryAtPath: dir error: NULL];
        NSUInteger i;
        for (i = 0; i < [items count]; i++) {
            NSString *fn = [items objectAtIndex: i];
            if (![fn hasSuffix: @".app"] || [seen containsObject: fn] || [skipDaemons containsObject: fn]) continue;
            [seen addObject: fn];
            NSString *ap = [dir stringByAppendingPathComponent: fn];
            NSImage *ic = puntaLoadBundleIcon(ap);
            if (!ic) ic = [NSImage imageNamed: @"GNUstep"];
            if (ic) {
                ic = [[ic copy] autorelease];
                [ic setScalesWhenResized: YES];
                [ic setSize: NSMakeSize(20, 20)];
            }
            NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                [fn stringByDeletingPathExtension], @"name",
                ap, @"path", nil];
            if (ic) [entry setObject: ic forKey: @"icon"];
            [apps addObject: entry];
        }
    }
    [apps sortUsingFunction: compareAppDicts context: NULL];

    NSPanel *p = [[[NSPanel alloc] initWithContentRect: NSMakeRect(260, 200, 380, 360)
                                             styleMask: NSTitledWindowMask | NSClosableWindowMask
                                               backing: NSBackingStoreBuffered
                                                 defer: NO] autorelease];
    [p setTitle: [NSString stringWithFormat: PUNTAL(@"OpenWithTitleFmt", @"Open With — %@"), [full lastPathComponent]]];
    [p setReleasedWhenClosed: NO];
    NSView *cv = [p contentView];

    NSTextField *lbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 326, 348, 18)] autorelease];
    [lbl setStringValue: [NSString stringWithFormat: PUNTAL(@"OpenWithChooseFmt", @"Choose an application to open \"%@\":"), [full lastPathComponent]]];
    [lbl setFont: [NSFont systemFontOfSize: 11.5]];
    [lbl setBezeled: NO]; [lbl setDrawsBackground: NO]; [lbl setEditable: NO];
    [cv addSubview: lbl];

    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(16, 86, 348, 232)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setHasHorizontalScroller: NO];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSBezelBorder];

    NSTableView *tv = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 330, 228)] autorelease];
    [tv setTag: 9901];
    [tv setHeaderView: nil];
    [tv setRowHeight: 26.0];
    [tv setUsesAlternatingRowBackgroundColors: YES];
    [tv setAllowsMultipleSelection: NO];
    [tv setAllowsEmptySelection: NO];
    [tv setIntercellSpacing: NSMakeSize(4.0, 2.0)];

    NSTableColumn *icCol = [[[NSTableColumn alloc] initWithIdentifier: @"icon"] autorelease];
    [icCol setWidth: 28.0];
    [icCol setEditable: NO];
    NSImageCell *icCell = [[[NSImageCell alloc] init] autorelease];
    [icCell setImageScaling: NSImageScaleProportionallyDown];
    [icCol setDataCell: icCell];
    [tv addTableColumn: icCol];

    NSTableColumn *nmCol = [[[NSTableColumn alloc] initWithIdentifier: @"name"] autorelease];
    [nmCol setWidth: 292.0];
    [nmCol setEditable: NO];
    [[nmCol dataCell] setFont: [NSFont systemFontOfSize: 12.0]];
    [tv addTableColumn: nmCol];

    PuntaOpenWithTableDS *owDS = [[[PuntaOpenWithTableDS alloc] initWithApps: apps] autorelease];
    [tv setDataSource: owDS];
    [tv setDelegate: owDS];
    [tv setTarget: self];
    [tv setDoubleAction: @selector(onOpenWithOK:)];
    [tv reloadData];
    if ([apps count] > 0) [tv selectRowIndexes: [NSIndexSet indexSetWithIndex: 0] byExtendingSelection: NO];
    [sv setDocumentView: tv];
    [cv addSubview: sv];

    NSString *ext = [[full pathExtension] lowercaseString];
    NSButton *alwaysCb = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 52, 348, 22)] autorelease];
    [alwaysCb setButtonType: NSSwitchButton];
    [alwaysCb setTitle: ([ext length] > 0)
        ? [NSString stringWithFormat: PUNTAL(@"AlwaysOpenExtFmt", @"Always open .%@ files with this app"), ext]
        : PUNTAL(@"RememberNoExt", @"Remember for files without extension")];
    [alwaysCb setState: (defAlways ? NSOnState : NSOffState)];
    [alwaysCb setEnabled: ([ext length] > 0)];
    [cv addSubview: alwaysCb];

    NSButton *cancelBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(194, 14, 80, 26)] autorelease];
    [cancelBtn setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [cancelBtn setKeyEquivalent: @"\033"];
    [cancelBtn setTarget: self]; [cancelBtn setAction: @selector(onOpenWithCancel:)];
    [cv addSubview: cancelBtn];

    NSButton *okBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(284, 14, 80, 26)] autorelease];
    [okBtn setTitle: PUNTAL(@"Open", @"Open")];
    [okBtn setKeyEquivalent: @"\r"];
    [okBtn setTarget: self]; [okBtn setAction: @selector(onOpenWithOK:)];
    [cv addSubview: okBtn];

    [p center];
    [p makeKeyAndOrderFront: nil];
    NSInteger res = [NSApp runModalForWindow: p];
    [p orderOut: nil];

    if (res == 1) {
        NSInteger r = [tv selectedRow];
        if (r >= 0 && r < (NSInteger)[apps count]) {
            NSString *appPath = [[apps objectAtIndex: (NSUInteger)r] objectForKey: @"path"];
            if ([ext length] > 0 && [alwaysCb state] == NSOnState) {
                NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
                NSMutableDictionary *assoc = [NSMutableDictionary dictionaryWithDictionary:
                    ([ud dictionaryForKey: @"PuntaFileAssociations"] ?: [NSDictionary dictionary])];
                [assoc setObject: appPath forKey: ext];
                [ud setObject: assoc forKey: @"PuntaFileAssociations"];
                [ud synchronize];
            }
            [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                     arguments: [NSArray arrayWithObjects: appPath, full, nil]];
        }
    }
}

- (void) openFileByTypeAtPath: (NSString *)full
{
    NSString *ext = [[full pathExtension] lowercaseString];
    NSDictionary *customAssoc = [[NSUserDefaults standardUserDefaults] dictionaryForKey: @"PuntaFileAssociations"];
    NSString *customApp = (ext && [ext length] > 0) ? [customAssoc objectForKey: ext] : nil;
    if (customApp && [[NSFileManager defaultManager] fileExistsAtPath: customApp]) {
        [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                 arguments: [NSArray arrayWithObjects: customApp, full, nil]];
        return;
    }

    if ([ext isEqualToString: @"png"] || [ext isEqualToString: @"jpg"] ||
        [ext isEqualToString: @"jpeg"] || [ext isEqualToString: @"gif"] ||
        [ext isEqualToString: @"tiff"] || [ext isEqualToString: @"tif"] ||
        [ext isEqualToString: @"bmp"] || [ext isEqualToString: @"webp"]) {
        NSString *prevApp = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"Preview"];
        if (!prevApp && [[NSFileManager defaultManager] fileExistsAtPath: @"/Applications/Preview.app"]) {
            prevApp = @"/Applications/Preview.app";
        }
        if (prevApp) {
            [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                     arguments: [NSArray arrayWithObjects: prevApp, full, nil]];
            return;
        }
    } else if ([ext isEqualToString: @"html"] || [ext isEqualToString: @"htm"]) {
        NSString *urlStr = [NSString stringWithFormat: @"file://%@", full];
        NSString *webApp = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"Web"];
        if (!webApp && [[NSFileManager defaultManager] fileExistsAtPath: @"/Applications/Web.app"]) {
            webApp = @"/Applications/Web.app";
        }
        if (webApp) {
            [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                     arguments: [NSArray arrayWithObjects: webApp, urlStr, nil]];
            return;
        }
    } else if ([ext isEqualToString: @"zip"] || [ext isEqualToString: @"gz"] ||
               [ext isEqualToString: @"tgz"] || [ext isEqualToString: @"bz2"] ||
               [ext isEqualToString: @"xz"] || [ext isEqualToString: @"tar"] ||
               [ext isEqualToString: @"rar"] || [ext isEqualToString: @"7z"]) {
        NSString *archApp = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"Archive"];
        if (!archApp && [[NSFileManager defaultManager] fileExistsAtPath: @"/Applications/Archive.app"]) {
            archApp = @"/Applications/Archive.app";
        }
        if (archApp) {
            [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                     arguments: [NSArray arrayWithObjects: archApp, full, nil]];
            return;
        }
    } else if ([ext isEqualToString: @"txt"] || [ext isEqualToString: @"md"] ||
               [ext isEqualToString: @"m"] || [ext isEqualToString: @"h"] ||
               [ext isEqualToString: @"c"] || [ext isEqualToString: @"sh"] ||
               [ext isEqualToString: @"conf"] || [ext isEqualToString: @"plist"] ||
               [ext isEqualToString: @"log"] || [ext isEqualToString: @"json"] ||
               [ext isEqualToString: @"py"] || [ext isEqualToString: @"xml"] ||
               [ext isEqualToString: @"css"] || [ext isEqualToString: @"js"]) {
        NSString *notesApp = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"Notes"];
        if (!notesApp && [[NSFileManager defaultManager] fileExistsAtPath: @"/Applications/Notes.app"]) {
            notesApp = @"/Applications/Notes.app";
        }
        if (notesApp) {
            [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                     arguments: [NSArray arrayWithObjects: notesApp, full, nil]];
            return;
        }
    } else if ([ext isEqualToString: @"pdf"] || [ext isEqualToString: @"ps"] || [ext isEqualToString: @"eps"]) {
        NSArray *pdfApps = [NSArray arrayWithObjects: @"ViewPDF", @"GSPdf", @"Vindaloo", @"Preview", nil];
        NSUInteger pi;
        for (pi = 0; pi < [pdfApps count]; pi++) {
            NSString *cand = [pdfApps objectAtIndex: pi];
            NSString *pApp = [[NSWorkspace sharedWorkspace] fullPathForApplication: cand];
            if (!pApp) {
                NSString *ap = [NSString stringWithFormat: @"/Applications/%@.app", cand];
                if ([[NSFileManager defaultManager] fileExistsAtPath: ap]) pApp = ap;
            }
            if (pApp) {
                [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                         arguments: [NSArray arrayWithObjects: pApp, full, nil]];
                return;
            }
        }
    } else if ([ext isEqualToString: @"mp3"] || [ext isEqualToString: @"wav"] ||
               [ext isEqualToString: @"ogg"] || [ext isEqualToString: @"flac"] ||
               [ext isEqualToString: @"m4a"] || [ext isEqualToString: @"aac"] ||
               [ext isEqualToString: @"mp4"] || [ext isEqualToString: @"mkv"] ||
               [ext isEqualToString: @"webm"] || [ext isEqualToString: @"avi"] ||
               [ext isEqualToString: @"mov"]) {
        NSString *playApp = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"Player"];
        if (!playApp && [[NSFileManager defaultManager] fileExistsAtPath: @"/Applications/Player.app"]) {
            playApp = @"/Applications/Player.app";
        }
        if (playApp) {
            [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                     arguments: [NSArray arrayWithObjects: playApp, full, nil]];
            return;
        }
    } else if ([ext isEqualToString: @"deb"]) {
        NSString *swApp = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"Software"];
        if (!swApp && [[NSFileManager defaultManager] fileExistsAtPath: @"/Applications/Software.app"]) {
            swApp = @"/Applications/Software.app";
        }
        if (swApp) {
            [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                     arguments: [NSArray arrayWithObjects: swApp, full, nil]];
            return;
        }
    }
    if (puntaIsExecutableBinaryOrScript(full)) {
        puntaLaunchExecutableFile(full);
        return;
    }
    [self showOpenWithForPath: full defaultAlways: YES];
}

- (void) actionSearch: (id)sender
{
    if (!win) {
        [self ensureFinderWindow];
    }
    [self reloadCurrentDirectory];
}

- (void) actionRename: (id)sender
{
    if ([self isInTrash]) return;
    NSInteger row = [tableView selectedRow];
    if (row >= 0 && row < (NSInteger)[entries count]) {
        [tableView beginInlineRenameAtIndex: row];
    }
}

- (void) actionRefresh: (id)sender
{
    PuntaFinderController *ac = [self _activeWindowController];
    if (ac && ac != self) {
        [ac reloadCurrentDirectory];
    } else {
        [self reloadCurrentDirectory];
    }
    [desktopView reloadDesktopItems];
}

- (void) initAsChildWithTrashPath: (NSString *)tp initialPath: (NSString *)ip offset: (CGFloat)off
{
    entries   = [[NSMutableArray alloc] init];
    backStack = [[NSMutableArray alloc] init];
    fwdStack  = [[NSMutableArray alloc] init];
    childControllers = [[NSMutableArray alloc] init];
    trashPath = [tp retain];
    [self navigateToPath: ip pushHistory: NO];
    if (win) {
        NSRect f = [win frame];
        [win setFrameOrigin: NSMakePoint(f.origin.x + off, f.origin.y - off)];
    }
}

- (void) openSeparateWindowAtPath: (NSString *)path
{
    if (!win) {
        [self navigateToPath: path pushHistory: YES];
        return;
    }
    if (!childControllers) {
        childControllers = [[NSMutableArray alloc] init];
    }
    PuntaFinderController *child = [[PuntaFinderController alloc] init];
    [child initAsChildWithTrashPath: trashPath
                        initialPath: path
                             offset: (([childControllers count] % 5) + 1) * 26.0];
    [childControllers addObject: child];
    gPuntaLastActiveFinderCtrl = child;
    gPuntaDesktopFocused = NO;
    [child release];
}

- (void) desktopOpenPath: (NSString *)path
{
    if (!path) return;
    if ([path hasSuffix: @".app"]) {
        puntaLaunchAppBundle(path);
        return;
    }
    BOOL isDir = NO;
    [[NSFileManager defaultManager] fileExistsAtPath: path isDirectory: &isDir];
    if (isDir) {
        [self openSeparateWindowAtPath: path];
    } else {
        [self openFileByTypeAtPath: path];
    }
}

- (void) desktopOpenWithPath: (NSString *)path
{
    if (path) [self showOpenWithForPath: path defaultAlways: NO];
}

- (void) actionOpenWithSelection: (id)sender
{
    NSInteger row = [tableView selectedRow];
    if (row < 0 || row >= (NSInteger)[entries count]) return;
    NSDictionary *item = [entries objectAtIndex: (NSUInteger)row];
    if (![[item objectForKey: @"isDir"] boolValue]) {
        [self showOpenWithForPath: [item objectForKey: @"fullPath"] defaultAlways: NO];
    }
}

- (void) desktopCopyPaths: (NSArray *)paths isCut: (BOOL)cut
{
    [self setClipboardPaths: paths isCut: cut];
}

- (void) desktopPasteToDesktop
{
    NSString *desk = [NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"];
    NSArray *sources = (gPuntaClipboardPaths && [gPuntaClipboardPaths count] > 0)
        ? gPuntaClipboardPaths
        : [[NSPasteboard generalPasteboard] propertyListForType: NSFilenamesPboardType];
    if (!sources || [sources count] == 0) return;

    BOOL anyOk = puntaPastePaths(sources, desk, gPuntaClipboardIsCut);
    if (gPuntaClipboardIsCut && anyOk) {
        [gPuntaClipboardPaths removeAllObjects];
        gPuntaClipboardIsCut = NO;
    }
    if (anyOk) [self refreshAfterCopy: nil];
}

- (void) desktopNewFolder
{
    NSString *desk = [NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dst = [desk stringByAppendingPathComponent: @"New Folder"];
    int n = 2;
    while ([fm fileExistsAtPath: dst]) {
        dst = [desk stringByAppendingPathComponent: [NSString stringWithFormat: @"New Folder %d", n++]];
    }
    [fm createDirectoryAtPath: dst attributes: nil];
    [desktopView reloadDesktopItems];
}

- (void) desktopNewFinderWindow
{
    [self actionNewFinderWindow: nil];
}

- (void) desktopChangeBackground
{
    if (system("pgrep -x Settings >/dev/null 2>&1") == 0) {
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaActivateApp"
                          object: @"Settings"];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaOpenSettingsPane"
                          object: @"Wallpaper"];
    } else {
        [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                 arguments: [NSArray arrayWithObjects: @"Settings", @"Wallpaper", nil]];
    }
}

- (void) desktopOpenPreferences
{
    if (system("pgrep -x Settings >/dev/null 2>&1") == 0) {
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaActivateApp"
                          object: @"Settings"];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaOpenSettingsPane"
                          object: @"DesktopUI"];
    } else {
        [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                                 arguments: [NSArray arrayWithObjects: @"Settings", @"DesktopUI", nil]];
    }
}

- (void) _onRequestFinderMenu: (NSNotification *)notif
{
    id theme = [GSTheme theme];
    if ([theme respondsToSelector: @selector(exportCurrentMenu)]) {
        [theme performSelector: @selector(exportCurrentMenu)];
    }
}

- (void) _onDesktopColorChanged: (NSNotification *)notif
{
    [[NSUserDefaults standardUserDefaults] synchronize];
    [desktopView updateBgColorFromDefaults];
}

- (void) _onDesktopReload: (NSNotification *)notif
{
    [desktopView reloadDesktopItems];
    [self reloadSidebarPlaces];
}

- (void) _onScreenResized: (NSNotification *)notif
{
    puntaClearIconCache();
    NSRect vr = puntaVirtualScreenFrame();
    if (vr.size.width > 300.0 && vr.size.height > 200.0) {
        [desktopWin setFrame: vr display: YES];
        [desktopView setFrame: NSMakeRect(0.0, 0.0, vr.size.width, vr.size.height)];
        [desktopView updateBgColorFromDefaults];
        [desktopView reloadDesktopItems];
        [desktopView clampOffscreenIcons];
        [desktopWin orderBack: nil];
        [desktopWin display];
    }
}

- (void) actionNewFinderWindow: (id)sender
{
    [self openSeparateWindowAtPath: NSHomeDirectory()];
}

- (void) actionGoHome: (id)sender      { [self openSeparateWindowAtPath: NSHomeDirectory()]; }
- (void) actionGoApps: (id)sender      { [self openSeparateWindowAtPath: @"/Applications"]; }
- (void) actionGoDownloads: (id)sender { [self openSeparateWindowAtPath: [NSHomeDirectory() stringByAppendingPathComponent: @"Downloads"]]; }
- (void) actionGoShare: (id)sender     { [self openSeparateWindowAtPath: @"/mnt/puntashare"]; }
- (void) actionGoRoot: (id)sender      { [self openSeparateWindowAtPath: @"/"]; }

- (void) sidebarDidSelectPath: (NSString *)path
{
    [self navigateToPath: path pushHistory: YES];
}

- (void) _onOpenTrashNotif: (NSNotification *)notif
{
    [NSApp unhide: nil];
    [NSApp activateIgnoringOtherApps: YES];
    [self actionOpenTrash: nil];
}

- (void) _onOpenPathNotif: (NSNotification *)notif
{
    NSString *p = [notif object];
    if (!p || [p length] == 0) return;
    [NSApp unhide: nil];
    [NSApp activateIgnoringOtherApps: YES];
    BOOL isDir = NO;
    if ([[NSFileManager defaultManager] fileExistsAtPath: p isDirectory: &isDir]) {
        if (isDir) [self openSeparateWindowAtPath: p];
        else [self openSeparateWindowAtPath: [p stringByDeletingLastPathComponent]];
    }
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    if (!filename || [filename length] == 0) return NO;
    [NSApp unhide: nil];
    [NSApp activateIgnoringOtherApps: YES];
    BOOL isDir = NO;
    if ([[NSFileManager defaultManager] fileExistsAtPath: filename isDirectory: &isDir]) {
        if (isDir) {
            [self openSeparateWindowAtPath: filename];
        } else {
            [self openFileByTypeAtPath: filename];
        }
        return YES;
    }
    return NO;
}

- (BOOL) _isFinderWindowFocused
{
    NSWindow *kw = [NSApp keyWindow];
    if (kw && kw != desktopWin && [kw isVisible]) {
        if (kw == win) return YES;
        NSUInteger i;
        for (i = 0; i < [childControllers count]; i++) {
            PuntaFinderController *c = [childControllers objectAtIndex: i];
            if (c && c->win == kw) return YES;
        }
    }
    return NO;
}

- (void) actionDesktopCleanUp: (id)sender    { if (desktopView) [desktopView onCtxCleanUp: sender]; }
- (void) actionDesktopSnapToGrid: (id)sender { if (desktopView) [desktopView onCtxSnapToGrid: sender]; }
- (void) actionDesktopChangeBg: (id)sender   { if (desktopView) [desktopView onCtxBg: sender]; }

- (void) _rebuildViewMenuForDesktop: (BOOL)forDesktop
{
    if (!viewMenuRef) return;
    while ([viewMenuRef numberOfItems] > 0) {
        [viewMenuRef removeItemAtIndex: 0];
    }
    if (forDesktop) {
        [[viewMenuRef addItemWithTitle: PUNTAL(@"Clean Up Desktop", @"Clean Up Desktop")
                                action: @selector(actionDesktopCleanUp:)
                         keyEquivalent: @""] setTarget: self];
        [[viewMenuRef addItemWithTitle: PUNTAL(@"Snap to Grid", @"Snap to Grid")
                                action: @selector(actionDesktopSnapToGrid:)
                         keyEquivalent: @""] setTarget: self];
        [viewMenuRef addItem: [NSMenuItem separatorItem]];
        [[viewMenuRef addItemWithTitle: PUNTAL(@"Change Desktop Background...", @"Change Desktop Background...")
                                action: @selector(actionDesktopChangeBg:)
                         keyEquivalent: @""] setTarget: self];
    } else {
        [[viewMenuRef addItemWithTitle: PUNTAL(@"as Icons", @"as Icons")         action: @selector(actionViewIcons:)    keyEquivalent: @"1"] setTarget: self];
        [[viewMenuRef addItemWithTitle: PUNTAL(@"as List", @"as List")          action: @selector(actionViewList:)     keyEquivalent: @"2"] setTarget: self];
        [[viewMenuRef addItemWithTitle: PUNTAL(@"as Detailed List", @"as Detailed List") action: @selector(actionViewDetailed:) keyEquivalent: @"3"] setTarget: self];
        [[viewMenuRef addItemWithTitle: PUNTAL(@"as Columns", @"as Columns") action: @selector(actionViewColumns:) keyEquivalent: @"4"] setTarget: self];
    }
    [viewMenuRef addItem: [NSMenuItem separatorItem]];
    NSMenuItem *hidMi = [viewMenuRef addItemWithTitle: PUNTAL(@"Show Hidden Files", @"Show Hidden Files")
                                               action: @selector(actionToggleHiddenFiles:)
                                        keyEquivalent: @"."];
    [hidMi setTarget: self];
    [hidMi setState: [[NSUserDefaults standardUserDefaults] boolForKey: @"PuntaFinderShowHidden"] ? NSOnState : NSOffState];
    [[viewMenuRef addItemWithTitle: PUNTAL(@"Refresh", @"Refresh") action: @selector(actionRefresh:) keyEquivalent: @"r"] setTarget: self];
    viewMenuIsDesktop = forDesktop;
}

- (void) _syncViewMenuForFocus: (NSNotification *)notif
{
    if (!viewMenuRef) return;
    NSString *nName = notif ? [notif name] : nil;
    NSWindow *nWin = notif ? [notif object] : nil;
    BOOL wantDesktop = viewMenuIsDesktop;
    if ([nName isEqualToString: NSWindowDidBecomeKeyNotification]) {
        wantDesktop = (nWin == desktopWin);
        if (nWin == desktopWin) {
            gPuntaLastActiveFinderCtrl = nil;
            gPuntaDesktopFocused = YES;
        } else if (nWin == win) {
            gPuntaLastActiveFinderCtrl = self;
            gPuntaDesktopFocused = NO;
        } else {
            NSUInteger i;
            for (i = 0; i < [childControllers count]; i++) {
                PuntaFinderController *c = [childControllers objectAtIndex: i];
                if (c && c->win == nWin) {
                    gPuntaLastActiveFinderCtrl = c;
                    gPuntaDesktopFocused = NO;
                    break;
                }
            }
        }
    } else if ([nName isEqualToString: NSWindowWillCloseNotification] ||
               [nName isEqualToString: NSWindowDidMiniaturizeNotification]) {
        if (gPuntaLastActiveFinderCtrl && gPuntaLastActiveFinderCtrl->win == nWin) {
            gPuntaLastActiveFinderCtrl = nil;
        }
        BOOL anyVisible = NO;
        if (win && win != nWin && [win isVisible]) anyVisible = YES;
        NSUInteger i;
        for (i = 0; !anyVisible && i < [childControllers count]; i++) {
            PuntaFinderController *c = [childControllers objectAtIndex: i];
            if (c && c->win && c->win != nWin && [c->win isVisible]) anyVisible = YES;
        }
        wantDesktop = !anyVisible;
    } else {
        wantDesktop = ([self _activeWindowController] == nil);
    }
    if (wantDesktop != viewMenuIsDesktop) {
        [self _rebuildViewMenuForDesktop: wantDesktop];
        if ([nName isEqualToString: NSWindowWillCloseNotification]) {
            [self performSelector: @selector(_exportMenuDeferred) withObject: nil afterDelay: 0.02];
        } else if ([NSApp isActive]) {
            [[NSNotificationCenter defaultCenter] postNotificationName: NSTextViewDidChangeSelectionNotification object: nil];
        }
    }
}

- (void) _exportMenuDeferred
{
    if ([NSApp isActive]) {
        id theme = [GSTheme theme];
        if ([theme respondsToSelector: @selector(exportCurrentMenu)]) {
            [theme performSelector: @selector(exportCurrentMenu)];
        }
        [[NSNotificationCenter defaultCenter] postNotificationName: NSTextViewDidChangeSelectionNotification object: nil];
    }
}

- (void) setupMenu
{
    NSString *lhName = PUNTAL(@"Lighthouse", @"Lighthouse");
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: lhName] autorelease];

    NSMenuItem *appItem = [mainMenu addItemWithTitle: lhName action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: lhName] autorelease];

    [[appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"AboutAppFmt", @"About %@"), lhName]
                        action: @selector(actionAbout:)
                 keyEquivalent: @""] setTarget: self];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [[appMenu addItemWithTitle: PUNTAL(@"Preferences...", @"Preferences...")
                        action: @selector(desktopChangeBackground)
                 keyEquivalent: @","] setTarget: self];
    [[appMenu addItemWithTitle: PUNTAL(@"Empty Trash...", @"Empty Trash...")
                        action: @selector(actionEmptyTrashGlobal:)
                 keyEquivalent: @""] setTarget: self];

    [mainMenu setSubmenu: appMenu forItem: appItem];

    NSMenuItem *fileItem = [mainMenu addItemWithTitle: PUNTAL(@"File", @"File") action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"File", @"File")] autorelease];
    [[fileMenu addItemWithTitle: PUNTAL(@"New Lighthouse Window", @"New Lighthouse Window") action: @selector(actionNewFinderWindow:) keyEquivalent: @""] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"Close Window", @"Close Window")      action: @selector(actionCloseWindow:)     keyEquivalent: @"w"] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"Open With...", @"Open With...")      action: @selector(actionOpenWithSelection:) keyEquivalent: @""] setTarget: self];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [[fileMenu addItemWithTitle: PUNTAL(@"New Folder", @"New Folder")        action: @selector(actionNewFolder:)       keyEquivalent: @"n"] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"Get Info...", @"Get Info...")       action: @selector(actionGetInfo:)         keyEquivalent: @"i"] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"Duplicate", @"Duplicate")         action: @selector(actionDuplicate:)       keyEquivalent: @"d"] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"Move to Trash", @"Move to Trash")     action: @selector(actionTrashOrEmpty:)    keyEquivalent: @""] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"Put Back", @"Put Back")          action: @selector(actionPutBack:)         keyEquivalent: @""] setTarget: self];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [[fileMenu addItemWithTitle: PUNTAL(@"Add to Favorites", @"Add to Favorites")  action: @selector(sidebarAddCurrentToFavorites) keyEquivalent: @""] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"Open Trash", @"Open Trash")        action: @selector(actionOpenTrash:)       keyEquivalent: @""] setTarget: self];
    [[fileMenu addItemWithTitle: PUNTAL(@"Empty Trash...", @"Empty Trash...")    action: @selector(actionEmptyTrashGlobal:) keyEquivalent: @""] setTarget: self];
    [mainMenu setSubmenu: fileMenu forItem: fileItem];

    NSMenuItem *editItem = [mainMenu addItemWithTitle: PUNTAL(@"Edit", @"Edit") action: NULL keyEquivalent: @""];
    NSMenu *editMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Edit", @"Edit")] autorelease];
    [[editMenu addItemWithTitle: PUNTAL(@"Cut", @"Cut")   action: @selector(actionCut:)   keyEquivalent: @"x"] setTarget: self];
    [[editMenu addItemWithTitle: PUNTAL(@"Copy", @"Copy")  action: @selector(actionCopy:)  keyEquivalent: @"c"] setTarget: self];
    [[editMenu addItemWithTitle: PUNTAL(@"Paste", @"Paste") action: @selector(actionPaste:) keyEquivalent: @"v"] setTarget: self];
    [mainMenu setSubmenu: editMenu forItem: editItem];

    NSMenuItem *viewItem = [mainMenu addItemWithTitle: PUNTAL(@"View", @"View") action: NULL keyEquivalent: @""];
    NSMenu *viewMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"View", @"View")] autorelease];
    viewMenuRef = viewMenu;
    [self _rebuildViewMenuForDesktop: ![self _isFinderWindowFocused]];
    [mainMenu setSubmenu: viewMenu forItem: viewItem];

    NSNotificationCenter *vnc = [NSNotificationCenter defaultCenter];
    [vnc addObserver: self selector: @selector(_syncViewMenuForFocus:) name: NSWindowDidBecomeKeyNotification object: nil];
    [vnc addObserver: self selector: @selector(_syncViewMenuForFocus:) name: NSWindowWillCloseNotification object: nil];
    [vnc addObserver: self selector: @selector(_syncViewMenuForFocus:) name: NSWindowDidMiniaturizeNotification object: nil];

    NSMenuItem *goItem = [mainMenu addItemWithTitle: PUNTAL(@"Go", @"Go") action: NULL keyEquivalent: @""];
    NSMenu *goMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Go", @"Go")] autorelease];
    [[goMenu addItemWithTitle: PUNTAL(@"Home", @"Home")         action: @selector(actionGoHome:)      keyEquivalent: @"h"] setTarget: self];
    [[goMenu addItemWithTitle: PUNTAL(@"Applications", @"Applications") action: @selector(actionGoApps:)      keyEquivalent: @"A"] setTarget: self];
    [[goMenu addItemWithTitle: PUNTAL(@"Downloads", @"Downloads")    action: @selector(actionGoDownloads:) keyEquivalent: @"d"] setTarget: self];
    if ([puntaMountPointForPath(@"/mnt/puntashare") isEqualToString: @"/mnt/puntashare"]) {
        [[goMenu addItemWithTitle: PUNTAL(@"Punta Share", @"Punta Share") action: @selector(actionGoShare:)     keyEquivalent: @""] setTarget: self];
    }
    [[goMenu addItemWithTitle: PUNTAL(@"Root Disk", @"Root Disk") action: @selector(actionGoRoot:)      keyEquivalent: @""] setTarget: self];
    [[goMenu addItemWithTitle: PUNTAL(@"Trash", @"Trash")     action: @selector(actionOpenTrash:)   keyEquivalent: @""] setTarget: self];
    [goMenu addItem: [NSMenuItem separatorItem]];
    [[goMenu addItemWithTitle: PUNTAL(@"Connect to Server...", @"Connect to Server...") action: @selector(actionConnectToServer:) keyEquivalent: @"k"] setTarget: self];
    [mainMenu setSubmenu: goMenu forItem: goItem];

    [NSApp setMainMenu: mainMenu];
}

- (BOOL) validateMenuItem: (NSMenuItem *)mi
{
    if ([mi action] == @selector(actionEmptyTrashGlobal:)) {
        return ([puntaAllTrashItemPaths() count] > 0);
    }
    PuntaFinderController *ac = [self _activeWindowController];
    if (ac && [ac isInTrash]) {
        if ([mi action] == @selector(actionTrashOrEmpty:) ||
            [mi action] == @selector(actionRename:) ||
            [mi action] == @selector(actionPaste:)) return NO;
        if ([mi action] == @selector(actionPutBack:)) {
            for (NSString *p in [ac->tableView selectedPaths]) {
                if (puntaTrashItemIsTopLevel(p)) return YES;
            }
            return NO;
        }
    }
    return YES;
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app
{
    return NO;
}

- (void) actionCloseWindow: (id)sender
{
    NSWindow *w = [NSApp keyWindow];
    if (!w || w == desktopWin) w = [NSApp mainWindow];
    if ((!w || w == desktopWin) && win && [win isVisible]) w = win;
    if (w && w != desktopWin) [w performClose: nil];
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)sender
{
    [self actionCloseWindow: nil];
    return NSTerminateCancel;
}

- (void) actionAbout: (id)sender
{
    [NSApp orderFrontStandardAboutPanel: sender];
}

- (NSSize) windowWillResize: (NSWindow *)sender toSize: (NSSize)frameSize
{
    if (sender == win) {
        if (frameSize.width < 520.0) frameSize.width = 520.0;
        if (frameSize.height < 320.0) frameSize.height = 320.0;
    }
    return frameSize;
}

- (void) windowDidResize: (NSNotification *)notif
{
    if ([notif object] == win) {
        [[win contentView] setNeedsDisplay: YES];
        if (tableView) [tableView setNeedsDisplay: YES];
    }
}

- (void) windowWillClose: (NSNotification *)notif
{
    if ([notif object] == win) {
        win = nil;
        sidebar = nil;
        pathField = nil;
        searchField = nil;
        trashBtn = nil;
        emptyTrashBarBtn = nil;
        tableView = nil;
        statusLabel = nil;
    }
}

- (void) ensureFinderWindow
{
    if (win) {
        [NSApp activateIgnoringOtherApps: YES];
        [win makeKeyAndOrderFront: nil];
        return;
    }

    NSRect sr = puntaActiveMonitorFrame();

    win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(NSMidX(sr) - WIN_W / 2.0,
                                        NSMidY(sr) - WIN_H / 2.0,
                                        WIN_W, WIN_H)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask |
                             NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: PUNTAL(@"Lighthouse", @"Lighthouse")];
    [win setMinSize: NSMakeSize(520.0, 320.0)];
    [win setReleasedWhenClosed: YES];
    [win setDelegate: self];

    NSView *cv = [win contentView];
    CGFloat ty = WIN_H - TOOLBAR_H + 5.0;

    /* Üst Araç Çubuğu (Düz Simgesel Düğmeler) */
    PuntaFlatIconButton *bBack = [[[PuntaFlatIconButton alloc] initWithFrame: NSMakeRect(6, ty, 26, 26) kind: 0 target: self action: @selector(actionBack:)] autorelease];
    [bBack setToolTip: PUNTAL(@"Back", @"Back")];
    [bBack setAutoresizingMask: NSViewMinYMargin];

    PuntaFlatIconButton *bFwd = [[[PuntaFlatIconButton alloc] initWithFrame: NSMakeRect(34, ty, 26, 26) kind: 1 target: self action: @selector(actionForward:)] autorelease];
    [bFwd setToolTip: PUNTAL(@"Forward", @"Forward")];
    [bFwd setAutoresizingMask: NSViewMinYMargin];

    PuntaFlatIconButton *bUp = [[[PuntaFlatIconButton alloc] initWithFrame: NSMakeRect(62, ty, 26, 26) kind: 2 target: self action: @selector(actionUp:)] autorelease];
    [bUp setToolTip: PUNTAL(@"Up", @"Up")];
    [bUp setAutoresizingMask: NSViewMinYMargin];

    pathField = [[NSTextField alloc] initWithFrame: NSMakeRect(94, ty + 1, WIN_W - 356, 24)];
    [pathField setTarget: self]; [pathField setAction: @selector(actionGoPath:)];
    [pathField setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

    PuntaFlatIconButton *bPathDrop = [[[PuntaFlatIconButton alloc] initWithFrame: NSMakeRect(WIN_W - 260, ty + 1, 22, 24) kind: 3 target: self action: @selector(actionPathDropdown:)] autorelease];
    [bPathDrop setToolTip: PUNTAL(@"Recent & Quick Paths", @"Recent & Quick Paths")];
    [bPathDrop setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    NSInteger initVM = (savedViewMode >= 0 && savedViewMode <= 3) ? savedViewMode : 0;
    int initBtnKind = (initVM == 3) ? 10 : (int)(5 + initVM);
    viewDropBtn = [[PuntaFlatIconButton alloc] initWithFrame: NSMakeRect(WIN_W - 232, ty, 38, 26) kind: initBtnKind target: self action: @selector(actionViewDropdown:)];
    [viewDropBtn setToolTip: PUNTAL(@"View Mode", @"View Mode")];
    [viewDropBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    PuntaFlatIconButton *bNewDir = [[[PuntaFlatIconButton alloc] initWithFrame: NSMakeRect(WIN_W - 188, ty, 26, 26) kind: 8 target: self action: @selector(actionNewFolder:)] autorelease];
    [bNewDir setToolTip: PUNTAL(@"New Folder", @"New Folder")];
    [bNewDir setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    trashBtn = [[PuntaFlatIconButton alloc] initWithFrame: NSMakeRect(WIN_W - 158, ty, 26, 26) kind: 9 target: self action: @selector(actionTrashOrEmpty:)];
    [trashBtn setTitle: PUNTAL(@"Move to Trash", @"Move to Trash")];
    [trashBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    searchField = [[NSTextField alloc] initWithFrame: NSMakeRect(WIN_W - 126, ty + 1, 96, 24)];
    [searchField setTarget: self]; [searchField setAction: @selector(actionSearch:)];
    [searchField setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    PuntaFlatIconButton *bSearch = [[[PuntaFlatIconButton alloc] initWithFrame: NSMakeRect(WIN_W - 30, ty + 1, 24, 24) kind: 4 target: self action: @selector(actionSearch:)] autorelease];
    [bSearch setToolTip: PUNTAL(@"Search", @"Search")];
    [bSearch setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    /* Sol Kenar Çubuğu */
    CGFloat infoH = 34.0;
    sidebar = [[[PuntaFinderSidebar alloc] initWithFrame: NSMakeRect(0, infoH, SIDEBAR_W, WIN_H - TOOLBAR_H - infoH)] autorelease];
    [sidebar setDelegate: self];
    [sidebar setAutoresizingMask: NSViewHeightSizable];
    [self reloadSidebarPlaces];

    /* Sağ Dosya Görünümü (Icon / List / Detailed) — tabana kadar tam boy */
    NSScrollView *sv = [[[NSScrollView alloc]
        initWithFrame: NSMakeRect(SIDEBAR_W, 0, WIN_W - SIDEBAR_W, WIN_H - TOOLBAR_H)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSNoBorder];
    [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    tableView = [[PuntaFinderCanvasView alloc] initWithFrame: NSMakeRect(0, 0, WIN_W - SIDEBAR_W, WIN_H - TOOLBAR_H)];
    [tableView setAutoresizingMask: NSViewWidthSizable];
    [tableView setDelegate: self];
    [tableView setEntries: entries];
    [tableView setRootPath: currentPath];
    [tableView setViewMode: (savedViewMode >= 0 && savedViewMode <= 3) ? savedViewMode : 0];
    [sv setDocumentView: tableView];

    /* Alt Bilgi (Sol Panelin Altında) */
    statusLabel = [[NSTextField alloc] initWithFrame: NSMakeRect(8, 4, SIDEBAR_W - 14, 28)];
    [statusLabel setFont: [NSFont systemFontOfSize: 10.0]];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    [statusLabel setAutoresizingMask: NSViewMaxYMargin];

    [cv addSubview: bBack];
    [cv addSubview: bFwd];
    [cv addSubview: bUp];
    [cv addSubview: pathField];
    [cv addSubview: bPathDrop];
    [cv addSubview: viewDropBtn];
    [cv addSubview: bNewDir];
    [cv addSubview: trashBtn];
    [cv addSubview: searchField];
    [cv addSubview: bSearch];
    [cv addSubview: sidebar];
    [cv addSubview: sv];

    emptyTrashBarBtn = [[NSButton alloc] initWithFrame: NSMakeRect(WIN_W - 88, WIN_H - TOOLBAR_H - 30, 76, 24)];
    [emptyTrashBarBtn setTitle: PUNTAL(@"Empty", @"Empty")];
    [emptyTrashBarBtn setToolTip: PUNTAL(@"Empty Trash", @"Empty Trash")];
    [emptyTrashBarBtn setFont: [NSFont boldSystemFontOfSize: 11.0]];
    [emptyTrashBarBtn setTarget: self];
    [emptyTrashBarBtn setAction: @selector(actionEmptyTrashGlobal:)];
    [emptyTrashBarBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
    [emptyTrashBarBtn setHidden: ![self isInTrash]];
    [cv addSubview: emptyTrashBarBtn];

    [cv addSubview: statusLabel];
    [NSApp activateIgnoringOtherApps: YES];
    [win makeKeyAndOrderFront: nil];
    [win orderFrontRegardless];
}

- (void) applicationDidFinishLaunching: (NSNotification *)notif
{
    entries   = [[NSMutableArray alloc] init];
    backStack = [[NSMutableArray alloc] init];
    fwdStack  = [[NSMutableArray alloc] init];
    childControllers = [[NSMutableArray alloc] init];

    NSString *home = NSHomeDirectory();
    NSString *desk = [home stringByAppendingPathComponent: @"Desktop"];
    NSString *dl   = [home stringByAppendingPathComponent: @"Downloads"];
    NSString *docs = [home stringByAppendingPathComponent: @"Documents"];
    trashPath = [[home stringByAppendingPathComponent: @".local/share/Trash/files"] retain];

    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath: desk      withIntermediateDirectories: YES attributes: nil error: NULL];
    [fm createDirectoryAtPath: dl        withIntermediateDirectories: YES attributes: nil error: NULL];
    [fm createDirectoryAtPath: docs      withIntermediateDirectories: YES attributes: nil error: NULL];
    [fm createDirectoryAtPath: trashPath withIntermediateDirectories: YES attributes: nil error: NULL];

    [self setupMenu];

    NSRect sr = puntaVirtualScreenFrame();
    desktopWin = [[PuntaDesktopWindow alloc]
        initWithContentRect: sr
                  styleMask: NSBorderlessWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [desktopWin setLevel: NSDesktopWindowLevel];
    [desktopWin setCanHide: NO];
    desktopView = [[PuntaDesktopView alloc] initWithFrame: NSMakeRect(0.0, 0.0, sr.size.width, sr.size.height)];
    [desktopView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [desktopView setDelegate: self];
    [desktopWin setContentView: desktopView];
    [desktopWin orderBack: nil];
    [desktopWin display];
    [NSApp activateIgnoringOtherApps: YES];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onOpenTrashNotif:)
               name: @"PuntaOpenTrash"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onOpenPathNotif:)
               name: @"PuntaOpenPath"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onRequestFinderMenu:)
               name: @"PuntaRequestFinderMenu"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onDesktopColorChanged:)
               name: @"PuntaDesktopColorChanged"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onDesktopReload:)
               name: @"PuntaDesktopReload"
             object: nil];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(_onScreenResized:)
               name: @"PuntaScreenResized"
             object: nil];

    [self navigateToPath: home pushHistory: NO];
}

@end

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *rtDir = puntaRuntimeDir();
    NSString *lockStr = rtDir ? [rtDir stringByAppendingPathComponent: @"lighthouse.lock"] : nil;
    int lfd = lockStr ? open([lockStr UTF8String], O_CREAT | O_RDWR, 0600) : -1;
    if (lfd < 0) {
        fprintf(stderr, "PuntaFinder: ERROR: Failed to open single-instance lock\n");
        RELEASE(pool);
        return 1;
    }
    if (flock(lfd, LOCK_EX | LOCK_NB) != 0) {
        if (argc > 1 && argv[1] && argv[1][0] == '/') {
            [[NSDistributedNotificationCenter defaultCenter]
                postNotificationName: @"PuntaOpenPath"
                              object: [NSString stringWithUTF8String: argv[1]]];
        }
        close(lfd);
        RELEASE(pool);
        return 0;
    }
    puntaInstallCrashLogger(@"PuntaFinder");
    [NSApplication sharedApplication];

    PuntaFinderController *ctrl = [[PuntaFinderController alloc] init];
    [NSApp setDelegate: ctrl];
    [NSApp run];

    RELEASE(ctrl);
    RELEASE(pool);
    return 0;
}
