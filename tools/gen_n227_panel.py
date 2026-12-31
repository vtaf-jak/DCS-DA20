"""
Artwork for the light-grey one-piece instrument panel of the N227-based cockpit (reference aircraft arrangement).

The texture is a planar map of the panel face in the purchased model's source units (x = pilot's left, z = up):
  u = (TX0 - x) / (TX0 - TX1),  v = (z - TZ0) / (TZ1 - TZ0)
The grey plate and every black strip / plate / placard / lens built by blender/n227_cockpit.py use the same mapping,
so everything is painted here at its real position. All positions come from blender/n227_layout.py.

Where the cockpit model has openings or units on top of the panel, the texture is never seen in the cockpit; those
places carry a simple painting of the instruments for the flat stand-in panel of the exterior model.

Writes blender/textures/n227_panel.png, <mod>/Cockpit/Textures/n227_panel.dds and n227_parts (fuel shut-off handle).
"""
import cairocffi as cairo
import numpy as np
import cv2
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODROOT = os.path.join(ROOT, "DA20-C1") if os.path.isdir(os.path.join(ROOT, "DA20-C1")) else os.path.join(ROOT, "mod", "DA20-C1")
OUT_BL = os.path.join(ROOT, "blender", "textures")
OUT_TEX = os.path.join(MODROOT, "Cockpit", "Textures")
sys.path.insert(0, os.path.join(ROOT, "blender"))
import n227_layout as L

X0, X1, Z0, Z1 = L.TX0, L.TX1, L.TZ0, L.TZ1
K = L.TEXT_K                                   # the panel layout is fitted to the model's (larger) panel
W, H = 4096, 1024
SX, SZ = W / (X0 - X1), H / (Z1 - Z0)          # px per source unit

GREY = (0.390, 0.379, 0.354)          # panel grey of N92RR (photo in daylight, against its white switches and black plates); DCS lighting brightens it
BLACK = (0.085, 0.085, 0.09)
WHITE = (0.93, 0.93, 0.91)
INK = (0.06, 0.06, 0.065)
FONT = "Liberation Sans"                      # the placards of the reference aircraft are set in a Helvetica
FONT_C = "Liberation Sans"


def px(x, z):
    return (X0 - x) * SX, (Z1 - z) * SZ


surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
ctx = cairo.Context(surf)
ctx.set_source_rgb(*GREY)
ctx.paint()


def src_space():
    """canvas transform in source units (x mirrored so that the pilot's left is on the left of the image)"""
    ctx.scale(SX, SZ)


def poly(pts, col):
    ctx.save()
    src_space()
    ctx.set_source_rgb(*col)
    ctx.move_to(X0 - pts[0][0], Z1 - pts[0][1])
    for x, z in pts[1:]:
        ctx.line_to(X0 - x, Z1 - z)
    ctx.close_path()
    ctx.fill()
    ctx.restore()


def rect(x0, x1, z0, z1, col, r=0.0):
    xa, xb, za, zb = max(x0, x1), min(x0, x1), min(z0, z1), max(z0, z1)
    ctx.save()
    src_space()
    ctx.set_source_rgb(*col)
    a, b, w, h = X0 - xa, Z1 - zb, xa - xb, zb - za
    if r <= 0:
        ctx.rectangle(a, b, w, h)
    else:
        ctx.new_path()
        ctx.arc(a + w - r, b + r, r, -np.pi / 2, 0)
        ctx.arc(a + w - r, b + h - r, r, 0, np.pi / 2)
        ctx.arc(a + r, b + h - r, r, np.pi / 2, np.pi)
        ctx.arc(a + r, b + r, r, np.pi, 1.5 * np.pi)
        ctx.close_path()
    ctx.fill()
    ctx.restore()


def disc(x, z, r, col, ring=None):
    ctx.save()
    src_space()
    ctx.translate(X0 - x, Z1 - z)
    if ring:
        ctx.set_source_rgb(*ring)
        ctx.arc(0, 0, r, 0, 2 * np.pi)
        ctx.fill()
        r = r * 0.86
    ctx.set_source_rgb(*col)
    ctx.arc(0, 0, r, 0, 2 * np.pi)
    ctx.fill()
    ctx.restore()


def text(s, x, z, size, col=WHITE, align="c", bold=True, font=FONT, max_w=None):
    ctx.save()
    cx, cz = px(x, z)
    ctx.translate(cx, cz)
    ctx.scale(SX, SZ)
    ctx.select_font_face(font, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    ctx.set_font_size(size * K)
    xb, yb, w, h, xa, ya = ctx.text_extents(s)
    if max_w and w > max_w:
        ctx.scale(max_w / w, 1.0)
        w = max_w
    dx = {"c": -w / 2 - xb, "l": -xb, "r": -w - xb}[align]
    hb = ctx.text_extents("H")                  # centred on the capitals: the lines of a label keep one baseline each
    ctx.move_to(dx, -hb[1] - hb[3] / 2)
    ctx.set_source_rgb(*col)
    ctx.show_text(s)
    ctx.restore()


def line(pts, col=WHITE, width=0.0011):
    ctx.save()
    src_space()
    ctx.set_source_rgb(*col)
    ctx.set_line_width(width)
    ctx.move_to(X0 - pts[0][0], Z1 - pts[0][1])
    for x, z in pts[1:]:
        ctx.line_to(X0 - x, Z1 - z)
    ctx.stroke()
    ctx.restore()


def screw(x, z, r=0.0028):
    disc(x, z, r, (0.33, 0.33, 0.34))


def stand_in():
    """simple instruments for the flat stand-in panel of the exterior model"""
    # ------------------------------------------------------------------ stand-in detail for the exterior model
    for k, (x, z) in L.STBY.items():
        if k == "AI":
            disc(x, z, L.STBY_R[k], (0.30, 0.45, 0.62), ring=(0.16, 0.16, 0.17))
            rect(x + 0.05, x - 0.05, z - 0.045, z, (0.42, 0.27, 0.12))
        else:
            disc(x, z, L.STBY_R[k], (0.05, 0.05, 0.055), ring=(0.16, 0.16, 0.17))
    disc(L.COMPASS_C[0], L.COMPASS_C[1] - 0.005, 0.042, (0.08, 0.08, 0.09))
    for (x, z) in L.ENGINE_GAUGES:
        disc(x, z, L.ENGINE_R, (0.05, 0.05, 0.055), ring=(0.14, 0.14, 0.15))
    for c in (L.VENT_L, L.VENT_R):
        disc(c[0], c[1], L.VENT_RING, (0.05, 0.05, 0.055), ring=(0.03, 0.03, 0.035))
        disc(c[0], c[1], 0.035, (0.015, 0.015, 0.02))
    hx, hz = L.HOBBS_HALF
    rect(L.HOBBS_C[0] + hx * 0.62, L.HOBBS_C[0] - hx * 0.62, L.HOBBS_C[1] - hz * 0.70, L.HOBBS_C[1] + hz * 0.70, (0.07, 0.07, 0.075))
    gx, gz = L.G500_C
    ghx, ghz = L.G500_HALF
    rect(gx + ghx, gx - ghx, gz - ghz, gz + ghz, (0.06, 0.06, 0.065), r=0.008)
    rect(gx + ghx - 0.043, gx + 0.008, gz - ghz + 0.045, gz + ghz - 0.023, (0.02, 0.03, 0.05))
    rect(gx - 0.008, gx - ghx + 0.043, gz - ghz + 0.045, gz + ghz - 0.023, (0.02, 0.03, 0.05))
    sx0, sx1, sz0, sz1 = L.STACK
    rect(sx0, sx1, sz0, sz1, (0.07, 0.07, 0.075))
    rect(sx0 - 0.050, sx1 + 0.057, sz0 + 0.130, sz0 + 0.230, (0.02, 0.03, 0.04))



def plates():
    """black plates, placards and cards with their lettering, at their real places"""
    # ------------------------------------------------------------------ black switch strip and its labels (reference aircraft)
    poly(L.strip_outline(), BLACK)
    bx0, bx1, bz0, bz1 = L.SOCKET_BAR
    text("14VDC  ACCESSORY  PWR.", (bx0 + bx1) / 2 + 0.003, bz1 - 0.0055, 0.0056, max_w=bx0 - bx1 - 0.006)
    text("GROUND  OPS.  ONLY  2A  MAX", (bx0 + bx1) / 2 + 0.003, bz1 - 0.0145, 0.0056, max_w=bx0 - bx1 - 0.006)
    for s_, x, z in L.LIGHT_LABELS:
        text(s_, x, z, 0.0058, max_w=0.034 * K)
    bxa, bxb, bzz = L.LIGHTS_BRACKET
    lx = (bxa + bxb) / 2
    line([(bxa, bzz + 0.004 * K), (bxa, bzz), (lx + 0.017 * K, bzz)], width=0.0010 * K)
    line([(lx - 0.017 * K, bzz), (bxb, bzz), (bxb, bzz + 0.004 * K)], width=0.0010 * K)
    text("LIGHTS", lx, bzz, 0.0060)
    for s_, x, z in L.INSTLT_LABELS + L.KEY_LABELS + L.RIGHT_LABELS:
        text(s_, x, z, 0.0058 if len(s_) > 1 else 0.0066)
    for s_, x, z in L.CAUTION:
        text(s_, x, z, 0.0052, max_w=0.150 * K)
    (t1, x1_, z1_), (t2, x2_, z2_) = L.PRIME_LABELS
    text(t1, x1_, z1_, 0.0064)
    text(t2, x2_, z2_, 0.0050, bold=False)
    line([(x1_ + 0.034 * K, z1_ - 0.003 * K), (x1_ + 0.034 * K, z1_ + 0.0005 * K), (x1_ + 0.022 * K, z1_ + 0.0005 * K)], width=0.0009 * K)
    line([(x1_ - 0.022 * K, z1_ + 0.0005 * K), (x1_ - 0.034 * K, z1_ + 0.0005 * K), (x1_ - 0.034 * K, z1_ - 0.003 * K)], width=0.0009 * K)
    # FLAP SPEEDS placard (outline open on the right, brackets with leader lines toward the selector)
    fx0, fx1, fz0, fz1 = L.FLAP_PLACARD
    line([(fx1 - 0.002 * K, fz1), (fx0 + 0.003 * K, fz1), (fx0, fz1 - 0.004 * K), (fx0, fz0 + 0.004 * K), (fx0 + 0.003 * K, fz0), (fx1 - 0.002 * K, fz0)],
         width=0.0008 * K)
    text("FLAP SPEEDS", (fx0 + fx1) / 2, fz1 - 0.010 * K, 0.0052, max_w=fx0 - fx1 - 0.009 * K)
    for (t1, t2, zc) in (("VFE  (T/O)", "100 KTS", fz1 - 0.0315), ("VFE  (LDG)", "78 KTS", fz1 - 0.0545)):
        text(t1, fx0 - 0.003 * K, zc + 0.0042 * K, 0.0046, align="l", bold=False, max_w=0.024 * K)
        text(t2, fx0 - 0.003 * K, zc - 0.0042 * K, 0.0046, align="l", bold=False, max_w=0.024 * K)
        bx = fx0 - 0.029 * K
        line([(bx, zc + 0.008 * K), (bx - 0.003 * K, zc + 0.008 * K), (bx - 0.003 * K, zc - 0.008 * K), (bx, zc - 0.008 * K)], width=0.0007 * K)
        line([(bx - 0.003 * K, zc), (fx1 + 0.003 * K, zc)], width=0.0007 * K)
        ctx.save()
        src_space()
        ctx.set_source_rgb(*WHITE)
        ctx.set_line_width(0.0006 * K)
        ctx.arc(X0 - (fx1 + 0.0015 * K), Z1 - zc, 0.0015 * K, 0, 2 * np.pi)
        ctx.stroke()
        ctx.restore()

    # ------------------------------------------------------------------ circuit breaker panel (reference aircraft)
    poly(L.BRK_POLY, BLACK)
    for name, cx_, cz_, xa, xb in L.BRK_HEADERS:
        w_ = 0.0056 * K * 0.70 * len(name) + 0.004 * K
        line([(xa, cz_ - 0.003 * K), (xa, cz_), (cx_ + w_ / 2, cz_)], width=0.0008 * K)
        line([(cx_ - w_ / 2, cz_), (xb, cz_), (xb, cz_ - 0.003 * K)], width=0.0008 * K)
        text(name, cx_, cz_, 0.0056)
    for (bx, bz, amps, eid, lbl) in L.BREAKERS_TC:
        lbl = ("GPS/NAV 1",) if lbl == ("GPS/NAV", "1") else lbl
        for t_, dz_ in zip(lbl, L.BRK_LINES.get(len(lbl), ())):
            text(t_, bx, bz + dz_, 0.0046, max_w=0.0325)
    nsx, nsz = L.NO_SMOKING
    rect(nsx + 0.024 * K, nsx - 0.024 * K, nsz - 0.007 * K, nsz + 0.007 * K, BLACK, r=0.002)
    text("No smoking!", nsx, nsz, 0.0058, bold=True, max_w=0.044)

    # ------------------------------------------------------------------ trim indicator box (LED bar is built in 3D)
    x0, x1, z0, z1 = L.TRIM_BOX
    rect(x0, x1, z0, z1, BLACK, r=0.003 * K)
    tcx = x0 - 0.009 * K
    for i, ch in enumerate("TRIM"):
        text(ch, tcx, z1 - 0.010 * K - i * 0.0105 * K if ch != "M" else z0 + 0.010 * K, 0.0062, bold=False)
    for s_, zz in (("NOSE UP", z1 - 0.010 * K), ("NEUTRAL", (z0 + z1) / 2), ("NOSE DN", z0 + 0.010 * K)):
        text(s_, x0 - 0.020 * K, zz, 0.0062, align="l", bold=False)

    # ------------------------------------------------------------------ placard under the standby attitude indicator
    x0, x1, z0, z1 = L.PLACARD
    rect(x0, x1, z0, z1, BLACK, r=0.004 * K)
    cx = (x0 + x1) / 2
    text("MANOEUVRING SPEED", cx + 0.006 * K, z1 - 0.011 * K, 0.0068)
    text("v=106kts", cx + 0.006 * K, z1 - 0.021 * K, 0.0062, bold=False)
    rect(cx + 0.040 * K, cx - 0.044 * K, z1 - 0.048 * K, z1 - 0.029 * K, WHITE)
    rect(cx + 0.038 * K, cx - 0.042 * K, z1 - 0.046 * K, z1 - 0.031 * K, BLACK)
    text("N027P", cx - 0.002 * K, z1 - 0.0385 * K, 0.0125)
    LIM = ["This aeroplane is classified as a very light",
           "aeroplane approved for day VFR only, in",
           "non-icing conditions. All aerobatic",
           "manoeuvres, except intentional spinning",
           "which is permitted with flaps UP only, are",
           "prohibited. See Flight Manual for other",
           "limitations."]
    for i, s in enumerate(LIM):
        text(s, x0 - 0.006 * K, z1 - 0.058 * K - i * 0.0082 * K, 0.0050, align="l", bold=True, font=FONT_C, max_w=(x0 - x1) - 0.012 * K)
    for sx_, sz_ in ((x0 - 0.007 * K, z1 - 0.007 * K), (x0 - 0.007 * K, z0 + 0.007 * K), (x1 + 0.007 * K, z0 + 0.007 * K)):
        screw(sx_, sz_)

    # ------------------------------------------------------------------ MUTE plate with the traffic annunciator
    x0, x1, z0, z1 = L.MUTE_PLATE
    rect(x0, x1, z0, z1, BLACK, r=0.004)
    text("MUTE", L.MUTE_SW[0] + 0.001, z1 - 0.0095, 0.0072)
    x0, x1, z0, z1 = L.TFC_LENS
    rect(x0, x1, z0, z1, (0.05, 0.045, 0.04), r=0.002)
    text("TRAFFIC", (x0 + x1) / 2, (z0 + z1) / 2, 0.0048, col=(0.34, 0.25, 0.07), max_w=0.026)

    # lit legend of the annunciator (used by the lit lens mesh, see L.TFC_LIT_SHIFT), outside the panel face
    sx, sz = L.TFC_LIT_SHIFT
    rect(x0 + sx + 0.004, x1 + sx - 0.004, z0 + sz - 0.004, z1 + sz + 0.004, (0.10, 0.07, 0.02))
    rect(x0 + sx, x1 + sx, z0 + sz, z1 + sz, (0.16, 0.10, 0.02), r=0.002)
    text("TRAFFIC", (x0 + x1) / 2 + sx, (z0 + z1) / 2 + sz, 0.0048, col=(1.0, 0.78, 0.18), max_w=0.026)

    # ------------------------------------------------------------------ carbon monoxide detector card (after photos; no maker's name or logo)
    x0, x1, z0, z1 = L.CO_CARD
    rect(x0, x1, z0, z1, (0.42, 0.43, 0.43), r=0.006 * K)                          # clear plastic holder
    ctx.save()
    src_space()
    ctx.translate(X0 - x0, Z1 - z1)
    ctx.scale((x0 - x1) / 1190, (z1 - z0) / 825)                                   # from here in units of a photo of the card, y down

    def shape(pts, col):
        ctx.set_source_rgb(*col)
        ctx.move_to(*pts[0])
        for q in pts[1:]:
            ctx.line_to(*q)
        ctx.close_path()
        ctx.fill()

    def rr(a, b, c, d, r):
        ctx.new_path()
        for cx_, cy_, a_ in ((c - r, b + r, -90), (c - r, d - r, 0), (a + r, d - r, 90), (a + r, b + r, 180)):
            ctx.arc(cx_, cy_, r, np.radians(a_), np.radians(a_ + 90))
        ctx.close_path()

    def words(t, x, y, size, col, width=None, slant=0.0, turn=0.0, skew=0.0, face="Liberation Sans", bold=True, align="l", shadow=None):
        """one line of text, squeezed or stretched to a width; slant = italic, skew = drawn on a slanted side of the cube"""
        ctx.select_font_face(face, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
        ctx.set_font_size(size)
        w = ctx.text_extents(t)[4]
        k = width / w if width else 1.0
        for dx, dy, c in ([(shadow, shadow, (0.62, 0.62, 0.62))] if shadow else []) + [(0, 0, col)]:
            ctx.save()
            ctx.translate(x + dx, y + dy)
            ctx.rotate(np.radians(turn))
            ctx.transform(cairo.Matrix(1, skew, -slant, 1, 0, 0))
            ctx.scale(k, 1)
            ctx.move_to({"l": 0, "c": -w / 2, "r": -w}[align], 0)
            ctx.set_source_rgb(*c)
            ctx.show_text(t)
            ctx.restore()

    NAVY, PINK, SAGE, ORANGE, INKC = (0.13, 0.27, 0.42), (0.84, 0.56, 0.60), (0.36, 0.40, 0.37), (0.88, 0.56, 0.12), (0.13, 0.13, 0.15)
    ctx.save()
    rr(42, 42, 1148, 783, 46)
    ctx.clip()
    ctx.set_source_rgb(0.86, 0.86, 0.85)
    ctx.paint()
    shape([(0, 0), (1190, 0), (1190, 148), (0, 228)], NAVY)                         # blue band, lower on the left
    ctx.restore()
    words("18-Month Carbon Monoxide Detector", 78, 139, 62, (0.95, 0.95, 0.95), width=1034, slant=0.18)
    for t, y in (("COLOR OF INNER", 222), ("CIRCLE INDICATES", 268), ("AIR QUALITY", 314)):
        words(t, 1116, y, 42, (0.36, 0.36, 0.38), align="r", width=None, bold=False, face="Liberation Sans Narrow")
    for t, y, w_ in (("CARBON", 418, 392), ("MONOXIDE", 524, 516), ("DETECTOR", 630, 470)):
        words(t, 92, y, 104, ORANGE, width=w_, face="DejaVu Sans", shadow=7)
    c0, R, ry = (838, 515), 186, 212                                               # the cube: normal on top, danger left, caution right
    top, bot = (c0[0], c0[1] - ry), (c0[0], c0[1] + ry)
    lu, ld, ru, rd = (c0[0] - R, c0[1] - ry / 2), (c0[0] - R, c0[1] + ry / 2), (c0[0] + R, c0[1] - ry / 2), (c0[0] + R, c0[1] + ry / 2)
    shape([top, ru, c0, lu], PINK)
    shape([lu, c0, bot, ld], NAVY)
    shape([c0, ru, rd, bot], SAGE)
    ctx.set_source_rgb(0.20, 0.22, 0.26)
    ctx.set_line_width(4)
    ctx.move_to(*top)
    for q in (ru, rd, bot, ld, lu):
        ctx.line_to(*q)
    ctx.close_path()
    ctx.stroke()
    words("NORMAL", c0[0], c0[1] - 92, 44, INKC, width=206, align="c")
    words("DANGER", c0[0] - 92, c0[1] + 122, 46, (0.93, 0.93, 0.93), width=112, align="c", skew=0.57, face="Liberation Sans Narrow")
    words("CAUTION", c0[0] + 94, c0[1] + 122, 46, (0.93, 0.93, 0.93), width=134, align="c", skew=-0.57, face="Liberation Sans Narrow")
    ctx.set_source_rgb(0.50, 0.50, 0.49)                                            # seat of the sensor (the dome itself is modelled)
    ctx.arc(c0[0], c0[1], 84, 0, 2 * np.pi)
    ctx.fill()
    words("Replace after 18 Months from the Date", 76, 752, 40, INKC, width=690, face="Liberation Sans Narrow")
    words("Opened:", 886, 752, 38, INKC, width=116, face="Liberation Sans Narrow")
    ctx.set_source_rgb(0.35, 0.35, 0.36)
    ctx.set_line_width(3)
    ctx.move_to(1006, 752)
    ctx.line_to(1112, 752)
    ctx.stroke()
    ctx.restore()


def to_img(surface):
    surface.flush()
    h, w = surface.get_height(), surface.get_width()
    return np.ndarray((h, w, 4), np.uint8, buffer=surface.get_data()).copy()[:, :, :3]


def raw_dds(fn, img):
    """uncompressed 32 bit DDS with its whole mip chain (ImageMagick leaves the smaller sizes out)"""
    import struct
    levels, a = [], np.dstack([img, np.full(img.shape[:2], 255, np.uint8)])
    h, w = a.shape[:2]
    while True:
        levels.append(a.tobytes())
        if a.shape[0] == 1 and a.shape[1] == 1:
            break
        a = cv2.resize(a, (max(1, a.shape[1] // 2), max(1, a.shape[0] // 2)), interpolation=cv2.INTER_AREA)
    head = struct.pack("<4s7I44x", b"DDS ", 124, 0x2100F, h, w, w * 4, 0, len(levels))
    head += struct.pack("<8I", 32, 0x41, 0, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000)
    head += struct.pack("<5I", 0x401008, 0, 0, 0, 0)
    open(fn, "wb").write(head + b"".join(levels))


def write(name, img, comp="dxt1"):
    os.makedirs(OUT_BL, exist_ok=True)
    os.makedirs(OUT_TEX, exist_ok=True)
    png = os.path.join(OUT_BL, name + ".png")
    cv2.imwrite(png, img)
    dds = os.path.join(OUT_TEX, name + ".dds")
    if comp == "none":
        raw_dds(dds, img)
    else:
        subprocess.run(["convert", png, "-define", "dds:compression=" + comp, dds], check=True)
    print("wrote", png)


# 1. the whole panel, small: only the stand-in panel of the exterior model uses it
stand_in()
plates()
write("n227_panel", to_img(surf))

# 2. the plates again, each on its own piece of the two sheets, five times as fine (the drawing is vector art)
for sheet in sorted({p[0] for p in L.PLATES}):
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, L.PLATE_PX, L.PLATE_PX)
    ctx = cairo.Context(surf)
    ctx.set_source_rgb(*BLACK)
    ctx.paint()
    for name, (qx, qy, qw, qh), (xl, xr, zb, zt) in L.PLATES:
        if name != sheet:
            continue
        X0, Z1, SX, SZ = xl, zt, qw / (xl - xr), qh / (zt - zb)
        ctx.save()
        ctx.translate(qx, qy)
        ctx.rectangle(0, 0, qw, qh)
        ctx.clip()
        plates()
        ctx.restore()
    write(sheet, to_img(surf))

# 3. the grey paint (n227_paint, the planar map of the whole face): one smooth satin colour, with the soft contact shadows that
# instruments, plates and the glareshield throw on it. Not compressed: block compression would show as steps in the shading.
X0, Z1 = L.TX0, L.TZ1
PW, PH = 2048, 1024
sh = np.zeros((PH, PW), np.float32)
to_px = lambda x, z: ((X0 - x) / (L.TX0 - L.TX1) * PW, (Z1 - z) / (L.TZ1 - L.TZ0) * PH)


def s_poly(pts):
    cv2.fillPoly(sh, [np.round(np.array([to_px(x, z) for x, z in pts]) * 16).astype(np.int32)], 1.0, cv2.LINE_AA, 4)


def s_disc(c, r):
    s_poly([(c[0] + r * np.cos(a), c[1] + r * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 64, endpoint=False)])


def s_rect(a, b, c, d):
    s_poly([(a, c), (b, c), (b, d), (a, d)])


for k_, c_ in L.STBY.items():
    s_disc(c_, L.STBY_R[k_])
for c_ in L.ENGINE_GAUGES:
    s_disc(c_, L.ENGINE_R)
s_disc(L.VENT_L, L.VENT_RING), s_disc(L.VENT_R, L.VENT_RING)
s_disc((L.COMPASS_C[0], L.COMPASS_C[1] - 0.005), 0.045)
s_rect(L.G500_C[0] + L.G500_HALF[0], L.G500_C[0] - L.G500_HALF[0], L.G500_C[1] - L.G500_HALF[1], L.G500_C[1] + L.G500_HALF[1])
s_rect(*L.STACK)
for b_ in (L.TRIM_BOX, L.PLACARD, L.MUTE_PLATE, L.CO_CARD):
    s_rect(*b_)
s_poly(L.strip_outline()), s_poly(L.BRK_POLY)
ax, ay = PW / (L.TX0 - L.TX1), PH / (L.TZ1 - L.TZ0)
blur = lambda a, r: cv2.GaussianBlur(a, (0, 0), sigmaX=r * ax, sigmaY=r * ay)
edge = np.ones((PH, PW), np.float32)
cv2.fillPoly(edge, [np.round(np.array([to_px(x, z) for x, z in L.face_outline()]) * 16).astype(np.int32)], 0.0, cv2.LINE_AA, 4)
dark = 0.16 * blur(sh, 0.0045) + 0.10 * blur(sh, 0.014) + 0.14 * blur(edge, 0.008) + 0.16 * blur(edge, 0.030)
paint = np.array(GREY[::-1], np.float32) * 255 * (1 - np.clip(dark, 0, 0.5))[:, :, None]
rng = np.random.default_rng(7)
write("n227_paint", np.clip(paint + rng.random((PH, PW, 1), np.float32) - 0.5 + 0.5, 0, 255).astype(np.uint8), "none")

# 4. the skin of the sprayed paint (n227_paint_nm, repeats every PAINT_TILE metres): a very shallow orange peel, only seen in the light
N = 512
fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")
f = np.hypot(fx, fy)
spec = np.fft.fft2(rng.normal(size=(N, N))) * np.exp(-((f - 26) / 13) ** 2) * (f > 3)
hgt = np.real(np.fft.ifft2(spec))
gx_, gy_ = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)), (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0))
q_ = 0.026 / np.sqrt((gx_ ** 2).mean())
nz = 1 / np.sqrt(1 + (gx_ * q_) ** 2 + (gy_ * q_) ** 2)
nm = np.dstack([nz, gy_ * q_ * nz, -gx_ * q_ * nz]) * 127.5 + 127.5            # B, G, R
write("n227_paint_nm", np.clip(np.round(nm), 0, 255).astype(np.uint8), "none")

# ------------------------------------------------------------------ n227_parts: fuel shut-off placard: stripes (left half),
# red FUEL PULL OFF plate (right half)
PW, PH = 512, 256
ps = cairo.ImageSurface(cairo.FORMAT_ARGB32, 4 * PW, 4 * PH)
pc = cairo.Context(ps)
pc.scale(4, 4)
pc.set_source_rgb(0.92, 0.92, 0.90)
pc.rectangle(0, 0, 256, 256)
pc.fill()
pc.set_source_rgb(0.75, 0.08, 0.07)
for k in range(-6, 6):
    pc.move_to(k * 58, 0)
    pc.line_to(k * 58 + 29, 0)
    pc.line_to(k * 58 + 29 + 174, 256)                     # (three stripes: the pattern goes on without a step)
    pc.line_to(k * 58 + 174, 256)
    pc.close_path()
    pc.fill()
pc.set_source_rgb(0.78, 0.08, 0.06)
pc.rectangle(256, 0, 256, 256)
pc.fill()
pc.select_font_face(FONT, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
for s, y, sz in (("FUEL", 48, 42), ("PULL", 98, 42), ("OFF", 146, 42)):
    pc.set_font_size(sz)
    xb, yb, w, h, xa, ya = pc.text_extents(s)
    pc.move_to(384 - w / 2 - xb, y)
    pc.set_source_rgb(0.95, 0.88, 0.86)
    pc.show_text(s)
ps.flush()
pimg = np.ndarray((4 * PH, 4 * PW, 4), np.uint8, buffer=ps.get_data()).copy()[:, :, :3]
ppng = os.path.join(OUT_BL, "n227_parts.png")
cv2.imwrite(ppng, pimg)
subprocess.run(["convert", ppng, "-define", "dds:compression=dxt1", os.path.join(OUT_TEX, "n227_parts.dds")], check=True)
print("wrote", ppng)
