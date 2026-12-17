#!/usr/bin/env python3
"""
Platinum Neo-Classic v3.2 — PuntaInstaller (Sistem Kurucusu) Icon Preview
Aluminum hard drive + mini iridescent OS disc + bold green downward install arrow.
"""

import glob
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw, ImageFont

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
from primitives import (
    C, iso_projector, rounded_poly_d, poly_d, path_el,
    iso_ellipse_pts, wrap_svg, rounded_iso_box, soft_shadow,
)


def make_installer(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        p = iso_projector(ox=108 * s, oy=168 * s, scale=s)
        sw = 2.2 if lod == 1 else 1.25
        parts = []

        # 1. Ground shadow + iconic organic aluminum HDD base (destination disk!)
        parts.append(soft_shadow(p, -2, 108, -2, 76, lod, pad=4, r=14 * s))
        parts.append(rounded_iso_box(p, 0, 106, 0, 74, 0, 13, 10 * s,
                                     f_top="url(#platRight)", f_left="url(#platRight)", f_right="#8C8C8C",
                                     sw_out=sw, sw_in=0.9 * s, bevel=False))
        parts.append(rounded_iso_box(p, 0, 106, 0, 74, 10, 28, 11 * s,
                                     sw_out=sw, sw_in=1.1 * s, bevel=True))
        lid = [p(8, 8, 28.2), p(98, 8, 28.2), p(98, 66, 28.2), p(8, 66, 28.2)]
        parts.append(path_el(rounded_poly_d(lid, 12 * s), fill="url(#platRecess)", stroke=C["stroke_in"], sw=1.0 * s, opacity=0.8))
        platter = iso_ellipse_pts(p, 48, 37, 28.3, 22, 22)
        parts.append(path_el(poly_d(platter), fill="url(#platTop)", stroke=C["stroke_in"], sw=1.0 * s))
        # Front SATA slot + green active LED
        sata = [p(36, 0, 3.5), p(74, 0, 3.5), p(74, 0, 10.5), p(36, 0, 10.5)]
        parts.append(path_el(rounded_poly_d(sata, 2 * s), fill=C["anth_dark"]))
        led = [p(12, 0, 4), p(24, 0, 4), p(24, 0, 11.5), p(12, 0, 11.5)]
        parts.append(path_el(rounded_poly_d(led, 2 * s), fill=C["green"], stroke=C["anth_mid"], sw=0.9 * s))
        ldot = p(18, 0, 7.8)
        parts.append(f'  <circle cx="{ldot[0]:.1f}" cy="{ldot[1]:.1f}" r="{2.2*s:.1f}" fill="{C["green_led"]}"/>')

        # 2. Mini iridescent OS install CD peeking behind the top-right of the install arrow
        cdx, cdy, cdR = 122 * s, 60 * s, 30 * s
        parts.append(f'  <circle cx="{cdx:.1f}" cy="{cdy:.1f}" r="{cdR:.1f}" fill="url(#discGrad)" stroke="{C["stroke"]}" stroke-width="{sw*0.95:.2f}"/>')
        if lod == 1:
            parts.append(path_el(poly_d([(cdx, cdy), (cdx-25*s, cdy-10*s), (cdx-10*s, cdy-26*s)]), fill=C["white"], opacity=0.6))
            parts.append(path_el(poly_d([(cdx, cdy), (cdx+24*s, cdy+12*s), (cdx+10*s, cdy+26*s)]), fill=C["blue_hi"], opacity=0.45))
        parts.append(f'  <circle cx="{cdx:.1f}" cy="{cdy:.1f}" r="{10*s:.1f}" fill="{C["plat_mid"]}" stroke="{C["stroke_in"]}" stroke-width="{1.0*s:.2f}"/>')
        parts.append(f'  <circle cx="{cdx:.1f}" cy="{cdy:.1f}" r="{5.5*s:.1f}" fill="{C["white"]}" stroke="{C["stroke"]}" stroke-width="{1.1*s:.2f}"/>')

        # 3. Soft shadow cast by the install arrow onto the top of the hard drive
        ax, ay = 94 * s, 108 * s
        parts.append(f'  <ellipse cx="{ax:.1f}" cy="{(ay+8*s):.1f}" rx="{24*s:.1f}" ry="{7*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.22 if lod == 1 else 0.14}"/>')

        # 4. Bold 3D sculpted green downward Install Arrow pointing straight onto the drive!
        parts.append(f"""  <defs>
    <linearGradient id="instArrow_{size}" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#9BE07E"/>
      <stop offset="55%" stop-color="#68A328"/>
      <stop offset="100%" stop-color="#4A7A12"/>
    </linearGradient>
  </defs>""")
        # Subtle 3D thickness edge behind arrow
        arr_back = [
            (78*s, 26*s), (112*s, 26*s), (112*s, 68*s),
            (132*s, 68*s), (96*s, 112*s), (60*s, 68*s), (78*s, 68*s),
        ]
        arr_front = [
            (76*s, 22*s), (110*s, 22*s), (110*s, 64*s),
            (130*s, 64*s), (93*s, 108*s), (56*s, 64*s), (76*s, 64*s),
        ]
        parts.append(path_el(rounded_poly_d(arr_back, [6*s, 6*s, 3*s, 4*s, 5*s, 4*s, 3*s]),
                             fill="#3A630C", stroke=C["stroke"], sw=sw))
        parts.append(path_el(rounded_poly_d(arr_front, [6*s, 6*s, 3*s, 4*s, 5*s, 4*s, 3*s]),
                             fill=f"url(#instArrow_{size})", stroke=C["stroke"], sw=sw))
        if lod == 1:
            # Crisp inner highlight along top/left of arrow
            parts.append(f'  <line x1="{82*s:.1f}" y1="{26.5*s:.1f}" x2="{104*s:.1f}" y2="{26.5*s:.1f}" stroke="{C["white"]}" stroke-width="2.4" stroke-linecap="round" opacity="0.65"/>')

        return wrap_svg(size, "\n".join(parts), lod)

    # LOD 3 Flat (24px / 16px) — aluminum HDD + bold green downward install arrow!
    if size == 24:
        return wrap_svg(24, f"""  <rect x="2.5" y="13" width="19" height="8" rx="2.2" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1.4"/>
  <circle cx="17.5" cy="17" r="1.4" fill="{C['green']}"/>
  <path d="M 9.5 3 L 14.5 3 L 14.5 8.5 L 18 8.5 L 12 14.5 L 6 8.5 L 9.5 8.5 Z" fill="{C['green_led']}" stroke="{C['stroke']}" stroke-width="1.3" stroke-linejoin="round"/>""", 3)
    return wrap_svg(16, f"""  <rect x="1.5" y="9" width="13" height="5.5" rx="1.4" fill="{C['plat_mid']}" stroke="{C['stroke']}" stroke-width="1"/>
  <path d="M 6 1.8 L 10 1.8 L 10 5.5 L 12.2 5.5 L 8 10 L 3.8 5.5 L 6 5.5 Z" fill="{C['green_led']}" stroke="{C['stroke']}" stroke-width="1" stroke-linejoin="round"/>""", 3)


def main():
    for d in ("svg/lod1", "svg/lod2", "svg/lod3_24", "svg/lod3_16"):
        os.makedirs(os.path.join(SCRIPT_DIR, d), exist_ok=True)
    with open(os.path.join(SCRIPT_DIR, "svg/lod1/app_installer.svg"), "w") as f:
        f.write(make_installer(1, 192))
    with open(os.path.join(SCRIPT_DIR, "svg/lod2/app_installer.svg"), "w") as f:
        f.write(make_installer(2, 48))
    with open(os.path.join(SCRIPT_DIR, "svg/lod3_24/app_installer.svg"), "w") as f:
        f.write(make_installer(3, 24))
    with open(os.path.join(SCRIPT_DIR, "svg/lod3_16/app_installer.svg"), "w") as f:
        f.write(make_installer(3, 16))

    targets = [("192x192",192,"lod1"),("96x96",96,"lod1"),("48x48",48,"lod2"),("32x32",32,"lod2"),("24x24",24,"lod3_24"),("16x16",16,"lod3_16")]
    jobs = []
    for b, sz, ld in targets:
        os.makedirs(os.path.join(SCRIPT_DIR, "png", b), exist_ok=True)
        jobs.append((os.path.join(SCRIPT_DIR, "svg", ld, "app_installer.svg"),
                     os.path.join(SCRIPT_DIR, "png", b, "app_installer.png"), sz))

    def run_job(j):
        subprocess.run(["inkscape", j[0], f"--export-filename={j[1]}", f"--export-width={j[2]}", f"--export-height={j[2]}"],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with ThreadPoolExecutor(max_workers=6) as ex:
        list(ex.map(run_job, jobs))

    # Build crisp preview card
    art = "/home/eminyaren/.gemini/antigravity/brain/78aa01cd-b526-4e0d-9cf1-053e52a2bc03"
    reg  = (glob.glob("/usr/share/fonts/**/NotoSans-Regular.ttf", recursive=True) + glob.glob("/usr/share/fonts/**/*.ttf", recursive=True))[0]
    bold = (glob.glob("/usr/share/fonts/**/NotoSans-Bold.ttf", recursive=True) + [reg])[0]
    ft, fs, fl = ImageFont.truetype(bold, 20), ImageFont.truetype(bold, 14), ImageFont.truetype(reg, 12)

    W, H = 680, 480
    img = Image.new("RGBA", (W, H), (221, 221, 221, 255))
    draw = ImageDraw.Draw(img)
    draw.rectangle([0, 0, W, 50], fill=(204, 204, 204, 255))
    draw.line([0, 50, W, 50], fill=(90, 90, 90, 255), width=2)
    draw.text((22, 13), "Platinum Neo-Classic — PuntaInstaller (Sistem Kurucusu)", fill=(34, 34, 34, 255), font=ft)

    draw.rounded_rectangle([24, 68, W - 24, 304], radius=12, fill=(234, 234, 234, 255), outline=(192, 192, 192, 255), width=1)
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/192x192/app_installer.png")).convert("RGBA"), (48, 86))
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/96x96/app_installer.png")).convert("RGBA"),   (280, 110))
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/48x48/app_installer.png")).convert("RGBA"),   (418, 134))
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/32x32/app_installer.png")).convert("RGBA"),   (488, 150))
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/24x24/app_installer.png")).convert("RGBA"),   (544, 158))
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/16x16/app_installer.png")).convert("RGBA"),   (592, 166))
    draw.text((284, 222), "96 px        48      32     24    16", fill=(100, 100, 100, 255), font=fl)

    # Dark desktop contrast strip
    yd = 324
    draw.rectangle([0, yd, W, H], fill=(43, 58, 74, 255))
    draw.line([0, yd, W, yd], fill=(28, 38, 48, 255), width=2)
    draw.text((24, yd + 12), "Koyu Masaüstü / Dock Kontrast Testi (#2B3A4A)", fill=(238, 238, 238, 255), font=fs)
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/96x96/app_installer.png")).convert("RGBA"), (80, yd + 42))
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/48x48/app_installer.png")).convert("RGBA"), (230, yd + 70))
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/24x24/app_installer.png")).convert("RGBA"), (320, yd + 84))
    img.alpha_composite(Image.open(os.path.join(SCRIPT_DIR, "png/16x16/app_installer.png")).convert("RGBA"), (374, yd + 92))

    ws_out = os.path.join(SCRIPT_DIR, "installer_preview.png")
    img.save(ws_out)
    shutil.copy2(ws_out, os.path.join(art, "installer_preview.png"))
    print("Saved installer_preview.png")


if __name__ == "__main__":
    main()
