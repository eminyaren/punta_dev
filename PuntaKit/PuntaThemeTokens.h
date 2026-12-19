#ifndef PUNTA_THEME_TOKENS_H
#define PUNTA_THEME_TOKENS_H

#import <AppKit/AppKit.h>
#include "PuntaThemeConfig.h"
#include <stdio.h>

/* ============================================================================
 * Punta OS Centralized Design Token System (PuntaThemeTokens)
 *
 * Backed by /Library/Punta/theme.conf (via pure-C PuntaThemeConfig.h).
 * Restyling the entire OS (all 17 apps, PuntaTheme, PuntaDock, PuntaSettings,
 * 14 Control Panel panes, PuntaInstaller, and puntawm) only requires editing
 * /Library/Punta/theme.conf — NO recompilation needed.
 * ============================================================================ */

#define PUNTA_TOOLBAR_HEIGHT   36.0
#define PUNTA_TABBAR_HEIGHT    28.0
#define PUNTA_STATUSBAR_HEIGHT 24.0
#define PUNTA_BTN_HEIGHT       26.0
#define PUNTA_RADIUS_CONTROL   ((CGFloat)punta_theme_config()->radius_control)
#define PUNTA_RADIUS_CARD      ((CGFloat)punta_theme_config()->radius_card)

static inline NSColor *_puntaNSColorFromRGB(PuntaRGB c)
{
    return [NSColor colorWithCalibratedRed: (CGFloat)c.r green: (CGFloat)c.g blue: (CGFloat)c.b alpha: 1.0];
}

/* Live user-selected accent color (reads PuntaDesktopColor with luminance clamping) */
static inline NSColor *puntaAccentColor(CGFloat alpha)
{
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaDesktopColor"];
    if (!hex || ![hex hasPrefix: @"#"] || [hex length] != 7) {
        return [NSColor colorWithCalibratedRed: 0.18 green: 0.36 blue: 0.36 alpha: alpha];
    }
    unsigned int ri = 0, gi = 0, bi = 0;
    sscanf([hex UTF8String] + 1, "%02x%02x%02x", &ri, &gi, &bi);
    CGFloat r = ri / 255.0, g = gi / 255.0, b = bi / 255.0;
    CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
    if (lum > 0.62) {
        CGFloat k = 0.58 / lum;
        r *= k; g *= k; b *= k;
    } else if (lum < 0.15) {
        r += 0.12; g += 0.12; b += 0.15;
    }
    return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: alpha];
}

/* Automatic high-contrast foreground color (white or dark ink) for a given background */
static inline NSColor *puntaContrastTextColor(NSColor *bg)
{
    NSColor *rgb = [bg colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
    if (!rgb) return [NSColor whiteColor];
    CGFloat lum = 0.299 * [rgb redComponent] + 0.587 * [rgb greenComponent] + 0.114 * [rgb blueComponent];
    if (lum < 0.55) {
        return [NSColor whiteColor];
    }
    return [NSColor colorWithCalibratedRed: 0.10 green: 0.10 blue: 0.14 alpha: 1.0];
}

/* Semantic Surface Tokens (from /Library/Punta/theme.conf) */
static inline NSColor *puntaColorWindowBg(void)         { return _puntaNSColorFromRGB(punta_theme_config()->window_bg); }
static inline NSColor *puntaColorToolbarBg(void)        { return _puntaNSColorFromRGB(punta_theme_config()->toolbar_bg); }
static inline NSColor *puntaColorSurfaceBg(void)        { return _puntaNSColorFromRGB(punta_theme_config()->surface_bg); }
static inline NSColor *puntaColorTabBarBg(void)         { return _puntaNSColorFromRGB(punta_theme_config()->tabbar_bg); }
static inline NSColor *puntaColorTabInactiveBg(void)    { return _puntaNSColorFromRGB(punta_theme_config()->tab_inactive_bg); }
static inline NSColor *puntaColorTableHeaderBg(void)    { return _puntaNSColorFromRGB(punta_theme_config()->table_header_bg); }
static inline NSColor *puntaColorControlBg(void)        { return _puntaNSColorFromRGB(punta_theme_config()->control_bg); }
static inline NSColor *puntaColorControlHoverBg(void)   { return _puntaNSColorFromRGB(punta_theme_config()->control_hover_bg); }
static inline NSColor *puntaColorControlPressedBg(void) { return _puntaNSColorFromRGB(punta_theme_config()->control_pressed_bg); }

/* Semantic Border & Divider Tokens */
static inline NSColor *puntaColorBorder(void)           { return _puntaNSColorFromRGB(punta_theme_config()->border); }
static inline NSColor *puntaColorHairline(void)         { return _puntaNSColorFromRGB(punta_theme_config()->hairline); }
static inline NSColor *puntaColorSeparator(void)        { return _puntaNSColorFromRGB(punta_theme_config()->separator); }

/* Semantic Text / Icon Ink Tokens */
static inline NSColor *puntaColorTextPrimary(void)      { return _puntaNSColorFromRGB(punta_theme_config()->text_primary); }
static inline NSColor *puntaColorTextSecondary(void)    { return _puntaNSColorFromRGB(punta_theme_config()->text_secondary); }
static inline NSColor *puntaColorTextDisabled(void)     { return _puntaNSColorFromRGB(punta_theme_config()->text_disabled); }

#endif /* PUNTA_THEME_TOKENS_H */
