#!/usr/bin/env python3
"""
Platinum Neo-Classic v2.1 — Organic Vector Pilot Icon Generator (Punta OS)
Upgraded from blocky polygons to organic rounded-corner Bezier silhouettes,
soft directional gradients, refined 2.2px outlines, and sculpted tactile details.
"""

import math
import os

OUT_DIR = os.path.dirname(os.path.abspath(__file__))

C = {
    "plat_hi":    "#F5F5F5",
    "plat_light": "#EAEAEA",
    "plat_mid":   "#D6D6D6",
    "plat_dark":  "#A8A8A8",
    "plat_deep":  "#8D8D8D",
    "blue_hi":    "#C4C4E6",
    "blue_light": "#B0B0D8",
    "blue_mid":   "#8C8CB8",
    "blue_dark":  "#636391",
    "cream_light":"#FEFEFA",
    "cream_mid":  "#F2E8C4",
    "cream_dark": "#D6C58E",
    "anth_light": "#505050",
    "anth_mid":   "#3F3F3F",
    "anth_dark":  "#232323",
    "stroke":     "#464646",
    "stroke_in":  "#787878",
    "green":      "#548700",
    "green_led":  "#89D66A",
    "coral":      "#C46D6D",
    "cyan":       "#87B3B3",
    "white":      "#FFFFFF",
}

COS30 = math.cos(math.radians(30.0))
SIN30 = 0.5


def iso_projector(ox, oy, scale=1.0):
    def p(L, R, Z):
        x = ox + (R - L) * COS30 * scale
        y = oy - (R + L) * SIN30 * scale - Z * scale
        return (x, y)
    return p


def rounded_poly_d(pts, radii):
    """Build an SVG path `d` for a closed polygon with per-vertex corner radii (quadratic Bezier)."""
    n = len(pts)
    if isinstance(radii, (int, float)):
        radii = [radii] * n
    segs = []
    for i in range(n):
        p_prev = pts[(i - 1) % n]
        p_curr = pts[i]
        p_next = pts[(i + 1) % n]
        r = radii[i]
        v1 = (p_prev[0] - p_curr[0], p_prev[1] - p_curr[1])
        v2 = (p_next[0] - p_curr[0], p_next[1] - p_curr[1])
        l1 = math.hypot(*v1) or 1.0
        l2 = math.hypot(*v2) or 1.0
        r_eff = min(r, l1 * 0.42, l2 * 0.42)
        a = (p_curr[0] + v1[0] / l1 * r_eff, p_curr[1] + v1[1] / l1 * r_eff)
        b = (p_curr[0] + v2[0] / l2 * r_eff, p_curr[1] + v2[1] / l2 * r_eff)
        if i == 0:
            segs.append(f"M {a[0]:.2f} {a[1]:.2f}")
        else:
            segs.append(f"L {a[0]:.2f} {a[1]:.2f}")
        segs.append(f"Q {p_curr[0]:.2f} {p_curr[1]:.2f} {b[0]:.2f} {b[1]:.2f}")
    segs.append("Z")
    return " ".join(segs)


def path_el(d, fill="none", stroke="none", sw=0, opacity=None, extra=""):
    op = f' opacity="{opacity}"' if opacity is not None else ""
    st = f' stroke="{stroke}" stroke-width="{sw:.2f}" stroke-linejoin="round" stroke-linecap="round"' if stroke != "none" and sw > 0 else ""
    return f'  <path d="{d}" fill="{fill}"{st}{op}{extra}/>'


def line_el(p1, p2, stroke, sw, opacity=None):
    op = f' opacity="{opacity}"' if opacity is not None else ""
    return f'  <line x1="{p1[0]:.2f}" y1="{p1[1]:.2f}" x2="{p2[0]:.2f}" y2="{p2[1]:.2f}" stroke="{stroke}" stroke-width="{sw:.2f}" stroke-linecap="round"{op}/>'


def iso_ellipse_pts(p, Lc, Rc, Z, rL, rR, n=36):
    pts = []
    for i in range(n):
        a = 2.0 * math.pi * i / n
        pts.append(p(Lc + rL * math.cos(a), Rc + rR * math.sin(a), Z))
    return pts


def poly_d(pts):
    return "M " + " L ".join(f"{x:.2f} {y:.2f}" for x, y in pts) + " Z"


def common_defs(lod):
    blur = 5.5 if lod == 1 else 1.5
    return f"""  <defs>
    <filter id="softShadow" x="-30%" y="-30%" width="160%" height="160%">
      <feGaussianBlur stdDeviation="{blur}"/>
    </filter>
    <linearGradient id="platTop" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#F7F7F7"/>
      <stop offset="100%" stop-color="#E4E4E4"/>
    </linearGradient>
    <linearGradient id="platLeft" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#E2E2E2"/>
      <stop offset="100%" stop-color="#C9C9C9"/>
    </linearGradient>
    <linearGradient id="platRight" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#BEBEBE"/>
      <stop offset="100%" stop-color="#9A9A9A"/>
    </linearGradient>
    <linearGradient id="platRecess" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#CCCCCC"/>
      <stop offset="100%" stop-color="#E6E6E6"/>
    </linearGradient>
    <linearGradient id="blueFront" x1="10%" y1="0%" x2="90%" y2="100%">
      <stop offset="0%" stop-color="#A8A8D4"/>
      <stop offset="55%" stop-color="#8E8EBA"/>
      <stop offset="100%" stop-color="#7676A4"/>
    </linearGradient>
    <linearGradient id="blueBack" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#B8B8DF"/>
      <stop offset="100%" stop-color="#8C8CB8"/>
    </linearGradient>
    <linearGradient id="blueSpine" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#7575A4"/>
      <stop offset="100%" stop-color="#585884"/>
    </linearGradient>
    <linearGradient id="creamPage" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFFDF7"/>
      <stop offset="100%" stop-color="#EFE4C0"/>
    </linearGradient>
    <linearGradient id="crtGlass" x1="15%" y1="5%" x2="85%" y2="95%">
      <stop offset="0%" stop-color="#4A4A4A"/>
      <stop offset="45%" stop-color="#2E2E2E"/>
      <stop offset="100%" stop-color="#1A1A1A"/>
    </linearGradient>
    <linearGradient id="grooveGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#6A6A6A"/>
      <stop offset="50%" stop-color="#9E9E9E"/>
      <stop offset="100%" stop-color="#CFCFCF"/>
    </linearGradient>
  </defs>"""


def wrap_svg(size, body, lod=1):
    defs = common_defs(lod) + "\n" if lod in (1, 2) else ""
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">
{defs}{body}
</svg>
"""


def rounded_iso_box(p, L0, L1, R0, R1, Z0, Z1, r_outer,
                    f_top="url(#platTop)", f_left="url(#platLeft)", f_right="url(#platRight)",
                    sw_out=2.2, sw_in=1.1, bevel=True, draw_outline=True):
    """Organic rounded-corner isometric box."""
    v000 = p(L0, R0, Z0)
    v100 = p(L1, R0, Z0)
    v010 = p(L0, R1, Z0)
    v001 = p(L0, R0, Z1)
    v101 = p(L1, R0, Z1)
    v011 = p(L0, R1, Z1)
    v111 = p(L1, R1, Z1)

    sil_pts = [v000, v100, v101, v111, v011, v010]
    sil_d = rounded_poly_d(sil_pts, r_outer)

    # Clip internal faces to the smooth rounded outer silhouette!
    cid = f"clip_{int(abs(v000[0]*10 + v111[1]*7 + Z1*3))}"
    elems = [f'  <clipPath id="{cid}"><path d="{sil_d}"/></clipPath>']
    elems.append(f'  <g clip-path="url(#{cid})">')
    elems.append(path_el(poly_d([v001, v101, v111, v011]), fill=f_top))
    elems.append(path_el(poly_d([v000, v100, v101, v001]), fill=f_left))
    elems.append(path_el(poly_d([v000, v010, v011, v001]), fill=f_right))

    # Soft inner ridges
    if sw_in > 0:
        elems.append(line_el(v000, v001, C["stroke_in"], sw_in, 0.50))
        elems.append(line_el(v001, v011, C["stroke_in"], sw_in, 0.45))
        elems.append(line_el(v001, v101, C["stroke_in"], sw_in, 0.35))

    # Organic specular bevel highlight
    if bevel:
        bw = max(1.0, sw_in * 1.4)
        elems.append(line_el(v001, v101, C["white"], bw, 0.80))
        elems.append(line_el(v001, v011, C["white"], bw * 0.85, 0.55))
        elems.append(line_el(v000, v001, C["white"], bw * 0.65, 0.35))

    elems.append('  </g>')

    if draw_outline and sw_out > 0:
        elems.append(path_el(sil_d, fill="none", stroke=C["stroke"], sw=sw_out))
    return "\n".join(elems)


def soft_shadow(p, L0, L1, R0, R1, lod, pad=4.0, r=10.0):
    if lod == 3:
        return ""
    pts = [p(L0 - pad, R0 - pad, -1), p(L1 + pad, R0 - pad, -1),
           p(L1 + pad, R1 + pad, -1), p(L0 - pad, R1 + pad, -1)]
    d = rounded_poly_d(pts, r)
    if lod == 1:
        return path_el(d, fill=C["anth_dark"], opacity=0.16, extra=' filter="url(#softShadow)"')
    return path_el(d, fill=C["anth_dark"], opacity=0.12)


# =====================================================================
# 1. FOLDER-DEFAULT (Slim Organic V-Open Folio — No Boxy Side Wall)
# =====================================================================
def make_folder(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=112 * s, oy=164 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        r_c = 7.5 * s

        parts = []
        # Slim soft ground shadow directly under the narrow bottom hinge
        parts.append(soft_shadow(p, 0, 104, -2, 12, lod, pad=4, r=8 * s))

        # Back folder cover: wider landscape-ish folder proportions (L=0..104, Z=0..76, tab to Z=89)
        # Slightly tilted backward at top (R=14 at top, R=8 at bottom) so the V opens naturally!
        back_face = [
            p(0, 8, 0), p(104, 8, 0),
            p(104, 15, 89), p(66, 15, 89),
            p(56, 14, 77), p(0, 14, 77),
        ]
        # Subtle 3px back cover edge thickness (only along top-right/tab rim, NOT a boxy wall)
        back_edge = [
            p(0, 8, 0), p(0, 11.5, 0),
            p(0, 17.5, 77), p(56, 17.5, 77),
            p(66, 18.5, 89), p(104, 18.5, 89),
            p(104, 15, 89), p(66, 15, 89),
            p(56, 14, 77), p(0, 14, 77),
        ]
        parts.append(path_el(rounded_poly_d(back_edge, 3.5 * s), fill="url(#blueSpine)", stroke=C["stroke"], sw=sw))
        parts.append(path_el(rounded_poly_d(back_face, [r_c, r_c, r_c * 0.8, r_c * 0.65, r_c * 0.6, r_c * 0.85]),
                             fill="url(#blueBack)", stroke=C["stroke"], sw=sw))

        # Dark interior V-pocket shadow visible on the open right-side gap
        pocket = [
            p(0, 6, 3), p(0, 14, 74), p(8, 12, 74), p(8, 2, 66), p(0, -4, 66),
        ]
        parts.append(path_el(poly_d(pocket), fill=C["blue_dark"], opacity=0.72))

        # Two crisp cream paper sheets nestled inside the V-pocket (clearly visible at top AND open right edge!)
        pg2 = [p(3, 8.5, 8), p(97, 8.5, 8), p(97, 11.5, 81), p(3, 11.5, 81)]
        pg1 = [p(3, 5.5, 8), p(95, 5.5, 8), p(95, 6.0, 77),  p(3, 6.0, 77)]
        parts.append(path_el(rounded_poly_d(pg2, 2.5 * s), fill=C["cream_mid"], stroke=C["stroke_in"], sw=sw * 0.72))
        parts.append(path_el(rounded_poly_d(pg1, 2.5 * s), fill="url(#creamPage)", stroke=C["stroke_in"], sw=sw * 0.72))

        # Slim front folder flap: hinged at bottom (R=4, Z=0), gently leaning forward at top (R=-5, Z=68)
        # Small subtle tab step on front-left just like classic Mac OS Platinum folder
        front_edge = [
            p(0, 4, 0), p(0, 8, 0),
            p(0, -1, 67), p(52, -1, 67),
            p(60, -1, 75), p(104, -1, 75),
            p(104, -5, 75), p(60, -5, 75),
            p(52, -5, 67), p(0, -5, 67),
        ]
        front_face = [
            p(0, 4, 0), p(104, 4, 0),
            p(104, -5, 75), p(60, -5, 75),
            p(52, -5, 67), p(0, -5, 67),
        ]
        # Thin 3.5px front flap edge thickness (shows the slim folder board, NOT a box!)
        parts.append(path_el(rounded_poly_d(front_edge, 3.0 * s), fill="url(#blueSpine)", stroke=C["stroke"], sw=sw))
        parts.append(path_el(rounded_poly_d(front_face, [r_c, r_c, r_c * 0.85, r_c * 0.6, r_c * 0.55, r_c * 0.85]),
                             fill="url(#blueFront)", stroke=C["stroke"], sw=sw))

        # Soft specular top-edge bevel along front flap
        if lod == 1:
            parts.append(line_el(p(100, -4.8, 73.5), p(61, -4.8, 73.5), C["white"], 1.6, 0.58))
            parts.append(line_el(p(50, -4.8, 65.5), p(4, -4.8, 65.5), C["white"], 1.6, 0.58))

        # White embossed document emblem centered on the leaning front flap
        doc = [
            p(37, 1.8, 17), p(69, 1.8, 17),
            p(69, -2.5, 52), p(48, -2.5, 52),
            p(37, -1.2, 42),
        ]
        parts.append(path_el(rounded_poly_d(doc, 3.2 * s), fill=C["cream_light"], stroke=C["blue_dark"], sw=sw * 0.65, opacity=0.95))
        if lod == 1:
            fold = [p(48, -2.5, 52), p(48, -1.2, 42), p(37, -1.2, 42)]
            parts.append(path_el(poly_d(fold), fill=C["blue_hi"], stroke=C["blue_dark"], sw=1.0))
            for z, rt in [(37, -0.6), (31, 0.1), (25, 0.8)]:
                parts.append(line_el(p(43, rt, z), p(63, rt, z), C["blue_mid"], 1.9, 0.72))

        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px) — softened organic corners
    if size == 24:
        body = f"""  <path d="M 3 6.5 L 3 19 Q 3 20.5 4.5 20.5 L 19.5 20.5 Q 21 20.5 21 19 L 21 8.5 Q 21 7 19.5 7 L 11.5 7 L 9.8 5.2 Q 9.3 4.8 8.6 4.8 L 4.5 4.8 Q 3 4.8 3 6.5 Z" fill="{C['blue_light']}" stroke="{C['stroke']}" stroke-width="1.4" stroke-linejoin="round"/>
  <rect x="4.5" y="7.2" width="15" height="2.2" rx="0.8" fill="{C['cream_light']}"/>
  <rect x="3" y="9" width="18" height="11.5" rx="2" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <line x1="5" y1="10.6" x2="19" y2="10.6" stroke="{C['blue_hi']}" stroke-width="1.1" stroke-linecap="round"/>"""
        return wrap_svg(24, body, lod=3)
    else:
        body = f"""  <path d="M 1.5 4.5 L 1.5 13 Q 1.5 14.5 3 14.5 L 13 14.5 Q 14.5 14.5 14.5 13 L 14.5 6 Q 14.5 5 13.5 5 L 8 5 L 6.6 3.5 L 2.8 3.5 Q 1.5 3.5 1.5 4.5 Z" fill="{C['blue_light']}" stroke="{C['stroke']}" stroke-width="1" stroke-linejoin="round"/>
  <rect x="2.5" y="5.2" width="11" height="1.5" fill="{C['cream_light']}"/>
  <rect x="1.5" y="6.5" width="13" height="8" rx="1.4" fill="{C['blue_mid']}" stroke="{C['stroke']}" stroke-width="1"/>"""
        return wrap_svg(16, body, lod=3)


# =====================================================================
# 2. DRIVE-INTERNAL (Organic Aluminum HDD with Machined Keyhole Top)
# =====================================================================
def make_hdd(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=108 * s, oy=166 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25

        parts = []
        parts.append(soft_shadow(p, -2, 108, -2, 76, lod, pad=4, r=14 * s))

        # Lower dark-metallic base chassis
        parts.append(rounded_iso_box(p, 0, 106, 0, 74, 0, 13, 10 * s,
                                     f_top="url(#platRight)", f_left="url(#platRight)", f_right="#8C8C8C",
                                     sw_out=sw, sw_in=0.9 * s, bevel=False))

        # Upper rounded platinum aluminum top body
        parts.append(rounded_iso_box(p, 0, 106, 0, 74, 10, 28, 11 * s,
                                     f_top="url(#platTop)", f_left="url(#platLeft)", f_right="url(#platRight)",
                                     sw_out=sw, sw_in=1.1 * s, bevel=True))

        # Machined aluminum recessed lid outline on top face
        lid = [p(8, 8, 28.2), p(98, 8, 28.2), p(98, 66, 28.2), p(8, 66, 28.2)]
        parts.append(path_el(rounded_poly_d(lid, 12 * s), fill="url(#platRecess)", stroke=C["stroke_in"], sw=1.1 * s, opacity=0.8))

        # Iconic keyhole/platter relief (big platter disc + actuator hub joined smoothly)
        platter = iso_ellipse_pts(p, 38, 42, 28.3, 22, 22)
        spindle = iso_ellipse_pts(p, 38, 42, 28.4, 8, 8)
        arm_hub = iso_ellipse_pts(p, 74, 24, 28.3, 10, 10)
        arm_bar = [p(44, 34, 28.3), p(74, 18, 28.3), p(78, 28, 28.3), p(48, 46, 28.3)]
        parts.append(path_el(poly_d(platter), fill="url(#platTop)", stroke=C["stroke_in"], sw=1.1 * s))
        parts.append(path_el(poly_d(arm_bar), fill="url(#platTop)"))
        parts.append(path_el(poly_d(arm_hub), fill="url(#platTop)", stroke=C["stroke_in"], sw=1.0 * s))
        parts.append(path_el(poly_d(spindle), fill=C["plat_mid"], stroke=C["stroke_in"], sw=1.0 * s))

        # Corner screws (LOD 1 only)
        if lod == 1:
            for (Ls, Rs) in [(11, 11), (95, 11), (95, 63), (11, 63)]:
                sc = p(Ls, Rs, 28.4)
                parts.append(f'  <circle cx="{sc[0]:.2f}" cy="{sc[1]:.2f}" r="2.2" fill="{C["plat_dark"]}" stroke="{C["stroke_in"]}" stroke-width="0.9"/>')

        # Left-front recessed SATA port & green LED on lower chassis
        sata = [p(34, 0, 3.5), p(76, 0, 3.5), p(76, 0, 11), p(34, 0, 11)]
        parts.append(path_el(rounded_poly_d(sata, 2 * s), fill=C["anth_dark"], stroke=C["anth_light"], sw=0.9 * s))
        if lod == 1:
            bar = [p(38, 0, 6.2), p(68, 0, 6.2), p(68, 0, 8.2), p(38, 0, 8.2)]
            parts.append(path_el(poly_d(bar), fill=C["cream_dark"]))

        # Green LED badge on right of left-front face
        led = [p(12, 0, 4), p(24, 0, 4), p(24, 0, 11.5), p(12, 0, 11.5)]
        parts.append(path_el(rounded_poly_d(led, 2 * s), fill=C["green"], stroke=C["anth_mid"], sw=0.9 * s))
        led_dot = p(18, 0, 7.8)
        parts.append(f'  <circle cx="{led_dot[0]:.2f}" cy="{led_dot[1]:.2f}" r="{2.2*s:.2f}" fill="{C["green_led"]}"/>')

        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px)
    if size == 24:
        body = f"""  <rect x="2.5" y="6.5" width="19" height="11" rx="2.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="3.5" y="7.5" width="17" height="3.2" rx="1.2" fill="{C['plat_hi']}"/>
  <rect x="5" y="13.2" width="7.5" height="2" rx="0.8" fill="{C['anth_dark']}"/>
  <circle cx="17.5" cy="14.2" r="1.5" fill="{C['green']}"/>
  <circle cx="17.5" cy="14.2" r="0.7" fill="{C['green_led']}"/>"""
        return wrap_svg(24, body, lod=3)
    else:
        body = f"""  <rect x="1.5" y="4.5" width="13" height="7" rx="1.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="3" y1="6" x2="13" y2="6" stroke="{C['plat_hi']}" stroke-width="1.2" stroke-linecap="round"/>
  <rect x="3.5" y="8.5" width="5" height="1.5" rx="0.5" fill="{C['anth_dark']}"/>
  <circle cx="11.8" cy="9.2" r="1.1" fill="{C['green']}"/>"""
        return wrap_svg(16, body, lod=3)


# =====================================================================
# 3. SYSTEM-SETTINGS (Organic Rounded Control Plate + Pill Sliders)
# =====================================================================
def make_settings(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=108 * s, oy=166 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25

        parts = []
        parts.append(soft_shadow(p, -2, 102, -2, 86, lod, pad=4, r=14 * s))

        # Sleek thin rounded platinum control plate
        parts.append(rounded_iso_box(p, 0, 100, 0, 84, 0, 15, 13 * s,
                                     f_top="url(#platTop)", f_left="url(#platLeft)", f_right="url(#platRight)",
                                     sw_out=sw, sw_in=1.0 * s, bevel=True))

        # Top-back green status LED dot + corner screws (LOD 1)
        if lod == 1:
            gdot = p(88, 72, 15.3)
            parts.append(f'  <circle cx="{gdot[0]:.2f}" cy="{gdot[1]:.2f}" r="3.4" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="1.2"/>')
            for (Ls, Rs) in [(11, 11), (89, 11), (11, 73)]:
                sc = p(Ls, Rs, 15.3)
                parts.append(f'  <circle cx="{sc[0]:.2f}" cy="{sc[1]:.2f}" r="2.2" fill="{C["plat_dark"]}" stroke="{C["stroke_in"]}" stroke-width="0.9"/>')

        # Two recessed pill-shaped slider channels
        for R_tr in (27, 57):
            # Outer soft recessed pill channel
            ch = [p(14, R_tr - 7, 15.2), p(82, R_tr - 7, 15.2),
                  p(82, R_tr + 7, 15.2), p(14, R_tr + 7, 15.2)]
            parts.append(path_el(rounded_poly_d(ch, 7 * s), fill="url(#grooveGrad)", stroke=C["stroke_in"], sw=1.1 * s))
            # Dark inner slot
            parts.append(line_el(p(19, R_tr, 15.3), p(77, R_tr, 15.3), C["anth_dark"], 3.6 * s, 0.85))
            # Tick marks along channel (LOD 1 only, with coral accent tick!)
            if lod == 1:
                for idx, Lt in enumerate(range(20, 78, 9)):
                    col = C["coral"] if idx == 1 else C["stroke_in"]
                    parts.append(line_el(p(Lt, R_tr - 10.5, 15.3), p(Lt, R_tr - 14.5, 15.3), col, 1.5, 0.85))

        # Sculpted rounded 3D slider knob 1 (on R=27, at L=48..65)
        parts.append(rounded_iso_box(p, 48, 65, 15, 39, 15, 27, 5 * s,
                                     f_top="url(#platTop)", f_left="url(#platLeft)", f_right="url(#platRight)",
                                     sw_out=sw * 0.85, sw_in=0.9 * s, bevel=True))
        if lod == 1:
            parts.append(line_el(p(56.5, 18, 27.3), p(56.5, 36, 27.3), C["stroke_in"], 1.4, 0.7))

        # Sculpted rounded 3D slider knob 2 (on R=57, at L=30..47)
        parts.append(rounded_iso_box(p, 30, 47, 45, 69, 15, 27, 5 * s,
                                     f_top="url(#platTop)", f_left="url(#platLeft)", f_right="url(#platRight)",
                                     sw_out=sw * 0.85, sw_in=0.9 * s, bevel=True))
        if lod == 1:
            parts.append(line_el(p(38.5, 48, 27.3), p(38.5, 66, 27.3), C["stroke_in"], 1.4, 0.7))

        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px)
    if size == 24:
        body = f"""  <rect x="2.5" y="3.5" width="19" height="17" rx="3.2" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="3.5" y="4.5" width="17" height="2" rx="1" fill="{C['plat_hi']}"/>
  <line x1="6" y1="9.5" x2="18" y2="9.5" stroke="{C['anth_light']}" stroke-width="2.2" stroke-linecap="round"/>
  <rect x="11.5" y="7" width="4.5" height="5" rx="1.4" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <line x1="6" y1="15.5" x2="18" y2="15.5" stroke="{C['anth_light']}" stroke-width="2.2" stroke-linecap="round"/>
  <rect x="7" y="13" width="4.5" height="5" rx="1.4" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.2"/>"""
        return wrap_svg(24, body, lod=3)
    else:
        body = f"""  <rect x="1.5" y="2.5" width="13" height="11" rx="2" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="3.5" y1="6" x2="12.5" y2="6" stroke="{C['anth_light']}" stroke-width="1.5" stroke-linecap="round"/>
  <rect x="8.5" y="4.2" width="3" height="3.6" rx="0.9" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="3.5" y1="10.2" x2="12.5" y2="10.2" stroke="{C['anth_light']}" stroke-width="1.5" stroke-linecap="round"/>
  <rect x="4.5" y="8.4" width="3" height="3.6" rx="0.9" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1"/>"""
        return wrap_svg(16, body, lod=3)


# =====================================================================
# 4. APP-TERMINAL (Sleek Tilted Flat Platinum Screen Slab — No CRT Cube)
# =====================================================================
def make_terminal(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=108 * s, oy=166 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25

        parts = []
        parts.append(soft_shadow(p, -2, 104, -2, 82, lod, pad=4, r=14 * s))

        # Sleek flat platinum display slab lying/tilted on the isometric plane
        # Slightly thicker at the back edge? Or clean thin beveled tablet/display slab (Z=0..16)
        parts.append(rounded_iso_box(p, 0, 102, 0, 80, 0, 16, 12 * s,
                                     f_top="url(#platTop)", f_left="url(#platLeft)", f_right="url(#platRight)",
                                     sw_out=sw, sw_in=1.0 * s, bevel=True))

        # Recessed dark anthracite flat screen filling the top face (L=8..94, R=8..72)
        scr_outer = [p(7, 7, 16.2), p(95, 7, 16.2), p(95, 73, 16.2), p(7, 73, 16.2)]
        scr_inner = [p(10, 10, 16.3), p(92, 10, 16.3), p(92, 70, 16.3), p(10, 70, 16.3)]
        parts.append(path_el(rounded_poly_d(scr_outer, 8 * s), fill=C["plat_dark"], stroke=C["stroke_in"], sw=1.0 * s))
        parts.append(path_el(rounded_poly_d(scr_inner, 6 * s), fill="url(#crtGlass)", stroke=C["anth_dark"], sw=1.0 * s))

        # Subtle classic Platinum top title bar strip along back edge of screen (R=61..70)
        if lod == 1:
            tbar = [p(11, 61, 16.4), p(91, 61, 16.4), p(91, 69.5, 16.4), p(11, 69.5, 16.4)]
            parts.append(path_el(rounded_poly_d(tbar, 3 * s), fill=C["anth_light"], opacity=0.72))
            # Subtle diagonal glass sheen across top-left of screen
            gloss = [p(12, 34, 16.4), p(90, 60, 16.4), p(90, 60.5, 16.4), p(12, 60.5, 16.4)]
            parts.append(path_el(poly_d(gloss), fill=C["white"], opacity=0.06))
            # Tiny classic close-box square on top-left of title strip
            cbox = [p(83, 63.5, 16.5), p(88, 63.5, 16.5), p(88, 67.5, 16.5), p(83, 67.5, 16.5)]
            parts.append(path_el(poly_d(cbox), fill=C["plat_mid"], opacity=0.75))

        # Crisp green >_ prompt projected cleanly on the flat tilted screen plane!
        # Reading direction along the front-facing screen: left-to-right is L decreasing (from L=80 toward L=20),
        # top-to-bottom of text is R decreasing (from R=54 toward R=18).
        sw_p = 4.2 if lod == 1 else 2.2
        ch = [p(78, 50, 16.6), p(61, 38, 16.6), p(78, 26, 16.6)]
        d_ch = f"M {ch[0][0]:.2f} {ch[0][1]:.2f} L {ch[1][0]:.2f} {ch[1][1]:.2f} L {ch[2][0]:.2f} {ch[2][1]:.2f}"
        parts.append(path_el(d_ch, fill="none", stroke=C["green_led"], sw=sw_p))
        # Underscore cursor bar
        parts.append(line_el(p(52, 26, 16.6), p(34, 26, 16.6), C["green_led"], sw_p))

        # Tiny green status LED on front-right edge of the platinum bezel (away from bottom-left symlink zone)
        led_p = p(16, 0, 8)
        parts.append(f'  <circle cx="{led_p[0]:.2f}" cy="{led_p[1]:.2f}" r="{2.3*s:.2f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{0.9*s:.2f}"/>')

        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px) — sleek flat terminal screen (no monitor stand!)
    if size == 24:
        body = f"""  <rect x="2.5" y="4" width="19" height="16" rx="2.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="4.2" y="5.7" width="15.6" height="12.6" rx="1.6" fill="{C['anth_dark']}"/>
  <polyline points="7,9.2 10.2,12 7,14.8" fill="none" stroke="{C['green_led']}" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
  <line x1="12.2" y1="14.8" x2="16.2" y2="14.8" stroke="{C['green_led']}" stroke-width="1.7" stroke-linecap="round"/>"""
        return wrap_svg(24, body, lod=3)
    else:
        body = f"""  <rect x="1.5" y="2.5" width="13" height="11" rx="1.8" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <rect x="2.8" y="3.8" width="10.4" height="8.4" rx="1" fill="{C['anth_dark']}"/>
  <polyline points="4.8,6 7,8 4.8,10" fill="none" stroke="{C['green_led']}" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"/>
  <line x1="8.3" y1="10" x2="11.2" y2="10" stroke="{C['green_led']}" stroke-width="1.3" stroke-linecap="round"/>"""
        return wrap_svg(16, body, lod=3)


# =====================================================================
# 5. SYSTEM-TRASH (Tapered Cylindrical Fluted Platinum Wastebasket)
# =====================================================================
def make_trash(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=96 * s, oy=164 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25

        # Center of cylinder in (L, R) space: (33, 33) -> x = ox = 96*s!
        Lc, Rc = 33.0, 33.0
        r_bot = 31.0
        r_top = 39.0
        r_rim = 42.5

        # Isometric circle tangent angles where screen-x is extremal:
        # x = ox + (R - L)*cos30 => d/da[(r*sin(a) - r*cos(a))] = 0 => cos(a) + sin(a) = 0
        # => a = -pi/4 (leftmost: L+, R-) and a = 3*pi/4 (rightmost: L-, R+)
        # Front-facing half-arc goes from a = -pi/4 through a = -3*pi/4 (closest to viewer: L-, R-) to a = -5*pi/4 (= 3*pi/4)!
        # Let's verify: at a = -3*pi/4: cos = -0.707, sin = -0.707 -> L = Lc - 0.707r, R = Rc - 0.707r -> y is MAX (bottom-most front)!
        # At a = +pi/4: cos = +0.707, sin = +0.707 -> L+, R+ -> y is MIN (back-most top)!
        # At a = -pi/4: cos = +0.707, sin = -0.707 -> R - L = -1.414r -> x is MIN (leftmost)!
        # At a = 3*pi/4: cos = -0.707, sin = +0.707 -> R - L = +1.414r -> x is MAX (rightmost)!

        def cyl_pt(r, Z, ang):
            return p(Lc + r * math.cos(ang), Rc + r * math.sin(ang), Z)

        def front_arc(r, Z, n=28, reverse=False):
            a0 = -math.pi / 4.0       # leftmost
            a1 = -5.0 * math.pi / 4.0 # rightmost (via front -3*pi/4)
            pts = [cyl_pt(r, Z, a0 + (a1 - a0) * i / n) for i in range(n + 1)]
            return list(reversed(pts)) if reverse else pts

        parts = []
        # Cylindrical metallic gradient defs (inline so self-contained)
        parts.append("""  <defs>
    <linearGradient id="cylBody" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#D4D4D4"/>
      <stop offset="22%" stop-color="#F2F2F2"/>
      <stop offset="48%" stop-color="#DCDCDC"/>
      <stop offset="78%" stop-color="#B0B0B0"/>
      <stop offset="100%" stop-color="#969696"/>
    </linearGradient>
    <linearGradient id="cylRim" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#DCDCDC"/>
      <stop offset="24%" stop-color="#F8F8F8"/>
      <stop offset="55%" stop-color="#E2E2E2"/>
      <stop offset="85%" stop-color="#B6B6B6"/>
      <stop offset="100%" stop-color="#9E9E9E"/>
    </linearGradient>
    <linearGradient id="cylHole" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#484848"/>
      <stop offset="55%" stop-color="#686868"/>
      <stop offset="100%" stop-color="#9A9A9A"/>
    </linearGradient>
  </defs>""")

        # Soft circular ground shadow
        sh_pts = iso_ellipse_pts(p, Lc, Rc, -1, r_bot + 5, r_bot + 5, n=36)
        if lod == 1:
            parts.append(path_el(poly_d(sh_pts), fill=C["anth_dark"], opacity=0.16, extra=' filter="url(#softShadow)"'))
        else:
            parts.append(path_el(poly_d(sh_pts), fill=C["anth_dark"], opacity=0.12))

        # Main tapered cylinder body silhouette: left-top -> left-bot -> front-bot-arc -> right-bot -> right-top -> front-top-arc(rev)
        body_pts = front_arc(r_bot, 0, n=32, reverse=False) + front_arc(r_top, 88, n=32, reverse=True)
        body_d = poly_d(body_pts)

        cid = f"cyl_clip_{size}"
        parts.append(f'  <clipPath id="{cid}"><path d="{body_d}"/></clipPath>')
        parts.append(f'  <g clip-path="url(#{cid})">')
        parts.append(path_el(body_d, fill="url(#cylBody)"))

        # Vertical cylindrical flutes distributed smoothly across front arc
        flute_angles = [-0.42, -0.58, -0.75, -0.92, -1.08] if lod == 1 else [-0.52, -0.75, -0.98]
        for fa_pi in flute_angles:
            a_mid = fa_pi * math.pi
            da = 0.042 * math.pi if lod == 1 else 0.05 * math.pi
            # Perspective foreshortening naturally narrows outer flutes!
            fl_pts = [
                cyl_pt(r_bot + 0.5, 9, a_mid - da),
                cyl_pt(r_bot + 0.5, 9, a_mid + da),
                cyl_pt(r_top - 0.5, 79, a_mid + da),
                cyl_pt(r_top - 0.5, 79, a_mid - da),
            ]
            # Darker flutes on right shadow side, lighter on left light side
            is_right = (fa_pi < -0.75)
            f_fill = C["plat_deep"] if is_right else C["plat_dark"]
            parts.append(path_el(rounded_poly_d(fl_pts, 3.0 * s), fill=f_fill, stroke=C["stroke_in"], sw=0.8 * s, opacity=0.58))
            if lod == 1:
                # Subtle bright vertical highlight beside each flute
                parts.append(line_el(cyl_pt(r_bot + 0.5, 11, a_mid - da * 1.35),
                                     cyl_pt(r_top - 0.5, 77, a_mid - da * 1.35),
                                     C["white"], 1.1, 0.45))

        # Subtle bottom metallic rim band shadow
        bot_band = front_arc(r_bot + 0.5, 4, n=28, reverse=False) + front_arc(r_bot, 0, n=28, reverse=True)
        parts.append(path_el(poly_d(bot_band), fill=C["anth_light"], opacity=0.14))
        parts.append('  </g>')

        # Crisp outer contour of tapered cylinder body
        parts.append(path_el(body_d, fill="none", stroke=C["stroke"], sw=sw))

        # Rolled cylindrical top rim band (Z=85..95)
        rim_side = front_arc(r_rim, 85, n=32, reverse=False) + front_arc(r_rim, 95, n=32, reverse=True)
        rim_top = iso_ellipse_pts(p, Lc, Rc, 95, r_rim, r_rim, n=48)
        parts.append(path_el(poly_d(rim_side), fill="url(#cylRim)", stroke=C["stroke"], sw=sw))
        parts.append(path_el(poly_d(rim_top), fill="url(#platTop)", stroke=C["stroke"], sw=sw))

        # Inner bright metallic lip highlight
        lip_hi = iso_ellipse_pts(p, Lc, Rc, 95.1, r_rim - 2.2, r_rim - 2.2, n=48)
        parts.append(path_el(poly_d(lip_hi), fill="none", stroke=C["white"], sw=1.3 * s, opacity=0.75))

        # Recessed circular hollow opening
        hole = iso_ellipse_pts(p, Lc, Rc, 95.2, r_top - 4.5, r_top - 4.5, n=48)
        parts.append(path_el(poly_d(hole), fill="url(#cylHole)", stroke=C["stroke_in"], sw=1.2 * s))

        # Subtle inner shadow wall inside the opening
        hole_inner = iso_ellipse_pts(p, Lc + 3, Rc + 3, 95.3, r_top - 9.5, r_top - 9.5, n=40)
        parts.append(path_el(poly_d(hole_inner), fill=C["anth_dark"], opacity=0.22))

        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px)
    if size == 24:
        body = f"""  <path d="M 6 7 L 7.4 19.8 Q 7.6 21 9 21 L 15 21 Q 16.4 21 16.6 19.8 L 18 7 Z" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4" stroke-linejoin="round"/>
  <rect x="4.5" y="4.5" width="15" height="3" rx="1.2" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <rect x="9.5" y="2.5" width="5" height="2" rx="1" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.2"/>
  <line x1="10" y1="10" x2="10.4" y2="18" stroke="{C['stroke_in']}" stroke-width="1.3" stroke-linecap="round"/>
  <line x1="14" y1="10" x2="13.6" y2="18" stroke="{C['stroke_in']}" stroke-width="1.3" stroke-linecap="round"/>"""
        return wrap_svg(24, body, lod=3)
    else:
        body = f"""  <path d="M 4 5 L 5 13.8 Q 5.1 14.5 6 14.5 L 10 14.5 Q 10.9 14.5 11 13.8 L 12 5 Z" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1" stroke-linejoin="round"/>
  <rect x="3" y="3" width="10" height="2" rx="0.8" fill="{C['plat_hi']}" stroke="{C['stroke']}" stroke-width="1"/>
  <line x1="6.5" y1="1.5" x2="9.5" y2="1.5" stroke="{C['stroke']}" stroke-width="1.2" stroke-linecap="round"/>
  <line x1="6.8" y1="7" x2="7" y2="12.5" stroke="{C['stroke_in']}" stroke-width="1" stroke-linecap="round"/>
  <line x1="9.2" y1="7" x2="9" y2="12.5" stroke="{C['stroke_in']}" stroke-width="1" stroke-linecap="round"/>"""
        return wrap_svg(16, body, lod=3)


ICONS = [
    ("folder-default",  "folder",   make_folder),
    ("drive-internal",  "hdd",      make_hdd),
    ("system-settings", "settings", make_settings),
    ("app-terminal",    "terminal", make_terminal),
    ("system-trash",    "trash",    make_trash),
]


def main():
    for d in ("svg/lod1", "svg/lod2", "svg/lod3_24", "svg/lod3_16"):
        os.makedirs(os.path.join(OUT_DIR, d), exist_ok=True)
    for canonical, sys_name, fn in ICONS:
        with open(os.path.join(OUT_DIR, "svg/lod1", f"{canonical}.svg"), "w") as f:
            f.write(fn(1, 192))
        with open(os.path.join(OUT_DIR, "svg/lod2", f"{canonical}.svg"), "w") as f:
            f.write(fn(2, 48))
        with open(os.path.join(OUT_DIR, "svg/lod3_24", f"{canonical}.svg"), "w") as f:
            f.write(fn(3, 24))
        with open(os.path.join(OUT_DIR, "svg/lod3_16", f"{canonical}.svg"), "w") as f:
            f.write(fn(3, 16))
    print("Generated 20 organic v2.1 pilot SVGs.")


if __name__ == "__main__":
    main()
