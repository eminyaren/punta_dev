#include "os7wm.h"

void render_frame(Client *c) {
    if (!c || !c->frame) return;

    int fw = c->w + 2 * BORDER_WIDTH;
    int fh = c->is_shaded ? TITLEBAR_HEIGHT : (c->h + TITLEBAR_HEIGHT + BORDER_WIDTH);

    cairo_surface_t *surface = cairo_xlib_surface_create(dpy, c->frame,
                                DefaultVisual(dpy, screen), fw, fh);
    cairo_t *cr = cairo_create(surface);

    /* 1. Başlık çubuğu: gradient arka plan */
    cairo_pattern_t *grad = cairo_pattern_create_linear(0, 0, 0, TITLEBAR_HEIGHT);
    if (c->is_active) {
        cairo_pattern_add_color_stop_rgb(grad, 0.0, 0.98, 0.98, 0.99);
        cairo_pattern_add_color_stop_rgb(grad, 1.0, 0.84, 0.84, 0.88);
    } else {
        cairo_pattern_add_color_stop_rgb(grad, 0.0, 0.93, 0.93, 0.94);
        cairo_pattern_add_color_stop_rgb(grad, 1.0, 0.86, 0.86, 0.88);
    }
    cairo_set_source(cr, grad);
    cairo_rectangle(cr, 0, 0, fw, TITLEBAR_HEIGHT);
    cairo_fill(cr);
    cairo_pattern_destroy(grad);

    /* Pencere gövdesi arka planı */
    if (!c->is_shaded) {
        cairo_set_source_rgb(cr, 0.95, 0.95, 0.96);
        cairo_rectangle(cr, 0, TITLEBAR_HEIGHT, fw, fh - TITLEBAR_HEIGHT);
        cairo_fill(cr);
    }

    /* Dış çerçeve */
    cairo_set_source_rgb(cr, COLOR_BORDER_R, COLOR_BORDER_G, COLOR_BORDER_B);
    cairo_set_line_width(cr, 1.0);
    cairo_rectangle(cr, 0.5, 0.5, fw - 1.0, fh - 1.0);
    cairo_stroke(cr);

    /* İç üst parlak çizgi */
    cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.8);
    cairo_move_to(cr, 1.0, 1.5);
    cairo_line_to(cr, fw - 1.0, 1.5);
    cairo_stroke(cr);

    /* Başlık çubuğu alt ayırıcı */
    cairo_set_source_rgb(cr, 0.55, 0.55, 0.60);
    cairo_move_to(cr, 0.0, TITLEBAR_HEIGHT - 0.5);
    cairo_line_to(cr, fw, TITLEBAR_HEIGHT - 0.5);
    cairo_stroke(cr);

    /* 2. Başlık metni */
    const char *title = c->name ? c->name : "Untitled";
    cairo_select_font_face(cr, "Inter", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_BOLD);
    cairo_set_font_size(cr, 11.5);

    cairo_text_extents_t extents;
    cairo_text_extents(cr, title, &extents);

    double text_x = (fw - extents.width) / 2.0;
    double text_y = (TITLEBAR_HEIGHT + extents.height) / 2.0 - 1.0;

    /* Metin etrafındaki boşluk sınırları (pinstripe hesabı için) */
    double box_left  = text_x - 10.0;
    double box_right = text_x + extents.width + 10.0;

    double ps_start = BUTTON_MARGIN + BUTTON_SIZE + 10.0;
    double ps_end   = fw - (BUTTON_MARGIN + 3 * BUTTON_SIZE + 24.0);

    /* 3. Vektörel Pinstripe çizgileri */
    if (c->is_active) {
        cairo_set_line_width(cr, 1.0);
        for (int i = 0; i < 5; i++) {
            double py = 5.5 + i * 3.5;

            /* Koyu ve açık çift çizgi efekti */
            cairo_set_source_rgba(cr, 0.55, 0.55, 0.62, 0.9);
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

            /* Parlak vurgu çizgisi (hemen altında) */
            cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.6);
            if (box_left > ps_start) {
                cairo_move_to(cr, ps_start, py + 1.0);
                cairo_line_to(cr, box_left, py + 1.0);
                cairo_stroke(cr);
            }
            if (ps_end > box_right) {
                cairo_move_to(cr, box_right, py + 1.0);
                cairo_line_to(cr, ps_end, py + 1.0);
                cairo_stroke(cr);
            }
        }
    } else {
        /* Pasif: klasik System 7 / Platinum düz soluk başlık çubuğu (çizgisiz) */
    }

    /* 4. Başlık metni: gölge + metin */
    if (c->is_active) {
        /* Hafif gölge */
        cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.7);
        cairo_move_to(cr, text_x + 0.5, text_y + 0.5);
        cairo_show_text(cr, title);
        cairo_set_source_rgb(cr, 0.08, 0.08, 0.10);
    } else {
        cairo_set_source_rgb(cr, 0.50, 0.50, 0.54);
    }
    cairo_move_to(cr, text_x, text_y);
    cairo_show_text(cr, title);

    /* 5. Butonlar */
    cairo_set_line_width(cr, 1.2);

    double by = ((TITLEBAR_HEIGHT - BUTTON_SIZE) / 2.0) + 0.5;
    double alpha = c->is_active ? 1.0 : 0.35;

    /* Kapatma (Sol) */
    double bx = BUTTON_MARGIN + 0.5;
    cairo_set_source_rgba(cr, 0.15, 0.15, 0.18, alpha);
    cairo_rectangle(cr, bx, by, BUTTON_SIZE, BUTTON_SIZE);
    cairo_stroke(cr);
    /* İç parlak kenar */
    cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, alpha * 0.5);
    cairo_rectangle(cr, bx + 1.5, by + 1.5, BUTTON_SIZE - 3.0, BUTTON_SIZE - 3.0);
    cairo_stroke(cr);

    /* Minimize (Sağdan 3.) */
    double mx = fw - (BUTTON_MARGIN + 3 * BUTTON_SIZE + 12.0) + 0.5;
    cairo_set_source_rgba(cr, 0.15, 0.15, 0.18, alpha);
    cairo_rectangle(cr, mx, by, BUTTON_SIZE, BUTTON_SIZE);
    cairo_stroke(cr);
    cairo_set_line_width(cr, 1.8);
    cairo_move_to(cr, mx + 3.0, by + BUTTON_SIZE - 4.0);
    cairo_line_to(cr, mx + BUTTON_SIZE - 3.0, by + BUTTON_SIZE - 4.0);
    cairo_stroke(cr);
    cairo_set_line_width(cr, 1.2);

    /* Zoom (Sağdan 2.) */
    double zx = fw - (BUTTON_MARGIN + 2 * BUTTON_SIZE + 6.0) + 0.5;
    cairo_set_source_rgba(cr, 0.15, 0.15, 0.18, alpha);
    cairo_rectangle(cr, zx, by, BUTTON_SIZE, BUTTON_SIZE);
    cairo_stroke(cr);
    cairo_rectangle(cr, zx + 3.5, by + 3.5, BUTTON_SIZE - 7.0, BUTTON_SIZE - 7.0);
    cairo_stroke(cr);

    /* WindowShade (En Sağ) */
    double sx = fw - (BUTTON_MARGIN + BUTTON_SIZE) + 0.5;
    cairo_set_source_rgba(cr, 0.15, 0.15, 0.18, alpha);
    cairo_rectangle(cr, sx, by, BUTTON_SIZE, BUTTON_SIZE);
    cairo_stroke(cr);
    cairo_set_line_width(cr, 1.0);
    cairo_move_to(cr, sx + 2.5, by + 4.5);
    cairo_line_to(cr, sx + BUTTON_SIZE - 2.5, by + 4.5);
    cairo_move_to(cr, sx + 2.5, by + BUTTON_SIZE - 4.5);
    cairo_line_to(cr, sx + BUTTON_SIZE - 2.5, by + BUTTON_SIZE - 4.5);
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
