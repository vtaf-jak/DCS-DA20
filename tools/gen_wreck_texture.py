#!/usr/bin/env python3
"""Texture of the DA20 wreck (blender/build_n227.py, build_wreck): white gelcoat, dirt, torn fibre and soot. Mapped flat from above:
u = 0.5 + x / 12 (nose right), v = 0.5 + (y + 0.7 z) / 12, metres of the wreck.  Needs numpy, Pillow, ImageMagick."""
import os, subprocess
import numpy as np
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
N = 1024; r = np.random.default_rng(8)
def cloud(beta, seed):
    q = np.random.default_rng(seed); f = np.hypot(np.fft.fftfreq(N)[:, None], np.fft.rfftfreq(N)[None]); f[0, 0] = 1
    y = np.fft.irfft2(np.fft.rfft2(q.standard_normal((N, N))) * f ** -beta, (N, N)); return (y - y.mean()) / y.std()
yy, xx = np.mgrid[0:N, 0:N]; X = (xx / N - 0.5) * 12; Y = (0.5 - yy / N) * 12
big, mid, fine = cloud(1.7, 1), cloud(1.1, 2), cloud(0.5, 3)
# fire: engine and cabin (the fuel tank is behind the seats), spreading aft and over the wing roots
heat = 1.35 * np.exp(-((X - 0.5) / 1.9) ** 2 - (Y / 1.0) ** 2) + 0.55 * np.exp(-((X + 1.2) / 1.6) ** 2 - ((Y - 0.4) / 2.0) ** 2) + 0.16 * big + 0.05 * mid
soot = np.clip((heat - 0.28) / 0.42, 0, 1); char = np.clip((heat - 0.80) / 0.25, 0, 1)
paint = np.stack([0.80 + 0 * X, 0.80 + 0 * X, 0.77 + 0 * X], -1) * (1 + 0.035 * fine[..., None] + 0.03 * mid[..., None])
dirt = np.clip(0.18 + 0.22 * mid + 0.10 * big, 0, 0.75)[..., None]; paint = paint * (1 - dirt) + np.array([0.33, 0.27, 0.19]) * dirt
scr = np.zeros((N, N))
for _ in range(420):
    a = r.uniform(0, np.pi); L = int(r.uniform(6, 60)); x, y = r.integers(0, N, 2); t = np.arange(L)
    scr[(y + t * np.sin(a)).astype(int) % N, (x + t * np.cos(a)).astype(int) % N] = r.uniform(0.3, 1)
paint = paint * (1 - 0.45 * scr[..., None])
ash = np.stack([0.17 + 0.03 * fine + 0.05 * mid] * 3, -1) * np.array([1.0, 0.96, 0.90]); black = np.stack([0.030 + 0.010 * fine] * 3, -1)
c = paint * (1 - soot[..., None]) + (0.10 + 0.25 * paint) * soot[..., None] * 0.8
burnt = black * (1 - np.clip(mid * 0.5, 0, 0.6))[..., None] + ash * np.clip(mid * 0.5, 0, 0.6)[..., None]
c = c * (1 - char[..., None]) + burnt * char[..., None]
im = Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8))
png = os.path.join(ROOT, "blender", "textures", "da20_wreck.png"); im.save(png)
subprocess.run(["convert", png, "-define", "dds:compression=dxt1", "-define", "dds:mipmaps=8", os.path.join(ROOT, "mod", "DA20-C1", "Textures", "da20_wreck.dds")], check=True)
print("da20_wreck", os.path.getsize(os.path.join(ROOT, "mod", "DA20-C1", "Textures", "da20_wreck.dds")) // 1024, "KB")
