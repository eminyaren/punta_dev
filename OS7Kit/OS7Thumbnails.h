#ifndef OS7_THUMBNAILS_H
#define OS7_THUMBNAILS_H

#import <AppKit/AppKit.h>
#include <sys/stat.h>

/* ============================================================================
 * OS7Kit Background Thumbnail Cache (FM-01)
 * Disk cache: ~/GNUstep/Library/Caches/Thumbnails/<hash>.tiff
 * Non-blocking: decodes and caches thumbnails on a background worker thread,
 * posting @"OS7ThumbnailReady" on the main thread when ready.
 * ============================================================================ */

static NSMutableDictionary *gOS7ThumbMemCache = nil;
static NSMutableArray      *gOS7ThumbMemOrder = nil;
static NSMutableSet        *gOS7ThumbInFlight = nil;
static NSMutableArray      *gOS7ThumbQueue    = nil;
static NSLock              *gOS7ThumbLock     = nil;
static BOOL                 gOS7ThumbWorkerRunning = NO;

static inline unsigned long long os7ThumbKeyHash(const char *s)
{
    unsigned long long h = 14695981039346656037ULL;
    while (s && *s) {
        h ^= (unsigned char)*s++;
        h *= 1099511628211ULL;
    }
    return h;
}

static inline NSString *os7ThumbCacheFileForPath(NSString *path, struct stat *st)
{
    NSString *sig = [NSString stringWithFormat: @"%@|%lld|%lld",
        path, (long long)st->st_mtime, (long long)st->st_size];
    unsigned long long h = os7ThumbKeyHash([sig UTF8String]);
    NSString *dir = os7UserLibraryDir(@"Caches/Thumbnails");
    return [dir stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%016llx.tiff", h]];
}

@interface OS7ThumbnailWorker : NSObject
+ (void) workerMain: (id)unused;
+ (void) notifyMainThread: (NSString *)path;
@end

@implementation OS7ThumbnailWorker

+ (void) notifyMainThread: (NSString *)path
{
    [[NSNotificationCenter defaultCenter]
        postNotificationName: @"OS7ThumbnailReady"
                      object: path];
}

+ (void) workerMain: (id)unused
{
    NSAutoreleasePool *outer = [[NSAutoreleasePool alloc] init];
    while (1) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSDictionary *job = nil;
        [gOS7ThumbLock lock];
        if ([gOS7ThumbQueue count] > 0) {
            job = [[gOS7ThumbQueue objectAtIndex: 0] retain];
            [gOS7ThumbQueue removeObjectAtIndex: 0];
        } else {
            gOS7ThumbWorkerRunning = NO;
        }
        [gOS7ThumbLock unlock];

        if (!job) {
            [pool release];
            break;
        }

        NSString *path = [job objectForKey: @"path"];
        NSString *cacheFile = [job objectForKey: @"cacheFile"];
        NSString *memKey = [job objectForKey: @"memKey"];
        NSData *srcData = [NSData dataWithContentsOfFile: path];
        NSImage *img = nil;
        if (srcData && [srcData length] > 0) {
            NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData: srcData];
            if (rep && [rep pixelsWide] > 0 && [rep pixelsHigh] > 0) {
                NSInteger rw = [rep pixelsWide];
                NSInteger rh = [rep pixelsHigh];
                NSInteger tw = 64, th = 64;
                if (rw > rh) {
                    th = (rh * 64) / rw;
                    if (th < 1) th = 1;
                } else {
                    tw = (rw * 64) / rh;
                    if (tw < 1) tw = 1;
                }
                NSBitmapImageRep *scaled = [[[NSBitmapImageRep alloc]
                    initWithBitmapDataPlanes: NULL
                                  pixelsWide: tw
                                  pixelsHigh: th
                               bitsPerSample: 8
                             samplesPerPixel: 4
                                    hasAlpha: YES
                                    isPlanar: NO
                              colorSpaceName: NSCalibratedRGBColorSpace
                                 bytesPerRow: tw * 4
                                bitsPerPixel: 32] autorelease];
                if (scaled) {
                    unsigned char *dst = [scaled bitmapData];
                    NSInteger y, x;
                    for (y = 0; y < th; y++) {
                        NSInteger sy = (y * rh) / th;
                        for (x = 0; x < tw; x++) {
                            NSInteger sx = (x * rw) / tw;
                            NSColor *c = [[rep colorAtX: sx y: sy]
                                colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
                            CGFloat r = 0, g = 0, b = 0, a = 1;
                            if (c) [c getRed: &r green: &g blue: &b alpha: &a];
                            NSInteger off = (y * tw + x) * 4;
                            dst[off + 0] = (unsigned char)(r * 255.0);
                            dst[off + 1] = (unsigned char)(g * 255.0);
                            dst[off + 2] = (unsigned char)(b * 255.0);
                            dst[off + 3] = (unsigned char)(a * 255.0);
                        }
                    }
                    NSData *tiff = [scaled TIFFRepresentation];
                    if (tiff) {
                        [tiff writeToFile: cacheFile atomically: YES];
                        img = [[[NSImage alloc] initWithData: tiff] autorelease];
                        if (img) [img setCacheMode: NSImageCacheNever];
                    }
                }
            }
        }

        [gOS7ThumbLock lock];
        if (img && memKey) {
            if ([gOS7ThumbMemOrder count] >= 256) {
                NSString *ev = [gOS7ThumbMemOrder objectAtIndex: 0];
                [gOS7ThumbMemCache removeObjectForKey: ev];
                [gOS7ThumbMemOrder removeObjectAtIndex: 0];
            }
            [gOS7ThumbMemCache setObject: img forKey: memKey];
            [gOS7ThumbMemOrder addObject: memKey];
        }
        if (memKey) [gOS7ThumbInFlight removeObject: memKey];
        [gOS7ThumbLock unlock];

        if (img) {
            [self performSelectorOnMainThread: @selector(notifyMainThread:)
                                   withObject: path
                                waitUntilDone: NO];
        }
        [job release];
        [pool release];
    }
    [outer release];
}

@end

static inline NSImage *os7RequestCachedThumbnail(NSString *path)
{
    if (!path || [path length] == 0) return nil;
    if (!gOS7ThumbLock) {
        gOS7ThumbLock = [[NSLock alloc] init];
        gOS7ThumbMemCache = [[NSMutableDictionary alloc] init];
        gOS7ThumbMemOrder = [[NSMutableArray alloc] init];
        gOS7ThumbInFlight = [[NSMutableSet alloc] init];
        gOS7ThumbQueue    = [[NSMutableArray alloc] init];
    }

    struct stat st;
    if (stat([path UTF8String], &st) != 0 || !S_ISREG(st.st_mode) ||
        st.st_size <= 0 || st.st_size > 20 * 1024 * 1024) {
        return nil;
    }

    NSString *memKey = [NSString stringWithFormat: @"%@|%lld", path, (long long)st.st_mtime];
    [gOS7ThumbLock lock];
    NSImage *hit = [[[gOS7ThumbMemCache objectForKey: memKey] retain] autorelease];
    [gOS7ThumbLock unlock];
    if (hit) return hit;

    NSString *cacheFile = os7ThumbCacheFileForPath(path, &st);
    if ([[NSFileManager defaultManager] fileExistsAtPath: cacheFile]) {
        NSImage *diskImg = [[[NSImage alloc] initWithContentsOfFile: cacheFile] autorelease];
        if (diskImg) {
            [diskImg setCacheMode: NSImageCacheNever];
            [gOS7ThumbLock lock];
            if ([gOS7ThumbMemOrder count] >= 256) {
                NSString *ev = [gOS7ThumbMemOrder objectAtIndex: 0];
                [gOS7ThumbMemCache removeObjectForKey: ev];
                [gOS7ThumbMemOrder removeObjectAtIndex: 0];
            }
            [gOS7ThumbMemCache setObject: diskImg forKey: memKey];
            [gOS7ThumbMemOrder addObject: memKey];
            [gOS7ThumbLock unlock];
            return diskImg;
        }
    }

    [gOS7ThumbLock lock];
    if (![gOS7ThumbInFlight containsObject: memKey] && [gOS7ThumbQueue count] < 256) {
        [gOS7ThumbInFlight addObject: memKey];
        [gOS7ThumbQueue addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            path, @"path",
            cacheFile, @"cacheFile",
            memKey, @"memKey",
            nil]];
        if (!gOS7ThumbWorkerRunning) {
            gOS7ThumbWorkerRunning = YES;
            [NSThread detachNewThreadSelector: @selector(workerMain:)
                                     toTarget: [OS7ThumbnailWorker class]
                                   withObject: nil];
        }
    }
    [gOS7ThumbLock unlock];
    return nil;
}

#endif /* OS7_THUMBNAILS_H */
