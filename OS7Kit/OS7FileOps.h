#ifndef OS7FILEOPS_H
#define OS7FILEOPS_H

#import <AppKit/AppKit.h>
#import "OS7Localize.h"
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/syscall.h>
#include <sys/vfs.h>
#include <sys/xattr.h>
#include <unistd.h>

static NSMutableArray *gOS7ActiveCopyJobs = nil;
static NSMutableArray *gOS7PendingCopyJobs = nil;
static NSMutableArray *gOS7TransferRows = nil;
static NSWindow *gOS7TransfersWin = nil;

static inline void os7CopyXattrs(const char *srcC, const char *dstC)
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
    OS7ConflictChoice fileChoice;
    BOOL hasFolderChoice;
    OS7ConflictChoice folderChoice;
} OS7ConflictBatch;

typedef enum {
    OS7TransferDefault   = 0,
    OS7TransferForceCopy = 1,
    OS7TransferSymlink   = 2
} OS7TransferMode;

static inline NSString *os7FormatBytes(unsigned long long b)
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

@interface OS7CopyJob : NSObject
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

static inline void os7RebuildTransfersLayout(void)
{
    @try {
        if (!gOS7TransferRows || [gOS7TransferRows count] == 0) {
            if (gOS7TransfersWin) {
                NSView *cv = [gOS7TransfersWin contentView];
                NSArray *oldSubs = [[[cv subviews] copy] autorelease];
                NSUInteger k;
                for (k = 0; k < [oldSubs count]; k++) [[oldSubs objectAtIndex: k] removeFromSuperview];
                [gOS7TransfersWin orderOut: nil];
            }
            return;
        }
        CGFloat w = 480.0;
        CGFloat rowH = 88.0;
        NSUInteger cnt = [gOS7TransferRows count];
        NSUInteger visRows = cnt > 6 ? 6 : cnt;
        CGFloat winH = (CGFloat)visRows * rowH;

        if (!gOS7TransfersWin) {
            NSRect sr = os7LiveScreenFrame();
            gOS7TransfersWin = [[NSWindow alloc]
                initWithContentRect: NSMakeRect(NSMidX(sr) - w / 2.0, NSMidY(sr) - winH / 2.0, w, winH)
                          styleMask: NSTitledWindowMask
                            backing: NSBackingStoreBuffered
                              defer: NO];
            [gOS7TransfersWin setReleasedWhenClosed: NO];
        } else {
            [gOS7TransfersWin setContentSize: NSMakeSize(w, winH)];
        }

        NSView *cv = [gOS7TransfersWin contentView];
        NSArray *oldSubs = [[[cv subviews] copy] autorelease];
        NSUInteger i;
        for (i = 0; i < [oldSubs count]; i++) {
            [[oldSubs objectAtIndex: i] removeFromSuperview];
        }
        for (i = 0; i < visRows; i++) {
            OS7CopyJob *j = [gOS7TransferRows objectAtIndex: i];
            NSView *rv = [j rowView];
            CGFloat y = winH - ((CGFloat)(i + 1) * rowH);
            [rv setFrame: NSMakeRect(0, y, w, rowH)];
            [cv addSubview: rv];
        }
        [gOS7TransfersWin setTitle: (cnt == 1 ? OS7L(@"Transfers", @"Transfers") : [NSString stringWithFormat: OS7L(@"Transfers (%lu)", @"Transfers (%lu)"), (unsigned long)cnt])];
        [gOS7TransfersWin makeKeyAndOrderFront: nil];
    } @catch (NSException *ex) {
        os7Log(@"OS7Finder", @"TransfersLayout EX: %@ — %@", [ex name], [ex reason]);
    }
}

@implementation OS7CopyJob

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

    NSString *partPath = [d stringByAppendingString: @".os7part"];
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

    os7CopyXattrs(srcC, dstC);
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
        [NSString stringWithFormat: @".%@.os7staging_%d", [d lastPathComponent], (int)getpid()]];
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

static inline BOOL os7FileFNV64(const char *path, unsigned long long *hashOut)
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
        if (!os7FileFNV64([s UTF8String], &h1) || !os7FileFNV64([d UTF8String], &h2)) return NO;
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
        NSString *bName = [NSString stringWithFormat: @".%@.os7backup_%d", [d lastPathComponent], (int)getpid()];
        backupPath = [parentDir stringByAppendingPathComponent: bName];
        int n = 2;
        struct stat bst;
        while (lstat([backupPath UTF8String], &bst) == 0) {
            backupPath = [parentDir stringByAppendingPathComponent:
                [NSString stringWithFormat: @".%@.os7backup_%d_%d", [d lastPathComponent], (int)getpid(), n++]];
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
        OS7CopyJob *syncJob = [[[OS7CopyJob alloc] init] autorelease];
        syncJob->totalBytes = bytes > 0 ? bytes : 1;
        syncJob->totalItems = items > 0 ? items : 1;
        BOOL allOk = YES;
        for (i = 0; i < [taskList count]; i++) {
            if (![syncJob executeTask: [taskList objectAtIndex: i] updateUI: NO]) {
                allOk = NO;
            }
        }
        if (!allOk && syncJob->errorMessage) {
            NSRunAlertPanel(OS7L(@"File Operation Error", @"File Operation Error"), @"%@", OS7L(@"OK", @"OK"), nil, nil, syncJob->errorMessage);
        }
        if (allOk && tgt && sel && [tgt respondsToSelector: sel]) {
            [tgt performSelector: sel withObject: nil];
        }
        return allOk;
    }

    NSDictionary *first = [taskList objectAtIndex: 0];
    OS7CopyJob *job = [[OS7CopyJob alloc] init];
    job->batchTasks = [taskList copy];
    job->srcPath = [[first objectForKey: @"src"] copy];
    job->dstPath = [[first objectForKey: @"dst"] copy];
    job->moveAfter = [[first objectForKey: @"move"] boolValue];
    job->dstDirLabel = [dstName copy];
    job->notifyTarget = [tgt retain];
    job->notifySel = sel;
    job->totalBytes = bytes > 0 ? bytes : 1;
    job->totalItems = items > 0 ? items : 1;
    if (!gOS7ActiveCopyJobs) gOS7ActiveCopyJobs = [[NSMutableArray alloc] init];
    if (!gOS7PendingCopyJobs) gOS7PendingCopyJobs = [[NSMutableArray alloc] init];
    if (!gOS7TransferRows) gOS7TransferRows = [[NSMutableArray alloc] init];
    [job buildRowView];
    [gOS7TransferRows addObject: job];
    if ([gOS7ActiveCopyJobs count] >= 2) {
        [gOS7PendingCopyJobs addObject: job];
        [job release];
    } else {
        [gOS7ActiveCopyJobs addObject: job];
        [job startWorker];
    }
    os7RebuildTransfersLayout();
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

    NSString *op = moveAfter ? OS7L(@"Moving", @"Moving") : OS7L(@"Copying", @"Copying");
    NSString *dstFolder = dstDirLabel ? dstDirLabel : [[dstPath stringByDeletingLastPathComponent] lastPathComponent];

    titleLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, h - 26, w - 28, 18)] autorelease];
    [titleLabel setBezeled: NO]; [titleLabel setDrawsBackground: NO];
    [titleLabel setEditable: NO]; [titleLabel setSelectable: NO];
    [titleLabel setFont: [NSFont boldSystemFontOfSize: 11.5]];
    [titleLabel setTextColor: [NSColor colorWithCalibratedRed: 0.10 green: 0.10 blue: 0.14 alpha: 1.0]];
    if (batchTasks && [batchTasks count] > 1) {
        [titleLabel setStringValue: [NSString stringWithFormat: OS7L(@"%@ %lu items to \"%@\"...", @"%@ %lu items to \"%@\"..."),
                                     op, (unsigned long)[batchTasks count], dstFolder]];
    } else {
        [titleLabel setStringValue: [NSString stringWithFormat: OS7L(@"%@ \"%@\" to \"%@\"...", @"%@ \"%@\" to \"%@\"..."),
                                     op, [srcPath lastPathComponent], dstFolder]];
    }
    [rowView addSubview: titleLabel];

    detailLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, h - 46, w - 28, 16)] autorelease];
    [detailLabel setBezeled: NO]; [detailLabel setDrawsBackground: NO];
    [detailLabel setEditable: NO]; [detailLabel setSelectable: NO];
    [detailLabel setFont: [NSFont systemFontOfSize: 10.5]];
    [detailLabel setTextColor: [NSColor colorWithCalibratedRed: 0.30 green: 0.30 blue: 0.36 alpha: 1.0]];
    [detailLabel setStringValue: [NSString stringWithFormat: OS7L(@"Queued — 0 B / %@ (0 / %lu items)", @"Queued — 0 B / %@ (0 / %lu items)"),
                                  os7FormatBytes(totalBytes), (unsigned long)totalItems]];
    [rowView addSubview: detailLabel];

    bar = [[[NSProgressIndicator alloc] initWithFrame: NSMakeRect(14, 14, w - 196, 16)] autorelease];
    [bar setIndeterminate: NO];
    [bar setMinValue: 0.0];
    [bar setMaxValue: 100.0];
    [bar setDoubleValue: 0.0];
    [rowView addSubview: bar];

    pauseBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 172, 10, 78, 24)] autorelease];
    [pauseBtn setTitle: OS7L(@"Pause", @"Pause")];
    [pauseBtn setTarget: self];
    [pauseBtn setAction: @selector(onTogglePause:)];
    [rowView addSubview: pauseBtn];

    cancelBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 88, 10, 74, 24)] autorelease];
    [cancelBtn setTitle: OS7L(@"Cancel", @"Cancel")];
    [cancelBtn setTarget: self];
    [cancelBtn setAction: @selector(onCancel:)];
    [rowView addSubview: cancelBtn];
}

- (void) startWorker
{
    if (started) return;
    started = YES;
    [detailLabel setStringValue: [NSString stringWithFormat: OS7L(@"0 B / %@ (0 / %lu items)", @"0 B / %@ (0 / %lu items)"),
                                  os7FormatBytes(totalBytes), (unsigned long)totalItems]];
    [NSThread detachNewThreadSelector: @selector(workerMain:) toTarget: self withObject: nil];
}

- (void) onTogglePause: (id)sender
{
    paused = !paused;
    [pauseBtn setTitle: (paused ? OS7L(@"Resume", @"Resume") : OS7L(@"Pause", @"Pause"))];
    if (paused) {
        [detailLabel setStringValue: [NSString stringWithFormat: OS7L(@"Paused — %@ / %@ (%lu / %lu items)", @"Paused — %@ / %@ (%lu / %lu items)"),
                                      os7FormatBytes(copiedBytes), os7FormatBytes(totalBytes),
                                      (unsigned long)copiedItems, (unsigned long)totalItems]];
    } else {
        [self updateProgressUI: nil];
    }
}

- (void) onCancel: (id)sender
{
    cancelled = YES;
    paused = NO;
    [detailLabel setStringValue: OS7L(@"Cancelling...", @"Cancelling...")];
    if (!started) {
        [gOS7PendingCopyJobs removeObjectIdenticalTo: self];
        [gOS7TransferRows removeObjectIdenticalTo: self];
        os7RebuildTransfersLayout();
    }
}

- (void) updateProgressUI: (id)unused
{
    if (cancelled) return;
    double pct = (totalBytes > 0) ? ((double)copiedBytes * 100.0 / (double)totalBytes) : 100.0;
    if (pct > 100.0) pct = 100.0;
    [bar setDoubleValue: pct];
    NSString *pfx = paused ? OS7L(@"Paused — ", @"Paused — ") : @"";
    [detailLabel setStringValue: [NSString stringWithFormat: OS7L(@"%@%@ / %@ (%lu / %lu items)", @"%@%@ / %@ (%lu / %lu items)"),
                                  pfx, os7FormatBytes(copiedBytes), os7FormatBytes(totalBytes),
                                  (unsigned long)copiedItems, (unsigned long)totalItems]];
}

- (void) finishOnMain: (NSNumber *)okNum
{
    if (![okNum boolValue] && errorMessage) {
        NSRunAlertPanel(OS7L(@"File Operation Error", @"File Operation Error"), @"%@", OS7L(@"OK", @"OK"), nil, nil, errorMessage);
    }
    if ([okNum boolValue]) {
        [[NSNotificationCenter defaultCenter] postNotificationName: @"OS7CopyJobFinished" object: dstPath];
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"OS7DesktopReload" object: nil];
    }
    if (notifyTarget && notifySel && [notifyTarget respondsToSelector: notifySel]) {
        [notifyTarget performSelector: notifySel withObject: okNum];
    }
    [gOS7ActiveCopyJobs removeObjectIdenticalTo: self];
    [gOS7TransferRows removeObjectIdenticalTo: self];
    while (gOS7PendingCopyJobs && [gOS7PendingCopyJobs count] > 0 && [gOS7ActiveCopyJobs count] < 2) {
        OS7CopyJob *nextJob = [[gOS7PendingCopyJobs objectAtIndex: 0] retain];
        [gOS7PendingCopyJobs removeObjectAtIndex: 0];
        if (nextJob->cancelled) {
            [gOS7TransferRows removeObjectIdenticalTo: nextJob];
            [nextJob release];
            continue;
        }
        [gOS7ActiveCopyJobs addObject: nextJob];
        [nextJob startWorker];
        [nextJob release];
    }
    os7RebuildTransfersLayout();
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

static NSMutableArray *gOS7UndoStack = nil;

static inline void os7RecordUndoMove(NSString *fromPath, NSString *toPath)
{
    if (!fromPath || !toPath || [fromPath isEqualToString: toPath]) return;
    if (!gOS7UndoStack) gOS7UndoStack = [[NSMutableArray alloc] init];
    [gOS7UndoStack addObject: [NSDictionary dictionaryWithObjectsAndKeys:
        fromPath, @"from", toPath, @"to", nil]];
    if ([gOS7UndoStack count] > 30) [gOS7UndoStack removeObjectAtIndex: 0];
}

static inline BOOL os7PerformUndoLastAction(void)
{
    if (!gOS7UndoStack || [gOS7UndoStack count] == 0) return NO;
    NSDictionary *act = [[[gOS7UndoStack lastObject] retain] autorelease];
    [gOS7UndoStack removeLastObject];
    NSString *fromP = [act objectForKey: @"from"];
    NSString *toP   = [act objectForKey: @"to"];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (toP && fromP && [fm fileExistsAtPath: toP] && ![fm fileExistsAtPath: fromP]) {
        if ([fm movePath: toP toPath: fromP handler: nil]) {
            [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"OS7DesktopReload" object: nil];
            [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"OS7TrashChanged" object: nil];
            return YES;
        }
    }
    return NO;
}

static inline BOOL os7PreflightCheck(NSArray *sources, NSString *dstDir, BOOL isCut)
{
    if (!sources || [sources count] == 0 || !dstDir) return NO;
    const char *dstC = [dstDir UTF8String];
    if (access(dstC, W_OK | X_OK) != 0) {
        NSRunAlertPanel(OS7L(@"Cannot Write to Destination", @"Cannot Write to Destination"),
                        OS7L(@"You do not have write permission for \"%@\".", @"You do not have write permission for \"%@\"."),
                        OS7L(@"OK", @"OK"), nil, nil,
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
            NSRunAlertPanel(OS7L(@"Cannot Read Source", @"Cannot Read Source"),
                            OS7L(@"\"%@\" does not exist or cannot be read.", @"\"%@\" does not exist or cannot be read."),
                            OS7L(@"OK", @"OK"), nil, nil,
                            [src lastPathComponent]);
            return NO;
        }
        if ([dstDir isEqualToString: src] ||
            [dstDir hasPrefix: [src stringByAppendingString: @"/"]]) {
            NSRunAlertPanel(OS7L(@"Invalid Destination", @"Invalid Destination"),
                            OS7L(@"Cannot copy or move \"%@\" into itself or one of its subfolders.", @"Cannot copy or move \"%@\" into itself or one of its subfolders."),
                            OS7L(@"OK", @"OK"), nil, nil, [src lastPathComponent]);
            return NO;
        }
        if (isFat || isExFat) {
            NSString *bn = [src lastPathComponent];
            if ([bn rangeOfCharacterFromSet: badFatChars].location != NSNotFound) {
                NSRunAlertPanel(OS7L(@"Unsupported Filename", @"Unsupported Filename"),
                                OS7L(@"\"%@\" contains characters not allowed on FAT32/exFAT (: * ? \" < > |).", @"\"%@\" contains characters not allowed on FAT32/exFAT (: * ? \" < > |)."),
                                OS7L(@"OK", @"OK"), nil, nil, bn);
                return NO;
            }
        }
        struct stat srcSt;
        BOOL sameDev = (stat(srcC, &srcSt) == 0 && srcSt.st_dev == dstSt.st_dev);
        if (!(isCut && sameDev)) {
            unsigned long long b = 0;
            NSUInteger items = 0;
            [OS7CopyJob measurePath: src bytes: &b items: &items];
            if (isFat && b >= 4ULL * 1024ULL * 1024ULL * 1024ULL) {
                NSRunAlertPanel(OS7L(@"File Too Large for FAT32", @"File Too Large for FAT32"),
                                OS7L(@"\"%@\" exceeds the 4 GB FAT32 single-file limit.", @"\"%@\" exceeds the 4 GB FAT32 single-file limit."),
                                OS7L(@"OK", @"OK"), nil, nil, [src lastPathComponent]);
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
                NSRunAlertPanel(OS7L(@"Not Enough Disk Space", @"Not Enough Disk Space"),
                                OS7L(@"Need %@ (with 5%% margin), but only %@ is available on \"%@\".", @"Need %@ (with 5%% margin), but only %@ is available on \"%@\"."),
                                OS7L(@"OK", @"OK"), nil, nil,
                                os7FormatBytes(req), os7FormatBytes(avail), [dstDir lastPathComponent]);
                return NO;
            }
        }
    }
    return YES;
}

static inline BOOL os7MoveOrCopyExact(NSString *src, NSString *dst, BOOL isCut, BOOL *didCopyOut)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    if (!isCut) {
        if (didCopyOut) *didCopyOut = NO;
        return [OS7CopyJob copyFrom: src to: dst moveAfter: NO target: nil action: NULL];
    }
    struct stat s1, s2;
    BOOL diffDev = NO;
    NSString *dstDir = [dst stringByDeletingLastPathComponent];
    if (stat([src UTF8String], &s1) == 0 && stat([dstDir UTF8String], &s2) == 0) {
        diffDev = (s1.st_dev != s2.st_dev);
    }
    if (didCopyOut) *didCopyOut = diffDev;
    if (diffDev) {
        return [OS7CopyJob copyFrom: src to: dst moveAfter: YES target: nil action: NULL];
    }
    BOOL ok = [fm movePath: src toPath: dst handler: nil];
    if (ok) os7RecordUndoMove(src, dst);
    return ok;
}

static inline OS7ConflictChoice os7ResolveFileConflict(NSString *name, NSString *dstDir, OS7ConflictBatch *batch)
{
    if (batch && batch->hasFileChoice) return batch->fileChoice;
    BOOL applyAll = NO;
    OS7ConflictChoice ch = os7PromptFileConflictEx(name, dstDir, batch ? &applyAll : NULL);
    if (batch && (applyAll || ch == OS7ConflictCancel)) {
        batch->hasFileChoice = YES;
        batch->fileChoice = ch;
        if (ch == OS7ConflictCancel) {
            batch->hasFolderChoice = YES;
            batch->folderChoice = OS7ConflictCancel;
        }
    }
    return ch;
}

static inline OS7ConflictChoice os7ResolveFolderConflict(NSString *name, NSString *dstDir, OS7ConflictBatch *batch)
{
    if (batch && batch->hasFolderChoice) return batch->folderChoice;
    BOOL applyAll = NO;
    OS7ConflictChoice ch = os7PromptFolderConflictEx(name, dstDir, batch ? &applyAll : NULL);
    if (batch && (applyAll || ch == OS7ConflictCancel)) {
        batch->hasFolderChoice = YES;
        batch->folderChoice = ch;
        if (ch == OS7ConflictCancel) {
            batch->hasFileChoice = YES;
            batch->fileChoice = OS7ConflictCancel;
        }
    }
    return ch;
}

static inline BOOL os7MoveOrCopyToQueueEx(NSString *src, NSString *dst, BOOL isCut, BOOL replaceDst, BOOL *didCopyOut, NSMutableArray *taskQueue)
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
        return [OS7CopyJob copyFrom: src to: dst moveAfter: NO target: nil action: NULL];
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
        return [OS7CopyJob copyFrom: src to: dst moveAfter: YES target: nil action: NULL];
    }
    NSString *backupPath = nil;
    struct stat dstSt;
    if (replaceDst && lstat([dst UTF8String], &dstSt) == 0) {
        NSString *bName = [NSString stringWithFormat: @".%@.os7backup_%d", [dst lastPathComponent], (int)getpid()];
        backupPath = [dstDir stringByAppendingPathComponent: bName];
        if (rename([dst UTF8String], [backupPath UTF8String]) != 0) return NO;
    }
    BOOL ok = [fm movePath: src toPath: dst handler: nil];
    if (ok) {
        if (backupPath) [fm removeFileAtPath: backupPath handler: nil];
        os7RecordUndoMove(src, dst);
    } else if (backupPath) {
        rename([backupPath UTF8String], [dst UTF8String]);
    }
    return ok;
}

static inline BOOL os7MoveOrCopyToQueue(NSString *src, NSString *dst, BOOL isCut, BOOL *didCopyOut, NSMutableArray *taskQueue)
{
    return os7MoveOrCopyToQueueEx(src, dst, isCut, NO, didCopyOut, taskQueue);
}

static inline BOOL os7MergeFolderContentsToQueue(NSString *srcDir, NSString *dstDir, BOOL isCut, OS7ConflictBatch *batch, NSMutableArray *taskQueue)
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
                OS7ConflictChoice fch = os7ResolveFolderConflict(child, dstDir, batch);
                if (fch == OS7ConflictCancel) return NO;
                if (fch == OS7ConflictSkip) continue;
                if (fch == OS7ConflictMerge) {
                    if (!os7MergeFolderContentsToQueue(srcChild, dstChild, isCut, batch, taskQueue)) {
                        if (batch && batch->hasFolderChoice && batch->folderChoice == OS7ConflictCancel) return NO;
                        anyOk = NO;
                    }
                } else if (fch == OS7ConflictReplace) {
                    if (!os7MoveOrCopyToQueueEx(srcChild, dstChild, isCut, YES, NULL, taskQueue)) anyOk = NO;
                } else {
                    dstChild = os7UniquePathInDir(dstDir, child);
                    if (!os7MoveOrCopyToQueueEx(srcChild, dstChild, isCut, NO, NULL, taskQueue)) anyOk = NO;
                }
            } else {
                OS7ConflictChoice ch = isSrcDir
                    ? os7ResolveFolderConflict(child, dstDir, batch)
                    : os7ResolveFileConflict(child, dstDir, batch);
                if (ch == OS7ConflictCancel) return NO;
                if (ch == OS7ConflictSkip) continue;
                BOOL rep = (ch == OS7ConflictReplace);
                if (!rep) dstChild = os7UniquePathInDir(dstDir, child);
                if (!os7MoveOrCopyToQueueEx(srcChild, dstChild, isCut, rep, NULL, taskQueue)) anyOk = NO;
            }
        } else {
            if (!os7MoveOrCopyToQueueEx(srcChild, dstChild, isCut, NO, NULL, taskQueue)) anyOk = NO;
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

static inline BOOL os7MergeFolderContentsEx(NSString *srcDir, NSString *dstDir, BOOL isCut, OS7ConflictBatch *batch)
{
    NSMutableArray *q = [NSMutableArray array];
    BOOL ok = os7MergeFolderContentsToQueue(srcDir, dstDir, isCut, batch, q);
    if (!ok && batch && batch->hasFolderChoice && batch->folderChoice == OS7ConflictCancel) return NO;
    if ([q count] > 0) {
        if (![OS7CopyJob copyBatch: q dstDirName: [dstDir lastPathComponent] target: nil action: NULL]) return NO;
    }
    return ok;
}

static inline BOOL os7MergeFolderContents(NSString *srcDir, NSString *dstDir, BOOL isCut)
{
    OS7ConflictBatch batch = { NO, OS7ConflictKeepBoth, NO, OS7ConflictMerge };
    return os7MergeFolderContentsEx(srcDir, dstDir, isCut, &batch);
}

static inline BOOL os7PasteSinglePathEx(NSString *src, NSString *dstDir, BOOL isCut, OS7ConflictBatch *batch)
{
    if (!src || !dstDir) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isSrcDir = NO;
    if (![fm fileExistsAtPath: src isDirectory: &isSrcDir]) return NO;

    NSString *name = [src lastPathComponent];
    NSString *dst = [dstDir stringByAppendingPathComponent: name];

    if ([dst isEqualToString: src]) {
        if (isCut) return NO;
        dst = os7UniquePathInDir(dstDir, name);
    } else {
        BOOL isDstDir = NO;
        if ([fm fileExistsAtPath: dst isDirectory: &isDstDir]) {
            if (isSrcDir && isDstDir) {
                OS7ConflictChoice ch = os7ResolveFolderConflict(name, dstDir, batch);
                if (ch == OS7ConflictSkip || ch == OS7ConflictCancel) return NO;
                if (ch == OS7ConflictMerge) {
                    return os7MergeFolderContentsEx(src, dst, isCut, batch);
                } else if (ch == OS7ConflictReplace) {
                    [fm removeFileAtPath: dst handler: nil];
                } else {
                    dst = os7UniquePathInDir(dstDir, name);
                }
            } else {
                OS7ConflictChoice ch = os7ResolveFileConflict(name, dstDir, batch);
                if (ch == OS7ConflictSkip || ch == OS7ConflictCancel) return NO;
                if (ch == OS7ConflictReplace) {
                    [fm removeFileAtPath: dst handler: nil];
                } else {
                    dst = os7UniquePathInDir(dstDir, name);
                }
            }
        }
    }
    return os7MoveOrCopyExact(src, dst, isCut, NULL);
}

static inline BOOL os7PasteSinglePath(NSString *src, NSString *dstDir, BOOL isCut)
{
    OS7ConflictBatch batch = { NO, OS7ConflictKeepBoth, NO, OS7ConflictMerge };
    return os7PasteSinglePathEx(src, dstDir, isCut, &batch);
}

static inline BOOL os7PastePaths(NSArray *sources, NSString *dstDir, BOOL isCut)
{
    if (!os7PreflightCheck(sources, dstDir, isCut)) return NO;
    OS7ConflictBatch batch = { NO, OS7ConflictKeepBoth, NO, OS7ConflictMerge };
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
            dst = os7UniquePathInDir(dstDir, name);
        } else {
            BOOL isDstDir = NO;
            if ([fm fileExistsAtPath: dst isDirectory: &isDstDir]) {
                if (isSrcDir && isDstDir) {
                    OS7ConflictChoice ch = os7ResolveFolderConflict(name, dstDir, &batch);
                    if (ch == OS7ConflictCancel) return NO;
                    if (ch == OS7ConflictSkip) continue;
                    if (ch == OS7ConflictMerge) {
                        if (os7MergeFolderContentsToQueue(src, dst, isCut, &batch, taskQueue)) anyOk = YES;
                        else if (batch.hasFolderChoice && batch.folderChoice == OS7ConflictCancel) return NO;
                        continue;
                    } else if (ch == OS7ConflictReplace) {
                        if (os7MoveOrCopyToQueueEx(src, dst, isCut, YES, NULL, taskQueue)) anyOk = YES;
                        continue;
                    } else {
                        dst = os7UniquePathInDir(dstDir, name);
                    }
                } else {
                    OS7ConflictChoice ch = os7ResolveFileConflict(name, dstDir, &batch);
                    if (ch == OS7ConflictCancel) return NO;
                    if (ch == OS7ConflictSkip) continue;
                    if (ch == OS7ConflictReplace) {
                        if (os7MoveOrCopyToQueueEx(src, dst, isCut, YES, NULL, taskQueue)) anyOk = YES;
                        continue;
                    } else {
                        dst = os7UniquePathInDir(dstDir, name);
                    }
                }
            }
        }
        if (os7MoveOrCopyToQueue(src, dst, isCut, NULL, taskQueue)) anyOk = YES;
    }
    if ([taskQueue count] > 0) {
        if ([OS7CopyJob copyBatch: taskQueue dstDirName: [dstDir lastPathComponent] target: nil action: NULL]) {
            anyOk = YES;
        }
    }
    return anyOk;
}

static inline BOOL os7TransferToDirEx(NSString *src, NSString *dstDir, BOOL *didCopyOut, OS7ConflictBatch *batch)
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
            dst = os7UniquePathInDir(dstDir, name);
        } else if (isSrcDir && isDstDir) {
            OS7ConflictChoice ch = os7ResolveFolderConflict(name, dstDir, batch);
            if (ch == OS7ConflictSkip) return NO;
            if (ch == OS7ConflictMerge) {
                if (didCopyOut) *didCopyOut = diffDev;
                return os7MergeFolderContentsEx(src, dst, isMove, batch);
            } else if (ch == OS7ConflictReplace) {
                [fm removeFileAtPath: dst handler: nil];
            } else {
                dst = os7UniquePathInDir(dstDir, name);
            }
        } else {
            OS7ConflictChoice ch = os7ResolveFileConflict(name, dstDir, batch);
            if (ch == OS7ConflictSkip) return NO;
            if (ch == OS7ConflictReplace) {
                [fm removeFileAtPath: dst handler: nil];
            } else {
                dst = os7UniquePathInDir(dstDir, name);
            }
        }
    }

    if (didCopyOut) *didCopyOut = diffDev;
    return os7MoveOrCopyExact(src, dst, isMove, NULL);
}

static inline BOOL os7TransferToDir(NSString *src, NSString *dstDir, BOOL *didCopyOut)
{
    OS7ConflictBatch batch = { NO, OS7ConflictKeepBoth, NO, OS7ConflictMerge };
    return os7TransferToDirEx(src, dstDir, didCopyOut, &batch);
}

static inline BOOL os7TransferPathsToDirWithMode(NSArray *sources, NSString *dstDir, OS7TransferMode mode, BOOL *didCopyOut)
{
    if (!sources || [sources count] == 0 || !dstDir) return NO;
    if (mode == OS7TransferSymlink) {
        BOOL anyOk = NO;
        NSUInteger i;
        for (i = 0; i < [sources count]; i++) {
            NSString *src = [sources objectAtIndex: i];
            NSString *dst = [dstDir stringByAppendingPathComponent: [src lastPathComponent]];
            if ([dst isEqualToString: src]) continue;
            if ([[NSFileManager defaultManager] fileExistsAtPath: dst]) dst = os7UniquePathInDir(dstDir, [src lastPathComponent]);
            if (symlink([src UTF8String], [dst UTF8String]) == 0) anyOk = YES;
        }
        if (didCopyOut) *didCopyOut = NO;
        return anyOk;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    OS7ConflictBatch batch = { NO, OS7ConflictKeepBoth, NO, OS7ConflictMerge };
    NSMutableArray *taskQueue = [NSMutableArray array];
    BOOL anyOk = NO;
    BOOL anyCopyOut = (mode == OS7TransferForceCopy);
    NSUInteger i;
    for (i = 0; i < [sources count]; i++) {
        NSString *src = [sources objectAtIndex: i];
        NSString *name = [src lastPathComponent];
        NSString *dst = [dstDir stringByAppendingPathComponent: name];
        if ([dst isEqualToString: src]) {
            if (mode == OS7TransferForceCopy) dst = os7UniquePathInDir(dstDir, name);
            else continue;
        }

        struct stat s1, s2;
        BOOL diffDev = NO;
        if (lstat([src UTF8String], &s1) == 0 && stat([dstDir UTF8String], &s2) == 0) {
            diffDev = (s1.st_dev != s2.st_dev);
        }
        BOOL isMove = (mode == OS7TransferForceCopy) ? NO : !diffDev;
        if (diffDev) anyCopyOut = YES;

        BOOL isSrcDir = NO;
        BOOL isDstDir = NO;
        [fm fileExistsAtPath: src isDirectory: &isSrcDir];
        if ([fm fileExistsAtPath: dst isDirectory: &isDstDir]) {
            BOOL isTrash = [dstDir hasSuffix: @"Trash/files"];
            if (isTrash) {
                dst = os7UniquePathInDir(dstDir, name);
            } else if (isSrcDir && isDstDir) {
                OS7ConflictChoice ch = os7ResolveFolderConflict(name, dstDir, &batch);
                if (ch == OS7ConflictCancel) return NO;
                if (ch == OS7ConflictSkip) continue;
                if (ch == OS7ConflictMerge) {
                    if (os7MergeFolderContentsToQueue(src, dst, isMove, &batch, taskQueue)) anyOk = YES;
                    else if (batch.hasFolderChoice && batch.folderChoice == OS7ConflictCancel) return NO;
                    continue;
                } else if (ch == OS7ConflictReplace) {
                    if (os7MoveOrCopyToQueueEx(src, dst, isMove, YES, NULL, taskQueue)) anyOk = YES;
                    continue;
                } else {
                    dst = os7UniquePathInDir(dstDir, name);
                }
            } else {
                OS7ConflictChoice ch = os7ResolveFileConflict(name, dstDir, &batch);
                if (ch == OS7ConflictCancel) return NO;
                if (ch == OS7ConflictSkip) continue;
                if (ch == OS7ConflictReplace) {
                    if (os7MoveOrCopyToQueueEx(src, dst, isMove, YES, NULL, taskQueue)) anyOk = YES;
                    continue;
                } else {
                    dst = os7UniquePathInDir(dstDir, name);
                }
            }
        }
        if (os7MoveOrCopyToQueue(src, dst, isMove, NULL, taskQueue)) anyOk = YES;
    }
    if ([taskQueue count] > 0) {
        if ([OS7CopyJob copyBatch: taskQueue dstDirName: [dstDir lastPathComponent] target: nil action: NULL]) {
            anyOk = YES;
        }
    }
    if (didCopyOut) *didCopyOut = anyCopyOut;
    return anyOk;
}

static inline BOOL os7DuplicatePath(NSString *src)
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
    return [OS7CopyJob copyFrom: src to: dst moveAfter: NO target: nil action: NULL];
}

static inline BOOL os7CompressPath(NSString *src)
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

static inline BOOL os7MoveToTrash(NSString *src)
{
    if (!src) return NO;
    if (os7IsProtectedPath(src)) {
        NSRunAlertPanel(OS7L(@"Protected System Item", @"Protected System Item"),
                        OS7L(@"\"%@\" is a protected system directory and cannot be moved to Trash.", @"\"%@\" is a protected system directory and cannot be moved to Trash."),
                        OS7L(@"OK", @"OK"), nil, nil, src);
        return NO;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *trashDir = nil;
    NSString *infoDir = nil;
    os7TrashDirsForSourcePath(src, &trashDir, &infoDir);
    [fm createDirectoryAtPath: trashDir withIntermediateDirectories: YES attributes: nil error: NULL];
    [fm createDirectoryAtPath: infoDir  withIntermediateDirectories: YES attributes: nil error: NULL];

    NSString *name = [src lastPathComponent];
    NSString *dst = os7UniquePathInDir(trashDir, name);
    NSString *dstName = [dst lastPathComponent];

    if (!os7MoveOrCopyExact(src, dst, YES, NULL)) return NO;

    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    [df setDateFormat: @"yyyy-MM-dd'T'HH:mm:ss"];
    NSString *infoStr = [NSString stringWithFormat: @"[Trash Info]\nPath=%@\nDeletionDate=%@\n",
                         src, [df stringFromDate: [NSDate date]]];
    NSString *infoPath = [infoDir stringByAppendingPathComponent: [dstName stringByAppendingString: @".trashinfo"]];
    [infoStr writeToFile: infoPath atomically: YES encoding: NSUTF8StringEncoding error: nil];
    [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"OS7TrashChanged" object: nil];
    return YES;
}

static inline BOOL os7TransferToDirWithMode(NSString *src, NSString *dstDir, OS7TransferMode mode, BOOL *didCopyOut)
{
    if (!src || !dstDir) return NO;
    if (mode == OS7TransferDefault) {
        return os7TransferToDir(src, dstDir, didCopyOut);
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *name = [src lastPathComponent];
    NSString *dst = [dstDir stringByAppendingPathComponent: name];
    if ([dst isEqualToString: src] && mode == OS7TransferForceCopy) {
        dst = os7UniquePathInDir(dstDir, name);
    } else if ([dst isEqualToString: src]) {
        return NO;
    }

    if (mode == OS7TransferSymlink) {
        if ([fm fileExistsAtPath: dst]) {
            dst = os7UniquePathInDir(dstDir, name);
        }
        if (didCopyOut) *didCopyOut = NO;
        return (symlink([src UTF8String], [dst UTF8String]) == 0);
    }

    /* OS7TransferForceCopy */
    OS7ConflictBatch batch = { NO, OS7ConflictKeepBoth, NO, OS7ConflictMerge };
    BOOL isSrcDir = NO;
    BOOL isDstDir = NO;
    [fm fileExistsAtPath: src isDirectory: &isSrcDir];
    if ([fm fileExistsAtPath: dst isDirectory: &isDstDir]) {
        if (isSrcDir && isDstDir) {
            OS7ConflictChoice ch = os7ResolveFolderConflict(name, dstDir, &batch);
            if (ch == OS7ConflictSkip) return NO;
            if (ch == OS7ConflictMerge) {
                if (didCopyOut) *didCopyOut = NO;
                return os7MergeFolderContentsEx(src, dst, NO, &batch);
            } else if (ch == OS7ConflictReplace) {
                [fm removeFileAtPath: dst handler: nil];
            } else {
                dst = os7UniquePathInDir(dstDir, name);
            }
        } else {
            OS7ConflictChoice ch = os7ResolveFileConflict(name, dstDir, &batch);
            if (ch == OS7ConflictSkip) return NO;
            if (ch == OS7ConflictReplace) {
                [fm removeFileAtPath: dst handler: nil];
            } else {
                dst = os7UniquePathInDir(dstDir, name);
            }
        }
    }
    if (didCopyOut) *didCopyOut = YES;
    return os7MoveOrCopyExact(src, dst, NO, NULL);
}

static inline NSString *os7RenamePath(NSString *oldPath, NSString *newName)
{
    if (!oldPath || !newName) return nil;
    NSString *trimmed = [newName stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([trimmed length] == 0 || [trimmed isEqualToString: @"."] || [trimmed isEqualToString: @".."] ||
        [trimmed rangeOfString: @"/"].location != NSNotFound) {
        NSRunAlertPanel(OS7L(@"Invalid Name", @"Invalid Name"),
                        OS7L(@"\"%@\" is not a valid file or folder name.", @"\"%@\" is not a valid file or folder name."),
                        OS7L(@"OK", @"OK"), nil, nil, newName);
        return nil;
    }
    if (os7IsProtectedPath(oldPath)) {
        NSRunAlertPanel(OS7L(@"Protected System Item", @"Protected System Item"),
                        OS7L(@"\"%@\" is a protected system directory and cannot be renamed.", @"\"%@\" is a protected system directory and cannot be renamed."),
                        OS7L(@"OK", @"OK"), nil, nil, oldPath);
        return nil;
    }
    NSString *oldName = [oldPath lastPathComponent];
    if ([trimmed isEqualToString: oldName]) return oldPath;

    NSString *dir = [oldPath stringByDeletingLastPathComponent];
    NSString *newPath = [dir stringByAppendingPathComponent: trimmed];
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath: newPath]) {
        NSRunAlertPanel(OS7L(@"Name Already Exists", @"Name Already Exists"),
                        OS7L(@"An item named \"%@\" already exists in this folder.", @"An item named \"%@\" already exists in this folder."),
                        OS7L(@"OK", @"OK"), nil, nil, trimmed);
        return nil;
    }
    if (rename([oldPath UTF8String], [newPath UTF8String]) == 0) {
        os7RecordUndoMove(oldPath, newPath);
        return newPath;
    }
    if ([fm movePath: oldPath toPath: newPath handler: nil]) {
        os7RecordUndoMove(oldPath, newPath);
        return newPath;
    }
    NSRunAlertPanel(OS7L(@"Rename Failed", @"Rename Failed"),
                    OS7L(@"Could not rename \"%@\".", @"Could not rename \"%@\"."),
                    OS7L(@"OK", @"OK"), nil, nil, oldName);
    return nil;
}

static inline BOOL os7DeleteTreeForce(NSString *path)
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
        os7DeleteTreeForce(sub);
    }
    if (rmdir(cpath) == 0) return YES;
    chmod(cpath, 0700);
    return (rmdir(cpath) == 0);
}

static inline BOOL os7PermanentDeletePaths(NSArray *paths)
{
    if (!paths || [paths count] == 0) return NO;
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        NSString *p = [paths objectAtIndex: i];
        if (os7IsProtectedPath(p)) {
            NSRunAlertPanel(OS7L(@"Protected System Item", @"Protected System Item"),
                            OS7L(@"\"%@\" is a protected system directory and cannot be deleted.", @"\"%@\" is a protected system directory and cannot be deleted."),
                            OS7L(@"OK", @"OK"), nil, nil, p);
            return NO;
        }
    }
    NSString *msg = ([paths count] == 1)
        ? [NSString stringWithFormat: OS7L(@"Are you sure you want to permanently delete \"%@\"? This cannot be undone.", @"Are you sure you want to permanently delete \"%@\"? This cannot be undone."),
           [[paths objectAtIndex: 0] lastPathComponent]]
        : [NSString stringWithFormat: OS7L(@"Are you sure you want to permanently delete %lu items? This cannot be undone.", @"Are you sure you want to permanently delete %lu items? This cannot be undone."),
           (unsigned long)[paths count]];
    NSInteger res = NSRunAlertPanel(OS7L(@"Delete Permanently", @"Delete Permanently"), @"%@",
                                    OS7L(@"Delete Permanently", @"Delete Permanently"),
                                    OS7L(@"Cancel", @"Cancel"), nil, msg);
    if (res != NSAlertDefaultReturn) return NO;

    BOOL anyOk = NO;
    for (i = 0; i < [paths count]; i++) {
        if (os7DeleteTreeForce([paths objectAtIndex: i])) anyOk = YES;
    }
    if (anyOk) {
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"OS7DesktopReload" object: nil];
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"OS7TrashChanged" object: nil];
    }
    return anyOk;
}

static inline BOOL os7SetPathPermissions(NSString *path, mode_t mode, BOOL recursive)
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
        return (os7RunPrivileged(cmd) == 0);
    }
    return NO;
}

#endif /* OS7FILEOPS_H */
