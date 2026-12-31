#!/usr/bin/env python3
"""Lettering, symbols, map cells and lines of the Garmin G500 displays (Cockpit/IndicationTextures/da20_gdu, da20_halo, da20_mapsym, da20_cells, da20_line).
Letters after photos of the real unit (Barlow, OFL, set to equal widths, an I with serifs, small capitals for the units).
The map picture is text too: every letter of da20_cells is a flat colour, so that a row of the map is one text."""
import math, os, struct
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import cairocffi as cairo

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "IndicationTextures")
PNG = os.path.join(ROOT, "blender", "textures")
FONTS = os.path.join(ROOT, "tools", "fonts")


def dds(path, levels):
    """uncompressed 32 bit DDS from RGBA arrays (level 0 first)"""
    h, w = levels[0].shape[:2]
    n = len(levels)
    flags = 0x100F | (0x20000 if n > 1 else 0)
    caps = 0x1000 | (0x400008 if n > 1 else 0)
    head = struct.pack("<4s7I44x8I5I", b"DDS ", 124, flags, h, w, w * 4, 0, n if n > 1 else 0, 32, 0x41, 0, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000, caps, 0, 0, 0, 0)
    assert len(head) == 128
    with open(path, "wb") as f:
        f.write(head)
        for m in levels:
            f.write(m[..., [2, 1, 0, 3]].astype(np.uint8).tobytes())


def mips(img, gains=(1.0, 0.95, 0.85, 0.75, 0.70)):
    """mip levels in which every cell is reduced by itself; colours are averaged by their opacity, and the small levels are a little
    stronger, or thin strokes would fade away"""
    a = np.asarray(img).astype(np.float64)
    al = a[..., 3:] / 255
    rgb = a[..., :3] * al
    fill = a[..., :3]
    out, k = [], 0
    while True:
        g = gains[min(k, len(gains) - 1)]
        c = np.where(al > 1e-6, rgb / np.maximum(al, 1e-6), fill)
        out.append(np.dstack([np.clip(np.round(c), 0, 255), np.round(255 * np.clip(al[..., 0], 0, 1) ** g)]))
        h, w = al.shape[:2]
        if h == 1 and w == 1:
            return out
        h2, w2 = max(1, h // 2), max(1, w // 2)
        red = lambda q: q.reshape(h2, h // h2, w2, w // w2, q.shape[2]).mean(axis=(1, 3))
        al, rgb, fill = red(al), red(rgb), red(fill)
        k += 1


# =========================================================================================== letters
CW, CH = 64, 128
# extra signs, code points 192 ... (same list in materials.lua and Systems/MFD/draw.lua): small capitals, raised zero, arrows, tick, cross
SMALL = "ABCDEFGHIKLMNPSTU"
EXTRA = list(SMALL) + ["0^", "tl", "tr", "tu", "td", "ok", "no", "up", "dn", "tl2", "tr2"]
CODES = list(range(32, 128)) + [176] + list(range(192, 223))
# What fills its cell up to the edge shines into the next cell when DCS makes the picture smaller, also from the last column round to the first
# (a thin line stood in "KT"). So blanks stand next to the solid blocks: ` before the small T's old place, 127 before block 220. Same in materials.lua
for _a, _b in ((64, 112), (95, 124)):
    CODES[_a], CODES[_b] = CODES[_b], CODES[_a]
BAR = 221                                                    # solid block with solid neighbours: cursor bars, laid out like the text they lie under
assert len(CODES) <= 128


def letters():
    S = 4
    f = ImageFont.truetype(os.path.join(FONTS, "barlow-latin-600-normal.ttf"), 98 * S)
    bb = f.getbbox("H", anchor="ls")
    cap = -bb[1]
    k = 69.0 * S / cap                                       # capitals 69 px high, as in da20_font
    f = ImageFont.truetype(os.path.join(FONTS, "barlow-latin-600-normal.ttf"), 98 * S * k)
    fs = ImageFont.truetype(os.path.join(FONTS, "barlow-latin-600-normal.ttf"), 98 * S * k * 0.70)
    base = (CH + 69) // 2 * S
    WID = 1.19                                               # cells are laid out 0.42 of their height apart but drawn 0.5 wide
    img = Image.new("L", (16 * CW, 8 * CH), 0)

    def put(n, layer):
        img.paste(layer.resize((CW, CH), Image.LANCZOS), ((n % 16) * CW, (n // 16) * CH))

    def glyph(ch, font, wide=1.0, dy=0, dx=0):
        t = Image.new("L", (CW * S * 2, CH * S), 0)
        b = font.getbbox(ch, anchor="ls")
        ImageDraw.Draw(t).text((CW * S - (b[0] + b[2]) / 2, base + dy), ch, font=font, fill=255, anchor="ls")
        sx = min(WID * wide, (CW - 5) * S / max(1, b[2] - b[0]))
        q = t.resize((int(CW * S * 2 * sx), CH * S), Image.LANCZOS)
        c = q.width // 2 - CW * S // 2 - int(dx * S)
        return q.crop((c, 0, c + CW * S, CH * S))

    for n, code in enumerate(CODES):
        if code in (32, 96, 127):
            continue
        if code >= 192:
            if code - 192 >= len(EXTRA):
                t = Image.new("L", (CW * S, CH * S), 0)
                ImageDraw.Draw(t).rectangle((0, int(CH * 0.10) * S, CW * S, int(CH * 0.92) * S), fill=255)
                put(n, t)
                continue
            e = EXTRA[code - 192]
            t = Image.new("L", (CW * S, CH * S), 0)
            d = ImageDraw.Draw(t)
            m = CH / 2 + 1
            P = lambda pts: [(x * S, y * S) for x, y in pts]
            if len(e) == 1:
                t = glyph(e, fs, 1.12, 0, -4)
            elif e == "0^":
                t = glyph("0", fs, 1.1, -21 * S, -3)
            elif e == "tl":
                d.polygon(P([(50, m - 24), (50, m + 24), (14, m)]), fill=255)
            elif e == "tr":
                d.polygon(P([(14, m - 24), (14, m + 24), (50, m)]), fill=255)
            elif e == "tu":
                d.polygon(P([(6, m + 18), (58, m + 18), (32, m - 20)]), fill=255)
            elif e == "td":
                d.polygon(P([(6, m - 18), (58, m - 18), (32, m + 20)]), fill=255)
            elif e == "ok":
                d.line(P([(8, m + 6), (24, m + 28), (56, m - 32)]), fill=255, width=9 * S, joint="curve")
            elif e == "no":
                d.line(P([(9, m - 28), (55, m + 28)]), fill=255, width=9 * S); d.line(P([(55, m - 28), (9, m + 28)]), fill=255, width=9 * S)
            elif e in ("up", "dn"):
                s = 1 if e == "up" else -1
                d.line(P([(32, m + 32 * s), (32, m - 22 * s)]), fill=255, width=8 * S)
                d.polygon(P([(12, m - 8 * s), (52, m - 8 * s), (32, m - 36 * s)]), fill=255)
            elif e == "tl2":                                  # brackets of the bearing windows and the like: hollow triangles
                d.line(P([(48, m - 22), (48, m + 22), (16, m), (48, m - 22)]), fill=255, width=6 * S, joint="curve")
            elif e == "tr2":
                d.line(P([(16, m - 22), (16, m + 22), (48, m), (16, m - 22)]), fill=255, width=6 * S, joint="curve")
            put(n, t)
            continue
        ch = chr(code)
        if ch == "I":                                         # with serifs, as on the unit
            t = Image.new("L", (CW * S, CH * S), 0)
            d = ImageDraw.Draw(t)
            y1, y0 = base, base - 69 * S
            d.rectangle((27 * S, y0, 37.5 * S, y1), fill=255)
            d.rectangle((14 * S, y0, 50 * S, y0 + 9 * S), fill=255); d.rectangle((14 * S, y1 - 9 * S, 50 * S, y1), fill=255)
            put(n, t)
            continue
        if ch == "_":
            t = Image.new("L", (CW * S, CH * S), 0)
            ImageDraw.Draw(t).rectangle((6 * S, base - 5 * S, 58 * S, base + 4 * S), fill=255)
            put(n, t)
            continue
        put(n, glyph(ch, f))
    a = np.asarray(img)
    rgba = Image.fromarray(np.dstack([np.full_like(a, 255)] * 3 + [a]), "RGBA")
    rgba.save(os.path.join(PNG, "da20_gdu.png"))
    dds(os.path.join(OUT, "da20_gdu.dds"), mips(rgba))
    # the black edge around letters on the map: the same letters, thicker (every cell by itself)
    r = 8
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
    halo = np.zeros_like(a)
    import cv2
    ker = ((xx * 1.0) ** 2 + (yy * 0.95) ** 2 <= r * r).astype(np.uint8)
    for n in range(len(CODES)):
        x, y = (n % 16) * CW, (n // 16) * CH
        c = a[y:y + CH, x:x + CW]
        halo[y:y + CH, x:x + CW] = cv2.GaussianBlur(cv2.dilate(c, ker), (0, 0), 1.0)
    h = Image.fromarray(np.dstack([np.full_like(a, 255)] * 3 + [halo]), "RGBA")
    h.save(os.path.join(PNG, "da20_halo.png"))
    dds(os.path.join(OUT, "da20_halo.dds"), mips(h))


# =========================================================================================== map cells
# elevation in feet -> colour, from a picture of the unit (the numbers of its scale stand at the lower edge of their colour)
NODES = [(-1400, (30, 98, 121)), (-500, (50, 148, 153)), (0, (62, 165, 108)), (1000, (118, 157, 70)), (2000, (239, 220, 104)), (3000, (246, 193, 100)), (5000, (215, 151, 73)),
         (7000, (188, 112, 56)), (9000, (180, 90, 49)), (12000, (150, 68, 38)), (20000, (93, 51, 29)), (28000, (196, 196, 196))]
LEVELS = [-1400, -500, 0, 200, 400, 600, 800, 1000, 1130, 1270, 1410, 1550, 1700, 1850, 2000, 2400, 3000, 3500, 4000, 4500, 5000, 5700, 6400, 7000, 8000, 9500, 12000, 16000, 20000, 28000]
SHADES = [0.64, 0.82, 1.0, 1.09, 1.18]
# flat colours, in the order of Systems/MFD/cells.lua
FLAT = [("W", (8, 12, 118)), ("V", (16, 24, 140)), ("F", (52, 53, 58)), ("B", (70, 71, 74)), ("C", (98, 98, 96)), ("T", (74, 48, 46)), ("N", (40, 130, 230)), ("g", (40, 60, 175)),
        ("b", (30, 80, 225)), ("c", (205, 40, 205)), ("d", (60, 115, 235)), ("G", (128, 128, 132)), ("R", (232, 18, 18)), ("Y", (238, 228, 0)), ("K", (0, 0, 0)),
        ("rw", (238, 238, 238)), ("rl", (16, 16, 16)), ("tw", (150, 150, 150)), ("ap", (204, 204, 204)), ("bd", (66, 66, 66)), ("L", (245, 245, 245)), ("M", (255, 0, 255)), ("a", (84, 112, 158))]


def elev_colour(ft):
    for (a, ca), (b, cb) in zip(NODES, NODES[1:]):
        if ft <= b:
            t = min(1, max(0, (ft - a) / (b - a)))
            return [ca[i] + (cb[i] - ca[i]) * t for i in range(3)]
    return list(NODES[-1][1])


def cells():
    """32 x 8 cells of 32 x 128 px: columns 1-30 of rows 0-4 are the 30 heights in 5 shades, the flat colours fill column 0 (from row 1), column 31 and row 5"""
    assert len(LEVELS) == 30
    a = np.zeros((1024, 1024, 4), np.uint8)
    pos = {}
    for r, s in enumerate(SHADES):
        for k, ft in enumerate(LEVELS):
            pos[r * 32 + 1 + k] = [min(255, round(c * s)) for c in elev_colour(ft)]
    free = [32 * r for r in range(1, 5)] + [32 * r + 31 for r in range(5)] + [160 + c for c in range(29)]
    for (name, col), p in zip(FLAT, free):
        pos[p] = col
    for p, c in pos.items():
        x, y = (p % 32) * 32, (p // 32) * 128
        a[y:y + 128, x:x + 32] = list(c) + [255]
    Image.fromarray(a, "RGBA").save(os.path.join(PNG, "da20_cells.png"))
    dds(os.path.join(OUT, "da20_cells.dds"), [a])                # (one level: flat colours need no smaller ones, and neighbours must not mix)


# =========================================================================================== lines
def linefont():
    """8 x 8 cells of 32 x 32 px. "#" solid, A-P filled from the left by 1/16 ... 16/16, "d" the first half filled (dashes), "s" the middle third"""
    a = np.zeros((256, 256, 4), np.uint8)
    a[..., :3] = 255
    def cell(n, x0, x1):
        x, y = (n % 8) * 32, (n // 8) * 32
        a[y:y + 32, x + x0:x + x1, 3] = 255
    for n in range(1, 7):
        cell(n, 0, 32)                                            # 1-6 solid, "#" is cell 3: solid neighbours keep its edges hard
    for k in range(16):
        cell(8 + k, 0, 2 * (k + 1))
    cell(24, 0, 16)
    cell(26, 10, 22)
    Image.fromarray(a, "RGBA").save(os.path.join(PNG, "da20_line.png"))
    dds(os.path.join(OUT, "da20_line.dds"), [a])


# =========================================================================================== map symbols, in their own colours
def symbols():
    S = 128
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 1024, 1024)
    c = cairo.Context(surf)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    names = [chr(k) for k in range(65, 91)] + [chr(k) for k in range(97, 123)]
    K, W_, BL, MG, CY = (0, 0, 0), (1, 1, 1), (0.16, 0.47, 0.72), (0.70, 0.10, 0.62), (0.10, 0.80, 0.88)
    TEAL, GREY, YEL, ORG = (0.20, 0.62, 0.60), (0.50, 0.50, 0.50), (1.0, 0.86, 0.0), (0.95, 0.55, 0.10)

    def cell(ch, fn):
        n = names.index(ch) + 1
        c.save()
        c.rectangle((n % 8) * S, (n // 8) * S, S, S); c.clip()
        c.translate((n % 8) * S, (n // 8) * S); c.scale(S, S)
        fn()
        c.restore()

    def disc(r, col, x=0.5, y=0.5):
        c.new_path(); c.arc(x, y, r, 0, 2 * math.pi); c.set_source_rgb(*col); c.fill()

    def ring(r, w, col, x=0.5, y=0.5, a0=0, a1=2 * math.pi):
        c.new_path(); c.arc(x, y, r, a0, a1); c.set_line_width(w); c.set_source_rgb(*col); c.stroke()

    def poly(p, col, w=None):
        c.new_path(); c.move_to(*p[0])
        for q in p[1:]:
            c.line_to(*q)
        c.close_path(); c.set_source_rgb(*col)
        if w:
            c.set_line_width(w); c.stroke()
        else:
            c.fill()

    def line(p, col, w):
        c.new_path(); c.move_to(*p[0])
        for q in p[1:]:
            c.line_to(*q)
        c.set_line_width(w); c.set_source_rgb(*col); c.stroke()

    def ticks(col):
        for t in range(4):
            c.save(); c.translate(0.5, 0.5); c.rotate(t * math.pi / 2)
            c.rectangle(-0.075, -0.47, 0.15, 0.2); c.set_source_rgb(*K); c.fill()
            c.rectangle(-0.045, -0.44, 0.09, 0.2); c.set_source_rgb(*col); c.fill()
            c.restore()

    def airport(col, tick, rwy=True, hollow=False):
        def f():
            if tick:
                ticks(col)
            disc(0.36, K); disc(0.32, col)
            if hollow:
                disc(0.19, W_)
            elif rwy:
                line([(0.36, 0.64), (0.64, 0.36)], W_, 0.10)
        return f
    cell("A", airport(BL, True)); cell("B", airport(MG, True)); cell("C", airport(BL, False)); cell("D", airport(MG, False)); cell("E", airport(MG, False, False, True))

    def letter(ch, col):
        def f():
            disc(0.36, K); disc(0.32, col)
            c.select_font_face("DejaVu Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD); c.set_font_size(0.46)
            xb, yb, w, h, _, _ = c.text_extents(ch)
            c.move_to(0.5 - w / 2 - xb, 0.5 - h / 2 - yb); c.set_source_rgb(*W_); c.show_text(ch)
        return f
    cell("H", letter("H", BL))

    def hexagon(r, col, w, x=0.5, y=0.5):
        poly([(x + r * math.cos(math.radians(60 * k)), y + r * math.sin(math.radians(60 * k))) for k in range(6)], col, w)

    def vor(kind):
        def f():
            if kind in ("dme", "only"):
                poly([(0.12, 0.17), (0.88, 0.17), (0.88, 0.83), (0.12, 0.83)], K, 0.13); poly([(0.12, 0.17), (0.88, 0.17), (0.88, 0.83), (0.12, 0.83)], CY, 0.06)
            if kind != "only":
                hexagon(0.34, K, 0.14); hexagon(0.34, CY, 0.07)
            if kind == "tac":
                for t in (90, 210, 330):
                    c.save(); c.translate(0.5, 0.5); c.rotate(math.radians(t)); c.rectangle(0.27, -0.13, 0.15, 0.26); c.set_source_rgb(*CY); c.fill(); c.restore()
            disc(0.085, K); disc(0.055, CY)
        return f
    cell("V", vor("vor")); cell("W", vor("dme")); cell("X", vor("tac")); cell("T", vor("only"))

    def ndb():
        disc(0.44, (0.10, 0.02, 0.10))
        for r, n in ((0.38, 16), (0.27, 11)):
            for k in range(n):
                a = 2 * math.pi * k / n
                disc(0.030, MG if r > 0.3 else (0.85, 0.25, 0.70), 0.5 + r * math.cos(a), 0.5 + r * math.sin(a))
        ring(0.14, 0.05, (0.90, 0.35, 0.75)); disc(0.05, (0.95, 0.45, 0.85))
    cell("N", ndb)
    cell("I", lambda: (poly([(0.5, 0.14), (0.86, 0.80), (0.14, 0.80)], K, 0.12), poly([(0.5, 0.14), (0.86, 0.80), (0.14, 0.80)], CY)))
    cell("U", lambda: (poly([(0.18, 0.18), (0.82, 0.18), (0.82, 0.82), (0.18, 0.82)], K), poly([(0.25, 0.25), (0.75, 0.25), (0.75, 0.75), (0.25, 0.75)], ORG)))
    # waypoint of the flight plan without a symbol of its own (procedure fixes): four-pointed star
    def star(col):
        p = [(0.5, 0.06), (0.62, 0.38), (0.94, 0.5), (0.62, 0.62), (0.5, 0.94), (0.38, 0.62), (0.06, 0.5), (0.38, 0.38)]
        poly(p, K, 0.10); poly(p, col)
    cell("P", lambda: star(W_)); cell("Q", lambda: star((1.0, 0.0, 1.0)))
    for ch, r in (("o", 0.13), ("m", 0.19), ("l", 0.26)):
        cell(ch, lambda r=r: (disc(r + 0.05, K), disc(r, GREY)))

    # traffic: advisory, proximity, other, advisory outside the picture; arrows for climbing and descending in the three colours
    dia = [(0.5, 0.10), (0.90, 0.5), (0.5, 0.90), (0.10, 0.5)]
    cell("t", lambda: (disc(0.40, K), disc(0.35, YEL)))
    def half():
        disc(0.40, K); disc(0.35, (0.35, 0.35, 0.40)); c.new_path(); c.arc(0.5, 0.5, 0.35, math.pi * 0.75, math.pi * 1.75); c.close_path(); c.set_source_rgb(*YEL); c.fill()
    cell("h", half)
    cell("p", lambda: (poly(dia, K, 0.13), poly(dia, W_)))
    di2 = [(0.5, 0.16), (0.84, 0.5), (0.5, 0.84), (0.16, 0.5)]                               # (as large as the solid one with its line)
    cell("q", lambda: (poly(di2, K, 0.22), poly(di2, W_, 0.10)))
    def arrow(up, col):
        def f():
            c.save()
            if not up:
                c.translate(0, 1); c.scale(1, -1)
            line([(0.5, 0.86), (0.5, 0.36)], K, 0.26); poly([(0.22, 0.44), (0.78, 0.44), (0.5, 0.10)], K, 0.12)
            line([(0.5, 0.86), (0.5, 0.36)], col, 0.12); poly([(0.22, 0.44), (0.78, 0.44), (0.5, 0.10)], col)
            c.restore()
        return f
    cell("u", arrow(True, W_)); cell("d", arrow(False, W_)); cell("v", arrow(True, YEL)); cell("w", arrow(False, YEL))

    # north arrow (white and grey halves, an N in it)
    def north():
        poly([(0.5, 0.04), (0.86, 0.94), (0.5, 0.74), (0.14, 0.94)], K, 0.07)
        poly([(0.5, 0.04), (0.5, 0.74), (0.14, 0.94)], (0.92, 0.92, 0.92)); poly([(0.5, 0.04), (0.86, 0.94), (0.5, 0.74)], (0.62, 0.62, 0.62))
        c.select_font_face("DejaVu Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD); c.set_font_size(0.30)
        xb, yb, w, h, _, _ = c.text_extents("N")
        c.move_to(0.5 - w / 2 - xb, 0.56 - h / 2 - yb); c.set_source_rgb(*K); c.show_text("N")
    cell("n", north)

    # overlay icons on dark plates: terrain, traffic; "x" is laid over an icon whose data are missing
    def plate():
        c.rectangle(0.02, 0.02, 0.96, 0.96); c.set_source_rgb(0.55, 0.55, 0.55); c.fill(); c.rectangle(0.07, 0.07, 0.86, 0.86); c.set_source_rgb(0.05, 0.05, 0.16); c.fill()
    def terr():
        plate(); poly([(0.10, 0.84), (0.42, 0.26), (0.58, 0.54), (0.68, 0.40), (0.90, 0.84)], (0.86, 0.10, 0.08)); poly([(0.10, 0.84), (0.32, 0.52), (0.54, 0.84)], YEL)
    cell("a", terr)
    cell("b", lambda: (plate(), disc(0.24, YEL, 0.42, 0.52), line([(0.78, 0.76), (0.78, 0.40)], YEL, 0.07), poly([(0.67, 0.42), (0.89, 0.42), (0.78, 0.20)], YEL)))
    cell("x", lambda: (line([(0.12, 0.12), (0.88, 0.88)], W_, 0.09), line([(0.88, 0.12), (0.12, 0.88)], W_, 0.09)))

    surf.flush()
    a = np.frombuffer(surf.get_data(), np.uint8).reshape(1024, 1024, 4).astype(np.float64)
    al = a[..., 3:] / 255
    rgb = np.where(al > 0.004, a[..., :3] / np.maximum(al, 0.004), 0)[..., ::-1]
    img = Image.fromarray(np.dstack([np.clip(np.round(rgb), 0, 255), a[..., 3]]).astype(np.uint8), "RGBA")
    img.save(os.path.join(PNG, "da20_mapsym.png"))
    dds(os.path.join(OUT, "da20_mapsym.dds"), mips(img, (1.0, 0.97, 0.92, 0.88, 0.85)))


if __name__ == "__main__":
    letters(); cells(); linefont(); symbols()
    for n in ("da20_gdu", "da20_halo", "da20_cells", "da20_line", "da20_mapsym"):
        print(n, os.path.getsize(os.path.join(OUT, n + ".dds")) // 1024, "kB")
