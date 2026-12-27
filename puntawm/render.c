#include "puntawm.h"
#include "../PuntaKit/PuntaThemeConfig.h"

static void truncate_title_utf8(cairo_t *cr, const char *src, double max_w,
                                char *out, size_t out_sz) {
    if (!src || out_sz == 0) {
        if (out_sz > 0) out[0] = '\0';
        return;
    }
    cairo_text_extents_t ext;
    cairo_text_extents(cr, src, &ext);
    if (ext.width <= max_w) {
        snprintf(out, out_sz, "%s", src);
        return;
    }
    if (max_w < 24.0) {
        snprintf(out, out_sz, "...");
        return;
    }

    /* Collect UTF-8 codepoint byte offsets so multi-byte Turkish chars are never split */
    size_t len = strlen(src);
    size_t offs[512];
    size_t ncp = 0;
    for (size_t i = 0; i < len && ncp < 511; i++) {
        if (((unsigned char)src[i] & 0xC0) != 0x80) {
            offs[ncp++] = i;
        }
    }
    offs[ncp] = len;

    if (ncp <= 4) {
        snprintf(out, out_sz, "...");
        return;
    }

    /* Binary search maximum total kept codepoints (60% prefix + "..." + 40% suffix) */
    size_t lo = 2, hi = ncp - 1, best = 2;
    char cand[512];
    while (lo <= hi) {
        size_t mid = (lo + hi) / 2;
        size_t pre = (mid * 3) / 5;
        if (pre < 1) pre = 1;
        size_t suf = mid - pre;
        size_t pre_bytes = offs[pre];
        size_t suf_start = offs[ncp - suf];
        size_t suf_bytes = len - suf_start;
        if (pre_bytes + 3 + suf_bytes >= sizeof(cand)) {
            if (mid == 0) break;
            hi = mid - 1;
            continue;
        }
        memcpy(cand, src, pre_bytes);
        memcpy(cand + pre_bytes, "...", 3);
        memcpy(cand + pre_bytes + 3, src + suf_start, suf_bytes);
        cand[pre_bytes + 3 + suf_bytes] = '\0';

        cairo_text_extents(cr, cand, &ext);
        if (ext.width <= max_w) {
            best = mid;
            lo = mid + 1;
        } else {
            if (mid == 0) break;
            hi = mid - 1;
        }
    }

    size_t pre = (best * 3) / 5;
    if (pre < 1) pre = 1;
    size_t suf = best - pre;
    size_t pre_bytes = offs[pre];
    size_t suf_start = offs[ncp - suf];
    size_t suf_bytes = len - suf_start;
    if (pre_bytes + 3 + suf_bytes >= out_sz) {
        snprintf(out, out_sz, "...");
        return;
    }
    memcpy(out, src, pre_bytes);
    memcpy(out + pre_bytes, "...", 3);
    memcpy(out + pre_bytes + 3, src + suf_start, suf_bytes);
    out[pre_bytes + 3 + suf_bytes] = '\0';
}

static void draw_rounded_rect(cairo_t *cr, double x, double y, double w, double h, double r) {
    if (r > w * 0.5) r = w * 0.5;
    if (r > h * 0.5) r = h * 0.5;
    cairo_new_sub_path(cr);
    cairo_arc(cr, x + w - r, y + r,     r, -1.5707963, 0.0);
    cairo_arc(cr, x + w - r, y + h - r, r,  0.0,       1.5707963);
    cairo_arc(cr, x + r,     y + h - r, r,  1.5707963, 3.1415926);
    cairo_arc(cr, x + r,     y + r,     r,  3.1415926, 4.7123889);
    cairo_close_path(cr);
}

void render_frame(Client *c) {
    if (!c || !c->frame || c->is_csd) return;

    int fw = c->w + 2 * BORDER_WIDTH;
    int fh = c->is_shaded ? TITLEBAR_HEIGHT : (c->h + TITLEBAR_HEIGHT + BORDER_WIDTH);

    cairo_surface_t *surface = cairo_xlib_surface_create(dpy, c->frame,
                                DefaultVisual(dpy, screen), fw, fh);
    cairo_t *cr = cairo_create(surface);

    const PuntaThemeConfig *tc = punta_theme_config();

    /* 1. Başlık çubuğu (/Library/Punta/theme.conf) */
    cairo_pattern_t *grad = cairo_pattern_create_linear(0, 0, 0, TITLEBAR_HEIGHT);
    if (c->is_active) {
        cairo_pattern_add_color_stop_rgb(grad, 0.0, tc->wm_title_active_top.r, tc->wm_title_active_top.g, tc->wm_title_active_top.b);
        cairo_pattern_add_color_stop_rgb(grad, 1.0, tc->wm_title_active_bottom.r, tc->wm_title_active_bottom.g, tc->wm_title_active_bottom.b);
    } else {
        cairo_pattern_add_color_stop_rgb(grad, 0.0, tc->wm_title_inactive_top.r, tc->wm_title_inactive_top.g, tc->wm_title_inactive_top.b);
        cairo_pattern_add_color_stop_rgb(grad, 1.0, tc->wm_title_inactive_bottom.r, tc->wm_title_inactive_bottom.g, tc->wm_title_inactive_bottom.b);
    }
    cairo_set_source(cr, grad);
    cairo_rectangle(cr, 0, 0, fw, TITLEBAR_HEIGHT);
    cairo_fill(cr);
    cairo_pattern_destroy(grad);

    /* Pencere gövdesi arka planı */
    if (!c->is_shaded) {
        cairo_set_source_rgb(cr, tc->window_bg.r, tc->window_bg.g, tc->window_bg.b);
        cairo_rectangle(cr, 0, TITLEBAR_HEIGHT, fw, fh - TITLEBAR_HEIGHT);
        cairo_fill(cr);
    }

    /* Yumuşak dış çerçeve */
    PuntaRGB bCol = c->is_active ? tc->wm_border_active : tc->wm_border_inactive;
    cairo_set_source_rgb(cr, bCol.r, bCol.g, bCol.b);
    cairo_set_line_width(cr, 1.0);
    cairo_rectangle(cr, 0.5, 0.5, fw - 1.0, fh - 1.0);
    cairo_stroke(cr);

    /* Başlık çubuğu alt ince ayırıcı */
    PuntaRGB tbBot = c->is_active ? tc->wm_title_bottom_active : tc->wm_title_bottom_inactive;
    cairo_set_source_rgb(cr, tbBot.r, tbBot.g, tbBot.b);
    cairo_move_to(cr, 1.0, TITLEBAR_HEIGHT - 0.5);
    cairo_line_to(cr, fw - 1.0, TITLEBAR_HEIGHT - 0.5);
    cairo_stroke(cr);

    /* 2. Başlık metni (UTF-8 güvenli ortadan kısaltma ile) */
    const char *raw_title = c->name ? c->name : "Untitled";
    cairo_select_font_face(cr, "Inter", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_BOLD);
    cairo_set_font_size(cr, 11.5);

    double ps_start = BUTTON_MARGIN + BUTTON_SIZE + 10.0;
    double ps_end   = fw - (BUTTON_MARGIN + 3 * BUTTON_SIZE + 24.0);
    double max_title_w = ps_end - ps_start - 16.0;

    char disp_title[512];
    truncate_title_utf8(cr, raw_title, max_title_w, disp_title, sizeof(disp_title));
    const char *title = disp_title;

    cairo_text_extents_t extents;
    cairo_text_extents(cr, title, &extents);

    double text_x = (fw - extents.width) / 2.0;
    if (text_x < ps_start + 8.0) {
        text_x = ps_start + ((ps_end - ps_start) - extents.width) / 2.0;
        if (text_x < ps_start + 4.0) text_x = ps_start + 4.0;
    }
    if (text_x + extents.width > ps_end - 8.0 && (ps_end - ps_start) > extents.width) {
        text_x = ps_end - 8.0 - extents.width;
    }
    double text_y = (TITLEBAR_HEIGHT + extents.height) / 2.0 - 1.0;

    /* Metin etrafındaki boşluk sınırları (pinstripe hesabı için) */
    double box_left  = text_x - 10.0;
    double box_right = text_x + extents.width + 10.0;

    /* 3. İnce, hafif Flat-Platinum çizgileri (theme.conf ile kapatılabilir) */
    if (c->is_active && tc->wm_pinstripes_enabled) {
        cairo_set_line_width(cr, 1.0);
        cairo_set_source_rgba(cr, tc->wm_pinstripe.r, tc->wm_pinstripe.g, tc->wm_pinstripe.b, tc->wm_pinstripe_alpha);
        for (int i = 0; i < 4; i++) {
            double py = 7.5 + i * 3.0;
            if (box_left > ps_start) {
                cairo_move_to(cr, ps_start, py);
                cairo_line_to(cr, box_left, py);
                cairo_stroke(cr);
            }
            if (ps_end > box_right) {
                cairo_move_to(cr, box_right, py);
                cairo_line_to(cr, ps_end, py);
                cairo_stroke(cr);
            }
        }
    }

    /* 4. Başlık metni (buton alanına taşmayı önleyen kırpma ile) */
    if (ps_end > ps_start + 4.0) {
        cairo_save(cr);
        cairo_rectangle(cr, ps_start, 0.0, ps_end - ps_start, TITLEBAR_HEIGHT);
        cairo_clip(cr);
        PuntaRGB tCol = c->is_active ? tc->wm_title_text_active : tc->wm_title_text_inactive;
        cairo_set_source_rgb(cr, tCol.r, tCol.g, tCol.b);
        cairo_move_to(cr, text_x, text_y);
        cairo_show_text(cr, title);
        cairo_restore(cr);
    }

    /* 5. Modern yumuşak kenarlıklı düz pencere düğmeleri */
    double by = ((TITLEBAR_HEIGHT - BUTTON_SIZE) / 2.0) + 0.5;
    PuntaRGB bFill   = c->is_active ? tc->wm_btn_fill_active   : tc->wm_btn_fill_inactive;
    PuntaRGB bStroke = c->is_active ? tc->wm_btn_border_active : tc->wm_btn_border_inactive;
    PuntaRGB bInk    = c->is_active ? tc->wm_btn_ink_active    : tc->wm_btn_ink_inactive;
    double   bRad    = tc->wm_btn_radius;

    /* Kapatma (Sol) */
    double bx = BUTTON_MARGIN + 0.5;
    draw_rounded_rect(cr, bx, by, BUTTON_SIZE, BUTTON_SIZE, bRad);
    cairo_set_source_rgb(cr, bFill.r, bFill.g, bFill.b);
    cairo_fill_preserve(cr);
    cairo_set_source_rgb(cr, bStroke.r, bStroke.g, bStroke.b);
    cairo_set_line_width(cr, 1.0);
    cairo_stroke(cr);

    /* Minimize (Sağdan 3.) */
    double mx = fw - (BUTTON_MARGIN + 3 * BUTTON_SIZE + 12.0) + 0.5;
    draw_rounded_rect(cr, mx, by, BUTTON_SIZE, BUTTON_SIZE, bRad);
    cairo_set_source_rgb(cr, bFill.r, bFill.g, bFill.b);
    cairo_fill_preserve(cr);
    cairo_set_source_rgb(cr, bStroke.r, bStroke.g, bStroke.b);
    cairo_set_line_width(cr, 1.0);
    cairo_stroke(cr);
    cairo_set_source_rgb(cr, bInk.r, bInk.g, bInk.b);
    cairo_set_line_width(cr, 1.4);
    cairo_move_to(cr, mx + 3.5, by + BUTTON_SIZE - 4.0);
    cairo_line_to(cr, mx + BUTTON_SIZE - 3.5, by + BUTTON_SIZE - 4.0);
    cairo_stroke(cr);

    /* Zoom (Sağdan 2.) */
    double zx = fw - (BUTTON_MARGIN + 2 * BUTTON_SIZE + 6.0) + 0.5;
    draw_rounded_rect(cr, zx, by, BUTTON_SIZE, BUTTON_SIZE, bRad);
    cairo_set_source_rgb(cr, bFill.r, bFill.g, bFill.b);
    cairo_fill_preserve(cr);
    cairo_set_source_rgb(cr, bStroke.r, bStroke.g, bStroke.b);
    cairo_set_line_width(cr, 1.0);
    cairo_stroke(cr);
    cairo_set_source_rgb(cr, bInk.r, bInk.g, bInk.b);
    cairo_rectangle(cr, zx + 3.5, by + 3.5, BUTTON_SIZE - 7.0, BUTTON_SIZE - 7.0);
    cairo_stroke(cr);

    /* WindowShade (En Sağ) */
    double sx = fw - (BUTTON_MARGIN + BUTTON_SIZE) + 0.5;
    draw_rounded_rect(cr, sx, by, BUTTON_SIZE, BUTTON_SIZE, bRad);
    cairo_set_source_rgb(cr, bFill.r, bFill.g, bFill.b);
    cairo_fill_preserve(cr);
    cairo_set_source_rgb(cr, bStroke.r, bStroke.g, bStroke.b);
    cairo_set_line_width(cr, 1.0);
    cairo_stroke(cr);
    cairo_set_source_rgb(cr, bInk.r, bInk.g, bInk.b);
    cairo_move_to(cr, sx + 3.0, by + 4.5);
    cairo_line_to(cr, sx + BUTTON_SIZE - 3.0, by + 4.5);
    cairo_move_to(cr, sx + 3.0, by + BUTTON_SIZE - 4.5);
    cairo_line_to(cr, sx + BUTTON_SIZE - 3.0, by + BUTTON_SIZE - 4.5);
    cairo_stroke(cr);

    /* 6. Grow Box (Sağ Alt Köşe) */
    if (!c->is_shaded) {
        double gx = fw - GROW_BOX_SIZE;
        double gy = fh - GROW_BOX_SIZE;
        cairo_set_line_width(cr, 1.0);
        for (int i = 0; i < 3; i++) {
            double offset = 4.0 + i * 4.0;
            cairo_set_source_rgba(cr, 0.55, 0.55, 0.62, 0.8);
            cairo_move_to(cr, gx + offset, gy + GROW_BOX_SIZE - 2.0);
            cairo_line_to(cr, gx + GROW_BOX_SIZE - 2.0, gy + offset);
            cairo_stroke(cr);
            cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.5);
            cairo_move_to(cr, gx + offset + 1.0, gy + GROW_BOX_SIZE - 2.0);
            cairo_line_to(cr, gx + GROW_BOX_SIZE - 2.0, gy + offset + 1.0);
            cairo_stroke(cr);
        }
    }

    cairo_destroy(cr);
    cairo_surface_destroy(surface);
}
