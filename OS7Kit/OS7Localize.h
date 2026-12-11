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

#endif /* OS7_LOCALIZE_H */
