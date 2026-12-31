"""
DA20-C1 for DCS World - builds the exterior and cockpit models from the CGTrader "Diamond DA20 N227" model
==========================================================================================================

The purchased model (diamond.blend, by dream-prints, CGTrader) is NOT included with the mod. This script reads
your own copy, converts it to the DCS aircraft axes and real size, adds everything DCS needs (animation
arguments, lights, collision, damage cells) and the mod's G500 glass panel, and exports the two EDM files with
Eagle Dynamics' Blender EDM exporter.

  blender --background --python build_n227.py -- --src "C:/.../diamond.blend" --mod "C:/.../DA20-C1"

Changes made to the purchased model, as agreed:
  * scaled to the AFM length (7.24 m); outer wings stretched to the AFM span (10.89 m); main wheels moved in to
    the flight model's track (1.90 m); red navigation light moved to the left wing tip
  * all control surfaces, canopy, propeller and wheels on the mod's arguments
  * cockpit: the analog flight instruments are replaced by the G500; the airspeed, altimeter, RPM and attitude
    indicators become the standby instruments; the radio stack is lowered and the compass sits above it

The script needs build_da20.py (helpers, G500 parts) and its cockpit_layout.json / texture_atlas.json / textures/.
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix, Quaternion, geometry

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in dir() else os.getcwd()

# ------------------------------------------------------------------------------------------- helpers from build_da20
_src = open(os.path.join(HERE, "build_da20.py"), encoding="utf-8").read()
_src = _src[:_src.rindex("\nrun()")]
H = {"__file__": os.path.join(HERE, "build_da20.py"), "__name__": "build_da20_helpers"}
exec(compile(_src, os.path.join(HERE, "build_da20.py"), "exec"), H)
for _k in ("material", "mesh_object", "empty", "attach", "connector", "set_type", "anim_rotate", "anim_rotate_full",
           "anim_translate", "anim_visible", "lamp_light", "add_glow", "signed_axis", "bm_box", "bm_cyl", "bm_sphere", "bm_quad",
           "bm_disc", "bm_ring", "join_bms", "smooth", "collection", "D", "Dv", "EDM", "frame_of", "name_action",
           "_slab", "_rrect", "_lathe", "uv_of", "LAYOUT", "export", "OPTS", "default_mod_dir"):
    globals()[_k] = H[_k]

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = None
i = 0
while i < len(argv):
    if argv[i] == "--src":
        SRC = argv[i + 1]
        i += 1
    i += 1
if not SRC and os.environ.get("N227_SRC"):
    SRC = os.environ["N227_SRC"]
if not SRC:
    for cand in (os.path.join(os.path.expanduser("~"), "Downloads", "aircraft-diamond-da20-n227", "diamond.blend"),
                 os.path.join(HERE, "diamond.blend")):
        if os.path.exists(cand):
            SRC = cand
            break

# ------------------------------------------------------------------------------------------- source -> aircraft frame
# source model: X = left, Y = aft, Z = up, arbitrary units. Blender aircraft frame used by the mod: X = forward,
# Y = left, Z = up, metres, origin = mid-range CG (DCS x = X, y = Z, z = -Y).
S = 7.24 / 12.242                        # AFM length / model length (spinner tip to rudder trailing edge)
CX = -0.31 + 2.508 * S                   # main wheel axle at DCS x = -0.31 (Suspension.lua)
CZ = -0.93 + 2.382 * S                   # tyre bottom at DCS y = -0.93 (unloaded strut)
R0 = 1.25                                # wing stretch starts outboard of the fuselage
KW = (10.89 / 2.0 / S - R0) / (8.214 - R0)
GEAR_SHIFT = 0.95 / S - 1.87             # main wheel centre +-1.87 -> +-0.95 m
TYRE_R = (2.382 - 1.670) / 2 * S         # tyre radius (all three wheels), 0.21 m


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def deform_wing(p):
    ax = abs(p.x)
    if ax > R0:
        p.x = math.copysign(R0 + (ax - R0) * KW, p.x)


def deform_gear(p):
    p.x += GEAR_SHIFT * smoothstep(0.9, 1.6, abs(p.x)) * (1.0 if p.x >= 0 else -1.0)


def to_ac(p):
    return Vector((-p.y * S + CX, p.x * S, p.z * S + CZ))


def src_to_ac(x, y, z, wing=False):
    p = Vector((x, y, z))
    if wing:
        deform_wing(p)
    return to_ac(p)


WING_OBJS = {"Base", "Flap.001", "Flap.002", "Flap.003", "Flap.004", "Light Cover", "Red Light Cover", "Red Light",
             "Red Light.001", "Wing Light", "Wing Light Cover", "Wing Light Glass", "Wing Light Filament", "Wing Light Filament.001",
             "Circle.028", "Circle.029",                                    # screws of the landing light cover
             "Cube.012", "Cube.015", "Cube.016", "Cube.017"}                # covers of the flap and aileron hinges
GEAR_OBJS = {"Legs", "Wheel Wire", "Wheel Wire.001", "Wire Cover", "Wire Cover.001", "Brake", "Brake.001", "Wheel Screws",
             "Wheel", "Wheel.001", "Rim", "Rim.001", "Rim.002", "Rim.003", "Rim.004", "Rim.006"}

# eye point (DCS) = cockpit model origin: left seat, 0.69 m behind the panel, 0.72 m above the cushion
EYE_SRC = (0.45, 2.40, 0.54)
EYE_AC = src_to_ac(*EYE_SRC)             # Blender aircraft frame
EYE_DCS = (EYE_AC.x, EYE_AC.z, -EYE_AC.y)


PTR_PIVOTS = {}
PTR_REST = {}


def log(*a):
    print("[N227]", *a)


# ------------------------------------------------------------------------------------------- materials
def ext_material(name, base, rough_tex=True, normal=True, alpha=False, glass=False, two=False, glow=None):
    """EDM material that uses the converted textures n227_<name>_base / _nm / _rm (dds files in the mod)."""
    key = "n227_" + name
    m = bpy.data.materials.new(key + ("_glow" if glow else ""))          # glow: the base texture also shines (night lighting)
    m.diffuse_color = (*base, 0.4 if glass else 1.0)
    if m.node_tree is None:
        m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")

    def img(suffix, non_color=False):
        nm = "%s_%s" % (key, suffix)
        im = bpy.data.images.get(nm) or bpy.data.images.new(nm, 4, 4, alpha=True)
        if non_color:
            try:
                im.colorspace_settings.name = "Non-Color"
            except Exception:
                pass
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = im
        return n

    done = False
    if H["EDM_MAT"]:
        descs, DefMat, GlassMat = H["EDM_MAT"]
        try:
            if glass:
                node = nt.nodes.new(GlassMat.node_group_name)
                node.post_init(descs[GlassMat.name])
                b = img("base")
                node.inputs["Glass Color (Color Filter)"].default_value = (0.92, 0.95, 0.97, 1.0)
                nt.links.new(b.outputs["Color"], node.inputs["Diffuse Color (Dirt)"])
                nt.links.new(b.outputs["Alpha"], node.inputs["Diffuse Alpha*"])
                node.glass_transparency = "ALPHA_BLENDING"
                node.glass_type = "GLASS_COCKPIT"
            else:
                node = nt.nodes.new(DefMat.node_group_name)
                node.post_init(descs[DefMat.name])
                b = img("base")
                nt.links.new(b.outputs["Color"], node.inputs["Base Color"])
                if glow:
                    nt.links.new(b.outputs["Color"], node.inputs["Emissive"])
                    node.inputs["Emissive Value"].default_value = 0.0
                if alpha:
                    nt.links.new(b.outputs["Alpha"], node.inputs["Base Alpha*"])
                    node.transparency = "Z_TEST"
                if rough_tex:
                    nt.links.new(img("rm", True).outputs["Color"], node.inputs["RoughMet (Non-Color)"])
                if normal:
                    nt.links.new(img("nm", True).outputs["Color"], node.inputs["Normal (Non-Color)"])
                    try:
                        node.inputs["Normal Encoding DirectX/OpenGL*"].default_value = "OPENGL"
                    except Exception:
                        try:
                            node.normal_encoding = "OPENGL"
                        except Exception:
                            pass
            for o in node.outputs:
                if o.type == "SHADER":
                    nt.links.new(o, out.inputs["Surface"])
                    break
            done = True
        except Exception as e:
            log("EDM material %s failed (%s)" % (key, e))
            nt.nodes.clear()
            out = nt.nodes.new("ShaderNodeOutputMaterial")
    if not done:
        p = nt.nodes.new("ShaderNodeBsdfPrincipled")
        b = img("base")
        nt.links.new(b.outputs["Color"], p.inputs["Base Color"])
        nt.links.new(p.outputs["BSDF"], out.inputs["Surface"])
    return m


SRC_MATS = ("body", "cockpit", "cockpit_controllers", "cockpit_props", "door", "glass", "propellers", "seats", "tyre")
MATDEF = dict(body=((0.9, 0.9, 0.9), {}), cockpit=((0.1, 0.1, 0.1), {}),
              cockpit_controllers=((0.5, 0.5, 0.5), dict(alpha=True)), cockpit_props=((0.2, 0.2, 0.2), {}),
              door=((0.8, 0.8, 0.8), {}), glass=((0.8, 0.85, 0.9), dict(glass=True, normal=False, rough_tex=False)),
              propellers=((0.1, 0.1, 0.1), {}), seats=((0.3, 0.2, 0.1), {}), tyre=((0.05, 0.05, 0.05), {}))


# ------------------------------------------------------------------------------------------- load + bake
def load_source():
    if not SRC or not os.path.exists(SRC):
        raise SystemExit("[N227] diamond.blend not found - pass --src <path to diamond.blend>")
    log("reading", SRC)
    bpy.ops.wm.open_mainfile(filepath=SRC)
    H["MATS"].clear()
    H["IMAGES"].clear()
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 0, 200
    sc.frame_set(0)
    for o in bpy.data.objects:          # rest pose: no source animation
        if o.animation_data:
            o.animation_data_clear()
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    # instrument needles: pivot (object origin) and rest angle, clockwise from 12 o'clock as seen by the pilot
    PTR_PIVOTS.clear(); PTR_REST.clear()
    for o in bpy.data.objects:
        if o.type == "MESH" and ("Pointer" in o.name or "Pointers" in o.name):
            M = o.matrix_world
            org = M.translation
            vs = [M @ v.co for v in o.data.vertices]
            far = max(vs, key=lambda p: (p.x - org.x) ** 2 + (p.z - org.z) ** 2)
            PTR_PIVOTS[o.name] = (org.x, org.z)
            PTR_REST[o.name] = math.degrees(math.atan2(-(far.x - org.x), far.z - org.z))
    baked = {}
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            continue
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(o.matrix_world)
        if o.matrix_world.determinant() < 0:
            me.flip_normals()
        wing = o.name in WING_OBJS
        gear = o.name in GEAR_OBJS
        for v in me.vertices:
            p = v.co.copy()
            if wing:
                deform_wing(p)
            if gear:
                deform_gear(p)
            v.co = to_ac(p)
        me.update()
        baked[o.name] = (me, [s.material.name if s.material else None for s in o.material_slots])
    # wipe the source scene, keep the baked meshes
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for store in (bpy.data.cameras, bpy.data.lights, bpy.data.armatures, bpy.data.curves, bpy.data.worlds):
        for it in list(store):
            store.remove(it)
    old_mats = {m.name: m for m in bpy.data.materials}
    new = {n: ext_material(n, *MATDEF[n][:1], **MATDEF[n][1]) for n in SRC_MATS}
    for name, (me, slots) in baked.items():
        me.name = name
        for k, mn in enumerate(slots):
            if k < len(me.materials):
                me.materials[k] = new.get(mn) if mn in new else new["cockpit_props"]
    for m in old_mats.values():
        if m.users == 0:
            bpy.data.materials.remove(m)
    for im in list(bpy.data.images):
        if not im.name.startswith("n227_") and im.users == 0:
            bpy.data.images.remove(im)
    sc.frame_set(100)                     # arg 0 = frame 100
    return baked


def obj(name, me, coll, origin=None):
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    if origin is not None:
        me.transform(Matrix.Translation(-Vector(origin)))
        ob.location = origin
    return ob


def copy_mesh(me, name, offset=None):
    m2 = me.copy()
    m2.name = name
    if offset is not None:
        m2.transform(Matrix.Translation(offset))
    return m2


def bbox(me):
    xs = [v.co.x for v in me.vertices]; ys = [v.co.y for v in me.vertices]; zs = [v.co.z for v in me.vertices]
    return Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))


def centre(me):
    a, b = bbox(me)
    return (a + b) / 2


# ------------------------------------------------------------------------------------------- exterior
EXT_MATS = {"n227_body", "n227_door", "n227_glass", "n227_propellers", "n227_tyre"}
# interior seen through the canopy from outside (moved 4 mm away from the eye so the cockpit model wins inside)
EXT_INTERIOR = {"Marker Beacons", "Plane Seat", "Seat Top", "Back Support", "Gear Box", "Cargo Belt Holder", "Seatbelt",
                "Seatbelt.001", "Seatbelt.002", "Seatbelt.003", "Seatbelt.004", "Seatbelt.005", "Cargo Belt", "Cargo Belt.001",
                "GPS and Radio", "Switch Panel", "Door Support Left", "Door Support Right", "L Speaker", "R Speaker", "Main Spring", "Main Spring.001"}
# DCS also draws the exterior model in the cockpit view, so the exterior must not keep the purchased panel's old layout
# (its stack, vents and the face without holes at the moved instruments showed through the rebuilt panel). Those parts
# are left out, the panel face is cut out of the cabin shell, and a flat copy of the new panel artwork stands in for it
# well forward of everything in the cockpit model.
EXT_DROP = {"GPS and Radio", "Switch Panel", "L Speaker", "R Speaker"}
# The glasses of the old instruments go too: they stood a few millimetres in front of the standby horizon and the engine
# instruments and showed there as a glare that never moved.
EXT_DROP |= {"Compass Pointer", "Meter Glass"} | {"Meter Glass.%03d" % k for k in range(1, 16)}
STANDIN_Y = 1.12
CANOPY = {"Plane Door Body", "Plane Door Body.001", "Door Handle", "Door Handle.001", "Door Top", "Door Cover Screw",
          "Door Cover Screw.001", "Plane.046", "Plane.047", "Plane.048", "Door Handle In", "Door Handle In.001"}
# the purchased slot plate of the right canopy lever and its two screws: the mirrored left one takes their place. (Left in the
# cockpit model they hung in the air above the sill when the canopy opened.)
CANOPY_DROP = {"Plane.049", "Plane.050", "Plane.051"}
# painted with a cockpit texture, but outside: the two reflectors of the landing and taxi light. In the cockpit model they stood still
# while the wing around them bent.
EXT_ONLY = {"Wing Light"}
PROP = {"Propeller Center", "Propeller Fan", "Propeller Fan.001"}
WHEEL_L = {"Wheel", "Rim", "Rim.001", "Rim.006"}
WHEEL_R = {"Wheel.001", "Rim.002", "Rim.003", "Rim.004"}
WHEEL_F = {"Wheel.002", "Rim.005"}
NOSE_LEG = {"Front Leg", "Front Leg Support"}
NOSE_FORK = {"Front Gear", "Cylinder.004", "Gear Screws", "Gear Screws.001", "Gear Screws.002", "Gear Screws.003"}
SKIP_EXT = {"Red Light", "Red Light.001"}          # rebuilt with the light colours on the correct sides


def is_exterior(name, me):
    if name in EXT_INTERIOR or name in CANOPY or name in EXT_ONLY:
        return True
    mats = {m.name for m in me.materials if m}
    return bool(mats & EXT_MATS)


def ac_to_src(p):
    return Vector((p.y / S, (CX - p.x) / S, (p.z - CZ) / S))


def cut_panel_face(me):
    """remove the instrument panel face (and the recesses behind it) from the cabin shell of the exterior model"""
    bm = bmesh.new()
    bm.from_mesh(me)
    kill = []
    for f in bm.faces:
        c = ac_to_src(f.calc_center_median())
        if 1.14 < c.y < 1.30 and -0.14 < c.z < 0.465 and abs(c.x) < 0.935:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(me)
    bm.free()


def build_panel_standin(lod):
    """flat panel with the new artwork (the texture paints the instruments and displays where the cockpit model has
    real ones), seen through the canopy from outside"""
    import importlib.util
    spec = importlib.util.spec_from_file_location("n227_ck_consts", os.path.join(HERE, "n227_cockpit.py"))
    ckm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ckm)
    outline = ckm.face_outline(0.004)
    bm = bmesh.new()
    lay = bm.loops.layers.uv.new("UVMap")
    vl = [[Vector((x, z, 0.0)) for (x, z) in outline]]
    vm = [bm.verts.new(src_to_ac(x, STANDIN_Y, z)) for (x, z) in outline]
    for t in geometry.tessellate_polygon(vl):
        try:
            f = bm.faces.new([vm[i] for i in t])
        except ValueError:
            continue
        f.normal_update()
        if f.normal.x > 0:              # face the cabin (aft = Blender -X)
            f.normal_flip()
        for lp in f.loops:
            q = ac_to_src(lp.vert.co)
            lp[lay].uv = ((ckm.TX0 - q.x) / (ckm.TX0 - ckm.TX1), (q.z - ckm.TZ0) / (ckm.TZ1 - ckm.TZ0))
    m = H["material"]("n227_panel", (1, 1, 1), tex="n227_panel", rough=0.62)
    return H["mesh_object"]("n227_panel_standin", bm, lod, [m])


def hinge_line(me, frac_front=0.0):
    """hinge of a control surface: the line through its leading-edge vertices at both span ends"""
    vs = [v.co for v in me.vertices]
    ys = [p.y for p in vs]
    y0, y1 = min(ys), max(ys)
    span = y1 - y0

    def le_at(yy):
        pts = [p for p in vs if abs(p.y - yy) < span * 0.06]
        xmax = max(p.x for p in pts)
        front = [p for p in pts if p.x > xmax - 0.01]
        zs = [p.z for p in front]
        return Vector((xmax - frac_front, yy, (min(zs) + max(zs)) / 2))
    return le_at(y0 + span * 0.03), le_at(y1 - span * 0.03)


def bot_propeller(lod, hub, obs, disc):
    """The propeller of bots, which fly without this mod's flight model: DCS moves argument 407 by itself (40 in older code). By the modders' lists
    -1 .. 0 is a turn of the visible blades and 0 .. 1 a turn of the blurred disc; 0 = standing."""
    def shown(ob, arg, label, above):
        """visible above 0 (or: at 0 and below)"""
        if not H["EDM"]:
            ob.hide_render = above
            return
        for a, v in ((-1.0, not above), (0.0, not above), (0.0005, above), (1.0, above)):
            ob.VISIBLE = v
            ob.keyframe_insert("VISIBLE", frame=H["frame_of"](a))
        ob.VISIBLE = True
        H["name_action"](ob, arg, label)

    def turn(ob, arg, label):
        H["anim_rotate"](ob, arg, label, Vector((1, 0, 0)), [(k / 8, 45.0 * k) for k in range(-8, 9)])

    def node(nm, parent):
        e = H["empty"](nm, lod, hub)
        H["attach"](e, parent)
        return e

    def part(nm, src, parent):
        o = bpy.data.objects.new(nm, copy_mesh(src.data, nm))
        lod.objects.link(o)
        o.parent = parent
        return o
    bot = H["empty"]("bot_prop", lod, hub)
    anim_visible(bot, 457, "bot_prop", 0.5, invert=True)
    slow = node("bot_blades_407", bot)
    shown(slow, 407, "bot_blades_407", False)
    slow2 = node("bot_blades_40", slow)
    shown(slow2, 40, "bot_blades_40", False)
    r1 = node("bot_turn_407", slow2)
    turn(r1, 407, "bot_turn_407")
    r2 = node("bot_turn_40", r1)
    turn(r2, 40, "bot_turn_40")
    part("bot_spinner", obs["Propeller Center"], r2)
    for n in sorted(PROP - {"Propeller Center"}):
        if n in obs:
            part("bot_" + n.replace(" ", "_").replace(".", "_"), obs[n], r2)
    f1 = node("bot_disc_407", bot)
    shown(f1, 407, "bot_disc_407", True)
    part("bot_spinner_a", obs["Propeller Center"], f1)
    d1 = part("bot_disc_a", disc, f1)
    turn(d1, 407, "bot_disc_turn_407")
    f0 = node("bot_disc_not_407", bot)
    shown(f0, 407, "bot_disc_not_407", False)
    f2 = node("bot_disc_40", f0)
    shown(f2, 40, "bot_disc_40", True)
    part("bot_spinner_b", obs["Propeller Center"], f2)
    d2 = part("bot_disc_b", disc, f2)
    turn(d2, 40, "bot_disc_turn_40")


def build_exterior(baked):
    sc = bpy.context.scene
    root = bpy.data.collections.new("Export")
    sc.collection.children.link(root)
    lod = collection("LOD_0_10000", root)
    col = collection("Collision", root)
    eye = EYE_AC
    for name, (me, _) in baked.items():
        if name in SKIP_EXT or name in EXT_DROP or not is_exterior(name, me):
            continue
        m2 = me.copy()
        if name == "Marker Beacons":
            cut_panel_face(m2)
        m2.name = "ext_" + name
        if name in EXT_INTERIOR:
            # DCS also draws the exterior model in the cockpit view: its copy of the cabin must stay behind the
            # cockpit model. The instrument panel parts go well back (7 cm, behind the deepest recessed instrument of
            # the rebuilt panel), otherwise the purchased panel's old layout shows through the new one
            c = centre(m2)
            d = (c - eye)
            if d.length > 1e-6:
                m2.transform(Matrix.Translation(d.normalized() * 0.004))
        ob = obj("ext_" + name, m2, lod)
        ob["src"] = name
    obs = {o["src"]: o for o in lod.objects if "src" in o}
    build_panel_standin(lod)

    # ---- canopy (arg 38): source pivot (0, 3.308, -0.309), opening 55 deg, front edge rising
    piv = src_to_ac(0.0, 3.308, -0.309)
    can = H["empty"]("canopy_pivot", lod, piv)
    for n in CANOPY:
        if n in obs:
            o = obs[n]
            o.data.transform(Matrix.Translation(-piv))
            o.location = (0, 0, 0)
            o.parent = can
    ax = signed_axis(piv, Vector((0, 1, 0)), piv + Vector((1.0, 0, 0)), Vector((0, 0, 1)))
    anim_rotate(can, 38, "canopy", ax, [(0.0, 0.0), (1.0, 55.0)])
    # canopy levers (argument 432: 0 = forward, locked; 1 = back, unlocked). The purchased pilot's lever stands at the rear end of
    # its slot; it turns forward about a pivot under the slot. The other side gets the mirrored lever and slot plate.
    for n in ("Door Handle In",):
        if n in obs:
            bpy.data.objects.remove(obs.pop(n))
    for src_n, dst_n in (("Door Handle In.001", "Door Handle In"), ("Plane.046", "Plane.046 R"), ("Plane.047", "Plane.047 R"),
                         ("Plane.048", "Plane.048 R")):
        if src_n in obs:
            m3 = copy_mesh(obs[src_n].data, "ext_" + dst_n)
            m3.transform(Matrix.Translation(piv) @ Matrix.Diagonal((1, -1, 1, 1)) @ Matrix.Translation(-piv))
            m3.flip_normals()
            o3 = bpy.data.objects.new("ext_" + dst_n, m3)
            lod.objects.link(o3)
            o3.parent = can
            obs[dst_n] = o3
    # Locked, the knob lies far forward just above the sill and the handle outside lies flat, pointing aft; unlocked, the lever stands up
    # and the handle hangs down (photo of the real one). Both turn about the shaft through the sill.
    slot = Vector((0.278, 0.0, 0.482))
    lev_ = H["empty"]("canopy_levers", lod, slot, parent=can)
    ax = signed_axis(slot, Vector((0, 1, 0)), slot + Vector((0, 0, 0.1)), Vector((-1, 0, 0)))
    anim_rotate(lev_, 432, "canopy_levers", ax, [(0.0, -90.0), (1.0, 0.0)])
    for n in ("Door Handle In", "Door Handle In.001"):
        if n in obs:
            obs[n].data.transform(Matrix.Translation(piv - slot))
            obs[n].parent = lev_
    hub = Vector((0.280, 0.0, 0.485))
    out_ = H["empty"]("canopy_handles", lod, hub, parent=can)
    anim_rotate(out_, 432, "canopy_handles", signed_axis(hub, Vector((0, 1, 0)), hub + Vector((0, 0, -0.1)), Vector((-1, 0, 0))), [(0.0, 86.0), (1.0, 0.0)])
    for n in ("Door Handle", "Door Handle.001"):
        if n in obs:
            obs[n].data.transform(Matrix.Translation(piv - hub))
            obs[n].parent = out_
    # canopy torn off in flight (argument 430 = 1, set by the flight model): every canopy part hidden
    for n in sorted(CANOPY | {"Plane.046 R", "Plane.047 R", "Plane.048 R"}):
        if n in obs:
            anim_visible(obs[n], 430, "canopy_gone_" + n.replace(" ", "_").replace(".", "_"), invert=True)

    # ---- flaps (L 10, R 9: +1 = trailing edge down) and ailerons (L 12, R 11: +1 = trailing edge up)
    for nm, arg, keys, want in (("Flap.002", 10, [(0.0, 0.0), (1.0, 45.0)], Vector((0, 0, -1))),
                                ("Flap.004", 9, [(0.0, 0.0), (1.0, 45.0)], Vector((0, 0, -1))),
                                ("Flap.001", 12, [(-1.0, -21.0), (0.0, 0.0), (1.0, 21.0)], Vector((0, 0, 1))),
                                ("Flap.003", 11, [(-1.0, -21.0), (0.0, 0.0), (1.0, 21.0)], Vector((0, 0, 1)))):
        o = obs[nm]
        p, q = hinge_line(o.data)
        o.data.transform(Matrix.Translation(-p))
        o.location = p
        ax = signed_axis(p, q - p, p + Vector((-0.3, 0, 0)), want)
        anim_rotate(o, arg, "surface_" + nm.replace(".", "_"), ax, keys)

    # ---- rudder (17: +1 = trailing edge left)
    o = obs["Rudder Body"]
    vs = [v.co for v in o.data.vertices]
    zlo, zhi = min(p.z for p in vs), max(p.z for p in vs)
    def fwd_at(zz):
        pts = [p for p in vs if abs(p.z - zz) < (zhi - zlo) * 0.05]
        return Vector((max(p.x for p in pts), 0.0, zz))
    p, q = fwd_at(zlo + 0.02), fwd_at(zhi - 0.02)
    o.data.transform(Matrix.Translation(-p)); o.location = p
    ax = signed_axis(p, q - p, p + Vector((-0.3, 0, 0)), Vector((0, 1, 0)))
    anim_rotate(o, 17, "rudder", ax, [(-1.0, -25.0), (0.0, 0.0), (1.0, 25.0)])

    # ---- elevator (15: +1 = trailing edge down): the purchased model has the two halves as parts of their own ("Flap" left,
    # "Flap.005" right) in slots of the stabiliser, which stays still with its middle fairing and tips
    stab = obs.pop("Back Wing")
    stab.name = "stabilizer"
    obs["stabilizer"] = stab
    for nm in ("Flap", "Flap.005"):
        o = obs[nm]
        p, q = hinge_line(o.data)
        o.data.transform(Matrix.Translation(-p)); o.location = p
        ax = signed_axis(p, q - p, p + Vector((-0.1, 0, 0)), Vector((0, 0, -1)))
        anim_rotate(o, 15, "elevator_" + ("L" if nm == "Flap" else "R"), ax, [(-1.0, -24.0), (0.0, 0.0), (1.0, 16.0)])

    # ---- propeller: blades + spinner turn on 415 (DCS moves its own argument 407 by itself: the stopped blades jumped) and hide above 413; blur disc shows above 413 and turns on 414
    hub = src_to_ac(0.0, -1.019, 0.0)
    pvis = H["empty"]("prop_blades_vis", lod, hub)
    anim_visible(pvis, 413, "prop_blades_hidden_when_blur", 0.5, invert=True)
    live = H["empty"]("prop_of_players", lod, hub)        # argument 457: 1 while this mod's flight model moves the aircraft, 0 for bots
    anim_visible(live, 457, "prop_of_players", 0.5)
    H["attach"](pvis, live)
    prot = H["empty"]("prop_rot", lod, hub, parent=pvis)
    for n in PROP:
        o = obs[n]
        o.data.transform(Matrix.Translation(-hub)); o.location = (0, 0, 0); o.parent = prot
    anim_rotate_full(prot, 415, "prop_rotation", Vector((1, 0, 0)), cw=1.0)
    # propeller strike (argument 431, set by the flight model): the straight blades give way to bent ones
    for n in sorted(PROP - {"Propeller Center"}):
        if n in obs:
            o = obs[n]
            bent = bpy.data.objects.new("bent_" + n.replace(" ", "_").replace(".", "_"), bend_blades(copy_mesh(o.data, "bent_" + n)))
            lod.objects.link(bent)
            bent.parent = prot
            anim_visible(o, 431, "blades_straight_" + n.replace(" ", "_").replace(".", "_"), invert=True)
            anim_visible(bent, 431, "blades_bent_" + n.replace(" ", "_").replace(".", "_"))
    spin = H["empty"]("spinner_blur_vis", lod, hub)       # the spinner stays visible with the blur disc
    sp2 = bpy.data.objects.new("spinner_blur", copy_mesh(obs["Propeller Center"].data, "spinner_blur"))
    lod.objects.link(sp2); sp2.parent = spin
    anim_visible(spin, 413, "spinner_with_blur", 0.5)
    H["attach"](spin, live)
    dvis = H["empty"]("prop_disc_vis", lod, hub)
    anim_visible(dvis, 413, "prop_blur", 0.5)
    pa, pb = bbox(obs["Propeller Fan"].data)
    rad = max(abs(pa.z), abs(pb.z), abs(pa.y), abs(pb.y)) * 0.98
    disc_m = material("da20_prop_disc", (1, 1, 1), tex="da20_prop_disc", blend="ALPHA_BLENDING")
    disc = mesh_object("prop_disc", bm_disc(hub + Vector((-0.01, 0, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), rad, 64,
                                            uv=(0, 0, 1, 1)), lod, [disc_m], origin=hub, parent=dvis, two_sided=True)
    anim_rotate_full(disc, 414, "prop_blur_rotation", Vector((1, 0, 0)), cw=1.0)
    H["attach"](dvis, live)
    bot_propeller(lod, hub, obs, disc)

    # ---- landing gear: wheel spin, nose caster, strut travel (Suspension.lua args)
    def group(names, pivot, nm):
        e = H["empty"](nm, lod, pivot)
        for n in names:
            if n in obs:
                o = obs[n]
                o.data.transform(Matrix.Translation(-pivot)); o.location = (0, 0, 0); o.parent = e
        return e
    axle_l = centre(obs["Wheel"].data); axle_r = centre(obs["Wheel.001"].data); axle_f = centre(obs["Wheel.002"].data)
    # nose: compression (1) moves the whole leg, which springs about its mounting on the engine frame far behind (the wheel goes straight
    # up, the leg slides into the cowling a little; the fork swung up on its own before and the tyre went into the leg) -> caster yaw (2)
    # about the castor axis at the foot of the leg, behind which the fork trails -> wheel spin (101)
    foot = Vector((1.66, 0.0, -0.69))
    mount = Vector((0.20, 0.0, axle_f.z))
    n_comp = H["empty"]("nose_comp", lod, mount)
    anim_rotate(n_comp, 1, "nose_strut", signed_axis(mount, Vector((0, 1, 0)), axle_f, Vector((0, 0, 1))),
                [(0.0, 0.0), (1.0, math.degrees(math.asin(0.08 / (axle_f.x - mount.x))))])
    leg = group(NOSE_LEG, foot, "nose_leg")
    attach(leg, n_comp)
    n_yaw = H["empty"]("nose_yaw", lod, foot)
    anim_rotate(n_yaw, 2, "nose_caster", (0, 0, 1), [(-1.0, -60.0), (0.0, 0.0), (1.0, 60.0)])
    attach(n_yaw, n_comp)
    fork = group(NOSE_FORK, axle_f, "nose_fork")
    attach(fork, n_yaw)
    wf = group(WHEEL_F, axle_f, "nose_wheel")
    attach(wf, n_yaw)
    anim_rotate_full(wf, 101, "nose_wheel", Vector((0, 1, 0)), cw=-1.0)
    for side, axle, names, comp_arg, spin_arg in (("L", axle_l, WHEEL_L, 6, 103), ("R", axle_r, WHEEL_R, 4, 102)):
        comp = H["empty"]("main_comp_" + side, lod, axle)
        anim_translate(comp, comp_arg, "main_strut_" + side, [(0.0, (0, 0, 0)), (1.0, (0, 0, 0.10))])
        wh = group(names, axle, "main_wheel_" + side)
        attach(wh, comp)
        anim_rotate_full(wh, spin_arg, "main_wheel_" + side, Vector((0, 1, 0)), cw=-1.0)

    # ---- lights: nav red left (190), green right (191), white tail (192), strobes (193), landing 208, taxi 209
    # (coloured lights glow through a texture: DCS shows a glowing plain colour as white)
    red_l = material("da20_nav_red", (1, 1, 1), tex="da20_lights", emissive=(1, 1, 1), emissive_value=5.0)
    grn_l = material("da20_nav_green", (1, 1, 1), tex="da20_lights", emissive=(1, 1, 1), emissive_value=5.0)
    wht_l = material("da20_nav_white", (0.9, 0.9, 0.9), emissive=(1, 1, 1), emissive_value=10.0)
    strobe_l = material("da20_strobe", (0.9, 0.9, 0.9), emissive=(1, 1, 1), emissive_value=2.5)
    lens_off = material("da20_navlens", (0.75, 0.75, 0.78), rough=0.1)
    for src, (me, _) in (("Red Light.001", baked["Red Light.001"]), ("Red Light", baked["Red Light"])):
        c = centre(me)
        left = c.y > 0
        off = obj("navlens_" + ("L" if left else "R"), copy_mesh(me, "navlens_" + ("L" if left else "R")), lod)
        off.data.materials.clear(); off.data.materials.append(lens_off)
        lit = obj("navlit_" + ("L" if left else "R"), copy_mesh(me, "navlit_" + ("L" if left else "R")), lod)
        lit.data.materials.clear(); lit.data.materials.append(red_l if left else grn_l)
        lit.data.transform(Matrix.Translation(Vector((0, 0.002 if left else -0.002, 0))))
        for l_ in (lit.data.uv_layers.active or lit.data.uv_layers.new(name="UVMap")).data:
            l_.uv = ((3.5 if left else 0.5) / 8, 0.5)         # red / green cell of da20_lights
        anim_visible(lit, 190 if left else 191, "nav_" + ("L" if left else "R"))
        # the light shines outward only: DCS lets a lamp shine through the wing tip, and its reflection ran along the top of the wing,
        # in front of the pilot, although the lamp itself is hidden behind the tip
        out_ = 1.0 if left else -1.0
        lamp_light("navglow_%d" % (190 if left else 191), lod, c + Vector((0.0, 0.03 * out_, 0.0)), Vector((0.12, out_, -0.1)).normalized(),
                   190 if left else 191, "SPOT", 25.0, 140.0, (1.0, 0.1, 0.05) if left else (0.1, 1.0, 0.25), 6.0)
        # the glow around the lens on the outside of the tip: from below and outside, upward, so that it passes well above the wing
        lamp_light("navhalo_%d" % (190 if left else 191), lod, c + Vector((0.0, 0.09 * out_, -0.09)), Vector((0.0, -out_, 1.0)).normalized(),
                   190 if left else 191, "SPOT", 6.0, 70.0, (1.0, 0.1, 0.05) if left else (0.1, 1.0, 0.25), 0.30)
        # the strobe sits on the outside of the wing tip: a half dome without an inner side, and a light that only shines outward, so
        # that neither the lamp nor its light on the wing is seen from the cockpit
        dome = bm_sphere(c + Vector((-0.04, 0.012 if left else -0.012, 0.0)), (0.012, 0.010, 0.010), 12, 8)
        bmesh.ops.delete(dome, geom=[f_ for f_ in dome.faces if f_.normal.y * out_ < 0.05], context="FACES")
        st = mesh_object("strobe_" + ("L" if left else "R"), dome, lod, [strobe_l])
        anim_visible(st, 193, "strobe_" + ("L" if left else "R"))
        lamp_light("strobeglow_" + ("L" if left else "R"), lod, c + Vector((-0.05, 0.06 * out_, 0)), Vector((-0.25, out_, -0.1)).normalized(), 193,
                   "SPOT", 14.0, 130.0, (1, 1, 1), 6.0)
    # white position light at the bottom of the rudder trailing edge
    rb_a, rb_b = bbox(obs["Rudder Body"].data)
    tl_p = Vector((rb_a.x + 0.02 + obs["Rudder Body"].location.x - obs["Rudder Body"].location.x, 0.0, rb_a.z + 0.05))
    tl_world = obs["Rudder Body"].location + Vector((rb_a.x + 0.015, 0.0, rb_a.z + 0.06))
    tl = mesh_object("navlight_tail", bm_sphere(tl_world, (0.018, 0.016, 0.016), 12, 8), lod, [wht_l])
    anim_visible(tl, 192, "nav_tail")
    attach(tl, obs["Rudder Body"])          # the light sits on the rudder trailing edge and moves with it
    lamp_light("tailglow", lod, tl_world + Vector((-0.03, 0, 0)), Vector((-1.0, 0.0, 0.0)), 192, "SPOT", 20.0, 150.0, (1, 1, 1), 5.0)   # aft only
    # landing (inboard) and taxi (outboard) lamps behind the clear cover in the left wing leading edge
    wl_a, wl_b = bbox(baked["Wing Light"][0])
    wht_lamp = material("da20_lamp_lit", (0.95, 0.95, 0.9), emissive=(1, 0.98, 0.92), emissive_value=6.0)
    for nm, inboard, arg, down, cone, watts, rng in (("landing", True, 208, 3.0, 22.0, 1300.0, 350.0),
                                                     ("taxi", False, 209, 12.0, 46.0, 700.0, 120.0)):
        dish = [v.co for v in baked["Wing Light"][0].vertices if (v.co.y < (wl_a.y + wl_b.y) / 2) == inboard]     # its reflector
        lo, hi = [Vector([fn(p[i] for p in dish) for i in range(3)]) for fn in (min, max)]
        c = Vector((hi.x - 0.01, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2))
        lit = mesh_object(nm + "_lit", bm_disc(c, Vector((1, 0, 0)), Vector((0, 0, 1)), min(0.040, (hi.z - lo.z) * 0.42), 24),
                          lod, [wht_lamp])
        anim_visible(lit, arg, nm)
        aim = Vector((math.cos(math.radians(down)), 0.0, -math.sin(math.radians(down))))
        lamp_light(nm + "_light", lod, c + Vector((0.03, 0, 0)), aim, arg, "SPOT", watts, cone, (1.0, 0.97, 0.90), rng)

    elt_module().build(H, lod, baked["Base"][0], Vector((-0.002, -0.002, -0.002)), full=False)
    sides_module().build(H, lod, baked["Base"][0], Vector((0, 0, 0)), full=False)
    build_collision(lod, col, obs, root)
    if WING_FLEX:
        wing_flex(lod, obs)
    return root, lod


# ------------------------------------------------------------------------------------------- wing flex
WING_FLEX = True                         # False: stiff wings as before (one mesh with the fuselage, no bones)
FLEX_ARG = 452                           # set by the flight model: 1 = tips FLEX_TIP up, 0 = as modelled (on the ground)
FLEX_ROOT, FLEX_TIP, FLEX_Z = 0.62, 0.40, 0.30
FLEX_LO, FLEX_HI = -0.5, 1.0
FLEX_STATIONS = (1.15, 1.80, 2.45, 3.10, 3.75, 4.55, 5.46)
BREAK_Y = 3.72                           # the outer wing breaks off here, between flap and aileron (arguments 453 left, 454 right:
                                         # 0 whole, 0.02 .. 1 broken, the piece falling away behind; 455 / 456: flap torn off)


def flex_w(y):
    """upward movement and slope at a distance |y| from the centre for argument 1: a cantilever under an even load"""
    L = FLEX_STATIONS[-1] - FLEX_ROOT
    t = max(0.0, (abs(y) - FLEX_ROOT) / L)
    return FLEX_TIP * t * t * (6 - 4 * t + t * t) / 3, FLEX_TIP * (12 * t - 12 * t * t + 4 * t ** 3) / (3 * L)


def flex_keys(slope):
    a = math.degrees(math.atan(slope))
    return [(FLEX_LO, FLEX_LO * a), (0.0, 0.0), (FLEX_HI, FLEX_HI * a)]


def flex_empty(name, lod, y1, y2):
    """parent for stiff parts between two span stations: turns about the point where their chord line crosses the resting wing"""
    side = 1.0 if y1 + y2 > 0 else -1.0
    a, b = sorted((abs(y1), abs(y2)))
    if b - a < 0.05:
        w, k = flex_w((a + b) / 2)
        y0 = (a + b) / 2 - w / k
    else:
        w, k = flex_w(a)[0], (flex_w(b)[0] - flex_w(a)[0]) / (b - a)
        y0 = a - w / k
    piv = Vector((0.0, side * y0, FLEX_Z))
    e = H["empty"](name, lod, piv)
    ax = signed_axis(piv, Vector((1, 0, 0)), piv + Vector((0, side, 0)), Vector((0, 0, 1)))
    anim_rotate(e, FLEX_ARG, name, ax, flex_keys(k))
    return e


def wing_flex(lod, obs):
    base = obs["Base"]
    # 1. the outer wings become a mesh of their own, cut at the stations; the shading stays that of the whole
    bm = bmesh.new()
    bm.from_mesh(base.data)
    for sgn in (1.0, -1.0):
        for y in (FLEX_ROOT, BREAK_Y) + FLEX_STATIONS[:-1] + tuple((a + b) / 2 for a, b in zip((FLEX_ROOT,) + FLEX_STATIONS, FLEX_STATIONS)):
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=(0, sgn * y, 0), plane_no=(0, 1, 0))
    whole = bpy.data.meshes.new("ext_Base_cut")
    bm.to_mesh(whole)
    bm.free()
    for m in base.data.materials:
        whole.materials.append(m)
    whole.update()
    nrm = [Vector(n.vector) for n in whole.corner_normals]
    at = whole.attributes.new("keep_n", "FLOAT_VECTOR", "CORNER")
    for d, n in zip(at.data, nrm):
        d.vector = n

    def part(name, wanted):
        b2 = bmesh.new()
        b2.from_mesh(whole)
        kill = [f for f in b2.faces if not wanted(f.calc_center_median().y)]
        bmesh.ops.delete(b2, geom=kill, context="FACES")
        me = bpy.data.meshes.new(name)
        b2.to_mesh(me)
        b2.free()
        for m in base.data.materials:
            me.materials.append(m)
        ns = [Vector(d.vector).normalized() for d in me.attributes["keep_n"].data]
        me.attributes.remove(me.attributes["keep_n"])
        me.normals_split_custom_set(ns)
        return me
    wings = obj("ext_Wings", part("ext_Wings", lambda y: FLEX_ROOT < abs(y) < BREAK_Y), lod)
    outer = {"L": obj("ext_Wing_L_outer", part("ext_Wing_L_outer", lambda y: y > BREAK_Y), lod),
             "R": obj("ext_Wing_R_outer", part("ext_Wing_R_outer", lambda y: y < -BREAK_Y), lod)}
    base.data = part("ext_Base", lambda y: abs(y) <= FLEX_ROOT)

    # 2. bones: every station has one that turns the wing's tangent there; the skin between two stations blends their bones
    ad = bpy.data.armatures.new("wing_bones")
    arm = bpy.data.objects.new("wing_bones", ad)
    lod.objects.link(arm)
    vl = bpy.context.view_layer
    vl.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    pivots = {}

    def bone(name, p):
        b = ad.edit_bones.new(name)
        b.head = p
        b.tail = p + Vector((0, 0, 0.2))
    bone("still", Vector((0, 0, FLEX_Z)))
    for sgn, s_ in ((1.0, "L"), (-1.0, "R")):
        for i, y in enumerate(FLEX_STATIONS):
            w, k = flex_w(y)
            pivots["%s%d" % (s_, i)] = (sgn, y - w / k, k)
            bone("%s%d" % (s_, i), Vector((0, sgn * (y - w / k), FLEX_Z)))
    bpy.ops.object.mode_set(mode="OBJECT")
    for nm, (sgn, y0, k) in pivots.items():
        pb = arm.pose.bones[nm]
        pb.rotation_mode = "QUATERNION"
        ax = signed_axis(Vector((0, 0, 0)), Vector((1, 0, 0)), Vector((0, sgn, 0)), Vector((0, 0, 1)))
        ax = pb.bone.matrix_local.to_3x3().inverted() @ ax
        for a, deg in flex_keys(k):
            pb.rotation_quaternion = Quaternion(ax, math.radians(deg))
            pb.keyframe_insert("rotation_quaternion", frame=100.0 + 100.0 * a)
        pb.rotation_quaternion = Quaternion((1, 0, 0, 0))
    H["name_action"](arm, FLEX_ARG, "wing_bones")
    st = (FLEX_ROOT,) + FLEX_STATIONS
    for skin in (wings, outer["L"], outer["R"]):
        groups = {n: skin.vertex_groups.new(name=n) for n in ["still"] + list(pivots)}
        for v in skin.data.vertices:
            y, s_ = abs(v.co.y), "L" if v.co.y > 0 else "R"
            i = 0
            while i < len(st) - 2 and y > st[i + 1]:
                i += 1
            t = min(1.0, max(0.0, (y - st[i]) / (st[i + 1] - st[i])))
            inner = "still" if i == 0 else "%s%d" % (s_, i - 1)
            if t < 0.999:
                groups[inner].add([v.index], 1.0 - t, "REPLACE")
            if t > 0.001:
                groups["%s%d" % (s_, i)].add([v.index], t, "REPLACE")
        skin.parent = arm
        md = skin.modifiers.new("Armature", "ARMATURE")
        md.object = arm
    obs["Wings"] = wings
    gone = {k_: wing_break(lod, obs, whole, outer[k_], k_) for k_ in "LR"}       # parents of all that goes with a broken wing

    # 3. everything mounted on the wings follows as stiff parts
    done = {"ext_Wings", "wing_bones"}
    for nm in ("Flap.001", "Flap.002", "Flap.003", "Flap.004"):
        o = obs[nm]
        ys = [o.location.y + v.co.y for v in o.data.vertices]
        fe = flex_empty("flex_" + nm.replace(".", "_"), lod, min(ys), max(ys))
        side = "L" if min(ys) > 0 else "R"
        if nm in ("Flap.001", "Flap.003"):
            attach(fe, gone[side])
        else:
            fv = H["empty"]("flap_vis_" + side, lod, (0, 0, 0))
            anim_visible(fv, 455 if side == "L" else 456, "flap_gone_" + side, 0.5, invert=True)
            attach(fe, fv)
        attach(o, fe)
    skip = {o.name for o in lod.objects if o.parent}
    parents = {}
    for o in list(lod.objects):
        if o.name in done or o.name in skip or o.parent or o.name.startswith(("flex_", "main_", "stabilizer", "stump_", "piece_")):
            continue
        if o.type == "MESH":
            ys = [o.location.y + v.co.y for v in o.data.vertices]
        elif o.type == "LIGHT":
            ys = [o.location.y]
        else:
            continue
        a, b = min(ys), max(ys)
        if min(abs(a), abs(b)) < 1.5 or a * b < 0:         # the gear, the tail and the fuselage stay
            continue
        key = round((a + b) / 2 * 5) / 5
        if key not in parents:
            parents[key] = flex_empty("flex_%s%d" % ("L" if key > 0 else "R", abs(key) * 10), lod, key, key)
            if abs(key) > BREAK_Y:
                attach(parents[key], gone["L" if key > 0 else "R"])
        attach(o, parents[key])
    log("flex: %d mountings follow the wings" % len(parents))
    # the exporter reads the resting bones from the current frame
    bpy.context.scene.frame_set(100)
    vl.update()


def broken_face(whole, sgn, out, seed):
    """the torn end of a wing at BREAK_Y: the cross-section filled with splintered foam and glass fibre, shreds of skin standing off its
    rim, two spar stubs. out = +1: seen from outside on the stump, -1: on the piece that breaks off"""
    import random
    r = random.Random(seed)
    y0 = sgn * BREAK_Y
    rim = [(whole.vertices[e.vertices[0]].co.copy(), whole.vertices[e.vertices[1]].co.copy()) for e in whole.edges
           if all(abs(whole.vertices[k].co.y - y0) < 1e-4 for k in e.vertices)]
    bm = bmesh.new()
    ids = {}

    def vert(p):
        k = (round(p.x, 4), round(p.z, 4))
        if k not in ids:
            ids[k] = bm.verts.new(p)
        return ids[k]
    for a, b in rim:
        va, vb = vert(a), vert(b)
        if va is not vb and bm.edges.get((va, vb)) is None:
            bm.edges.new((va, vb))
    bmesh.ops.triangle_fill(bm, edges=bm.edges[:], use_beauty=True)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if not e.is_boundary and e.calc_length() > 0.05], cuts=2, use_grid_fill=False)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    d = sgn * out
    for v in bm.verts:
        if not v.is_boundary:
            v.co += Vector((r.uniform(-0.01, 0.01), d * r.uniform(-0.09, 0.05), 0))
    for f in bm.faces:
        f.material_index = 0
    for a, b in rim:                                  # shreds of the skin
        if (b - a).length < 0.004:
            continue
        n = max(1, int((b - a).length / 0.05))
        for k in range(n):
            p, q = a.lerp(b, k / n), a.lerp(b, (k + 1) / n)
            L = r.uniform(0.01, 0.10) * (2.2 if r.random() < 0.12 else 1.0)
            t = p.lerp(q, r.uniform(0.1, 0.9)) + Vector((r.uniform(-0.02, 0.02), d * L, r.uniform(-0.25, 0.25) * L))
            bm.faces.new([bm.verts.new(c) for c in (p, q, t)]).material_index = 1
    xs = [p.x for e in rim for p in e]
    x0, x1 = min(xs), max(xs)
    for fx, w in ((0.68, 0.055), (0.30, 0.035)):          # the spars
        x = x0 + (x1 - x0) * fx
        near = [p.z for e in rim for p in e if abs(p.x - x) < 0.05]
        if near:
            z0, z1 = min(near) + 0.012, max(near) - 0.012
            box = bm_box(Vector((x, y0 + d * 0.05, (z0 + z1) / 2)), (w, 0.26, max(0.02, z1 - z0)))
            tmp = bpy.data.meshes.new("tmp")
            box.to_mesh(tmp); box.free()
            k = len(bm.faces)
            bm.from_mesh(tmp)
            bpy.data.meshes.remove(tmp)
            bm.faces.ensure_lookup_table()
            for f in bm.faces[k:]:
                f.material_index = 2
    return bm


def wing_break(lod, obs, whole, skin, side):
    """the outer wing of one side: whole while the argument is 0, then the torn stump and the piece falling away"""
    sgn, arg = (1.0, 453) if side == "L" else (-1.0, 454)
    mats = [material("da20_break_foam", (0.50, 0.42, 0.22), rough=0.95), material("da20_break_skin", (0.72, 0.71, 0.64), rough=0.7),
            material("da20_break_spar", (0.035, 0.035, 0.04), rough=0.6)]
    anim_visible(skin, arg, "wing_whole_" + side, 0.01, invert=True)
    vis = H["empty"]("wing_vis_" + side, lod, (0, 0, 0))
    anim_visible(vis, arg, "wing_parts_" + side, 0.01, invert=True)
    st = mesh_object("stump_" + side, broken_face(whole, sgn, 1.0, 11), lod, mats, two_sided=True)
    attach(st, flex_empty("flex_stump_" + side, lod, sgn * BREAK_Y, sgn * BREAK_Y))
    anim_visible(st, arg, "wing_stump_" + side, 0.01)

    # the piece: skin, aileron and torn end as one stiff body that is left behind, tumbling
    c = Vector((-0.45, sgn * 4.6, 0.38))
    go = H["empty"]("piece_go_" + side, lod, c)
    keys = [(0.0, (0, 0, 0))]
    for k in range(0, 26):
        a = 0.02 + 0.98 * k / 25
        t = 2.5 * (a - 0.02) / 0.98
        keys.append((a, (-13.0 * t * t / (1 + 0.12 * t), sgn * 1.6 * t, 2.4 * t - 1.5 * t * t)))
    anim_translate(go, arg, "piece_go_" + side, keys)
    turn = H["empty"]("piece_turn_" + side, lod, c)
    attach(turn, go)
    anim_rotate(turn, arg, "piece_turn_" + side, Vector((0.80 * sgn, 0.55, 0.25 * sgn)), [(0.0, 0.0), (0.02, 0.0), (0.3, -150.0), (1.0, -760.0)])
    ail = obs["Flap.001" if side == "L" else "Flap.003"]
    parts = [("skin", copy_mesh(skin.data, "piece_skin_" + side), Vector((0, 0, 0))), ("aileron", copy_mesh(ail.data, "piece_aileron_" + side), ail.location.copy())]
    end = mesh_object("piece_end_" + side, broken_face(whole, sgn, -1.0, 23), lod, mats, two_sided=True)
    out = [(end, Vector((0, 0, 0)))]
    for nm, me, at in parts:
        me.vertices  # (copies keep their materials)
        ob = bpy.data.objects.new("piece_%s_%s" % (nm, side), me)
        lod.objects.link(ob)
        out.append((ob, at))
    for ob, at in out:
        ob.data.transform(Matrix.Translation(at - c))
        ob.location = c
        attach(ob, turn)
        if EDM:
            for a, v in ((0.0, False), (0.005, False), (0.015, True), (0.96, True), (0.98, False), (1.0, False)):
                ob.VISIBLE = v
                ob.keyframe_insert("VISIBLE", frame=frame_of(a))
            ob.VISIBLE = True
            name_action(ob, arg, "piece_seen_" + ob.name)
        else:
            ob.hide_render = True
    return vis


def sides_module():
    import importlib.util
    import sys
    if HERE not in sys.path:
        sys.path.insert(0, HERE)
    spec = importlib.util.spec_from_file_location("n227_sides", os.path.join(HERE, "n227_sides.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def elt_module():
    import importlib.util
    spec = importlib.util.spec_from_file_location("n227_elt", os.path.join(HERE, "n227_elt.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def bend_blades(me):
    """The blades after hitting the ground (mesh about the hub, turning in the y-z plane): the outer half of each blade curls
    back towards the cowling, one more than the other, with a twist and a chewed tip."""
    vs = [v.co.copy() for v in me.vertices]
    # blade direction at rest: principal axis of the outer vertices
    far = [p for p in vs if math.hypot(p.y, p.z) > 0.35]
    syy = sum(p.y * p.y for p in far); szz = sum(p.z * p.z for p in far); syz = sum(p.y * p.z for p in far)
    th = 0.5 * math.atan2(2 * syz, syy - szz)
    e = Vector((0, math.cos(th), math.sin(th)))          # along the blade
    t = Vector((0, -math.sin(th), math.cos(th)))         # chordwise, in the disc
    R_ = max(abs(p.dot(e)) for p in vs)
    N = 60
    for v, p in zip(me.vertices, vs):
        r = p.dot(e)
        sgn = 1.0 if r >= 0 else -1.0
        amax, r0, twist = (math.radians(92.0), 0.36 * R_, 26.0) if sgn > 0 else (math.radians(58.0), 0.52 * R_, -16.0)
        a = abs(r)
        if a <= r0:
            continue
        # follow the bent centre line from r0 outwards: the angle to the disc grows along the blade
        L = R_ - r0
        s_, rr, xx, ang = 0.0, r0, 0.0, 0.0
        ds = (a - r0) / N
        for k in range(N):
            s_ += ds
            ang = amax * (s_ / L) ** 0.85
            rr += math.cos(ang) * ds
            xx -= math.sin(ang) * ds
        f = (a - r0) / L
        # cross-section: turned with the bend, twisted, slightly crumpled at the tip
        tw = math.radians(twist) * f * f
        cx, ct = p.x, p.dot(t)
        cx, ct = cx * math.cos(tw) - ct * math.sin(tw), cx * math.sin(tw) + ct * math.cos(tw)
        wob = 0.010 * f * f * math.sin(ct * 90.0 + 3.0 * f)
        v.co = Vector((xx + cx * math.cos(ang) + wob, 0, 0)) + e * sgn * (rr + cx * math.sin(ang)) + t * (ct + 0.012 * f * sgn)
    me.update()
    return me


def build_collision(lod, col, obs, root):
    grey = material("n227_collision", (0.5, 0.5, 0.5))
    base = obs["Base"].data
    vs = [v.co for v in base.vertices]
    a, b = bbox(base)
    tip = max(abs(a.y), abs(b.y))
    fus = [p for p in vs if abs(p.y) < 0.55]
    x_nose = max(p.x for p in fus)
    x_tail = min(p.x for p in fus)

    def box(name, cmin, cmax):
        c = (Vector(cmin) + Vector(cmax)) / 2
        sz = Vector(cmax) - Vector(cmin)
        ob = mesh_object(name, bm_box(c, (abs(sz.x), abs(sz.y), abs(sz.z))), col, [grey])
        set_type(ob, "COLLISION_SHELL")
        ob.hide_render = True
    fx = lambda x: x
    zc_lo, zc_hi = min(p.z for p in fus), max(p.z for p in fus)
    box("NOSE_CENTER", (1.05, -0.45, zc_lo), (x_nose, 0.45, 0.45))
    box("ENGINE", (1.10, -0.35, -0.30), (x_nose - 0.15, 0.35, 0.30))
    box("COCKPIT", (-0.80, -0.58, 0.0), (1.05, 0.58, zc_hi))
    box("FUSELAGE_LEFT_SIDE", (-1.20, 0.0, zc_lo), (0.40, 0.58, 0.20))
    box("FUSELAGE_RIGHT_SIDE", (-1.20, -0.58, zc_lo), (0.40, 0.0, 0.20))
    box("TAIL", (x_tail, -0.30, zc_lo), (-1.20, 0.30, 0.45))
    wing = [p for p in vs if abs(p.y) > 0.7]
    wx0, wx1 = min(p.x for p in wing), max(p.x for p in wing)
    wz0, wz1 = min(p.z for p in wing), max(p.z for p in wing)
    for side, sgn in (("L", 1), ("R", -1)):
        for nm, y0, y1 in (("IN", 0.55, 2.3), ("CENTER", 2.3, 4.0), ("OUT", 4.0, tip)):
            ys = sorted((sgn * y0, sgn * y1))
            box("WING_%s_%s" % (side, nm), (wx0, ys[0], wz0), (wx1, ys[1], wz1))
    sa, sb = bbox(obs["stabilizer"].data) if "stabilizer" in obs else bbox(bpy.data.objects["stabilizer"].data)
    box("STABILIZATOR_L", (sa.x - 0.2, 0.0, sa.z - 0.05), (sb.x, sb.y, sb.z + 0.05))
    box("STABILIZATOR_R", (sa.x - 0.2, sa.y, sa.z - 0.05), (sb.x, 0.0, sb.z + 0.05))
    ra, rb = bbox(obs["Rudder Body"].data)
    rl = obs["Rudder Body"].location
    box("RUDDER", (ra.x + rl.x - 0.3, -0.08, ra.z + rl.z), (rb.x + rl.x, 0.08, rb.z + rl.z))
    for nm, wn in (("WHEEL_F", "nose_wheel"), ("WHEEL_L", "main_wheel_L"), ("WHEEL_R", "main_wheel_R")):
        e = bpy.data.objects[wn]
        c = H["rest_location"](e)
        # (moving these shells or the positions in Suspension.lua does not change the height the aircraft stands at)
        box(nm, c - Vector((0.45, 0.13, 0.20)), c + Vector((0.45, 0.13, 0.20)))

    def col_line(name, pts):
        bm_ = bmesh.new()
        vv = [bm_.verts.new(Vector(p)) for p in pts]
        for v0, v1 in zip(vv, vv[1:]):
            bm_.edges.new((v0, v1))
        me = bpy.data.meshes.new(name)
        bm_.to_mesh(me); bm_.free()
        ob_ = bpy.data.objects.new(name, me)
        col.objects.link(ob_)
        set_type(ob_, "COLLISION_LINE")
        ob_.hide_render = True
    # Every line name has a damage cell in DA20-C1.lua (Damage, second table).
    # The lower ends of the three gear lines are where DCS lets the wheels meet the ground: with the lines ending at the axles
    # the aircraft stood 0.675 m high (DA20_ground.log) with half of every wheel in the ground, whatever the positions in
    # Suspension.lua and the shells were. They end at the bottom of the unloaded tyres, 5 mm up (the measured height was
    # 4 mm more than the line ends gave).
    TYRE_END = TYRE_R - 0.005
    for nm, wn, root_off in (("FRONT_GEAR", "nose_wheel", (0.0, 0.0, 0.35)), ("LEFT_GEAR", "main_wheel_L", (0.0, -0.40, 0.65)),
                             ("RIGHT_GEAR", "main_wheel_R", (0.0, 0.40, 0.65))):
        c = H["rest_location"](bpy.data.objects[wn])
        col_line(nm, [c + Vector(root_off), c - Vector((0.0, 0.0, TYRE_END))])
    keel = []
    for k in range(16):
        x = x_nose - 0.15 - (x_nose - 0.15 - x_tail - 0.1) * k / 15
        sl = [p.z for p in fus if abs(p.x - x) < 0.08 and abs(p.y) < 0.15]
        if sl:
            keel.append((x, 0.0, min(sl) + 0.01))
    col_line("FUSELAGE_BOTTOM", keel)
    top = []
    for k in range(12):
        x = x_nose - 0.3 - (x_nose - 0.3 - x_tail - 0.3) * k / 11
        sl = [p.z for p in fus if abs(p.x - x) < 0.08 and abs(p.y) < 0.15]
        if sl:
            top.append((x, 0.0, max(sl) - 0.01))
    col_line("FUSELAGE_TOP", top)
    for side, sgn in (("L", 1), ("R", -1)):
        pts = []
        for k in range(8):
            y = 0.7 + (tip - 0.75) * k / 7
            sl = [p for p in wing if abs(p.y - sgn * y) < 0.08]
            if sl:
                le = max(sl, key=lambda p: p.x)
                pts.append((le.x - 0.03, le.y, le.z))
        te = [p for p in wing if abs(p.y - sgn * (tip - 0.05)) < 0.1]
        if te:
            t_ = min(te, key=lambda p: p.x)
            pts.append((t_.x + 0.05, t_.y, t_.z))
        col_line("WING_%s_LINE" % side, pts)
    col_line("TAIL_LINE", [(x_tail + 0.05, 0.0, zc_lo + 0.1), (ra.x + rl.x, 0.0, ra.z + rl.z), (rb.x + rl.x - 0.2, 0.0, rb.z + rl.z)])
    for side, y in (("L", sb.y), ("R", sa.y)):
        col_line("STAB_%s_LINE" % side, [((sa.x + sb.x) / 2, 0.0, sb.z), ((sa.x + sb.x) / 2, y, sb.z)])
    hub = bpy.data.objects["prop_rot"]
    hc = H["rest_location"](hub)
    pr = bbox(obs["Propeller Fan"].data)
    rad = max(abs(pr[0].z), abs(pr[1].z), abs(pr[0].y), abs(pr[1].y))
    # the whole disc counts, whatever the blades' position: two crossed diameters
    k = rad * math.sqrt(0.5)
    for i, sg in ((1, 1.0), (2, -1.0)):
        col_line("PROP_LINE_%d" % i, [(hc.x, -k * sg, hc.z - k), (hc.x, 0.0, hc.z - rad), (hc.x, k * sg, hc.z - k), (hc.x, k * sg, hc.z + k)])
    a2, b2 = Vector((x_tail - 0.1, -tip, -1.2)), Vector((x_nose + 0.1, tip, 1.6))
    bb = H["empty"]("Bounding_Box", root, (a2 + b2) / 2, kind="CUBE", size=1.0)
    bb.scale = (b2 - a2) / 2
    set_type(bb, "BOUNDING_BOX")
    ub = H["empty"]("User_Box", root, (a2 + b2) / 2, kind="CUBE", size=1.0)
    ub.scale = (b2 - a2) / 2 * 0.98
    set_type(ub, "USER_BOX")


# ------------------------------------------------------------------------------------------- the wreck
WRECK_Z = 0.0                            # height of the ground in the wreck model. DCS sets the wreck down on its origin; if it hangs in the
                                         # air or sinks, change this (metres, + = the wreck lies lower)
WRECK_PARTS = {"Base", "Flap", "Flap.001", "Flap.002", "Flap.003", "Flap.004", "Flap.005", "Back Wing", "Rudder Body", "Plane Seat", "Seat Top", "Back Support",
               "Plane Door Body", "Propeller Fan", "Propeller Fan.001", "Propeller Center", "Legs", "Front Leg", "Front Gear",
               "Wheel", "Wheel.001", "Wheel.002", "Rim", "Rim.002", "Rim.005", "Bottom Wing"}


def build_wreck(baked):
    """The aircraft after a crash and a fire, for DCS to put in its place ("DA20-C1-wreck" in DA20-C1.lua): the same shapes, broken at the
    wings, behind the cabin and at the firewall, crushed onto the ground. One dirty and burnt texture (tools/gen_wreck_texture.py)."""
    from mathutils import noise
    import random
    r = random.Random(4)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    root = bpy.data.collections.new("Export")
    bpy.context.scene.collection.children.link(root)
    lod = collection("LOD_0_10000", root)
    skin = material("da20_wreck", (1, 1, 1), tex="da20_wreck", rough=0.92)
    fibre = material("da20_break_foam", (0.50, 0.42, 0.22), rough=0.95)
    black = material("da20_wreck_char", (0.03, 0.03, 0.03), rough=0.95)
    rubber = material("da20_wreck_rubber", (0.035, 0.035, 0.04), rough=0.9)

    def turn(p, piv, ax, deg):
        return piv + Quaternion(Vector(ax).normalized(), math.radians(deg)) @ (p - piv)
    YB_L, YB_R = BREAK_Y, 2.15                       # where the wings are broken
    XT, XF = -2.35, 0.95                             # tail boom, firewall

    def place(p, part):
        """from the whole aircraft to where the piece lies; part = L1 L2 R1 R2 cabin nose tail"""
        p = p.copy()
        if part in ("L1", "L2"):
            if part == "L2":                         # outer left wing: torn back, lying on its lower side
                p = turn(p, Vector((0, YB_L, 0.25)), (0, 0, 1), 38) + Vector((-0.75, 0.45, 0))
                p = turn(p, Vector((0, YB_L, 0.25)), (1, 0, 0), -9)
                p.z -= 0.16
            else:
                p = turn(p, Vector((0, 0.6, 0.10)), (0, 0, 1), 7)
                p = turn(p, Vector((0, 0.6, 0.10)), (1, 0, 0), -5.0)
        elif part in ("R1", "R2"):
            p = turn(p, Vector((0, -0.6, 0.10)), (0, 0, 1), -4)
            p = turn(p, Vector((0, -0.6, 0.10)), (1, 0, 0), 4.0)
            if part == "R2":                         # outer right wing: folded up at the break, leading edge down
                q = Vector((0, -YB_R, 0.10))
                p = turn(p, q, (1, 0, 0), -17) + Vector((-0.10, -0.08, -0.03))
        elif part == "tail":
            q = Vector((XT, 0, 0.20))
            p = turn(p, q, (0, 0, 1), -24)
            p = turn(p, q, (0, 1, 0), -7.0) + Vector((-0.22, 0.06, -0.12))
            p = turn(p, q, (1, 0, 0), 11)
        elif part == "nose":
            q = Vector((XF, 0, 0.0))
            d = p.x - XF
            p.x = XF + d * 0.62                      # pushed in
            p = turn(p, q, (0, 1, 0), 13) + Vector((0.0, -0.05, -0.03))
        # crushed and buckled
        k = 1.0 if part in ("cabin", "nose") else 0.35
        n = noise.noise_vector(p * 1.7) * 0.055 * k + noise.noise_vector(p * 5.0) * 0.022 * k
        p += Vector(n)
        if part == "cabin" and p.z > 0.35:
            p.z = 0.35 + (p.z - 0.35) * 0.62
        return p
    BELLY = -0.21                                    # lowest point of the fuselage and wings afterwards, now the ground

    def add(name, bm, mats, uv=True):
        me = bpy.data.meshes.new("wreck_" + name)
        bm.normal_update()
        lay = bm.loops.layers.uv.verify()
        for f in bm.faces:
            f.smooth = f.material_index == 0
            for l in f.loops:
                c = l.vert.co
                l[lay].uv = (0.5 + c.x / 12, 0.5 + (c.y + 0.7 * c.z) / 12)
        bm.to_mesh(me)
        bm.free()
        for m in mats:
            me.materials.append(m)
        for n_ in list(me.uv_layers)[1:]:
            me.uv_layers.remove(n_)
        me.transform(Matrix.Translation((0, 0, -BELLY - WRECK_Z)))
        ob = bpy.data.objects.new("wreck_" + name, me)
        lod.objects.link(ob)
        if EDM:
            ob.EDMProps.TWO_SIDED = True
        return ob

    def cut(bm, co, no, inner):
        """keep one side of a plane; the torn rim gets a ragged edge"""
        res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=co, plane_no=no, clear_inner=inner, clear_outer=not inner)
        for g in res["geom_cut"]:
            if isinstance(g, bmesh.types.BMVert):
                g.co += Vector(no) * (1 if inner else -1) * r.uniform(-0.05, 0.14)

    def source(names):
        bm = bmesh.new()
        for n in names:
            if n in baked:
                bm.from_mesh(baked[n][0])
        for l in list(bm.loops.layers.uv.values()):
            bm.loops.layers.uv.remove(l)
        for l in list(bm.loops.layers.float_vector.values()):
            bm.loops.layers.float_vector.remove(l)
        for f in bm.faces:
            f.material_index = 0
        return bm

    def finish(bm, part, name, mats=None, floor=True):
        fine = [e for e in bm.edges if e.calc_length() > 0.28]
        if fine:
            bmesh.ops.subdivide_edges(bm, edges=fine, cuts=2, use_grid_fill=True)
        for v in bm.verts:
            v.co = place(v.co, part)
            if floor and v.co.z < BELLY - 0.02:
                v.co.z = BELLY - 0.02 + (v.co.z - BELLY + 0.02) * 0.08
        return add(name, bm, mats or [skin, fibre, black])

    # body and wings, piece by piece (the engine side of the firewall is gone with the gear; the fire has eaten the cabin roof)
    R1, R2 = 0.62, 0.62
    for part, names, cuts in (
            ("L1", ["Base", "Flap.002"], [((0, R1, 0), (0, 1, 0), True), ((0, YB_L, 0), (0, 1, 0), False)]),
            ("L2", ["Base", "Flap.001"], [((0, YB_L, 0), (0, 1, 0), True)]),
            ("R1", ["Base", "Flap.004"], [((0, -R2, 0), (0, 1, 0), False), ((0, -YB_R, 0), (0, 1, 0), True)]),
            ("R2", ["Base", "Flap.004", "Flap.003"], [((0, -YB_R, 0), (0, 1, 0), False)]),
            ("cabin", ["Base", "Plane Seat", "Back Support"], [((0, R1, 0), (0, 1, 0), False), ((0, -R2, 0), (0, 1, 0), True), ((XT, 0, 0), (1, 0, 0), True), ((XF, 0, 0), (1, 0, 0), False)]),
            ("nose", ["Base", "Propeller Center"], [((XF, 0, 0), (1, 0, 0), True)]),
            ("tail", ["Base", "Back Wing", "Flap", "Flap.005", "Rudder Body", "Bottom Wing"], [((XT, 0, 0), (1, 0, 0), False)])):
        bm = source(names)
        for co, no, inner in cuts:
            cut(bm, co, no, inner)
        finish(bm, part, part)
    # canopy frame, thrown off to the left
    bm = source(["Plane Door Body"])
    for v in bm.verts:
        p = turn(v.co, Vector((0, 0, 0.6)), (0.3, 1, 0.1), 163)
        p = turn(p, Vector((0, 0, 0.6)), (0, 0, 1), 50) + Vector((1.35, 2.25, 0))
        v.co = p + Vector(noise.noise_vector(p * 3.0)) * 0.05
    low = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z += BELLY - low - 0.02
    add("canopy", bm, [skin])
    # propeller: a splintered blade beside the nose, the other one still on
    for k, (n, at, deg) in enumerate((("Propeller Fan", Vector((2.05, 0.95, 0)), 70), ("Propeller Fan.001", Vector((1.42, -0.42, 0)), -25))):
        bm = source([n])
        c = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
        cut(bm, c + Vector((0, 0.14 if k == 0 else -0.10, 0)), (0, 1, 0), k == 1)
        for v in bm.verts:
            v.co = turn(turn(v.co - c, Vector(), (0, 1, 0), 78), Vector(), (0, 0, 1), deg) + at
        low = min(v.co.z for v in bm.verts)
        for v in bm.verts:
            v.co.z += BELLY - low - 0.01
        add("blade%d" % k, bm, [black])
    # legs and wheels, knocked off
    for k, (names, at, deg, mat) in enumerate(((["Wheel", "Rim"], (-1.7, 1.9, 0), 82, rubber), (["Wheel.001", "Rim.002"], (0.75, -1.75, 0), 75, rubber),
                                                (["Wheel.002", "Rim.005", "Front Gear"], (2.35, -0.75, 0), 66, rubber), (["Legs"], (-0.10, 0.1, 0), 0, black), (["Front Leg"], (1.2, -1.05, 0), 0, black))):
        bm = source(names)
        if names[0] == "Legs":
            for v in bm.verts:
                v.co.z = v.co.z * 0.22 - 0.13
                v.co = Vector((v.co.x, v.co.y * 1.55, v.co.z))
        else:
            c = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
            for v in bm.verts:
                v.co = turn(v.co - c, Vector(), (1, 0.4 if k % 2 else -0.3, 0), deg) + Vector(at)
            low = min(v.co.z for v in bm.verts)
            for v in bm.verts:
                v.co.z += BELLY - low - 0.01
        add("gear%d" % k, bm, [mat])
    # splinters and shreds around it
    bm = bmesh.new()
    for k in range(150):
        a, d = r.uniform(0, 6.283), abs(r.gauss(0, 1.7)) + 0.6
        c = Vector((0.4 + math.cos(a) * d, math.sin(a) * d * 1.15, BELLY + r.uniform(0.0, 0.03)))
        L = r.uniform(0.04, 0.26) * (1.8 if r.random() < 0.1 else 1)
        q = Quaternion(Vector((r.gauss(0, 0.25), r.gauss(0, 0.25), 1)).normalized(), r.uniform(0, 6.283))
        n = r.choice((3, 4, 5))
        f = bm.faces.new([bm.verts.new(c + q @ Vector((math.cos(6.283 * i / n) * L * r.uniform(0.5, 1), math.sin(6.283 * i / n) * L * r.uniform(0.2, 0.7), r.uniform(0, 0.25) * L))) for i in range(n)])
        f.material_index = r.choice((0, 0, 0, 1, 2))
    add("debris", bm, [skin, fibre, black])
    # spars and ribs sticking out of the breaks
    bm = bmesh.new()
    for part, p, ax in (("L1", (-0.10, YB_L + 0.06, 0.32), (0, 1, 0)), ("L2", (-0.10, YB_L - 0.02, 0.32), (0, 1, 0)), ("R1", (-0.02, -YB_R - 0.10, 0.18), (0, 1, 0)), ("R2", (-0.02, -YB_R, 0.18), (0, 1, 0)),
                        ("tail", (XT + 0.05, 0.05, 0.25), (1, 0, 0)), ("nose", (XF - 0.05, 0.2, 0.25), (1, 0, 0)), ("nose", (XF - 0.05, -0.22, 0.2), (1, 0, 0))):
        b = bm_box(Vector(p), (0.05 if ax[1] else 0.4, 0.42 if ax[1] else 0.05, 0.09))
        tmp = bpy.data.meshes.new("tmp")
        for v in b.verts:
            v.co = place(v.co, part)
        b.to_mesh(tmp); b.free()
        bm.from_mesh(tmp); bpy.data.meshes.remove(tmp)
    # the engine: a dark block with four finned cylinders, seen through the torn cowling
    for c, sz in ((Vector((1.35, 0, 0.12)), (0.55, 0.34, 0.26)), (Vector((1.22, 0.26, 0.14)), (0.17, 0.24, 0.17)), (Vector((1.48, 0.26, 0.14)), (0.17, 0.24, 0.17)),
                  (Vector((1.22, -0.26, 0.14)), (0.17, 0.24, 0.17)), (Vector((1.48, -0.26, 0.14)), (0.17, 0.24, 0.17))):
        b = bm_box(c, sz)
        for v in b.verts:
            v.co = place(v.co, "nose") + Vector((0.05, 0, 0))
        tmp = bpy.data.meshes.new("tmp")
        b.to_mesh(tmp); b.free()
        bm.from_mesh(tmp); bpy.data.meshes.remove(tmp)
    add("frames", bm, [black])

    pts = [o.location + v.co for o in lod.objects for v in o.data.vertices]
    a2, b2 = (Vector([f(p[k] for p in pts) for k in range(3)]) for f in (min, max))
    log("wreck: %d faces, x %.2f %.2f  y %.2f %.2f  z %.2f %.2f" % (sum(len(o.data.polygons) for o in lod.objects), a2.x, b2.x, a2.y, b2.y, a2.z, b2.z))
    for nm, kind, k in (("Bounding_Box", "BOUNDING_BOX", 1.0), ("User_Box", "USER_BOX", 0.98)):
        e = H["empty"](nm, root, (a2 + b2) / 2, kind="CUBE", size=1.0)
        e.scale = (b2 - a2) / 2 * k
        set_type(e, kind)


def report_positions():
    """values the Lua side needs (printed so they can be copied into Suspension.lua / Views.lua)"""
    for wn in ("nose_wheel", "main_wheel_L", "main_wheel_R"):
        c = H["rest_location"](bpy.data.objects[wn])
        log("%s axle DCS (%.3f, %.3f, %.3f)" % (wn, c.x, c.z, -c.y))
    log("eye DCS (%.3f, %.3f, %.3f)" % EYE_DCS)


def run():
    prefs = bpy.context.preferences.edit
    old = prefs.keyframe_new_interpolation_type
    prefs.keyframe_new_interpolation_type = "LINEAR"
    try:
        mod = OPTS["mod"] or (None if OPTS["no_export"] else default_mod_dir())
        only = OPTS["only"]
        if only in (None, "exterior"):
            baked = load_source()
            build_exterior(baked)
            report_positions()
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "N227_exterior.blend"))
            export(os.path.join(mod, "Shapes", "DA20-C1.edm") if mod else None)
        if only in (None, "exterior", "wreck"):
            if only == "wreck":
                baked = load_source()
            build_wreck(baked)
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "N227_wreck.blend"))
            export(os.path.join(mod, "Shapes", "DA20-C1-wreck.edm") if mod else None)
        if only in (None, "cockpit"):
            baked = load_source()
            import importlib.util
            spec = importlib.util.spec_from_file_location("n227_cockpit", os.path.join(HERE, "n227_cockpit.py"))
            ck = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(ck)
            ck.build(globals(), baked)
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "N227_cockpit.blend"))
            export(os.path.join(mod, "Cockpit", "Shapes", "Cockpit_DA20-C1.edm") if mod else None)
    finally:
        prefs.keyframe_new_interpolation_type = old


run()
