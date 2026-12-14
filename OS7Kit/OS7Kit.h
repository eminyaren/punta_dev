#ifndef OS7KIT_H
#define OS7KIT_H

#import <AppKit/AppKit.h>
#import "OS7Localize.h"
#include <stdarg.h>
#include <sys/stat.h>
#include <unistd.h>
#include <signal.h>
#include <execinfo.h>
#include <fcntl.h>

/* ============================================================================
 * OS7Kit — Temel İşletim Sistemi Çerçevesi
 * Merkezi Dizinler, Loglama, Çakışma Diyaloğu, Çöp Geri Al (Put Back), Undo
 * ============================================================================ */

static inline NSString *os7UserLibraryDir(NSString *subdir)
{
    NSString *base = [NSHomeDirectory() stringByAppendingPathComponent: @"GNUstep/Library"];
    NSString *dir = (subdir && [subdir length] > 0) ? [base stringByAppendingPathComponent: subdir] : base;
    [[NSFileManager defaultManager] createDirectoryAtPath: dir
                              withIntermediateDirectories: YES
                                               attributes: nil
                                                    error: NULL];
    return dir;
}

static inline NSString *os7LogsDir(void)
{
    return os7UserLibraryDir(@"Logs");
}

static inline void os7Log(NSString *appName, NSString *fmt, ...)
{
    if (!fmt) return;
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[[NSString alloc] initWithFormat: fmt arguments: ap] autorelease];
    va_end(ap);

    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    [df setDateFormat: @"yyyy-MM-dd HH:mm:ss"];
    NSString *line = [NSString stringWithFormat: @"[%@] %@\n", [df stringFromDate: [NSDate date]], msg];

    NSString *logPath = [os7LogsDir() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%@.log", (appName ? appName : @"OS7")]];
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

static NSString *gOS7CrashAppName = nil;
static char gOS7CrashLogPath[1024] = "/tmp/os7_crash.log";

static void os7SignalCrashHandler(int sig)
{
    int fd = open(gOS7CrashLogPath, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd >= 0) {
        const char *hdr = (sig == SIGSEGV) ? "\n=== CRASH SIGSEGV ===\n"
                        : (sig == SIGABRT) ? "\n=== CRASH SIGABRT ===\n"
                        : (sig == SIGBUS)  ? "\n=== CRASH SIGBUS ===\n"
                        : "\n=== CRASH SIGNAL ===\n";
        ssize_t unused = write(fd, hdr, strlen(hdr));
        (void)unused;
        void *frames[48];
        int n = backtrace(frames, 48);
        backtrace_symbols_fd(frames, n, fd);
        close(fd);
    }
    signal(sig, SIG_DFL);
    raise(sig);
}

static void os7KitUncaughtExceptionHandler(NSException *ex)
{
    os7Log((gOS7CrashAppName ? gOS7CrashAppName : @"OS7App"),
           @"UNCAUGHT EXCEPTION: %@ — %@\n%@",
           [ex name], [ex reason], [ex callStackSymbols]);
}

static inline void os7InstallCrashLogger(NSString *appName)
{
    if (gOS7CrashAppName != appName) {
        [gOS7CrashAppName release];
        gOS7CrashAppName = [appName copy];
    }
    NSString *lp = [os7LogsDir() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%@.log", (appName ? appName : @"OS7")]];
    snprintf(gOS7CrashLogPath, sizeof(gOS7CrashLogPath), "%s", [lp UTF8String]);
    NSSetUncaughtExceptionHandler(os7KitUncaughtExceptionHandler);
    signal(SIGSEGV, os7SignalCrashHandler);
    signal(SIGABRT, os7SignalCrashHandler);
    signal(SIGBUS,  os7SignalCrashHandler);
    signal(SIGILL,  os7SignalCrashHandler);
    signal(SIGFPE,  os7SignalCrashHandler);
}

static inline NSString *os7TruncateMiddle(NSString *text, CGFloat maxWidth, NSDictionary *attrs)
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

static inline BOOL os7IsHiddenSystemEntryInDir(NSString *dirPath, NSString *name)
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
static inline NSString *os7TrashFilesDir(void)
{
    NSString *d = [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/Trash/files"];
    [[NSFileManager defaultManager] createDirectoryAtPath: d withIntermediateDirectories: YES attributes: nil error: NULL];
    return d;
}

static inline NSString *os7TrashInfoDir(void)
{
    NSString *d = [NSHomeDirectory() stringByAppendingPathComponent: @".local/share/Trash/info"];
    [[NSFileManager defaultManager] createDirectoryAtPath: d withIntermediateDirectories: YES attributes: nil error: NULL];
    return d;
}

static inline NSString *os7UniquePathInDir(NSString *dir, NSString *name)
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

static inline NSString *os7MountPointForPath(NSString *path)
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

static inline void os7TrashDirsForSourcePath(NSString *srcPath, NSString **outFilesDir, NSString **outInfoDir)
{
    NSString *defFiles = os7TrashFilesDir();
    NSString *defInfo  = os7TrashInfoDir();
    if (srcPath) {
        struct stat srcSt, homeSt;
        if (lstat([srcPath UTF8String], &srcSt) == 0 &&
            stat([NSHomeDirectory() UTF8String], &homeSt) == 0 &&
            srcSt.st_dev != homeSt.st_dev) {
            NSString *mp = os7MountPointForPath(srcPath);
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

static inline NSArray *os7AllTrashFilesDirs(void)
{
    NSMutableArray *dirs = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSString *defFiles = os7TrashFilesDir();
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

static inline NSArray *os7AllTrashItemPaths(void)
{
    NSMutableArray *res = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *dirs = os7AllTrashFilesDirs();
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

static inline void os7EmptyAllTrashes(void)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *dirs = os7AllTrashFilesDirs();
    NSUInteger d, i;
    for (d = 0; d < [dirs count]; d++) {
        NSString *filesDir = [dirs objectAtIndex: d];
        NSString *infoDir = [[filesDir stringByDeletingLastPathComponent] stringByAppendingPathComponent: @"info"];
        NSArray *list = [fm directoryContentsAtPath: filesDir];
        for (i = 0; i < [list count]; i++) {
            NSString *fn = [list objectAtIndex: i];
            if ([fn isEqualToString: @"."] || [fn isEqualToString: @".."]) continue;
            [fm removeFileAtPath: [filesDir stringByAppendingPathComponent: fn] handler: nil];
            [fm removeFileAtPath: [infoDir stringByAppendingPathComponent: [fn stringByAppendingString: @".trashinfo"]] handler: nil];
        }
    }
}

static inline BOOL os7TrashPutBackItem(NSString *trashItemPath, NSString **outRestoredPath)
{
    if (!trashItemPath) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *bn = [trashItemPath lastPathComponent];
    NSString *filesParent = [trashItemPath stringByDeletingLastPathComponent];
    NSString *trashRoot = [filesParent stringByDeletingLastPathComponent];
    NSString *siblingInfoDir = [trashRoot stringByAppendingPathComponent: @"info"];
    NSString *infoPath = [siblingInfoDir stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%@.trashinfo", bn]];
    if (![fm fileExistsAtPath: infoPath]) {
        infoPath = [os7TrashInfoDir() stringByAppendingPathComponent:
            [NSString stringWithFormat: @"%@.trashinfo", bn]];
    }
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
        ? os7UniquePathInDir(parentDir, [origPath lastPathComponent])
        : origPath;
    if ([fm movePath: trashItemPath toPath: finalDst handler: nil]) {
        [fm removeFileAtPath: infoPath handler: nil];
        if (outRestoredPath) *outRestoredPath = finalDst;
        return YES;
    }
    return NO;
}

static inline BOOL os7IsProtectedPath(NSString *path)
{
    if (!path || [path length] == 0) return YES;
    NSString *norm = [path stringByStandardizingPath];
    NSArray *protectedRoots = [NSArray arrayWithObjects:
        @"/", @"/Applications", @"/Library", @"/System", @"/Users", @"/Volumes",
        @"/bin", @"/boot", @"/dev", @"/etc", @"/home", @"/lib", @"/lib64",
        @"/media", @"/mnt", @"/opt", @"/proc", @"/root", @"/run", @"/sbin",
        @"/srv", @"/sys", @"/tmp", @"/usr", @"/var", nil];
    if ([protectedRoots containsObject: norm]) return YES;
    if ([norm isEqualToString: NSHomeDirectory()]) return YES;
    return NO;
}

/* ============================================================================
 * Dosya Çakışma Diyaloğu (Replace / Keep Both / Skip / Merge + Apply to All)
 * ============================================================================ */
typedef enum {
    OS7ConflictReplace  = 0,
    OS7ConflictKeepBoth = 1,
    OS7ConflictSkip     = 2,
    OS7ConflictMerge    = 3,
    OS7ConflictCancel   = 4
} OS7ConflictChoice;

@interface OS7ConflictPanelHelper : NSObject
{
@public
    NSInteger chosenTag;
}
- (void) onBtn: (id)sender;
@end

@implementation OS7ConflictPanelHelper
- (void) onBtn: (id)sender
{
    chosenTag = [sender tag];
    [NSApp stopModalWithCode: chosenTag];
}
@end

static OS7ConflictPanelHelper *gOS7ConflictHelper = nil;

static inline OS7ConflictChoice os7RunConflictPanel(NSString *msgText, NSString *infoText, BOOL isFolder, BOOL *applyAllOut)
{
    if (!gOS7ConflictHelper) gOS7ConflictHelper = [[OS7ConflictPanelHelper alloc] init];
    CGFloat w = 540.0, h = applyAllOut ? 164.0 : 138.0;
    NSPanel *panel = [[[NSPanel alloc]
        initWithContentRect: NSMakeRect(0, 0, w, h)
                  styleMask: NSTitledWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO] autorelease];
    [panel setReleasedWhenClosed: NO];
    [panel setTitle: OS7L(@"Conflict", @"Conflict")];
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
        [cb setTitle: OS7L(@"Apply to all remaining conflicts", @"Apply to all remaining conflicts")];
        [cb setState: NSOffState];
        [cv addSubview: cb];
    }

    OS7ConflictPanelHelper *helper = gOS7ConflictHelper;
    helper->chosenTag = 15;

    NSButton *cancelBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 14, 64, 24)] autorelease];
    [cancelBtn setTitle: OS7L(@"Cancel", @"Cancel")];
    [cancelBtn setKeyEquivalent: @"\033"];
    [cancelBtn setTag: 15];
    [cancelBtn setTarget: helper];
    [cancelBtn setAction: @selector(onBtn:)];
    [cv addSubview: cancelBtn];

    NSButton *skipBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(86, 14, 56, 24)] autorelease];
    [skipBtn setTitle: OS7L(@"Skip", @"Skip")];
    [skipBtn setTag: 14];
    [skipBtn setTarget: helper];
    [skipBtn setAction: @selector(onBtn:)];
    [cv addSubview: skipBtn];

    if (isFolder) {
        NSButton *mergeBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 86, 14, 70, 24)] autorelease];
        [mergeBtn setTitle: OS7L(@"Merge", @"Merge")];
        [mergeBtn setKeyEquivalent: @"\r"];
        [mergeBtn setTag: 10];
        [mergeBtn setTarget: helper];
        [mergeBtn setAction: @selector(onBtn:)];
        [cv addSubview: mergeBtn];

        NSButton *keepBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 174, 14, 82, 24)] autorelease];
        [keepBtn setTitle: OS7L(@"Keep Both", @"Keep Both")];
        [keepBtn setTag: 11];
        [keepBtn setTarget: helper];
        [keepBtn setAction: @selector(onBtn:)];
        [cv addSubview: keepBtn];

        NSButton *repBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 252, 14, 72, 24)] autorelease];
        [repBtn setTitle: OS7L(@"Replace", @"Replace")];
        [repBtn setTag: 12];
        [repBtn setTarget: helper];
        [repBtn setAction: @selector(onBtn:)];
        [cv addSubview: repBtn];

        if (applyAllOut) {
            NSButton *repAllBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 346, 14, 88, 24)] autorelease];
            [repAllBtn setTitle: OS7L(@"Replace All", @"Replace All")];
            [repAllBtn setTag: 13];
            [repAllBtn setTarget: helper];
            [repAllBtn setAction: @selector(onBtn:)];
            [cv addSubview: repAllBtn];
        }
    } else {
        NSButton *keepBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 100, 14, 84, 24)] autorelease];
        [keepBtn setTitle: OS7L(@"Keep Both", @"Keep Both")];
        [keepBtn setKeyEquivalent: @"\r"];
        [keepBtn setTag: 11];
        [keepBtn setTarget: helper];
        [keepBtn setAction: @selector(onBtn:)];
        [cv addSubview: keepBtn];

        NSButton *repBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 178, 14, 72, 24)] autorelease];
        [repBtn setTitle: OS7L(@"Replace", @"Replace")];
        [repBtn setTag: 12];
        [repBtn setTarget: helper];
        [repBtn setAction: @selector(onBtn:)];
        [cv addSubview: repBtn];

        if (applyAllOut) {
            NSButton *repAllBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 272, 14, 88, 24)] autorelease];
            [repAllBtn setTitle: OS7L(@"Replace All", @"Replace All")];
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
        return OS7ConflictCancel;
    }
    if (applyAllOut) {
        *applyAllOut = (helper->chosenTag == 13) || (cb && [cb state] == NSOnState);
    }
    if (helper->chosenTag == 10) return OS7ConflictMerge;
    if (helper->chosenTag == 11) return OS7ConflictKeepBoth;
    if (helper->chosenTag == 12 || helper->chosenTag == 13) return OS7ConflictReplace;
    return OS7ConflictSkip;
}

static inline OS7ConflictChoice os7PromptFileConflictEx(NSString *fileName, NSString *destDir, BOOL *applyAllOut)
{
    NSString *msg = [NSString stringWithFormat: OS7L(@"\"%@\" already exists", @"\"%@\" already exists"), fileName];
    NSString *info = [NSString stringWithFormat:
        OS7L(@"An item named \"%@\" already exists in \"%@\". Do you want to replace it?",
             @"An item named \"%@\" already exists in \"%@\". Do you want to replace it?"),
        fileName, [destDir lastPathComponent]];
    return os7RunConflictPanel(msg, info, NO, applyAllOut);
}

static inline OS7ConflictChoice os7PromptFileConflict(NSString *fileName, NSString *destDir)
{
    return os7PromptFileConflictEx(fileName, destDir, NULL);
}

static inline OS7ConflictChoice os7PromptFolderConflictEx(NSString *folderName, NSString *destDir, BOOL *applyAllOut)
{
    NSString *msg = [NSString stringWithFormat: OS7L(@"Folder \"%@\" already exists", @"Folder \"%@\" already exists"), folderName];
    NSString *info = [NSString stringWithFormat:
        OS7L(@"A folder named \"%@\" already exists in \"%@\". Merge its contents, replace it, or keep both?",
             @"A folder named \"%@\" already exists in \"%@\". Merge its contents, replace it, or keep both?"),
        folderName, [destDir lastPathComponent]];
    return os7RunConflictPanel(msg, info, YES, applyAllOut);
}

static inline OS7ConflictChoice os7PromptFolderConflict(NSString *folderName, NSString *destDir)
{
    return os7PromptFolderConflictEx(folderName, destDir, NULL);
}

static inline void os7LocalizeViewTree(NSView *v)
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
                NSString *lt = OS7L(t, t);
                if (![lt isEqualToString: t]) [mi setTitle: lt];
            }
        }
    } else if ([v isKindOfClass: [NSButton class]]) {
        NSButton *b = (NSButton *)v;
        NSString *t = [b title];
        if (t && [t length] > 0) {
            NSString *lt = OS7L(t, t);
            if (![lt isEqualToString: t]) [b setTitle: lt];
        }
    } else if ([v isKindOfClass: [NSTextField class]]) {
        NSTextField *tf = (NSTextField *)v;
        if (![tf isEditable]) {
            NSString *s = [tf stringValue];
            if (s && [s length] > 0) {
                NSString *ls = OS7L(s, s);
                if (![ls isEqualToString: s]) [tf setStringValue: ls];
            }
        }
    } else if ([v isKindOfClass: [NSBox class]]) {
        NSBox *bx = (NSBox *)v;
        NSString *t = [bx title];
        if (t && [t length] > 0) {
            NSString *lt = OS7L(t, t);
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
                NSString *llb = OS7L(lb, lb);
                if (![llb isEqualToString: lb]) [ti setLabel: llb];
            }
            os7LocalizeViewTree([ti view]);
        }
    }
    NSArray *subs = [v subviews];
    NSUInteger si;
    for (si = 0; si < [subs count]; si++) {
        os7LocalizeViewTree([subs objectAtIndex: si]);
    }
}

#import "OS7Security.h"
#import "OS7Screen.h"
#import "OS7Thumbnails.h"
#import "OS7DirWatcher.h"
#import "OS7FileOps.h"

#endif /* OS7KIT_H */
