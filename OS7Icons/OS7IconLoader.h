#ifndef OS7ICONLOADER_H
#define OS7ICONLOADER_H

#import <AppKit/AppKit.h>
#include <sys/stat.h>

/*
 * Merkezi Punta OS Ikon Yukleyici (~/GNUstep/Library/Icons ve /Library/Icons)
 * 48x48, 96x96, 192x192 coklu olcu destegi + otomatik dosya uzantisi / ozel klasor esleme.
 */
static NSMutableDictionary *gOS7NamedIconCache = nil;

static inline void os7ClearIconCache(void)
{
    if (gOS7NamedIconCache) [gOS7NamedIconCache removeAllObjects];
}

static inline NSImage *os7LoadIconFromBucket(NSString *name, NSString *subDir)
{
    if (!name || [name length] == 0) return nil;
    if (!gOS7NamedIconCache) gOS7NamedIconCache = [[NSMutableDictionary alloc] init];
    NSString *sub = (subDir && [subDir length] > 0) ? subDir : @"";
    NSString *cacheKey = [NSString stringWithFormat: @"%@|%@", sub, name];
    id cached = [gOS7NamedIconCache objectForKey: cacheKey];
    if (cached == [NSNull null]) return nil;
    if (cached) return (NSImage *)cached;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *userBase = [NSHomeDirectory() stringByAppendingPathComponent: @"GNUstep/Library/Icons"];
    NSArray *roots = [NSArray arrayWithObjects: userBase, @"/Library/Icons", nil];
    NSArray *exts  = [NSArray arrayWithObjects: @"png", @"tiff", @"icns", nil];
    NSUInteger ri, ei;
    for (ri = 0; ri < [roots count]; ri++) {
        NSString *dir = ([sub length] > 0)
            ? [[roots objectAtIndex: ri] stringByAppendingPathComponent: sub]
            : [roots objectAtIndex: ri];
        for (ei = 0; ei < [exts count]; ei++) {
            NSString *p = [dir stringByAppendingPathComponent:
                [NSString stringWithFormat: @"%@.%@", name, [exts objectAtIndex: ei]]];
            if ([fm fileExistsAtPath: p]) {
                NSImage *im = [[[NSImage alloc] initWithContentsOfFile: p] autorelease];
                if (im) {
                    [im setCacheMode: NSImageCacheNever];
                    [gOS7NamedIconCache setObject: im forKey: cacheKey];
                    return im;
                }
            }
        }
    }
    [gOS7NamedIconCache setObject: [NSNull null] forKey: cacheKey];
    return nil;
}

static inline NSImage *os7LoadIconForSize(NSString *name, CGFloat targetPx)
{
    if (!name || [name length] == 0) return nil;
    NSArray *order;
    if (targetPx <= 48.0) {
        order = [NSArray arrayWithObjects: @"48x48", @"96x96", @"192x192", @"", nil];
    } else if (targetPx <= 96.0) {
        order = [NSArray arrayWithObjects: @"96x96", @"192x192", @"48x48", @"", nil];
    } else {
        order = [NSArray arrayWithObjects: @"192x192", @"96x96", @"48x48", @"", nil];
    }
    NSUInteger i;
    for (i = 0; i < [order count]; i++) {
        NSImage *im = os7LoadIconFromBucket(name, [order objectAtIndex: i]);
        if (im) return im;
    }
    return nil;
}

static inline NSImage *os7LoadNamedIcon(NSString *name, BOOL symbol16)
{
    if (!name || [name length] == 0) return nil;
    if (symbol16) {
        return os7LoadIconFromBucket(name, @"symbols");
    }
    NSImage *im = os7LoadIconForSize(name, 96.0);
    if (im) return im;
    return os7LoadIconFromBucket(name, @"");
}

static inline NSString *os7VolumeIconNameForPath(NSString *path)
{
    if (!path || [path length] == 0) return nil;
    NSString *norm = [[path stringByResolvingSymlinksInPath] stringByStandardizingPath];
    NSString *mounts = [NSString stringWithContentsOfFile: @"/proc/mounts" encoding: NSUTF8StringEncoding error: nil];
    if (!mounts) return [norm isEqualToString: @"/"] ? @"hdd" : nil;

    NSArray *lines = [mounts componentsSeparatedByString: @"\n"];
    NSUInteger i;
    if ([norm isEqualToString: @"/"]) {
        /* Canlı CD veya USB'den açıldıysa Root Disk ikonunu gerçek açılış medyasına göre seç */
        for (i = 0; i < [lines count]; i++) {
            NSArray *cols = [[lines objectAtIndex: i] componentsSeparatedByString: @" "];
            if ([cols count] < 3) continue;
            NSString *dev = [cols objectAtIndex: 0];
            NSString *mp  = [cols objectAtIndex: 1];
            NSString *fs  = [[cols objectAtIndex: 2] lowercaseString];
            if ([mp isEqualToString: @"/run/live/medium"] || [mp isEqualToString: @"/lib/live/mount/medium"]) {
                if ([dev hasPrefix: @"/dev/sr"] || [dev hasPrefix: @"/dev/cdrom"] ||
                    [fs isEqualToString: @"iso9660"] || [fs isEqualToString: @"udf"]) {
                    return @"cd_rom";
                }
                if ([dev hasPrefix: @"/dev/sd"] || [dev hasPrefix: @"/dev/mmcblk"]) {
                    return @"usb_hdd";
                }
            }
        }
        return @"hdd";
    }

    if ([norm hasPrefix: @"/media/"] || [norm hasPrefix: @"/run/media/"] ||
        [norm hasPrefix: @"/Volumes/"] || [norm hasPrefix: @"/mnt/"]) {
        for (i = 0; i < [lines count]; i++) {
            NSArray *cols = [[lines objectAtIndex: i] componentsSeparatedByString: @" "];
            if ([cols count] < 3) continue;
            NSString *dev = [cols objectAtIndex: 0];
            NSString *mp  = [[cols objectAtIndex: 1] stringByReplacingOccurrencesOfString: @"\\040" withString: @" "];
            NSString *fs  = [[cols objectAtIndex: 2] lowercaseString];
            if ([mp isEqualToString: norm]) {
                if ([dev hasPrefix: @"/dev/sr"] || [dev hasPrefix: @"/dev/cdrom"] ||
                    [fs isEqualToString: @"iso9660"] || [fs isEqualToString: @"udf"]) {
                    return @"cd_rom";
                }
                return @"usb_hdd";
            }
        }
    }
    return nil;
}

static inline NSImage *os7LoadFileTypeIcon(NSString *path, BOOL isDir, CGFloat targetPx)
{
    if (!path || [path length] == 0) {
        return os7LoadIconForSize(isDir ? @"folder" : @"file", targetPx);
    }
    NSString *norm = [path stringByStandardizingPath];
    NSString *home = [NSHomeDirectory() stringByStandardizingPath];
    NSString *ext  = [[norm pathExtension] lowercaseString];

    if (isDir) {
        NSString *volIcon = os7VolumeIconNameForPath(norm);
        if (volIcon) return os7LoadIconForSize(volIcon, targetPx);
        if ([norm isEqualToString: @"/"]) return os7LoadIconForSize(@"hdd", targetPx);
        if ([norm isEqualToString: @"/Applications"]) return os7LoadIconForSize(@"applications", targetPx);
        if ([norm isEqualToString: home]) return os7LoadIconForSize(@"home", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Desktop"]]) return os7LoadIconForSize(@"desktop", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Documents"]]) return os7LoadIconForSize(@"documents", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Downloads"]]) return os7LoadIconForSize(@"download", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Music"]]) return os7LoadIconForSize(@"music", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Pictures"]]) return os7LoadIconForSize(@"pictures", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Videos"]] ||
            [norm isEqualToString: [home stringByAppendingPathComponent: @"Movies"]]) return os7LoadIconForSize(@"videos", targetPx);
        if ([ext isEqualToString: @"app"]) return os7LoadIconForSize(@"app", targetPx);
        if ([ext isEqualToString: @"framework"]) return os7LoadIconForSize(@"framework", targetPx);
        if ([ext isEqualToString: @"prefpane"] || [ext isEqualToString: @"theme"] || [ext isEqualToString: @"bundle"]) {
            return os7LoadIconForSize(@"bundle", targetPx);
        }
        return os7LoadIconForSize(@"folder", targetPx);
    }

    if (ext && [ext length] > 0) {
        NSString *key = [NSString stringWithFormat: @"file_%@", ext];
        NSImage *im = os7LoadIconForSize(key, targetPx);
        if (im) return im;
    }
    NSImage *def = os7LoadIconForSize(@"file", targetPx);
    return def ? def : os7LoadIconForSize(@"unknown", targetPx);
}

static inline void os7DrawImageInFlippedRect(NSImage *img, NSRect r)
{
    if (!img) return;
    NSGraphicsContext *ctx = [NSGraphicsContext currentContext];
    [ctx saveGraphicsState];
    NSAffineTransform *xf = [NSAffineTransform transform];
    [xf translateXBy: r.origin.x yBy: r.origin.y + r.size.height];
    [xf scaleXBy: 1.0 yBy: -1.0];
    [xf concat];
    [img drawInRect: NSMakeRect(0.0, 0.0, r.size.width, r.size.height)
           fromRect: NSZeroRect
          operation: NSCompositeSourceOver
           fraction: 1.0];
    [ctx restoreGraphicsState];
}

static inline BOOL os7IsSymlinkPath(NSString *path)
{
    if (!path || [path length] == 0) return NO;
    struct stat st;
    return (lstat([path UTF8String], &st) == 0 && S_ISLNK(st.st_mode));
}

static inline void os7DrawSymlinkBadgeInRect(NSRect r, BOOL flipped)
{
    CGFloat minSide = (r.size.width < r.size.height) ? r.size.width : r.size.height;
    CGFloat sz = floor(minSide * 0.30);
    if (sz < 10.0) sz = 10.0;
    if (sz > 18.0) sz = 18.0;

    CGFloat bx = floor(r.origin.x + 2.0);
    CGFloat by = flipped ? floor(r.origin.y + r.size.height - sz - 2.0) : floor(r.origin.y + 2.0);
    NSRect box = NSMakeRect(bx, by, sz, sz);

    [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.94] setFill];
    NSRectFill(box);
    [[NSColor colorWithCalibratedRed: 0.25 green: 0.28 blue: 0.34 alpha: 0.95] setStroke];
    NSFrameRect(box);

    /* Diagonal upper-right arrow inside badge */
    NSBezierPath *arrow = [NSBezierPath bezierPath];
    [arrow setLineWidth: (sz >= 14.0 ? 1.8 : 1.4)];
    [arrow setLineCapStyle: NSRoundLineCapStyle];
    [arrow setLineJoinStyle: NSRoundLineJoinStyle];
    CGFloat pad = sz * 0.26;
    if (flipped) {
        NSPoint p0 = NSMakePoint(bx + pad, by + sz - pad);
        NSPoint p1 = NSMakePoint(bx + sz - pad, by + pad);
        [arrow moveToPoint: p0];
        [arrow lineToPoint: p1];
        [arrow moveToPoint: NSMakePoint(p1.x - sz * 0.34, p1.y)];
        [arrow lineToPoint: p1];
        [arrow lineToPoint: NSMakePoint(p1.x, p1.y + sz * 0.34)];
    } else {
        NSPoint p0 = NSMakePoint(bx + pad, by + pad);
        NSPoint p1 = NSMakePoint(bx + sz - pad, by + sz - pad);
        [arrow moveToPoint: p0];
        [arrow lineToPoint: p1];
        [arrow moveToPoint: NSMakePoint(p1.x - sz * 0.34, p1.y)];
        [arrow lineToPoint: p1];
        [arrow lineToPoint: NSMakePoint(p1.x, p1.y - sz * 0.34)];
    }
    [[NSColor colorWithCalibratedRed: 0.12 green: 0.18 blue: 0.32 alpha: 1.0] setStroke];
    [arrow stroke];
}

#endif /* OS7ICONLOADER_H */
