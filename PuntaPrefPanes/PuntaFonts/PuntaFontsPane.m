#import <AppKit/AppKit.h>
#import <PreferencePanes/NSPreferencePane.h>
#import "../../PuntaKit/PuntaLocalize.h"
#include <sys/stat.h>

static NSString *capFontCmd(NSString *cmd, int *exitCode)
{
    NSTask *t = [[[NSTask alloc] init] autorelease];
    [t setLaunchPath: @"/bin/sh"];
    [t setArguments: [NSArray arrayWithObjects: @"-c", cmd, nil]];
    NSPipe *p = [NSPipe pipe];
    [t setStandardOutput: p];
    [t setStandardError: p];
    @try {
        [t launch];
        NSData *d = [[p fileHandleForReading] readDataToEndOfFile];
        [t waitUntilExit];
        if (exitCode) *exitCode = [t terminationStatus];
        return [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
    } @catch (NSException *e) {
        if (exitCode) *exitCode = -1;
        return @"";
    }
}

static NSInteger compareFontNames(id a, id b, void *ctx)
{
    return [(NSString *)a localizedCaseInsensitiveCompare: (NSString *)b];
}

@interface PuntaFontTableView : NSTableView
@end

@implementation PuntaFontTableView
- (void) highlightSelectionInClipRect: (NSRect)clipRect
{
    NSIndexSet *rows = [self selectedRowIndexes];
    NSUInteger row = [rows firstIndex];
    while (row != NSNotFound) {
        NSRect rr = [self rectOfRow: (NSInteger)row];
        if (NSIntersectsRect(rr, clipRect)) {
            NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaDesktopColor"];
            if (hex && [hex hasPrefix: @"#"] && [hex length] == 7) {
                unsigned int ri = 0, gi = 0, bi = 0;
                sscanf([hex UTF8String] + 1, "%02x%02x%02x", &ri, &gi, &bi);
                CGFloat r = ri / 255.0, g = gi / 255.0, b = bi / 255.0;
                CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
                if (lum > 0.62) { CGFloat k = 0.58 / lum; r *= k; g *= k; b *= k; }
                else if (lum < 0.15) { r += 0.12; g += 0.12; b += 0.15; }
                [[NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1.0] setFill];
            } else {
                [[NSColor colorWithCalibratedRed: 0.22 green: 0.44 blue: 0.74 alpha: 1.0] setFill];
            }
            NSRectFill(rr);
        }
        row = [rows indexGreaterThanIndex: row];
    }
}
@end

@interface PuntaFontsPane : NSPreferencePane <NSTableViewDataSource, NSTableViewDelegate>
{
    NSSearchField *searchField;
    NSTableView *fontTable;
    NSTextField *previewTitle;
    NSTextField *previewBox;
    NSPopUpButton *sizePopup;
    NSPopUpButton *rolePopup;
    NSTextField *sysFontLabel;
    NSTextField *statusLabel;
    NSButton *removeBtn;

    NSMutableArray *allFamilies;
    NSMutableArray *filteredFamilies;
    NSMutableDictionary *userFontFiles; /* family -> filePath in ~/Library/Fonts */
    NSMutableDictionary *sysFontFiles;  /* family -> filePath in /Library/Fonts */
}
@end

@implementation PuntaFontsPane

- (void) dealloc
{
    [allFamilies release];
    [filteredFamilies release];
    [userFontFiles release];
    [sysFontFiles release];
    [super dealloc];
}

- (void) _scanFonts
{
    [allFamilies removeAllObjects];
    [userFontFiles removeAllObjects];
    [sysFontFiles removeAllObjects];

    NSMutableSet *seen = [NSMutableSet set];
    int rc = 0;
    NSString *fc = capFontCmd(@"fc-list --format='%{family}|%{file}\n' 2>/dev/null", &rc);
    NSString *userFontDir = [[NSHomeDirectory() stringByAppendingPathComponent: @"Library/Fonts"] stringByStandardizingPath];
    NSString *sysFontDir  = @"/Library/Fonts";
    NSString *userPrefix  = [userFontDir stringByAppendingString: @"/"];
    NSString *sysPrefix   = [sysFontDir stringByAppendingString: @"/"];

    NSArray *lines = [fc componentsSeparatedByString: @"\n"];
    NSUInteger i;
    for (i = 0; i < [lines count]; i++) {
        NSString *line = [lines objectAtIndex: i];
        NSRange sep = [line rangeOfString: @"|"];
        if (sep.location == NSNotFound) continue;
        NSString *famRaw = [line substringToIndex: sep.location];
        NSString *filePath = [[[line substringFromIndex: sep.location + 1]
                              stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]]
                              stringByStandardizingPath];
        BOOL inUser = [filePath hasPrefix: userPrefix];
        BOOL inSys  = [filePath hasPrefix: sysPrefix];
        if (!inUser && !inSys) continue; /* Ignore Linux system fonts */

        /* fc-list may output comma-separated family aliases; take first */
        NSRange comma = [famRaw rangeOfString: @","];
        NSString *fam = (comma.location != NSNotFound) ? [famRaw substringToIndex: comma.location] : famRaw;
        fam = [fam stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([fam length] == 0) continue;

        if (![seen containsObject: fam]) {
            [seen addObject: fam];
            [allFamilies addObject: fam];
        }
        if (inUser && ![userFontFiles objectForKey: fam]) {
            [userFontFiles setObject: filePath forKey: fam];
        } else if (inSys && ![sysFontFiles objectForKey: fam]) {
            [sysFontFiles setObject: filePath forKey: fam];
        }
    }

    [allFamilies sortUsingFunction: compareFontNames context: NULL];
    [self _applyFilter];
}

- (void) _applyFilter
{
    [filteredFamilies removeAllObjects];
    NSString *q = searchField ? [[searchField stringValue] stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    NSUInteger i;
    for (i = 0; i < [allFamilies count]; i++) {
        NSString *f = [allFamilies objectAtIndex: i];
        if ([q length] == 0 || [f rangeOfString: q options: NSCaseInsensitiveSearch].location != NSNotFound) {
            [filteredFamilies addObject: f];
        }
    }
    [fontTable reloadData];
    if ([filteredFamilies count] > 0 && [fontTable selectedRow] < 0) {
        [fontTable selectRowIndexes: [NSIndexSet indexSetWithIndex: 0] byExtendingSelection: NO];
    }
    [self _updatePreview];
}

- (NSString *) _selectedFamily
{
    NSInteger row = [fontTable selectedRow];
    if (row < 0 || row >= (NSInteger)[filteredFamilies count]) return nil;
    return [filteredFamilies objectAtIndex: (NSUInteger)row];
}

- (void) _updatePreview
{
    NSString *fam = [self _selectedFamily];
    if (!fam) {
        [previewTitle setStringValue: PUNTAL(@"No font selected", @"No font selected")];
        [previewBox setStringValue: @""];
        [removeBtn setEnabled: NO];
        return;
    }

    CGFloat ptSize = [[sizePopup titleOfSelectedItem] floatValue];
    if (ptSize < 8.0) ptSize = 16.0;

    NSFont *font = [NSFont fontWithName: fam size: ptSize];
    if (!font) {
        font = [[NSFontManager sharedFontManager] fontWithFamily: fam traits: 0 weight: 5 size: ptSize];
    }
    if (!font) font = [NSFont systemFontOfSize: ptSize];

    BOOL isUser = ([userFontFiles objectForKey: fam] != nil);
    BOOL isSys  = ([sysFontFiles objectForKey: fam] != nil);
    NSString *scope = isUser ? @"  [User]" : (isSys ? @"  [All Users]" : @"");
    [previewTitle setStringValue: [NSString stringWithFormat: @"%@  (%.0f pt)%@",
                                   fam, ptSize, scope]];
    [previewBox setFont: font];
    [previewBox setStringValue:
        @"AaBbCcDdEeFfGgHhIiJjKkLlMmNnOoPpQqRrSsTtUuVvWwXxYyZz\n"
        @"0123456789  !@#$%&*()  ÇĞİÖŞÜ çğıöşü\n"
        @"The quick brown fox jumps over the lazy dog."];

    [removeBtn setEnabled: (isUser || isSys)];
}

- (void) _refreshSystemFontLabel
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud synchronize];
    NSString *role = [rolePopup titleOfSelectedItem] ?: @"";
    NSInteger rIdx = [rolePopup indexOfSelectedItem];
    NSString *key = (rIdx == 1) ? @"NSBoldFont" : ((rIdx == 2) ? @"NSUserFixedPitchFont" : @"NSFont");

    NSString *cur = [ud stringForKey: key];
    if (!cur || [cur length] == 0) cur = @"(System Default)";
    [sysFontLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Current %@: %@", @"Current %@: %@"), role, cur]];
}

- (NSView *) loadMainView
{
    if (_mainView) return _mainView;
    allFamilies = [[NSMutableArray alloc] init];
    filteredFamilies = [[NSMutableArray alloc] init];
    userFontFiles = [[NSMutableDictionary alloc] init];
    sysFontFiles = [[NSMutableDictionary alloc] init];

    NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 580, 410)] autorelease];

    NSTextField *hdr = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 378, 280, 20)] autorelease];
    [hdr setStringValue: PUNTAL(@"Font Manager & System Fonts", @"Font Manager & System Fonts")];
    [hdr setFont: [NSFont boldSystemFontOfSize: 13.0]];
    [hdr setBezeled: NO]; [hdr setDrawsBackground: NO]; [hdr setEditable: NO];
    [v addSubview: hdr];

    searchField = [[[NSSearchField alloc] initWithFrame: NSMakeRect(16, 344, 210, 24)] autorelease];
    [searchField setDelegate: (id<NSTextFieldDelegate>)self];
    [[searchField cell] setPlaceholderString: PUNTAL(@"Search fonts...", @"Search fonts...")];
    [v addSubview: searchField];

    NSButton *instBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(236, 343, 114, 26)] autorelease];
    [instBtn setTitle: PUNTAL(@"+ Install Font...", @"+ Install Font...")];
    [instBtn setTarget: self]; [instBtn setAction: @selector(onInstallFont:)];
    [v addSubview: instBtn];

    removeBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(356, 343, 94, 26)] autorelease];
    [removeBtn setTitle: PUNTAL(@"Remove", @"Remove")];
    [removeBtn setTarget: self]; [removeBtn setAction: @selector(onRemoveFont:)];
    [v addSubview: removeBtn];

    sizePopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(460, 343, 104, 26) pullsDown: NO] autorelease];
    [sizePopup addItemsWithTitles: [NSArray arrayWithObjects: @"12 pt", @"16 pt", @"20 pt", @"26 pt", @"32 pt", nil]];
    [sizePopup selectItemWithTitle: @"16 pt"];
    [sizePopup setTarget: self]; [sizePopup setAction: @selector(onChangeSize:)];
    [v addSubview: sizePopup];

    /* Left: Installed Font List */
    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(16, 116, 210, 218)] autorelease];
    [sv setHasVerticalScroller: YES];
    [sv setAutohidesScrollers: YES];
    [sv setBorderType: NSBezelBorder];

    fontTable = [[[PuntaFontTableView alloc] initWithFrame: NSMakeRect(0, 0, 192, 218)] autorelease];
    NSTableColumn *col = [[[NSTableColumn alloc] initWithIdentifier: @"family"] autorelease];
    [[col headerCell] setStringValue: PUNTAL(@"Installed Fonts", @"Installed Fonts")];
    [col setWidth: 188];
    [fontTable addTableColumn: col];
    [fontTable setDataSource: self];
    [fontTable setDelegate: self];
    [fontTable setAllowsEmptySelection: NO];
    [fontTable setRowHeight: 20.0];
    [sv setDocumentView: fontTable];
    [v addSubview: sv];

    /* Right: Live Preview */
    previewTitle = [[[NSTextField alloc] initWithFrame: NSMakeRect(238, 314, 326, 18)] autorelease];
    [previewTitle setFont: [NSFont boldSystemFontOfSize: 11.5]];
    [previewTitle setBezeled: NO]; [previewTitle setDrawsBackground: NO]; [previewTitle setEditable: NO];
    [v addSubview: previewTitle];

    previewBox = [[[NSTextField alloc] initWithFrame: NSMakeRect(238, 116, 326, 192)] autorelease];
    [previewBox setEditable: NO];
    [previewBox setSelectable: YES];
    [previewBox setBezeled: YES];
    [previewBox setDrawsBackground: YES];
    [previewBox setBackgroundColor: [NSColor whiteColor]];
    [v addSubview: previewBox];

    /* Bottom: Visual System Font Assignment */
    NSBox *sysBox = [[[NSBox alloc] initWithFrame: NSMakeRect(16, 30, 548, 76)] autorelease];
    [sysBox setTitle: PUNTAL(@"System Visual Fonts", @"System Visual Fonts")];
    [sysBox setTitleFont: [NSFont boldSystemFontOfSize: 11.5]];
    [v addSubview: sysBox];

    rolePopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(12, 22, 152, 26) pullsDown: NO] autorelease];
    [rolePopup addItemsWithTitles: [NSArray arrayWithObjects:
        PUNTAL(@"Default Font", @"Default Font"), PUNTAL(@"Bold Font", @"Bold Font"), PUNTAL(@"Fixed / Mono Font", @"Fixed / Mono Font"), nil]];
    [rolePopup setTarget: self]; [rolePopup setAction: @selector(onChangeRole:)];
    [sysBox addSubview: rolePopup];

    sysFontLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(172, 26, 184, 18)] autorelease];
    [sysFontLabel setFont: [NSFont systemFontOfSize: 10.5]];
    [sysFontLabel setBezeled: NO]; [sysFontLabel setDrawsBackground: NO]; [sysFontLabel setEditable: NO];
    [sysBox addSubview: sysFontLabel];

    NSButton *setSysBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(362, 22, 102, 26)] autorelease];
    [setSysBtn setTitle: PUNTAL(@"Use Selected", @"Use Selected")];
    [setSysBtn setTarget: self]; [setSysBtn setAction: @selector(onSetSystemFont:)];
    [sysBox addSubview: setSysBtn];

    NSButton *rstBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(470, 22, 64, 26)] autorelease];
    [rstBtn setTitle: PUNTAL(@"Reset", @"Reset")];
    [rstBtn setTarget: self]; [rstBtn setAction: @selector(onResetSystemFont:)];
    [sysBox addSubview: rstBtn];

    statusLabel = [[[NSTextField alloc] initWithFrame: NSMakeRect(16, 8, 548, 16)] autorelease];
    [statusLabel setFont: [NSFont systemFontOfSize: 10.5]];
    [statusLabel setTextColor: [NSColor darkGrayColor]];
    [statusLabel setBezeled: NO]; [statusLabel setDrawsBackground: NO]; [statusLabel setEditable: NO];
    [v addSubview: statusLabel];

    [self _scanFonts];
    [self _refreshSystemFontLabel];

    _mainView = [v retain];
    return v;
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
    return (NSInteger)[filteredFamilies count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    if (row < 0 || row >= (NSInteger)[filteredFamilies count]) return @"";
    return [filteredFamilies objectAtIndex: (NSUInteger)row];
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell forTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    if ([cell isKindOfClass: [NSTextFieldCell class]]) {
        BOOL sel = [tv isRowSelected: row];
        [(NSTextFieldCell *)cell setDrawsBackground: NO];
        [(NSTextFieldCell *)cell setTextColor: (sel ? [NSColor whiteColor] : [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0])];
    }
}

- (void) tableViewSelectionDidChange: (NSNotification *)note
{
    [self _updatePreview];
}

- (void) controlTextDidChange: (NSNotification *)note
{
    if ([note object] == searchField) {
        [self _applyFilter];
    }
}

- (void) onChangeSize: (id)sender { [self _updatePreview]; }
- (void) onChangeRole: (id)sender { [self _refreshSystemFontLabel]; }

static NSString *shQuoteFontArg(NSString *s)
{
    NSString *esc = [s stringByReplacingOccurrencesOfString: @"'" withString: @"'\"'\"'"];
    return [NSString stringWithFormat: @"'%@'", esc];
}

- (void) onInstallFont: (id)sender
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setAllowsMultipleSelection: YES];
    [op setCanChooseFiles: YES];
    [op setCanChooseDirectories: NO];
    NSArray *types = [NSArray arrayWithObjects: @"ttf", @"otf", @"ttc", @"TTF", @"OTF", @"TTC", nil];
    if ([op runModalForTypes: types] != NSOKButton || [[op filenames] count] == 0) return;

    NSInteger scopeRes = NSRunAlertPanel(PUNTAL(@"Install Font", @"Install Font"),
                                         PUNTAL(@"Install the selected %lu font file(s) only for your account, or for all users on this computer?", @"Install the selected %lu font file(s) only for your account, or for all users on this computer?"),
                                         PUNTAL(@"Only for Me", @"Only for Me"),
                                         PUNTAL(@"For All Users", @"For All Users"),
                                         PUNTAL(@"Cancel", @"Cancel"),
                                         (unsigned long)[[op filenames] count]);
    if (scopeRes != NSAlertDefaultReturn && scopeRes != NSAlertAlternateReturn) return;
    BOOL forAllUsers = (scopeRes == NSAlertAlternateReturn);

    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *files = [op filenames];
    NSUInteger i, copied = 0;

    if (!forAllUsers) {
        NSString *userDir = [NSHomeDirectory() stringByAppendingPathComponent: @"Library/Fonts"];
        [fm createDirectoryAtPath: userDir withIntermediateDirectories: YES attributes: nil error: NULL];
        for (i = 0; i < [files count]; i++) {
            NSString *src = [files objectAtIndex: i];
            NSString *dst = [userDir stringByAppendingPathComponent: [src lastPathComponent]];
            [fm removeItemAtPath: dst error: NULL];
            if ([fm copyItemAtPath: src toPath: dst error: NULL]) copied++;
        }
        int rc = 0;
        capFontCmd([NSString stringWithFormat: @"fc-cache -f %@ >/dev/null 2>&1", shQuoteFontArg(userDir)], &rc);
        [self _scanFonts];
        [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"FontsInstalledUserFmt", @"Installed %lu font(s) for current user (~/Library/Fonts)"), (unsigned long)copied]];
    } else {
        NSString *sysDir = @"/Library/Fonts";
        if ([fm isWritableFileAtPath: sysDir]) {
            [fm createDirectoryAtPath: sysDir withIntermediateDirectories: YES attributes: nil error: NULL];
            for (i = 0; i < [files count]; i++) {
                NSString *src = [files objectAtIndex: i];
                NSString *dst = [sysDir stringByAppendingPathComponent: [src lastPathComponent]];
                [fm removeItemAtPath: dst error: NULL];
                if ([fm copyItemAtPath: src toPath: dst error: NULL]) {
                    chmod([dst UTF8String], 0644);
                    copied++;
                }
            }
            int rc = 0;
            capFontCmd(@"fc-cache -f /Library/Fonts >/dev/null 2>&1", &rc);
        } else {
            NSMutableString *cmd = [NSMutableString stringWithString: @"mkdir -p /Library/Fonts && chmod 755 /Library/Fonts"];
            for (i = 0; i < [files count]; i++) {
                NSString *src = [files objectAtIndex: i];
                NSString *dst = [sysDir stringByAppendingPathComponent: [src lastPathComponent]];
                [cmd appendFormat: @" && cp -f %@ %@ && chmod 644 %@",
                    shQuoteFontArg(src), shQuoteFontArg(dst), shQuoteFontArg(dst)];
            }
            [cmd appendString: @" && fc-cache -f /Library/Fonts >/dev/null 2>&1"];
            NSString *esc = [cmd stringByReplacingOccurrencesOfString: @"'" withString: @"'\\''"];
            int rc = 0;
            capFontCmd([NSString stringWithFormat: @"sudo -n /bin/sh -c '%@' >/dev/null 2>&1 || SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A /bin/sh -c '%@'", esc, esc], &rc);
            if (rc == 0) copied = [files count];
        }
        [self _scanFonts];
        [statusLabel setStringValue: (copied > 0)
            ? [NSString stringWithFormat: PUNTAL(@"FontsInstalledSystemFmt", @"Installed %lu font(s) for all users (/Library/Fonts)"), (unsigned long)copied]
            : PUNTAL(@"FontsInstallFailedMsg", @"System font installation cancelled or failed")];
    }
}

- (void) onRemoveFont: (id)sender
{
    NSString *fam = [self _selectedFamily];
    if (!fam) return;
    NSString *fp = [userFontFiles objectForKey: fam];
    BOOL isSys = NO;
    if (!fp) {
        fp = [sysFontFiles objectForKey: fam];
        isSys = (fp != nil);
    }
    if (!fp) return;

    if (isSys) {
        NSInteger res = NSRunAlertPanel(PUNTAL(@"Remove System Font", @"Remove System Font"),
                                        PUNTAL(@"Remove \"%@\" from /Library/Fonts for all users?", @"Remove \"%@\" from /Library/Fonts for all users?"),
                                        PUNTAL(@"Remove", @"Remove"),
                                        PUNTAL(@"Cancel", @"Cancel"), nil, fam);
        if (res != NSAlertDefaultReturn) return;
        NSFileManager *fm = [NSFileManager defaultManager];
        if ([fm isWritableFileAtPath: fp]) {
            [fm removeItemAtPath: fp error: NULL];
        } else {
            NSString *cmd = [NSString stringWithFormat: @"rm -f %@ && fc-cache -f /Library/Fonts >/dev/null 2>&1", shQuoteFontArg(fp)];
            NSString *esc = [cmd stringByReplacingOccurrencesOfString: @"'" withString: @"'\\''"];
            int rc = 0;
            capFontCmd([NSString stringWithFormat: @"sudo -n /bin/sh -c '%@' >/dev/null 2>&1 || SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A /bin/sh -c '%@'", esc, esc], &rc);
            if (rc != 0) return;
        }
        int rc = 0;
        capFontCmd(@"fc-cache -f /Library/Fonts >/dev/null 2>&1", &rc);
    } else {
        [[NSFileManager defaultManager] removeItemAtPath: fp error: NULL];
        int rc = 0;
        capFontCmd(@"fc-cache -f >/dev/null 2>&1", &rc);
    }
    [self _scanFonts];
    [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Removed %@ font: %@", @"Removed %@ font: %@"), (isSys ? PUNTAL(@"system", @"system") : PUNTAL(@"user", @"user")), fam]];
}

- (void) onSetSystemFont: (id)sender
{
    NSString *fam = [self _selectedFamily];
    if (!fam) return;
    NSString *role = [rolePopup titleOfSelectedItem] ?: @"";
    NSInteger rIdx = [rolePopup indexOfSelectedItem];
    NSString *key = (rIdx == 1) ? @"NSBoldFont" : ((rIdx == 2) ? @"NSUserFixedPitchFont" : @"NSFont");

    int rc = 0;
    capFontCmd([NSString stringWithFormat: @"defaults write NSGlobalDomain %@ '%@'", key, fam], &rc);
    [self _refreshSystemFontLabel];
    [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"FontRoleSetFmt", @"%@ set to %@ (applies to newly launched apps)"), role, fam]];
}

- (void) onResetSystemFont: (id)sender
{
    NSString *role = [rolePopup titleOfSelectedItem] ?: @"";
    NSInteger rIdx = [rolePopup indexOfSelectedItem];
    NSString *key = (rIdx == 1) ? @"NSBoldFont" : ((rIdx == 2) ? @"NSUserFixedPitchFont" : @"NSFont");

    int rc = 0;
    capFontCmd([NSString stringWithFormat: @"defaults delete NSGlobalDomain %@ >/dev/null 2>&1", key], &rc);
    [self _refreshSystemFontLabel];
    [statusLabel setStringValue: [NSString stringWithFormat: PUNTAL(@"Reset %@ to system default", @"Reset %@ to system default"), role]];
}
@end
