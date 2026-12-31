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

typedef enum {
    PuntaHandoffPrimaryAcquired = 0,
    PuntaHandoffQueuedAndNotified = 1,
    PuntaHandoffQueuedOnly = 2,
    PuntaHandoffNotifyOnly = 3,
    PuntaHandoffFailed = 4,
    PuntaHandoffLockError = 5
} PuntaHandoffResult;

static inline NSMutableDictionary *_puntaHeldLockFds(void)
{
    static NSMutableDictionary *gHeld = nil;
    if (!gHeld) gHeld = [[NSMutableDictionary alloc] init];
    return gHeld;
}

static inline NSMutableSet *_puntaStuckHandoffKeySet(void)
{
    static NSMutableSet *gKeys = nil;
    if (!gKeys) gKeys = [[NSMutableSet alloc] init];
    return gKeys;
}

/* Exposed for automated regression testing of SYS-19 (must remain 0 for normal drained requests). */
static inline NSUInteger puntaDebugStuckHandoffKeyCount(void)
{
    return [_puntaStuckHandoffKeySet() count];
}

static inline NSArray *_puntaStuckLedgerPaths(NSString *appId)
{
    NSString *fn = [NSString stringWithFormat: @"handoff_consumed_%@.plist", appId];
    NSMutableArray *paths = [NSMutableArray array];
    NSString *rtDir = puntaRuntimeDir();
    if (rtDir) {
        [paths addObject: [rtDir stringByAppendingPathComponent: fn]];
    }
    NSString *cacheDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Library/Caches/PuntaOS"];
    [paths addObject: [cacheDir stringByAppendingPathComponent: fn]];
    return paths;
}

static inline NSMutableSet *_puntaLoadStuckLedger(NSString *appId, BOOL *outAllReadable)
{
    if (outAllReadable) *outAllReadable = YES;
    NSMutableSet *loaded = [NSMutableSet set];
    NSArray *paths = _puntaStuckLedgerPaths(appId);
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        NSString *p = [paths objectAtIndex: i];
        if (access([p UTF8String], F_OK) != 0) continue;
        NSArray *arr = [NSArray arrayWithContentsOfFile: p];
        if ([arr isKindOfClass: [NSArray class]]) {
            [loaded addObjectsFromArray: arr];
        } else {
            /* Existing ledger temporarily unreadable: do NOT mark loaded (P46-07) */
            if (outAllReadable) *outAllReadable = NO;
        }
    }
    return loaded;
}

static inline void _puntaSaveStuckLedger(NSString *appId, NSSet *keys)
{
    NSArray *paths = _puntaStuckLedgerPaths(appId);
    NSUInteger i;
    if (!keys || [keys count] == 0) {
        for (i = 0; i < [paths count]; i++) {
            unlink([[paths objectAtIndex: i] UTF8String]);
        }
        return;
    }
    NSArray *arr = [keys allObjects];
    BOOL saved = NO;
    for (i = 0; i < [paths count]; i++) {
        NSString *p = [paths objectAtIndex: i];
        NSString *dir = [p stringByDeletingLastPathComponent];
        [[NSFileManager defaultManager] createDirectoryAtPath: dir
                                  withIntermediateDirectories: YES
                                                   attributes: nil
                                                        error: NULL];
        if ([arr writeToFile: p atomically: YES]) {
            saved = YES;
        }
    }
    if (!saved) {
        puntaLog(appId, @"WARNING: Could not persist stuck handoff ledger for restart dedup");
    }
}

static inline NSMutableArray *_puntaProcessedHandoffReqOrder(NSString *appId)
{
    static NSMutableDictionary *gOrders = nil;
    if (!gOrders) gOrders = [[NSMutableDictionary alloc] init];
    NSMutableArray *arr = [gOrders objectForKey: appId];
    if (!arr) {
        arr = [NSMutableArray array];
        [gOrders setObject: arr forKey: appId];
    }
    return arr;
}

static inline NSMutableSet *_puntaProcessedHandoffReqIds(NSString *appId)
{
    static NSMutableDictionary *gSets = nil;
    if (!gSets) gSets = [[NSMutableDictionary alloc] init];
    NSMutableSet *s = [gSets objectForKey: appId];
    if (!s) {
        s = [NSMutableSet set];
        [gSets setObject: s forKey: appId];
    }
    return s;
}

static inline void _puntaRecordProcessedHandoffReqId(NSString *appId, NSString *reqId)
{
    if (!appId || !reqId || [reqId length] == 0) return;
    NSMutableSet *s = _puntaProcessedHandoffReqIds(appId);
    if ([s containsObject: reqId]) return;
    NSMutableArray *ord = _puntaProcessedHandoffReqOrder(appId);
    [s addObject: reqId];
    [ord addObject: reqId];
    while ([ord count] > 512) {
        NSString *old = [ord objectAtIndex: 0];
        [s removeObject: old];
        [ord removeObjectAtIndex: 0];
    }
}

static inline void puntaPostHandoffAck(NSString *appId, NSString *reqId, BOOL accepted)
{
    if (!reqId || [reqId length] == 0) return;
    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
        reqId, @"reqId",
        (appId ?: @""), @"appId",
        [NSNumber numberWithBool: accepted], @"accepted",
        [NSNumber numberWithInt: (int)getpid()], @"pid",
        nil];
    NSString *rtDir = puntaRuntimeDir();
    if (rtDir) {
        NSString *ackPath = [rtDir stringByAppendingPathComponent:
                             [NSString stringWithFormat: @"handoff_ack_%@", reqId]];
        [info writeToFile: ackPath atomically: YES];
    }
    @try {
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaHandoffAck"
                          object: reqId
                        userInfo: info
              deliverImmediately: YES];
    } @catch (NSException *ex) {
        (void)ex;
    }
}

@interface PuntaHandoffAckWaiter : NSObject
{
    NSString *_reqId;
    BOOL _gotAck;
    BOOL _accepted;
}
- (id) initWithReqId: (NSString *)reqId;
- (BOOL) gotAck;
- (BOOL) accepted;
- (void) onAck: (NSNotification *)n;
@end

@implementation PuntaHandoffAckWaiter
- (id) initWithReqId: (NSString *)reqId
{
    self = [super init];
    if (self) _reqId = [reqId copy];
    return self;
}
- (void) dealloc
{
    [_reqId release];
    [super dealloc];
}
- (BOOL) gotAck { return _gotAck; }
- (BOOL) accepted { return _accepted; }
- (void) onAck: (NSNotification *)n
{
    NSDictionary *ui = [n userInfo];
    NSString *rid = ui ? [ui objectForKey: @"reqId"] : [n object];
    if (!rid || !_reqId || ![rid isEqualToString: _reqId]) return;
    _gotAck = YES;
    _accepted = ui ? [[ui objectForKey: @"accepted"] boolValue] : YES;
}
@end

/* Drain any queued single-instance handoff requests written while the primary
 * process was starting up or busy. Returns dicts @{ @"reqId": ..., @"payload": ... } in FIFO order.
 * P45-10 / P46-07 / P47-06 (SYS-19..20, SYS-24..25, SYS-28):
 * - Successfully unlinked/renamed entries are NOT retained in the stuck ledger.
 * - ONLY entries where both unlink() and rename() failed are persisted across restarts.
 * - Failed directory listings or per-file lstat errors (errno != ENOENT) NEVER prune existing stuck keys. */
static inline NSArray *puntaDrainSingleInstanceRequests(NSString *appId)
{
    if (!appId || [appId length] == 0) return [NSArray array];
    NSMutableSet *stuckKeys = _puntaStuckHandoffKeySet();
    static NSMutableSet *gLoadedApps = nil;
    if (!gLoadedApps) gLoadedApps = [[NSMutableSet alloc] init];
    if (![gLoadedApps containsObject: appId]) {
        BOOL allReadable = YES;
        [stuckKeys unionSet: _puntaLoadStuckLedger(appId, &allReadable)];
        if (allReadable) [gLoadedApps addObject: appId];
    }

    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir) return [NSArray array];
    NSString *qDir = [rtDir stringByAppendingPathComponent:
        [NSString stringWithFormat: @"handoff_%@", appId]];

    /* Use POSIX opendir/readdir to distinguish ENOENT from temporary read errors (P46-07 / SYS-24) */
    DIR *dp = opendir([qDir UTF8String]);
    BOOL scanComplete = NO;
    NSMutableArray *reqNames = [NSMutableArray array];
    if (!dp) {
        if (errno == ENOENT) {
            scanComplete = YES;
        } else {
            puntaLog(appId, @"WARNING: handoff queue opendir failed (%s); preserving stuck ledger", strerror(errno));
            return [NSArray array];
        }
    } else {
        struct dirent *de;
        errno = 0;
        while ((de = readdir(dp)) != NULL) {
            if (de->d_name[0] == '.') continue;
            NSString *fn = [NSString stringWithUTF8String: de->d_name];
            if (fn && [fn hasSuffix: @".req"]) {
                [reqNames addObject: fn];
            }
            errno = 0;
        }
        int rdErr = errno;
        closedir(dp);
        if (rdErr == 0) {
            scanComplete = YES;
        } else {
            puntaLog(appId, @"WARNING: handoff queue readdir failed (%s); skipping ledger prune", strerror(rdErr));
        }
    }

    /* Build prefix filter for this app so pruning doesn't touch other appIds in the same process */
    NSString *appPrefix = [appId stringByAppendingString: @"|"];
    NSMutableSet *presentKeys = [NSMutableSet set];
    NSMutableSet *unstatableSuffixes = [NSMutableSet set];
    NSMutableArray *out = [NSMutableArray array];
    BOOL ledgerDirty = NO;

    NSArray *sorted = [reqNames sortedArrayUsingSelector: @selector(compare:)];
    NSUInteger i;
    for (i = 0; i < [sorted count]; i++) {
        NSString *fn = [sorted objectAtIndex: i];
        NSString *fp = [qDir stringByAppendingPathComponent: fn];
        const char *fpc = [fp UTF8String];
        struct stat st;
        if (lstat(fpc, &st) != 0) {
            if (errno != ENOENT) {
                /* File may still exist on disk — preserve any stuck ledger key ending in ":<fn>" (P46-07 / SYS-25) */
                [unstatableSuffixes addObject: [@":" stringByAppendingString: fn]];
            }
            continue;
        }
        NSString *ckey = [NSString stringWithFormat: @"%@%llu:%lld:%@",
                          appPrefix, (unsigned long long)st.st_ino, (long long)st.st_mtime, fn];
        [presentKeys addObject: ckey];
        if ([stuckKeys containsObject: ckey]) {
            if (unlink(fpc) == 0) {
                [stuckKeys removeObject: ckey];
                [presentKeys removeObject: ckey];
                ledgerDirty = YES;
            }
            continue;
        }

        NSData *rawData = [NSData dataWithContentsOfFile: fp];
        if (rawData == nil) {
            NSString *badPath = [fp stringByAppendingString: @".bad"];
            if (rename(fpc, [badPath UTF8String]) != 0) {
                int rerr = errno;
                if (unlink(fpc) != 0) {
                    puntaLog(appId, @"Single-instance handoff unreadable and rename/unlink failed (%s): %@",
                             strerror(rerr), fn);
                    [stuckKeys addObject: ckey];
                    ledgerDirty = YES;
                }
            } else {
                puntaLog(appId, @"Single-instance handoff unreadable, moved to %@", [badPath lastPathComponent]);
            }
            continue;
        }
        NSString *content = ([rawData length] == 0)
            ? @""
            : [[[NSString alloc] initWithData: rawData encoding: NSUTF8StringEncoding] autorelease];
        if (content == nil) {
            NSString *badPath = [fp stringByAppendingString: @".bad"];
            if (rename(fpc, [badPath UTF8String]) != 0) {
                int rerr = errno;
                if (unlink(fpc) != 0) {
                    puntaLog(appId, @"Single-instance handoff invalid UTF-8 (%lu bytes) and rename/unlink failed (%s): %@",
                             (unsigned long)[rawData length], strerror(rerr), fn);
                    [stuckKeys addObject: ckey];
                    ledgerDirty = YES;
                }
            } else {
                puntaLog(appId, @"Single-instance handoff invalid UTF-8 (%lu bytes), moved to %@",
                         (unsigned long)[rawData length], [badPath lastPathComponent]);
            }
            continue;
        }
        if (unlink(fpc) != 0) {
            int uerr = errno;
            NSString *donePath = [fp stringByAppendingString: @".done"];
            if (rename(fpc, [donePath UTF8String]) != 0) {
                puntaLog(appId, @"ERROR: Single-instance handoff unlink failed (%s) and rename failed (%s): %@",
                         strerror(uerr), strerror(errno), fn);
                [stuckKeys addObject: ckey];
                ledgerDirty = YES;
            } else {
                puntaLog(appId, @"ERROR: Single-instance handoff unlink failed (%s), moved to %@",
                         strerror(uerr), [donePath lastPathComponent]);
            }
        }
        NSString *reqId = [fn stringByDeletingPathExtension];
        _puntaRecordProcessedHandoffReqId(appId, reqId);
        [out addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                         reqId, @"reqId",
                         content, @"payload",
                         nil]];
    }

    /* Prune stale keys ONLY when directory scan completed cleanly and entry is not unstatable (P46-07) */
    if (scanComplete) {
        NSArray *existingKeys = [stuckKeys allObjects];
        for (i = 0; i < [existingKeys count]; i++) {
            NSString *k = [existingKeys objectAtIndex: i];
            if (![k hasPrefix: appPrefix] || [presentKeys containsObject: k]) continue;
            BOOL protectedByUnstatable = NO;
            NSEnumerator *sen = [unstatableSuffixes objectEnumerator];
            NSString *suf;
            while ((suf = [sen nextObject]) != nil) {
                if ([k hasSuffix: suf]) { protectedByUnstatable = YES; break; }
            }
            if (!protectedByUnstatable) {
                [stuckKeys removeObject: k];
                ledgerDirty = YES;
            }
        }
    }
    if (ledgerDirty) {
        NSMutableSet *appOnly = [NSMutableSet set];
        NSArray *curAll = [stuckKeys allObjects];
        for (i = 0; i < [curAll count]; i++) {
            NSString *k = [curAll objectAtIndex: i];
            if ([k hasPrefix: appPrefix]) [appOnly addObject: k];
        }
        _puntaSaveStuckLedger(appId, appOnly);
    }
    return out;
}

static inline NSArray *puntaDrainSingleInstancePayloads(NSString *appId)
{
    NSArray *reqs = puntaDrainSingleInstanceRequests(appId);
    NSMutableArray *payloads = [NSMutableArray arrayWithCapacity: [reqs count]];
    NSUInteger i;
    for (i = 0; i < [reqs count]; i++) {
        NSString *p = [[reqs objectAtIndex: i] objectForKey: @"payload"];
        if (p) [payloads addObject: p];
    }
    return payloads;
}

/* Atomically drain queued requests AND include the notifying request if its reqId has NOT yet been
 * processed (P47-06 / SYS-28). When an unqueued notification payload is returned, *outUnqueuedReqId
 * receives its reqId so the caller sends puntaPostHandoffAck after handling it. */
static inline NSArray *puntaDrainAndConsumeHandoffNotification(NSString *appId,
                                                               NSNotification *notif,
                                                               NSString **outUnqueuedReqId)
{
    if (outUnqueuedReqId) *outUnqueuedReqId = nil;
    NSMutableArray *result = [NSMutableArray array];
    NSArray *reqs = puntaDrainSingleInstanceRequests(appId);
    NSUInteger i;
    for (i = 0; i < [reqs count]; i++) {
        NSString *p = [[reqs objectAtIndex: i] objectForKey: @"payload"];
        if (p) [result addObject: p];
    }
    if (!notif) return result;

    NSDictionary *ui = [notif userInfo];
    NSString *notifReqId = [ui isKindOfClass: [NSDictionary class]] ? [ui objectForKey: @"reqId"] : nil;
    NSString *notifPayload = [[notif object] isKindOfClass: [NSString class]] ? (NSString *)[notif object] : nil;
    if (!notifPayload && [ui isKindOfClass: [NSDictionary class]]) {
        id p = [ui objectForKey: @"payload"];
        if ([p isKindOfClass: [NSString class]]) notifPayload = (NSString *)p;
    }
    if (notifReqId && [notifReqId length] > 0) {
        if ([_puntaProcessedHandoffReqIds(appId) containsObject: notifReqId]) {
            puntaPostHandoffAck(appId, notifReqId, YES);
            return result;
        }
        _puntaRecordProcessedHandoffReqId(appId, notifReqId);
        if (notifPayload != nil) {
            [result addObject: notifPayload];
            if (outUnqueuedReqId) *outUnqueuedReqId = notifReqId;
        } else {
            puntaPostHandoffAck(appId, notifReqId, NO);
        }
        return result;
    }
    /* Legacy notification without reqId: only use fallback when disk queue was empty */
    if ([result count] == 0 && notifPayload != nil) {
        [result addObject: notifPayload];
    }
    return result;
}

static inline int _puntaTryAcquireLockFd(NSString *appId, BOOL *outContended)
{
    if (outContended) *outContended = NO;
    NSNumber *held = [_puntaHeldLockFds() objectForKey: appId];
    if (held) return [held intValue];

    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir) {
        puntaLog(appId, @"ERROR: No valid runtime directory available for single-instance lock");
        return -1;
    }
    NSString *lockPath = [rtDir stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%@.lock", appId]];
    int fd = open([lockPath UTF8String], O_CREAT | O_RDWR | O_CLOEXEC, 0600);
    if (fd < 0) {
        puntaLog(appId, @"ERROR: Failed to open single-instance lock %@: %s", lockPath, strerror(errno));
        return -1;
    }
    int rc;
    do {
        rc = flock(fd, LOCK_EX | LOCK_NB);
    } while (rc != 0 && errno == EINTR);
    if (rc == 0) {
        [_puntaHeldLockFds() setObject: [NSNumber numberWithInt: fd] forKey: appId];
        return fd;
    }
    int ferr = errno;
    close(fd);
    if (ferr == EWOULDBLOCK || ferr == EAGAIN) {
        if (outContended) *outContended = YES;
    } else {
        puntaLog(appId, @"ERROR: flock failed on single-instance lock %@: %s", lockPath, strerror(ferr));
    }
    return -1;
}

static inline PuntaHandoffResult _puntaEnqueueAndNotifyPayload(NSString *appId, NSString *notifName, NSString *payload)
{
    NSString *safePayload = payload ? payload : @"";
    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir) return PuntaHandoffFailed;
    NSString *qDir = [rtDir stringByAppendingPathComponent:
        [NSString stringWithFormat: @"handoff_%@", appId]];
    mkdir([qDir UTF8String], 0700);
    struct timespec ts;
    memset(&ts, 0, sizeof(ts));
    clock_gettime(CLOCK_REALTIME, &ts);
    static unsigned long gHandoffSeq = 0;
    gHandoffSeq++;
    NSString *baseName = [NSString stringWithFormat: @"%012ld_%09ld_%lu_%d",
                          (long)ts.tv_sec, (long)ts.tv_nsec, gHandoffSeq, (int)getpid()];
    NSString *tmpPath = [qDir stringByAppendingPathComponent: [baseName stringByAppendingString: @".tmp"]];
    NSString *reqPath = [qDir stringByAppendingPathComponent: [baseName stringByAppendingString: @".req"]];
    BOOL queuedOk = NO;
    NSError *writeErr = nil;
    if ([safePayload writeToFile: tmpPath atomically: NO encoding: NSUTF8StringEncoding error: &writeErr]) {
        if (rename([tmpPath UTF8String], [reqPath UTF8String]) == 0) {
            queuedOk = YES;
        } else {
            int rerr = errno;
            unlink([tmpPath UTF8String]);
            puntaLog(appId, @"Single-instance handoff rename failed: %s", strerror(rerr));
        }
    } else {
        puntaLog(appId, @"Single-instance handoff write failed: %@", writeErr);
    }

    BOOL notifiedOk = NO;
    BOOL notifyAcked = NO;
    if (notifName && [notifName length] > 0) {
        NSDictionary *uinfo = [NSDictionary dictionaryWithObjectsAndKeys:
            baseName, @"reqId",
            safePayload, @"payload",
            [NSNumber numberWithBool: queuedOk], @"queued",
            (appId ?: @""), @"appId",
            nil];
        PuntaHandoffAckWaiter *waiter = nil;
        if (!queuedOk) {
            waiter = [[[PuntaHandoffAckWaiter alloc] initWithReqId: baseName] autorelease];
            [[NSDistributedNotificationCenter defaultCenter]
                addObserver: waiter
                   selector: @selector(onAck:)
                       name: @"PuntaHandoffAck"
                     object: baseName];
        }
        @try {
            [[NSDistributedNotificationCenter defaultCenter]
                postNotificationName: notifName
                              object: safePayload
                            userInfo: uinfo
                  deliverImmediately: YES];
            if (queuedOk) {
                [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.08]];
                notifiedOk = YES;
            } else {
                NSString *ackPath = [rtDir stringByAppendingPathComponent:
                                     [NSString stringWithFormat: @"handoff_ack_%@", baseName]];
                NSTimeInterval deadline = [NSDate timeIntervalSinceReferenceDate] + 0.45;
                while ([NSDate timeIntervalSinceReferenceDate] < deadline) {
                    if ([waiter gotAck]) {
                        notifyAcked = [waiter accepted];
                        break;
                    }
                    NSDictionary *ackD = [NSDictionary dictionaryWithContentsOfFile: ackPath];
                    if (ackD && [[ackD objectForKey: @"reqId"] isEqualToString: baseName]) {
                        notifyAcked = [[ackD objectForKey: @"accepted"] boolValue];
                        unlink([ackPath UTF8String]);
                        break;
                    }
                    [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.01]];
                }
                unlink([ackPath UTF8String]);
                notifiedOk = notifyAcked;
            }
        } @catch (NSException *ex) {
            puntaLog(appId, @"Single-instance handoff notification failed: %@", ex);
        }
        if (waiter) {
            [[NSDistributedNotificationCenter defaultCenter] removeObserver: waiter];
        }
    }

    if (queuedOk && notifiedOk) return PuntaHandoffQueuedAndNotified;
    if (queuedOk) return PuntaHandoffQueuedOnly;
    if (notifyAcked) {
        puntaLog(appId, @"WARNING: Single-instance handoff queue failed; delivery confirmed via receiver ACK");
        return PuntaHandoffNotifyOnly;
    }
    puntaLog(appId, @"ERROR: Single-instance handoff failed completely (queue failed and no receiver ACK) for payload %@", safePayload);
    return PuntaHandoffFailed;
}

/* Single-instance lock returning explicit handoff status (P45-09 / SYS-17).
 * NEVER treats open()/unexpected flock() failures as primary acquisition. */
static inline PuntaHandoffResult puntaAcquireSingleInstanceEx(NSString *appId, NSString *notifName, NSString *payload)
{
    if (!appId || [appId length] == 0) return PuntaHandoffLockError;
    BOOL contended = NO;
    int fd = _puntaTryAcquireLockFd(appId, &contended);
    if (fd >= 0) {
        return PuntaHandoffPrimaryAcquired;
    }
    if (!contended) {
        return PuntaHandoffLockError;
    }
    return _puntaEnqueueAndNotifyPayload(appId, notifName, payload);
}

/* Batch single-instance acquisition with automatic mid-batch primary takeover (P45-09 / P46-06 / SYS-18, SYS-23).
 * Tracks any previously failed items separately so taking over as primary opens failed items + undelivered tail,
 * without re-opening items already queued successfully to the previous primary. */
static inline PuntaHandoffResult puntaAcquireSingleInstanceBatchEx(NSString *appId,
                                                                  NSString *notifName,
                                                                  NSArray *payloads,
                                                                  NSArray **outLocalPayloads)
{
    if (outLocalPayloads) *outLocalPayloads = [NSArray array];
    if (!appId || [appId length] == 0) return PuntaHandoffLockError;

    BOOL contended = NO;
    int fd = _puntaTryAcquireLockFd(appId, &contended);
    if (fd >= 0) {
        if (outLocalPayloads) *outLocalPayloads = payloads ? [NSArray arrayWithArray: payloads] : [NSArray array];
        return PuntaHandoffPrimaryAcquired;
    }
    if (!contended) {
        return PuntaHandoffLockError;
    }

    NSUInteger count = payloads ? [payloads count] : 0;
    if (count == 0) {
        return _puntaEnqueueAndNotifyPayload(appId, notifName, @"");
    }

    NSMutableArray *undeliveredFailed = [NSMutableArray array];
    PuntaHandoffResult agg = PuntaHandoffQueuedAndNotified;
    NSUInteger i;
    for (i = 0; i < count; i++) {
        /* Re-check lock before every subsequent item so primary exit triggers immediate takeover */
        if (i > 0) {
            BOOL stillContended = NO;
            int takeFd = _puntaTryAcquireLockFd(appId, &stillContended);
            if (takeFd >= 0) {
                NSMutableArray *combined = [NSMutableArray arrayWithArray: undeliveredFailed];
                [combined addObjectsFromArray: [payloads subarrayWithRange: NSMakeRange(i, count - i)]];
                if (outLocalPayloads) {
                    *outLocalPayloads = combined;
                }
                return PuntaHandoffPrimaryAcquired;
            }
            if (!stillContended) {
                return PuntaHandoffLockError;
            }
        }
        NSString *item = [payloads objectAtIndex: i];
        PuntaHandoffResult r = _puntaEnqueueAndNotifyPayload(appId, notifName, item);
        if (r == PuntaHandoffFailed) {
            [undeliveredFailed addObject: item];
            agg = PuntaHandoffFailed;
        } else if (r == PuntaHandoffNotifyOnly && agg != PuntaHandoffFailed) {
            agg = PuntaHandoffNotifyOnly;
        } else if (r == PuntaHandoffQueuedOnly && agg == PuntaHandoffQueuedAndNotified) {
            agg = PuntaHandoffQueuedOnly;
        }
    }
    return agg;
}

/* Single-instance lock: if another instance is already running, enqueue payload
 * atomically in runtime handoff dir, notify via NSDistributedNotificationCenter,
 * and return NO so the secondary process exits cleanly without losing cold-start opens. */
static inline BOOL puntaAcquireSingleInstance(NSString *appId, NSString *notifName, NSString *payload)
{
    return (puntaAcquireSingleInstanceEx(appId, notifName, payload) == PuntaHandoffPrimaryAcquired);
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
