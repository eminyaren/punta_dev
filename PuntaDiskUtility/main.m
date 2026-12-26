#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaToolbar.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <math.h>

static NSString *duRunCap(NSString *cmd)
{
    FILE *fp = popen([cmd UTF8String], "r");
    if (!fp) return @"";
    NSMutableData *d = [NSMutableData data];
    char buf[512];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), fp)) > 0) [d appendBytes: buf length: n];
    pclose(fp);
    return [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
}

static int duRunPriv(NSString *cmd, NSString **outStr)
{
    NSString *full;
    if (geteuid() == 0) {
        full = [NSString stringWithFormat: @"/bin/bash -c %@ 2>&1", puntaShellQuote(cmd)];
    } else {
        full = [NSString stringWithFormat:
            @"SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A /bin/bash -c %@ 2>&1", puntaShellQuote(cmd)];
    }
    FILE *fp = popen([full UTF8String], "r");
    if (!fp) {
        if (outStr) *outStr = @"Failed to execute privileged command.";
        return -1;
    }
    NSMutableData *d = [NSMutableData data];
    char buf[512];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), fp)) > 0) [d appendBytes: buf length: n];
    int rc = pclose(fp);
    if (outStr) {
        *outStr = [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease] ?: @"";
    }
    return rc;
}

static NSString *duSanitizeLabel(NSString *raw)
{
    if (!raw) return @"";
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"];
    NSMutableString *out = [NSMutableString string];
    NSUInteger i;
    for (i = 0; i < [raw length] && [out length] < 16; i++) {
        unichar c = [raw characterAtIndex: i];
        if ([allowed characterIsMember: c]) [out appendFormat: @"%C", c];
    }
    return out;
}

static NSString *duMkfsCommand(NSString *fs, NSString *dev, NSString *label)
{
    NSString *qDev = puntaShellQuote(dev);
    NSString *lbl = duSanitizeLabel(label);
    NSString *qLbl = puntaShellQuote(lbl);
    if ([fs isEqualToString: @"FAT32"]) {
        return ([lbl length] > 0)
            ? [NSString stringWithFormat: @"mkfs.fat -F32 -n %@ %@", qLbl, qDev]
            : [NSString stringWithFormat: @"mkfs.fat -F32 %@", qDev];
    }
    if ([fs isEqualToString: @"exFAT"]) {
        return ([lbl length] > 0)
            ? [NSString stringWithFormat: @"mkfs.exfat -L %@ %@", qLbl, qDev]
            : [NSString stringWithFormat: @"mkfs.exfat %@", qDev];
    }
    if ([fs isEqualToString: @"NTFS"]) {
        return ([lbl length] > 0)
            ? [NSString stringWithFormat: @"mkfs.ntfs -Q -L %@ %@", qLbl, qDev]
            : [NSString stringWithFormat: @"mkfs.ntfs -Q %@", qDev];
    }
    if ([fs isEqualToString: @"Linux Swap"]) {
        return ([lbl length] > 0)
            ? [NSString stringWithFormat: @"mkswap -L %@ %@", qLbl, qDev]
            : [NSString stringWithFormat: @"mkswap %@", qDev];
    }
    /* Default: ext4 */
    return ([lbl length] > 0)
        ? [NSString stringWithFormat: @"mkfs.ext4 -F -L %@ %@", qLbl, qDev]
        : [NSString stringWithFormat: @"mkfs.ext4 -F %@", qDev];
}

/* ============================================================================
 * Visual Proportional Partition Bar
 * ============================================================================ */
@interface PuntaPartBarView : NSView
{
    NSArray        *_segments;
    NSInteger       _selectedIndex;
    NSMutableArray *_rects;
    id              _target;
    SEL             _action;
}
- (void) setSegments: (NSArray *)segs selectedIndex: (NSInteger)idx;
- (void) setTarget: (id)t action: (SEL)a;
@end

@implementation PuntaPartBarView
- (id) initWithFrame: (NSRect)f
{
    self = [super initWithFrame: f];
    if (self) {
        _rects = [[NSMutableArray alloc] init];
        _selectedIndex = -1;
    }
    return self;
}

- (void) dealloc
{
    [_segments release];
    [_rects release];
    [super dealloc];
}

- (void) setSegments: (NSArray *)segs selectedIndex: (NSInteger)idx
{
    [_segments release];
    _segments = [segs retain];
    _selectedIndex = idx;
    [self setNeedsDisplay: YES];
}

- (void) setTarget: (id)t action: (SEL)a { _target = t; _action = a; }

- (NSColor *) _colorForFS: (NSString *)fs isFree: (BOOL)isFree
{
    if (isFree) return [NSColor colorWithCalibratedWhite: 0.84 alpha: 1.0];
    NSString *lf = [fs lowercaseString] ?: @"";
    if ([lf hasPrefix: @"ext"]) return [NSColor colorWithCalibratedRed: 0.28 green: 0.52 blue: 0.82 alpha: 1.0];
    if ([lf isEqualToString: @"ntfs"]) return [NSColor colorWithCalibratedRed: 0.26 green: 0.64 blue: 0.38 alpha: 1.0];
    if ([lf hasPrefix: @"fat"] || [lf isEqualToString: @"vfat"] || [lf isEqualToString: @"exfat"]) {
        return [NSColor colorWithCalibratedRed: 0.84 green: 0.66 blue: 0.24 alpha: 1.0];
    }
    if ([lf isEqualToString: @"swap"] || [lf isEqualToString: @"linux-swap"]) {
        return [NSColor colorWithCalibratedRed: 0.72 green: 0.36 blue: 0.36 alpha: 1.0];
    }
    return [NSColor colorWithCalibratedRed: 0.56 green: 0.46 blue: 0.72 alpha: 1.0];
}

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor colorWithCalibratedWhite: 0.92 alpha: 1.0] setFill];
    NSRectFill(b);
    [[NSColor colorWithCalibratedWhite: 0.55 alpha: 1.0] setStroke];
    [NSBezierPath strokeRect: NSInsetRect(b, 0.5, 0.5)];

    [_rects removeAllObjects];
    NSUInteger cnt = [_segments count];
    if (cnt == 0) return;

    double totalMB = 0.0;
    NSUInteger i;
    for (i = 0; i < cnt; i++) {
        double sz = [[[_segments objectAtIndex: i] objectForKey: @"sizeMB"] doubleValue];
        if (sz < 1.0) sz = 1.0;
        totalMB += sz;
    }
    if (totalMB <= 0.0) return;

    CGFloat pad = 4.0;
    CGFloat availW = b.size.width - pad * 2.0;
    CGFloat barH = b.size.height - pad * 2.0;
    CGFloat curX = pad;

    for (i = 0; i < cnt; i++) {
        NSDictionary *seg = [_segments objectAtIndex: i];
        double sz = [[seg objectForKey: @"sizeMB"] doubleValue];
        if (sz < 1.0) sz = 1.0;
        CGFloat w = (i == cnt - 1) ? (pad + availW - curX) : floor(availW * (sz / totalMB));
        if (w < 18.0 && cnt < 12) w = 18.0;
        if (curX + w > pad + availW) w = MAX(6.0, pad + availW - curX);

        NSRect r = NSMakeRect(curX + 1.0, pad + 1.0, MAX(4.0, w - 2.0), barH - 2.0);
        [_rects addObject: [NSValue valueWithRect: r]];

        BOOL isFree = [[seg objectForKey: @"isFree"] boolValue];
        [[self _colorForFS: [seg objectForKey: @"fs"] isFree: isFree] setFill];
        NSRectFill(r);

        if ((NSInteger)i == _selectedIndex) {
            [[NSColor blackColor] setStroke];
            NSBezierPath *bp = [NSBezierPath bezierPathWithRect: NSInsetRect(r, 1.0, 1.0)];
            [bp setLineWidth: 2.5];
            [bp stroke];
        } else {
            [[NSColor colorWithCalibratedWhite: 0.30 alpha: 1.0] setStroke];
            [NSBezierPath strokeRect: NSInsetRect(r, 0.5, 0.5)];
        }

        if (r.size.width >= 48.0) {
            NSString *title = isFree
                ? PUNTAL(@"FreeSpace", @"Free")
                : [[seg objectForKey: @"dev"] lastPathComponent];
            NSString *szStr = (sz >= 1024.0)
                ? [NSString stringWithFormat: @"%.1f GB", sz / 1024.0]
                : [NSString stringWithFormat: @"%.0f MB", sz];
            NSDictionary *ta = [NSDictionary dictionaryWithObjectsAndKeys:
                [NSFont boldSystemFontOfSize: 10.5], NSFontAttributeName,
                (isFree ? [NSColor colorWithCalibratedWhite: 0.22 alpha: 1.0] : [NSColor whiteColor]),
                NSForegroundColorAttributeName, nil];
            NSDictionary *sa = [NSDictionary dictionaryWithObjectsAndKeys:
                [NSFont systemFontOfSize: 9.5], NSFontAttributeName,
                (isFree ? [NSColor colorWithCalibratedWhite: 0.30 alpha: 1.0] : [NSColor colorWithCalibratedWhite: 0.95 alpha: 1.0]),
                NSForegroundColorAttributeName, nil];
            [title drawAtPoint: NSMakePoint(r.origin.x + 5.0, NSMidY(r) + 1.0) withAttributes: ta];
            [szStr drawAtPoint: NSMakePoint(r.origin.x + 5.0, NSMidY(r) - 13.0) withAttributes: sa];
        }
        curX += w;
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSUInteger i;
    for (i = 0; i < [_rects count]; i++) {
        if (NSPointInRect(pt, [[_rects objectAtIndex: i] rectValue])) {
            _selectedIndex = (NSInteger)i;
            [self setNeedsDisplay: YES];
            if (_target && _action && [_target respondsToSelector: _action]) {
                [_target performSelector: _action withObject: [NSNumber numberWithInteger: _selectedIndex]];
            }
            return;
        }
    }
}
@end

@interface PuntaDiskTableView : NSTableView
@end

@implementation PuntaDiskTableView
- (void) highlightSelectionInClipRect: (NSRect)clipRect
{
    NSIndexSet *sel = [self selectedRowIndexes];
    if (!sel || [sel count] == 0) return;
    [puntaAccentColor(1.0) setFill];
    NSUInteger row = [sel firstIndex];
    while (row != NSNotFound) {
        NSRect rr = [self rectOfRow: (NSInteger)row];
        if (NSIntersectsRect(rr, clipRect)) NSRectFill(rr);
        row = [sel indexGreaterThanIndex: row];
    }
}
@end

@interface PuntaDiskUtilityApp : NSObject <NSApplicationDelegate, NSTableViewDataSource, NSTableViewDelegate>
{
    NSWindow       *win;
    NSPopUpButton  *diskPopup;
    NSMutableArray *disks;
    PuntaPartBarView *partBar;
    NSTableView    *partTable;
    NSMutableArray *segments;
    NSMutableArray *pendingOps; /* @[ @{desc, cmd} ] */
    NSButton       *resizeBtn;
    NSButton       *createBtn;
    NSButton       *formatBtn;
    NSButton       *deleteBtn;
    NSButton       *mountBtn;
    NSButton       *backupBtn;
    NSButton       *restoreBtn;
    NSButton       *undoBtn;
    NSButton       *applyBtn;
    NSTextField    *statusLbl;
    NSString       *protectedDisk;
    BOOL            busy;
}
@end

@implementation PuntaDiskUtilityApp

- (id) init
{
    self = [super init];
    if (self) {
        disks = [[NSMutableArray alloc] init];
        segments = [[NSMutableArray alloc] init];
        pendingOps = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void) dealloc
{
    [disks release];
    [segments release];
    [pendingOps release];
    [protectedDisk release];
    [super dealloc];
}

- (NSString *) _selectedDiskDev
{
    NSInteger idx = [diskPopup indexOfSelectedItem];
    if (idx >= 0 && idx < (NSInteger)[disks count]) {
        return [[disks objectAtIndex: (NSUInteger)idx] objectForKey: @"dev"];
    }
    return nil;
}

- (NSDictionary *) _selectedSegment
{
    NSInteger r = [partTable selectedRow];
    if (r >= 0 && r < (NSInteger)[segments count]) {
        return [segments objectAtIndex: (NSUInteger)r];
    }
    return nil;
}

- (double) _adjacentFreeAfterRow: (NSInteger)r
{
    if (r < 0 || r + 1 >= (NSInteger)[segments count]) return 0.0;
    NSDictionary *nextSeg = [segments objectAtIndex: (NSUInteger)(r + 1)];
    if ([[nextSeg objectForKey: @"isFree"] boolValue]) {
        return [[nextSeg objectForKey: @"sizeMB"] doubleValue];
    }
    return 0.0;
}

- (void) _syncButtons
{
    BOOL hasPending = ([pendingOps count] > 0);
    [undoBtn setEnabled: (!busy && hasPending)];
    [applyBtn setEnabled: (!busy && hasPending)];
    [applyBtn setTitle: hasPending
        ? [NSString stringWithFormat: PUNTAL(@"ApplyPendingFmt", @"Apply (%lu)..."), (unsigned long)[pendingOps count]]
        : PUNTAL(@"Apply", @"Apply")];

    if (busy) {
        [resizeBtn setEnabled: NO];
        [createBtn setEnabled: NO];
        [formatBtn setEnabled: NO];
        [deleteBtn setEnabled: NO];
        [mountBtn setEnabled: NO];
        [backupBtn setEnabled: NO];
        [restoreBtn setEnabled: NO];
        return;
    }
    NSInteger r = [partTable selectedRow];
    NSDictionary *seg = [self _selectedSegment];
    if (!seg) {
        [resizeBtn setEnabled: NO];
        [createBtn setEnabled: NO];
        [formatBtn setEnabled: NO];
        [deleteBtn setEnabled: NO];
        [mountBtn setEnabled: NO];
        [backupBtn setEnabled: NO];
        [restoreBtn setEnabled: NO];
        return;
    }
    BOOL isFree = [[seg objectForKey: @"isFree"] boolValue];
    BOOL isPendingNew = [[seg objectForKey: @"pendingNew"] boolValue];
    NSString *fs = [[seg objectForKey: @"fs"] lowercaseString] ?: @"";
    NSString *mp = [seg objectForKey: @"mount"] ?: @"";
    double sizeMB = [[seg objectForKey: @"sizeMB"] doubleValue];
    double adjFreeMB = [self _adjacentFreeAfterRow: r];
    BOOL isMounted = ([mp length] > 0);
    BOOL isRootDisk = (protectedDisk && [[self _selectedDiskDev] isEqualToString: protectedDisk]);
    BOOL canFSResize = ([fs isEqualToString: @"ext4"] || [fs isEqualToString: @"ntfs"] || [fs isEqualToString: @"btrfs"]);

    [createBtn setEnabled: (isFree && sizeMB >= 128.0 && !isRootDisk)];
    [resizeBtn setEnabled: (!isFree && !isPendingNew && !isMounted && !isRootDisk && canFSResize &&
                            (sizeMB >= 12288.0 || adjFreeMB >= 128.0))];
    [formatBtn setEnabled: (!isFree && !isPendingNew && !isMounted && !isRootDisk)];
    [deleteBtn setEnabled: (!isFree && !isPendingNew && !isMounted && !isRootDisk)];
    [mountBtn setEnabled: (!isFree && !isPendingNew && !isRootDisk && !hasPending)];
    [mountBtn setTitle: isMounted ? PUNTAL(@"Unmount", @"Unmount") : PUNTAL(@"Mount", @"Mount")];
    [backupBtn setEnabled: (!isFree && !isPendingNew && !isMounted && !hasPending)];
    [restoreBtn setEnabled: (!isFree && !isPendingNew && !isMounted && !isRootDisk && !hasPending)];
}

- (void) _mergeAdjacentFreeSegments
{
    NSUInteger i = 0;
    while (i + 1 < [segments count]) {
        NSDictionary *a = [segments objectAtIndex: i];
        NSDictionary *b = [segments objectAtIndex: i + 1];
        if ([[a objectForKey: @"isFree"] boolValue] && [[b objectForKey: @"isFree"] boolValue]) {
            double st = [[a objectForKey: @"startMB"] doubleValue];
            double en = [[b objectForKey: @"endMB"] doubleValue];
            double sz = en - st;
            NSString *szStr = (sz >= 1024.0)
                ? [NSString stringWithFormat: @"%.2f GB", sz / 1024.0]
                : [NSString stringWithFormat: @"%.0f MB", sz];
            NSMutableDictionary *m = [NSMutableDictionary dictionaryWithDictionary: a];
            [m setObject: [NSNumber numberWithDouble: en] forKey: @"endMB"];
            [m setObject: [NSNumber numberWithDouble: sz] forKey: @"sizeMB"];
            [m setObject: szStr forKey: @"sizeStr"];
            [segments replaceObjectAtIndex: i withObject: m];
            [segments removeObjectAtIndex: i + 1];
        } else {
            i++;
        }
    }
}

- (void) _queueOpDesc: (NSString *)desc cmd: (NSString *)cmd
{
    [pendingOps addObject: [NSDictionary dictionaryWithObjectsAndKeys: desc, @"desc", cmd, @"cmd", nil]];
    [self _mergeAdjacentFreeSegments];
    [partTable reloadData];
    NSInteger sel = [partTable selectedRow];
    if (sel < 0 || sel >= (NSInteger)[segments count]) {
        sel = ([segments count] > 0) ? 0 : -1;
        if (sel >= 0) [partTable selectRowIndexes: [NSIndexSet indexSetWithIndex: (NSUInteger)sel] byExtendingSelection: NO];
    }
    [partBar setSegments: segments selectedIndex: sel];
    [self _syncButtons];
    [statusLbl setStringValue: [NSString stringWithFormat:
        PUNTAL(@"PendingOpsStatusFmt", @"%lu pending change(s) — click Apply to write to disk, or Undo to cancel."),
        (unsigned long)[pendingOps count]]];
}

- (void) _scanPartitionsForSelectedDisk
{
    [segments removeAllObjects];
    NSString *dev = [self _selectedDiskDev];
    if (!dev) {
        [partBar setSegments: segments selectedIndex: -1];
        [partTable reloadData];
        [self _syncButtons];
        return;
    }

    NSMutableDictionary *meta = [NSMutableDictionary dictionary];
    NSString *lb = duRunCap([NSString stringWithFormat:
        @"lsblk -P -p -o NAME,FSTYPE,LABEL,MOUNTPOINT %@ 2>/dev/null", puntaShellQuote(dev)]);
    NSArray *lbLines = [lb componentsSeparatedByString: @"\n"];
    NSUInteger i;
    for (i = 0; i < [lbLines count]; i++) {
        NSString *ln = [lbLines objectAtIndex: i];
        if ([ln length] < 5) continue;
        NSMutableDictionary *kv = [NSMutableDictionary dictionary];
        NSScanner *sc = [NSScanner scannerWithString: ln];
        while (![sc isAtEnd]) {
            NSString *k = nil, *v = nil;
            if ([sc scanUpToString: @"=\"" intoString: &k] && [sc scanString: @"=\"" intoString: NULL]) {
                if (![sc scanUpToString: @"\"" intoString: &v]) v = @"";
                [sc scanString: @"\"" intoString: NULL];
                if (k) [kv setObject: (v ?: @"") forKey: [k stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]]];
            } else break;
        }
        NSString *pName = [kv objectForKey: @"NAME"];
        if (pName && [pName length] > 0) [meta setObject: kv forKey: pName];
    }

    NSString *pOut = duRunCap([NSString stringWithFormat:
        @"(sudo -n parted -sm %@ unit MiB print free 2>/dev/null || parted -sm %@ unit MiB print free 2>/dev/null)",
        puntaShellQuote(dev), puntaShellQuote(dev)]);
    if ([pOut length] == 0) {
        duRunPriv([NSString stringWithFormat: @"parted -sm %@ unit MiB print free", puntaShellQuote(dev)], &pOut);
    }

    BOOL isNvme = ([dev rangeOfString: @"nvme"].location != NSNotFound ||
                   [dev rangeOfString: @"mmcblk"].location != NSNotFound);
    NSArray *lines = [pOut componentsSeparatedByString: @"\n"];
    for (i = 0; i < [lines count]; i++) {
        NSString *ln = [[lines objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([ln length] == 0 || [ln hasPrefix: @"BYT"] || [ln hasPrefix: @"/"]) continue;
        NSArray *cols = [ln componentsSeparatedByString: @":"];
        if ([cols count] < 5) continue;
        NSString *c0 = [cols objectAtIndex: 0];
        double startMB = [[[cols objectAtIndex: 1] stringByReplacingOccurrencesOfString: @"MiB" withString: @""] doubleValue];
        double endMB   = [[[cols objectAtIndex: 2] stringByReplacingOccurrencesOfString: @"MiB" withString: @""] doubleValue];
        double sizeMB  = [[[cols objectAtIndex: 3] stringByReplacingOccurrencesOfString: @"MiB" withString: @""] doubleValue];
        NSString *c4   = [[cols objectAtIndex: 4] stringByReplacingOccurrencesOfString: @";" withString: @""];

        BOOL isFree = ([c4 isEqualToString: @"free"]);
        if (isFree && sizeMB < 16.0) continue;

        NSString *pDev = isFree
            ? PUNTAL(@"UnallocatedSpace", @"Unallocated Free Space")
            : [NSString stringWithFormat: @"%@%@%@", dev, (isNvme ? @"p" : @""), c0];
        NSDictionary *m = isFree ? nil : [meta objectForKey: pDev];
        NSString *fs    = isFree ? @"free" : ([[m objectForKey: @"FSTYPE"] length] > 0 ? [m objectForKey: @"FSTYPE"] : c4);
        NSString *lbl   = isFree ? @"" : ([m objectForKey: @"LABEL"] ?: @"");
        NSString *mp    = isFree ? @"" : ([m objectForKey: @"MOUNTPOINT"] ?: @"");
        NSString *szStr = (sizeMB >= 1024.0)
            ? [NSString stringWithFormat: @"%.2f GB", sizeMB / 1024.0]
            : [NSString stringWithFormat: @"%.0f MB", sizeMB];

        [segments addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            pDev, @"dev",
            (isFree ? @"" : c0), @"partNum",
            (fs ?: @""), @"fs",
            lbl, @"label",
            mp, @"mount",
            [NSNumber numberWithDouble: startMB], @"startMB",
            [NSNumber numberWithDouble: endMB], @"endMB",
            [NSNumber numberWithDouble: sizeMB], @"sizeMB",
            szStr, @"sizeStr",
            [NSNumber numberWithBool: isFree], @"isFree",
            nil]];
    }

    [partTable reloadData];
    NSInteger sel = ([segments count] > 0) ? 0 : -1;
    if (sel >= 0) {
        [partTable selectRowIndexes: [NSIndexSet indexSetWithIndex: 0] byExtendingSelection: NO];
    }
    [partBar setSegments: segments selectedIndex: sel];
    [self _syncButtons];
}

- (void) _scanDisks
{
    [disks removeAllObjects];
    [diskPopup removeAllItems];

    NSString *liveDev = [duRunCap(@"findmnt -n -o SOURCE /run/live/medium 2>/dev/null")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([liveDev length] == 0) {
        liveDev = [duRunCap(@"findmnt -n -o SOURCE / 2>/dev/null")
            stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    [protectedDisk release]; protectedDisk = nil;
    if ([liveDev hasPrefix: @"/dev/"]) {
        NSString *pk = [duRunCap([NSString stringWithFormat: @"lsblk -no PKNAME %@ 2>/dev/null | head -n1", puntaShellQuote(liveDev)])
            stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([pk length] > 0) protectedDisk = [[@"/dev/" stringByAppendingString: pk] retain];
    }

    NSString *out = duRunCap(@"lsblk -dnpo NAME,SIZE,TYPE,MODEL 2>/dev/null");
    NSArray *lines = [out componentsSeparatedByString: @"\n"];
    NSUInteger i;
    for (i = 0; i < [lines count]; i++) {
        NSString *ln = [[lines objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([ln length] == 0) continue;
        NSArray *parts = [ln componentsSeparatedByCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
        NSMutableArray *toks = [NSMutableArray array];
        NSUInteger j;
        for (j = 0; j < [parts count]; j++) {
            NSString *t = [parts objectAtIndex: j];
            if ([t length] > 0) [toks addObject: t];
        }
        if ([toks count] < 3) continue;
        NSString *dev  = [toks objectAtIndex: 0];
        NSString *size = [toks objectAtIndex: 1];
        NSString *type = [toks objectAtIndex: 2];
        if (![type isEqualToString: @"disk"]) continue;
        if ([dev hasPrefix: @"/dev/loop"] || [dev hasPrefix: @"/dev/sr"] || [dev hasPrefix: @"/dev/zram"]) continue;
        NSString *model = ([toks count] > 3)
            ? [[toks subarrayWithRange: NSMakeRange(3, [toks count] - 3)] componentsJoinedByString: @" "]
            : @"Disk";
        BOOL prot = (protectedDisk && [dev isEqualToString: protectedDisk]);
        NSString *desc = [NSString stringWithFormat: @"%@  (%@ — %@)%@",
                          dev, size, model, (prot ? @"  [Active Boot Disk]" : @"")];
        [disks addObject: [NSDictionary dictionaryWithObjectsAndKeys: dev, @"dev", desc, @"desc", nil]];
        [diskPopup addItemWithTitle: desc];
    }
    [self _scanPartitionsForSelectedDisk];
}

/* Modal dialog for Create / Format (FS + Label + optional Size) */
- (NSDictionary *) _promptFormatOrCreateTitle: (NSString *)title
                                     askSize: (BOOL)askSize
                                       maxGB: (int)maxGB
                                  defaultLbl: (NSString *)defLbl
{
    CGFloat h = askSize ? 206.0 : 168.0;
    NSWindow *dlg = [[[NSWindow alloc]
        initWithContentRect: NSMakeRect(0, 0, 380, h)
                  styleMask: NSTitledWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO] autorelease];
    [dlg setTitle: title];
    NSView *cv = [dlg contentView];

    CGFloat y = h - 40.0;
    NSTextField *sizeField = nil;
    if (askSize) {
        NSTextField *sl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, y, 140, 22)] autorelease];
        [sl setStringValue: [NSString stringWithFormat: @"%@ (1-%d GB):", PUNTAL(@"Size", @"Size"), maxGB]];
        [sl setBezeled: NO]; [sl setDrawsBackground: NO]; [sl setEditable: NO];
        [cv addSubview: sl];

        sizeField = [[[NSTextField alloc] initWithFrame: NSMakeRect(164, y, 200, 24)] autorelease];
        [sizeField setStringValue: [NSString stringWithFormat: @"%d", maxGB]];
        [cv addSubview: sizeField];
        y -= 38.0;
    }

    NSTextField *fl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, y, 140, 22)] autorelease];
    [fl setStringValue: [NSString stringWithFormat: @"%@:", PUNTAL(@"Filesystem", @"Filesystem")]];
    [fl setBezeled: NO]; [fl setDrawsBackground: NO]; [fl setEditable: NO];
    [cv addSubview: fl];

    NSPopUpButton *fsPop = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(164, y - 2, 200, 26) pullsDown: NO] autorelease];
    [fsPop addItemsWithTitles: [NSArray arrayWithObjects: @"ext4", @"FAT32", @"exFAT", @"NTFS", @"Linux Swap", nil]];
    [cv addSubview: fsPop];
    y -= 38.0;

    NSTextField *ll = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, y, 140, 22)] autorelease];
    [ll setStringValue: [NSString stringWithFormat: @"%@:", PUNTAL(@"Label", @"Label")]];
    [ll setBezeled: NO]; [ll setDrawsBackground: NO]; [ll setEditable: NO];
    [cv addSubview: ll];

    NSTextField *lblField = [[[NSTextField alloc] initWithFrame: NSMakeRect(164, y, 200, 24)] autorelease];
    [lblField setStringValue: defLbl ?: @""];
    [cv addSubview: lblField];

    NSButton *cancelB = [[[NSButton alloc] initWithFrame: NSMakeRect(184, 14, 86, 26)] autorelease];
    [cancelB setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [cancelB setTarget: self]; [cancelB setAction: @selector(_dlgCancel:)];
    [cv addSubview: cancelB];

    NSButton *okB = [[[NSButton alloc] initWithFrame: NSMakeRect(278, 14, 86, 26)] autorelease];
    [okB setTitle: PUNTAL(@"OK", @"OK")];
    [okB setKeyEquivalent: @"\r"];
    [okB setTarget: self]; [okB setAction: @selector(_dlgOK:)];
    [cv addSubview: okB];

    [dlg center];
    NSInteger res = [NSApp runModalForWindow: dlg];
    NSDictionary *ret = nil;
    if (res == NSOKButton) {
        ret = [NSDictionary dictionaryWithObjectsAndKeys:
            [fsPop titleOfSelectedItem] ?: @"ext4", @"fs",
            [lblField stringValue] ?: @"", @"label",
            [NSNumber numberWithInt: (sizeField ? [sizeField intValue] : maxGB)], @"sizeGB",
            nil];
    }
    [dlg orderOut: nil];
    return ret;
}

- (NSString *) _promptInputTitle: (NSString *)title prompt: (NSString *)prompt defaultVal: (NSString *)defVal
{
    NSWindow *dlg = [[[NSWindow alloc]
        initWithContentRect: NSMakeRect(0, 0, 380, 134)
                  styleMask: NSTitledWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO] autorelease];
    [dlg setTitle: title];
    NSView *cv = [dlg contentView];

    NSTextField *lbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 86, 348, 30)] autorelease];
    [lbl setStringValue: prompt];
    [lbl setBezeled: NO]; [lbl setDrawsBackground: NO]; [lbl setEditable: NO];
    [cv addSubview: lbl];

    NSTextField *tf = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 54, 348, 24)] autorelease];
    [tf setStringValue: defVal ?: @""];
    [cv addSubview: tf];

    NSButton *cancelB = [[[NSButton alloc] initWithFrame: NSMakeRect(184, 14, 86, 26)] autorelease];
    [cancelB setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [cancelB setTarget: self]; [cancelB setAction: @selector(_dlgCancel:)];
    [cv addSubview: cancelB];

    NSButton *okB = [[[NSButton alloc] initWithFrame: NSMakeRect(278, 14, 86, 26)] autorelease];
    [okB setTitle: PUNTAL(@"OK", @"OK")];
    [okB setKeyEquivalent: @"\r"];
    [okB setTarget: self]; [okB setAction: @selector(_dlgOK:)];
    [cv addSubview: okB];

    [dlg center];
    NSInteger res = [NSApp runModalForWindow: dlg];
    NSString *val = (res == NSOKButton) ? [[[tf stringValue] copy] autorelease] : nil;
    [dlg orderOut: nil];
    return val;
}

- (void) _dlgOK: (id)sender     { [NSApp stopModalWithCode: NSOKButton]; }
- (void) _dlgCancel: (id)sender { [NSApp stopModalWithCode: NSCancelButton]; }

- (BOOL) _confirmDiscardPending
{
    if ([pendingOps count] == 0) return YES;
    NSInteger ans = NSRunAlertPanel(
        PUNTAL(@"DiscardPendingTitle", @"Discard Pending Changes?"),
        [NSString stringWithFormat: PUNTAL(@"DiscardPendingMsgFmt", @"You have %lu unapplied partition change(s). Discard them?"), (unsigned long)[pendingOps count]],
        PUNTAL(@"DiscardBtn", @"Discard"), PUNTAL(@"Cancel", @"Cancel"), nil);
    if (ans == NSAlertDefaultReturn) {
        [pendingOps removeAllObjects];
        return YES;
    }
    return NO;
}

- (void) onDiskChanged: (id)sender
{
    if (![self _confirmDiscardPending]) return;
    [self _scanPartitionsForSelectedDisk];
    [statusLbl setStringValue: PUNTAL(@"DiskUtilityHint", @"Select a partition or free space above to resize, create, format, or delete.")];
}

- (void) onRefresh: (id)sender
{
    if (![self _confirmDiscardPending]) return;
    [self _scanDisks];
    [statusLbl setStringValue: PUNTAL(@"DiskUtilityHint", @"Select a partition or free space above to resize, create, format, or delete.")];
}

- (void) onBarSelect: (NSNumber *)idxNum
{
    NSInteger idx = [idxNum integerValue];
    if (idx >= 0 && idx < (NSInteger)[segments count]) {
        [partTable selectRowIndexes: [NSIndexSet indexSetWithIndex: (NSUInteger)idx] byExtendingSelection: NO];
        [self _syncButtons];
    }
}

/* ==================== Async Privileged Task Runner ==================== */
- (void) _bgTaskFinished: (NSDictionary *)res
{
    busy = NO;
    [pendingOps removeAllObjects];
    int rc = [[res objectForKey: @"rc"] intValue];
    NSString *out = [res objectForKey: @"out"] ?: @"";
    NSString *okMsg = [res objectForKey: @"okMsg"] ?: @"Done.";
    if (rc != 0) {
        NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                        ([out length] > 0 ? out : @"Operation failed."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        [statusLbl setStringValue: PUNTAL(@"OperationFailed", @"Operation failed.")];
    } else {
        [statusLbl setStringValue: okMsg];
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName: @"PuntaDiskLayoutChanged" object: nil];
    }
    [self _scanPartitionsForSelectedDisk];
}

- (void) _bgTaskWorker: (NSDictionary *)req
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *cmd = [req objectForKey: @"cmd"];
    NSString *okMsg = [req objectForKey: @"okMsg"] ?: @"Done.";
    NSString *out = nil;
    int rc = duRunPriv(cmd, &out);
    NSDictionary *res = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithInt: rc], @"rc",
        (out ?: @""), @"out",
        okMsg, @"okMsg", nil];
    [self performSelectorOnMainThread: @selector(_bgTaskFinished:) withObject: res waitUntilDone: NO];
    [pool release];
}

- (void) _runAsyncPrivCmd: (NSString *)cmd status: (NSString *)stMsg okMsg: (NSString *)okMsg
{
    busy = YES;
    [self _syncButtons];
    [statusLbl setStringValue: stMsg];
    NSDictionary *req = [NSDictionary dictionaryWithObjectsAndKeys: cmd, @"cmd", okMsg, @"okMsg", nil];
    [NSThread detachNewThreadSelector: @selector(_bgTaskWorker:) toTarget: self withObject: req];
}

/* ==================== Resize (Grow OR Shrink — Queued) ==================== */
- (void) onResize: (id)sender
{
    NSInteger r = [partTable selectedRow];
    NSDictionary *seg = [self _selectedSegment];
    NSString *disk = [self _selectedDiskDev];
    if (!seg || !disk) return;
    NSString *pDev = [seg objectForKey: @"dev"];
    NSString *pNum = [seg objectForKey: @"partNum"];
    NSString *fs   = [[seg objectForKey: @"fs"] lowercaseString];
    double startMB = [[seg objectForKey: @"startMB"] doubleValue];
    double sizeMB  = [[seg objectForKey: @"sizeMB"] doubleValue];
    double adjFreeMB = [self _adjacentFreeAfterRow: r];

    int curGB = (int)lround(sizeMB / 1024.0);
    int minGB = 8;
    int maxGB = (int)((sizeMB + adjFreeMB - 16.0) / 1024.0);
    if (maxGB < curGB) maxGB = curGB;

    NSString *ans = [self _promptInputTitle: PUNTAL(@"ResizePartition", @"Resize Partition (Grow / Shrink)")
                                     prompt: [NSString stringWithFormat: PUNTAL(@"ResizePromptFmt", @"New total size for %@ in GB (current: %d GB, range: %d - %d GB):"), pDev, curGB, minGB, maxGB]
                                 defaultVal: [NSString stringWithFormat: @"%d", (adjFreeMB >= 512.0 ? maxGB : MAX(minGB, curGB - 10))]];
    if (!ans) return;
    int newGB = [ans intValue];
    if (newGB < minGB || newGB > maxGB || newGB == curGB) {
        NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                        PUNTAL(@"InvalidSizeMsg", @"Please enter a valid size within the allowed range."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return;
    }

    NSString *cmd = nil;
    long newEndMB = 0;
    if (newGB > curGB) {
        /* GROW: Expand partition first, then expand filesystem */
        newEndMB = (newGB >= maxGB)
            ? (long)(startMB + sizeMB + adjFreeMB - 2.0)
            : (long)(startMB + (double)newGB * 1024.0);
        if ([fs isEqualToString: @"ntfs"]) {
            cmd = [NSString stringWithFormat:
                @"set -e; parted -s %@ unit MiB resizepart %@ %ldMiB; "
                @"partprobe %@ 2>/dev/null || true; udevadm settle 2>/dev/null || sleep 1; "
                @"printf 'y\\n' | ntfsresize -f %@ >/dev/null",
                puntaShellQuote(disk), pNum, newEndMB, puntaShellQuote(disk), puntaShellQuote(pDev)];
        } else if ([fs isEqualToString: @"btrfs"]) {
            cmd = [NSString stringWithFormat:
                @"set -e; parted -s %@ unit MiB resizepart %@ %ldMiB; "
                @"partprobe %@ 2>/dev/null || true; udevadm settle 2>/dev/null || sleep 1; "
                @"MNT=$(mktemp -d /tmp/punta-btrfs-XXXXXX); "
                @"trap 'umount \"$MNT\" 2>/dev/null || true; rmdir \"$MNT\" 2>/dev/null || true' EXIT; "
                @"mount -t btrfs %@ \"$MNT\"; btrfs filesystem resize max \"$MNT\"; sync",
                puntaShellQuote(disk), pNum, newEndMB, puntaShellQuote(disk), puntaShellQuote(pDev)];
        } else {
            cmd = [NSString stringWithFormat:
                @"set -e; parted -s %@ unit MiB resizepart %@ %ldMiB; "
                @"partprobe %@ 2>/dev/null || true; udevadm settle 2>/dev/null || sleep 1; "
                @"e2fsck -f -p %@ || [ $? -le 1 ]; resize2fs %@",
                puntaShellQuote(disk), pNum, newEndMB, puntaShellQuote(disk), puntaShellQuote(pDev), puntaShellQuote(pDev)];
        }
    } else {
        /* SHRINK: Shrink filesystem first (with dry-run), then shrink partition with +16 MiB slack */
        long newFsMB = (long)((double)newGB * 1024.0 - 16.0);
        newEndMB = (long)(startMB + (double)newFsMB + 16.0);
        if ([fs isEqualToString: @"ntfs"]) {
            cmd = [NSString stringWithFormat:
                @"set -e; ntfsresize --info --no-action %@ >/dev/null; "
                @"ntfsresize -n -f -s %ldM %@ >/dev/null; "
                @"printf 'y\\n' | ntfsresize -f -s %ldM %@ >/dev/null; "
                @"printf 'Yes\\n' | parted ---pretend-input-tty %@ unit MiB resizepart %@ %ldMiB >/dev/null; "
                @"partprobe %@ 2>/dev/null || true",
                puntaShellQuote(pDev), newFsMB, puntaShellQuote(pDev), newFsMB, puntaShellQuote(pDev),
                puntaShellQuote(disk), pNum, newEndMB, puntaShellQuote(disk)];
        } else if ([fs isEqualToString: @"btrfs"]) {
            cmd = [NSString stringWithFormat:
                @"set -e; MNT=$(mktemp -d /tmp/punta-btrfs-XXXXXX); "
                @"trap 'umount \"$MNT\" 2>/dev/null || true; rmdir \"$MNT\" 2>/dev/null || true' EXIT; "
                @"mount -t btrfs %@ \"$MNT\"; btrfs filesystem resize %ldM \"$MNT\"; sync; "
                @"umount \"$MNT\"; rmdir \"$MNT\"; trap - EXIT; "
                @"printf 'Yes\\n' | parted ---pretend-input-tty %@ unit MiB resizepart %@ %ldMiB >/dev/null; "
                @"partprobe %@ 2>/dev/null || true",
                puntaShellQuote(pDev), newFsMB,
                puntaShellQuote(disk), pNum, newEndMB, puntaShellQuote(disk)];
        } else {
            cmd = [NSString stringWithFormat:
                @"set -e; e2fsck -f -p %@ || [ $? -le 1 ]; "
                @"resize2fs %@ %ldM; "
                @"printf 'Yes\\n' | parted ---pretend-input-tty %@ unit MiB resizepart %@ %ldMiB >/dev/null; "
                @"partprobe %@ 2>/dev/null || true",
                puntaShellQuote(pDev), puntaShellQuote(pDev), newFsMB,
                puntaShellQuote(disk), pNum, newEndMB, puntaShellQuote(disk)];
        }
    }

    /* Update in-memory preview segments */
    double newSzMB = (double)newEndMB - startMB;
    NSString *newSzStr = (newSzMB >= 1024.0)
        ? [NSString stringWithFormat: @"%.2f GB", newSzMB / 1024.0]
        : [NSString stringWithFormat: @"%.0f MB", newSzMB];
    NSMutableDictionary *upd = [NSMutableDictionary dictionaryWithDictionary: seg];
    [upd setObject: [NSNumber numberWithDouble: (double)newEndMB] forKey: @"endMB"];
    [upd setObject: [NSNumber numberWithDouble: newSzMB] forKey: @"sizeMB"];
    [upd setObject: newSzStr forKey: @"sizeStr"];
    [segments replaceObjectAtIndex: (NSUInteger)r withObject: upd];

    if (newGB > curGB) {
        if (r + 1 < (NSInteger)[segments count]) {
            NSDictionary *nxt = [segments objectAtIndex: (NSUInteger)(r + 1)];
            if ([[nxt objectForKey: @"isFree"] boolValue]) {
                double fEnd = [[nxt objectForKey: @"endMB"] doubleValue];
                double rem = fEnd - (double)newEndMB;
                if (rem >= 16.0) {
                    NSMutableDictionary *nf = [NSMutableDictionary dictionaryWithDictionary: nxt];
                    [nf setObject: [NSNumber numberWithDouble: (double)newEndMB] forKey: @"startMB"];
                    [nf setObject: [NSNumber numberWithDouble: rem] forKey: @"sizeMB"];
                    [nf setObject: (rem >= 1024.0
                        ? [NSString stringWithFormat: @"%.2f GB", rem / 1024.0]
                        : [NSString stringWithFormat: @"%.0f MB", rem]) forKey: @"sizeStr"];
                    [segments replaceObjectAtIndex: (NSUInteger)(r + 1) withObject: nf];
                } else {
                    [segments removeObjectAtIndex: (NSUInteger)(r + 1)];
                }
            }
        }
    } else {
        double oldEnd = startMB + sizeMB;
        double freed = oldEnd - (double)newEndMB;
        if (freed >= 16.0) {
            NSDictionary *freeSeg = [NSDictionary dictionaryWithObjectsAndKeys:
                PUNTAL(@"UnallocatedSpace", @"Unallocated Free Space"), @"dev",
                @"", @"partNum", @"free", @"fs", @"", @"label", @"", @"mount",
                [NSNumber numberWithDouble: (double)newEndMB], @"startMB",
                [NSNumber numberWithDouble: oldEnd], @"endMB",
                [NSNumber numberWithDouble: freed], @"sizeMB",
                (freed >= 1024.0
                    ? [NSString stringWithFormat: @"%.2f GB", freed / 1024.0]
                    : [NSString stringWithFormat: @"%.0f MB", freed]), @"sizeStr",
                [NSNumber numberWithBool: YES], @"isFree",
                nil];
            [segments insertObject: freeSeg atIndex: (NSUInteger)(r + 1)];
        }
    }

    NSString *desc = [NSString stringWithFormat: @"%@ %@ (%d GB -> %d GB)",
                      PUNTAL(@"ResizePartition", @"Resize Partition"), pDev, curGB, newGB];
    [self _queueOpDesc: desc cmd: cmd];
}

/* ==================== Create Partition (Multi-FS — Queued) ==================== */
- (void) onCreate: (id)sender
{
    NSInteger r = [partTable selectedRow];
    NSDictionary *seg = [self _selectedSegment];
    NSString *disk = [self _selectedDiskDev];
    if (!seg || !disk || ![[seg objectForKey: @"isFree"] boolValue]) return;
    double origStartMB = [[seg objectForKey: @"startMB"] doubleValue];
    double origEndMB   = [[seg objectForKey: @"endMB"] doubleValue];
    double startMB = origStartMB + 1.0;
    double endMB   = origEndMB - 1.0;
    int maxGB = (int)((endMB - startMB) / 1024.0);
    if (maxGB < 1) maxGB = 1;

    NSDictionary *res = [self _promptFormatOrCreateTitle: PUNTAL(@"CreatePartition", @"Create Partition")
                                                 askSize: YES
                                                   maxGB: maxGB
                                              defaultLbl: @"PUNTA_DATA"];
    if (!res) return;
    NSString *fs  = [res objectForKey: @"fs"];
    NSString *lbl = [res objectForKey: @"label"];
    int wantGB    = [[res objectForKey: @"sizeGB"] intValue];
    if (wantGB < 1 || wantGB > maxGB) wantGB = maxGB;
    long pEnd = (wantGB >= maxGB) ? (long)endMB : (long)(startMB + (double)wantGB * 1024.0);

    NSString *pFs = @"ext4";
    if ([fs isEqualToString: @"FAT32"]) pFs = @"fat32";
    else if ([fs isEqualToString: @"NTFS"] || [fs isEqualToString: @"exFAT"]) pFs = @"ntfs";
    else if ([fs isEqualToString: @"Linux Swap"]) pFs = @"linux-swap";

    NSString *mkfsExpr = duMkfsCommand(fs, @"__NEWP__", lbl);
    mkfsExpr = [mkfsExpr stringByReplacingOccurrencesOfString: @"'__NEWP__'" withString: @"\"$NEWP\""];

    NSString *cmd = [NSString stringWithFormat:
        @"set -e; PT=$(blkid -s PTTYPE -o value %@ 2>/dev/null || echo gpt); "
        @"NM=PUNTA_PART; [ \"$PT\" = \"dos\" ] && NM=primary; "
        @"BEFORE=$(lsblk -lnpo NAME %@ | tail -n +2); "
        @"parted -s %@ mkpart \"$NM\" %@ %ldMiB %ldMiB; "
        @"partprobe %@ 2>/dev/null || true; udevadm settle 2>/dev/null || sleep 1; "
        @"NEWP=$(comm -13 <(printf '%%s\\n' \"$BEFORE\" | sort) <(lsblk -lnpo NAME %@ | tail -n +2 | sort) | head -n1); "
        @"[ -b \"$NEWP\" ] && %@ >/dev/null",
        puntaShellQuote(disk), puntaShellQuote(disk), puntaShellQuote(disk), pFs,
        (long)startMB, pEnd, puntaShellQuote(disk), puntaShellQuote(disk), mkfsExpr];

    double newSzMB = (double)pEnd - startMB;
    NSString *newSzStr = (newSzMB >= 1024.0)
        ? [NSString stringWithFormat: @"%.2f GB", newSzMB / 1024.0]
        : [NSString stringWithFormat: @"%.0f MB", newSzMB];
    NSDictionary *newSeg = [NSDictionary dictionaryWithObjectsAndKeys:
        PUNTAL(@"NewPartitionLabel", @"New Partition (Pending)"), @"dev",
        @"", @"partNum",
        fs, @"fs",
        (lbl ?: @""), @"label",
        @"", @"mount",
        [NSNumber numberWithDouble: startMB], @"startMB",
        [NSNumber numberWithDouble: (double)pEnd], @"endMB",
        [NSNumber numberWithDouble: newSzMB], @"sizeMB",
        newSzStr, @"sizeStr",
        [NSNumber numberWithBool: NO], @"isFree",
        [NSNumber numberWithBool: YES], @"pendingNew",
        nil];
    [segments replaceObjectAtIndex: (NSUInteger)r withObject: newSeg];

    double remMB = origEndMB - (double)pEnd;
    if (remMB >= 16.0) {
        NSDictionary *remFree = [NSDictionary dictionaryWithObjectsAndKeys:
            PUNTAL(@"UnallocatedSpace", @"Unallocated Free Space"), @"dev",
            @"", @"partNum", @"free", @"fs", @"", @"label", @"", @"mount",
            [NSNumber numberWithDouble: (double)pEnd], @"startMB",
            [NSNumber numberWithDouble: origEndMB], @"endMB",
            [NSNumber numberWithDouble: remMB], @"sizeMB",
            (remMB >= 1024.0
                ? [NSString stringWithFormat: @"%.2f GB", remMB / 1024.0]
                : [NSString stringWithFormat: @"%.0f MB", remMB]), @"sizeStr",
            [NSNumber numberWithBool: YES], @"isFree",
            nil];
        [segments insertObject: remFree atIndex: (NSUInteger)(r + 1)];
    }

    NSString *desc = [NSString stringWithFormat: @"%@ (%@, %@%@)",
                      PUNTAL(@"CreatePartition", @"Create Partition"), newSzStr, fs,
                      ([lbl length] > 0 ? [NSString stringWithFormat: @", \"%@\"", lbl] : @"")];
    [self _queueOpDesc: desc cmd: cmd];
}

/* ==================== Format Partition (Multi-FS — Queued) ==================== */
- (void) onFormat: (id)sender
{
    NSInteger r = [partTable selectedRow];
    NSDictionary *seg = [self _selectedSegment];
    if (!seg || [[seg objectForKey: @"isFree"] boolValue]) return;
    NSString *pDev = [seg objectForKey: @"dev"];
    NSDictionary *res = [self _promptFormatOrCreateTitle: [NSString stringWithFormat: @"%@ (%@)", PUNTAL(@"FormatPartition", @"Format Partition"), pDev]
                                                 askSize: NO
                                                   maxGB: 1
                                              defaultLbl: ([seg objectForKey: @"label"] ?: @"")];
    if (!res) return;
    NSString *fs  = [res objectForKey: @"fs"];
    NSString *lbl = [res objectForKey: @"label"];

    NSMutableDictionary *upd = [NSMutableDictionary dictionaryWithDictionary: seg];
    [upd setObject: fs forKey: @"fs"];
    [upd setObject: (lbl ?: @"") forKey: @"label"];
    [segments replaceObjectAtIndex: (NSUInteger)r withObject: upd];

    NSString *cmd = [NSString stringWithFormat: @"set -e; %@ >/dev/null", duMkfsCommand(fs, pDev, lbl)];
    NSString *desc = [NSString stringWithFormat: @"%@ %@ -> %@%@",
                      PUNTAL(@"FormatPartition", @"Format Partition"), pDev, fs,
                      ([lbl length] > 0 ? [NSString stringWithFormat: @" (\"%@\")", lbl] : @"")];
    [self _queueOpDesc: desc cmd: cmd];
}

/* ==================== Delete Partition (Queued Preview) ==================== */
- (void) onDelete: (id)sender
{
    NSInteger r = [partTable selectedRow];
    NSDictionary *seg = [self _selectedSegment];
    NSString *disk = [self _selectedDiskDev];
    if (!seg || !disk || [[seg objectForKey: @"isFree"] boolValue]) return;
    NSString *pDev = [seg objectForKey: @"dev"];
    NSString *pNum = [seg objectForKey: @"partNum"];
    NSString *szStr = [seg objectForKey: @"sizeStr"] ?: @"";

    NSMutableDictionary *freeSeg = [NSMutableDictionary dictionaryWithDictionary: seg];
    [freeSeg setObject: PUNTAL(@"UnallocatedSpace", @"Unallocated Free Space") forKey: @"dev"];
    [freeSeg setObject: @"" forKey: @"partNum"];
    [freeSeg setObject: @"free" forKey: @"fs"];
    [freeSeg setObject: @"" forKey: @"label"];
    [freeSeg setObject: @"" forKey: @"mount"];
    [freeSeg setObject: [NSNumber numberWithBool: YES] forKey: @"isFree"];
    [segments replaceObjectAtIndex: (NSUInteger)r withObject: freeSeg];

    NSString *cmd = [NSString stringWithFormat: @"set -e; parted -s %@ rm %@; partprobe %@ 2>/dev/null || true",
                     puntaShellQuote(disk), pNum, puntaShellQuote(disk)];
    NSString *desc = [NSString stringWithFormat: @"%@ %@ (%@)",
                      PUNTAL(@"DeletePartition", @"Delete Partition"), pDev, szStr];
    [self _queueOpDesc: desc cmd: cmd];
}

/* ==================== Undo / Apply Pending Operations ==================== */
- (void) onUndoPending: (id)sender
{
    if ([pendingOps count] == 0) return;
    [pendingOps removeAllObjects];
    [self _scanPartitionsForSelectedDisk];
    [statusLbl setStringValue: PUNTAL(@"PendingUndoneStatus", @"All pending changes discarded. Disk layout restored.")];
}

- (void) onApplyPending: (id)sender
{
    if ([pendingOps count] == 0) return;
    NSString *disk = [self _selectedDiskDev] ?: @"";

    NSMutableString *summary = [NSMutableString string];
    [summary appendFormat: @"%@\n", PUNTAL(@"QueuedOpsHeader", @"Queued Operations:")];
    NSUInteger i;
    for (i = 0; i < [pendingOps count]; i++) {
        NSDictionary *op = [pendingOps objectAtIndex: i];
        [summary appendFormat: @"  %lu. %@\n", (unsigned long)(i + 1), [op objectForKey: @"desc"] ?: @""];
    }
    [summary appendFormat: @"\n%@\n", PUNTAL(@"NewPartTableHeader", @"New Partition Table Preview:")];
    [summary appendString: @"  ----------------------------------------------------------------\n"];
    for (i = 0; i < [segments count]; i++) {
        NSDictionary *s = [segments objectAtIndex: i];
        NSString *d = [s objectForKey: @"dev"] ?: @"";
        NSString *f = [s objectForKey: @"fs"] ?: @"";
        NSString *sz = [s objectForKey: @"sizeStr"] ?: @"";
        NSString *lb = [s objectForKey: @"label"] ?: @"";
        if ([d length] > 24) d = [[d substringToIndex: 21] stringByAppendingString: @"..."];
        [summary appendFormat: @"  %-24s  %-10s  %-10s  %@\n",
            [d UTF8String], [f UTF8String], [sz UTF8String], lb];
    }

    NSWindow *dlg = [[[NSWindow alloc]
        initWithContentRect: NSMakeRect(0, 0, 520, 380)
                  styleMask: NSTitledWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO] autorelease];
    [dlg setTitle: PUNTAL(@"ConfirmApplyTitle", @"Confirm Partition Changes")];
    NSView *cv = [dlg contentView];

    NSTextField *warnLbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 326, 488, 40)] autorelease];
    [warnLbl setStringValue: [NSString stringWithFormat:
        PUNTAL(@"ConfirmApplyWarningFmt", @"WARNING: The new partition table will be written to %@. Data on deleted or formatted partitions will be permanently lost. Are you sure?"),
        disk]];
    [warnLbl setFont: [NSFont boldSystemFontOfSize: 12.0]];
    [warnLbl setBezeled: NO]; [warnLbl setDrawsBackground: NO]; [warnLbl setEditable: NO];
    [cv addSubview: warnLbl];

    NSScrollView *tvSv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(16, 54, 488, 264)] autorelease];
    [tvSv setHasVerticalScroller: YES];
    [tvSv setBorderType: NSBezelBorder];
    NSTextView *tv = [[[NSTextView alloc] initWithFrame: NSMakeRect(0, 0, 468, 260)] autorelease];
    [tv setEditable: NO];
    [tv setFont: [NSFont userFixedPitchFontOfSize: 11.0]];
    [tv setString: summary];
    [tvSv setDocumentView: tv];
    [cv addSubview: tvSv];

    NSButton *cancelB = [[[NSButton alloc] initWithFrame: NSMakeRect(274, 14, 100, 26)] autorelease];
    [cancelB setTitle: PUNTAL(@"Cancel", @"Cancel")];
    [cancelB setTarget: self]; [cancelB setAction: @selector(_dlgCancel:)];
    [cv addSubview: cancelB];

    NSButton *applyB = [[[NSButton alloc] initWithFrame: NSMakeRect(382, 14, 122, 26)] autorelease];
    [applyB setTitle: PUNTAL(@"ApplyChangesBtn", @"Apply Changes")];
    [applyB setKeyEquivalent: @"\r"];
    [applyB setTarget: self]; [applyB setAction: @selector(_dlgOK:)];
    [cv addSubview: applyB];

    [dlg center];
    NSInteger res = [NSApp runModalForWindow: dlg];
    [dlg orderOut: nil];
    if (res != NSOKButton) return;

    NSMutableArray *cmds = [NSMutableArray array];
    for (i = 0; i < [pendingOps count]; i++) {
        NSString *c = [[pendingOps objectAtIndex: i] objectForKey: @"cmd"];
        if (c && [c length] > 0) {
            [cmds addObject: [NSString stringWithFormat: @"( %@ )", c]];
        }
    }
    NSString *fullCmd = [cmds componentsJoinedByString: @" && "];
    [self _runAsyncPrivCmd: fullCmd
                    status: PUNTAL(@"ApplyingChangesStatus", @"Applying partition table changes to disk...")
                     okMsg: PUNTAL(@"ChangesAppliedOK", @"All partition changes applied cleanly.")];
}

/* ==================== Mount / Unmount ==================== */
- (void) onToggleMount: (id)sender
{
    NSDictionary *seg = [self _selectedSegment];
    if (!seg || [[seg objectForKey: @"isFree"] boolValue]) return;
    NSString *pDev = [seg objectForKey: @"dev"];
    NSString *mp = [seg objectForKey: @"mount"] ?: @"";
    BOOL mounted = ([mp length] > 0);
    NSString *cmd = mounted
        ? [NSString stringWithFormat: @"umount %@ 2>/dev/null || udisksctl unmount -b %@ --no-user-interaction", puntaShellQuote(pDev), puntaShellQuote(pDev)]
        : [NSString stringWithFormat: @"udisksctl mount -b %@ --no-user-interaction", puntaShellQuote(pDev)];
    [self _runAsyncPrivCmd: cmd
                    status: (mounted ? PUNTAL(@"UnmountingStatus", @"Unmounting...") : PUNTAL(@"MountingStatus", @"Mounting..."))
                     okMsg: (mounted ? PUNTAL(@"UnmountedOK", @"Partition unmounted.") : PUNTAL(@"MountedOK", @"Partition mounted."))];
}

/* ==================== Backup / Restore Partition Image ==================== */
- (void) onBackupImage: (id)sender
{
    NSDictionary *seg = [self _selectedSegment];
    if (!seg || [[seg objectForKey: @"isFree"] boolValue]) return;
    NSString *pDev = [seg objectForKey: @"dev"];
    NSString *defName = [NSString stringWithFormat: @"%@.img.gz", [pDev lastPathComponent]];

    NSSavePanel *sp = [NSSavePanel savePanel];
    [sp setTitle: PUNTAL(@"BackupImageTitle", @"Save Partition Image")];
    if ([sp runModalForDirectory: NSHomeDirectory() file: defName] != NSOKButton) return;
    NSString *dst = [sp filename];
    if (!dst || [dst length] == 0) return;

    NSString *cmd = [[dst lowercaseString] hasSuffix: @".gz"]
        ? [NSString stringWithFormat: @"set -o pipefail; dd if=%@ bs=4M status=none | gzip -1 > %@", puntaShellQuote(pDev), puntaShellQuote(dst)]
        : [NSString stringWithFormat: @"dd if=%@ of=%@ bs=4M conv=fsync status=none", puntaShellQuote(pDev), puntaShellQuote(dst)];
    [self _runAsyncPrivCmd: cmd
                    status: [NSString stringWithFormat: PUNTAL(@"BackingUpStatusFmt", @"Creating image of %@... (please wait)"), pDev]
                     okMsg: PUNTAL(@"BackupDone", @"Partition image saved successfully.")];
}

- (void) onRestoreImage: (id)sender
{
    NSDictionary *seg = [self _selectedSegment];
    if (!seg || [[seg objectForKey: @"isFree"] boolValue]) return;
    NSString *pDev = [seg objectForKey: @"dev"];

    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setTitle: PUNTAL(@"RestoreImageTitle", @"Select Partition Image (.img / .img.gz)")];
    [op setAllowsMultipleSelection: NO];
    if ([op runModalForDirectory: NSHomeDirectory() file: nil types: [NSArray arrayWithObjects: @"img", @"gz", nil]] != NSOKButton) return;
    NSString *src = [op filename];
    if (!src || [src length] == 0) return;

    NSInteger ans = NSRunAlertPanel(
        PUNTAL(@"RestoreImageConfirmTitle", @"Restore Image to Partition?"),
        [NSString stringWithFormat: PUNTAL(@"RestoreImageConfirmFmt", @"WARNING: All existing data on %@ will be overwritten with \"%@\". Continue?"), pDev, [src lastPathComponent]],
        PUNTAL(@"RestoreBtn", @"Restore"), PUNTAL(@"Cancel", @"Cancel"), nil);
    if (ans != NSAlertDefaultReturn) return;

    NSString *cmd = [[src lowercaseString] hasSuffix: @".gz"]
        ? [NSString stringWithFormat: @"set -o pipefail; gzip -dc %@ | dd of=%@ bs=4M conv=fsync status=none", puntaShellQuote(src), puntaShellQuote(pDev)]
        : [NSString stringWithFormat: @"dd if=%@ of=%@ bs=4M conv=fsync status=none", puntaShellQuote(src), puntaShellQuote(pDev)];
    [self _runAsyncPrivCmd: cmd
                    status: [NSString stringWithFormat: PUNTAL(@"RestoringStatusFmt", @"Restoring image to %@... (please wait)"), pDev]
                     okMsg: PUNTAL(@"RestoreDone", @"Partition image restored cleanly.")];
}

- (void) applicationDidFinishLaunching: (NSNotification *)notif
{
    NSString *appTitle = PUNTAL(@"DiskUtilityTitle", @"Disk Utility");
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: appTitle] autorelease];
    NSMenuItem *appItem = [mainMenu addItemWithTitle: appTitle action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: appTitle] autorelease];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), appTitle]
                       action: @selector(terminate:) keyEquivalent: @"q"];
    [mainMenu setSubmenu: appMenu forItem: appItem];
    [NSApp setMainMenu: mainMenu];

    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 680.0, h = 456.0;
    win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(sr.origin.x + floor((sr.size.width - w) * 0.5),
                                        sr.origin.y + floor((sr.size.height - h) * 0.5), w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: appTitle];
    NSView *cv = [win contentView];

    PuntaToolbarView *bar = puntaMakeToolbar(NSMakeRect(0, h - PUNTA_TOOLBAR_HEIGHT, w, PUNTA_TOOLBAR_HEIGHT));
    [cv addSubview: bar];

    diskPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(10, 5, w - 52, 26) pullsDown: NO] autorelease];
    [diskPopup setTarget: self]; [diskPopup setAction: @selector(onDiskChanged:)];
    [diskPopup setAutoresizingMask: NSViewWidthSizable];
    [bar addSubview: diskPopup];

    PuntaToolbarButton *refBtn = puntaToolbarIconButton(NSMakeRect(w - 34, 5, 26, 26), @"refresh", PUNTAL(@"Refresh", @"Refresh"), self, @selector(onRefresh:));
    [refBtn setAutoresizingMask: NSViewMinXMargin];
    [bar addSubview: refBtn];

    partBar = [[[PuntaPartBarView alloc] initWithFrame: NSMakeRect(16, h - 108, w - 32, 60)] autorelease];
    [partBar setTarget: self action: @selector(onBarSelect:)];
    [partBar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: partBar];

    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(16, 110, w - 32, h - 234)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setBorderType: NSBezelBorder];
    [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    partTable = [[[PuntaDiskTableView alloc] initWithFrame: NSMakeRect(0, 0, w - 50, h - 254)] autorelease];
    [partTable setDataSource: self];
    [partTable setDelegate: self];
    [partTable setRowHeight: 22.0];
    [partTable setAllowsMultipleSelection: NO];
    [partTable setAllowsColumnSelection: NO];

    NSArray *cols = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects: @"dev",     PUNTAL(@"Partition", @"Partition"),   [NSNumber numberWithDouble: 175.0], nil],
        [NSArray arrayWithObjects: @"fs",      PUNTAL(@"Filesystem", @"Filesystem"), [NSNumber numberWithDouble: 85.0], nil],
        [NSArray arrayWithObjects: @"sizeStr", PUNTAL(@"Size", @"Size"),             [NSNumber numberWithDouble: 85.0], nil],
        [NSArray arrayWithObjects: @"label",   PUNTAL(@"Label", @"Label"),           [NSNumber numberWithDouble: 120.0], nil],
        [NSArray arrayWithObjects: @"mount",   PUNTAL(@"Mountpoint", @"Mountpoint"), [NSNumber numberWithDouble: 155.0], nil],
        nil];
    NSUInteger ci;
    for (ci = 0; ci < [cols count]; ci++) {
        NSArray *c = [cols objectAtIndex: ci];
        NSTableColumn *tc = [[[NSTableColumn alloc] initWithIdentifier: [c objectAtIndex: 0]] autorelease];
        [[tc headerCell] setStringValue: [c objectAtIndex: 1]];
        [tc setWidth: [[c objectAtIndex: 2] doubleValue]];
        [tc setEditable: NO];
        [partTable addTableColumn: tc];
    }
    [sv setDocumentView: partTable];
    [cv addSubview: sv];

    /* Row 1: Partition operations */
    resizeBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 72, 146, 26)] autorelease];
    [resizeBtn setTitle: PUNTAL(@"ResizeBtn", @"Resize (Grow/Shrink)...")];
    [resizeBtn setTarget: self]; [resizeBtn setAction: @selector(onResize:)];
    [cv addSubview: resizeBtn];

    createBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(170, 72, 134, 26)] autorelease];
    [createBtn setTitle: PUNTAL(@"CreatePartitionBtn", @"Create Partition...")];
    [createBtn setTarget: self]; [createBtn setAction: @selector(onCreate:)];
    [cv addSubview: createBtn];

    formatBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(312, 72, 112, 26)] autorelease];
    [formatBtn setTitle: PUNTAL(@"FormatBtn", @"Format...")];
    [formatBtn setTarget: self]; [formatBtn setAction: @selector(onFormat:)];
    [cv addSubview: formatBtn];

    deleteBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(432, 72, 108, 26)] autorelease];
    [deleteBtn setTitle: PUNTAL(@"DeleteBtn", @"Delete...")];
    [deleteBtn setTarget: self]; [deleteBtn setAction: @selector(onDelete:)];
    [cv addSubview: deleteBtn];

    mountBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(548, 72, 116, 26)] autorelease];
    [mountBtn setTitle: PUNTAL(@"Unmount", @"Unmount")];
    [mountBtn setTarget: self]; [mountBtn setAction: @selector(onToggleMount:)];
    [cv addSubview: mountBtn];

    /* Row 2: Image Backup/Restore + Pending Queue Undo/Apply */
    backupBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(16, 38, 166, 26)] autorelease];
    [backupBtn setTitle: PUNTAL(@"BackupImageBtn", @"Backup Image (.img.gz)...")];
    [backupBtn setTarget: self]; [backupBtn setAction: @selector(onBackupImage:)];
    [cv addSubview: backupBtn];

    restoreBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(188, 38, 148, 26)] autorelease];
    [restoreBtn setTitle: PUNTAL(@"RestoreImageBtn", @"Restore Image...")];
    [restoreBtn setTarget: self]; [restoreBtn setAction: @selector(onRestoreImage:)];
    [cv addSubview: restoreBtn];

    undoBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(384, 38, 134, 26)] autorelease];
    [undoBtn setTitle: PUNTAL(@"UndoChanges", @"Undo Changes")];
    [undoBtn setTarget: self]; [undoBtn setAction: @selector(onUndoPending:)];
    [undoBtn setEnabled: NO];
    [cv addSubview: undoBtn];

    applyBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(526, 38, 138, 26)] autorelease];
    [applyBtn setTitle: PUNTAL(@"Apply", @"Apply")];
    [applyBtn setTarget: self]; [applyBtn setAction: @selector(onApplyPending:)];
    [applyBtn setEnabled: NO];
    [cv addSubview: applyBtn];

    PuntaStatusBarView *sbar = puntaMakeStatusBar(NSMakeRect(0, 0, w, PUNTA_STATUSBAR_HEIGHT));
    statusLbl = [sbar leftLabel];
    [sbar setLeftText: PUNTAL(@"DiskUtilityHint", @"Select a partition or free space above to resize, create, format, or delete.") tooltip: nil];
    [cv addSubview: sbar];

    [self _scanDisks];
    [win makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv { return (NSInteger)[segments count]; }

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)tc row: (NSInteger)r
{
    if (r < 0 || r >= (NSInteger)[segments count]) return @"";
    return [[segments objectAtIndex: (NSUInteger)r] objectForKey: [tc identifier]];
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell forTableColumn: (NSTableColumn *)tc row: (NSInteger)r
{
    if (![cell isKindOfClass: [NSTextFieldCell class]]) return;
    BOOL sel = [[tv selectedRowIndexes] containsIndex: (NSUInteger)r];
    [(NSTextFieldCell *)cell setTextColor: sel ? [NSColor whiteColor] : [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0]];
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
    [partBar setSegments: segments selectedIndex: [partTable selectedRow]];
    [self _syncButtons];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app { return YES; }

@end

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSApplication sharedApplication];
    PuntaDiskUtilityApp *app = [[PuntaDiskUtilityApp alloc] init];
    [NSApp setDelegate: app];
    [NSApp run];
    [app release];
    [pool release];
    return 0;
}
