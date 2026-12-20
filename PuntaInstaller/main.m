#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaIcons/PuntaIconLoader.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>

static NSString *instRunCap(NSString *cmd)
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

@interface PuntaInstallerApp : NSObject <NSApplicationDelegate>
{
    NSWindow            *win;
    NSView              *contentHost;
    NSTextField         *stepTitleLbl;
    NSTextField         *stepSubLbl;
    NSButton            *backBtn;
    NSButton            *nextBtn;
    NSInteger            curStep; /* 0..5 */

    /* Step 0: Welcome */
    NSPopUpButton       *langPopup;
    NSPopUpButton       *kbPopup;
    NSPopUpButton       *tzPopup;
    NSTextField         *sysInfoLbl;

    /* Step 1: Disk & Recovery */
    NSPopUpButton       *diskPopup;
    NSMutableArray      *disks; /* @[ @{dev, desc} ] */
    NSPopUpButton       *modePopup;
    NSMutableArray      *modeKeys;       /* @"upgrade", @"alongside", @"erase" */
    NSPopUpButton       *spacePopup;
    NSMutableArray      *spaceOptions;   /* @[ @{id, mode, desc, maxGB, isFree} ] */
    NSMutableArray      *upgradeOptions; /* @[ @{id, mode, desc, maxGB, isFree} ] */
    NSButton            *diskUtilBtn;
    NSTextField         *sizeLbl;
    NSSlider            *sizeSlider;
    NSButton            *recoveryChk;
    NSTextField         *recoveryWarnLbl;

    /* Step 2: Account */
    NSTextField         *fullNameField;
    NSTextField         *userField;
    NSSecureTextField   *passField;
    NSSecureTextField   *pass2Field;
    NSTextField         *hostField;
    NSButton            *autoLoginChk;

    /* Step 3: Summary */
    NSTextView          *summaryText;

    /* Step 4: Installing */
    NSProgressIndicator *progBar;
    NSTextField         *progLbl;
    NSTextView          *logView;
    BOOL                 isInstalling;
    BOOL                 installSucceeded;

    /* Step 5: Complete */
    NSTextField         *doneLbl;
    NSScrollView        *failLogScroll;
    NSTextView          *failLogView;
    NSButton            *rebootBtn;

    /* Saved choices */
    NSString            *chosenLang;
    NSString            *chosenKb;
    NSString            *chosenTz;
    NSString            *chosenMode;      /* @"alongside" or @"erase" */
    NSString            *chosenDisk;
    NSString            *chosenDiskDesc;
    NSString            *chosenShrinkPart;/* @"FREE" or @"/dev/..." */
    NSString            *chosenSpaceDesc;
    NSInteger            chosenSizeGB;
    BOOL                 chosenRecovery;
    NSString            *chosenFullName;
    NSString            *chosenUser;
    NSString            *chosenPass;
    NSString            *chosenHost;
    BOOL                 chosenAutoLogin;

    NSArray             *stepViews;
}
@end

@implementation PuntaInstallerApp

- (id) init
{
    self = [super init];
    if (self) {
        disks = [[NSMutableArray alloc] init];
        modeKeys = [[NSMutableArray alloc] init];
        spaceOptions = [[NSMutableArray alloc] init];
        upgradeOptions = [[NSMutableArray alloc] init];
        curStep = 0;
        chosenLang = [@"tr" retain];
        chosenKb = [@"tr" retain];
        chosenMode = [@"alongside" retain];
        chosenSizeGB = 30;
        chosenRecovery = YES; /* Default ON as requested */
        chosenHost = [@"punta" retain];
        chosenAutoLogin = NO;
    }
    return self;
}

- (void) dealloc
{
    [disks release];
    [spaceOptions release];
    [stepViews release];
    [chosenLang release];
    [chosenKb release];
    [chosenMode release];
    [chosenDisk release];
    [chosenDiskDesc release];
    [chosenShrinkPart release];
    [chosenSpaceDesc release];
    [chosenFullName release];
    [chosenUser release];
    [chosenPass release];
    [chosenHost release];
    [super dealloc];
}

- (NSTextField *) _label: (NSString *)txt frame: (NSRect)f bold: (BOOL)b size: (CGFloat)sz
{
    NSTextField *l = [[[NSTextField alloc] initWithFrame: f] autorelease];
    [l setStringValue: txt ?: @""];
    [l setFont: b ? [NSFont boldSystemFontOfSize: sz] : [NSFont systemFontOfSize: sz]];
    [l setBezeled: NO];
    [l setDrawsBackground: NO];
    [l setEditable: NO];
    [l setSelectable: NO];
    return l;
}

- (void) _scanDisks
{
    [disks removeAllObjects];
    [diskPopup removeAllItems];

    NSString *liveDev = [instRunCap(@"findmnt -n -o SOURCE /run/live/medium 2>/dev/null")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *liveDisk = @"";
    if ([liveDev length] > 0) {
        liveDisk = [instRunCap([NSString stringWithFormat: @"lsblk -no PKNAME %@ 2>/dev/null | head -n1", puntaShellQuote(liveDev)])
            stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }

    NSString *out = instRunCap(@"lsblk -dnpo NAME,SIZE,TYPE,TRAN,MODEL 2>/dev/null");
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
        if ([dev hasPrefix: @"/dev/loop"] || [dev hasPrefix: @"/dev/sr"] ||
            [dev hasPrefix: @"/dev/zram"] || [dev hasPrefix: @"/dev/fd"] ||
            [dev hasPrefix: @"/dev/ram"]  || [dev hasPrefix: @"/dev/nbd"]) continue;
        if ([liveDisk length] > 0 && [dev isEqualToString: [@"/dev/" stringByAppendingString: liveDisk]]) continue;
        NSString *szBytesStr = [instRunCap([NSString stringWithFormat: @"lsblk -dbno SIZE %@ 2>/dev/null | head -n1", puntaShellQuote(dev)])
            stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        unsigned long long szBytes = strtoull([szBytesStr UTF8String], NULL, 10);
        if (szBytes < 6442450944ULL) continue; /* Kurulum motoruyla uyumlu: en az 6144 MiB */

        NSString *extra = ([toks count] > 3)
            ? [[toks subarrayWithRange: NSMakeRange(3, [toks count] - 3)] componentsJoinedByString: @" "]
            : @"Disk";
        NSString *desc = [NSString stringWithFormat: @"%@  (%@ — %@)", dev, size, extra];
        [disks addObject: [NSDictionary dictionaryWithObjectsAndKeys: dev, @"dev", desc, @"desc", nil]];
        [diskPopup addItemWithTitle: desc];
    }

    if ([disks count] == 0) {
        [diskPopup addItemWithTitle: PUNTAL(@"NoTargetDisks", @"No eligible target disks found")];
        [diskPopup setEnabled: NO];
    } else {
        [diskPopup setEnabled: YES];
    }
    [self _scanSpacesForSelectedDisk];
}

- (NSString *) _currentModeKey
{
    NSInteger mi = [modePopup indexOfSelectedItem];
    if (mi >= 0 && mi < (NSInteger)[modeKeys count]) {
        return [modeKeys objectAtIndex: (NSUInteger)mi];
    }
    return @"erase";
}

- (void) _populateSpacePopupForCurrentMode
{
    NSString *mk = [self _currentModeKey];
    [spacePopup removeAllItems];
    NSArray *src = [mk isEqualToString: @"upgrade"] ? upgradeOptions : spaceOptions;
    NSUInteger i;
    for (i = 0; i < [src count]; i++) {
        [spacePopup addItemWithTitle: [[src objectAtIndex: i] objectForKey: @"desc"] ?: @"—"];
    }
    if ([src count] == 0) {
        [spacePopup addItemWithTitle: PUNTAL(@"NoAlongsideOption", @"None available (open Disk Utility or use Erase Disk)")];
    }
}

- (void) _syncAlongsideControls
{
    NSString *mk = [self _currentModeKey];
    BOOL isUpgrade = [mk isEqualToString: @"upgrade"];
    BOOL alongside = [mk isEqualToString: @"alongside"];
    NSArray *activeOpts = isUpgrade ? upgradeOptions : spaceOptions;
    [spacePopup setEnabled: ((isUpgrade || alongside) && [activeOpts count] > 0)];
    [recoveryChk setEnabled: !isUpgrade];
    BOOL canResize = NO;
    if (isUpgrade) {
        [sizeLbl setStringValue: PUNTAL(@"UpgradeSafeNote", @"All existing user accounts, /Users files, preferences, and /etc/fstab will be preserved. Only Punta OS system files and bootloader will be upgraded or repaired.")];
    } else if (alongside && [spaceOptions count] > 0) {
        NSInteger si = [spacePopup indexOfSelectedItem];
        if (si >= 0 && si < (NSInteger)[spaceOptions count]) {
            NSDictionary *opt = [spaceOptions objectAtIndex: (NSUInteger)si];
            BOOL isFree = [[opt objectForKey: @"isFree"] boolValue];
            NSInteger maxGB = [[opt objectForKey: @"maxGB"] integerValue];
            if (!isFree && maxGB >= 12) {
                canResize = YES;
                [sizeSlider setMinValue: 12.0];
                [sizeSlider setMaxValue: (double)maxGB];
                NSInteger cur = (NSInteger)[sizeSlider intValue];
                if (cur < 12 || cur > maxGB) cur = (maxGB >= 30) ? 30 : maxGB;
                [sizeSlider setIntValue: (int)cur];
                [sizeLbl setStringValue: [NSString stringWithFormat:
                    PUNTAL(@"PuntaSizeFmt", @"Space for Punta OS: %ld GB (shrinking selected partition safely)"), (long)cur]];
            } else if (isFree) {
                [sizeLbl setStringValue: [NSString stringWithFormat:
                    PUNTAL(@"UsingFreeSpaceFmt", @"Using %ld GB unallocated free space (no existing partition touched)"), (long)maxGB]];
            }
        }
    } else if (!alongside) {
        [sizeLbl setStringValue: PUNTAL(@"EraseEntireDiskHint", @"Entire selected disk will be erased and formatted for Punta OS.")];
    } else {
        [sizeLbl setStringValue: PUNTAL(@"NoAlongsideSpaceHint", @"No free space or shrinkable NTFS/ext4 partition found; choose Erase Disk.")];
    }
    [sizeSlider setEnabled: canResize];
}

- (void) _scanSpacesForSelectedDisk
{
    [spaceOptions removeAllObjects];
    [upgradeOptions removeAllObjects];
    [modeKeys removeAllObjects];
    [modePopup removeAllItems];
    [spacePopup removeAllItems];
    NSInteger di = [diskPopup indexOfSelectedItem];
    if (di < 0 || di >= (NSInteger)[disks count]) {
        [modePopup addItemWithTitle: PUNTAL(@"EraseEntireDiskMode", @"Erase entire disk and install Punta OS")];
        [modeKeys addObject: @"erase"];
        [spacePopup addItemWithTitle: @"—"];
        [self _syncAlongsideControls];
        return;
    }
    NSString *dev = [[disks objectAtIndex: (NSUInteger)di] objectForKey: @"dev"];
    NSString *qDev = puntaShellQuote(dev);

    /* 1. Check largest unallocated free space >= 8 GB via parted */
    NSString *freeMBStr = [instRunCap([NSString stringWithFormat:
        @"(sudo -n parted -sm %@ unit MiB print free 2>/dev/null || parted -sm %@ unit MiB print free 2>/dev/null) | awk -F: '$5~/^free/{gsub(/MiB/,\"\",$4); if($4+0>m)m=$4+0} END{printf \"%%d\", m}'",
        qDev, qDev]) stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSInteger freeGB = [freeMBStr integerValue] / 1024;
    if (freeGB >= 8) {
        NSString *desc = [NSString stringWithFormat: PUNTAL(@"FreeSpaceOptFmt", @"Unallocated Free Space (%ld GB) — Recommended"), (long)freeGB];
        [spaceOptions addObject: [NSDictionary dictionaryWithObjectsAndKeys:
            @"FREE", @"id", @"alongside", @"mode", desc, @"desc",
            [NSNumber numberWithInteger: freeGB], @"maxGB",
            [NSNumber numberWithBool: YES], @"isFree", nil]];
    }

    /* 2. Parse partitions with lsblk -bnP (KEY="VAL") — NOTE: never combine -l with -P (mutually exclusive!) */
    NSString *pOut = instRunCap([NSString stringWithFormat:
        @"(sudo -n lsblk -bnP -o NAME,SIZE,FSTYPE,TYPE,LABEL %@ 2>/dev/null || lsblk -bnP -o NAME,SIZE,FSTYPE,TYPE,LABEL %@ 2>/dev/null)", qDev, qDev]);
    NSArray *lines = [pOut componentsSeparatedByString: @"\n"];
    NSUInteger i;
    for (i = 0; i < [lines count]; i++) {
        NSString *ln = [[lines objectAtIndex: i] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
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
        NSString *pName = [kv objectForKey: @"NAME"] ?: @"";
        if ([pName length] == 0) continue;
        if (![pName hasPrefix: @"/dev/"]) pName = [@"/dev/" stringByAppendingString: pName];
        long long bytes = [[kv objectForKey: @"SIZE"] longLongValue];
        NSString *fs    = [[kv objectForKey: @"FSTYPE"] lowercaseString] ?: @"";
        NSString *ptype = [kv objectForKey: @"TYPE"] ?: @"";
        NSString *pLbl  = [kv objectForKey: @"LABEL"] ?: @"";
        if (![ptype isEqualToString: @"part"]) continue;
        if ([fs length] == 0) {
            fs = [[instRunCap([NSString stringWithFormat: @"sudo -n blkid -o value -s TYPE %@ 2>/dev/null", puntaShellQuote(pName)])
                stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString] ?: @"";
        }
        if ([pLbl length] == 0) {
            pLbl = [instRunCap([NSString stringWithFormat: @"sudo -n blkid -o value -s LABEL %@ 2>/dev/null", puntaShellQuote(pName)])
                stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
        }
        NSInteger totalGB = (NSInteger)(bytes / (1024LL * 1024LL * 1024LL));

        if ([fs isEqualToString: @"ext4"] && totalGB >= 6) {
            BOOL isPunta = [pLbl isEqualToString: @"PUNTA_ROOT"];
            if (!isPunta) {
                NSString *probe = instRunCap([NSString stringWithFormat:
                    @"(sudo -n debugfs -R 'stat /usr/local/bin/puntawm' %@ 2>/dev/null || debugfs -R 'stat /usr/local/bin/puntawm' %@ 2>/dev/null) | grep -q 'Inode:' && echo YES || true",
                    puntaShellQuote(pName), puntaShellQuote(pName)]);
                if ([probe rangeOfString: @"YES"].location != NSNotFound) isPunta = YES;
            }
            if (isPunta) {
                NSString *uDesc = [NSString stringWithFormat:
                    PUNTAL(@"UpgradePuntaOptFmt", @"Upgrade / Repair Punta OS on %@ (%ld GB) — Keeps user files"),
                    pName, (long)totalGB];
                [upgradeOptions addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                    pName, @"id", @"upgrade", @"mode", uDesc, @"desc",
                    [NSNumber numberWithInteger: totalGB], @"maxGB",
                    [NSNumber numberWithBool: YES], @"isFree", nil]];
            }
            NSString *pDesc = [NSString stringWithFormat: PUNTAL(@"UsePartitionOptFmt", @"Use partition %@ directly — ext4 (%ld GB)"), pName, (long)totalGB];
            [spaceOptions addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                pName, @"id", @"partition", @"mode", pDesc, @"desc",
                [NSNumber numberWithInteger: totalGB], @"maxGB",
                [NSNumber numberWithBool: YES], @"isFree", nil]];
        }
        if (([fs isEqualToString: @"ntfs"] || [fs isEqualToString: @"ext4"]) && totalGB >= 18) {
            NSInteger maxShrinkGB = totalGB - 8;
            NSString *desc = [NSString stringWithFormat: @"%@ — %@ (%ld GB)", pName, [fs uppercaseString], (long)totalGB];
            [spaceOptions addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                pName, @"id", @"alongside", @"mode", desc, @"desc",
                [NSNumber numberWithInteger: maxShrinkGB], @"maxGB",
                [NSNumber numberWithBool: NO], @"isFree", nil]];
        }
    }

    NSString *curRootDev = [instRunCap(@"findmnt -n -o SOURCE / 2>/dev/null")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *curRootDisk = @"";
    if ([curRootDev hasPrefix: @"/dev/"]) {
        NSString *pk = [instRunCap([NSString stringWithFormat: @"lsblk -no PKNAME %@ 2>/dev/null | head -n1", puntaShellQuote(curRootDev)])
            stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([pk length] > 0) curRootDisk = [@"/dev/" stringByAppendingString: pk];
    }
    BOOL isRunningDisk = ([curRootDisk length] > 0 && [dev isEqualToString: curRootDisk]);

    if ([upgradeOptions count] > 0) {
        [modePopup addItemWithTitle: PUNTAL(@"UpgradeRepairMode", @"Upgrade / Repair Existing Punta OS")];
        [modeKeys addObject: @"upgrade"];
    }
    if (!isRunningDisk) {
        [modePopup addItemWithTitle: PUNTAL(@"InstallAlongsideMode", @"Install alongside existing OS (Dual-Boot)")];
        [modeKeys addObject: @"alongside"];
        [modePopup addItemWithTitle: PUNTAL(@"EraseEntireDiskMode", @"Erase entire disk and install Punta OS")];
        [modeKeys addObject: @"erase"];
    } else if ([modeKeys count] == 0) {
        /* Fallback if running disk has no detected PUNTA_ROOT label yet: offer current root for upgrade */
        if ([curRootDev hasPrefix: @"/dev/"]) {
            NSString *uDesc = [NSString stringWithFormat:
                PUNTAL(@"UpgradePuntaOptFmt", @"Upgrade / Repair Punta OS on %@ (%ld GB) — Keeps user files"),
                curRootDev, (long)0];
            [upgradeOptions addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                curRootDev, @"id", @"upgrade", @"mode", uDesc, @"desc",
                [NSNumber numberWithInteger: 0], @"maxGB",
                [NSNumber numberWithBool: YES], @"isFree", nil]];
        }
        [modePopup addItemWithTitle: PUNTAL(@"UpgradeRepairMode", @"Upgrade / Repair Existing Punta OS")];
        [modeKeys addObject: @"upgrade"];
    }
    [modePopup selectItemAtIndex: 0];

    [self _populateSpacePopupForCurrentMode];
    [self _syncAlongsideControls];
}

- (void) onOpenDiskUtility: (id)sender
{
    NSString *duBin = @"/Applications/DiskUtility.app/DiskUtility";
    if ([[NSFileManager defaultManager] isExecutableFileAtPath: duBin]) {
        [NSTask launchedTaskWithLaunchPath: duBin arguments: [NSArray array]];
    } else {
        [NSTask launchedTaskWithLaunchPath: @"/usr/bin/openapp" arguments: [NSArray arrayWithObject: @"DiskUtility"]];
    }
}

- (void) onDiskChanged: (id)sender      { [self _scanSpacesForSelectedDisk]; }
- (void) onModeChanged: (id)sender      { [self _populateSpacePopupForCurrentMode]; [self _syncAlongsideControls]; }
- (void) onSpaceChanged: (id)sender     { [self _syncAlongsideControls]; }
- (void) onSizeSliderChanged: (id)sender{ [self _syncAlongsideControls]; }

- (void) onRefreshDisks: (id)sender
{
    [self _scanDisks];
}

- (void) onToggleRecovery: (id)sender
{
    BOOL on = ([recoveryChk state] == NSOnState);
    if (on) {
        [recoveryWarnLbl setStringValue: PUNTAL(@"RecoveryOnWarning",
            @"Recommended: Reserves ~2 GB on your disk for offline Punta Recovery so you can repair or reinstall Punta OS anytime without internet or a USB stick.")];
    } else {
        [recoveryWarnLbl setStringValue: PUNTAL(@"RecoveryOffWarning",
            @"Warning: Punta Recovery is disabled. You will save ~2 GB of disk space, but you will need a Punta OS USB stick for offline repair or clean reinstall.")];
    }
}

- (void) _showStep: (NSInteger)step
{
    curStep = step;
    NSUInteger i;
    for (i = 0; i < [stepViews count]; i++) {
        [[stepViews objectAtIndex: i] setHidden: ((NSInteger)i != step)];
    }

    switch (step) {
        case 0:
            [stepTitleLbl setStringValue: PUNTAL(@"InstStep1Title", @"Welcome to Punta OS Installer")];
            [stepSubLbl setStringValue: PUNTAL(@"InstStep1Sub", @"Select your language and keyboard layout to begin.")];
            [backBtn setHidden: YES];
            [nextBtn setHidden: NO];
            [nextBtn setEnabled: YES];
            [nextBtn setTitle: PUNTAL(@"Continue", @"Continue")];
            break;
        case 1:
            [stepTitleLbl setStringValue: PUNTAL(@"InstStep2Title", @"Destination Disk & Recovery")];
            [stepSubLbl setStringValue: PUNTAL(@"InstStep2Sub", @"Choose the disk where Punta OS will be installed.")];
            [backBtn setHidden: NO];
            [backBtn setEnabled: YES];
            [nextBtn setHidden: NO];
            [nextBtn setEnabled: ([disks count] > 0)];
            [nextBtn setTitle: PUNTAL(@"Continue", @"Continue")];
            break;
        case 2:
            [stepTitleLbl setStringValue: PUNTAL(@"InstStep3Title", @"Create Your Account")];
            [stepSubLbl setStringValue: PUNTAL(@"InstStep3Sub", @"Set up your administrator account and computer name.")];
            [backBtn setHidden: NO];
            [backBtn setEnabled: YES];
            [nextBtn setHidden: NO];
            [nextBtn setEnabled: YES];
            [nextBtn setTitle: PUNTAL(@"Continue", @"Continue")];
            break;
        case 3:
            [stepTitleLbl setStringValue: PUNTAL(@"InstStep4Title", @"Ready to Install Punta OS")];
            [stepSubLbl setStringValue: PUNTAL(@"InstStep4Sub", @"Review your settings carefully before erasing the target disk.")];
            [backBtn setHidden: NO];
            [backBtn setEnabled: YES];
            [nextBtn setHidden: NO];
            [nextBtn setEnabled: YES];
            [nextBtn setTitle: PUNTAL(@"InstallNow", @"Install Punta OS")];
            break;
        case 4:
            [stepTitleLbl setStringValue: PUNTAL(@"InstStep5Title", @"Installing Punta OS...")];
            [stepSubLbl setStringValue: PUNTAL(@"InstStep5Sub", @"Please wait while Punta OS is installed to your disk.")];
            [backBtn setHidden: YES];
            [nextBtn setHidden: YES];
            break;
        case 5:
            [stepTitleLbl setStringValue: installSucceeded
                ? PUNTAL(@"InstDoneTitle", @"Installation Complete")
                : PUNTAL(@"InstFailTitle", @"Installation Failed")];
            [stepSubLbl setStringValue: installSucceeded
                ? PUNTAL(@"InstDoneSub", @"Punta OS has been installed. You may now restart your computer.")
                : PUNTAL(@"InstFailSub", @"Check the installation log for details.")];
            [backBtn setHidden: installSucceeded];
            [backBtn setEnabled: !installSucceeded];
            [nextBtn setHidden: NO];
            [nextBtn setEnabled: YES];
            [nextBtn setTitle: PUNTAL(@"Close", @"Close")];
            [rebootBtn setHidden: !installSucceeded];
            break;
    }
}

- (void) _appendLogLine: (NSString *)line
{
    if (!line) return;
    if ([line hasPrefix: @"PROGRESS:"]) {
        NSArray *parts = [line componentsSeparatedByString: @":"];
        if ([parts count] >= 3) {
            int pct = [[parts objectAtIndex: 1] intValue];
            NSString *msg = [[parts subarrayWithRange: NSMakeRange(2, [parts count] - 2)] componentsJoinedByString: @":"];
            [progBar setDoubleValue: (double)pct];
            [progLbl setStringValue: [NSString stringWithFormat: @"%d%% — %@", pct, msg]];
        }
    }
    NSTextStorage *ts = [logView textStorage];
    NSAttributedString *as = [[[NSAttributedString alloc]
        initWithString: [line stringByAppendingString: @"\n"]
            attributes: [NSDictionary dictionaryWithObjectsAndKeys:
                         [NSFont userFixedPitchFontOfSize: 10.5], NSFontAttributeName, nil]] autorelease];
    [ts appendAttributedString: as];
    [logView scrollRangeToVisible: NSMakeRange([ts length], 0)];
}

- (void) _installFinished: (NSNumber *)okNum
{
    isInstalling = NO;
    installSucceeded = [okNum boolValue];
    NSString *fullLog = [logView string] ?: @"";
    NSString *logFile = [puntaRuntimeDir() stringByAppendingPathComponent: @"install.log"];
    [fullLog writeToFile: logFile atomically: YES encoding: NSUTF8StringEncoding error: NULL];

    if (installSucceeded) {
        [doneLbl setStringValue: PUNTAL(@"InstSuccessBody",
            @"Punta OS is ready to use!\n\nRemove your installation USB stick when the computer restarts. "
            @"If you enabled Punta Recovery, you can also select it anytime from System Settings → Startup Disk or the boot menu.")];
        [failLogScroll setHidden: YES];
    } else {
        [doneLbl setStringValue: PUNTAL(@"InstFailBody",
            @"The installation did not finish cleanly. Please review the log and try again.")];
        [failLogView setString: ([fullLog length] > 0 ? fullLog : @"(No output captured)")];
        [failLogScroll setHidden: NO];
    }
    [self _showStep: 5];
}

- (NSString *) _detectSourceMediaPath
{
    NSFileManager *fm = [NSFileManager defaultManager];
    const char *envM = getenv("PUNTA_SOURCE_MEDIA");
    if (envM && envM[0] == '/') {
        NSString *em = [NSString stringWithUTF8String: envM];
        if ([fm fileExistsAtPath: [em stringByAppendingPathComponent: @"live/filesystem.squashfs"]]) {
            return em;
        }
    }
    NSArray *fixed = [NSArray arrayWithObjects: @"/run/live/medium", @"/lib/live/mount/medium", nil];
    NSUInteger i;
    for (i = 0; i < [fixed count]; i++) {
        NSString *m = [fixed objectAtIndex: i];
        if ([fm fileExistsAtPath: [m stringByAppendingPathComponent: @"live/filesystem.squashfs"]]) return m;
    }
    NSString *found = [instRunCap(@"for f in /media/*/*/live/filesystem.squashfs /run/media/*/*/live/filesystem.squashfs /Volumes/*/live/filesystem.squashfs; do [ -f \"$f\" ] && dirname \"$(dirname \"$f\")\" && break; done 2>/dev/null")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([found length] > 0 && [fm fileExistsAtPath: [found stringByAppendingPathComponent: @"live/filesystem.squashfs"]]) {
        return found;
    }
    return @"";
}

- (void) _installWorker: (NSString *)cfgPath
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *backend = @"/usr/local/sbin/punta-install-backend";
    NSString *bundled = [[[NSBundle mainBundle] resourcePath] stringByAppendingPathComponent: @"punta-install-backend"];
    if (bundled && [[NSFileManager defaultManager] fileExistsAtPath: bundled]) {
        backend = bundled;
    }
    NSString *cmd;
    if (geteuid() == 0) {
        cmd = [NSString stringWithFormat: @"/bin/bash %@ %@ 2>&1", puntaShellQuote(backend), puntaShellQuote(cfgPath)];
    } else {
        cmd = [NSString stringWithFormat:
            @"SUDO_ASKPASS=/usr/local/bin/punta-askpass sudo -A /bin/bash %@ %@ 2>&1",
            puntaShellQuote(backend), puntaShellQuote(cfgPath)];
    }
    FILE *fp = popen([cmd UTF8String], "r");
    BOOL ok = NO;
    if (fp) {
        char buf[1024];
        while (fgets(buf, sizeof(buf), fp)) {
            NSString *ln = [[NSString stringWithUTF8String: buf]
                stringByTrimmingCharactersInSet: [NSCharacterSet newlineCharacterSet]];
            if (ln) {
                if ([ln isEqualToString: @"DONE"]) ok = YES;
                [self performSelectorOnMainThread: @selector(_appendLogLine:) withObject: ln waitUntilDone: NO];
            }
        }
        int rc = pclose(fp);
        if (rc != 0) ok = NO;
    }
    unlink([cfgPath UTF8String]);
    [self performSelectorOnMainThread: @selector(_installFinished:)
                           withObject: [NSNumber numberWithBool: ok]
                        waitUntilDone: NO];
    [pool release];
}

- (void) _startInstallation
{
    NSString *rtDir = puntaRuntimeDir();
    NSString *cfgPath = [rtDir stringByAppendingPathComponent:
        [NSString stringWithFormat: @"install-%d.cfg", (int)getpid()]];

    NSMutableString *cfg = [NSMutableString string];
    if (!chosenMode || [chosenMode length] == 0) {
        NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                        PUNTAL(@"InvalidInstallMode", @"No installation mode selected."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return;
    }
    [cfg appendFormat: @"INSTALL_MODE=%@\n", chosenMode];
    NSString *srcMedia = [self _detectSourceMediaPath];
    if (srcMedia && [srcMedia length] > 0) {
        [cfg appendFormat: @"SOURCE_MEDIA=%@\n", srcMedia];
    }
    [cfg appendFormat: @"TARGET_DISK=%@\n", chosenDisk ?: @""];
    if ([chosenMode isEqualToString: @"partition"] || [chosenMode isEqualToString: @"upgrade"]) {
        [cfg appendFormat: @"TARGET_PART=%@\n", chosenShrinkPart ?: @""];
    } else {
        [cfg appendFormat: @"SHRINK_PART=%@\n", chosenShrinkPart ?: @""];
    }
    [cfg appendFormat: @"PUNTA_SIZE_GB=%ld\n", (long)chosenSizeGB];
    [cfg appendFormat: @"CREATE_RECOVERY=%d\n", chosenRecovery ? 1 : 0];
    NSString *safeFull = [[(chosenFullName ?: chosenUser) stringByReplacingOccurrencesOfString: @"\n" withString: @" "]
        stringByReplacingOccurrencesOfString: @"\r" withString: @""];
    NSString *safePass = [[(chosenPass ?: @"") stringByReplacingOccurrencesOfString: @"\n" withString: @""]
        stringByReplacingOccurrencesOfString: @"\r" withString: @""];
    [cfg appendFormat: @"FULL_NAME=%@\n", safeFull];
    [cfg appendFormat: @"USERNAME=%@\n", chosenUser ?: @"punta"];
    [cfg appendFormat: @"PASSWORD=%@\n", safePass];
    [cfg appendFormat: @"HOSTNAME=%@\n", chosenHost ?: @"punta"];
    [cfg appendFormat: @"LANG_CODE=%@\n", chosenLang ?: @"tr"];
    [cfg appendFormat: @"KB_LAYOUT=%@\n", chosenKb ?: @"tr"];
    [cfg appendFormat: @"TIMEZONE=%@\n", chosenTz ?: @"Europe/Istanbul"];
    [cfg appendFormat: @"AUTOLOGIN=%d\n", chosenAutoLogin ? 1 : 0];

    BOOL wroteCfg = [cfg writeToFile: cfgPath atomically: YES encoding: NSUTF8StringEncoding error: NULL];
    int chmodRc = wroteCfg ? chmod([cfgPath UTF8String], 0600) : -1;
    if (!wroteCfg || chmodRc != 0) {
        unlink([cfgPath UTF8String]);
        NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                        PUNTAL(@"ConfigWriteErrorMsg", @"Could not securely write installation configuration."),
                        PUNTAL(@"OK", @"OK"), nil, nil);
        return;
    }

    isInstalling = YES;
    installSucceeded = NO;
    [progBar setDoubleValue: 2.0];
    [progLbl setStringValue: PUNTAL(@"PreparingInstall", @"Preparing installation...")];
    [[logView textStorage] setAttributedString: [[[NSAttributedString alloc] initWithString: @""] autorelease]];
    [self _showStep: 4];

    [NSThread detachNewThreadSelector: @selector(_installWorker:) toTarget: self withObject: cfgPath];
}

- (void) onBack: (id)sender
{
    if (isInstalling) return;
    if (curStep == 5) {
        [self _showStep: 3];
    } else if (curStep == 3 && [chosenMode isEqualToString: @"upgrade"]) {
        [self _showStep: 1];
    } else if (curStep > 0) {
        [self _showStep: curStep - 1];
    }
}

- (void) onNext: (id)sender
{
    if (isInstalling) return;

    if (curStep == 0) {
        [chosenLang release];
        chosenLang = (([langPopup indexOfSelectedItem] == 0) ? @"tr" : @"en");
        [chosenLang retain];
        NSArray *kbs = [NSArray arrayWithObjects: @"tr", @"us", @"de", @"fr", nil];
        NSInteger ki = [kbPopup indexOfSelectedItem];
        [chosenKb release];
        chosenKb = [(ki >= 0 && ki < (NSInteger)[kbs count] ? [kbs objectAtIndex: ki] : @"tr") retain];
        [chosenTz release];
        chosenTz = [([tzPopup titleOfSelectedItem] ?: @"Europe/Istanbul") copy];
        [self _scanDisks];
        [self _showStep: 1];
    } else if (curStep == 1) {
        NSInteger di = [diskPopup indexOfSelectedItem];
        if (di < 0 || di >= (NSInteger)[disks count]) {
            NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                            PUNTAL(@"NoTargetDisks", @"No eligible target disks found"),
                            PUNTAL(@"OK", @"OK"), nil, nil);
            return;
        }
        NSDictionary *d = [disks objectAtIndex: (NSUInteger)di];
        [chosenDisk release];     chosenDisk = [[d objectForKey: @"dev"] copy];
        [chosenDiskDesc release]; chosenDiskDesc = [[d objectForKey: @"desc"] copy];
        NSString *mk = [self _currentModeKey];
        [chosenMode release];
        chosenMode = [mk copy];
        if ([mk isEqualToString: @"upgrade"]) {
            NSInteger si = [spacePopup indexOfSelectedItem];
            if (si < 0 || si >= (NSInteger)[upgradeOptions count]) return;
            NSDictionary *opt = [upgradeOptions objectAtIndex: (NSUInteger)si];
            [chosenShrinkPart release]; chosenShrinkPart = [[opt objectForKey: @"id"] copy];
            [chosenSpaceDesc release];  chosenSpaceDesc = [[opt objectForKey: @"desc"] copy];
            chosenSizeGB = [[opt objectForKey: @"maxGB"] integerValue];
        } else if ([mk isEqualToString: @"alongside"]) {
            NSInteger si = [spacePopup indexOfSelectedItem];
            if (si < 0 || si >= (NSInteger)[spaceOptions count]) {
                NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                                PUNTAL(@"NoAlongsideSpaceHint", @"No free space or shrinkable NTFS/ext4 partition found; choose Erase Disk."),
                                PUNTAL(@"OK", @"OK"), nil, nil);
                return;
            }
            NSDictionary *opt = [spaceOptions objectAtIndex: (NSUInteger)si];
            NSString *optMode = [opt objectForKey: @"mode"] ?: @"alongside";
            [chosenMode release];       chosenMode = [optMode copy];
            [chosenShrinkPart release]; chosenShrinkPart = [[opt objectForKey: @"id"] copy];
            [chosenSpaceDesc release];  chosenSpaceDesc = [[opt objectForKey: @"desc"] copy];
            chosenSizeGB = [[opt objectForKey: @"isFree"] boolValue]
                ? [[opt objectForKey: @"maxGB"] integerValue]
                : (NSInteger)[sizeSlider intValue];
        } else {
            [chosenShrinkPart release]; chosenShrinkPart = [@"" retain];
            [chosenSpaceDesc release];  chosenSpaceDesc = [PUNTAL(@"EraseEntireDiskMode", @"Erase entire disk") retain];
            chosenSizeGB = 0;
        }
        chosenRecovery = ([recoveryChk state] == NSOnState);
        if ([chosenMode isEqualToString: @"upgrade"]) {
            NSString *sum = [NSString stringWithFormat:
                @"%@: %@\n"
                @"%@: %@\n\n"
                @"%@",
                PUNTAL(@"InstallMode", @"Install Mode"), PUNTAL(@"UpgradeRepairMode", @"Upgrade / Repair Existing Punta OS"),
                PUNTAL(@"TargetDisk", @"Target Disk"), chosenSpaceDesc ?: chosenDiskDesc,
                PUNTAL(@"UpgradeSafeNote", @"All existing user accounts, /Users files, preferences, and /etc/fstab will be preserved. Only Punta OS system files and bootloader will be upgraded or repaired.")];
            [summaryText setString: sum];
            [self _showStep: 3];
        } else {
            [self _showStep: 2];
        }
    } else if (curStep == 2) {
        NSString *fn = [[fullNameField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *un = [[[userField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
        NSString *pw = [passField stringValue] ?: @"";
        NSString *pw2 = [pass2Field stringValue] ?: @"";
        NSString *hn = [[hostField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];

        NSCharacterSet *uAllowed = [NSCharacterSet characterSetWithCharactersInString: @"abcdefghijklmnopqrstuvwxyz0123456789_-"];
        if ([un length] == 0 || [un length] > 32 ||
            [[un stringByTrimmingCharactersInSet: uAllowed] length] > 0 ||
            ![[NSCharacterSet lowercaseLetterCharacterSet] characterIsMember: [un characterAtIndex: 0]]) {
            NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                            PUNTAL(@"InvalidUsernameMsg", @"Username must start with a lowercase letter and contain only a-z, 0-9, _ or -."),
                            PUNTAL(@"OK", @"OK"), nil, nil);
            return;
        }
        NSSet *reservedUsers = [NSSet setWithObjects:
            @"root", @"daemon", @"bin", @"sys", @"sync", @"games", @"man", @"lp",
            @"mail", @"news", @"uucp", @"proxy", @"www-data", @"backup", @"list",
            @"irc", @"gnats", @"nobody", @"sshd", @"messagebus", @"polkitd",
            @"avahi", @"colord", @"pulse", @"rtkit", @"cups", @"lpadmin", nil];
        if ([reservedUsers containsObject: un] || [un hasPrefix: @"systemd-"] || [un hasPrefix: @"_"]) {
            NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                            PUNTAL(@"ReservedUsernameMsg", @"This username is reserved by the system (e.g. root, daemon, nobody). Please choose another username."),
                            PUNTAL(@"OK", @"OK"), nil, nil);
            return;
        }
        if ([pw length] < 4) {
            NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                            PUNTAL(@"PasswordTooShortMsg", @"Password must be at least 4 characters."),
                            PUNTAL(@"OK", @"OK"), nil, nil);
            return;
        }
        if (![pw isEqualToString: pw2]) {
            NSRunAlertPanel(PUNTAL(@"Error", @"Error"),
                            PUNTAL(@"PasswordMismatchMsg", @"Passwords do not match."),
                            PUNTAL(@"OK", @"OK"), nil, nil);
            return;
        }
        if ([hn length] == 0) hn = @"punta";

        [chosenFullName release]; chosenFullName = [([fn length] > 0 ? fn : un) copy];
        [chosenUser release];     chosenUser = [un copy];
        [chosenPass release];     chosenPass = [pw copy];
        [chosenHost release];     chosenHost = [hn copy];
        chosenAutoLogin = ([autoLoginChk state] == NSOnState);

        NSString *recStr = chosenRecovery
            ? PUNTAL(@"Enabled2GB", @"Enabled (~2 GB offline partition)")
            : PUNTAL(@"Disabled", @"Disabled");
        BOOL isPartition = [chosenMode isEqualToString: @"partition"];
        BOOL isDual = [chosenMode isEqualToString: @"alongside"];
        NSString *modeLine;
        NSString *warnLine;
        NSString *targetLine = chosenDiskDesc;
        if (isPartition) {
            NSString *partName = chosenShrinkPart ?: @"";
            modeLine = [NSString stringWithFormat: @"%@ (%@ — %ld GB)",
                PUNTAL(@"InstallPartitionMode", @"Install to selected partition (Will be formatted)"),
                partName, (long)chosenSizeGB];
            targetLine = [NSString stringWithFormat: @"%@ (%@)", partName, chosenDiskDesc ?: @""];
            warnLine = [NSString stringWithFormat:
                PUNTAL(@"PartitionEraseWarning", @"WARNING: Selected partition %@ (%ld GB) will be formatted as ext4 and ALL data on it will be permanently erased! Other partitions will be preserved."),
                partName, (long)chosenSizeGB];
        } else if (isDual) {
            modeLine = [NSString stringWithFormat: @"%@ (%@ — %ld GB)",
                PUNTAL(@"InstallAlongsideMode", @"Install alongside existing OS (Dual-Boot)"),
                chosenSpaceDesc ?: @"", (long)chosenSizeGB];
            warnLine = PUNTAL(@"DualBootSafeNote", @"Existing OS partitions and EFI System Partition will be preserved. Dry-run safety checks run before any resize.");
        } else {
            modeLine = PUNTAL(@"EraseEntireDiskMode", @"Erase entire disk and install Punta OS");
            warnLine = PUNTAL(@"EraseWarning", @"WARNING: All existing partitions and data on the selected target disk will be permanently erased!");
        }
        NSString *sum = [NSString stringWithFormat:
            @"%@: %@\n"
            @"%@: %@\n"
            @"%@: %@\n"
            @"%@: %@ (%@)\n"
            @"%@: %@\n"
            @"%@: %@ / %@ (%@)\n\n"
            @"%@",
            PUNTAL(@"InstallMode", @"Install Mode"), modeLine,
            PUNTAL(@"TargetDisk", @"Target Disk"), targetLine,
            PUNTAL(@"PuntaRecovery", @"Punta Recovery"), recStr,
            PUNTAL(@"UserAccount", @"User Account"), chosenFullName, chosenUser,
            PUNTAL(@"ComputerName", @"Computer Name"), chosenHost,
            PUNTAL(@"LanguageKeyboard", @"Language / Keyboard"), chosenLang, chosenKb, chosenTz ?: @"Europe/Istanbul",
            warnLine];
        [summaryText setString: sum];
        [self _showStep: 3];
    } else if (curStep == 3) {
        BOOL isUpgrade = [chosenMode isEqualToString: @"upgrade"];
        BOOL isPartition = [chosenMode isEqualToString: @"partition"];
        BOOL isDual = [chosenMode isEqualToString: @"alongside"];
        NSString *confirmTitle;
        NSString *confirmMsg;
        if (isUpgrade) {
            confirmTitle = PUNTAL(@"ConfirmUpgradeTitle", @"Upgrade / Repair Existing Punta OS?");
            confirmMsg = [NSString stringWithFormat:
                PUNTAL(@"ConfirmUpgradeFmt", @"Punta OS on %@ will be upgraded/repaired while keeping all your user files. Continue?"),
                chosenShrinkPart ?: chosenDisk];
        } else if (isPartition) {
            confirmTitle = PUNTAL(@"ConfirmPartitionTitle", @"Format Selected Partition and Install Punta OS?");
            confirmMsg = [NSString stringWithFormat:
                PUNTAL(@"ConfirmPartitionFmt", @"ALL data on partition %@ (%ld GB) will be permanently erased, formatted as ext4, and Punta OS will be installed. Other partitions will be preserved. Continue?"),
                chosenShrinkPart ?: chosenDisk, (long)chosenSizeGB];
        } else if (isDual) {
            confirmTitle = PUNTAL(@"ConfirmDualBootTitle", @"Install Punta OS Alongside Existing OS?");
            confirmMsg = [NSString stringWithFormat:
                PUNTAL(@"ConfirmDualBootFmt", @"Punta OS will be installed onto %@ while preserving your existing OS. Continue?"),
                chosenDisk];
        } else {
            confirmTitle = PUNTAL(@"ConfirmInstallTitle", @"Erase Disk and Install Punta OS?");
            confirmMsg = [NSString stringWithFormat:
                PUNTAL(@"ConfirmInstallFmt", @"All data on %@ will be permanently erased. Continue?"),
                chosenDisk];
        }
        NSInteger ans = NSRunAlertPanel(
            confirmTitle,
            confirmMsg,
            isUpgrade ? PUNTAL(@"UpgradeNowBtn", @"Upgrade / Repair") : PUNTAL(@"InstallNow", @"Install Punta OS"),
            PUNTAL(@"Cancel", @"Cancel"),
            nil);
        if (ans == NSAlertDefaultReturn) {
            [self _startInstallation];
        }
    } else if (curStep == 5) {
        [NSApp terminate: nil];
    }
}

- (void) onRebootNow: (id)sender
{
    system("systemctl reboot >/dev/null 2>&1 || reboot >/dev/null 2>&1 &");
}

- (void) applicationDidFinishLaunching: (NSNotification *)notif
{
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"MainMenu"] autorelease];
    NSMenuItem *appItem = [[[NSMenuItem alloc] initWithTitle: @"Installer" action: NULL keyEquivalent: @""] autorelease];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Installer"] autorelease];
    [appMenu addItemWithTitle: PUNTAL(@"Quit", @"Quit") action: @selector(terminate:) keyEquivalent: @"q"];
    [appItem setSubmenu: appMenu];
    [mainMenu addItem: appItem];
    [NSApp setMainMenu: mainMenu];

    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 580.0, h = 440.0;
    CGFloat wx = sr.origin.x + floor((sr.size.width - w) * 0.5);
    CGFloat wy = sr.origin.y + floor((sr.size.height - h) * 0.5);

    win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(wx, wy, w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: PUNTAL(@"PuntaInstallerTitle", @"Install Punta OS")];
    NSView *cv = [win contentView];

    /* Header */
    stepTitleLbl = [self _label: @"" frame: NSMakeRect(22, h - 38, w - 44, 24) bold: YES size: 15.0];
    stepSubLbl   = [self _label: @"" frame: NSMakeRect(22, h - 60, w - 44, 18) bold: NO  size: 11.5];
    [stepSubLbl setTextColor: [NSColor darkGrayColor]];
    [cv addSubview: stepTitleLbl];
    [cv addSubview: stepSubLbl];

    NSBox *topSep = [[[NSBox alloc] initWithFrame: NSMakeRect(16, h - 68, w - 32, 1)] autorelease];
    [topSep setBoxType: NSBoxSeparator];
    [cv addSubview: topSep];

    NSRect hostR = NSMakeRect(20, 56, w - 40, h - 134);
    contentHost = [[[NSView alloc] initWithFrame: hostR] autorelease];
    [cv addSubview: contentHost];

    /* --- Step 0: Welcome --- */
    NSView *v0 = [[[NSView alloc] initWithFrame: [contentHost bounds]] autorelease];
    BOOL isUEFI = [[NSFileManager defaultManager] fileExistsAtPath: @"/sys/firmware/efi"];
    NSString *ramStr = [instRunCap(@"awk '/^MemTotal:/{printf \"%.1f GB\", $2/1048576}' /proc/meminfo")
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    sysInfoLbl = [self _label: [NSString stringWithFormat:
        @"Punta OS Installer\n\nFirmware: %@   |   RAM: %@\n\n%@",
        (isUEFI ? @"UEFI (GPT)" : @"Legacy BIOS (Hybrid GPT)"),
        ([ramStr length] > 0 ? ramStr : @"OK"),
        PUNTAL(@"InstWelcomeBody", @"This assistant will install Punta OS onto your internal disk and optionally create a ~2 GB offline Punta Recovery partition.")]
        frame: NSMakeRect(8, 160, hostR.size.width - 16, 130) bold: NO size: 12.0];
    [v0 addSubview: sysInfoLbl];

    [v0 addSubview: [self _label: PUNTAL(@"SystemLanguage", @"System Language:") frame: NSMakeRect(8, 124, 160, 22) bold: YES size: 12.0]];
    langPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(176, 120, 240, 26) pullsDown: NO] autorelease];
    [langPopup addItemsWithTitles: [NSArray arrayWithObjects: @"Türkçe", @"English", nil]];
    [v0 addSubview: langPopup];

    [v0 addSubview: [self _label: PUNTAL(@"KeyboardLayout", @"Keyboard Layout:") frame: NSMakeRect(8, 84, 160, 22) bold: YES size: 12.0]];
    kbPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(176, 80, 240, 26) pullsDown: NO] autorelease];
    [kbPopup addItemsWithTitles: [NSArray arrayWithObjects: @"Turkish Q (tr)", @"English US (us)", @"German (de)", @"French (fr)", nil]];
    [v0 addSubview: kbPopup];

    [v0 addSubview: [self _label: PUNTAL(@"TimeZone", @"Time Zone:") frame: NSMakeRect(8, 44, 160, 22) bold: YES size: 12.0]];
    tzPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(176, 40, 240, 26) pullsDown: NO] autorelease];
    [tzPopup addItemsWithTitles: [NSArray arrayWithObjects:
        @"Europe/Istanbul", @"UTC", @"Europe/London", @"Europe/Berlin", @"Europe/Paris",
        @"Europe/Amsterdam", @"Europe/Rome", @"Europe/Madrid", @"Europe/Athens", @"Europe/Moscow",
        @"Asia/Baku", @"Asia/Dubai", @"Asia/Riyadh", @"Asia/Tokyo", @"Asia/Seoul",
        @"Asia/Shanghai", @"Asia/Singapore", @"America/New_York", @"America/Chicago",
        @"America/Denver", @"America/Los_Angeles", @"America/Toronto", @"America/Sao_Paulo",
        @"Australia/Sydney", nil]];
    [v0 addSubview: tzPopup];
    [contentHost addSubview: v0];

    /* --- Step 1: Disk, Dual-Boot Mode & Recovery --- */
    NSView *v1 = [[[NSView alloc] initWithFrame: [contentHost bounds]] autorelease];
    [v1 addSubview: [self _label: PUNTAL(@"TargetDisk", @"Target Disk")
                           frame: NSMakeRect(8, 276, 120, 18) bold: YES size: 11.5]];

    diskPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(8, 248, hostR.size.width - 104, 25) pullsDown: NO] autorelease];
    [diskPopup setTarget: self]; [diskPopup setAction: @selector(onDiskChanged:)];
    [v1 addSubview: diskPopup];

    NSButton *refDiskBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(hostR.size.width - 88, 248, 80, 25)] autorelease];
    [refDiskBtn setTitle: PUNTAL(@"Refresh", @"Refresh")];
    [refDiskBtn setTarget: self]; [refDiskBtn setAction: @selector(onRefreshDisks:)];
    [v1 addSubview: refDiskBtn];

    modePopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(8, 214, hostR.size.width - 16, 25) pullsDown: NO] autorelease];
    [modePopup addItemsWithTitles: [NSArray arrayWithObjects:
        PUNTAL(@"InstallAlongsideMode", @"Install alongside existing OS (Dual-Boot)"),
        PUNTAL(@"EraseEntireDiskMode", @"Erase entire disk and install Punta OS"), nil]];
    [modePopup setTarget: self]; [modePopup setAction: @selector(onModeChanged:)];
    [v1 addSubview: modePopup];

    spacePopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(8, 182, hostR.size.width - 156, 25) pullsDown: NO] autorelease];
    [spacePopup setTarget: self]; [spacePopup setAction: @selector(onSpaceChanged:)];
    [v1 addSubview: spacePopup];

    diskUtilBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(hostR.size.width - 140, 182, 132, 25)] autorelease];
    [diskUtilBtn setTitle: PUNTAL(@"OpenDiskUtility", @"Disk Utility...")];
    [diskUtilBtn setTarget: self]; [diskUtilBtn setAction: @selector(onOpenDiskUtility:)];
    [v1 addSubview: diskUtilBtn];

    sizeLbl = [self _label: @"" frame: NSMakeRect(8, 158, hostR.size.width - 16, 18) bold: NO size: 11.0];
    [v1 addSubview: sizeLbl];

    sizeSlider = [[[NSSlider alloc] initWithFrame: NSMakeRect(8, 134, hostR.size.width - 16, 22)] autorelease];
    [sizeSlider setMinValue: 12.0]; [sizeSlider setMaxValue: 100.0];
    [sizeSlider setIntValue: 30];
    [sizeSlider setContinuous: YES];
    [sizeSlider setTarget: self]; [sizeSlider setAction: @selector(onSizeSliderChanged:)];
    [v1 addSubview: sizeSlider];

    NSBox *recBox = [[[NSBox alloc] initWithFrame: NSMakeRect(8, 10, hostR.size.width - 16, 114)] autorelease];
    [recBox setBoxType: NSBoxCustom];
    [recBox setBorderType: NSLineBorder];
    [recBox setFillColor: [NSColor colorWithCalibratedRed: 0.97 green: 0.96 blue: 0.89 alpha: 1.0]];
    [recBox setBorderColor: [NSColor colorWithCalibratedWhite: 0.55 alpha: 1.0]];
    [recBox setTitlePosition: NSNoTitle];

    NSView *rcv = [recBox contentView];
    recoveryChk = [[[NSButton alloc] initWithFrame: NSMakeRect(10, 82, hostR.size.width - 38, 22)] autorelease];
    [recoveryChk setButtonType: NSSwitchButton];
    [recoveryChk setTitle: PUNTAL(@"CreatePuntaRecovery", @"Create Punta Recovery partition (~2 GB) — Recommended")];
    [recoveryChk setState: NSOnState];
    [recoveryChk setTarget: self];
    [recoveryChk setAction: @selector(onToggleRecovery:)];
    [rcv addSubview: recoveryChk];

    recoveryWarnLbl = [self _label: @"" frame: NSMakeRect(12, 8, hostR.size.width - 42, 68) bold: NO size: 11.0];
    [rcv addSubview: recoveryWarnLbl];
    [self onToggleRecovery: nil];
    [v1 addSubview: recBox];
    [contentHost addSubview: v1];

    /* --- Step 2: Account --- */
    NSView *v2 = [[[NSView alloc] initWithFrame: [contentHost bounds]] autorelease];
    CGFloat y = 248.0;
    [v2 addSubview: [self _label: PUNTAL(@"FullName", @"Full Name:") frame: NSMakeRect(8, y, 150, 22) bold: YES size: 12.0]];
    fullNameField = [[[NSTextField alloc] initWithFrame: NSMakeRect(166, y, 280, 24)] autorelease];
    [fullNameField setStringValue: PUNTAL(@"Punta User", @"Punta User")];
    [v2 addSubview: fullNameField];

    y -= 38.0;
    [v2 addSubview: [self _label: PUNTAL(@"Username", @"Username:") frame: NSMakeRect(8, y, 150, 22) bold: YES size: 12.0]];
    userField = [[[NSTextField alloc] initWithFrame: NSMakeRect(166, y, 280, 24)] autorelease];
    [userField setStringValue: @"punta"];
    [v2 addSubview: userField];

    y -= 38.0;
    [v2 addSubview: [self _label: PUNTAL(@"Password", @"Password:") frame: NSMakeRect(8, y, 150, 22) bold: YES size: 12.0]];
    passField = [[[NSSecureTextField alloc] initWithFrame: NSMakeRect(166, y, 280, 24)] autorelease];
    [v2 addSubview: passField];

    y -= 38.0;
    [v2 addSubview: [self _label: PUNTAL(@"ConfirmPassword", @"Confirm Password:") frame: NSMakeRect(8, y, 150, 22) bold: YES size: 12.0]];
    pass2Field = [[[NSSecureTextField alloc] initWithFrame: NSMakeRect(166, y, 280, 24)] autorelease];
    [v2 addSubview: pass2Field];

    y -= 38.0;
    [v2 addSubview: [self _label: PUNTAL(@"ComputerName", @"Computer Name:") frame: NSMakeRect(8, y, 150, 22) bold: YES size: 12.0]];
    hostField = [[[NSTextField alloc] initWithFrame: NSMakeRect(166, y, 280, 24)] autorelease];
    [hostField setStringValue: @"punta"];
    [v2 addSubview: hostField];

    y -= 38.0;
    autoLoginChk = [[[NSButton alloc] initWithFrame: NSMakeRect(166, y, 280, 22)] autorelease];
    [autoLoginChk setButtonType: NSSwitchButton];
    [autoLoginChk setTitle: PUNTAL(@"AutoLogin", @"Log in automatically without password")];
    [autoLoginChk setState: NSOffState];
    [v2 addSubview: autoLoginChk];
    [contentHost addSubview: v2];

    /* --- Step 3: Summary --- */
    NSView *v3 = [[[NSView alloc] initWithFrame: [contentHost bounds]] autorelease];
    NSScrollView *sumSv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(8, 18, hostR.size.width - 16, hostR.size.height - 32)] autorelease];
    [sumSv setHasVerticalScroller: YES];
    [sumSv setBorderType: NSBezelBorder];
    summaryText = [[[NSTextView alloc] initWithFrame: [[sumSv contentView] bounds]] autorelease];
    [summaryText setEditable: NO];
    [summaryText setFont: [NSFont systemFontOfSize: 12.5]];
    [sumSv setDocumentView: summaryText];
    [v3 addSubview: sumSv];
    [contentHost addSubview: v3];

    /* --- Step 4: Installing --- */
    NSView *v4 = [[[NSView alloc] initWithFrame: [contentHost bounds]] autorelease];
    progLbl = [self _label: @"" frame: NSMakeRect(8, hostR.size.height - 30, hostR.size.width - 16, 20) bold: YES size: 12.0];
    [v4 addSubview: progLbl];

    progBar = [[[NSProgressIndicator alloc] initWithFrame: NSMakeRect(8, hostR.size.height - 56, hostR.size.width - 16, 18)] autorelease];
    [progBar setIndeterminate: NO];
    [progBar setMinValue: 0.0];
    [progBar setMaxValue: 100.0];
    [v4 addSubview: progBar];

    NSScrollView *logSv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(8, 12, hostR.size.width - 16, hostR.size.height - 80)] autorelease];
    [logSv setHasVerticalScroller: YES];
    [logSv setBorderType: NSBezelBorder];
    logView = [[[NSTextView alloc] initWithFrame: [[logSv contentView] bounds]] autorelease];
    [logView setEditable: NO];
    [logView setFont: [NSFont userFixedPitchFontOfSize: 10.5]];
    [logSv setDocumentView: logView];
    [v4 addSubview: logSv];
    [contentHost addSubview: v4];

    /* --- Step 5: Complete --- */
    NSView *v5 = [[[NSView alloc] initWithFrame: [contentHost bounds]] autorelease];
    doneLbl = [self _label: @"" frame: NSMakeRect(12, hostR.size.height - 86, hostR.size.width - 24, 76) bold: NO size: 12.0];
    [v5 addSubview: doneLbl];

    failLogScroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(12, 14, hostR.size.width - 24, hostR.size.height - 108)] autorelease];
    [failLogScroll setHasVerticalScroller: YES];
    [failLogScroll setBorderType: NSBezelBorder];
    failLogView = [[[NSTextView alloc] initWithFrame: [[failLogScroll contentView] bounds]] autorelease];
    [failLogView setEditable: NO];
    [failLogView setFont: [NSFont userFixedPitchFontOfSize: 10.5]];
    [failLogScroll setDocumentView: failLogView];
    [failLogScroll setHidden: YES];
    [v5 addSubview: failLogScroll];

    rebootBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(12, 60, 180, 30)] autorelease];
    [rebootBtn setTitle: PUNTAL(@"RestartNow", @"Restart Now")];
    [rebootBtn setTarget: self];
    [rebootBtn setAction: @selector(onRebootNow:)];
    [v5 addSubview: rebootBtn];
    [contentHost addSubview: v5];

    stepViews = [[NSArray arrayWithObjects: v0, v1, v2, v3, v4, v5, nil] retain];

    /* Footer */
    NSBox *botSep = [[[NSBox alloc] initWithFrame: NSMakeRect(16, 48, w - 32, 1)] autorelease];
    [botSep setBoxType: NSBoxSeparator];
    [cv addSubview: botSep];

    backBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(20, 14, 110, 26)] autorelease];
    [backBtn setTitle: PUNTAL(@"Back", @"Back")];
    [backBtn setTarget: self];
    [backBtn setAction: @selector(onBack:)];
    [cv addSubview: backBtn];

    nextBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 160, 14, 140, 26)] autorelease];
    [nextBtn setTitle: PUNTAL(@"Continue", @"Continue")];
    [nextBtn setTarget: self];
    [nextBtn setAction: @selector(onNext:)];
    [cv addSubview: nextBtn];

    [[NSDistributedNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(onRefreshDisks:)
               name: @"PuntaDiskLayoutChanged"
             object: nil];

    [self _showStep: 0];
    [win makeKeyAndOrderFront: nil];
    [NSApp activateIgnoringOtherApps: YES];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app { return YES; }

@end

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSApplication sharedApplication];
    PuntaInstallerApp *app = [[PuntaInstallerApp alloc] init];
    [NSApp setDelegate: app];
    [NSApp run];
    [app release];
    [pool release];
    return 0;
}
