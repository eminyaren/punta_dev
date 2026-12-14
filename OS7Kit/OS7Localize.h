#ifndef OS7_LOCALIZE_H
#define OS7_LOCALIZE_H

#import <Foundation/Foundation.h>

/* ============================================================================
 * OS7Kit Centralized Localization (Localizable.strings)
 * Reads OS7Language (e.g. "tr", "en") from NSGlobalDomain and loads tables from:
 *   1. /Library/Localization/<lang>.strings
 *   2. ~/GNUstep/Library/Localization/<lang>.strings (user overrides)
 * Usage: OS7L(@"Keep", @"Keep")
 * ============================================================================ */

static NSDictionary *gOS7LocTable = nil;
static NSString     *gOS7LocLang  = nil;

static inline NSString *os7CurrentLanguage(void)
{
    NSString *lang = [[NSUserDefaults standardUserDefaults] stringForKey: @"OS7Language"];
    if (!lang || [lang length] == 0) {
        NSString *sysLang = [NSString stringWithContentsOfFile: @"/Library/Preferences/language.conf"
                                                      encoding: NSUTF8StringEncoding
                                                         error: NULL];
        if (sysLang) {
            lang = [sysLang stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        }
    }
    if (!lang || [lang length] == 0) {
        NSArray *langs = [[NSUserDefaults standardUserDefaults] stringArrayForKey: @"NSLanguages"];
        if (langs && [langs count] > 0) lang = [langs objectAtIndex: 0];
    }
    if (!lang || [lang length] == 0) return @"en";
    NSString *low = [lang lowercaseString];
    if ([low hasPrefix: @"tr"] || [low isEqualToString: @"turkish"]) return @"tr";
    return @"en";
}

static inline void os7ReloadLocalizationTable(void)
{
    NSString *lang = os7CurrentLanguage();
    [gOS7LocLang release];
    gOS7LocLang = [lang copy];
    NSMutableDictionary *merged = [NSMutableDictionary dictionary];
    NSString *sysPath = [NSString stringWithFormat: @"/Library/Localization/%@.strings", lang];
    NSDictionary *sysDict = [NSDictionary dictionaryWithContentsOfFile: sysPath];
    if (sysDict) [merged addEntriesFromDictionary: sysDict];
    NSString *usrPath = [NSHomeDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"GNUstep/Library/Localization/%@.strings", lang]];
    NSDictionary *usrDict = [NSDictionary dictionaryWithContentsOfFile: usrPath];
    if (usrDict) [merged addEntriesFromDictionary: usrDict];
    [gOS7LocTable release];
    gOS7LocTable = [merged copy];
}

static inline NSString *os7LocalizedString(NSString *key, NSString *fallback)
{
    if (!key) return fallback ? fallback : @"";
    NSString *lang = os7CurrentLanguage();
    if (!gOS7LocTable || !gOS7LocLang || ![gOS7LocLang isEqualToString: lang]) {
        os7ReloadLocalizationTable();
    }
    NSString *val = [gOS7LocTable objectForKey: key];
    if (val && [val length] > 0) return val;
    return fallback ? fallback : key;
}

#define OS7L(key, fallback) os7LocalizedString((key), (fallback))

static inline NSString *os7FriendlyAppName(NSString *raw)
{
    if (!raw || [raw length] == 0) return @"Punta";
    NSString *base = [[raw lowercaseString] hasSuffix: @".app"]
        ? [raw substringToIndex: [raw length] - 4]
        : raw;
    /* Backwards-compat strip for any legacy OS7-prefixed identifier */
    if ([base hasPrefix: @"OS7"] && [base length] > 3 && ![base isEqualToString: @"OS7Auth"]) {
        base = [base substringFromIndex: 3];
    }
    if ([base isEqualToString: @"Finder"] || [base isEqualToString: @"Lighthouse"]) return OS7L(@"Lighthouse", @"Lighthouse");
    if ([base isEqualToString: @"Settings"])    return OS7L(@"Settings", @"Settings");
    if ([base isEqualToString: @"Terminal"])    return @"Terminal";
    if ([base isEqualToString: @"Web"])         return @"Web";
    if ([base isEqualToString: @"Notes"])       return OS7L(@"Notes", @"Notes");
    if ([base isEqualToString: @"Calendar"])    return OS7L(@"Calendar", @"Calendar");
    if ([base isEqualToString: @"Preview"])     return OS7L(@"Preview", @"Preview");
    if ([base isEqualToString: @"Archive"])     return OS7L(@"Archive", @"Archive");
    if ([base isEqualToString: @"Player"])      return OS7L(@"Player", @"Player");
    if ([base isEqualToString: @"Activity"])    return OS7L(@"Activity", @"Activity");
    if ([base isEqualToString: @"Software"])    return OS7L(@"Software", @"Software");
    if ([base isEqualToString: @"Screenshot"])  return OS7L(@"Screenshot", @"Screenshot");
    if ([base isEqualToString: @"Installer"])   return OS7L(@"PuntaInstallerTitle", @"Install Punta OS");
    if ([base isEqualToString: @"DiskUtility"]) return OS7L(@"DiskUtilityTitle", @"Disk Utility");
    if ([base isEqualToString: @"os7-askpass"] || [base isEqualToString: @"OS7Auth"]) return OS7L(@"Authentication", @"Authentication");
    return base;
}

#endif /* OS7_LOCALIZE_H */
