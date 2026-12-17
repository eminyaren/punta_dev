#ifndef Punta_THUMBNAILS_H
#define Punta_THUMBNAILS_H

#import <AppKit/AppKit.h>
#include <sys/stat.h>

/* ============================================================================
 * PuntaKit Background Thumbnail Cache (FM-01)
 * Disk cache: ~/Library/Caches/Thumbnails/<hash>.tiff
 * Non-blocking: decodes and caches thumbnails on a background worker thread,
 * posting @"PuntaThumbnailReady" on the main thread when ready.
 * ============================================================================ */

static NSMutableDictionary *gPuntaThumbMemCache = nil;
static NSMutableArray      *gPuntaThumbMemOrder = nil;
static NSMutableSet        *gPuntaThumbInFlight = nil;
static NSMutableArray      *gPuntaThumbQueue    = nil;
static NSLock              *gPuntaThumbLock     = nil;
static BOOL                 gPuntaThumbWorkerRunning = NO;

static inline unsigned long long puntaThumbKeyHash(const char *s)
{
    unsigned long long h = 14695981039346656037ULL;
    while (s && *s) {
        h ^= (unsigned char)*s++;
        h *= 1099511628211ULL;
    }
    return h;
}

static inline NSString *puntaThumbCacheFileForPath(NSString *path, struct stat *st)
{
    NSString *sig = [NSString stringWithFormat: @"%@|%lld|%lld",
        path, (long long)st->st_mtime, (long long)st->st_size];
    unsigned long long h = puntaThumbKeyHash([sig UTF8String]);
    NSString *dir = puntaUserLibraryDir(@"Caches/Thumbnails");
    return [dir stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%016llx.tiff", h]];
}

@interface PuntaThumbnailWorker : NSObject
+ (void) workerMain: (id)unused;
+ (void) notifyMainThread: (NSString *)path;
@end

@implementation PuntaThumbnailWorker

+ (void) notifyMainThread: (NSString *)path
{
    [[NSNotificationCenter defaultCenter]
        postNotificationName: @"PuntaThumbnailReady"
                      object: path];
}

+ (void) workerMain: (id)unused
{
    NSAutoreleasePool *outer = [[NSAutoreleasePool alloc] init];
    while (1) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSDictionary *job = nil;
        [gPuntaThumbLock lock];
        if ([gPuntaThumbQueue count] > 0) {
            job = [[gPuntaThumbQueue objectAtIndex: 0] retain];
            [gPuntaThumbQueue removeObjectAtIndex: 0];
        } else {
            gPuntaThumbWorkerRunning = NO;
        }
        [gPuntaThumbLock unlock];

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

        [gPuntaThumbLock lock];
        if (img && memKey) {
            if ([gPuntaThumbMemOrder count] >= 256) {
                NSString *ev = [gPuntaThumbMemOrder objectAtIndex: 0];
                [gPuntaThumbMemCache removeObjectForKey: ev];
                [gPuntaThumbMemOrder removeObjectAtIndex: 0];
            }
            [gPuntaThumbMemCache setObject: img forKey: memKey];
            [gPuntaThumbMemOrder addObject: memKey];
        }
        if (memKey) [gPuntaThumbInFlight removeObject: memKey];
        [gPuntaThumbLock unlock];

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

static inline NSImage *puntaRequestCachedThumbnail(NSString *path)
{
    if (!path || [path length] == 0) return nil;
    if (!gPuntaThumbLock) {
        gPuntaThumbLock = [[NSLock alloc] init];
        gPuntaThumbMemCache = [[NSMutableDictionary alloc] init];
        gPuntaThumbMemOrder = [[NSMutableArray alloc] init];
        gPuntaThumbInFlight = [[NSMutableSet alloc] init];
        gPuntaThumbQueue    = [[NSMutableArray alloc] init];
    }

    struct stat st;
    if (stat([path UTF8String], &st) != 0 || !S_ISREG(st.st_mode) ||
        st.st_size <= 0 || st.st_size > 20 * 1024 * 1024) {
        return nil;
    }

    NSString *memKey = [NSString stringWithFormat: @"%@|%lld", path, (long long)st.st_mtime];
    [gPuntaThumbLock lock];
    NSImage *hit = [[[gPuntaThumbMemCache objectForKey: memKey] retain] autorelease];
    [gPuntaThumbLock unlock];
    if (hit) return hit;

    NSString *cacheFile = puntaThumbCacheFileForPath(path, &st);
    if ([[NSFileManager defaultManager] fileExistsAtPath: cacheFile]) {
        NSImage *diskImg = [[[NSImage alloc] initWithContentsOfFile: cacheFile] autorelease];
        if (diskImg) {
            [diskImg setCacheMode: NSImageCacheNever];
            [gPuntaThumbLock lock];
            if ([gPuntaThumbMemOrder count] >= 256) {
                NSString *ev = [gPuntaThumbMemOrder objectAtIndex: 0];
                [gPuntaThumbMemCache removeObjectForKey: ev];
                [gPuntaThumbMemOrder removeObjectAtIndex: 0];
            }
            [gPuntaThumbMemCache setObject: diskImg forKey: memKey];
            [gPuntaThumbMemOrder addObject: memKey];
            [gPuntaThumbLock unlock];
            return diskImg;
        }
    }

    [gPuntaThumbLock lock];
    if (![gPuntaThumbInFlight containsObject: memKey] && [gPuntaThumbQueue count] < 256) {
        [gPuntaThumbInFlight addObject: memKey];
        [gPuntaThumbQueue addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            path, @"path",
            cacheFile, @"cacheFile",
            memKey, @"memKey",
            nil]];
        if (!gPuntaThumbWorkerRunning) {
            gPuntaThumbWorkerRunning = YES;
            [NSThread detachNewThreadSelector: @selector(workerMain:)
                                     toTarget: [PuntaThumbnailWorker class]
                                   withObject: nil];
        }
    }
    [gPuntaThumbLock unlock];
    return nil;
}

#endif /* Punta_THUMBNAILS_H */
