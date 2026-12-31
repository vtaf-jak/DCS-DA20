#!/usr/bin/env python3
"""Texture of the emergency locator transmitter (da20_elt): yellow plastic, grey hook-and-loop strap, lid label, front legends.
Own lettering, no manufacturer's name. UV regions are listed in blender/n227_elt.py (UV)."""
import os, subprocess, math
import numpy as np
import cairocffi as cairo

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 1024, 1024
YEL = (0.955, 0.745, 0.055)
s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
c = cairo.Context(s)
c.set_source_rgb(*YEL); c.paint()


def txt(t, x, y, size, col=(0.93, 0.93, 0.9), align="c", bold=True):
    c.select_font_face("Liberation Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(size)
    xb, yb, w, h, xa, ya = c.text_extents(t)
    c.move_to(x - (xb + w / 2 if align == "c" else 0), y - yb - h / 2)
    c.set_source_rgb(*col); c.show_text(t)


# --- lid label: 0..1023 x 0..383 (0.180 x 0.0675 m)
c.set_source_rgb(0.045, 0.045, 0.05); c.rectangle(0, 0, 1024, 384); c.fill()
c.set_source_rgb(0.85, 0.85, 0.82); c.set_line_width(4); c.rectangle(12, 12, 1000, 360); c.stroke()
txt("EMERGENCY LOCATOR TRANSMITTER", 512, 52, 46)
txt("406 MHz  /  121.5 MHz", 512, 104, 36)
c.rectangle(40, 136, 944, 3); c.set_source_rgb(0.85, 0.85, 0.82); c.fill()
for i, t in enumerate(("FOR AVIATION EMERGENCY USE ONLY.", "UNLICENSED OPERATION UNLAWFUL.", "OPERATION IN VIOLATION OF RULES IS PUNISHABLE.")):
    txt(t, 48, 164 + i * 30, 23, align="l", bold=False)
txt("ARM: STARTS BY ITSELF IN A CRASH", 48, 262, 22, align="l")
txt("OFF: RESET     ON: TRANSMIT NOW", 48, 292, 22, align="l")
txt("BATTERY: REPLACE BY  06 / 2031", 48, 334, 24, align="l")
# direction of flight arrow (towards the front face = the aircraft's nose)
c.set_source_rgb(0.90, 0.14, 0.10)
c.move_to(980, 262); c.line_to(790, 262); c.line_to(790, 236); c.line_to(670, 284); c.line_to(790, 332); c.line_to(790, 306); c.line_to(980, 306)
c.close_path(); c.fill()
txt("FLIGHT", 880, 284, 27, (1, 1, 1))

# --- front legends: 0..1023 x 400..639, on the yellow (0.084 x 0.0197 m)
K = (0.05, 0.05, 0.05)
PXM = 1024 / 0.084
for t, y in (("ANT", -0.027), ("ARM", -0.0085), ("OFF", 0.0035), ("ON", 0.0135), ("RC", 0.0285)):
    txt(t, 512 + y * PXM, 520, 58, K, bold=False)

# --- strap: 0..511 x 660..1023: grey woven loop face
rng = np.random.default_rng(5)
a = np.frombuffer(s.get_data(), np.uint8).reshape(H, W, 4).copy()
fz = rng.normal(0, 9, (364, 512)) + 5 * np.sin(np.arange(512) * 0.9)[None, :] + 6 * np.sin(np.arange(364) * 0.55)[:, None]
g = np.clip(136 + fz, 0, 255)
g[:14] *= 0.8; g[-14:] *= 0.8
for k, m in enumerate((0.99, 1.0, 1.0)):
    a[660:1024, 0:512, k] = np.clip(g * m, 0, 255).astype(np.uint8)
# the rest of the yellow gets a faint moulded grain
yel = np.s_[660:1024, 512:1024]
gr = rng.normal(0, 2.2, (364, 512, 1))
a[yel][..., :3] = np.clip(a[yel][..., :3] + gr, 0, 255).astype(np.uint8)
a[..., 3] = 255
png = os.path.join(ROOT, "blender", "textures", "da20_elt.png")
cairo.ImageSurface.create_for_data(bytearray(a.tobytes()), cairo.FORMAT_ARGB32, W, H).write_to_png(png)
print("wrote", png)
