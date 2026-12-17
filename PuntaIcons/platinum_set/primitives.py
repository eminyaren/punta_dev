#!/usr/bin/env python3
"""Shared organic 30-deg isometric SVG primitives for Platinum Neo-Classic v2.4."""

import math

C = {
    "plat_hi":    "#F5F5F5",
    "plat_light": "#EAEAEA",
    "plat_mid":   "#D6D6D6",
    "plat_dark":  "#A8A8A8",
    "plat_deep":  "#8D8D8D",
    "blue_hi":    "#C4C4E6",
    "blue_light": "#B0B0D8",
    "blue_mid":   "#8C8CB8",
    "blue_dark":  "#5C5C8A",
    "cream_light":"#FEFEFA",
    "cream_mid":  "#F2E8C4",
    "cream_dark": "#D4C38B",
    "anth_light": "#505050",
    "anth_mid":   "#3F3F3F",
    "anth_dark":  "#232323",
    "stroke":     "#464646",
    "stroke_in":  "#787878",
    "green":      "#548700",
    "green_led":  "#89D66A",
    "coral":      "#C46D6D",
    "coral_dark": "#9E4E4E",
    "cyan":       "#87B3B3",
    "cyan_dark":  "#5F8C8C",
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
        segs.append((f"M {a[0]:.2f} {a[1]:.2f}" if i == 0 else f"L {a[0]:.2f} {a[1]:.2f}"))
        segs.append(f"Q {p_curr[0]:.2f} {p_curr[1]:.2f} {b[0]:.2f} {b[1]:.2f}")
    segs.append("Z")
    return " ".join(segs)


def poly_d(pts):
    return "M " + " L ".join(f"{x:.2f} {y:.2f}" for x, y in pts) + " Z"


def open_path_d(pts):
    return "M " + " L ".join(f"{x:.2f} {y:.2f}" for x, y in pts)


def path_el(d, fill="none", stroke="none", sw=0, opacity=None, extra=""):
    op = f' opacity="{opacity}"' if opacity is not None else ""
    st = f' stroke="{stroke}" stroke-width="{sw:.2f}" stroke-linejoin="round" stroke-linecap="round"' if stroke != "none" and sw > 0 else ""
    return f'  <path d="{d}" fill="{fill}"{st}{op}{extra}/>'


def line_el(p1, p2, stroke, sw, opacity=None):
    op = f' opacity="{opacity}"' if opacity is not None else ""
    return f'  <line x1="{p1[0]:.2f}" y1="{p1[1]:.2f}" x2="{p2[0]:.2f}" y2="{p2[1]:.2f}" stroke="{stroke}" stroke-width="{sw:.2f}" stroke-linecap="round"{op}/>'


def iso_ellipse_pts(p, Lc, Rc, Z, rL, rR, n=36):
    return [p(Lc + rL * math.cos(2.0 * math.pi * i / n),
              Rc + rR * math.sin(2.0 * math.pi * i / n), Z) for i in range(n)]


def iso_left_circle_pts(p, Lc, R, Zc, rL, rZ, n=32):
    """Circle lying on the left-front plane (constant R)."""
    return [p(Lc + rL * math.cos(2.0 * math.pi * i / n),
              R, Zc + rZ * math.sin(2.0 * math.pi * i / n)) for i in range(n)]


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
      <stop offset="0%" stop-color="#E4E4E4"/>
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
    <linearGradient id="creamTop" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FAF3DA"/>
      <stop offset="100%" stop-color="#EFE3B8"/>
    </linearGradient>
    <linearGradient id="creamLeft" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#EFE3B8"/>
      <stop offset="100%" stop-color="#DFCE98"/>
    </linearGradient>
    <linearGradient id="creamRight" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#D4C38B"/>
      <stop offset="100%" stop-color="#BFA96E"/>
    </linearGradient>
    <linearGradient id="creamPage" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFFDF8"/>
      <stop offset="100%" stop-color="#F2E9CC"/>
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
    <linearGradient id="discGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#F7F7FA"/>
      <stop offset="35%" stop-color="#E0E4F0"/>
      <stop offset="65%" stop-color="#D7EAEA"/>
      <stop offset="100%" stop-color="#EAEAF2"/>
    </linearGradient>
  </defs>"""


def wrap_svg(size, body, lod=1):
    defs = common_defs(lod) + "\n" if lod in (1, 2) else ""
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">
{defs}{body}
</svg>
"""


_CLIP_COUNTER = 0


def rounded_iso_box(p, L0, L1, R0, R1, Z0, Z1, r_outer,
                    f_top="url(#platTop)", f_left="url(#platLeft)", f_right="url(#platRight)",
                    sw_out=2.2, sw_in=1.1, bevel=True, draw_outline=True):
    global _CLIP_COUNTER
    _CLIP_COUNTER += 1
    v000 = p(L0, R0, Z0)
    v100 = p(L1, R0, Z0)
    v010 = p(L0, R1, Z0)
    v001 = p(L0, R0, Z1)
    v101 = p(L1, R0, Z1)
    v011 = p(L0, R1, Z1)
    v111 = p(L1, R1, Z1)

    sil_pts = [v000, v100, v101, v111, v011, v010]
    sil_d = rounded_poly_d(sil_pts, r_outer)

    cid = f"cbox_{_CLIP_COUNTER}"
    elems = [f'  <clipPath id="{cid}"><path d="{sil_d}"/></clipPath>']
    elems.append(f'  <g clip-path="url(#{cid})">')
    elems.append(path_el(poly_d([v001, v101, v111, v011]), fill=f_top))
    elems.append(path_el(poly_d([v000, v100, v101, v001]), fill=f_left))
    elems.append(path_el(poly_d([v000, v010, v011, v001]), fill=f_right))

    if sw_in > 0:
        elems.append(line_el(v000, v001, C["stroke_in"], sw_in, 0.50))
        elems.append(line_el(v001, v011, C["stroke_in"], sw_in, 0.45))
        elems.append(line_el(v001, v101, C["stroke_in"], sw_in, 0.35))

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
