"""Faces of the eight engine instruments (da20_dials, 4096 x 2048: 4 x 2 cells of 1024 px), drawn after the reference photos with
the limits of the DA20-C1 flight manual. Scales come from blender/n227_layout.py (DIALS), which also drives the needles.
python3 gen_dials.py"""
import math
import os
import subprocess
import sys
import cairocffi as cairo
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "blender"))
import n227_layout as L

WHITE, GREEN, YELLOW, RED = (0.96, 0.96, 0.94), (0.10, 0.60, 0.28), (0.97, 0.85, 0.10), (0.86, 0.10, 0.12)
N = 1024
K = N / 2 / L.DIAL_HALF               # px per metre
R = 0.0236 * K                        # outer end of the ticks
A = lambda deg: math.radians(deg - 90)


def frange(a, b, st):
    n = int(round((b - a) / st))
    return [a + st * i for i in range(n + 1)]


#        ticks (from, to, step), long every, labels {value: text}, arcs, red lines, words [(text, y, size)]
FACES = {
    "EGT": dict(t=[(700, 1700, 50)], lng=100, lab={v: str(v) for v in range(700, 1701, 200)}, arcs=[], red=[],
                words=[("°F", -0.0086, 0.0034), ("EGT", 0.0074, 0.0042)]),
    "CHT": dict(t=[(100, 600, 25)], lng=100, lab={v: str(v) for v in range(100, 601, 100)}, arcs=[(240, 420, GREEN), (420, 460, YELLOW)], red=[460],
                words=[("°F", -0.0086, 0.0034), ("CHT", 0.0074, 0.0042)]),
    "FUELP": dict(t=[(0, 20, 1)], lng=2, lab={v: str(v) for v in range(0, 21, 2)}, arcs=[], red=[3.5, 16.5],
                  words=[("PSI", -0.0084, 0.0032), ("FUEL", 0.0062, 0.0036), ("PRESS", 0.0102, 0.0036)]),
    "FUELQTY": dict(t=[(0, 24, 3)], lng=6, lab={0: "E", 6: "1/4", 12: "1/2", 18: "3/4", 24: "F"}, arcs=[(0, 6, YELLOW)], red=[0],
                    words=[("FUEL", 0.0062, 0.0036), ("QTY", 0.0102, 0.0036)], plate=("Usable", "91 L / 24 US gal.")),
    "OILT": dict(t=[(40, 300, 10)], lng=40, lab={40: "40", 100: "100", 140: "140", 180: "180", 220: "220", 260: "260", 300: "300"},
                 arcs=[(170, 220, GREEN)], red=[75, 240], words=[("°F", -0.0076, 0.0032), ("OIL", 0.0062, 0.0036), ("TEMP", 0.0102, 0.0036)]),
    "OILP": dict(t=[(0, 100, 5)], lng=20, lab={v: str(v) for v in range(0, 101, 20)}, arcs=[(30, 60, GREEN)], red=[10, 100],
                 words=[("PSI", -0.0076, 0.0032), ("OIL", 0.0062, 0.0036), ("PRESS", 0.0102, 0.0036)]),
    "AMPS": dict(t=[(-60, 60, 10)], lng=30, lab={-60: "60", -30: "-30", 0: "0", 30: "+30", 60: "60"}, arcs=[], red=[],
                 words=[("AMPS", -0.0074, 0.0034), ("AMP", 0.0062, 0.0036), ("METER", 0.0102, 0.0036)], signs=True),
    "VOLTS": dict(t=[(9, 17, 0.2)], lng=1, lab={v: str(v) for v in range(9, 18)},
                  arcs=[(9, 11, RED), (11, 12.5, YELLOW), (12.5, 16, GREEN), (16, 17, RED)], red=[],
                  words=[("VOLTS", -0.0072, 0.0032), ("VOLT", 0.0062, 0.0036), ("METER", 0.0102, 0.0036)]),
}


def text(c, s, x, y, size, col=WHITE):
    """centred on (x, y) by its ink; size = height of a capital in px"""
    c.set_font_size(size / 0.716)
    xb, yb, w, h, _, _ = c.text_extents(s)
    cap = c.text_extents("0")
    c.move_to(x - w / 2 - xb, y - cap[3] / 2 - cap[1])
    c.set_source_rgb(*col)
    c.show_text(s)
    return w


def main():
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, 4 * N, 2 * N)
    c = cairo.Context(s)
    c.set_source_rgb(0.035, 0.035, 0.038)
    c.paint()
    c.select_font_face("Liberation Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
    for k, f in FACES.items():
        i = L.DIALS[k]["cell"]
        c.save()
        c.rectangle(i % 4 * N, i // 4 * N, N, N)
        c.clip()
        c.translate((i % 4 + 0.5) * N, (i // 4 + 0.5) * N)
        ang = lambda v: L.dial_angle(k, v)
        for a, b, col in f["arcs"]:
            c.set_source_rgb(*col)
            w = 0.0032 * K
            c.set_line_width(w)
            c.arc(0, 0, R - w / 2, A(ang(a)), A(ang(b)))
            c.stroke()

        def tick(v, ln, w, col):
            a = A(ang(v))
            c.set_line_width(w * K)
            c.set_source_rgb(*col)
            c.move_to(R * math.cos(a), R * math.sin(a))
            c.line_to((R - ln * K) * math.cos(a), (R - ln * K) * math.sin(a))
            c.stroke()
        lo = f["t"][0][0]
        for a, b, st in f["t"]:
            for v in frange(a, b, st):
                q = (v - lo) / f["lng"]
                big = v in f["lab"] or (k != "OILT" and abs(q - round(q)) < 1e-6)
                if v in f["red"]:
                    continue
                tick(v, 0.0048 if big else 0.0034, 0.00075 if big else 0.00055, WHITE)
        for v in f["red"]:
            tick(v, 0.0048, 0.0010, RED)
        hgt = {"VOLTS": 0.0028, "FUELP": 0.0030, "FUELQTY": 0.0032}.get(k, 0.0031) * K
        for v, t in f["lab"].items():
            a = A(ang(v))
            c.set_font_size(hgt / 0.716)
            w = c.text_extents(t)[2]
            # the box round the number touches a circle just inside the ticks
            ca, sa = math.cos(a), math.sin(a)
            r_ = R - 0.0056 * K - min((w / 2) / max(abs(ca), 1e-6), (hgt / 2) / max(abs(sa), 1e-6), math.hypot(w / 2, hgt / 2))
            text(c, t, r_ * ca, r_ * sa, hgt)
        for t, y, sz in f["words"]:
            text(c, t, 0, y * K, sz * K * 0.82)
        if f.get("signs"):
            for x, h_ in ((-0.0098, False), (0.0098, True)):
                c.set_source_rgb(*WHITE)
                c.rectangle((x - 0.0011) * K, (0.0192 - 0.00025) * K, 0.0022 * K, 0.0005 * K); c.fill()
                if h_:
                    c.rectangle((x - 0.00025) * K, (0.0192 - 0.0011) * K, 0.0005 * K, 0.0022 * K); c.fill()
        if "plate" in f:
            c.set_source_rgb(0.012, 0.012, 0.012)
            c.rectangle(-0.0100 * K, 0.0152 * K, 0.0200 * K, 0.0056 * K); c.fill()
            for j, t in enumerate(f["plate"]):
                text(c, t, 0, (0.0168 + 0.0023 * j) * K, 0.0014 * K, (0.86, 0.80, 0.62))
        c.restore()
    png = os.path.join(ROOT, "blender", "textures", "da20_dials.png")
    s.write_to_png(png)
    Image.open(png).convert("RGB").save(png)
    subprocess.run(["convert", png, "-define", "dds:compression=dxt1", "-define", "dds:mipmaps=8",
                    os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "Textures", "da20_dials.dds")], check=True)
    print("wrote da20_dials")


if __name__ == "__main__":
    main()
