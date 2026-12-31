#ifndef PuntaFILEOPS_H
#define PuntaFILEOPS_H

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#import "PuntaLocalize.h"
#import "PuntaSecurity.h"
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/syscall.h>
#include <sys/vfs.h>
#include <sys/wait.h>
#include <sys/xattr.h>
#include <unistd.h>
#include <dlfcn.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>

static NSMutableArray *gPuntaActiveCopyJobs = nil;
static NSMutableArray *gPuntaPendingCopyJobs = nil;
static NSMutableArray *gPuntaTransferRows = nil;
static NSWindow *gPuntaTransfersWin = nil;

static inline void puntaCopyXattrs(const char *srcC, const char *dstC)
{
    ssize_t len = llistxattr(srcC, NULL, 0);
    if (len <= 0) return;
    char *names = (char *)malloc((size_t)len);
    if (!names) return;
    ssize_t rlen = llistxattr(srcC, names, (size_t)len);
    if (rlen > 0) {
        ssize_t pos = 0;
        while (pos < rlen) {
            const char *key = names + pos;
            size_t klen = strlen(key);
            if (strncmp(key, "user.", 5) == 0) {
                ssize_t vlen = lgetxattr(srcC, key, NULL, 0);
                if (vlen >= 0 && vlen <= 65536) {
                    void *val = malloc((size_t)(vlen > 0 ? vlen : 1));
                    if (val) {
                        ssize_t got = lgetxattr(srcC, key, val, (size_t)vlen);
                        if (got >= 0) {
                            lsetxattr(dstC, key, val, (size_t)got, 0);
                        }
                        free(val);
                    }
                }
            }
            pos += (ssize_t)klen + 1;
        }
    }
    free(names);
}

#ifndef FICLONE
#define FICLONE _IOW(0x94, 9, int)
#endif
#ifndef MSDOS_SUPER_MAGIC
#define MSDOS_SUPER_MAGIC 0x4d44
#endif
#ifndef EXFAT_SUPER_MAGIC
#define EXFAT_SUPER_MAGIC 0x2011BAB0UL
#endif

typedef struct {
    BOOL hasFileChoice;
    PuntaConflictChoice fileChoice;
    BOOL hasFolderChoice;
    PuntaConflictChoice folderChoice;
} PuntaConflictBatch;

typedef enum {
    PuntaTransferDefault   = 0,
    PuntaTransferForceCopy = 1,
    PuntaTransferSymlink   = 2
} PuntaTransferMode;

static inline NSString *puntaFormatBytes(unsigned long long b)
{
    if (b >= 1024ULL * 1024ULL * 1024ULL) {
        return [NSString stringWithFormat: @"%.1f GB", (double)b / (1024.0 * 1024.0 * 1024.0)];
    }
    if (b >= 1024ULL * 1024ULL) {
        return [NSString stringWithFormat: @"%.1f MB", (double)b / (1024.0 * 1024.0)];
    }
    if (b >= 1024ULL) {
        return [NSString stringWithFormat: @"%.1f KB", (double)b / 1024.0];
    }
    return [NSString stringWithFormat: @"%llu B", b];
}

@interface PuntaCopyJob : NSObject
{
    NSString *srcPath;
    NSString *dstPath;
    BOOL moveAfter;
    NSArray *batchTasks;
    NSString *dstDirLabel;
    id notifyTarget;
    SEL notifySel;

    NSView *rowView;
    NSTextField *titleLabel;
    NSTextField *detailLabel;
    NSProgressIndicator *bar;
    NSButton *pauseBtn;
    NSButton *cancelBtn;

    volatile BOOL cancelled;
    volatile BOOL paused;
    BOOL started;
    unsigned long long totalBytes;
    unsigned long long copiedBytes;
    NSUInteger totalItems;
    NSUInteger copiedItems;
    NSTimeInterval lastUiTick;
    NSString *errorMessage;
}
+ (void) measurePath: (NSString *)path bytes: (unsigned long long *)outBytes items: (NSUInteger *)outItems;
+ (BOOL) copyBatch: (NSArray *)taskList
        dstDirName: (NSString *)dstName
            target: (id)tgt
            action: (SEL)sel;
+ (BOOL) copyFrom: (NSString *)src
               to: (NSString *)dst
        moveAfter: (BOOL)mv
           target: (id)tgt
           action: (SEL)sel;
- (void) buildRowView;
- (NSView *) rowView;
- (void) startWorker;
@end

static inline void puntaRebuildTransfersLayout(void)
{
    @try {
        if (!gPuntaTransferRows || [gPuntaTransferRows count] == 0) {
            if (gPuntaTransfersWin) {
                NSView *cv = [gPuntaTransfersWin contentView];
                NSArray *oldSubs = [[[cv subviews] copy] autorelease];
                NSUInteger k;
                for (k = 0; k < [oldSubs count]; k++) [[oldSubs objectAtIndex: k] removeFromSuperview];
                [gPuntaTransfersWin orderOut: nil];
            }
            return;
        }
        CGFloat w = 480.0;
        CGFloat rowH = 88.0;
        NSUInteger cnt = [gPuntaTransferRows count];
        NSUInteger visRows = cnt > 6 ? 6 : cnt;
        CGFloat winH = (CGFloat)visRows * rowH;

        if (!gPuntaTransfersWin) {
            NSRect sr = puntaLiveScreenFrame();
            gPuntaTransfersWin = [[NSWindow alloc]
                initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - winH / 2.0, w, winH)
                          styleMask: NSTitledWindowMask
                            backing: NSBackingStoreBuffered
                              defer: NO];
            [gPuntaTransfersWin setReleasedWhenClosed: NO];
        } else {
            [gPuntaTransfersWin setContentSize: NSMakeSize(w, winH)];
        }

        NSView *cv = [gPuntaTransfersWin contentView];
        NSArray *oldSubs = [[[cv subviews] copy] autorelease];
        NSUInteger i;
        for (i = 0; i < [oldSubs count]; i++) {
            [[oldSubs objectAtIndex: i] removeFromSuperview];
        }
        for (i = 0; i < visRows; i++) {
            PuntaCopyJob *j = [gPuntaTransferRows objectAtIndex: i];
            NSView *rv = [j rowView];
            CGFloat y = winH - ((CGFloat)(i + 1) * rowH);
            [rv setFrame: NSMakeRect(0, y, w, rowH)];
            [cv addSubview: rv];
        }
        [gPuntaTransfersWin setTitle: (cnt == 1 ? PUNTAL(@"Transfers", @"Transfers") : [NSString stringWithFormat: PUNTAL(@"Transfers (%lu)", @"Transfers (%lu)"), (unsigned long)cnt])];
        [gPuntaTransfersWin makeKeyAndOrderFront: nil];
    } @catch (NSException *ex) {
        puntaLog(@"PuntaFinder", @"TransfersLayout EX: %@ — %@", [ex name], [ex reason]);
    }
}

@implementation PuntaCopyJob

+ (void) measurePath: (NSString *)path bytes: (unsigned long long *)outBytes items: (NSUInteger *)outItems
{
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath: path isDirectory: &isDir]) return;
    if (!isDir) {
        struct stat st;
        if (lstat([path UTF8String], &st) == 0 && S_ISREG(st.st_mode)) {
            *outBytes += (unsigned long long)st.st_size;
        }
        *outItems += 1;
        return;
    }
    *outItems += 1;
    NSDirectoryEnumerator *en = [fm enumeratorAtPath: path];
    NSString *rel;
    while ((rel = [en nextObject]) != nil) {
        NSString *full = [path stringByAppendingPathComponent: rel];
        if ([full isEqualToString: @"/proc"] || [full hasPrefix: @"/proc/"] ||
            [full isEqualToString: @"/sys"]  || [full hasPrefix: @"/sys/"] ||
            [full isEqualToString: @"/dev"]  || [full hasPrefix: @"/dev/"]) {
            [en skipDescendents];
            continue;
        }
        struct stat st;
        *outItems += 1;
        if (lstat([full UTF8String], &st) == 0 && S_ISREG(st.st_mode)) {
            *outBytes += (unsigned long long)st.st_size;
        }
    }
}

- (void) setError: (NSString *)msg
{
    if (!errorMessage && msg) {
        errorMessage = [msg copy];
    }
}

- (BOOL) copySingleFile: (NSString *)s to: (NSString *)d updateUI: (BOOL)ui
{
    const char *srcC = [s UTF8String];
    const char *dstC = [d UTF8String];
    struct stat st;
    if (lstat(srcC, &st) != 0) {
        [self setError: [NSString stringWithFormat: @"Cannot read \"%@\": %s", [s lastPathComponent], strerror(errno)]];
        return NO;
    }

    if (S_ISLNK(st.st_mode)) {
        char linkBuf[4096];
        ssize_t len = readlink(srcC, linkBuf, sizeof(linkBuf) - 1);
        if (len >= 0) {
            linkBuf[len] = '\0';
            unlink(dstC);
            if (symlink(linkBuf, dstC) == 0) {
                copiedItems += 1;
                return YES;
            }
        }
        [self setError: [NSString stringWithFormat: @"Cannot create symlink \"%@\": %s", [d lastPathComponent], strerror(errno)]];
        return NO;
    }

    if (S_ISFIFO(st.st_mode)) {
        unlink(dstC);
        mkfifo(dstC, st.st_mode & 07777);
        copiedItems += 1;
        return YES;
    }

    if (S_ISSOCK(st.st_mode) || S_ISCHR(st.st_mode) || S_ISBLK(st.st_mode)) {
        copiedItems += 1;
        return YES;
    }

    int inFd = open(srcC, O_RDONLY);
    if (inFd < 0) {
        [self setError: [NSString stringWithFormat: @"Cannot open \"%@\": %s", [s lastPathComponent], strerror(errno)]];
        return NO;
    }

    NSString *partPath = [d stringByAppendingString: @".puntapart"];
    const char *partC = [partPath UTF8String];
    int outFd = open(partC, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (outFd < 0) {
        int e = errno;
        close(inFd);
        [self setError: [NSString stringWithFormat: @"Cannot write \"%@\": %s", [d lastPathComponent], strerror(e)]];
        return NO;
    }

    BOOL ok = YES;
    if (ioctl(outFd, FICLONE, inFd) == 0) {
        copiedBytes += (unsigned long long)st.st_size;
    } else {
        BOOL useCFR = NO;
#ifdef SYS_copy_file_range
        useCFR = YES;
#endif
        char buf[65536];
        ssize_t n = 0;
        while (!cancelled) {
            while (paused && !cancelled) usleep(50000);
            if (cancelled) break;

#ifdef SYS_copy_file_range
            if (useCFR) {
                ssize_t cn = (ssize_t)syscall(SYS_copy_file_range, inFd, NULL, outFd, NULL, (size_t)(1024 * 1024), 0U);
                if (cn > 0) {
                    copiedBytes += (unsigned long long)cn;
                    if (ui) {
                        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
                        if (now - lastUiTick >= 0.05) {
                            lastUiTick = now;
                            [self performSelectorOnMainThread: @selector(updateProgressUI:)
                                                   withObject: nil
                                                waitUntilDone: NO];
                        }
                    }
                    continue;
                } else if (cn == 0) {
                    n = 0;
                    break;
                } else {
                    int ce = errno;
                    if (ce == EXDEV || ce == ENOSYS || ce == EOPNOTSUPP || ce == EINVAL) {
                        useCFR = NO;
                    } else {
                        if (ce == ENOSPC) {
                            [self setError: @"Destination disk is full (ENOSPC). Partial file removed."];
                        } else if (ce == EACCES || ce == EPERM) {
                            [self setError: [NSString stringWithFormat: @"Permission denied writing \"%@\".", [d lastPathComponent]]];
                        } else {
                            [self setError: [NSString stringWithFormat: @"Write error on \"%@\": %s", [d lastPathComponent], strerror(ce)]];
                        }
                        ok = NO;
                        break;
                    }
                }
            }
#endif

            n = read(inFd, buf, sizeof(buf));
            if (n <= 0) break;
            ssize_t off = 0;
            while (off < n) {
                ssize_t w = write(outFd, buf + off, (size_t)(n - off));
                if (w <= 0) {
                    int e = errno;
                    if (e == ENOSPC) {
                        [self setError: @"Destination disk is full (ENOSPC). Partial file removed."];
                    } else if (e == EACCES || e == EPERM) {
                        [self setError: [NSString stringWithFormat: @"Permission denied writing \"%@\".", [d lastPathComponent]]];
                    } else {
                        [self setError: [NSString stringWithFormat: @"Write error on \"%@\": %s", [d lastPathComponent], strerror(e)]];
                    }
                    ok = NO;
                    break;
                }
                off += w;
            }
            if (!ok) break;
            copiedBytes += (unsigned long long)n;
            if (ui) {
                NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
                if (now - lastUiTick >= 0.05) {
                    lastUiTick = now;
                    [self performSelectorOnMainThread: @selector(updateProgressUI:)
                                           withObject: nil
                                        waitUntilDone: NO];
                }
            }
        }
        if (n < 0 && ok && !cancelled) {
            [self setError: [NSString stringWithFormat: @"Read error on \"%@\": %s", [s lastPathComponent], strerror(errno)]];
            ok = NO;
        }
    }

    if (ok && !cancelled) {
        fsync(outFd);
        fchmod(outFd, st.st_mode & 07777);
        struct timespec ts[2];
        ts[0] = st.st_atim;
        ts[1] = st.st_mtim;
        futimens(outFd, ts);
    }
    close(inFd);
    close(outFd);

    if (!ok || cancelled) {
        unlink(partC);
        return NO;
    }

    if (rename(partC, dstC) != 0) {
        int e = errno;
        unlink(partC);
        [self setError: [NSString stringWithFormat: @"Cannot finalize \"%@\": %s", [d lastPathComponent], strerror(e)]];
        return NO;
    }

    puntaCopyXattrs(srcC, dstC);
    copiedItems += 1;
    return YES;
}

- (BOOL) copyTreeFrom: (NSString *)s to: (NSString *)d updateUI: (BOOL)ui
{
    NSFileManager *fm = [NSFileManager defaultManager];
    struct stat rootSt;
    if (lstat([s UTF8String], &rootSt) != 0) return NO;

    if (!S_ISDIR(rootSt.st_mode)) {
        return [self copySingleFile: s to: d updateUI: ui];
    }

    NSString *parentDir = [d stringByDeletingLastPathComponent];
    NSString *stageDir = [parentDir stringByAppendingPathComponent:
        [NSString stringWithFormat: @".%@.puntastaging_%d", [d lastPathComponent], (int)getpid()]];
    [fm removeFileAtPath: stageDir handler: nil];
    if (![fm createDirectoryAtPath: stageDir attributes: nil]) {
        [self setError: [NSString stringWithFormat: @"Cannot create folder \"%@\".", [d lastPathComponent]]];
        return NO;
    }
    copiedItems += 1;

    BOOL ok = YES;
    NSDirectoryEnumerator *en = [fm enumeratorAtPath: s];
    NSString *rel;
    NSMutableArray *dirTimes = [NSMutableArray array];
    while (ok && !cancelled && (rel = [en nextObject]) != nil) {
        NSString *subSrc = [s stringByAppendingPathComponent: rel];
        NSString *subDst = [stageDir stringByAppendingPathComponent: rel];
        struct stat st;
        if (lstat([subSrc UTF8String], &st) != 0) { ok = NO; break; }
        if (S_ISDIR(st.st_mode)) {
            ok = [fm createDirectoryAtPath: subDst attributes: nil];
            if (ok) {
                chmod([subDst UTF8String], st.st_mode & 07777);
                [dirTimes addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                    subDst, @"dst", subSrc, @"src", nil]];
            }
            copiedItems += 1;
        } else {
            ok = [self copySingleFile: subSrc to: subDst updateUI: ui];
        }
    }

    if (ok && !cancelled) {
        NSUInteger i;
        for (i = [dirTimes count]; i > 0; i--) {
            NSDictionary *dt = [dirTimes objectAtIndex: i - 1];
            struct stat st;
            if (lstat([[dt objectForKey: @"src"] UTF8String], &st) == 0) {
                struct timespec ts[2] = { st.st_atim, st.st_mtim };
                utimensat(AT_FDCWD, [[dt objectForKey: @"dst"] UTF8String], ts, 0);
            }
        }
        chmod([stageDir UTF8String], rootSt.st_mode & 07777);
        struct timespec rts[2] = { rootSt.st_atim, rootSt.st_mtim };
        utimensat(AT_FDCWD, [stageDir UTF8String], rts, 0);

        if (rename([stageDir UTF8String], [d UTF8String]) != 0) {
            [self setError: [NSString stringWithFormat: @"Cannot finalize folder \"%@\": %s", [d lastPathComponent], strerror(errno)]];
            ok = NO;
        }
    }

    if (!ok || cancelled) {
        [fm removeFileAtPath: stageDir handler: nil];
    }
    return ok && !cancelled;
}

static inline BOOL puntaFileFNV64(const char *path, unsigned long long *hashOut)
{
    int fd = open(path, O_RDONLY);
    if (fd < 0) return NO;
    unsigned long long h = 14695981039346656037ULL;
    unsigned char buf[65536];
    ssize_t n, i;
    while ((n = read(fd, buf, sizeof(buf))) > 0) {
        for (i = 0; i < n; i++) {
            h ^= (unsigned long long)buf[i];
            h *= 1099511628211ULL;
        }
    }
    close(fd);
    if (n < 0) return NO;
    if (hashOut) *hashOut = h;
    return YES;
}

- (BOOL) verifyCopyFrom: (NSString *)s to: (NSString *)d
{
    struct stat s1, s2;
    if (lstat([s UTF8String], &s1) != 0) return NO;
    if (lstat([d UTF8String], &s2) != 0) return NO;
    if (S_ISREG(s1.st_mode)) {
        if (!S_ISREG(s2.st_mode) || s1.st_size != s2.st_size) return NO;
        unsigned long long h1 = 0, h2 = 0;
        if (!puntaFileFNV64([s UTF8String], &h1) || !puntaFileFNV64([d UTF8String], &h2)) return NO;
        return (h1 == h2);
    }
    if (S_ISDIR(s1.st_mode)) {
        if (!S_ISDIR(s2.st_mode)) return NO;
        NSArray *entries = [[NSFileManager defaultManager] directoryContentsAtPath: s];
        NSUInteger i;
        for (i = 0; i < [entries count]; i++) {
            NSString *en = [entries objectAtIndex: i];
            if ([en isEqualToString: @"."] || [en isEqualToString: @".."]) continue;
            if (![self verifyCopyFrom: [s stringByAppendingPathComponent: en]
                                   to: [d stringByAppendingPathComponent: en]]) {
                return NO;
            }
        }
        return YES;
    }
    return YES;
}

- (BOOL) executeTask: (NSDictionary *)tk updateUI: (BOOL)ui
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *s = [tk objectForKey: @"src"];
    NSString *d = [tk objectForKey: @"dst"];
    BOOL mv = [[tk objectForKey: @"move"] boolValue];
    BOOL rep = [[tk objectForKey: @"replace"] boolValue];

    NSString *backupPath = nil;
    struct stat dstSt;
    if (rep && lstat([d UTF8String], &dstSt) == 0) {
        NSString *parentDir = [d stringByDeletingLastPathComponent];
        NSString *bName = [NSString stringWithFormat: @".%@.puntabackup_%d", [d lastPathComponent], (int)getpid()];
        backupPath = [parentDir stringByAppendingPathComponent: bName];
        int n = 2;
        struct stat bst;
        while (lstat([backupPath UTF8String], &bst) == 0) {
            backupPath = [parentDir stringByAppendingPathComponent:
                [NSString stringWithFormat: @".%@.puntabackup_%d_%d", [d lastPathComponent], (int)getpid(), n++]];
        }
        if (rename([d UTF8String], [backupPath UTF8String]) != 0) {
            [self setError: [NSString stringWithFormat: @"Cannot prepare replacement for \"%@\": %s",
                [d lastPathComponent], strerror(errno)]];
            return NO;
        }
    }

    BOOL ok = [self copyTreeFrom: s to: d updateUI: ui];
    if (ok && mv) {
        if (![self verifyCopyFrom: s to: d]) {
            [self setError: @"Verification failed after cross-device copy. Original file was preserved."];
            [fm removeFileAtPath: d handler: nil];
            ok = NO;
        }
    }

    if (ok && !cancelled) {
        if (backupPath) [fm removeFileAtPath: backupPath handler: nil];
        if (mv) [fm removeFileAtPath: s handler: nil];
        return YES;
    }

    if (backupPath) {
        [fm removeFileAtPath: d handler: nil];
        rename([backupPath UTF8String], [d UTF8String]);
    }
    return NO;
}

- (BOOL) verifyCopyMatchesSource
{
    return [self verifyCopyFrom: srcPath to: dstPath];
}

+ (BOOL) copyBatch: (NSArray *)taskList
        dstDirName: (NSString *)dstName
            target: (id)tgt
            action: (SEL)sel
{
    if (!taskList || [taskList count] == 0) return NO;
    unsigned long long bytes = 0;
    NSUInteger items = 0;
    NSUInteger i;
    for (i = 0; i < [taskList count]; i++) {
        NSDictionary *tk = [taskList objectAtIndex: i];
        [self measurePath: [tk objectForKey: @"src"] bytes: &bytes items: &items];
    }

    if (bytes < 512ULL * 1024ULL && items <= 4 && [taskList count] <= 2) {
        PuntaCopyJob *syncJob = [[[PuntaCopyJob alloc] init] autorelease];
        syncJob->totalBytes = bytes > 0 ? bytes : 1;
        syncJob->totalItems = items > 0 ? items : 1;
        BOOL allOk = YES;
        for (i = 0; i < [taskList count]; i++) {
            if (![syncJob executeTask: [taskList objectAtIndex: i] updateUI: NO]) {
                allOk = NO;
            }
        }
        if (!allOk && syncJob->errorMessage) {
            NSRunAlertPanel(PUNTAL(@"File Operation Error", @"File Operation Error"), @"%@", PUNTAL(@"OK", @"OK"), nil, nil, syncJob->errorMessage);
        }
        if (allOk && tgt && sel && [tgt respondsToSelector: sel]) {
            [tgt performSelector: sel withObject: nil];
        }
        return allOk;
    }

    NSDictionary *first = [taskList objectAtIndex: 0];
    PuntaCopyJob *job = [[PuntaCopyJob alloc] init];
    job->batchTasks = [taskList copy];
    job->srcPath = [[first objectForKey: @"src"] copy];
    job->dstPath = [[first objectForKey: @"dst"] copy];
    job->moveAfter = [[first objectForKey: @"move"] boolValue];
    job->dstDirLabel = [dstName copy];
    job->notifyTarget = [tgt retain];
    job->notifySel = sel;
    job->totalBytes = bytes > 0 ? bytes : 1;
    job->totalItems = items > 0 ? items : 1;
    if (!gPuntaActiveCopyJobs) gPuntaActiveCopyJobs = [[NSMutableArray alloc] init];
    if (!gPuntaPendingCopyJobs) gPuntaPendingCopyJobs = [[NSMutableArray alloc] init];
    if (!gPuntaTransferRows) gPuntaTransferRows = [[NSMutableArray alloc] init];
    [job buildRowView];
    [gPuntaTransferRows addObject: job];
    if ([gPuntaActiveCopyJobs count] >= 2) {
        [gPuntaPendingCopyJobs addObject: job];
        [job release];
    } else {
        [gPuntaActiveCopyJobs addObject: job];
        [job startWorker];
    }
    puntaRebuildTransfersLayout();
    return YES;
}

+ (BOOL) copyFrom: (NSString *)src
               to: (NSString *)dst
        moveAfter: (BOOL)mv
           target: (id)tgt
           action: (SEL)sel
{
    NSDictionary *tk = [NSDictionary dictionaryWithObjectsAndKeys:
        src, @"src", dst, @"dst", [NSNumber numberWithBool: mv], @"move", nil];
    return [self copyBatch: [NSArray arrayWithObject: tk]
                dstDirName: [[dst stringByDeletingLastPathComponent] lastPathComponent]
                    target: tgt
                    action: sel];
}

- (void) dealloc
{
    RELEASE(batchTasks);
    RELEASE(dstDirLabel);
    RELEASE(srcPath);
    RELEASE(dstPath);
    RELEASE(notifyTarget);
    RELEASE(rowView);
    RELEASE(errorMessage);
    [super dealloc];
}

- (NSView *) rowView { return rowView; }

- (void) buildRowView
{
    if (rowView) return;
    CGFloat w = 480.0, h = 88.0;
    rowView = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, w, h)];

    NSString *op = moveAfter ? PUNTAL(@"Moving", @"Moving") : PUNTAL(@"Copying", @"Copying");
    NSString *dstFolder = dstDirLabel ? dstDirLabel : [[dstPath stringByDeletingLastPathComponent] lastPathComponent];

    titleLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, h - 26, w - 28, 18)] autorelease];
    [titleLabel setBezeled: NO]; [titleLabel setDrawsBackground: NO];
    [titleLabel setEditable: NO]; [titleLabel setSelectable: NO];
    [titleLabel setFont: [NSFont boldSystemFontOfSize: 11.5]];
    [titleLabel setTextColor: [NSColor colorWithCalibratedRed: 0.10 green: 0.10 blue: 0.14 alpha: 1.0]];
    if (batchTasks && [batchTasks count] > 1) {
        [titleLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"%@ %lu items to \"%@\"...", @"%@ %lu items to \"%@\"..."),
                                     op, (unsigned long)[batchTasks count], dstFolder]];
    } else {
        [titleLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"%@ \"%@\" to \"%@\"...", @"%@ \"%@\" to \"%@\"..."),
                                     op, [srcPath lastPathComponent], dstFolder]];
    }
    [rowView addSubview: titleLabel];

    detailLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, h - 46, w - 28, 16)] autorelease];
    [detailLabel setBezeled: NO]; [detailLabel setDrawsBackground: NO];
    [detailLabel setEditable: NO]; [detailLabel setSelectable: NO];
    [detailLabel setFont: [NSFont systemFontOfSize: 10.5]];
    [detailLabel setTextColor: [NSColor colorWithCalibratedRed: 0.30 green: 0.30 blue: 0.36 alpha: 1.0]];
    [detailLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Queued — 0 B / %@ (0 / %lu items)", @"Queued — 0 B / %@ (0 / %lu items)"),
                                  puntaFormatBytes(totalBytes), (unsigned long)totalItems]];
    [rowView addSubview: detailLabel];

    bar = [[[NSProgressIndicator alloc] initWithFrame: NSMakeRect(14, 14, w - 196, 16)] autorelease];
    [bar setIndeterminate: NO];
    [bar setMinValue: 0.0];
    [bar setMaxValue: 100.0];
    [bar setDoubleValue: 0.0];
    [rowView addSubview: bar];

    pauseBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 172, 10, 78, 24)] autorelease];
    [pauseBtn setTitle: PUNTAL(@"Pause", @"Pause")];
    [pauseBtn setTarget: self];
    [pauseBtn setAction: @selector(onTogglePause:)];
    [rowView addSubview: pauseBtn];

    cancelBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 88, 10, 74, 24)] autorelease];
    [cancelBtn setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [cancelBtn setTarget: self];
    [cancelBtn setAction: @selector(onCancel:)];
    [rowView addSubview: cancelBtn];
}

- (void) startWorker
{
    if (started) return;
    started = YES;
    [detailLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"0 B / %@ (0 / %lu items)", @"0 B / %@ (0 / %lu items)"),
                                  puntaFormatBytes(totalBytes), (unsigned long)totalItems]];
    [NSThread detachNewThreadSelector: @selector(workerMain:) toTarget: self withObject: nil];
}

- (void) updateProgressUI: (id)unused
{
    if (cancelled) return;
    double pct = (totalBytes > 0) ? ((double)copiedBytes * 100.0 / (double)totalBytes) : 100.0;
    if (pct > 100.0) pct = 100.0;
    [bar setDoubleValue: pct];
    NSString *pfx = paused ? PUNTAL(@"Paused — ", @"Paused — ") : @"";
    [detailLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"%@%@ / %@ (%lu / %lu items)", @"%@%@ / %@ (%lu / %lu items)"),
                                  pfx, puntaFormatBytes(copiedBytes), puntaFormatBytes(totalBytes),
                                  (unsigned long)copiedItems, (unsigned long)totalItems]];
}

- (void) onTogglePause: (id)sender
{
    paused = !paused;
    [pauseBtn setTitle: (paused ? PUNTAL(@"Resume", @"Resume") : PUNTAL(@"Pause", @"Pause"))];
    if (paused) {
        [detailLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Paused — %@ / %@ (%lu / %lu items)", @"Paused — %@ / %@ (%lu / %lu items)"),
                                      puntaFormatBytes(copiedBytes), puntaFormatBytes(totalBytes),
                                      (unsigned long)copiedItems, (unsigned long)totalItems]];
    } else {
        [self updateProgressUI: nil];
    }
}

- (void) onCancel: (id)sender
{
    cancelled = YES;
    paused = NO;
    [detailLabel setStringValue: PUNTAL(@"Cancelling...", @"Cancelling...")];
    if (!started) {
        [gPuntaPendingCopyJobs removeObjectIdenticalTo: self];
        [gPuntaTransferRows removeObjectIdenticalTo: self];
        puntaRebuildTransfersLayout();
    }
}

- (void) finishOnMain: (NSNumber *)okNum
{
    if (![okNum boolValue] && errorMessage) {
        NSRunAlertPanel(PUNTAL(@"File Operation Error", @"File Operation Error"), @"%@", PUNTAL(@"OK", @"OK"), nil, nil, errorMessage);
    }
    if ([okNum boolValue]) {
        [[NSNotificationCenter defaultCenter] postNotificationName: @"PuntaCopyJobFinished" object: dstPath];
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaDesktopReload" object: nil];
    }
    if (notifyTarget && notifySel && [notifyTarget respondsToSelector: notifySel]) {
        [notifyTarget performSelector: notifySel withObject: okNum];
    }
    [gPuntaActiveCopyJobs removeObjectIdenticalTo: self];
    [gPuntaTransferRows removeObjectIdenticalTo: self];
    while (gPuntaPendingCopyJobs && [gPuntaPendingCopyJobs count] > 0 && [gPuntaActiveCopyJobs count] < 2) {
        PuntaCopyJob *nextJob = [[gPuntaPendingCopyJobs objectAtIndex: 0] retain];
        [gPuntaPendingCopyJobs removeObjectAtIndex: 0];
        if (nextJob->cancelled) {
            [gPuntaTransferRows removeObjectIdenticalTo: nextJob];
            [nextJob release];
            continue;
        }
        [gPuntaActiveCopyJobs addObject: nextJob];
        [nextJob startWorker];
        [nextJob release];
    }
    puntaRebuildTransfersLayout();
    [self autorelease];
}

- (void) workerMain: (id)unused
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    BOOL ok = YES;
    NSArray *list = batchTasks ? batchTasks : [NSArray arrayWithObject:
        [NSDictionary dictionaryWithObjectsAndKeys: srcPath, @"src", dstPath, @"dst",
            [NSNumber numberWithBool: moveAfter], @"move", nil]];
    NSUInteger i;
    for (i = 0; i < [list count] && !cancelled; i++) {
        if (![self executeTask: [list objectAtIndex: i] updateUI: YES]) {
            ok = NO;
            break;
        }
    }

    [self performSelectorOnMainThread: @selector(updateProgressUI:) withObject: nil waitUntilDone: NO];
    [self performSelectorOnMainThread: @selector(finishOnMain:)
                           withObject: [NSNumber numberWithBool: ok]
                        waitUntilDone: NO];
    [pool release];
}

@end

static NSMutableArray *gPuntaUndoStack = nil;

static inline void puntaRecordUndoMove(NSString *fromPath, NSString *toPath)
{
    if (!fromPath || !toPath || [fromPath isEqualToString: toPath]) return;
    if (!gPuntaUndoStack) gPuntaUndoStack = [[NSMutableArray alloc] init];
    [gPuntaUndoStack addObject: [NSDictionary dictionaryWithObjectsAndKeys:
        fromPath, @"from", toPath, @"to", nil]];
    if ([gPuntaUndoStack count] > 30) [gPuntaUndoStack removeObjectAtIndex: 0];
}

static inline BOOL puntaPerformUndoLastAction(void)
{
    if (!gPuntaUndoStack || [gPuntaUndoStack count] == 0) return NO;
    NSDictionary *act = [[[gPuntaUndoStack lastObject] retain] autorelease];
    [gPuntaUndoStack removeLastObject];
    NSString *fromP = [act objectForKey: @"from"];
    NSString *toP   = [act objectForKey: @"to"];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (toP && fromP && [fm fileExistsAtPath: toP] && ![fm fileExistsAtPath: fromP]) {
        if ([fm movePath: toP toPath: fromP handler: nil]) {
            [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaDesktopReload" object: nil];
            [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaTrashChanged" object: nil];
            return YES;
        }
    }
    return NO;
}

static inline BOOL puntaPreflightCheck(NSArray *sources, NSString *dstDir, BOOL isCut)
{
    if (!sources || [sources count] == 0 || !dstDir) return NO;
    const char *dstC = [dstDir UTF8String];
    if (access(dstC, W_OK | X_OK) != 0) {
        NSRunAlertPanel(PUNTAL(@"Cannot Write to Destination", @"Cannot Write to Destination"),
                        PUNTAL(@"You do not have write permission for \"%@\".", @"You do not have write permission for \"%@\"."),
                        PUNTAL(@"OK", @"OK"), nil, nil,
                        [dstDir lastPathComponent]);
        return NO;
    }

    struct stat dstSt;
    if (stat(dstC, &dstSt) != 0) return NO;

    struct statfs fs;
    BOOL isFat = NO;
    BOOL isExFat = NO;
    if (statfs(dstC, &fs) == 0) {
        isFat = ((unsigned long)fs.f_type == (unsigned long)MSDOS_SUPER_MAGIC);
        isExFat = ((unsigned long)fs.f_type == (unsigned long)EXFAT_SUPER_MAGIC);
    }

    unsigned long long bytesNeeded = 0;
    NSCharacterSet *badFatChars = [NSCharacterSet characterSetWithCharactersInString: @":*?\"<>|"];
    NSUInteger i;
    for (i = 0; i < [sources count]; i++) {
        NSString *src = [sources objectAtIndex: i];
        const char *srcC = [src UTF8String];
        if (access(srcC, R_OK) != 0) {
            NSRunAlertPanel(PUNTAL(@"Cannot Read Source", @"Cannot Read Source"),
                            PUNTAL(@"\"%@\" does not exist or cannot be read.", @"\"%@\" does not exist or cannot be read."),
                            PUNTAL(@"OK", @"OK"), nil, nil,
                            [src lastPathComponent]);
            return NO;
        }
        if ([dstDir isEqualToString: src] ||
            [dstDir hasPrefix: [src stringByAppendingString: @"/"]]) {
            NSRunAlertPanel(PUNTAL(@"Invalid Destination", @"Invalid Destination"),
                            PUNTAL(@"Cannot copy or move \"%@\" into itself or one of its subfolders.", @"Cannot copy or move \"%@\" into itself or one of its subfolders."),
                            PUNTAL(@"OK", @"OK"), nil, nil, [src lastPathComponent]);
            return NO;
        }
        if (isFat || isExFat) {
            NSString *bn = [src lastPathComponent];
            if ([bn rangeOfCharacterFromSet: badFatChars].location != NSNotFound) {
                NSRunAlertPanel(PUNTAL(@"Unsupported Filename", @"Unsupported Filename"),
                                PUNTAL(@"\"%@\" contains characters not allowed on FAT32/exFAT (: * ? \" < > |).", @"\"%@\" contains characters not allowed on FAT32/exFAT (: * ? \" < > |)."),
                                PUNTAL(@"OK", @"OK"), nil, nil, bn);
                return NO;
            }
        }
        struct stat srcSt;
        BOOL sameDev = (stat(srcC, &srcSt) == 0 && srcSt.st_dev == dstSt.st_dev);
        if (!(isCut && sameDev)) {
            unsigned long long b = 0;
            NSUInteger items = 0;
            [PuntaCopyJob measurePath: src bytes: &b items: &items];
            if (isFat && b >= 4ULL * 1024ULL * 1024ULL * 1024ULL) {
                NSRunAlertPanel(PUNTAL(@"File Too Large for FAT32", @"File Too Large for FAT32"),
                                PUNTAL(@"\"%@\" exceeds the 4 GB FAT32 single-file limit.", @"\"%@\" exceeds the 4 GB FAT32 single-file limit."),
                                PUNTAL(@"OK", @"OK"), nil, nil, [src lastPathComponent]);
                return NO;
            }
            bytesNeeded += b;
        }
    }

    if (bytesNeeded > 0) {
        struct statvfs vfs;
        if (statvfs(dstC, &vfs) == 0) {
            unsigned long long avail = (unsigned long long)vfs.f_bavail * (unsigned long long)vfs.f_frsize;
            unsigned long long req = bytesNeeded + (bytesNeeded / 20ULL) + 65536ULL;
            if (avail < req) {
                NSRunAlertPanel(PUNTAL(@"Not Enough Disk Space", @"Not Enough Disk Space"),
                                PUNTAL(@"Need %@ (with 5%% margin), but only %@ is available on \"%@\".", @"Need %@ (with 5%% margin), but only %@ is available on \"%@\"."),
                                PUNTAL(@"OK", @"OK"), nil, nil,
                                puntaFormatBytes(req), puntaFormatBytes(avail), [dstDir lastPathComponent]);
                return NO;
            }
        }
    }
    return YES;
}

static inline BOOL puntaMoveOrCopyExact(NSString *src, NSString *dst, BOOL isCut, BOOL *didCopyOut)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    if (!isCut) {
        if (didCopyOut) *didCopyOut = NO;
        return [PuntaCopyJob copyFrom: src to: dst moveAfter: NO target: nil action: NULL];
    }
    struct stat s1, s2;
    BOOL diffDev = NO;
    NSString *dstDir = [dst stringByDeletingLastPathComponent];
    if (stat([src UTF8String], &s1) == 0 && stat([dstDir UTF8String], &s2) == 0) {
        diffDev = (s1.st_dev != s2.st_dev);
    }
    if (didCopyOut) *didCopyOut = diffDev;
    if (diffDev) {
        return [PuntaCopyJob copyFrom: src to: dst moveAfter: YES target: nil action: NULL];
    }
    BOOL ok = [fm movePath: src toPath: dst handler: nil];
    if (ok) puntaRecordUndoMove(src, dst);
    return ok;
}

static inline PuntaConflictChoice puntaResolveFileConflict(NSString *name, NSString *dstDir, PuntaConflictBatch *batch)
{
    if (batch && batch->hasFileChoice) return batch->fileChoice;
    BOOL applyAll = NO;
    PuntaConflictChoice ch = puntaPromptFileConflictEx(name, dstDir, batch ? &applyAll : NULL);
    if (batch && (applyAll || ch == PuntaConflictCancel)) {
        batch->hasFileChoice = YES;
        batch->fileChoice = ch;
        if (ch == PuntaConflictCancel) {
            batch->hasFolderChoice = YES;
            batch->folderChoice = PuntaConflictCancel;
        }
    }
    return ch;
}

static inline PuntaConflictChoice puntaResolveFolderConflict(NSString *name, NSString *dstDir, PuntaConflictBatch *batch)
{
    if (batch && batch->hasFolderChoice) return batch->folderChoice;
    BOOL applyAll = NO;
    PuntaConflictChoice ch = puntaPromptFolderConflictEx(name, dstDir, batch ? &applyAll : NULL);
    if (batch && (applyAll || ch == PuntaConflictCancel)) {
        batch->hasFolderChoice = YES;
        batch->folderChoice = ch;
        if (ch == PuntaConflictCancel) {
            batch->hasFileChoice = YES;
            batch->fileChoice = PuntaConflictCancel;
        }
    }
    return ch;
}

static inline BOOL puntaMoveOrCopyToQueueEx(NSString *src, NSString *dst, BOOL isCut, BOOL replaceDst, BOOL *didCopyOut, NSMutableArray *taskQueue)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    if (!isCut) {
        if (didCopyOut) *didCopyOut = NO;
        if (taskQueue) {
            [taskQueue addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                src, @"src", dst, @"dst",
                [NSNumber numberWithBool: NO], @"move",
                [NSNumber numberWithBool: replaceDst], @"replace", nil]];
            return YES;
        }
        if (replaceDst) [fm removeFileAtPath: dst handler: nil];
        return [PuntaCopyJob copyFrom: src to: dst moveAfter: NO target: nil action: NULL];
    }
    struct stat s1, s2;
    BOOL diffDev = NO;
    NSString *dstDir = [dst stringByDeletingLastPathComponent];
    if (stat([src UTF8String], &s1) == 0 && stat([dstDir UTF8String], &s2) == 0) {
        diffDev = (s1.st_dev != s2.st_dev);
    }
    if (didCopyOut) *didCopyOut = diffDev;
    if (diffDev) {
        if (taskQueue) {
            [taskQueue addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                src, @"src", dst, @"dst",
                [NSNumber numberWithBool: YES], @"move",
                [NSNumber numberWithBool: replaceDst], @"replace", nil]];
            return YES;
        }
        if (replaceDst) [fm removeFileAtPath: dst handler: nil];
        return [PuntaCopyJob copyFrom: src to: dst moveAfter: YES target: nil action: NULL];
    }
    NSString *backupPath = nil;
    struct stat dstSt;
    if (replaceDst && lstat([dst UTF8String], &dstSt) == 0) {
        NSString *bName = [NSString stringWithFormat: @".%@.puntabackup_%d", [dst lastPathComponent], (int)getpid()];
        backupPath = [dstDir stringByAppendingPathComponent: bName];
        if (rename([dst UTF8String], [backupPath UTF8String]) != 0) return NO;
    }
    BOOL ok = [fm movePath: src toPath: dst handler: nil];
    if (ok) {
        if (backupPath) [fm removeFileAtPath: backupPath handler: nil];
        puntaRecordUndoMove(src, dst);
    } else if (backupPath) {
        rename([backupPath UTF8String], [dst UTF8String]);
    }
    return ok;
}

static inline BOOL puntaMoveOrCopyToQueue(NSString *src, NSString *dst, BOOL isCut, BOOL *didCopyOut, NSMutableArray *taskQueue)
{
    return puntaMoveOrCopyToQueueEx(src, dst, isCut, NO, didCopyOut, taskQueue);
}

static inline BOOL puntaMergeFolderContentsToQueue(NSString *srcDir, NSString *dstDir, BOOL isCut, PuntaConflictBatch *batch, NSMutableArray *taskQueue)
{
    if (!srcDir || !dstDir) return NO;
    if ([dstDir isEqualToString: srcDir] ||
        [dstDir hasPrefix: [srcDir stringByAppendingString: @"/"]]) {
        return NO;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *items = [fm directoryContentsAtPath: srcDir];
    if (!items) return NO;
    BOOL anyOk = YES;
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        NSString *child = [items objectAtIndex: i];
        NSString *srcChild = [srcDir stringByAppendingPathComponent: child];
        NSString *dstChild = [dstDir stringByAppendingPathComponent: child];
        BOOL isSrcDir = NO;
        BOOL isDstDir = NO;
        [fm fileExistsAtPath: srcChild isDirectory: &isSrcDir];
        if ([fm fileExistsAtPath: dstChild isDirectory: &isDstDir]) {
            if (isSrcDir && isDstDir) {
                PuntaConflictChoice fch = puntaResolveFolderConflict(child, dstDir, batch);
                if (fch == PuntaConflictCancel) return NO;
                if (fch == PuntaConflictSkip) continue;
                if (fch == PuntaConflictMerge) {
                    if (!puntaMergeFolderContentsToQueue(srcChild, dstChild, isCut, batch, taskQueue)) {
                        if (batch && batch->hasFolderChoice && batch->folderChoice == PuntaConflictCancel) return NO;
                        anyOk = NO;
                    }
                } else if (fch == PuntaConflictReplace) {
                    if (!puntaMoveOrCopyToQueueEx(srcChild, dstChild, isCut, YES, NULL, taskQueue)) anyOk = NO;
                } else {
                    dstChild = puntaUniquePathInDir(dstDir, child);
                    if (!puntaMoveOrCopyToQueueEx(srcChild, dstChild, isCut, NO, NULL, taskQueue)) anyOk = NO;
                }
            } else {
                PuntaConflictChoice ch = isSrcDir
                    ? puntaResolveFolderConflict(child, dstDir, batch)
                    : puntaResolveFileConflict(child, dstDir, batch);
                if (ch == PuntaConflictCancel) return NO;
                if (ch == PuntaConflictSkip) continue;
                BOOL rep = (ch == PuntaConflictReplace);
                if (!rep) dstChild = puntaUniquePathInDir(dstDir, child);
                if (!puntaMoveOrCopyToQueueEx(srcChild, dstChild, isCut, rep, NULL, taskQueue)) anyOk = NO;
            }
        } else {
            if (!puntaMoveOrCopyToQueueEx(srcChild, dstChild, isCut, NO, NULL, taskQueue)) anyOk = NO;
        }
    }
    if (isCut) {
        NSArray *rem = [fm directoryContentsAtPath: srcDir];
        if (!rem || [rem count] == 0) {
            [fm removeFileAtPath: srcDir handler: nil];
        }
    }
    return anyOk;
}

static inline BOOL puntaMergeFolderContentsEx(NSString *srcDir, NSString *dstDir, BOOL isCut, PuntaConflictBatch *batch)
{
    NSMutableArray *q = [NSMutableArray array];
    BOOL ok = puntaMergeFolderContentsToQueue(srcDir, dstDir, isCut, batch, q);
    if (!ok && batch && batch->hasFolderChoice && batch->folderChoice == PuntaConflictCancel) return NO;
    if ([q count] > 0) {
        if (![PuntaCopyJob copyBatch: q dstDirName: [dstDir lastPathComponent] target: nil action: NULL]) return NO;
    }
    return ok;
}

static inline BOOL puntaMergeFolderContents(NSString *srcDir, NSString *dstDir, BOOL isCut)
{
    PuntaConflictBatch batch = { NO, PuntaConflictKeepBoth, NO, PuntaConflictMerge };
    return puntaMergeFolderContentsEx(srcDir, dstDir, isCut, &batch);
}

static inline BOOL puntaPasteSinglePathEx(NSString *src, NSString *dstDir, BOOL isCut, PuntaConflictBatch *batch)
{
    if (!src || !dstDir) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isSrcDir = NO;
    if (![fm fileExistsAtPath: src isDirectory: &isSrcDir]) return NO;

    NSString *name = [src lastPathComponent];
    NSString *dst = [dstDir stringByAppendingPathComponent: name];

    if ([dst isEqualToString: src]) {
        if (isCut) return NO;
        dst = puntaUniquePathInDir(dstDir, name);
    } else {
        BOOL isDstDir = NO;
        if ([fm fileExistsAtPath: dst isDirectory: &isDstDir]) {
            if (isSrcDir && isDstDir) {
                PuntaConflictChoice ch = puntaResolveFolderConflict(name, dstDir, batch);
                if (ch == PuntaConflictSkip || ch == PuntaConflictCancel) return NO;
                if (ch == PuntaConflictMerge) {
                    return puntaMergeFolderContentsEx(src, dst, isCut, batch);
                } else if (ch == PuntaConflictReplace) {
                    [fm removeFileAtPath: dst handler: nil];
                } else {
                    dst = puntaUniquePathInDir(dstDir, name);
                }
            } else {
                PuntaConflictChoice ch = puntaResolveFileConflict(name, dstDir, batch);
                if (ch == PuntaConflictSkip || ch == PuntaConflictCancel) return NO;
                if (ch == PuntaConflictReplace) {
                    [fm removeFileAtPath: dst handler: nil];
                } else {
                    dst = puntaUniquePathInDir(dstDir, name);
                }
            }
        }
    }
    return puntaMoveOrCopyExact(src, dst, isCut, NULL);
}

static inline BOOL puntaPasteSinglePath(NSString *src, NSString *dstDir, BOOL isCut)
{
    PuntaConflictBatch batch = { NO, PuntaConflictKeepBoth, NO, PuntaConflictMerge };
    return puntaPasteSinglePathEx(src, dstDir, isCut, &batch);
}

static inline BOOL puntaPastePaths(NSArray *sources, NSString *dstDir, BOOL isCut)
{
    if (!puntaPreflightCheck(sources, dstDir, isCut)) return NO;
    PuntaConflictBatch batch = { NO, PuntaConflictKeepBoth, NO, PuntaConflictMerge };
    NSMutableArray *taskQueue = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL anyOk = NO;
    NSUInteger i;
    for (i = 0; i < [sources count]; i++) {
        NSString *src = [sources objectAtIndex: i];
        BOOL isSrcDir = NO;
        if (![fm fileExistsAtPath: src isDirectory: &isSrcDir]) continue;
        NSString *name = [src lastPathComponent];
        NSString *dst = [dstDir stringByAppendingPathComponent: name];
        if ([dst isEqualToString: src]) {
            if (isCut) continue;
            dst = puntaUniquePathInDir(dstDir, name);
        } else {
            BOOL isDstDir = NO;
            if ([fm fileExistsAtPath: dst isDirectory: &isDstDir]) {
                if (isSrcDir && isDstDir) {
                    PuntaConflictChoice ch = puntaResolveFolderConflict(name, dstDir, &batch);
                    if (ch == PuntaConflictCancel) return NO;
                    if (ch == PuntaConflictSkip) continue;
                    if (ch == PuntaConflictMerge) {
                        if (puntaMergeFolderContentsToQueue(src, dst, isCut, &batch, taskQueue)) anyOk = YES;
                        else if (batch.hasFolderChoice && batch.folderChoice == PuntaConflictCancel) return NO;
                        continue;
                    } else if (ch == PuntaConflictReplace) {
                        if (puntaMoveOrCopyToQueueEx(src, dst, isCut, YES, NULL, taskQueue)) anyOk = YES;
                        continue;
                    } else {
                        dst = puntaUniquePathInDir(dstDir, name);
                    }
                } else {
                    PuntaConflictChoice ch = puntaResolveFileConflict(name, dstDir, &batch);
                    if (ch == PuntaConflictCancel) return NO;
                    if (ch == PuntaConflictSkip) continue;
                    if (ch == PuntaConflictReplace) {
                        if (puntaMoveOrCopyToQueueEx(src, dst, isCut, YES, NULL, taskQueue)) anyOk = YES;
                        continue;
                    } else {
                        dst = puntaUniquePathInDir(dstDir, name);
                    }
                }
            }
        }
        if (puntaMoveOrCopyToQueue(src, dst, isCut, NULL, taskQueue)) anyOk = YES;
    }
    if ([taskQueue count] > 0) {
        if ([PuntaCopyJob copyBatch: taskQueue dstDirName: [dstDir lastPathComponent] target: nil action: NULL]) {
            anyOk = YES;
        }
    }
    return anyOk;
}

static inline BOOL puntaTransferToDirEx(NSString *src, NSString *dstDir, BOOL *didCopyOut, PuntaConflictBatch *batch)
{
    if (!src || !dstDir) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *name = [src lastPathComponent];
    NSString *dst = [dstDir stringByAppendingPathComponent: name];
    if ([dst isEqualToString: src]) return NO;

    struct stat s1, s2;
    BOOL diffDev = NO;
    if (lstat([src UTF8String], &s1) == 0 && stat([dstDir UTF8String], &s2) == 0) {
        diffDev = (s1.st_dev != s2.st_dev);
    }
    BOOL isMove = !diffDev;

    BOOL isSrcDir = NO;
    BOOL isDstDir = NO;
    [fm fileExistsAtPath: src isDirectory: &isSrcDir];
    if ([fm fileExistsAtPath: dst isDirectory: &isDstDir]) {
        BOOL isTrash = [dstDir hasSuffix: @"Trash/files"];
        if (isTrash) {
            dst = puntaUniquePathInDir(dstDir, name);
        } else if (isSrcDir && isDstDir) {
            PuntaConflictChoice ch = puntaResolveFolderConflict(name, dstDir, batch);
            if (ch == PuntaConflictSkip) return NO;
            if (ch == PuntaConflictMerge) {
                if (didCopyOut) *didCopyOut = diffDev;
                return puntaMergeFolderContentsEx(src, dst, isMove, batch);
            } else if (ch == PuntaConflictReplace) {
                [fm removeFileAtPath: dst handler: nil];
            } else {
                dst = puntaUniquePathInDir(dstDir, name);
            }
        } else {
            PuntaConflictChoice ch = puntaResolveFileConflict(name, dstDir, batch);
            if (ch == PuntaConflictSkip) return NO;
            if (ch == PuntaConflictReplace) {
                [fm removeFileAtPath: dst handler: nil];
            } else {
                dst = puntaUniquePathInDir(dstDir, name);
            }
        }
    }

    if (didCopyOut) *didCopyOut = diffDev;
    return puntaMoveOrCopyExact(src, dst, isMove, NULL);
}

static inline BOOL puntaTransferToDir(NSString *src, NSString *dstDir, BOOL *didCopyOut)
{
    PuntaConflictBatch batch = { NO, PuntaConflictKeepBoth, NO, PuntaConflictMerge };
    return puntaTransferToDirEx(src, dstDir, didCopyOut, &batch);
}

static inline BOOL puntaTransferPathsToDirWithMode(NSArray *sources, NSString *dstDir, PuntaTransferMode mode, BOOL *didCopyOut)
{
    if (!sources || [sources count] == 0 || !dstDir) return NO;
    if (mode == PuntaTransferSymlink) {
        BOOL anyOk = NO;
        NSUInteger i;
        for (i = 0; i < [sources count]; i++) {
            NSString *src = [sources objectAtIndex: i];
            NSString *dst = [dstDir stringByAppendingPathComponent: [src lastPathComponent]];
            if ([dst isEqualToString: src]) continue;
            if ([[NSFileManager defaultManager] fileExistsAtPath: dst]) dst = puntaUniquePathInDir(dstDir, [src lastPathComponent]);
            if (symlink([src UTF8String], [dst UTF8String]) == 0) anyOk = YES;
        }
        if (didCopyOut) *didCopyOut = NO;
        return anyOk;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    PuntaConflictBatch batch = { NO, PuntaConflictKeepBoth, NO, PuntaConflictMerge };
    NSMutableArray *taskQueue = [NSMutableArray array];
    BOOL anyOk = NO;
    BOOL anyCopyOut = (mode == PuntaTransferForceCopy);
    NSUInteger i;
    for (i = 0; i < [sources count]; i++) {
        NSString *src = [sources objectAtIndex: i];
        NSString *name = [src lastPathComponent];
        NSString *dst = [dstDir stringByAppendingPathComponent: name];
        if ([dst isEqualToString: src]) {
            if (mode == PuntaTransferForceCopy) dst = puntaUniquePathInDir(dstDir, name);
            else continue;
        }

        struct stat s1, s2;
        BOOL diffDev = NO;
        if (lstat([src UTF8String], &s1) == 0 && stat([dstDir UTF8String], &s2) == 0) {
            diffDev = (s1.st_dev != s2.st_dev);
        }
        BOOL isMove = (mode == PuntaTransferForceCopy) ? NO : !diffDev;
        if (diffDev) anyCopyOut = YES;

        BOOL isSrcDir = NO;
        BOOL isDstDir = NO;
        [fm fileExistsAtPath: src isDirectory: &isSrcDir];
        if ([fm fileExistsAtPath: dst isDirectory: &isDstDir]) {
            BOOL isTrash = [dstDir hasSuffix: @"Trash/files"];
            if (isTrash) {
                dst = puntaUniquePathInDir(dstDir, name);
            } else if (isSrcDir && isDstDir) {
                PuntaConflictChoice ch = puntaResolveFolderConflict(name, dstDir, &batch);
                if (ch == PuntaConflictCancel) return NO;
                if (ch == PuntaConflictSkip) continue;
                if (ch == PuntaConflictMerge) {
                    if (puntaMergeFolderContentsToQueue(src, dst, isMove, &batch, taskQueue)) anyOk = YES;
                    else if (batch.hasFolderChoice && batch.folderChoice == PuntaConflictCancel) return NO;
                    continue;
                } else if (ch == PuntaConflictReplace) {
                    if (puntaMoveOrCopyToQueueEx(src, dst, isMove, YES, NULL, taskQueue)) anyOk = YES;
                    continue;
                } else {
                    dst = puntaUniquePathInDir(dstDir, name);
                }
            } else {
                PuntaConflictChoice ch = puntaResolveFileConflict(name, dstDir, &batch);
                if (ch == PuntaConflictCancel) return NO;
                if (ch == PuntaConflictSkip) continue;
                if (ch == PuntaConflictReplace) {
                    if (puntaMoveOrCopyToQueueEx(src, dst, isMove, YES, NULL, taskQueue)) anyOk = YES;
                    continue;
                } else {
                    dst = puntaUniquePathInDir(dstDir, name);
                }
            }
        }
        if (puntaMoveOrCopyToQueue(src, dst, isMove, NULL, taskQueue)) anyOk = YES;
    }
    if ([taskQueue count] > 0) {
        if ([PuntaCopyJob copyBatch: taskQueue dstDirName: [dstDir lastPathComponent] target: nil action: NULL]) {
            anyOk = YES;
        }
    }
    if (didCopyOut) *didCopyOut = anyCopyOut;
    return anyOk;
}

static inline BOOL puntaDuplicatePath(NSString *src)
{
    if (!src) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [src stringByDeletingLastPathComponent];
    NSString *name = [src lastPathComponent];
    NSString *base = [name stringByDeletingPathExtension];
    NSString *ext = [name pathExtension];
    NSString *dst = ([ext length] > 0)
        ? [dir stringByAppendingPathComponent: [NSString stringWithFormat: @"%@ copy.%@", base, ext]]
        : [dir stringByAppendingPathComponent: [NSString stringWithFormat: @"%@ copy", name]];
    int n = 2;
    while ([fm fileExistsAtPath: dst]) {
        dst = ([ext length] > 0)
            ? [dir stringByAppendingPathComponent: [NSString stringWithFormat: @"%@ copy %d.%@", base, n++, ext]]
            : [dir stringByAppendingPathComponent: [NSString stringWithFormat: @"%@ copy %d", name, n++]];
    }
    return [PuntaCopyJob copyFrom: src to: dst moveAfter: NO target: nil action: NULL];
}

static inline BOOL puntaCompressPath(NSString *src)
{
    if (!src) return NO;
    NSString *dir = [src stringByDeletingLastPathComponent];
    NSString *name = [src lastPathComponent];
    NSString *arc = [dir stringByAppendingPathComponent: [name stringByAppendingString: @".tar.gz"]];
    int n = 2;
    NSFileManager *fm = [NSFileManager defaultManager];
    while ([fm fileExistsAtPath: arc]) {
        arc = [dir stringByAppendingPathComponent: [NSString stringWithFormat: @"%@_%d.tar.gz", name, n++]];
    }
    NSTask *t = [NSTask launchedTaskWithLaunchPath: @"/bin/tar"
                                         arguments: [NSArray arrayWithObjects: @"-czf", arc, @"-C", dir, name, nil]];
    [t waitUntilExit];
    return ([t terminationStatus] == 0);
}

static inline BOOL puntaIsArchivePath(NSString *path)
{
    if (!path || [path length] == 0) return NO;
    NSString *lo = [path lowercaseString];
    if ([lo hasSuffix: @".tar.gz"] || [lo hasSuffix: @".tar.bz2"] ||
        [lo hasSuffix: @".tar.xz"] || [lo hasSuffix: @".tar.zst"] ||
        [lo hasSuffix: @".tgz"]    || [lo hasSuffix: @".tbz2"] ||
        [lo hasSuffix: @".txz"]    || [lo hasSuffix: @".tar"]  ||
        [lo hasSuffix: @".zip"]    || [lo hasSuffix: @".7z"]   ||
        [lo hasSuffix: @".rar"]    || [lo hasSuffix: @".gz"]   ||
        [lo hasSuffix: @".bz2"]    || [lo hasSuffix: @".xz"]) {
        return YES;
    }
    return NO;
}

static inline BOOL puntaExtractArchiveHere(NSString *arcPath)
{
    if (!arcPath || [arcPath length] == 0) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *parentDir = [arcPath stringByDeletingLastPathComponent];
    NSString *fname = [arcPath lastPathComponent];
    NSString *lo = [fname lowercaseString];

    /* Compute clean destination folder name */
    NSString *stem = fname;
    NSArray *compound = [NSArray arrayWithObjects: @".tar.gz", @".tar.bz2", @".tar.xz", @".tar.zst", nil];
    BOOL stripped = NO;
    NSUInteger ci;
    for (ci = 0; ci < [compound count]; ci++) {
        NSString *sfx = [compound objectAtIndex: ci];
        if ([lo hasSuffix: sfx] && [fname length] > [sfx length]) {
            stem = [fname substringToIndex: [fname length] - [sfx length]];
            stripped = YES;
            break;
        }
    }
    if (!stripped) stem = [fname stringByDeletingPathExtension];
    if (!stem || [stem length] == 0) stem = @"Extracted";

    NSString *tmpDir = [parentDir stringByAppendingPathComponent:
        [NSString stringWithFormat: @".punta_extract_%d_%u", (int)getpid(), (unsigned)time(NULL)]];
    if (![fm createDirectoryAtPath: tmpDir withIntermediateDirectories: YES attributes: nil error: NULL]) {
        return NO;
    }

    NSTask *t = nil;
    @try {
        if ([lo hasSuffix: @".tar.gz"] || [lo hasSuffix: @".tgz"] ||
            [lo hasSuffix: @".tar.bz2"] || [lo hasSuffix: @".tbz2"] ||
            [lo hasSuffix: @".tar.xz"] || [lo hasSuffix: @".txz"] ||
            [lo hasSuffix: @".tar.zst"] || [lo hasSuffix: @".tar"]) {
            t = [NSTask launchedTaskWithLaunchPath: @"/bin/tar"
                                         arguments: [NSArray arrayWithObjects:
                                             @"--no-same-owner", @"--no-same-permissions",
                                             @"-xf", arcPath, @"-C", tmpDir, nil]];
        } else if ([lo hasSuffix: @".zip"]) {
            t = [NSTask launchedTaskWithLaunchPath: @"/usr/bin/unzip"
                                         arguments: [NSArray arrayWithObjects: @"-o", @"-q", arcPath, @"-d", tmpDir, nil]];
        } else if ([lo hasSuffix: @".7z"] || [lo hasSuffix: @".rar"]) {
            NSString *bin7z = [fm isExecutableFileAtPath: @"/usr/bin/7z"] ? @"/usr/bin/7z" : @"/usr/bin/bsdtar";
            NSArray *args = [bin7z hasSuffix: @"7z"]
                ? [NSArray arrayWithObjects: @"x", @"-y", [NSString stringWithFormat: @"-o%@", tmpDir], arcPath, nil]
                : [NSArray arrayWithObjects: @"-xf", arcPath, @"-C", tmpDir, nil];
            t = [NSTask launchedTaskWithLaunchPath: bin7z arguments: args];
        } else if ([lo hasSuffix: @".gz"] || [lo hasSuffix: @".bz2"] || [lo hasSuffix: @".xz"]) {
            NSString *tool = [lo hasSuffix: @".gz"] ? @"gunzip -c"
                           : ([lo hasSuffix: @".bz2"] ? @"bunzip2 -c" : @"xz -dc");
            NSString *outFile = [tmpDir stringByAppendingPathComponent: stem];
            NSString *shCmd = [NSString stringWithFormat: @"%@ -- \"$1\" > \"$2\"", tool];
            t = [NSTask launchedTaskWithLaunchPath: @"/bin/sh"
                                         arguments: [NSArray arrayWithObjects: @"-c", shCmd, @"_", arcPath, outFile, nil]];
        } else if ([fm isExecutableFileAtPath: @"/usr/bin/bsdtar"]) {
            t = [NSTask launchedTaskWithLaunchPath: @"/usr/bin/bsdtar"
                                         arguments: [NSArray arrayWithObjects: @"-xf", arcPath, @"-C", tmpDir, nil]];
        }
        if (t) [t waitUntilExit];
    } @catch (NSException *ex) {
        t = nil;
    }

    if (!t || [t terminationStatus] != 0) {
        [fm removeItemAtPath: tmpDir error: NULL];
        return NO;
    }

    /* Smart unwrap: if archive contains a single top-level item, move it directly into parentDir;
     * otherwise rename tmpDir to stem (unique) so we never clutter parentDir. */
    NSArray *top = [fm contentsOfDirectoryAtPath: tmpDir error: NULL];
    BOOL ok = NO;
    if (top && [top count] == 1) {
        NSString *only = [top objectAtIndex: 0];
        NSString *srcOnly = [tmpDir stringByAppendingPathComponent: only];
        /* Reject top-level escaping symlinks */
        struct stat lst;
        if (lstat([srcOnly UTF8String], &lst) == 0 && S_ISLNK(lst.st_mode)) {
            char lbuf[PATH_MAX];
            ssize_t ln = readlink([srcOnly UTF8String], lbuf, sizeof(lbuf) - 1);
            if (ln > 0) {
                lbuf[ln] = '\0';
                if (lbuf[0] == '/' || strstr(lbuf, "..") != NULL) {
                    [fm removeItemAtPath: tmpDir error: NULL];
                    return NO;
                }
            }
        }
        NSString *dstOnly = [parentDir stringByAppendingPathComponent: only];
        int n = 2;
        while ([fm fileExistsAtPath: dstOnly]) {
            dstOnly = [parentDir stringByAppendingPathComponent:
                [NSString stringWithFormat: @"%@_%d", only, n++]];
        }
        ok = [fm moveItemAtPath: srcOnly toPath: dstOnly error: NULL];
        [fm removeItemAtPath: tmpDir error: NULL];
    } else {
        NSString *dstDir = [parentDir stringByAppendingPathComponent: stem];
        int n = 2;
        while ([fm fileExistsAtPath: dstDir]) {
            dstDir = [parentDir stringByAppendingPathComponent:
                [NSString stringWithFormat: @"%@_%d", stem, n++]];
        }
        ok = [fm moveItemAtPath: tmpDir toPath: dstDir error: NULL];
        if (!ok) [fm removeItemAtPath: tmpDir error: NULL];
    }
    return ok;
}

static inline BOOL puntaIsExecutableBinaryOrScript(NSString *path)
{
    if (!path || [path length] == 0) return NO;
    const char *cpath = [path UTF8String];
    struct stat st;
    if (stat(cpath, &st) != 0 || !S_ISREG(st.st_mode)) return NO;
    if ((st.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH)) == 0) return NO;
    if (access(cpath, X_OK) != 0) return NO;

    /* Skip shared libraries (.so, .so.*) */
    NSString *fname = [[path lastPathComponent] lowercaseString];
    if ([fname hasSuffix: @".so"] || [fname rangeOfString: @".so."].location != NSNotFound) return NO;

    /* Verify ELF magic or #! shebang so accidentally chmod +x data files don't try to exec */
    FILE *fp = fopen(cpath, "rb");
    if (!fp) return NO;
    unsigned char hdr[4] = {0, 0, 0, 0};
    size_t nr = fread(hdr, 1, 4, fp);
    fclose(fp);
    if (nr >= 4 && hdr[0] == 0x7f && hdr[1] == 'E' && hdr[2] == 'L' && hdr[3] == 'F') return YES;
    if (nr >= 2 && hdr[0] == '#' && hdr[1] == '!') return YES;
    return NO;
}

static inline BOOL puntaLaunchExecutableFile(NSString *path)
{
    if (!path || [path length] == 0) return NO;
    const char *cpath = [path UTF8String];
    const char *cdir = [[path stringByDeletingLastPathComponent] UTF8String];
    pid_t pid = fork();
    if (pid == 0) {
        setsid();
        pid_t pid2 = fork();
        if (pid2 == 0) {
            if (cdir && cdir[0]) (void)chdir(cdir);
            char *const argv[] = { (char *)cpath, NULL };
            execv(cpath, argv);
            _exit(127);
        }
        _exit(0);
    } else if (pid > 0) {
        int st = 0;
        waitpid(pid, &st, 0);
        return YES;
    }
    return NO;
}

static inline BOOL puntaMoveToTrash(NSString *src)
{
    if (!src) return NO;
    if (puntaIsProtectedPath(src)) {
        NSRunAlertPanel(PUNTAL(@"Protected System Item", @"Protected System Item"),
                        PUNTAL(@"\"%@\" is a protected system directory and cannot be moved to Trash.", @"\"%@\" is a protected system directory and cannot be moved to Trash."),
                        PUNTAL(@"OK", @"OK"), nil, nil, src);
        return NO;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *trashDir = nil;
    NSString *infoDir = nil;
    puntaTrashDirsForSourcePath(src, &trashDir, &infoDir);
    [fm createDirectoryAtPath: trashDir withIntermediateDirectories: YES attributes: nil error: NULL];
    [fm createDirectoryAtPath: infoDir  withIntermediateDirectories: YES attributes: nil error: NULL];

    NSString *name = [src lastPathComponent];
    NSString *dst = puntaUniquePathInDir(trashDir, name);
    NSString *dstName = [dst lastPathComponent];

    if (!puntaMoveOrCopyExact(src, dst, YES, NULL)) return NO;

    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    [df setDateFormat: @"yyyy-MM-dd'T'HH:mm:ss"];
    NSString *infoStr = [NSString stringWithFormat: @"[Trash Info]\nPath=%@\nDeletionDate=%@\n",
                         src, [df stringFromDate: [NSDate date]]];
    NSString *infoPath = [infoDir stringByAppendingPathComponent: [dstName stringByAppendingString: @".trashinfo"]];
    [infoStr writeToFile: infoPath atomically: YES encoding: NSUTF8StringEncoding error: NULL];
    [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaTrashChanged" object: nil];
    return YES;
}

static inline BOOL puntaTransferToDirWithMode(NSString *src, NSString *dstDir, PuntaTransferMode mode, BOOL *didCopyOut)
{
    if (!src || !dstDir) return NO;
    if (mode == PuntaTransferDefault) {
        return puntaTransferToDir(src, dstDir, didCopyOut);
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *name = [src lastPathComponent];
    NSString *dst = [dstDir stringByAppendingPathComponent: name];
    if ([dst isEqualToString: src] && mode == PuntaTransferForceCopy) {
        dst = puntaUniquePathInDir(dstDir, name);
    } else if ([dst isEqualToString: src]) {
        return NO;
    }

    if (mode == PuntaTransferSymlink) {
        if ([fm fileExistsAtPath: dst]) {
            dst = puntaUniquePathInDir(dstDir, name);
        }
        if (didCopyOut) *didCopyOut = NO;
        return (symlink([src UTF8String], [dst UTF8String]) == 0);
    }

    /* PuntaTransferForceCopy */
    PuntaConflictBatch batch = { NO, PuntaConflictKeepBoth, NO, PuntaConflictMerge };
    BOOL isSrcDir = NO;
    BOOL isDstDir = NO;
    [fm fileExistsAtPath: src isDirectory: &isSrcDir];
    if ([fm fileExistsAtPath: dst isDirectory: &isDstDir]) {
        if (isSrcDir && isDstDir) {
            PuntaConflictChoice ch = puntaResolveFolderConflict(name, dstDir, &batch);
            if (ch == PuntaConflictSkip) return NO;
            if (ch == PuntaConflictMerge) {
                if (didCopyOut) *didCopyOut = NO;
                return puntaMergeFolderContentsEx(src, dst, NO, &batch);
            } else if (ch == PuntaConflictReplace) {
                [fm removeFileAtPath: dst handler: nil];
            } else {
                dst = puntaUniquePathInDir(dstDir, name);
            }
        } else {
            PuntaConflictChoice ch = puntaResolveFileConflict(name, dstDir, &batch);
            if (ch == PuntaConflictSkip) return NO;
            if (ch == PuntaConflictReplace) {
                [fm removeFileAtPath: dst handler: nil];
            } else {
                dst = puntaUniquePathInDir(dstDir, name);
            }
        }
    }
    if (didCopyOut) *didCopyOut = YES;
    return puntaMoveOrCopyExact(src, dst, NO, NULL);
}

static inline NSString *puntaRenamePath(NSString *oldPath, NSString *newName)
{
    if (!oldPath || !newName) return nil;
    NSString *trimmed = [newName stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([trimmed length] == 0 || [trimmed isEqualToString: @"."] || [trimmed isEqualToString: @".."] ||
        [trimmed rangeOfString: @"/"].location != NSNotFound) {
        NSRunAlertPanel(PUNTAL(@"Invalid Name", @"Invalid Name"),
                        PUNTAL(@"\"%@\" is not a valid file or folder name.", @"\"%@\" is not a valid file or folder name."),
                        PUNTAL(@"OK", @"OK"), nil, nil, newName);
        return nil;
    }
    if (puntaIsProtectedPath(oldPath)) {
        NSRunAlertPanel(PUNTAL(@"Protected System Item", @"Protected System Item"),
                        PUNTAL(@"\"%@\" is a protected system directory and cannot be renamed.", @"\"%@\" is a protected system directory and cannot be renamed."),
                        PUNTAL(@"OK", @"OK"), nil, nil, oldPath);
        return nil;
    }
    NSString *oldName = [oldPath lastPathComponent];
    if ([trimmed isEqualToString: oldName]) return oldPath;

    NSString *dir = [oldPath stringByDeletingLastPathComponent];
    NSString *newPath = [dir stringByAppendingPathComponent: trimmed];
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath: newPath]) {
        NSRunAlertPanel(PUNTAL(@"Name Already Exists", @"Name Already Exists"),
                        PUNTAL(@"An item named \"%@\" already exists in this folder.", @"An item named \"%@\" already exists in this folder."),
                        PUNTAL(@"OK", @"OK"), nil, nil, trimmed);
        return nil;
    }
    if (rename([oldPath UTF8String], [newPath UTF8String]) == 0) {
        puntaRecordUndoMove(oldPath, newPath);
        return newPath;
    }
    if ([fm movePath: oldPath toPath: newPath handler: nil]) {
        puntaRecordUndoMove(oldPath, newPath);
        return newPath;
    }
    NSRunAlertPanel(PUNTAL(@"Rename Failed", @"Rename Failed"),
                    PUNTAL(@"Could not rename \"%@\".", @"Could not rename \"%@\"."),
                    PUNTAL(@"OK", @"OK"), nil, nil, oldName);
    return nil;
}

static inline BOOL puntaDeleteTreeForce(NSString *path)
{
    if (!path) return NO;
    const char *cpath = [path UTF8String];
    struct stat st;
    if (lstat(cpath, &st) != 0) return NO;
    if (!S_ISDIR(st.st_mode) || S_ISLNK(st.st_mode)) {
        if (unlink(cpath) == 0) return YES;
        chmod(cpath, 0600);
        return (unlink(cpath) == 0);
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *items = [fm directoryContentsAtPath: path];
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        NSString *sub = [path stringByAppendingPathComponent: [items objectAtIndex: i]];
        puntaDeleteTreeForce(sub);
    }
    if (rmdir(cpath) == 0) return YES;
    chmod(cpath, 0700);
    return (rmdir(cpath) == 0);
}

static inline BOOL puntaPermanentDeletePaths(NSArray *paths)
{
    if (!paths || [paths count] == 0) return NO;
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        NSString *p = [paths objectAtIndex: i];
        if (puntaIsProtectedPath(p)) {
            NSRunAlertPanel(PUNTAL(@"Protected System Item", @"Protected System Item"),
                            PUNTAL(@"\"%@\" is a protected system directory and cannot be deleted.", @"\"%@\" is a protected system directory and cannot be deleted."),
                            PUNTAL(@"OK", @"OK"), nil, nil, p);
            return NO;
        }
    }
    NSString *msg = ([paths count] == 1)
        ? [NSString stringWithFormat: PUNTAL(@"Are you sure you want to permanently delete \"%@\"? This cannot be undone.", @"Are you sure you want to permanently delete \"%@\"? This cannot be undone."),
           [[paths objectAtIndex: 0] lastPathComponent]]
        : [NSString stringWithFormat: PUNTAL(@"Are you sure you want to permanently delete %lu items? This cannot be undone.", @"Are you sure you want to permanently delete %lu items? This cannot be undone."),
           (unsigned long)[paths count]];
    NSInteger res = NSRunAlertPanel(PUNTAL(@"Delete Permanently", @"Delete Permanently"), @"%@",
                                    PUNTAL(@"Delete Permanently", @"Delete Permanently"),
                                    PUNTAL(@"Cancel", @"Cancel"), nil, msg);
    if (res != NSAlertDefaultReturn) return NO;

    BOOL anyOk = NO;
    for (i = 0; i < [paths count]; i++) {
        if (puntaDeleteTreeForce([paths objectAtIndex: i])) anyOk = YES;
    }
    if (anyOk) {
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaDesktopReload" object: nil];
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaTrashChanged" object: nil];
    }
    return anyOk;
}

static inline BOOL puntaSetPathPermissions(NSString *path, mode_t mode, BOOL recursive)
{
    if (!path || [path length] == 0) return NO;
    unsigned int m = (unsigned int)(mode & 07777);
    if (!recursive) {
        if (chmod([path UTF8String], (mode_t)m) == 0) return YES;
    }
    NSString *esc = [path stringByReplacingOccurrencesOfString: @"'" withString: @"'\"'\"'"];
    NSString *cmd = recursive
        ? [NSString stringWithFormat: @"chmod -R %04o '%@'", m, esc]
        : [NSString stringWithFormat: @"chmod %04o '%@'", m, esc];
    int rc = system([cmd UTF8String]);
    if (rc == 0) return YES;
    if (getuid() != 0) {
        return (puntaRunPrivileged(cmd) == 0);
    }
    return NO;
}

/* ============================================================================
 * PuntaKit Global Drag-and-Drop Helpers (Shared across Finder & all Punta apps)
 * - Always skips current process PID (getpid()) and stale/dead PID plist files
 *   when scanning /tmp/punta_win_<uid>_*.plist so an app's own windows are never
 *   hijacked as "external" drop targets.
 * ============================================================================ */
static inline BOOL puntaHasDockTargetAtRootPoint(PuntaRootDropPoint pt)
{
    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir) return NO;
    NSString *dxpath = [rtDir stringByAppendingPathComponent: @"dock_x11_rect"];
    NSString *dxstr = [NSString stringWithContentsOfFile: dxpath encoding: NSUTF8StringEncoding error: nil];
    if (dxstr) {
        float dx = 0, dy = 0, dw = 0, dh = 0;
        if (sscanf([dxstr UTF8String], "%f %f %f %f", &dx, &dy, &dw, &dh) == 4 &&
            pt.x11x >= dx && pt.x11x < dx + dw &&
            pt.x11y >= dy && pt.x11y < dy + dh) {
            return YES;
        }
    }
    NSString *dpath = [rtDir stringByAppendingPathComponent: @"dock_rect"];
    NSString *dstr = [NSString stringWithContentsOfFile: dpath encoding: NSUTF8StringEncoding error: nil];
    if (dstr) {
        float dx = 0, dy = 0, dw = 0, dh = 0;
        if (sscanf([dstr UTF8String], "%f %f %f %f", &dx, &dy, &dw, &dh) == 4 &&
            NSPointInRect(pt.cocoaPt, NSMakeRect(dx, dy, dw, dh))) {
            return YES;
        }
    }
    return NO;
}

static inline BOOL puntaHasDockTargetAtScreenPoint(NSPoint sp)
{
    PuntaRootDropPoint pt;
    pt.cocoaPt = sp;
    puntaScreenPointToX11Root(sp, &pt.x11x, &pt.x11y);
    return puntaHasDockTargetAtRootPoint(pt);
}

static inline pid_t puntaX11GetWindowPidAndType(
    int (*fnGetProp)(Display*, Window, Atom, long, long, Bool, Atom, Atom*, int*, unsigned long*, unsigned long*, unsigned char**),
    int (*fnFree)(void*),
    Display *dpy, Window w, Atom pidAtom, Atom typeAtom, Atom desktopAtom, Atom dockAtom,
    BOOL *outIsDesktopOrDock)
{
    if (outIsDesktopOrDock) *outIsDesktopOrDock = NO;
    Atom actType = None;
    int actFmt = 0;
    unsigned long nitems = 0, bytesAfter = 0;
    unsigned char *prop = NULL;
    if (typeAtom != None &&
        fnGetProp(dpy, w, typeAtom, 0, 8, False, XA_ATOM, &actType, &actFmt, &nitems, &bytesAfter, &prop) == Success && prop) {
        Atom *atoms = (Atom *)prop;
        unsigned long ai;
        for (ai = 0; ai < nitems; ai++) {
            if (atoms[ai] == desktopAtom || atoms[ai] == dockAtom) {
                if (outIsDesktopOrDock) *outIsDesktopOrDock = YES;
                break;
            }
        }
        fnFree(prop);
        prop = NULL;
    }
    if (pidAtom != None &&
        fnGetProp(dpy, w, pidAtom, 0, 1, False, XA_CARDINAL, &actType, &actFmt, &nitems, &bytesAfter, &prop) == Success && prop) {
        pid_t pid = (nitems >= 1) ? (pid_t)(*(unsigned long *)prop) : 0;
        fnFree(prop);
        return pid;
    }
    return 0;
}

static Window gPuntaDragGhostXWin = None;

static inline void puntaRegisterDragGhostWindow(NSWindow *win)
{
    if (!win) { gPuntaDragGhostXWin = None; return; }
    NSInteger wn = [win windowNumber];
    if (wn > 0) {
        void *dev = [GSCurrentServer() windowDevice: (int)wn];
        gPuntaDragGhostXWin = dev ? (Window)(uintptr_t)dev : None;
    }
}

static int puntaDropXErrHandler(Display *d, XErrorEvent *e)
{
    (void)d; (void)e;
    return 0;
}

/* Query live X11 stacking order (top-to-bottom) for the topmost IsViewable non-override-redirect
 * managed window at the caller's FROZEN event-time X11 root coordinate (P47-05 / DND-26..27).
 * Never re-queries live XQueryPointer so post-release mouse motion cannot redirect a drop.
 * Distinguishes:
 *   - Desktop / Dock / no managed window (returns 0, outIsOwnProcess=NO, outIsNonAcceptingExternal=NO)
 *   - Our own process window (returns 0, outIsOwnProcess=YES)
 *   - External window that does NOT accept drops (returns 0, outIsNonAcceptingExternal=YES)
 *   - Verified external Punta app window that accepts drops (returns >0 + procName + startTicks) */
static inline pid_t puntaTopmostWindowAtX11RootPoint(int x11x, int x11y,
                                                     BOOL *outIsOwnProcess,
                                                     BOOL *outIsNonAcceptingExternal,
                                                     NSString **outProcName,
                                                     unsigned long long *outStartTicks);

static inline pid_t puntaTopmostWindowAtScreenPoint(NSPoint sp,
                                                    BOOL *outIsOwnProcess,
                                                    BOOL *outIsNonAcceptingExternal,
                                                    NSString **outProcName,
                                                    unsigned long long *outStartTicks)
{
    int x11x = 0, x11y = 0;
    puntaScreenPointToX11Root(sp, &x11x, &x11y);
    return puntaTopmostWindowAtX11RootPoint(x11x, x11y, outIsOwnProcess, outIsNonAcceptingExternal, outProcName, outStartTicks);
}

static inline pid_t puntaTopmostWindowAtX11RootPoint(int x11x, int x11y,
                                                     BOOL *outIsOwnProcess,
                                                     BOOL *outIsNonAcceptingExternal,
                                                     NSString **outProcName,
                                                     unsigned long long *outStartTicks)
{
    if (outIsOwnProcess) *outIsOwnProcess = NO;
    if (outIsNonAcceptingExternal) *outIsNonAcceptingExternal = NO;
    if (outProcName) *outProcName = nil;
    if (outStartTicks) *outStartTicks = 0ULL;

    typedef Display *(*PFN_XOpenDisplay)(const char *);
    typedef Atom (*PFN_XInternAtom)(Display *, const char *, Bool);
    typedef Status (*PFN_XQueryTree)(Display *, Window, Window *, Window *, Window **, unsigned int *);
    typedef Status (*PFN_XGetWindowAttributes)(Display *, Window, XWindowAttributes *);
    typedef int (*PFN_XGetWindowProperty)(Display *, Window, Atom, long, long, Bool, Atom, Atom *, int *, unsigned long *, unsigned long *, unsigned char **);
    typedef XErrorHandler (*PFN_XSetErrorHandler)(XErrorHandler);
    typedef int (*PFN_XFree)(void *);

    static void *xlib = NULL;
    static Display *dpy = NULL;
    static PFN_XOpenDisplay fnOpen = NULL;
    static PFN_XInternAtom fnIntern = NULL;
    static PFN_XQueryTree fnTree = NULL;
    static PFN_XGetWindowAttributes fnAttr = NULL;
    static PFN_XGetWindowProperty fnProp = NULL;
    static PFN_XSetErrorHandler fnErr = NULL;
    static PFN_XFree fnFree = NULL;
    static Atom pidAtom = None, typeAtom = None, desktopAtom = None, dockAtom = None;
    static BOOL triedLoad = NO;

    if (!triedLoad) {
        triedLoad = YES;
        xlib = dlopen("libX11.so.6", RTLD_LAZY);
        if (xlib) {
            fnOpen   = (PFN_XOpenDisplay)dlsym(xlib, "XOpenDisplay");
            fnIntern = (PFN_XInternAtom)dlsym(xlib, "XInternAtom");
            fnTree   = (PFN_XQueryTree)dlsym(xlib, "XQueryTree");
            fnAttr   = (PFN_XGetWindowAttributes)dlsym(xlib, "XGetWindowAttributes");
            fnProp   = (PFN_XGetWindowProperty)dlsym(xlib, "XGetWindowProperty");
            fnErr    = (PFN_XSetErrorHandler)dlsym(xlib, "XSetErrorHandler");
            fnFree   = (PFN_XFree)dlsym(xlib, "XFree");
            if (fnOpen) {
                dpy = fnOpen(NULL);
                if (dpy) {
                    if (fnErr) fnErr(puntaDropXErrHandler);
                    if (fnIntern) {
                        pidAtom     = fnIntern(dpy, "_NET_WM_PID", True);
                        typeAtom    = fnIntern(dpy, "_NET_WM_WINDOW_TYPE", True);
                        desktopAtom = fnIntern(dpy, "_NET_WM_WINDOW_TYPE_DESKTOP", True);
                        dockAtom    = fnIntern(dpy, "_NET_WM_WINDOW_TYPE_DOCK", True);
                    }
                }
            }
        }
    }
    if (!dpy || !fnTree || !fnAttr || !fnProp || !fnFree) {
        return 0;
    }

    pid_t myPid = getpid();
    pid_t foundPid = 0;

    /* Collect our own open NSWindow X11 XIDs so windows without _NET_WM_PID are still recognized as ours */
    Window ownXWins[64];
    int ownXWinCount = 0;
    NSArray *appWins = [NSApp windows];
    NSUInteger awi;
    for (awi = 0; awi < [appWins count] && ownXWinCount < 64; awi++) {
        NSWindow *aw = [appWins objectAtIndex: awi];
        if (![aw isVisible]) continue;
        NSInteger wn = [aw windowNumber];
        if (wn <= 0) continue;
        void *dev = [GSCurrentServer() windowDevice: (int)wn];
        if (dev) {
            Window xw = (Window)(uintptr_t)dev;
            if (xw != None && xw != gPuntaDragGhostXWin) {
                ownXWins[ownXWinCount++] = xw;
            }
        }
    }

    Window rootRet = None, parentRet = None, *children = NULL;
    unsigned int nchild = 0;
    if (fnTree(dpy, DefaultRootWindow(dpy), &rootRet, &parentRet, &children, &nchild) && children) {
        int i;
        for (i = (int)nchild - 1; i >= 0; i--) {
            Window w = children[i];
            if (gPuntaDragGhostXWin != None && w == gPuntaDragGhostXWin) continue;
            XWindowAttributes attr;
            if (!fnAttr(dpy, w, &attr)) continue;
            if (attr.map_state != IsViewable || attr.override_redirect || attr.class == InputOnly) continue;
            if (attr.width <= 1 || attr.height <= 1) continue;
            if (x11x < attr.x || x11x >= attr.x + attr.width ||
                x11y < attr.y || x11y >= attr.y + attr.height) {
                continue;
            }

            BOOL isDeskOrDock = NO;
            BOOL isGhostFrame = NO;
            BOOL isOwnByXid = NO;
            int oi;
            for (oi = 0; oi < ownXWinCount; oi++) {
                if (w == ownXWins[oi]) { isOwnByXid = YES; break; }
            }
            pid_t wpid = puntaX11GetWindowPidAndType(fnProp, fnFree, dpy, w, pidAtom, typeAtom, desktopAtom, dockAtom, &isDeskOrDock);
            if (isDeskOrDock) {
                /* Hit Desktop or Dock directly: nothing above it */
                break;
            }
            if (wpid == 0 && !isOwnByXid) {
                /* puntawm frame: inspect viewable child client window */
                Window cr = None, cp = None, *sub = NULL;
                unsigned int nsub = 0;
                if (fnTree(dpy, w, &cr, &cp, &sub, &nsub) && sub) {
                    int si;
                    for (si = (int)nsub - 1; si >= 0; si--) {
                        if (gPuntaDragGhostXWin != None && sub[si] == gPuntaDragGhostXWin) {
                            isGhostFrame = YES;
                            break;
                        }
                        for (oi = 0; oi < ownXWinCount; oi++) {
                            if (sub[si] == ownXWins[oi]) { isOwnByXid = YES; break; }
                        }
                        if (isOwnByXid) break;
                        XWindowAttributes sattr;
                        if (!fnAttr(dpy, sub[si], &sattr) || sattr.map_state != IsViewable) continue;
                        BOOL subDesk = NO;
                        pid_t spid = puntaX11GetWindowPidAndType(fnProp, fnFree, dpy, sub[si], pidAtom, typeAtom, desktopAtom, dockAtom, &subDesk);
                        if (subDesk) { isDeskOrDock = YES; break; }
                        if (spid > 0) { wpid = spid; break; }
                    }
                    fnFree(sub);
                }
            }
            if (isGhostFrame) continue;
            if (isDeskOrDock) break;

            /* P46-03 / DND-22..23: First real managed viewable window under pointer is a HARD Z-order boundary.
             * If its PID cannot be read and it is not one of our own X11 windows, REJECT — never fall through! */
            if (isOwnByXid || wpid == myPid) {
                if (outIsOwnProcess) *outIsOwnProcess = YES;
                foundPid = 0;
            } else if (wpid <= 0) {
                if (outIsNonAcceptingExternal) *outIsNonAcceptingExternal = YES;
                foundPid = 0;
            } else {
                /* Verify target is a live Punta app whose UID, state, startTicks & name match */
                NSString *plistPath = [NSString stringWithFormat: @"/tmp/punta_win_%d_%d.plist", (int)getuid(), (int)wpid];
                NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile: plistPath];
                if (info) {
                    NSString *iproc = [info objectForKey: @"proc"];
                    unsigned long long iticks = [[info objectForKey: @"startTicks"] unsignedLongLongValue];
                    NSNumber *accNum = [info objectForKey: @"acceptsFiles"];
                    BOOL accepts = (accNum == nil) ? YES : [accNum boolValue];
                    if (!puntaVerifyLiveProcessIdentity(wpid, iproc, iticks)) {
                        unlink([plistPath UTF8String]);
                        if (outIsNonAcceptingExternal) *outIsNonAcceptingExternal = YES;
                        foundPid = 0;
                    } else if (!accepts) {
                        if (outIsNonAcceptingExternal) *outIsNonAcceptingExternal = YES;
                        foundPid = 0;
                    } else {
                        if (outProcName) *outProcName = [[iproc copy] autorelease];
                        if (outStartTicks) *outStartTicks = iticks;
                        foundPid = wpid;
                    }
                } else {
                    /* Non-Punta / unregistered external window occludes anything beneath it */
                    if (outIsNonAcceptingExternal) *outIsNonAcceptingExternal = YES;
                    foundPid = 0;
                }
            }
            break; /* Stop at topmost viewable managed window (strict Z-order!) */
        }
        fnFree(children);
    }

    return foundPid;
}

static inline pid_t puntaTopmostExternalDropPidAtScreenPoint(NSPoint sp)
{
    return puntaTopmostWindowAtScreenPoint(sp, NULL, NULL, NULL, NULL);
}

static inline BOOL puntaHasExternalAppTargetAtScreenPoint(NSPoint sp)
{
    return (puntaTopmostExternalDropPidAtScreenPoint(sp) > 0);
}

static inline BOOL puntaHasExternalDropTargetAtPoint(NSPoint sp)
{
    return puntaHasDockTargetAtScreenPoint(sp) || puntaHasExternalAppTargetAtScreenPoint(sp);
}

static inline BOOL puntaHasExternalDropTargetAtRootPoint(PuntaRootDropPoint pt)
{
    return puntaHasDockTargetAtRootPoint(pt) || (puntaTopmostWindowAtX11RootPoint(pt.x11x, pt.x11y, NULL, NULL, NULL, NULL) > 0);
}

static inline BOOL puntaX11RootPointInWindow(PuntaRootDropPoint pt, NSWindow *win)
{
    if (!win) return NO;
    NSRect wr = puntaCocoaRectToX11Root([win frame]);
    return (pt.x11x >= wr.origin.x && pt.x11x < wr.origin.x + wr.size.width &&
            pt.x11y >= wr.origin.y && pt.x11y < wr.origin.y + wr.size.height);
}

static inline NSWindow *puntaFindInProcessDirectoryWindowAtRootPoint(PuntaRootDropPoint pt, NSWindow *excludeWin)
{
    NSWindow *priority[2] = { [NSApp keyWindow], [NSApp mainWindow] };
    int pi;
    for (pi = 0; pi < 2; pi++) {
        NSWindow *fw = priority[pi];
        if (!fw || fw == excludeWin || ![fw isVisible] || [fw isMiniaturized]) continue;
        id del = [fw delegate];
        if (del && [del respondsToSelector: @selector(currentDirectoryPath)] &&
            puntaX11RootPointInWindow(pt, fw)) {
            return fw;
        }
    }
    NSArray *wins = [NSApp windows];
    NSInteger wi;
    for (wi = (NSInteger)[wins count] - 1; wi >= 0; wi--) {
        NSWindow *fw = [wins objectAtIndex: (NSUInteger)wi];
        if (fw == excludeWin || ![fw isVisible] || [fw isMiniaturized]) continue;
        id del = [fw delegate];
        if (del && [del respondsToSelector: @selector(currentDirectoryPath)] &&
            puntaX11RootPointInWindow(pt, fw)) {
            return fw;
        }
    }
    return nil;
}

static inline NSWindow *puntaFindInProcessDirectoryWindowAtPoint(NSPoint sp, NSWindow *excludeWin)
{
    PuntaRootDropPoint pt;
    pt.cocoaPt = sp;
    puntaScreenPointToX11Root(sp, &pt.x11x, &pt.x11y);
    return puntaFindInProcessDirectoryWindowAtRootPoint(pt, excludeWin);
}

/* Shared capability check for apps that do not open document files */
static inline BOOL puntaAppSupportsFileDrops(NSString *appOrProcName)
{
    if (!appOrProcName || [appOrProcName length] == 0) return NO;
    NSString *bn = [appOrProcName lastPathComponent];
    if ([bn hasSuffix: @".app"]) bn = [bn stringByDeletingPathExtension];
    if (!bn || [bn length] == 0) return NO;
    static NSSet *noDropApps = nil;
    if (!noDropApps) {
        noDropApps = [[NSSet alloc] initWithObjects:
            @"Activity", @"PuntaActivity",
            @"Calendar", @"PuntaCalendar",
            @"DiskUtility", @"PuntaDiskUtility",
            @"Installer", @"PuntaInstaller",
            @"Greeter", @"PuntaGreeter",
            @"Dock", @"PuntaDock",
            @"MenuServer", @"PuntaMenuServer",
            @"EdenMath", @"Calculator",
            nil];
    }
    return ![noDropApps containsObject: bn];
}

/* Explicit outcome for cross-app/Dock drag-and-drop delivery (P45-01 / P45-08).
 * Callers MUST ONLY try another target behind/below when outcome == PuntaDropNoTarget. */
typedef enum {
    PuntaDropNoTarget  = 0,
    PuntaDropCompleted = 1,
    PuntaDropPartial   = 2,
    PuntaDropRejected  = 3,
    PuntaDropPending   = 4
} PuntaDropOutcome;

/* Resolve a single verified live PID + startTicks for procName (UID + non-zombie + startTicks + exe/comm match). */
static inline pid_t puntaResolveVerifiedAppPidEx(NSString *procName, BOOL requireAcceptsFiles,
                                                 BOOL *outKnownRejectsFiles,
                                                 unsigned long long *outStartTicks)
{
    if (outKnownRejectsFiles) *outKnownRejectsFiles = NO;
    if (outStartTicks) *outStartTicks = 0ULL;
    if (!procName || [procName length] == 0) return 0;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *prefix = [NSString stringWithFormat: @"punta_win_%d_", (int)getuid()];
    NSArray *tmpFiles = [fm directoryContentsAtPath: @"/tmp"];
    NSUInteger i;
    for (i = 0; i < [tmpFiles count]; i++) {
        NSString *fn = [tmpFiles objectAtIndex: i];
        if (![fn hasPrefix: prefix] || ![fn hasSuffix: @".plist"]) continue;
        NSString *full = [@"/tmp" stringByAppendingPathComponent: fn];
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile: full];
        if (!info) continue;
        NSString *p = [info objectForKey: @"proc"];
        pid_t wpid = (pid_t)[[info objectForKey: @"pid"] intValue];
        unsigned long long ticks = [[info objectForKey: @"startTicks"] unsignedLongLongValue];
        if (!p || ![p isEqualToString: procName]) continue;
        if (!puntaVerifyLiveProcessIdentity(wpid, procName, ticks)) {
            unlink([full UTF8String]);
            continue;
        }
        NSNumber *accNum = [info objectForKey: @"acceptsFiles"];
        if (requireAcceptsFiles && accNum != nil && ![accNum boolValue]) {
            if (outKnownRejectsFiles) *outKnownRejectsFiles = YES;
            return 0;
        }
        if (outStartTicks) *outStartTicks = ticks;
        return wpid;
    }

    /* Fallback scan of /proc with full UID + state + identity check */
    uid_t myUid = getuid();
    DIR *dir = opendir("/proc");
    if (!dir) return 0;
    pid_t found = 0;
    unsigned long long foundTicks = 0ULL;
    struct dirent *de;
    while ((de = readdir(dir)) != NULL) {
        if (de->d_name[0] < '0' || de->d_name[0] > '9') continue;
        pid_t pid = (pid_t)atoi(de->d_name);
        if (pid <= 0) continue;
        char pbuf[64];
        snprintf(pbuf, sizeof(pbuf), "/proc/%d", (int)pid);
        struct stat st;
        if (stat(pbuf, &st) != 0 || st.st_uid != myUid) continue;
        if (puntaVerifyLiveProcessIdentity(pid, procName, 0ULL)) {
            char pst = '\0';
            puntaReadProcStatAndTicks(pid, &pst, &foundTicks);
            found = pid;
            break;
        }
    }
    closedir(dir);
    if (outStartTicks) *outStartTicks = foundTicks;
    return found;
}

static inline pid_t puntaResolveVerifiedAppPid(NSString *procName, BOOL requireAcceptsFiles, BOOL *outKnownRejectsFiles)
{
    return puntaResolveVerifiedAppPidEx(procName, requireAcceptsFiles, outKnownRejectsFiles, NULL);
}

static inline void puntaReportPartialDropFailure(NSUInteger okCount, NSUInteger totalCount, NSArray *failedNames)
{
    NSString *failList = (failedNames && [failedNames count] > 0)
        ? [failedNames componentsJoinedByString: @", "] : @"";
    NSString *msg = [NSString stringWithFormat: @"%lu/%lu%@",
        (unsigned long)okCount, (unsigned long)totalCount,
        ([failList length] > 0 ? [NSString stringWithFormat: @" — %@", failList] : @"")];
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaShowNotification"
                      object: nil
                    userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                        PUNTAL(@"OperationFailed", @"Operation failed."), @"title",
                        msg, @"message",
                        nil]];
    fprintf(stderr, "PuntaDrop: partial/failed delivery %s\n", [msg UTF8String]);
}

/* Validate receiver drop receipt against request ID, target PID/startTicks/process, and total file count. */
static inline PuntaDropOutcome puntaValidateDropAckDict(NSDictionary *ack,
                                                        NSString *expectedReqId,
                                                        pid_t expectedPid,
                                                        NSString *expectedProc,
                                                        unsigned long long expectedStartTicks,
                                                        NSUInteger expectedTotal,
                                                        NSArray **outFailed)
{
    if (outFailed) *outFailed = nil;
    if (![ack isKindOfClass: [NSDictionary class]] || expectedTotal == 0) {
        return PuntaDropRejected;
    }
    NSString *ackReqId = [ack objectForKey: @"reqId"];
    if (!expectedReqId || ![ackReqId isKindOfClass: [NSString class]] ||
        ![ackReqId isEqualToString: expectedReqId]) {
        return PuntaDropRejected;
    }
    NSNumber *pidNum = [ack objectForKey: @"pid"];
    NSNumber *ticksNum = [ack objectForKey: @"startTicks"];
    NSNumber *totalNum = [ack objectForKey: @"total"];
    NSNumber *accNum = [ack objectForKey: @"accepted"];
    NSNumber *supNum = [ack objectForKey: @"supported"];
    if (!pidNum || !totalNum || !accNum || !supNum) {
        return PuntaDropRejected;
    }
    pid_t ackPid = (pid_t)[pidNum intValue];
    unsigned long long ackTicks = ticksNum ? [ticksNum unsignedLongLongValue] : 0ULL;
    NSUInteger ackTotal = [totalNum unsignedIntegerValue];
    NSUInteger accepted = [accNum unsignedIntegerValue];
    BOOL supported = [supNum boolValue];

    if (ackTotal != expectedTotal || accepted > expectedTotal) {
        return PuntaDropRejected;
    }
    if (expectedPid > 0) {
        if (ackPid != expectedPid) return PuntaDropRejected;
        if (expectedStartTicks > 0ULL && ackTicks != expectedStartTicks) return PuntaDropRejected;
    } else {
        if (ackPid <= 0 || ackTicks == 0ULL) return PuntaDropRejected;
        if (expectedProc && [expectedProc length] > 0) {
            /* If the receiver is still alive, verify its exe/comm matches expectedProc and ackTicks */
            struct stat pst;
            char pbuf[64];
            snprintf(pbuf, sizeof(pbuf), "/proc/%d", (int)ackPid);
            if (stat(pbuf, &pst) == 0 &&
                !puntaVerifyLiveProcessIdentity(ackPid, expectedProc, ackTicks)) {
                return PuntaDropRejected;
            }
        }
    }

    NSArray *failed = [ack objectForKey: @"failed"];
    if (outFailed && [failed isKindOfClass: [NSArray class]]) {
        *outFailed = failed;
    }
    if (!supported || accepted == 0) return PuntaDropRejected;
    if (accepted < expectedTotal) return PuntaDropPartial;
    return PuntaDropCompleted;
}

static inline void puntaReportPendingDropStatus(NSString *appLabel)
{
    NSString *label = (appLabel && [appLabel length] > 0) ? [appLabel lastPathComponent] : @"App";
    if ([label hasSuffix: @".app"]) label = [label stringByDeletingPathExtension];
    NSString *msg = [NSString stringWithFormat: PUNTAL(@"OpeningInAppFmt", @"Opening in %@..."), label];
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaShowNotification"
                      object: nil
                    userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                        label, @"title",
                        msg, @"message",
                        nil]];
}

static inline void puntaReportCompletedDropStatus(NSString *appLabel)
{
    NSString *label = (appLabel && [appLabel length] > 0) ? [appLabel lastPathComponent] : @"App";
    if ([label hasSuffix: @".app"]) label = [label stringByDeletingPathExtension];
    NSString *msg = [NSString stringWithFormat: PUNTAL(@"OpenedInAppFmt", @"Opened in %@."), label];
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaShowNotification"
                      object: nil
                    userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
                        label, @"title",
                        msg, @"message",
                        nil]];
}

static inline void puntaSweepStaleDropFiles(void)
{
    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir) return;
    NSArray *entries = [[NSFileManager defaultManager] directoryContentsAtPath: rtDir];
    if (!entries) return;
    time_t now = time(NULL);
    NSUInteger i;
    for (i = 0; i < [entries count]; i++) {
        NSString *fn = [entries objectAtIndex: i];
        if (![fn hasSuffix: @".plist"]) continue;
        if (![fn hasPrefix: @"drop_ack_"] && ![fn hasPrefix: @"drop_req_"]) continue;
        NSString *full = [rtDir stringByAppendingPathComponent: fn];
        struct stat st;
        if (lstat([full UTF8String], &st) == 0 && S_ISREG(st.st_mode) && (now - st.st_mtime) > 60) {
            unlink([full UTF8String]);
        }
    }
}

@interface PuntaPendingDropFinalizer : NSObject
{
    NSMutableArray *_pending;
    NSTimer *_timer;
}
+ (PuntaPendingDropFinalizer *) shared;
- (void) trackReqId: (NSString *)reqId
            ackPath: (NSString *)ackPath
            reqPath: (NSString *)reqPath
          targetPid: (pid_t)pid
       expectedProc: (NSString *)proc
 expectedStartTicks: (unsigned long long)ticks
         totalCount: (NSUInteger)total
            timeout: (NSTimeInterval)timeout;
- (void) poll: (NSTimer *)t;
@end

@implementation PuntaPendingDropFinalizer
+ (PuntaPendingDropFinalizer *) shared
{
    static PuntaPendingDropFinalizer *gInst = nil;
    if (!gInst) gInst = [[PuntaPendingDropFinalizer alloc] init];
    return gInst;
}
- (id) init
{
    self = [super init];
    if (self) {
        _pending = [[NSMutableArray alloc] init];
    }
    return self;
}
- (void) dealloc
{
    if (_timer) { [_timer invalidate]; _timer = nil; }
    [_pending release];
    [super dealloc];
}
- (void) trackReqId: (NSString *)reqId
            ackPath: (NSString *)ackPath
            reqPath: (NSString *)reqPath
          targetPid: (pid_t)pid
       expectedProc: (NSString *)proc
 expectedStartTicks: (unsigned long long)ticks
         totalCount: (NSUInteger)total
            timeout: (NSTimeInterval)timeout
{
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        (reqId ?: @""), @"reqId",
        (ackPath ?: @""), @"ackPath",
        (reqPath ?: @""), @"reqPath",
        [NSNumber numberWithInt: (int)pid], @"pid",
        (proc ?: @""), @"proc",
        [NSNumber numberWithUnsignedLongLong: ticks], @"ticks",
        [NSNumber numberWithUnsignedInteger: total], @"total",
        [NSNumber numberWithDouble: ([NSDate timeIntervalSinceReferenceDate] + timeout)], @"expireAt",
        nil];
    [_pending addObject: d];
    if (!_timer) {
        _timer = [NSTimer scheduledTimerWithTimeInterval: 0.10
                                                  target: self
                                                selector: @selector(poll:)
                                                userInfo: nil
                                                 repeats: YES];
    }
}
- (void) poll: (NSTimer *)t
{
    (void)t;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSInteger i;
    for (i = (NSInteger)[_pending count] - 1; i >= 0; i--) {
        NSDictionary *d = [_pending objectAtIndex: (NSUInteger)i];
        NSString *reqId = [d objectForKey: @"reqId"];
        NSString *ackPath = [d objectForKey: @"ackPath"];
        NSString *reqPath = [d objectForKey: @"reqPath"];
        pid_t targetPid = (pid_t)[[d objectForKey: @"pid"] intValue];
        NSString *proc = [d objectForKey: @"proc"];
        unsigned long long ticks = [[d objectForKey: @"ticks"] unsignedLongLongValue];
        NSUInteger total = [[d objectForKey: @"total"] unsignedIntegerValue];
        NSTimeInterval expireAt = [[d objectForKey: @"expireAt"] doubleValue];

        NSDictionary *ack = ([ackPath length] > 0) ? [NSDictionary dictionaryWithContentsOfFile: ackPath] : nil;
        if (ack) {
            NSArray *failed = nil;
            PuntaDropOutcome out = puntaValidateDropAckDict(ack, reqId, targetPid, proc, ticks, total, &failed);
            NSUInteger okCnt = (out == PuntaDropPartial) ? [[ack objectForKey: @"accepted"] unsignedIntegerValue] : 0;
            /* Remove BEFORE posting notification to guarantee single terminal delivery (P46-05 / DND-24..25) */
            [_pending removeObjectAtIndex: (NSUInteger)i];
            if ([ackPath length] > 0) unlink([ackPath UTF8String]);
            if ([reqPath length] > 0) unlink([reqPath UTF8String]);
            if (out == PuntaDropCompleted) {
                puntaReportCompletedDropStatus(proc);
            } else if (out == PuntaDropPartial || out == PuntaDropRejected) {
                puntaReportPartialDropFailure(okCnt, total, failed);
            }
            continue;
        }
        BOOL alive = (targetPid <= 0) ? YES : puntaVerifyLiveProcessIdentity(targetPid, ([proc length] > 0 ? proc : nil), ticks);
        if (!alive || now >= expireAt) {
            [_pending removeObjectAtIndex: (NSUInteger)i];
            if ([ackPath length] > 0) unlink([ackPath UTF8String]);
            if ([reqPath length] > 0) unlink([reqPath UTF8String]);
            puntaReportPartialDropFailure(0, total, ([proc length] > 0 ? [NSArray arrayWithObject: proc] : nil));
        }
    }
    if ([_pending count] == 0 && _timer) {
        [_timer invalidate];
        _timer = nil;
    }
}
@end

static inline NSString *puntaNextDropReqId(void)
{
    static unsigned long gDropReqSeq = 0;
    gDropReqSeq++;
    struct timespec ts;
    memset(&ts, 0, sizeof(ts));
    clock_gettime(CLOCK_REALTIME, &ts);
    return [NSString stringWithFormat: @"%d_%lu_%ld_%ld",
            (int)getpid(), gDropReqSeq, (long)ts.tv_sec, (long)ts.tv_nsec];
}

/* Deliver files to a verified running PID and wait briefly for its per-request receipt ack.
 * Preserves expectedProc + expectedStartTicks throughout polling (P45-08) and returns an explicit
 * PuntaDropOutcome so callers never fall through to another target on Pending/Partial/Rejected (P45-01). */
static inline PuntaDropOutcome puntaDeliverFilesToRunningPidEx(pid_t targetPid,
                                                               NSString *expectedProc,
                                                               unsigned long long expectedStartTicks,
                                                               NSArray *srcPaths)
{
    if (targetPid <= 0 || !srcPaths || [srcPaths count] == 0) return PuntaDropRejected;
    puntaSweepStaleDropFiles();
    if (!puntaVerifyLiveProcessIdentity(targetPid, expectedProc, expectedStartTicks)) {
        return PuntaDropRejected;
    }

    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir) return PuntaDropRejected;
    NSString *reqId = puntaNextDropReqId();
    NSString *ackPath = [rtDir stringByAppendingPathComponent:
                         [NSString stringWithFormat: @"drop_ack_%@.plist", reqId]];
    unlink([ackPath UTF8String]);

    NSString *pidStr = [NSString stringWithFormat: @"%d", (int)targetPid];
    NSDictionary *uinfo = [NSDictionary dictionaryWithObjectsAndKeys:
        srcPaths, @"paths",
        reqId, @"reqId",
        nil];
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaGlobalDropFiles"
                      object: pidStr
                    userInfo: uinfo
          deliverImmediately: YES];

    /* Wait up to 400ms in 10ms runloop slices for receiver ack */
    NSTimeInterval deadline = [NSDate timeIntervalSinceReferenceDate] + 0.40;
    NSDictionary *ack = nil;
    BOOL receiverAlive = YES;
    while ([NSDate timeIntervalSinceReferenceDate] < deadline) {
        ack = [NSDictionary dictionaryWithContentsOfFile: ackPath];
        if (ack) break;
        if (!puntaVerifyLiveProcessIdentity(targetPid, expectedProc, expectedStartTicks)) {
            receiverAlive = NO;
            break;
        }
        [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.01]];
    }

    if (!ack) {
        if (receiverAlive) {
            /* Keep ackPath alive for late receipt finalization & cleanup (DND-17 / DND-24) */
            [[PuntaPendingDropFinalizer shared] trackReqId: reqId
                                                   ackPath: ackPath
                                                   reqPath: nil
                                                 targetPid: targetPid
                                              expectedProc: expectedProc
                                        expectedStartTicks: expectedStartTicks
                                                totalCount: [srcPaths count]
                                                   timeout: 15.0];
            puntaReportPendingDropStatus(expectedProc);
            return PuntaDropPending;
        }
        unlink([ackPath UTF8String]);
        puntaReportPartialDropFailure(0, [srcPaths count],
                                      (expectedProc ? [NSArray arrayWithObject: expectedProc] : nil));
        return PuntaDropRejected;
    }

    unlink([ackPath UTF8String]);
    NSArray *failed = nil;
    PuntaDropOutcome out = puntaValidateDropAckDict(ack, reqId, targetPid, expectedProc,
                                                    expectedStartTicks, [srcPaths count], &failed);
    if (out == PuntaDropPartial) {
        NSUInteger accepted = [[ack objectForKey: @"accepted"] unsignedIntegerValue];
        puntaReportPartialDropFailure(accepted, [srcPaths count], failed);
    } else if (out == PuntaDropRejected) {
        puntaReportPartialDropFailure(0, [srcPaths count], failed);
    }
    return out;
}

static inline BOOL puntaDeliverFilesToRunningPid(pid_t targetPid, NSArray *srcPaths)
{
    return (puntaDeliverFilesToRunningPidEx(targetPid, nil, 0ULL, srcPaths) == PuntaDropCompleted);
}

/* Unified Finder + Dock delivery path for dropping files onto an application icon (P45-08 / DND-20..21).
 * Always checks for a live verified instance first (even from Finder->Dock drops), and for cold launches
 * passes PUNTA_COLD_DROP_REQ_ID so the app writes a verified receipt after actually opening the files. */
static inline PuntaDropOutcome puntaDeliverDropToApp(NSString *appName, NSString *procName, NSArray *srcPaths)
{
    if (!srcPaths || [srcPaths count] == 0) return PuntaDropRejected;
    NSString *cleanProc = (procName && [procName length] > 0) ? procName : appName;
    if (cleanProc && [cleanProc hasSuffix: @".app"]) {
        cleanProc = [[cleanProc lastPathComponent] stringByDeletingPathExtension];
    }
    NSString *launchTarget = (appName && [appName length] > 0) ? appName : cleanProc;
    if (!launchTarget || [launchTarget length] == 0 || !puntaAppSupportsFileDrops(launchTarget)) {
        return PuntaDropRejected;
    }
    if (cleanProc && [cleanProc length] > 0 && !puntaAppSupportsFileDrops(cleanProc)) {
        return PuntaDropRejected;
    }

    /* 1. Running app path (identical for both Finder and Dock callers) */
    if (cleanProc && [cleanProc length] > 0) {
        BOOL rejects = NO;
        unsigned long long ticks = 0ULL;
        pid_t livePid = puntaResolveVerifiedAppPidEx(cleanProc, YES, &rejects, &ticks);
        if (rejects) return PuntaDropRejected;
        if (livePid > 0) {
            return puntaDeliverFilesToRunningPidEx(livePid, cleanProc, ticks, srcPaths);
        }
    }

    /* 2. Cold launch path with receipt tracking */
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm isExecutableFileAtPath: @"/usr/bin/openapp"]) return PuntaDropRejected;
    puntaSweepStaleDropFiles();

    BOOL anyReadable = NO;
    NSUInteger fi;
    for (fi = 0; fi < [srcPaths count]; fi++) {
        NSString *fp = [srcPaths objectAtIndex: fi];
        if (fp && [fm isReadableFileAtPath: fp]) { anyReadable = YES; break; }
    }
    if (!anyReadable) {
        puntaReportPartialDropFailure(0, [srcPaths count], nil);
        return PuntaDropRejected;
    }

    NSString *reqId = puntaNextDropReqId();
    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir) return PuntaDropRejected;
    NSString *reqPath = [rtDir stringByAppendingPathComponent:
                         [NSString stringWithFormat: @"drop_req_%@.plist", reqId]];
    NSString *ackPath = [rtDir stringByAppendingPathComponent:
                         [NSString stringWithFormat: @"drop_ack_%@.plist", reqId]];
    unlink([ackPath UTF8String]);
    NSDictionary *reqDict = [NSDictionary dictionaryWithObjectsAndKeys:
        reqId, @"reqId",
        srcPaths, @"paths",
        nil];
    if (![reqDict writeToFile: reqPath atomically: YES]) {
        return PuntaDropRejected;
    }

    NSMutableDictionary *env = [NSMutableDictionary dictionaryWithDictionary:
                                [[NSProcessInfo processInfo] environment]];
    [env setObject: reqId forKey: @"PUNTA_COLD_DROP_REQ_ID"];

    NSTask *t = [[[NSTask alloc] init] autorelease];
    [t setLaunchPath: @"/usr/bin/openapp"];
    [t setArguments: [NSArray arrayWithObject: launchTarget]];
    [t setEnvironment: env];
    @try {
        [t launch];
    } @catch (NSException *ex) {
        unlink([reqPath UTF8String]);
        return PuntaDropRejected;
    }

    /* Wait up to 800ms for cold-launched app receipt */
    NSTimeInterval deadline = [NSDate timeIntervalSinceReferenceDate] + 0.80;
    NSDictionary *ack = nil;
    BOOL taskFailed = NO;
    while ([NSDate timeIntervalSinceReferenceDate] < deadline) {
        ack = [NSDictionary dictionaryWithContentsOfFile: ackPath];
        if (ack) break;
        if (![t isRunning] && [t terminationStatus] != 0) {
            taskFailed = YES;
            break;
        }
        [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
    }

    if (!ack) {
        if (taskFailed) {
            unlink([reqPath UTF8String]);
            unlink([ackPath UTF8String]);
            puntaReportPartialDropFailure(0, [srcPaths count], [NSArray arrayWithObject: [launchTarget lastPathComponent]]);
            return PuntaDropRejected;
        }
        [[PuntaPendingDropFinalizer shared] trackReqId: reqId
                                               ackPath: ackPath
                                               reqPath: reqPath
                                             targetPid: 0
                                          expectedProc: cleanProc
                                    expectedStartTicks: 0ULL
                                            totalCount: [srcPaths count]
                                               timeout: 15.0];
        puntaReportPendingDropStatus(launchTarget);
        return PuntaDropPending;
    }

    unlink([reqPath UTF8String]);
    unlink([ackPath UTF8String]);
    NSArray *failed = nil;
    PuntaDropOutcome out = puntaValidateDropAckDict(ack, reqId, 0, cleanProc, 0ULL, [srcPaths count], &failed);
    if (out == PuntaDropPartial) {
        NSUInteger accepted = [[ack objectForKey: @"accepted"] unsignedIntegerValue];
        puntaReportPartialDropFailure(accepted, [srcPaths count], failed);
    } else if (out == PuntaDropRejected) {
        puntaReportPartialDropFailure(0, [srcPaths count], failed);
    }
    return out;
}

static inline PuntaDropOutcome puntaHandleDockDropAtRootPoint(NSArray *srcPaths, BOOL isDisk, PuntaRootDropPoint pt,
                                                              BOOL (*ejectFn)(NSString *))
{
    if (!srcPaths || [srcPaths count] == 0) return PuntaDropNoTarget;

    /* 1. Dock ikonları üzerine bırakıldı mı? (prefer frozen X11 root coords when exported) */
    NSString *rtDir = puntaRuntimeDir();
    NSString *ipath = rtDir ? [rtDir stringByAppendingPathComponent: @"dock_items.plist"] : nil;
    NSArray *dockItems = ipath ? [NSArray arrayWithContentsOfFile: ipath] : nil;
    NSUInteger di;
    for (di = 0; di < [dockItems count]; di++) {
        NSDictionary *it = [dockItems objectAtIndex: di];
        NSNumber *nx11 = [it objectForKey: @"x11x"];
        NSNumber *ny11 = [it objectForKey: @"x11y"];
        double iw = [[it objectForKey: @"w"] doubleValue];
        double ih = [[it objectForKey: @"h"] doubleValue];
        BOOL hit = NO;
        if (nx11 && ny11) {
            double ix = [nx11 doubleValue], iy = [ny11 doubleValue];
            hit = (pt.x11x >= ix && pt.x11x < ix + iw && pt.x11y >= iy && pt.x11y < iy + ih);
        } else {
            NSRect ir = NSMakeRect([[it objectForKey: @"x"] doubleValue],
                                   [[it objectForKey: @"y"] doubleValue],
                                   iw, ih);
            hit = NSPointInRect(pt.cocoaPt, ir);
        }
        if (!hit) continue;

        if ([[it objectForKey: @"isTrash"] boolValue]) {
            if (isDisk) {
                BOOL ok = ejectFn ? ejectFn([srcPaths objectAtIndex: 0]) : NO;
                return ok ? PuntaDropCompleted : PuntaDropRejected;
            }
            NSUInteger moved = 0;
            NSMutableArray *failed = [NSMutableArray array];
            NSUInteger pi;
            for (pi = 0; pi < [srcPaths count]; pi++) {
                NSString *spth = [srcPaths objectAtIndex: pi];
                if (puntaMoveToTrash(spth)) {
                    moved++;
                } else {
                    [failed addObject: [spth lastPathComponent]];
                }
            }
            if (moved > 0 && [failed count] > 0) {
                puntaReportPartialDropFailure(moved, [srcPaths count], failed);
                return PuntaDropPartial;
            }
            if (moved == [srcPaths count] && moved > 0) {
                return PuntaDropCompleted;
            }
            puntaReportPartialDropFailure(0, [srcPaths count], failed);
            return PuntaDropRejected;
        }

        NSString *appName = [it objectForKey: @"appName"];
        NSString *procName = [it objectForKey: @"procName"];
        if ((appName && [appName length] > 0) || (procName && [procName length] > 0)) {
            return puntaDeliverDropToApp(appName, procName, srcPaths);
        }
        return PuntaDropRejected;
    }

    /* 2. Dock boş alanına .app sürüklenerek sabitleniyor mu? */
    if (puntaHasDockTargetAtRootPoint(pt)) {
        NSString *first = [srcPaths objectAtIndex: 0];
        if ([first hasSuffix: @".app"]) {
            [[NSDistributedNotificationCenter defaultCenter]
                postNotificationName: @"PuntaDockPinApp"
                              object: first];
            return PuntaDropCompleted;
        }
        return PuntaDropRejected;
    }
    return PuntaDropNoTarget;
}

static inline PuntaDropOutcome puntaHandleDockDropAtScreenPoint(NSArray *srcPaths, BOOL isDisk, NSPoint sp,
                                                                BOOL (*ejectFn)(NSString *))
{
    PuntaRootDropPoint pt;
    pt.cocoaPt = sp;
    puntaScreenPointToX11Root(sp, &pt.x11x, &pt.x11y);
    return puntaHandleDockDropAtRootPoint(srcPaths, isDisk, pt, ejectFn);
}

static inline PuntaDropOutcome puntaHandleExternalAppDropAtRootPoint(NSArray *srcPaths, PuntaRootDropPoint pt)
{
    if (!srcPaths || [srcPaths count] == 0) return PuntaDropNoTarget;
    BOOL isOwn = NO;
    BOOL isNonAccepting = NO;
    NSString *procName = nil;
    unsigned long long ticks = 0ULL;
    pid_t wpid = puntaTopmostWindowAtX11RootPoint(pt.x11x, pt.x11y, &isOwn, &isNonAccepting, &procName, &ticks);
    if (isOwn) return PuntaDropNoTarget; /* Own Finder window sits on top; let in-process handler handle it */
    if (isNonAccepting) return PuntaDropRejected; /* External window blocks anything underneath it */
    if (wpid <= 0) return PuntaDropNoTarget;
    return puntaDeliverFilesToRunningPidEx(wpid, procName, ticks, srcPaths);
}

static inline PuntaDropOutcome puntaHandleExternalAppDropAtScreenPoint(NSArray *srcPaths, NSPoint sp)
{
    PuntaRootDropPoint pt;
    pt.cocoaPt = sp;
    puntaScreenPointToX11Root(sp, &pt.x11x, &pt.x11y);
    return puntaHandleExternalAppDropAtRootPoint(srcPaths, pt);
}

#endif /* PuntaFILEOPS_H */
