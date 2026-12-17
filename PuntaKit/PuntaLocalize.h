#ifndef Punta_LOCALIZE_H
#define Punta_LOCALIZE_H

#import <Foundation/Foundation.h>

/* ============================================================================
 * PuntaKit Centralized Localization (Localizable.strings)
 * Reads PuntaLanguage (e.g. "tr", "en") from NSGlobalDomain and loads tables from:
 *   1. /Library/Localization/<lang>.strings
 *   2. ~/Library/Localization/<lang>.strings (user overrides)
 * Usage: PUNTAL(@"Keep", @"Keep")
 * ============================================================================ */

static NSDictionary *gPuntaLocTable = nil;
static NSString     *gPuntaLocLang  = nil;

static inline NSString *puntaCurrentLanguage(void)
{
    NSString *lang = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaLanguage"];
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

static inline void puntaReloadLocalizationTable(void)
{
    NSString *lang = puntaCurrentLanguage();
    [gPuntaLocLang release];
    gPuntaLocLang = [lang copy];
    NSMutableDictionary *merged = [NSMutableDictionary dictionary];
    NSString *sysPath = [NSString stringWithFormat: @"/Library/Localization/%@.strings", lang];
    NSDictionary *sysDict = [NSDictionary dictionaryWithContentsOfFile: sysPath];
    if (sysDict) [merged addEntriesFromDictionary: sysDict];
    NSString *usrPath = [NSHomeDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"Library/Localization/%@.strings", lang]];
    NSDictionary *usrDict = [NSDictionary dictionaryWithContentsOfFile: usrPath];
    if (usrDict) [merged addEntriesFromDictionary: usrDict];
    [gPuntaLocTable release];
    gPuntaLocTable = [merged copy];
}

static inline NSString *puntaLocalizedString(NSString *key, NSString *fallback)
{
    if (!key) return fallback ? fallback : @"";
    NSString *lang = puntaCurrentLanguage();
    if (!gPuntaLocTable || !gPuntaLocLang || ![gPuntaLocLang isEqualToString: lang]) {
        puntaReloadLocalizationTable();
    }
    NSString *val = [gPuntaLocTable objectForKey: key];
    if (val && [val length] > 0) return val;
    return fallback ? fallback : key;
}

#define PUNTAL(key, fallback) puntaLocalizedString((key), (fallback))

static inline NSString *puntaFriendlyAppName(NSString *raw)
{
    if (!raw || [raw length] == 0) return @"Punta";
    NSString *base = [[raw lowercaseString] hasSuffix: @".app"]
        ? [raw substringToIndex: [raw length] - 4]
        : raw;
    /* Backwards-compat strip for any legacy Punta-prefixed identifier */
    if ([base hasPrefix: @"Punta"] && [base length] > 3 && ![base isEqualToString: @"PuntaAuth"]) {
        base = [base substringFromIndex: 3];
    }
    if ([base isEqualToString: @"Finder"] || [base isEqualToString: @"Lighthouse"]) return PUNTAL(@"Lighthouse", @"Lighthouse");
    if ([base isEqualToString: @"Settings"])    return PUNTAL(@"Settings", @"Settings");
    if ([base isEqualToString: @"Terminal"])    return @"Terminal";
    if ([base isEqualToString: @"Web"])         return @"Web";
    if ([base isEqualToString: @"Notes"])       return PUNTAL(@"Notes", @"Notes");
    if ([base isEqualToString: @"Calendar"])    return PUNTAL(@"Calendar", @"Calendar");
    if ([base isEqualToString: @"Preview"])     return PUNTAL(@"Preview", @"Preview");
    if ([base isEqualToString: @"Archive"])     return PUNTAL(@"Archive", @"Archive");
    if ([base isEqualToString: @"Player"])      return PUNTAL(@"Player", @"Player");
    if ([base isEqualToString: @"Activity"])    return PUNTAL(@"Activity", @"Activity");
    if ([base isEqualToString: @"Software"])    return PUNTAL(@"Software", @"Software");
    if ([base isEqualToString: @"Screenshot"])  return PUNTAL(@"Screenshot", @"Screenshot");
    if ([base isEqualToString: @"Installer"])   return PUNTAL(@"PuntaInstallerTitle", @"Install Punta OS");
    if ([base isEqualToString: @"DiskUtility"]) return PUNTAL(@"DiskUtilityTitle", @"Disk Utility");
    if ([base isEqualToString: @"punta-askpass"] || [base isEqualToString: @"PuntaAuth"]) return PUNTAL(@"Authentication", @"Authentication");
    return base;
}

#endif /* Punta_LOCALIZE_H */
