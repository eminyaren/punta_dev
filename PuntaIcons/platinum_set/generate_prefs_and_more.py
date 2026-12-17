#!/usr/bin/env python3
"""
Platinum Neo-Classic v3.2 — 14 System Preferences (Denetim Masası) + 2 App Icons
Exports ONLY to `PuntaIcons/platinum_set/` and `Platinum Neo-Classic Icons/` (no OS integration).
"""

import math
import os
import shutil
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
from primitives import (
    C, iso_projector, rounded_poly_d, poly_d, open_path_d,
    path_el, line_el, iso_ellipse_pts, wrap_svg, rounded_iso_box, soft_shadow,
)


def g_shadow(s, lod, rx=68, y=168):
    return f'  <ellipse cx="{96*s:.1f}" cy="{y*s:.1f}" rx="{rx*s:.1f}" ry="{8.5*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.16 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>'


# =====================================================================
# 1. BAR VE DOCK (pref_desktop_ui)
# =====================================================================
def make_pref_desktop_ui(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 72)]
        parts.append(f'  <rect x="{22*s:.1f}" y="{40*s:.1f}" width="{148*s:.1f}" height="{120*s:.1f}" rx="{13*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <rect x="{22*s:.1f}" y="{32*s:.1f}" width="{148*s:.1f}" height="{120*s:.1f}" rx="{12*s:.1f}" fill="#D6E6EA" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Classic top Platinum Menu Bar
        mbar = f"M {22*s:.1f} {44*s:.1f} Q {22*s:.1f} {32*s:.1f} {34*s:.1f} {32*s:.1f} L {158*s:.1f} {32*s:.1f} Q {170*s:.1f} {32*s:.1f} {170*s:.1f} {44*s:.1f} L {170*s:.1f} {52*s:.1f} L {22*s:.1f} {52*s:.1f} Z"
        parts.append(path_el(mbar, fill="url(#platTop)", stroke=C["stroke"], sw=sw * 0.9))
        if lod == 1:
            parts.append(f'  <circle cx="{36*s:.1f}" cy="{42*s:.1f}" r="3.5" fill="{C["blue_dark"]}"/>')
            for xx in (50, 74, 98):
                parts.append(line_el((xx*s, 42*s), ((xx+14)*s, 42*s), C["anth_light"], 2.8))
        # Bottom Platinum Dock tray + 4 colorful mini app tiles!
        parts.append(f'  <rect x="{38*s:.1f}" y="{112*s:.1f}" width="{116*s:.1f}" height="{32*s:.1f}" rx="{9*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw*0.9:.2f}"/>')
        for idx, col in enumerate([C["blue_mid"], C["cyan"], C["coral"], C["green_led"]]):
            bx = (48 + idx * 26) * s
            parts.append(f'  <rect x="{bx:.1f}" y="{119*s:.1f}" width="{18*s:.1f}" height="{18*s:.1f}" rx="{4.5*s:.1f}" fill="{col}" stroke="{C["stroke"]}" stroke-width="{1.2*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="4" width="19" height="16" rx="2.5" fill="#D6E6EA" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="2.5" y="4" width="19" height="3.2" rx="1.2" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.1"/>
  <rect x="5" y="14" width="14" height="4.2" rx="1.2" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.1"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="2.5" width="13" height="11" rx="1.6" fill="#D6E6EA" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="1.5" y="2.5" width="13" height="2.4" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="0.9"/>
  <rect x="3.5" y="9.5" width="9" height="2.6" rx="0.8" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="0.9"/>""", 3)


# =====================================================================
# 2. YAZI TİPLERİ (pref_fonts)
# =====================================================================
def make_pref_fonts(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 64)]
        parts.append(f'  <rect x="{28*s:.1f}" y="{34*s:.1f}" width="{136*s:.1f}" height="{130*s:.1f}" rx="{16*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <rect x="{28*s:.1f}" y="{26*s:.1f}" width="{136*s:.1f}" height="{130*s:.1f}" rx="{15*s:.1f}" fill="url(#creamPage)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        if lod == 1:
            parts.append(line_el((42*s, 132*s), (150*s, 132*s), C["coral"], 1.6, 0.55))
            parts.append(line_el((42*s, 58*s), (150*s, 58*s), C["cyan"], 1.4, 0.45))
        parts.append(f'  <text x="{72*s:.1f}" y="{98*s:.1f}" fill="{C["anth_mid"]}" font-family="DejaVu Serif, Georgia, serif" font-weight="bold" font-size="{76*s:.1f}" text-anchor="middle" dominant-baseline="central">A</text>')
        parts.append(f'  <text x="{124*s:.1f}" y="{105*s:.1f}" fill="{C["blue_dark"]}" font-family="Noto Sans, DejaVu Sans, sans-serif" font-weight="bold" font-size="{64*s:.1f}" text-anchor="middle" dominant-baseline="central">a</text>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="3" y="3" width="18" height="18" rx="3" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <text x="12" y="15.5" fill="{C['anth_mid']}" font-family="DejaVu Serif, serif" font-weight="bold" font-size="11" text-anchor="middle">Aa</text>""", 3)
    return wrap_svg(16, f"""  <rect x="2" y="2" width="12" height="12" rx="2" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1"/>
  <text x="8" y="11" fill="{C['anth_mid']}" font-family="DejaVu Serif, serif" font-weight="bold" font-size="8" text-anchor="middle">A</text>""", 3)


# =====================================================================
# 3. DUVAR KAĞIDI (pref_wallpaper)
# =====================================================================
def make_pref_wallpaper(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 72)]
        parts.append(f'  <rect x="{20*s:.1f}" y="{40*s:.1f}" width="{152*s:.1f}" height="{120*s:.1f}" rx="{14*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <rect x="{20*s:.1f}" y="{32*s:.1f}" width="{152*s:.1f}" height="{120*s:.1f}" rx="{13*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Scenic wallpaper canvas
        parts.append(f'  <rect x="{32*s:.1f}" y="{44*s:.1f}" width="{128*s:.1f}" height="{96*s:.1f}" rx="{7*s:.1f}" fill="#CEE8E8" stroke="{C["stroke_in"]}" stroke-width="{1.3*s:.2f}"/>')
        parts.append(f'  <circle cx="{128*s:.1f}" cy="{68*s:.1f}" r="{12*s:.1f}" fill="#E6B86A"/>')
        parts.append(path_el(poly_d([(33*s, 139*s), (74*s, 84*s), (108*s, 118*s), (128*s, 96*s), (159*s, 139*s)]), fill="#84A88B"))
        parts.append(path_el(poly_d([(33*s, 139*s), (74*s, 84*s), (92*s, 139*s)]), fill="#658A6D"))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="4" width="19" height="16" rx="2.6" fill="#CEE8E8" stroke="{C['stroke']}" stroke-width="1.4"/>
  <circle cx="16" cy="8.5" r="1.8" fill="#E6B86A"/>
  <polygon points="3.5,19 8.5,11.5 13,16 15.5,13 20.5,19" fill="#6E8E74"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="2.5" width="13" height="11" rx="1.8" fill="#CEE8E8" stroke="{C['stroke']}" stroke-width="1"/>
  <circle cx="11" cy="5.5" r="1.2" fill="#E6B86A"/>
  <polygon points="2.2,12.8 6,7.5 9.5,11 13.8,12.8" fill="#6E8E74"/>""", 3)


# =====================================================================
# 4. EKRAN (pref_display)
# =====================================================================
def make_pref_display(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 54, y=170)]
        # Sculpted aluminum stand neck + base
        parts.append(path_el(rounded_poly_d([(76*s, 132*s), (116*s, 132*s), (124*s, 158*s), (68*s, 158*s)], 4*s), fill="url(#platRight)", stroke=C["stroke"], sw=sw))
        parts.append(f'  <rect x="{54*s:.1f}" y="{154*s:.1f}" width="{84*s:.1f}" height="{12*s:.1f}" rx="{5*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Widescreen Platinum monitor frame
        parts.append(f'  <rect x="{20*s:.1f}" y="{30*s:.1f}" width="{152*s:.1f}" height="{106*s:.1f}" rx="{12*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Glowing cyan/blue Platinum screen
        parts.append(f'  <rect x="{32*s:.1f}" y="{42*s:.1f}" width="{128*s:.1f}" height="{78*s:.1f}" rx="{6*s:.1f}" fill="url(#blueFront)" stroke="{C["stroke"]}" stroke-width="{1.5*s:.2f}"/>')
        if lod == 1:
            parts.append(path_el(poly_d([(34*s, 44*s), (158*s, 44*s), (158*s, 72*s), (34*s, 96*s)]), fill=C["white"], opacity=0.14))
        parts.append(f'  <circle cx="{96*s:.1f}" cy="{128*s:.1f}" r="{3.0*s:.1f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{0.9*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="8.5" y="16" width="7" height="3.5" fill="{C['plat_dark']}" stroke="{C['stroke']}" stroke-width="1.1"/>
  <line x1="6.5" y1="20" x2="17.5" y2="20" stroke="{C['stroke']}" stroke-width="1.8" stroke-linecap="round"/>
  <rect x="2.5" y="3.5" width="19" height="13" rx="2.2" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="4.5" y="5.5" width="15" height="9" rx="1" fill="{C['blue_mid']}"/>""", 3)
    return wrap_svg(16, f"""  <line x1="5" y1="13.5" x2="11" y2="13.5" stroke="{C['stroke']}" stroke-width="1.4" stroke-linecap="round"/>
  <rect x="1.5" y="2" width="13" height="9.5" rx="1.5" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="3" y="3.5" width="10" height="6.5" fill="{C['blue_mid']}"/>""", 3)


# =====================================================================
# 5. KLAVYE VE DİL (pref_keyboard)
# =====================================================================
def make_pref_keyboard(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 78, y=154)]
        # Sleek front-facing 2.5D compact Platinum keyboard chassis
        parts.append(f'  <rect x="{16*s:.1f}" y="{58*s:.1f}" width="{160*s:.1f}" height="{88*s:.1f}" rx="{13*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <rect x="{16*s:.1f}" y="{50*s:.1f}" width="{160*s:.1f}" height="{88*s:.1f}" rx="{12*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Green indicator LEDs at top-right
        for xx in (148, 158):
            parts.append(f'  <circle cx="{xx*s:.1f}" cy="{60*s:.1f}" r="{2.4*s:.1f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{0.8*s:.2f}"/>')
        # 3 rows of crisp mechanical keycaps + spacebar row
        key_rows = [
            (70, [(28,16),(48,16),(68,16),(88,16),(108,16),(128,16),(148,16)]),
            (90, [(28,20),(52,16),(72,16),(92,16),(112,16),(132,16),(152,12)]),
            (110,[(28,24),(56,64),(124,20),(148,16)]),
        ]
        for yy, row in key_rows:
            for (kx, kw) in row:
                fill_k = C["blue_light"] if (yy == 110 and kx == 56) else C["cream_light"]
                parts.append(f'  <rect x="{kx*s:.1f}" y="{yy*s:.1f}" width="{kw*s:.1f}" height="{15*s:.1f}" rx="{3.2*s:.1f}" fill="{fill_k}" stroke="{C["stroke_in"]}" stroke-width="{1.2*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2" y="6" width="20" height="12" rx="2.4" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="4.5" y="8.5" width="3" height="2.2" rx="0.5" fill="{C['cream_light']}"/><rect x="8.8" y="8.5" width="3" height="2.2" rx="0.5" fill="{C['cream_light']}"/><rect x="13" y="8.5" width="3" height="2.2" rx="0.5" fill="{C['cream_light']}"/><rect x="17" y="8.5" width="2.5" height="2.2" rx="0.5" fill="{C['cream_light']}"/>
  <rect x="6" y="13" width="12" height="2.5" rx="0.6" fill="{C['blue_light']}" stroke="{C['stroke_in']}" stroke-width="0.7"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="4" width="13" height="8" rx="1.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="3.5" y1="6.5" x2="12.5" y2="6.5" stroke="{C['cream_light']}" stroke-width="1.5" stroke-dasharray="1.8 1.2"/>
  <line x1="4.5" y1="9.5" x2="11.5" y2="9.5" stroke="{C['blue_light']}" stroke-width="1.5" stroke-linecap="round"/>""", 3)


# =====================================================================
# 6. FARE (pref_mouse)
# =====================================================================
def make_pref_mouse(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 48, y=170)]
        # Gentle cord curving out of top
        parts.append(f'  <path d="M {96*s:.1f} {42*s:.1f} C {96*s:.1f} {22*s:.1f}, {116*s:.1f} {24*s:.1f}, {118*s:.1f} {16*s:.1f}" fill="none" stroke="{C["stroke"]}" stroke-width="{4.5*s:.2f}" stroke-linecap="round"/>')
        # Organic pill-shaped Platinum mouse shell (depth + top)
        parts.append(f'  <rect x="{52*s:.1f}" y="{46*s:.1f}" width="{88*s:.1f}" height="{120*s:.1f}" rx="{44*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <rect x="{52*s:.1f}" y="{40*s:.1f}" width="{88*s:.1f}" height="{118*s:.1f}" rx="{44*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Classic left/right button divider + horizontal seam
        parts.append(line_el((54*s, 92*s), (138*s, 92*s), C["stroke_in"], 1.5 * s))
        parts.append(line_el((96*s, 41*s), (96*s, 92*s), C["stroke_in"], 1.5 * s))
        # Tactile lavender-accented scroll wheel
        parts.append(f'  <rect x="{89*s:.1f}" y="{58*s:.1f}" width="{14*s:.1f}" height="{24*s:.1f}" rx="{7*s:.1f}" fill="url(#blueFront)" stroke="{C["stroke"]}" stroke-width="{1.6*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="6" y="3.5" width="12" height="17" rx="6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <line x1="6.5" y1="10.5" x2="17.5" y2="10.5" stroke="{C['stroke_in']}" stroke-width="1"/>
  <rect x="10.5" y="5.8" width="3" height="4.2" rx="1.4" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="0.9"/>""", 3)
    return wrap_svg(16, f"""  <rect x="4" y="2" width="8" height="12" rx="4" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="7" y="4" width="2" height="3.2" rx="1" fill="{C['blue_mid']}"/>""", 3)


# =====================================================================
# 7. GÜÇ VE ENERJİ (pref_power)
# =====================================================================
def make_pref_power(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 52, y=170)]
        # Battery terminal cap at top
        parts.append(f'  <rect x="{74*s:.1f}" y="{22*s:.1f}" width="{44*s:.1f}" height="{18*s:.1f}" rx="{5*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Upright Platinum battery casing
        parts.append(f'  <rect x="{46*s:.1f}" y="{38*s:.1f}" width="{100*s:.1f}" height="{126*s:.1f}" rx="{16*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <rect x="{46*s:.1f}" y="{34*s:.1f}" width="{100*s:.1f}" height="{124*s:.1f}" rx="{15*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Glowing green energy charge fill inside battery window
        parts.append(f'  <rect x="{58*s:.1f}" y="{48*s:.1f}" width="{76*s:.1f}" height="{96*s:.1f}" rx="{9*s:.1f}" fill="#DCEAD2" stroke="{C["stroke_in"]}" stroke-width="{1.2*s:.2f}"/>')
        parts.append(f'  <rect x="{58*s:.1f}" y="{78*s:.1f}" width="{76*s:.1f}" height="{66*s:.1f}" rx="{8*s:.1f}" fill="{C["green_led"]}" opacity="0.82"/>')
        # Bold golden-amber lightning bolt centered
        bolt = [(104*s, 54*s), (72*s, 102*s), (94*s, 102*s), (86*s, 138*s), (120*s, 90*s), (98*s, 90*s)]
        parts.append(path_el(rounded_poly_d(bolt, 2.5 * s), fill="#E6B24C", stroke=C["stroke"], sw=sw))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="9" y="2.5" width="6" height="2.5" rx="0.8" fill="{C['plat_dark']}" stroke="{C['stroke']}" stroke-width="1.1"/>
  <rect x="5.5" y="4.5" width="13" height="16.5" rx="2.5" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <polygon points="13,7 8.5,13 11.8,13 10.8,18.5 15.5,12 12.2,12" fill="#E6B24C" stroke="{C['stroke']}" stroke-width="1" stroke-linejoin="round"/>""", 3)
    return wrap_svg(16, f"""  <rect x="6" y="1.5" width="4" height="1.5" fill="{C['stroke']}"/>
  <rect x="3.5" y="3" width="9" height="11.5" rx="1.6" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1"/>
  <polygon points="8.8,4.8 5.8,8.8 8,8.8 7.2,12.5 10.2,8.2 8.2,8.2" fill="#E6B24C"/>""", 3)


# =====================================================================
# 8. SES (pref_sound)
# =====================================================================
def make_pref_sound(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 62, y=166)]
        # Classic Platinum speaker horn silhouette (front-facing 2.5D)
        horn = [(28*s, 72*s), (64*s, 72*s), (104*s, 38*s), (104*s, 150*s), (64*s, 116*s), (28*s, 116*s)]
        parts.append(path_el(rounded_poly_d(horn, [8*s, 3*s, 7*s, 7*s, 3*s, 8*s]), fill="url(#platTop)", stroke=C["stroke"], sw=sw))
        # Recessed dark speaker cone cavity on right rim
        parts.append(f'  <rect x="{28*s:.1f}" y="{72*s:.1f}" width="{36*s:.1f}" height="{44*s:.1f}" rx="{6*s:.1f}" fill="url(#platLeft)" stroke="{C["stroke"]}" stroke-width="{sw*0.9:.2f}"/>')
        # Curved acoustic sound waves in muted cyan & coral
        parts.append(f'  <path d="M {120*s:.1f} {72*s:.1f} A {26*s:.1f} {26*s:.1f} 0 0 1 {120*s:.1f} {116*s:.1f}" fill="none" stroke="{C["cyan_dark"]}" stroke-width="{7.5*s:.2f}" stroke-linecap="round"/>')
        parts.append(f'  <path d="M {138*s:.1f} {56*s:.1f} A {46*s:.1f} {46*s:.1f} 0 0 1 {138*s:.1f} {132*s:.1f}" fill="none" stroke="{C["cyan"]}" stroke-width="{7.5*s:.2f}" stroke-linecap="round"/>')
        parts.append(f'  <path d="M {156*s:.1f} {42*s:.1f} A {64*s:.1f} {64*s:.1f} 0 0 1 {156*s:.1f} {146*s:.1f}" fill="none" stroke="{C["blue_mid"]}" stroke-width="{7.0*s:.2f}" stroke-linecap="round"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <path d="M 3.5 9 L 8 9 L 13 4.8 L 13 19.2 L 8 15 L 3.5 15 Z" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4" stroke-linejoin="round"/>
  <path d="M 15.8 8.8 A 4.2 4.2 0 0 1 15.8 15.2" fill="none" stroke="{C['cyan_dark']}" stroke-width="1.8" stroke-linecap="round"/>
  <path d="M 18.5 6.2 A 7.5 7.5 0 0 1 18.5 17.8" fill="none" stroke="{C['blue_mid']}" stroke-width="1.8" stroke-linecap="round"/>""", 3)
    return wrap_svg(16, f"""  <path d="M 2 6 L 5.2 6 L 8.8 3 L 8.8 13 L 5.2 10 L 2 10 Z" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1" stroke-linejoin="round"/>
  <path d="M 11 5.8 A 3 3 0 0 1 11 10.2" fill="none" stroke="{C['cyan_dark']}" stroke-width="1.4" stroke-linecap="round"/>
  <path d="M 13.2 4 A 5.2 5.2 0 0 1 13.2 12" fill="none" stroke="{C['blue_mid']}" stroke-width="1.4" stroke-linecap="round"/>""", 3)


# =====================================================================
# 9. İNTERNET (pref_internet — 3D Cyan/Blue Earth Globe)
# =====================================================================
def make_pref_internet(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        cx, cy, R = 96 * s, 94 * s, 62 * s
        parts = [g_shadow(s, lod, 50, y=168)]
        parts.append(f"""  <defs>
    <radialGradient id="inetGrad_{size}" cx="35%" cy="30%" r="70%">
      <stop offset="0%" stop-color="#D4EFEF"/>
      <stop offset="45%" stop-color="#87B3B3"/>
      <stop offset="100%" stop-color="#4D7878"/>
    </radialGradient>
    <clipPath id="inetClip_{size}"><circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}"/></clipPath>
  </defs>""")
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="url(#inetGrad_{size})"/>')
        parts.append(f'  <g clip-path="url(#inetClip_{size})">')
        for ld in [
            [(cx-44*s, cy-22*s), (cx-14*s, cy-38*s), (cx+4*s, cy-18*s), (cx-8*s, cy+6*s), (cx-36*s, cy+12*s)],
            [(cx+14*s, cy-28*s), (cx+50*s, cy-16*s), (cx+46*s, cy+24*s), (cx+20*s, cy+16*s), (cx+12*s, cy-4*s)],
        ]:
            parts.append(path_el(rounded_poly_d(ld, 10 * s), fill=C["plat_hi"], opacity=0.48))
        for rx_f in (0.38, 0.74):
            parts.append(f'  <ellipse cx="{cx:.1f}" cy="{cy:.1f}" rx="{R*rx_f:.1f}" ry="{R:.1f}" fill="none" stroke="{C["white"]}" stroke-width="{1.4*s:.2f}" opacity="0.6" transform="rotate(-15 {cx:.1f} {cy:.1f})"/>')
        for dy_f in (-0.42, 0.0, 0.42):
            parts.append(f'  <ellipse cx="{cx:.1f}" cy="{cy+R*dy_f:.1f}" rx="{R*0.98:.1f}" ry="{R*0.24:.1f}" fill="none" stroke="{C["white"]}" stroke-width="{1.4*s:.2f}" opacity="0.6" transform="rotate(-15 {cx:.1f} {cy:.1f})"/>')
        parts.append('  </g>')
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="none" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <circle cx="12" cy="12" r="8.5" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <ellipse cx="12" cy="12" rx="3.8" ry="8.5" fill="none" stroke="{C['white']}" stroke-width="1.1" opacity="0.8"/>
  <line x1="3.8" y1="12" x2="20.2" y2="12" stroke="{C['white']}" stroke-width="1.1" opacity="0.8"/>""", 3)
    return wrap_svg(16, f"""  <circle cx="8" cy="8" r="5.8" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1"/>
  <ellipse cx="8" cy="8" rx="2.6" ry="5.8" fill="none" stroke="{C['white']}" stroke-width="0.9"/>
  <line x1="2.4" y1="8" x2="13.6" y2="8" stroke="{C['white']}" stroke-width="0.9"/>""", 3)


# =====================================================================
# 10. TARİH VE SAAT (pref_datetime — Analog Platinum Clock)
# =====================================================================
def make_pref_datetime(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        cx, cy, R = 96 * s, 94 * s, 64 * s
        parts = [g_shadow(s, lod, 52, y=168)]
        # Brushed Platinum outer clock casing
        parts.append(f'  <circle cx="{cx:.1f}" cy="{(cy+4*s):.1f}" r="{R:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Cream clock face dial
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{52*s:.1f}" fill="url(#creamPage)" stroke="{C["stroke_in"]}" stroke-width="{1.5*s:.2f}"/>')
        # 12 hour tick marks
        for h in range(12):
            a = math.radians(h * 30 - 90)
            r1 = (40 if h % 3 == 0 else 44) * s
            r2 = 48 * s
            parts.append(line_el((cx + r1*math.cos(a), cy + r1*math.sin(a)),
                                 (cx + r2*math.cos(a), cy + r2*math.sin(a)),
                                 C["anth_mid"], (3.4 if h % 3 == 0 else 1.8) * s))
        # Hour hand (10 o'clock), Minute hand (2 o'clock), Coral second hand
        parts.append(line_el((cx, cy), (cx - 22*s, cy - 16*s), C["anth_dark"], 6.0 * s))
        parts.append(line_el((cx, cy), (cx + 28*s, cy - 24*s), C["anth_mid"], 4.5 * s))
        if lod == 1:
            parts.append(line_el((cx, cy), (cx + 12*s, cy + 34*s), C["coral"], 2.4 * s))
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{5.0*s:.1f}" fill="{C["coral"]}" stroke="{C["stroke"]}" stroke-width="{1.2*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <circle cx="12" cy="12" r="8.5" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.5"/>
  <line x1="12" y1="12" x2="8.5" y2="9.5" stroke="{C['anth_dark']}" stroke-width="1.8" stroke-linecap="round"/>
  <line x1="12" y1="12" x2="16" y2="8" stroke="{C['anth_mid']}" stroke-width="1.5" stroke-linecap="round"/>
  <circle cx="12" cy="12" r="1.3" fill="{C['coral']}"/>""", 3)
    return wrap_svg(16, f"""  <circle cx="8" cy="8" r="5.8" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="8" y1="8" x2="5.8" y2="6.2" stroke="{C['anth_dark']}" stroke-width="1.3" stroke-linecap="round"/>
  <line x1="8" y1="8" x2="10.8" y2="5.5" stroke="{C['anth_mid']}" stroke-width="1.1" stroke-linecap="round"/>""", 3)


# =====================================================================
# 11. AÇILIŞ DİSKİ (pref_startup_disk — HDD + Green Boot Power Emblem)
# =====================================================================
def make_pref_startup_disk(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        p = iso_projector(ox=108 * s, oy=166 * s, scale=s)
        parts = [soft_shadow(p, -2, 108, -2, 76, lod, pad=4, r=14 * s)]
        parts.append(rounded_iso_box(p, 0, 106, 0, 74, 0, 13, 10 * s,
                                     f_top="url(#platRight)", f_left="url(#platRight)", f_right="#8C8C8C",
                                     sw_out=sw, sw_in=0.9 * s, bevel=False))
        parts.append(rounded_iso_box(p, 0, 106, 0, 74, 10, 28, 11 * s, sw_out=sw, sw_in=1.1 * s, bevel=True))
        led = [p(12, 0, 4), p(24, 0, 4), p(24, 0, 11.5), p(12, 0, 11.5)]
        parts.append(path_el(rounded_poly_d(led, 2 * s), fill=C["green"], stroke=C["anth_mid"], sw=0.9 * s))
        # Prominent floating/mounted circular green Boot/Startup Power emblem above drive!
        bx, by, br = 96 * s, 72 * s, 32 * s
        parts.append(f'  <circle cx="{bx:.1f}" cy="{by:.1f}" r="{br:.1f}" fill="{C["green"]}" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <circle cx="{bx:.1f}" cy="{by:.1f}" r="{(br-5*s):.1f}" fill="{C["green_led"]}" opacity="0.35"/>')
        # Power symbol (open circle + top vertical bar)
        parts.append(f'  <path d="M {(bx-13*s):.1f} {(by-9*s):.1f} A {16*s:.1f} {16*s:.1f} 0 1 0 {(bx+13*s):.1f} {(by-9*s):.1f}" fill="none" stroke="{C["white"]}" stroke-width="{5.2*s:.2f}" stroke-linecap="round"/>')
        parts.append(line_el((bx, by - 18*s), (bx, by - 2*s), C["white"], 5.2 * s))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="12" width="19" height="8.5" rx="2.2" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <circle cx="12" cy="9" r="5.5" fill="{C['green']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <line x1="12" y1="6.2" x2="12" y2="9.5" stroke="{C['white']}" stroke-width="1.6" stroke-linecap="round"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="8.5" width="13" height="5.5" rx="1.4" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <circle cx="8" cy="6" r="3.8" fill="{C['green']}" stroke="{C['stroke']}" stroke-width="0.9"/>""", 3)


# =====================================================================
# 12. SİSTEM (pref_system — Platinum Microprocessor / CPU Chip)
# =====================================================================
def make_pref_system(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 60, y=168)]
        # Metallic CPU pins on all 4 sides
        for pos in (62, 79, 96, 113, 130):
            parts.append(line_el((pos*s, 28*s), (pos*s, 160*s), C["stroke"], 6.5 * s))
            parts.append(line_el((pos*s, 28*s), (pos*s, 160*s), C["cream_dark"], 3.0 * s))
            parts.append(line_el((30*s, pos*s), (162*s, pos*s), C["stroke"], 6.5 * s))
            parts.append(line_el((30*s, pos*s), (162*s, pos*s), C["cream_dark"], 3.0 * s))
        # Outer Platinum ceramic package
        parts.append(f'  <rect x="{44*s:.1f}" y="{42*s:.1f}" width="{104*s:.1f}" height="{104*s:.1f}" rx="{14*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Inner cyan/anthracite silicon core die
        parts.append(f'  <rect x="{62*s:.1f}" y="{60*s:.1f}" width="{68*s:.1f}" height="{68*s:.1f}" rx="{8*s:.1f}" fill="{C["cyan_dark"]}" stroke="{C["stroke"]}" stroke-width="{1.6*s:.2f}"/>')
        parts.append(f'  <rect x="{74*s:.1f}" y="{72*s:.1f}" width="{44*s:.1f}" height="{44*s:.1f}" rx="{5*s:.1f}" fill="{C["cyan"]}" opacity="0.65"/>')
        parts.append(f'  <circle cx="{54*s:.1f}" cy="{52*s:.1f}" r="{3.2*s:.1f}" fill="{C["coral"]}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <line x1="8" y1="3" x2="8" y2="21" stroke="{C['stroke']}" stroke-width="1.6"/><line x1="12" y1="3" x2="12" y2="21" stroke="{C['stroke']}" stroke-width="1.6"/><line x1="16" y1="3" x2="16" y2="21" stroke="{C['stroke']}" stroke-width="1.6"/>
  <line x1="3" y1="8" x2="21" y2="8" stroke="{C['stroke']}" stroke-width="1.6"/><line x1="3" y1="12" x2="21" y2="12" stroke="{C['stroke']}" stroke-width="1.6"/><line x1="3" y1="16" x2="21" y2="16" stroke="{C['stroke']}" stroke-width="1.6"/>
  <rect x="5.5" y="5.5" width="13" height="13" rx="2.2" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.3"/>
  <rect x="8.5" y="8.5" width="7" height="7" rx="1" fill="{C['cyan_dark']}"/>""", 3)
    return wrap_svg(16, f"""  <rect x="3.5" y="3.5" width="9" height="9" rx="1.6" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <rect x="5.8" y="5.8" width="4.4" height="4.4" fill="{C['cyan_dark']}"/>""", 3)


# =====================================================================
# 13. KULLANICILAR (pref_users)
# =====================================================================
def make_pref_users(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 66, y=168)]
        # Back-right secondary user (muted cyan)
        parts.append(f'  <circle cx="{124*s:.1f}" cy="{64*s:.1f}" r="{22*s:.1f}" fill="{C["cyan"]}" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        sh_b = f"M {88*s:.1f} {148*s:.1f} Q {88*s:.1f} {104*s:.1f} {124*s:.1f} {104*s:.1f} Q {160*s:.1f} {104*s:.1f} {160*s:.1f} {148*s:.1f} Q {160*s:.1f} {156*s:.1f} {150*s:.1f} {156*s:.1f} L {98*s:.1f} {156*s:.1f} Q {88*s:.1f} {156*s:.1f} {88*s:.1f} {148*s:.1f} Z"
        parts.append(path_el(sh_b, fill=C["cyan"], stroke=C["stroke"], sw=sw))
        # Front-left primary user (lavender-blue gradient)
        parts.append(f'  <circle cx="{76*s:.1f}" cy="{60*s:.1f}" r="{26*s:.1f}" fill="url(#blueFront)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        sh_f = f"M {32*s:.1f} {152*s:.1f} Q {32*s:.1f} {100*s:.1f} {76*s:.1f} {100*s:.1f} Q {120*s:.1f} {100*s:.1f} {120*s:.1f} {152*s:.1f} Q {120*s:.1f} {162*s:.1f} {108*s:.1f} {162*s:.1f} L {44*s:.1f} {162*s:.1f} Q {32*s:.1f} {162*s:.1f} {32*s:.1f} {152*s:.1f} Z"
        parts.append(path_el(sh_f, fill="url(#blueFront)", stroke=C["stroke"], sw=sw))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <circle cx="15.5" cy="8.5" r="3" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <path d="M 11 19 Q 11 13.5 15.5 13.5 Q 20 13.5 20 19 Z" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <circle cx="9.2" cy="8" r="3.4" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1.3"/>
  <path d="M 3.5 19.5 Q 3.5 13 9.2 13 Q 15 13 15 19.5 Z" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1.3"/>""", 3)
    return wrap_svg(16, f"""  <circle cx="10.5" cy="5.5" r="2" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="0.9"/>
  <path d="M 7.5 13 Q 7.5 9 10.5 9 Q 13.5 9 13.5 13 Z" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="0.9"/>
  <circle cx="6.2" cy="5.2" r="2.3" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <path d="M 2.2 13.5 Q 2.2 8.8 6.2 8.8 Q 10.2 8.8 10.2 13.5 Z" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1"/>""", 3)


# =====================================================================
# 14. EKRAN GÖRÜNTÜSÜ (app_screenshot — PuntaScreenshot: Platinum Camera)
# =====================================================================
def make_screenshot(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 72, y=166)]
        # Coral shutter button on top-left + viewfinder hump
        parts.append(f'  <rect x="{38*s:.1f}" y="{40*s:.1f}" width="{22*s:.1f}" height="{14*s:.1f}" rx="{4*s:.1f}" fill="{C["coral"]}" stroke="{C["stroke"]}" stroke-width="{sw*0.9:.2f}"/>')
        hump = [(66*s, 52*s), (76*s, 34*s), (116*s, 34*s), (126*s, 52*s)]
        parts.append(path_el(rounded_poly_d(hump, 6*s), fill="url(#platTop)", stroke=C["stroke"], sw=sw))
        # Main compact Platinum camera body
        parts.append(f'  <rect x="{22*s:.1f}" y="{54*s:.1f}" width="{148*s:.1f}" height="{104*s:.1f}" rx="{16*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <rect x="{22*s:.1f}" y="{48*s:.1f}" width="{148*s:.1f}" height="{102*s:.1f}" rx="{15*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Subtle mid grip stripe
        parts.append(f'  <rect x="{24*s:.1f}" y="{78*s:.1f}" width="{144*s:.1f}" height="{42*s:.1f}" fill="{C["plat_mid"]}" opacity="0.55"/>')
        # Flash window on top-right
        parts.append(f'  <rect x="{134*s:.1f}" y="{60*s:.1f}" width="{22*s:.1f}" height="{12*s:.1f}" rx="{3.5*s:.1f}" fill="{C["cream_light"]}" stroke="{C["stroke_in"]}" stroke-width="{1.2*s:.2f}"/>')
        # Multi-layered optical camera lens barrel centered at (96, 100)
        cx, cy = 96 * s, 100 * s
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{36*s:.1f}" fill="url(#platLeft)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{27*s:.1f}" fill="{C["anth_mid"]}" stroke="{C["stroke"]}" stroke-width="{1.5*s:.2f}"/>')
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{18*s:.1f}" fill="{C["cyan_dark"]}"/>')
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{10*s:.1f}" fill="{C["anth_dark"]}"/>')
        parts.append(f'  <circle cx="{(cx-8*s):.1f}" cy="{(cy-8*s):.1f}" r="{4.5*s:.1f}" fill="{C["white"]}" opacity="0.8"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="5" y="4.5" width="3.5" height="2" rx="0.6" fill="{C['coral']}"/>
  <rect x="2.5" y="6" width="19" height="13.5" rx="2.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <circle cx="12" cy="12.8" r="4.2" fill="{C['anth_dark']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <circle cx="12" cy="12.8" r="2" fill="{C['cyan']}"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="4" width="13" height="9.5" rx="1.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <circle cx="8" cy="8.8" r="2.8" fill="{C['anth_dark']}"/>
  <circle cx="8" cy="8.8" r="1.2" fill="{C['cyan']}"/>""", 3)


# =====================================================================
# 15. ETKİNLİK MONİTÖRÜ (app_activity — PuntaActivity: Live Green ECG Pulse)
# =====================================================================
def make_activity(lod, size):
    if lod in (1, 2):
        s, sw = size / 192.0, (2.2 if lod == 1 else 1.25)
        parts = [g_shadow(s, lod, 74, y=168)]
        parts.append(f'  <rect x="{20*s:.1f}" y="{40*s:.1f}" width="{152*s:.1f}" height="{122*s:.1f}" rx="{14*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <rect x="{20*s:.1f}" y="{32*s:.1f}" width="{152*s:.1f}" height="{122*s:.1f}" rx="{13*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Dark telemetry oscilloscope screen
        parts.append(f'  <rect x="{32*s:.1f}" y="{44*s:.1f}" width="{128*s:.1f}" height="{98*s:.1f}" rx="{8*s:.1f}" fill="url(#crtGlass)" stroke="{C["stroke"]}" stroke-width="{1.5*s:.2f}"/>')
        # Subtle dark green telemetry grid (LOD 1)
        if lod == 1:
            for xx in (56, 80, 104, 128):
                parts.append(line_el((xx*s, 46*s), (xx*s, 140*s), C["green"], 1.0, 0.28))
            for yy in (68, 92, 116):
                parts.append(line_el((34*s, yy*s), (158*s, yy*s), C["green"], 1.0, 0.28))
        # Glowing live green ECG / CPU activity pulse waveform!
        wave = [(36*s, 96*s), (64*s, 96*s), (76*s, 72*s), (90*s, 124*s), (106*s, 58*s), (118*s, 106*s), (128*s, 96*s), (154*s, 96*s)]
        parts.append(path_el(open_path_d(wave), fill="none", stroke=C["green"], sw=(9.0 if lod == 1 else 4.0) * s, opacity=0.35))
        parts.append(path_el(open_path_d(wave), fill="none", stroke=C["green_led"], sw=(4.5 if lod == 1 else 2.2) * s))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="4" width="19" height="16" rx="2.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="4.5" y="6" width="15" height="12" rx="1.4" fill="{C['anth_dark']}"/>
  <polyline points="5.5,12.5 8.5,12.5 10.5,8.5 13,15.5 15,10 16.5,12.5 18.5,12.5" fill="none" stroke="{C['green_led']}" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="2.5" width="13" height="11" rx="1.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="3" y="4" width="10" height="8" rx="0.8" fill="{C['anth_dark']}"/>
  <polyline points="3.8,8.5 6,8.5 7.5,5.5 9.2,10.5 10.5,7.5 12.2,8.5" fill="none" stroke="{C['green_led']}" stroke-width="1.2" stroke-linecap="round" stroke-linejoin="round"/>""", 3)


NEW_ICONS = [
    ("pref_desktop_ui",   "Bar ve Dock",      make_pref_desktop_ui),
    ("pref_fonts",        "Yazı Tipleri",     make_pref_fonts),
    ("pref_wallpaper",    "Duvar Kağıdı",     make_pref_wallpaper),
    ("pref_display",      "Ekran",            make_pref_display),
    ("pref_keyboard",     "Klavye ve Dil",    make_pref_keyboard),
    ("pref_mouse",        "Fare",             make_pref_mouse),
    ("pref_power",        "Güç ve Enerji",    make_pref_power),
    ("pref_sound",        "Ses",              make_pref_sound),
    ("pref_internet",     "İnternet",         make_pref_internet),
    ("pref_datetime",     "Tarih ve Saat",    make_pref_datetime),
    ("pref_startup_disk", "Açılış Diski",     make_pref_startup_disk),
    ("pref_system",       "Sistem",           make_pref_system),
    ("pref_users",        "Kullanıcılar",     make_pref_users),
    ("app_screenshot",    "Ekran Görüntüsü",  make_screenshot),
    ("app_activity",      "Etkinlik",         make_activity),
]


def main():
    for d in ("svg/lod1", "svg/lod2", "svg/lod3_24", "svg/lod3_16"):
        os.makedirs(os.path.join(SCRIPT_DIR, d), exist_ok=True)
    for name, _, fn in NEW_ICONS:
        with open(os.path.join(SCRIPT_DIR, "svg/lod1", f"{name}.svg"), "w") as f:
            f.write(fn(1, 192))
        with open(os.path.join(SCRIPT_DIR, "svg/lod2", f"{name}.svg"), "w") as f:
            f.write(fn(2, 48))
        with open(os.path.join(SCRIPT_DIR, "svg/lod3_24", f"{name}.svg"), "w") as f:
            f.write(fn(3, 24))
        with open(os.path.join(SCRIPT_DIR, "svg/lod3_16", f"{name}.svg"), "w") as f:
            f.write(fn(3, 16))
    # Also alias pref_network to our approved cloverleaf network.svg!
    for d in ("svg/lod1", "svg/lod2", "svg/lod3_24", "svg/lod3_16"):
        shutil.copy2(os.path.join(SCRIPT_DIR, d, "network.svg"), os.path.join(SCRIPT_DIR, d, "pref_network.svg"))
    print(f"Generated {(len(NEW_ICONS) + 1) * 4} SVGs for 14 control panel + 2 app icons.")


if __name__ == "__main__":
    main()
