"""
Generate DA20-C1 cockpit textures with cairo:
  mod/DA20-C1/Cockpit/IndicationTextures/da20_font.tga      glass-display font atlas
  mod/DA20-C1/Cockpit/Textures/da20_gauges.(png|dds)        round gauge faces, attitude card, compass card, trim scale
  mod/DA20-C1/Cockpit/Textures/da20_bezels.(png|dds)        G500 / GNS 430W / GMA 340 / GTX 330 / Hobbs faceplates
  mod/DA20-C1/Cockpit/Textures/da20_panel.(png|dds)         instrument panel with switch labels and placards
  mod/DA20-C1/Cockpit/Textures/da20_ann.(png|dds)           annunciator lenses (unlit / lit)
  mod/DA20-C1/Textures/da20_glass.(png|dds)                 canopy / windshield glass (almost clear; DCS needs the alpha from a texture)
  mod/DA20-C1/Textures/da20_prop_disc.(png|dds)             semi-transparent spinning-propeller disc
  blender/textures/*.png                                    copies used by the Blender model builder
Also writes blender/texture_atlas.json with UV rectangles for every item.
"""
import cairocffi as cairo
import json, math, os, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# mod folder: <root>/DA20-C1 in the release package, <root>/mod/DA20-C1 in the dev tree
MODROOT = os.path.join(ROOT, "DA20-C1") if os.path.isdir(os.path.join(ROOT, "DA20-C1")) else os.path.join(ROOT, "mod", "DA20-C1")
sys.path.insert(0, os.path.join(ROOT, "tools"))
import cockpit_spec as cs

OUT_IND = os.path.join(MODROOT, "Cockpit", "IndicationTextures")
OUT_TEX = os.path.join(MODROOT, "Cockpit", "Textures")
OUT_BL = os.path.join(ROOT, "blender", "textures")
OUT_EXT = os.path.join(MODROOT, "Textures")
for d in (OUT_IND, OUT_TEX, OUT_BL, OUT_EXT):
    os.makedirs(d, exist_ok=True)

FONT = "DejaVu Sans"
FONT_MONO = "DejaVu Sans Mono"
ATLAS = {}


def to_dds(png, dds, alpha=True):
    comp = "dxt5" if alpha else "dxt1"
    subprocess.run(["convert", png, "-define", "dds:compression=" + comp, "-define", "dds:mipmaps=8", dds], check=True)


def text(ctx, s, x, y, size, align="c", bold=True, color=(1, 1, 1), font=FONT, rot=0.0):
    ctx.save()
    ctx.select_font_face(font, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    ctx.set_font_size(size)
    xb, yb, w, h, xa, ya = ctx.text_extents(s)
    ctx.translate(x, y)
    ctx.rotate(rot)
    dx = {"c": -w / 2 - xb, "l": -xb, "r": -w - xb}[align]
    ctx.move_to(dx, -yb - h / 2)
    ctx.set_source_rgb(*color)
    ctx.show_text(s)
    ctx.restore()


# =========================================================================================== font atlas
def write_font_dds(img, path, cw, ch):
    """The font the game reads: uncompressed DDS with mip levels, so that small letters (seen from the seat at 1080p) are averaged from
    the large ones instead of picked from single pixels. Every cell is reduced by itself (no neighbour bleeds in), and the small
    levels are made a little stronger, or the thin strokes would fade away. The colour is white everywhere, only alpha varies."""
    import struct
    import numpy as np
    a = np.asarray(img)[..., 3].astype(np.float32) / 255
    h, w = a.shape
    lv, k = [], 0
    while True:
        lv.append(a)
        if a.shape == (1, 1):
            break
        h2, w2 = max(1, a.shape[0] // 2), max(1, a.shape[1] // 2)
        a = a.reshape(h2, a.shape[0] // h2, w2, a.shape[1] // w2).mean(axis=(1, 3))
    n = len(lv)
    head = struct.pack("<4s7I44x8I5I", b"DDS ", 124, 0x2100F, h, w, w * 4, 0, n, 32, 0x41, 0, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000, 0x401008, 0, 0, 0, 0)
    assert len(head) == 128
    with open(path, "wb") as f:
        f.write(head)
        for k, m in enumerate(lv):
            gain = (1.0, 0.95, 0.85, 0.75, 0.70)[min(k, 4)]
            px = np.full(m.shape + (4,), 255, np.uint8)
            px[..., 3] = np.round(255 * np.clip(m, 0, 1) ** gain)
            f.write(px.tobytes())


# order = code points 192, 193 ... (same list in materials.lua and Systems/GNS/draw.lua)
GNS_UNITS = ["nm", "kt", "\u00b0M", "\u00b0T", "ft", "mi", "mh", "km", "kh", "mt", "gl", "ig", "kg", "lt", "lb", "fm", "\u00b0C", "\u00b0F", "mb", "hg", "0/", ">", "<", "rx", "tx", "pt", "gs", "ms"]


def make_font():
    """16 x 8 cells of 64 x 128 px, one glyph centred per cell (cell index = position in the chars list of
    materials.lua). Each glyph fills its whole cell, so DCS samples the complete letter whichever corner it anchors
    on. Written with PIL and read back to check orientation: the first atlas was stored upside down, which turned
    every letter into a flipped piece of another one."""
    from PIL import Image, ImageDraw, ImageFont
    W = H = 1024
    CW, CH = 64, 128
    img = Image.new("RGBA", (W, H), (255, 255, 255, 0))
    d = ImageDraw.Draw(img)
    path = None
    for cand in ("/usr/share/fonts/truetype/liberation/LiberationSansNarrow-Bold.ttf",
                 "/usr/share/fonts/truetype/liberation2/LiberationSansNarrow-Bold.ttf",
                 "/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf"):
        if os.path.exists(cand):
            path = cand
            break
    font = ImageFont.truetype(path, 100)
    codes = list(range(32, 128)) + [176]          # (127: blank, keeps the block's edge away from the degree sign)
    cap = font.getbbox("H")
    cap_h = cap[3] - cap[1]
    base_y = (CH + cap_h) // 2 + 2            # caps centred vertically in the cell
    for n, code in enumerate(codes):
        if code in (32, 96, 127):
            continue                          # space; "`" = blank guard glyph (see Cockpit/Scripts/Systems/da20_common.lua)
        col, row = n % 16, n // 16
        if code == 126:
            # "~" = solid block (whole cell width, 92 % of its height, centred like the capitals): a run of them is
            # the G500 cursor highlight, laid out by DCS exactly like the text it covers
            ImageDraw.Draw(img).rectangle((col * CW, row * CH + int(CH * 0.04), col * CW + CW - 1, row * CH + int(CH * 0.96)),
                                          fill=(255, 255, 255, 255))
            continue
        ch = chr(code)
        bb = font.getbbox(ch, anchor="ls")
        gw = bb[2] - bb[0]
        f = font
        # draw, then widen 1.2x: materials.lua lays the cells out 0.42 x their height apart, so glyphs keep
        # Garmin-like proportions with tight letter spacing
        tmp = Image.new("RGBA", (CW * 2, CH), (255, 255, 255, 0))
        ImageDraw.Draw(tmp).text((CW - gw / 2 - bb[0], base_y), ch, font=f, fill=(255, 255, 255, 255), anchor="ls")
        sx = min(1.2, (CW - 4) / max(1, gw))        # wide letters (M, W, G, O): narrower, never lower
        tmp = tmp.resize((int(CW * 2 * sx), CH), Image.LANCZOS)
        cx0 = tmp.width // 2 - CW // 2
        img.alpha_composite(tmp.crop((cx0, 0, cx0 + CW, CH)), (col * CW, row * CH))
    # Garmin GNS extras in the free cells, code points 192.. (materials.lua): two small letters above each other as unit marks, a zero with
    # a thin slash, arrows
    small = ImageFont.truetype(path, 50)
    for k, u in enumerate(GNS_UNITS):
        n = len(codes) + k
        x0, y0 = (n % 16) * CW, (n // 16) * CH
        if u == "0/":
            c0 = codes.index(ord("0"))
            z = img.crop(((c0 % 16) * CW, (c0 // 16) * CH, (c0 % 16) * CW + CW, (c0 // 16) * CH + CH))
            s_ = Image.new("RGBA", (CW * 4, CH * 4), (255, 255, 255, 0))
            ImageDraw.Draw(s_).line((23 * 4, 84 * 4, 41 * 4, 48 * 4), fill=(255, 255, 255, 150), width=22)
            z.alpha_composite(s_.resize((CW, CH), Image.LANCZOS))
            img.paste(z, (x0, y0))
            continue
        if u in (">", "<"):
            tmp = Image.new("RGBA", (CW * 4, CH * 4), (255, 255, 255, 0))
            q = [(4, 58), (34, 58), (34, 42), (60, 64), (34, 86), (34, 70), (4, 70)]
            ImageDraw.Draw(tmp).polygon([((x if u == ">" else CW - x) * 4, y * 4) for x, y in q], fill=(255, 255, 255, 255))
            img.paste(tmp.resize((CW, CH), Image.LANCZOS), (x0, y0))
            continue
        a_, b_ = u[:1], u[1:]
        for ch, by, dx in ((a_, 60, -9), (b_, 106, 9)):
            t = Image.new("RGBA", (CW * 2, CH), (255, 255, 255, 0))
            g = small.getbbox(ch, anchor="ls")
            ImageDraw.Draw(t).text((CW - (g[0] + g[2]) / 2, by), ch, font=small, fill=(255, 255, 255, 255), anchor="ls")
            sx = min(1.45, 40 / max(1, g[2] - g[0]))
            t = t.resize((int(CW * 2 * sx), CH), Image.LANCZOS)
            c = t.width // 2 - CW // 2 - dx
            img.alpha_composite(t.crop((c, 0, c + CW, CH)), (x0, y0))
    png = os.path.join(OUT_BL, "da20_font.png")
    img.save(png)
    tga = os.path.join(OUT_IND, "da20_font.tga")
    img.save(tga)
    chk = Image.open(tga).convert("RGBA")
    # 'T' must have its bar at the top of its cell: compare ink in the top and bottom halves
    n = codes.index(ord("T"))
    cell = chk.crop(((n % 16) * CW, (n // 16) * CH, (n % 16) * CW + CW, (n // 16) * CH + CH))
    import numpy as np
    a = np.asarray(cell)[..., 3].astype(float)
    top_row = a[:CH // 2].sum(axis=1).max()
    bot_row = a[CH // 2:].sum(axis=1).max()
    assert top_row > 2 * bot_row, "font atlas came out upside down"
    write_font_dds(chk, os.path.join(OUT_IND, "da20_font.dds"), CW, CH)
    return png


# =========================================================================================== shared helpers
import numpy as np
import cv2

LBL = "Liberation Sans Narrow"
SANS = "Liberation Sans"
RNG = np.random.default_rng(20)


def label(ctx, s, x, y, size, align="c", color=(0.95, 0.95, 0.93), bold=True, font=LBL, rot=0.0):
    text(ctx, s, x, y, size, align=align, bold=bold, color=color, font=font, rot=rot)


def rrect(ctx, x, y, w, h, r):
    ctx.new_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 1.5 * math.pi)
    ctx.close_path()


def screw(ctx, x, y, r, slot_angle=None):
    g = cairo.RadialGradient(x - r * 0.3, y - r * 0.3, r * 0.1, x, y, r)
    g.add_color_stop_rgb(0, 0.78, 0.78, 0.80)
    g.add_color_stop_rgb(1, 0.30, 0.30, 0.32)
    ctx.set_source(g)
    ctx.arc(x, y, r, 0, 2 * math.pi)
    ctx.fill()
    a = RNG.uniform(0, math.pi) if slot_angle is None else slot_angle
    ctx.set_source_rgb(0.12, 0.12, 0.13)
    ctx.set_line_width(r * 0.28)
    ctx.move_to(x - r * 0.75 * math.cos(a), y - r * 0.75 * math.sin(a))
    ctx.line_to(x + r * 0.75 * math.cos(a), y + r * 0.75 * math.sin(a))
    ctx.stroke()
    ctx.move_to(x - r * 0.75 * math.cos(a + math.pi / 2), y - r * 0.75 * math.sin(a + math.pi / 2))
    ctx.line_to(x + r * 0.75 * math.cos(a + math.pi / 2), y + r * 0.75 * math.sin(a + math.pi / 2))
    ctx.stroke()


def to_np(surf):
    surf.flush()
    h, w = surf.get_height(), surf.get_width()
    return np.ndarray((h, w, 4), np.uint8, buffer=surf.get_data()).copy()   # BGRA


def grain(img, fine=4.0, mottle=6.0, mottle_scale=48, mask=None):
    """paint / plastic grain: per-pixel noise plus a low-frequency mottle (uint8 BGRA in place)"""
    h, w = img.shape[:2]
    n = RNG.normal(0, fine, (h, w)).astype(np.float32)
    small = RNG.normal(0, mottle, (max(2, h // mottle_scale), max(2, w // mottle_scale))).astype(np.float32)
    n += cv2.resize(small, (w, h), interpolation=cv2.INTER_CUBIC)
    if mask is not None:
        n *= mask
    for c in range(3):
        img[..., c] = np.clip(img[..., c].astype(np.float32) + n, 0, 255).astype(np.uint8)
    return img


def save(img, name, out_dir, alpha=False):
    h_, w_ = img.shape[:2]
    assert w_ & (w_ - 1) == 0 and h_ & (h_ - 1) == 0, "%s is %dx%d: DCS needs power-of-two sizes" % (name, w_, h_)
    png = os.path.join(OUT_BL, name + ".png")
    cv2.imwrite(png, img if alpha else img[..., :3])
    to_dds(png, os.path.join(out_dir, name + ".dds"), alpha=alpha)
    return png


def elem(eid):
    for e in cs.E:
        if e["id"] == eid:
            return e
    raise KeyError(eid)



def arc_band(ctx, cx, cy, r, w, a0, a1, color):
    ctx.new_path()
    ctx.set_source_rgb(*color)
    ctx.set_line_width(w)
    if a1 < a0:
        a0, a1 = a1, a0
    ctx.arc(cx, cy, r, a0, a1)
    ctx.stroke()


def tick(ctx, cx, cy, ang, r0, r1, w, color=(1, 1, 1)):
    ctx.new_path()
    ctx.set_source_rgb(*color)
    ctx.set_line_width(w)
    ctx.move_to(cx + r0 * math.cos(ang), cy + r0 * math.sin(ang))
    ctx.line_to(cx + r1 * math.cos(ang), cy + r1 * math.sin(ang))
    ctx.stroke()


GREEN, YELLOW, RED, WHITE = (0.1, 0.72, 0.15), (0.95, 0.78, 0.1), (0.85, 0.1, 0.1), (1, 1, 1)

# =========================================================================================== gauge faces
def needle_deg(start, span, frac):
    return math.radians(start + span * frac) - math.pi / 2


def dial_face(ctx, cx, cy, R):
    g = cairo.RadialGradient(cx, cy - R * 0.2, R * 0.1, cx, cy, R)
    g.add_color_stop_rgb(0, 0.085, 0.085, 0.09)
    g.add_color_stop_rgb(0.85, 0.055, 0.055, 0.06)
    g.add_color_stop_rgb(1, 0.02, 0.02, 0.022)
    ctx.set_source(g)
    ctx.arc(cx, cy, R, 0, 2 * math.pi)
    ctx.fill()


def dial_finish(ctx, cx, cy, R):
    """shadow of the bezel lip on the dial and a faint glass highlight"""
    g = cairo.RadialGradient(cx, cy, R * 0.86, cx, cy, R)
    g.add_color_stop_rgba(0, 0, 0, 0, 0)
    g.add_color_stop_rgba(1, 0, 0, 0, 0.75)
    ctx.set_source(g)
    ctx.arc(cx, cy, R, 0, 2 * math.pi)
    ctx.fill()
    ctx.save()
    ctx.arc(cx, cy, R * 0.97, 0, 2 * math.pi)
    ctx.clip()
    g = cairo.LinearGradient(cx - R, cy - R, cx + R * 0.2, cy + R * 0.2)
    g.add_color_stop_rgba(0, 1, 1, 1, 0.10)
    g.add_color_stop_rgba(0.45, 1, 1, 1, 0.025)
    g.add_color_stop_rgba(0.46, 1, 1, 1, 0.0)
    ctx.set_source(g)
    ctx.paint()
    ctx.restore()


def engine_dial(ctx, cx, cy, R, gid, vmin, vmax, major, minor, labels, fmt, bands, title, unit, redline=None, fs=0.17):
    e = elem(gid)
    n = e["needles"][0]
    st, sp = n["start"], n["span"]
    pf = e.get("pivot_frac", 0.0)
    px, py = cx, cy + pf * R
    if pf:      # edgewise dial: scale on a short arc near the top, centred on the low pivot
        k = (0.62 + pf)
        r_band, r_t0, r_t1, r_tm, r_lab = R * k * 1.13, R * k * 0.98, R * k * 1.20, R * k * 1.07, R * k * 0.80
    else:
        r_band, r_t0, r_t1, r_tm, r_lab = R * 0.80, R * 0.70, R * 0.86, R * 0.76, R * 0.50

    def ang(v):
        return needle_deg(st, sp, (v - vmin) / (vmax - vmin))
    dial_face(ctx, cx, cy, R)
    for v0, v1, col in bands:
        arc_band(ctx, px, py, r_band, R * 0.075, ang(v0), ang(v1), col)
    v = vmin
    while v <= vmax + 1e-6:
        tick(ctx, px, py, ang(v), r_t0, r_t1, R * 0.035, (0.96, 0.96, 0.94))
        v += major
    if minor:
        v = vmin
        while v <= vmax + 1e-6:
            tick(ctx, px, py, ang(v), r_tm, r_t1, R * 0.018, (0.9, 0.9, 0.88))
            v += minor
    if redline is not None:
        tick(ctx, px, py, ang(redline), r_t0 - R * 0.04, r_t1 + R * 0.03, R * 0.05, RED)
    for v in labels:
        a = ang(v)
        label(ctx, fmt(v), px + r_lab * math.cos(a), py + r_lab * math.sin(a), R * fs, font=SANS)
    if pf:
        label(ctx, title, cx, cy + R * 0.02, R * 0.15, font=SANS)
        if unit:
            label(ctx, unit, cx, cy + R * 0.20, R * 0.11, bold=False, font=SANS, color=(0.8, 0.8, 0.78))
    else:
        label(ctx, title, cx, cy + R * 0.40, R * 0.16, font=SANS)
        if unit:
            label(ctx, unit, cx, cy + R * 0.60, R * 0.11, bold=False, font=SANS, color=(0.8, 0.8, 0.78))
    dial_finish(ctx, cx, cy, R)
    return px, py, r_t0, r_t1


def make_gauges():
    S = 2048
    C = 384
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S)
    ctx = cairo.Context(surf)
    ctx.set_source_rgb(0.05, 0.05, 0.05)
    ctx.paint()

    def cell(name, col, row, w=1.0, h=1.0):
        x, y = col * C, row * C
        ATLAS[name] = dict(tex="da20_gauges", u0=x / S, v0=1 - (y + h * C) / S, u1=(x + w * C) / S, v1=1 - y / S)
        return x + w * C / 2, y + h * C / 2, min(w, h) * C / 2 - 1

    W = (0.96, 0.96, 0.94)
    # ---- tachometer (VDO style, with hour counter) ----
    cx, cy, R = cell("tach", 0, 0)
    n = elem("TACH")["needles"][0]
    dial_face(ctx, cx, cy, R)

    def ta(v):
        return needle_deg(n["start"], n["span"], v / 3500)
    arc_band(ctx, cx, cy, R * 0.81, R * 0.07, ta(700), ta(2800), GREEN)
    v = 0
    while v <= 3500:
        tick(ctx, cx, cy, ta(v), R * (0.70 if v % 500 == 0 else 0.77), R * 0.86, R * (0.032 if v % 500 == 0 else 0.016), W)
        v += 100
    tick(ctx, cx, cy, ta(2800), R * 0.66, R * 0.90, R * 0.05, RED)
    for v in range(0, 3501, 500):
        a = ta(v)
        label(ctx, str(v // 100), cx + R * 0.53 * math.cos(a), cy + R * 0.53 * math.sin(a), R * 0.15, font=SANS)
    label(ctx, "RPM", cx, cy - R * 0.30, R * 0.12, font=SANS)
    label(ctx, "x100", cx, cy - R * 0.16, R * 0.09, bold=False, font=SANS)
    ctx.set_source_rgb(0.01, 0.01, 0.01)
    rrect(ctx, cx - R * 0.27, cy + R * 0.255, R * 0.54, R * 0.17, R * 0.02)
    ctx.fill()
    for i, dgt in enumerate("029448"):
        bx = cx - R * 0.255 + i * R * 0.085
        ctx.set_source_rgb(*((0.92, 0.92, 0.9) if i < 5 else (0.0, 0.0, 0.0)))
        ctx.rectangle(bx + R * 0.004, cy + R * 0.27, R * 0.077, R * 0.14)
        ctx.fill()
        label(ctx, dgt, bx + R * 0.0425, cy + R * 0.34, R * 0.10, color=(0.05, 0.05, 0.05) if i < 5 else W, font=SANS)
    label(ctx, "HOURS", cx, cy + R * 0.52, R * 0.08, bold=False, font=SANS, color=(0.8, 0.8, 0.78))
    dial_finish(ctx, cx, cy, R)

    # ---- engine instruments (2 in), scales as on the DA20-C1 VDO dials ----
    def iv(*vals):
        return list(vals)

    def redtick(g, v, vmin, vmax):
        px, py, r0, r1 = g
        n_ = elem(gid_)["needles"][0]
        tick(ctx, px, py, needle_deg(n_["start"], n_["span"], (v - vmin) / (vmax - vmin)), r0 - 2, r1 + 4, R * 0.05, RED)
    cx, cy, R = cell("egt", 4, 0)
    engine_dial(ctx, cx, cy, R, "EGT", 250, 1650, 100, 50, iv(250, 450, 650, 850, 1050, 1250, 1450, 1650), lambda v: str(v // 10), [],
                "EGT", "x10 °F", fs=0.13)
    cx, cy, R = cell("cht", 0, 1)
    engine_dial(ctx, cx, cy, R, "CHT", 100, 600, 50, 25, iv(100, 200, 300, 400, 500, 600), lambda v: str(v),
                [(240, 460, GREEN), (460, 500, YELLOW)], "Cyl. Head Temp", "°F", redline=500, fs=0.12)
    gid_ = "FUELP"
    cx, cy, R = cell("fuelp", 1, 1)
    g = engine_dial(ctx, cx, cy, R, "FUELP", 0, 20, 5, 1, iv(3.5, 9, 16.5), lambda v: ("%g" % v), [(3.5, 16.5, GREEN)], "FUEL",
                    "PSI", fs=0.13)
    for rv in (3.5, 16.5):
        redtick(g, rv, 0, 20)
    gid_ = "FUELQTY"
    cx, cy, R = cell("fuelqty", 2, 1)
    g = engine_dial(ctx, cx, cy, R, "FUELQTY", 0, 24, 6, 3, iv(0, 6, 12, 18, 24), lambda v: {0: "0", 6: "1/4", 12: "1/2", 18: "3/4", 24: "F"}[v],
                    [(0, 2, YELLOW)], "FUEL", "Usable 24 US gal", fs=0.12)
    gid_ = "OILT"
    cx, cy, R = cell("oilt", 3, 1)
    g = engine_dial(ctx, cx, cy, R, "OILT", 50, 260, 50, 10, iv(75, 170, 220, 240), lambda v: str(v),
                    [(75, 170, YELLOW), (170, 220, GREEN), (220, 240, YELLOW)], "OIL", "°F", redline=240, fs=0.12)
    gid_ = "OILP"
    cx, cy, R = cell("oilp", 4, 1)
    g = engine_dial(ctx, cx, cy, R, "OILP", 0, 120, 20, 10, iv(10, 30, 60, 100), lambda v: str(v),
                    [(10, 30, YELLOW), (30, 60, GREEN), (60, 100, YELLOW)], "OIL", "PSI", redline=100, fs=0.12)
    redtick(g, 10, 0, 120)
    gid_ = "VOLTS"
    cx, cy, R = cell("volts", 0, 2)
    engine_dial(ctx, cx, cy, R, "VOLTS", 8, 16, 1, 0.5, iv(8, 10, 12, 14, 16), lambda v: str(int(v)),
                [(8, 11, RED), (11, 12.5, YELLOW), (12.5, 15, GREEN)], "VOLT", None, fs=0.12)
    gid_ = "AMPS"
    cx, cy, R = cell("amps", 1, 2)
    engine_dial(ctx, cx, cy, R, "AMPS", -60, 60, 20, 10, iv(-60, 0, 60), lambda v: str(abs(v)), [], "AMP", "-         +", fs=0.12)

    # ---- clock ----
    cx, cy, R = cell("clock", 1, 0)
    dial_face(ctx, cx, cy, R)
    for h in range(60):
        a = needle_deg(0, 360, h / 60)
        tick(ctx, cx, cy, a, R * (0.72 if h % 5 == 0 else 0.80), R * 0.87, R * (0.035 if h % 5 == 0 else 0.014), W)
    for h in range(1, 13):
        a = needle_deg(0, 360, h / 12)
        label(ctx, str(h), cx + R * 0.55 * math.cos(a), cy + R * 0.55 * math.sin(a), R * 0.17, font=SANS)
    dial_finish(ctx, cx, cy, R)

    # ---- standby airspeed (2 1/4 in) ----
    cx, cy, R = cell("stby_asi", 2, 0)
    dial_face(ctx, cx, cy, R)
    n = elem("STBY_ASI")["needles"][0]

    def asi_frac(v):
        if v <= 40:
            return v / 40 * n["out"][1]
        return n["out"][1] + (v - 40) / 160 * (n["out"][2] - n["out"][1])

    def aa(v):
        return needle_deg(0, 360, asi_frac(v))
    arc_band(ctx, cx, cy, R * 0.76, R * 0.05, aa(34), aa(78), W)
    arc_band(ctx, cx, cy, R * 0.83, R * 0.07, aa(42), aa(118), GREEN)
    arc_band(ctx, cx, cy, R * 0.83, R * 0.07, aa(118), aa(164), YELLOW)
    tick(ctx, cx, cy, aa(164), R * 0.72, R * 0.90, R * 0.045, RED)
    for v in range(40, 201, 5):
        tick(ctx, cx, cy, aa(v), R * (0.70 if v % 20 == 0 else (0.75 if v % 10 == 0 else 0.79)), R * 0.87,
             R * (0.030 if v % 20 == 0 else 0.014), W)
        if v % 20 == 0:
            a = aa(v)
            label(ctx, str(v), cx + R * 0.55 * math.cos(a), cy + R * 0.55 * math.sin(a), R * 0.13, font=SANS)
    label(ctx, "AIRSPEED", cx, cy - R * 0.18, R * 0.10, font=SANS)
    label(ctx, "KNOTS", cx, cy + R * 0.22, R * 0.09, bold=False, font=SANS)
    dial_finish(ctx, cx, cy, R)

    # ---- standby altimeter ----
    cx, cy, R = cell("stby_alt", 3, 0)
    dial_face(ctx, cx, cy, R)
    ctx.set_source_rgb(0.0, 0.0, 0.0)
    rrect(ctx, cx + R * 0.28, cy - R * 0.09, R * 0.40, R * 0.18, R * 0.02)
    ctx.fill()
    label(ctx, "29.92", cx + R * 0.48, cy, R * 0.11, font=SANS)
    for i in range(50):
        a = needle_deg(0, 360, i / 50)
        tick(ctx, cx, cy, a, R * (0.70 if i % 5 == 0 else 0.79), R * 0.87, R * (0.035 if i % 5 == 0 else 0.014), W)
    for i in range(10):
        a = needle_deg(0, 360, i / 10)
        label(ctx, str(i), cx + R * 0.56 * math.cos(a), cy + R * 0.56 * math.sin(a), R * 0.17, font=SANS)
    label(ctx, "ALT", cx, cy - R * 0.28, R * 0.12, font=SANS)
    label(ctx, "100 FEET", cx - R * 0.02, cy + R * 0.30, R * 0.075, bold=False, font=SANS)
    # crosshatch low-altitude flag window
    ctx.save()
    ctx.rectangle(cx - R * 0.22, cy - R * 0.12, R * 0.18, R * 0.10)
    ctx.clip()
    ctx.set_source_rgb(0.9, 0.9, 0.9)
    ctx.paint()
    ctx.set_source_rgb(0.05, 0.05, 0.05)
    ctx.set_line_width(R * 0.025)
    for k in range(-6, 8):
        ctx.move_to(cx - R * 0.22 + k * R * 0.04, cy - R * 0.12)
        ctx.line_to(cx - R * 0.22 + k * R * 0.04 + R * 0.10, cy - R * 0.02)
        ctx.stroke()
    ctx.restore()
    dial_finish(ctx, cx, cy, R)

    # ---- trim indicator scale (narrow strip) and compass deviation card ----
    x0, y0 = 2 * C, 2 * C
    ATLAS["trim_scale"] = dict(tex="da20_gauges", u0=x0 / S, v0=1 - (y0 + C) / S, u1=(x0 + C / 4) / S, v1=1 - y0 / S)
    ctx.set_source_rgb(0.02, 0.02, 0.02)
    ctx.rectangle(x0, y0, C / 4, C)
    ctx.fill()
    for k in range(11):
        yy = y0 + C * 0.06 + k * C * 0.088
        ctx.set_source_rgb(0.55, 0.55, 0.55)
        ctx.rectangle(x0 + C * 0.07, yy, C * 0.11, C * 0.006 if k != 5 else C * 0.012)
        ctx.fill()
    ctx.set_source_rgb(0.55, 0.55, 0.0)
    ctx.rectangle(x0 + C * 0.07, y0 + C * 0.06 + 6 * C * 0.088, C * 0.11, C * 0.010)
    ctx.fill()
    x0 = 2 * C + C / 2
    ATLAS["devcard"] = dict(tex="da20_gauges", u0=x0 / S, v0=1 - (y0 + C * 0.45) / S, u1=(x0 + C) / S, v1=1 - y0 / S)
    ctx.set_source_rgb(0.93, 0.93, 0.90)
    ctx.rectangle(x0, y0, C, C * 0.45)
    ctx.fill()
    ctx.set_source_rgb(0.1, 0.1, 0.1)
    ctx.set_line_width(2)
    label(ctx, "FOR      N    30    60    E   120  150", x0 + C * 0.5, y0 + C * 0.10, C * 0.065, color=(0.1, 0.1, 0.1), bold=False)
    label(ctx, "STEER  359   29    61   91  121  151", x0 + C * 0.5, y0 + C * 0.19, C * 0.065, color=(0.1, 0.1, 0.1), bold=False)
    label(ctx, "FOR      S    210  240   W   300  330", x0 + C * 0.5, y0 + C * 0.28, C * 0.065, color=(0.1, 0.1, 0.1), bold=False)
    label(ctx, "STEER  181  211  239  270  299  331", x0 + C * 0.5, y0 + C * 0.37, C * 0.065, color=(0.1, 0.1, 0.1), bold=False)

    # ---- compass card strip (360 deg across the width) ----
    x, y, w, h = 0, 3 * C, S, C // 2
    ATLAS["compass"] = dict(tex="da20_gauges", u0=0, v0=1 - (y + h) / S, u1=1, v1=1 - y / S)
    ctx.set_source_rgb(0.06, 0.06, 0.06)
    ctx.rectangle(x, y, w, h)
    ctx.fill()
    ctx.save()
    ctx.rectangle(x, y, w, h)
    ctx.clip()
    for d in range(0, 360, 5):
        for wrap in (0, -w):                 # N sits on the seam: draw both halves
            px_ = x + (1 - d / 360) * w + wrap   # heading decreases left -> right, as a wet compass card is read
            tick(ctx, px_, y + h * 0.95, -math.pi / 2, 0, h * (0.32 if d % 30 == 0 else (0.22 if d % 10 == 0 else 0.13)), 4, W)
            if d % 30 == 0:
                lab = {0: "N", 90: "E", 180: "S", 270: "W"}.get(d, str(d // 10))
                label(ctx, lab, px_, y + h * 0.36, h * 0.40, font=SANS)
    ctx.restore()
    img = to_np(surf)
    grain(img, fine=2.0, mottle=0.8, mottle_scale=24)
    return save(img, "da20_gauges", OUT_TEX)


# =========================================================================================== faceplates
def make_bezels():
    # drawn in the pixels of the first 2048 sheet; only the G500 (its top left 1600 x 1082) is still used, so the texture shows that
    # part alone, about five times as fine. The units further down fall off the sheet.
    SU, SV = 1640, 1090
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 8192, 4096)
    ctx = cairo.Context(surf)
    ctx.scale(8192 / SU, 4096 / SV)
    ctx.set_source_rgb(0.08, 0.08, 0.085)
    ctx.paint()
    boxes = cs.BOXES

    def region(name, x, y, wpx, box=None, h_m=None, w_m=None):
        w_m = w_m if w_m is not None else boxes[box]["w"]
        h_m = h_m if h_m is not None else boxes[box]["h"]
        hpx = int(round(wpx * h_m / w_m))
        ATLAS[name] = dict(tex="da20_bezels", u0=x / SU, v0=1 - (y + hpx) / SV, u1=(x + wpx) / SU, v1=1 - y / SV)
        sc = wpx / w_m
        return x, y, wpx, hpx, sc

    def mapper(box, x0, y0, sc):
        b = boxes[box]
        return lambda u, v: (x0 + (u - (b["u"] - b["w"] / 2)) * sc, y0 + ((b["v"] + b["h"] / 2) - v) * sc)

    def face(x0, y0, w, h, col=(0.10, 0.10, 0.105), r=12):
        ctx.set_source_rgb(*col)                      # one even colour: a dark gradient bands in a compressed texture
        ctx.rectangle(x0, y0, w, h)
        ctx.fill()

    def key(px_, e, sc, fs, txt=None, col=(0.16, 0.16, 0.17)):
        a, b = px_(e["u"], e["v"])
        sz = e.get("size", (0.012, 0.006))
        kw, kh = sz[0] * sc, sz[1] * sc
        g = cairo.LinearGradient(0, b - kh / 2, 0, b + kh / 2)
        g.add_color_stop_rgb(0, col[0] + 0.07, col[1] + 0.07, col[2] + 0.07)
        g.add_color_stop_rgb(1, col[0] - 0.03, col[1] - 0.03, col[2] - 0.03)
        ctx.set_source(g)
        rrect(ctx, a - kw / 2, b - kh / 2, kw, kh, min(kw, kh) * 0.22)
        ctx.fill()
        t = e.get("label", "") if txt is None else txt
        if t:
            lines = t.split("|")
            for i, ln in enumerate(lines):
                label(ctx, ln, a, b + (i - (len(lines) - 1) / 2) * fs * 1.05, fs if len(lines) == 1 else fs * 0.85, font=SANS)

    def screen(px_, d, sc, col=(0.0, 0.0, 0.0), frame=6):
        a, b = px_(d["u"] - d["w"] / 2, d["v"] + d["h"] / 2)
        ctx.set_source_rgb(0.02, 0.02, 0.02)
        ctx.rectangle(a - frame, b - frame, d["w"] * sc + 2 * frame, d["h"] * sc + 2 * frame)
        ctx.fill()
        ctx.set_source_rgb(*col)
        ctx.rectangle(a, b, d["w"] * sc, d["h"] * sc)
        ctx.fill()

    def knob_ring(px_, e, sc):
        a, b = px_(e["u"], e["v"])
        ctx.set_source_rgb(0.03, 0.03, 0.03)
        ctx.arc(a, b, (e.get("radius", 0.008) + 0.0015) * sc, 0, 2 * math.pi)
        ctx.fill()

    def dev_items(dev):
        return [e for e in cs.E if e.get("dev") == dev and "u" in e]

    # ---- G500 (GDU 620): portrait screens, keys down both sides, softkeys under the screens ----
    x0, y0, w, h, sc = region("g500", 0, 0, 1600, "G500")
    face(x0, y0, w, h, (0.09, 0.09, 0.095))
    px_ = mapper("G500", x0, y0, sc)
    for d in (cs.DISPLAYS["PFD"], cs.DISPLAYS["MFD"]):
        screen(px_, d, sc, frame=10)
    for e in dev_items("G500"):
        if e["kind"] == "button" and not e.get("cap"):
            if e.get("rocker"):
                # RNG rocker: one key body with an up and a down triangle, as on the GDU 620
                key(px_, e, sc, 0)
                a_, b_ = px_(e["u"], e["v"])
                t = 0.0022 * sc
                ctx.set_source_rgb(0.92, 0.92, 0.92)
                d = -1 if e["rocker"] == "top" else 1
                ctx.move_to(a_, b_ + d * t)
                ctx.line_to(a_ - t * 1.15, b_ - d * t * 0.8)
                ctx.line_to(a_ + t * 1.15, b_ - d * t * 0.8)
                ctx.close_path()
                ctx.fill()
            elif e["id"].startswith(("PFD_SK", "MFD_SK")):
                # soft keys: a white triangle on the key, a small tick on the bezel above it
                key(px_, e, sc, 0)
                a_, b_ = px_(e["u"], e["v"])
                t = 0.0016 * sc
                ctx.set_source_rgb(0.95, 0.95, 0.95)
                ctx.move_to(a_, b_ - t * 0.9)
                ctx.line_to(a_ - t * 1.3, b_ + t * 0.7)
                ctx.line_to(a_ + t * 1.3, b_ + t * 0.7)
                ctx.close_path()
                ctx.fill()
                ta, tb = px_(e["u"], e["v"] + e["size"][1] / 2 + 0.0022)
                ctx.set_source_rgb(0.55, 0.55, 0.55)
                ctx.set_line_width(3)
                ctx.move_to(ta - 7, tb - 5)
                ctx.line_to(ta, tb + 2)
                ctx.line_to(ta + 7, tb - 5)
                ctx.stroke()
            else:
                key(px_, e, sc, 17 if e.get("label") else 0)
        elif e["kind"] == "knob":
            knob_ring(px_, e, sc)
    GREY_LBL = (0.80, 0.80, 0.80)
    # bar between the two LCDs and the card slot under it
    gu, gv = cs.G500["u"], cs.G500["v"]
    a_, b_ = px_(gu - 0.0055, gv + 0.077)
    c_, d_ = px_(gu + 0.0075, gv - 0.0585)
    ctx.set_source_rgb(0.20, 0.20, 0.21)
    ctx.rectangle(a_, b_, c_ - a_, d_ - b_)
    ctx.fill()
    a_, b_ = px_(gu - 0.012, gv - 0.0735)
    c_, d_ = px_(gu + 0.012, gv - 0.0765)
    ctx.set_source_rgb(0.03, 0.03, 0.03)
    rrect(ctx, a_, b_, c_ - a_, d_ - b_, 3)
    ctx.fill()
    ctx.set_source_rgb(0.30, 0.30, 0.30)
    ctx.set_line_width(2)
    rrect(ctx, a_ - 4, b_ - 4, c_ - a_ + 8, d_ - b_ + 8, 5)
    ctx.stroke()
    # HDG / CRS / ALT / V/S / BARO joined by a line that ends in an arrow toward the PFD knob
    keys_l = [e for e in cs.E if e.get("id") in ("PFD_HDG", "PFD_CRS", "PFD_ALT", "PFD_VS", "PFD_BARO")]
    ctx.set_source_rgb(*GREY_LBL)
    ctx.set_line_width(3)
    for e1, e2 in zip(keys_l, keys_l[1:]):
        a_, b_ = px_(e1["u"], e1["v"] - e1["size"][1] / 2 - 0.0012)
        c_, d_ = px_(e2["u"], e2["v"] + e2["size"][1] / 2 + 0.0012)
        ctx.move_to(a_, b_)
        ctx.line_to(c_, d_)
        ctx.stroke()
    eb = keys_l[-1]
    a_, b_ = px_(eb["u"], eb["v"] - eb["size"][1] / 2 - 0.0012)
    c_, d_ = px_(eb["u"], eb["v"] - eb["size"][1] / 2 - 0.0060)
    ctx.move_to(a_, b_)
    ctx.line_to(c_, d_)
    ctx.line_to(c_ + 0.0030 * sc, d_)
    ctx.stroke()
    ctx.move_to(c_ + 0.0030 * sc + 6, d_)
    ctx.line_to(c_ + 0.0030 * sc - 4, d_ - 6)
    ctx.line_to(c_ + 0.0030 * sc - 4, d_ + 6)
    ctx.close_path()
    ctx.fill()
    # RNG between the rocker halves; DFLT MAP under ENT with a bracket from CLR
    up = next(e for e in cs.E if e.get("id") == "MFD_RNG_UP")
    dn = next(e for e in cs.E if e.get("id") == "MFD_RNG_DN")
    a_, b_ = px_(up["u"], (up["v"] + dn["v"]) / 2)
    label(ctx, "RNG", a_, b_, 17, font=SANS, bold=False, color=GREY_LBL)
    clr = next(e for e in cs.E if e.get("id") == "MFD_CLR")
    ent = next(e for e in cs.E if e.get("id") == "MFD_ENT")
    a_, b_ = px_(ent["u"], ent["v"] - ent["size"][1] / 2 - 0.0030)
    label(ctx, "DFLT", a_, b_, 14, font=SANS, bold=False, color=GREY_LBL)
    label(ctx, "MAP", a_, b_ + 15, 14, font=SANS, bold=False, color=GREY_LBL)
    xr = px_(ent["u"] + ent["size"][0] / 2 + 0.0018, 0)[0]
    y1 = px_(0, clr["v"])[1]
    y2 = px_(0, ent["v"] - ent["size"][1] / 2 - 0.0042)[1]
    ctx.move_to(xr, y1)
    ctx.line_to(xr, y2)
    ctx.line_to(xr - 10, y2)
    ctx.stroke()
    # (no maker's name on the top bezel: the mod is public)
    for (su, sv) in ((-0.1165, 0.0780), (0.1165, 0.0780), (-0.1165, -0.0780), (0.1165, -0.0780), (0.1180, 0.0210)):
        a_, b_ = px_(gu + su, gv + sv)
        screw(ctx, a_, b_, 10)

    GREY_TXT = (0.82, 0.82, 0.80)

    def unit_face(bid, x0, y0, wpx):
        x0, y0, w, h, sc = region(bid.lower(), x0, y0, wpx, bid)
        face(x0, y0, w, h, (0.085, 0.085, 0.09))
        # faceplate edge highlight and a recessed lip
        ctx.set_source_rgba(1, 1, 1, 0.08)
        ctx.set_line_width(3)
        ctx.rectangle(x0 + 2, y0 + 2, w - 4, h - 4)
        ctx.stroke()
        px_ = mapper(bid, x0, y0, sc)
        upx = lambda x, y: px_(*cs.unit_uv(bid, x, y))
        return px_, upx, sc

    def unit_items(px_, sc, dev, fs):
        for e in dev_items(dev):
            if e["kind"] in ("button", "button_dummy") and not e.get("cap"):
                key(px_, e, sc, fs)
            elif e["kind"] in ("knob", "knob_static"):
                knob_ring(px_, e, sc)

    def T(upx, s_, x, y, fs, color=GREY_TXT, bold=False, align="c"):
        a, b = upx(x, y)
        label(ctx, s_, a, b, fs, font=SANS, bold=bold, color=color, align=align)

    # ---- GMA 340 audio panel ----
    px_, upx, sc = unit_face("GMA340", 0, 1090, 1000)
    unit_items(px_, sc, "AUDIO_PANEL", 13)
    for x, col, lab in ((45, (0.55, 0.62, 0.9), "A"), (92, (0.12, 0.25, 0.85), "O"), (140, (0.92, 0.42, 0.12), "M")):
        a, b = upx(x - 20, 480)
        c, d = upx(x + 20, 525)
        ctx.set_source_rgb(*col)
        ctx.rectangle(a, b, c - a, d - b)
        ctx.fill()
        T(upx, lab, x, 503, 17, color=(0.05, 0.05, 0.08) if lab != "O" else (0.7, 0.75, 0.9), bold=True)
    T(upx, "GMA 340", 965, 432, 11)
    T(upx, "PILOT", 85, 618, 13)
    T(upx, "COPILOT", 965, 618, 13)
    T(upx, "HI", 240, 553, 12); T(upx, "LO", 240, 580, 12)
    T(upx, "SPKR", 742, 532, 12, align="l"); T(upx, "PA", 742, 595, 12, align="l")
    T(upx, "CABIN AUDIO", 690, 565, 9); T(upx, "ICS ISOLATION", 818, 563, 9)
    T(upx, "PILOT", 842, 532, 12, align="l"); T(upx, "CREW", 842, 595, 12, align="l")
    # ---- GNS 430W ----
    px_, upx, sc = unit_face("GNS430", 0, 1310, 1000)
    screen(px_, cs.DISPLAYS["GNS"], sc, frame=10)
    unit_items(px_, sc, "GNS430", 13)
    T(upx, "GNS 430", 965, 655, 11)
    T(upx, "COM/VLOC", 210, 950, 13)
    T(upx, "GPS", 1000, 888, 13)
    T(upx, "DEFAULT", 885, 875, 8); T(upx, "NAV", 885, 890, 8)
    T(upx, "PWR VOL", 125, 790, 8); T(upx, "PUSH SQ", 125, 803, 8)
    T(upx, "VOL PUSH ID", 125, 897, 8)
    for x0_, y0_, y1_ in ((60, 730, 920), (175, 730, 920)):
        a, b = upx(x0_, y0_)
        c, d = upx(x0_ + 25, y1_)
        ctx.set_source_rgb(0.04, 0.04, 0.045)
        ctx.rectangle(a, b, c - a, d - b)
        ctx.fill()
    # ---- SL40 ----
    px_, upx, sc = unit_face("SL40", 1010, 1530, 1000)
    a, b = upx(60, 1095)
    c, d = upx(1030, 1180)
    ctx.set_source_rgb(0.03, 0.035, 0.03)
    ctx.rectangle(a, b, c - a, d - b)
    ctx.fill()
    screen(px_, cs.DISPLAYS["SL40"], sc, col=(0.02, 0.04, 0.02), frame=3)
    unit_items(px_, sc, "SL40", 12)
    T(upx, "SL 40", 990, 1090, 11)
    T(upx, "PULL SQUELCH", 140, 1205, 10, align="c")
    # ---- GTX 330 transponder ----
    px_, upx, sc = unit_face("GTX330", 0, 1760, 1000)
    a, b = upx(320, 1312)
    c, d = upx(860, 1472)
    ctx.set_source_rgb(0.30, 0.22, 0.10)
    ctx.rectangle(a - 5, b - 5, c - a + 10, d - b + 10)
    ctx.fill()
    screen(px_, cs.DISPLAYS["GTX"], sc, col=(0.03, 0.02, 0.0), frame=4)
    unit_items(px_, sc, "XPDR", 13)
    T(upx, "GTX 330", 985, 1298, 11)
    # ---- Hobbs meter (hex bezel, mechanical counter window) ----
    x0, y0, w, h, sc = region("hobbs", 1620, 0, 300, "HOBBS")
    ctx.set_source_rgb(0.05, 0.05, 0.05)
    ctx.rectangle(x0, y0, w, h)
    ctx.fill()
    px_ = mapper("HOBBS", x0, y0, sc)
    d_ = cs.DISPLAYS["HOBBS"]
    a, b = px_(d_["u"] - d_["w"] / 2 - 0.002, d_["v"] + d_["h"] / 2 + 0.0055)
    c, dd = px_(d_["u"] + d_["w"] / 2 + 0.002, d_["v"] - d_["h"] / 2 - 0.0055)
    ctx.set_source_rgb(0.01, 0.01, 0.01)
    rrect(ctx, a, b, c - a, dd - b, 6)
    ctx.fill()
    screen(px_, d_, sc, frame=2)
    label(ctx, "QUARTZ", x0 + w / 2, b + 12, 13, font=SANS)
    label(ctx, "HOURS", x0 + w / 2, dd - 11, 13, font=SANS)
    for sx in (x0 + 20, x0 + w - 20):
        screw(ctx, sx, y0 + h / 2, 7)

    # ---- centre console placards (layout from cs.CONSOLE and the control positions) ----
    C = cs.CONSOLE
    up_full = math.hypot(C["x_front"] - C["x_knee"], C["y_front_top"] - C["y_knee"])
    lo_full = math.hypot(C["x_knee"] - C["x_rear"], C["y_knee"] - C["y_rear_top"])
    up_len, lo_len = up_full - 0.020, lo_full - 0.024
    cw = 2 * (C["half_w"] - 0.010)
    dark = (0.07, 0.07, 0.07)
    plate = (0.62, 0.625, 0.63)

    def slot(xx, ya, yb, wpx):
        ctx.set_source_rgb(0.16, 0.16, 0.17)
        rrect(ctx, xx - wpx * 1.9, ya - wpx * 1.2, wpx * 3.8, yb - ya + wpx * 2.4, wpx * 1.6)
        ctx.fill()
        ctx.set_source_rgb(0.02, 0.02, 0.02)
        rrect(ctx, xx - wpx / 2, ya, wpx, yb - ya, wpx / 2)
        ctx.fill()

    def ticks(xx, ya, yb, n, side, length):
        ctx.set_source_rgb(*dark)
        ctx.set_line_width(2)
        for k in range(n):
            y = ya + (yb - ya) * k / (n - 1)
            ctx.move_to(xx, y)
            ctx.line_to(xx + side * length, y)
        ctx.stroke()

    x0, y0, w, h, sc = region("console_upper", 1620, 160, 380, h_m=up_len, w_m=cw)
    face(x0, y0, w, h, plate)
    cx = x0 + w / 2
    for e in cs.E:
        if e.get("kind") != "slider":
            continue
        s_pos = math.hypot(C["x_front"] - e["pos"][0], C["y_front_top"] - e["pos"][1]) - 0.010
        xx = cx + e["pos"][2] * sc
        ya, yb = y0 + s_pos * sc, y0 + (s_pos + e["travel"]) * sc
        slot(xx, ya, yb, 0.0042 * sc)
        top, bot, name = {"CABIN_HEAT": ("OFF", "ON", "HEAT"), "DEFROST": ("DEFROST", "FLOOR", "AIR"),
                          "PARK_BRAKE": ("OFF", "SET", "PARKING|BRAKE")}[e["id"]]
        ticks(xx + 0.0115 * sc, ya, yb, 5, 1, 0.003 * sc)
        for li, ln in enumerate(name.split("|")):
            label(ctx, ln, xx, y0 + 0.0045 * sc + li * 0.0042 * sc - (0.002 * sc if "|" in name else 0), 17, color=dark)
        label(ctx, top, xx + 0.0205 * sc, ya, 12, color=dark, bold=False, align="c")
        label(ctx, bot, xx + 0.0205 * sc, yb, 12, color=(0.65, 0.05, 0.03) if bot == "SET" else dark, bold=bot == "SET")
    for sx in (x0 + 12, x0 + w - 12):
        for sy in (y0 + 12, y0 + h - 12):
            screw(ctx, sx, sy, 6)

    x0, y0, w, h, sc = region("console_lower", 1620, 610, 370, h_m=lo_len, w_m=cw)
    face(x0, y0, w, h, plate)
    cx = x0 + w / 2
    for e in cs.E:
        if e.get("kind") != "lever" or "pos" not in e:
            continue
        s_pos = math.hypot(C["x_knee"] - e["pos"][0], C["y_knee"] - e["pos"][1]) - 0.012
        sw = max(abs(a) for a in e["swing"])
        half = 0.085 * math.tan(math.radians(sw)) + 0.006
        xx = cx + e["pos"][2] * sc
        ya, yb = y0 + (s_pos - half) * sc, y0 + (s_pos + half) * sc
        slot(xx, ya, yb, 0.0045 * sc)
        fwd, aft, name = {"ALT_AIR": ("OFF", "ON", "ALTERNATE AIR"), "THROTTLE": ("FULL", "IDLE", "POWER"),
                          "MIXTURE": ("RICH", "LEAN", "MIXTURE")}[e["id"]]
        label(ctx, fwd, xx, ya - 0.008 * sc, 15, color=dark)
        label(ctx, aft, xx, yb + 0.008 * sc, 15, color=dark)
        label(ctx, name, xx + 0.0115 * sc * (1 if e["pos"][2] < 0.02 else -1), (ya + yb) / 2, 15, color=dark, rot=-math.pi / 2)
    label(ctx, "FRICTION", x0 + 0.010 * sc, y0 + h - 0.016 * sc, 12, color=dark, bold=False, align="l")
    label(ctx, "<- INCREASE", x0 + 0.010 * sc, y0 + h - 0.009 * sc, 11, color=dark, bold=False, align="l")
    for sx in (x0 + 12, x0 + w - 12):
        for sy in (y0 + 12, y0 + h - 12):
            screw(ctx, sx, sy, 6)
    img = to_np(surf)
    return save(img, "da20_bezels", OUT_TEX)


# =========================================================================================== seats / harness / carpet
def make_seat():
    """da20_seat: tan perforated leather mapped over the seat (u = across, v = along the seat profile from the front
    lip to the top of the backrest), with stitched seams; a grey harness webbing strip and a dark carpet strip"""
    S = 2048
    St = cs.SEAT
    P = St["path"]
    L = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(P, P[1:]))
    wid = 2 * 0.2
    k = 2.6                                     # metric drawing resolution, px per mm
    Wm, Hm = int(wid * 1000 * k), int(L * 1000 * k)
    base = np.array([92, 140, 192], np.float32)  # BGR tan leather (photo: caramel)
    img = np.zeros((Hm, Wm, 3), np.float32) + base
    # pebble grain: two noise octaves with a soft cellular look
    n1 = cv2.GaussianBlur(RNG.normal(0, 1, (Hm, Wm)).astype(np.float32), (0, 0), 1.3 * k / 2.6)
    n2 = cv2.resize(RNG.normal(0, 1, (Hm // 24 + 2, Wm // 24 + 2)).astype(np.float32), (Wm, Hm), interpolation=cv2.INTER_CUBIC)
    shade = 1.0 + 0.05 * np.clip(n1 * 2.2, -1.5, 1.5) - 0.03 * np.abs(n1 * 3).clip(0, 1) + 0.018 * n2
    img *= shade[..., None]
    u_of = lambda w: (w + 1) / 2 * Wm
    v_of = lambda f: (1 - f) * Hm
    panel = St["panel"]
    seams = St["seams"]
    crease = St["crease"]
    # perforations in the centre panels (not over the seams, the crease or the stick well)
    yy, xx = np.mgrid[0:Hm, 0:Wm]
    sp = 5.5 * k
    dots = (((xx % sp) - sp / 2) ** 2 + (((yy + (xx // sp % 2) * sp / 2) % sp) - sp / 2) ** 2) < (0.75 * k) ** 2
    w_ = xx / Wm * 2 - 1
    f_ = 1 - yy / Hm
    m = (np.abs(w_) < panel - 0.06) & (f_ > 0.13) & (f_ < 0.97)
    for sf in seams + [crease]:
        m &= np.abs(f_ - sf) * L * 1000 > 9
    img[dots & m] *= 0.62
    # stitching: double rows of short stitches beside each seam (thread a little lighter than the leather)
    thread = (110, 160, 205)
    sh = (30, 55, 85)
    def stitch_h(f, x0, x1):
        y = v_of(f)
        for off in (-3.0 * k, 3.0 * k):
            yy_ = int(y + off)
            for x in np.arange(x0, x1, 3.2 * k):
                cv2.line(img, (int(x), yy_), (int(x + 2.0 * k), yy_), thread, max(1, int(0.55 * k)), cv2.LINE_AA)
        cv2.line(img, (int(x0), int(y)), (int(x1), int(y)), sh, int(1.6 * k), cv2.LINE_AA)
    def stitch_v(w, f0, f1):
        x = u_of(w)
        for off in (-3.0 * k, 3.0 * k):
            xx_ = int(x + off)
            for y in np.arange(v_of(f1), v_of(f0), 3.2 * k):
                cv2.line(img, (xx_, int(y)), (xx_, int(y + 2.0 * k)), thread, max(1, int(0.55 * k)), cv2.LINE_AA)
        cv2.line(img, (int(x), int(v_of(f1))), (int(x), int(v_of(f0))), sh, int(1.6 * k), cv2.LINE_AA)
    for sf in seams:
        stitch_h(sf, u_of(-panel), u_of(panel))
    stitch_h(crease, 0, Wm)
    for w in (-panel, panel):
        stitch_v(w, 0.10, 0.995)
    # piping round the seat edge
    for w in (-0.93, 0.93):
        stitch_v(w, 0.02, 0.995)
    img = cv2.resize(np.clip(img, 0, 255).astype(np.uint8), (int(S * 0.75), S), interpolation=cv2.INTER_AREA)
    out = np.zeros((S, S, 3), np.uint8)
    out[:, :img.shape[1]] = img
    out[:, img.shape[1]:] = img[:, -1:]
    # harness webbing (u 0.765 - 0.855): grey woven polyester with a twill and stitched edges
    u0, u1 = int(0.765 * S), int(0.855 * S)
    ww = u1 - u0
    yy, xx = np.mgrid[0:S, 0:ww]
    tw = ((xx + yy) % 6 < 3).astype(np.float32) * 10 + ((xx - yy) % 9 < 2).astype(np.float32) * 6
    webc = np.array([96, 94, 90], np.float32)
    web = webc[None, None, :] + tw[..., None] - 8 + RNG.normal(0, 3, (S, ww, 1)).astype(np.float32)
    edge = (np.minimum(xx, ww - 1 - xx) < 6)[..., None]
    web = np.where(edge, web * 0.75, web)
    out[:, u0:u1] = np.clip(web, 0, 255).astype(np.uint8)
    # carpet (u 0.87 - 1.0): dark grey loop pile
    c0 = int(0.87 * S)
    cwid = S - c0
    pile = 48 + RNG.normal(0, 9, (S, cwid)).astype(np.float32)
    pile = cv2.GaussianBlur(pile, (0, 0), 0.8) + cv2.resize(RNG.normal(0, 4, (S // 32, cwid // 32 + 1)).astype(np.float32), (cwid, S))
    out[:, c0:] = np.clip(np.stack([pile * 1.02, pile, pile * 0.97], -1), 0, 255).astype(np.uint8)
    return save(out, "da20_seat", OUT_TEX)


# =========================================================================================== panel
def make_panel():
    ext = cs.PANEL_EXTENT
    W = 4096
    H = int(W * (ext["v1"] - ext["v0"]) / (ext["u1"] - ext["u0"]))
    sc = W / (ext["u1"] - ext["u0"])
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    ctx = cairo.Context(surf)
    GREY = (0.60, 0.60, 0.585)
    ctx.set_source_rgb(*GREY)
    ctx.paint()
    ATLAS["panel"] = dict(tex="da20_panel", u0=0, v0=0, u1=1, v1=1, ext=ext)

    def px(u, v):
        return (u - ext["u0"]) * sc, (ext["v1"] - v) * sc

    def mm(x):
        return x * sc / 1000.0

    # soft shadows round everything that stands proud of the panel (baked ambient occlusion)
    shadow = np.zeros((H, W), np.float32)

    def sh_circle(u, v, r, s=1.0):
        a, b = px(u, v)
        cv2.circle(shadow, (int(a), int(b)), int(r * sc), s, -1, lineType=cv2.LINE_AA)

    def sh_rect(u0, v0, u1, v1, s=1.0):
        a, b = px(u0, v1)
        c, d = px(u1, v0)
        cv2.rectangle(shadow, (int(a), int(b)), (int(c), int(d)), s, -1)
    for e in cs.E:
        k = e["kind"]
        if "u" not in e:
            continue
        if k == "gauge":
            sh_circle(e["u"], e["v"], e["d"] / 2 + 0.0055, 1.0)
        elif k == "compass":
            sh_circle(e["u"], e["v"], 0.026, 1.0)
    for bid, b in cs.BOXES.items():
        sh_rect(b["u"] - b["w"] / 2, b["v"] - b["h"] / 2, b["u"] + b["w"] / 2, b["v"] + b["h"] / 2, 1.0)
    for vt in cs.VENTS:
        sh_circle(vt["u"], vt["v"], vt["r"] + 0.004, 1.0)
    for pname, poly in cs.PLATES.items():
        pts = np.array([px(u, v) for u, v in poly], np.int32)
        cv2.fillPoly(shadow, [pts], 0.6 if pname in ("strip", "cbpanel", "trimbox") else 0.3)
    shadow = cv2.GaussianBlur(shadow, (0, 0), mm(2.2))
    shadow = np.clip(shadow, 0, 1)
    # edge darkening under the padded rim
    outline = cs.PANEL_OUTLINE
    rim = np.zeros((H, W), np.float32)
    pts = [px(-hw, v) for v, hw in outline] + [px(hw, v) for v, hw in reversed(outline)]
    cv2.polylines(rim, [np.array(pts, np.int32)], False, 1.0, int(mm(8)))
    rim = cv2.GaussianBlur(rim, (0, 0), mm(6))

    # ---- black plates (drawn here, raised as geometry in the builder) ----
    BLACK = (0.075, 0.075, 0.08)
    for pname, poly in cs.PLATES.items():
        ctx.new_path()
        for i, (u, v) in enumerate(poly):
            a, b = px(u, v)
            (ctx.move_to if i == 0 else ctx.line_to)(a, b)
        ctx.close_path()
        ctx.set_source_rgb(*BLACK)
        ctx.fill()
    WT = (0.93, 0.93, 0.90)

    def L(s, u, v, size_mm, align="c", color=WT, bold=True, rot=0.0):
        a, b = px(u, v)
        label(ctx, s, a, b, mm(size_mm * 1.3), align=align, color=color, bold=bold, rot=rot)

    def hline(u0, u1, v, wmm=0.35):
        a, b = px(u0, v)
        c, _ = px(u1, v)
        ctx.set_source_rgb(*WT)
        ctx.set_line_width(mm(wmm))
        ctx.move_to(a, b)
        ctx.line_to(c, b)
        ctx.stroke()

    # ---- bottom switch strip ----
    sv = -0.163
    for e in cs.E:
        if e["kind"] == "rocker" and e["id"] not in ("BAT", "GEN", "AVMASTER", "FUELPUMP", "PRIME"):
            L(e["label"], e["u"], sv + 0.0175, 2.0 if len(e["label"]) < 8 else 1.8)
    def vline(u, v0, v1, wmm=0.35):
        a, b = px(u, v0)
        _, d = px(u, v1)
        ctx.set_source_rgb(*WT)
        ctx.set_line_width(mm(wmm))
        ctx.move_to(a, b)
        ctx.line_to(a, d)
        ctx.stroke()
    # LIGHTS bracket from PULSE to INSTRUMENT LT. (as on the placard of the DA20-C1)
    hline(-0.376, -0.346, -0.1835); hline(-0.312, -0.226, -0.1835)
    vline(-0.376, -0.1835, -0.1795); vline(-0.226, -0.1835, -0.1795)
    L("LIGHTS", -0.329, -0.1835, 2.0)
    L("AUTO", -0.397, sv + 0.0195, 1.6); L("PILOT", -0.397, sv + 0.0160, 1.6)
    L("INSTRUMENT LT.", -0.240, sv + 0.0175, 2.0)
    L("ON", -0.2595, sv + 0.0035, 1.8, bold=False); L("OFF", -0.2595, sv - 0.0095, 1.8, bold=False)
    ig = elem("IGNITION")
    for i, lab in enumerate(["OFF", "R", "L", "BOTH", "START"]):
        ang = math.radians(-60 + i * 30) - math.pi / 2
        r = 0.0175
        L(lab, ig["u"] + r * math.cos(ang), ig["v"] - r * math.sin(ang), 1.9)
    L("CAUTION GROUND OPS.", ig["u"], -0.1795, 1.6, bold=False)
    L("DO NOT ENGAGE", ig["u"], -0.1830, 1.6, bold=False)
    L("STARTER WHEN PROP IS MOVING", ig["u"], -0.1865, 1.6, bold=False)
    L("FUEL PRIME", -0.150, sv + 0.0205, 1.9)
    hline(-0.170, -0.163, sv + 0.0205, 0.3); hline(-0.137, -0.130, sv + 0.0205, 0.3)
    vline(-0.170, sv + 0.0205, sv + 0.0175, 0.3); vline(-0.130, sv + 0.0205, sv + 0.0175, 0.3)
    L("NORMAL FLIGHT - OFF", -0.150, sv + 0.0168, 1.6, bold=False)
    L("GEN/BAT", -0.098, sv + 0.0190, 2.0)
    L("ON", -0.1135, sv + 0.0090, 1.7, bold=False); L("OFF", -0.1135, sv - 0.0100, 1.7, bold=False)
    L("AVIONIC", -0.072, sv + 0.0205, 2.0); L("MASTER", -0.072, sv + 0.0170, 2.0)
    L("FUEL", -0.050, sv + 0.0205, 2.0); L("PUMP", -0.050, sv + 0.0170, 2.0)
    # flap speeds placard (outlined), flap selector gate labels, pictogram and lamp column
    def box_outline(u0, v0, u1, v1, wmm=0.3):
        a, b = px(u0, v1)
        c, d = px(u1, v0)
        ctx.set_source_rgb(*WT)
        ctx.set_line_width(mm(wmm))
        ctx.rectangle(a, b, c - a, d - b)
        ctx.stroke()
    # flap speeds placard: header with a rule, two speeds each with a bracket pointing at the gate
    L("FLAP SPEEDS", -0.0135, -0.1375, 1.6)
    hline(-0.0270, 0.0000, -0.1398, 0.25)
    vline(-0.0270, -0.1398, -0.1415, 0.25); vline(0.0000, -0.1398, -0.1415, 0.25)
    for v_, a_, b_ in ((-0.1490, "V    (T/O)", "100  KTS"), (-0.1600, "V    (LDG)", "78  KTS")):
        L(a_, -0.0250, v_ + 0.0012, 1.45, align="l"); L(b_, -0.0235, v_ - 0.0030, 1.45, align="l")
        L("FE", -0.0222, v_ - 0.0003, 0.95, align="l")
        hline(-0.0050, -0.0015, v_ + 0.0030, 0.25); hline(-0.0050, -0.0015, v_ - 0.0045, 0.25)
        vline(-0.0015, v_ + 0.0030, v_ - 0.0045, 0.25)
        hline(-0.0015, 0.0020, v_ - 0.0008, 0.25)
    L("Flaps", 0.058, -0.1600, 1.9, bold=False)
    # flap pictogram: wing section with three flap positions
    a, b = px(0.049, -0.1365)
    ctx.set_source_rgb(*WT)
    ctx.set_line_width(mm(0.6))
    ctx.move_to(a, b)
    ctx.line_to(*px(0.063, -0.1370))
    ctx.stroke()
    for dv in (0.0, -0.0025, -0.005):
        ctx.move_to(*px(0.063, -0.1370))
        ctx.line_to(*px(0.068, -0.1370 + dv))
        ctx.stroke()
    # ---- trim box ----
    tb = elem("TRIM_IND")
    L("T", -0.258, 0.083, 2.2); L("R", -0.258, 0.077, 2.2); L("I", -0.258, 0.071, 2.2); L("M", -0.258, 0.065, 2.2)
    L("NOSE UP", -0.238, 0.084, 1.9); L("NEUTRAL", -0.238, 0.074, 1.9); L("NOSE DN", -0.238, 0.064, 1.9)
    # ---- left side: mute plate, accessory socket placard ----
    L("MUTE", -0.375, 0.0453, 1.4)
    L("14VDC  ACCESSORY  PWR.", -0.375, -0.0975, 1.25)
    L("GROUND  OPS.  ONLY  2A  MAX", -0.375, -0.1015, 1.25)
    # ---- breaker panel: group brackets, two-line names, ratings printed where the caps' faces sample the texture ----
    # limitations placard above the breakers (black plate, white text, as on the DA20-C1 placard set)
    lim = ["This airplane is classified as a very light airplane", "approved for Visual Meteorological Conditions",
           "only, in non-icing conditions. All aerobatic", "maneuvers, except for intentional spinning which",
           "is permitted with flaps UP only, are prohibited.", "See Flight Manual for other limitations."]
    pl = cs.PLATES["limits"]
    pu = (pl[0][0] + pl[1][0]) / 2
    ptop = pl[2][1]
    for i, ln in enumerate(lim):
        L(ln, pu, ptop - 0.0058 - i * 0.0050, 1.5, bold=False)
    L("NO SMOKING", pu, ptop - 0.0058 - 6 * 0.0050 - 0.0030, 1.8, bold=False)
    cbs = [e for e in cs.E if e["kind"] in ("cb", "cb_dummy", "cb_blank")]
    for e in cbs:
        lines = [x for x in e["label"].split("|") if x]
        n = len(lines)
        for i, ln in enumerate(lines):
            L(ln, e["u"], e["v"] + 0.0085 + (n - 1 - i) * 0.0042, 1.95 if len(ln) > 7 else 2.15)
        if e.get("amp"):
            L(e["amp"], e["u"] + 0.0011, e["v"] - 0.0013, 2.3)
    for r_i, (groups, v, u0, pitch, row) in enumerate(cs.CB_ROWS):
        n_lines = max(len([x for x in lab.split("|") if x]) for _, lab, _ in row)
        gv = v + 0.0085 + n_lines * 0.0042 + 0.0008
        for text_, c0, c1 in groups:
            ua, ub = u0 + c0 * pitch - 0.0085, u0 + c1 * pitch + 0.0085
            hline(ua, ub, gv, 0.28)
            for uu in (ua, ub):
                a, b = px(uu, gv)
                ctx.move_to(a, b)
                ctx.line_to(a, b + mm(1.2))
                ctx.stroke()
            a, b = px(0.5 * (ua + ub), gv)
            tw = mm(2.3 * 1.3) * 0.60 * (len(text_) + 2)
            ctx.set_source_rgb(*BLACK)
            ctx.rectangle(a - tw / 2, b - mm(1.3), tw, mm(2.6))
            ctx.fill()
            L(text_, 0.5 * (ua + ub), gv, 2.3)
    # CO detector card above the engine gauges
    a, b = px(0.166, 0.139)
    c, d = px(0.221, 0.079)
    ctx.set_source_rgb(0.93, 0.93, 0.90)
    ctx.rectangle(a, b, c - a, d - b)
    ctx.fill()
    ctx.set_source_rgb(0.80, 0.55, 0.15)
    ctx.arc(px(0.1935, 0.106)[0], px(0.1935, 0.106)[1], mm(9), 0, 2 * math.pi)
    ctx.fill()
    L("CO DETECTOR", 0.1935, 0.130, 2.0, color=(0.15, 0.15, 0.15))
    L("REPLACE BY", 0.1935, 0.087, 1.5, color=(0.15, 0.15, 0.15), bold=False)
    # mounting screws for the G500, radio rack and standby instruments are on the units; panel fasteners along the edge
    for v, hw in [(-0.185, 0.419), (-0.080, 0.419), (0.075, 0.345), (0.118, 0.265)]:
        for s_ in (-1, 1):
            a, b = px(s_ * hw, v)
            screw(ctx, a, b, mm(2.6))

    img = to_np(surf)
    # combine: paint grain on grey and black areas, baked AO, rim shading
    grain(img, fine=3.0, mottle=1.6, mottle_scale=24)
    ao = 1.0 - 0.30 * shadow - 0.22 * np.clip(rim, 0, 1)
    for c in range(3):
        img[..., c] = np.clip(img[..., c].astype(np.float32) * ao, 0, 255).astype(np.uint8)
    # light wear: a few faint smudges near the switches and the throttle side
    sm = np.zeros((H, W), np.float32)
    for _ in range(40):
        u = RNG.uniform(-0.44, 0.44)
        v = RNG.uniform(-0.18, -0.10)
        a, b = px(u, v)
        cv2.circle(sm, (int(a), int(b)), int(mm(RNG.uniform(3, 9))), RNG.uniform(0.3, 1.0), -1)
    sm = cv2.GaussianBlur(sm, (0, 0), mm(4))
    for c in range(3):
        img[..., c] = np.clip(img[..., c].astype(np.float32) * (1 - 0.05 * sm) + 6 * sm, 0, 255).astype(np.uint8)
    # DCS needs power-of-two textures (a 4096 x 1699 DDS loads as plain grey); UVs are normalised, so stretch to 4096 x 2048
    img = cv2.resize(img, (4096, 2048), interpolation=cv2.INTER_CUBIC)
    return save(img, "da20_panel", OUT_TEX)


# =========================================================================================== annunciators
def make_ann():
    """caution light legends: red lens halves with the word written vertically, letter above letter; unlit the lens is
    a deep translucent red with dark legends, lit it glows with the legends showing darker red"""
    W, H = 1024, 512
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    ctx = cairo.Context(surf)
    ctx.set_source_rgb(0.03, 0.03, 0.03)
    ctx.paint()
    lights = [e for e in cs.E if e["kind"] == "light"]
    cw, ch = 128, 400
    for i, e in enumerate(lights):
        for lit in (0, 1):
            x = (i * 2 + lit) * cw
            y = 0
            if lit:
                # one small bulb behind the middle of the lens: orange-red there, deep red above and below, nearly dark at the ends (photos).
                # Linear light wanted on the screen, divided by the lit material's strength (3, n227_cockpit.py)
                amber = e["color"] == "amber"
                g = cairo.LinearGradient(x, y, x, y + ch)
                for k in range(41):
                    t = k / 40
                    d = abs(t - 0.5) * 2
                    hot, warm_, far = np.exp(-(d / 0.24) ** 2), np.exp(-(d / 0.42) ** 2), max(0.0, 1 - d) ** 1.2
                    if amber:
                        lin = (1.5 * hot + 1.0 * warm_ + 0.10 * far + 0.03, 0.62 * hot + 0.26 * warm_ + 0.022 * far + 0.005, 0.10 * hot + 0.004)
                    else:
                        lin = (1.5 * hot + 1.0 * warm_ + 0.12 * far + 0.03, 0.150 * hot + 0.010 * warm_ + 0.001, 0.035 * hot + 0.006 * warm_ + 0.002)
                    g.add_color_stop_rgb(t, *(min(1.0, v / 3.0) ** (1 / 2.2) for v in lin))
                ctx.set_source(g)
                ctx.rectangle(x, y, cw, ch)
                ctx.fill()
                side = 0 if i % 2 == 0 else 1                       # the outer edge of each half is further from the bulb
                g = cairo.LinearGradient(x + cw * side, y, x + cw * (1 - side), y)
                g.add_color_stop_rgba(0, 0, 0, 0, 0.42)
                g.add_color_stop_rgba(0.45, 0, 0, 0, 0.08)
                g.add_color_stop_rgba(1, 0, 0, 0, 0.0)
                ctx.set_source(g)
            else:
                # dead-front lens: black when off, with the legend just readable in dark grey
                g = cairo.LinearGradient(x, y, x + cw, y + ch)
                g.add_color_stop_rgb(0, 0.085, 0.075, 0.075)
                g.add_color_stop_rgb(0.5, 0.05, 0.045, 0.045)
                g.add_color_stop_rgb(1, 0.03, 0.03, 0.03)
                ctx.set_source(g)
            ctx.rectangle(x, y, cw, ch)
            ctx.fill()
            # parting line on the inner edge of each half
            ctx.set_source_rgb(0.10, 0.0, 0.0) if lit else ctx.set_source_rgb(0.0, 0.0, 0.0)
            ctx.rectangle(x + (cw - 4 if i % 2 == 0 else 0), y, 4, ch)
            ctx.fill()
            word = e["label"]
            n = len(word)
            step = min(58, (ch - 60) / max(n, 1))
            for k, chr_ in enumerate(word):
                yy = y + ch / 2 + (k - (n - 1) / 2) * step
                label(ctx, chr_, x + cw / 2, yy, 50, font=SANS, bold=False,
                      color=(0.13, 0.0, 0.0) if lit else (0.22, 0.21, 0.21))
            ATLAS[e["id"] + ("_lit" if lit else "_off")] = dict(tex="da20_ann", u0=x / W, v0=1 - (y + ch) / H, u1=(x + cw) / W, v1=1 - y / H)
    img = to_np(surf)
    return save(img, "da20_ann", OUT_TEX)


# =========================================================================================== exterior
def make_exterior():
    """glass: a near-transparent 'dirt' layer (ED glass shader takes its opacity from the texture alpha);
    prop disc: radial blur of two black blades with painted tips"""
    import numpy as np
    from PIL import Image
    g = np.zeros((64, 64, 4), np.uint8)
    g[..., 0], g[..., 1], g[..., 2], g[..., 3] = 214, 222, 228, 6
    png = os.path.join(OUT_BL, "da20_glass.png")
    Image.fromarray(g, "RGBA").save(png)
    to_dds(png, os.path.join(OUT_EXT, "da20_glass.dds"))
    N = 512
    yy, xx = np.mgrid[0:N, 0:N]
    r = np.hypot(xx - (N - 1) / 2, yy - (N - 1) / 2) / ((N - 1) / 2)
    th = np.arctan2(yy - (N - 1) / 2, xx - (N - 1) / 2)
    a = np.zeros((N, N), np.float32)
    blade = (r > 0.14) & (r < 0.985)
    # two motion-blurred blade sweeps (the disc rotates with arg 414) over a faint full disc
    d = np.abs(np.angle(np.exp(1j * 2 * th)))  / 2          # angular distance to the nearest of the two blades
    sweep = np.exp(-(d / 0.42) ** 2) + 0.55 * np.exp(-(d / 0.95) ** 2)
    shape = 0.10 + 0.12 * np.sin(np.clip((r - 0.14) / 0.75, 0, 1) * np.pi) ** 0.7
    a[blade] = (shape * (0.35 + 0.85 * sweep))[blade]
    tip = (r > 0.90) & (r < 0.985)
    col = np.zeros((N, N, 3), np.float32) + 0.05
    col[tip] = 0.92
    a[tip] = (0.20 + 0.25 * sweep)[tip]
    edge = np.clip((0.985 - r) / 0.012, 0, 1)
    a *= edge
    img = np.dstack([col * 255, a[..., None] * 255]).clip(0, 255).astype(np.uint8)
    png = os.path.join(OUT_BL, "da20_prop_disc.png")
    Image.fromarray(img, "RGBA").save(png)
    to_dds(png, os.path.join(OUT_EXT, "da20_prop_disc.dds"))


if __name__ == "__main__":
    if "--bezels-only" in sys.argv:
        # the G500 faceplate alone; its place on the sheet goes into the atlas
        make_bezels()
        fn_ = os.path.join(ROOT, "blender", "texture_atlas.json")
        old_ = json.load(open(fn_))
        old_.update({k: v for k, v in ATLAS.items() if v["tex"] == "da20_bezels"})
        json.dump(old_, open(fn_, "w"), indent=1)
        sys.exit(0)
    if "--exterior-only" in sys.argv:
        make_exterior()
        sys.exit(0)
    make_exterior()
    make_font()
    make_gauges()
    make_bezels()
    make_panel()
    make_ann()
    make_seat()
    json.dump(ATLAS, open(os.path.join(ROOT, "blender", "texture_atlas.json"), "w"), indent=1)
    print("atlas entries:", len(ATLAS))
    for d in (OUT_IND, OUT_TEX, OUT_BL):
        print(d, sorted(os.listdir(d)))


def make_dotfonts():
    """5 x 7 dot-matrix fonts for the SL40 (round amber dots of its display) and the GTX 330 (square LCD pixels), laid
    out like da20_font (16 x 8 cells of 64 x 128 px, same character order). "~" lights every dot of the matrix:
    drawn dim under the text it shows the unlit dots of the display."""
    from PIL import Image, ImageDraw
    from luma.core.legacy.font import LCD_FONT
    CW, CH = 64, 128
    codes = list(range(32, 128)) + [176]          # (127: blank, keeps the block's edge away from the degree sign)
    px, py = 9, 9                   # dot pitch (square: a 5 x 7 matrix 45 x 63 px, one dot gap to the next character)
    ox, oy = (CW - 5 * px) // 2, (CH - 7 * py) // 2
    for name, shape in (("da20_dotfont", "dot"), ("da20_pixfont", "pix")):
        Q = 4                       # drawn four times as large
        mask = Image.new("L", (1024 * Q, 1024 * Q), 0)
        d = ImageDraw.Draw(mask)
        for n, code in enumerate(codes):
            if code in (96, 127):
                continue
            col, row = n % 16, n // 16
            if code == 126:
                cols = [0x7F] * 5
            elif code == 176:
                cols = [0x06, 0x09, 0x09, 0x06, 0x00]
            else:
                cols = LCD_FONT[code][:5]
            for cx in range(5):
                bits = cols[cx] if cx < len(cols) else 0
                for ry in range(7):
                    if bits >> ry & 1:
                        x0 = col * CW + ox + cx * px
                        y0 = row * CH + oy + ry * py
                        if shape == "dot":        # (a little narrow: the page draws the cells wider than they are here)
                            mx, my, rx, ry_ = x0 + px / 2, y0 + py / 2, 3.75, 4.25
                            d.ellipse([v * Q for v in (mx - rx, my - ry_, mx + rx, my + ry_)], fill=255)
                        else:
                            d.rectangle((x0 * Q, y0 * Q, (x0 + px - 1) * Q - 1, (y0 + py - 1) * Q - 1), fill=255)
        img = Image.new("RGBA", (1024, 1024), (255, 255, 255, 0))
        img.putalpha(mask.resize((1024, 1024), Image.LANCZOS))
        out = os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "IndicationTextures", name + ".tga")
        img.save(out)
        img.save(os.path.join(ROOT, "blender", "textures", name + ".png"))
        print("wrote", out)


# symbols of the GNS 430W and the G500 maps, one square cell of 128 px each; wide symbols take two or three cells (Systems/GNS/draw.lua).
# order = characters A..Z a..z (materials.lua)
# order of the cells; symbols of two or three cells stand side by side in one row, those that reach the edge next to a blank (see materials.lua)
SYM_ORDER = " ABCDEFG" "HIJKLMNO" "PhijklmZ" "QRSTUVde" "fgqrnops" "WXYuabcv" "twxyz`"


def make_symfont():
    from PIL import Image
    S = 128
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 1024, 1024)
    c = cairo.Context(surf)
    c.set_source_rgba(1, 1, 1, 1)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    names = [chr(k) for k in range(65, 91)] + [chr(k) for k in range(97, 123)]

    def cell(ch, fn, wide=1):
        """fn draws in a box of wide x 1 units, y down"""
        for k in range(wide):
            n = SYM_ORDER.index(names[names.index(ch) + k])
            x, y = (n % 8) * S, (n // 8) * S
            c.save()
            c.rectangle(x, y, S, S)
            c.clip()
            c.translate(x - k * S, y)
            c.scale(S, S)
            fn()
            c.restore()

    def poly(p, fill=True, w=0.07, close=True):
        c.move_to(*p[0])
        for q in p[1:]:
            c.line_to(*q)
        if close:
            c.close_path()
        if fill:
            c.fill()
        else:
            c.set_line_width(w)
            c.stroke()

    def ring(r, w, x=0.5, y=0.5):
        c.set_line_width(w)
        c.arc(x, y, r, 0, 2 * math.pi)
        c.stroke()

    def dot(r, x=0.5, y=0.5):
        c.arc(x, y, r, 0, 2 * math.pi)
        c.fill()

    def slot(x0, y0, x1, y1, w):                            # a gap in what is drawn already
        c.save()
        c.set_operator(cairo.OPERATOR_CLEAR)
        c.set_line_width(w)
        c.move_to(x0, y0)
        c.line_to(x1, y1)
        c.stroke()
        c.restore()

    hexa = [(0.5 + 0.40 * math.cos(math.radians(60 * k)), 0.5 + 0.40 * math.sin(math.radians(60 * k))) for k in range(6)]
    cell("A", lambda: (dot(0.42), slot(0.30, 0.76, 0.70, 0.24, 0.13)))                    # airport, runway across it
    cell("B", lambda: (ring(0.36, 0.10), c.set_line_width(0.10), c.move_to(0.34, 0.70), c.line_to(0.66, 0.30), c.stroke()))   # airport without tower
    cell("C", lambda: (dot(0.42), slot(0.34, 0.72, 0.34, 0.28, 0.10), slot(0.66, 0.72, 0.66, 0.28, 0.10), slot(0.34, 0.5, 0.66, 0.5, 0.10)))   # heliport
    cell("D", lambda: (poly(hexa, False, 0.10), dot(0.10)))                                # VOR
    cell("E", lambda: (poly(hexa, False, 0.08), poly([(0.06, 0.12), (0.94, 0.12), (0.94, 0.88), (0.06, 0.88)], False, 0.08), dot(0.09)))   # VOR/DME
    cell("F", lambda: (poly(hexa, False, 0.08), [poly([(0.5 + r * math.cos(a + d), 0.5 + r * math.sin(a + d)) for r, d in ((0.36, -0.38), (0.36, 0.38), (0.50, 0.32), (0.50, -0.32))])
                       for a in (math.radians(-30), math.radians(90), math.radians(210))], dot(0.09)))   # VORTAC / TACAN
    cell("G", lambda: ([dot(0.045, 0.5 + 0.40 * math.cos(k * math.pi / 6), 0.5 + 0.40 * math.sin(k * math.pi / 6)) for k in range(12)],
                       [dot(0.04, 0.5 + 0.25 * math.cos(k * math.pi / 4), 0.5 + 0.25 * math.sin(k * math.pi / 4)) for k in range(8)], dot(0.10)))   # NDB
    cell("H", lambda: poly([(0.5, 0.12), (0.92, 0.84), (0.08, 0.84)]))                     # intersection
    cell("I", lambda: (poly([(0.14, 0.14), (0.86, 0.14), (0.86, 0.86), (0.14, 0.86)], False, 0.10), dot(0.12)))   # user waypoint
    cell("J", lambda: dot(0.20))                                                           # town
    cell("K", lambda: (ring(0.26, 0.10), dot(0.08)))                                       # medium city
    cell("L", lambda: (poly([(0.16, 0.16), (0.84, 0.16), (0.84, 0.84), (0.16, 0.84)], False, 0.11), dot(0.16)))   # large city
    cell("M", lambda: poly([(0.5, 0.06), (0.62, 0.38), (0.94, 0.5), (0.62, 0.62), (0.5, 0.94), (0.38, 0.62), (0.06, 0.5), (0.38, 0.38)]))   # fly-by waypoint star
    cell("N", lambda: (c.set_line_width(0.12), c.move_to(0.18, 0.18), c.line_to(0.82, 0.82), c.move_to(0.82, 0.18), c.line_to(0.18, 0.82), c.stroke()))   # X (terrain impact)
    cell("O", lambda: poly([(0.5, 0.08), (0.92, 0.5), (0.5, 0.92), (0.08, 0.5)], False, 0.10))   # diamond, open
    cell("P", lambda: poly([(0.5, 0.06), (0.94, 0.5), (0.5, 0.94), (0.06, 0.5)]))          # diamond, solid

    def direct():                                           # D with an arrow through it, two cells
        c.set_line_width(0.13)
        c.move_to(0.60, 0.16); c.line_to(0.60, 0.84); c.line_to(0.86, 0.84)
        c.curve_to(1.22, 0.80, 1.22, 0.20, 0.86, 0.16); c.close_path(); c.stroke()
        slot(0.20, 0.5, 1.9, 0.5, 0.34)
        c.set_line_width(0.13)
        c.move_to(0.22, 0.5); c.line_to(1.5, 0.5); c.stroke()
        poly([(1.36, 0.14), (1.82, 0.5), (1.36, 0.86)])
    cell("Q", direct, 2)                                                                   # Q R

    def arc(left):
        def f():
            c.save()
            if left:
                c.translate(2, 0); c.scale(-1, 1)
            c.set_line_width(0.15)
            c.arc(0.92, 0.86, 0.60, math.radians(195), math.radians(325)); c.stroke()
            poly([(1.16, 0.62), (1.78, 0.46), (1.50, 0.98)])
            c.restore()
        return f
    cell("S", arc(False), 2)                                                               # S T turning right
    cell("U", arc(True), 2)                                                                # U V turning left

    def hold(left):
        def f():
            c.save()
            if left:
                c.translate(0, 1); c.scale(1, -1)
            c.set_line_width(0.10)
            c.move_to(0.45, 0.18); c.line_to(2.45, 0.18)
            c.arc(2.45, 0.50, 0.32, -math.pi / 2, math.pi / 2); c.line_to(0.45, 0.82)
            c.arc(0.45, 0.50, 0.32, math.pi / 2, 1.5 * math.pi); c.stroke()
            c.move_to(0.02, 0.82); c.line_to(2.90, 0.82); c.stroke()
            poly([(2.0, 0.98), (2.42, 0.82), (2.0, 0.66)])
            c.restore()
        return f
    cell("W", hold(False), 3)                                                              # W X Y right turns
    cell("a", hold(True), 3)                                                               # a b c left turns

    def pturn(left):
        def f():
            c.save()
            if left:
                c.translate(0, 1); c.scale(1, -1)
            c.set_line_width(0.10)
            c.move_to(0.08, 0.78); c.line_to(1.92, 0.78); c.stroke()
            c.move_to(0.92, 0.78); c.line_to(1.50, 0.24); c.stroke()
            c.arc(1.66, 0.38, 0.20, math.radians(220), math.radians(405)); c.stroke()
            c.move_to(1.80, 0.52); c.line_to(1.22, 0.78); c.stroke()
            c.restore()
        return f
    cell("d", pturn(False), 2)                                                             # d e procedure turn, one side
    cell("f", pturn(True), 2)                                                              # f g the other
    cell("h", lambda: (poly([(0.5, 0.04), (0.88, 0.92), (0.5, 0.70), (0.12, 0.92)], False, 0.06)))        # north arrow outline
    cell("i", lambda: (poly([(0.10, 0.10), (0.90, 0.5), (0.10, 0.90)])))                   # solid pointer right
    cell("j", lambda: (poly([(0.10, 0.90), (0.5, 0.10), (0.90, 0.90)])))                   # up
    cell("k", lambda: (poly([(0.10, 0.10), (0.5, 0.90), (0.90, 0.10)])))                   # down
    cell("l", lambda: (poly([(0.90, 0.10), (0.10, 0.5), (0.90, 0.90)])))                   # left
    cell("m", lambda: (poly([(0.10, 0.08), (0.74, 0.62), (0.44, 0.62), (0.58, 0.94), (0.44, 0.98), (0.32, 0.68), (0.10, 0.86)])))   # map pointer
    cell("n", lambda: ring(0.40, 0.09))
    cell("o", lambda: (ring(0.40, 0.09), dot(0.40)))
    cell("p", lambda: (poly([(0.5, 0.05), (0.56, 0.36), (0.97, 0.56), (0.97, 0.66), (0.56, 0.58), (0.54, 0.82), (0.70, 0.92), (0.70, 0.98), (0.30, 0.98), (0.30, 0.92), (0.46, 0.82),
                             (0.44, 0.58), (0.03, 0.66), (0.03, 0.56), (0.44, 0.36)])))   # aircraft

    def legarrow():
        c.set_line_width(0.13)
        c.move_to(0.10, 0.5); c.line_to(1.5, 0.5); c.stroke()
        poly([(1.36, 0.14), (1.86, 0.5), (1.36, 0.86)])
    cell("q", legarrow, 2)                                                                 # q r arrow from one waypoint to the next
    cell("s", lambda: poly([(0.16, 0.16), (0.84, 0.16), (0.84, 0.84), (0.16, 0.84)], False, 0.08))        # box of a checklist line
    cell("t", lambda: (c.set_line_width(0.14), c.move_to(0.16, 0.52), c.line_to(0.40, 0.80), c.line_to(0.92, 0.10), c.stroke()))   # tick
    surf.flush()
    a = np.frombuffer(surf.get_data(), np.uint8).reshape(1024, 1024, 4)[..., 3]
    img = Image.fromarray(np.dstack([np.full_like(a, 255)] * 3 + [a]), "RGBA")
    img.save(os.path.join(ROOT, "blender", "textures", "da20_symfont.png"))
    out = os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "IndicationTextures", "da20_symfont.dds")
    write_font_dds(img, out, S, S)
    print("wrote", out)


def make_blockfont():
    """Block font for the MFD terrain shading: "#" is a solid cell (one terrain cell), everything else blank. The cells
    around "#" (columns 2-4 of rows 0, 1 and 7) are solid too, so texture filtering and mip-maps never fade its edges."""
    from PIL import Image, ImageDraw
    CW, CH = 64, 128
    img = Image.new("RGBA", (1024, 1024), (255, 255, 255, 0))
    d = ImageDraw.Draw(img)
    for row in (0, 1, 7):
        d.rectangle((2 * CW, row * CH, 5 * CW - 1, (row + 1) * CH - 1), fill=(255, 255, 255, 255))
    out = os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "IndicationTextures", "da20_blockfont.tga")
    img.save(out)
    img.save(os.path.join(ROOT, "blender", "textures", "da20_blockfont.png"))
    print("wrote", out)
