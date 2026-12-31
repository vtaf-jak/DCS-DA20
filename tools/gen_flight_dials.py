"""Faces of the standby airspeed indicator, altimeter and rpm indicator and the compass card (da20_flight, 4096 x 4096), drawn after
the reference photos. Places and scales: blender/n227_layout.py (FLIGHT, ASI_CAL, TACH_CAL, COMPASS_STRIP).
python3 gen_flight_dials.py"""
import math
import os
import subprocess
import sys
import cairocffi as cairo
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "blender"))
import n227_layout as L

WHITE, GREEN, YELLOW, RED = (0.94, 0.94, 0.92), (0.10, 0.60, 0.28), (0.97, 0.85, 0.10), (0.86, 0.10, 0.12)
BLACK = (0.035, 0.035, 0.038)
S = L.FLIGHT_PX
surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S)
c = cairo.Context(surf)
c.set_source_rgb(*BLACK)
c.paint()
A = lambda deg: math.radians(deg - 90)


def interp(tab, v):
    for (a, x), (b, y) in zip(tab, tab[1:]):
        if v <= b:
            return x + (y - x) * (v - a) / (b - a)
    return tab[-1][1]


def text(s, x, y, cap, col=WHITE, bold=False, weight=0.0, rot=0.0, font="Liberation Sans", wide=1.0):
    """centred on (x, y) by its ink; cap = height of a capital; weight = extra stroke width (millimetres, like all here)"""
    c.save()
    c.translate(x, y)
    c.rotate(math.radians(rot))
    c.scale(wide, 1)
    c.select_font_face(font, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(cap / 0.716)
    xb, yb, w, h, _, _ = c.text_extents(s)
    H_ = c.text_extents("H")
    c.move_to(-w / 2 - xb, -H_[3] / 2 - H_[1])
    c.text_path(s)
    c.set_source_rgb(*col)
    if weight:
        c.set_line_width(weight)
        c.set_line_join(cairo.LINE_JOIN_ROUND)
        c.stroke_preserve()
    c.fill()
    c.restore()
    return w * wide


def tick(a, r0, r1, w, col=WHITE):
    a = A(a)
    c.set_source_rgb(*col)
    c.set_line_width(w)
    c.move_to(r0 * math.cos(a), r0 * math.sin(a))
    c.line_to(r1 * math.cos(a), r1 * math.sin(a))
    c.stroke()


def arc(a0, a1, r0, r1, col):
    c.set_source_rgb(*col)
    c.set_line_width(abs(r1 - r0))
    c.arc(0, 0, (r0 + r1) / 2, A(a0), A(a1))
    c.stroke()


def begin(k):
    x, y, n, half = L.FLIGHT[k]
    c.save()
    c.rectangle(x, y, n, n)
    c.clip()
    c.translate(x + n / 2, y + n / 2)
    c.scale(n / (2000 * half), n / (2000 * half))          # units: millimetres


# ------------------------------------------------------------------ airspeed
begin("ASI")
ang = lambda v: interp(L.ASI_CAL, v)
R = 37.4
arc(ang(118), ang(164), R - 2.2, R, YELLOW)
arc(ang(42), ang(118), R - 2.2, R, GREEN)
arc(ang(35), ang(78), R - 4.0, R - 2.2, WHITE)
tick(ang(35), R - 5.0, R - 1.0, 0.8)
for v in range(30, 171, 5):
    if v < 100 and v % 10 or v in (165,):
        if v not in (45, 55, 65, 75, 95):
            continue
    big = v % 20 == 0
    if v % 10 == 0:
        tick(ang(v), R - (6.0 if big or v in (30, 170) else 5.2), R - (1.2 if v < 80 else 0.0), 1.05 if big else 0.9)
    else:
        tick(ang(v), R - 4.6, R - (2.0 if v < 80 else 0.6), 0.6)
tick(ang(164), R - 6.4, R + 0.2, 1.3, RED)
for v in range(40, 161, 20):
    a = A(ang(v))
    w_ = 6.6 if v < 100 else 9.6
    r = R - 7.4 - min(w_ / 2 / max(abs(math.cos(a)), 1e-6), 2.5 / max(abs(math.sin(a)), 1e-6), math.hypot(w_ / 2, 2.5))
    text(str(v), r * math.cos(a), r * math.sin(a), 4.7, weight=0.28)
text("AIRSPEED", 0, -9.4, 3.3, weight=0.18, wide=1.02)
text("KNOTS", 0, 7.6, 3.3, weight=0.18, wide=1.02)
c.restore()

# ------------------------------------------------------------------ altimeter
begin("ALT")
R = 38.4
for i in range(50):
    big = i % 5 == 0
    tick(i * 7.2, R - (4.6 if big else 3.2), R, 0.85 if big else 0.5)
for d in range(10):
    a = A(d * 36)
    r = {2: 26.5, 3: 26.5, 7: 26.8, 8: 26.8}.get(d, 28.6)
    text(str(d), r * math.cos(a), r * math.sin(a), 6.4, weight=0.42)
text("100", -8.6, -31.6, 2.0, weight=0.10, rot=-15)
text("FEET", 8.8, -31.6, 2.0, weight=0.10, rot=15)
text("ALT", -11.0, -8.6, 5.0, weight=0.30)
for i, s_ in enumerate(("CALIBRATED", "TO", "20,000 FEET")):
    text(s_, -11.0, -3.6 + 2.0 * i, 1.15, weight=0.06)


def window(side, vals, minor, lab, y_lab):
    """pressure window: a curved slot with its scale; the index is a white bar at 9 / 3 o'clock"""
    r_in, r_out = 21.0, 29.0
    c.save()
    mid = 180 if side < 0 else 0
    a0, a1 = math.radians(mid - 9.6), math.radians(mid + 9.6)
    c.new_path()
    c.arc(0, 0, r_out, a0, a1)
    c.arc_negative(0, 0, r_in, a1, a0)
    c.close_path()
    c.set_source_rgb(0.012, 0.012, 0.014)
    c.fill_preserve()
    c.set_source_rgb(0.16, 0.16, 0.165)
    c.set_line_width(0.22)
    c.stroke()
    c.restore()
    for y_deg in minor:
        a = math.radians(180 + y_deg) if side < 0 else math.radians(-y_deg)
        c.set_source_rgb(*WHITE)
        c.set_line_width(0.22)
        c.move_to(28.6 * math.cos(a), 28.6 * math.sin(a))
        c.line_to(27.6 * math.cos(a), 27.6 * math.sin(a))
        c.stroke()
    for y_deg, t in vals:
        a = math.radians(180 + y_deg) if side < 0 else math.radians(-y_deg)
        text(t, 24.2 * math.cos(a), 24.2 * math.sin(a), 1.65, weight=0.10)
    c.set_source_rgb(*WHITE)
    c.rectangle(29.6 if side > 0 else -32.4, -0.45, 2.8, 0.9)
    c.fill()
    text(lab, 32.6 if side > 0 else -31.2, y_lab, 1.35, weight=0.08)


# the scales themselves turn behind the windows (da20_alt_scales, below)
window(-1, [], [], "mb", -2.4)
window(1, [], [], "IN.Hg", -2.4)
# low altitude flag: striped sector below the centre
c.save()
c.new_path()
c.arc(0, 0, 19.2, math.radians(90 - 27), math.radians(90 + 27))
c.arc_negative(0, 0, 10.0, math.radians(90 + 27), math.radians(90 - 27))
c.close_path()
c.clip()
c.set_source_rgb(*WHITE)
c.set_line_width(1.35)
for k in range(-12, 13):
    c.move_to(-20 + k * 3.0, 34)
    c.line_to(20 + k * 3.0, 0)
    c.stroke()
c.restore()
c.restore()

# ------------------------------------------------------------------ rpm
begin("RPM")
ang = lambda v: interp(L.TACH_CAL, v)
arc(ang(700), ang(2800), 19.4, 21.0, GREEN)
for v in range(500, 3501, 100):
    if v % 500 == 0:
        tick(ang(v), 19.4, 23.6, 0.75)
    elif v != 2800:
        tick(ang(v), 20.4, 23.0, 0.42)
tick(ang(2800), 19.0, 24.0, 0.95, RED)
for v in range(5, 36, 5):
    a = A(ang(v * 100))
    w_ = 2.2 if v == 5 else 4.4
    r = 24.6 + min(w_ / 2 / max(abs(math.cos(a)), 1e-6), 1.8 / max(abs(math.sin(a)), 1e-6), math.hypot(w_ / 2, 1.8)) * 0.92
    text(str(v), r * math.cos(a), r * math.sin(a), 3.5, bold=True)
text("RPM", 0, -11.2, 2.2, bold=True)
text("X100", 0, -7.0, 2.2, bold=True)
text("HOURS", 0, 4.2, 1.7, bold=True)
c.restore()

# ------------------------------------------------------------------ compass card
x, y, w, h, el = L.COMPASS_STRIP
c.save()
c.rectangle(x, y, w, h)
c.clip()
c.set_source_rgb(0.02, 0.02, 0.022)
c.paint()
R_MM = 26.15                                                # bowl radius
c.translate(x + w / 2, y + h / 2)
c.scale(w / (2 * math.pi * R_MM), h / (2 * math.radians(el) * R_MM))
for d in range(-180, 181, 5):
    X = -math.radians(d) * R_MM                             # heading d stands left of the lubber line when it is ahead to the right
    ln = 2.6 if d % 10 == 0 else 1.5
    c.set_source_rgb(*WHITE)
    for sg in (-1, 1):
        c.rectangle(X - (0.24 if d % 10 == 0 else 0.17), min(sg * 7.4, sg * (7.4 - ln)), 0.48 if d % 10 == 0 else 0.34, ln)
        c.fill()
for i, t in enumerate(("N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33")):
    for turn in (-1, 0, 1):
        text(t, -math.radians(i * 30 + 360 * turn) * R_MM, 0, 5.2, bold=True, wide=0.92)
c.restore()

png = os.path.join(ROOT, "blender", "textures", "da20_flight.png")
surf.write_to_png(png)
Image.open(png).convert("RGB").save(png)
subprocess.run(["convert", png, "-define", "dds:compression=dxt1", os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "Textures", "da20_flight.dds")],
               check=True)
print("wrote da20_flight")

# ------------------------------------------------------------------ wheels of the hour meter: one turn = the height of the sheet, 0 at the top .. 9.
# Columns (512 px wide): 0 black wheel, white figures; 1 white wheel, black figures (tenths); 2 running indicator, black hourglasses on white
W_, H_ = 4 * 480, 4 * 1200                                 # drawn four times as large
surf2 = cairo.ImageSurface(cairo.FORMAT_ARGB32, W_, H_)
c = cairo.Context(surf2)
CW = W_ / 4
INK, PAPER = (0.02, 0.02, 0.022), (0.80, 0.80, 0.78)
for k, col in enumerate((INK, PAPER, PAPER, INK)):
    c.set_source_rgb(*col)
    c.rectangle(k * CW, 0, CW + 1, H_)
    c.fill()
# a figure's cell: 1/10 turn high (5.97 mm), the wheel is 3.6 mm wide
MMX, MMY = CW / 3.6, H_ / 10 / 5.97
for k, col in ((0, PAPER), (1, INK)):
    for d in range(10):
        c.save()
        c.translate(k * CW + CW / 2, H_ * (d + 0.5) / 10)
        c.scale(MMX, MMY)
        text(str(d), 0, 0, 3.9, col=col, bold=True, wide=0.92)
        c.restore()
NG = L.HOBBS_GLASSES
for d in range(NG):                                         # hourglass 3.4 mm high, 2.1 mm wide on a wheel 3.1 mm wide, 5.24 mm from one to the next
    c.save()
    c.translate(2 * CW + CW / 2, H_ * (d + 0.5) / NG)
    c.scale(CW / 3.1, H_ / NG / 5.24)
    c.set_source_rgb(*INK)
    for s_ in (-1, 1):
        c.move_to(-1.05, s_ * 1.7)
        c.line_to(1.05, s_ * 1.7)
        c.line_to(0.12, 0)
        c.line_to(-0.12, 0)
        c.close_path()
        c.fill()
    c.restore()
png = os.path.join(ROOT, "blender", "textures", "da20_hobbs.png")
surf2.write_to_png(png)
im = Image.open(png).convert("RGB").resize((512, 1024), Image.LANCZOS)
im.save(png)
subprocess.run(["convert", png, "-define", "dds:compression=dxt1", os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "Textures", "da20_hobbs.dds")],
               check=True)
print("wrote da20_hobbs")

# ------------------------------------------------------------------ the two pressure scales behind the altimeter's windows: discs, drawn as
# they stand at 29.92 in Hg (left half mb, right half in Hg)
n = 1024
surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 2 * n, n)
c = cairo.Context(surf)
c.set_source_rgb(0.012, 0.012, 0.014)
c.paint()
RT, KH = L.ALT_SCALE["r"], L.ALT_SCALE["deg"]
LO, HI, STD = L.ALT_SCALE["lo"], L.ALT_SCALE["hi"], 29.92
MB = 33.8639
for side in (-1, 1):
    c.save()
    c.translate(n / 2 + (n if side > 0 else 0), n / 2)
    c.scale(n / (2 * L.ALT_SCALE["half"]), n / (2 * L.ALT_SCALE["half"]))
    if side < 0:
        marks = [(v / MB, v % 5 == 0, str(v)) for v in range(math.ceil((LO - 0.1) * MB), int((HI + 0.1) * MB) + 1)]
    else:
        marks = [(v / 100, v % 10 == 0, "%.1f" % (v / 100)) for v in range(round(LO * 100) - 10, round(HI * 100) + 11, 2)]
    for v, big, t in marks:
        d_ = (v - STD) * KH * (1 if side < 0 else -1)
        a = math.radians((180 if side < 0 else 0) + d_)
        c.set_source_rgb(*WHITE)
        c.set_line_width(0.30 if big else 0.22)
        c.move_to((RT + (3.1 if big else 3.4)) * math.cos(a), (RT + (3.1 if big else 3.4)) * math.sin(a))
        c.line_to((RT + 4.5) * math.cos(a), (RT + 4.5) * math.sin(a))
        c.stroke()
        if big:
            text(t, RT * math.cos(a), RT * math.sin(a), 1.75, weight=0.12, rot=d_)
    c.restore()
png = os.path.join(ROOT, "blender", "textures", "da20_alt_scales.png")
surf.write_to_png(png)
Image.open(png).convert("RGB").save(png)
subprocess.run(["convert", png, "-define", "dds:compression=dxt1", os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "Textures", "da20_alt_scales.dds")],
               check=True)
print("wrote da20_alt_scales")
