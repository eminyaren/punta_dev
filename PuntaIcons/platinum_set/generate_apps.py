#!/usr/bin/env python3
"""
Platinum Neo-Classic v3.1 — 7 Built-in Punta OS Application Icons (3 LODs -> 6 sizes)
  1. app_player       (PuntaPlayer — Medya Oynatıcı)
  2. app_calendar     (PuntaCalendar — Takvim)
  3. app_notes        (PuntaNotes — Text Editör)
  4. app_preview      (PuntaPreview — Resim Gösterici)
  5. app_archive      (PuntaArchive — Arşivleme Aracı)
  6. app_software     (PuntaSoftware — Yazılım Merkezi)
  7. app_disk_utility (PuntaDiskUtility — Disk İzlencesi)
"""

import math
import os
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
from primitives import (
    C, iso_projector, rounded_poly_d, poly_d, open_path_d,
    path_el, line_el, iso_ellipse_pts, wrap_svg, rounded_iso_box, soft_shadow,
)


# =====================================================================
# 1. MEDYA OYNATICI (app_player — Front-facing 2.5D Platinum Media Deck)
# =====================================================================
def make_player(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []
        # Ground shadow
        parts.append(f'  <ellipse cx="{96*s:.1f}" cy="{168*s:.1f}" rx="{74*s:.1f}" ry="{8.5*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.17 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')
        # Subtle 3D bottom bezel depth
        parts.append(f'  <rect x="{20*s:.1f}" y="{40*s:.1f}" width="{152*s:.1f}" height="{122*s:.1f}" rx="{14*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Main front-facing Platinum media player body
        parts.append(f'  <rect x="{20*s:.1f}" y="{32*s:.1f}" width="{152*s:.1f}" height="{122*s:.1f}" rx="{13*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        if lod == 1:
            parts.append(line_el((32*s, 35.5*s), (160*s, 35.5*s), C["white"], 2.0, 0.72))
        # Recessed glossy dark widescreen media viewport
        parts.append(f'  <rect x="{32*s:.1f}" y="{44*s:.1f}" width="{128*s:.1f}" height="{78*s:.1f}" rx="{8*s:.1f}" fill="url(#crtGlass)" stroke="{C["stroke"]}" stroke-width="{1.5*s:.2f}"/>')
        if lod == 1:
            # Subtle top-left glass reflection
            parts.append(path_el(poly_d([(34*s, 46*s), (158*s, 46*s), (158*s, 68*s), (34*s, 84*s)]), fill=C["white"], opacity=0.06))
        # Bold glowing cyan/white Play triangle centered in screen
        play = [(82*s, 63*s), (120*s, 83*s), (82*s, 103*s)]
        parts.append(path_el(rounded_poly_d(play, 4.0 * s), fill=C["cyan"], stroke=C["white"], sw=(1.8 if lod == 1 else 1.0)))
        # Bottom transport scrub bar + coral active progress + round knob + green LED
        parts.append(line_el((38*s, 138*s), (138*s, 138*s), C["plat_dark"], 5.2 * s))
        parts.append(line_el((38*s, 138*s), (92*s, 138*s), C["coral"], 5.2 * s))
        parts.append(f'  <circle cx="{92*s:.1f}" cy="{138*s:.1f}" r="{6.2*s:.1f}" fill="{C["cream_light"]}" stroke="{C["stroke"]}" stroke-width="{1.6*s:.2f}"/>')
        parts.append(f'  <circle cx="{152*s:.1f}" cy="{138*s:.1f}" r="{3.6*s:.1f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{1.1*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="4" width="19" height="16" rx="2.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="4.5" y="5.8" width="15" height="9.6" rx="1.4" fill="{C['anth_dark']}"/>
  <polygon points="10,8 15.5,10.6 10,13.2" fill="{C['cyan']}"/>
  <line x1="5" y1="17.6" x2="19" y2="17.6" stroke="{C['plat_dark']}" stroke-width="1.6" stroke-linecap="round"/>
  <line x1="5" y1="17.6" x2="12" y2="17.6" stroke="{C['coral']}" stroke-width="1.6" stroke-linecap="round"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="2.5" width="13" height="11" rx="1.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="3" y="4" width="10" height="8" rx="1" fill="{C['anth_dark']}"/>
  <polygon points="6.5,5.8 10.8,8 6.5,10.2" fill="{C['cyan']}"/>""", 3)


# =====================================================================
# 2. TAKVİM (app_calendar — PuntaCalendar)
# =====================================================================
def make_calendar(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []
        # Ground shadow
        parts.append(f'  <ellipse cx="{96*s:.1f}" cy="{170*s:.1f}" rx="{64*s:.1f}" ry="{8.5*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.17 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')
        # Stacked paper thickness at bottom
        parts.append(f'  <rect x="{28*s:.1f}" y="{42*s:.1f}" width="{136*s:.1f}" height="{126*s:.1f}" rx="{14*s:.1f}" fill="url(#creamRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Main front calendar sheet
        parts.append(f'  <rect x="{28*s:.1f}" y="{34*s:.1f}" width="{136*s:.1f}" height="{124*s:.1f}" rx="{13*s:.1f}" fill="url(#creamPage)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Coral-red top month header band
        hdr_d = (f"M {28*s:.1f} {47*s:.1f} Q {28*s:.1f} {34*s:.1f} {41*s:.1f} {34*s:.1f} "
                 f"L {151*s:.1f} {34*s:.1f} Q {164*s:.1f} {34*s:.1f} {164*s:.1f} {47*s:.1f} "
                 f"L {164*s:.1f} {72*s:.1f} L {28*s:.1f} {72*s:.1f} Z")
        parts.append(path_el(hdr_d, fill=C["coral"], stroke=C["stroke"], sw=sw))
        if lod == 1:
            parts.append(line_el((38*s, 37.5*s), (154*s, 37.5*s), C["white"], 1.8, 0.35))
        # Twin metallic binding rings at top
        for rx in (58, 134):
            parts.append(f'  <circle cx="{rx*s:.1f}" cy="{46*s:.1f}" r="{5.5*s:.1f}" fill="{C["coral_dark"]}"/>')
            parts.append(f'  <rect x="{(rx-4.5)*s:.1f}" y="{20*s:.1f}" width="{9*s:.1f}" height="{28*s:.1f}" rx="{4.5*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw*0.9:.2f}"/>')
        # Bold crisp date numeral "17" centered on page
        parts.append(f'  <text x="{96*s:.1f}" y="{119*s:.1f}" fill="{C["anth_mid"]}" font-family="Noto Sans, DejaVu Sans, sans-serif" font-weight="bold" font-size="{64*s:.1f}" text-anchor="middle" dominant-baseline="central">17</text>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="3" y="4.5" width="18" height="16.5" rx="2.6" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <path d="M 3 7.1 Q 3 4.5 5.6 4.5 L 18.4 4.5 Q 21 4.5 21 7.1 L 21 9.5 L 3 9.5 Z" fill="{C['coral']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <line x1="7.5" y1="2.5" x2="7.5" y2="6" stroke="{C['stroke']}" stroke-width="2" stroke-linecap="round"/>
  <line x1="16.5" y1="2.5" x2="16.5" y2="6" stroke="{C['stroke']}" stroke-width="2" stroke-linecap="round"/>
  <rect x="7" y="12" width="3" height="2.5" rx="0.5" fill="{C['anth_mid']}"/><rect x="12" y="12" width="5" height="2.5" rx="0.5" fill="{C['anth_mid']}"/>
  <rect x="7" y="16" width="5" height="2.5" rx="0.5" fill="{C['plat_dark']}"/><rect x="14" y="16" width="3" height="2.5" rx="0.5" fill="{C['coral']}"/>""", 3)
    return wrap_svg(16, f"""  <rect x="2" y="3" width="12" height="11" rx="1.8" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="2" y="3" width="12" height="3.5" rx="1" fill="{C['coral']}" stroke="{C['stroke']}" stroke-width="0.9"/>
  <rect x="4.5" y="8.5" width="3" height="2" fill="{C['anth_mid']}"/><rect x="8.8" y="8.5" width="2.8" height="2" fill="{C['anth_mid']}"/>""", 3)


# =====================================================================
# 3. TEXT EDİTÖR (app_notes — PuntaNotes)
# =====================================================================
def make_notes(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []
        parts.append(f'  <ellipse cx="{92*s:.1f}" cy="{170*s:.1f}" rx="{58*s:.1f}" ry="{8.5*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.16 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')
        # Classic ruled notepad sheet (front-facing 2.5D)
        thick = [(34*s, 28*s), (144*s, 28*s), (144*s, 166*s), (34*s, 166*s)]
        front = [(30*s, 24*s), (140*s, 24*s), (140*s, 162*s), (30*s, 162*s)]
        parts.append(path_el(rounded_poly_d(thick, 9*s), fill="url(#creamRight)", stroke=C["stroke"], sw=sw))
        parts.append(path_el(rounded_poly_d(front, 8*s), fill="url(#creamPage)", stroke=C["stroke"], sw=sw))
        # Subtle warm header strip + red margin rule + horizontal ruled lines
        hdr = f"M {30*s:.1f} {32*s:.1f} Q {30*s:.1f} {24*s:.1f} {38*s:.1f} {24*s:.1f} L {132*s:.1f} {24*s:.1f} Q {140*s:.1f} {24*s:.1f} {140*s:.1f} {32*s:.1f} L {140*s:.1f} {42*s:.1f} L {30*s:.1f} {42*s:.1f} Z"
        parts.append(path_el(hdr, fill=C["plat_mid"], stroke=C["stroke"], sw=sw * 0.85))
        if lod == 1:
            parts.append(line_el((48*s, 42*s), (48*s, 160*s), C["coral"], 1.5, 0.45))
        for yy in (62, 80, 98, 116, 134):
            parts.append(line_el((42*s, yy*s), (126*s, yy*s), C["plat_dark"], (2.6 if lod == 1 else 1.5), 0.72))

        # Diagonal drafting pencil resting across bottom-right (warm ochre body, coral eraser, silver ferrule, graphite tip)
        # Pencil axis from (158, 56) down-left to (92, 146)
        def p_rot(u, v):
            # u along pencil from tip (0) to eraser (108), v perpendicular half-width
            ang = math.radians(-52.0)
            ca, sa = math.cos(ang), math.sin(ang)
            return ((92 + u * ca - v * sa) * s, (146 + u * sa + v * ca) * s)

        # Soft drop shadow under pencil
        sh_p = [p_rot(0, 4), p_rot(106, 12), p_rot(106, -4), p_rot(0, 4)]
        parts.append(path_el(poly_d(sh_p), fill=C["anth_dark"], opacity=0.18))
        # Wood cone + graphite tip
        cone = [p_rot(0, 0), p_rot(22, -9), p_rot(22, 9)]
        lead = [p_rot(0, 0), p_rot(8, -3.3), p_rot(8, 3.3)]
        parts.append(path_el(poly_d(cone), fill=C["cream_mid"], stroke=C["stroke"], sw=sw * 0.85))
        parts.append(path_el(poly_d(lead), fill=C["anth_dark"]))
        # Ochre/gold pencil barrel
        barrel = [p_rot(22, -9), p_rot(88, -9), p_rot(88, 9), p_rot(22, 9)]
        parts.append(path_el(poly_d(barrel), fill="#D9A85B", stroke=C["stroke"], sw=sw * 0.9))
        if lod == 1:
            parts.append(line_el(p_rot(23, -3.5), p_rot(87, -3.5), "#F0CB88", 3.2, 0.7))
        # Silver ferrule + coral eraser
        ferr = [p_rot(88, -9), p_rot(98, -9), p_rot(98, 9), p_rot(88, 9)]
        eras = [p_rot(98, -9), p_rot(109, -9), p_rot(109, 9), p_rot(98, 9)]
        parts.append(path_el(poly_d(ferr), fill="url(#platTop)", stroke=C["stroke"], sw=sw * 0.85))
        parts.append(path_el(rounded_poly_d(eras, [1*s, 4*s, 4*s, 1*s]), fill=C["coral"], stroke=C["stroke"], sw=sw * 0.85))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="3.5" y="3" width="14" height="18" rx="2" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <line x1="6.5" y1="8" x2="14.5" y2="8" stroke="{C['plat_dark']}" stroke-width="1.4"/><line x1="6.5" y1="11.5" x2="13" y2="11.5" stroke="{C['plat_dark']}" stroke-width="1.4"/>
  <line x1="12" y1="18.5" x2="20" y2="8" stroke="{C['stroke']}" stroke-width="4.2" stroke-linecap="round"/>
  <line x1="12" y1="18.5" x2="20" y2="8" stroke="#D9A85B" stroke-width="2.2" stroke-linecap="round"/>""", 3)
    return wrap_svg(16, f"""  <rect x="2" y="2" width="9.5" height="12" rx="1.4" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="4" y1="5.5" x2="9.5" y2="5.5" stroke="{C['plat_dark']}" stroke-width="1.1"/>
  <line x1="8" y1="12.5" x2="14" y2="5.5" stroke="{C['stroke']}" stroke-width="3" stroke-linecap="round"/>
  <line x1="8" y1="12.5" x2="14" y2="5.5" stroke="#D9A85B" stroke-width="1.5" stroke-linecap="round"/>""", 3)


# =====================================================================
# 4. RESİM GÖSTERİCİ (app_preview — PuntaPreview)
# =====================================================================
def make_preview(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []
        parts.append(f'  <ellipse cx="{92*s:.1f}" cy="{168*s:.1f}" rx="{68*s:.1f}" ry="{8.5*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.16 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')
        # Framed Polaroid/Platinum landscape photograph (slightly tilted -3 deg for organic warmth)
        parts.append(f'  <g transform="rotate(-3 {88*s:.1f} {94*s:.1f})">')
        parts.append(f'    <rect x="{22*s:.1f}" y="{32*s:.1f}" width="{132*s:.1f}" height="{118*s:.1f}" rx="{10*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'    <rect x="{34*s:.1f}" y="{44*s:.1f}" width="{108*s:.1f}" height="{82*s:.1f}" rx="{5*s:.1f}" fill="#D6ECEC" stroke="{C["stroke_in"]}" stroke-width="{1.3*s:.2f}"/>')
        # Sun + layered mountains inside frame
        parts.append(f'    <circle cx="{116*s:.1f}" cy="{64*s:.1f}" r="{10*s:.1f}" fill="#E8BD6C"/>')
        parts.append("  " + path_el(poly_d([(35*s, 125*s), (68*s, 78*s), (96*s, 108*s), (114*s, 88*s), (141*s, 125*s)]), fill="#84A88B"))
        parts.append("  " + path_el(poly_d([(35*s, 125*s), (68*s, 78*s), (82*s, 125*s)]), fill="#688D70"))
        parts.append('  </g>')

        # Classic metallic magnifying glass (loupe) resting over bottom-right corner
        lx, ly, lr = 124 * s, 114 * s, 30 * s
        # Handle
        parts.append(line_el((144*s, 134*s), (166*s, 156*s), C["stroke"], 14.5 * s))
        parts.append(line_el((144*s, 134*s), (166*s, 156*s), C["anth_light"], 9.5 * s))
        # Outer metallic rim
        parts.append(f'  <circle cx="{lx:.1f}" cy="{ly:.1f}" r="{lr:.1f}" fill="#E6F5F7" fill-opacity="0.72" stroke="{C["stroke"]}" stroke-width="{sw*2.6:.2f}"/>')
        parts.append(f'  <circle cx="{lx:.1f}" cy="{ly:.1f}" r="{lr:.1f}" fill="none" stroke="url(#platTop)" stroke-width="{sw*1.5:.2f}"/>')
        if lod == 1:
            parts.append(f'  <path d="M {(lx-16*s):.1f} {(ly-12*s):.1f} A {20*s:.1f} {20*s:.1f} 0 0 1 {(lx+8*s):.1f} {(ly-18*s):.1f}" fill="none" stroke="{C["white"]}" stroke-width="3.2" stroke-linecap="round" opacity="0.85"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="3.5" width="16" height="14.5" rx="2.2" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.3"/>
  <rect x="4.5" y="5.5" width="12" height="9" rx="1" fill="#D6ECEC"/>
  <polygon points="4.5,14.5 8.5,9.5 11.5,12.5 13.5,10.5 16.5,14.5" fill="#6E8E74"/>
  <line x1="17.5" y1="17.5" x2="21" y2="21" stroke="{C['stroke']}" stroke-width="2.4" stroke-linecap="round"/>
  <circle cx="15" cy="15" r="4" fill="#E6F5F7" fill-opacity="0.85" stroke="{C['stroke']}" stroke-width="1.4"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="2" width="11" height="10" rx="1.5" fill="#D6ECEC" stroke="{C['stroke']}" stroke-width="1"/>
  <polygon points="2,11.5 5.5,7 8.5,10 12,11.5" fill="#6E8E74"/>
  <line x1="11.5" y1="11.5" x2="14.2" y2="14.2" stroke="{C['stroke']}" stroke-width="1.8" stroke-linecap="round"/>
  <circle cx="10" cy="10" r="2.8" fill="#E6F5F7" stroke="{C['stroke']}" stroke-width="1"/>""", 3)


# =====================================================================
# 5. ARŞİVLEME ARACI (app_archive — PuntaArchive)
# =====================================================================
def make_archive(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=96 * s, oy=168 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, -2, 78, -2, 78, lod, pad=5, r=12 * s)]
        # Rounded lavender-blue & platinum reinforced archive chest/box
        parts.append(rounded_iso_box(p, 0, 76, 0, 76, 0, 66, 10 * s,
                                     f_top="url(#blueBack)", f_left="url(#blueFront)", f_right="url(#blueSpine)",
                                     sw_out=sw, sw_in=1.0 * s, bevel=True))
        # Metallic zipper band running across top & down left-front face!
        z_top = [p(31, 0, 66.2), p(45, 0, 66.2), p(45, 76, 66.2), p(31, 76, 66.2)]
        z_fr  = [p(31, 0, 20), p(45, 0, 20), p(45, 0, 66), p(31, 0, 66)]
        parts.append(path_el(poly_d(z_top), fill="url(#platTop)", stroke=C["stroke_in"], sw=0.9 * s))
        parts.append(path_el(poly_d(z_fr),  fill="url(#platLeft)", stroke=C["stroke_in"], sw=0.9 * s))
        # Zipper teeth marks
        if lod == 1:
            for r_t in range(8, 70, 9):
                parts.append(line_el(p(34, r_t, 66.3), p(42, r_t, 66.3), C["anth_light"], 2.0, 0.85))
            for z_t in range(28, 62, 8):
                parts.append(line_el(p(34, 0, z_t), p(42, 0, z_t), C["anth_light"], 2.0, 0.85))
        # Hanging metallic zipper slider & pull tab on left-front face
        pull = [p(32, -2, 10), p(44, -2, 10), p(44, -2, 26), p(32, -2, 26)]
        parts.append(path_el(rounded_poly_d(pull, 3.5 * s), fill="url(#platTop)", stroke=C["stroke"], sw=sw * 0.9))
        hole = p(38, -2, 16)
        parts.append(f'  <circle cx="{hole[0]:.1f}" cy="{hole[1]:.1f}" r="{2.8*s:.1f}" fill="{C["blue_dark"]}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="3.5" y="4" width="17" height="16" rx="2.8" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="9.8" y="4.5" width="4.4" height="11" fill="{C['plat_hi']}" stroke="{C['stroke_in']}" stroke-width="0.9"/>
  <line x1="12" y1="5.5" x2="12" y2="14" stroke="{C['anth_light']}" stroke-width="1.8" stroke-dasharray="1.6 1.4"/>
  <rect x="9.5" y="13.5" width="5" height="4.5" rx="1.2" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.1"/>""", 3)
    return wrap_svg(16, f"""  <rect x="2" y="2.5" width="12" height="11" rx="1.8" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="8" y1="3.5" x2="8" y2="10" stroke="{C['plat_hi']}" stroke-width="2" stroke-dasharray="1.3 1.1"/>
  <rect x="6.5" y="9.5" width="3" height="3" rx="0.7" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="0.8"/>""", 3)


# =====================================================================
# 6. YAZILIM MERKEZİ (app_software — Taşıma Kutusu + Download Simgesi)
# =====================================================================
def make_software(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=96 * s, oy=168 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = [soft_shadow(p, -2, 78, -2, 78, lod, pad=5, r=12 * s)]
        # Warm cream/cardboard shipping & software delivery box (taşıma kutusu)
        parts.append(rounded_iso_box(p, 0, 76, 0, 76, 0, 74, 10 * s,
                                     f_top="url(#creamTop)", f_left="url(#creamLeft)", f_right="url(#creamRight)",
                                     sw_out=sw, sw_in=1.0 * s, bevel=True))
        # Coral-red packing tape sealing across top & folding down right side
        tape_t = [p(0, 30, 74.2), p(76, 30, 74.2), p(76, 46, 74.2), p(0, 46, 74.2)]
        tape_r = [p(0, 30, 46), p(0, 46, 46), p(0, 46, 74), p(0, 30, 74)]
        parts.append(path_el(poly_d(tape_t), fill=C["coral"], stroke=C["coral_dark"], sw=1.0 * s))
        parts.append(path_el(poly_d(tape_r), fill=C["coral_dark"], opacity=0.92))
        # Crisp white rounded badge on left-front face containing bold download arrow!
        badge = [p(12, 0, 12), p(64, 0, 12), p(64, 0, 60), p(12, 0, 60)]
        parts.append(path_el(rounded_poly_d(badge, 6 * s), fill=C["cream_light"], stroke=C["cream_dark"], sw=1.2 * s))
        arr = [
            p(33, 0, 52), p(43, 0, 52), p(43, 0, 34),
            p(53, 0, 34), p(38, 0, 19), p(23, 0, 34), p(33, 0, 34),
        ]
        parts.append(path_el(rounded_poly_d(arr, 2.0 * s), fill=C["blue_mid"], stroke=C["blue_dark"], sw=1.3 * s))
        # Subtle tray line under arrow
        parts.append(line_el(p(22, 0, 17), p(54, 0, 17), C["blue_dark"], (3.0 if lod == 1 else 1.5)))
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="3.5" y="4" width="17" height="16" rx="2.6" fill="{C['cream_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="9.8" y="4.5" width="4.4" height="4.5" fill="{C['coral']}"/>
  <path d="M 12 10.5 L 12 16.5 M 9.2 14 L 12 17 L 14.8 14" fill="none" stroke="{C['blue_dark']}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>""", 3)
    return wrap_svg(16, f"""  <rect x="2" y="2.5" width="12" height="11" rx="1.6" fill="{C['cream_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="6.5" y="3" width="3" height="3" fill="{C['coral']}"/>
  <path d="M 8 7 L 8 11.5 M 6 9.5 L 8 11.8 L 10 9.5" fill="none" stroke="{C['blue_dark']}" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/>""", 3)


# =====================================================================
# 7. DİSK İZLENCESİ (app_disk_utility — Front-facing Partitioned Platter + Disk Head)
# =====================================================================
def make_disk_utility(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []
        # Ground shadow
        parts.append(f'  <ellipse cx="{96*s:.1f}" cy="{170*s:.1f}" rx="{64*s:.1f}" ry="{8.5*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.17 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')
        # Upright front-facing 2.5D metallic Platinum hard-drive enclosure (open-top diagnostic view!)
        parts.append(f'  <rect x="{30*s:.1f}" y="{28*s:.1f}" width="{132*s:.1f}" height="{138*s:.1f}" rx="{14*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <rect x="{30*s:.1f}" y="{22*s:.1f}" width="{132*s:.1f}" height="{138*s:.1f}" rx="{13*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Subtle corner mounting screws (LOD 1)
        if lod == 1:
            for (sx, sy) in [(41, 33), (151, 33), (41, 149), (151, 149)]:
                parts.append(f'  <circle cx="{sx*s:.1f}" cy="{sy*s:.1f}" r="3.2" fill="{C["plat_dark"]}" stroke="{C["stroke_in"]}" stroke-width="1.0"/>')

        # Recessed circular drive cavity + Partitioned Disk Platter (pie-chart partition slices!)
        cx, cy, R = 96 * s, 84 * s, 48 * s
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{(R+4*s):.1f}" fill="url(#platRecess)" stroke="{C["stroke_in"]}" stroke-width="{1.2*s:.2f}"/>')

        def pie_slice(a0_deg, a1_deg, fill_col):
            a0, a1 = math.radians(a0_deg), math.radians(a1_deg)
            x0, y0 = cx + R * math.cos(a0), cy + R * math.sin(a0)
            x1, y1 = cx + R * math.cos(a1), cy + R * math.sin(a1)
            large = 1 if (a1_deg - a0_deg) > 180 else 0
            d = f"M {cx:.2f} {cy:.2f} L {x0:.2f} {y0:.2f} A {R:.2f} {R:.2f} 0 {large} 1 {x1:.2f} {y1:.2f} Z"
            return path_el(d, fill=fill_col, stroke=C["stroke"], sw=1.4 * s)

        # 3 clean, harmonious Platinum partition slices:
        # 1. Main OS partition (lavender-blue, -90° to 60° = 150°)
        parts.append(pie_slice(-90, 60, C["blue_light"]))
        # 2. Data / Home partition (cyan, 60° to 170° = 110°)
        parts.append(pie_slice(60, 170, C["cyan"]))
        # 3. Free / Platinum metallic space (170° to 270° = 100°)
        parts.append(pie_slice(170, 270, "#EAEAEF"))

        # Outer platter ring + machined central spindle hub
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="none" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{15*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw*0.85:.2f}"/>')
        parts.append(f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{6.5*s:.1f}" fill="{C["anth_light"]}" stroke="{C["stroke"]}" stroke-width="{1.0*s:.2f}"/>')

        # Pivoted Metallic Read/Write Disk Head (Actuator Arm) swinging from bottom-left onto the platter!
        px, py = 54 * s, 138 * s
        # Tapered arm polygon from pivot (54, 138) pointing toward platter track (86, 102)
        arm = [(47*s, 133*s), (84*s, 97*s), (91*s, 103*s), (61*s, 144*s)]
        parts.append(path_el(rounded_poly_d(arm, [6*s, 2.5*s, 2.5*s, 6*s]), fill="url(#platTop)", stroke=C["stroke"], sw=sw))
        # Read/write head tip (tiny dark slider block)
        parts.append(f'  <circle cx="{87*s:.1f}" cy="{100*s:.1f}" r="{3.5*s:.1f}" fill="{C["coral"]}" stroke="{C["stroke"]}" stroke-width="{1.0*s:.2f}"/>')
        # Actuator pivot bearing
        parts.append(f'  <circle cx="{px:.1f}" cy="{py:.1f}" r="{11*s:.1f}" fill="url(#platLeft)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        parts.append(f'  <circle cx="{px:.1f}" cy="{py:.1f}" r="{4.5*s:.1f}" fill="{C["anth_light"]}"/>')

        # Tiny green drive health LED at bottom-right
        parts.append(f'  <circle cx="{136*s:.1f}" cy="{144*s:.1f}" r="{4.2*s:.1f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{1.2*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)
    if size == 24:
        return wrap_svg(24, f"""  <rect x="3.5" y="2.5" width="17" height="19" rx="2.6" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <circle cx="12" cy="10.5" r="6" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <path d="M 12 10.5 L 12 4.5 A 6 6 0 0 1 17.2 13.5 Z" fill="{C['blue_light']}" stroke="{C['stroke']}" stroke-width="0.9"/>
  <path d="M 12 10.5 L 17.2 13.5 A 6 6 0 0 1 6.2 12 Z" fill="{C['cyan']}" stroke="{C['stroke']}" stroke-width="0.9"/>
  <circle cx="12" cy="10.5" r="2" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="7" y1="18.2" x2="11" y2="13.5" stroke="{C['stroke']}" stroke-width="2.2" stroke-linecap="round"/>
  <circle cx="7" cy="18.2" r="1.5" fill="{C['anth_light']}"/>""", 3)
    return wrap_svg(16, f"""  <rect x="2.5" y="1.5" width="11" height="13" rx="1.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <circle cx="8" cy="7" r="4" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="0.9"/>
  <path d="M 8 7 L 8 3 A 4 4 0 0 1 11.5 9 Z" fill="{C['blue_light']}"/>
  <path d="M 8 7 L 11.5 9 A 4 4 0 0 1 4.2 8 Z" fill="{C['cyan']}"/>
  <line x1="5" y1="12" x2="7.5" y2="9" stroke="{C['stroke']}" stroke-width="1.6" stroke-linecap="round"/>""", 3)


APP_ICONS = [
    ("app_player",       "PuntaPlayer (Medya Oynatıcı)",  make_player),
    ("app_calendar",     "PuntaCalendar (Takvim)",        make_calendar),
    ("app_notes",        "PuntaNotes (Text Editör)",      make_notes),
    ("app_preview",      "PuntaPreview (Resim Gösterici)",make_preview),
    ("app_archive",      "PuntaArchive (Arşivleme)",      make_archive),
    ("app_software",     "PuntaSoftware (Yazılım)",       make_software),
    ("app_disk_utility", "PuntaDiskUtility (Disk İzl.)",  make_disk_utility),
]


def main():
    for d in ("svg/lod1", "svg/lod2", "svg/lod3_24", "svg/lod3_16"):
        os.makedirs(os.path.join(SCRIPT_DIR, d), exist_ok=True)
    for name, _, fn in APP_ICONS:
        with open(os.path.join(SCRIPT_DIR, "svg/lod1", f"{name}.svg"), "w") as f:
            f.write(fn(1, 192))
        with open(os.path.join(SCRIPT_DIR, "svg/lod2", f"{name}.svg"), "w") as f:
            f.write(fn(2, 48))
        with open(os.path.join(SCRIPT_DIR, "svg/lod3_24", f"{name}.svg"), "w") as f:
            f.write(fn(3, 24))
        with open(os.path.join(SCRIPT_DIR, "svg/lod3_16", f"{name}.svg"), "w") as f:
            f.write(fn(3, 16))
    print(f"Generated {len(APP_ICONS) * 4} SVGs for 7 Punta OS built-in apps.")


if __name__ == "__main__":
    main()
