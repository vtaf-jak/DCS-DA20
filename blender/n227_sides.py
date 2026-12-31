"""Fabric lining of the cabin sides with a map pouch each: black net, gathered hem, stitched band (after a photo of N92RR). Shaped on the
purchased model's cabin wall by rays. The purchased model's own pouches (Circle.244, black before a black wall) are left out.
build(H, lod, base, off, full): base = fuselage mesh, strut = the canopy's gas spring (may be None), off = aircraft frame -> model; full =
False makes the copy for the exterior model, which stays a little behind the cockpit model's (DCS draws both in the cockpit view)."""
import bpy
import bmesh
import math
import random
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import n227_sides_shape as P


def _tree(me):
    return BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons])


def _weave(m):
    nt = m.node_tree
    node = next((n for n in nt.nodes if n.type == "GROUP" and "Normal (Non-Color)" in n.inputs), None)
    if node is None or node.inputs["Normal (Non-Color)"].is_linked:
        return m
    im = bpy.data.images.get("da20_weave_nm") or bpy.data.images.new("da20_weave_nm", 4, 4)
    try:
        im.colorspace_settings.name = "Non-Color"
    except Exception:
        pass
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = im
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "Skin"
    nt.links.new(uv.outputs["UV"], t.inputs["Vector"])
    nt.links.new(t.outputs["Color"], node.inputs["Normal (Non-Color)"])
    return m


def build(H, lod, base, off, strut=None, full=True):
    mat = H["material"]
    cloth = _weave(mat("da20_side_cloth", (1, 1, 1), tex="da20_sides", rough=0.95))
    net = mat("da20_side_net", (1, 1, 1), tex="da20_sides", rough=0.90)
    dark = mat("da20_side_net_back", (0.035, 0.035, 0.034), rough=0.95)
    metal = mat("da20_side_screw", (0.60, 0.60, 0.58), rough=0.30, metal=0.8)
    wall, spring = _tree(base), _tree(strut) if strut else None
    gap = 0.0040 if full else 0.0010
    V1, V2 = 1 - P.LINING_V, 1 - P.LINING_V - P.HEM_V
    for sg, nm in ((1, "L"), (-1, "R")):
        cache = {}

        def wy(x, z):
            """distance of the wall from the middle of the cabin"""
            key = (round(x, 4), round(z, 4))
            if key not in cache:
                h = wall.ray_cast(Vector((x, 0.40 * sg, z)), Vector((0, sg, 0)), 0.4)
                cache[key] = abs(h[0].y) if h[0] else None
            return cache[key]

        def grid(xs, rows, y_of, uv_of, mats, name, inward=True):
            """sheet over x (columns) and rows of z; faces look into the cabin (or away from it)"""
            bm = bmesh.new()
            uv, skin = bm.loops.layers.uv.new("UVMap"), bm.loops.layers.uv.new("Skin")
            vs = [[bm.verts.new(Vector((x, sg * y_of(x, r, j), rows(x, r))) + off) for r in range(rows.n)] for j, x in enumerate(xs)]
            info = {}
            for j, x in enumerate(xs):
                for r in range(rows.n):
                    info[vs[j][r]] = (uv_of(x, r), (x / P.TILE, rows(x, r) / P.TILE))
            for j in range(len(xs) - 1):
                for r in range(rows.n - 1):
                    q = [vs[j][r], vs[j + 1][r], vs[j + 1][r + 1], vs[j][r + 1]]
                    # (x forward, z up: this order looks towards -y, which is inward on the left side)
                    if (sg > 0) != inward:
                        q.reverse()
                    f = bm.faces.new(q)
                    f.smooth = True
                    for l in f.loops:
                        l[uv].uv, l[skin].uv = info[l.vert]
            return H["mesh_object"](name, bm, lod, mats)

        class Rows:
            def __init__(self, n, f):
                self.n, self.f = n, f

            def __call__(self, x, r):
                return self.f(x, r / (self.n - 1))

        # ---- the lining
        xs = [P.AFT + (P.FWD - P.AFT) * k / 60 for k in range(61)]
        rows = Rows(18, lambda x, t: P.bottom(x) + (P.top(x) - P.bottom(x)) * t)
        depth = {}
        for x in xs:                                         # wall with the odd miss filled from its neighbour above
            last = None
            for r in reversed(range(rows.n)):
                y = wy(x, rows(x, r))
                if y is None or y > 0.66 or (last is not None and abs(y - last) > 0.035):
                    y = last
                last = y
                y = (y if y is not None else 0.56) - gap
                if spring:                                   # behind the gas spring of the canopy
                    h = spring.ray_cast(Vector((x, 0.40 * sg, rows(x, r))), Vector((0, sg, 0)), 0.4)
                    if h[0]:
                        y = min(y + gap - 0.0010, max(y, abs(h[0].y) + 0.009))
                depth[(x, r)] = y
        grid(xs, rows, lambda x, r, j: depth[(x, r)],
             lambda x, r: ((x - P.LX0) / (P.LX1 - P.LX0), V1 + (rows(x, r) - P.LZ0) / (P.LZ1 - P.LZ0) * P.LINING_V), [cloth], "side_lining_" + nm)

        # ---- the pouch
        def lin(x, z):
            y = wy(x, z)
            if y is None:
                y = wy(x, z + 0.02) or 0.56
            return y - gap
        rnd = random.Random(5 if sg > 0 else 9)
        fold = [(rnd.uniform(0.018, 0.060), rnd.uniform(0, 6.28), rnd.uniform(0.0006, 0.0016)) for _ in range(5)]
        scale = P.DEPTH if full else P.DEPTH - 0.004

        def front(x, v, extra=0.0):
            z = P.bottom(x) + (P.hem(x) - P.bottom(x)) * min(v, 1.0)
            b = P.bulge(x, v)
            w = sum(a * math.sin(2 * math.pi * x / l + p) for l, p, a in fold) * b * (0.4 + 0.6 * v)
            return lin(x, z) - 0.0012 - b * scale - w - extra
        px = [P.PX0 + (P.PX1 - P.PX0) * k / 120 for k in range(121)]
        prow = Rows(17, lambda x, t: P.bottom(x) + (P.hem(x) - P.bottom(x)) * t)

        def nuv(x, r):
            return (1 - (P.PX1 - x) / P.NET_W, (prow(x, r) - 0.108) / P.NET_H * V2)
        grid(px, prow, lambda x, r, j: front(x, r / (prow.n - 1)), nuv, [net], "side_net_" + nm)
        grid(px, prow, lambda x, r, j: front(x, r / (prow.n - 1)) + 0.0010, nuv, [dark], "side_net_back_" + nm, inward=False)
        # the hem: a gathered tube of fabric round the elastic
        n = 420
        hx = [P.PX0 + (P.PX1 - P.PX0) * k / n for k in range(n + 1)]
        ph, amp = [], []
        a = 0.0
        for k in range(n + 1):
            a += 2 * math.pi * (P.PX1 - P.PX0) / n / (0.0150 + 0.005 * math.sin(k * 0.09 + rnd.uniform(-0.2, 0.2)))
            ph.append(a)
            amp.append(0.0017 * (0.7 + 0.5 * rnd.random()))
        ring = ((0.0016, -0.0065), (0.0027, 0.0000), (0.0021, 0.0100), (0.0017, 0.0205), (0.0004, 0.0235), (-0.0010, 0.0205), (-0.0012, 0.0), (-0.0004, -0.0065))
        bm = bmesh.new()
        uv, skin = bm.loops.layers.uv.new("UVMap"), bm.loops.layers.uv.new("Skin")
        vs = []
        for k, x in enumerate(hx):
            w = P.bulge(x, 1.0)
            y0, z0 = front(x, 1.0), P.hem(x)
            row = []
            for q, (dy, dz) in enumerate(ring):
                s = math.sin(ph[k]) * amp[k] * (0.35 + 0.65 * min(1.0, max(0.0, dz) / 0.012)) * (0.3 + 0.7 * w)
                row.append(bm.verts.new(Vector((x, sg * (y0 - dy - s), z0 + dz + 0.0012 * math.cos(ph[k]) * (dz > 0.012))) + off))
            vs.append(row)
        m = len(ring)
        for k in range(n):
            for q in range(m):
                q2 = (q + 1) % m
                c = [(k, q), (k + 1, q), (k + 1, q2), (k, q2)]
                f = [vs[i][j] for i, j in c]
                t = [q, q, q + 1, q + 1]
                co = [(hx[i], tt) for (i, _), tt in zip(c, t)]
                if sg < 0:
                    f.reverse(); co.reverse()
                fc = bm.faces.new(f)
                fc.smooth = True
                for l, (x, tt) in zip(fc.loops, co):
                    l[uv].uv = ((x - P.PX0) * 1.83 / 1.0, V2 + P.HEM_V * (0.10 + 0.80 * tt / m))
                    l[skin].uv = (x / P.TILE, tt * 0.004 / P.TILE)
        H["mesh_object"]("side_hem_" + nm, bm, lod, [cloth])
        # ---- screws in the strip under the sill
        if full:
            bms = []
            for x in (0.335, 0.10, -0.15, -0.40):
                z = P.top(x) - 0.036
                bms.append(H["bm_cyl"](Vector((x, sg * (lin(x, z) - 0.0005), z)) + off, (0, 1, 0), 0.0040, 0.0030, 14))
            H["mesh_object"]("side_screws_" + nm, H["join_bms"](bms), lod, [metal])
    print("[N227] side lining and map pouches%s" % ("" if full else " (exterior copy)"))
