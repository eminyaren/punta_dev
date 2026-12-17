#!/usr/bin/env python3
"""
Platinum Neo-Classic v3.1 — Bespoke File-Type Visual Archetypes (141 extensions x 6 sizes)
Distinct visual pictograms on front-facing 2.5D Platinum documents:
  - archive (zip, 7z, tar, gz, rar...): metallic zipper track + pull tab
  - sheet   (xls, xlsx, ods, csv...):   green-header spreadsheet grid
  - word    (doc, docx, odt, rtf...):   embedded picture frame + wrapped text lines
  - pdf     (pdf, ps):                  distinct coral-red PDF ribbon emblem
  - iso     (iso, cue):                 iridescent mini CD disc on page
  - diskimg (dmg, img, qcow2, vdi...):  classic 3.5" floppy disk on page
  - image   (png, jpg, gif, raw...):    framed mountain & sun photo
  - vector  (svg, ai, eps, cdr):        Bezier curve + anchor points & handles
  - audio   (mp3, wav, flac, ogg...):   beamed musical note
  - video   (mp4, mkv, mov, avi...):    film frame + play button
  - code    (c, h, js, html, json...):  cyan </> code brackets
  - script  (sh, py, bash, ps1...):     green >_ terminal prompt
  - pkgfile (deb, rpm, pkg, fpak...):   mini package cube
  - font    (ttf, otf, woff...):        classic serif "Aa" glyph
  - binary  (bin, elf, so, dll...):     anthracite microchip / gear
  - text    (txt, md, log, nfo):        clean horizontal text lines

At 16x16 and 24x24 (LOD 3 flat), NO illegible text label boxes are drawn —
only the crisp, unmistakable category pictogram!
"""

import glob
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw, ImageFont

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT  = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
PUNTA_DIR  = os.path.join(REPO_ROOT, "Punta Icons")

sys.path.insert(0, SCRIPT_DIR)
from primitives import C, rounded_poly_d, poly_d, open_path_d, path_el, line_el, wrap_svg

# Archetype badge colors (used ONLY on 48/96/192 px; 16/24 px have NO text badge box)
ARCH_COLORS = {
    "archive": ("#8787B3", "#5C5C8A"),
    "sheet":   ("#548700", "#3C6300"),
    "word":    ("#6A84B8", "#4A6294"),
    "pdf":     ("#C46D6D", "#9E4E4E"),
    "iso":     ("#729BA8", "#4F7582"),
    "diskimg": ("#6E829E", "#4C5E78"),
    "image":   ("#B58952", "#8C6536"),
    "vector":  ("#C27A54", "#965838"),
    "audio":   ("#8B6E9E", "#644A75"),
    "video":   ("#7C6BA8", "#564780"),
    "code":    ("#5F9494", "#406E6E"),
    "script":  ("#548700", "#3C6300"),
    "pkgfile": ("#B5765C", "#8C543E"),
    "font":    ("#78788C", "#545466"),
    "binary":  ("#555555", "#383838"),
    "text":    ("#808080", "#5C5C5C"),
}

EXT_TO_ARCH = {
    **{e: "archive" for e in ["zip","7z","tar","gz","bz2","xz","zst","rar"]},
    **{e: "sheet"   for e in ["xls","xlsx","ods","csv","tsv","nmbr"]},
    **{e: "word"    for e in ["doc","docx","odt","rtf","pages","epub","djvu"]},
    **{e: "pdf"     for e in ["pdf","ps"]},
    **{e: "iso"     for e in ["iso","cue"]},
    **{e: "diskimg" for e in ["dmg","img","qcow2","vdi","vmdk"]},
    **{e: "image"   for e in ["png","jpg","jpeg","gif","bmp","webp","tiff","tga","ico","raw","arw","cr2","cr3","dng","nef","orf","raf"]},
    **{e: "vector"  for e in ["svg","ai","eps","cdr"]},
    **{e: "audio"   for e in ["mp3","wav","flac","aac","aiff","ogg","opus","m4a","midi"]},
    **{e: "video"   for e in ["mp4","mkv","mov","avi","flv","webm","wmv","m4v"]},
    **{e: "code"    for e in ["c","h","cc","cpp","hpp","m","mm","go","rs","java","js","jsx","ts","tsx","html","css","scss","php","rb","lua","sql","json","xml","yaml","yml","toml","ini","cfg","conf","env","plist","rc","ipynb","gorm","nib","xib"]},
    **{e: "script"  for e in ["sh","bash","zsh","fish","py","pyi","pyw","ps1","bat","cmd","run"]},
    **{e: "pkgfile" for e in ["deb","rpm","pkg","fpak","app"]},
    **{e: "font"    for e in ["ttf","otf","woff","woff2","bdf","fon","pcf","pfb"]},
    **{e: "binary"  for e in ["bin","elf","so","dylib","dll","lib","a","model","manager"]},
    **{e: "text"    for e in ["txt","md","log","nfo"]},
}


def artwork_iso_front(arch, lod, s):
    """Draw the bespoke visual pictogram in the upper-middle area of the upright page
    (x in [48..142], y in [42..108] on 192px canvas)."""
    col, dk = ARCH_COLORS[arch]
    sw = 2.0 * s if lod == 1 else 1.2 * s

    if arch == "archive":
        # Metallic zipper running vertically down the center-upper page + zipper slider pull!
        out = [f'  <rect x="{89*s:.1f}" y="{24*s:.1f}" width="{12*s:.1f}" height="{74*s:.1f}" rx="{2*s:.1f}" fill="{C["plat_mid"]}" stroke="{C["stroke_in"]}" stroke-width="{1.0*s:.2f}"/>']
        # Interlocking zipper teeth
        for idx, yy in enumerate(range(28, 86, 8)):
            tx = 90.5 if idx % 2 == 0 else 94.5
            out.append(f'  <rect x="{tx*s:.1f}" y="{yy*s:.1f}" width="{5.0*s:.1f}" height="{4.0*s:.1f}" rx="{0.8*s:.1f}" fill="{C["anth_light"]}"/>')
        # Metallic zipper slider body + pull tab
        out.append(f'  <rect x="{85*s:.1f}" y="{78*s:.1f}" width="{20*s:.1f}" height="{14*s:.1f}" rx="{3.5*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        out.append(f'  <rect x="{88*s:.1f}" y="{90*s:.1f}" width="{14*s:.1f}" height="{18*s:.1f}" rx="{4*s:.1f}" fill="url(#platLeft)" stroke="{C["stroke"]}" stroke-width="{sw:.2f}"/>')
        out.append(f'  <circle cx="{95*s:.1f}" cy="{101*s:.1f}" r="{3.2*s:.1f}" fill="{C["cream_mid"]}" stroke="{C["stroke_in"]}" stroke-width="{1.0*s:.2f}"/>')
        return "\n".join(out)

    if arch == "sheet":
        # Clean spreadsheet table with green header row + 3x3 cell grid
        out = [
            f'  <rect x="{52*s:.1f}" y="{54*s:.1f}" width="{86*s:.1f}" height="{52*s:.1f}" rx="{4*s:.1f}" fill="{C["white"]}" stroke="{C["stroke_in"]}" stroke-width="{1.4*s:.2f}"/>',
            f'  <path d="M {52*s:.1f} {58*s:.1f} Q {52*s:.1f} {54*s:.1f} {56*s:.1f} {54*s:.1f} L {134*s:.1f} {54*s:.1f} Q {138*s:.1f} {54*s:.1f} {138*s:.1f} {58*s:.1f} L {138*s:.1f} {67*s:.1f} L {52*s:.1f} {67*s:.1f} Z" fill="{col}"/>',
        ]
        # Horizontal & vertical grid lines
        for yy in (80, 93):
            out.append(line_el((52*s, yy*s), (138*s, yy*s), C["plat_dark"], 1.4*s))
        for xx in (76, 107):
            out.append(line_el((xx*s, 54*s), (xx*s, 106*s), C["plat_dark"], 1.4*s))
        # Subtle green tinted numeric cells
        out.append(f'  <rect x="{54*s:.1f}" y="{69*s:.1f}" width="{20*s:.1f}" height="{9*s:.1f}" fill="#DCEAD2"/>')
        out.append(f'  <rect x="{54*s:.1f}" y="{82*s:.1f}" width="{20*s:.1f}" height="{9*s:.1f}" fill="#DCEAD2"/>')
        return "\n".join(out)

    if arch == "word":
        # Classic Word/rich document: blue embedded picture frame on left + wrapped text lines on right & below
        out = [
            f'  <rect x="{52*s:.1f}" y="{54*s:.1f}" width="{36*s:.1f}" height="{32*s:.1f}" rx="{3.5*s:.1f}" fill="#D6E2F5" stroke="{col}" stroke-width="{1.6*s:.2f}"/>',
            path_el(poly_d([(54*s, 84*s), (65*s, 70*s), (74*s, 78*s), (80*s, 72*s), (86*s, 84*s)]), fill=col, opacity=0.85),
            f'  <circle cx="{77*s:.1f}" cy="{62*s:.1f}" r="{3.2*s:.1f}" fill="{C["cream_dark"]}"/>',
        ]
        # Text lines beside the picture frame
        for yy in (58, 69, 80):
            out.append(line_el((96*s, yy*s), (136*s, yy*s), C["plat_dark"], 3.4*s))
        # Full-width text lines underneath
        out.append(line_el((54*s, 96*s), (136*s, 96*s), C["plat_dark"], 3.4*s))
        out.append(line_el((54*s, 106*s), (118*s, 106*s), C["plat_dark"], 3.4*s))
        return "\n".join(out)

    if arch == "pdf":
        # Distinct PDF document: coral top ribbon accent + stylized trefoil/document seal emblem
        out = [
            f'  <rect x="{50*s:.1f}" y="{48*s:.1f}" width="{90*s:.1f}" height="{58*s:.1f}" rx="{6*s:.1f}" fill="#F6E6E6" stroke="{col}" stroke-width="{1.5*s:.2f}"/>',
            # Stylized classic PDF ribbon trefoil curve
            f'  <path d="M {72*s:.1f} {93*s:.1f} C {84*s:.1f} {93*s:.1f}, {92*s:.1f} {60*s:.1f}, {95*s:.1f} {56*s:.1f} C {98*s:.1f} {52*s:.1f}, {101*s:.1f} {78*s:.1f}, {118*s:.1f} {82*s:.1f} C {124*s:.1f} {84*s:.1f}, {110*s:.1f} {92*s:.1f}, {72*s:.1f} {86*s:.1f} Z" fill="none" stroke="{col}" stroke-width="{5.2*s:.2f}" stroke-linecap="round" stroke-linejoin="round"/>',
            f'  <circle cx="{95*s:.1f}" cy="{58*s:.1f}" r="{4.2*s:.1f}" fill="{col}"/>',
        ]
        return "\n".join(out)

    if arch == "iso":
        # Iridescent mini CD disc centered on page!
        cx, cy, R = 95 * s, 77 * s, 29 * s
        out = [
            f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="url(#discGrad)" stroke="{C["stroke"]}" stroke-width="{1.8*s:.2f}"/>',
            path_el(poly_d([(cx, cy), (cx-24*s, cy-12*s), (cx-10*s, cy-26*s)]), fill=C["white"], opacity=0.65),
            path_el(poly_d([(cx, cy), (cx+24*s, cy+12*s), (cx+10*s, cy+26*s)]), fill=C["blue_hi"], opacity=0.45),
            f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{11*s:.1f}" fill="{C["plat_mid"]}" stroke="{C["stroke_in"]}" stroke-width="{1.0*s:.2f}"/>',
            f'  <circle cx="{cx:.1f}" cy="{cy:.1f}" r="{6.2*s:.1f}" fill="{C["cream_light"]}" stroke="{C["stroke"]}" stroke-width="{1.3*s:.2f}"/>',
        ]
        return "\n".join(out)

    if arch == "diskimg":
        # Classic Mac OS 3.5" floppy disk centered on page!
        fl = [(67*s, 50*s), (115*s, 50*s), (123*s, 58*s), (123*s, 104*s), (67*s, 104*s)]
        out = [
            path_el(rounded_poly_d(fl, [4*s, 2*s, 2*s, 4*s, 4*s]), fill=col, stroke=C["stroke"], sw=1.8*s),
            # Silver sliding metal shutter at top
            f'  <rect x="{78*s:.1f}" y="{50*s:.1f}" width="{30*s:.1f}" height="{20*s:.1f}" rx="{2*s:.1f}" fill="url(#platTop)" stroke="{C["stroke"]}" stroke-width="{1.3*s:.2f}"/>',
            f'  <rect x="{97*s:.1f}" y="{54*s:.1f}" width="{6*s:.1f}" height="{12*s:.1f}" rx="{1*s:.1f}" fill="{dk}"/>',
            # White writable label at bottom of floppy
            f'  <rect x="{75*s:.1f}" y="{78*s:.1f}" width="{40*s:.1f}" height="{24*s:.1f}" rx="{2*s:.1f}" fill="{C["cream_light"]}" stroke="{dk}" stroke-width="{1.1*s:.2f}"/>',
            line_el((80*s, 86*s), (109*s, 86*s), C["plat_dark"], 2.0*s),
            line_el((80*s, 94*s), (102*s, 94*s), C["plat_dark"], 2.0*s),
        ]
        return "\n".join(out)

    if arch == "image":
        # Distinct framed landscape photo (cyan sky, golden sun, layered mountains)
        out = [
            f'  <rect x="{52*s:.1f}" y="{50*s:.1f}" width="{86*s:.1f}" height="{56*s:.1f}" rx="{5*s:.1f}" fill="#DCEFEF" stroke="{col}" stroke-width="{2.0*s:.2f}"/>',
            f'  <circle cx="{118*s:.1f}" cy="{65*s:.1f}" r="{7.5*s:.1f}" fill="#E6B86A"/>',
            path_el(poly_d([(54*s, 104*s), (79*s, 72*s), (98*s, 92*s), (112*s, 78*s), (136*s, 104*s)]), fill="#87A68C"),
            path_el(poly_d([(54*s, 104*s), (79*s, 72*s), (88*s, 104*s)]), fill="#6E8E74"),
        ]
        return "\n".join(out)

    if arch == "vector":
        # Distinct Vector artwork: Bezier S-curve, tangent handle lines, hollow handle circles & square anchor nodes!
        out = [
            f'  <rect x="{52*s:.1f}" y="{50*s:.1f}" width="{86*s:.1f}" height="{56*s:.1f}" rx="{5*s:.1f}" fill="#FAF4EE" stroke="{C["plat_dark"]}" stroke-width="{1.3*s:.2f}"/>',
            # Tangent handles
            line_el((64*s, 62*s), (95*s, 62*s), C["cyan_dark"], 1.8*s),
            line_el((95*s, 94*s), (126*s, 94*s), C["cyan_dark"], 1.8*s),
            # Bold Bezier curve
            f'  <path d="M {64*s:.1f} {94*s:.1f} C {64*s:.1f} {62*s:.1f}, {126*s:.1f} {94*s:.1f}, {126*s:.1f} {62*s:.1f}" fill="none" stroke="{col}" stroke-width="{4.0*s:.2f}" stroke-linecap="round"/>',
            # Handle circles
            f'  <circle cx="{95*s:.1f}" cy="{62*s:.1f}" r="{3.8*s:.1f}" fill="{C["white"]}" stroke="{C["cyan_dark"]}" stroke-width="{1.8*s:.2f}"/>',
            f'  <circle cx="{95*s:.1f}" cy="{94*s:.1f}" r="{3.8*s:.1f}" fill="{C["white"]}" stroke="{C["cyan_dark"]}" stroke-width="{1.8*s:.2f}"/>',
            # Square anchor nodes
            f'  <rect x="{59.5*s:.1f}" y="{89.5*s:.1f}" width="{9*s:.1f}" height="{9*s:.1f}" rx="{1.2*s:.1f}" fill="{C["white"]}" stroke="{col}" stroke-width="{2.0*s:.2f}"/>',
            f'  <rect x="{121.5*s:.1f}" y="{57.5*s:.1f}" width="{9*s:.1f}" height="{9*s:.1f}" rx="{1.2*s:.1f}" fill="{C["white"]}" stroke="{col}" stroke-width="{2.0*s:.2f}"/>',
        ]
        return "\n".join(out)

    if arch == "audio":
        # Crisp beamed musical note
        stem = poly_d([(82*s, 92*s), (82*s, 58*s), (116*s, 52*s), (116*s, 86*s),
                       (110*s, 86*s), (110*s, 61*s), (88*s, 65*s), (88*s, 92*s)])
        return (path_el(stem, fill=col)
                + f'\n  <ellipse cx="{78*s:.1f}" cy="{94*s:.1f}" rx="{9.5*s:.1f}" ry="{7*s:.1f}" fill="{col}" transform="rotate(-15 {78*s:.1f} {94*s:.1f})"/>'
                + f'\n  <ellipse cx="{106*s:.1f}" cy="{88*s:.1f}" rx="{9.5*s:.1f}" ry="{7*s:.1f}" fill="{col}" transform="rotate(-15 {106*s:.1f} {88*s:.1f})"/>')

    if arch == "video":
        # Rounded film/media screen with bold play triangle
        play = rounded_poly_d([(86*s, 66*s), (110*s, 78*s), (86*s, 90*s)], 2.5*s)
        return (f'  <rect x="{56*s:.1f}" y="{52*s:.1f}" width="{78*s:.1f}" height="{52*s:.1f}" rx="{7*s:.1f}" fill="{col}" stroke="{dk}" stroke-width="{1.6*s:.2f}"/>'
                + "\n" + path_el(play, fill=C["white"]))

    if arch == "code":
        # Crisp </> brackets
        l_br = open_path_d([(76*s, 64*s), (60*s, 78*s), (76*s, 92*s)])
        r_br = open_path_d([(114*s, 64*s), (130*s, 78*s), (114*s, 92*s)])
        return (path_el(l_br, fill="none", stroke=col, sw=5.5*s)
                + "\n" + path_el(r_br, fill="none", stroke=col, sw=5.5*s)
                + "\n" + line_el((101*s, 60*s), (89*s, 96*s), dk, 4.8*s))

    if arch == "script":
        # Dark mini terminal console box with green >_
        ch = open_path_d([(68*s, 68*s), (82*s, 78*s), (68*s, 88*s)])
        return (f'  <rect x="{56*s:.1f}" y="{54*s:.1f}" width="{78*s:.1f}" height="{48*s:.1f}" rx="{6*s:.1f}" fill="{C["anth_dark"]}" stroke="{C["stroke"]}" stroke-width="{1.5*s:.2f}"/>'
                + "\n" + path_el(ch, fill="none", stroke=C["green_led"], sw=4.8*s)
                + "\n" + line_el((92*s, 88*s), (112*s, 88*s), C["green_led"], 4.8*s))

    if arch == "pkgfile":
        # Mini cardboard/coral taped package cube on page
        box = [(71*s, 66*s), (95*s, 54*s), (119*s, 66*s), (119*s, 92*s), (95*s, 104*s), (71*s, 92*s)]
        return (path_el(rounded_poly_d(box, 3*s), fill=C["cream_mid"], stroke=C["stroke"], sw=1.8*s)
                + "\n" + path_el(poly_d([(71*s, 66*s), (95*s, 54*s), (119*s, 66*s), (95*s, 78*s)]), fill=C["cream_light"])
                + "\n" + line_el((95*s, 78*s), (95*s, 104*s), C["stroke_in"], 1.6*s)
                + "\n" + line_el((83*s, 60*s), (107*s, 72*s), col, 5.5*s))

    if arch == "font":
        return f'  <text x="{95*s:.1f}" y="{83*s:.1f}" fill="{dk}" font-family="DejaVu Serif, Georgia, serif" font-weight="bold" font-size="{44*s:.1f}" text-anchor="middle" dominant-baseline="central">Aa</text>'

    if arch == "binary":
        # Crisp microchip / gear binary badge
        out = [f'  <rect x="{74*s:.1f}" y="{57*s:.1f}" width="{42*s:.1f}" height="{42*s:.1f}" rx="{6*s:.1f}" fill="{col}" stroke="{dk}" stroke-width="{1.8*s:.2f}"/>',
               f'  <rect x="{84*s:.1f}" y="{67*s:.1f}" width="{22*s:.1f}" height="{22*s:.1f}" rx="{3*s:.1f}" fill="{C["plat_mid"]}"/>']
        for d in (66, 78, 90):
            out.append(line_el((64*s, d*s), (74*s, d*s), dk, 3.0*s))
            out.append(line_el((116*s, d*s), (126*s, d*s), dk, 3.0*s))
        return "\n".join(out)

    # text (default): clean horizontal lines
    return "\n".join(line_el((54*s, yy*s), (x2*s, yy*s), C["plat_dark"], (3.8 if lod == 1 else 2.0))
                     for yy, x2 in [(60, 128), (74, 136), (88, 136), (102, 118)])


def artwork_flat_small(arch, size):
    """Crisp pixel-aligned flat pictograms for 24x24 and 16x16 — ZERO illegible text label boxes!"""
    col, dk = ARCH_COLORS[arch]
    if size == 24:
        if arch == "archive":
            return f'<line x1="12" y1="4.5" x2="12" y2="14" stroke="{C["anth_light"]}" stroke-width="2" stroke-dasharray="1.8 1.5"/><rect x="10" y="13.5" width="4" height="4.5" rx="1" fill="{col}" stroke="{C["stroke"]}" stroke-width="1"/>'
        if arch == "sheet":
            return f'<rect x="7.2" y="9" width="9.6" height="8.5" rx="1" fill="{C["white"]}" stroke="{C["stroke_in"]}" stroke-width="1"/><rect x="7.2" y="9" width="9.6" height="2.8" fill="{col}"/><line x1="12" y1="9" x2="12" y2="17.5" stroke="{C["plat_dark"]}" stroke-width="1"/><line x1="7.2" y1="14.5" x2="16.8" y2="14.5" stroke="{C["plat_dark"]}" stroke-width="1"/>'
        if arch == "word":
            return f'<rect x="7.2" y="9" width="4.5" height="4.5" rx="0.7" fill="{col}"/><line x1="13.2" y1="10" x2="16.8" y2="10" stroke="{C["plat_dark"]}" stroke-width="1.4"/><line x1="13.2" y1="13" x2="16.8" y2="13" stroke="{C["plat_dark"]}" stroke-width="1.4"/><line x1="7.2" y1="16.5" x2="16.8" y2="16.5" stroke="{C["plat_dark"]}" stroke-width="1.4"/>'
        if arch == "pdf":
            return f'<path d="M 8 16.5 C 10.5 16.5, 11.5 9.5, 12 9.5 C 12.5 9.5, 13.5 14.5, 16 15 C 14 16.5, 10 16, 8 16.5 Z" fill="none" stroke="{col}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
        if arch == "iso":
            return f'<circle cx="12" cy="13.5" r="4.5" fill="{C["plat_light"]}" stroke="{col}" stroke-width="1.3"/><circle cx="12" cy="13.5" r="1.4" fill="{C["cream_light"]}" stroke="{C["stroke"]}" stroke-width="0.9"/>'
        if arch == "diskimg":
            return f'<rect x="7.8" y="9.2" width="8.4" height="8.4" rx="1" fill="{col}" stroke="{C["stroke"]}" stroke-width="1"/><rect x="9.8" y="9.2" width="4.4" height="3.2" fill="{C["plat_hi"]}"/><rect x="9.5" y="14" width="5" height="3.2" fill="{C["cream_light"]}"/>'
        if arch == "image":
            return f'<rect x="7.2" y="9.2" width="9.6" height="8.2" rx="1" fill="#DCEFEF" stroke="{col}" stroke-width="1.2"/><polygon points="7.8,16.8 10.8,12.5 13,15 14.4,13.5 16.2,16.8" fill="#6E8E74"/><circle cx="14.5" cy="11.2" r="1" fill="#E6B86A"/>'
        if arch == "vector":
            return f'<path d="M 8 16.5 C 8 10, 16 16.5, 16 10" fill="none" stroke="{col}" stroke-width="1.8" stroke-linecap="round"/><rect x="6.8" y="15.3" width="2.4" height="2.4" fill="{C["white"]}" stroke="{col}" stroke-width="1"/><rect x="14.8" y="8.8" width="2.4" height="2.4" fill="{C["white"]}" stroke="{col}" stroke-width="1"/>'
        if arch == "audio":
            return f'<path d="M 10.2 16.5 L 10.2 10.5 L 15 9.5 L 15 15.5" fill="none" stroke="{col}" stroke-width="1.5" stroke-linecap="round"/><circle cx="9.2" cy="16.5" r="1.4" fill="{col}"/><circle cx="14" cy="15.5" r="1.4" fill="{col}"/>'
        if arch == "video":
            return f'<rect x="7.5" y="9.5" width="9" height="7.5" rx="1.4" fill="{col}"/><polygon points="10.8,11.2 14.5,13.2 10.8,15.2" fill="{C["white"]}"/>'
        if arch == "code":
            return f'<polyline points="10.2,10.5 7.5,13.2 10.2,16" fill="none" stroke="{col}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/><polyline points="13.8,10.5 16.5,13.2 13.8,16" fill="none" stroke="{col}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>'
        if arch == "script":
            return f'<rect x="7.2" y="9.5" width="9.6" height="7.8" rx="1.2" fill="{C["anth_dark"]}"/><polyline points="9,11.5 11.2,13.3 9,15.1" fill="none" stroke="{C["green_led"]}" stroke-width="1.3" stroke-linecap="round"/><line x1="12.5" y1="15.1" x2="15" y2="15.1" stroke="{C["green_led"]}" stroke-width="1.3" stroke-linecap="round"/>'
        if arch == "pkgfile":
            return f'<rect x="8" y="9.5" width="8" height="7.5" rx="1.2" fill="{C["cream_mid"]}" stroke="{C["stroke"]}" stroke-width="1.1"/><rect x="10.8" y="9.8" width="2.4" height="3.5" fill="{col}"/>'
        if arch == "font":
            return f'<text x="12" y="15.5" fill="{dk}" font-family="DejaVu Serif, serif" font-weight="bold" font-size="9" text-anchor="middle">A</text>'
        if arch == "binary":
            return f'<rect x="8.5" y="10" width="7" height="7" rx="1.2" fill="{col}"/><rect x="10.5" y="12" width="3" height="3" fill="{C["plat_mid"]}"/>'
        return f'<line x1="7.5" y1="10.5" x2="16.5" y2="10.5" stroke="{C["plat_dark"]}" stroke-width="1.5" stroke-linecap="round"/><line x1="7.5" y1="13.8" x2="16.5" y2="13.8" stroke="{C["plat_dark"]}" stroke-width="1.5" stroke-linecap="round"/><line x1="7.5" y1="17" x2="13.5" y2="17" stroke="{C["plat_dark"]}" stroke-width="1.5" stroke-linecap="round"/>'

    # 16x16 ultra-clean flat pictograms (NO badge box!)
    if arch == "archive":
        return f'<line x1="8" y1="3" x2="8" y2="10" stroke="{C["anth_light"]}" stroke-width="1.5" stroke-dasharray="1.3 1.2"/><rect x="6.6" y="9.5" width="2.8" height="3" rx="0.6" fill="{col}"/>'
    if arch == "sheet":
        return f'<rect x="4.8" y="6.2" width="6.4" height="6" fill="{C["white"]}" stroke="{C["stroke_in"]}" stroke-width="0.8"/><rect x="4.8" y="6.2" width="6.4" height="2" fill="{col}"/><line x1="8" y1="6.2" x2="8" y2="12.2" stroke="{C["plat_dark"]}" stroke-width="0.8"/>'
    if arch == "word":
        return f'<rect x="4.8" y="6.5" width="3" height="3" fill="{col}"/><line x1="8.8" y1="7.2" x2="11.2" y2="7.2" stroke="{C["plat_dark"]}" stroke-width="1.1"/><line x1="4.8" y1="11.2" x2="11.2" y2="11.2" stroke="{C["plat_dark"]}" stroke-width="1.1"/>'
    if arch == "pdf":
        return f'<path d="M 5.2 11.2 C 7 11.2, 7.8 6.5, 8 6.5 C 8.2 6.5, 9 10, 10.8 10.5" fill="none" stroke="{col}" stroke-width="1.5" stroke-linecap="round"/>'
    if arch == "iso":
        return f'<circle cx="8" cy="9.2" r="3" fill="{C["plat_light"]}" stroke="{col}" stroke-width="1"/><circle cx="8" cy="9.2" r="0.9" fill="{C["cream_light"]}"/>'
    if arch == "diskimg":
        return f'<rect x="5" y="6.2" width="6" height="6" rx="0.7" fill="{col}"/><rect x="6.5" y="6.2" width="3" height="2.2" fill="{C["plat_hi"]}"/>'
    if arch == "image":
        return f'<rect x="4.8" y="6.2" width="6.4" height="5.8" rx="0.7" fill="#DCEFEF" stroke="{col}" stroke-width="0.9"/><polygon points="5.2,11.6 7.5,8.5 9.2,10.2 10.8,11.6" fill="#6E8E74"/>'
    if arch == "vector":
        return f'<path d="M 5.2 11.2 C 5.2 6.8, 10.8 11.2, 10.8 6.8" fill="none" stroke="{col}" stroke-width="1.4" stroke-linecap="round"/><circle cx="5.2" cy="11.2" r="1" fill="{col}"/><circle cx="10.8" cy="6.8" r="1" fill="{col}"/>'
    if arch == "audio":
        return f'<path d="M 6.8 11.2 L 6.8 7.2 L 10.2 6.5 L 10.2 10.5" fill="none" stroke="{col}" stroke-width="1.2"/><circle cx="6.2" cy="11.2" r="1" fill="{col}"/><circle cx="9.6" cy="10.5" r="1" fill="{col}"/>'
    if arch == "video":
        return f'<rect x="4.8" y="6.5" width="6.4" height="5.2" rx="1" fill="{col}"/><polygon points="7.2,7.6 9.8,9.1 7.2,10.6" fill="{C["white"]}"/>'
    if arch == "code":
        return f'<polyline points="6.8,7.2 5,9.1 6.8,11" fill="none" stroke="{col}" stroke-width="1.2" stroke-linecap="round"/><polyline points="9.2,7.2 11,9.1 9.2,11" fill="none" stroke="{col}" stroke-width="1.2" stroke-linecap="round"/>'
    if arch == "script":
        return f'<rect x="4.8" y="6.5" width="6.4" height="5.2" rx="0.8" fill="{C["anth_dark"]}"/><polyline points="6,7.8 7.6,9.1 6,10.4" fill="none" stroke="{C["green_led"]}" stroke-width="1.1"/>'
    if arch == "pkgfile":
        return f'<rect x="5.2" y="6.5" width="5.6" height="5.2" rx="0.8" fill="{C["cream_mid"]}" stroke="{C["stroke"]}" stroke-width="0.8"/><rect x="7.2" y="6.7" width="1.6" height="2.4" fill="{col}"/>'
    if arch == "font":
        return f'<text x="8" y="11" fill="{dk}" font-family="DejaVu Serif, serif" font-weight="bold" font-size="6.8" text-anchor="middle">A</text>'
    if arch == "binary":
        return f'<rect x="5.5" y="6.8" width="5" height="5" rx="0.8" fill="{col}"/>'
    return f'<line x1="5" y1="7.5" x2="11" y2="7.5" stroke="{C["plat_dark"]}" stroke-width="1.1"/><line x1="5" y1="10.5" x2="9.5" y2="10.5" stroke="{C["plat_dark"]}" stroke-width="1.1"/>'


def make_doc_base_svg(arch, lod, size):
    b_col, b_dk = ARCH_COLORS[arch]
    if lod in (1, 2):
        s = size / 192.0
        sw = 2.2 if lod == 1 else 1.25
        parts = []
        parts.append(f'  <ellipse cx="{96*s:.1f}" cy="{170*s:.1f}" rx="{56*s:.1f}" ry="{8*s:.1f}" fill="{C["anth_dark"]}" opacity="{0.16 if lod == 1 else 0.11}"{" filter=\"url(#softShadow)\"" if lod == 1 else ""}/>')
        thick = [(42*s, 26*s), (126*s, 26*s), (156*s, 56*s), (156*s, 166*s), (42*s, 166*s)]
        parts.append(path_el(rounded_poly_d(thick, [9*s, 3*s, 3*s, 9*s, 9*s]), fill="url(#creamRight)", stroke=C["stroke"], sw=sw))
        front = [(38*s, 22*s), (122*s, 22*s), (152*s, 52*s), (152*s, 162*s), (38*s, 162*s)]
        parts.append(path_el(rounded_poly_d(front, [8*s, 2*s, 2*s, 8*s, 8*s]), fill="url(#creamPage)", stroke=C["stroke"], sw=sw))
        if lod == 1:
            fold_sh = poly_d([(122*s, 52*s), (152*s, 52*s), (152*s, 58*s), (126*s, 58*s)])
            parts.append(path_el(fold_sh, fill=C["cream_dark"], opacity=0.45))
        fold = rounded_poly_d([(122*s, 22*s), (122*s, 52*s), (152*s, 52*s)], [2*s, 4*s, 2*s])
        parts.append(path_el(fold, fill="url(#creamTop)", stroke=C["stroke_in"], sw=sw * 0.78))

        # Bespoke category artwork!
        parts.append(artwork_iso_front(arch, lod, s))

        # Lower extension badge pill (only on 48/96/192 px; 32px shows clean slim bar, 16/24px have NO badge box!)
        parts.append(f'  <rect x="{50*s:.1f}" y="{116*s:.1f}" width="{90*s:.1f}" height="{32*s:.1f}" rx="{6*s:.1f}" fill="{b_col}" stroke="{b_dk}" stroke-width="{1.2*s:.2f}"/>')
        return wrap_svg(size, "\n".join(parts), lod)

    if size == 24:
        return wrap_svg(24, f"""  <path d="M 5 3 L 14.5 3 L 19 7.5 L 19 20 Q 19 21 18 21 L 6 21 Q 5 21 5 20 Z" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1.4" stroke-linejoin="round"/>
  <path d="M 14.5 3 L 14.5 7.5 L 19 7.5" fill="{C['cream_mid']}" stroke="{C['stroke_in']}" stroke-width="1.1" stroke-linejoin="round"/>
  {artwork_flat_small(arch, 24)}""", 3)
    return wrap_svg(16, f"""  <path d="M 3 1.5 L 9.5 1.5 L 13 5 L 13 14 Q 13 14.5 12.2 14.5 L 3.8 14.5 Q 3 14.5 3 14 Z" fill="{C['cream_light']}" stroke="{C['stroke']}" stroke-width="1" stroke-linejoin="round"/>
  {artwork_flat_small(arch, 16)}""", 3)


def main():
    base_dir = os.path.join(SCRIPT_DIR, "doc_bases_v3")
    os.makedirs(base_dir, exist_ok=True)
    targets = [
        ("192x192", 192, 1),
        ("96x96",   96,  1),
        ("48x48",   48,  2),
        ("32x32",   32,  2),
        ("24x24",   24,  3),
        ("16x16",   16,  3),
    ]

    # 1. Rasterize all 16 bespoke archetype templates x 6 sizes = 96 tiny SVGs (~6s parallel!)
    jobs = []
    for arch in ARCH_COLORS:
        for bucket, sz, lod in targets:
            svg_p = os.path.join(base_dir, f"{arch}_{bucket}.svg")
            png_p = os.path.join(base_dir, f"{arch}_{bucket}.png")
            with open(svg_p, "w") as f:
                f.write(make_doc_base_svg(arch, lod, 192 if lod == 1 else (48 if lod == 2 else sz)))
            jobs.append((svg_p, png_p, sz))

    def run_job(j):
        subprocess.run(["inkscape", j[0], f"--export-filename={j[1]}", f"--export-width={j[2]}", f"--export-height={j[2]}"],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    with ThreadPoolExecutor(max_workers=6) as ex:
        list(ex.map(run_job, jobs))
    print(f"Rasterized {len(jobs)} bespoke file-type archetype templates.")

    bold = (glob.glob("/usr/share/fonts/**/NotoSans-Bold.ttf", recursive=True)
            + glob.glob("/usr/share/fonts/**/DejaVuSans-Bold.ttf", recursive=True)
            + glob.glob("/usr/share/fonts/**/*.ttf", recursive=True))[0]

    bases = {(arch, b): Image.open(os.path.join(base_dir, f"{arch}_{b}.png")).convert("RGBA")
             for arch in ARCH_COLORS for b, _, _ in targets}

    exts = sorted(
        fn[len("file_"):-len(".png")]
        for fn in os.listdir(os.path.join(PUNTA_DIR, "48x48"))
        if fn.startswith("file_") and fn.endswith(".png")
    )

    def render_labeled(arch, bucket, sz, ext):
        im = bases[(arch, bucket)].copy()
        if sz < 48:
            return im  # 32/24/16 px: clean pictogram only, no illegible text!
        draw = ImageDraw.Draw(im)
        lbl = ext.upper()[:5]
        s = sz / 192.0
        base_pt = 21 if len(lbl) <= 3 else (17 if len(lbl) == 4 else 14)
        fnt = ImageFont.truetype(bold, max(7, int(round(base_pt * s))))
        cx, cy = 95.0 * s, 132.0 * s
        bbox = draw.textbbox((0, 0), lbl, font=fnt)
        tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
        draw.text((cx - tw / 2.0 - bbox[0], cy - th / 2.0 - bbox[1]), lbl, fill=(255, 255, 255, 255), font=fnt)
        return im

    installed = 0
    for bucket, sz, _ in targets:
        dst_dir = os.path.join(PUNTA_DIR, bucket)
        for ext in exts:
            arch = EXT_TO_ARCH.get(ext, "text")
            im = render_labeled(arch, bucket, sz, ext)
            im.save(os.path.join(dst_dir, f"file_{ext}.png"))
            installed += 1
    print(f"Updated {installed} bespoke file_<ext> PNGs in Punta Icons/.")

    # Render comprehensive showcase sheet of all 15 bespoke archetypes!
    showcase = [
        ("zip",  "Arşiv (Fermuar)"),
        ("xlsx", "Hesap Tablosu"),
        ("docx", "Word / Zengin Belge"),
        ("pdf",  "Özel PDF Simgesi"),
        ("iso",  "ISO (CD İmajı)"),
        ("dmg",  "Disk İmajı (Disket)"),
        ("png",  "Resim (Manzara)"),
        ("svg",  "Vektör (Bezier)"),
        ("mp3",  "Ses Dosyası"),
        ("mp4",  "Video Dosyası"),
        ("c",    "Kaynak Kod"),
        ("sh",   "Betik / Shell"),
        ("deb",  "Paket Dosyası"),
        ("ttf",  "Yazı Tipi"),
        ("txt",  "Düz Metin"),
    ]
    art_dir = "/home/eminyaren/.gemini/antigravity/brain/78aa01cd-b526-4e0d-9cf1-053e52a2bc03"
    W, H = 1280, 720
    sheet = Image.new("RGBA", (W, H), (221, 221, 221, 255))
    dr = ImageDraw.Draw(sheet)
    ft = ImageFont.truetype(bold, 22)
    fs = ImageFont.truetype(bold, 13)
    dr.rectangle([0, 0, W, 54], fill=(204, 204, 204, 255))
    dr.line([0, 54, W, 54], fill=(90, 90, 90, 255), width=2)
    dr.text((24, 14), "Platinum Neo-Classic v3.1 — Özel Dosya İkonları (192 / 48 / 24 & 16 px Etiketsiz Flat)", fill=(34, 34, 34, 255), font=ft)

    for idx, (ext, desc) in enumerate(showcase):
        r, c = idx // 5, idx % 5
        tx, ty = 36 + c * 244, 72 + r * 208
        dr.rounded_rectangle([tx, ty, tx + 230, ty + 196], radius=10, fill=(234, 234, 234, 255), outline=(192, 192, 192, 255), width=1)
        dr.text((tx + 12, ty + 8), f"file_{ext} — {desc}", fill=(40, 40, 40, 255), font=fs)
        im192 = Image.open(os.path.join(PUNTA_DIR, "192x192", f"file_{ext}.png")).convert("RGBA").resize((128, 128), Image.LANCZOS)
        sheet.alpha_composite(im192, (tx + 10, ty + 38))
        sheet.alpha_composite(Image.open(os.path.join(PUNTA_DIR, "48x48", f"file_{ext}.png")).convert("RGBA"), (tx + 148, ty + 48))
        im24 = Image.open(os.path.join(PUNTA_DIR, "24x24", f"file_{ext}.png")).convert("RGBA")
        im16 = Image.open(os.path.join(PUNTA_DIR, "16x16", f"file_{ext}.png")).convert("RGBA")
        sheet.alpha_composite(im24, (tx + 146, ty + 112))
        sheet.alpha_composite(im16, (tx + 184, ty + 120))
        # Also show 2x zoom of 16px at bottom-right so user can see crispness!
        sheet.alpha_composite(im24.resize((36, 36), Image.NEAREST), (tx + 150, ty + 150))

    s_out = os.path.join(SCRIPT_DIR, "file_types_custom_v3.png")
    sheet.save(s_out)
    shutil.copy2(s_out, os.path.join(art_dir, "file_types_custom_v3.png"))
    print("Saved custom file types showcase:", s_out)


if __name__ == "__main__":
    main()
