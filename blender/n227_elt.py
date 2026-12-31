"""
Emergency locator transmitter on the baggage floor behind the right seat: yellow box in its tray, grey hook-and-loop strap,
front face with antenna (BNC), red light, ARM - OFF - ON toggle and remote connector, and the antenna cable, which runs to a
grommet in the fuselage side. Own design and lettering (texture: tools/gen_elt_texture.py).

Local frame of the box: x = nose of the aircraft (front face), y = left, z = up, origin on the floor under the box centre.
build(H, lod, off, full): off = aircraft frame -> model (the eye point for the cockpit model); full = False makes the plain copy
for the exterior model (no controls).
"""
import bpy
import bmesh
import math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

POS = (-1.03, -0.350)                 # aircraft frame (Blender): x forward, y left
HL, HW = 0.100, 0.043                 # half length / width of the body
Z_TRAY, Z_LID, Z_TOP = 0.022, 0.104, 0.120
TILT = 20.0                           # toggle throw, degrees each way
ANT = (-0.027, 0.084)                 # y, z on the front face
LED = (-0.0105, 0.0945)
TOG = (0.0035, 0.078)
RC = (0.0285, 0.082)
# texture regions (u0, v0, u1, v1), v up
UV = dict(yellow=(0.80, 0.15, 0.82, 0.17), label=(0.0, 1 - 384 / 1024, 1.0, 1.0), front=(0.0, 1 - 640 / 1024, 1.0, 1 - 400 / 1024),
          strap=(0.0, 0.0, 0.5, 1 - 662 / 1024))


def _uv_fill(bm, rect):
    lay = bm.loops.layers.uv.verify()
    u, v = (rect[0] + rect[2]) / 2, (rect[1] + rect[3]) / 2
    for f in bm.faces:
        for l in f.loops:
            l[lay].uv = (u, v)
    return bm


def _prism(poly, z0, z1, bevel=0.0):
    """closed prism over a counter-clockwise (x, y) outline, optionally with a bevelled top edge"""
    bm = bmesh.new()
    cx, cy = sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)
    ex = max(abs(p[0] - cx) for p in poly); ey = max(abs(p[1] - cy) for p in poly)
    rings = [(z0, 0.0), (z1 - bevel, 0.0), (z1, bevel)] if bevel else [(z0, 0.0), (z1, 0.0)]
    vr = []
    for z, ins in rings:
        kx, ky = 1 - ins / ex, 1 - ins / ey
        vr.append([bm.verts.new((cx + (p[0] - cx) * kx, cy + (p[1] - cy) * ky, z)) for p in poly])
    n = len(poly)
    for a, b in zip(vr, vr[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(vr[-1])
    bm.faces.new(list(reversed(vr[0])))
    return bm


def _ring(poly_out, poly_in, x0, x1, uv):
    """band between two closed (y, z) outlines, x0..x1 (the strap); uv along the band"""
    bm = bmesh.new()
    lay = bm.loops.layers.uv.verify()
    n = len(poly_out)
    o0 = [bm.verts.new((x0, p[0], p[1])) for p in poly_out]; o1 = [bm.verts.new((x1, p[0], p[1])) for p in poly_out]
    i0 = [bm.verts.new((x0, p[0], p[1])) for p in poly_in]; i1 = [bm.verts.new((x1, p[0], p[1])) for p in poly_in]
    s = 0.0
    for k in range(n):
        j = (k + 1) % n
        d = math.dist(poly_out[k], poly_out[j]) * 6.0
        for q, vs in (((o0[k], o0[j], o1[j], o1[k]), (0, 0, 1, 1)), ((o0[k], i0[k], i0[j], o0[j]), None), ((o1[k], o1[j], i1[j], i1[k]), None)):
            f = bm.faces.new(q)
            for i, l in enumerate(f.loops):
                if vs:
                    t = s + (d if i in (1, 2) else 0.0)
                    l[lay].uv = (uv[0] + (t % 1.0 if d < 0.5 else i / 4) * (uv[2] - uv[0]) * 0.96, uv[1] + (uv[3] - uv[1]) * (0.02 + 0.96 * vs[i]))
                else:
                    l[lay].uv = (uv[0] + 0.02, uv[1] + 0.02)
        s = (s + d) % 1.0
        if s + d > 1.0:
            s = 0.0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def _curve(ctrl, n=40):
    """Catmull-Rom through the control points"""
    P = [ctrl[0] * 2 - ctrl[1]] + list(ctrl) + [ctrl[-1] * 2 - ctrl[-2]]
    out = []
    seg = len(ctrl) - 1
    for i in range(seg):
        p0, p1, p2, p3 = P[i:i + 4]
        for k in range(n // seg):
            t = k / (n // seg)
            out.append(0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(ctrl[-1])
    return out


def _tube(path, r, segs=12):
    bm = bmesh.new()
    rings = []
    up = Vector((0, 0, 1))
    for i, p in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = d.cross(up)
        side = side.normalized() if side.length > 1e-4 else Vector((0, 1, 0))
        nrm = side.cross(d)
        rings.append([bm.verts.new(p + (side * math.cos(2 * math.pi * k / segs) + nrm * math.sin(2 * math.pi * k / segs)) * r) for k in range(segs)])
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            bm.faces.new((a[k], b[k], b[(k + 1) % segs], a[(k + 1) % segs]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
    return bm


def _shift(bm, m):
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return bm


def build(H, lod, shell, off, full=True):
    """shell: the cabin shell mesh (aircraft frame), for the floor height and the side wall"""
    mat, box, cyl, join, obj = H["material"], H["bm_box"], H["bm_cyl"], H["join_bms"], H["mesh_object"]
    tree = BVHTree.FromPolygons([v.co.copy() for v in shell.vertices], [tuple(p.vertices) for p in shell.polygons])
    # floor: first surface met from above
    hit = tree.ray_cast(Vector((POS[0], POS[1], 0.25)), Vector((0, 0, -1)))[0]
    zf = hit.z if hit else 0.01
    org = Vector((POS[0], POS[1], zf)) + off
    T = Matrix.Translation(org)
    pre = "elt_" if full else "elt_ext_"
    elt = mat("ck_elt", (0.9, 0.55, 0.02), tex="da20_elt", rough=0.42)
    strap_m = mat("ck_elt_strap", (0.35, 0.35, 0.35), tex="da20_elt", rough=0.95)
    label_m = mat("ck_elt_label", (0.05, 0.05, 0.05), tex="da20_elt", rough=0.30)
    metal = mat("ck_elt_nickel", (0.74, 0.70, 0.60), rough=0.28, metal=0.9)
    dark = mat("ck_elt_black", (0.02, 0.02, 0.022), rough=0.6)
    alu = mat("ck_elt_plate", (0.55, 0.56, 0.58), rough=0.4, metal=0.8)
    rr = H["_rrect"]
    yel = lambda bm: _uv_fill(bm, UV["yellow"])

    # ---- tray, body, rails and lid
    parts = [_prism(rr(2 * HL + 0.028, 2 * HW + 0.028, 0.010), 0.002, Z_TRAY, 0.0015),
             _prism(rr(2 * HL - 0.004, 2 * HW - 0.004, 0.004), Z_TRAY, Z_LID),
             _prism(rr(2 * HL, 2 * HW, 0.004), Z_TRAY, Z_TRAY + 0.006)]
    if full:
        # rails and posts of the sides; the front keeps its upper part recessed for the connectors
        for sy in (1, -1):
            for z0, z1 in ((0.060, 0.067), (0.096, Z_LID)):
                parts.append(box((0, sy * (HW - 0.0010), (z0 + z1) / 2), (2 * HL - 0.006, 0.0036, z1 - z0)))
            for x in (HL - 0.004, 0.045, -0.052, -HL + 0.004):
                parts.append(box((x, sy * (HW - 0.0010), (Z_TRAY + Z_LID) / 2), (0.007, 0.0034, Z_LID - Z_TRAY)))
            parts.append(box((HL + 0.0005, sy * (HW - 0.003), (0.060 + Z_LID) / 2), (0.007, 0.006, Z_LID - 0.060)))
        parts.append(box((HL + 0.0005, 0, (Z_TRAY + 0.062) / 2), (0.007, 2 * HW - 0.001, 0.062 - Z_TRAY)))
    parts.append(_prism(rr(2 * HL + 0.010, 2 * HW + 0.004, 0.005), Z_LID, Z_TOP, 0.0015))
    body = obj(pre + "box", _shift(join([yel(b) for b in parts]), T), lod, [elt])

    # ---- strap around the box and tray, its free end stuck down on the left side
    x0, x1 = -0.050, 0.002
    t = 0.0022
    w_l, w_t = HW + 0.0025, HW + 0.0145
    inner = [(-w_t, 0.0006), (w_t, 0.0006), (w_t, Z_TRAY - 0.002), (w_l + 0.002, Z_TRAY + 0.010), (w_l, 0.060), (w_l, Z_TOP - 0.002), (w_l - 0.003, Z_TOP + 0.0004),
             (-w_l + 0.003, Z_TOP + 0.0004), (-w_l, Z_TOP - 0.002), (-w_l, 0.060), (-w_l - 0.002, Z_TRAY + 0.010), (-w_t, Z_TRAY - 0.002)]
    outer = [(p[0] + math.copysign(t, p[0]), p[1] + (t if p[1] > Z_TOP else 0.0)) for p in inner]
    obj(pre + "strap", _shift(_ring(outer, inner, x0, x1, UV["strap"]), T), lod, [strap_m])
    if full:
        # free end: a second layer over the top and down the left side, with a rounded tip
        bm = bmesh.new()
        lay = bm.loops.layers.uv.verify()
        path = [(-0.012, Z_TOP + t + 0.0006), (0.020, Z_TOP + t + 0.0014), (w_l - 0.004, Z_TOP + t + 0.0014), (w_l + t + 0.0012, Z_TOP - 0.002),
                (w_l + t + 0.0016, 0.095), (w_l + t + 0.0016, 0.075), (w_l + t + 0.0016, 0.060)]
        xm, hw = (x0 + x1) / 2 + 0.002, (x1 - x0) / 2 - 0.001
        rows = [[(xm - hw, *p), (xm + hw, *p)] for p in path]
        for k in range(1, 9):                       # rounded tip
            a = math.pi / 2 * k / 8
            rows.append([(xm - hw * math.cos(a), w_l + t + 0.0016, 0.060 - hw * 0.8 * math.sin(a)), (xm + hw * math.cos(a) + 1e-5, w_l + t + 0.0016, 0.060 - hw * 0.8 * math.sin(a))])
        s = 0.0
        prev = None
        r0, r1, r2, r3 = UV["strap"]
        for i, (pa, pb) in enumerate(rows):
            if i:
                s += math.dist(rows[i - 1][0][1:], pa[1:]) * 6.0
            cur = [bm.verts.new(pa), bm.verts.new(pb)]
            uvc = [(r0 + (0.02 + min(s, 0.95)) * (r2 - r0), r1 + (r3 - r1) * (0.5 + (q[0] - xm) / hw * 0.45)) for q in (pa, pb)]
            if prev:
                f = bm.faces.new((prev[0][0], prev[0][1], cur[1], cur[0]))
                for l, uv in zip(f.loops, (prev[1][0], prev[1][1], uvc[1], uvc[0])):
                    l[lay].uv = uv
            prev = (cur, uvc)
        ext = bmesh.ops.extrude_face_region(bm, geom=list(bm.faces))
        vs = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
        for v in vs:                                # thickness: inwards
            on_top = v.co.z > Z_TOP
            v.co += Vector((0, -0.0012 if v.co.y > w_l else 0.0, -0.0012 if on_top else 0.0))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        obj("elt_strap_end", _shift(bm, T), lod, [strap_m], two_sided=True)

    # ---- lid label (either side of the strap: one label under it, as on the real thing)
    def quad(corners, uv):
        """corners: lower left, lower right, upper right, upper left seen from outside"""
        bm = bmesh.new()
        lay = bm.loops.layers.uv.verify()
        f = bm.faces.new([bm.verts.new(p) for p in corners])
        for l, c in zip(f.loops, ((uv[0], uv[1]), (uv[2], uv[1]), (uv[2], uv[3]), (uv[0], uv[3]))):
            l[lay].uv = c
        return bm
    zl = Z_TOP + 0.0004
    ly = 0.0325
    # read from the pilot's side: the text runs aft, its arrow points to the nose
    obj(pre + "label", _shift(quad([(0.090, ly, zl), (-0.090, ly, zl), (-0.090, -ly, zl), (0.090, -ly, zl)], UV["label"]), T), lod, [label_m])

    # ---- baseplate under the tray
    bp = [_prism(rr(2 * HL + 0.060, 2 * HW + 0.022, 0.006), -0.0005, 0.0018)]
    for sx in (1, -1):
        for sy in (1, -1):
            bp.append(cyl(Vector((sx * (HL + 0.022), sy * (HW - 0.004), 0.0028)), (0, 0, 1), 0.0042, 0.0022, 14))
    obj(pre + "plate", _shift(join(bp), T), lod, [alu])

    # ---- antenna cable: from the plug, over the floor, into a grommet in the right side of the fuselage
    fx = HL - 0.002                                 # recessed front panel
    plug_end = Vector((fx + 0.050, ANT[0], ANT[1])) + Vector((POS[0], POS[1], zf))
    wx, wz = plug_end.x + 0.055, zf + 0.185
    loc, nor, _, _ = tree.ray_cast(Vector((wx, -0.20, wz)), Vector((0, -1, 0)))
    if loc is None:
        loc, nor = Vector((wx, -0.60, wz)), Vector((0, 1, 0))
    if nor.y < 0:
        nor = -nor
    ctrl = [plug_end - Vector((0.012, 0, 0)), plug_end + Vector((0.012, -0.001, 0.000)), plug_end + Vector((0.050, -0.030, 0.004)),
            loc + nor * 0.085 + Vector((0.012, 0, -0.050)), loc + nor * 0.030 + Vector((0, 0, -0.004)), loc - nor * 0.006]
    cable = [p + off for p in _curve(ctrl, 50)]
    obj(pre + "cable", _tube(cable, 0.0030 if full else 0.0016), lod, [dark])
    if not full:
        return None

    # grommet: doubler plate with rivets, black rubber ring
    q = Vector((0, 0, 1)).rotation_difference(nor)
    W = Matrix.Translation(loc + off) @ q.to_matrix().to_4x4()
    pl = [_prism(rr(0.044, 0.044, 0.006), 0.0002, 0.0020)]
    for a in (45, 135, 225, 315):
        pl.append(H["bm_sphere"](Vector((0.0225 * math.cos(math.radians(a)), 0.0225 * math.sin(math.radians(a)), 0.0020)), (0.0026, 0.0026, 0.0013), 10, 6))
    obj("elt_wall_plate", _shift(join(pl), W), lod, [alu])
    gr = [cyl(Vector((0, 0, 0.0030)), (0, 0, 1), 0.0095, 0.0030, 24), cyl(Vector((0, 0, 0.0055)), (0, 0, 1), 0.0082, 0.0024, 24, 0.0058),
          cyl(Vector((0, 0, 0.0105)), (0, 0, 1), 0.0052, 0.0080, 20, 0.0038)]
    obj("elt_grommet", _shift(join(gr), W), lod, [dark])

    # ---- front face: legends, antenna connector with the cable's plug, light, toggle, remote connector
    xf = HL + 0.0042
    obj("elt_front", _shift(quad([(xf, -0.042, 0.0405), (xf, 0.042, 0.0405), (xf, 0.042, 0.0600), (xf, -0.042, 0.0600)], UV["front"]), T), lod, [elt])
    X = (1, 0, 0)
    P = lambda x, yz: Vector((fx + x, yz[0], yz[1]))
    ny, blk = [], []
    ny.append(box((fx + 0.0010, ANT[0], ANT[1]), (0.0020, 0.0205, 0.0205)))                                   # flange
    for sy in (1, -1):
        for sz in (1, -1):
            ny.append(cyl(P(0.0024, (ANT[0] + sy * 0.0080, ANT[1] + sz * 0.0080)), X, 0.0016, 0.0012, 10))
    ny.append(cyl(P(0.0060, ANT), X, 0.0058, 0.0090, 20))                                                      # socket
    ny.append(cyl(P(0.0170, ANT), X, 0.0078, 0.0140, 24))                                                      # plug, knurled ring
    ny.append(cyl(P(0.0100, ANT), X, 0.0072, 0.0020, 24))
    ny.append(cyl(P(0.0270, ANT), X, 0.0055, 0.0070, 20))
    for k in range(16):
        a = 2 * math.pi * k / 16
        ny.append(box(P(0.0170, (ANT[0] + 0.0078 * math.cos(a), ANT[1] + 0.0078 * math.sin(a))), (0.0110, 0.0009, 0.0009)))
    blk.append(cyl(P(0.0400, ANT), X, 0.0050, 0.0200, 18, 0.0034))                                             # boot
    ny.append(cyl(P(0.0012, LED), X, 0.0044, 0.0024, 18))                                                      # light bezel
    ny.append(cyl(P(0.0016, TOG), X, 0.0062, 0.0032, 6))                                                       # toggle nut and bush
    ny.append(cyl(P(0.0050, TOG), X, 0.0039, 0.0060, 18))
    ny.append(cyl(P(0.0012, RC), X, 0.0140, 0.0024, 30))                                                       # remote connector
    ny.append(cyl(P(0.0050, RC), X, 0.0126, 0.0070, 30))
    for a in (45, 135, 225, 315):
        ny.append(cyl(P(0.0030, (RC[0] + 0.0131 * math.cos(math.radians(a)), RC[1] + 0.0131 * math.sin(math.radians(a)))), X, 0.0015, 0.0016, 8))
    blk.append(cyl(P(0.0087, RC), X, 0.0104, 0.0006, 28))
    pins = [(0.0, 0.0)] + [(0.0040 * math.cos(2 * math.pi * k / 5), 0.0040 * math.sin(2 * math.pi * k / 5)) for k in range(5)] + \
           [(0.0078 * math.cos(2 * math.pi * k / 10), 0.0078 * math.sin(2 * math.pi * k / 10)) for k in range(10)]
    for dy, dz in pins:
        ny.append(cyl(P(0.0094, (RC[0] + dy, RC[1] + dz)), X, 0.0007, 0.0012, 8))
    for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):                                                        # lid screws
        ny.append(cyl(Vector((sx * (HL - 0.001), sy * (HW - 0.0045), Z_TOP + 0.0004)), (0, 0, 1), 0.0024, 0.0010, 12))
    obj("elt_metal", _shift(join(ny), T), lod, [metal])
    obj("elt_black", _shift(join(blk), T), lod, [dark])
    sph = H["bm_sphere"]
    led_c = org + P(0.0030, LED)
    obj("elt_led_off", sph(led_c, (0.0036, 0.0030, 0.0030), 14, 8), lod, [mat("ck_elt_led_off", (0.30, 0.01, 0.01), rough=0.15)])
    lit = obj("elt_led_on", sph(led_c + Vector((0.0002, 0, 0)), (0.0039, 0.0033, 0.0033), 14, 8), lod,
              [mat("ck_elt_led_on", (1, 1, 1), tex="da20_lights", emissive=(1, 1, 1), emissive_value=3.0, rough=0.4)])
    lit.data.materials[0]["light_cell"] = 3               # red cell of da20_lights
    for l_ in (lit.data.uv_layers.active or lit.data.uv_layers.new(name="UVMap")).data:
        l_.uv = (3.5 / 8, 0.5)
    H["anim_visible"](lit, 261, "LED_ELT")
    # toggle: left ARM (towards the aircraft's right side), up OFF, right ON
    piv = org + P(0.0065, TOG)
    lev = obj("elt_toggle", _shift(join([cyl(Vector((0.0085, 0, 0)), X, 0.0016, 0.0170, 12, 0.0021), sph(Vector((0.0170, 0, 0)), (0.0030, 0.0027, 0.0027), 12, 8)]),
                                   Matrix.Translation(piv)), lod, [metal], origin=piv)
    ax = H["signed_axis"](piv, Vector((0, 0, 1)), piv + Vector((0.017, 0, 0)), Vector((0, 1, 0)))
    H["anim_rotate"](lev, 260, "elt_switch", ax, [(0.0, -TILT), (0.5, 0.0), (1.0, TILT)])
    H["connector"]("PNT_ELT_SWITCH", lod, org + P(0.012, (TOG[0], TOG[1] - 0.004)), (0.014, 0.020, 0.022))
    print("[N227] ELT on the baggage floor at %.3f, cable through the skin at (%.2f, %.2f, %.2f)" % (zf, loc.x, loc.y, loc.z))
    return body
