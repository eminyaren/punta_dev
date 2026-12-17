#!/usr/bin/env python3
"""
Platinum Neo-Classic v3.3 — Front-facing 2.5D Terminal Icon Preview (192 px – 16 px)
Matches the sleek front-facing 2.5D family (PuntaPlayer, PuntaActivity, PuntaDiskUtility).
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
from primitives import C, poly_d, open_path_d, path_el, line_el, wrap_svg


def make_terminal_front(lod, size):
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []
        # Soft ground shadow
        parts.append(f'  <ellipse cx="{96*s:.1f}" cy="{168*s:.1f}" rx="{74*s:.1f}" ry="{8.5*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.17 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')
        # Subtle 3D bottom bezel depth
        parts.append(f'  <rect x="{20*s:.1f}" y="{40*s:.1f}" width="{152*s:.1f}" height="{122*s:.1f}" rx="{14*s:.1f}" fill="url(#platRight)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        # Main front-facing Platinum terminal frame
        parts.append(f'  <rect x="{20*s:.1f}" y="{32*s:.1f}" width="{152*s:.1f}" height="{122*s:.1f}" rx="{13*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        if lod == 1:
            parts.append(line_el((32*s, 35.5*s), (160*s, 35.5*s), C["white"], 2.0, 0.72))
        # Recessed glossy dark anthracite terminal viewport
        parts.append(f'  <rect x="{32*s:.1f}" y="{44*s:.1f}" width="{128*s:.1f}" height="{96*s:.1f}" rx="{8*s:.1f}" fill="url(#crtGlass)" stroke="{C["stroke"]}" stroke-width="{1.5*s:.2f}"/>')
        # Classic subtle top title strip inside terminal screen (LOD 1)
        if lod == 1:
            tbar = (f"M {32*s:.1f} {52*s:.1f} Q {32*s:.1f} {44*s:.1f} {40*s:.1f} {44*s:.1f} "
                    f"L {152*s:.1f} {44*s:.1f} Q {160*s:.1f} {44*s:.1f} {160*s:.1f} {52*s:.1f} "
                    f"L {160*s:.1f} {59*s:.1f} L {32*s:.1f} {59*s:.1f} Z")
            parts.append(path_el(tbar, fill=C["anth_light"], opacity=0.72))
            parts.append(f'  <rect x="{40*s:.1f}" y="{48.5*s:.1f}" width="{7*s:.1f}" height="{7*s:.1f}" rx="{1.5*s:.1f}" fill="{C["plat_mid"]}" opacity="0.8"/>')
            # Subtle diagonal glass sheen
            parts.append(path_el(poly_d([(34*s, 59*s), (158*s, 59*s), (158*s, 78*s), (34*s, 98*s)]), fill=C["white"], opacity=0.05))
        # Bold glowing green >_ prompt
        ch = [(54*s, 80*s), (78*s, 98*s), (54*s, 116*s)]
        sw_glow = (11.0 if lod == 1 else 5.0) * s
        sw_fg   = (6.5 if lod == 1 else 3.2) * s
        parts.append(path_el(open_path_d(ch), fill="none", stroke=C["green"], sw=sw_glow, opacity=0.35))
        parts.append(line_el((90*s, 116*s), (124*s, 116*s), C["green"], sw_glow, 0.35))
        parts.append(path_el(open_path_d(ch), fill="none", stroke=C["green_led"], sw=sw_fg))
        parts.append(line_el((90*s, 116*s), (124*s, 116*s), C["green_led"], sw_fg))
        # Tiny green power LED at bottom-right of bezel
        parts.append(f'  <circle cx="{152*s:.1f}" cy="{147*s:.1f}" r="{3.2*s:.1f}" fill="{C["green_led"]}" stroke="{C["green"]}" stroke-width="{1.0*s:.2f}"/>')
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


def main():
    tmp = os.path.join(SCRIPT_DIR, "terminal_front_tmp")
    os.makedirs(tmp, exist_ok=True)
    for tag, lod, sz in [("lod1", 1, 192), ("lod2", 2, 48), ("lod3_24", 3, 24), ("lod3_16", 3, 16)]:
        with open(os.path.join(tmp, f"{tag}.svg"), "w") as f:
            f.write(make_terminal_front(lod, sz))

    targets = [("192x192",192,"lod1"),("96x96",96,"lod1"),("48x48",48,"lod2"),("32x32",32,"lod2"),("24x24",24,"lod3_24"),("16x16",16,"lod3_16")]
    jobs = [(os.path.join(tmp, f"{ld}.svg"), os.path.join(tmp, f"{b}.png"), sz) for b, sz, ld in targets]
    def run_job(j):
        subprocess.run(["inkscape", j[0], f"--export-filename={j[1]}", f"--export-width={j[2]}", f"--export-height={j[2]}"],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with ThreadPoolExecutor(max_workers=6) as ex:
        list(ex.map(run_job, jobs))

    art = "/home/eminyaren/.gemini/antigravity/brain/78aa01cd-b526-4e0d-9cf1-053e52a2bc03"
    reg  = (glob.glob("/usr/share/fonts/**/NotoSans-Regular.ttf", recursive=True) + glob.glob("/usr/share/fonts/**/*.ttf", recursive=True))[0]
    bold = (glob.glob("/usr/share/fonts/**/NotoSans-Bold.ttf", recursive=True) + [reg])[0]
    ft, fs, fl = ImageFont.truetype(bold, 20), ImageFont.truetype(bold, 14), ImageFont.truetype(reg, 12)

    W, H = 680, 480
    img = Image.new("RGBA", (W, H), (221, 221, 221, 255))
    draw = ImageDraw.Draw(img)
    draw.rectangle([0, 0, W, 50], fill=(204, 204, 204, 255))
    draw.line([0, 50, W, 50], fill=(90, 90, 90, 255), width=2)
    draw.text((22, 13), "Platinum Neo-Classic — Karşıdan Terminal (PuntaTerminal)", fill=(34, 34, 34, 255), font=ft)

    draw.rounded_rectangle([24, 68, W - 24, 304], radius=12, fill=(234, 234, 234, 255), outline=(192, 192, 192, 255), width=1)
    img.alpha_composite(Image.open(os.path.join(tmp, "192x192.png")).convert("RGBA"), (48, 86))
    img.alpha_composite(Image.open(os.path.join(tmp, "96x96.png")).convert("RGBA"),   (280, 110))
    img.alpha_composite(Image.open(os.path.join(tmp, "48x48.png")).convert("RGBA"),   (418, 134))
    img.alpha_composite(Image.open(os.path.join(tmp, "32x32.png")).convert("RGBA"),   (488, 150))
    img.alpha_composite(Image.open(os.path.join(tmp, "24x24.png")).convert("RGBA"),   (544, 158))
    img.alpha_composite(Image.open(os.path.join(tmp, "16x16.png")).convert("RGBA"),   (592, 166))
    draw.text((284, 222), "96 px        48      32     24    16", fill=(100, 100, 100, 255), font=fl)

    yd = 324
    draw.rectangle([0, yd, W, H], fill=(43, 58, 74, 255))
    draw.line([0, yd, W, yd], fill=(28, 38, 48, 255), width=2)
    draw.text((24, yd + 12), "Koyu Masaüstü / Dock Kontrast Testi (#2B3A4A)", fill=(238, 238, 238, 255), font=fs)
    img.alpha_composite(Image.open(os.path.join(tmp, "96x96.png")).convert("RGBA"), (80, yd + 42))
    img.alpha_composite(Image.open(os.path.join(tmp, "48x48.png")).convert("RGBA"), (230, yd + 70))
    img.alpha_composite(Image.open(os.path.join(tmp, "24x24.png")).convert("RGBA"), (320, yd + 84))
    img.alpha_composite(Image.open(os.path.join(tmp, "16x16.png")).convert("RGBA"), (374, yd + 92))

    ws_out = os.path.join(SCRIPT_DIR, "terminal_front_preview.png")
    img.save(ws_out)
    shutil.copy2(ws_out, os.path.join(art, "terminal_front_preview.png"))
    print("Saved terminal_front_preview.png")


if __name__ == "__main__":
    main()
