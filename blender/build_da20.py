"""
DA20-C1 Eclipse - procedural 3D model builder for DCS World
===========================================================

Builds the exterior model (DA20-C1.edm) and the clickable cockpit (Cockpit_DA20-C1.edm) to real
dimensions, with every animation argument and connector the mod's Lua / flight model expects, and
exports them with Eagle Dynamics' official Blender EDM exporter.

Requirements (on your PC):
  * Blender 4.2 or newer
  * ED "Blender EDM Exporter" add-on installed and enabled
    (github.com/EagleDynamics/Blender-EDM-Exporter)

Run it either way:
  A) Blender > Scripting tab > Open > build_da20.py > set MOD_DIR below (or leave None) > Run Script
  B) command line:
     blender --background --python build_da20.py -- --mod "C:/Users/<you>/Saved Games/DCS/Mods/aircraft/DA20-C1"

The script keeps this file's folder layout: cockpit_layout.json, texture_atlas.json and textures/ must sit
next to it. Output: <mod>/Shapes/DA20-C1.edm, <mod>/Cockpit/Shapes/Cockpit_DA20-C1.edm, plus .blend
copies in this folder so you can refine the meshes by hand and re-export.

Coordinates: DCS aircraft axes (x forward, y up, z right) are converted with D() to Blender
(X forward, Y left, Z up). Origin = mid-range CG.
"""
import bpy
import bmesh
import json
import math
import os
import sys
from mathutils import Vector, Matrix, Quaternion

MOD_DIR = None  # e.g. r"C:\Users\me\Saved Games\DCS\Mods\aircraft\DA20-C1" (None = ask via --mod or skip export)

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in dir() else os.getcwd()
if not os.path.exists(os.path.join(HERE, "cockpit_layout.json")):
    # when run from Blender's text editor __file__ may point into the .blend; try the text's own path
    for t in bpy.data.texts:
        if t.filepath and t.filepath.endswith("build_da20.py"):
            HERE = os.path.dirname(bpy.path.abspath(t.filepath))
LAYOUT = json.load(open(os.path.join(HERE, "cockpit_layout.json")))
ATLAS = json.load(open(os.path.join(HERE, "texture_atlas.json")))
TEXDIR = os.path.join(HERE, "textures")

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OPTS = {"mod": MOD_DIR, "preview": None, "no_export": False, "only": None}
i = 0
while i < len(argv):
    a = argv[i]
    if a == "--mod": OPTS["mod"] = argv[i + 1]; i += 1
    elif a == "--preview": OPTS["preview"] = argv[i + 1]; i += 1
    elif a == "--no-export": OPTS["no_export"] = True
    elif a == "--only": OPTS["only"] = argv[i + 1]; i += 1
    i += 1

EDM = hasattr(bpy.types.Object, "EDMProps")
EDM_MAT = None
if EDM:
    try:
        import importlib
        mm = importlib.import_module("materials.materials")
        md = importlib.import_module("materials.material_default")
        mg = importlib.import_module("materials.material_glass")
        EDM_MAT = (mm.build_material_descriptions(), md.DefaultMaterial, mg.GlassMaterial)
    except Exception as e:  # noqa
        print("[DA20] EDM material helpers not importable (%s) - falling back to Principled materials" % e)
print("[DA20] EDM exporter present:", EDM, " EDM materials:", EDM_MAT is not None)


# ====================================================================================== basics
def D(x, y, z):
    """DCS aircraft axes -> Blender"""
    return Vector((x, -z, y))


def Dv(v):
    return D(v[0], v[1], v[2])


def new_scene():
    """empty the current file without reloading it (safe when run from Blender's Text Editor)"""
    for store in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.actions, bpy.data.collections,
                  bpy.data.cameras, bpy.data.lights, bpy.data.worlds, bpy.data.images):
        for item in list(store):
            store.remove(item)
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 0, 200
    sc.frame_current = 100     # arg value 0 = rest pose
    root = bpy.data.collections.new("Export")
    sc.collection.children.link(root)
    return sc, root


def collection(name, parent):
    c = bpy.data.collections.new(name)
    parent.children.link(c)
    return c


IMAGES = {}


def image(name):
    if name not in IMAGES:
        p = os.path.join(TEXDIR, name + ".png")
        IMAGES[name] = bpy.data.images.load(p, check_existing=True)
    return IMAGES[name]


MATS = {}


def glass_normal_fix(real):
    """ED's exporter calls the normal map input of its glass "Normal/Scratches (Non-Color)" but looks for "Normal (Non-Color)" when it
    writes the model, and so leaves the map out. While this script runs, the search finds it under either name."""
    for mod in list(sys.modules.values()):
        find = getattr(mod, "search_in_socket", None)
        if find is None or getattr(find, "da20", False):
            continue

        def search(node_group, name, type_, find=find):
            r = find(node_group, name, type_)
            if r is None and str(getattr(name, "value", name)) == "Normal (Non-Color)":
                r = next((s_ for s_ in node_group.inputs if s_.name == real), None)
            return r
        search.da20 = True
        mod.search_in_socket = search


def material(name, rgb=(0.8, 0.8, 0.8), tex=None, blend="OPAQUE", emissive=None, emissive_value=0.0, rough=0.5, metal=0.0,
             alpha=1.0, glass=None, nm=None):
    """glass = None | 'GLASS_COCKPIT' | 'GLASS_INSTRUMENTAL' (uses ED's glass shader when the exporter is present)"""
    if name in MATS:
        return MATS[name]
    # ED's exporter drops the base block of a pure-black colour material (and then refuses the mesh),
    # so never use exactly (0, 0, 0)
    rgb = tuple(max(float(c), 0.004) for c in rgb)
    m = bpy.data.materials.new(name)
    m.diffuse_color = (rgb[0], rgb[1], rgb[2], 0.35 if glass or tex == "da20_prop_disc" else 1.0)   # viewport colour
    if bpy.app.version < (5, 0, 0):
        m.use_nodes = True          # always on (and deprecated) from Blender 5.0
    elif m.node_tree is None:
        m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    img = None
    if tex:
        img = nt.nodes.new("ShaderNodeTexImage")
        img.image = image(tex)
        img.interpolation = "Linear"
    done = False
    if EDM_MAT:
        try:
            descs, DefMat, GlassMat = EDM_MAT
            if glass:
                # ED glass: 'Glass Color' filters the light passing through; 'Diffuse Color (Dirt)' is a dirt layer
                # whose opacity DCS takes from the texture alpha. Without a texture that layer is an opaque colour
                # (this made the first canopy solid white), so a near-transparent texture is always linked.
                node = nt.nodes.new(GlassMat.node_group_name)
                node.post_init(descs[GlassMat.name])
                node.inputs["Glass Color (Color Filter)"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
                if img:
                    nt.links.new(img.outputs["Color"], node.inputs["Diffuse Color (Dirt)"])
                    nt.links.new(img.outputs["Alpha"], node.inputs["Diffuse Alpha*"])
                else:
                    node.inputs["Diffuse Alpha*"].default_value = 0.02
                if nm:
                    ni = nt.nodes.new("ShaderNodeTexImage")
                    ni.image = image(nm)
                    k_ = next((k_ for k_ in node.inputs if k_.name.startswith("Normal") and "Encoding" not in k_.name), None)
                    if k_:
                        nt.links.new(ni.outputs["Color"], k_)
                        glass_normal_fix(k_.name)
                    else:
                        print("[DA20] WARNING: the exporter's glass has no normal map input")
                node.glass_transparency = "ALPHA_BLENDING"
                node.glass_type = glass
            else:
                node = nt.nodes.new(DefMat.node_group_name)
                node.post_init(descs[DefMat.name])
                node.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
                node.inputs["RoughMet (Non-Color)"].default_value = (1.0, rough, metal, 1.0)
                if img:
                    nt.links.new(img.outputs["Color"], node.inputs["Base Color"])
                    if blend != "OPAQUE":
                        nt.links.new(img.outputs["Alpha"], node.inputs["Base Alpha*"])
                elif blend != "OPAQUE":
                    node.inputs["Base Alpha*"].default_value = alpha
                if blend != "OPAQUE":
                    node.transparency = blend
                if emissive:
                    if img:
                        nt.links.new(img.outputs["Color"], node.inputs["Emissive"])
                    else:
                        node.inputs["Emissive"].default_value = (emissive[0], emissive[1], emissive[2], 1.0)
                    node.inputs["Emissive Value"].default_value = emissive_value
            for o in node.outputs:
                if o.type == "SHADER":
                    nt.links.new(o, out.inputs["Surface"])
                    break
            done = True
        except Exception as e:
            print("[DA20] EDM material %s failed (%s), using Principled" % (name, e))
            nt.nodes.clear()
            out = nt.nodes.new("ShaderNodeOutputMaterial")
            if tex:
                img = nt.nodes.new("ShaderNodeTexImage"); img.image = image(tex)
    if not done:
        p = nt.nodes.new("ShaderNodeBsdfPrincipled")
        p.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
        p.inputs["Roughness"].default_value = rough
        p.inputs["Metallic"].default_value = metal
        if img:
            nt.links.new(img.outputs["Color"], p.inputs["Base Color"])
            if blend != "OPAQUE":
                nt.links.new(img.outputs["Alpha"], p.inputs["Alpha"])
        elif blend != "OPAQUE":
            p.inputs["Alpha"].default_value = alpha
        if emissive:
            key = "Emission Color" if "Emission Color" in p.inputs else "Emission"
            p.inputs[key].default_value = (emissive[0], emissive[1], emissive[2], 1.0)
            p.inputs["Emission Strength"].default_value = max(emissive_value, 1.0)
        nt.links.new(p.outputs["BSDF"], out.inputs["Surface"])
        if blend != "OPAQUE":
            try:
                m.blend_method = "BLEND"
            except Exception:
                pass
    MATS[name] = m
    return m


def add_glow(m, value):
    """let a textured material's own texture shine as well (strength animated later)"""
    if not EDM_MAT or m.node_tree is None:
        return
    nt = m.node_tree
    tex = [n for n in nt.nodes if n.type == "TEX_IMAGE"]
    for nd in nt.nodes:
        if "Emissive Value" in nd.inputs and tex:
            nt.links.new(tex[0].outputs["Color"], nd.inputs["Emissive"])
            nd.inputs["Emissive Value"].default_value = value


def mesh_object(name, bm, coll, mats=None, origin=None, parent=None, two_sided=False):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    for m in (mats or []):
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    if origin is not None:
        # move mesh so that the object origin sits at the pivot (keeps rotation/scale identity)
        me.transform(Matrix.Translation(-origin))
        ob.location = origin
    if parent is not None:
        attach(ob, parent)
    if two_sided and EDM:
        ob.EDMProps.TWO_SIDED = True
    return ob


def empty(name, coll, loc=(0, 0, 0), parent=None, kind="PLAIN_AXES", size=0.05):
    ob = bpy.data.objects.new(name, None)
    ob.empty_display_type = kind
    ob.empty_display_size = size
    coll.objects.link(ob)
    ob.location = loc
    if parent is not None:
        attach(ob, parent)
    return ob


def rest_location(ob):
    """world position of an object's origin in the rest pose (all rest rotations are identity, scale 1)"""
    p = Vector((0, 0, 0))
    while ob is not None:
        p += ob.location
        ob = ob.parent
    return p


def attach(ob, parent):
    """parent without a parent-inverse matrix (clean hierarchy for the EDM exporter); keeps the world position"""
    world = ob.location.copy()
    ob.parent = parent
    ob.matrix_parent_inverse = Matrix.Identity(4)
    ob.location = world - rest_location(parent)


def connector(name, coll, loc, half=(0.01, 0.01, 0.01), rot=None, parent=None):
    ob = empty(name, coll, loc, parent, kind="CUBE", size=1.0)
    ob.scale = half
    if rot is not None:
        ob.rotation_mode = "QUATERNION"
        ob.rotation_quaternion = rot
    if EDM:
        ob.EDMProps.SPECIAL_TYPE = "CONNECTOR"
    return ob


def set_type(ob, t):
    if EDM:
        ob.EDMProps.SPECIAL_TYPE = t


# ---------------------------------------------------------------------------------- animation
def frame_of(arg_value):
    return 100.0 + 100.0 * arg_value


def name_action(ob, arg, label):
    if ob.animation_data and ob.animation_data.action:
        ob.animation_data.action.name = "%d_%s" % (arg, label)
        try:
            ob.animation_data.action.use_fake_user = True
        except Exception:
            pass


def anim_rotate(ob, arg, label, axis, keys):
    """keys: list of (arg_value, angle_deg) - rotation about a Blender-space axis through the object origin"""
    ob.rotation_mode = "QUATERNION"
    ax = Vector(axis).normalized()
    # quaternion keys are interpolated the short way round, so a sweep of more than 180 deg between two keys turns
    # backwards (this made the tachometer and EGT needles point the wrong way): add keys so no step exceeds 45 deg
    fine = [keys[0]]
    for (a0, d0), (a1, d1) in zip(keys, keys[1:]):
        n = max(1, int(math.ceil(abs(d1 - d0) / 45.0)))
        for k in range(1, n + 1):
            fine.append((a0 + (a1 - a0) * k / n, d0 + (d1 - d0) * k / n))
    keys = fine
    for a, deg in keys:
        ob.rotation_quaternion = Quaternion(ax, math.radians(deg))
        ob.keyframe_insert("rotation_quaternion", frame=frame_of(a))
    ob.rotation_quaternion = Quaternion((1, 0, 0, 0))
    name_action(ob, arg, label)


def anim_rotate_full(ob, arg, label, axis, cw=1.0, steps=8, a0=0.0, a1=1.0):
    keys = [(a0 + (a1 - a0) * k / steps, cw * 360.0 * k / steps) for k in range(steps + 1)]
    anim_rotate(ob, arg, label, axis, keys)


def anim_translate(ob, arg, label, keys):
    """keys: list of (arg_value, Vector offset in parent space)"""
    base = ob.location.copy()
    for a, off in keys:
        ob.location = base + Vector(off)
        ob.keyframe_insert("location", frame=frame_of(a))
    ob.location = base
    name_action(ob, arg, label)


LIGHT_BAY = (4.30, 4.74, 0.06)          # left wing span stations of the landing / taxi light bay, cover depth (chord)


def lamp_light(name, coll, loc, direction, arg, kind, watts, cone_deg, colour, distance, linear=False):
    """Blender light exported as an EDM light; its power is animated by the draw argument (0 = off, 1 = on; linear = dimmable)"""
    ld = bpy.data.lights.new(name, type=kind)
    ld.color = colour
    # Blender 5 gives new lights an emission node tree; ED's exporter then reads the node's RGBA colour (4 values) and
    # fails building its 3-component colour property. Without a node tree it uses the plain light colour (RGB).
    try:
        ld.use_nodes = False
    except Exception:
        pass
    try:
        if ld.node_tree is not None:
            ld.node_tree.nodes.clear()
    except Exception:
        pass
    if kind == "SPOT":
        ld.spot_size = math.radians(cone_deg)
        ld.spot_blend = 0.6
    try:
        ld.use_custom_distance = True
        ld.cutoff_distance = distance
    except Exception:
        pass
    ob = bpy.data.objects.new(name, ld)
    coll.objects.link(ob)
    ob.location = loc
    if direction is not None:
        ob.rotation_mode = "QUATERNION"
        ob.rotation_quaternion = Vector(direction).normalized().to_track_quat("-Z", "Y")
    for a, v in (((0.0, 0.0), (1.0, watts)) if linear else ((0.0, 0.0), (0.49, 0.0), (0.51, watts), (1.0, watts))):
        ld.energy = v
        ld.keyframe_insert("energy", frame=frame_of(a))
    if ld.animation_data and ld.animation_data.action:
        ld.animation_data.action.name = "%d_%s" % (arg, name)
    ld.energy = 0.0
    if EDM:
        try:
            ob.EDMProps.LIGHT_POWER_ARG = arg
        except Exception as e:
            print("[DA20] light %s: %s" % (name, e))
    return ob


def anim_visible(ob, arg, label, on_above=0.5, invert=False):
    if not EDM:
        ob.hide_render = (0.0 > on_above) == invert    # preview renders show the arg = 0 state
        return
    for a in (0.0, on_above - 0.01, on_above + 0.01, 1.0):
        v = (a > on_above)
        if invert:
            v = not v
        ob.VISIBLE = v
        ob.keyframe_insert("VISIBLE", frame=frame_of(a))
    ob.VISIBLE = True
    name_action(ob, arg, label)


def signed_axis(pivot, axis, probe, want_dir):
    """choose the rotation sign so that a small positive rotation moves 'probe' toward want_dir"""
    ax = Vector(axis).normalized()
    r = Vector(probe) - Vector(pivot)
    moved = Quaternion(ax, math.radians(5)) @ r - r
    return ax if moved.dot(Vector(want_dir)) > 0 else -ax


# ---------------------------------------------------------------------------------- geometry helpers
def bm_loft(rings, cap_start=True, cap_end=True, mat_fn=None):
    """rings: list of lists of Vector (same count). Returns bmesh."""
    bm = bmesh.new()
    vr = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for i in range(len(vr) - 1):
        for j in range(n):
            a, b = vr[i][j], vr[i][(j + 1) % n]
            c, d = vr[i + 1][(j + 1) % n], vr[i + 1][j]
            try:
                f = bm.faces.new((a, b, c, d))
                if mat_fn:
                    f.material_index = mat_fn(i, j, f)
            except ValueError:
                pass
    if cap_start:
        try: bm.faces.new(list(reversed(vr[0])))
        except ValueError: pass
    if cap_end:
        try: bm.faces.new(vr[-1])
        except ValueError: pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bm_box(center, size, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    m = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    if rot is not None:
        m = rot.to_matrix().to_4x4() @ m
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(center)) @ m, verts=bm.verts)
    return bm


def bm_cyl(center, axis, radius, length, segs=24, r2=None):
    bm = bmesh.new()
    r2 = radius if r2 is None else r2
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=radius, radius2=r2, depth=length)
    q = Vector((0, 0, 1)).rotation_difference(Vector(axis).normalized())
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(center)) @ q.to_matrix().to_4x4(), verts=bm.verts)
    return bm


def bm_sphere(center, radii, segs=24, rings=12):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(center)) @ Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0)), verts=bm.verts)
    return bm


def bm_quad(corners, uv=None):
    """corners: 4 Vectors (counter-clockwise seen from the front); uv: (u0, v0, u1, v1)"""
    bm = bmesh.new()
    vs = [bm.verts.new(c) for c in corners]
    f = bm.faces.new(vs)
    if uv:
        lay = bm.loops.layers.uv.new("UVMap")
        u0, v0, u1, v1 = uv
        for loop, (u, v) in zip(f.loops, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]):
            loop[lay].uv = (u, v)
    return bm


def bm_disc(center, normal, up, radius, segs=40, uv=None):
    """flat disc facing 'normal'; uv maps the disc onto the rectangle uv=(u0,v0,u1,v1); 'up' = image top direction"""
    bm = bmesh.new()
    n = Vector(normal).normalized()
    upv = (Vector(up) - n * Vector(up).dot(n)).normalized()
    right = upv.cross(n)
    vs = []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        vs.append(bm.verts.new(Vector(center) + right * (radius * math.cos(a)) + upv * (radius * math.sin(a))))
    f = bm.faces.new(vs)
    if uv:
        lay = bm.loops.layers.uv.new("UVMap")
        u0, v0, u1, v1 = uv
        for loop, k in zip(f.loops, range(segs)):
            a = 2 * math.pi * k / segs
            loop[lay].uv = (u0 + (u1 - u0) * (0.5 + 0.5 * math.cos(a)), v0 + (v1 - v0) * (0.5 + 0.5 * math.sin(a)))
    return bm


def bm_ring(center, normal, r_in, r_out, segs=40):
    """flat annulus facing 'normal'"""
    bm = bmesh.new()
    n = Vector(normal).normalized()
    a = n.orthogonal().normalized()
    b = n.cross(a)
    vi, vo = [], []
    for k in range(segs):
        t = 2 * math.pi * k / segs
        d = a * math.cos(t) + b * math.sin(t)
        vi.append(bm.verts.new(Vector(center) + d * r_in))
        vo.append(bm.verts.new(Vector(center) + d * r_out))
    for k in range(segs):
        k2 = (k + 1) % segs
        f = bm.faces.new((vi[k], vo[k], vo[k2], vi[k2]))
        if f.normal.dot(n) < 0:
            f.normal_flip()
    return bm


def join_bms(bms):
    out = bmesh.new()
    for b in bms:
        me = bpy.data.meshes.new("_tmp")
        b.to_mesh(me)
        b.free()
        out.from_mesh(me)
        bpy.data.meshes.remove(me)
    return out


# ---------------------------------------------------------------------------------- airfoils
def airfoil(t=0.15, camber=0.04, p=0.4, n=24):
    """NACA 4-digit style section, returns list of (x, y) around the contour starting at TE, upper first"""
    pts_u, pts_l = [], []
    for k in range(n + 1):
        beta = math.pi * k / n
        x = 0.5 * (1 - math.cos(beta))
        yt = 5 * t * (0.2969 * math.sqrt(x) - 0.1260 * x - 0.3516 * x ** 2 + 0.2843 * x ** 3 - 0.1036 * x ** 4)
        if camber > 0:
            if x < p:
                yc = camber / p ** 2 * (2 * p * x - x * x); dy = 2 * camber / p ** 2 * (p - x)
            else:
                yc = camber / (1 - p) ** 2 * ((1 - 2 * p) + 2 * p * x - x * x); dy = 2 * camber / (1 - p) ** 2 * (p - x)
        else:
            yc, dy = 0.0, 0.0
        th = math.atan(dy)
        pts_u.append((x - yt * math.sin(th), yc + yt * math.cos(th)))
        pts_l.append((x + yt * math.sin(th), yc - yt * math.cos(th)))
    upper = list(reversed(pts_u))        # TE -> LE
    lower = pts_l[1:]                    # LE -> TE
    return upper + lower


def section_part(foil, c0, c1):
    """keep only points with chord station in [c0, c1]; closes the cut with a straight edge"""
    up = [p for p in foil[:len(foil) // 2 + 1] if c0 - 1e-6 <= p[0] <= c1 + 1e-6]
    lo = [p for p in foil[len(foil) // 2:] if c0 - 1e-6 <= p[0] <= c1 + 1e-6]
    def interp(side, x):
        s = sorted(side, key=lambda q: q[0])
        for a, b in zip(s, s[1:]):
            if a[0] <= x <= b[0]:
                t = (x - a[0]) / max(1e-9, b[0] - a[0])
                return (x, a[1] + (b[1] - a[1]) * t)
        return min(s, key=lambda q: abs(q[0] - x))
    full_up = foil[:len(foil) // 2 + 1]
    full_lo = foil[len(foil) // 2:]
    res = []
    if c1 < 1.0:
        res.append(interp(full_up, c1))
    res += [p for p in up if p[0] < c1 - 1e-6 or c1 >= 1.0]
    if c0 > 0.0:
        res = [p for p in res if p[0] > c0 + 1e-6]
        res.append(interp(full_up, c0)); res.append(interp(full_lo, c0))
        res += [p for p in lo if p[0] > c0 + 1e-6 and (p[0] < c1 - 1e-6 or c1 >= 1.0)]
    else:
        res += [p for p in lo if p[0] < c1 - 1e-6 or c1 >= 1.0]
    if c1 < 1.0:
        res.append(interp(full_lo, c1))
    return res


def surface_loft(stations, foil_pts, mat_fn=None):
    """stations: list of dict(le=Vector DCS, chord, twist_deg, span_dir=Vector DCS, normal=Vector DCS, c0, c1)
    builds a lofted lifting surface piece (chord fraction c0..c1) in Blender space"""
    rings = []
    for st in stations:
        pts = section_part(foil_pts, st.get("c0", 0.0), st.get("c1", 1.0))
        rings.append(pts)
    n = min(len(r) for r in rings)
    rings = [r[:n] if len(r) == n else resample(r, n) for r in rings]
    out = []
    for st, r in zip(stations, rings):
        tw = math.radians(st.get("twist", 0.0))
        nrm = Vector(st["normal"]).normalized()
        fwd = Vector((1, 0, 0))
        ring = []
        for (x, y) in r:
            # chord along -x (aft) from the LE, thickness along the surface normal, twist about the span axis
            dx, dy = -x * st["chord"], y * st["chord"]
            cx = dx * math.cos(tw) - dy * math.sin(tw)
            cy = dx * math.sin(tw) + dy * math.cos(tw)
            p = Vector(st["le"]) + fwd * cx + nrm * cy
            if st.get("conform"):
                # root rib sits just inside the fuselage skin, following its contour (no wing inside the cabin)
                p.z = math.copysign(max(0.05, surf_z(p.x, p.y) - 0.006), p.z if p.z != 0 else st["conform"])
            ring.append(D(p.x, p.y, p.z))
        out.append(ring)
    return bm_loft(out, True, True, mat_fn)


def resample(pts, n):
    import bisect
    L = [0.0]
    for a, b in zip(pts, pts[1:]):
        L.append(L[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    out = []
    for k in range(n):
        s = L[-1] * k / (n - 1)
        i = min(max(bisect.bisect_left(L, s), 1), len(pts) - 1)
        t = (s - L[i - 1]) / max(1e-9, L[i] - L[i - 1])
        out.append((pts[i - 1][0] + (pts[i][0] - pts[i - 1][0]) * t, pts[i - 1][1] + (pts[i][1] - pts[i - 1][1]) * t))
    return out


# ====================================================================================== FUSELAGE SURFACE
# Outer mould line traced from a DA20 three-view drawing (side, top, front views and sections A-E), scaled to the
# DA20-C1 (span 10.87 m, height 2.18 m, length 7.16 m) and anchored on the flight model's main-wheel axle.
# Every station is a super-ellipse: top / bottom / half width / height of the widest line / upper and lower exponents.
# The canopy opening (windshield + tip-up canopy) is cut out of the same surface, so glass and skin meet exactly,
# and the cockpit model re-uses the surface (inset) for its walls and glass.
import bisect


def _pchip(pts):
    """monotone cubic through (x, value) points (any order); constant outside the range"""
    pts = sorted(pts)
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    n = len(xs)
    h = [xs[i + 1] - xs[i] for i in range(n - 1)]
    d = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [0.0] * n
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, n - 1):
        if d[i - 1] * d[i] <= 0.0:
            m[i] = 0.0
        else:
            w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])

    def f(x):
        if x <= xs[0]:
            return ys[0]
        if x >= xs[-1]:
            return ys[-1]
        i = min(bisect.bisect_right(xs, x) - 1, n - 2)
        t = (x - xs[i]) / h[i]
        t2, t3 = t * t, t * t * t
        return ((2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * h[i] * m[i] + (-2 * t3 + 3 * t2) * ys[i + 1]
                + (t3 - t2) * h[i] * m[i + 1])
    return f


# DCS axes (x forward, y up), metres from the reference CG. Ground (static) at y = -0.985.
# canopy: raked windshield rising almost straight, then a nearly flat top over the seats (side photo of a DA20-C1)
FUS_TOP = [(1.93, 0.290), (1.85, 0.300), (1.70, 0.318), (1.50, 0.343), (1.25, 0.372), (1.00, 0.389), (0.896, 0.426),
           (0.688, 0.522), (0.480, 0.614), (0.355, 0.667), (0.230, 0.704), (0.106, 0.725), (-0.030, 0.733), (-0.144, 0.732),
           (-0.310, 0.722), (-0.477, 0.700), (-0.62, 0.690), (-0.80, 0.665), (-0.976, 0.625), (-1.12, 0.552),
           (-1.267, 0.488), (-1.517, 0.430), (-1.891, 0.330), (-2.515, 0.272), (-3.139, 0.228), (-3.660, 0.207),
           (-4.10, 0.180), (-4.39, 0.160)]
FUS_BOT = [(1.93, 0.000), (1.85, -0.100), (1.73, -0.183), (1.52, -0.300), (1.32, -0.350), (1.145, -0.372), (1.00, -0.378),
           (0.50, -0.380), (-0.30, -0.380), (-0.65, -0.368), (-0.97, -0.318), (-1.267, -0.215), (-1.60, -0.165),
           (-2.265, -0.127), (-3.514, -0.053), (-4.10, -0.020), (-4.39, 0.000)]
FUS_HW = [(1.93, 0.235), (1.85, 0.300), (1.73, 0.360), (1.52, 0.440), (1.32, 0.495), (1.00, 0.550), (0.70, 0.585),
          (0.30, 0.600), (-0.40, 0.600), (-0.70, 0.575), (-0.95, 0.490), (-1.15, 0.370), (-1.42, 0.275), (-1.80, 0.244),
          (-2.42, 0.185), (-3.05, 0.140), (-3.67, 0.104), (-4.00, 0.082), (-4.39, 0.058)]
FUS_YMW = [(1.93, 0.13), (1.85, 0.10), (1.73, 0.06), (1.52, 0.03), (1.32, 0.01), (1.00, 0.0), (0.50, 0.03), (0.0, 0.05),
           (-0.50, 0.06), (-0.90, 0.07), (-1.30, 0.10), (-1.80, 0.095), (-2.5, 0.085), (-3.5, 0.08), (-4.39, 0.08)]
FUS_NT = [(1.93, 2.2), (1.60, 2.6), (1.20, 3.3), (0.95, 3.8), (0.60, 3.8), (0.25, 3.5), (-0.40, 3.1), (-0.90, 2.6),
          (-1.30, 2.3), (-2.0, 2.1), (-4.39, 2.0)]
FUS_NB = [(1.93, 2.2), (1.60, 2.4), (1.20, 2.7), (0.50, 2.9), (-0.50, 2.9), (-1.00, 2.5), (-1.50, 2.2), (-4.39, 2.0)]
F_TOP, F_BOT, F_HW, F_YMW, F_NT, F_NB = (_pchip(p) for p in (FUS_TOP, FUS_BOT, FUS_HW, FUS_YMW, FUS_NT, FUS_NB))

# canopy opening: glass lower edge (sill), windshield base (front edge) and canopy rear frame
F_SILL = _pchip([(0.70, 0.135), (0.40, 0.125), (0.10, 0.150), (-0.10, 0.185), (-0.25, 0.270), (-0.35, 0.335), (-0.415, 0.358)])
X_F0, X_F1, X_R0, X_R1 = 0.70, 1.00, -0.415, -0.477
X_SPLIT = 0.20            # windshield / canopy joint = canopy front bow; the canopy hinges at its lower ends
K_L, K_U = 16, 18         # ring vertices per side: bottom centre -> sill, sill -> top centre
NC = K_L + K_U
STATIONS = ([1.93, 1.90, 1.85, 1.79, 1.73, 1.65, 1.56, 1.46, 1.36, 1.26, 1.17, 1.09, 1.03]
            + [round(1.01 - 0.012 * k, 4) for k in range(27)]
            + [0.67, 0.63, 0.58, 0.52, 0.46, 0.40, 0.34, 0.28, 0.225, 0.20, 0.175, 0.13, 0.07, 0.01, -0.05, -0.11, -0.17,
               -0.23, -0.29, -0.34, -0.38]
            + [round(-0.405 - 0.01 * k, 4) for k in range(10)]
            + [-0.53, -0.58, -0.65, -0.73, -0.81, -0.89, -0.97, -1.05, -1.13, -1.21, -1.29, -1.38, -1.48, -1.60, -1.74,
               -1.90, -2.08, -2.28, -2.52, -2.78, -3.04, -3.30, -3.56, -3.82, -4.06, -4.25, -4.39])
I_SPLIT = STATIONS.index(X_SPLIT)
# the DA20 bubble canopy is one piece and opens forward: it hinges at the lower ends of its rear frame
CANOPY_HINGE = (X_R1, 0.36)
CANOPY_OPEN_DEG = 42.0


def x_front(tau):
    return X_F0 + (X_F1 - X_F0) * (1.0 - (1.0 - tau) ** 1.6)


def x_rear(tau):
    return X_R0 + (X_R1 - X_R0) * tau


def fsec(x, inset=0.0):
    t = F_TOP(x) - inset
    b = F_BOT(x) + inset
    w = max(F_HW(x) - inset, 0.004)
    m = min(max(F_YMW(x), b + 0.01), t - 0.01)
    return (t, b, w, m, F_NT(x), F_NB(x))


def sec_pt(sec, th):
    t, b, w, m, nt, nb = sec
    c, s = math.cos(th), math.sin(th)
    n = nt if s >= 0 else nb
    z = w * abs(c) ** (2.0 / n)
    y = m + ((t - m) if s >= 0 else (m - b)) * math.copysign(abs(s) ** (2.0 / n), s)
    return (y, z)


def sec_halfwidth(sec, y):
    t, b, w, m, nt, nb = sec
    if y >= m:
        v, n = min(1.0, (y - m) / max(1e-6, t - m)), nt
    else:
        v, n = min(1.0, (m - y) / max(1e-6, m - b)), nb
    return w * max(0.0, 1.0 - v ** n) ** (1.0 / n)


def sec_y_upper(sec, z):
    t, b, w, m, nt, nb = sec
    u = min(1.0, abs(z) / w)
    return m + (t - m) * max(0.0, 1.0 - u ** nt) ** (1.0 / nt)


def surf_z(x, y, inset=0.0):
    """half width of the (inset) surface at station x and height y"""
    return sec_halfwidth(fsec(x, inset), y)


def sill_y(x):
    if X_R0 <= x <= X_F0:
        return F_SILL(x)
    t, b, w, m = fsec(x)[:4]
    if x > X_F0:
        s0 = fsec(X_F0)
        f0 = (F_SILL(X_F0) - s0[3]) / (s0[0] - s0[3])
        k = min(1.0, (x - X_F0) / 0.5)
        k = k * k * (3 - 2 * k)
        f = f0 + (0.45 - f0) * k
    else:
        s0 = fsec(X_R0)
        f = (F_SILL(X_R0) - s0[3]) / (s0[0] - s0[3])
    return m + f * (t - m)


def _resample_arc(pts, n):
    L = [0.0]
    for a, b in zip(pts, pts[1:]):
        L.append(L[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    out = []
    for k in range(n + 1):
        s = L[-1] * k / n
        i = min(max(bisect.bisect_left(L, s), 1), len(pts) - 1)
        f = (s - L[i - 1]) / max(1e-12, L[i] - L[i - 1])
        out.append((pts[i - 1][0] + (pts[i][0] - pts[i - 1][0]) * f, pts[i - 1][1] + (pts[i][1] - pts[i - 1][1]) * f))
    return out


_RING_CACHE = {}


def fring(x, inset=0.0):
    """right half ring at station x: NC + 1 points (y, z), bottom centre -> sill (index K_L) -> top centre"""
    key = (round(x, 6), round(inset, 6))
    if key in _RING_CACHE:
        return _RING_CACHE[key]
    sec = fsec(x, inset)
    t, b, w, m = sec[:4]
    ys = min(max(sill_y(x), m + 0.002), t - 0.002)
    ths = math.asin(min(1.0, ((ys - m) / (t - m)) ** (sec[4] / 2.0)))
    lo = [sec_pt(sec, -math.pi / 2 + (ths + math.pi / 2) * k / 160) for k in range(161)]
    up = [sec_pt(sec, ths + (math.pi / 2 - ths) * k / 160) for k in range(161)]
    r = _resample_arc(lo, K_L) + _resample_arc(up, K_U)[1:]
    r[0] = (r[0][0], 0.0)
    r[-1] = (r[-1][0], 0.0)
    _RING_CACHE[key] = r
    return r


def _edge_indices():
    iF, iR = [], []
    for j in range(K_U + 1):
        tau = j / K_U
        iF.append(min(range(len(STATIONS)), key=lambda i: abs(STATIONS[i] - x_front(tau))))
        iR.append(min(range(len(STATIONS)), key=lambda i: abs(STATIONS[i] - x_rear(tau))))
    return iF, iR


EDGE_F, EDGE_R = _edge_indices()


def on_opening_edge(i, c):
    if c == K_L and EDGE_F[0] <= i <= EDGE_R[0]:
        return True
    if c >= K_L:
        j = c - K_L
        return i == EDGE_F[j] or i == EDGE_R[j]
    return False


def opening_blend(i, c, width=0.08):
    """0 on the canopy opening edge rising smoothly to 1 at 'width' metres from it (insets of the cabin surfaces)"""
    if on_opening_edge(i, c):
        return 0.0
    x = STATIONS[i]
    d = 1.0
    if c >= K_L:
        j = c - K_L
        d = min(abs(x - x_front(j / K_U)), abs(x - x_rear(j / K_U)))
    elif X_R0 <= x <= X_F0:
        d = (K_L - c) * 0.025
    t = min(1.0, d / width)
    return t * t * (3 - 2 * t)


def fus_point(i, c, inset=0.0):
    """DCS (x, y, z >= 0) of grid vertex (station i, column c) on the right side, edge vertices snapped onto the opening"""
    x = STATIONS[i]
    if c >= K_L:
        j = c - K_L
        if i == EDGE_F[j]:
            x = x_front(j / K_U)
        elif i == EDGE_R[j]:
            x = x_rear(j / K_U)
    y, z = fring(x, inset)[c]
    return (x, y, z)


def fus_faces():
    """(kind, [(i, c), ...]) for the right side, wound outward. kind: 'skin', or ('ws'|'can', frame_bool) for glass"""
    N = len(STATIONS)
    out = []

    def glass(i, j, rear_band=False):
        grp = "ws" if i < I_SPLIT else "can"
        frame = (j == 0)          # one-piece canopy: frame only along the sill rail; rear frame = separate strip
        return (grp, frame)

    for c in range(NC):
        A = lambda i, c=c: (i, c)
        B = lambda i, c=c: (i, c + 1)
        if c < K_L:
            for i in range(N - 1):
                out.append(("skin", [A(i), B(i), B(i + 1), A(i + 1)]))
            continue
        j = c - K_L
        a, b = EDGE_F[j], EDGE_F[j + 1]
        cc, d = EDGE_R[j], EDGE_R[j + 1]
        for i in range(N - 1):
            if i + 1 <= b or i >= d:
                out.append(("skin", [A(i), B(i), B(i + 1), A(i + 1)]))
            elif a <= i and i + 1 <= cc:
                out.append((glass(i, j), [A(i), B(i), B(i + 1), A(i + 1)]))
        for i in range(b, a):
            out.append(("skin", [B(b), A(i + 1), A(i)]))
            out.append((glass(i, j), [A(a), B(i), B(i + 1)]))
        for i in range(cc, d):
            out.append((glass(i, j, True), [A(cc), B(i), B(i + 1)]))
            out.append(("skin", [B(d), A(i + 1), A(i)]))
    return out


FUS_FACES = None


def fus_mesh(select, conv, inset_fn, flip=False, uv=False, mat_fn=None, x_range=None):
    """bmesh of the faces for which select(kind) is true, both sides.
    conv: DCS (x, y, z) -> Blender Vector; inset_fn(i, c, kind) -> inset; flip: face inward (cockpit / lining)"""
    global FUS_FACES
    if FUS_FACES is None:
        FUS_FACES = fus_faces()
    bm = bmesh.new()
    lay = bm.loops.layers.uv.new("UVMap") if uv else None
    verts = {}

    def vert(ic, side, inset):
        i, c = ic
        key = (i, c, 0 if c in (0, NC) else side, round(inset, 5))
        v = verts.get(key)
        if v is None:
            x, y, z = fus_point(i, c, inset)
            v = bm.verts.new(conv(x, y, side * z))
            verts[key] = v
        return v

    for kind, ics in FUS_FACES:
        if not select(kind):
            continue
        if x_range is not None:
            xs = [STATIONS[i] for i, c in ics]
            if max(xs) > x_range[1] + 1e-6 or min(xs) < x_range[0] - 1e-6:
                continue
        for side in (1, -1):
            order = ics if (side > 0) != flip else list(reversed(ics))
            vs = [vert(ic, side, inset_fn(ic[0], ic[1], kind)) for ic in order]
            if len(set(vs)) < 3:
                continue
            try:
                f = bm.faces.new(vs)
            except ValueError:
                continue
            if mat_fn:
                f.material_index = mat_fn(kind)
            if lay:
                for loop in f.loops:
                    co = loop.vert.co
                    loop[lay].uv = (co.x * 0.5, co.z * 0.5)
    return bm


def edge_strip(conv, inset, lift, width=0.035, flip=False):
    """canopy rear frame: a band of constant width following the rear edge of the glass, lifted off the glass
    (lift > 0 outward for the exterior, < 0 inward for the cockpit)"""
    bm = bmesh.new()
    rows = []
    for j in range(K_U + 1):
        tau = j / K_U
        row = []
        for x in (x_rear(tau), x_rear(tau) + width):
            y, z = fring(x, inset)[K_L + j]
            m = fsec(x, inset)[3]
            d = Vector((y - m, z))
            d = d.normalized() if d.length > 1e-6 else Vector((1.0, 0.0))
            row.append((x, y + lift * d.x, z + lift * d.y))
        rows.append(row)
    for side in (1, -1):
        vs = [[bm.verts.new(conv(x, y, side * z)) for (x, y, z) in row] for row in rows]
        for j in range(K_U):
            q = [vs[j][0], vs[j + 1][0], vs[j + 1][1], vs[j][1]]
            if (side > 0) == flip:
                q = q[::-1]
            bm.faces.new(q)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    return bm


def section_poly(x, inset, y_lo=None, y_hi=None, n=48):
    """closed (y, z) outline of the inset section at x, optionally clipped to y_lo..y_hi (convex)"""
    sec = fsec(x, inset)
    pts = [sec_pt(sec, -math.pi / 2 + math.pi * k / n) for k in range(n + 1)]
    right = [(y, z) for (y, z) in pts if (y_lo is None or y >= y_lo) and (y_hi is None or y <= y_hi)]
    if y_lo is not None:
        right.insert(0, (y_lo, sec_halfwidth(sec, y_lo)))
    if y_hi is not None:
        right.append((y_hi, sec_halfwidth(sec, y_hi)))
    left = [(y, -z) for (y, z) in reversed(right)]
    return right + left


def bulkhead(x, inset, conv, facing, y_lo=None, y_hi=None):
    """flat polygon filling the inset section at x; facing = +1 (normal +x, forward) or -1 (aft)"""
    bm = bmesh.new()
    poly = section_poly(x, inset, y_lo, y_hi)
    cy = sum(p[0] for p in poly) / len(poly)
    ctr = bm.verts.new(conv(x, cy, 0.0))
    ring = [bm.verts.new(conv(x, y, z)) for (y, z) in poly]
    for a, b in zip(ring, ring[1:] + ring[:1]):
        if (a.co - b.co).length < 1e-6:
            continue
        try:
            f = bm.faces.new((ctr, a, b))
        except ValueError:
            continue
    bm.normal_update()
    want = conv(1, 0, 0) - conv(0, 0, 0)
    for f in bm.faces:
        if f.normal.dot(want) * facing < 0:
            f.normal_flip()
    return bm


def side_decal(poly_xy, offset=0.004, steps=6):
    """patch lying on the right-side skin (z from the surface) for a side-view polygon (convex, list of (x, y));
    returns list of DCS triangles"""
    tris = []
    cx = sum(p[0] for p in poly_xy) / len(poly_xy)
    cy = sum(p[1] for p in poly_xy) / len(poly_xy)
    for (x0, y0), (x1, y1) in zip(poly_xy, poly_xy[1:] + poly_xy[:1]):
        for a in range(steps):
            for b in range(steps - a):
                def P(u, v):
                    x = cx + (x0 - cx) * u + (x1 - cx) * v
                    y = cy + (y0 - cy) * u + (y1 - cy) * v
                    return (x, y)
                s = 1.0 / steps
                t1 = (P(a * s, b * s), P((a + 1) * s, b * s), P(a * s, (b + 1) * s))
                tris.append(t1)
                if a + b < steps - 1:
                    tris.append((P((a + 1) * s, b * s), P((a + 1) * s, (b + 1) * s), P(a * s, (b + 1) * s)))
    return tris


def decal_mesh(tris_xy, side, offset=0.004):
    bm = bmesh.new()
    cache = {}

    def V(p):
        key = (round(p[0], 6), round(p[1], 6))
        if key not in cache:
            z = surf_z(p[0], p[1]) + offset
            cache[key] = bm.verts.new(D(p[0], p[1], side * z))
        return cache[key]
    for t in tris_xy:
        vs = [V(p) for p in t]
        if len(set(vs)) < 3:
            continue
        try:
            bm.faces.new(vs)
        except ValueError:
            pass
    bm.normal_update()
    out_dir = D(0, 0, side) - D(0, 0, 0)
    for f in bm.faces:
        if f.normal.dot(out_dir) < 0:
            f.normal_flip()
    return bm


def band_tris(y_lo, y_hi, x0, x1, step=0.05):
    """side-view strip between heights y_lo(x) and y_hi(x), x from x0 down to x1"""
    xs = []
    x = x0
    while x > x1:
        xs.append(x)
        x -= step
    xs.append(x1)
    tris = []
    for xa, xb in zip(xs, xs[1:]):
        a0, a1, b0, b1 = (xa, y_lo(xa)), (xa, y_hi(xa)), (xb, y_lo(xb)), (xb, y_hi(xb))
        tris += [(a0, b0, b1), (a0, b1, a1)]
    return tris


def smooth(ob, angle=40.0):
    me = ob.data
    try:
        me.shade_smooth()
    except AttributeError:
        for p in me.polygons:
            p.use_smooth = True
    try:
        me.set_sharp_from_angle(angle=math.radians(angle))
    except Exception:
        try:
            me.use_auto_smooth = True
            me.auto_smooth_angle = math.radians(angle)
        except Exception:
            pass
    return ob


def body_of_revolution(x0, x1, yc, zc, radius_fn, n_len=24, segs=32, ry=1.0, rz=1.0, sag_fn=None):
    """loft along x (x0 -> x1) of elliptical rings; radius_fn(t) for t in 0..1, sag_fn(t) vertical offset"""
    rings = []
    for k in range(n_len + 1):
        t = k / n_len
        x = x0 + (x1 - x0) * t
        r = max(radius_fn(t), 0.002)
        dy = sag_fn(t) if sag_fn else 0.0
        ring = []
        for s in range(segs):
            a = 2 * math.pi * s / segs
            ring.append(D(x, yc + dy + r * ry * math.sin(a), zc + r * rz * math.cos(a)))
        rings.append(ring)
    return bm_loft(rings, True, True)


# ====================================================================================== EXTERIOR
# wing: straight leading edge, tapered trailing edge, raked tips (DA20 planform), 4 deg dihedral
WING = dict(xle=0.168, y0=-0.10, dih=4.0, c0=1.26, dc=0.0705, s_tip=4.94, s_end=5.435, rake=0.88, inc_r=1.5, inc_t=-0.5)


def wing_chord_le(s):
    w = WING
    cl = w["c0"] - w["dc"] * s
    if s <= w["s_tip"]:
        return cl, w["xle"]
    f = min(1.0, (s - w["s_tip"]) / (w["s_end"] - w["s_tip"]))
    c = cl * (1.0 - w["rake"] * f)
    return c, w["xle"] - (cl - c)


def wing_station(s, side, c0=0.0, c1=1.0):
    w = WING
    chord, xle = wing_chord_le(s)
    d = math.radians(w["dih"])
    le = Vector((xle, w["y0"] + math.tan(d) * s, side * s))
    nrm = Vector((0, math.cos(d), -side * math.sin(d)))
    tw = w["inc_r"] + (w["inc_t"] - w["inc_r"]) * min(1.0, s / w["s_tip"])
    return dict(le=le, chord=chord, twist=tw, normal=nrm, c0=c0, c1=c1)


def fin_st(h, c0, c1):
    xle = -3.66 - 0.637 * (h - 0.207)
    return dict(le=Vector((xle, h, 0.0)), chord=xle + 4.949, twist=0.0, normal=Vector((0, 0, 1)), c0=c0, c1=c1)


def rudder_hinge_x(h):
    return -4.387 - (h + 0.01) * (0.333 / 1.15)


def rudder_frac(h):
    st = fin_st(h, 0, 1)
    return (st["le"].x - rudder_hinge_x(h)) / st["chord"]


HT_Y, HT_B2, HT_HINGE = 1.17, 1.18, -4.65


def ht_st(s, c0, c1):
    a = min(1.0, abs(s) / HT_B2)
    xle = -4.10 - 0.187 * a
    xte = -4.85 + 0.09 * a
    chord = xle - xte
    k = (abs(s) - 1.06) / (HT_B2 - 1.06)
    if k > 0:                                      # rounded tip
        c2 = chord * math.sqrt(max(0.0, 1.0 - min(1.0, k) ** 2)) + 0.01
        xle -= (chord - c2) * 0.5
        chord = c2
    return dict(le=Vector((xle, HT_Y, s)), chord=chord, twist=-2.0, normal=Vector((0, 1, 0)), c0=c0, c1=c1)


def ht_hinge_frac(s):
    st = ht_st(s, 0, 1)
    return (st["le"].x - HT_HINGE) / st["chord"]


def pant_radius(t):
    """teardrop wheel fairing: blunt nose (t=0), pointed tail (t=1)"""
    return (math.sin(math.pi * min(1.0, t ** 0.62)) ** 0.85) if t < 1 else 0.0


def build_exterior(root):
    lod = collection("LOD_0_10000", root)
    col = collection("Collision", root)
    white = material("da20_white", (0.92, 0.92, 0.90), rough=0.35)
    stripe = material("da20_stripe", (0.04, 0.10, 0.32), rough=0.4)
    dark = material("da20_antiglare", (0.08, 0.08, 0.09), rough=0.7)
    grey = material("da20_grey", (0.35, 0.36, 0.38), rough=0.6, metal=0.3)
    black = material("da20_black", (0.02, 0.02, 0.02), rough=0.8)
    interior = material("da20_interior", (0.16, 0.17, 0.19), rough=0.9)
    seat_m = material("da20_seat", (0.50, 0.26, 0.12), rough=0.7)
    tint = material("da20_rear_window", (0.05, 0.06, 0.08), rough=0.08)
    glass = material("da20_canopy_glass", (0.80, 0.86, 0.90), tex="da20_glass", blend="ALPHA_BLENDING", rough=0.05,
                     glass="GLASS_COCKPIT")
    prop_m = material("da20_prop", (0.04, 0.04, 0.04), rough=0.5)
    tip_m = material("da20_prop_tip", (0.9, 0.9, 0.9), rough=0.5)
    disc_m = material("da20_prop_disc", (1, 1, 1), tex="da20_prop_disc", blend="ALPHA_BLENDING")
    tire = material("da20_tire", (0.03, 0.03, 0.03), rough=0.9)
    red_l = material("da20_nav_red", (0.6, 0.0, 0.0), emissive=(1, 0.05, 0.05), emissive_value=8.0)
    grn_l = material("da20_nav_green", (0.0, 0.5, 0.1), emissive=(0.1, 1, 0.2), emissive_value=8.0)
    wht_l = material("da20_nav_white", (0.9, 0.9, 0.9), emissive=(1, 1, 1), emissive_value=10.0)
    lens = material("da20_lens", (0.7, 0.7, 0.75), rough=0.1)

    # ---------------- fuselage skin with the canopy opening ----------------
    zero = lambda i, c, k: 0.0
    fus = mesh_object("fuselage", fus_mesh(lambda k: k == "skin", D, zero), lod, [white])
    smooth(fus, 50.0)
    # nose cap behind the spinner (cowl front face) and the tail-cone end
    mesh_object("cowl_front", bulkhead(STATIONS[0], 0.0, D, +1), lod, [white])
    mesh_object("tail_end", bulkhead(STATIONS[-1], 0.0, D, -1), lod, [white])
    # glass: one-piece bubble canopy (windshield included), hinged at its rear frame, the front lifting to open
    gm = lambda k: 1 if k[1] else 0
    hinge = D(CANOPY_HINGE[0], CANOPY_HINGE[1], 0)
    can_ob = mesh_object("canopy", fus_mesh(lambda k: k != "skin", D, zero, uv=True, mat_fn=gm), lod,
                         [glass, white], origin=hinge)
    mesh_object("canopy_rear_frame", edge_strip(D, 0.0, 0.002), lod, [white], parent=can_ob)
    ax = signed_axis(hinge, D(0, 0, 1) - D(0, 0, 0), D(0.90, 0.45, 0), D(0, 1, 0))
    anim_rotate(can_ob, 38, "canopy", ax, [(0.0, 0.0), (1.0, CANOPY_OPEN_DEG)])
    # simple cabin interior seen from outside (dark lining, panel, seats). It sits outside the cockpit model's own
    # surfaces, so in the cockpit view the detailed cockpit hides it.
    xr = (-0.74, 1.03)
    lining_inset = lambda i, c, k: 0.015 * opening_blend(i, c)
    mesh_object("cabin_lining", fus_mesh(lambda k: k == "skin", D, lining_inset, flip=True, x_range=xr), lod, [interior])
    mesh_object("cabin_front", bulkhead(1.03, 0.015, D, -1), lod, [interior])
    mesh_object("cabin_rear", bulkhead(-0.74, 0.015, D, +1), lod, [interior])
    mesh_object("cabin_panel", bulkhead(0.81, 0.02, D, -1, y_lo=0.10, y_hi=0.42), lod, [dark])
    ext_seat = SeatShape(LAYOUT["seat"], detail=False, inset=0.006, wall=0.045)
    for side in (-1, 1):
        mesh_object("ext_seat_%d" % side, ext_seat.mesh(side, D, nf=60, nw=16, back=0.010), lod, [seat_m])
    # small rear side windows behind the canopy
    for side in (-1, 1):
        mesh_object("rear_window_%d" % side, decal_mesh(side_decal([(-0.53, 0.42), (-0.53, 0.645), (-0.93, 0.585)]), side),
                    lod, [tint])
    # cheat lines (decals 3 mm proud of the skin)
    for side in (-1, 1):
        yc = lambda x: -0.045 + 0.115 * max(0.0, -x - 0.3) / 4.0
        mesh_object("stripe_main_%d" % side, decal_mesh(band_tris(lambda x: yc(x) - 0.022, lambda x: yc(x) + 0.022, 1.86, -4.30), side, 0.003),
                    lod, [stripe])
        mesh_object("stripe_thin_%d" % side, decal_mesh(band_tris(lambda x: yc(x) + 0.050, lambda x: yc(x) + 0.062, 1.80, -3.62), side, 0.003),
                    lod, [stripe])

    # ---------------- spinner, cowl inlets, exhaust ----------------
    SP_X0, SP_X1, SP_Y, SP_R = 1.936, 2.227, 0.159, 0.126
    spin = mesh_object("spinner", body_of_revolution(SP_X0, SP_X1, SP_Y, 0.0,
                                                     lambda t: SP_R * (1 - t) ** 0.5 * (1 + 0.55 * t), 20, 36), lod, [white])
    smooth(spin, 60.0)
    for side in (-1, 1):
        mesh_object("cowl_inlet_%d" % side, bm_disc(D(STATIONS[0] + 0.004, 0.115, side * 0.170), D(1, 0, 0), D(0, 1, 0), 0.048, 24),
                    lod, [black])
    mesh_object("exhaust", bm_cyl(D(1.12, -0.38, 0.17), D(-0.35, -1, 0) - D(0, 0, 0), 0.024, 0.10, 12), lod, [grey])

    # ---------------- wing ----------------
    foil = airfoil(0.137, 0.05, 0.45, 28)
    for side in (-1, 1):
        sname = "L" if side < 0 else "R"
        pieces = [  # (stations, c0, c1, name)
            ((0.05, 0.33, 0.62), 0.0, 1.0, "root"), ((0.62, 1.9, 3.20), 0.0, 0.70, "inner"), ((3.20, 3.25), 0.0, 1.0, "mid"),
            ((3.25, 4.05, 4.88), 0.0, 0.75, "outer"), ((4.88, 4.94, 5.03, 5.12, 5.21, 5.30, 5.38, 5.43), 0.0, 1.0, "tip")]
        if side < 0:
            # left wing: landing and taxi lights sit behind a clear leading-edge cover near the tip, blended into the
            # wing contour; the wing skin is cut back to a dark bulkhead at 6 % chord over the bay
            pieces = [pc for pc in pieces if pc[3] != "outer"] + [
                ((3.25, 3.80, LIGHT_BAY[0]), 0.0, 0.75, "outer"), ((LIGHT_BAY[0], LIGHT_BAY[1]), LIGHT_BAY[2], 0.75, "outer_bay"),
                ((LIGHT_BAY[1], 4.88), 0.0, 0.75, "outer_tipside")]
        for (ss, c0, c1, nm) in pieces:
            sts = [wing_station(s, side, c0, c1) for s in ss]
            if nm == "root":
                sts = [dict(sts[1], conform=side), sts[2]]
            ob = mesh_object("wing_%s_%s" % (sname, nm), surface_loft(sts, foil), lod, [white])
            smooth(ob, 35.0)
        # flap (0.62 - 3.20, 30 % chord)
        sA, sB = wing_station(0.62, side, 0.70, 1.0), wing_station(3.20, side, 0.70, 1.0)
        hinge_p = sA["le"] + Vector((-sA["chord"] * 0.70, 0, 0))
        hinge_q = sB["le"] + Vector((-sB["chord"] * 0.70, 0, 0))
        flap = mesh_object("flap_%s" % sname, surface_loft([sA, wing_station(1.9, side, 0.70, 1.0), sB], foil), lod, [white],
                           origin=Dv(hinge_p))
        smooth(flap, 35.0)
        ax = signed_axis(Dv(hinge_p), Dv(hinge_q) - Dv(hinge_p), Dv(hinge_p + Vector((-0.3, 0, 0))), D(0, -1, 0))
        anim_rotate(flap, 10 if side < 0 else 9, "flap_" + sname, ax, [(0.0, 0.0), (1.0, 45.0)])
        # aileron (3.25 - 4.88, 25 % chord, +1 = trailing edge up)
        sA, sB = wing_station(3.25, side, 0.75, 1.0), wing_station(4.88, side, 0.75, 1.0)
        hinge_p = sA["le"] + Vector((-sA["chord"] * 0.75, 0, 0))
        hinge_q = sB["le"] + Vector((-sB["chord"] * 0.75, 0, 0))
        ail = mesh_object("aileron_%s" % sname, surface_loft([sA, wing_station(4.05, side, 0.75, 1.0), sB], foil), lod, [white],
                          origin=Dv(hinge_p))
        smooth(ail, 35.0)
        ax = signed_axis(Dv(hinge_p), Dv(hinge_q) - Dv(hinge_p), Dv(hinge_p + Vector((-0.2, 0, 0))), D(0, 1, 0))
        anim_rotate(ail, 12 if side < 0 else 11, "aileron_" + sname, ax, [(-1.0, -21.0), (0.0, 0.0), (1.0, 21.0)])
        # navigation light and strobe on the raked tip edge
        st = wing_station(5.22, side)
        lp = st["le"] + Vector((-0.015, 0.012, side * 0.012))
        nav = mesh_object("navlight_%s" % sname, bm_sphere(Dv(lp), (0.028, 0.02, 0.018), 12, 8), lod, [red_l if side < 0 else grn_l])
        anim_visible(nav, 190 if side < 0 else 191, "nav_" + sname)
        st2 = wing_station(5.33, side)
        sp = st2["le"] + Vector((-0.02, 0.012, side * 0.010))
        strobe = mesh_object("strobe_%s" % sname, bm_sphere(Dv(sp), (0.02, 0.015, 0.014), 10, 6), lod, [wht_l])
        anim_visible(strobe, 193, "strobe_" + sname)
    # landing & taxi lights in the left wing leading edge near the tip, behind a clear cover that follows the wing
    s0, s1, cb = LIGHT_BAY
    cover = material("da20_light_cover", (0.85, 0.90, 0.95), blend="ALPHA_BLENDING", alpha=0.18, rough=0.05)
    bay_m = material("da20_light_bay", (0.05, 0.05, 0.055), rough=0.7)
    refl = material("da20_reflector", (0.85, 0.85, 0.88), rough=0.08, metal=1.0)
    cv = mesh_object("light_cover", surface_loft([wing_station(s0, -1, 0.0, cb), wing_station((s0 + s1) / 2, -1, 0.0, cb),
                                                  wing_station(s1, -1, 0.0, cb)], foil), lod, [cover], two_sided=True)
    smooth(cv, 40.0)
    for s_ in (s0, s1):                                   # dark end walls of the bay
        st = wing_station(s_, -1, 0.0, cb)
        bm_ = bmesh.new()
        sec = section_part(foil, 0.0, cb)
        vs = []
        for (x, y) in sec:
            p_ = st["le"] + Vector((-x * st["chord"], y * st["chord"], 0.0))
            vs.append(bm_.verts.new(Dv(p_)))
        try:
            bm_.faces.new(vs)
        except ValueError:
            pass
        mesh_object("light_bay_end_%d" % int(s_ * 100), bm_, lod, [bay_m], two_sided=True)
    for nm, s_, arg, down, cone in (("landing", s0 + (s1 - s0) * 0.30, 208, 3.0, 22.0), ("taxi", s0 + (s1 - s0) * 0.72, 209, 12.0, 46.0)):
        st = wing_station(s_, -1)
        depth = st["chord"] * cb * 0.55
        c = st["le"] + Vector((-depth, 0.008, 0.0))
        fwd = D(1, 0, 0) - D(0, 0, 0)
        rf = mesh_object(nm + "_reflector", bm_cyl(Dv(c) - fwd * 0.004, fwd, 0.025, 0.008, 24, 0.014), lod, [refl])
        smooth(rf, 40.0)
        lit = mesh_object(nm + "_lit", bm_disc(Dv(c) + fwd * 0.001, fwd, D(0, 1, 0) - D(0, 0, 0), 0.021, 24), lod, [wht_l])
        anim_visible(lit, arg, nm)
        # real light source: a spot whose power follows the switch argument
        aim = Vector((math.cos(math.radians(down)), -math.sin(math.radians(down)), 0.0))
        lamp_light(nm + "_light", lod, Dv(c + Vector((0.02, 0, 0))), Dv(c + aim) - Dv(c), arg, "SPOT", 2600.0 if nm == "landing" else 1400.0,
                   cone, (1.0, 0.97, 0.90), 350.0 if nm == "landing" else 120.0)
    # navigation light glow (small omni lights at the tips) and the white rear position light on the tail cone
    for side, arg, colr in ((-1, 190, (1.0, 0.1, 0.05)), (1, 191, (0.1, 1.0, 0.25))):
        st = wing_station(5.22, side)
        lamp_light("navglow_%d" % arg, lod, Dv(st["le"] + Vector((0.0, 0.03, side * 0.03))), None, arg, "POINT", 25.0, 0.0, colr, 6.0)
    tail_p = Vector((-4.405, F_BOT(-4.40) + 0.14, 0.0))
    tl = mesh_object("tail_light", bm_sphere(Dv(tail_p), (0.018, 0.016, 0.016), 12, 8), lod, [wht_l])
    anim_visible(tl, 192, "nav_tail")
    lamp_light("tailglow", lod, Dv(tail_p + Vector((-0.03, 0, 0))), None, 192, "POINT", 20.0, 0.0, (1, 1, 1), 5.0)

    # ---------------- empennage: swept fin, rudder down to the tail cone, T-tail ----------------
    sym = airfoil(0.11, 0.0, 0.4, 24)
    ob = mesh_object("fin", surface_loft([fin_st(h, 0.0, rudder_frac(h)) for h in (0.10, 0.40, 0.75, 1.135)], sym), lod, [white])
    smooth(ob, 35.0)
    hp = Vector((rudder_hinge_x(0.0), 0.0, 0.0))
    hq = Vector((rudder_hinge_x(1.10), 1.10, 0.0))
    rud = mesh_object("rudder", surface_loft([fin_st(h, rudder_frac(h), 1.0) for h in (0.0, 0.35, 0.75, 1.10)], sym), lod, [white],
                      origin=Dv(hp))
    smooth(rud, 35.0)
    ax = signed_axis(Dv(hp), Dv(hq) - Dv(hp), Dv(hp + Vector((-0.3, 0.3, 0))), D(0, 0, -1))   # +1 = trailing edge LEFT
    anim_rotate(rud, 17, "rudder", ax, [(-1.0, -25.0), (0.0, 0.0), (1.0, 25.0)])
    # ventral fin / tail bumper under the tail cone
    vf = [(-3.60, -0.030), (-4.24, -0.190), (-4.43, -0.140), (-4.39, 0.010)]
    bm = bmesh.new()
    vl = [bm.verts.new(D(x, y, -0.012)) for (x, y) in vf]
    vr = [bm.verts.new(D(x, y, 0.012)) for (x, y) in vf]
    bm.faces.new(vr)
    bm.faces.new(list(reversed(vl)))
    for k in range(len(vf)):
        k2 = (k + 1) % len(vf)
        bm.faces.new((vl[k], vl[k2], vr[k2], vr[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh_object("ventral_fin", bm, lod, [white])
    tl = mesh_object("navlight_tail", bm_sphere(D(-4.965, 0.95, 0), (0.02, 0.02, 0.02), 10, 6), lod, [wht_l])
    anim_visible(tl, 192, "nav_tail")
    # horizontal tail
    span_in = (-1.06, -0.6, 0.0, 0.6, 1.06)
    ob = mesh_object("stabilizer", surface_loft([ht_st(s, 0.0, ht_hinge_frac(s)) for s in span_in], sym), lod, [white])
    smooth(ob, 35.0)
    for side in (-1, 1):
        ob = mesh_object("stab_tip_%d" % side, surface_loft([ht_st(side * s, 0.0, 1.0) for s in (1.06, 1.11, 1.15, 1.17, 1.178)], sym),
                         lod, [white])
        smooth(ob, 35.0)
    hp = Vector((HT_HINGE, HT_Y, 0.0))
    elev = mesh_object("elevator", surface_loft([ht_st(s, ht_hinge_frac(s), 1.0) for s in span_in], sym), lod, [white], origin=Dv(hp))
    smooth(elev, 35.0)
    ax = signed_axis(Dv(hp), D(0, 0, 1) - D(0, 0, 0), Dv(hp + Vector((-0.3, 0, 0))), D(0, -1, 0))   # +1 = trailing edge DOWN
    anim_rotate(elev, 15, "elevator", ax, [(-1.0, -24.0), (0.0, 0.0), (1.0, 16.0)])
    # trim tab on the right elevator
    te = ht_st(0.30, 0, 1)
    te_x = te["le"].x - te["chord"]
    tab_hp = Vector((te_x + 0.06, HT_Y - 0.004, 0.30))
    tab = mesh_object("trim_tab", bm_box(Dv(tab_hp + Vector((-0.03, 0, 0))), (0.06, 0.26, 0.006)), lod, [white],
                      origin=Dv(tab_hp), parent=elev)
    ax = signed_axis(Dv(tab_hp), D(0, 0, 1) - D(0, 0, 0), Dv(tab_hp + Vector((-0.1, 0, 0))), D(0, 1, 0))   # +1 = tab TE up
    anim_rotate(tab, 450, "trim_tab", ax, [(-1.0, -15.0), (0.0, 0.0), (1.0, 15.0)])

    # ---------------- propeller (Sensenich 69 in, 2 blades) ----------------
    hub = D(1.995, SP_Y, 0.0)
    pvis = empty("prop_blades_vis", lod, hub)
    anim_visible(pvis, 413, "prop_blades_hidden_when_blur", 0.5, invert=True)
    blades_bm = []
    for sgn in (1, -1):
        rings = []
        for k in range(15):
            r = 0.09 + 0.783 * k / 14
            rr = (r - 0.09) / 0.783
            c = 0.055 + 0.075 * math.sin(math.pi * min(1.0, rr / 0.95)) ** 0.6
            if rr > 0.88:
                c *= math.sqrt(max(0.05, 1.0 - ((rr - 0.88) / 0.12) ** 2))
            pch = math.atan(1.60 / (2 * math.pi * max(r, 0.12)))
            ring = []
            for (x, y) in airfoil(0.10 if rr > 0.2 else 0.25, 0.03, 0.4, 8):
                dx, dy = (x - 0.3) * c, y * c
                lx = -dx * math.sin(pch) + dy * math.cos(pch)
                lt = dx * math.cos(pch) + dy * math.sin(pch)
                ring.append(hub + D(lx, sgn * r, -sgn * lt))
            rings.append(ring)
        blades_bm.append(bm_loft(rings, True, True,
                                 mat_fn=lambda i, j, f: 1 if i >= 12 else 0))
    blades = mesh_object("prop_blades", join_bms(blades_bm), lod, [prop_m, tip_m], origin=hub, parent=pvis)
    smooth(blades, 45.0)
    anim_rotate_full(blades, 407, "prop_rotation", D(1, 0, 0) - D(0, 0, 0), cw=1.0)   # clockwise seen from the cockpit
    dvis = empty("prop_disc_vis", lod, hub)
    anim_visible(dvis, 413, "prop_blur", 0.5)
    disc = mesh_object("prop_disc", bm_disc(hub + D(0.01, 0, 0), D(1, 0, 0), D(0, 1, 0), 0.876, 64, uv=(0, 0, 1, 1)), lod,
                       [disc_m], origin=hub, parent=dvis, two_sided=True)
    anim_rotate_full(disc, 414, "prop_blur_rotation", D(1, 0, 0) - D(0, 0, 0), cw=1.0)

    # ---------------- landing gear (wheel positions = Suspension.lua) ----------------
    # nose: curved spring leg from the firewall, castering fork with wheel fairing
    # compression (arg 1) -> caster yaw (arg 2) -> wheel spin (arg 101)
    n_ax = D(1.37, -0.77, 0)
    n_comp = empty("nose_comp", lod, n_ax)
    anim_translate(n_comp, 1, "nose_strut", [(0.0, (0, 0, 0)), (1.0, (0, 0, 0.08))])
    P0, P1, P2, P3 = (1.04, -0.34), (1.08, -0.56), (1.20, -0.63), (1.37, -0.585)
    pts = []
    for k in range(13):
        t = k / 12
        x = (1 - t) ** 3 * P0[0] + 3 * (1 - t) ** 2 * t * P1[0] + 3 * (1 - t) * t * t * P2[0] + t ** 3 * P3[0]
        y = (1 - t) ** 3 * P0[1] + 3 * (1 - t) ** 2 * t * P1[1] + 3 * (1 - t) * t * t * P2[1] + t ** 3 * P3[1]
        pts.append(Vector((x, y, 0.0)))
    leg = []
    for a, b in zip(pts, pts[1:]):
        leg.append(bm_cyl(Dv((a + b) / 2), Dv(b) - Dv(a), 0.022, (b - a).length + 0.004, 12))
    mesh_object("nose_leg", join_bms(leg), lod, [grey], parent=n_comp)
    n_yaw = empty("nose_yaw", lod, n_ax, parent=n_comp)
    anim_rotate(n_yaw, 2, "nose_caster", (0, 0, 1), [(-1.0, -30.0), (0.0, 0.0), (1.0, 30.0)])
    fork = [bm_box(D(1.37, -0.585, 0), (0.06, 0.16, 0.03))]
    for side in (-1, 1):
        fork.append(bm_box(D(1.37, -0.68, side * 0.075), (0.04, 0.015, 0.19)))
    mesh_object("nose_fork", join_bms(fork), lod, [grey], parent=n_yaw)
    np_ = mesh_object("nose_pant", body_of_revolution(1.37 + 0.25, 1.37 - 0.45, -0.77 + 0.035, 0.0,
                                                      lambda t: 0.155 * pant_radius(t), 20, 28, ry=0.98, rz=0.66,
                                                      sag_fn=lambda t: -0.015 * t), lod, [white], parent=n_yaw)
    _open_pant_bottom(np_, n_ax, 0.20)
    smooth(np_, 60.0)
    nwh = mesh_object("nose_wheel", bm_cyl(n_ax, D(0, 0, 1) - D(0, 0, 0), 0.18, 0.10, 24), lod, [tire], origin=n_ax, parent=n_yaw)
    anim_rotate_full(nwh, 101, "nose_wheel", D(0, 0, 1) - D(0, 0, 0), cw=-1.0)
    # mains: flat spring legs splayed out from the fuselage bottom to teardrop wheel fairings
    for side, comp_arg, spin_arg in ((-1, 6, 103), (1, 4, 102)):
        sname = "L" if side < 0 else "R"
        ax_ = D(-0.31, -0.74, side * 0.95)
        top = D(-0.31, -0.33, side * 0.40)
        comp = empty("main_comp_" + sname, lod, ax_)
        anim_translate(comp, comp_arg, "main_strut_" + sname, [(0.0, (0, 0, 0)), (1.0, (0, 0, 0.10))])
        foot = ax_ + D(0, 0.02, -side * 0.12) - D(0, 0, 0)
        legv = foot - top
        mesh_object("main_leg_" + sname, bm_box((top + foot) / 2, (0.075, legv.length, 0.02),
                                                Vector((0, 1, 0)).rotation_difference(legv.normalized())), lod, [white], parent=comp)
        mp = mesh_object("main_pant_" + sname, body_of_revolution(-0.31 + 0.30, -0.31 - 0.58, -0.74 + 0.04, side * 0.95,
                                                                  lambda t: 0.175 * pant_radius(t), 20, 28, ry=1.0, rz=0.70,
                                                                  sag_fn=lambda t: -0.02 * t), lod, [white], parent=comp)
        _open_pant_bottom(mp, ax_, 0.21)
        smooth(mp, 60.0)
        wh = mesh_object("main_wheel_" + sname, bm_cyl(ax_, D(0, 0, 1) - D(0, 0, 0), 0.19, 0.12, 24), lod, [tire], origin=ax_, parent=comp)
        anim_rotate_full(wh, spin_arg, "main_wheel_" + sname, D(0, 0, 1) - D(0, 0, 0), cw=-1.0)
    # antennas
    yt = F_TOP(-1.60)
    bm = bmesh.new()
    vs = [bm.verts.new(D(x, y, 0)) for (x, y) in ((-1.52, yt - 0.01), (-1.66, yt - 0.01), (-1.74, yt + 0.24), (-1.70, yt + 0.24))]
    bm.faces.new(vs)
    mesh_object("com_antenna", bm, lod, [black], two_sided=True)
    mesh_object("gps_antenna", bm_box(D(-0.72, F_TOP(-0.72) + 0.005, 0), (0.09, 0.06, 0.016)), lod, [white])

    # ---------------- collision shells (names = damage cells) ----------------
    shells = {
        "NOSE_CENTER": ((1.55, -0.02, 0), (0.80, 0.66, 0.95)), "ENGINE": ((1.42, 0.0, 0), (0.60, 0.60, 0.85)),
        "COCKPIT": ((0.15, 0.42, 0), (1.40, 0.82, 1.18)), "FUSELAGE_LEFT_SIDE": ((-0.40, -0.05, -0.30), (1.50, 0.70, 0.60)),
        "FUSELAGE_RIGHT_SIDE": ((-0.40, -0.05, 0.30), (1.50, 0.70, 0.60)), "TAIL": ((-2.90, 0.15, 0), (2.80, 0.50, 0.45)),
        "WING_L_IN": ((-0.35, -0.05, -1.60), (1.30, 0.26, 2.00)), "WING_R_IN": ((-0.35, -0.05, 1.60), (1.30, 0.26, 2.00)),
        "WING_L_CENTER": ((-0.40, 0.10, -3.40), (1.10, 0.26, 1.60)), "WING_R_CENTER": ((-0.40, 0.10, 3.40), (1.10, 0.26, 1.60)),
        "WING_L_OUT": ((-0.35, 0.22, -4.75), (1.00, 0.26, 1.40)), "WING_R_OUT": ((-0.35, 0.22, 4.75), (1.00, 0.26, 1.40)),
        "STABILIZATOR_L": ((-4.45, 1.17, -0.62), (0.80, 0.12, 1.25)), "STABILIZATOR_R": ((-4.45, 1.17, 0.62), (0.80, 0.12, 1.25)),
        "RUDDER": ((-4.55, 0.55, 0), (0.75, 1.15, 0.12)),
        "WHEEL_F": ((1.37, -0.77, 0), (0.72, 0.40, 0.22)), "WHEEL_L": ((-0.31, -0.74, -0.95), (0.90, 0.40, 0.26)),
        "WHEEL_R": ((-0.31, -0.74, 0.95), (0.90, 0.40, 0.26)),
    }
    for nm, (c, s) in shells.items():
        ob = mesh_object(nm, bm_box(D(*c), (s[0], s[2], s[1])), col, [grey])
        set_type(ob, "COLLISION_SHELL")
        ob.hide_render = True
    # ---------------- collision lines: DCS uses these edges for contact with the ground. The three gear lines (named
    # as DCS expects) run from the strut roots to the bottom of the tyres; the rest outline the airframe so that
    # touching the terrain with anything other than the wheels is a crash.
    def col_line(name, pts):
        bm_ = bmesh.new()
        vs = [bm_.verts.new(D(*p_)) for p_ in pts]
        for v0, v1 in zip(vs, vs[1:]):
            bm_.edges.new((v0, v1))
        me = bpy.data.meshes.new(name)
        bm_.to_mesh(me)
        bm_.free()
        ob_ = bpy.data.objects.new(name, me)
        col.objects.link(ob_)
        set_type(ob_, "COLLISION_LINE")
        ob_.hide_render = True
        return ob_
    col_line("FRONT_GEAR", [(1.37, -0.42, 0.0), (1.37, -0.95, 0.0)])
    col_line("LEFT_GEAR", [(-0.31, -0.30, -0.55), (-0.31, -0.93, -0.95)])
    col_line("RIGHT_GEAR", [(-0.31, -0.30, 0.55), (-0.31, -0.93, 0.95)])
    keel = [(x, F_BOT(x) + 0.01, 0.0) for x in (2.10, 1.80, 1.40, 1.00, 0.50, 0.0, -0.50, -1.0, -1.6, -2.2, -2.8, -3.4, -4.0, -4.40)]
    col_line("FUSELAGE_BOTTOM", keel)
    col_line("FUSELAGE_TOP", [(x, F_TOP(x) - 0.01, 0.0) for x in (2.20, 1.60, 1.00, 0.40, -0.20, -0.80, -1.6, -2.4, -3.2, -3.66)])
    for side, nm in ((-1, "WING_L_LINE"), (1, "WING_R_LINE")):
        pts = []
        for s_ in (0.6, 1.5, 2.5, 3.5, 4.5, WING["s_tip"], WING["s_end"] - 0.02):
            st = wing_station(s_, side)
            pts.append((st["le"].x - 0.05, st["le"].y, st["le"].z))
        tip = wing_station(WING["s_end"] - 0.02, side)
        pts.append((tip["le"].x - tip["chord"] * 0.9, tip["le"].y, tip["le"].z))
        col_line(nm, pts)
    col_line("TAIL_LINE", [(-4.40, F_BOT(-4.40) + 0.01, 0.0), (-4.75, 0.40, 0.0), (-4.90, 1.30, 0.0)])
    col_line("STAB_LINE", [(-4.60, HT_Y, -HT_B2), (-4.60, HT_Y, HT_B2)])
    col_line("PROP_LINE", [(2.24, 0.159 - 0.87, 0.0), (2.24, 0.159 + 0.87, 0.0)])
    bb = empty("Bounding_Box", root, D(-1.36, 0.11, 0), kind="CUBE", size=1.0)
    bb.scale = (3.62, 5.46, 1.12)
    set_type(bb, "BOUNDING_BOX")
    ub = empty("User_Box", root, D(-1.36, 0.11, 0), kind="CUBE", size=1.0)
    ub.scale = (3.55, 5.40, 1.08)
    set_type(ub, "USER_BOX")


def _open_pant_bottom(ob, axle, half_len):
    """remove the fairing faces under the axle so the tyre shows through the slot"""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    world = rest_location(ob)
    kill = []
    for f in bm.faces:
        c = f.calc_center_median() + world
        if c.z < axle.z - 0.035 and abs(c.x - axle.x) < half_len:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(me)
    bm.free()


# ====================================================================================== COCKPIT
P = LAYOUT["panel"]
EYE = Vector(LAYOUT["eye"])
PU, PV, PN, PO = Vector(P["u"]), Vector(P["v"]), Vector(P["n"]), Vector(P["origin"])


def pp(u, v, w=0.0):
    """panel point (DCS) relative to the eye, converted to Blender"""
    q = PO + PU * u + PV * v + PN * w - EYE
    return D(q.x, q.y, q.z)


def cp(x, y, z):
    """aircraft point (DCS) relative to the eye, in Blender"""
    return D(x - EYE.x, y - EYE.y, z - EYE.z)


BN = None  # panel normal in Blender
BU = None
BV = None


def panel_quat():
    """rotation taking Blender local axes (X = panel normal toward the pilot, Y = u (right), Z = v (up)) to the panel"""
    m = Matrix((BN, BU, BV)).transposed()
    return m.to_quaternion()


def screen_quat():
    """orientation for indicator connectors: an unrotated DCS connector looks along +x with y up and z right, so a
    screen facing the pilot gets local x = into the screen, y = panel up, z = panel right"""
    m = Matrix((-BN, -BU, BV)).transposed()
    return m.to_quaternion()


def pp_dcs(u, v, w=0.0):
    q = PO + PU * u + PV * v + PN * w
    return (q.x, q.y, q.z)


def ck(x, y, z):
    return cp(x, y, z)


def uv_of(name):
    a = ATLAS[name]
    return (a["u0"], a["v0"], a["u1"], a["v1"])


def build_cockpit(root):
    global BN, BU, BV
    BN = D(*PN) - D(0, 0, 0)
    BU = D(*PU) - D(0, 0, 0)
    BV = D(*PV) - D(0, 0, 0)
    lod = collection("LOD_0_1000", root)
    M = dict(
        panel=material("ck_panel", (1, 1, 1), tex="da20_panel", rough=0.75),
        gauges=material("ck_gauges", (1, 1, 1), tex="da20_gauges", rough=0.3),
        bezels=material("ck_bezels", (1, 1, 1), tex="da20_bezels", rough=0.55),
        ann=material("ck_ann", (1, 1, 1), tex="da20_ann", rough=0.2),
        ann_lit=material("ck_ann_lit", (1, 1, 1), tex="da20_ann", emissive=(1, 1, 1), emissive_value=3.0),
        screen=material("ck_screen", (0.012, 0.012, 0.014), rough=0.08),
        hood=material("ck_hood", (0.035, 0.035, 0.038), rough=0.95),
        rim=material("ck_rim", (0.028, 0.028, 0.030), rough=0.75),
        case=material("ck_case", (0.035, 0.035, 0.037), rough=0.55),
        cabin=material("ck_cabin", (0.55, 0.56, 0.57), rough=0.8),
        seat=material("ck_seat", (0.09, 0.09, 0.10), rough=0.95),
        metal=material("ck_metal", (0.55, 0.55, 0.57), rough=0.35, metal=0.8),
        chrome=material("ck_chrome", (0.80, 0.80, 0.82), rough=0.18, metal=1.0),
        satin=material("ck_satin", (0.42, 0.42, 0.44), rough=0.35, metal=0.9),
        black=material("ck_black", (0.02, 0.02, 0.02), rough=0.5),
        knob=material("ck_knob", (0.03, 0.03, 0.032), rough=0.45),
        needle=material("ck_needle", (0.95, 0.95, 0.95), rough=0.4),
        paddle=material("ck_paddle", (0.86, 0.86, 0.83), rough=0.35),
        paddle_red=material("ck_paddle_red", (0.80, 0.22, 0.08), rough=0.35),
        cb_band=material("ck_cb_band", (0.92, 0.92, 0.90), rough=0.4),
        orange=material("ck_orange", (1.0, 0.45, 0.0), rough=0.5),
        red=material("ck_red", (0.75, 0.05, 0.05), rough=0.45),
        led=material("ck_led", (0.2, 1.0, 0.3), emissive=(0.2, 1, 0.3), emissive_value=4.0),
        console=material("ck_console", (0.60, 0.61, 0.62), rough=0.55, metal=0.3),
        glass=material("ck_glass", (0.80, 0.86, 0.90), tex="da20_glass", blend="ALPHA_BLENDING", rough=0.05, glass="GLASS_COCKPIT"),
        frame=material("ck_frame", (0.14, 0.14, 0.15), rough=0.6),
        interior=material("ck_interior", (1, 1, 1), tex="da20_seat", rough=0.62),
        trim=material("ck_trim", (0.20, 0.205, 0.21), rough=0.6),
        leather=material("ck_leather", (0.50, 0.26, 0.12), rough=0.6),
    )
    for col, rgb in (("green", (0.15, 1.0, 0.25)), ("amber", (1.0, 0.60, 0.05)), ("red", (1.0, 0.12, 0.08))):
        M["lamp_off_" + col] = material("ck_lamp_off_" + col, tuple(c * 0.28 for c in rgb), rough=0.15)
        M["lamp_on_" + col] = material("ck_lamp_on_" + col, rgb, emissive=rgb, emissive_value=5.0)
    m = M
    E = P["extent"]
    WALL, EDGE, GLASS = 0.03, 0.006, 0.006
    qp = panel_quat()
    PMAT = qp.to_matrix().to_4x4()

    def placed(bm, u, v, w=0.0):
        bmesh.ops.transform(bm, matrix=Matrix.Translation(pp(u, v, w)) @ PMAT, verts=bm.verts)
        return bm

    def panel_uv(u, v):
        return ((u - E["u0"]) / (E["u1"] - E["u0"]), (v - E["v0"]) / (E["v1"] - E["v0"]))

    # ---------------- panel outline (D shape: straight sides and bottom, arched top) -------------------------------
    outline = _panel_outline(P["outline"])
    for (u, v) in outline[::6]:
        x, y, z = pp_dcs(u, v, 0.0)
        lim = surf_z(x, y, WALL)
        if abs(u) > lim:
            print("[DA20] warning: panel outline (%.3f, %.3f) is %.1f mm outside the cabin wall" % (u, v, (abs(u) - lim) * 1000))

    # panel face (textured) + edge + back
    bm = bmesh.new()
    lay = bm.loops.layers.uv.new("UVMap")
    vs = [bm.verts.new(pp(u, v, 0.0)) for (u, v) in outline]
    f = bm.faces.new(vs)
    res = bmesh.ops.triangulate(bm, faces=[f], quad_method="BEAUTY", ngon_method="BEAUTY")
    uvmap = {vv: uvp for vv, uvp in zip(vs, outline)}
    for f in bm.faces:
        if f.normal.dot(BN) < 0:
            f.normal_flip()
        for loop in f.loops:
            loop[lay].uv = panel_uv(*uvmap[loop.vert])
    mesh_object("panel_face", bm, lod, [m["panel"]])
    edge = bmesh.new()
    fr = [edge.verts.new(pp(u, v, 0.0)) for (u, v) in outline]
    bk = [edge.verts.new(pp(u, v, -0.018)) for (u, v) in outline]
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        edge.faces.new((fr[i], bk[i], bk[j], fr[j]))
    back = edge.faces.new(bk[::-1])
    bmesh.ops.triangulate(edge, faces=[back], quad_method="BEAUTY", ngon_method="BEAUTY")
    mesh_object("panel_edge", edge, lod, [m["case"]], two_sided=True)

    # raised plates (bottom switch strip, breaker panel, trim box, placards): same panel texture, 2 mm proud
    def plate(name, poly, h=0.002, mat=None):
        bm = bmesh.new()
        lay = bm.loops.layers.uv.new("UVMap")
        top = [bm.verts.new(pp(u, v, h)) for (u, v) in poly]
        bot = [bm.verts.new(pp(u, v, 0.0)) for (u, v) in poly]
        f = bm.faces.new(top)
        if f.normal.dot(BN) < 0:
            f.normal_flip()
        sides = []
        for i in range(len(poly)):
            j = (i + 1) % len(poly)
            sf = bm.faces.new((bot[i], bot[j], top[j], top[i]))
            sides.append(sf)
        bmesh.ops.triangulate(bm, faces=[f], quad_method="BEAUTY", ngon_method="BEAUTY")
        bm.normal_update()
        pmap = {vv: p for vv, p in zip(top + bot, poly + poly)}
        for ff in bm.faces:
            for loop in ff.loops:
                loop[lay].uv = panel_uv(*pmap[loop.vert])
        return mesh_object(name, bm, lod, [mat or m["panel"]], two_sided=True)

    for pname, poly in LAYOUT["plates"].items():
        plate("plate_" + pname, [tuple(p) for p in poly], 0.0025 if pname in ("strip", "cbpanel", "trimbox") else 0.001)

    # ---------------- padded rim along the arch and glareshield wrapping round it to the walls / windshield --------
    arch = _arch_only(outline, E["v0"])
    normals = []
    for i, (u, v) in enumerate(arch):
        a = arch[max(i - 1, 0)]
        b = arch[min(i + 1, len(arch) - 1)]
        tu, tv = b[0] - a[0], b[1] - a[1]
        L = math.hypot(tu, tv) or 1.0
        normals.append((-tv / L, tu / L))
    RIM_R = 0.018
    rings = []
    segs = 14
    for (u, v), (nu, nv) in zip(arch, normals):
        c_u, c_v = u + nu * 0.011, v + nv * 0.011
        ring = []
        for k in range(segs):
            th = 2 * math.pi * k / segs
            ou, ov = nu * math.cos(th) * RIM_R, nv * math.cos(th) * RIM_R
            ring.append(pp(c_u + ou, c_v + ov, 0.003 + math.sin(th) * RIM_R * 1.15))
        rings.append(ring)
    rim = mesh_object("panel_rim", bm_loft(rings, cap_start=True, cap_end=True), lod, [m["rim"]])
    smooth(rim, 60.0)

    def inside(pt):
        x, y, z = pt
        sec = fsec(x, 0.010)
        if not (sec[1] < y < sec[0]):
            return False
        if abs(z) >= sec_halfwidth(fsec(x, WALL - 0.006), y):
            return False
        return y < sec_y_upper(sec, z)

    fwd = Vector((1.0, 0.0, 0.0))
    rows = []
    s_list = []
    NR = 7
    for (u, v), (nu, nv) in zip(arch, normals):
        # the glareshield is the arch carried straight forward (a hood over the instruments) up to the windshield or
        # the firewall; beyond the rim's sides the canopy glass stays open, as on the real aircraft
        A = Vector(pp_dcs(u + nu * 0.022, v + nv * 0.022, -0.006))
        d = (fwd + Vector((0.0, 0.06, 0.0))).normalized()
        s = 0.0
        while s < 0.7 and A.x + d.x * (s + 0.004) < 1.0 and inside(tuple(A + d * (s + 0.004))):
            s += 0.004
        lo, hi = s, s + 0.004
        for _ in range(8):
            mid = 0.5 * (lo + hi)
            if inside(tuple(A + d * mid)):
                lo = mid
            else:
                hi = mid
        s_list.append((A, d, max(lo + 0.003, 0.006)))
    # the hit distance jumps between neighbouring points where the ray grazes a wall: take the local maximum and
    # smooth it, so the glareshield edge runs evenly into the walls instead of a saw-tooth
    raw = [t[2] for t in s_list]
    n_ = len(raw)
    mx = [max(raw[max(0, i - 3):i + 4]) for i in range(n_)]
    sm = [sum(mx[max(0, i - 4):i + 5]) / len(mx[max(0, i - 4):i + 5]) for i in range(n_)]
    for (A, d, _), s in zip(s_list, sm):
        row = []
        for k in range(NR + 1):
            q = A + d * (s * k / NR)
            row.append(cp(q.x, q.y, q.z))
        rows.append(row)
    gs = bmesh.new()
    gv = [[gs.verts.new(p) for p in r] for r in rows]
    for i in range(len(gv) - 1):
        for k in range(NR):
            gs.faces.new((gv[i][k], gv[i + 1][k], gv[i + 1][k + 1], gv[i][k + 1]))
    gs.normal_update()
    up = D(0, 1, 0) - D(0, 0, 0)
    for f in gs.faces:
        if f.normal.dot(up) + 0.3 * f.normal.dot(BN) < 0:
            f.normal_flip()
    gso = mesh_object("glareshield", gs, lod, [m["hood"]], two_sided=True)
    smooth(gso, 50.0)
    # under-panel lip so the bottom edge reads as a thick moulding
    lip = []
    hw0 = P["outline"][0][1]
    for (u0_, u1_) in ((-hw0, hw0),):
        lip.append(placed(bm_box(Vector((-0.010, 0.5 * (u0_ + u1_), E["v0"] - 0.004)), (0.024, u1_ - u0_, 0.008)), 0, 0))
    mesh_object("panel_lower_lip", join_bms(lip), lod, [m["rim"]])

    # ---------------- cabin shell = the exterior surface moved inward (walls, floor pan, deck, rear fairing) -------
    def shell_inset(i, c, k):
        """wall inset, blended down to the glass inset round the canopy opening (a step from 6 to 30 mm between
        neighbouring vertices showed as a saw-tooth); always 6 mm or more inside the exterior's cabin lining"""
        return EDGE + (WALL - EDGE) * opening_blend(i, c)
    shell = mesh_object("cabin_shell", fus_mesh(lambda k: k == "skin", cp, shell_inset, flip=True, x_range=(-0.73, 1.02)),
                        lod, [m["cabin"]])
    smooth(shell, 50.0)
    mesh_object("firewall", bulkhead(1.01, WALL, cp, -1), lod, [m["case"]])
    mesh_object("rear_bulkhead", bulkhead(-0.72, WALL, cp, +1), lod, [m["cabin"]])
    # carpeted floor (carpet strip of the interior texture)
    FP, FUV = [], []
    for k in range(13):
        x = 0.98 - (0.98 + 0.70) * k / 12
        zf = surf_z(x, -0.30, WALL) - 0.004
        FP.append([cp(x, -0.30, -zf), cp(x, -0.30, zf)])
        FUV.append([(SEAT_UV["carpet"][0], k / 12), (SEAT_UV["carpet"][1], k / 12)])
    mesh_object("floor", bm_grid(FP, FUV, wrap=False, up=up), lod, [m["interior"]])
    _build_seats(lod, m)

    # ---------------- canopy glass seen from inside (same surface as the exterior glass, 6 mm in) -----------------
    gmat = lambda k: 1 if k[1] else 0
    gin = lambda i, c, k: GLASS
    hinge = cp(CANOPY_HINGE[0], CANOPY_HINGE[1], 0)
    can = mesh_object("ck_canopy", fus_mesh(lambda k: k != "skin", cp, gin, flip=True, uv=True, mat_fn=gmat),
                      lod, [m["glass"], m["frame"]], origin=hinge, two_sided=True)
    mesh_object("ck_canopy_rear_frame", edge_strip(cp, GLASS, -0.002, flip=True), lod, [m["frame"]], parent=can, two_sided=True)
    ax = signed_axis(hinge, D(0, 0, 1) - D(0, 0, 0), cp(0.90, 0.45, 0), D(0, 1, 0))
    anim_rotate(can, LAYOUT["anim"]["canopy"], "canopy", ax, [(0.0, 0.0), (1.0, CANOPY_OPEN_DEG)])

    # ---------------- avionics: G500 GDU 620, radio stack, Hobbs; screens and indicator connectors ----------------
    FACE_W = dict(G500=0.012, GMA340=0.009, GNS430=0.009, SL40=0.009, GTX330=0.009, HOBBS=0.004)
    DEV_BOX = dict(G500="G500", GNS430="GNS430", AUDIO_PANEL="GMA340", XPDR="GTX330", SL40="SL40")
    for bid, b in LAYOUT["boxes"].items():
        fw = FACE_W[bid]
        rr = 0.006 if bid == "G500" else 0.0025
        poly = _rrect(b["w"], b["h"], rr)
        if bid == "HOBBS":      # elongated hexagon bezel of the hour meter
            hw_, hh_ = b["w"] / 2, b["h"] / 2
            poly = [(-hw_, -hh_ * 0.35), (-hw_ * 0.78, -hh_), (hw_ * 0.78, -hh_), (hw_, -hh_ * 0.35), (hw_, hh_ * 0.35), (hw_ * 0.78, hh_),
                    (-hw_ * 0.78, hh_), (-hw_, hh_ * 0.35)]
        slab = _slab(poly, -0.10 if bid != "HOBBS" else -0.02, fw, uv_of(bid.lower()))
        mesh_object(bid.lower() + "_unit", placed(slab, b["u"], b["v"]), lod, [m["bezels"], m["case"]])
    qs = screen_quat()
    for dname, d in LAYOUT["displays"].items():
        fw = FACE_W[{"PFD": "G500", "MFD": "G500", "GNS": "GNS430", "SL40": "SL40", "GTX": "GTX330", "HOBBS": "HOBBS"}[dname]]
        su, sv, sw, sh = d["u"], d["v"], d["w"], d["h"]
        mesh_object(dname.lower() + "_screen", bm_quad([pp(su - sw / 2, sv - sh / 2, fw + 0.0003), pp(su + sw / 2, sv - sh / 2, fw + 0.0003),
                                                        pp(su + sw / 2, sv + sh / 2, fw + 0.0003), pp(su - sw / 2, sv + sh / 2, fw + 0.0003)]),
                    lod, [m["screen"]])
        cw = fw + 0.0008
        connector("PNT_%s_CENTER" % dname, lod, pp(su, sv, cw), (0.002, 0.002, 0.002), qs)
        connector("PNT_%s_DOWN" % dname, lod, pp(su, sv - sh / 2, cw), (0.002, 0.002, 0.002), qs)
        connector("PNT_%s_RIGHT" % dname, lod, pp(su + sw / 2, sv, cw), (0.002, 0.002, 0.002), qs)

    # ---------------- vents, 12 V socket ----------------
    for i, vt in enumerate(LAYOUT["vents"]):
        r = vt["r"]
        flange = _lathe([(r, 0.0), (r, 0.004), (r * 0.93, 0.008), (r * 0.80, 0.009), (r * 0.78, 0.004)], 48)
        ball = bm_sphere(Vector((0.003, 0, 0)), (r * 0.78, r * 0.78, r * 0.78), 40, 20)
        L_ = r * 0.55 + 0.022
        nozzle = _lathe([(r * 0.60, 0.0), (r * 0.60, L_ - 0.002), (r * 0.57, L_), (r * 0.49, L_), (r * 0.47, L_ - 0.002), (r * 0.47, 0.004)], 40)
        inner = bm_disc(Vector((0.004, 0, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), r * 0.47, 24)
        # louvre vane across the throat
        vane = bm_box(Vector((0.010, 0, 0)), (0.004, r * 0.92, 0.0012))
        side = -1.0 if vt["u"] < 0 else 1.0       # aim the barrel toward the middle of the cabin
        nz = join_bms([nozzle, inner, vane])
        bmesh.ops.rotate(nz, verts=nz.verts, cent=Vector((0.003, 0, 0)), matrix=Matrix.Rotation(math.radians(14 * side), 3, "Z"))
        ob = mesh_object("vent_%d" % i, placed(join_bms([flange, ball, nz]), vt["u"], vt["v"]), lod, [m["case"]])
        smooth(ob, 40.0)

    # ---------------- per-element geometry ----------------
    elements = LAYOUT["elements"]
    groups = {}
    for e in elements:
        if e["kind"] == "light":
            groups.setdefault(e.get("housing", round(e["u"], 4)), []).append(e)
    for gk, mem in groups.items():
        u0 = min(e["u"] - e["size"][0] / 2 for e in mem); u1 = max(e["u"] + e["size"][0] / 2 for e in mem)
        v0 = min(e["v"] - e["size"][1] / 2 for e in mem); v1 = max(e["v"] + e["size"][1] / 2 for e in mem)
        hu, hv = (u0 + u1) / 2, (v0 + v1) / 2
        mesh_object("ann_housing_%s" % gk, placed(_slab(_rrect(u1 - u0 + 0.0050, v1 - v0 + 0.0050, 0.0012, 2), 0.0, 0.0072), hu, hv),
                    lod, [m["case"], m["case"]])
        # the cap stands a little proud of the housing, with a dark parting line between the two legends
        mesh_object("ann_cap_%s" % gk, placed(_slab(_rrect(u1 - u0 + 0.0008, v1 - v0 + 0.0008, 0.0008, 2), 0.0072, 0.0074), hu, hv),
                    lod, [m["black"], m["black"]])
    for e in elements:
        k = e["kind"]
        eid = e["id"]
        if k == "gauge":
            _build_gauge(e, lod, m, placed)
        elif k == "light":
            sz = e["size"]
            w0 = 0.0075
            q = [pp(e["u"] - sz[0] / 2, e["v"] - sz[1] / 2, w0), pp(e["u"] + sz[0] / 2, e["v"] - sz[1] / 2, w0),
                 pp(e["u"] + sz[0] / 2, e["v"] + sz[1] / 2, w0), pp(e["u"] - sz[0] / 2, e["v"] + sz[1] / 2, w0)]
            mesh_object("lens_off_" + eid, bm_quad(q, uv=uv_of(eid + "_off")), lod, [m["ann"]])
            q2 = [p + BN * 0.0004 for p in q]
            lit = mesh_object("lens_lit_" + eid, bm_quad(q2, uv=uv_of(eid + "_lit")), lod, [m["ann_lit"]])
            anim_visible(lit, e["arg"], "ann_" + eid)
        elif k == "lamp":
            r = e["d"] / 2
            col = e["color"]
            hous = _lathe([(r + 0.0018, 0.0), (r + 0.0018, 0.004), (r + 0.0008, 0.0055), (r, 0.0055)], 20)
            mesh_object("lamp_housing_" + eid, placed(hous, e["u"], e["v"]), lod, [m["chrome"]])
            lens = bm_sphere(Vector((0.004, 0, 0)), (0.003, r, r), 20, 8)
            mesh_object("lamp_off_" + eid, placed(lens, e["u"], e["v"]), lod, [m["lamp_off_" + col]])
            lit = mesh_object("lamp_on_" + eid, placed(bm_sphere(Vector((0.0042, 0, 0)), (0.0031, r * 1.01, r * 1.01), 20, 8),
                                                        e["u"], e["v"]), lod, [m["lamp_on_" + col]])
            anim_visible(lit, e["arg"], "lamp_" + eid)
        elif k == "trimbar":
            sz = e["size"]
            w0 = 0.0028
            mesh_object("trim_scale", bm_quad([pp(e["u"] - sz[0], e["v"] - sz[1] / 2, w0), pp(e["u"] + sz[0], e["v"] - sz[1] / 2, w0),
                                               pp(e["u"] + sz[0], e["v"] + sz[1] / 2, w0), pp(e["u"] - sz[0], e["v"] + sz[1] / 2, w0)],
                                              uv=uv_of("trim_scale")), lod, [m["gauges"]])
            mover = empty("trim_mover", lod, pp(e["u"], e["v"], w0 + 0.0005))
            anim_translate(mover, e["arg"], "trim_ind", [(-1.0, BV * (-sz[1] * 0.45)), (0.0, (0, 0, 0)), (1.0, BV * (sz[1] * 0.45))])
            led = mesh_object("trim_led", bm_box(pp(e["u"], e["v"], w0 + 0.0005), (0.0008, sz[0] * 1.5, 0.0022), qp), lod, [m["led"]],
                              parent=mover)
            anim_visible(led, e["pwr_arg"], "trim_ind_pwr")
        elif k == "compass":
            _build_compass(e, lod, m, placed)
        elif k in ("cb_dummy", "cb_blank"):
            _build_cb(e, lod, m, placed, None)
        elif k == "mute":
            # audio MUTE plate: toggle switch on the left, square push-light on the right
            u, v = e["u"], e["v"]
            nut = _lathe([(0.0045, 0.0025), (0.0045, 0.0045), (0.0030, 0.0060), (0.0022, 0.0060)], 6)
            mesh_object("mute_nut", placed(nut, u - 0.012, v - 0.003), lod, [m["chrome"]])
            bat = bm_cyl(Vector((0.0105, 0.0, 0.0019)), Vector((0.92, 0.0, 0.38)).normalized(), 0.0013, 0.010, 10, 0.0009)
            mesh_object("mute_bat", placed(bat, u - 0.012, v - 0.003), lod, [m["chrome"]])
            lens = _slab(_rrect(0.0125, 0.0125, 0.001, 2), 0.0, 0.0050)
            mesh_object("mute_light", placed(lens, u + 0.009, v - 0.001, 0.001), lod, [m["screen"], m["case"]])
        elif k == "socket":
            r = e["d"] / 2
            ob = mesh_object("socket", placed(join_bms([_lathe([(r, 0.0), (r, 0.003), (r * 0.80, 0.005), (r * 0.62, 0.005), (r * 0.62, -0.01)], 28),
                                                         bm_disc(Vector((-0.008, 0, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), r * 0.62, 20)]),
                                                e["u"], e["v"]), lod, [m["case"]])
            smooth(ob, 40.0)
        elif k in ("rocker", "cb", "switch3", "key", "button", "button_dummy", "knob", "knob_static", "lever", "lever2", "slider"):
            _build_control(e, lod, m, placed, FACE_W, DEV_BOX)

    _build_console(lod, m, elements)
    _build_sticks_pedals(lod, m, elements)


# ---------------------------------------------------------------------------------- cockpit helpers
def _catmull(pts, n):
    out = []
    for i in range(len(pts) - 1):
        p0 = pts[max(i - 1, 0)]
        p1, p2 = pts[i], pts[i + 1]
        p3 = pts[min(i + 2, len(pts) - 1)]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(tuple(pts[-1]))
    return out


def _panel_outline(spec):
    """closed panel outline (u, v), counter-clockwise seen from the pilot: bottom edge left->right, then up the right
    side, over the arch and down the left side"""
    left = [(-hw, v) for v, hw in spec]                      # bottom -> top on the left
    right = [(hw, v) for v, hw in reversed(spec[:-1])]       # top -> bottom on the right
    curve = _catmull(left + right, 6)                        # left bottom -> arch -> right bottom
    return list(reversed(curve))                             # right bottom -> arch -> left bottom (CCW from the front)


def _arch_only(outline, v0):
    """the outline without the straight bottom edge, ordered left bottom -> arch -> right bottom"""
    return list(reversed(outline))


def _rrect(w, h, r, n=4):
    pts = []
    for cx, cy, a0 in ((w / 2 - r, -h / 2 + r, -90), (w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def _slab(poly, x0, x1, uv=None, bevel=0.0012):
    """prism in the local panel frame (x toward the pilot, y = u, z = v): front face with uv rect over the bbox (mat 0),
    bevelled front edge and sides (mat 1)"""
    bm = bmesh.new()
    lay = bm.loops.layers.uv.new("UVMap")
    ys = [p[0] for p in poly]
    zs = [p[1] for p in poly]
    y0, y1, z0, z1 = min(ys), max(ys), min(zs), max(zs)
    cy, cz = 0.5 * (y0 + y1), 0.5 * (z0 + z1)

    def shrink(p, d):
        sy = (abs(p[0] - cy) - d) / max(abs(p[0] - cy), 1e-6)
        sz = (abs(p[1] - cz) - d) / max(abs(p[1] - cz), 1e-6)
        return (cy + (p[0] - cy) * sy, cz + (p[1] - cz) * sz)
    front = [bm.verts.new(Vector((x1, *shrink(p, bevel)))) for p in poly]
    mid = [bm.verts.new(Vector((x1 - bevel, p[0], p[1]))) for p in poly]
    back = [bm.verts.new(Vector((x0, p[0], p[1]))) for p in poly]
    f = bm.faces.new(front)
    if f.normal.x < 0:
        f.normal_flip()
    if uv:
        u0, v0, u1, v1 = uv
        for loop in f.loops:
            y, z = loop.vert.co.y, loop.vert.co.z
            loop[lay].uv = (u0 + (u1 - u0) * (y - y0) / (y1 - y0), v0 + (v1 - v0) * (z - z0) / (z1 - z0))
    n = len(poly)
    for ring_a, ring_b in ((front, mid), (mid, back)):
        for i in range(n):
            j = (i + 1) % n
            sf = bm.faces.new((ring_a[i], ring_b[i], ring_b[j], ring_a[j]))
            sf.material_index = 1
    bm.normal_update()
    for sf in bm.faces:
        if sf.material_index == 1:
            c = sf.calc_center_median()
            if sf.normal.dot(Vector((0, c.y - cy, c.z - cz))) < 0 and abs(sf.normal.x) < 0.9:
                sf.normal_flip()
    bmesh.ops.triangulate(bm, faces=[f], quad_method="BEAUTY", ngon_method="BEAUTY")
    return bm


def _lathe(profile, segs=32):
    """surface of revolution about the local x axis; profile = [(radius, x)] ordered so the visible side is on the left
    (outer walls front-ward, front faces inward)"""
    bm = bmesh.new()
    rings = []
    for r, x in profile:
        rings.append([bm.verts.new(Vector((x, r * math.cos(2 * math.pi * k / segs), r * math.sin(2 * math.pi * k / segs))))
                      for k in range(segs)])
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            k2 = (k + 1) % segs
            try:
                bm.faces.new((a[k], a[k2], b[k2], b[k]))
            except ValueError:
                pass
    return bm


def _needle(e, nd, n_i, lod, m, w_face):
    pv = nd.get("pivot", (0, 0))
    piv = pp(e["u"] + pv[0], e["v"] + pv[1], w_face + 0.0012 + 0.0007 * n_i)
    L = nd["length"]
    w = nd.get("width", 1.0) * 0.0013
    a0 = math.radians(nd.get("start", 0.0))
    tipdir = BV * math.cos(a0) + BU * math.sin(a0)
    side = tipdir.cross(BN).normalized()
    bm = bmesh.new()
    pts = [piv - tipdir * (L * 0.22) + side * w * 1.4, piv + side * w, piv + tipdir * (L * 0.85) + side * w * 0.55, piv + tipdir * L,
           piv + tipdir * (L * 0.85) - side * w * 0.55, piv - side * w, piv - tipdir * (L * 0.22) - side * w * 1.4]
    vs = [bm.verts.new(p) for p in pts]
    f = bm.faces.new(vs)
    if f.normal.dot(BN) < 0:
        f.normal_flip()
    bmesh.ops.triangulate(bm, faces=[f])
    ob = mesh_object("needle_%s_%d" % (e["id"], n_i), bm, lod, [m["needle"]], origin=piv)
    span = nd.get("span", 360)
    out = nd["out"]
    if nd.get("cyclic") or abs(span) >= 359:
        anim_rotate_full(ob, nd["arg"], "needle_" + e["id"], -BN, cw=1.0 if span > 0 else -1.0, a0=out[0], a1=out[-1])
    else:
        anim_rotate(ob, nd["arg"], "needle_" + e["id"], -BN, [(out[0], 0.0), (out[-1], span)])
    return piv


def _build_gauge(e, lod, m, placed):
    eid = e["id"]
    r = e["d"] / 2
    style = e.get("style", "vdo")
    wf = 0.0035                                    # dial face depth (in front of the panel)
    mesh_object("face_" + eid, bm_disc(pp(e["u"], e["v"], wf), BN, BV, r, 56, uv_of(e["face"])), lod, [m["gauges"]])
    if style == "vdo":   # polished ring bezel, black case
        ring = _lathe([(r + 0.0035, 0.0), (r + 0.0035, 0.0045), (r + 0.0022, 0.0072), (r + 0.0002, 0.0072), (r - 0.0004, 0.0062),
                       (r - 0.0004, wf)], 48)
        ob = mesh_object("bezel_" + eid, placed(ring, e["u"], e["v"]), lod, [m["satin"]])
    else:                # standby instruments: black square-ish moulded bezel with a round opening
        ring = _lathe([(r + 0.0042, 0.0), (r + 0.0042, 0.0055), (r + 0.0028, 0.0085), (r + 0.0005, 0.0085), (r - 0.0006, 0.0070),
                       (r - 0.0006, wf)], 48)
        ob = mesh_object("bezel_" + eid, placed(ring, e["u"], e["v"]), lod, [m["case"]])
        for k in range(4):   # mounting screws
            a = math.radians(45 + 90 * k)
            s = bm_cyl(Vector((0.0062, (r + 0.0024) * math.cos(a), (r + 0.0024) * math.sin(a))), (1, 0, 0), 0.0011, 0.0016, 10)
            mesh_object("screw_%s_%d" % (eid, k), placed(s, e["u"], e["v"]), lod, [m["metal"]])
    smooth(ob, 35.0)
    hubs = []
    for n_i, nd in enumerate(e.get("needles", [])):
        piv = _needle(e, nd, n_i, lod, m, wf)
        hubs.append(piv)
    if hubs:
        pv = e["needles"][0].get("pivot", (0, 0))
        hub = bm_cyl(Vector((wf + 0.0035, 0, 0)), (1, 0, 0), 0.0022 if r > 0.027 else 0.0017, 0.0016, 16)
        mesh_object("hub_" + eid, placed(hub, e["u"] + pv[0], e["v"] + pv[1]), lod, [m["black"]])


def _build_compass(e, lod, m, placed):
    """panel-mounted wet compass: round housing toward the pilot, vertical card drum behind its window"""
    u, v = e["u"], e["v"]
    R = 0.018
    house = _lathe([(R + 0.004, 0.0), (R + 0.004, 0.030), (R + 0.002, 0.034), (R, 0.034), (R, 0.003)], 40)
    back = bm_disc(Vector((0.003, 0, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), R, 32)
    ob = mesh_object("compass_case", placed(join_bms([house, back]), u, v), lod, [m["case"]])
    smooth(ob, 35.0)
    # deviation card under the compass
    mesh_object("compass_devcard", bm_quad([pp(u - 0.020, v - 0.050, 0.0012), pp(u + 0.020, v - 0.050, 0.0012), pp(u + 0.020, v - 0.030, 0.0012),
                                            pp(u - 0.020, v - 0.030, 0.0012)], uv=uv_of("devcard")), lod, [m["gauges"]])
    c0 = pp(u, v, 0.017)
    card = bmesh.new()
    seg = 40
    lay = card.loops.layers.uv.new("UVMap")
    a = ATLAS["compass"]
    upv = D(0, 1, 0) - D(0, 0, 0)
    fwd_ = D(1, 0, 0) - D(0, 0, 0)
    right = upv.cross(fwd_) * -1
    lo_, hi_ = [], []
    rr, hh = 0.0125, 0.0065
    for s_ in range(seg + 1):
        # s = 0 faces the pilot, s increases to the pilot's right. A wet compass card reads 'backwards': at heading 000
        # N is under the lubber line, 330 to its right and E to its left; the strip is drawn in that order (see
        # gen_textures), so letters read normally and the card turns with the aircraft's heading.
        th = math.pi - 2 * math.pi * s_ / seg
        d = fwd_ * math.cos(th) + right * math.sin(th)
        lo_.append(card.verts.new(c0 + d * rr - upv * hh))
        hi_.append(card.verts.new(c0 + d * rr + upv * hh))
    for s_ in range(seg):
        f = card.faces.new((lo_[s_], lo_[s_ + 1], hi_[s_ + 1], hi_[s_]))
        for loop, (uu, vv) in zip(f.loops, [(s_ / seg, 0), ((s_ + 1) / seg, 0), ((s_ + 1) / seg, 1), (s_ / seg, 1)]):
            loop[lay].uv = (a["u0"] + (a["u1"] - a["u0"]) * uu, a["v0"] + (a["v1"] - a["v0"]) * vv)
    cob = mesh_object("compass_card", card, lod, [m["gauges"]], origin=c0, two_sided=True)
    anim_rotate_full(cob, e["arg"], "compass", upv, cw=1.0)
    lubber = bm_box(Vector((0.0335, 0, 0)), (0.0008, 0.0007, 0.016))
    mesh_object("compass_lubber", placed(lubber, u, v), lod, [m["orange"]])


def _cap_face(u, v, r, x, segs=20):
    """disc facing the pilot whose uv samples the panel texture at its own panel position (ratings printed there)"""
    E = P["extent"]
    bm = bmesh.new()
    lay = bm.loops.layers.uv.new("UVMap")
    pts = [(r * math.cos(2 * math.pi * k / segs), r * math.sin(2 * math.pi * k / segs)) for k in range(segs)]
    vs = [bm.verts.new(Vector((x, a, b))) for a, b in pts]
    f = bm.faces.new(vs)
    if f.normal.x < 0:
        f.normal_flip()
    for loop in f.loops:
        y, z = loop.vert.co.y, loop.vert.co.z
        loop[lay].uv = ((u + y - E["u0"]) / (E["u1"] - E["u0"]), (v + z - E["v0"]) / (E["v1"] - E["v0"]))
    return bm


def _build_cb(e, lod, m, placed, arg):
    u, v = e["u"], e["v"]
    if e["kind"] == "cb_blank":
        plug = _lathe([(0.0062, 0.0025), (0.0062, 0.0045), (0.0055, 0.0055), (0.0, 0.0056)], 24)
        ob = mesh_object("cbplug_" + e["id"], placed(plug, u, v), lod, [m["case"]])
        smooth(ob, 40.0)
        return
    nut = _lathe([(0.0058, 0.0025), (0.0058, 0.0045), (0.0052, 0.0055), (0.0042, 0.0055)], 6)
    mesh_object("cbnut_" + e["id"], placed(nut, u, v), lod, [m["metal"]])
    band = bm_cyl(Vector((0.0080, 0, 0)), (1, 0, 0), 0.0034, 0.0050, 14)
    mesh_object("cbband_" + e["id"], placed(band, u, v), lod, [m["cb_band"]])
    side = _lathe([(0.0042, 0.0055), (0.0042, 0.0118), (0.0038, 0.0128)], 20)
    face = _cap_face(u, v, 0.0038, 0.0128)
    ob = mesh_object("cb_" + e["id"], placed(join_bms([side, face]), u, v), lod, [m["black"], m["panel"]])
    for poly in ob.data.polygons:
        if poly.normal.dot(Vector(BN)) > 0.9 and len(poly.vertices) > 4:
            poly.material_index = 1
    smooth(ob, 40.0)
    if arg is not None:
        anim_translate(ob, arg, "cb_" + e["id"], [(0.0, (0, 0, 0)), (1.0, BN * 0.0055)])
        connector("PNT_" + e["id"], lod, pp(u, v, 0.010), (0.007, 0.0055, 0.0055), panel_quat())


def _build_control(e, lod, m, placed, FACE_W, DEV_BOX):
    k = e["kind"]
    eid = e["id"]
    qp = panel_quat()
    if "u" in e:
        u, v = e["u"], e["v"]
        fw = FACE_W.get(DEV_BOX.get(e.get("dev"), ""), 0.0)
        if e.get("dev") == "G500" or e.get("dev") in DEV_BOX:
            fw = FACE_W[DEV_BOX[e["dev"]]]
        w0 = e.get("w", 0.0)
        if k == "rocker":
            sw_, sh_ = e["size"]
            bez = _slab(_rrect(sw_ + 0.0032, sh_ + 0.0032, 0.0012, 2), 0.0, 0.0035)
            mesh_object("rbez_" + eid, placed(bez, u, v, 0.0025), lod, [m["case"], m["case"]])
            piv = pp(u, v, 0.0058)
            pad = bmesh.new()
            # paddle: flat face tilted so one end stands proud; local frame centred on the pivot
            hw_, hh_ = sw_ / 2, sh_ / 2
            prof = [(-hh_, 0.0), (-hh_, 0.0045), (-hh_ * 0.4, 0.0058), (hh_ * 0.4, 0.0058), (hh_, 0.0045), (hh_, 0.0)]
            ring_a = [pad.verts.new(Vector((x, -hw_, z))) for z, x in prof]
            ring_b = [pad.verts.new(Vector((x, hw_, z))) for z, x in prof]
            for i in range(len(prof) - 1):
                pad.faces.new((ring_a[i], ring_a[i + 1], ring_b[i + 1], ring_b[i]))
            pad.faces.new(ring_a[::-1])
            pad.faces.new(ring_b)
            bmesh.ops.recalc_face_normals(pad, faces=pad.faces)
            bmesh.ops.transform(pad, matrix=Matrix.Translation(piv) @ qp.to_matrix().to_4x4(), verts=pad.verts)
            mat = m["paddle_red"] if e.get("color") == "orange" else m["paddle"]
            ob = mesh_object("rocker_" + eid, pad, lod, [mat], origin=piv)
            ax = signed_axis(piv, BU, piv + BV * 0.01 + BN * 0.004, -BN)
            anim_rotate(ob, e["arg"], "rocker_" + eid, ax, [(0.0, -9.0), (1.0, 9.0)])
            connector("PNT_" + eid, lod, pp(u, v, 0.008), (0.006, sw_ / 2 + 0.001, sh_ / 2 + 0.001), qp)
        elif k == "cb":
            _build_cb(e, lod, m, placed, e["arg"])
        elif k == "switch3":     # flap selector: a big handle sliding up/down in a gated box (CRUISE / T/O / LDG)
            fb = LAYOUT["flap_box"]
            bu_, bv_, bw_, bh_ = fb["u"], fb["v"], fb["w"], fb["h"]
            # raised frame (4 bars) around a dark recess, with the gate slot on the right half
            t_ = 0.0035
            frame = [bm_box(Vector((0.0045, 0.0, bh_ / 2 - t_ / 2)), (0.009, bw_, t_)), bm_box(Vector((0.0045, 0.0, -bh_ / 2 + t_ / 2)), (0.009, bw_, t_)),
                     bm_box(Vector((0.0045, -bw_ / 2 + t_ / 2, 0.0)), (0.009, t_, bh_)), bm_box(Vector((0.0045, bw_ / 2 - t_ / 2, 0.0)), (0.009, t_, bh_)),
                     bm_box(Vector((0.0045, -bw_ / 2 + 0.017, 0.0)), (0.009, 0.0025, bh_))]
            mesh_object("flap_frame", placed(join_bms(frame), bu_, bv_, 0.0025), lod, [m["case"]])
            # recess floor samples the panel texture (gate labels CRUISE / T/O / LDG are printed there)
            rec = bmesh.new()
            lay = rec.loops.layers.uv.new("UVMap")
            E_ = P["extent"]
            cs_ = [(bu_ - bw_ / 2 + 0.002, bv_ - bh_ / 2 + 0.002), (bu_ + bw_ / 2 - 0.002, bv_ - bh_ / 2 + 0.002),
                   (bu_ + bw_ / 2 - 0.002, bv_ + bh_ / 2 - 0.002), (bu_ - bw_ / 2 + 0.002, bv_ + bh_ / 2 - 0.002)]
            f_ = rec.faces.new([rec.verts.new(pp(a_, b_, 0.0032)) for a_, b_ in cs_])
            if f_.normal.dot(BN) < 0:
                f_.normal_flip()
            for loop in f_.loops:
                for (a_, b_) in cs_:
                    if (loop.vert.co - pp(a_, b_, 0.0032)).length < 1e-6:
                        loop[lay].uv = ((a_ - E_["u0"]) / (E_["u1"] - E_["u0"]), (b_ - E_["v0"]) / (E_["v1"] - E_["v0"]))
            mesh_object("flap_recess", rec, lod, [m["panel"]])
            mesh_object("flap_slot", placed(bm_box(Vector((0.0012, 0.0, 0.0)), (0.0006, 0.0050, bh_ - 0.010)), u, v, 0.0025), lod, [m["black"]])
            tr = e.get("travel", 0.0135)
            piv = pp(u, v, 0.0025)
            handle = join_bms([bm_box(Vector((0.006, 0.0, 0.0)), (0.012, 0.004, 0.006)),
                               bm_box(Vector((0.0145, 0.0, 0.0)), (0.010, 0.022, 0.011)),
                               bm_box(Vector((0.0145, 0.0, 0.0062)), (0.008, 0.020, 0.0015))])
            bmesh.ops.transform(handle, matrix=Matrix.Translation(piv) @ qp.to_matrix().to_4x4(), verts=handle.verts)
            ob = mesh_object("flap_lever", handle, lod, [m["knob"]], origin=piv)
            anim_translate(ob, e["arg"], "flap_switch", [(0.0, BV * tr), (0.5, (0, 0, 0)), (1.0, BV * -tr)])
            connector("PNT_" + eid, lod, pp(u, v, 0.016), (0.008, 0.013, 0.020), qp)
        elif k == "key":
            ring = _lathe([(0.0135, 0.0), (0.0135, 0.0030), (0.0110, 0.0055), (0.0060, 0.0055), (0.0060, 0.0040)], 36)
            mesh_object("ign_bezel", placed(ring, u, v, 0.0025), lod, [m["chrome"]])
            barrel = bm_disc(Vector((0.0065, 0, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), 0.0062, 28)
            mesh_object("ign_barrel", placed(barrel, u, v, 0.0025), lod, [m["metal"]])
            piv = pp(u, v, 0.0025)
            key = join_bms([bm_box(Vector((0.010, 0, 0)), (0.008, 0.0016, 0.006)),
                            bm_box(Vector((0.020, 0, 0)), (0.014, 0.004, 0.022))])
            bmesh.ops.transform(key, matrix=Matrix.Translation(piv) @ qp.to_matrix().to_4x4(), verts=key.verts)
            ob = mesh_object("ignition_key", key, lod, [m["knob"]], origin=piv)
            anim_rotate(ob, e["arg"], "ignition", -BN, [(0.0, -60.0), (1.0, 60.0)])
            connector("PNT_" + eid, lod, pp(u, v, 0.018), (0.014, 0.014, 0.014), qp)
        elif k in ("button", "button_dummy"):
            sz = e.get("size", (0.008, 0.008))
            if e.get("cap"):
                piv = pp(u, v, fw + w0)
                ob = mesh_object("btn_" + eid, placed(bm_cyl(Vector((0.002, 0, 0)), (1, 0, 0), sz[0] / 2, 0.004, 16), u, v, fw + w0),
                                 lod, [m["knob"]], origin=piv)
            else:
                kuv = None
                if e.get("dev") in DEV_BOX:     # key face shows its own label from the faceplate texture
                    bid = DEV_BOX[e["dev"]]
                    b = LAYOUT["boxes"][bid]
                    a = ATLAS[bid.lower()]
                    fu = lambda x: a["u0"] + (x - (b["u"] - b["w"] / 2)) / b["w"] * (a["u1"] - a["u0"])
                    fv = lambda y: a["v0"] + (y - (b["v"] - b["h"] / 2)) / b["h"] * (a["v1"] - a["v0"])
                    kuv = (fu(u - sz[0] / 2), fv(v - sz[1] / 2), fu(u + sz[0] / 2), fv(v + sz[1] / 2))
                key = _slab(_rrect(sz[0], sz[1], min(sz) * 0.22, 2), 0.0, 0.0026, uv=kuv, bevel=0.0006)
                ob = mesh_object("btn_" + eid, placed(key, u, v, fw), lod, [m["bezels"] if kuv else m["knob"], m["knob"]])
            if k == "button_dummy":
                return
            anim_translate(ob, e["arg"], "btn_" + eid, [(0.0, (0, 0, 0)), (1.0, BN * -0.0012)])
            connector("PNT_" + eid, lod, pp(u, v, fw + w0 + 0.004), (0.004, sz[0] / 2 + 0.001, sz[1] / 2 + 0.001), qp)
        elif k in ("knob", "knob_static"):
            r = e.get("radius", 0.008)
            base_w = fw + w0
            L = 0.010 if r > 0.006 else 0.008
            prof = [(r, 0.0), (r, L * 0.85), (r * 0.88, L), (0.0005, L)]
            body = _lathe(prof, 28)
            # knurling: shallow ribs
            ribs = []
            nr = 20 if r > 0.006 else 14
            for j in range(nr):
                a = 2 * math.pi * j / nr
                ribs.append(bm_box(Vector((L * 0.42, r * math.cos(a), r * math.sin(a))), (L * 0.78, 0.0006, 0.0006)))
            mark = bm_box(Vector((L + 0.0002, 0, r * 0.55)), (0.0004, 0.0008, r * 0.7))
            knob = join_bms([body, mark] + ribs)
            for f in knob.faces:
                f.material_index = 0
            piv = pp(u, v, base_w)
            bmesh.ops.transform(knob, matrix=Matrix.Translation(piv) @ qp.to_matrix().to_4x4(), verts=knob.verts)
            ob = mesh_object("knob_" + eid, knob, lod, [m["knob"]], origin=piv)
            smooth(ob, 40.0)
            if k == "knob_static":
                return
            if e.get("absolute"):
                anim_rotate(ob, e["arg"], "knob_" + eid, -BN, [(0.0, -135.0), (1.0, 135.0)])
            else:
                anim_rotate_full(ob, e["arg"], "knob_" + eid, -BN)
            connector("PNT_" + eid, lod, pp(u, v, base_w + L * 0.6), (L * 0.6, r + 0.0015, r + 0.0015), qp)


def _console_profile(C):
    """console side profile in aircraft (x, y): front top, knee, rear top, rear bottom, front bottom"""
    return [(C["x_front"], C["y_front_top"]), (C["x_knee"], C["y_knee"]), (C["x_rear"], C["y_rear_top"]),
            (C["x_rear"], -0.31), (C["x_front"] + 0.02, -0.31)]


def _build_console(lod, m, elements):
    C = LAYOUT["console"]
    hw = C["half_w"]
    prof = _console_profile(C)
    bm = bmesh.new()
    L = [bm.verts.new(cp(x, y, -hw)) for x, y in prof]
    R = [bm.verts.new(cp(x, y, hw)) for x, y in prof]
    n = len(prof)
    side_faces = []
    for i in range(n):
        j = (i + 1) % n
        side_faces.append(bm.faces.new((L[i], L[j], R[j], R[i])))
    bm.faces.new(L[::-1])
    bm.faces.new(R)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # round the top: bevel every edge of the upper face, the quadrant face and the rear face (not the floor / panel)
    edges = set()
    for fi in (0, 1, 2):
        for e in side_faces[fi].edges:
            edges.add(e)
    low = cp(0, -0.30, 0).z
    edges = [e for e in edges if not all(v.co.z < low + 0.002 for v in e.verts)]
    try:
        bmesh.ops.bevel(bm, geom=edges, offset=0.008, segments=4, profile=0.5, affect="EDGES", clamp_overlap=True)
    except TypeError:
        bmesh.ops.bevel(bm, geom=edges, offset=0.008, segments=4, profile=0.5, vertex_only=False, clamp_overlap=True)
    ob = mesh_object("console", bm, lod, [m["console"]])
    smooth(ob, 35.0)
    # face plates (textured): upper (heat / air / parking brake) and lower (quadrant), screwed on 1.2 mm proud
    (xa, ya), (xb, yb), (xc, yc) = prof[0], prof[1], prof[2]
    for name, (x0, y0), (x1, y1), inset in (("console_upper", (xa, ya), (xb, yb), 0.010), ("console_lower", (xb, yb), (xc, yc), 0.012)):
        dx, dy = x1 - x0, y1 - y0
        Ln = math.hypot(dx, dy)
        tx, ty = dx / Ln, dy / Ln
        nx, ny = -ty, tx
        if ny < 0:
            nx, ny = -nx, -ny
        o = 0.0012
        p = lambda s_, z: cp(x0 + tx * s_ + nx * o, y0 + ty * s_ + ny * o, z)
        s0, s1 = inset, Ln - inset
        zz = hw - 0.010
        mesh_object(name, bm_quad([p(s1, -zz), p(s1, zz), p(s0, zz), p(s0, -zz)], uv=uv_of(name)), lod, [m["bezels"]])
    # friction lock knob on the left wall of the quadrant
    fx = xb + (xc - xb) * 0.30
    fy = yb + (yc - yb) * 0.30 - 0.030
    out = D(0, 0, -1) - D(0, 0, 0)
    base = cp(fx, fy, -hw)
    ribs = [bm_cyl(base + out * 0.012, out, 0.0135, 0.016, 28)]
    for k in range(18):
        a = 2 * math.pi * k / 18
        ribs.append(bm_box(base + out * 0.012 + (D(math.cos(a) * 0.0135, math.sin(a) * 0.0135, 0) - D(0, 0, 0)), (0.0015, 0.0015, 0.016)))
    ribs.append(bm_cyl(base + out * 0.002, out, 0.007, 0.004, 16))
    mesh_object("friction_knob", join_bms(ribs), lod, [m["knob"]])
    for e in elements:
        if "pos" in e and e["kind"] in ("slider", "lever", "lever2"):
            _build_console_control(e, lod, m, prof)


def _face_frame(p0, p1):
    """Blender vectors for a console face from profile point p0 to p1: t (along, p0 -> p1), nrm (out), b (lateral +z)"""
    t = (D(p1[0] - p0[0], p1[1] - p0[1], 0) - D(0, 0, 0)).normalized()
    nrm = (D(-(p1[1] - p0[1]), p1[0] - p0[0], 0) - D(0, 0, 0)).normalized()
    if nrm.dot(D(0, 1, 0) - D(0, 0, 0)) < 0:
        nrm = -nrm
    b = D(0, 0, 1) - D(0, 0, 0)
    return t, nrm, b


def _barrel(c, axis, r, length, segs=24):
    """cylinder with domed ends"""
    a = Vector(axis).normalized()
    parts = [bm_cyl(c, a, r, length - r, segs)]
    for sg in (-1, 1):
        sph = bm_sphere(c + a * (sg * (length - r) / 2), (r, r, r), segs, 10)
        parts.append(sph)
    return join_bms(parts)


def _build_console_control(e, lod, m, prof):
    k = e["kind"]
    eid = e["id"]
    pos = Vector(e["pos"])
    c0 = cp(pos.x, pos.y, pos.z)
    if k == "slider":
        t, nrm, b = _face_frame(prof[0], prof[1])
        qs = Quaternion(Matrix((nrm, t, b)).transposed().to_quaternion())
        tr = e.get("travel", 0.05)
        mid = c0 + t * (tr / 2)
        # slot with a black brush seal
        mesh_object("slot_" + eid, bm_box(mid + nrm * 0.0016, (0.0008, tr + 0.010, 0.0042), qs), lod, [m["black"]])
        knob = e.get("knob")
        if knob == "brake":
            stem = bm_box(c0 + nrm * 0.011, (0.022, 0.0045, 0.0045), qs)
            grip = _barrel(c0 + nrm * 0.024, b, 0.0075, 0.034, 20)
            cap = bm_cyl(c0 + nrm * 0.024 + b * 0.0175, b, 0.0045, 0.002, 16)
            ob = mesh_object("slider_" + eid, stem, lod, [m["satin"]], origin=c0)
            mesh_object("slider_grip_" + eid, grip, lod, [m["knob"]], parent=ob)
            mesh_object("slider_cap_" + eid, cap, lod, [m["red"]], parent=ob)
            kpos = c0 + nrm * 0.024
        else:
            stem = bm_box(c0 + nrm * 0.006, (0.012, 0.0035, 0.0035), qs)
            ob = mesh_object("slider_" + eid, stem, lod, [m["satin"]], origin=c0)
            kn = _barrel(c0 + nrm * 0.0135, b, 0.0062, 0.022, 20)
            ko = mesh_object("slider_knob_" + eid, kn, lod, [m["chrome"]], parent=ob)
            smooth(ko, 40.0)
            kpos = c0 + nrm * 0.0135
        anim_translate(ob, e["arg"], "slider_" + eid, [(0.0, (0, 0, 0)), (1.0, t * tr)])
        connector("PNT_" + eid, lod, kpos + t * (tr * 0.5), (0.012, tr / 2 + 0.010, 0.020), qs)
    elif k == "lever":
        t, nrm, b = _face_frame(prof[1], prof[2])          # t points aft along the quadrant
        knob = e.get("knob")
        H = {"power": 0.042, "red": 0.040, "altair": 0.030}.get(knob, 0.040)
        DEPTH = 0.085
        pivot = c0 - nrm * DEPTH
        ql = Quaternion(Matrix((nrm, t, b)).transposed().to_quaternion())
        # flat lever arm from the pivot (under the quadrant face) up through the slot
        arm = bm_box(pivot + nrm * ((DEPTH + H) / 2), (DEPTH + H - 0.006, 0.0065, 0.0042), ql)
        lev = mesh_object("lever_" + eid, arm, lod, [m["satin"]], origin=pivot)
        top = c0 + nrm * H
        if knob == "power":
            # chrome barrel grip across the lever, offset toward the pilot (left)
            g = _barrel(top - b * 0.010, b, 0.0105, 0.046, 28)
            ko = mesh_object("lever_knob_" + eid, g, lod, [m["chrome"]], parent=lev)
            band = bm_cyl(top - b * 0.010, b, 0.0108, 0.014, 28)
            mesh_object("lever_band_" + eid, band, lod, [m["knob"]], parent=lev)
        elif knob == "red":
            body = bm_box(top + nrm * 0.002, (0.030, 0.020, 0.017), ql)
            ribs = [bm_box(top + nrm * 0.002 + t * (-0.008 + 0.004 * r) + b * (sg * 0.0088), (0.026, 0.0018, 0.0016), ql)
                    for r in range(5) for sg in (-1, 1)]
            ko = mesh_object("lever_knob_" + eid, join_bms([body] + ribs), lod, [m["red"]], parent=lev)
        else:
            g = _barrel(top, b, 0.0072, 0.020, 20)
            ko = mesh_object("lever_knob_" + eid, g, lod, [m["knob"]], parent=lev)
        smooth(ko, 40.0)
        sw = e.get("swing", (-28, 28))
        travel = DEPTH * math.tan(math.radians(max(abs(sw[0]), abs(sw[1])))) * 2 + 0.012
        mesh_object("lslot_" + eid, bm_box(c0 + nrm * 0.0016, (0.0008, travel, 0.0045), ql), lod, [m["black"]])
        ax = signed_axis(pivot, D(0, 0, 1) - D(0, 0, 0), pivot + nrm * 0.1, D(1, 0, 0))
        anim_rotate(lev, e["arg"], "lever_" + eid, ax, [(0.0, sw[0]), (1.0, sw[1])])
        reach = (DEPTH + H) * math.tan(math.radians(max(abs(sw[0]), abs(sw[1]))))
        connector("PNT_" + eid, lod, top, (0.014, reach + 0.014, 0.016), ql)
    elif k == "lever2":
        motion = e.get("motion", "pull")
        if motion == "pull_side":
            sd = e.get("side", 1)
            out = D(0, 0, sd) - D(0, 0, 0)
            base = c0
            shaft = bm_cyl(base + out * 0.012, out, 0.0035, 0.024, 10)
            grip = bm_box(base + out * 0.026, (0.010, 0.040, 0.012)) if eid == "FUEL_VALVE" else bm_box(base + out * 0.026, (0.034, 0.012, 0.014))
            col = m["red"] if eid == "FUEL_VALVE" else m["knob"]
            ob = mesh_object("handle_" + eid, join_bms([shaft, grip]), lod, [col])
            anim_translate(ob, e["arg"], eid.lower(), [(0.0, (0, 0, 0)), (1.0, out * 0.030)])
            esc = bm_disc(base + out * 0.0005, out, D(0, 1, 0) - D(0, 0, 0), 0.011, 20)
            mesh_object("escutcheon_" + eid, esc, lod, [m["chrome"]])
            connector("PNT_" + eid, lod, base + out * 0.026, (0.025, 0.025, 0.025))
        else:   # canopy handle
            ob = mesh_object("lever_" + eid, bm_box(c0 + (D(0.0, 0.005, 0.025) - D(0, 0, 0)), (0.012, 0.05, 0.008)), lod, [m["red"]],
                             origin=c0)
            anim_rotate(ob, e["arg"], eid.lower(), (0, 0, 1), [(0.0, 0.0), (1.0, 90.0)])
            connector("PNT_" + eid, lod, c0, (0.03, 0.03, 0.03))


def _grip_rings(base, lean):
    """anatomical stick grip: elliptical sections, fuller at the palm, with a forward-leaning head"""
    rings = []
    secs = [(0.000, 0.0110, 0.0110), (0.010, 0.0135, 0.0125), (0.030, 0.0175, 0.0150), (0.055, 0.0185, 0.0160),
            (0.080, 0.0170, 0.0150), (0.098, 0.0175, 0.0155), (0.112, 0.0185, 0.0165), (0.124, 0.0160, 0.0150),
            (0.132, 0.0100, 0.0095), (0.135, 0.0030, 0.0030)]
    for h, rx, rz in secs:
        c = base + lean * h + (D(0.0, 0.0, 0.0) - D(0, 0, 0))
        fwd_off = D(0.006 * (h / 0.135) ** 2, 0, 0) - D(0, 0, 0)
        ring = []
        for k in range(20):
            a = 2 * math.pi * k / 20
            ring.append(c + fwd_off + (D(math.cos(a) * rx, 0, math.sin(a) * rz) - D(0, 0, 0)))
        rings.append(ring)
    return rings


def _build_sticks_pedals(lod, m, elements):
    trim = [e for e in elements if e["id"] == "TRIM_SW"]
    for side in (-1, 1):
        z = side * 0.27
        piv = cp(0.40, -0.12, z)
        sp = empty("stick_pitch_%d" % side, lod, piv)
        anim_rotate(sp, LAYOUT["anim"]["stick_pitch"], "stick_pitch",
                    signed_axis(piv, D(0, 0, 1) - D(0, 0, 0), piv + D(0, 0.4, 0) - D(0, 0, 0), D(-1, 0, 0)),
                    [(-1.0, -12.0), (0.0, 0.0), (1.0, 12.0)])
        sr = empty("stick_roll_%d" % side, lod, piv, parent=sp)
        anim_rotate(sr, LAYOUT["anim"]["stick_roll"], "stick_roll",
                    signed_axis(piv, D(1, 0, 0) - D(0, 0, 0), piv + D(0, 0.4, 0) - D(0, 0, 0), D(0, 0, 1)),
                    [(-1.0, -15.0), (0.0, 0.0), (1.0, 15.0)])
        lean = (D(-0.08, 1, 0) - D(0, 0, 0)).normalized()
        mesh_object("stick_shaft_%d" % side, bm_cyl(piv + lean * 0.135, lean, 0.0095, 0.27, 14), lod, [m["case"]], parent=sr)
        rings = []
        ax_ = lean.orthogonal().normalized()
        bx_ = lean.cross(ax_)
        for k in range(13):
            h = -0.012 + 0.085 * k / 12
            r = 0.052 - 0.040 * (k / 12) ** 0.8 + 0.004 * math.sin(k * 2.2) * (1 - k / 12)
            ring = []
            for j in range(24):
                a = 2 * math.pi * j / 24
                rr = r * (1 + 0.06 * math.sin(a * 5 + k) * (1 - k / 12))
                ring.append(piv + lean * h + ax_ * (math.cos(a) * rr) + bx_ * (math.sin(a) * rr))
            rings.append(ring)
        bo = mesh_object("stick_boot_%d" % side, bm_loft(rings, False, False), lod, [m["leather"]], parent=sr)
        smooth(bo, 60.0)
        gb = piv + lean * 0.26
        grip = mesh_object("stick_grip_%d" % side, bm_loft(_grip_rings(gb, lean), True, True), lod, [m["knob"]], parent=sr)
        smooth(grip, 60.0)
        top = gb + lean * 0.128 + (D(0.004, 0, 0) - D(0, 0, 0))
        # push-to-talk button on the front of each grip
        mesh_object("stick_ptt_%d" % side, bm_cyl(gb + lean * 0.075 + (D(0.017, 0, 0) - D(0, 0, 0)), D(1, 0, 0) - D(0, 0, 0), 0.004, 0.004, 12),
                    lod, [m["red"]], parent=sr)
        if trim and side == -1:
            e = trim[0]
            rk = mesh_object("trim_rocker", bm_box(top + (D(0, 0.004, 0) - D(0, 0, 0)), (0.016, 0.006, 0.009)), lod, [m["case"]],
                             origin=top, parent=sr)
            ax = signed_axis(top, D(0, 0, 1) - D(0, 0, 0), top + D(0.008, 0.004, 0) - D(0, 0, 0), D(0, -1, 0))
            anim_rotate(rk, e["arg"], "trim_rocker", ax, [(-1.0, 14.0), (0.0, 0.0), (1.0, -14.0)])
            connector("PNT_" + e["id"], lod, top + (D(0, 0.005, 0) - D(0, 0, 0)), (0.012, 0.010, 0.010), parent=sr)
        for pside, brk_arg in ((-1, LAYOUT["anim"]["brake_l"]), (1, LAYOUT["anim"]["brake_r"])):
            pz = z + pside * 0.09
            ped = empty("pedal_%d_%d" % (side, pside), lod, cp(0.98, -0.22, pz))
            anim_translate(ped, LAYOUT["anim"]["pedals"], "pedals", [(-1.0, D(0.05 * pside, 0, 0) - D(0, 0, 0)), (0.0, (0, 0, 0)),
                                                                     (1.0, D(-0.05 * pside, 0, 0) - D(0, 0, 0))])
            toe = empty("toe_%d_%d" % (side, pside), lod, cp(0.98, -0.28, pz), parent=ped)
            anim_rotate(toe, brk_arg, "toe_brake", D(0, 0, 1) - D(0, 0, 0), [(0.0, 0.0), (1.0, -15.0)])
            # pedal: cast frame with a ribbed black tread, leaning forward 22 deg, on an arm from the pivot below
            tilt = Quaternion(D(0, 0, 1) - D(0, 0, 0), math.radians(-22))
            fc = cp(0.995, -0.175, pz)
            fwd_ = tilt @ (D(1, 0, 0) - D(0, 0, 0))
            upv = tilt @ (D(0, 1, 0) - D(0, 0, 0))
            frame_ = bm_box(fc, (0.010, 0.080, 0.125), tilt)
            tread = [bm_box(fc - fwd_ * 0.0065 + upv * (-0.050 + 0.0125 * r), (0.004, 0.066, 0.007), tilt) for r in range(9)]
            arm = bm_box(cp(1.010, -0.245, pz), (0.012, 0.016, 0.11), Quaternion(D(0, 0, 1) - D(0, 0, 0), math.radians(-10)))
            pl = mesh_object("pedal_plate_%d_%d" % (side, pside), join_bms([frame_, arm]), lod, [m["satin"]], parent=toe)
            mesh_object("pedal_tread_%d_%d" % (side, pside), join_bms(tread), lod, [m["knob"]], parent=toe)


# ---------------------------------------------------------------------------------- seats, harness, console
# interior texture atlas (da20_seat): leather seat map, harness webbing strip, carpet strip (u ranges)
SEAT_UV = dict(leather=(0.0, 0.75), webbing=(0.765, 0.855), carpet=(0.87, 1.0))


def _sstep(a, b, x):
    if a == b:
        return 1.0 if x >= a else 0.0
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def bm_grid(P, UV, wrap=True, cap=False, up=None):
    """quad grid from rows of points P[i][j] with UVs; wrap closes each row into a ring"""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    V = [[bm.verts.new(p) for p in row] for row in P]
    n = len(P[0])
    for i in range(len(P) - 1):
        for j in range(n if wrap else n - 1):
            j2 = (j + 1) % n
            try:
                f = bm.faces.new((V[i][j], V[i][j2], V[i + 1][j2], V[i + 1][j]))
            except ValueError:
                continue
            for loop, (a, b) in zip(f.loops, ((i, j), (i, j2), (i + 1, j2), (i + 1, j))):
                loop[uvl].uv = UV[a][b]
    if cap:
        for row in (V[0], V[-1][::-1]):
            try:
                bm.faces.new(row)
            except ValueError:
                pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if up is not None:
        bm.normal_update()
        if sum(f.normal.dot(up) for f in bm.faces) < 0:
            for f in bm.faces:
                f.normal_flip()
    return bm


class SeatShape:
    """DA20 seat: a padded surface over a side profile (front lip -> cushion -> crease -> backrest), with side
    bolsters, rolled edges, sewn seams, the stick well in the cushion; clamped inside the cabin wall"""

    def __init__(self, spec, detail=True, inset=0.0, wall=0.034):
        self.S, self.detail, self.inset, self.wall = spec, detail, inset, wall
        pts = [tuple(p) for p in spec["path"]]
        dense = []
        for i in range(len(pts) - 1):                 # Catmull-Rom over (x, y, hw, bolster)
            p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
            for k in range(40):
                t = k / 40.0
                dense.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t * t
                                          + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t ** 3) for j in range(4)))
        dense.append(pts[-1])
        L = [0.0]
        for a, b in zip(dense, dense[1:]):
            L.append(L[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
        self.L = L[-1]
        self.F = [l / self.L for l in L]
        self.D = dense

    def base(self, f):
        F, Dn = self.F, self.D
        i = min(max(bisect.bisect_left(F, f), 1), len(F) - 1)
        t = (f - F[i - 1]) / max(1e-9, F[i] - F[i - 1])
        a, b = Dn[i - 1], Dn[i]
        x, y, hw, bol = (a[j] + (b[j] - a[j]) * t for j in range(4))
        tx, ty = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = ty / ln, -tx / ln          # normal toward the occupant
        return x - nx * self.inset, y - ny * self.inset, hw, bol, nx, ny

    def height(self, f, w, x, dz):
        S = self.S
        aw = abs(w)
        _, _, hw, bol, _, _ = self.base(f)
        panel = S["panel"]
        pad = S["pad"] * _sstep(0.0, 0.075, f) * (1.0 - 0.7 * _sstep(0.95, 1.0, f))
        if self.inset:
            pad *= 0.72
        h = pad + bol * _sstep(panel + 0.02, panel + 0.22, aw)
        r = min(1.0, max(0.0, (aw - 0.84) / 0.16))
        roll = math.sqrt(max(0.0, 1.0 - r * r))
        h *= roll
        if f < S["crease"]:                   # stick well
            sx, rr = S["stick"]
            d = math.hypot(x - sx, dz)
            h -= (0.058 if self.detail else 0.05) * _sstep(rr * 1.3, rr * 0.55, d)
        if self.detail:
            inner = 1.0 - _sstep(panel - 0.02, panel + 0.06, aw)
            for sf in S["seams"]:
                h -= 0.0055 * math.exp(-(((f - sf) * self.L) / 0.0045) ** 2) * inner
            h -= 0.016 * math.exp(-(((f - S["crease"]) * self.L) / 0.011) ** 2) * roll
            if f > 0.10:
                h -= 0.0045 * math.exp(-(((aw - panel) * hw) / 0.0035) ** 2) * roll
        return h

    def point(self, f, w, side, lift=0.0):
        """DCS (x, y, z) of the seat surface (lift = extra offset along the profile normal)"""
        x, y, hw, bol, nx, ny = self.base(f)
        zc = self.S["zc"]
        dz = w * hw
        stick_dz = 0.27 - zc
        h = self.height(f, w, x, dz - stick_dz) + lift
        X, Y = x + nx * h, y + ny * h
        z = zc + dz
        lim = surf_z(X, Y, self.wall)
        if z > lim:
            z = lim
        return Vector((X, Y, side * z))

    def normal(self, f, w, side, e=0.004):
        a = self.point(min(1.0, f + e), w, side) - self.point(max(0.0, f - e), w, side)
        b = self.point(f, min(1.0, w + e * 4), side) - self.point(f, max(-1.0, w - e * 4), side)
        n = a.cross(b) if side > 0 else b.cross(a)
        n.normalize()
        x, y, hw, bol, nx, ny = self.base(f)
        if n.dot(Vector((nx, ny, 0))) < 0:
            n = -n
        return n

    def fs(self, nf):
        out = set(round(k / nf, 5) for k in range(nf + 1))
        if self.detail:
            for sf in self.S["seams"] + [self.S["crease"]]:
                for k in range(-5, 6):
                    out.add(round(sf + k * 0.0025, 5))
        return sorted(v for v in out if 0.0 <= v <= 1.0)

    def ws(self, nw):
        out = set(round(-1 + 2 * k / nw, 5) for k in range(nw + 1))
        for c in (0.86, 0.9, 0.94, 0.97, 0.99):
            out.update((c, -c))
        if self.detail:
            pn = self.S["panel"]
            for k in range(-3, 4):
                out.update((round(pn + k * 0.012, 5), round(-pn - k * 0.012, 5)))
        return sorted(out)

    def mesh(self, side, xf, nf=200, nw=36, back=0.022):
        u0, u1 = SEAT_UV["leather"]
        ws = self.ws(nw)
        P, UV = [], []
        for f in self.fs(nf):
            x, y, hw, bol, nx, ny = self.base(f)
            top = [self.point(f, w, side) for w in ws]
            bx, by = x - nx * back, y - ny * back
            bot = []
            for w in ws[::-1]:
                z = self.S["zc"] + w * hw * 0.985
                z = min(z, surf_z(bx, by, self.wall))
                bot.append(Vector((bx, by, side * z)))
            P.append([xf(p.x, p.y, p.z) for p in top + bot])
            uw = [u0 + (u1 - u0) * (w * side + 1) / 2 for w in ws]
            UV.append([(u, f) for u in uw] + [(u, f) for u in uw[::-1]])
        return bm_grid(P, UV, wrap=True, cap=True)


def _ribbon(pts, norms, width, uv_u, xf, v_scale=1.5):
    """flat strap following pts (DCS Vectors) with surface normals; UV v runs along the strap length"""
    P, UV = [], []
    s = 0.0
    for i, p in enumerate(pts):
        if i:
            s += (p - pts[i - 1]).length
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        l = norms[i].cross(t).normalized() * (width / 2)
        P.append([xf(*(p - l)), xf(*(p + l))])
        UV.append([(uv_u[0], s / v_scale), (uv_u[1], s / v_scale)])
    avg = Vector((0, 0, 0))
    for nn in norms:
        avg += nn
    return bm_grid(P, UV, wrap=False, up=xf(*avg) - xf(0, 0, 0))


def _frame_quat(fwd, nrm):
    """quaternion turning Blender local x -> fwd, z -> nrm (both Blender vectors)"""
    x = fwd.normalized()
    z = (nrm - x * nrm.dot(x)).normalized()
    y = z.cross(x)
    return Matrix((x, y, z)).transposed().to_quaternion()


def _build_seats(lod, m):
    S = LAYOUT["seat"]
    shape = SeatShape(S)
    web = SEAT_UV["webbing"]
    for side in (-1, 1):
        ob = mesh_object("seat_%d" % side, shape.mesh(side, cp), lod, [m["interior"]])
        smooth(ob, 50.0)
        # seat tub under the cushion, down to the floor
        rows, uvr = [], []
        for k in range(16):
            f = S["crease"] * k / 15
            x, y, hw, bol, nx, ny = shape.base(f)
            yt = y - ny * 0.020
            pts = []
            for (zz, yy) in ((-1, -0.305), (-1, yt), (1, yt), (1, -0.305)):
                z = S["zc"] + zz * hw * 0.98
                z = min(z, surf_z(x, yy, 0.034))
                pts.append(cp(x, yy, side * z))
            rows.append(pts)
            uvr.append([(0.70, f), (0.72, f), (0.73, f), (0.745, f)])
        mesh_object("seat_tub_%d" % side, bm_grid(rows, uvr, wrap=True, cap=True), lod, [m["interior"]])
        # harness guide blocks at the top of the backrest (the shoulder straps come through them)
        xt, yt_, hwt, _, nxt, nyt = shape.base(0.985)
        for ws_ in (-0.42, 0.42):
            c = Vector((xt - nxt * 0.035, yt_ - nyt * 0.035 + 0.015, side * (S["zc"] + ws_ * hwt)))
            q = _frame_quat(D(nyt, -nxt, 0) - D(0, 0, 0), D(nxt, nyt, 0) - D(0, 0, 0))
            blk = mesh_object("harness_guide_%d_%d" % (side, int(ws_ * 10)), bm_box(cp(*c), (0.075, 0.07, 0.05), q), lod, [m["trim"]])
            smooth(blk, 30.0)
        # 4-point harness lying on the empty seat: shoulder straps down the backrest to the buckle, lap belts from
        # the seat sides at the crease
        fb = 0.43
        def strap(name, fw, width, lift):
            n = 48
            fw_d = _catmull(fw, max(2, n // (len(fw) - 1)))
            pts = [shape.point(f, w, side, lift) for f, w in fw_d]
            nor = [shape.normal(f, w, side, 0.02) for f, w in fw_d]
            mesh_object(name, _ribbon(pts, nor, width, web, cp), lod, [m["interior"]], two_sided=True)
        for sgn in (-1, 1):
            w0 = sgn * side
            strap("harness_sh_%d_%d" % (side, sgn), [(0.975, 0.42 * w0), (0.92, 0.36 * w0), (0.80, 0.27 * w0), (0.66, 0.18 * w0),
                                                     (0.57, 0.12 * w0), (0.52, 0.08 * w0), (fb + 0.03, 0.05 * w0)], 0.044, 0.008)
            strap("harness_lap_%d_%d" % (side, sgn), [(S["crease"] - 0.014, 0.66 * w0), (S["crease"] - 0.026, 0.56 * w0),
                                                      (0.465, 0.48 * w0), (fb + 0.006, 0.22 * w0), (fb, 0.08 * w0)], 0.048, 0.010)
            # adjuster buckles on the shoulder straps
            f_a = 0.74
            pa = shape.point(f_a, 0.23 * w0, side, 0.011)
            na = shape.normal(f_a, 0.23 * w0, side)
            ta = shape.point(f_a + 0.01, 0.23 * w0, side) - shape.point(f_a - 0.01, 0.23 * w0, side)
            mesh_object("harness_adj_%d_%d" % (side, sgn), bm_box(cp(*pa), (0.022, 0.052, 0.005), _frame_quat(Dv(ta), Dv(na))),
                        lod, [m["chrome"]])
        pb = shape.point(fb, 0.0, side, 0.016)
        nb = shape.normal(fb, 0.0, side)
        tb = shape.point(fb + 0.01, 0.0, side) - shape.point(fb - 0.01, 0.0, side)
        q = _frame_quat(Dv(tb), Dv(nb))
        bk = mesh_object("harness_buckle_%d" % side, join_bms([bm_box(cp(*pb), (0.048, 0.056, 0.008), q),
                                                               bm_box(cp(*(pb + nb * 0.005)), (0.024, 0.036, 0.004), q)]),
                         lod, [m["chrome"]])
        smooth(bk, 30.0)
    # padded centre divider between the seats, from the console back up the backrests
    rows, uvr = [], []
    f0 = next(f / 400 for f in range(400) if shape.base(f / 400)[0] < LAYOUT["console"]["x_rear"] + 0.01)
    hd = S["zc"] - S["path"][0][2] - 0.002
    nk = 14
    for k in range(41):
        f = f0 + (0.80 - f0) * k / 40
        x, y, hw, bol, nx, ny = shape.base(f)
        top_h = S["pad"] + 0.022 - 0.012 * _sstep(0.70, 0.80, f)
        cush = 1.0 - _sstep(S["crease"] - 0.05, S["crease"] + 0.08, f)
        depth = 0.03 + 0.14 * cush
        ring, uvs = [], []
        for j in range(nk + 1):
            a = math.pi * j / nk
            zz = -hd * math.cos(a)
            hh = top_h * max(0.0, math.sin(a)) ** 0.3
            ring.append(cp(x + nx * hh, y + ny * hh, zz))
            uvs.append((0.1575 + 0.435 * j / nk, f))
        bx, by = x - nx * depth, max(-0.305, y - ny * depth)
        ring += [cp(bx, by, hd), cp(bx, by, -hd)]
        uvs += [(0.60, f), (0.15, f)]
        rows.append(ring)
        uvr.append(uvs)
    dv = mesh_object("centre_divider", bm_grid(rows, uvr, wrap=True, cap=True), lod, [m["interior"]])
    smooth(dv, 50.0)


# ====================================================================================== export / preview
def export(path):
    if OPTS["no_export"] or not path:
        return
    if not EDM:
        print("[DA20] EDM exporter add-on not enabled - skipping export of", path)
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.edm.export(filepath=path)
    print("[DA20] exported", path)


def preview(name, cams):
    if not OPTS["preview"]:
        return
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.device = "CPU"
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    world = bpy.data.worlds.new("w"); sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.65, 0.80, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(40), math.radians(15), math.radians(35))
    sc.collection.objects.link(sun)
    if name == "exterior":
        g = bmesh.new()
        bmesh.ops.create_grid(g, x_segments=1, y_segments=1, size=30.0)
        bmesh.ops.translate(g, vec=Vector((0, 0, -0.985)), verts=g.verts)
        gm = bpy.data.meshes.new("ground"); g.to_mesh(gm); g.free()
        gob = bpy.data.objects.new("preview_ground", gm); sc.collection.objects.link(gob)
        gm.materials.append(material("preview_ground", (0.35, 0.37, 0.33), rough=0.9))
    for cname, loc, target, lens in cams:
        cam = bpy.data.objects.new(cname, bpy.data.cameras.new(cname))
        cam.data.lens = lens
        cam.data.clip_start = 0.01
        sc.collection.objects.link(cam)
        sc.frame_set(100)
        cam.location = loc
        d = Vector(target) - Vector(loc)
        cam.rotation_mode = "QUATERNION"
        cam.rotation_quaternion = d.to_track_quat("-Z", "Y")
        sc.camera = cam
        sc.render.filepath = os.path.join(OPTS["preview"], "%s_%s.png" % (name, cname))
        bpy.ops.render.render(write_still=True)
        print("[DA20] preview", sc.render.filepath)


def default_mod_dir():
    """Saved Games\\DCS(.openbeta)\\Mods\\aircraft\\DA20-C1 if it exists"""
    home = os.path.expanduser("~")
    for dcs in ("DCS", "DCS.openbeta"):
        for base in (os.path.join(home, "Saved Games"), os.path.join(home, "OneDrive", "Saved Games")):
            p = os.path.join(base, dcs, "Mods", "aircraft", "DA20-C1")
            if os.path.isdir(p):
                return p
    return None


def run():
    mod = OPTS["mod"] or (None if OPTS["no_export"] else default_mod_dir())
    if not OPTS["no_export"]:
        if mod:
            print("[DA20] exporting into", mod)
        else:
            print("[DA20] mod folder not found - set MOD_DIR at the top of the script or pass --mod <folder>; building .blend files only")
    prefs = bpy.context.preferences.edit
    old_interp = prefs.keyframe_new_interpolation_type
    prefs.keyframe_new_interpolation_type = 'LINEAR'     # restored at the end
    try:
        _run(mod)
    finally:
        prefs.keyframe_new_interpolation_type = old_interp


def _run(mod):
    if OPTS["only"] in (None, "exterior"):
        sc, root = new_scene()
        IMAGES.clear(); MATS.clear()
        build_exterior(root)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "DA20-C1_exterior.blend"))
        export(os.path.join(mod, "Shapes", "DA20-C1.edm") if mod else None)
        preview("exterior", [("front34", D(5.5, 2.0, -6.0), D(-0.8, 0.1, 0.0), 35),
                             ("side", D(-0.8, 0.5, -14.0), D(-0.8, 0.3, 0.0), 35),
                             ("top", D(-0.6, 16.0, 0.01), D(-0.6, 0.0, 0.0), 35)])
    if OPTS["only"] in (None, "cockpit"):
        sc, root = new_scene()
        IMAGES.clear(); MATS.clear()
        build_cockpit(root)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "DA20-C1_cockpit.blend"))
        export(os.path.join(mod, "Cockpit", "Shapes", "Cockpit_DA20-C1.edm") if mod else None)
        e = Vector((0, 0, 0))
        preview("cockpit", [("pilot_view", e, pp(-0.05, 0.02), 22), ("panel_left", e + Vector((0.0, -0.05, -0.02)), pp(-0.30, -0.02), 30),
                            ("panel_right", e + Vector((0.05, -0.25, 0.0)), pp(0.30, 0.02), 30)])


run()
