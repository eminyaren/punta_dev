#!/usr/bin/env python3
"""Generate crisp Platinum System 7 PNG assets for OS7 Gemini Plymouth theme (zero external deps)."""
import os
import struct
import zlib

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "os7-gemini")


def write_png(path, w, h, pixels):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(pixels[y * w * 4 : (y + 1) * w * 4])

    def chunk(tag, data):
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def set_px(buf, w, h, x, y, r, g, b, a=255):
    if 0 <= x < w and 0 <= y < h:
        off = (y * w + x) * 4
        buf[off : off + 4] = bytes((r, g, b, a))


def fill_rect(buf, w, h, x0, y0, rw, rh, r, g, b, a=255):
    for y in range(max(0, y0), min(h, y0 + rh)):
        for x in range(max(0, x0), min(w, x0 + rw)):
            set_px(buf, w, h, x, y, r, g, b, a)


def stroke_rect(buf, w, h, x0, y0, rw, rh, r, g, b, a=255):
    fill_rect(buf, w, h, x0, y0, rw, 1, r, g, b, a)
    fill_rect(buf, w, h, x0, y0 + rh - 1, rw, 1, r, g, b, a)
    fill_rect(buf, w, h, x0, y0, 1, rh, r, g, b, a)
    fill_rect(buf, w, h, x0 + rw - 1, y0, 1, rh, r, g, b, a)


def build_logo():
    w, h = 420, 210
    buf = bytearray(w * h * 4)
    # Ambient drop shadow
    fill_rect(buf, w, h, 8, 8, w - 10, h - 10, 18, 26, 36, 95)
    # Platinum card body
    cw, ch = w - 12, h - 12
    fill_rect(buf, w, h, 2, 2, cw, ch, 236, 236, 240, 255)
    stroke_rect(buf, w, h, 2, 2, cw, ch, 40, 44, 52, 255)
    stroke_rect(buf, w, h, 3, 3, cw - 2, ch - 2, 252, 252, 255, 255)
    # Classic System 7 titlebar with pinstripes
    fill_rect(buf, w, h, 3, 3, cw - 2, 26, 224, 224, 230, 255)
    for py in range(7, 26, 3):
        fill_rect(buf, w, h, 12, py, cw - 20, 1, 178, 178, 188, 255)
    fill_rect(buf, w, h, 3, 29, cw - 2, 1, 90, 94, 104, 255)
    # Centered diamond/star OS7 emblem inside card
    cx, cy = 2 + cw // 2, 92
    for dy in range(-28, 29):
        for dx in range(-28, 29):
            dist = abs(dx) + abs(dy)
            if dist <= 28:
                # Steel blue gradient
                r = max(30, min(255, 58 + (28 - dist)))
                g = max(50, min(255, 96 + (28 - dist)))
                b = max(70, min(255, 146 + (28 - dist)))
                set_px(buf, w, h, cx + dx, cy + dy, r, g, b, 255)
            if dist <= 10:
                set_px(buf, w, h, cx + dx, cy + dy, 240, 244, 250, 255)
    # Simple pixel-crisp "OS7 GEMINI" bars below emblem (clean decorative divider)
    fill_rect(buf, w, h, cx - 70, 134, 140, 2, 150, 156, 168, 255)
    write_png(os.path.join(OUT_DIR, "logo.png"), w, h, buf)


def build_bars():
    # Progress bar track
    bw, bh = 320, 16
    bg = bytearray(bw * bh * 4)
    fill_rect(bg, bw, bh, 0, 0, bw, bh, 214, 216, 222, 255)
    stroke_rect(bg, bw, bh, 0, 0, bw, bh, 96, 100, 112, 255)
    fill_rect(bg, bw, bh, 1, 1, bw - 2, 1, 165, 168, 178, 255)
    write_png(os.path.join(OUT_DIR, "bar_bg.png"), bw, bh, bg)

    # Progress bar fill tile (Platinum blue gradient)
    fw, fh = 32, 12
    fl = bytearray(fw * fh * 4)
    for y in range(fh):
        t = y / float(max(1, fh - 1))
        r = int(92 * (1 - t) + 46 * t)
        g = int(146 * (1 - t) + 92 * t)
        b = int(206 * (1 - t) + 150 * t)
        for x in range(fw):
            set_px(fl, fw, fh, x, y, r, g, b, 255)
    write_png(os.path.join(OUT_DIR, "bar_fill.png"), fw, fh, fl)


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    build_logo()
    build_bars()
    print("Generated OS7 Gemini Plymouth PNG assets in", OUT_DIR)
