#!/usr/bin/env python3
"""Icons of the DA20-C1 for DCS's main menu and Training page (Skins/1), from the Mission Editor picture."""
import os
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont
MOD = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "mod", "DA20-C1"); OUT = os.path.join(MOD, "Skins", "1"); os.makedirs(OUT, exist_ok=True)
src = Image.open(os.path.join(MOD, "Textures", "DA20-C1.png")).convert("RGB")
# cut the aircraft out of its plain background
bg = Image.new("RGB", src.size, src.getpixel((3, 3)))
a = ImageChops.difference(src, bg).convert("L").point(lambda v: min(255, v * 14)).filter(ImageFilter.MaxFilter(3))
S = 1024
def tile():
    im = Image.new("RGB", (S, S)); d = ImageDraw.Draw(im)
    for y in range(S): t = y / S; d.line([(0, y), (S, y)], fill=(int(24 + 60 * t), int(84 + 90 * t), int(140 + 80 * t)))
    pl = src.resize((1250, 625), Image.LANCZOS); al = a.resize((1250, 625), Image.LANCZOS)
    im.paste(pl, (-118, 70), al)
    f = ImageFont.truetype(next(p for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf") if os.path.exists(p)), 290)
    w = d.textlength("DA20", font=f); d.text(((S - w) / 2, 665), "DA20", font=f, fill="white")
    return im
T = tile()
def icon(name, size, inner, border):
    k = 8; W = size * k; m = (size - inner) // 2 * k
    im = Image.new("RGBA", (W, W)); mask = Image.new("L", (W, W)); ImageDraw.Draw(mask).rounded_rectangle([m, m, W - m, W - m], 5 * k, fill=255)
    im.paste(T.resize((W - 2 * m, W - 2 * m), Image.LANCZOS), (m, m)); im.putalpha(mask)
    ImageDraw.Draw(im).rounded_rectangle([m, m, W - m, W - m], 5 * k, outline=border, width=2 * k)
    im.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, name))
icon("icon 76x76.png", 76, 56, (60, 160, 230, 255)); icon("icon-38x38.png", 38, 28, (60, 160, 230, 255))
icon("icon.png", 86, 64, (60, 160, 230, 255)); icon("icon_active.png", 86, 68, (255, 255, 255, 255)); icon("icon_select.png", 86, 68, (90, 205, 245, 255))
