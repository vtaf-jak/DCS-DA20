#!/usr/bin/env python3
"""Lettering of the radio stack, breaker buttons and flap selector on a transparent sheet (da20_keys, 4096 x 2048), drawn at
46 px per mm. What is drawn: blender/n227_labels.py. Places on the sheet: blender/key_cells.json (name -> x, y, width, height in px).
python3 gen_key_labels.py"""
import json, math, os, subprocess, sys
import cairocffi as cairo
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "blender"))
import n227_labels as T

W, H = T.SHEET
P = T.PPM
WHITE, DARK = (0.93, 0.93, 0.90), (0.03, 0.03, 0.04)
MED = 0.055                                             # the lettering is a little heavier than the regular cut (share of the capital)


def font(c, cap, bold=False, narrow=False):
    c.select_font_face("Liberation Sans Narrow" if narrow else "Liberation Sans", cairo.FONT_SLANT_NORMAL,
                       cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(cap / 0.716)


def word(c, s, x, y, cap, bold=False, narrow=False, align="c", heavy=MED, wide=1.0):
    """s centred on (x, y): by its ink sideways, by the capitals in height"""
    c.save()
    c.translate(x, y)
    c.scale(wide, 1)
    font(c, cap, bold, narrow)
    xb, yb, w, h, _, _ = c.text_extents(s)
    cap_ = c.text_extents("H")
    c.move_to({"c": -w / 2 - xb, "l": -xb, "r": -w - xb}[align], -cap_[3] / 2 - cap_[1])
    c.text_path(s)
    if not bold and heavy:
        c.set_line_width(cap * heavy)
        c.set_line_join(cairo.LINE_JOIN_ROUND)
        c.stroke_preserve()
    c.fill()
    c.restore()
    return w * wide


def lines(c, st):
    ls = st["lines"]
    p = st.get("pitch", st["cap"] * 1.45)
    for i, s in enumerate(ls):
        word(c, s, 0, (i - (len(ls) - 1) / 2) * p, st["cap"], st.get("bold", False), st.get("narrow", False), wide=st.get("wide", 1.0))


def path(c, pts, w=None, close=False):
    c.move_to(*pts[0])
    for p in pts[1:]:
        c.line_to(*p)
    if close:
        c.close_path()
    if w is None:
        c.fill()
    else:
        c.set_line_width(w)
        c.stroke()


def arrow_v(c, x, y0, y1, w, hw, hl, both=True):
    """vertical arrow from y0 (top, head) to y1"""
    path(c, [(x, y0 + hl * 0.8), (x, y1 - (hl * 0.8 if both else 0))], w)
    path(c, [(x, y0), (x - hw, y0 + hl), (x + hw, y0 + hl)], close=True)
    if both:
        path(c, [(x, y1), (x - hw, y1 - hl), (x + hw, y1 - hl)], close=True)


def arc_arrow(c, x, y, r, a0, a1, w, hl, heads=(True, True)):
    """arc (degrees, clockwise on the sheet) with heads at its ends"""
    c.set_line_width(w)
    c.new_path()
    c.arc(x, y, r, math.radians(a0), math.radians(a1))
    c.stroke()
    for a, sg, on in ((a0, -1, heads[0]), (a1, 1, heads[1])):
        if not on:
            continue
        t = math.radians(a)
        px, py = x + r * math.cos(t), y + r * math.sin(t)
        dx, dy = -math.sin(t) * sg, math.cos(t) * sg
        nx, ny = math.cos(t), math.sin(t)
        path(c, [(px + dx * hl, py + dy * hl), (px + nx * hl * 0.6, py + ny * hl * 0.6), (px - nx * hl * 0.6, py - ny * hl * 0.6)], close=True)


def d_mkr(c):
    w = word(c, "MKR", 0, -1.25, 1.95)
    path(c, [(-w / 2 - 0.1, 0.2), (w / 2 + 0.1, 0.2)], 0.17)
    word(c, "MUTE", 0, 1.45, 1.55)


def d_startstop(c):
    w = word(c, "START", 0, -1.5, 1.85)
    path(c, [(-w / 2, 0), (w / 2, 0)], 0.17)
    word(c, "STOP", 0, 1.5, 1.85)


def d_ud(ch):
    def f(c):
        word(c, ch, 0, -2.15, 2.1)
        arrow_v(c, 0, -0.5, 3.3, 0.28, 0.62, 1.0)
    return f


def d_direct(c):
    w = word(c, "D", -0.2, 0, 2.35, heavy=0.09)
    path(c, [(-2.9, 0), (2.4, 0)], 0.30)
    path(c, [(3.3, 0), (2.1, -0.72), (2.1, 0.72)], close=True)


def d_rng(c):
    word(c, "RNG", 0, 0, 2.05)
    c.set_line_join(cairo.LINE_JOIN_MITER)
    for x, s in ((-8.2, 1), (8.0, -1)):
        path(c, [(x - 1.45, -1.15 * s), (x + 1.45, -1.15 * s), (x, 1.25 * s), (x - 1.45, -1.15 * s)][:3], 0.34, close=True)


def d_flip(c):
    path(c, [(-6.0, 0), (6.0, 0)], 0.62)
    for s in (-1, 1):
        path(c, [(8.0 * s, 0), (4.4 * s, -1.55), (4.4 * s, 1.55)], close=True)


def d_garmin(c):
    word(c, "GARMIN", 0, 0, 1.45, bold=True, wide=1.18)


def d_sqvol(off):
    def f(c):
        y = -3.1 if off else -2.2
        word(c, "SQ", 0, y, 1.15)
        arc_arrow(c, 0.35, y + 2.25, 0.95, 60, 300, 0.20, 0.55, (False, True))
        if off:
            word(c, "OFF/", 0, y + 4.6, 1.15)
            word(c, "VOL", 0, y + 6.2, 1.15)
        else:
            word(c, "VOL", 0, y + 4.4, 1.15)
    return f


def d_comvloc(c):
    word(c, "COM", -4.4, -1.85, 2.0)
    path(c, [(-1.35, 2.0), (1.35, -2.0)], 0.30)
    word(c, "VLOC", 4.7, 1.85, 2.0)


def d_up(c):
    arrow_v(c, 0, -3.2, 3.2, 0.34, 0.85, 1.5, both=False)


def d_defnav(c):
    word(c, "DEFAULT", -4.6, -1.3, 1.45, align="l")
    word(c, "NAV", -4.6, 1.3, 1.45, align="l")


def d_volarc(c):
    arc_arrow(c, 4.0, 0, 5.4, 118, 205, 0.45, 1.5, (False, True))
    word(c, "OFF", -2.3, 3.7, 1.0)


def d_tenth(c):
    """- 1/10 beside the last wheel of the hour meter"""
    path(c, [(-2.3, 0), (-1.2, 0)], 0.34)
    word(c, "1", 0.75, -1.2, 1.45, bold=True)
    path(c, [(-0.55, 0), (2.05, 0)], 0.24)
    word(c, "10", 0.75, 1.25, 1.45, bold=True)


def d_wings(c):
    """wing section with the flap in its three positions (reference aircraft selector)"""
    c.save()
    c.scale(1.0, 1.0)
    c.move_to(-14.8, 0.9)                               # wing with the flap up
    c.curve_to(-12.5, -3.4, -6.5, -4.6, -1.0, -3.6)
    c.curve_to(4.0, -2.8, 9.5, -1.6, 14.6, -0.9)
    c.curve_to(10.0, -0.1, 4.0, 0.5, -1.0, 0.8)
    c.curve_to(-6.0, 1.1, -11.0, 1.2, -14.8, 0.9)
    c.close_path()
    c.fill()
    for tip in ((12.6, 3.7), (7.6, 5.9)):               # take-off and landing positions
        bx, by = 3.6, -0.2
        dx, dy = tip[0] - bx, tip[1] - by
        n = math.hypot(dx, dy)
        nx, ny = -dy / n, dx / n
        c.move_to(bx + nx * 1.0, by + ny * 1.0)
        c.curve_to(bx + dx * 0.4 + nx * 0.8, by + dy * 0.4 + ny * 0.8, bx + dx * 0.7 + nx * 0.3, by + dy * 0.7 + ny * 0.3, *tip)
        c.curve_to(bx + dx * 0.7 - nx * 0.9, by + dy * 0.7 - ny * 0.9, bx + dx * 0.3 - nx * 1.3, by + dy * 0.3 - ny * 1.3, bx - nx * 1.0, by - ny * 1.0)
        c.close_path()
        c.fill()
    c.restore()


DRAW = {"MKR": d_mkr, "STARTSTOP": d_startstop, "C_UD": d_ud("C"), "V_UD": d_ud("V"), "DIRECT": d_direct, "RNG": d_rng, "FLIP": d_flip,
        "GARMIN": d_garmin, "SQVOL_OFF": d_sqvol(True), "SQVOL": d_sqvol(False), "COMVLOC": d_comvloc, "UP": d_up, "DEFNAV": d_defnav,
        "VOLARC": d_volarc, "WINGS": d_wings, "TENTH": d_tenth}


def one(st):
    """label drawn alone, centred on its own origin -> alpha crop and the offset of the crop's middle from the origin (px)"""
    n = 1800
    s = cairo.ImageSurface(cairo.FORMAT_A8, n, n)
    c = cairo.Context(s)
    c.translate(n / 2, n / 2)
    c.scale(P, P)
    c.rotate(math.radians(st.get("rot", 0)))
    (DRAW[st["draw"]] if "draw" in st else lambda q: lines(q, st))(c)
    s.flush()
    a = np.ndarray((n, s.get_stride()), np.uint8, buffer=s.get_data())[:, :n].copy()
    ys, xs = np.where(a > 0)
    m = 4
    # a box symmetrical about the origin, so that the quad's middle is the label's origin
    hx = int(max(abs(xs.min() - n // 2), abs(xs.max() - n // 2))) + m
    hy = int(max(abs(ys.min() - n // 2), abs(ys.max() - n // 2))) + m
    return a[n // 2 - hy:n // 2 + hy, n // 2 - hx:n // 2 + hx]


def main():
    ls = T.all_labels()
    crops, same = {}, {}
    for k, st in ls.items():
        key = json.dumps({q: v for q, v in st.items() if q not in ("yz", "at")}, sort_keys=True)
        if key not in same:
            same[key] = k
            crops[k] = one(st)
    alpha = np.zeros((H, W), np.uint8)
    dark = np.zeros((H, W), bool)
    cells, x, y, row = {}, 8, 8, 0
    for k in sorted(crops, key=lambda q: -crops[q].shape[0]):
        h, w = crops[k].shape
        if x + w + 16 > W:
            x, y, row = 8, y + row + 16, 0
        assert y + h + 8 < H, "sheet full"
        if k not in T.BLANK:
            alpha[y:y + h, x:x + w] = crops[k]
        if ls[k].get("dark"):
            dark[max(0, y - 8):y + h + 8, max(0, x - 8):x + w + 8] = True
        cells[k] = (x, y, w, h)
        x, row = x + w + 16, max(row, h)
    for k, st in ls.items():
        key = json.dumps({q: v for q, v in st.items() if q not in ("yz", "at")}, sort_keys=True)
        cells[k] = cells[same[key]]
    # transparent parts keep the letter colour, so mip-maps get no dark or light fringe
    out = np.zeros((H, W, 4), np.uint8)
    out[..., :3] = [int(v * 255) for v in WHITE]
    out[dark, :3] = [int(v * 255) for v in DARK]
    out[..., 3] = alpha
    png = os.path.join(ROOT, "blender", "textures", "da20_keys.png")
    Image.fromarray(out, "RGBA").save(png)
    dds = os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "Textures", "da20_keys.dds")
    subprocess.run(["convert", png, "-define", "dds:compression=dxt5", "-define", "dds:mipmaps=7", dds], check=True)
    json.dump({k: list(map(int, v)) for k, v in sorted(cells.items())}, open(os.path.join(ROOT, "blender", "key_cells.json"), "w"), indent=0)
    print("wrote da20_keys: %d labels, %d cells, %d of %d rows used" % (len(ls), len(crops), y + row, H))


if __name__ == "__main__":
    main()
