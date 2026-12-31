#!/usr/bin/env python3
"""Textures of the cabin side lining and its map pouches (blender/n227_sides.py), colours after a photo of N92RR:
  da20_sides     top 40 %: the fabric lining, flat from the side (x -0.56 .. 0.56 m aft to forward, z 0.06 .. 0.50 m); below: the black net
                 of the pouch (0.74 x 0.25 m, forward end on the right) and a strip of plain fabric for the gathered hem
  da20_weave_nm  the weave in the light, repeats every 30 mm.             Needs numpy, OpenCV, Pillow, ImageMagick."""
import os, subprocess, sys
import cv2
import numpy as np
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "blender"))
import n227_sides_shape as P
N = 2048
FABRIC = np.array([0.455, 0.418, 0.388])
r = np.random.default_rng(12)


def soft(a, sx, sy=None):
    """blur that wraps round at the edges, so that tiles have no seam"""
    sy = sy or sx
    px, py = min(a.shape[1], int(4 * sx) + 2), min(a.shape[0], int(4 * sy) + 2)
    b = cv2.GaussianBlur(np.pad(a, ((py, py), (px, px)), "wrap"), (0, 0), sigmaX=sx, sigmaY=sy)
    return b[py:-py, px:-px]


def noise(h, w, sx, sy, seed):
    a = np.random.default_rng(seed).standard_normal((h, w)).astype(np.float32)
    a = soft(a, sx, sy)
    return (a - a.mean()) / a.std()


def weave(h, w, seed):
    """knitted upholstery: fine upright ribs, broken up, in two shades of yarn"""
    x = np.arange(w)[None] + 1.2 * noise(h, w, 9, 14, seed)
    y = np.arange(h)[:, None]
    rib = 0.5 + 0.5 * np.sin(2 * np.pi * x / 5.0) * (0.75 + 0.25 * np.sin(2 * np.pi * y / 5.0 + np.pi * (np.arange(w)[None] // 5 % 2)))
    fleck = 0.5 * noise(h, w, 1.0, 2.2, seed + 1) + 0.35 * noise(h, w, 5, 7, seed + 2) + 0.25 * noise(h, w, 60, 40, seed + 3)
    return (0.90 + 0.17 * rib) * (1 + 0.075 * fleck)


img = np.zeros((N, N, 3), np.float32)
# ------------------------------------------------------------------ the lining
H1 = int(round(N * P.LINING_V))
X = P.LX0 + (np.arange(N) + 0.5) / N * (P.LX1 - P.LX0)
Z = P.LZ1 - (np.arange(H1) + 0.5) / H1 * (P.LZ1 - P.LZ0)
XX, ZZ = np.meshgrid(X, Z)
k = weave(H1, N, 20).astype(np.float32)
top = np.array([P.top(x) for x in X])[None]
hem = np.array([P.hem(x) for x in X])[None]
seam = top - 0.072
d = (ZZ - seam) * 1000                                                    # the strip under the sill ends in a seam
k *= 1 - 0.62 * np.exp(-(d / 1.3) ** 2) - 0.16 * np.exp(-((d + 4) / 4.0) ** 2) + 0.10 * np.exp(-((d - 4) / 2.5) ** 2)
k *= 1 - 0.40 * np.exp(-(top - ZZ) / 0.010)                               # under the sill
k *= 1 - 0.45 * np.exp(-np.clip(ZZ - 0.095, 0, 1) / 0.030)                # towards the floor
ins = ((XX > P.PX0) & (XX < P.PX1) & (ZZ < hem)).astype(np.float32)        # inside the pouch
k *= 1 - 0.60 * cv2.GaussianBlur(ins, (0, 0), 9) - 0.10 * cv2.GaussianBlur(ins, (0, 0), 40)
b0, b1 = P.PX1, P.PX1 + P.BAND                                            # upright stitched band at the forward end of the pouch
band = (XX > b0) & (XX < b1) & (ZZ < P.hem(P.PX1) + 0.040)
k[band] *= 1.07
for xb in (b0, b1):
    e = np.exp(-((XX - xb) * 1000 / 1.0) ** 2) * (ZZ < P.hem(P.PX1) + 0.040)
    k *= 1 - 0.45 * e
e = np.exp(-((ZZ - P.hem(P.PX1) - 0.040) * 1000 / 1.0) ** 2) * ((XX > b0) & (XX < b1))
k *= 1 - 0.45 * e
c = FABRIC[None, None] * k[:, :, None]
st = np.zeros((H1, N), np.float32)
for xb in (b0 + 0.0035, b1 - 0.0035):
    st = np.maximum(st, np.exp(-((XX - xb) * 1000 / 0.55) ** 2) * ((ZZ * 1000 % 4.2) < 2.8) * (ZZ < P.hem(P.PX1) + 0.038))
c = c * (1 - 0.65 * st[:, :, None]) + np.array([0.62, 0.58, 0.54]) * 0.65 * st[:, :, None]
img[:H1] = c
# ------------------------------------------------------------------ plain fabric for the hem
H2 = int(round(N * P.HEM_V))
img[H1:H1 + H2] = FABRIC[None, None] * 1.10 * weave(H2, N, 40)[:, :, None]
# ------------------------------------------------------------------ the net
H3 = N - H1 - H2
mmx, mmy = N / (P.NET_W * 1000), H3 / (P.NET_H * 1000)
xs = np.arange(N) / mmx + 0.7 * noise(H3, N, 60, 60, 50)
ys = np.arange(H3)[:, None] / mmy + 0.7 * noise(H3, N, 60, 60, 51)
pitch, row = 6.2, 5.2
i = np.floor(ys / row)
u = (xs / pitch + 0.5 * (i % 2)) % 1 - 0.5
v = (ys / row) % 1 - 0.5
dist = np.hypot(u * pitch, v * row * 1.05)
hole = np.clip((2.05 - dist) / 0.40, 0, 1)
wire = 0.062 + 0.030 * np.clip(1 - np.abs(dist - 2.5) / 0.6, 0, 1) + 0.006 * noise(H3, N, 0.8, 0.8, 52)
# what shows through: the fabric behind, light where the net lies on it (ends and floor), dim where it stands off
ex = np.minimum(np.arange(N), N - 1 - np.arange(N))[None] / mmx
ey = (H3 - 1 - np.arange(H3))[:, None] / mmy
near = np.maximum(np.exp(-ex / 28), np.exp(-ey / 38))
back = (0.24 + 0.45 * near)[:, :, None] * FABRIC[None, None]
net = np.repeat(wire[:, :, None], 3, 2) * np.array([1.0, 0.99, 0.97]) * (1 - hole[:, :, None]) + back * hole[:, :, None]
img[H1 + H2:] = net

TEX = os.path.join(ROOT, "mod", "DA20-C1", "Cockpit", "Textures")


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


def write(name, a, comp):
    png = os.path.join(ROOT, "blender", "textures", name + ".png")
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(png)
    dds = os.path.join(TEX, name + ".dds")
    if comp == "none":
        raw_dds(dds, (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)[:, :, ::-1])
        return print(name, a.shape, os.path.getsize(dds) // 1024, "KB")
    lv = int(np.log2(a.shape[0])) + 1
    subprocess.run(["convert", png, "-define", "dds:compression=" + comp, "-define", "dds:mipmaps=%d" % (lv - 1), dds], check=True)
    print(name, a.shape, os.path.getsize(dds) // 1024, "KB")


write("da20_sides", img, "dxt1")
# ------------------------------------------------------------------ the weave as a normal map
M = 256
x, y = np.meshgrid(np.arange(M), np.arange(M))
n = 11                                                                    # ribs per tile (30 mm)
h = 0.5 + 0.5 * np.sin(2 * np.pi * x * n / M + 0.5 * noise(M, M, 6, 9, 60)) * (0.70 + 0.30 * np.sin(2 * np.pi * y * n / M + np.pi * (x * n // M % 2)))
h = soft((h + 0.10 * noise(M, M, 1, 1, 61)).astype(np.float32), 1.0)
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 1.5
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 1.5
nn = np.stack([-gx, gy, np.ones_like(h)], -1)
nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
write("da20_weave_nm", nn * 0.5 + 0.5, "none")
