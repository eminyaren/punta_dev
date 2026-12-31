#ifndef PuntaKIT_H
#define PuntaKIT_H

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#import "PuntaLocalize.h"
#include <stdarg.h>
#include <sys/stat.h>
#include <unistd.h>
#include <signal.h>
#include <execinfo.h>
#include <fcntl.h>
#include <sys/statvfs.h>

/* ============================================================================
 * PuntaKit — Temel İşletim Sistemi Çerçevesi
 * Merkezi Dizinler, Loglama, Çakışma Diyaloğu, Çöp Geri Al (Put Back), Undo
 * ============================================================================ */

static inline NSString *puntaUserLibraryDir(NSString *subdir)
{
    NSString *base = [NSHomeDirectory() stringByAppendingPathComponent: @"Library"];
    NSString *dir = (subdir && [subdir length] > 0) ? [base stringByAppendingPathComponent: subdir] : base;
    [[NSFileManager defaultManager] createDirectoryAtPath: dir
                              withIntermediateDirectories: YES
                                               attributes: nil
                                                    error: NULL];
    return dir;
}

static inline NSString *puntaLogsDir(void)
{
    return puntaUserLibraryDir(@"Logs");
}

static inline void puntaLog(NSString *appName, NSString *fmt, ...)
{
    if (!fmt) return;
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[[NSString alloc] initWithFormat: fmt arguments: ap] autorelease];
    va_end(ap);

    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    [df setDateFormat: @"yyyy-MM-dd HH:mm:ss"];
    NSString *line = [NSString stringWithFormat: @"[%@] %@\n", [df stringFromDate: [NSDate date]], msg];

    NSString *logPath = [puntaLogsDir() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%@.log", (appName ? appName : @"Punta")]];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath: logPath];
    if (!fh) {
        [line writeToFile: logPath atomically: YES encoding: NSUTF8StringEncoding error: NULL];
    } else {
        @try {
            [fh seekToEndOfFile];
            [fh writeData: [line dataUsingEncoding: NSUTF8StringEncoding]];
            [fh closeFile];
        } @catch (NSException *ex) {
        }
    }
}

static NSString *gPuntaCrashAppName = nil;
static char gPuntaCrashLogPath[1024] = "/tmp/punta_crash.log";
static int gPuntaCrashFd = -1;

/* Strictly async-signal-safe crash handler (no malloc/backtrace/open/snprintf inside signal context) */
static void puntaSignalCrashHandler(int sig)
{
    int fd = (gPuntaCrashFd >= 0) ? gPuntaCrashFd : STDERR_FILENO;
    const char *hdr = (sig == SIGSEGV) ? "\n=== CRASH SIGSEGV pid="
                    : (sig == SIGABRT) ? "\n=== CRASH SIGABRT pid="
                    : (sig == SIGBUS)  ? "\n=== CRASH SIGBUS pid="
                    : (sig == SIGILL)  ? "\n=== CRASH SIGILL pid="
                    : (sig == SIGFPE)  ? "\n=== CRASH SIGFPE pid="
                    : "\n=== CRASH SIGNAL pid=";
    size_t hlen = 0;
    while (hdr[hlen] != '\0') hlen++;
    ssize_t u = write(fd, hdr, hlen);
    (void)u;

    /* Format PID using async-signal-safe digits only */
    pid_t p = getpid();
    char pbuf[24];
    int pi = 0;
    unsigned long v = (p > 0) ? (unsigned long)p : 0UL;
    if (v == 0) {
        pbuf[pi++] = '0';
    } else {
        char rev[24];
        int ri = 0;
        while (v > 0 && ri < 22) { rev[ri++] = (char)('0' + (v % 10UL)); v /= 10UL; }
        while (ri > 0) pbuf[pi++] = rev[--ri];
    }
    pbuf[pi++] = '\n';
    u = write(fd, pbuf, (size_t)pi);
    (void)u;

    signal(sig, SIG_DFL);
    raise(sig);
}

static void puntaKitUncaughtExceptionHandler(NSException *ex)
{
    puntaLog((gPuntaCrashAppName ? gPuntaCrashAppName : @"PuntaApp"),
           @"UNCAUGHT EXCEPTION: %@ — %@\n%@",
           [ex name], [ex reason], [ex callStackSymbols]);
}

static inline void puntaInstallCrashLogger(NSString *appName)
{
    if (gPuntaCrashAppName != appName) {
        [gPuntaCrashAppName release];
        gPuntaCrashAppName = [appName copy];
    }
    NSString *lp = [puntaLogsDir() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%@.log", (appName ? appName : @"Punta")]];
    snprintf(gPuntaCrashLogPath, sizeof(gPuntaCrashLogPath), "%s", [lp UTF8String]);
    int nfd = open(gPuntaCrashLogPath, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
    if (nfd >= 0) {
        if (gPuntaCrashFd >= 0) close(gPuntaCrashFd);
        gPuntaCrashFd = nfd;
    }
    NSSetUncaughtExceptionHandler(puntaKitUncaughtExceptionHandler);
    signal(SIGPIPE, SIG_IGN);
    signal(SIGSEGV, puntaSignalCrashHandler);
    signal(SIGABRT, puntaSignalCrashHandler);
    signal(SIGBUS,  puntaSignalCrashHandler);
    signal(SIGILL,  puntaSignalCrashHandler);
    signal(SIGFPE,  puntaSignalCrashHandler);
}

static inline NSString *puntaTruncateMiddle(NSString *text, CGFloat maxWidth, NSDictionary *attrs)
{
    if (!text || [text length] == 0 || maxWidth <= 12.0) return text ?: @"";
    if ([text sizeWithAttributes: attrs].width <= maxWidth) return text;
    NSString *ell = @"...";
    if ([ell sizeWithAttributes: attrs].width >= maxWidth) return ell;

    NSUInteger len = [text length];
    NSUInteger lo = 2, hi = (len > 1) ? (len - 1) : 1;
    NSString *best = ell;
    while (lo <= hi) {
        NSUInteger mid = (lo + hi) / 2;
        NSUInteger rightLen = mid / 3;
        if (rightLen < 4 && mid >= 6) rightLen = 4;
        if (rightLen >= mid) rightLen = mid / 2;
        NSUInteger leftLen = mid - rightLen;
        NSString *cand = [NSString stringWithFormat: @"%@%@%@",
            [text substringToIndex: leftLen],
            ell,
            [text substringFromIndex: (len - rightLen)]];
        if ([cand sizeWithAttributes: attrs].width <= maxWidth) {
            best = cand;
            lo = mid + 1;
        } else {
            if (mid == 0) break;
            hi = mid - 1;
        }
    }
    return best;
}

static inline BOOL puntaIsHiddenSystemEntryInDir(NSString *dirPath, NSString *name)
{
    if (!dirPath || !name) return NO;
    if (getuid() == 0) return NO; /* root sees full Linux filesystem */
    if (![dirPath isEqualToString: @"/"]) return NO;
    static NSSet *hiddenRoot = nil;
    if (!hiddenRoot) {
        hiddenRoot = [[NSSet alloc] initWithObjects:
            @"bin", @"boot", @"dev", @"etc", @"home", @"lib", @"lib32", @"lib64", @"libx32",
            @"lost+found", @"media", @"mnt", @"opt", @"proc", @"root", @"run", @"sbin",
            @"srv", @"sys", @"tmp", @"usr", @"var", @"vmlinuz", @"vmlinuz.old",
            @"initrd.img", @"initrd.img.old", @"swapfile", nil];
    }
    return [hiddenRoot containsObject: name];
}

/* ============================================================================
 * Çöp Kutusu & Geri Al (Put Back) Meta Verisi
 * ============================================================================ */
static inline NSString *puntaTrashFilesDir(void)
{
    NSString *d = [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/Trash/files"];
    [[NSFileManager defaultManager] createDirectoryAtPath: d withIntermediateDirectories: YES attributes: nil error: NULL];
    return d;
}

static inline NSString *puntaTrashInfoDir(void)
{
    NSString *d = [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/Trash/info"];
    [[NSFileManager defaultManager] createDirectoryAtPath: d withIntermediateDirectories: YES attributes: nil error: NULL];
    return d;
}

static inline NSString *puntaUniquePathInDir(NSString *dir, NSString *name)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *cand = [dir stringByAppendingPathComponent: name];
    if (![fm fileExistsAtPath: cand]) return cand;
    NSString *base = [name stringByDeletingPathExtension];
    NSString *ext  = [name pathExtension];
    int n = 2;
    while (n < 1000) {
        NSString *fn = ([ext length] > 0)
            ? [NSString stringWithFormat: @"%@ (%d).%@", base, n, ext]
            : [NSString stringWithFormat: @"%@ (%d)", base, n];
        cand = [dir stringByAppendingPathComponent: fn];
        if (![fm fileExistsAtPath: cand]) return cand;
        n++;
    }
    return cand;
}

static inline NSString *puntaMountPointForPath(NSString *path)
{
    if (!path || [path length] == 0) return @"/";
    NSString *norm = [path stringByStandardizingPath];
    NSString *mountsTxt = [NSString stringWithContentsOfFile: @"/proc/mounts"
                                                    encoding: NSUTF8StringEncoding
                                                       error: NULL];
    NSString *best = @"/";
    if (mountsTxt) {
        NSArray *lines = [mountsTxt componentsSeparatedByString: @"\n"];
        NSUInteger i;
        for (i = 0; i < [lines count]; i++) {
            NSString *ln = [lines objectAtIndex: i];
            NSArray *cols = [ln componentsSeparatedByString: @" "];
            if ([cols count] < 2) continue;
            NSString *mp = [[cols objectAtIndex: 1]
                stringByReplacingOccurrencesOfString: @"\\040" withString: @" "];
            if ([mp length] <= [best length]) continue;
            if ([norm isEqualToString: mp] ||
                ([mp isEqualToString: @"/"] && [norm hasPrefix: @"/"]) ||
                [norm hasPrefix: [mp stringByAppendingString: @"/"]]) {
                best = mp;
            }
        }
    }
    return best;
}

static inline void puntaTrashDirsForSourcePath(NSString *srcPath, NSString **outFilesDir, NSString **outInfoDir)
{
    NSString *defFiles = puntaTrashFilesDir();
    NSString *defInfo  = puntaTrashInfoDir();
    if (srcPath) {
        struct stat srcSt, homeSt;
        if (lstat([srcPath UTF8String], &srcSt) == 0 &&
            stat([NSHomeDirectory() UTF8String], &homeSt) == 0 &&
            srcSt.st_dev != homeSt.st_dev) {
            NSString *mp = puntaMountPointForPath(srcPath);
            if (mp && ![mp isEqualToString: @"/"]) {
                NSString *extRoot = [mp stringByAppendingPathComponent:
                    [NSString stringWithFormat: @".Trash-%d", (int)getuid()]];
                NSString *extFiles = [extRoot stringByAppendingPathComponent: @"files"];
                NSString *extInfo  = [extRoot stringByAppendingPathComponent: @"info"];
                NSFileManager *fm = [NSFileManager defaultManager];
                [fm createDirectoryAtPath: extFiles withIntermediateDirectories: YES attributes: nil error: NULL];
                [fm createDirectoryAtPath: extInfo  withIntermediateDirectories: YES attributes: nil error: NULL];
                if (access([extFiles UTF8String], W_OK | X_OK) == 0 &&
                    access([extInfo UTF8String], W_OK | X_OK) == 0) {
                    if (outFilesDir) *outFilesDir = extFiles;
                    if (outInfoDir)  *outInfoDir  = extInfo;
                    return;
                }
            }
        }
    }
    if (outFilesDir) *outFilesDir = defFiles;
    if (outInfoDir)  *outInfoDir  = defInfo;
}

static inline NSArray *puntaAllTrashFilesDirs(void)
{
    NSMutableArray *dirs = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSString *defFiles = puntaTrashFilesDir();
    if (defFiles) {
        [dirs addObject: defFiles];
        [seen addObject: defFiles];
    }
    NSString *mountsTxt = [NSString stringWithContentsOfFile: @"/proc/mounts"
                                                    encoding: NSUTF8StringEncoding
                                                       error: NULL];
    if (mountsTxt) {
        NSString *uidDir = [NSString stringWithFormat: @".Trash-%d", (int)getuid()];
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray *lines = [mountsTxt componentsSeparatedByString: @"\n"];
        NSUInteger i;
        for (i = 0; i < [lines count]; i++) {
            NSArray *cols = [[lines objectAtIndex: i] componentsSeparatedByString: @" "];
            if ([cols count] < 2) continue;
            NSString *mp = [[cols objectAtIndex: 1]
                stringByReplacingOccurrencesOfString: @"\\040" withString: @" "];
            if ([mp isEqualToString: @"/"] || [mp hasPrefix: @"/proc"] || [mp hasPrefix: @"/sys"] ||
                [mp hasPrefix: @"/dev"] || [mp hasPrefix: @"/run/live"]) continue;
            NSString *extFiles = [[mp stringByAppendingPathComponent: uidDir] stringByAppendingPathComponent: @"files"];
            BOOL isDir = NO;
            if (![seen containsObject: extFiles] && [fm fileExistsAtPath: extFiles isDirectory: &isDir] && isDir) {
                [seen addObject: extFiles];
                [dirs addObject: extFiles];
            }
        }
    }
    return dirs;
}

static inline NSArray *puntaAllTrashItemPaths(void)
{
    NSMutableArray *res = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *dirs = puntaAllTrashFilesDirs();
    NSUInteger d, i;
    for (d = 0; d < [dirs count]; d++) {
        NSString *dir = [dirs objectAtIndex: d];
        NSArray *list = [fm directoryContentsAtPath: dir];
        for (i = 0; i < [list count]; i++) {
            NSString *fn = [list objectAtIndex: i];
            if ([fn isEqualToString: @"."] || [fn isEqualToString: @".."]) continue;
            [res addObject: [dir stringByAppendingPathComponent: fn]];
        }
    }
    return res;
}

static inline BOOL puntaEmptyAllTrashes(void)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *dirs = puntaAllTrashFilesDirs();
    BOOL allRemoved = YES;
    NSUInteger d, i;
    for (d = 0; d < [dirs count]; d++) {
        NSString *filesDir = [dirs objectAtIndex: d];
        NSString *infoDir = [[filesDir stringByDeletingLastPathComponent] stringByAppendingPathComponent: @"info"];
        NSArray *list = [fm directoryContentsAtPath: filesDir];
        if (!list) {
            allRemoved = NO;
            continue;
        }
        for (i = 0; i < [list count]; i++) {
            NSString *fn = [list objectAtIndex: i];
            if ([fn isEqualToString: @"."] || [fn isEqualToString: @".."]) continue;
            NSString *item = [filesDir stringByAppendingPathComponent: fn];
            NSString *info = [infoDir stringByAppendingPathComponent: [fn stringByAppendingString: @".trashinfo"]];
            if ([fm removeItemAtPath: item error: NULL]) {
                if ([fm fileExistsAtPath: info] && ![fm removeItemAtPath: info error: NULL]) allRemoved = NO;
            } else {
                allRemoved = NO;
            }
        }
    }
    return allRemoved;
}

/* Only direct children have their own .trashinfo record. Resolve the parent,
 * leaving a symbolic link item itself intact for restoration. */
static inline BOOL puntaTrashItemIsTopLevel(NSString *trashItemPath)
{
    if (!trashItemPath || ![trashItemPath length]) return NO;
    NSString *name = [trashItemPath lastPathComponent];
    if ([name isEqualToString: @"."] || [name isEqualToString: @".."]) return NO;
    NSString *parent = [[trashItemPath stringByDeletingLastPathComponent] stringByResolvingSymlinksInPath];
    for (NSString *filesDir in puntaAllTrashFilesDirs()) {
        if ([parent isEqualToString: [filesDir stringByResolvingSymlinksInPath]]) return YES;
    }
    return NO;
}

static inline BOOL puntaTrashPutBackItem(NSString *trashItemPath, NSString **outRestoredPath)
{
    if (!puntaTrashItemIsTopLevel(trashItemPath)) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *bn = [trashItemPath lastPathComponent];
    NSString *filesParent = [trashItemPath stringByDeletingLastPathComponent];
    NSString *trashRoot = [filesParent stringByDeletingLastPathComponent];
    NSString *siblingInfoDir = [trashRoot stringByAppendingPathComponent: @"info"];
    NSString *infoPath = [siblingInfoDir stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%@.trashinfo", bn]];
    NSString *origPath = nil;
    NSString *infoTxt = [NSString stringWithContentsOfFile: infoPath encoding: NSUTF8StringEncoding error: NULL];
    if (infoTxt) {
        NSArray *lines = [infoTxt componentsSeparatedByString: @"\n"];
        NSUInteger i;
        for (i = 0; i < [lines count]; i++) {
            NSString *ln = [lines objectAtIndex: i];
            if ([ln hasPrefix: @"Path="]) {
                origPath = [[ln substringFromIndex: 5]
                    stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                break;
            }
        }
    }
    if (!origPath || [origPath length] == 0) {
        origPath = [[NSHomeDirectory() stringByAppendingPathComponent: @"Desktop"]
            stringByAppendingPathComponent: bn];
    }
    NSString *parentDir = [origPath stringByDeletingLastPathComponent];
    [fm createDirectoryAtPath: parentDir withIntermediateDirectories: YES attributes: nil error: NULL];
    NSString *finalDst = [fm fileExistsAtPath: origPath]
        ? puntaUniquePathInDir(parentDir, [origPath lastPathComponent])
        : origPath;
    if ([fm movePath: trashItemPath toPath: finalDst handler: nil]) {
        [fm removeFileAtPath: infoPath handler: nil];
        if (outRestoredPath) *outRestoredPath = finalDst;
        return YES;
    }
    return NO;
}

static inline BOOL puntaIsProtectedPath(NSString *path)
{
    if (!path || [path length] == 0) return YES;
    NSString *norm = [path stringByStandardizingPath];
    NSArray *protectedRoots = [NSArray arrayWithObjects:
        @"/", @"/Applications", @"/Library", @"/System", @"/Users", @"/Volumes",
        @"/bin", @"/boot", @"/dev", @"/etc", @"/home", @"/lib", @"/lib64",
        @"/media", @"/mnt", @"/opt", @"/proc", @"/root", @"/run", @"/sbin",
        @"/srv", @"/sys", @"/tmp", @"/usr", @"/var", nil];
    if ([protectedRoots containsObject: norm]) return YES;
    NSString *home = [NSHomeDirectory() stringByStandardizingPath];
    if ([norm isEqualToString: home]) return YES;
    if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Desktop"]]) return YES;
    if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Library"]]) return YES;
    if ([norm isEqualToString: [home stringByAppendingPathComponent: @".local/share/Trash"]]) return YES;
    if ([norm isEqualToString: [home stringByAppendingPathComponent: @".local/share/Trash/files"]]) return YES;
    return NO;
}

/* ============================================================================
 * Masaüstü Görünürlük Tercihleri (Global PuntaDesktop Domain API)
 * ============================================================================ */
static inline NSString *puntaDesktopPrefsPlistPath(void)
{
    return [puntaUserLibraryDir(@"Preferences") stringByAppendingPathComponent: @"Desktop.plist"];
}

static inline BOOL puntaDesktopPrefBool(NSString *key, BOOL defaultVal)
{
    if (!key || [key length] == 0) return defaultVal;
    NSDictionary *dom = [NSDictionary dictionaryWithContentsOfFile: puntaDesktopPrefsPlistPath()];
    id val = dom ? [dom objectForKey: key] : nil;
    if (!val) return defaultVal;
    return [val boolValue];
}

static inline void puntaSetDesktopPrefBool(NSString *key, BOOL val)
{
    if (!key || [key length] == 0) return;
    NSString *path = puntaDesktopPrefsPlistPath();
    NSDictionary *cur = [NSDictionary dictionaryWithContentsOfFile: path];
    NSMutableDictionary *dom = cur ? [NSMutableDictionary dictionaryWithDictionary: cur] : [NSMutableDictionary dictionary];
    [dom setObject: [NSNumber numberWithBool: val] forKey: key];
    [dom writeToFile: path atomically: YES];
    [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaDesktopReload" object: nil];
}

/* ============================================================================
 * Dosya Çakışma Diyaloğu (Replace / Keep Both / Skip / Merge + Apply to All)
 * ============================================================================ */
typedef enum {
    PuntaConflictReplace  = 0,
    PuntaConflictKeepBoth = 1,
    PuntaConflictSkip     = 2,
    PuntaConflictMerge    = 3,
    PuntaConflictCancel   = 4
} PuntaConflictChoice;

@interface PuntaConflictPanelHelper : NSObject
{
@public
    NSInteger chosenTag;
}
- (void) onBtn: (id)sender;
@end

@implementation PuntaConflictPanelHelper
- (void) onBtn: (id)sender
{
    chosenTag = [sender tag];
    [NSApp stopModalWithCode: chosenTag];
}
@end

static PuntaConflictPanelHelper *gPuntaConflictHelper = nil;

static inline PuntaConflictChoice puntaRunConflictPanel(NSString *msgText, NSString *infoText, BOOL isFolder, BOOL *applyAllOut)
{
    if (!gPuntaConflictHelper) gPuntaConflictHelper = [[PuntaConflictPanelHelper alloc] init];
    CGFloat w = 540.0, h = applyAllOut ? 164.0 : 138.0;
    NSPanel *panel = [[[NSPanel alloc]
        initWithContentRect: NSMakeRect(0, 0, w, h)
                  styleMask: NSTitledWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO] autorelease];
    [panel setReleasedWhenClosed: NO];
    [panel setTitle: PUNTAL(@"Conflict", @"Conflict")];
    [panel center];

    NSView *cv = [panel contentView];

    NSTextField *msgLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, h - 38, w - 40, 20)] autorelease];
    [msgLbl setBezeled: NO]; [msgLbl setDrawsBackground: NO];
    [msgLbl setEditable: NO]; [msgLbl setSelectable: NO];
    [msgLbl setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [msgLbl setStringValue: msgText];
    [cv addSubview: msgLbl];

    NSTextField *infoLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(20, h - 82, w - 40, 38)] autorelease];
    [infoLbl setBezeled: NO]; [infoLbl setDrawsBackground: NO];
    [infoLbl setEditable: NO]; [infoLbl setSelectable: NO];
    [infoLbl setFont: [NSFont systemFontOfSize: 11.5]];
    [infoLbl setStringValue: infoText];
    [cv addSubview: infoLbl];

    NSButton *cb = nil;
    if (applyAllOut) {
        cb = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 50, 280, 22)] autorelease];
        [cb setButtonType: NSSwitchButton];
        [cb setTitle: PUNTAL(@"Apply to all remaining conflicts", @"Apply to all remaining conflicts")];
        [cb setState: NSOffState];
        [cv addSubview: cb];
    }

    PuntaConflictPanelHelper *helper = gPuntaConflictHelper;
    helper->chosenTag = 15;

    NSButton *cancelBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 14, 64, 24)] autorelease];
    [cancelBtn setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [cancelBtn setKeyEquivalent: @"\033"];
    [cancelBtn setTag: 15];
    [cancelBtn setTarget: helper];
    [cancelBtn setAction: @selector(onBtn:)];
    [cv addSubview: cancelBtn];

    NSButton *skipBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(86, 14, 56, 24)] autorelease];
    [skipBtn setTitle: PUNTAL(@"Skip", @"Skip")];
    [skipBtn setTag: 14];
    [skipBtn setTarget: helper];
    [skipBtn setAction: @selector(onBtn:)];
    [cv addSubview: skipBtn];

    if (isFolder) {
        NSButton *mergeBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 86, 14, 70, 24)] autorelease];
        [mergeBtn setTitle: PUNTAL(@"Merge", @"Merge")];
        [mergeBtn setKeyEquivalent: @"\r"];
        [mergeBtn setTag: 10];
        [mergeBtn setTarget: helper];
        [mergeBtn setAction: @selector(onBtn:)];
        [cv addSubview: mergeBtn];

        NSButton *keepBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 174, 14, 82, 24)] autorelease];
        [keepBtn setTitle: PUNTAL(@"Keep Both", @"Keep Both")];
        [keepBtn setTag: 11];
        [keepBtn setTarget: helper];
        [keepBtn setAction: @selector(onBtn:)];
        [cv addSubview: keepBtn];

        NSButton *repBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 252, 14, 72, 24)] autorelease];
        [repBtn setTitle: PUNTAL(@"Replace", @"Replace")];
        [repBtn setTag: 12];
        [repBtn setTarget: helper];
        [repBtn setAction: @selector(onBtn:)];
        [cv addSubview: repBtn];

        if (applyAllOut) {
            NSButton *repAllBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 346, 14, 88, 24)] autorelease];
            [repAllBtn setTitle: PUNTAL(@"Replace All", @"Replace All")];
            [repAllBtn setTag: 13];
            [repAllBtn setTarget: helper];
            [repAllBtn setAction: @selector(onBtn:)];
            [cv addSubview: repAllBtn];
        }
    } else {
        NSButton *keepBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 100, 14, 84, 24)] autorelease];
        [keepBtn setTitle: PUNTAL(@"Keep Both", @"Keep Both")];
        [keepBtn setKeyEquivalent: @"\r"];
        [keepBtn setTag: 11];
        [keepBtn setTarget: helper];
        [keepBtn setAction: @selector(onBtn:)];
        [cv addSubview: keepBtn];

        NSButton *repBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 178, 14, 72, 24)] autorelease];
        [repBtn setTitle: PUNTAL(@"Replace", @"Replace")];
        [repBtn setTag: 12];
        [repBtn setTarget: helper];
        [repBtn setAction: @selector(onBtn:)];
        [cv addSubview: repBtn];

        if (applyAllOut) {
            NSButton *repAllBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 272, 14, 88, 24)] autorelease];
            [repAllBtn setTitle: PUNTAL(@"Replace All", @"Replace All")];
            [repAllBtn setTag: 13];
            [repAllBtn setTarget: helper];
            [repAllBtn setAction: @selector(onBtn:)];
            [cv addSubview: repAllBtn];
        }
    }

    [panel makeKeyAndOrderFront: nil];
    [NSApp runModalForWindow: panel];
    [panel orderOut: nil];

    if (helper->chosenTag == 15) {
        if (applyAllOut) *applyAllOut = NO;
        return PuntaConflictCancel;
    }
    if (applyAllOut) {
        *applyAllOut = (helper->chosenTag == 13) || (cb && [cb state] == NSOnState);
    }
    if (helper->chosenTag == 10) return PuntaConflictMerge;
    if (helper->chosenTag == 11) return PuntaConflictKeepBoth;
    if (helper->chosenTag == 12 || helper->chosenTag == 13) return PuntaConflictReplace;
    return PuntaConflictSkip;
}

static inline PuntaConflictChoice puntaPromptFileConflictEx(NSString *fileName, NSString *destDir, BOOL *applyAllOut)
{
    NSString *msg = [NSString stringWithFormat: PUNTAL(@"\"%@\" already exists", @"\"%@\" already exists"), fileName];
    NSString *info = [NSString stringWithFormat:
        PUNTAL(@"An item named \"%@\" already exists in \"%@\". Do you want to replace it?",
             @"An item named \"%@\" already exists in \"%@\". Do you want to replace it?"),
        fileName, [destDir lastPathComponent]];
    return puntaRunConflictPanel(msg, info, NO, applyAllOut);
}

static inline PuntaConflictChoice puntaPromptFileConflict(NSString *fileName, NSString *destDir)
{
    return puntaPromptFileConflictEx(fileName, destDir, NULL);
}

static inline PuntaConflictChoice puntaPromptFolderConflictEx(NSString *folderName, NSString *destDir, BOOL *applyAllOut)
{
    NSString *msg = [NSString stringWithFormat: PUNTAL(@"Folder \"%@\" already exists", @"Folder \"%@\" already exists"), folderName];
    NSString *info = [NSString stringWithFormat:
        PUNTAL(@"A folder named \"%@\" already exists in \"%@\". Merge its contents, replace it, or keep both?",
             @"A folder named \"%@\" already exists in \"%@\". Merge its contents, replace it, or keep both?"),
        folderName, [destDir lastPathComponent]];
    return puntaRunConflictPanel(msg, info, YES, applyAllOut);
}

static inline PuntaConflictChoice puntaPromptFolderConflict(NSString *folderName, NSString *destDir)
{
    return puntaPromptFolderConflictEx(folderName, destDir, NULL);
}

static inline void puntaLocalizeViewTree(NSView *v)
{
    if (!v) return;
    if ([v isKindOfClass: [NSPopUpButton class]]) {
        NSPopUpButton *pop = (NSPopUpButton *)v;
        NSInteger n = [pop numberOfItems];
        NSInteger i;
        for (i = 0; i < n; i++) {
            NSMenuItem *mi = [pop itemAtIndex: i];
            NSString *t = [mi title];
            if (t && [t length] > 0) {
                NSString *lt = PUNTAL(t, t);
                if (![lt isEqualToString: t]) [mi setTitle: lt];
            }
        }
    } else if ([v isKindOfClass: [NSButton class]]) {
        NSButton *b = (NSButton *)v;
        NSString *t = [b title];
        if (t && [t length] > 0) {
            NSString *lt = PUNTAL(t, t);
            if (![lt isEqualToString: t]) [b setTitle: lt];
        }
    } else if ([v isKindOfClass: [NSTextField class]]) {
        NSTextField *tf = (NSTextField *)v;
        if (![tf isEditable]) {
            NSString *s = [tf stringValue];
            if (s && [s length] > 0) {
                NSString *ls = PUNTAL(s, s);
                if (![ls isEqualToString: s]) [tf setStringValue: ls];
            }
        }
    } else if ([v isKindOfClass: [NSBox class]]) {
        NSBox *bx = (NSBox *)v;
        NSString *t = [bx title];
        if (t && [t length] > 0) {
            NSString *lt = PUNTAL(t, t);
            if (![lt isEqualToString: t]) [bx setTitle: lt];
        }
    } else if ([v isKindOfClass: [NSTabView class]]) {
        NSTabView *tv = (NSTabView *)v;
        NSArray *items = [tv tabViewItems];
        NSUInteger i;
        for (i = 0; i < [items count]; i++) {
            NSTabViewItem *ti = [items objectAtIndex: i];
            NSString *lb = [ti label];
            if (lb && [lb length] > 0) {
                NSString *llb = PUNTAL(lb, lb);
                if (![llb isEqualToString: lb]) [ti setLabel: llb];
            }
            puntaLocalizeViewTree([ti view]);
        }
    }
    NSArray *subs = [v subviews];
    NSUInteger si;
    for (si = 0; si < [subs count]; si++) {
        puntaLocalizeViewTree([subs objectAtIndex: si]);
    }
}

/* GNUstep NSAlert does not implement setAccessoryView:, so provide a shared
 * Platinum modal helper for dialogs that embed a text field or popup control. */
@interface _PuntaAccessoryModalTarget : NSObject
- (void) onOK: (id)sender;
- (void) onCancel: (id)sender;
@end

@implementation _PuntaAccessoryModalTarget
- (void) onOK: (id)sender     { [NSApp stopModalWithCode: NSOKButton]; }
- (void) onCancel: (id)sender { [NSApp stopModalWithCode: NSCancelButton]; }
@end

static inline BOOL puntaRunModalAccessoryDialog(NSString *title, NSString *prompt,
                                              NSString *okTitle, NSString *cancelTitle,
                                              NSView *accessory)
{
    CGFloat accW = accessory ? MAX(240.0, [accessory frame].size.width) : 260.0;
    CGFloat accH = accessory ? MAX(24.0, [accessory frame].size.height) : 26.0;
    CGFloat w = MAX(320.0, accW + 32.0);
    CGFloat h = 92.0 + accH;
    NSPanel *dlg = [[[NSPanel alloc]
        initWithContentRect: NSMakeRect(0, 0, w, h)
                  styleMask: NSTitledWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO] autorelease];
    [dlg setTitle: (title ?: @"")];
    NSView *cv = [dlg contentView];
    _PuntaAccessoryModalTarget *tgt = [[[_PuntaAccessoryModalTarget alloc] init] autorelease];

    NSTextField *lbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, h - 38, w - 32, 22)] autorelease];
    [lbl setStringValue: (prompt ?: @"")];
    [lbl setBezeled: NO];
    [lbl setDrawsBackground: NO];
    [lbl setEditable: NO];
    [lbl setSelectable: NO];
    [cv addSubview: lbl];

    if (accessory) {
        [accessory setFrame: NSMakeRect(16, 48, w - 32, accH)];
        [cv addSubview: accessory];
    }

    if (cancelTitle && [cancelTitle length] > 0) {
        NSButton *cb = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 196, 12, 86, 26)] autorelease];
        [cb setTitle: cancelTitle];
        [cb setTarget: tgt];
        [cb setAction: @selector(onCancel:)];
        [cv addSubview: cb];
    }

    NSButton *ob = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 102, 12, 86, 26)] autorelease];
    [ob setTitle: (okTitle ?: PUNTAL(@"OK", @"OK"))];
    [ob setKeyEquivalent: @"\r"];
    [ob setTarget: tgt];
    [ob setAction: @selector(onOK:)];
    [cv addSubview: ob];

    [dlg center];
    if (accessory && [accessory acceptsFirstResponder]) {
        [dlg makeFirstResponder: accessory];
    }
    NSInteger res = [NSApp runModalForWindow: dlg];
    [dlg orderOut: nil];
    return (res == NSOKButton);
}

static inline NSString *puntaSelectCUPSPrinter(NSString *dialogTitle)
{
    NSMutableArray *printers = [NSMutableArray array];
    FILE *fp = popen("lpstat -p 2>/dev/null | awk '{print $2}'", "r");
    if (fp) {
        char buf[256];
        while (fgets(buf, sizeof(buf), fp)) {
            NSString *p = [[NSString stringWithUTF8String: buf]
                stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([p length] > 0) [printers addObject: p];
        }
        pclose(fp);
    }
    if ([printers count] == 0) {
        NSRunAlertPanel(PUNTAL(@"Print (CUPS)", @"Print (CUPS)"),
                        PUNTAL(@"No CUPS printers found. Configure a printer in CUPS (http://localhost:631) first.",
                             @"No CUPS printers found. Configure a printer in CUPS (http://localhost:631) first."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return nil;
    }
    NSPopUpButton *pop = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(0, 0, 260, 26) pullsDown: NO] autorelease];
    [pop addItemsWithTitles: printers];
    if (!puntaRunModalAccessoryDialog(dialogTitle,
                                    PUNTAL(@"Select CUPS printer:", @"Select CUPS printer:"),
                                    PUNTAL(@"Print", @"Print"),
                                    PUNTAL(@"Cancel", @"Cancel"),
                                    pop)) {
        return nil;
    }
    return [pop titleOfSelectedItem];
}

#import "PuntaSecurity.h"
#import "PuntaScreen.h"
#import "PuntaThumbnails.h"
#import "PuntaDirWatcher.h"
#import "PuntaFileOps.h"

/* Launch a .app bundle cleanly even if it lives on a noexec removable/optical volume (CD/DVD/USB). */
static inline void puntaLaunchAppBundle(NSString *appPath)
{
    if (!appPath || [appPath length] == 0) return;
    struct statvfs stv;
    BOOL isNoExec = NO;
#ifdef ST_NOEXEC
    if (statvfs([appPath UTF8String], &stv) == 0 && (stv.f_flag & ST_NOEXEC)) {
        isNoExec = YES;
    }
#else
    if (statvfs([appPath UTF8String], &stv) == 0 && (stv.f_flag & 8UL)) {
        isNoExec = YES;
    }
#endif
    if (!isNoExec && ([appPath hasPrefix: @"/media/"] || [appPath hasPrefix: @"/run/media/"] || [appPath hasPrefix: @"/Volumes/"])) {
        /* Some ISO9660 mounts omit execute bit on binaries even without ST_NOEXEC */
        NSString *base = [[appPath lastPathComponent] stringByDeletingPathExtension];
        NSString *exe = [appPath stringByAppendingPathComponent: base];
        if (![[NSFileManager defaultManager] isExecutableFileAtPath: exe]) {
            isNoExec = YES;
        }
    }
    if (isNoExec) {
        NSString *rtDir = puntaRuntimeDir();
        if (!rtDir) return;
        NSString *stageRoot = [rtDir stringByAppendingPathComponent: @"run-apps"];
        NSString *dst = [stageRoot stringByAppendingPathComponent: [appPath lastPathComponent]];
        NSString *srcParent = [appPath stringByDeletingLastPathComponent];
        NSString *cmd = [NSString stringWithFormat:
            @"mkdir -p %@ && rm -rf %@ && cp -a %@ %@ && chmod -R u+rx %@ && PUNTA_SOURCE_MEDIA=%@ /usr/bin/openapp %@ >/dev/null 2>&1 &",
            puntaShellQuote(stageRoot), puntaShellQuote(dst), puntaShellQuote(appPath), puntaShellQuote(dst),
            puntaShellQuote(dst), puntaShellQuote(srcParent), puntaShellQuote(dst)];
        system([cmd UTF8String]);
        return;
    }
    [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp"
                             arguments: [NSArray arrayWithObject: appPath]];
}

/* Open PuntaTerminal directly in the specified directory (reuses running instance via DNC
 * or launches a fresh PuntaTerminal with PUNTA_TERM_CWD). */
static inline void puntaOpenTerminalAtPath(NSString *dirPath)
{
    NSString *target = (dirPath && [dirPath length] > 0) ? [dirPath stringByStandardizingPath] : NSHomeDirectory();
    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath: target isDirectory: &isDir] || !isDir) {
        NSString *parent = [target stringByDeletingLastPathComponent];
        if (parent && [parent length] > 0 &&
            [[NSFileManager defaultManager] fileExistsAtPath: parent isDirectory: &isDir] && isDir) {
            target = parent;
        } else {
            target = NSHomeDirectory();
        }
    }
    char chk[128];
    snprintf(chk, sizeof(chk), "pgrep -u %d -x Terminal >/dev/null 2>&1", (int)getuid());
    if (system(chk) == 0) {
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaOpenTerminalAtPath"
                          object: target];
        return;
    }
    NSString *cmd = [NSString stringWithFormat:
        @"PUNTA_TERM_CWD=%@ /usr/bin/openapp /Applications/Terminal.app >/dev/null 2>&1 &",
        puntaShellQuote(target)];
    system([cmd UTF8String]);
}

/* Cached double-click threshold in seconds from NSGlobalDomain PuntaDoubleClickMs (250-900 ms) */
static inline NSTimeInterval puntaDoubleClickInterval(void)
{
    static NSTimeInterval cachedSec = 0.45;
    static NSTimeInterval lastCheck = 0.0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (lastCheck == 0.0 || (now - lastCheck) >= 2.0) {
        lastCheck = now;
        NSString *rtDir = puntaRuntimeDir();
        NSString *rtPath = rtDir ? [rtDir stringByAppendingPathComponent: @"double_click_ms"] : nil;
        NSString *s = rtPath ? [NSString stringWithContentsOfFile: rtPath encoding: NSUTF8StringEncoding error: NULL] : nil;
        NSInteger ms = 0;
        if (s && [s length] > 0) {
            ms = [s integerValue];
        }
        if (ms < 200 || ms > 950) {
            ms = [[NSUserDefaults standardUserDefaults] integerForKey: @"PuntaDoubleClickMs"];
        }
        if (ms >= 200 && ms <= 950) {
            cachedSec = (NSTimeInterval)ms / 1000.0;
        } else {
            cachedSec = 0.45;
        }
    }
    return cachedSec;
}

/* Extract an 8-bit color channel from an XImage pixel using arbitrary Visual mask (RGB888, BGR888, RGB565, etc.) */
static inline unsigned char puntaXMaskExtract8(unsigned long px, unsigned long mask)
{
    if (mask == 0) return 0;
    int shift = 0;
    unsigned long m = mask;
    while ((m & 1UL) == 0) { m >>= 1; shift++; }
    unsigned long val = (px & mask) >> shift;
    if (m == 0xFFUL) return (unsigned char)val;
    return (unsigned char)((val * 255UL + (m >> 1)) / m);
}

/* Resolve real X11 Window XID from GNUstep NSWindow (not XGServer's internal 1-based table index) */
static inline Window puntaX11WindowFromNSWindow(NSWindow *win)
{
    if (!win) return None;
    NSInteger wn = [win windowNumber];
    if (wn <= 0) return None;
    void *dev = [GSCurrentServer() windowDevice: (int)wn];
    if (dev) return (Window)(uintptr_t)dev;
    return None;
}

/* Send EWMH _NET_ACTIVE_WINDOW for an NSWindow to puntawm (e.g., focusing the desktop window) */
static inline void puntaActivateX11Window(NSWindow *win)
{
    if (!win) return;
    typedef Display *(*PFN_XOpenDisplay)(const char *);
    typedef int (*PFN_XCloseDisplay)(Display *);
    typedef Atom (*PFN_XInternAtom)(Display *, const char *, Bool);
    typedef Status (*PFN_XSendEvent)(Display *, Window, Bool, long, XEvent *);
    typedef int (*PFN_XFlush)(Display *);

    static void *xlib = NULL;
    static PFN_XOpenDisplay fnOpen = NULL;
    static PFN_XCloseDisplay fnClose = NULL;
    static PFN_XInternAtom fnIntern = NULL;
    static PFN_XSendEvent fnSend = NULL;
    static PFN_XFlush fnFlush = NULL;
    static BOOL tried = NO;
    if (!tried) {
        tried = YES;
        xlib = dlopen("libX11.so.6", RTLD_LAZY);
        if (xlib) {
            fnOpen   = (PFN_XOpenDisplay)dlsym(xlib, "XOpenDisplay");
            fnClose  = (PFN_XCloseDisplay)dlsym(xlib, "XCloseDisplay");
            fnIntern = (PFN_XInternAtom)dlsym(xlib, "XInternAtom");
            fnSend   = (PFN_XSendEvent)dlsym(xlib, "XSendEvent");
            fnFlush  = (PFN_XFlush)dlsym(xlib, "XFlush");
        }
    }
    if (!fnOpen || !fnClose || !fnIntern || !fnSend || !fnFlush) return;

    Window xw = puntaX11WindowFromNSWindow(win);
    if (xw == None) return;
    Display *dpy = fnOpen(NULL);
    if (!dpy) return;
    Atom activeAtom = fnIntern(dpy, "_NET_ACTIVE_WINDOW", False);
    if (activeAtom != None) {
        XEvent ev;
        memset(&ev, 0, sizeof(ev));
        ev.type = ClientMessage;
        ev.xclient.window = xw;
        ev.xclient.message_type = activeAtom;
        ev.xclient.format = 32;
        ev.xclient.data.l[0] = 1;
        ev.xclient.data.l[1] = CurrentTime;
        ev.xclient.data.l[2] = 0;
        fnSend(dpy, DefaultRootWindow(dpy), False,
               SubstructureRedirectMask | SubstructureNotifyMask, &ev);
        fnFlush(dpy);
    }
    fnClose(dpy);
}

#endif /* PuntaKIT_H */
