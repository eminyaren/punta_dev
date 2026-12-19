#ifndef PuntaICONLOADER_H
#define PuntaICONLOADER_H

#import <AppKit/AppKit.h>
#include <sys/stat.h>

/*
 * Merkezi Punta OS Ikon Yukleyici (~/Library/Icons ve /Library/Icons)
 * 48x48, 96x96, 192x192 coklu olcu destegi + otomatik dosya uzantisi / ozel klasor esleme.
 */
static NSMutableDictionary *gPuntaNamedIconCache = nil;

static inline void puntaClearIconCache(void)
{
    if (gPuntaNamedIconCache) [gPuntaNamedIconCache removeAllObjects];
}

static inline NSImage *puntaLoadIconFromBucket(NSString *name, NSString *subDir)
{
    if (!name || [name length] == 0) return nil;
    if (!gPuntaNamedIconCache) gPuntaNamedIconCache = [[NSMutableDictionary alloc] init];
    NSString *sub = (subDir && [subDir length] > 0) ? subDir : @"";
    NSString *cacheKey = [NSString stringWithFormat: @"%@|%@", sub, name];
    id cached = [gPuntaNamedIconCache objectForKey: cacheKey];
    if (cached == [NSNull null]) return nil;
    if (cached) return (NSImage *)cached;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *userBase = [NSHomeDirectory() stringByAppendingPathComponent: @"Library/Icons"];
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
                    [gPuntaNamedIconCache setObject: im forKey: cacheKey];
                    return im;
                }
            }
        }
    }
    [gPuntaNamedIconCache setObject: [NSNull null] forKey: cacheKey];
    return nil;
}

static inline NSImage *puntaLoadIconForSize(NSString *name, CGFloat targetPx)
{
    if (!name || [name length] == 0) return nil;
    NSArray *order;
    if (targetPx <= 20.0) {
        order = [NSArray arrayWithObjects: @"16x16", @"24x24", @"32x32", @"48x48", @"96x96", @"192x192", @"", nil];
    } else if (targetPx <= 28.0) {
        order = [NSArray arrayWithObjects: @"24x24", @"32x32", @"48x48", @"16x16", @"96x96", @"192x192", @"", nil];
    } else if (targetPx <= 38.0) {
        order = [NSArray arrayWithObjects: @"32x32", @"48x48", @"24x24", @"96x96", @"192x192", @"", nil];
    } else if (targetPx <= 64.0) {
        order = [NSArray arrayWithObjects: @"48x48", @"96x96", @"32x32", @"192x192", @"", nil];
    } else if (targetPx <= 128.0) {
        order = [NSArray arrayWithObjects: @"96x96", @"192x192", @"48x48", @"", nil];
    } else {
        order = [NSArray arrayWithObjects: @"192x192", @"96x96", @"48x48", @"", nil];
    }
    NSUInteger i;
    for (i = 0; i < [order count]; i++) {
        NSImage *im = puntaLoadIconFromBucket(name, [order objectAtIndex: i]);
        if (im) return im;
    }
    return nil;
}

static inline NSImage *puntaLoadNamedIcon(NSString *name, BOOL symbol16)
{
    if (!name || [name length] == 0) return nil;
    if (symbol16) {
        return puntaLoadIconFromBucket(name, @"symbols");
    }
    NSImage *im = puntaLoadIconForSize(name, 96.0);
    if (im) return im;
    return puntaLoadIconFromBucket(name, @"");
}

static inline NSString *puntaVolumeIconNameForPath(NSString *path)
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

static inline NSImage *puntaLoadFileTypeIcon(NSString *path, BOOL isDir, CGFloat targetPx)
{
    if (!path || [path length] == 0) {
        return puntaLoadIconForSize(isDir ? @"folder" : @"file", targetPx);
    }
    NSString *norm = [path stringByStandardizingPath];
    NSString *home = [NSHomeDirectory() stringByStandardizingPath];
    NSString *ext  = [[norm pathExtension] lowercaseString];

    if (isDir) {
        NSString *volIcon = puntaVolumeIconNameForPath(norm);
        if (volIcon) return puntaLoadIconForSize(volIcon, targetPx);
        if ([norm isEqualToString: @"/"]) return puntaLoadIconForSize(@"hdd", targetPx);
        if ([norm isEqualToString: @"/Applications"]) return puntaLoadIconForSize(@"applications", targetPx);
        if ([norm isEqualToString: @"/Users"]) return puntaLoadIconForSize(@"users", targetPx);
        if ([norm isEqualToString: @"/Library"] ||
            [norm isEqualToString: [home stringByAppendingPathComponent: @"Library"]]) return puntaLoadIconForSize(@"library", targetPx);
        {
            NSString *userLib = [home stringByAppendingPathComponent: @"Library"];
            NSString *parentDir = [norm stringByDeletingLastPathComponent];
            if ([parentDir isEqualToString: userLib] || [parentDir isEqualToString: @"/Library"]) {
                NSString *sub = [norm lastPathComponent];
                if ([sub isEqualToString: @"Caches"])      return puntaLoadIconForSize(@"folder_caches", targetPx);
                if ([sub isEqualToString: @"Fonts"])       return puntaLoadIconForSize(@"folder_fonts", targetPx);
                if ([sub isEqualToString: @"Icons"])       return puntaLoadIconForSize(@"folder_icons", targetPx);
                if ([sub isEqualToString: @"Logs"])        return puntaLoadIconForSize(@"folder_logs", targetPx);
                if ([sub isEqualToString: @"Preferences"]) return puntaLoadIconForSize(@"folder_preferences", targetPx);
                if ([sub isEqualToString: @"Services"])    return puntaLoadIconForSize(@"folder_services", targetPx);
                if ([sub isEqualToString: @"Themes"])      return puntaLoadIconForSize(@"folder_themes", targetPx);
                if ([sub isEqualToString: @"Wallpapers"])  return puntaLoadIconForSize(@"folder_wallpapers", targetPx);
            }
        }
        if ([norm isEqualToString: @"/Volumes"]) return puntaLoadIconForSize(@"volumes", targetPx);
        if ([norm isEqualToString: home]) return puntaLoadIconForSize(@"home", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Desktop"]]) return puntaLoadIconForSize(@"desktop", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Documents"]]) return puntaLoadIconForSize(@"documents", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Downloads"]]) return puntaLoadIconForSize(@"download", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Music"]]) return puntaLoadIconForSize(@"music", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Pictures"]]) return puntaLoadIconForSize(@"pictures", targetPx);
        if ([norm isEqualToString: [home stringByAppendingPathComponent: @"Videos"]] ||
            [norm isEqualToString: [home stringByAppendingPathComponent: @"Movies"]]) return puntaLoadIconForSize(@"videos", targetPx);
        if ([ext isEqualToString: @"app"]) return puntaLoadIconForSize(@"app", targetPx);
        if ([ext isEqualToString: @"framework"]) return puntaLoadIconForSize(@"framework", targetPx);
        if ([ext isEqualToString: @"prefpane"] || [ext isEqualToString: @"theme"] || [ext isEqualToString: @"bundle"]) {
            return puntaLoadIconForSize(@"bundle", targetPx);
        }
        return puntaLoadIconForSize(@"folder", targetPx);
    }

    if (ext && [ext length] > 0) {
        NSString *key = [NSString stringWithFormat: @"file_%@", ext];
        NSImage *im = puntaLoadIconForSize(key, targetPx);
        if (im) return im;
    }
    NSImage *def = puntaLoadIconForSize(@"file", targetPx);
    return def ? def : puntaLoadIconForSize(@"unknown", targetPx);
}

static inline void puntaDrawImageInFlippedRect(NSImage *img, NSRect r)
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

static inline BOOL puntaIsSymlinkPath(NSString *path)
{
    if (!path || [path length] == 0) return NO;
    struct stat st;
    return (lstat([path UTF8String], &st) == 0 && S_ISLNK(st.st_mode));
}

static inline void puntaDrawSymlinkBadgeInRect(NSRect r, BOOL flipped)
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

#endif /* PuntaICONLOADER_H */
