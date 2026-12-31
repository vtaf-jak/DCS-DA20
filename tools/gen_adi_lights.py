"""Standby attitude indicator faces (da20_adi) and the colour cells of all indicator lights (da20_lights).

da20_adi, 2048 x 2048, drawn after the standby horizon of the reference aircraft: left half = the inner drum with the pitch scale (0.0584 x
0.1168 m), top right quarter = the outer ring with the bank marks (0.0800 m square), below it plain colour cells (128 px) for
the fixed parts and the lettering of the PULL TO CAGE knob.
da20_lights, 256 x 32: one 32 px cell per light; DCS shows a glowing plain colour as white, a glowing texture in
its own colour, so every light takes its colour from here.  python3 gen_adi_lights.py"""
import math
import os
import subprocess
import cairocffi as cairo
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "blender", "textures")
OUT = os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "Textures")
CARD_W, CARD_H, RING_W, DEG = 0.0584, 0.1168, 0.0800, 0.00060        # metres; card travel per degree of pitch
RI, RO = 0.0286, 0.0392               # the ring: from the edge of the drum's window to under the bezel
SKY, GROUND, WHITE = (0.275, 0.60, 0.83), (0.43, 0.315, 0.26), (0.95, 0.96, 0.95)
CELLS = [(0.96, 0.70, 0.12), (0.02, 0.02, 0.022), (0.95, 0.95, 0.93), (0.36, 0.64, 0.82), (0.90, 0.20, 0.10), (0.19, 0.115, 0.135), (0.30, 0.215, 0.175)]
LIGHTS = ["green", "lime", "amber", "red", "blue", "white", "warm", "orange"]
RGB = {"green": (0, 255, 24), "lime": (56, 255, 0), "amber": (255, 150, 0), "red": (255, 16, 8), "blue": (16, 64, 255),
       "white": (235, 235, 220), "warm": (255, 214, 160), "orange": (255, 104, 36)}


def main():
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, 2048, 2048)
    c = cairo.Context(s)
    c.set_source_rgb(0.02, 0.02, 0.022); c.paint()
    # ---- drum
    k = 1024 / CARD_W
    cy = 1024
    c.rectangle(0, 0, 1024, cy); c.set_source_rgb(*SKY); c.fill()
    c.rectangle(0, cy, 1024, 1024); c.set_source_rgb(*GROUND); c.fill()
    c.set_source_rgb(*WHITE)
    c.rectangle(0, cy - 0.00035 * k, 1024, 0.0007 * k); c.fill()
    c.select_font_face("Liberation Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(0.0040 * k)
    for sg in (-1, 1):
        for d in (5, 10, 15, 20):
            y = cy - sg * d * DEG * k
            hw = {5: 0.0030, 10: 0.0062, 15: 0.0030, 20: 0.0085}[d] * k
            c.rectangle(512 - hw, y - 0.00020 * k, 2 * hw, 0.00040 * k); c.fill()
            if d % 10 == 0:
                t = str(d)
                xb, yb, w, h, _, _ = c.text_extents(t)
                for x in (512 - hw - 0.0008 * k - w - xb, 512 + hw + 0.0008 * k - xb):
                    c.move_to(x, y - h / 2 - yb); c.show_text(t)
    # ---- outer ring: sky and ground halves; white triangle at 0, lines at 10, 20, 30, 60, small triangle at 45, horizon at 90
    k = 1024 / RING_W
    c.save(); c.rectangle(1024, 0, 1024, 1024); c.clip(); c.translate(1536, 512)
    c.rectangle(-512, -512, 1024, 512); c.set_source_rgb(*SKY); c.fill()
    c.rectangle(-512, 0, 1024, 512); c.set_source_rgb(*GROUND); c.fill()
    c.set_source_rgb(*WHITE)
    c.rectangle(-512, -0.00035 * k, 1024, 0.0007 * k); c.fill()

    def tri(a, half, r0, r1):                      # base outside, point toward the drum
        c.save(); c.rotate(math.radians(a))
        c.move_to(-half * k, -r1 * k); c.line_to(half * k, -r1 * k); c.line_to(0, -r0 * k); c.close_path(); c.fill(); c.restore()
    tri(0, 0.0036, RI + 0.0004, 0.0384)
    for sg in (-1, 1):
        tri(45 * sg, 0.0020, RI + 0.0016, RI + 0.0052)
        for a, ln, w in ((10, 0.0060, 0.0007), (20, 0.0060, 0.0007), (30, 0.0110, 0.0012), (60, 0.0110, 0.0012)):
            c.save(); c.rotate(math.radians(a * sg))
            c.rectangle(-w / 2 * k, -(RI + 0.0006 + ln) * k, w * k, ln * k); c.fill(); c.restore()
    c.restore()
    # ---- plain cells: yellow (aircraft symbol, bank pointer), black, white, light blue, red (flag), bracket, post
    for i, col in enumerate(CELLS):
        c.set_source_rgb(*col); c.rectangle(1024 + 128 * i, 1100, 128, 128); c.fill()
    # ---- PULL TO CAGE knob, after a photo: PULL and CAGE follow the rim, TO in the middle (radius 340 px about 1380, 1690)
    kx, ky, kr = 1380, 1690, 340
    c.set_source_rgb(0.030, 0.030, 0.032); c.rectangle(1024, 1330, 712, 718); c.fill()
    for r0, w, g in ((0.955, 0.055, 0.075), (0.905, 0.03, 0.010)):                       # rim and the groove inside it
        c.set_source_rgb(g, g, g * 1.05); c.set_line_width(w * kr); c.arc(kx, ky, r0 * kr, 0, 2 * math.pi); c.stroke()
    c.set_source_rgb(*WHITE)
    c.select_font_face("Poppins", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
    c.set_font_size(100)
    c.set_font_size(100 * 0.255 * kr / c.text_extents("H")[3])
    cap = c.text_extents("H")[3]

    def letters(t, gap):
        out, x = [], 0.0
        for ch in t:
            xb, yb, w, h, xa, _ = c.text_extents(ch)
            out.append((ch, x + w / 2, xb, w)); x += w + gap
        return [(ch, m - (x - gap) / 2, xb, w) for ch, m, xb, w in out]
    for ch, m, xb, w in letters("TO", 0.035 * kr):
        c.move_to(kx + m - w / 2 - xb, ky + cap / 2); c.show_text(ch)
    for t, sg, gap in (("PULL", 1, 0.095 * kr), ("CAGE", -1, 0.065 * kr)):
        for ch, m, xb, w in letters(t, gap):
            a = m / (0.62 * kr)                                                          # along an arc through the middle of the letters
            c.save(); c.translate(kx + sg * 0.62 * kr * math.sin(a) if sg > 0 else kx + 0.62 * kr * math.sin(a), ky - sg * 0.62 * kr * math.cos(a))
            c.rotate(sg * a); c.move_to(-w / 2 - xb, cap / 2); c.show_text(ch); c.restore()
    png = os.path.join(TEX, "da20_adi.png")
    s.write_to_png(png)
    Image.open(png).convert("RGB").save(png)
    subprocess.run(["convert", png, "-define", "dds:compression=dxt1", "-define", "dds:mipmaps=8", os.path.join(OUT, "da20_adi.dds")], check=True)
    im = Image.new("RGB", (256, 32))
    d = ImageDraw.Draw(im)
    for i, n in enumerate(LIGHTS):
        d.rectangle([32 * i, 0, 32 * i + 31, 31], fill=RGB[n])
    png = os.path.join(TEX, "da20_lights.png")
    im.save(png)
    subprocess.run(["convert", png, "-alpha", "set", "-type", "TrueColorAlpha", "-define", "dds:compression=none", "-define", "dds:mipmaps=2", os.path.join(OUT, "da20_lights.dds")], check=True)   # 32 bit: DCS converts 24-bit files at every start
    print("wrote da20_adi, da20_lights")


if __name__ == "__main__":
    main()
