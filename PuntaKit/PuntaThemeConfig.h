#ifndef PUNTA_THEME_CONFIG_H
#define PUNTA_THEME_CONFIG_H

/* ============================================================================
 * Punta OS Pure-C Runtime Theme Configuration Loader
 *
 * Shared by BOTH pure-C components (puntawm) and Objective-C components
 * (PuntaThemeTokens.h -> PuntaTheme, PuntaToolbar, PuntaDock, all Punta* apps).
 * Reads /Library/Punta/theme.conf (with optional ~/Library/Punta/theme.conf
 * override) so the entire OS can be restyled without recompiling binaries.
 * ============================================================================ */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

typedef struct {
    double r, g, b;
} PuntaRGB;

typedef struct {
    int loaded;
    PuntaRGB window_bg;
    PuntaRGB toolbar_bg;
    PuntaRGB surface_bg;
    PuntaRGB tabbar_bg;
    PuntaRGB tab_inactive_bg;
    PuntaRGB table_header_bg;
    PuntaRGB control_bg;
    PuntaRGB control_hover_bg;
    PuntaRGB control_pressed_bg;
    PuntaRGB border;
    PuntaRGB hairline;
    PuntaRGB separator;
    PuntaRGB text_primary;
    PuntaRGB text_secondary;
    PuntaRGB text_disabled;
    double radius_control;
    double radius_card;

    PuntaRGB wm_title_active_top;
    PuntaRGB wm_title_active_bottom;
    PuntaRGB wm_title_inactive_top;
    PuntaRGB wm_title_inactive_bottom;
    PuntaRGB wm_border_active;
    PuntaRGB wm_border_inactive;
    PuntaRGB wm_title_bottom_active;
    PuntaRGB wm_title_bottom_inactive;
    PuntaRGB wm_pinstripe;
    double   wm_pinstripe_alpha;
    int      wm_pinstripes_enabled;
    PuntaRGB wm_title_text_active;
    PuntaRGB wm_title_text_inactive;
    PuntaRGB wm_btn_fill_active;
    PuntaRGB wm_btn_fill_inactive;
    PuntaRGB wm_btn_border_active;
    PuntaRGB wm_btn_border_inactive;
    PuntaRGB wm_btn_ink_active;
    PuntaRGB wm_btn_ink_inactive;
    double   wm_btn_radius;
} PuntaThemeConfig;

static inline PuntaRGB punta_rgb_hex(const char *hex, PuntaRGB fallback)
{
    if (!hex || hex[0] != '#' || strlen(hex) < 7) return fallback;
    unsigned int ri = 0, gi = 0, bi = 0;
    if (sscanf(hex + 1, "%02x%02x%02x", &ri, &gi, &bi) != 3) return fallback;
    PuntaRGB c;
    c.r = ri / 255.0;
    c.g = gi / 255.0;
    c.b = bi / 255.0;
    return c;
}

static inline void punta_theme_init_defaults(PuntaThemeConfig *c)
{
    c->window_bg               = (PuntaRGB){0.945, 0.945, 0.957};
    c->toolbar_bg              = (PuntaRGB){0.925, 0.925, 0.941};
    c->surface_bg              = (PuntaRGB){0.973, 0.973, 0.980};
    c->tabbar_bg               = (PuntaRGB){0.894, 0.894, 0.918};
    c->tab_inactive_bg         = (PuntaRGB){0.918, 0.918, 0.937};
    c->table_header_bg         = (PuntaRGB){0.941, 0.941, 0.957};
    c->control_bg              = (PuntaRGB){0.976, 0.976, 0.984};
    c->control_hover_bg        = (PuntaRGB){0.886, 0.886, 0.914};
    c->control_pressed_bg      = (PuntaRGB){0.835, 0.835, 0.871};
    c->border                  = (PuntaRGB){0.776, 0.776, 0.816};
    c->hairline                = (PuntaRGB){0.824, 0.824, 0.855};
    c->separator               = (PuntaRGB){0.788, 0.788, 0.824};
    c->text_primary            = (PuntaRGB){0.141, 0.141, 0.180};
    c->text_secondary          = (PuntaRGB){0.341, 0.341, 0.400};
    c->text_disabled           = (PuntaRGB){0.580, 0.580, 0.631};
    c->radius_control          = 4.0;
    c->radius_card             = 4.0;

    c->wm_title_active_top     = (PuntaRGB){0.945, 0.945, 0.957};
    c->wm_title_active_bottom  = (PuntaRGB){0.906, 0.906, 0.925};
    c->wm_title_inactive_top   = (PuntaRGB){0.933, 0.933, 0.949};
    c->wm_title_inactive_bottom= (PuntaRGB){0.925, 0.925, 0.941};
    c->wm_border_active        = (PuntaRGB){0.278, 0.278, 0.322};
    c->wm_border_inactive      = (PuntaRGB){0.478, 0.478, 0.541};
    c->wm_title_bottom_active  = (PuntaRGB){0.769, 0.769, 0.808};
    c->wm_title_bottom_inactive= (PuntaRGB){0.831, 0.831, 0.863};
    c->wm_pinstripe            = (PuntaRGB){0.722, 0.722, 0.769};
    c->wm_pinstripe_alpha      = 0.55;
    c->wm_pinstripes_enabled   = 1;
    c->wm_title_text_active    = (PuntaRGB){0.141, 0.141, 0.180};
    c->wm_title_text_inactive  = (PuntaRGB){0.522, 0.522, 0.580};
    c->wm_btn_fill_active      = (PuntaRGB){0.969, 0.969, 0.980};
    c->wm_btn_fill_inactive    = (PuntaRGB){0.941, 0.941, 0.953};
    c->wm_btn_border_active    = (PuntaRGB){0.478, 0.478, 0.525};
    c->wm_btn_border_inactive  = (PuntaRGB){0.702, 0.702, 0.745};
    c->wm_btn_ink_active       = (PuntaRGB){0.239, 0.239, 0.282};
    c->wm_btn_ink_inactive     = (PuntaRGB){0.580, 0.580, 0.631};
    c->wm_btn_radius           = 2.5;
}

static inline char *punta_trim_inplace(char *s)
{
    while (*s && isspace((unsigned char)*s)) s++;
    size_t n = strlen(s);
    while (n > 0 && isspace((unsigned char)s[n - 1])) s[--n] = '\0';
    return s;
}

static inline void punta_theme_load_file(PuntaThemeConfig *c, const char *path)
{
    if (!path) return;
    FILE *fp = fopen(path, "r");
    if (!fp) return;
    char line[256];
    while (fgets(line, sizeof(line), fp)) {
        char *p = punta_trim_inplace(line);
        if (!p[0] || p[0] == '#') continue;
        char *eq = strchr(p, '=');
        if (!eq) continue;
        *eq = '\0';
        char *k = punta_trim_inplace(p);
        char *v = punta_trim_inplace(eq + 1);
        if (!k[0] || !v[0]) continue;

        if      (strcmp(k, "window_bg") == 0)                c->window_bg = punta_rgb_hex(v, c->window_bg);
        else if (strcmp(k, "toolbar_bg") == 0)               c->toolbar_bg = punta_rgb_hex(v, c->toolbar_bg);
        else if (strcmp(k, "surface_bg") == 0)               c->surface_bg = punta_rgb_hex(v, c->surface_bg);
        else if (strcmp(k, "tabbar_bg") == 0)                c->tabbar_bg = punta_rgb_hex(v, c->tabbar_bg);
        else if (strcmp(k, "tab_inactive_bg") == 0)          c->tab_inactive_bg = punta_rgb_hex(v, c->tab_inactive_bg);
        else if (strcmp(k, "table_header_bg") == 0)          c->table_header_bg = punta_rgb_hex(v, c->table_header_bg);
        else if (strcmp(k, "control_bg") == 0)               c->control_bg = punta_rgb_hex(v, c->control_bg);
        else if (strcmp(k, "control_hover_bg") == 0)         c->control_hover_bg = punta_rgb_hex(v, c->control_hover_bg);
        else if (strcmp(k, "control_pressed_bg") == 0)       c->control_pressed_bg = punta_rgb_hex(v, c->control_pressed_bg);
        else if (strcmp(k, "border") == 0)                   c->border = punta_rgb_hex(v, c->border);
        else if (strcmp(k, "hairline") == 0)                 c->hairline = punta_rgb_hex(v, c->hairline);
        else if (strcmp(k, "separator") == 0)                c->separator = punta_rgb_hex(v, c->separator);
        else if (strcmp(k, "text_primary") == 0)             c->text_primary = punta_rgb_hex(v, c->text_primary);
        else if (strcmp(k, "text_secondary") == 0)           c->text_secondary = punta_rgb_hex(v, c->text_secondary);
        else if (strcmp(k, "text_disabled") == 0)            c->text_disabled = punta_rgb_hex(v, c->text_disabled);
        else if (strcmp(k, "radius_control") == 0)           c->radius_control = atof(v);
        else if (strcmp(k, "radius_card") == 0)              c->radius_card = atof(v);
        else if (strcmp(k, "wm_title_active_top") == 0)      c->wm_title_active_top = punta_rgb_hex(v, c->wm_title_active_top);
        else if (strcmp(k, "wm_title_active_bottom") == 0)   c->wm_title_active_bottom = punta_rgb_hex(v, c->wm_title_active_bottom);
        else if (strcmp(k, "wm_title_inactive_top") == 0)    c->wm_title_inactive_top = punta_rgb_hex(v, c->wm_title_inactive_top);
        else if (strcmp(k, "wm_title_inactive_bottom") == 0) c->wm_title_inactive_bottom = punta_rgb_hex(v, c->wm_title_inactive_bottom);
        else if (strcmp(k, "wm_border_active") == 0)         c->wm_border_active = punta_rgb_hex(v, c->wm_border_active);
        else if (strcmp(k, "wm_border_inactive") == 0)       c->wm_border_inactive = punta_rgb_hex(v, c->wm_border_inactive);
        else if (strcmp(k, "wm_title_bottom_active") == 0)   c->wm_title_bottom_active = punta_rgb_hex(v, c->wm_title_bottom_active);
        else if (strcmp(k, "wm_title_bottom_inactive") == 0) c->wm_title_bottom_inactive = punta_rgb_hex(v, c->wm_title_bottom_inactive);
        else if (strcmp(k, "wm_pinstripe") == 0)             c->wm_pinstripe = punta_rgb_hex(v, c->wm_pinstripe);
        else if (strcmp(k, "wm_pinstripe_alpha") == 0)       c->wm_pinstripe_alpha = atof(v);
        else if (strcmp(k, "wm_pinstripes_enabled") == 0)    c->wm_pinstripes_enabled = atoi(v);
        else if (strcmp(k, "wm_title_text_active") == 0)     c->wm_title_text_active = punta_rgb_hex(v, c->wm_title_text_active);
        else if (strcmp(k, "wm_title_text_inactive") == 0)   c->wm_title_text_inactive = punta_rgb_hex(v, c->wm_title_text_inactive);
        else if (strcmp(k, "wm_btn_fill_active") == 0)       c->wm_btn_fill_active = punta_rgb_hex(v, c->wm_btn_fill_active);
        else if (strcmp(k, "wm_btn_fill_inactive") == 0)     c->wm_btn_fill_inactive = punta_rgb_hex(v, c->wm_btn_fill_inactive);
        else if (strcmp(k, "wm_btn_border_active") == 0)     c->wm_btn_border_active = punta_rgb_hex(v, c->wm_btn_border_active);
        else if (strcmp(k, "wm_btn_border_inactive") == 0)   c->wm_btn_border_inactive = punta_rgb_hex(v, c->wm_btn_border_inactive);
        else if (strcmp(k, "wm_btn_ink_active") == 0)        c->wm_btn_ink_active = punta_rgb_hex(v, c->wm_btn_ink_active);
        else if (strcmp(k, "wm_btn_ink_inactive") == 0)      c->wm_btn_ink_inactive = punta_rgb_hex(v, c->wm_btn_ink_inactive);
        else if (strcmp(k, "wm_btn_radius") == 0)            c->wm_btn_radius = atof(v);
    }
    fclose(fp);
}

static inline const PuntaThemeConfig *punta_theme_config(void)
{
    static PuntaThemeConfig cfg;
    if (!cfg.loaded) {
        punta_theme_init_defaults(&cfg);
        punta_theme_load_file(&cfg, "/Library/Punta/theme.conf");
        const char *home = getenv("HOME");
        if (home && home[0]) {
            char user_path[512];
            snprintf(user_path, sizeof(user_path), "%s/Library/Punta/theme.conf", home);
            punta_theme_load_file(&cfg, user_path);
        }
        cfg.loaded = 1;
    }
    return &cfg;
}

#endif /* PUNTA_THEME_CONFIG_H */
