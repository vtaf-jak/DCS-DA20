"""Measures of the cabin side lining and the map pouches, shared by blender/n227_sides.py and tools/gen_sides_texture.py.
Aircraft frame in metres: x forward, z up; both sides are alike."""
import math
LX0, LX1, LZ0, LZ1 = -0.56, 0.56, 0.06, 0.50        # area of the lining on the texture
LINING_V, HEM_V = 0.40, 0.04                         # shares of the texture height: lining, plain fabric; the rest is the net
AFT, FWD = -0.52, 0.53                               # ends of the lining
PX0, PX1 = -0.30, 0.415                              # pouch, aft and forward end (the panel stands at 0.44)
BAND = 0.024                                         # stitched band in front of it
NET_W, NET_H = 0.74, 0.25
DEPTH = 0.042
TILE = 0.030                                         # weave normal map


def top(x):
    """upper edge of the lining, just under the canopy sill"""
    t = min(1.0, max(0.0, (0.35 - x) / 0.55))
    return 0.456 + 0.016 * t


def bottom(x):
    return 0.200 - 0.088 * min(1.0, max(0.0, (x - 0.19) / 0.06))            # (behind the seat it ends higher)


def hem(x):
    """upper edge of the net: high at the forward end, falling towards the seat"""
    return 0.272 + 0.053 * math.exp(-max(0.0, PX1 - x) / 0.075)


def bulge(x, v):
    """how far the net stands off the wall (0..1); v = 0 bottom .. 1 hem"""
    e = (1 - math.exp(-max(0.0, PX1 - x) / 0.040)) * (1 - math.exp(-max(0.0, x - PX0) / 0.040))
    return e * math.sin(math.pi * 0.74 * min(1.0, max(0.0, v))) ** 0.8
