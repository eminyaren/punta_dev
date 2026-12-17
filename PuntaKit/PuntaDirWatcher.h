#ifndef PuntaDIRWATCHER_H
#define PuntaDIRWATCHER_H

#import <Foundation/Foundation.h>
#include <errno.h>
#include <sys/inotify.h>
#include <unistd.h>

@interface PuntaDirWatcher : NSObject
{
    int inotifyFd;
    int watchWd;
    NSString *watchedPath;
    id target;
    SEL action;
    NSTimer *pollTimer;
}
+ (instancetype) watchPath: (NSString *)path target: (id)tgt action: (SEL)sel;
- (void) setPath: (NSString *)path;
- (NSString *) watchedPath;
- (void) invalidate;
@end

@implementation PuntaDirWatcher

+ (instancetype) watchPath: (NSString *)path target: (id)tgt action: (SEL)sel
{
    PuntaDirWatcher *w = [[[self alloc] init] autorelease];
    w->target = tgt;
    w->action = sel;
    [w setPath: path];
    return w;
}

- (id) init
{
    self = [super init];
    if (self) {
        inotifyFd = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
        watchWd = -1;
    }
    return self;
}

- (void) dealloc
{
    [self invalidate];
    RELEASE(watchedPath);
    [super dealloc];
}

- (NSString *) watchedPath
{
    return watchedPath;
}

- (void) invalidate
{
    if (pollTimer) {
        [pollTimer invalidate];
        pollTimer = nil;
    }
    if (inotifyFd >= 0) {
        if (watchWd >= 0) {
            inotify_rm_watch(inotifyFd, watchWd);
            watchWd = -1;
        }
        close(inotifyFd);
        inotifyFd = -1;
    }
    target = nil;
}

- (void) setPath: (NSString *)path
{
    if (watchedPath && path && [watchedPath isEqualToString: path] && watchWd >= 0) {
        return;
    }
    ASSIGN(watchedPath, path);
    if (inotifyFd < 0) return;
    if (watchWd >= 0) {
        inotify_rm_watch(inotifyFd, watchWd);
        watchWd = -1;
    }
    if (!path || [path length] == 0) return;

    uint32_t mask = IN_CREATE | IN_DELETE | IN_MOVED_FROM | IN_MOVED_TO |
                    IN_CLOSE_WRITE | IN_DELETE_SELF | IN_MOVE_SELF;
    watchWd = inotify_add_watch(inotifyFd, [path UTF8String], mask);
    if (watchWd >= 0 && !pollTimer) {
        pollTimer = [NSTimer scheduledTimerWithTimeInterval: 0.12
                                                     target: self
                                                   selector: @selector(pollEvents:)
                                                   userInfo: nil
                                                    repeats: YES];
    }
}

- (void) pollEvents: (NSTimer *)tm
{
    if (inotifyFd < 0 || watchWd < 0) return;
    char buf[4096];
    BOOL changed = NO;
    ssize_t n;
    while ((n = read(inotifyFd, buf, sizeof(buf))) > 0) {
        changed = YES;
    }
    if (changed && target && action && [target respondsToSelector: action]) {
        [target performSelector: action withObject: watchedPath];
    }
}

@end

#endif /* PuntaDIRWATCHER_H */
