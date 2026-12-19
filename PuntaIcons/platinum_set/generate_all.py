#!/usr/bin/env python3
"""
Platinum Neo-Classic v2.4 — Complete Core Punta OS Icon Generator (30 icons x 3 LODs)
Categories:
  - Folders (9):       folder, home, desktop, documents, download, music, pictures, videos, applications
  - Storage/Trash (6): hdd, nas, usb_hdd, cd_rom, trash, trash_full
  - System/Apps (10):  settings, terminal, network, audio, security, package, app, app_web, bundle, framework
  - Documents (5):     file, unknown, file_txt, file_pdf, file_zip
"""

import math
import os
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
from primitives import (
    C, iso_projector, rounded_poly_d, poly_d, open_path_d,
    path_el, line_el, iso_ellipse_pts, iso_left_circle_pts,
    wrap_svg, rounded_iso_box, soft_shadow,
)


# =====================================================================
# 1. FOLDERS (9): Front-facing 2.5D Organic Platinum Folder (High Legibility)
# =====================================================================
def folder_emblem_front(kind, lod, s):
    """Crisp straight-on debossed/embossed emblem centered on the front folder cover (x=96, y=118 on 192px)."""
    em = C["blue_dark"]
    hi = C["blue_hi"]

    def deboss(svg_hi, svg_fg):
        return (svg_hi + "\n" + svg_fg) if lod == 1 else svg_fg

    if kind == "folder":
        # Clean plain Platinum Neo-Classic folder (no document stamp on front cover)
        return ""

    if kind == "home":
        def h_path(dx, dy):
            pts = [(70*s+dx, 114*s+dy), (96*s+dx, 90*s+dy), (122*s+dx, 114*s+dy),
                   (116*s+dx, 114*s+dy), (116*s+dx, 140*s+dy), (76*s+dx, 140*s+dy), (76*s+dx, 114*s+dy)]
            return rounded_poly_d(pts, 3*s)
        door = f'  <rect x="{90*s:.1f}" y="{122*s:.1f}" width="{12*s:.1f}" height="{18*s:.1f}" rx="{2*s:.1f}" fill="{C["blue_mid"]}"/>'
        return deboss(path_el(h_path(0, 1.8*s), fill=hi, opacity=0.6), path_el(h_path(0, 0), fill=em)) + "\n" + door

    if kind == "desktop":
        def m_el(dx, dy, col, op=1.0):
            return (f'  <rect x="{68*s+dx:.1f}" y="{92*s+dy:.1f}" width="{56*s:.1f}" height="{38*s:.1f}" rx="{4*s:.1f}" fill="{col}" opacity="{op}"/>'
                    f'\n  <rect x="{88*s+dx:.1f}" y="{130*s+dy:.1f}" width="{16*s:.1f}" height="{7*s:.1f}" fill="{col}" opacity="{op}"/>'
                    f'\n  <rect x="{78*s+dx:.1f}" y="{136*s+dy:.1f}" width="{36*s:.1f}" height="{4.5*s:.1f}" rx="{2*s:.1f}" fill="{col}" opacity="{op}"/>')
        scr = f'  <rect x="{74*s:.1f}" y="{98*s:.1f}" width="{44*s:.1f}" height="{26*s:.1f}" rx="{2*s:.1f}" fill="{C["blue_mid"]}"/>'
        return deboss(m_el(0, 1.8*s, hi, 0.6), m_el(0, 0, em)) + "\n" + scr

    if kind == "documents":
        def d_p(dx, dy):
            return rounded_poly_d([(76*s+dx, 88*s+dy), (104*s+dx, 88*s+dy), (116*s+dx, 100*s+dy), (116*s+dx, 142*s+dy), (76*s+dx, 142*s+dy)], 3.5*s)
        lines = "\n".join(line_el((84*s, yy*s), (108*s, yy*s), C["blue_light"], 2.6*s, 0.9) for yy in (110, 120, 130)) if lod == 1 else ""
        return deboss(path_el(d_p(0, 1.8*s), fill=hi, opacity=0.6), path_el(d_p(0, 0), fill=em)) + ("\n" + lines if lines else "")

    if kind == "download":
        def arr(dx, dy):
            pts = [(90*s+dx, 90*s+dy), (102*s+dx, 90*s+dy), (102*s+dx, 114*s+dy),
                   (114*s+dx, 114*s+dy), (96*s+dx, 134*s+dy), (78*s+dx, 114*s+dy), (90*s+dx, 114*s+dy)]
            return rounded_poly_d(pts, 2.5*s)
        def tr(dx, dy, col, op=1.0):
            return f'  <rect x="{74*s+dx:.1f}" y="{137*s+dy:.1f}" width="{44*s:.1f}" height="{5.5*s:.1f}" rx="{2.5*s:.1f}" fill="{col}" opacity="{op}"/>'
        return deboss(path_el(arr(0, 1.8*s), fill=hi, opacity=0.6) + "\n" + tr(0, 1.8*s, hi, 0.6),
                      path_el(arr(0, 0), fill=em) + "\n" + tr(0, 0, em))

    if kind == "music":
        def note(dx, dy, col, op=1.0):
            stem = poly_d([(84*s+dx, 128*s+dy), (84*s+dx, 96*s+dy), (116*s+dx, 90*s+dy), (116*s+dx, 122*s+dy),
                           (110*s+dx, 122*s+dy), (110*s+dx, 99*s+dy), (90*s+dx, 103*s+dy), (90*s+dx, 128*s+dy)])
            return (path_el(stem, fill=col, opacity=op)
                    + f'\n  <ellipse cx="{80*s+dx:.1f}" cy="{130*s+dy:.1f}" rx="{9*s:.1f}" ry="{6.5*s:.1f}" fill="{col}" opacity="{op}" transform="rotate(-15 {80*s+dx:.1f} {130*s+dy:.1f})"/>'
                    + f'\n  <ellipse cx="{106*s+dx:.1f}" cy="{124*s+dy:.1f}" rx="{9*s:.1f}" ry="{6.5*s:.1f}" fill="{col}" opacity="{op}" transform="rotate(-15 {106*s+dx:.1f} {124*s+dy:.1f})"/>')
        return deboss(note(0, 1.8*s, hi, 0.6), note(0, 0, em))

    if kind == "pictures":
        def fr(dx, dy, col, op=1.0):
            return f'  <rect x="{68*s+dx:.1f}" y="{92*s+dy:.1f}" width="{56*s:.1f}" height="{46*s:.1f}" rx="{4.5*s:.1f}" fill="{col}" opacity="{op}"/>'
        inner = f'  <rect x="{74*s:.1f}" y="{98*s:.1f}" width="{44*s:.1f}" height="{34*s:.1f}" rx="{2*s:.1f}" fill="{C["blue_mid"]}"/>'
        mtn = path_el(poly_d([(74*s, 132*s), (89*s, 111*s), (100*s, 123*s), (107*s, 116*s), (118*s, 132*s)]), fill=em)
        sun = f'  <circle cx="{107*s:.1f}" cy="{107*s:.1f}" r="{4.5*s:.1f}" fill="{em}"/>'
        return deboss(fr(0, 1.8*s, hi, 0.6), fr(0, 0, em)) + "\n" + inner + "\n" + mtn + "\n" + sun

    if kind == "videos":
        def box(dx, dy, col, op=1.0):
            return f'  <rect x="{68*s+dx:.1f}" y="{94*s+dy:.1f}" width="{56*s:.1f}" height="{42*s:.1f}" rx="{5*s:.1f}" fill="{col}" opacity="{op}"/>'
        play = path_el(rounded_poly_d([(89*s, 105*s), (109*s, 115*s), (89*s, 125*s)], 2*s), fill=C["blue_light"])
        return deboss(box(0, 1.8*s, hi, 0.6), box(0, 0, em)) + "\n" + play

    if kind == "applications":
        def a_el(dx, dy, col, op=1.0):
            d_a = open_path_d([(78*s+dx, 138*s+dy), (96*s+dx, 92*s+dy), (114*s+dx, 138*s+dy)])
            bar = line_el((84*s+dx, 124*s+dy), (108*s+dx, 124*s+dy), col, 6.5*s, op)
            return path_el(d_a, fill="none", stroke=col, sw=7.5*s, opacity=op) + "\n" + bar
        return deboss(a_el(0, 1.8*s, hi, 0.6), a_el(0, 0, em))

    if kind == "folder_caches":
        def bolt(dx, dy, col, op=1.0):
            pts = [
                (102*s+dx, 87*s+dy), (80*s+dx, 118*s+dy), (95*s+dx, 118*s+dy),
                (89*s+dx, 145*s+dy), (113*s+dx, 112*s+dy), (98*s+dx, 112*s+dy),
            ]
            return path_el(rounded_poly_d(pts, 2.2*s), fill=col, opacity=op)
        def ring(dx, dy, col, op=1.0):
            return (f'  <circle cx="{96*s+dx:.1f}" cy="{116*s+dy:.1f}" r="{28*s:.1f}" fill="none" '
                    f'stroke="{col}" stroke-width="{4.5*s:.1f}" stroke-dasharray="{34*s:.1f} {10*s:.1f}" '
                    f'stroke-linecap="round" opacity="{op}"/>')
        return deboss(ring(0, 1.8*s, hi, 0.55) + "\n" + bolt(0, 1.8*s, hi, 0.6),
                      ring(0, 0, em, 0.82) + "\n" + bolt(0, 0, em, 1.0))

    if kind == "folder_fonts":
        def aa(dx, dy, col, op=1.0):
            return (f'  <text x="{96*s+dx:.1f}" y="{134*s+dy:.1f}" text-anchor="middle" '
                    f'font-family="DejaVu Serif, Georgia, serif" font-weight="700" '
                    f'font-size="{50*s:.1f}" fill="{col}" opacity="{op}">Aa</text>')
        return deboss(aa(0, 1.8*s, hi, 0.6), aa(0, 0, em, 1.0))

    if kind == "folder_icons":
        def grid_el(dx, dy, col, op=1.0):
            sq = f'  <rect x="{70*s+dx:.1f}" y="{90*s+dy:.1f}" width="{22*s:.1f}" height="{22*s:.1f}" rx="{5*s:.1f}" fill="{col}" opacity="{op}"/>'
            ci = f'  <circle cx="{111*s+dx:.1f}" cy="{101*s+dy:.1f}" r="{11*s:.1f}" fill="{col}" opacity="{op}"/>'
            tri = path_el(rounded_poly_d([(81*s+dx, 118*s+dy), (93*s+dx, 140*s+dy), (69*s+dx, 140*s+dy)], 3*s), fill=col, opacity=op)
            dia = path_el(rounded_poly_d([(111*s+dx, 118*s+dy), (123*s+dx, 129*s+dy), (111*s+dx, 140*s+dy), (99*s+dx, 129*s+dy)], 3*s), fill=col, opacity=op)
            return "\n".join([sq, ci, tri, dia])
        return deboss(grid_el(0, 1.8*s, hi, 0.6), grid_el(0, 0, em, 1.0))

    if kind == "folder_logs":
        def log_el(dx, dy, col, op=1.0):
            out = []
            for yy, w in ((96, 36), (110, 44), (124, 30), (138, 40)):
                out.append(f'  <circle cx="{73*s+dx:.1f}" cy="{yy*s+dy:.1f}" r="{3.6*s:.1f}" fill="{col}" opacity="{op}"/>')
                out.append(f'  <rect x="{82*s+dx:.1f}" y="{(yy-3.2)*s+dy:.1f}" width="{w*s:.1f}" height="{6.4*s:.1f}" rx="{3.2*s:.1f}" fill="{col}" opacity="{op}"/>')
            return "\n".join(out)
        return deboss(log_el(0, 1.8*s, hi, 0.6), log_el(0, 0, em, 1.0))

    if kind == "folder_preferences":
        def sl_el(dx, dy, col, op=1.0):
            t1 = f'  <rect x="{68*s+dx:.1f}" y="{100*s+dy:.1f}" width="{56*s:.1f}" height="{5.5*s:.1f}" rx="{2.7*s:.1f}" fill="{col}" opacity="{op}"/>'
            k1 = f'  <circle cx="{85*s+dx:.1f}" cy="{102.8*s+dy:.1f}" r="{8.5*s:.1f}" fill="{col}" opacity="{op}"/>'
            t2 = f'  <rect x="{68*s+dx:.1f}" y="{126*s+dy:.1f}" width="{56*s:.1f}" height="{5.5*s:.1f}" rx="{2.7*s:.1f}" fill="{col}" opacity="{op}"/>'
            k2 = f'  <circle cx="{109*s+dx:.1f}" cy="{128.8*s+dy:.1f}" r="{8.5*s:.1f}" fill="{col}" opacity="{op}"/>'
            return "\n".join([t1, k1, t2, k2])
        k1_in = f'  <circle cx="{85*s:.1f}" cy="{102.8*s:.1f}" r="{3.6*s:.1f}" fill="{C["blue_mid"]}"/>'
        k2_in = f'  <circle cx="{109*s:.1f}" cy="{128.8*s:.1f}" r="{3.6*s:.1f}" fill="{C["blue_mid"]}"/>'
        return deboss(sl_el(0, 1.8*s, hi, 0.6), sl_el(0, 0, em, 1.0)) + "\n" + k1_in + "\n" + k2_in

    if kind == "folder_services":
        def _gear_p(cx, cy, r_out, r_in, teeth, th=12.0):
            pts = []
            for i in range(teeth):
                a = (360.0 / teeth) * i
                for ang, rad in [(a - th, r_out), (a + th, r_out),
                                 (a + 180.0 / teeth - th * 0.85, r_in),
                                 (a + 180.0 / teeth + th * 0.85, r_in)]:
                    ar = math.radians(ang)
                    pts.append((cx + rad * math.cos(ar), cy + rad * math.sin(ar)))
            return rounded_poly_d(pts, 1.8*s)
        def gears(dx, dy, col, op=1.0):
            return (path_el(_gear_p(86*s+dx, 122*s+dy, 19.5*s, 14.5*s, 8, 12.0), fill=col, opacity=op) + "\n" +
                    path_el(_gear_p(111*s+dx, 102*s+dy, 13.5*s, 9.8*s, 6, 15.0), fill=col, opacity=op))
        h1 = f'  <circle cx="{86*s:.1f}" cy="{122*s:.1f}" r="{6.5*s:.1f}" fill="{C["blue_mid"]}"/>'
        h2 = f'  <circle cx="{111*s:.1f}" cy="{102*s:.1f}" r="{4.2*s:.1f}" fill="{C["blue_mid"]}"/>'
        return deboss(gears(0, 1.8*s, hi, 0.6), gears(0, 0, em, 1.0)) + "\n" + h1 + "\n" + h2

    if kind == "folder_themes":
        def pal(dx, dy, col, op=1.0):
            d = (f"M {96*s+dx:.1f} {90*s+dy:.1f} "
                 f"C {115*s+dx:.1f} {90*s+dy:.1f}, {126*s+dx:.1f} {101*s+dy:.1f}, {126*s+dx:.1f} {115*s+dy:.1f} "
                 f"C {126*s+dx:.1f} {124*s+dy:.1f}, {119*s+dx:.1f} {127*s+dy:.1f}, {113*s+dx:.1f} {127*s+dy:.1f} "
                 f"C {108*s+dx:.1f} {127*s+dy:.1f}, {107*s+dx:.1f} {131*s+dy:.1f}, {109*s+dx:.1f} {134*s+dy:.1f} "
                 f"C {111*s+dx:.1f} {138*s+dy:.1f}, {106*s+dx:.1f} {143*s+dy:.1f}, {96*s+dx:.1f} {143*s+dy:.1f} "
                 f"C {77*s+dx:.1f} {143*s+dy:.1f}, {66*s+dx:.1f} {131*s+dy:.1f}, {66*s+dx:.1f} {116*s+dy:.1f} "
                 f"C {66*s+dx:.1f} {101*s+dy:.1f}, {78*s+dx:.1f} {90*s+dy:.1f}, {96*s+dx:.1f} {90*s+dy:.1f} Z")
            return path_el(d, fill=col, opacity=op)
        dots = "\n".join([
            f'  <circle cx="{81*s:.1f}" cy="{115*s:.1f}" r="{4.2*s:.1f}" fill="{C["blue_mid"]}"/>',
            f'  <circle cx="{88*s:.1f}" cy="{102*s:.1f}" r="{4.2*s:.1f}" fill="{C["blue_mid"]}"/>',
            f'  <circle cx="{103*s:.1f}" cy="{101*s:.1f}" r="{4.2*s:.1f}" fill="{C["blue_mid"]}"/>',
            f'  <circle cx="{114*s:.1f}" cy="{111*s:.1f}" r="{4.2*s:.1f}" fill="{C["blue_mid"]}"/>',
            f'  <circle cx="{89*s:.1f}" cy="{129*s:.1f}" r="{5.0*s:.1f}" fill="{C["blue_mid"]}"/>',
        ])
        return deboss(pal(0, 1.8*s, hi, 0.6), pal(0, 0, em, 1.0)) + "\n" + dots

    if kind == "folder_wallpapers":
        def wp(dx, dy, col, op=1.0):
            outer = f'  <rect x="{64*s+dx:.1f}" y="{93*s+dy:.1f}" width="{64*s:.1f}" height="{42*s:.1f}" rx="{5*s:.1f}" fill="{col}" opacity="{op}"/>'
            base = f'  <rect x="{84*s+dx:.1f}" y="{137*s+dy:.1f}" width="{24*s:.1f}" height="{4.5*s:.1f}" rx="{2.2*s:.1f}" fill="{col}" opacity="{op}"/>'
            return outer + "\n" + base
        scr = f'  <rect x="{69.5*s:.1f}" y="{98.5*s:.1f}" width="{53*s:.1f}" height="{31*s:.1f}" rx="{2.5*s:.1f}" fill="{C["blue_mid"]}"/>'
        hill1 = path_el(poly_d([(69.5*s, 129.5*s), (86*s, 112*s), (102*s, 129.5*s)]), fill=em)
        hill2 = path_el(poly_d([(90*s, 129.5*s), (108*s, 108*s), (122.5*s, 129.5*s)]), fill=em, opacity=0.85)
        sun = f'  <circle cx="{82*s:.1f}" cy="{106.5*s:.1f}" r="{3.8*s:.1f}" fill="{em}"/>'
        return deboss(wp(0, 1.8*s, hi, 0.6), wp(0, 0, em, 1.0)) + "\n" + scr + "\n" + hill1 + "\n" + hill2 + "\n" + sun

    return ""


def make_folder(kind, lod, size):
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []
        # Soft ground shadow under straight-on folder
        parts.append(f'  <ellipse cx="{96*s:.1f}" cy="{168*s:.1f}" rx="{74*s:.1f}" ry="{9*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.18 if lod == 1 else 0.12}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')

        # Back folder body with classic rounded Mac OS tab on top-left
        back_pts = [
            (20*s, 44*s), (72*s, 44*s), (86*s, 58*s), (172*s, 58*s),
            (172*s, 158*s), (20*s, 158*s),
        ]
        parts.append(path_el(rounded_poly_d(back_pts, [10*s, 10*s, 8*s, 10*s, 10*s, 10*s]),
                             fill="url(#blueBack)", stroke=C["stroke"], sw=sw))

        # Subtle cream paper sheet peeking cleanly above the front flap
        pg = [(28*s, 62*s), (164*s, 62*s), (164*s, 82*s), (28*s, 82*s)]
        parts.append(path_el(rounded_poly_d(pg, 4*s), fill="url(#creamPage)", stroke=C["stroke_in"], sw=sw * 0.7))

        # Front folder cover (2.5D slight bottom-bevel depth + organic gradient)
        front_pts = [
            (18*s, 72*s), (174*s, 72*s), (171*s, 160*s), (21*s, 160*s),
        ]
        parts.append(path_el(rounded_poly_d(front_pts, [9*s, 9*s, 11*s, 11*s]),
                             fill="url(#blueFront)", stroke=C["stroke"], sw=sw))

        # Crisp top Platinum specular highlight + bottom depth edge
        if lod == 1:
            parts.append(line_el((26*s, 74.5*s), (166*s, 74.5*s), C["white"], 2.0, 0.58))
            parts.append(line_el((28*s, 157*s), (164*s, 157*s), C["blue_dark"], 2.2, 0.45))

        parts.append(folder_emblem_front(kind, lod, s))
        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px)
    if size == 24:
        glyphs = {
            "folder": "",
            "home": f'<path d="M 9 15.5 L 12 12.5 L 15 15.5 L 15 18 L 9 18 Z" fill="{C["blue_dark"]}"/>',
            "desktop": f'<rect x="9" y="13" width="6" height="4" rx="0.6" fill="{C["blue_dark"]}"/>',
            "documents": f'<path d="M 9.5 12.5 L 13 12.5 L 14.5 14 L 14.5 18 L 9.5 18 Z" fill="{C["blue_dark"]}"/>',
            "download": f'<path d="M 12 12.5 L 12 16.8 M 10 15 L 12 17.2 L 14 15" fill="none" stroke="{C["blue_dark"]}" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>',
            "music": f'<path d="M 10 17.5 L 10 13.5 L 14.5 12.8 L 14.5 16.8" fill="none" stroke="{C["blue_dark"]}" stroke-width="1.4" stroke-linecap="round"/><circle cx="9.2" cy="17.5" r="1.2" fill="{C["blue_dark"]}"/><circle cx="13.7" cy="16.8" r="1.2" fill="{C["blue_dark"]}"/>',
            "pictures": f'<path d="M 8.5 17.5 L 11 14.2 L 13 16.2 L 14.2 15 L 15.8 17.5 Z" fill="{C["blue_dark"]}"/>',
            "videos": f'<polygon points="10.2,12.8 15,15.3 10.2,17.8" fill="{C["blue_dark"]}"/>',
            "applications": f'<path d="M 9.5 18 L 12 12.5 L 14.5 18 M 10.4 16.2 L 13.6 16.2" fill="none" stroke="{C["blue_dark"]}" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/>',
            "folder_caches": f'<polygon points="12.6,12 9.4,15.5 11.8,15.5 11.2,18.6 14.6,15 12.2,15" fill="{C["blue_dark"]}"/>',
            "folder_fonts": f'<text x="12" y="17.8" text-anchor="middle" font-family="DejaVu Serif, Georgia, serif" font-weight="700" font-size="6.8" fill="{C["blue_dark"]}">Aa</text>',
            "folder_icons": f'<rect x="9" y="12.4" width="2.5" height="2.5" rx="0.5" fill="{C["blue_dark"]}"/><circle cx="13.8" cy="13.6" r="1.3" fill="{C["blue_dark"]}"/><polygon points="10.2,15.6 11.6,18.2 8.8,18.2" fill="{C["blue_dark"]}"/><polygon points="13.8,15.6 15.2,16.9 13.8,18.2 12.4,16.9" fill="{C["blue_dark"]}"/>',
            "folder_logs": f'<line x1="9" y1="13.4" x2="15" y2="13.4" stroke="{C["blue_dark"]}" stroke-width="1.3" stroke-linecap="round"/><line x1="9" y1="15.5" x2="15" y2="15.5" stroke="{C["blue_dark"]}" stroke-width="1.3" stroke-linecap="round"/><line x1="9" y1="17.6" x2="13.5" y2="17.6" stroke="{C["blue_dark"]}" stroke-width="1.3" stroke-linecap="round"/>',
            "folder_preferences": f'<line x1="8.5" y1="14" x2="15.5" y2="14" stroke="{C["blue_dark"]}" stroke-width="1.2" stroke-linecap="round"/><circle cx="10.8" cy="14" r="1.3" fill="{C["blue_dark"]}"/><line x1="8.5" y1="17" x2="15.5" y2="17" stroke="{C["blue_dark"]}" stroke-width="1.2" stroke-linecap="round"/><circle cx="13.4" cy="17" r="1.3" fill="{C["blue_dark"]}"/>',
            "folder_services": f'<circle cx="10.8" cy="16.2" r="2.1" fill="none" stroke="{C["blue_dark"]}" stroke-width="1.4"/><circle cx="14.2" cy="13.8" r="1.4" fill="none" stroke="{C["blue_dark"]}" stroke-width="1.2"/>',
            "folder_themes": f'<circle cx="12" cy="15.3" r="3" fill="{C["blue_dark"]}"/><circle cx="10.8" cy="14.5" r="0.6" fill="{C["blue_mid"]}"/><circle cx="12.6" cy="14.2" r="0.6" fill="{C["blue_mid"]}"/><circle cx="13.3" cy="15.8" r="0.6" fill="{C["blue_mid"]}"/>',
            "folder_wallpapers": f'<rect x="8.5" y="12.8" width="7" height="4.8" rx="0.8" fill="{C["blue_dark"]}"/><polygon points="9.2,17 11.2,14.8 13,17" fill="{C["blue_mid"]}"/>',
        }
        body = f"""  <path d="M 3 6.5 L 3 19 Q 3 20.5 4.5 20.5 L 19.5 20.5 Q 21 20.5 21 19 L 21 8.5 Q 21 7 19.5 7 L 11.5 7 L 9.8 5.2 Q 9.3 4.8 8.6 4.8 L 4.5 4.8 Q 3 4.8 3 6.5 Z" fill="{C['blue_light']}" stroke="{C['stroke']}" stroke-width="1.4" stroke-linejoin="round"/>
  <rect x="4.5" y="7.2" width="15" height="2.2" rx="0.8" fill="{C['cream_light']}"/>
  <rect x="3" y="9" width="18" height="11.5" rx="2" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <line x1="5" y1="10.6" x2="19" y2="10.6" stroke="{C['blue_hi']}" stroke-width="1.1" stroke-linecap="round"/>
  {glyphs.get(kind, "")}"""
        return wrap_svg(24, body, lod=3)
    else:
        dot = "" if kind == "folder" else f'<rect x="6" y="9" width="4" height="3" rx="0.7" fill="{C["blue_dark"]}"/>'
        body = f"""  <path d="M 1.5 4.5 L 1.5 13 Q 1.5 14.5 3 14.5 L 13 14.5 Q 14.5 14.5 14.5 13 L 14.5 6 Q 14.5 5 13.5 5 L 8 5 L 6.6 3.5 L 2.8 3.5 Q 1.5 3.5 1.5 4.5 Z" fill="{C['blue_light']}" stroke="{C['stroke']}" stroke-width="1" stroke-linejoin="round"/>
  <rect x="2.5" y="5.2" width="11" height="1.5" fill="{C['cream_light']}"/>
  <rect x="1.5" y="6.5" width="13" height="8" rx="1.4" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  {dot}"""
        return wrap_svg(16, body, lod=3)


# =====================================================================
# 2. STORAGE & TRASH (6): hdd, nas, usb_hdd, cd_rom, trash, trash_full
# =====================================================================
def make_hdd(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=108 * s, oy=166 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, -2, 108, -2, 76, lod, pad=4, r=14 * s)]
        parts.append(rounded_iso_box(p, 0, 106, 0, 74, 0, 13, 10 * s,
                                     f_top="url(#platRight)", f_left="url(#platRight)", f_right="#8C8C8C",
                                     sw_out=sw, sw_in=0.9 * s, bevel=False))
        parts.append(rounded_iso_box(p, 0, 106, 0, 74, 10, 28, 11 * s,
                                     sw_out=sw, sw_in=1.1 * s, bevel=True))
        lid = [p(8, 8, 28.2), p(98, 8, 28.2), p(98, 66, 28.2), p(8, 66, 28.2)]
        parts.append(path_el(rounded_poly_d(lid, 12 * s), fill="url(#platRecess)", stroke=C["stroke_in"], sw=1.1 * s, opacity=0.8))
        platter = iso_ellipse_pts(p, 38, 42, 28.3, 22, 22)
        spindle = iso_ellipse_pts(p, 38, 42, 28.4, 8, 8)
        arm_hub = iso_ellipse_pts(p, 74, 24, 28.3, 10, 10)
        arm_bar = [p(44, 34, 28.3), p(74, 18, 28.3), p(78, 28, 28.3), p(48, 46, 28.3)]
        parts.append(path_el(poly_d(platter), fill="url(#platTop)", stroke=C["stroke_in"], sw=1.1 * s))
        parts.append(path_el(poly_d(arm_bar), fill="url(#platTop)"))
        parts.append(path_el(poly_d(arm_hub), fill="url(#platTop)", stroke=C["stroke_in"], sw=1.0 * s))
        parts.append(path_el(poly_d(spindle), fill=C["plat_mid"], stroke=C["stroke_in"], sw=1.0 * s))
        if lod == 1:
            for (Ls, Rs) in [(11, 11), (95, 11), (95, 63), (11, 63)]:
                sc = p(Ls, Rs, 28.4)
                parts.append(f'  <circle cx="{sc[0]:.2f}" cy="{sc[1]:.2f}" r="2.2" fill="{C["plat_dark"]}" stroke="{C["stroke_in"]}" stroke-width="0.9"/>')
        sata = [p(34, 0, 3.5), p(76, 0, 3.5), p(76, 0, 11), p(34, 0, 11)]
        parts.append(path_el(rounded_poly_d(sata, 2 * s), fill=C["anth_dark"], stroke=C["anth_light"], sw=0.9 * s))
        if lod == 1:
            bar = [p(38, 0, 6.2), p(68, 0, 6.2), p(68, 0, 8.2), p(38, 0, 8.2)]
            parts.append(path_el(poly_d(bar), fill=C["cream_dark"]))
        led = [p(12, 0, 4), p(24, 0, 4), p(24, 0, 11.5), p(12, 0, 11.5)]
        parts.append(path_el(rounded_poly_d(led, 2 * s), fill=C["green"], stroke=C["anth_mid"], sw=0.9 * s))
        led_dot = p(18, 0, 7.8)
        parts.append(f'  <circle cx="{led_dot[0]:.2f}" cy="{led_dot[1]:.2f}" r="{2.2*s:.2f}" fill="{C["green_led"]}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="6.5" width="19" height="11" rx="2.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="3.5" y="7.5" width="17" height="3.2" rx="1.2" fill="{C['plat_hi']}"/>
  <rect x="5" y="13.2" width="7.5" height="2" rx="0.8" fill="{C['anth_dark']}"/>
  <circle cx="17.5" cy="14.2" r="1.5" fill="{C['green']}"/><circle cx="17.5" cy="14.2" r="0.7" fill="{C['green_led']}"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="4.5" width="13" height="7" rx="1.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="3" y1="6" x2="13" y2="6" stroke="{C['plat_hi']}" stroke-width="1.2" stroke-linecap="round"/>
  <rect x="3.5" y="8.5" width="5" height="1.5" rx="0.5" fill="{C['anth_dark']}"/>
  <circle cx="11.8" cy="9.2" r="1.1" fill="{C['green']}"/>""", 3)


def make_nas(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=96 * s, oy=168 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, -2, 76, -2, 72, lod, pad=5, r=12 * s)]
        # Lower darker base bay (ports)
        parts.append(rounded_iso_box(p, 0, 74, 0, 70, 0, 18, 9 * s,
                                     f_top="url(#platLeft)", f_left="url(#platRight)", f_right="#8C8C8C",
                                     sw_out=sw, sw_in=0.9 * s, bevel=False))
        # Upper rounded cubic NAS chassis
        parts.append(rounded_iso_box(p, 0, 74, 0, 70, 15, 86, 11 * s,
                                     sw_out=sw, sw_in=1.1 * s, bevel=True))
        # Vertical cooling vents on upper-left front face
        if lod == 1:
            for Lv in range(44, 68, 5):
                parts.append(line_el(p(Lv, 0, 56), p(Lv, 0, 72), C["anth_light"], 2.0, 0.85))
            # Subtle horizontal drive bay seam
            parts.append(line_el(p(6, 0, 28), p(68, 0, 28), C["stroke_in"], 1.1, 0.6))
            parts.append(line_el(p(0, 8, 28), p(0, 62, 28), C["stroke_in"], 1.1, 0.5))
        # Bright green status LED at upper-right of left-front face
        led = p(16, 0, 66)
        parts.append(f'  <circle cx="{led[0]:.2f}" cy="{led[1]:.2f}" r="{3.2*s:.2f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{1.1*s:.2f}"/>')
        # Lower bay Ethernet/USB ports (right side of front base)
        pt1 = [p(12, 0, 5), p(24, 0, 5), p(24, 0, 12), p(12, 0, 12)]
        pt2 = [p(28, 0, 5), p(37, 0, 5), p(37, 0, 11), p(28, 0, 11)]
        parts.append(path_el(rounded_poly_d(pt1, 1.5 * s), fill=C["anth_dark"]))
        if lod == 1:
            parts.append(path_el(rounded_poly_d(pt2, 1.5 * s), fill=C["anth_dark"]))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="4" y="3" width="16" height="18" rx="2.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="4" y="15.5" width="16" height="5.5" rx="1.6" fill="{C['plat_dark']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <line x1="7" y1="6.5" x2="7" y2="11" stroke="{C['anth_light']}" stroke-width="1.4" stroke-linecap="round"/>
  <line x1="9.5" y1="6.5" x2="9.5" y2="11" stroke="{C['anth_light']}" stroke-width="1.4" stroke-linecap="round"/>
  <circle cx="16.5" cy="7.5" r="1.5" fill="{C['green_led']}" stroke="{C['green']}" stroke-width="0.8"/>""", 3)
    return wrap_svg(16, f"""  <rect x="2.5" y="1.5" width="11" height="13" rx="1.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="3" y1="10.5" x2="13" y2="10.5" stroke="{C['stroke_in']}" stroke-width="1"/>
  <circle cx="10.8" cy="4.8" r="1.2" fill="{C['green']}"/>""", 3)


def make_usb_hdd(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=94 * s, oy=160 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, -2, 66, -2, 102, lod, pad=4, r=12 * s)]
        # Slim elongated portable drive body (long along R axis so cable exits front-left!)
        parts.append(rounded_iso_box(p, 0, 64, 0, 98, 0, 18, 10 * s,
                                     sw_out=sw, sw_in=1.0 * s, bevel=True))
        # Cyan (#87B3B3) signature band near front-left (R=20..29)
        band_top = [p(1, 20, 18.2), p(63, 20, 18.2), p(63, 28, 18.2), p(1, 28, 18.2)]
        band_r = [p(0, 20, 1), p(0, 28, 1), p(0, 28, 18), p(0, 20, 18)]
        parts.append(path_el(poly_d(band_top), fill=C["cyan"], stroke=C["cyan_dark"], sw=0.9 * s))
        parts.append(path_el(poly_d(band_r), fill=C["cyan_dark"], opacity=0.85))
        # Green LED on front-left face
        led = p(16, 0, 9)
        parts.append(f'  <circle cx="{led[0]:.2f}" cy="{led[1]:.2f}" r="{2.4*s:.2f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{0.9*s:.2f}"/>')
        # Short USB-C plug & graceful curved cable exiting front-left (L=42, R=0)
        plug = rounded_iso_box(p, 36, 52, -14, 0, 3, 13, 3.5 * s,
                               f_top=C["anth_light"], f_left=C["anth_mid"], f_right=C["anth_dark"],
                               sw_out=sw * 0.85, sw_in=0, bevel=False)
        parts.append(plug)
        if lod == 1:
            c0 = p(44, -14, 7)
            c1 = p(54, -30, 5)
            c2 = p(26, -34, 4)
            c3 = p(18, -26, 4)
            parts.append(f'  <path d="M {c0[0]:.1f} {c0[1]:.1f} C {c1[0]:.1f} {c1[1]:.1f}, {c2[0]:.1f} {c2[1]:.1f}, {c3[0]:.1f} {c3[1]:.1f}" fill="none" stroke="{C["anth_mid"]}" stroke-width="4.2" stroke-linecap="round"/>')
            parts.append(f'  <path d="M {c0[0]:.1f} {c0[1]:.1f} C {c1[0]:.1f} {c1[1]:.1f}, {c2[0]:.1f} {c2[1]:.1f}, {c3[0]:.1f} {c3[1]:.1f}" fill="none" stroke="{C["anth_light"]}" stroke-width="1.6" stroke-linecap="round"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="4" y="3.5" width="16" height="17" rx="2.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="4.7" y="13.5" width="14.6" height="2.6" fill="{C['cyan']}"/>
  <circle cx="16.5" cy="18" r="1.2" fill="{C['green']}"/>""", 3)
    return wrap_svg(16, f"""  <rect x="3" y="2" width="10" height="12" rx="1.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="3.5" y="9" width="9" height="2" fill="{C['cyan']}"/>""", 3)


def make_cd_rom(lod, size):
    """Pure optical CD/DVD disc (no drive tray) with Platinum iridescent sheen."""
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        cx, cy = 96 * s, 96 * s
        R = 66 * s
        parts = []
        # Soft ground shadow
        parts.append(f'  <ellipse cx="{cx:.1f}" cy="{168*s:.1f}" rx="{52*s:.1f}" ry="{9*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.16 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')
        # Outer metallic disc body (using evenodd path so center spindle hole is truly transparent!)
        disc_d = (f"M {cx+R:.2f} {cy:.2f} A {R:.2f} {R:.2f} 0 1 0 {cx-R:.2f} {cy:.2f} A {R:.2f} {R:.2f} 0 1 0 {cx+R:.2f} {cy:.2f} Z "
                  f"M {cx+13*s:.2f} {cy:.2f} A {13*s:.2f} {13*s:.2f} 0 1 1 {cx-13*s:.2f} {cy:.2f} A {13*s:.2f} {13*s:.2f} 0 1 1 {cx+13*s:.2f} {cy:.2f} Z")
        cid = f"cd_clip_{size}"
        parts.append(f'  <clipPath id="{cid}"><path d="{disc_d}" clip-rule="evenodd"/></clipPath>')
        parts.append(f'  <g clip-path="url(#{cid})">')
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="url(#discGrad)"/>')
        # Subtle Platinum iridescent diagonal sheen wedges (classic CD reflection)
        w1 = [(cx, cy), (cx - R*0.95, cy - R*0.45), (cx - R*0.35, cy - R*0.98)]
        w2 = [(cx, cy), (cx + R*0.95, cy + R*0.45), (cx + R*0.35, cy + R*0.98)]
        w3 = [(cx, cy), (cx + R*0.88, cy - R*0.55), (cx + R*0.45, cy - R*0.92)]
        w4 = [(cx, cy), (cx - R*0.88, cy + R*0.55), (cx - R*0.45, cy + R*0.92)]
        parts.append(path_el(poly_d(w1), fill=C["white"], opacity=0.55))
        parts.append(path_el(poly_d(w2), fill=C["white"], opacity=0.45))
        parts.append(path_el(poly_d(w3), fill=C["blue_hi"], opacity=0.42))
        parts.append(path_el(poly_d(w4), fill=C["cyan"], opacity=0.32))
        # Inner clamping ring + track ring
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{24*s:.1f}" fill="{C["plat_mid"]}" fill-opacity="0.65" stroke="{C["stroke_in"]}" stroke-width="{1.2*s:.2f}"/>')
        if lod == 1:
            parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{62*s:.1f}" fill="none" stroke="{C["white"]}" stroke-width="1.6" opacity="0.65"/>')
            parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{27*s:.1f}" fill="none" stroke="{C["stroke_in"]}" stroke-width="0.9" opacity="0.5"/>')
        parts.append('  </g>')
        # Crisp outer & inner hole strokes
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="none" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{13*s:.1f}" fill="none" stroke="{C["stroke"]}" stroke-width="{sw*0.85:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <circle cx="12" cy="12" r="9" fill="{C['plat_light']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <circle cx="12" cy="12" r="3" fill="{C['white']}" stroke="{C['stroke']}" stroke-width="1.2"/>""", 3)
    return wrap_svg(16, f"""  <circle cx="8" cy="8" r="6" fill="{C['plat_light']}" stroke="{C['stroke']}" stroke-width="1"/>
  <circle cx="8" cy="8" r="2" fill="{C['white']}" stroke="{C['stroke']}" stroke-width="1"/>""", 3)


def make_trash(full, lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=96 * s, oy=164 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        Lc, Rc = 33.0, 33.0
        r_bot, r_top, r_rim = 31.0, 39.0, 42.5

        def cyl_pt(r, Z, ang):
            return p(Lc + r * math.cos(ang), Rc + r * math.sin(ang), Z)

        def front_arc(r, Z, n=28, reverse=False):
            a0, a1 = -math.pi / 4.0, -5.0 * math.pi / 4.0
            pts = [cyl_pt(r, Z, a0 + (a1 - a0) * i / n) for i in range(n + 1)]
            return list(reversed(pts)) if reverse else pts

        parts = []
        sh_pts = iso_ellipse_pts(p, Lc, Rc, -1, r_bot + 5, r_bot + 5, n=36)
        parts.append(path_el(poly_d(sh_pts), fill=C["anth_dark"],
                             opacity=(0.16 if lod == 1 else 0.12),
                             extra=(' filter="url(#softShadow)"' if lod == 1 else "")))

        body_pts = front_arc(r_bot, 0, n=32, reverse=False) + front_arc(r_top, 88, n=32, reverse=True)
        body_d = poly_d(body_pts)
        cid = f"cyl_{'f' if full else 'e'}_{size}"
        parts.append(f'  <clipPath id="{cid}"><path d="{body_d}"/></clipPath>')
        parts.append(f'  <g clip-path="url(#{cid})">')
        parts.append(path_el(body_d, fill="url(#cylBody)"))
        flute_angles = [-0.42, -0.58, -0.75, -0.92, -1.08] if lod == 1 else [-0.52, -0.75, -0.98]
        for fa_pi in flute_angles:
            a_mid = fa_pi * math.pi
            da = 0.042 * math.pi if lod == 1 else 0.05 * math.pi
            fl_pts = [cyl_pt(r_bot+0.5, 9, a_mid-da), cyl_pt(r_bot+0.5, 9, a_mid+da),
                      cyl_pt(r_top-0.5, 79, a_mid+da), cyl_pt(r_top-0.5, 79, a_mid-da)]
            f_fill = C["plat_deep"] if fa_pi < -0.75 else C["plat_dark"]
            parts.append(path_el(rounded_poly_d(fl_pts, 3.0 * s), fill=f_fill, stroke=C["stroke_in"], sw=0.8 * s, opacity=0.58))
            if lod == 1:
                parts.append(line_el(cyl_pt(r_bot+0.5, 11, a_mid-da*1.35), cyl_pt(r_top-0.5, 77, a_mid-da*1.35), C["white"], 1.1, 0.45))
        parts.append('  </g>')
        parts.append(path_el(body_d, fill="none", stroke=C["stroke"], sw=sw))

        rim_side = front_arc(r_rim, 85, n=32, reverse=False) + front_arc(r_rim, 95, n=32, reverse=True)
        rim_top = iso_ellipse_pts(p, Lc, Rc, 95, r_rim, r_rim, n=48)
        hole = iso_ellipse_pts(p, Lc, Rc, 95.2, r_top - 4.5, r_top - 4.5, n=48)

        parts.append(path_el(poly_d(rim_side), fill="url(#cylRim)", stroke=C["stroke"], sw=sw))
        parts.append(path_el(poly_d(rim_top), fill="url(#platTop)", stroke=C["stroke"], sw=sw))
        parts.append(path_el(poly_d(hole), fill="url(#cylHole)", stroke=C["stroke_in"], sw=1.2 * s))

        if full:
            # Keep the DEEP DARK interior cavity visible, with crumpled paper peaks rising UP from inside!
            # 1. Deep dark interior wall visible inside the bin opening
            hole_dark = iso_ellipse_pts(p, Lc, Rc, 95.2, r_top - 4.5, r_top - 4.5, n=48)
            parts.append(path_el(poly_d(hole_dark), fill="#3E3E3E", stroke=C["stroke_in"], sw=1.2 * s))

            # 2. Clip crumpled paper bottom cleanly to the INNER front lip of the bin opening
            paper_clip = f"paper_in_{size}"
            front_hole_arc = front_arc(r_top - 4.5, 95.2, n=32, reverse=False)
            clip_poly = front_hole_arc + [p(Lc - 65, Rc + 65, 145), p(Lc + 65, Rc + 65, 145)]
            parts.append(f'  <clipPath id="{paper_clip}"><path d="{poly_d(clip_poly)}"/></clipPath>')
            parts.append(f'  <g clip-path="url(#{paper_clip})">')

            # 3. Four colorful crumpled paper wads rising from deep inside (harmonious Platinum Neo-Classic palette!)
            wads = [
                # (center L, center R, base Z, peak Z, radius, highlight fill, shadow fill)
                (46, 44, 82, 114, 16, "#DFB0B0", "#B87878"),  # soft coral-rose crumpled sheet
                (20, 42, 82, 112, 16, "#C8C8E8", "#8F8FBD"),  # soft lavender-blue crumpled sheet
                (38, 22, 80, 109, 16, "#FFFDF8", "#D6CCA8"),  # classic cream crumpled paper
                (21, 24, 81, 107, 15, "#BCE0D8", "#7EAFA8"),  # soft cyan-mint crumpled sheet
            ]
            for (bL, bR, z_lo, z_hi, br, c_hi, c_sh) in wads:
                pts = [
                    p(bL - br*0.85, bR - br*0.4, z_lo),
                    p(bL - br*1.05, bR + br*0.1, (z_lo + z_hi)*0.52),
                    p(bL - br*0.45, bR + br*0.5, z_hi - 3),
                    p(bL + br*0.15, bR + br*0.3, z_hi + 2),
                    p(bL + br*0.75, bR + br*0.4, z_hi - 5),
                    p(bL + br*1.05, bR - br*0.2, (z_lo + z_hi)*0.55),
                    p(bL + br*0.75, bR - br*0.6, z_lo),
                ]
                parts.append(path_el(poly_d(pts), fill=c_hi, stroke=C["stroke"], sw=sw * 0.72))
                sh_f = [pts[3], pts[4], pts[5], pts[6], p(bL, bR - br*0.2, (z_lo + z_hi)*0.48)]
                parts.append(path_el(poly_d(sh_f), fill=c_sh, opacity=0.80))
                if lod == 1:
                    parts.append(line_el(pts[2], p(bL, bR - br*0.2, (z_lo + z_hi)*0.48), C["stroke_in"], 1.1, 0.6))
                    parts.append(line_el(pts[3], p(bL + br*0.2, bR - br*0.1, (z_lo + z_hi)*0.45), C["white"], 1.0, 0.5))
            parts.append('  </g>')

            # 4. Redraw FRONT half of the metallic rim ring OVER the paper bases so papers sit unmistakably INSIDE!
            front_rim_outer = front_arc(r_rim, 95, n=32, reverse=False)
            front_rim_inner = front_arc(r_top - 4.5, 95.2, n=32, reverse=True)
            parts.append(path_el(poly_d(front_rim_outer + front_rim_inner), fill="url(#platTop)", stroke="none"))
            parts.append(path_el(open_path_d(front_rim_outer), fill="none", stroke=C["stroke"], sw=sw))
            parts.append(path_el(open_path_d(front_arc(r_top - 4.5, 95.2, n=32, reverse=False)),
                                 fill="none", stroke=C["stroke_in"], sw=1.3 * s))
        else:
            hole_in = iso_ellipse_pts(p, Lc + 3, Rc + 3, 95.3, r_top - 9.5, r_top - 9.5, n=40)
            parts.append(path_el(poly_d(hole_in), fill=C["anth_dark"], opacity=0.22))

        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px)
    paper24 = f'<circle cx="8.8" cy="4.8" r="2.2" fill="#DFB0B0" stroke="{C["stroke"]}" stroke-width="0.9"/><circle cx="12.2" cy="4.2" r="2.3" fill="{C["cream_light"]}" stroke="{C["stroke"]}" stroke-width="0.9"/><circle cx="15.2" cy="5.0" r="2.0" fill="{C["blue_hi"]}" stroke="{C["stroke"]}" stroke-width="0.9"/>' if full else ""
    paper16 = f'<circle cx="6.2" cy="3.0" r="1.5" fill="#DFB0B0" stroke="{C["stroke"]}" stroke-width="0.7"/><circle cx="8.4" cy="2.6" r="1.6" fill="{C["cream_light"]}" stroke="{C["stroke"]}" stroke-width="0.7"/><circle cx="10.2" cy="3.2" r="1.4" fill="{C["blue_hi"]}" stroke="{C["stroke"]}" stroke-width="0.7"/>' if full else ""
    if size == 24:
        return wrap_svg(24, f"""  {paper24}
  <path d="M 6 7 L 7.4 19.8 Q 7.6 21 9 21 L 15 21 Q 16.4 21 16.6 19.8 L 18 7 Z" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4" stroke-linejoin="round"/>
  <rect x="4.5" y="4.8" width="15" height="2.8" rx="1.2" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <line x1="10" y1="10" x2="10.4" y2="18" stroke="{C['stroke_in']}" stroke-width="1.3" stroke-linecap="round"/>
  <line x1="14" y1="10" x2="13.6" y2="18" stroke="{C['stroke_in']}" stroke-width="1.3" stroke-linecap="round"/>""", 3)
    return wrap_svg(16, f"""  {paper16}
  <path d="M 4 5 L 5 13.8 Q 5.1 14.5 6 14.5 L 10 14.5 Q 10.9 14.5 11 13.8 L 12 5 Z" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1" stroke-linejoin="round"/>
  <rect x="3" y="3.2" width="10" height="2" rx="0.8" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="6.8" y1="7" x2="7" y2="12.5" stroke="{C['stroke_in']}" stroke-width="1" stroke-linecap="round"/>
  <line x1="9.2" y1="7" x2="9" y2="12.5" stroke="{C['stroke_in']}" stroke-width="1" stroke-linecap="round"/>""", 3)


# =====================================================================
# 3. SYSTEM, NETWORK, MEDIA & APPS (10)
# =====================================================================
def make_settings(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=108 * s, oy=166 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, -2, 102, -2, 86, lod, pad=4, r=14 * s)]
        parts.append(rounded_iso_box(p, 0, 100, 0, 84, 0, 15, 13 * s, sw_out=sw, sw_in=1.0 * s, bevel=True))
        if lod == 1:
            gdot = p(88, 72, 15.3)
            parts.append(f'  <circle cx="{gdot[0]:.2f}" cy="{gdot[1]:.2f}" r="3.4" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="1.2"/>')
            for (Ls, Rs) in [(11, 11), (89, 11), (11, 73)]:
                sc = p(Ls, Rs, 15.3)
                parts.append(f'  <circle cx="{sc[0]:.2f}" cy="{sc[1]:.2f}" r="2.2" fill="{C["plat_dark"]}" stroke="{C["stroke_in"]}" stroke-width="0.9"/>')
        for R_tr in (27, 57):
            ch = [p(14, R_tr-7, 15.2), p(82, R_tr-7, 15.2), p(82, R_tr+7, 15.2), p(14, R_tr+7, 15.2)]
            parts.append(path_el(rounded_poly_d(ch, 7 * s), fill="url(#grooveGrad)", stroke=C["stroke_in"], sw=1.1 * s))
            parts.append(line_el(p(19, R_tr, 15.3), p(77, R_tr, 15.3), C["anth_dark"], 3.6 * s, 0.85))
            if lod == 1:
                for idx, Lt in enumerate(range(20, 78, 9)):
                    parts.append(line_el(p(Lt, R_tr-10.5, 15.3), p(Lt, R_tr-14.5, 15.3), C["coral"] if idx == 1 else C["stroke_in"], 1.5, 0.85))
        parts.append(rounded_iso_box(p, 48, 65, 15, 39, 15, 27, 5 * s, sw_out=sw*0.85, sw_in=0.9*s, bevel=True))
        parts.append(rounded_iso_box(p, 30, 47, 45, 69, 15, 27, 5 * s, sw_out=sw*0.85, sw_in=0.9*s, bevel=True))
        if lod == 1:
            parts.append(line_el(p(56.5, 18, 27.3), p(56.5, 36, 27.3), C["stroke_in"], 1.4, 0.7))
            parts.append(line_el(p(38.5, 48, 27.3), p(38.5, 66, 27.3), C["stroke_in"], 1.4, 0.7))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="3.5" width="19" height="17" rx="3.2" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="3.5" y="4.5" width="17" height="2" rx="1" fill="{C['plat_hi']}"/>
  <line x1="6" y1="9.5" x2="18" y2="9.5" stroke="{C['anth_light']}" stroke-width="2.2" stroke-linecap="round"/>
  <rect x="11.5" y="7" width="4.5" height="5" rx="1.4" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <line x1="6" y1="15.5" x2="18" y2="15.5" stroke="{C['anth_light']}" stroke-width="2.2" stroke-linecap="round"/>
  <rect x="7" y="13" width="4.5" height="5" rx="1.4" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.2"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="2.5" width="13" height="11" rx="2" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="3.5" y1="6" x2="12.5" y2="6" stroke="{C['anth_light']}" stroke-width="1.5" stroke-linecap="round"/>
  <rect x="8.5" y="4.2" width="3" height="3.6" rx="0.9" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="3.5" y1="10.2" x2="12.5" y2="10.2" stroke="{C['anth_light']}" stroke-width="1.5" stroke-linecap="round"/>
  <rect x="4.5" y="8.4" width="3" height="3.6" rx="0.9" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1"/>""", 3)


def make_terminal(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=108 * s, oy=166 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, -2, 104, -2, 82, lod, pad=4, r=14 * s)]
        parts.append(rounded_iso_box(p, 0, 102, 0, 80, 0, 16, 12 * s, sw_out=sw, sw_in=1.0 * s, bevel=True))
        scr_outer = [p(7, 7, 16.2), p(95, 7, 16.2), p(95, 73, 16.2), p(7, 73, 16.2)]
        scr_inner = [p(10, 10, 16.3), p(92, 10, 16.3), p(92, 70, 16.3), p(10, 70, 16.3)]
        parts.append(path_el(rounded_poly_d(scr_outer, 8 * s), fill=C["plat_dark"], stroke=C["stroke_in"], sw=1.0 * s))
        parts.append(path_el(rounded_poly_d(scr_inner, 6 * s), fill="url(#crtGlass)", stroke=C["anth_dark"], sw=1.0 * s))
        if lod == 1:
            tbar = [p(11, 61, 16.4), p(91, 61, 16.4), p(91, 69.5, 16.4), p(11, 69.5, 16.4)]
            parts.append(path_el(rounded_poly_d(tbar, 3 * s), fill=C["anth_light"], opacity=0.72))
            cbox = [p(83, 63.5, 16.5), p(88, 63.5, 16.5), p(88, 67.5, 16.5), p(83, 67.5, 16.5)]
            parts.append(path_el(poly_d(cbox), fill=C["plat_mid"], opacity=0.75))
        sw_p = 4.2 if lod == 1 else 2.2
        ch = [p(78, 50, 16.6), p(61, 38, 16.6), p(78, 26, 16.6)]
        parts.append(path_el(open_path_d(ch), fill="none", stroke=C["green_led"], sw=sw_p))
        parts.append(line_el(p(52, 26, 16.6), p(34, 26, 16.6), C["green_led"], sw_p))
        led_p = p(16, 0, 8)
        parts.append(f'  <circle cx="{led_p[0]:.2f}" cy="{led_p[1]:.2f}" r="{2.3*s:.2f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{0.9*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="4" width="19" height="16" rx="2.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="4.2" y="5.7" width="15.6" height="12.6" rx="1.6" fill="{C['anth_dark']}"/>
  <polyline points="7,9.2 10.2,12 7,14.8" fill="none" stroke="{C['green_led']}" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
  <line x1="12.2" y1="14.8" x2="16.2" y2="14.8" stroke="{C['green_led']}" stroke-width="1.7" stroke-linecap="round"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="2.5" width="13" height="11" rx="1.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="2.8" y="3.8" width="10.4" height="8.4" rx="1" fill="{C['anth_dark']}"/>
  <polyline points="4.8,6 7,8 4.8,10" fill="none" stroke="{C['green_led']}" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"/>
  <line x1="8.3" y1="10" x2="11.2" y2="10" stroke="{C['green_led']}" stroke-width="1.3" stroke-linecap="round"/>""", 3)


def make_network(lod, size):
    """Triangular trio of 3 compact Platinum monitors (1 top-center, 2 bottom-left & bottom-right — Mitsubishi-style symmetry)."""
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=96 * s, oy=166 * s, scale=s)
        sw = 2.0 if lod == 1 else 1.2
        parts = []

        def mini_mon(L0, R0, Z0, scr_col=C["cyan"]):
            wL, wR, hZ = 34, 28, 30
            out = []
            # Soft shadow under each monitor
            out.append(soft_shadow(p, L0, L0 + wL, R0, R0 + wR, lod, pad=3, r=8 * s))
            out.append(rounded_iso_box(p, L0, L0 + wL, R0, R0 + wR, Z0, Z0 + hZ, 7 * s,
                                       sw_out=sw, sw_in=0.9 * s, bevel=True))
            # Recessed cyan-lit display screen on left-front face
            s_out = [p(L0 + 5, R0, Z0 + 6), p(L0 + wL - 5, R0, Z0 + 6),
                     p(L0 + wL - 5, R0, Z0 + hZ - 5), p(L0 + 5, R0, Z0 + hZ - 5)]
            out.append(path_el(rounded_poly_d(s_out, 2.8 * s), fill=C["cyan_dark"], stroke=C["stroke_in"], sw=0.8 * s))
            if lod == 1:
                s_in = [p(L0 + 7.5, R0, Z0 + 8.5), p(L0 + wL - 7.5, R0, Z0 + 8.5),
                        p(L0 + wL - 7.5, R0, Z0 + hZ - 7.5), p(L0 + 7.5, R0, Z0 + hZ - 7.5)]
                out.append(path_el(rounded_poly_d(s_in, 2.0 * s), fill=scr_col))
                led = p(L0 + 8, R0, Z0 + 3)
                out.append(f'  <circle cx="{led[0]:.1f}" cy="{led[1]:.1f}" r="1.7" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="0.7"/>')
            return "\n".join(out)

        # Draw bottom two first, then top-center monitor LAST so it sits proudly in front/above!
        parts.append(mini_mon(52, 20, 4, C["blue_hi"]))
        parts.append(mini_mon(18, 54, 4, C["cyan"]))
        parts.append(mini_mon(40, 43, 36, C["cyan"]))

        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px) — tight equilateral cloverleaf trio!
    if size == 24:
        return wrap_svg(24, f"""  <rect x="8" y="3.5" width="8" height="6.5" rx="1.5" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.3"/>
  <rect x="9.5" y="5" width="5" height="3.5" rx="0.6" fill="{C['cyan']}"/>
  <rect x="3.5" y="12.5" width="8" height="6.5" rx="1.5" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.3"/>
  <rect x="5" y="14" width="5" height="3.5" rx="0.6" fill="{C['blue_light']}"/>
  <rect x="12.5" y="12.5" width="8" height="6.5" rx="1.5" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.3"/>
  <rect x="14" y="14" width="5" height="3.5" rx="0.6" fill="{C['cyan']}"/>""", 3)
    return wrap_svg(16, f"""  <rect x="5" y="2.2" width="6" height="4.8" rx="1" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="2.2" y="8.5" width="5.4" height="4.8" rx="1" fill="{C['blue_light']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="8.4" y="8.5" width="5.4" height="4.8" rx="1" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1"/>""", 3)


def make_audio(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=98 * s, oy=168 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, -2, 68, -2, 62, lod, pad=5, r=12 * s)]
        # Compact studio monitor cabinet
        parts.append(rounded_iso_box(p, 0, 66, 0, 60, 0, 96, 11 * s, sw_out=sw, sw_in=1.1 * s, bevel=True))
        # Large woofer cone on left-front face (centered L=34, Z=38)
        w_out = iso_left_circle_pts(p, 34, 0, 38, 22, 22)
        w_mid = iso_left_circle_pts(p, 34, 0, 38, 15, 15)
        w_cap = iso_left_circle_pts(p, 34, 0, 38, 6.5, 6.5)
        parts.append(path_el(poly_d(w_out), fill=C["anth_dark"], stroke=C["stroke"], sw=sw * 0.85))
        parts.append(path_el(poly_d(w_mid), fill=C["anth_light"], stroke=C["anth_dark"], sw=1.0 * s))
        parts.append(path_el(poly_d(w_cap), fill=C["anth_dark"], stroke=C["stroke_in"], sw=0.9 * s))
        # Tweeter dome above woofer (L=34, Z=75)
        t_out = iso_left_circle_pts(p, 34, 0, 75, 10, 10)
        t_in  = iso_left_circle_pts(p, 34, 0, 75, 4.5, 4.5)
        parts.append(path_el(poly_d(t_out), fill=C["anth_mid"], stroke=C["stroke"], sw=sw * 0.7))
        parts.append(path_el(poly_d(t_in), fill=C["anth_dark"]))
        # Green power LED at bottom-right of front bezel
        led = p(14, 0, 12)
        parts.append(f'  <circle cx="{led[0]:.2f}" cy="{led[1]:.2f}" r="{2.5*s:.2f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{0.9*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="5" y="2.5" width="14" height="19" rx="2.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <circle cx="12" cy="7.5" r="2.2" fill="{C['anth_dark']}"/>
  <circle cx="12" cy="15" r="4.2" fill="{C['anth_dark']}" stroke="{C['anth_light']}" stroke-width="1"/>
  <circle cx="12" cy="15" r="1.4" fill="{C['plat_dark']}"/>""", 3)
    return wrap_svg(16, f"""  <rect x="3.5" y="1.5" width="9" height="13" rx="1.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <circle cx="8" cy="5" r="1.3" fill="{C['anth_dark']}"/>
  <circle cx="8" cy="10.2" r="2.6" fill="{C['anth_dark']}"/>""", 3)


def make_security(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=94 * s, oy=168 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, 0, 62, 0, 34, lod, pad=5, r=10 * s)]

        # 1. Tall, softly rounded platinum padlock body first
        parts.append(rounded_iso_box(p, 0, 62, 0, 34, 0, 68, 10 * s, sw_out=sw, sw_in=1.0 * s, bevel=True))

        # 2. Collar sockets on top face at exact shackle leg centers (L=14 & L=48, R=17, Z=68.2)
        for Ls in (14, 48):
            sock = iso_ellipse_pts(p, Ls, 17, 68.2, 6.8, 5.6, n=20)
            parts.append(path_el(poly_d(sock), fill=C["plat_dark"], stroke=C["stroke_in"], sw=1.0 * s))

        # 3. Metallic U-shackle arch rising directly OUT of those exact collar sockets (L=14 and L=48, R=17)!
        # Outer radius = 21.5 (legs span 14-4.5=9.5..14+4.5=18.5 and 48-4.5=43.5..48+4.5=52.5 -> center L=31, mid-r=17, half-w=4.5)
        def arch_pts(r_arch, r_offset_R):
            pts = [p(31 + r_arch, 17 + r_offset_R, 68.2)]
            for i in range(21):
                ang = math.pi * i / 20.0
                pts.append(p(31 + r_arch * math.cos(ang), 17 + r_offset_R, 92 + (r_arch + 4) * math.sin(ang)))
            pts.append(p(31 - r_arch, 17 + r_offset_R, 68.2))
            return pts

        outer_b = arch_pts(21.5, 3.2)
        inner_b = list(reversed(arch_pts(12.5, 3.2)))
        outer_f = arch_pts(21.5, -2.2)
        inner_f = list(reversed(arch_pts(12.5, -2.2)))
        parts.append(path_el(poly_d(outer_b + inner_b), fill="url(#platRight)", stroke=C["stroke"], sw=sw))
        parts.append(path_el(poly_d(outer_f + inner_f), fill="url(#platTop)", stroke=C["stroke"], sw=sw))
        if lod == 1:
            hi_arc = arch_pts(17.0, -2.2)[3:18]
            parts.append(path_el(open_path_d(hi_arc), fill="none", stroke=C["white"], sw=2.2 * s, opacity=0.72))

        # 4. Crisp recessed keyhole centered on left-front face (L=31, Z=36)
        kh_top = iso_left_circle_pts(p, 31, 0, 42, 6.2, 6.2, n=20)
        kh_bot = [p(34.5, 0, 39), p(27.5, 0, 39), p(26, 0, 21), p(36, 0, 21)]
        if lod == 1:
            kh_hi = iso_left_circle_pts(p, 30, 0, 41, 6.8, 6.8, n=20)
            parts.append(path_el(poly_d(kh_hi), fill=C["white"], opacity=0.45))
        parts.append(path_el(poly_d(kh_top), fill=C["anth_dark"]))
        parts.append(path_el(rounded_poly_d(kh_bot, 1.8 * s), fill=C["anth_dark"]))
        if lod == 1:
            for (Lr, Zr) in [(9, 10), (53, 10), (9, 57), (53, 57)]:
                rv = p(Lr, 0, Zr)
                parts.append(f'  <circle cx="{rv[0]:.2f}" cy="{rv[1]:.2f}" r="2.0" fill="{C["plat_dark"]}" stroke="{C["stroke_in"]}" stroke-width="0.8"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <path d="M 8 10.5 L 8 7 A 4 4 0 0 1 16 7 L 16 10.5" fill="none" stroke="{C['stroke']}" stroke-width="2.2" stroke-linecap="round"/>
  <rect x="4.5" y="10" width="15" height="11" rx="2.5" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <circle cx="12" cy="14.5" r="1.6" fill="{C['anth_dark']}"/><rect x="11.2" y="15.2" width="1.6" height="3" rx="0.6" fill="{C['anth_dark']}"/>""", 3)
    return wrap_svg(16, f"""  <path d="M 5.5 7 L 5.5 4.8 A 2.5 2.5 0 0 1 10.5 4.8 L 10.5 7" fill="none" stroke="{C['stroke']}" stroke-width="1.5"/>
  <rect x="3" y="6.8" width="10" height="7.5" rx="1.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <circle cx="8" cy="10.2" r="1.2" fill="{C['anth_dark']}"/>""", 3)


def make_package(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=96 * s, oy=168 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, -2, 76, -2, 76, lod, pad=5, r=12 * s)]
        # Cream/cardboard rounded package box
        parts.append(rounded_iso_box(p, 0, 74, 0, 74, 0, 76, 10 * s,
                                     f_top="url(#creamTop)", f_left="url(#creamLeft)", f_right="url(#creamRight)",
                                     sw_out=sw, sw_in=1.0 * s, bevel=True))
        # Coral-red (#C46D6D) security tape sealing top & down front-left
        tape_top = [p(0, 29, 76.2), p(74, 29, 76.2), p(74, 45, 76.2), p(0, 45, 76.2)]
        tape_r   = [p(0, 29, 44), p(0, 45, 44), p(0, 45, 76), p(0, 29, 76)]
        parts.append(path_el(poly_d(tape_top), fill=C["coral"], stroke=C["coral_dark"], sw=1.0 * s))
        parts.append(path_el(poly_d(tape_r), fill=C["coral_dark"], opacity=0.92))
        # Subtle white shipping label + cube mark on left-front face
        lbl = [p(14, 0, 22), p(56, 0, 22), p(56, 0, 54), p(14, 0, 54)]
        parts.append(path_el(rounded_poly_d(lbl, 3 * s), fill=C["cream_light"], stroke=C["cream_dark"], sw=1.0 * s))
        if lod == 1:
            for z in (44, 36, 29):
                parts.append(line_el(p(20, 0, z), p(48, 0, z), C["plat_dark"], 2.0, 0.8))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="3.5" y="4" width="17" height="16" rx="2.4" fill="{C['cream_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="9.5" y="4.5" width="5" height="6" fill="{C['coral']}"/>
  <line x1="4" y1="10.5" x2="20" y2="10.5" stroke="{C['cream_dark']}" stroke-width="1.2"/>""", 3)
    return wrap_svg(16, f"""  <rect x="2" y="2.5" width="12" height="11" rx="1.6" fill="{C['cream_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="6.5" y="3" width="3" height="4.5" fill="{C['coral']}"/>""", 3)


def draw_iso_gear(p, Lc, Rc, Z0, Z1, r_outer, r_root, r_hole, n_teeth, f_top, f_side, sw, s, phase=0.0):
    """Draw a true 3D extruded isometric gear lying horizontally from Z0 to Z1."""
    def gear_ring(Z):
        pts = []
        step = 2.0 * math.pi / n_teeth
        for i in range(n_teeth):
            a0 = phase + i * step
            # 4 points per tooth (root -> tip -> tip -> root)
            pts.append(p(Lc + r_root  * math.cos(a0),               Rc + r_root  * math.sin(a0),               Z))
            pts.append(p(Lc + r_outer * math.cos(a0 + step * 0.16), Rc + r_outer * math.sin(a0 + step * 0.16), Z))
            pts.append(p(Lc + r_outer * math.cos(a0 + step * 0.44), Rc + r_outer * math.sin(a0 + step * 0.44), Z))
            pts.append(p(Lc + r_root  * math.cos(a0 + step * 0.60), Rc + r_root  * math.sin(a0 + step * 0.60), Z))
        return pts

    bot_ring = gear_ring(Z0)
    top_ring = gear_ring(Z1)
    elems = []
    # Extruded side wall (draw bottom ring shifted + connecting quads for every segment)
    n = len(top_ring)
    for i in range(n):
        j = (i + 1) % n
        quad = [bot_ring[i], bot_ring[j], top_ring[j], top_ring[i]]
        elems.append(path_el(poly_d(quad), fill=f_side, stroke=C["stroke"], sw=sw * 0.55))
    # Clean bottom outline shadow & crisp top gear face
    elems.append(path_el(rounded_poly_d(top_ring, 2.0 * s), fill=f_top, stroke=C["stroke"], sw=sw))
    # Recessed inner hub ring + center shaft hole
    hub = iso_ellipse_pts(p, Lc, Rc, Z1 + 0.1, r_root * 0.66, r_root * 0.66, n=28)
    hole = iso_ellipse_pts(p, Lc, Rc, Z1 + 0.2, r_hole, r_hole, n=24)
    elems.append(path_el(poly_d(hub), fill="none", stroke=C["stroke_in"], sw=1.0 * s, opacity=0.75))
    elems.append(path_el(poly_d(hole), fill=C["anth_light"], stroke=C["stroke"], sw=sw * 0.75))
    return "\n".join(elems)


def draw_upright_gear(p, Lc, R_front, R_back, Zc, r_outer, r_root, r_hole, n_teeth, f_front, f_side, sw, s, phase=0.0):
    """Draw a vertical upright 3D isometric gear (standing vertically in the left-front plane, extruded backward along R)."""
    def ring(R):
        pts = []
        step = 2.0 * math.pi / n_teeth
        for i in range(n_teeth):
            a0 = phase + i * step
            pts.append(p(Lc + r_root  * math.cos(a0),               R, Zc + r_root  * math.sin(a0)))
            pts.append(p(Lc + r_outer * math.cos(a0 + step * 0.16), R, Zc + r_outer * math.sin(a0 + step * 0.16)))
            pts.append(p(Lc + r_outer * math.cos(a0 + step * 0.44), R, Zc + r_outer * math.sin(a0 + step * 0.44)))
            pts.append(p(Lc + r_root  * math.cos(a0 + step * 0.60), R, Zc + r_root  * math.sin(a0 + step * 0.60)))
        return pts

    back_ring  = ring(R_back)
    front_ring = ring(R_front)
    elems = []
    # Back extrusion thickness
    elems.append(path_el(rounded_poly_d(back_ring, 2.0 * s), fill=f_side, stroke=C["stroke"], sw=sw * 0.85))
    n = len(front_ring)
    for i in range(n):
        j = (i + 1) % n
        quad = [back_ring[i], back_ring[j], front_ring[j], front_ring[i]]
        elems.append(path_el(poly_d(quad), fill=f_side, stroke=C["stroke"], sw=sw * 0.5))
    # Crisp front vertical gear face
    elems.append(path_el(rounded_poly_d(front_ring, 2.2 * s), fill=f_front, stroke=C["stroke"], sw=sw))
    # Inner recessed hub ring + central shaft hole
    hub  = iso_left_circle_pts(p, Lc, R_front, Zc, r_root * 0.64, r_root * 0.64, n=28)
    hole = iso_left_circle_pts(p, Lc, R_front, Zc, r_hole, r_hole, n=24)
    elems.append(path_el(poly_d(hub),  fill="none", stroke=C["stroke_in"], sw=1.1 * s, opacity=0.75))
    elems.append(path_el(poly_d(hole), fill=C["anth_light"], stroke=C["stroke"], sw=sw * 0.78))
    return "\n".join(elems)


def make_app_tile(kind, lod, size):
    """app (upright vertical gearbox 3D gears), app_web (isometric globe + cursor),
    bundle (packaged app box with gear emblem), framework (stacked metallic discs)."""
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []

        if kind == "app":
            # Upright vertical interlocking 3D gears stacked front-to-back like inside a gearbox!
            p = iso_projector(ox=94 * s, oy=160 * s, scale=s)
            # Ground shadow beneath both upright gears
            sh = iso_ellipse_pts(p, 26, 20, -2, 48, 22, n=32)
            parts.append(path_el(poly_d(sh), fill=C["anth_dark"], opacity=(0.16 if lod == 1 else 0.11),
                                 extra=(' filter="url(#softShadow)"' if lod == 1 else "")))
            # Back larger platinum vertical gear (R = 26..40, centered L=36, Z=66)
            parts.append(draw_upright_gear(p, 38, 24, 39, 64, 42, 33, 13, 8,
                                           "url(#platLeft)", "url(#platRight)", sw, s, phase=0.2))
            # Front smaller lavender-blue vertical gear (R = 2..15, centered L=16, Z=36)
            parts.append(draw_upright_gear(p, 14, 2, 16, 40, 30, 22, 9, 7,
                                           "url(#blueFront)", "url(#blueSpine)", sw, s, phase=0.55))
            return wrap_svg(size, "\n".join(parts), lod)

        if kind == "app_web":
            # Volumetric isometric Earth globe + crisp floating mouse cursor arrow!
            cx, cy = 92 * s, 96 * s
            R = 58 * s
            # Ground shadow ellipse
            parts.append(f'  <ellipse cx="{96*s:.1f}" cy="{162*s:.1f}" rx="{48*s:.1f}" ry="{16*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.16 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')
            # Sphere radial gradient (classic Platinum cyan/teal globe)
            parts.append(f"""  <defs>
    <radialGradient id="globeGrad_{size}" cx="35%" cy="30%" r="70%">
      <stop offset="0%" stop-color="#D4EFEF"/>
      <stop offset="45%" stop-color="#87B3B3"/>
      <stop offset="100%" stop-color="#4D7878"/>
    </radialGradient>
    <clipPath id="globeClip_{size}"><circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}"/></clipPath>
  </defs>""")
            parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="url(#globeGrad_{size})"/>')
            parts.append(f'  <g clip-path="url(#globeClip_{size})">')
            # Soft stylized continent shapes (warm cream/platinum landmasses)
            land1 = [(cx-42*s, cy-22*s), (cx-14*s, cy-36*s), (cx+4*s, cy-18*s), (cx-8*s, cy+4*s), (cx-34*s, cy+10*s)]
            land2 = [(cx+12*s, cy-28*s), (cx+48*s, cy-16*s), (cx+44*s, cy+22*s), (cx+18*s, cy+16*s), (cx+10*s, cy-4*s)]
            land3 = [(cx-24*s, cy+24*s), (cx+6*s, cy+26*s), (cx-4*s, cy+50*s), (cx-28*s, cy+42*s)]
            for ld in (land1, land2, land3):
                parts.append(path_el(rounded_poly_d(ld, 10 * s), fill=C["plat_hi"], opacity=0.45))
            # Isometric latitude & longitude grid arcs
            for rx_f in (0.36, 0.72):
                parts.append(f'  <ellipse cx="{cx:.1f}" cy="{cy:.1f}" rx="{R*rx_f:.1f}" ry="{R:.1f}" fill="none" stroke="{C["white"]}" stroke-width="{1.3*s:.2f}" opacity="0.55" transform="rotate(-18 {cx:.1f} {cy:.1f})"/>')
            for dy_f in (-0.42, 0.0, 0.42):
                parts.append(f'  <ellipse cx="{cx:.1f}" cy="{cy+R*dy_f:.1f}" rx="{R*0.98:.1f}" ry="{R*0.24:.1f}" fill="none" stroke="{C["white"]}" stroke-width="{1.3*s:.2f}" opacity="0.55" transform="rotate(-18 {cx:.1f} {cy:.1f})"/>')
            parts.append('  </g>')
            # Crisp globe outer stroke
            parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="none" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')

            # Classic bold 3D mouse cursor arrow hovering over bottom-right of globe!
            cur_sh = [(115*s, 95*s), (115*s, 151*s), (129*s, 138*s), (140*s, 158*s), (150*s, 153*s), (139*s, 133*s), (156*s, 132*s)]
            cur_fg = [(111*s, 91*s), (111*s, 147*s), (125*s, 134*s), (136*s, 154*s), (146*s, 149*s), (135*s, 129*s), (152*s, 128*s)]
            parts.append(path_el(rounded_poly_d(cur_sh, 2.2 * s), fill=C["anth_dark"], opacity=0.28))
            parts.append(path_el(rounded_poly_d(cur_fg, 2.2 * s), fill=C["white"], stroke=C["anth_dark"], sw=sw * 1.15))
            return wrap_svg(size, "\n".join(parts), lod)

        if kind == "bundle":
            # Packaged Application: sleek platinum/cream box sealed with lavender-blue band + 3D gear badge on top!
            p = iso_projector(ox=96 * s, oy=168 * s, scale=s)
            parts.append(soft_shadow(p, -2, 78, -2, 78, lod, pad=5, r=12 * s))
            parts.append(rounded_iso_box(p, 0, 76, 0, 76, 0, 62, 10 * s,
                                         f_top="url(#platTop)", f_left="url(#platLeft)", f_right="url(#platRight)",
                                         sw_out=sw, sw_in=1.0 * s, bevel=True))
            # Lavender-blue package ribbon band wrapping left-front -> top -> right-side
            b_left = [p(30, 0, 1), p(46, 0, 1), p(46, 0, 62), p(30, 0, 62)]
            b_top  = [p(30, 0, 62.2), p(46, 0, 62.2), p(46, 76, 62.2), p(30, 76, 62.2)]
            b_r    = [p(0, 30, 1), p(0, 46, 1), p(0, 46, 62), p(0, 30, 62)]
            b_top2 = [p(0, 30, 62.2), p(76, 30, 62.2), p(76, 46, 62.2), p(0, 46, 62.2)]
            parts.append(path_el(poly_d(b_left), fill="url(#blueFront)", stroke=C["blue_dark"], sw=0.9 * s))
            parts.append(path_el(poly_d(b_r),    fill="url(#blueSpine)", stroke=C["blue_dark"], sw=0.9 * s))
            parts.append(path_el(poly_d(b_top),  fill="url(#blueBack)",  stroke=C["blue_dark"], sw=0.9 * s))
            parts.append(path_el(poly_d(b_top2), fill="url(#blueBack)",  stroke=C["blue_dark"], sw=0.9 * s))
            # Raised compact platinum app gear seated on top of the package!
            parts.append(draw_iso_gear(p, 38, 38, 62, 74, 24, 18, 7, 6,
                                       "url(#creamPage)", "url(#platDark)" if False else "url(#platRight)", sw * 0.85, s, phase=0.25))
            return wrap_svg(size, "\n".join(parts), lod)

        if kind == "framework":
            # Stacked cylindrical metallic discs (3 precision platinum discs with cyan separator rings!)
            p = iso_projector(ox=96 * s, oy=164 * s, scale=s)
            Lc, Rc = 34.0, 34.0
            rad = 44.0

            def cyl_pt(r, Z, ang):
                return p(Lc + r * math.cos(ang), Rc + r * math.sin(ang), Z)

            def front_arc(r, Z, n=32, reverse=False):
                a0, a1 = -math.pi / 4.0, -5.0 * math.pi / 4.0
                pts = [cyl_pt(r, Z, a0 + (a1 - a0) * i / n) for i in range(n + 1)]
                return list(reversed(pts)) if reverse else pts

            sh = iso_ellipse_pts(p, Lc, Rc, -1, rad + 5, rad + 5, n=36)
            parts.append(path_el(poly_d(sh), fill=C["anth_dark"], opacity=(0.16 if lod == 1 else 0.12),
                                 extra=(' filter="url(#softShadow)"' if lod == 1 else "")))

            # Draw 3 stacked discs bottom-to-top with narrow cyan core spacers
            for idx, z0 in enumerate((0, 28, 56)):
                z1 = z0 + 18
                side = front_arc(rad, z0, n=32, reverse=False) + front_arc(rad, z1, n=32, reverse=True)
                top  = iso_ellipse_pts(p, Lc, Rc, z1, rad, rad, n=48)
                parts.append(path_el(poly_d(side), fill="url(#cylBody)", stroke=C["stroke"], sw=sw))
                parts.append(path_el(poly_d(top),  fill="url(#platTop)", stroke=C["stroke"], sw=sw))
                # Cyan spacer ring between discs
                if idx < 2:
                    sp = front_arc(rad - 6, z1, n=28, reverse=False) + front_arc(rad - 6, z1 + 10, n=28, reverse=True)
                    parts.append(path_el(poly_d(sp), fill=C["cyan"], stroke=C["cyan_dark"], sw=sw * 0.75))

            # Center machined spindle ring on top disc
            ring = iso_ellipse_pts(p, Lc, Rc, 74.2, 22, 22, n=32)
            core = iso_ellipse_pts(p, Lc, Rc, 74.3, 9, 9, n=24)
            parts.append(path_el(poly_d(ring), fill="url(#platRecess)", stroke=C["stroke_in"], sw=1.1 * s))
            parts.append(path_el(poly_d(core), fill=C["cyan"], stroke=C["cyan_dark"], sw=1.1 * s))
            return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px) — distinct unmistakable silhouettes for each!
    if kind == "app":
        if size == 24:
            return wrap_svg(24, f"""  <circle cx="12" cy="12" r="7.5" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.5" stroke-dasharray="3.2 2.7"/>
  <circle cx="12" cy="12" r="5.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.3"/>
  <circle cx="12" cy="12" r="2.2" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1.1"/>""", 3)
        return wrap_svg(16, f"""  <circle cx="8" cy="8" r="5.2" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.5" stroke-dasharray="2.2 1.9"/>
  <circle cx="8" cy="8" r="3.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <circle cx="8" cy="8" r="1.4" fill="{C['blue_mid']}"/>""", 3)

    if kind == "app_web":
        if size == 24:
            return wrap_svg(24, f"""  <circle cx="11" cy="11" r="7.5" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <ellipse cx="11" cy="11" rx="3.4" ry="7.5" fill="none" stroke="{C['white']}" stroke-width="1.1" opacity="0.8"/>
  <line x1="3.8" y1="11" x2="18.2" y2="11" stroke="{C['white']}" stroke-width="1.1" opacity="0.8"/>
  <polygon points="13.5,12 13.5,20.5 16,18.2 17.8,21.2 19.5,20.2 17.6,17.2 20.5,17" fill="{C['white']}" stroke="{C['anth_dark']}" stroke-width="1.2" stroke-linejoin="round"/>""", 3)
        return wrap_svg(16, f"""  <circle cx="7.5" cy="7.5" r="5.2" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="2.5" y1="7.5" x2="12.5" y2="7.5" stroke="{C['white']}" stroke-width="0.9"/>
  <polygon points="9,8.5 9,14.5 11,13 13.8,13" fill="{C['white']}" stroke="{C['anth_dark']}" stroke-width="0.9" stroke-linejoin="round"/>""", 3)

    if kind == "bundle":
        if size == 24:
            return wrap_svg(24, f"""  <rect x="3.5" y="4" width="17" height="16" rx="2.5" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="9.8" y="4.5" width="4.4" height="15" fill="{C['blue_mid']}"/>
  <circle cx="12" cy="12" r="3.2" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.2"/>""", 3)
        return wrap_svg(16, f"""  <rect x="2" y="2.5" width="12" height="11" rx="1.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="6.5" y="3" width="3" height="10" fill="{C['blue_mid']}"/>
  <circle cx="8" cy="8" r="2" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="0.9"/>""", 3)

    # framework flat (stacked discs)
    if size == 24:
        return wrap_svg(24, f"""  <ellipse cx="12" cy="17.5" rx="7.5" ry="2.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.3"/>
  <ellipse cx="12" cy="12" rx="7.5" ry="2.8" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1.3"/>
  <ellipse cx="12" cy="6.5" rx="7.5" ry="2.8" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.3"/>""", 3)
    return wrap_svg(16, f"""  <ellipse cx="8" cy="11.5" rx="5.5" ry="2" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <ellipse cx="8" cy="8" rx="5.5" ry="2" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="1"/>
  <ellipse cx="8" cy="4.5" rx="5.5" ry="2" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1"/>""", 3)


# =====================================================================
# 4. DOCUMENTS & FILE-TYPE BADGE TEMPLATE (5): Front-facing 2.5D Upright Page
# =====================================================================
def make_document(kind, lod, size):
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []
        # Soft ground shadow
        parts.append(f'  <ellipse cx="{96*s:.1f}" cy="{170*s:.1f}" rx="{56*s:.1f}" ry="{8*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.16 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')

        # Subtle 3D paper thickness along right/bottom edge
        thick = [(42*s, 26*s), (126*s, 26*s), (156*s, 56*s), (156*s, 166*s), (42*s, 166*s)]
        parts.append(path_el(rounded_poly_d(thick, [9*s, 3*s, 3*s, 9*s, 9*s]), fill="url(#creamRight)", stroke=C["stroke"], sw=sw))

        # Crisp upright cream/white front document sheet with top-right dog-ear fold
        front = [(38*s, 22*s), (122*s, 22*s), (152*s, 52*s), (152*s, 162*s), (38*s, 162*s)]
        parts.append(path_el(rounded_poly_d(front, [8*s, 2*s, 2*s, 8*s, 8*s]), fill="url(#creamPage)", stroke=C["stroke"], sw=sw))

        # Folded dog-ear flap + subtle drop shadow underneath fold
        if lod == 1:
            fold_sh = poly_d([(122*s, 52*s), (152*s, 52*s), (152*s, 58*s), (126*s, 58*s)])
            parts.append(path_el(fold_sh, fill=C["cream_dark"], opacity=0.45))
        fold = rounded_poly_d([(122*s, 22*s), (122*s, 52*s), (152*s, 52*s)], [2*s, 4*s, 2*s])
        parts.append(path_el(fold, fill="url(#creamTop)", stroke=C["stroke_in"], sw=sw * 0.78))

        if kind == "file_txt":
            for yy, x2 in [(68, 132), (82, 136), (96, 136), (110, 136), (124, 126), (138, 114)]:
                parts.append(line_el((54*s, yy*s), (x2*s, yy*s), C["plat_dark"], (4.2 if lod == 1 else 2.2)))
        elif kind == "unknown":
            # Crisp centered lavender question mark
            q = f'M {80*s:.1f} {78*s:.1f} C {80*s:.1f} {62*s:.1f}, {112*s:.1f} {62*s:.1f}, {112*s:.1f} {79*s:.1f} C {112*s:.1f} {92*s:.1f}, {96*s:.1f} {93*s:.1f}, {96*s:.1f} {108*s:.1f}'
            parts.append(path_el(q, fill="none", stroke=C["blue_mid"], sw=(7.5 if lod == 1 else 3.6)))
            parts.append(f'  <circle cx="{96*s:.1f}" cy="{126*s:.1f}" r="{4.5*s:.1f}" fill="{C["blue_mid"]}"/>')
        elif kind in ("file_pdf", "file_zip"):
            b_col = C["coral"] if kind == "file_pdf" else C["blue_mid"]
            b_dk  = C["coral_dark"] if kind == "file_pdf" else C["blue_dark"]
            for yy in (68, 82, 96):
                parts.append(line_el((54*s, yy*s), (134*s, yy*s), C["plat_dark"], (3.4 if lod == 1 else 1.8), 0.75))
            # Bold straight-on horizontal extension badge!
            parts.append(f'  <rect x="{50*s:.1f}" y="{112*s:.1f}" width="{90*s:.1f}" height="{34*s:.1f}" rx="{6*s:.1f}" fill="{b_col}" stroke="{b_dk}" stroke-width="{1.2*s:.2f}"/>')
            if lod == 1:
                lbl = "PDF" if kind == "file_pdf" else "ZIP"
                parts.append(f'  <text x="{95*s:.1f}" y="{130*s:.1f}" fill="#FFFFFF" font-family="Noto Sans, DejaVu Sans, sans-serif" font-weight="bold" font-size="{21*s:.1f}" text-anchor="middle" dominant-baseline="central">{lbl}</text>')

        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px)
    accent = {"file_pdf": C["coral"], "file_zip": C["blue_mid"]}.get(kind)
    if size == 24:
        extra = ""
        if kind == "file_txt":
            extra = f'<line x1="7.5" y1="10" x2="16.5" y2="10" stroke="{C["plat_dark"]}" stroke-width="1.5" stroke-linecap="round"/><line x1="7.5" y1="13.5" x2="16.5" y2="13.5" stroke="{C["plat_dark"]}" stroke-width="1.5" stroke-linecap="round"/><line x1="7.5" y1="17" x2="13.5" y2="17" stroke="{C["plat_dark"]}" stroke-width="1.5" stroke-linecap="round"/>'
        elif accent:
            extra = f'<rect x="6" y="14" width="12" height="5" rx="1.2" fill="{accent}"/>'
        elif kind == "unknown":
            extra = f'<circle cx="12" cy="14" r="2.2" fill="{C["blue_mid"]}"/>'
        return wrap_svg(24, f"""  <path d="M 5 3 L 14.5 3 L 19 7.5 L 19 20 Q 19 21 18 21 L 6 21 Q 5 21 5 20 Z" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.4" stroke-linejoin="round"/>
  <path d="M 14.5 3 L 14.5 7.5 L 19 7.5" fill="{C['cream_mid']}" stroke="{C['stroke_in']}" stroke-width="1.1" stroke-linejoin="round"/>
  {extra}""", 3)
    extra16 = f'<rect x="4" y="9.5" width="8" height="3" rx="0.8" fill="{accent}"/>' if accent else (
        f'<line x1="5" y1="7.5" x2="11" y2="7.5" stroke="{C["plat_dark"]}" stroke-width="1.2"/><line x1="5" y1="10.5" x2="9.5" y2="10.5" stroke="{C["plat_dark"]}" stroke-width="1.2"/>' if kind == "file_txt" else ""
    )
    return wrap_svg(16, f"""  <path d="M 3 1.5 L 9.5 1.5 L 13 5 L 13 14 Q 13 14.5 12.2 14.5 L 3.8 14.5 Q 3 14.5 3 14 Z" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1" stroke-linejoin="round"/>
  {extra16}""", 3)


ALL_ICONS = [
    # Folders (9)
    ("folder",       lambda l, sz: make_folder("folder", l, sz)),
    ("home",         lambda l, sz: make_folder("home", l, sz)),
    ("desktop",      lambda l, sz: make_folder("desktop", l, sz)),
    ("documents",    lambda l, sz: make_folder("documents", l, sz)),
    ("download",     lambda l, sz: make_folder("download", l, sz)),
    ("music",        lambda l, sz: make_folder("music", l, sz)),
    ("pictures",     lambda l, sz: make_folder("pictures", l, sz)),
    ("videos",       lambda l, sz: make_folder("videos", l, sz)),
    ("applications", lambda l, sz: make_folder("applications", l, sz)),
    # Storage & Trash (6)
    ("hdd",          make_hdd),
    ("nas",          make_nas),
    ("usb_hdd",      make_usb_hdd),
    ("cd_rom",       make_cd_rom),
    ("trash",        lambda l, sz: make_trash(False, l, sz)),
    ("trash_full",   lambda l, sz: make_trash(True, l, sz)),
    # System, Network, Media & Apps (10)
    ("settings",     make_settings),
    ("terminal",     make_terminal),
    ("network",      make_network),
    ("audio",        make_audio),
    ("security",     make_security),
    ("package",      make_package),
    ("app",          lambda l, sz: make_app_tile("app", l, sz)),
    ("app_web",      lambda l, sz: make_app_tile("app_web", l, sz)),
    ("bundle",       lambda l, sz: make_app_tile("bundle", l, sz)),
    ("framework",    lambda l, sz: make_app_tile("framework", l, sz)),
    # Documents & Sample Badges (5)
    ("file",         lambda l, sz: make_document("file", l, sz)),
    ("unknown",      lambda l, sz: make_document("unknown", l, sz)),
    ("file_txt",     lambda l, sz: make_document("file_txt", l, sz)),
    ("file_pdf",     lambda l, sz: make_document("file_pdf", l, sz)),
    ("file_zip",     lambda l, sz: make_document("file_zip", l, sz)),
]


def main():
    for d in ("svg/lod1", "svg/lod2", "svg/lod3_24", "svg/lod3_16"):
        os.makedirs(os.path.join(SCRIPT_DIR, d), exist_ok=True)
    for name, fn in ALL_ICONS:
        with open(os.path.join(SCRIPT_DIR, "svg/lod1", f"{name}.svg"), "w") as f:
            f.write(fn(1, 192))
        with open(os.path.join(SCRIPT_DIR, "svg/lod2", f"{name}.svg"), "w") as f:
            f.write(fn(2, 48))
        with open(os.path.join(SCRIPT_DIR, "svg/lod3_24", f"{name}.svg"), "w") as f:
            f.write(fn(3, 24))
        with open(os.path.join(SCRIPT_DIR, "svg/lod3_16", f"{name}.svg"), "w") as f:
            f.write(fn(3, 16))
    print(f"Generated {len(ALL_ICONS) * 4} SVGs for {len(ALL_ICONS)} Punta OS core icons.")


if __name__ == "__main__":
    main()
