"""
Cockpit model for build_n227.py: the purchased model's cabin with the mod's G500 panel.

Coordinates: source units (x left, y aft, z up) are used for everything that refers to the purchased model; the
cockpit model itself is built in the Blender aircraft frame relative to the eye point (DCS cockpit origin).
"""
import bpy
import bmesh
import math
from mathutils import Vector, Matrix, Quaternion, geometry

G = None
H = None


# ------------------------------------------------------------------------------------------- coordinates
def ck(x, y, z):
    """source point -> cockpit model (Blender, relative to the eye)"""
    return G["src_to_ac"](x, y, z) - G["EYE_AC"]


def dv(dx, dy, dz):
    """source displacement -> Blender displacement"""
    S = G["S"]
    return Vector((-dy * S, dx * S, dz * S))


def to_src(p_ac):
    """Blender aircraft point -> source point"""
    S, CX, CZ = G["S"], G["CX"], G["CZ"]
    return Vector((p_ac.y / S, (CX - p_ac.x) / S, (p_ac.z - CZ) / S))


import os as _os
import sys as _sys
_here = _os.path.dirname(_os.path.abspath(__file__)) if "__file__" in globals() else _os.getcwd()
if _here not in _sys.path:
    _sys.path.insert(0, _here)
import importlib as _il
import n227_layout as L
_il.reload(L)
import n227_labels as T
_il.reload(T)
from n227_layout import *          # noqa: F401,F403  (positions shared with tools/gen_n227_panel.py)

LIFT = INSERT_Y - FACE_Y

# old instrument centres (pointer pivots of the purchased model)
OLD = {"ASI": (0.679, 0.2369), "AI": (0.5123, 0.2365), "ALT": (0.3507, 0.2368), "RPM": (0.1856, 0.2365)}
OLD_BOX = {"ASI": (0.60, 0.76, 0.16, 0.315), "AI": (0.435, 0.595, 0.16, 0.315), "ALT": (0.275, 0.433, 0.16, 0.315),
           "RPM": (0.11, 0.268, 0.16, 0.315)}
DELETE_BOXES = [(0.11, 0.76, 0.003, 0.159),        # turn coordinator, DG, VSI, CDI row
                (0.585, 0.65, 0.305, 0.37),        # suction gauge
                (0.445, 0.555, 0.31, 0.42),        # clock / voltmeter unit
                (0.115, 0.25, 0.365, 0.44)]        # trim indicator / annunciator blanks (rebuilt by the mod)
COMPASS_BOX = (0.29, 0.42, 0.30, 0.42)
STACK_BOX = (-0.262, 0.058, -0.03, 0.38)
STACK_REMOVE = {"Booleans.017", "Circle.239", "Circle.240", "Circle.241", "Circle.242", "Company Logo"}
ALSO_DELETE = {"Key Tier", "Company Logo",
               # fuel prime toggle, the purchased light switch strip with its flood knob, and the switch plate printed
               # for the old switch order: the reference strip is rebuilt
               "Fuel Prime Plate", "Fuel Prime Toggler", "Steel Knob", "Knob Cover.021", "Small Switch Panel",
               "Switch Panel", "Flood Knob",
               "Numbers Wheel", "Numbers Wheel.001", "Numbers Wheel.002", "Numbers Wheel.003",       # hour meter: new wheels
               "Label Panels"}       # the purchased panel's printed placards: all replaced by the new panel artwork

# parts of the purchased panel moved to their reference aircraft places: name -> (dx, dy, dz) from their original position
_dv = (VENT_L[0] - 0.8495, LIFT + 0.0005, VENT_L[1] + 0.0485)
_dh = (HOBBS_C[0] + 0.4915, LIFT, HOBBS_C[1] + 0.077)
_strip_dy = TOP_Y - 1.233
MOVES = {"L Speaker": _dv, "L Speaker Cover": _dv,
         "Quartz": _dh, "Numbers Wheel": _dh, "Numbers Wheel.001": _dh, "Numbers Wheel.002": _dh, "Numbers Wheel.003": _dh,
         "Screw.002": _dh, "Screw.003": _dh,
         "Battery": (SOCKET_C[0] + 0.3655, 0.0075, SOCKET_C[1] + 0.072),
         "Beacon Switch.003": (GENBAT_C[0] - 0.142, 0.0045, GENBAT_C[1] + 0.052),      # GEN/BAT
         "Beacon Switch.004": (GENBAT_C[0] - 0.142, 0.0045, GENBAT_C[1] + 0.052),
         "Beacon Switch.001": (AVM_C[0] - 0.253, 0.0045, AVM_C[1] + 0.059),              # AVIONIC MASTER
         "Beacon Switch.002": (FPUMP_C[0] - 0.213, 0.0045, FPUMP_C[1] + 0.059),          # FUEL PUMP
         "Beacon Switch.005": (LIGHT_SW["LAND"] - 0.6545, _strip_dy, SW_Z + 0.0645),
         "Beacon Switch.006": (LIGHT_SW["TAXI"] - 0.6155, _strip_dy, SW_Z + 0.0645),
         "Beacon Switch.007": (LIGHT_SW["NAV"] - 0.578, _strip_dy, SW_Z + 0.0645),
         "Beacon Switch": (LIGHT_SW["MAP"] - 0.540, _strip_dy, SW_Z + 0.0645),
         "Instrument Knob": (INSTLT_C[0] - 0.485, _strip_dy, INSTLT_C[1] + 0.074),
         "R Speaker": (VENT_R[0] + 0.842, LIFT + 0.0005, VENT_R[1] + 0.0485),
         "R Speaker Cover": (VENT_R[0] + 0.842, LIFT + 0.0005, VENT_R[1] + 0.0485),
         "Engine Starter Key": (KEY_C[0] - 0.347, TOP_Y - FACE_Y + 0.0005, KEY_C[1] + 0.0525)}
ENGINE_BOX = (-0.545, -0.30, -0.04, 0.42)         # engine gauges and their needles / screws
BREAKER_BOX = (-0.95, -0.555, -0.13, 0.345)       # the purchased breaker panel (rebuilt to the reference layout)
# purchased breakers used as templates for the rebuilt panel, by the amps printed on the knob
BRK_TEMPLATE = {"5": "Start Knob", "2": "Fuel Press Knob", "3": "Trim Knob", "10": "Fuel Pump Knob", "20": "Master Knob",
                "1": "Equip Cooling Knob"}
STACK_X = (STACK[0], STACK[1])
# their displays (source, before lowering)
DISPLAYS = {"GNS": (-0.1975, -0.0025, 0.1885, 0.292), "SL40": (-0.2485, 0.0485, 0.1315, 0.1555),
            "GTX": (-0.187, -0.0115, 0.0595, 0.097)}
# Hobbs window: original rectangle moved with the meter and scaled about its centre
HOBBS_WIN = tuple(c + (v - c) * HOBBS_SCALE for v, c in zip((-0.506 + _dh[0], -0.462 + _dh[0], -0.101 + _dh[2], -0.062 + _dh[2]),
                                                           (HOBBS_C[0], HOBBS_C[0], HOBBS_C[1], HOBBS_C[1])))
# the meter's real window (measured on the built model): the dark glass covers all of it
HOBBS_WIN = (HOBBS_C[0] - 0.0290, HOBBS_C[0] + 0.0300, HOBBS_C[1] - 0.0217, HOBBS_C[1] + 0.0219)
# the LCD of the GTX 330 inside that window (measured on a photo of the real unit: 48 % of the face wide, a third of it high)
GTX_LCD = (-0.1755, -0.0287, 0.0704, 0.0921)

# which purchased part every control of the radio stack is (clickable area, animation and lights all follow the part)
STACK_PART = {
    "GMA_MKR": "GPS Button.018", "GMA_COM1": "GPS Button.001", "GMA_COM2": "GPS Button.002", "GMA_COM3": "GPS Button.003",
    "GMA_NAV1": "GPS Button.004", "GMA_NAV2": "GPS Button.005", "GMA_DME": "GPS Button.006", "GMA_ADF": "GPS Button.007",
    "GMA_COM1MIC": "GPS Button.008", "GMA_COM2MIC": "GPS Button.009", "GMA_COM3MIC": "GPS Button.010", "GMA_COM12": "GPS Button.011",
    "GMA_SPKR": "Cube.081", "GMA_PA": "GPS Button.013", "GMA_PILOT": "GPS Button.015", "GMA_CREW": "GPS Button.014",
    "GMA_TEST": "GPS Button.017", "GMA_SENS": "GPS Button.012",
    "GNS_COMPWR": "Navigation Knob", "GNS_VLOCVOL": "Navigation Knob.001", "GNS_COMFLIP": "GPS Button.019", "GNS_NAVFLIP": "GPS Button.020",
    "GNS_CDI": "GPS Button.021", "GNS_OBS": "GPS Button.027", "GNS_MSG": "GPS Button.028", "GNS_FPL": "GPS Button.029", "GNS_PROC": "GPS Button",
    "GNS_DIRECT": "GPS Button.024", "GNS_MENU": "GPS Button.025", "GNS_CLR": "GPS Button.022", "GNS_ENT": "GPS Button.023",
    "SL40_VOL": "Radio Knob.001", "SL40_FLIP": "Radio Button.019", "SL40_EC": "Radio Button.020", "SL40_MON": "Radio Button.021",
    "SL40_RCL": "Radio Button.022", "SL40_MEM": "Radio Button.023",
    "XPDR_IDENT": "Radio Button", "XPDR_VFR": "Radio Button.002", "XPDR_ON": "Radio Button.006", "XPDR_ALT": "Radio Button.001",
    "XPDR_STBY": "Radio Button.007", "XPDR_OFF": "Radio Button.008", "XPDR_FUNC": "Radio Button.010", "XPDR_CRSR": "Radio Button.012",
    "XPDR_STARTSTOP": "Radio Button.009", "XPDR_CLR": "Radio Button.011",
    "XPDR_0": "Radio Button.003", "XPDR_1": "Radio Button.014", "XPDR_2": "Radio Button.015", "XPDR_3": "Radio Button.016",
    "XPDR_4": "Radio Button.018", "XPDR_5": "Radio Button.013", "XPDR_6": "Radio Button.017", "XPDR_7": "key7",
    "XPDR_8": "Radio Button.004", "XPDR_9": "Radio Button.005"}
# concentric knobs, one mesh each in the purchased model: (large knob, small knob, push)
STACK_DUAL = {"GPS Knob.003": ("GNS_KNOB_OUT", "GNS_KNOB_IN", "GNS_KNOB_PUSH"), "GPS Knob.004": ("GNS_GPS_OUT", "GNS_GPS_IN", "GNS_GPS_PUSH"),
              "Radio Knob": ("SL40_FREQ_OUT", "SL40_FREQ_IN", None)}
# keys lettered again (cells of textures/da20_keys): PURC, START, STAY, a blank CLR, 0-8 and a second TEST are misprints of
# the purchased texture; label -> (cell, height as a part of the key's height, turned by degrees)
# engine instruments: purchased needle (its place tells which instrument it was), argument; scales: DIALS in n227_layout.py
ENGINE_PTR = {"EGT": ("Small Meter Pointer.006", 304), "CHT": ("Small Meter Pointer.007", 303), "FUELP": ("Small Meter Pointer.004", 306),
              "FUELQTY": ("Small Meter Pointer.005", 305), "OILT": ("Small Meter Pointer", 301), "OILP": ("Small Meter Pointer.001", 302),
              "AMPS": ("Small Meter Pointer.002", 308), "VOLTS": ("Small Meter Pointer.003", 307)}
# their rockers / knobs on the lower strip -> mod clickables (element id, arg)
STRIP = {"Beacon Switch.005": ("LAND", 107), "Beacon Switch.006": ("TAXI", 108), "Beacon Switch.007": ("NAV", 105),
         "Beacon Switch": ("MAP", 97), "Beacon Switch.001": ("AVMASTER", 102), "Beacon Switch.002": ("FUELPUMP", 103),
         "Beacon Switch.003": ("GEN", 101), "Beacon Switch.004": ("BAT", 100)}



def interp(tab, x):
    if x <= tab[0][0]:
        (x0, y0), (x1, y1) = tab[0], tab[1]
    elif x >= tab[-1][0]:
        (x0, y0), (x1, y1) = tab[-2], tab[-1]
    else:
        for (x0, y0), (x1, y1) in zip(tab, tab[1:]):
            if x0 <= x <= x1:
                break
    return y0 + (y1 - y0) * (x - x0) / (x1 - x0)


# ------------------------------------------------------------------------------------------- object helpers
def src_bbox(me):
    pts = [to_src(v.co + G["EYE_AC"]) for v in me.vertices]
    a = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    b = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return a, b


def in_box(c, box):
    x0, x1, z0, z1 = box
    return x0 <= c.x <= x1 and z0 <= c.z <= z1


def move_obj(ob, d):
    ob.data.transform(Matrix.Translation(d))


def set_pivot(ob, piv):
    """move the object origin to piv without moving the mesh (object must be unparented, identity rotation)"""
    world = ob.location.copy()
    ob.data.transform(Matrix.Translation(world - piv))
    ob.location = piv


def fcurves_of(o):
    """f-curves of an object's action (layered actions in Blender 4.4+ / 5.x, plain ones before)"""
    ad = o.animation_data
    if not ad or not ad.action:
        return []
    a = ad.action
    if hasattr(a, "fcurves"):
        try:
            return list(a.fcurves)
        except Exception:
            pass
    out = []
    try:
        for layer in a.layers:
            for strip in layer.strips:
                for slot in a.slots:
                    cb = strip.channelbag(slot)
                    if cb:
                        out.extend(cb.fcurves)
    except Exception:
        pass
    return out


def vis_range(ob, arg, label, lo, hi):
    """visible only while lo <= argument <= hi (EDM visibility keys)"""
    H = G["H"]
    if not H["EDM"]:
        ob.hide_render = not (lo <= 0.0 <= hi)
        return
    keys = sorted({-1.0, 1.0, max(-1.0, lo - 0.002), max(-1.0, lo + 0.002), min(1.0, hi - 0.002), min(1.0, hi + 0.002)})
    for a in keys:
        ob.VISIBLE = lo <= a <= hi
        ob.keyframe_insert("VISIBLE", frame=H["frame_of"](a))
    ob.VISIBLE = True
    H["name_action"](ob, arg, label)


def red_mat():
    return H["material"]("ck_fuel_red", (0.70, 0.06, 0.04), rough=0.4)


def rot_keys_from_cal(cal_pts, arg_of_value, rest_deg, values):
    keys = []
    for v in values:
        keys.append((arg_of_value(v), interp(cal_pts, v) - rest_deg))
    keys.sort()
    return keys


LIGHT_CELLS = ["green", "lime", "amber", "red", "blue", "white", "warm", "orange"]


def light_cells(lod):
    """map every face of a light on its colour cell of da20_lights"""
    for o in lod.objects:
        if o.type != "MESH":
            continue
        idx = {k: m["light_cell"] for k, m in enumerate(o.data.materials) if m and "light_cell" in m}
        if not idx:
            continue
        uv = (o.data.uv_layers.active or o.data.uv_layers.new(name="UVMap")).data
        for p in o.data.polygons:
            if p.material_index in idx:
                for li in p.loop_indices:
                    uv[li].uv = ((idx[p.material_index] + 0.5) / len(LIGHT_CELLS), 0.5)


# ------------------------------------------------------------------------------------------- night lighting
def glow_anim(m, arg, keys):
    """animate a material's emissive strength with an argument: keys = [(argument value, strength)]"""
    H = G["H"]
    if not H["EDM"] or m.node_tree is None:
        return
    for nd in m.node_tree.nodes:
        if "Emissive Value" in nd.inputs:
            sk = nd.inputs["Emissive Value"]
            for a, v in keys:
                sk.default_value = v
                sk.keyframe_insert("default_value", frame=H["frame_of"](a))
            sk.default_value = keys[0][1]
            ad = m.node_tree.animation_data
            if ad and ad.action:
                ad.action.name = "%d_glow_%s" % (arg, m.name)
                for fc in fcurves_of(m.node_tree):
                    for kp in fc.keyframe_points:
                        kp.interpolation = "LINEAR"
            m["glow_arg"] = arg


# purchased parts with their own light: dials, needles, compass, radio faces and keys
BACKLIT = ("Airspeed P", "Alt Meter P", "Rpm P", "Small Meter", "Amp Meter", "Fuel Meter", "Oil Meter", "PSI ", "Volt Meter", "Numbers Wheel.009",
           "Spherical Compass", "GPS and Radio", "GPS Button", "Radio Button", "Radio Dor", "Long Button")
NOT_BACKLIT = ("Artificial Horizon",)


PAINT_TILE = 0.060                                  # metres per repeat of the paint's surface texture


def paint_skin(m):
    """normal map n227_paint_nm on the material's second uv map ("Skin")"""
    nt = m.node_tree
    node = next((n for n in nt.nodes if n.type == "GROUP" and "Normal (Non-Color)" in n.inputs), None)
    if node is None:
        return
    im = bpy.data.images.get("n227_paint_nm") or bpy.data.images.new("n227_paint_nm", 4, 4)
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


def night_lighting(lod, obs, M, lit_mat):
    """arg 360 gauge / key lighting and 286 overhead panel lamps (INST LT knob), 285 map light (MAP switch), 287 lights and
    lamps dimmed after dark. The arguments reach the design brightness at 0.5; lighting_config.lua can go up to 1."""
    H = G["H"]
    mat = H["material"]
    A = H["LAYOUT"]["anim"]
    # 1. dials and keys: the part's own texture shines (white markings bright, black faces stay black)
    twins = {}
    n_lit = 0
    for n, o in obs.items():
        if not n.startswith(BACKLIT) or n.startswith(NOT_BACKLIT):
            continue
        for k, m in enumerate(o.data.materials):
            if m is None or not m.name.startswith("n227_cockpit") or m.name.endswith("_glow"):
                continue
            if m.name not in twins:
                src = m.name[5:]
                t = G["ext_material"](src, *G["MATDEF"][src][:1], glow=1.0, **G["MATDEF"][src][1])
                glow_anim(t, A["panel_light"], [(0.0, 0.0), (1.0, 1.0)])
                twins[m.name] = t
            o.data.materials[k] = twins[m.name]
            n_lit += 1
    for nm in ("ck_bezels", "ck_key_labels", "ck_gauges", "ck_adi", "ck_dials", "ck_flight", "ck_alt_scales", "ck_tach_wheels"):          # the mod's own G500 keys, key lettering, trim scale
        m = H["MATS"].get(nm)
        if m:
            H["add_glow"](m, 1.0)
            glow_anim(m, A["panel_light"], [(0.0, 0.0), (1.0, 1.0)])
    # 2. indicator lights: full strength by day, about a fifth at night
    for m in list(H["MATS"].values()):
        if m.name.startswith(("ck_led_", "ck_lamp_on_", "ck_trim_led_on", "ck_ann_lit", "n227_tfc_lit")):
            v = {"ck_ann_lit": 3.0, "n227_tfc_lit": 2.5, "ck_trim_led_on": 2.6}.get(m.name, 2.0)
            glow_anim(m, A["led_dim"], [(0.0, v), (1.0, v * 0.2)])
    # 3. overhead light module behind the pilots' heads: two panel lamps, the map light between them
    warm = (1.0, 0.80, 0.56)
    for n, nm, arg, tgt, cone, watts, dist in (
            ("Interior Light.001", "panel_lamp_l", A["flood_light"], Vector((0.68, 0.06, -0.27)), 82.0, 90.0, 2.4),
            ("Interior Light.002", "panel_lamp_r", A["flood_light"], Vector((0.68, -0.60, -0.26)), 82.0, 90.0, 2.4),
            ("Interior Light", "map_light", A["map_light"], Vector((0.28, 0.0, -0.62)), 40.0, 63.0, 1.8)):
        if n not in obs:
            continue
        vs = [obs[n].location + v.co for v in obs[n].data.vertices]
        c = Vector((min(v.x for v in vs), (min(v.y for v in vs) + max(v.y for v in vs)) / 2, (min(v.z for v in vs) + max(v.z for v in vs)) / 2))
        front = max(v.x for v in vs)
        H["lamp_light"](nm, lod, Vector((front + 0.012, c.y, c.z)), tgt - c, arg, "SPOT", watts, cone, warm, dist, linear=True)
        gm = lit_mat("ck_bulb_" + nm, "warm", 0.0)
        glow_anim(gm, arg, [(0.0, 0.0), (1.0, 6.0)])
        H["mesh_object"]("bulb_" + nm, H["bm_sphere"](Vector((front - 0.0035, c.y, c.z)), (0.0036, 0.0036, 0.0036), 14, 8), lod, [gm])
    light_cells(lod)
    # 4. ED's exporter reads the argument of an animated strength from the object
    n_obj = 0
    for o in lod.objects:
        if o.type != "MESH":
            continue
        args = {m["glow_arg"] for m in o.data.materials if m and "glow_arg" in m}
        if args:
            if len(args) > 1:
                print("[N227] WARNING: %s has lights on different arguments %s" % (o.name, args))
            if H["EDM"]:
                o.EDMProps.EMISSIVE_ARG = int(args.pop())
            n_obj += 1
    print("[N227] night lighting: %d purchased surfaces backlit, %d objects with an animated glow" % (n_lit, n_obj))


# ------------------------------------------------------------------------------------------- hour meter
def counter(lod, c, m, name, wheels):
    """wheels of a counter. c: middle of its plate; the wheels stand a little out of it (or of the bottom of its window), so only what is in
    front is seen, as through a slot. Artwork: da20_hobbs, one column each; the argument runs from 0 to 1 in one turn"""
    H = G["H"]

    def wheel(nm, right, up, r, w, out, col, arg):
        axis = Vector((c.x - out + r, c.y - right / 1000, c.z + up / 1000))
        node = H["empty"](name + "_wheel_" + nm, lod, axis)
        n = 60
        bm = bmesh.new()
        lay = bm.loops.layers.uv.new("UVMap")
        ring = [[bm.verts.new((-r * math.cos(2 * math.pi * j / n), s_ * w / 2, r * math.sin(2 * math.pi * j / n))) for s_ in (1, -1)] for j in range(n)]
        first = 0.5 / HOBBS_GLASSES if col == 2 else 0.05                # the middle of the first figure
        for j in range(n):                                       # j counts upward from the front; the next figure comes up from below
            a, b = ring[j], ring[(j + 1) % n]
            f = bm.faces.new((a[0], a[1], b[1], b[0]))
            f.normal_update()
            mid = f.calc_center_median()
            if f.normal.dot(Vector((mid.x, 0, mid.z))) < 0:
                f.normal_flip()
            f.smooth = True
            at = {a[0]: (0, j), a[1]: (1, j), b[1]: (1, j + 1), b[0]: (0, j + 1)}
            for lp in f.loops:
                u, jj = at[lp.vert]
                lp[lay].uv = (0.25 * (col + 0.02 + 0.96 * u), 1 - (first - jj / n))    # (v runs over the edge of the artwork once: it repeats)
        o = H["mesh_object"](name + "_drum_" + nm, bm, lod, [m])
        o.parent = node
        ax = H["signed_axis"](axis, Vector((0, 1, 0)), axis + Vector((-r, 0, 0)), Vector((0, 0, 1)))          # + = the front goes up
        H["anim_rotate_full"](node, arg, name + "_wheel_" + nm, ax)
    for w_ in wheels:
        wheel(*w_)


def hobbs_wheels(lod, c, m):
    """placed after the reference photo: four black wheels and the white one of the tenths (arguments 324..328 = thousands .. tenths), and the
    little wheel with hourglasses at the top right that turns while the meter runs (269)"""
    counter(lod, c, m, "hobbs", [(str(k + 1), -14.3 + 4.7 * k, 0.1, 0.0095, 0.0036, 0.0005, 1 if k == 4 else 0, 324 + k) for k in range(5)]
            + [("run", 10.7, 6.8, 0.0050, 0.0031, 0.00043, 2, 269)])


def tach_wheels(lod, c, m):
    """counter in the rpm gauge, in the window of its plate: four black wheels, the white one of the tenths, a black one of the hundredths
    (arguments 353..358). c: middle of the window, where the front of the purchased model's printed drum was"""
    counter(lod, c, m, "tach", [(str(k + 1), (k - 2.5) * 3.93, 0.0, 0.0095, 0.0036, 0.0, 1 if k == 4 else 0, 353 + k) for k in range(6)])


# ------------------------------------------------------------------------------------------- rain on the canopy
def rain_glass(lod, baked):
    """The inner surface of the canopy and the rear window as cockpit glass, for DCS's rain drops. DCS moves the drops over the glass
    in its texture coordinates, so the whole surface needs one gap-free map without overlaps (seen from the middle of the cabin:
    angle from straight up = distance from the middle) and a normal map for the direction of 'down'."""
    piv = G["src_to_ac"](0.0, 3.308, -0.309)
    eye = G["EYE_AC"]
    mid = Vector((-0.10, 0.0, 0.35))
    m = H["material"]("ck_rain_glass", (0.985, 0.99, 0.995), tex="da20_rain_glass", glass="GLASS_COCKPIT", nm="da20_flat_nm")
    can = H["empty"]("rain_canopy", lod, piv - eye)
    ax = H["signed_axis"](piv, Vector((0, 1, 0)), piv + Vector((1.0, 0, 0)), Vector((0, 0, 1)))
    H["anim_rotate"](can, H["LAYOUT"]["anim"]["canopy"], "canopy", ax, [(0.0, 0.0), (1.0, 55.0)])
    tmax = 0.0
    parts = []
    for name, moves in (("Plane Door Body.001", True), ("Back Window", False)):
        if name not in baked:
            print("[N227] WARNING: no glass", name)
            continue
        me = baked[name][0]
        gl = {i for i, mm in enumerate(me.materials) if mm and "glass" in mm.name}
        fs = [p for p in me.polygons if p.material_index in gl and p.normal.dot(mid - p.center) > 0]
        parts.append((name, moves, me, fs))
        for p in fs:
            for vi in p.vertices:
                tmax = max(tmax, (me.vertices[vi].co - mid).angle(Vector((0, 0, 1))))

    def uv_of(co):
        d = co - mid
        t = d.angle(Vector((0, 0, 1))) / tmax * 0.485
        h = math.hypot(d.x, d.y) or 1.0
        return (0.5 + t * d.y / h, 0.5 + t * d.x / h)          # as seen from below, forward up
    for name, moves, me, fs in parts:
        bm = bmesh.new()
        lay = bm.loops.layers.uv.new("UVMap")
        vm = {}
        off = piv if moves else eye
        wrong = 0
        for p in fs:
            loop = []
            for vi in p.vertices:
                if vi not in vm:
                    v = me.vertices[vi]
                    vm[vi] = (bm.verts.new(v.co + (mid - v.co).normalized() * 0.0015 - off), uv_of(v.co))
                loop.append(vm[vi])
            f = bm.faces.new([v for v, _ in loop])
            f.smooth = True
            q = [u for _, u in loop]
            wrong += sum(q[k][0] * q[(k + 1) % len(q)][1] - q[(k + 1) % len(q)][0] * q[k][1] for k in range(len(q))) <= 0
            for lp, (_, u) in zip(f.loops, loop):
                lp[lay].uv = u
        print("[N227] rain glass %s: %d faces, %d folded in the map" % (name, len(fs), wrong))
        o = H["mesh_object"]("rain_glass_" + ("canopy" if moves else "rear"), bm, lod, [m])
        if moves:
            H["attach"](o, can)
            o.location = (0, 0, 0)
            H["anim_visible"](o, 323, "canopy_gone", invert=True)


# ------------------------------------------------------------------------------------------- build
def build(g, baked):
    global G, H
    G = g
    H = g["H"]
    eye = G["EYE_AC"]
    sc = bpy.context.scene
    root = bpy.data.collections.new("Export")
    sc.collection.children.link(root)
    lod = H["collection"]("LOD_0_1000", root)
    CK_MATS = {"n227_cockpit", "n227_cockpit_props", "n227_cockpit_controllers", "n227_seats"}
    obs = {}
    for name, (me, _) in baked.items():
        mats = {m.name for m in me.materials if m}
        if not (mats & CK_MATS) or name in G["CANOPY"] | G["CANOPY_DROP"] | G["EXT_ONLY"] or name in ("Circle.244", "NurbsPath.006"):   # (its pouches: see n227_sides.py)
            continue
        m2 = me.copy()
        m2.name = "ck_" + name
        m2.transform(Matrix.Translation(-eye))
        ob = bpy.data.objects.new("ck_" + name, m2)
        lod.objects.link(ob)
        obs[name] = ob
    sbox = {n: src_bbox(o.data) for n, o in obs.items()}
    scen = {n: (a + b) / 2 for n, (a, b) in sbox.items()}

    def panel_obj(n):
        if n not in sbox:
            return False
        a, b = sbox[n]
        return 1.12 < scen[n].y < 1.34 and (b.x - a.x) < 0.3

    def remove(n):
        if n in obs:
            bpy.data.objects.remove(obs.pop(n))

    def xf_obj(n, fn, k, yref, dy=0.0):
        """move / scale a purchased part: fn maps its original (x, z) to the new (x, z); depth scales by k about yref"""
        me = obs[n].data
        for v in me.vertices:
            p = to_src(v.co + eye)
            nx, nz = fn(p.x, p.z)
            v.co = ck(nx, yref + (p.y - yref) * k + dy, nz)
        me.update()

    # ---- 1. old flight instruments: delete the lower row and odds and ends; group the standby four
    groups = {k: [] for k in OLD_BOX}
    compass = []
    for n in list(obs):
        if n in ALSO_DELETE:
            remove(n)
            continue
        if not panel_obj(n):
            continue
        c = scen[n]
        if any(in_box(c, b) for b in DELETE_BOXES):
            remove(n)
            continue
        for k, b in OLD_BOX.items():
            if in_box(c, b):
                groups[k].append(n)
                break
        else:
            if in_box(c, COMPASS_BOX) and n != "Label Panels":
                compass.append(n)
    # move the standby instruments (and the compass) to their reference aircraft places, onto the new plate
    for k, names in groups.items():
        ox, oz = OLD[k]
        nx, nz = STBY[k]
        d = dv(nx - ox, LIFT, nz - oz)
        for n in names:
            move_obj(obs[n], d)
    cxs = sum(scen[n].x for n in compass) / max(1, len(compass))
    czs = sum(scen[n].z for n in compass) / max(1, len(compass))
    for n in compass:
        move_obj(obs[n], dv(COMPASS_C[0] - 0.353, LIFT, COMPASS_C[1] - 0.360))
    # engine instruments: both columns move down (reference aircraft: from the flap selector's bottom to near the stack's top)
    engine = [n for n in obs if panel_obj(n) and in_box(scen[n], ENGINE_BOX)]
    for n in engine:
        c = scen[n]
        old = min(ENGINE_MAP, key=lambda g: (g[0] - c.x) ** 2 + (g[1] - c.z) ** 2)
        new = ENGINE_MAP[old]
        xf_obj(n, lambda x, z, o=old, w=new: (w[0] + (x - o[0]) * ENGINE_SCALE, w[1] + (z - o[1]) * ENGINE_SCALE), ENGINE_SCALE, FACE_Y)
    # breaker templates (copied from the purchased breakers before those are removed)
    brk_tpl = {}
    for num, kn in BRK_TEMPLATE.items():
        if kn not in baked:
            continue
        kc = scen[kn]
        parts_ = [n for n in obs if n != kn and panel_obj(n) and (n.startswith("Knob Cover") or n.startswith("Knob Support") or
                                                                  n.startswith("Hexagonal Knob Cover"))
                  and abs(scen[n].x - kc.x) < 0.012 and abs(scen[n].z - kc.z) < 0.012]
        brk_tpl[num] = (kc, [kn] + parts_)
    blank_tpl = None
    for n in obs:
        if n.startswith("Empty Knob Cover") and panel_obj(n):
            blank_tpl = (scen[n], [n])
            break
    # the purchased breaker panel goes (rebuilt below); the right vent is kept and moved
    for n in list(obs):
        if panel_obj(n) and in_box(scen[n], BREAKER_BOX) and not n.startswith("R Speaker"):
            remove(n)
    if "Knob Label Panels" in obs:
        remove("Knob Label Panels")
    # both air vents are black
    vent_black = H["material"]("n227_vent_black", (0.018, 0.018, 0.02), rough=0.45)
    for n in ("L Speaker", "L Speaker Cover", "R Speaker", "R Speaker Cover"):
        if n in obs:
            me = obs[n].data
            me.materials.clear()
            me.materials.append(vent_black)
    # ---- 2. radio stack: scaled to real Garmin size (6.25 in wide) and moved to its reference aircraft place
    for n in list(obs):
        if n in STACK_REMOVE:
            remove(n)
            continue
        if (panel_obj(n) or n == "GPS and Radio") and in_box(scen[n], STACK_BOX) and n != "Label Panels":
            xf_obj(n, stack_xf, STACK_SCALE, FACE_Y)
    for n in ("Flaps Box", "Flap Lights"):
        if n in obs:
            xf_obj(n, flap_xf, FLAP_SCALE, FACE_Y, FLAP_DY)

    # ---- 3. purchased parts moved to their reference aircraft places (vent, Hobbs, switch block, flap selector, key)
    for n, (dx, dy, dz) in MOVES.items():
        if n in obs:
            move_obj(obs[n], dv(dx, dy, dz))
            a_, b_ = sbox[n]
            sbox[n] = (a_ + Vector((dx, dy, dz)), b_ + Vector((dx, dy, dz)))
            scen[n] = scen[n] + Vector((dx, dy, dz))

    def scale_about(names, cx, cy, cz, k, kx=None, kz=None):
        c = ck(cx, cy, cz)
        for n in names:
            if n in obs:
                me = obs[n].data
                for v in me.vertices:
                    d = v.co - c
                    if kx is None and kz is None:
                        v.co = c + d * k
                    else:               # along the panel only (Blender y = source x, Blender z = source z)
                        v.co = Vector((v.co.x, c.y + d.y * (kx or 1.0), c.z + d.z * (kz or 1.0)))
                me.update()

    def scale_own(n, kz, kx=None):
        """resize a rocker about its own centre"""
        if n in obs:
            a_, b_ = src_bbox(obs[n].data)
            m_ = (a_ + b_) / 2
            scale_about([n], m_.x, m_.y, m_.z, 1.0, kx=kx, kz=kz)
    # smaller RPM indicator (reference aircraft), smaller Hobbs meter and ignition key, wide POSITION rocker
    for k_, names_ in groups.items():
        scale_about(names_, STBY[k_][0], INSERT_Y, STBY[k_][1], STBY_SCALE[k_])
    scale_about(compass, COMPASS_C[0], INSERT_Y, COMPASS_C[1] + 0.003, COMPASS_SCALE)
    scale_about(["L Speaker", "L Speaker Cover"], VENT_L[0], INSERT_Y, VENT_L[1], VENT_SCALE)
    scale_about(["R Speaker", "R Speaker Cover"], VENT_R[0], INSERT_Y, VENT_R[1], VENT_SCALE)
    scale_about(["Battery"], SOCKET_C[0], TOP_Y, SOCKET_C[1], SOCKET_SCALE)
    scale_about(["Quartz", "Numbers Wheel", "Numbers Wheel.001", "Numbers Wheel.002", "Numbers Wheel.003", "Screw.002", "Screw.003"],
                HOBBS_C[0], INSERT_Y, HOBBS_C[1], HOBBS_SCALE)
    scale_about(["Engine Starter Key"], KEY_C[0], TOP_Y, KEY_C[1], KEY_SCALE)
    scale_about(["Beacon Switch.007"], LIGHT_SW["NAV"], TOP_Y, SW_Z, 1.0, kx=NAV_WIDE)
    # the purchased rockers are taller than the reference ones
    for n in ("Beacon Switch.005", "Beacon Switch.006", "Beacon Switch.007", "Beacon Switch"):
        scale_own(n, LIGHT_SW_KZ, SW_KX)
    # AVIONIC MASTER and FUEL PUMP: exactly the size of the MAP and STROBE rockers
    for n in ("Beacon Switch.001", "Beacon Switch.002"):
        if n in obs and "Beacon Switch" in obs:
            vs_ = lambda o_: [[v.co[k] for v in o_.data.vertices] for k in range(3)]
            ref_, own_ = [(min(q), max(q)) for q in vs_(obs["Beacon Switch"])], [(min(q), max(q)) for q in vs_(obs[n])]
            for v in obs[n].data.vertices:
                for k in range(3):
                    f_ = (v.co[k] - own_[k][0]) / (own_[k][1] - own_[k][0])
                    mid_ = sum(ref_[0]) / 2 if k == 0 else sum(own_[k]) / 2
                    v.co[k] = mid_ + (f_ - 0.5) * (ref_[k][1] - ref_[k][0])
            obs[n].data.update()
    scale_about(["Instrument Knob"], INSTLT_C[0], TOP_Y, INSTLT_C[1], KS)
    scale_about(["Beacon Switch.003", "Beacon Switch.004"], GENBAT_C[0], TOP_Y, GENBAT_C[1], 1.0, kx=GENBAT_K[0], kz=GENBAT_K[1])
    # the old panel face behind places that now hold moved instruments is pushed back, so the moved parts (which sit
    # partly behind the face plane) are not cut by it
    # (the whole left and centre of the old face goes back, not just discs round the moved parts: triangles half
    # inside such a disc would slant forward across the dials)
    def push_depth(x, z, y):
        for vc in (VENT_L, VENT_R):
            if (x - vc[0]) ** 2 + (z - vc[1]) ** 2 < 0.085 ** 2:
                return 0.09 if y > 1.15 else 0.0
        if y < 1.19:
            return 0.0
        return 0.05
    for n in ("Marker Beacons", "Label Panels"):
        if n not in obs:
            continue
        me = obs[n].data
        for v in me.vertices:
            p = to_src(v.co + eye)
            if 1.15 < p.y < 1.245:
                d = push_depth(p.x, p.z, p.y)
                if d:
                    v.co += dv(0, -d, 0)
        me.update()

    # ---- 4. panel frame for the mod's G500 parts: u = right, v = up, w = toward the pilot, metres
    S = G["S"]
    tgt = G["src_to_ac"](G500_C[0], INSERT_Y, G500_C[1])          # Blender aircraft
    tgt_dcs = Vector((tgt.x, tgt.z, -tgt.y))
    gbox = H["LAYOUT"]["boxes"]["G500"]
    PU, PV, PN = Vector((0, 0, 1)), Vector((0, 1, 0)), Vector((-1, 0, 0))
    H["PU"], H["PV"], H["PN"] = PU, PV, PN
    H["PO"] = tgt_dcs - PU * gbox["u"] - PV * gbox["v"]
    H["EYE"] = Vector(G["EYE_DCS"])
    H["BN"] = H["D"](*PN) - H["D"](0, 0, 0)
    H["BU"] = H["D"](*PU) - H["D"](0, 0, 0)
    H["BV"] = H["D"](*PV) - H["D"](0, 0, 0)

    def uv_of_src(x, z):
        p = G["src_to_ac"](x, INSERT_Y, z)
        q = Vector((p.x, p.z, -p.y)) - H["PO"]
        return q.z, q.y
    qp = H["panel_quat"]()
    PMAT = qp.to_matrix().to_4x4()
    pp = H["pp"]

    def placed(bm_, u, v, w=0.0):
        bmesh.ops.transform(bm_, matrix=Matrix.Translation(pp(u, v, w)) @ PMAT, verts=bm_.verts)
        return bm_
    mat = H["material"]
    # lights that glow: names of the colours (the cells of da20_lights)
    LIT = {k: k for k in LIGHT_CELLS}

    def lit_mat(name, colour, value=2.0):
        # DCS shows a glowing plain colour as white, whatever the colour; a glowing texture keeps its own. So every light uses
        # one cell of da20_lights (tools/gen_adi_lights.py); light_cells() maps the meshes on it at the end.
        m = mat(name, (1, 1, 1), tex="da20_lights", emissive=(1, 1, 1), emissive_value=value, rough=0.6)
        m["light_cell"] = LIGHT_CELLS.index(colour)
        return m
    M = dict(
        panel=mat("ck_panel", (1, 1, 1), tex="da20_panel", rough=0.75),
        gauges=mat("ck_gauges", (1, 1, 1), tex="da20_gauges", rough=0.3),
        bezels=mat("ck_bezels", (1, 1, 1), tex="da20_bezels", rough=0.55),
        ann=mat("ck_ann", (1, 1, 1), tex="da20_ann", rough=0.2),
        ann_lit=mat("ck_ann_lit", (1, 1, 1), tex="da20_ann", emissive=(1, 1, 1), emissive_value=3.0),
        screen=mat("ck_screen", (0.012, 0.012, 0.014), rough=0.08),
        case=mat("ck_case", (0.035, 0.035, 0.037), rough=0.55),
        black=mat("ck_black", (0.02, 0.02, 0.02), rough=0.5),
        knob=mat("ck_knob", (0.03, 0.03, 0.032), rough=0.45),
        chrome=mat("ck_chrome", (0.80, 0.80, 0.82), rough=0.18, metal=1.0),
        metal=mat("ck_metal", (0.55, 0.55, 0.57), rough=0.35, metal=0.8),
        paddle=mat("ck_paddle", (0.86, 0.86, 0.83), rough=0.35),
        paddle_red=mat("ck_paddle_red", (0.80, 0.22, 0.08), rough=0.35),
        satin=mat("ck_satin", (0.42, 0.42, 0.44), rough=0.35, metal=0.9),
    )
    for col, rgb in (("green", (0.15, 1.0, 0.25)), ("amber", (1.0, 0.60, 0.05)), ("red", (1.0, 0.12, 0.08))):
        M["lamp_off_" + col] = mat("ck_lamp_off_" + col, tuple(c * 0.28 for c in rgb), rough=0.15)
        M["lamp_on_" + col] = lit_mat("ck_lamp_on_" + col, LIT[col])
    # the grey face: smooth satin paint (n227_paint: the colour with soft contact shadows, mapped flat over the whole face)
    # with the shallow orange peel of sprayed paint in the light (n227_paint_nm, a small tile on the second uv map); the black
    # plates carry their lettering from two fine sheets and have the same skin
    M["grey"] = mat("n227_paint", (1, 1, 1), tex="n227_paint", rough=0.58)
    M["plates_a"] = mat("n227_plates_a", (1, 1, 1), tex="n227_plates_a", rough=0.60)
    M["plates_b"] = mat("n227_plates_b", (1, 1, 1), tex="n227_plates_b", rough=0.60)
    for k_ in ("grey", "plates_a", "plates_b"):
        paint_skin(M[k_])
    M["plate_black"] = mat("n227_plate_black", (0.03, 0.03, 0.032), rough=0.55)

    # ---- 4b. the light-grey one-piece panel (reference aircraft) with the black sub-plates, placard and lens on top of it
    def uvp(x, z):
        return ((TX0 - x) / (TX0 - TX1), (z - TZ0) / (TZ1 - TZ0))

    TOWARD = dv(0, 1, 0).normalized()           # toward the pilot

    def circle(c, r, n=48):
        return [(c[0] + r * math.cos(2 * math.pi * j / n), c[1] + r * math.sin(2 * math.pi * j / n)) for j in range(n)]

    def rrect(x0, x1, z0, z1, r=0.0, n=4):
        xa, xb, za, zb = min(x0, x1), max(x0, x1), min(z0, z1), max(z0, z1)
        if r <= 0:
            return [(xa, za), (xb, za), (xb, zb), (xa, zb)]
        pts = []
        for cx_, cz_, a0 in ((xb - r, za + r, -90), (xb - r, zb - r, 0), (xa + r, zb - r, 90), (xa + r, za + r, 180)):
            for j in range(n + 1):
                a = math.radians(a0 + 90 * j / n)
                pts.append((cx_ + r * math.cos(a), cz_ + r * math.sin(a)))
        return pts

    def area2(poly):
        return sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))

    def offset(poly, d):
        """grow a polygon by d (source units)"""
        sgn = 1.0 if area2(poly) > 0 else -1.0
        out, n = [], len(poly)
        for i in range(n):
            p0, p1, p2 = Vector(poly[i - 1]), Vector(poly[i]), Vector(poly[(i + 1) % n])
            e1, e2 = (p1 - p0).normalized(), (p2 - p1).normalized()
            n1, n2 = Vector((e1.y, -e1.x)) * sgn, Vector((e2.y, -e2.x)) * sgn
            k = 1.0 + n1.dot(n2)
            out.append(tuple(p1 + (n1 + n2) * (d / max(k, 0.3))))
        return out

    def panel_mesh(name, outer, holes, y_front, y_back, mats, textured=True, wall_back=None, uv_shift=(0.0, 0.0)):
        """flat plate in source coordinates: front face (planar uv, mat 0) with holes, outer edge band down to y_back
        and hole walls down to wall_back[i] (mat 1)"""
        bm = bmesh.new()
        lay = bm.loops.layers.uv.new("UVMap")
        skin = bm.loops.layers.uv.new("Skin")
        plate = textured == "plate"
        vl = [[Vector((x, z, 0.0)) for (x, z) in outer]] + [[Vector((x, z, 0.0)) for (x, z) in h[::-1]] for h in holes]
        tris = geometry.tessellate_polygon(vl)
        flat = [p for lp in vl for p in lp]
        vm = [bm.verts.new(ck(p.x, y_front, p.y)) for p in flat]
        for t in tris:
            try:
                f = bm.faces.new([vm[i] for i in t])
            except ValueError:
                continue
            f.normal_update()
            if f.normal.dot(TOWARD) < 0:
                f.normal_flip()
            f.material_index = 0
        if plate:
            # the long strip is painted in three pieces: cut its face where they meet
            xs = [p[0] for p in outer]
            for sheet, _r, (xl, xr, zb, zt) in L.PLATES:
                if min(xs) + 1e-4 < xr < max(xs) - 1e-4 and zb < sum(p[1] for p in outer) / len(outer) < zt:
                    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=ck(xr, y_front, 0.0),
                                           plane_no=dv(1, 0, 0).normalized())
        if textured:
            for f in bm.faces:
                qs = [to_src(lp.vert.co + eye) for lp in f.loops]
                mx = sum(q.x for q in qs) / len(qs) + uv_shift[0]
                mz = sum(q.z for q in qs) / len(qs) + uv_shift[1]
                for lp, q in zip(f.loops, qs):
                    if plate:
                        lp[lay].uv = L.plate_uv(q.x + uv_shift[0], q.z + uv_shift[1], mx, mz)[1:]
                    else:
                        lp[lay].uv = uvp(q.x + uv_shift[0], q.z + uv_shift[1])
                    lp[skin].uv = (q.x * G["S"] / PAINT_TILE, q.z * G["S"] / PAINT_TILE)

        def band(poly, y0, y1, inward):
            c = Vector((sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)))
            a = [bm.verts.new(ck(x, y0, z)) for (x, z) in poly]
            b = [bm.verts.new(ck(x, y1, z)) for (x, z) in poly]
            for i in range(len(poly)):
                j = (i + 1) % len(poly)
                f = bm.faces.new((a[i], b[i], b[j], a[j]))
                f.material_index = 1
                mid = Vector(((poly[i][0] + poly[j][0]) / 2, (poly[i][1] + poly[j][1]) / 2))
                want = dv((c - mid).x, 0, (c - mid).y) if inward else dv((mid - c).x, 0, (mid - c).y)
                f.normal_update()
                if f.normal.dot(want) < 0:
                    f.normal_flip()
        band(outer, y_front, y_back, False)
        for i, h in enumerate(holes):
            band(h, y_front, (wall_back[i] if wall_back else y_back), True)
        return H["mesh_object"](name, bm, lod, mats)

    fb = FLAP_BOX
    flap_hole = rrect(fb[0], fb[1], fb[2], fb[3])
    holes, walls = [], []
    for k in STBY:
        holes.append(circle(STBY[k], STBY_R[k])); walls.append(1.205)
    holes.append([(COMPASS_C[0] + 0.045 * COMPASS_SCALE * math.cos(2 * math.pi * j / 32),
                    COMPASS_C[1] - 0.005 + 0.040 * COMPASS_SCALE * math.sin(2 * math.pi * j / 32)) for j in range(32)]); walls.append(1.215)
    for c in ENGINE_GAUGES:
        holes.append(circle(c, ENGINE_R, 40)); walls.append(1.215)
    holes.append(circle(VENT_L, VENT_RING - 0.0015)); walls.append(1.225)
    holes.append(circle(VENT_R, VENT_RING - 0.0015)); walls.append(1.225)
    hx, hz = HOBBS_HALF
    # only the meter's body goes through the plate: the hole stays hidden under its flange (no dark frame round it)
    holes.append(rrect(HOBBS_C[0] - hx * 0.62, HOBBS_C[0] + hx * 0.62, HOBBS_C[1] - hz * 0.70, HOBBS_C[1] + hz * 0.70)); walls.append(1.215)
    holes.append(flap_hole); walls.append(1.226)
    panel_mesh("n227_grey_panel", face_outline(), holes, INSERT_Y, FACE_Y - 0.002, [M["grey"], M["plate_black"]], wall_back=walls)
    # circuit breaker panel (reference aircraft): black L-shaped plate round the right vent, labels in the panel texture
    vr = circle(VENT_R, VENT_RING - 0.0015)
    panel_mesh("n227_breaker_panel", BRK_POLY, [], TOP_Y, INSERT_Y - 0.001, [M["plates_b"], M["plate_black"]], textured="plate")
    # trim indicator box (labels painted)
    x0, x1, z0, z1 = TRIM_BOX
    panel_mesh("n227_trim_box", rrect(x0, x1, z0, z1, 0.003), [], TOP_Y, INSERT_Y - 0.001, [M["plates_a"], M["plate_black"]], textured="plate")
    nsx, nsz = NO_SMOKING
    panel_mesh("n227_no_smoking", rrect(nsx + 0.024 * KS, nsx - 0.024 * KS, nsz - 0.007 * KS, nsz + 0.007 * KS, 0.002), [], INSERT_Y + 0.0015,
               INSERT_Y - 0.001, [M["plates_a"], M["plate_black"]], textured="plate")
    # black switch strip (accessory socket placard bar to the flap selector), placard, MUTE plate, CO detector card
    panel_mesh("n227_switch_strip", strip_outline(), [flap_hole], TOP_Y, INSERT_Y - 0.001, [M["plates_a"], M["plate_black"]], textured="plate",
               wall_back=[INSERT_Y])
    for k, (x0, x1, z0, z1), r in (("placard", PLACARD, 0.004), ("mute", MUTE_PLATE, 0.004), ("co_card", CO_CARD, 0.006)):
        panel_mesh("n227_plate_" + k, rrect(x0, x1, z0, z1, r), [], TOP_Y if k != "co_card" else TOP_Y - 0.002,
                   INSERT_Y - 0.001, [M["plates_a" if k == "mute" else "plates_b"], M["plate_black"]], textured="plate")
    # traffic annunciator lens on the MUTE plate (unlit; artwork in the panel texture)
    x0, x1, z0, z1 = TFC_LENS
    panel_mesh("n227_tfc_housing", rrect(x0 + 0.003, x1 - 0.003, z0 - 0.003, z1 + 0.003, 0.002), [], TOP_Y + 0.004, TOP_Y - 0.001,
               [M["plate_black"], M["plate_black"]], textured=False)
    panel_mesh("n227_tfc_lens", rrect(x0, x1, z0, z1, 0.002), [], TOP_Y + 0.0055, TOP_Y + 0.003, [M["plates_a"], M["plate_black"]], textured="plate")
    # lit lens (TAS traffic advisory, arg 169): a little proud of the unlit one, its legend from the texture corner
    lit = mat("n227_tfc_lit", (1, 1, 1), tex="n227_plates_a", emissive=(1, 1, 1), emissive_value=2.5)
    ob = panel_mesh("n227_tfc_lens_lit", rrect(x0, x1, z0, z1, 0.002), [], TOP_Y + 0.0058, TOP_Y + 0.0055, [lit, M["plate_black"]],
                    textured="plate", uv_shift=TFC_LIT_SHIFT)
    vis_range(ob, 169, "tfc_lamp", 0.5, 1.0)
    # CO detector: the sensor in the middle of the cube, a straw-coloured disc behind a clear dome's rim (same place as in gen_n227_panel.py)
    cu, cvv = uv_of_src(CO_CARD[0] + (CO_CARD[1] - CO_CARD[0]) * 838 / 1190, CO_CARD[3] + (CO_CARD[2] - CO_CARD[3]) * 515 / 825)
    for nm_, r_, h_, m_ in (("co_sensor", 0.0049, 0.0016, mat("n227_co_rim", (0.62, 0.62, 0.60), rough=0.25)), ("co_sensor_eye", 0.0034, 0.0024, mat("n227_co_eye", (0.78, 0.62, 0.30), rough=0.45))):
        H["mesh_object"](nm_, placed(H["bm_cyl"](Vector((h_ / 2, 0, 0)), (1, 0, 0), r_, h_, 28), cu, cvv, (TOP_Y - 0.002 - INSERT_Y) * G["S"]), lod, [m_])

    FACE_W = dict(G500=0.012, GMA340=0.009, GNS430=0.009, SL40=0.009, GTX330=0.009, HOBBS=0.004)
    DEV_BOX = dict(G500="G500", GNS430="GNS430", AUDIO_PANEL="GMA340", XPDR="GTX330", SL40="SL40")
    # G500 unit (GDU 620 bezel texture), its two screens with indicator connectors, keys and knobs
    g5_before = set(lod.objects)
    b = gbox
    slab = H["_slab"](H["_rrect"](b["w"], b["h"], 0.006), -0.10, FACE_W["G500"], H["uv_of"]("g500"))
    H["mesh_object"]("g500_unit", placed(slab, b["u"], b["v"]), lod, [M["bezels"], M["case"]])
    qs = H["screen_quat"]()
    con = H["connector"]
    for dname in ("PFD", "MFD"):
        d = H["LAYOUT"]["displays"][dname]
        fw = FACE_W["G500"]
        su, sv, sw, sh = d["u"], d["v"], d["w"], d["h"]
        H["mesh_object"](dname.lower() + "_screen", H["bm_quad"]([pp(su - sw / 2, sv - sh / 2, fw + 0.0003), pp(su + sw / 2, sv - sh / 2, fw + 0.0003),
                                                                 pp(su + sw / 2, sv + sh / 2, fw + 0.0003), pp(su - sw / 2, sv + sh / 2, fw + 0.0003)]),
                         lod, [M["screen"]])
        cw = fw + 0.0008
        con("PNT_%s_CENTER" % dname, lod, pp(su, sv, cw), (0.002, 0.002, 0.002), qs)
        con("PNT_%s_DOWN" % dname, lod, pp(su, sv - sh / 2, cw), (0.002, 0.002, 0.002), qs)
        con("PNT_%s_RIGHT" % dname, lod, pp(su + sw / 2, sv, cw), (0.002, 0.002, 0.002), qs)
    elements = H["LAYOUT"]["elements"]
    for e in elements:
        if e.get("dev") == "G500" and e["kind"] in ("button", "button_dummy", "knob", "knob_static"):
            H["_build_control"](e, lod, M, placed, FACE_W, DEV_BOX)
    # the whole unit grows with the panel layout: everything hangs under a scaled node at the unit's centre
    g5c = pp(b["u"], b["v"], 0.0)
    g5root = H["empty"]("g500_root", lod, g5c)
    g5root.scale = (G500_K, G500_K, G500_K)
    for o in list(lod.objects):
        if o in g5_before or o is g5root or o.parent is not None:
            continue
        o.parent = g5root
        o.matrix_parent_inverse = Matrix.Identity(4)
        o.location = o.location - g5c
        for fc in fcurves_of(o):
            if fc.data_path == "location":
                d_ = g5c[fc.array_index]
                for kp in fc.keyframe_points:
                    kp.co.y -= d_
                    kp.handle_left.y -= d_
                    kp.handle_right.y -= d_

    # ---- 5. annunciators, trim indicator, flap position lights (mod parts on the new plate)
    def at_src(e, x, z):
        e = dict(e)
        e["u"], e["v"] = uv_of_src(x, z)
        return e
    ann = {e["id"]: dict(e, size=(e["size"][0] * ANN_K, e["size"][1] * ANN_K)) for e in elements if e["kind"] == "light"}
    trim = next(e for e in elements if e["kind"] == "trimbar")
    trim = dict(trim, size=(trim["size"][0] * ANN_K, trim["size"][1] * ANN_K))
    # trim box and two annunciator housings left of the RPM gauge
    tz = TRIM_Z
    trim_e = at_src(trim, *TRIM_LED)
    pos = {k: (x, tz) for k, x in ANN_X.items()}
    lights = [at_src(ann[k], *pos[k]) for k in pos if k in ann]
    groups_, ann_btn = {}, {}
    for e in lights:
        groups_.setdefault(e.get("housing", 0), []).append(e)
    for gk, mem in groups_.items():
        u0 = min(e["u"] - e["size"][0] / 2 for e in mem); u1 = max(e["u"] + e["size"][0] / 2 for e in mem)
        v0 = min(e["v"] - e["size"][1] / 2 for e in mem); v1 = max(e["v"] + e["size"][1] / 2 for e in mem)
        hu, hv = (u0 + u1) / 2, (v0 + v1) / 2
        H["mesh_object"]("ann_housing_%s" % gk, placed(H["_slab"](H["_rrect"](u1 - u0 + 0.005, v1 - v0 + 0.005, 0.0012, 2), 0.0, 0.0072), hu, hv),
                         lod, [M["case"], M["case"]])
        # the front of each unit is its test button: it stands 1.4 mm out and goes in when pressed (arguments 319, 321)
        btn_ = ann_btn[gk] = H["empty"]("ann_unit_%s" % gk, lod, Vector((0, 0, 0)))
        H["anim_translate"](btn_, {1: 319, 2: 321}[gk], "ann_unit_%s" % gk, [(0.0, (0, 0, 0)), (1.0, tuple(H["BN"] * -0.0011))])
        cap_ = H["mesh_object"]("ann_cap_%s" % gk, placed(H["_slab"](H["_rrect"](u1 - u0 + 0.0008, v1 - v0 + 0.0008, 0.0008, 2), 0.0066, 0.0086), hu, hv),
                                lod, [M["black"], M["black"]])
        cap_.parent = btn_
        con("PNT_ANN_" + {1: "L", 2: "R"}[gk], lod, pp(hu, hv, 0.0080), (0.005, (u1 - u0) / 2 + 0.0015, (v1 - v0) / 2 + 0.0015), Quaternion((1, 0, 0, 0)))
    BN = H["BN"]
    for e in lights:
        sz = e["size"]
        w0 = 0.0087
        q = [pp(e["u"] - sz[0] / 2, e["v"] - sz[1] / 2, w0), pp(e["u"] + sz[0] / 2, e["v"] - sz[1] / 2, w0),
             pp(e["u"] + sz[0] / 2, e["v"] + sz[1] / 2, w0), pp(e["u"] - sz[0] / 2, e["v"] + sz[1] / 2, w0)]
        off_ = H["mesh_object"]("lens_off_" + e["id"], H["bm_quad"](q, uv=H["uv_of"](e["id"] + "_off")), lod, [M["ann"]])
        q2 = [p + BN * 0.0004 for p in q]
        lit = H["mesh_object"]("lens_lit_" + e["id"], H["bm_quad"](q2, uv=H["uv_of"](e["id"] + "_lit")), lod, [M["ann_lit"]])
        H["anim_visible"](lit, e["arg"], "ann_" + e["id"])
        off_.parent = lit.parent = ann_btn[e.get("housing", 0)]
    e = trim_e
    sz = e["size"]
    w0 = 0.0030
    H["mesh_object"]("trim_scale", H["bm_quad"]([pp(e["u"] - sz[0], e["v"] - sz[1] / 2, w0), pp(e["u"] + sz[0], e["v"] - sz[1] / 2, w0),
                                                 pp(e["u"] + sz[0], e["v"] + sz[1] / 2, w0), pp(e["u"] - sz[0], e["v"] + sz[1] / 2, w0)],
                                                uv=H["uv_of"]("trim_scale")), lod, [M["gauges"]])
    # ten green LEDs stacked in the window (reference aircraft): unlit they are pale; the one at the trim position lights, two
    # light when the trim is between them. Argument 330: trim -1 .. +1 in 19 steps -> -0.818 .. +1 (no power: -1).
    led_off = H["material"]("ck_trim_led_off", (0.165, 0.165, 0.150), rough=0.5)
    led_on = lit_mat("ck_trim_led_on", LIT["lime"], 2.6)
    win_w, win_h = sz[0] * 1.5, sz[1] * 1.12
    H["mesh_object"]("trim_win", H["bm_quad"]([pp(e["u"] - win_w, e["v"] - win_h / 2, w0 + 0.0002), pp(e["u"] + win_w, e["v"] - win_h / 2, w0 + 0.0002),
                                               pp(e["u"] + win_w, e["v"] + win_h / 2, w0 + 0.0002), pp(e["u"] - win_w, e["v"] + win_h / 2, w0 + 0.0002)]),
                     lod, [H["material"]("ck_trim_window", (0.085, 0.100, 0.110), rough=0.45)])
    pitch_ = sz[1] / 10
    for i in range(10):
        vc = e["v"] - sz[1] / 2 + (i + 0.5) * pitch_
        seg = [pp(e["u"] - sz[0] * 0.95, vc - pitch_ * 0.36, w0 + 0.0006), pp(e["u"] + sz[0] * 0.95, vc - pitch_ * 0.36, w0 + 0.0006),
               pp(e["u"] + sz[0] * 0.95, vc + pitch_ * 0.36, w0 + 0.0006), pp(e["u"] - sz[0] * 0.95, vc + pitch_ * 0.36, w0 + 0.0006)]
        H["mesh_object"]("trim_led_off%d" % i, H["bm_quad"](seg), lod, [led_off])
        lit_ = H["mesh_object"]("trim_led_on%d" % i, H["bm_quad"]([p + BN * 0.0003 for p in seg]), lod, [led_on])
        # trim value at this LED and the argument band in which it is lit (its own step and the half steps either side)
        tv = 2 * i / 9 - 1
        arg_of = lambda t: (t + 1.2) / 1.1 - 1
        vis_range(lit_, e["arg"], "trim_led%d" % i, arg_of(tv - 1 / 9 - 0.03), arg_of(tv + 1 / 9 + 0.03))
    # flap position lamps: each lit lamp is a copy of the purchased lens itself, a hair in front of it, so the lens seems to light
    flap_lens = {}
    if "Flap Lights" in obs:
        o = obs["Flap Lights"]
        for k_, eid_ in enumerate(("FLAP_LT_CRUISE", "FLAP_LT_TO", "FLAP_LT_LDG")):
            bm_ = bmesh.new()
            bm_.from_mesh(o.data)
            left_, groups = set(bm_.verts), []
            while left_:
                stack_, piece = [left_.pop()], []
                while stack_:
                    v1 = stack_.pop()
                    piece.append(v1)
                    for e1 in v1.link_edges:
                        v2 = e1.other_vert(v1)
                        if v2 in left_:
                            left_.discard(v2)
                            stack_.append(v2)
                groups.append(piece)
            groups.sort(key=lambda g_: -sum(v.co.z for v in g_) / len(g_))       # top to bottom
            bmesh.ops.delete(bm_, geom=[v for g_ in groups[:k_] + groups[k_ + 1:] for v in g_], context="VERTS")
            mid_ = sum((v.co for v in bm_.verts), Vector()) / len(bm_.verts)
            for v in bm_.verts:
                v.co = o.location + mid_ + (v.co - mid_) * 1.03 + Vector((-0.0002, 0, 0))
            flap_lens[eid_] = bm_
        # unlit, the purchased lenses are as bright as lit ones: dark green / dark amber glass instead
        o.data.materials.clear()
        o.data.materials.append(M["lamp_off_green"])
        o.data.materials.append(M["lamp_off_amber"])
        zb_ = min(v.co.z for v in flap_lens["FLAP_LT_CRUISE"].verts) - o.location.z
        for p_ in o.data.polygons:
            p_.material_index = 0 if p_.center.z > zb_ else 1
    fl = {e["id"]: e for e in elements if e["kind"] == "lamp" and e["id"].startswith("FLAP_LT")}
    for k, zz in (("FLAP_LT_CRUISE", -0.044), ("FLAP_LT_TO", -0.066), ("FLAP_LT_LDG", -0.088)):
        if k not in fl or k not in flap_lens:
            continue
        e = fl[k]
        lit = H["mesh_object"]("lamp_on_" + k, flap_lens[k], lod, [M["lamp_on_" + e["color"]]])
        H["anim_visible"](lit, e["arg"], "lamp_" + k)

    # ---- 6. needles of the purchased gauges on the mod's arguments
    def needle(name, arg, label, keys):
        if name not in obs:
            print("[N227] missing needle", name)
            return
        o = obs[name]
        piv_src = None
        for pn, (ox, oz) in (("pivot", (0, 0)),):
            pass
        return o
    ptr_pivots = G["PTR_PIVOTS"]

    def animate_needle(name, arg, label, keys, moved=None):
        if name not in obs:
            print("[N227] missing needle", name)
            return
        o = obs[name]
        px, pz = ptr_pivots[name]
        if moved == "ENGINE":
            old = min(ENGINE_MAP, key=lambda g: (g[0] - px) ** 2 + (g[1] - pz) ** 2)
            new = ENGINE_MAP[old]
            px, pz, py = new[0] + (px - old[0]) * ENGINE_SCALE, new[1] + (pz - old[1]) * ENGINE_SCALE, FACE_Y
        elif moved:
            ox, oz = OLD[moved]
            nx, nz = STBY[moved]
            px, pz, py = px + nx - ox, pz + nz - oz, FACE_Y + LIFT
            px, pz = nx + (px - nx) * STBY_SCALE[moved], nz + (pz - nz) * STBY_SCALE[moved]
        else:
            py = FACE_Y
        piv = ck(px, py, pz)
        set_pivot(o, piv)
        ax = H["signed_axis"](piv, Vector((1, 0, 0)), piv + Vector((0, 0, 0.01)), Vector((0, -1, 0)))   # + = clockwise
        H["anim_rotate"](o, arg, label, ax, keys)
    rest = G["PTR_REST"]
    def asi_arg(v):
        return 0.0889 * v / 40.0 if v <= 40 else 0.0889 + (v - 40) * (0.9 - 0.0889) / 160.0
    animate_needle("Airspeed Pointer", 310, "needle_asi", [(asi_arg(v), a - rest["Airspeed Pointer"]) for v, a in ASI_CAL], moved="ASI")
    # airspeed, altimeter and rpm keep the purchased case and depth; their faces show the new artwork (tools/gen_flight_dials.py),
    # laid flat over everything that faces the pilot
    flight = mat("ck_flight", (1, 1, 1), tex="da20_flight", rough=0.55)

    def new_face(name, c, cell_):
        o = obs[name]
        o.data.materials.append(flight)
        k = len(o.data.materials) - 1
        uvl = o.data.uv_layers.active.data
        qx, qy, n_, half = FLIGHT[cell_]
        for p_ in o.data.polygons:
            if p_.normal.x > -0.9:
                continue
            p_.material_index = k
            for li, vi in zip(p_.loop_indices, p_.vertices):
                q = o.location + o.data.vertices[vi].co - c
                uvl[li].uv = ((qx + (0.5 - q.y / (2 * half)) * n_) / FLIGHT_PX, 1 - (qy + (0.5 - q.z / (2 * half)) * n_) / FLIGHT_PX)

    def stby_c(k):
        """centre of a standby dial (the pivot of its needle) in the cockpit frame"""
        px, pz = ptr_pivots[{"ASI": "Airspeed Pointer", "ALT": "Alt Meter Pointers", "RPM": "Rpm Pointer"}[k]]
        nx, nz = STBY[k]
        return ck(nx + (px - OLD[k][0]) * STBY_SCALE[k], FACE_Y + LIFT, nz + (pz - OLD[k][1]) * STBY_SCALE[k])
    for n_, k_ in (("Airspeed Plate", "ASI"), ("Alt Meter Plate", "ALT"), ("Rpm Plate", "RPM")):
        if n_ in obs:
            new_face(n_, stby_c(k_), k_)
    # magnetic compass: the purchased card never moved and read the wrong way round. New card (headings grow to the left, as on
    # every wet compass) on the same bowl; argument 320 turns it
    if "Spherical Compass" in obs:
        o = obs["Spherical Compass"]
        vs_ = [o.location + v.co for v in o.data.vertices]
        c = Vector([(min(v[i] for v in vs_) + max(v[i] for v in vs_)) / 2 for i in range(3)])
        set_pivot(o, c)
        o.data.materials.clear()
        o.data.materials.append(flight)
        uvl = o.data.uv_layers.active.data
        _q, qy, qw, qh, el_max = COMPASS_STRIP
        for p_ in o.data.polygons:
            p_.material_index = 0
            m_ = p_.center
            az0 = math.atan2(-m_.y, -m_.x)
            for li, vi in zip(p_.loop_indices, p_.vertices):
                d = o.data.vertices[vi].co
                az = math.atan2(-d.y, -d.x) if math.hypot(d.x, d.y) > 1e-4 else az0
                az = az0 + (az - az0 + math.pi) % (2 * math.pi) - math.pi               # no jump inside a face
                el = max(-el_max, min(el_max, math.degrees(math.asin(max(-1.0, min(1.0, d.z / d.length))))))
                uvl[li].uv = (az / (2 * math.pi) + 0.5, 1 - (qy + 3 + (0.5 - el / (2 * el_max)) * (qh - 6)) / FLIGHT_PX)
        ax = H["signed_axis"](c, Vector((0, 0, 1)), c + Vector((-0.01, 0, 0)), Vector((0, -1, 0)))       # + : the front goes right
        H["anim_rotate_full"](o, 320, "compass_card", ax)
    # standby attitude, after the reference photos (texture and sizes: tools/gen_adi_lights.py): a blue / brown drum with the pitch
    # scale, an outer ring in the same colours with the bank marks, fixed yellow aircraft on its post, hollow yellow pointer,
    # slip ball in its bracket, red flag, symbol tab and PULL TO CAGE knob. Only the bezel is the purchased one.
    ai_c = ck(STBY["AI"][0], FACE_Y + LIFT, STBY["AI"][1])
    ax_roll = H["signed_axis"](ai_c, Vector((1, 0, 0)), ai_c + Vector((0, 0, 0.01)), Vector((0, 1, 0)))  # + roll right: card turns left
    for n in ("Artificial Horizon Coordinator", "Artificial Horizon Pointer", "Artificial Horizon Knob", "Screw.020",
              "Circle.208", "Screw.004", "Screw.005"):     # (half cover of the old CHT dial, two stray screws at the ammeter)
        if n in obs:
            bpy.data.objects.remove(obs.pop(n))
    if "Artificial Horizon" in obs:                       # keep only the bezel ring
        o = obs["Artificial Horizon"]
        bm_ = bmesh.new()
        bm_.from_mesh(o.data)
        seen, drop = set(), []
        for v0 in bm_.verts:
            if v0 in seen:
                continue
            piece, stack_ = [], [v0]
            seen.add(v0)
            while stack_:
                v1 = stack_.pop()
                piece.append(v1)
                for e1 in v1.link_edges:
                    v2 = e1.other_vert(v1)
                    if v2 not in seen:
                        seen.add(v2)
                        stack_.append(v2)
            if len(piece) < 60 or len(piece) > 150:       # pedestal, lower mask; the coloured disc
                drop += piece
        bmesh.ops.delete(bm_, geom=drop, context="VERTS")
        bm_.to_mesh(o.data)
        bm_.free()
        o.name = "ck_Artificial Horizon mask"
    adi = mat("ck_adi", (1, 1, 1), tex="da20_adi", rough=0.6)
    AW, AH, RW, ADEG, RI, RO = 0.0584, 0.1168, 0.0800, 0.00060, 0.0286, 0.0392
    YELLOW_, BLACK_, WHITE_, WIRE_, RED_, BRACKET_, POST_ = range(7)
    cell = lambda k: (lambda x, z: ((1024 + 128 * k + 64) / 2048, 1 - (1100 + 64) / 2048))

    def face(name, polys, x_, uvf, parent, back=None, m_=None):
        """faces toward the pilot from (right, up) coordinates in metres about the parent's origin; with back: solid prisms"""
        bm = bmesh.new()
        lay = bm.loops.layers.uv.new("UVMap")
        for poly in polys:
            vs_ = [bm.verts.new(Vector((x_, -p[0], p[1]))) for p in poly]
            f = bm.faces.new(vs_)
            f.normal_update()
            if f.normal.x > 0:
                f.normal_flip()
            if back is not None:
                vb = [bm.verts.new(Vector((back, -p[0], p[1]))) for p in poly]
                mid_ = sum((v.co for v in vs_), Vector()) / len(vs_)
                for a in range(len(poly)):
                    b = (a + 1) % len(poly)
                    g_ = bm.faces.new((vs_[a], vs_[b], vb[b], vb[a]))
                    g_.normal_update()
                    out_ = (vs_[a].co + vs_[b].co) / 2 - mid_
                    if g_.normal.dot(out_) < 0:
                        g_.normal_flip()
        for f in bm.faces:
            for lp in f.loops:
                lp[lay].uv = uvf(-lp.vert.co.y, lp.vert.co.z)
        ob_ = H["mesh_object"](name, bm, lod, [m_ or adi])
        ob_.parent = parent
        return ob_

    def band(r0, r1, a0, a1, n, cz=0.0):
        """ring segment about (0, cz) between two angles (degrees from straight down, + = right)"""
        p_ = lambda r, a: (r * math.sin(math.radians(a)), cz - r * math.cos(math.radians(a)))
        out_ = []
        for k in range(n):
            a, b = a0 + (a1 - a0) * k / n, a0 + (a1 - a0) * (k + 1) / n
            out_.append([p_(r0, a), p_(r1, a), p_(r1, b), p_(r0, b)])
        return out_

    def stroke(p, q, w):
        d = Vector((q[0] - p[0], q[1] - p[1])).normalized() * (w / 2)
        return [(p[0] - d.y, p[1] + d.x), (q[0] - d.y, q[1] + d.x), (q[0] + d.y, q[1] - d.x), (p[0] + d.y, p[1] - d.x)]
    fixed_ = H["empty"]("stby_ai_fixed", lod, ai_c)
    rollc = H["empty"]("stby_ai_roll", lod, ai_c)
    H["anim_rotate"](rollc, 315, "stby_ai_roll", ax_roll, [(-1.0, -180.0), (0.0, 0.0), (1.0, 180.0)])
    pit = H["empty"]("stby_ai_pitch", lod, ai_c)
    H["attach"](pit, rollc)
    stop = 25.0                                            # the drum stops at 25 degrees
    H["anim_translate"](pit, 314, "stby_ai_pitch", [(-1.0, (0, 0, stop * ADEG)), (-stop / 30, (0, 0, stop * ADEG)), (0.0, (0, 0, 0)),
                                                    (stop / 30, (0, 0, -stop * ADEG)), (1.0, (0, 0, -stop * ADEG))])
    X_ = lambda x: x - ai_c.x
    r_, h_ = RI + 0.0005, stop * ADEG
    capsule = [(r_ * math.cos(a), h_ + r_ * math.sin(a)) for a in (math.pi * k / 24 for k in range(25))]
    capsule += [(-x, -z) for x, z in capsule]
    face("stby_ai_card", [capsule], X_(0.6980), lambda x, z: (0.5 * (x / AW + 0.5), z / AH + 0.5), pit)
    face("stby_ai_ring", band(RI, RO, 0, 360, 64), X_(0.6975), lambda x, z: (0.75 + 0.5 * x / RW, 0.75 + 0.5 * z / RW), rollc)
    # brown tabs of the ring at both ends of its horizon
    face("stby_ai_tabs", [[(s_ * (RI + 0.0003), 0.0), (s_ * (RI - 0.0066), 0.0), (s_ * (RI + 0.0003), -0.0046)] for s_ in (-1, 1)], X_(0.6973),
         lambda x, z: (0.75, 0.60), rollc)
    # pointer: hollow triangle held by two wires
    T0, T1, T2 = (0.0, RI + 0.0012), (-0.0029, RI - 0.0066), (0.0029, RI - 0.0066)
    face("stby_ai_wires", [stroke((s_ * 0.0029, RI - 0.0066), (s_ * 0.0074, RI - 0.0004), 0.0005) for s_ in (-1, 1)]
         + [stroke((s_ * 0.0074, RI - 0.0004), (s_ * 0.0088, RI + 0.0052), 0.0005) for s_ in (-1, 1)], X_(0.6969), cell(WIRE_), fixed_)
    face("stby_ai_pointer", [stroke(T0, T1, 0.0009), stroke(T0, T2, 0.0009), stroke((T1[0] - 0.0004, T1[1]), (T2[0] + 0.0004, T2[1]), 0.0009)],
         X_(0.6966), cell(YELLOW_), fixed_)
    # aircraft symbol on its post: the TIP is the reference (level: it touches the horizon, maker's picture of the 4300 and the G500's own symbol).
    # It stands 1.7 mm in front of the drum, so it is set as much higher as the pilot's eyes make it look lower. The symbol adjuster moves it by
    # up to 4 degrees (argument 265)
    LOOK = -ai_c.z * (0.6980 - 0.6963) / 0.6963
    sym_ = H["empty"]("stby_ai_sym", lod, ai_c)
    H["anim_translate"](sym_, 265, "stby_ai_sym", [(-1.0, (0, 0, -4 * ADEG)), (0.0, (0, 0, 0)), (1.0, (0, 0, 4 * ADEG))])
    face("stby_ai_post", [[(-0.0010, -0.0225), (0.0010, -0.0225), (0.0010, -0.0045), (-0.0010, -0.0045)]], X_(0.6968), cell(POST_), sym_)
    face("stby_ai_symbol", [[(-0.0183, LOOK - 0.0057), (0.0183, LOOK - 0.0057), (0.0183, LOOK - 0.0048), (0.0, LOOK), (-0.0183, LOOK - 0.0048)]],
         X_(0.6963), cell(YELLOW_), sym_, back=X_(0.6967))
    # black lower part, slip indicator
    n_ = 24
    a_ = math.acos(0.0272 / 0.0384)
    face("stby_ai_lower", [[(0.0384 * math.sin(-a_ + 2 * a_ * k / n_), -0.0384 * math.cos(-a_ + 2 * a_ * k / n_)) for k in range(n_ + 1)]],
         X_(0.6950), cell(BLACK_), fixed_, back=X_(0.6972))
    SR, SC = 0.105, 0.105 - 0.0215                          # the tube is an arc of 10.5 cm radius
    legs = [[(s_ * 0.0222, -0.0215), (s_ * 0.0290, -0.0205), (s_ * 0.0322, -0.0345), (s_ * 0.0250, -0.0345)] for s_ in (-1, 1)]
    face("stby_ai_legs", legs, X_(0.6943), cell(BRACKET_), fixed_, back=X_(0.6950))
    face("stby_ai_bracket", band(SR - 0.0046, SR + 0.0046, -16.0, 16.0, 16, SC), X_(0.6938), cell(BRACKET_), fixed_, back=X_(0.6948))
    face("stby_ai_tube", band(SR - 0.0033, SR + 0.0033, -7.8, 7.8, 10, SC), X_(0.6936), cell(BLACK_), fixed_)
    slip_c = ai_c + Vector((0, 0, SC))
    slip_ = H["empty"]("stby_slip", lod, slip_c)
    H["anim_rotate"](slip_, 317, "stby_slip", H["signed_axis"](slip_c, Vector((1, 0, 0)), slip_c - Vector((0, 0, 0.1)), Vector((0, -1, 0))),
                     [(-1.0, -5.8), (0.0, 0.0), (1.0, 5.8)])                # + = ball to the right
    face("stby_ball", [[(0.0026 * math.cos(math.pi * k / 10), -SR + 0.0026 * math.sin(math.pi * k / 10)) for k in range(20)]], X_(0.6934),
         cell(WHITE_), slip_)
    face("stby_ai_lines", [stroke((s_ * 0.0031, -0.0179), (s_ * 0.0031, -0.0251), 0.0006) for s_ in (-1, 1)], X_(0.6932), cell(WHITE_), fixed_)
    # red flag: in view while the gyro is not up to speed
    flag_ = face("stby_ai_flag", [stroke((0.0330, 0.0245), (0.0245, 0.0088), 0.0042)], X_(0.6955), cell(RED_), fixed_, back=X_(0.6960))
    H["anim_visible"](flag_, 316, "stby_ai_flag", 0.5)
    # symbol height tab at the bottom, caging knob at the lower right corner
    tab_ = [(x, z) for x, z in ((-0.0053, -0.0276), (0.0053, -0.0276), (0.0053, -0.0425), (0.0038, -0.0448), (-0.0038, -0.0448), (-0.0053, -0.0425))]
    face("stby_ai_tab", [tab_], X_(0.6862), cell(BLACK_), fixed_, back=X_(0.6952))
    con("PNT_STBY_SYMBOL", lod, Vector((0.6860, ai_c.y, ai_c.z - 0.0362)), (0.006, 0.0075, 0.0105), Quaternion((1, 0, 0, 0)))
    kc_ = (0.0372, -0.0372)
    kr_ = 0.0086
    circ = [(kc_[0] + kr_ * math.cos(math.pi * k / 16), kc_[1] + kr_ * math.sin(math.pi * k / 16)) for k in range(32)]
    # the knob comes 6 mm out when it is pulled (argument 318); clickable
    cage_ = H["empty"]("stby_ai_cage", lod, ai_c)
    H["anim_translate"](cage_, 318, "stby_ai_cage", [(0.0, (0, 0, 0)), (1.0, (-0.006, 0, 0))])
    con("PNT_STBY_CAGE", lod, Vector((0.6860, ai_c.y - kc_[0], ai_c.z + kc_[1])), (0.010, kr_ + 0.002, kr_ + 0.002), Quaternion((1, 0, 0, 0)))
    face("stby_ai_cage_body", [circ], X_(0.6791), cell(BLACK_), cage_, back=X_(0.7000))
    face("stby_ai_cage_face", [circ], X_(0.6790), lambda x, z: ((1380 + (x - kc_[0]) / kr_ * 336) / 2048, 1 - (1690 - (z - kc_[1]) / kr_ * 336) / 2048), cage_)

    # engine instruments: new faces (tools/gen_dials.py) and white needles; the rpm needle of the purchased model sat behind its dial
    dials = mat("ck_dials", (1, 1, 1), tex="da20_dials", rough=0.55)

    def needle(eid, c, arg, keys, length, x_face):
        """white needle on a black hub, pointing up at angle 0"""
        nd_ = H["empty"]("needle_" + eid, lod, c)
        ax = H["signed_axis"](c, Vector((1, 0, 0)), c + Vector((0, 0, 0.01)), Vector((0, -1, 0)))           # + = clockwise
        H["anim_rotate"](nd_, arg, "needle_" + eid.lower(), ax, keys)
        xx = lambda x: x_face + x - c.x
        face("needle_bar_" + eid, [[(-0.00065, 0.0015), (0.00065, 0.0015), (0.00042, length), (-0.00042, length)]], xx(-0.0014), cell(WHITE_), nd_, back=xx(-0.0010))
        face("needle_hub_" + eid, [[(0.0027 * math.cos(math.pi * k / 12), 0.0027 * math.sin(math.pi * k / 12)) for k in range(24)]], xx(-0.0024),
             cell(BLACK_), nd_, back=xx(-0.0002))
    # altimeter hands after the reference photo: long narrow blade for the hundreds, short leaf for the thousands, thin line with a
    # triangle at the rim for the ten thousands. The purchased ones were too wide and had stray black edges. Every white hand lies on
    # a slightly larger black one, so they can be told apart where they cross; the roots near the hub are black (not modelled).
    al_c = stby_c("ALT")
    fx_, fy_, fn_px, fh_ = FLIGHT["ALT"]
    # the face has two windows (r 21..29 mm, 9.6 deg up and down) and the pressure scales turn behind them
    ring = lambda r0, r1, k: [(r_ * 0.001 * math.cos(math.radians(2.4 * q)), r_ * 0.001 * math.sin(math.radians(2.4 * q)))
                              for r_, q in ((r0, k), (r1, k), (r1, k + 1), (r0, k + 1))]
    face_ = [[(0.021 * math.cos(math.radians(2.4 * q)), 0.021 * math.sin(math.radians(2.4 * q))) for q in range(150)]]
    face_ += [ring(29.0, 38.8, k) for k in range(150)]
    face_ += [ring(21.0, 29.0, k) for k in range(150) if not (k < 4 or k >= 146 or 71 <= k < 79)]
    face("alt_face", face_, 0.69675 - al_c.x,
         lambda x, z: ((fx_ + (0.5 + x / (2 * fh_)) * fn_px) / FLIGHT_PX, 1 - (fy_ + (0.5 - z / (2 * fh_)) * fn_px) / FLIGHT_PX),
         H["empty"]("alt_face_c", lod, al_c), m_=flight)
    AS = ALT_SCALE
    scales = mat("ck_alt_scales", (1, 1, 1), tex="da20_alt_scales", rough=0.55)
    for sd_ in (-1, 1):
        dc_ = al_c + Vector((0, sd_ * -AS["off"] * 0.001, 0))              # (the pilot's right is -y)
        nd_ = H["empty"]("alt_scale_" + ("mb" if sd_ < 0 else "in"), lod, dc_)
        ax_ = H["signed_axis"](dc_, Vector((1, 0, 0)), dc_ + Vector((0, 0, 0.01)), Vector((0, -1, 0)))       # + = clockwise
        H["anim_rotate"](nd_, AS["arg"], nd_.name, ax_,
                         [(k / 20, sd_ * (AS["lo"] + (AS["hi"] - AS["lo"]) * k / 20 - 29.92) * AS["deg"]) for k in range(21)])
        hs_ = AS["half"] * 0.001
        face("alt_scale_disc_" + ("mb" if sd_ < 0 else "in"), [[(0.0222 * math.cos(math.pi * q / 36), 0.0222 * math.sin(math.pi * q / 36)) for q in range(72)]],
             (0.6970 if sd_ < 0 else 0.69705) - dc_.x,
             lambda x, z, o_=0.0 if sd_ < 0 else 0.5: (o_ + 0.5 * (0.5 + x / (2 * hs_)), 0.5 + z / (2 * hs_)), nd_, m_=scales)
    k_ = 0.001                                                # (the dial artwork is in millimetres)
    HANDS = (
        (313, 0.6961, [[(-0.35, 7.0), (0.35, 7.0), (0.35, 33.0), (-0.35, 33.0)], [(-0.9, 12.5), (0.9, 12.5), (0.9, 17.0), (0.35, 18.5), (-0.35, 18.5), (-0.9, 17.0)],
                       [(-2.9, 37.6), (0.0, 31.6), (2.9, 37.6)]]),
        (312, 0.6953, [[(-1.1, 5.0), (1.1, 5.0), (2.5, 12.5), (0.0, 20.5), (-2.5, 12.5)]]),
        (311, 0.6945, [[(-1.05, 5.0), (1.05, 5.0), (0.85, 31.0), (0.0, 34.0), (-0.85, 31.0)]]))
    for arg_, x_f, polys_ in HANDS:
        nd_ = H["empty"]("alt_hand_%d" % arg_, lod, al_c)
        ax_ = H["signed_axis"](al_c, Vector((1, 0, 0)), al_c + Vector((0, 0, 0.01)), Vector((0, -1, 0)))       # + = clockwise
        H["anim_rotate_full"](nd_, arg_, "needle_alt_%d" % arg_, ax_)

        def grown(poly, g):
            """polygon with every edge moved out by g (mm)"""
            n_ = len(poly)
            area = sum(poly[i][0] * poly[(i + 1) % n_][1] - poly[(i + 1) % n_][0] * poly[i][1] for i in range(n_))
            s_, res = (1 if area > 0 else -1), []
            for i in range(n_):
                (x0, y0), (x1, y1), (x2, y2) = poly[i - 1], poly[i], poly[(i + 1) % n_]
                l1, l2 = math.hypot(x1 - x0, y1 - y0), math.hypot(x2 - x1, y2 - y1)
                n1, n2 = (s_ * (y1 - y0) / l1, -s_ * (x1 - x0) / l1), (s_ * (y2 - y1) / l2, -s_ * (x2 - x1) / l2)
                d_ = max(0.35, 1 + n1[0] * n2[0] + n1[1] * n2[1])
                res.append((x1 + g * (n1[0] + n2[0]) / d_, y1 + g * (n1[1] + n2[1]) / d_))
            return res
        mm = lambda ps: [[(x * k_, z * k_) for x, z in p_] for p_ in ps]
        face("alt_hand_edge_%d" % arg_, mm([grown(p_, 0.28) for p_ in polys_]), x_f + 0.0003 - al_c.x, cell(BLACK_), nd_)
        face("alt_hand_white_%d" % arg_, mm(polys_), x_f - al_c.x, cell(WHITE_), nd_)
    face("alt_hub", [[(0.0026 * math.cos(math.pi * k / 12), 0.0026 * math.sin(math.pi * k / 12)) for k in range(24)]], 0.6940 - al_c.x, cell(BLACK_),
         H["empty"]("alt_hub_c", lod, al_c), back=0.6972 - al_c.x)
    for pname in ("Alt Meter Pointers.002", "Alt Meter Pointers.001", "Alt Meter Pointers"):
        if pname in obs:
            bpy.data.objects.remove(obs.pop(pname))
    ang = lambda a: (a - DIAL_OFF) / (DIAL_END - DIAL_OFF)
    for k, (pname, arg) in ENGINE_PTR.items():
        px, pz = ptr_pivots[pname]
        old = min(ENGINE_MAP, key=lambda g: (g[0] - px) ** 2 + (g[1] - pz) ** 2)
        c = ck(ENGINE_MAP[old][0], FACE_Y, ENGINE_MAP[old][1])
        if pname in obs:
            bpy.data.objects.remove(obs.pop(pname))
        col_, row_ = DIALS[k]["cell"] % 4, DIALS[k]["cell"] // 4
        holder = H["empty"]("dial_" + k, lod, c)
        face("dial_face_" + k, [[(0.0246 * math.cos(math.pi * q / 20), 0.0246 * math.sin(math.pi * q / 20)) for q in range(40)]], 0.6968 - c.x,
             lambda x, z, a=col_, b=row_: ((a + 0.5 + x / (2 * DIAL_HALF)) / 4, 1 - (b + 0.5 - z / (2 * DIAL_HALF)) / 2), holder, m_=dials)
        needle(k, c, arg, [(ang(a), a) for a in (DIAL_OFF, DIAL_END)], 0.0200, 0.6968)
    if "Rpm Pointer" in obs:
        px, pz = ptr_pivots["Rpm Pointer"]
        nx, nz = STBY["RPM"]
        c = ck(nx + (px - OLD["RPM"][0]) * STBY_SCALE["RPM"], FACE_Y + LIFT, nz + (pz - OLD["RPM"][1]) * STBY_SCALE["RPM"])
        bpy.data.objects.remove(obs.pop("Rpm Pointer"))
        needle("RPM", c, 300, [(v / 3500.0, a) for v, a in TACH_CAL], 0.0212, 0.6963)
    if "Numbers Wheel.009" in obs:          # the printed drum of its counter: wheels that count
        o = obs.pop("Numbers Wheel.009")
        vs_ = [o.location + v.co for v in o.data.vertices]
        c = Vector([(min(v[i] for v in vs_) + max(v[i] for v in vs_)) / 2 for i in range(3)])
        c.x = min(v.x for v in vs_)
        bpy.data.objects.remove(o)
        tach_wheels(lod, c, mat("ck_tach_wheels", (1, 1, 1), tex="da20_hobbs", rough=0.6))

    # ---- 7. clickables on the purchased switches, breakers, knobs and radios
    def src_c(n):
        a, b = src_bbox(obs[n].data)
        return (a + b) / 2, a, b

    def click_box(eid, c_src, half_src, depth=0.006):
        p = ck(c_src.x, c_src.y + 0.004, c_src.z)
        con("PNT_" + eid, lod, p, (depth, half_src[0] * G["S"] + 0.001, half_src[1] * G["S"] + 0.001), qp)

    def rocker_throw(o):
        """The purchased rockers are modelled with the lower half pressed in and the upper half standing out: that is OFF.
        ON is the mirror image: the upper half pressed in (next to its ON label), the lower half standing out."""
        vs = [v.co for v in o.data.vertices]          # relative to the pivot (Blender: +x into the panel, +z up)
        z1 = max(v.z for v in vs)
        top = min((v for v in vs if v.z > 0.75 * z1), key=lambda v: v.x)
        mid = min(v.x for v in vs if abs(v.z) < 0.2 * z1)
        return math.degrees(math.atan2(mid - top.x, top.z))

    for n, (eid, arg) in STRIP.items():
        if n not in obs:
            continue
        c, a, b = src_c(n)
        o = obs[n]
        piv = ck(c.x, c.y, c.z)
        set_pivot(o, piv)
        ax = H["signed_axis"](piv, Vector((0, 1, 0)), piv + Vector((0, 0, 0.01)), Vector((1, 0, 0)))   # + = top pressed in
        H["anim_rotate"](o, arg, "rocker_" + eid, ax, [(0.0, 0.0), (1.0, rocker_throw(o))])
        click_box(eid, c, ((b.x - a.x) / 2, (b.z - a.z) / 2))
    # STROBE and EPU rockers: copies of the landing light rocker (reference aircraft has no PITOT or pulse light switch)
    if "Beacon Switch.005" in baked:
        rme = baked["Beacon Switch.005"][0]
        # FUEL PRIME: a wide rocker like POSITION (on the grey panel, between the key and GEN/BAT)
        for eid, arg, xx, zz, kx_ in (("STROBE", 106, LIGHT_SW["STROBE"], SW_Z, SW_KX), ("EPU", 98, LIGHT_SW["EPU"], SW_Z, SW_KX),
                                      ("PRIME", 104, PRIME_C[0], PRIME_C[1], SW_KX * NAV_WIDE)):
            m3 = rme.copy()
            m3.name = "ck_rocker_" + eid
            m3.transform(Matrix.Translation(-eye + dv(xx - 0.6545, _strip_dy, zz + 0.0645)))
            o = bpy.data.objects.new("ck_rocker_" + eid, m3)
            lod.objects.link(o)
            obs["rocker_" + eid] = o
            c0_, a0_, b0_ = src_c("rocker_" + eid)
            scale_about(["rocker_" + eid], c0_.x, c0_.y, c0_.z, 1.0, kx=kx_, kz=LIGHT_SW_KZ)
            c, a, b = src_c("rocker_" + eid)
            piv = ck(c.x, c.y, c.z)
            set_pivot(o, piv)
            ax = H["signed_axis"](piv, Vector((0, 1, 0)), piv + Vector((0, 0, 0.01)), Vector((1, 0, 0)))
            H["anim_rotate"](o, arg, "rocker_" + eid, ax, [(0.0, 0.0), (1.0, rocker_throw(o))])
            click_box(eid, c, ((b.x - a.x) / 2, (b.z - a.z) / 2))
    # black frames round every rocker of the strip
    rocker_wells = []
    for fname, names in (("land", ["Beacon Switch.005"]), ("taxi", ["Beacon Switch.006"]), ("nav", ["Beacon Switch.007"]),
                         ("map", ["Beacon Switch"]), ("strobe", ["rocker_STROBE"]), ("epu", ["rocker_EPU"]), ("prime", ["rocker_PRIME"]),
                         ("genbat", ["Beacon Switch.003", "Beacon Switch.004"]), ("avm", ["Beacon Switch.001"]),
                         ("fpump", ["Beacon Switch.002"])):
        bbs = []
        for n in names:
            if n in obs:
                o_ = obs[n]
                pts_ = [to_src(o_.location + v.co + eye) for v in o_.data.vertices]
                bbs.append((Vector((min(q.x for q in pts_), min(q.y for q in pts_), min(q.z for q in pts_))),
                            Vector((max(q.x for q in pts_), max(q.y for q in pts_), max(q.z for q in pts_)))))
        if not bbs:
            continue
        x0 = max(b_.x for a_, b_ in bbs); x1 = min(a_.x for a_, b_ in bbs)
        z0 = min(a_.z for a_, b_ in bbs); z1 = max(b_.z for a_, b_ in bbs)
        inner = rrect(x0 + 0.001, x1 - 0.001, z0 - 0.001, z1 + 0.001)
        outer = rrect(x0 + 0.004, x1 - 0.004, z0 - 0.004, z1 + 0.004, 0.002)
        panel_mesh("rocker_frame_" + fname, outer, [inner], TOP_Y + 0.0045, TOP_Y - 0.001, [M["case"], M["case"]], textured=False)
        rocker_wells.append(inner)
    # the pressed half of a rocker sits behind the strip face: open a black well under every rocker (strip and grey plate)
    WELL_Y = 1.211
    for nm_ in ("n227_switch_strip", "n227_grey_panel"):
        ob_ = bpy.data.objects.get(nm_) or bpy.data.objects.get("ck_" + nm_)
        if ob_ is not None:
            me_ = ob_.data
            bpy.data.objects.remove(ob_)
            bpy.data.meshes.remove(me_)
    panel_mesh("n227_switch_strip", strip_outline(), [flap_hole] + rocker_wells, TOP_Y, INSERT_Y - 0.001, [M["plates_a"], M["plate_black"]], textured="plate",
               wall_back=[INSERT_Y] + [WELL_Y] * len(rocker_wells))
    panel_mesh("n227_grey_panel", face_outline(), holes + rocker_wells, INSERT_Y, FACE_Y - 0.002, [M["grey"], M["plate_black"]],
               wall_back=walls + [WELL_Y] * len(rocker_wells))
    for i_, w_ in enumerate(rocker_wells):
        panel_mesh("rocker_well_%d" % i_, w_, [], WELL_Y, WELL_Y - 0.002, [M["plate_black"], M["plate_black"]], textured=False)
    # fuel shut-off
    parts = H["material"]("n227_parts", (1, 1, 1), tex="n227_parts", rough=0.45)
    fu, fv = uv_of_src(-0.118, -0.150)
    BN, BU, BV = H["BN"], H["BU"], H["BV"]
    base = pp(fu, fv, (1.229 - INSERT_Y) * G["S"] + 0.003)
    WF, HR = 0.0245, 0.0310                                      # width of the placard, height of its red half

    def sheet(name, poly, org, ex, ey, uvf, thick, mats):
        """flat part: outline (x, y) in metres on the axes ex, ey from org; the front (toward ex x ey) carries the texture"""
        n_ = ex.cross(ey).normalized()
        bm_ = bmesh.new()
        lay_ = bm_.loops.layers.uv.new("UVMap")
        fr = [bm_.verts.new(org + ex * x + ey * y) for x, y in poly]
        bk = [bm_.verts.new(org + ex * x + ey * y - n_ * thick) for x, y in poly]
        ff = bm_.faces.new(fr)
        for lp_, (x, y) in zip(ff.loops, poly):
            lp_[lay_].uv = uvf(x, y)
        fb = bm_.faces.new(list(reversed(bk)))
        fb.material_index = 1
        for a_ in range(len(poly)):
            b_ = (a_ + 1) % len(poly)
            fs = bm_.faces.new((fr[b_], fr[a_], bk[a_], bk[b_]))
            fs.material_index = 1
        for f_ in (ff, fb):
            f_.normal_update()
        return H["mesh_object"](name, bm_, lod, mats)
    # one bent plate: the striped part lies parallel to the ground and runs in under the panel, the red part with the text hangs down
    # from its front edge. The whole plate is pulled toward the pilot, which brings out more of the stripes and cuts the fuel.
    fwd_ = Vector((-1.0 if BN.x < 0 else 1.0, 0.0, 0.0))         # level, toward the pilot
    up_ = Vector((0.0, 0.0, 1.0))
    joint = base + BN * 0.004 - BV * 0.018                       # front edge of the striped part
    joint = Vector((joint.x + fwd_.x * 0.020, joint.y, joint.z))
    e_down = (up_ * math.cos(math.radians(8)) - fwd_ * math.sin(math.radians(8))).normalized()   # (the lower edge comes a little toward the pilot)
    rr = 0.0085
    red_ = [(-WF / 2, 0.0), (-WF / 2, -HR)] + [(WF / 2 - rr + rr * math.sin(math.radians(a_)), -HR + rr - rr * math.cos(math.radians(a_))) for a_ in range(0, 91, 15)] + [(WF / 2, 0.0)]
    plate_ = sheet("fuel_valve_placard", red_, joint, BU, e_down, lambda x, y: (0.5 + 0.5 * (x / WF + 0.5), 1 + y / HR), 0.0015, [parts, M["case"]])
    LS = 0.066
    stripes_ = sheet("fuel_valve_stripes", [(-WF / 2, 0.0), (WF / 2, 0.0), (WF / 2, LS), (-WF / 2, LS)], joint, BU, -fwd_,
                     lambda x, y: (0.5 * (x / WF + 0.5), y / 0.036), 0.0015, [parts, M["case"]])
    handle = H["empty"]("fuel_valve_handle", lod, base)
    H["attach"](plate_, handle)
    H["attach"](stripes_, handle)
    H["anim_translate"](handle, 114, "fuel_valve", [(0.0, (0, 0, 0)), (1.0, tuple(fwd_ * 0.028))])
    con("PNT_FUEL_VALVE", lod, joint + fwd_ * 0.004 - up_ * 0.012, (0.012, 0.014, 0.018), qp)
    # circuit breakers (reference aircraft layout): copies of the purchased breakers; the mod's breakers pull out and are clickable
    # (arguments from tools/cockpit_spec.py; a white band on the shaft shows while a breaker is out, as on the real ones)
    cb_arg = {e["id"]: e["arg"] for e in H["LAYOUT"]["elements"] if e["kind"] == "cb"}
    cb_white = mat("ck_cb_white", (0.72, 0.72, 0.68), rough=0.5)
    cb_faces = []
    cb_dy = TOP_Y - FACE_Y + 0.0005
    for i, (bx, bz, amps, eid, _lbl) in enumerate(BREAKERS_TC):
        if amps == "blank":
            # autopilot positions: plain black caps
            cu_, cv_ = uv_of_src(bx, bz)
            H["mesh_object"]("cb_blank_%d" % i, placed(H["bm_cyl"](Vector((0.003, 0, 0)), (1, 0, 0), 0.0085 * BRK_K, 0.006, 24), cu_, cv_,
                                                       (TOP_Y - INSERT_Y) * G["S"]), lod, [M["knob"]])
            continue
        tpl = brk_tpl.get(amps) or brk_tpl.get("10" if amps == "50" else "5")
        if not tpl:
            continue
        tc, names_ = tpl
        objs_ = []
        for tn in names_:
            m3 = baked[tn][0].copy()
            m3.name = "ck_cb_%d_%s" % (i, tn)
            m3.transform(Matrix.Translation(-eye + dv(bx - tc.x, cb_dy, bz - tc.z)))
            cc_ = ck(bx, TOP_Y, bz)
            for v in m3.vertices:
                v.co = cc_ + (v.co - cc_) * BRK_K
            o = bpy.data.objects.new(m3.name, m3)
            lod.objects.link(o)
            objs_.append(o)
        if eid and eid in cb_arg:
            kn_ = objs_[0]
            kb = [kn_.matrix_basis @ v.co for v in kn_.data.vertices]
            k_lo = Vector((min(v[k] for v in kb) for k in range(3)))
            k_hi = Vector((max(v[k] for v in kb) for k in range(3)))
            kc_ = (k_lo + k_hi) / 2
            # the purchased bush has a white collar that showed all the time: it becomes black, and a white band on the shaft
            # comes out of it with the button
            for o_ in objs_[1:]:
                if "Support" in o_.name:
                    o_.data.materials.clear()
                    o_.data.materials.append(M["knob"])
            band_ = H["mesh_object"]("cb_band_" + eid, H["bm_cyl"](Vector((k_hi.x + 0.0022, kc_.y, kc_.z)), (1, 0, 0), (k_hi.y - k_lo.y) * 0.39,
                                                                  0.0040, 20), lod, [cb_white])
            band_.parent = kn_
            H["anim_visible"](band_, cb_arg[eid], "cb_band_" + eid, 0.4)          # nothing white while the breaker is in
            cb_faces.append((amps, k_lo.x, kc_, (k_hi.y - k_lo.y) / 2, kn_))
            H["anim_translate"](kn_, cb_arg[eid], "cb_" + eid, [(0.0, (0, 0, 0)), (1.0, Vector((-0.0045, 0, 0)))])
            click_box(eid, Vector((bx, FACE_Y + cb_dy + 0.012, bz)), (0.013 * BRK_K, 0.013 * BRK_K))
    # FUEL PRIME: white square push-on / push-off button with its indicator lamp (reference aircraft), between key and GEN/BAT
    w_top = (TOP_Y - INSERT_Y) * G["S"]
    pu, pv = uv_of_src(*PRIME_C)
    bw, bh = PRIME_SIZE[0] * G["S"], PRIME_SIZE[1] * G["S"]
    # (the switch itself is the wide rocker built with the strip rockers, with its black frame and well)
    lu, lv = uv_of_src(*PRIME_KNOB)
    H["mesh_object"]("prime_lamp_ring", placed(H["_slab"](H["_rrect"](0.0085, 0.0085, 0.0042, 3), 0.0, 0.003), lu, lv, w_top),
                     lod, [M["chrome"], M["chrome"]])
    lens_c = pp(lu, lv, w_top + 0.0034)
    H["mesh_object"]("prime_lamp_off", H["bm_sphere"](lens_c, (0.0016, 0.0034, 0.0034), 16, 8), lod, [M["lamp_off_amber"]])
    lit = H["mesh_object"]("prime_lamp_on", H["bm_sphere"](lens_c + H["BN"] * 0.0002, (0.0017, 0.0035, 0.0035), 16, 8), lod,
                           [M["lamp_on_amber"]])
    H["anim_visible"](lit, 336, "lamp_ANN_PRIME")
    # traffic MUTE: black push button (momentary, no function in the sim) left of the traffic annunciator
    mu, mv = uv_of_src(*MUTE_SW)
    w_pl = (TOP_Y - INSERT_Y) * G["S"]
    H["mesh_object"]("mute_bezel", placed(H["join_bms"]([H["bm_cyl"](Vector((0.0010, 0, 0)), (1, 0, 0), 0.0068, 0.002, 28),
                                                          H["bm_cyl"](Vector((0.0025, 0, 0)), (1, 0, 0), 0.0060, 0.002, 28)]), mu, mv, w_pl),
                     lod, [M["plate_black"]])
    cap = H["mesh_object"]("mute_button", placed(H["join_bms"]([H["bm_cyl"](Vector((0.0045, 0, 0)), (1, 0, 0), 0.0049, 0.0045, 28),
                                                                 H["bm_cyl"](Vector((0.0070, 0, 0)), (1, 0, 0), 0.0045, 0.0008, 28)]),
                                                 mu, mv, w_pl), lod, [M["black"]])
    H["anim_translate"](cap, 168, "tfc_mute", [(0.0, (0, 0, 0)), (1.0, -H["BN"] * 0.0025)])
    con("PNT_TFC_MUTE", lod, pp(mu, mv, w_pl + 0.010), (0.010, 0.006, 0.008), qp)
    if "Instrument Knob" in obs:
        c, a, b = src_c("Instrument Knob")
        o = obs["Instrument Knob"]
        set_pivot(o, ck(c.x, c.y, c.z))
        H["anim_rotate"](o, 109, "inst_lt", -H["BN"], [(0.0, -120.0), (1.0, 120.0)])
        click_box("INSTLT", c, (0.02, 0.02))
    if "Engine Starter Key" in obs:
        c, a, b = src_c("Engine Starter Key")
        click_box("IGNITION", c, (0.04, 0.04), 0.012)
        # the key: it sits in the lock and turns with its plug (argument 110: OFF 0, R 0.25, L 0.5, BOTH 0.75, START 1) to point
        # at the printed positions; START also pushes it in 2 mm
        vk = [o_.location + v.co for o_ in (obs["Engine Starter Key"],) for v in o_.data.vertices]
        lip = [v for v in vk if v.x < min(q.x for q in vk) + 0.0004]
        kx, ky, kz = min(q.x for q in lip), (min(q.y for q in lip) + max(q.y for q in lip)) / 2, (min(q.z for q in lip) + max(q.z for q in lip)) / 2
        lock = Vector((kx, ky, kz))
        push_ = H["empty"]("ign_key_push", lod, lock)
        H["anim_translate"](push_, 110, "ign_key_push", [(0.0, (0, 0, 0)), (0.85, (0, 0, 0)), (1.0, (0.002, 0, 0))])
        turn_ = H["empty"]("ign_key_turn", lod, lock)
        H["attach"](turn_, push_)
        ax = H["signed_axis"](lock, Vector((1, 0, 0)), lock + Vector((0, 0, 0.01)), Vector((0, -1, 0)))       # + = clockwise
        H["anim_rotate"](turn_, 110, "ign_key_turn", ax, [(0.0, -68.0), (0.25, -32.0), (0.5, -5.0), (0.75, 32.0), (1.0, 78.0)])

        def key_part(name, bm_, m_):
            ob_ = H["mesh_object"](name, bm_, lod, [m_])
            ob_.parent = turn_
            return ob_

        def bow(cx_, r_, hole_c, hole_r, th):
            """round flat key head in the x-z plane with a hole for the ring"""
            n_ = 40
            out_ = [Vector((cx_ + r_ * math.cos(2 * math.pi * k / n_), r_ * math.sin(2 * math.pi * k / n_), 0.0)) for k in range(n_)]
            in_ = [Vector((hole_c + hole_r * math.cos(-2 * math.pi * k / 20), hole_r * math.sin(-2 * math.pi * k / 20), 0.0)) for k in range(20)]
            bm_ = bmesh.new()
            flat = out_ + in_
            lay_ = [[bm_.verts.new(Vector((p.x, s_ * th / 2, p.y))) for p in flat] for s_ in (-1, 1)]
            for t_ in geometry.tessellate_polygon([out_, in_]):
                for vs_ in lay_:
                    bm_.faces.new([vs_[i] for i in t_])
            for a_, m_ in ((0, n_), (n_, 20)):
                for k in range(m_):
                    i, j = a_ + k, a_ + (k + 1) % m_
                    bm_.faces.new((lay_[0][i], lay_[0][j], lay_[1][j], lay_[1][i]))
            bmesh.ops.recalc_face_normals(bm_, faces=bm_.faces)
            return bm_
        # the purchased plug has its (empty) slot modelled at a fixed angle: that face gives way to a turning one
        o = obs["Engine Starter Key"]
        bm_ = bmesh.new()
        bm_.from_mesh(o.data)
        gone = [f for f in bm_.faces if all(math.hypot(o.location.y + v.co.y - ky, o.location.z + v.co.z - kz) < 0.0066
                                            and o.location.x + v.co.x < kx + 0.0070 for v in f.verts)]
        print("[N227] ignition lock: %d faces of the old plug removed" % len(gone))
        bmesh.ops.delete(bm_, geom=gone, context="FACES")
        bm_.to_mesh(o.data)
        bm_.free()
        key_part("ign_key_plug", H["bm_cyl"](Vector((0.0013, 0, 0)), (1, 0, 0), 0.0067, 0.0016, 40), M["satin"])
        key_part("ign_key_blade", H["join_bms"]([H["bm_box"](Vector((-0.0025, 0, 0)), (0.0130, 0.0018, 0.0078)),
                                                 H["bm_box"](Vector((-0.0080, 0, 0)), (0.0040, 0.0026, 0.0110))]), M["chrome"])
        key_part("ign_key_bow", bow(-0.0185, 0.0105, -0.0245, 0.0024, 0.0024), M["chrome"])
    # flap selector (lever in the purchased box) and its click area
    if "Flaps Box" in obs:
        c = Vector((FLAP_SLOT[0], 1.27 + FLAP_DY, FLAP_SLOT[1]))
        click_box("FLAPS", c, (0.035, 0.04), 0.012)
        fbo = obs["Flaps Box"]
        bmf = bmesh.new()
        bmf.from_mesh(fbo.data)
        bmf.verts.ensure_lookup_table()
        comps, seen_ = [], set()
        for v_ in bmf.verts:
            if v_.index in seen_:
                continue
            st_, comp_ = [v_], []
            seen_.add(v_.index)
            while st_:
                u_ = st_.pop()
                comp_.append(u_.index)
                for e_ in u_.link_edges:
                    w_ = e_.other_vert(u_)
                    if w_.index not in seen_:
                        seen_.add(w_.index)
                        st_.append(w_)
            comps.append(comp_)
        bmf.free()
        if len(comps) >= 3:
            comps.sort(key=len)
            sel_ix = set(comps[0])                          # the selector piece (smallest part)
            body_ix = comps[1]                              # the box body round it
            vz = [fbo.data.vertices[i].co.z for i in sel_ix]
            bz_ = [fbo.data.vertices[i].co.z for i in body_ix]
            travel = 0.24 * ((max(bz_) - min(bz_)) - (max(vz) - min(vz)))
            me_sel = fbo.data.copy()
            me_sel.name = "ck_flap_selector"
            for me_, keep in ((me_sel, True), (fbo.data, False)):
                bmx = bmesh.new()
                bmx.from_mesh(me_)
                bmx.verts.ensure_lookup_table()
                bmesh.ops.delete(bmx, geom=[v_ for v_ in bmx.verts if (v_.index in sel_ix) != keep], context="VERTS")
                bmx.to_mesh(me_)
                bmx.free()
            fsel = bpy.data.objects.new("ck_flap_selector", me_sel)
            lod.objects.link(fsel)
            fsel.location = fbo.location.copy()
            H["anim_translate"](fsel, 111, "flap_selector", [(0.0, (0, 0, travel)), (0.5, (0, 0, 0)), (1.0, (0, 0, -travel))])
            print("[N227] flap selector travel %.4f m" % travel)
    # radio stack: every control on its own purchased part (STACK_PART)
    by_id = {e["id"]: e for e in elements}

    def ob_box(*ns):
        """bounding box of parts (model frame, rest position)"""
        ps = [obs[n].location + v.co for n in ns for v in obs[n].data.vertices]
        return Vector((min(q[i] for q in ps) for i in range(3))), Vector((max(q[i] for q in ps) for i in range(3)))

    def split_off(n, new, pick):
        """move the faces chosen by pick(list of vertex positions) into a new part"""
        o = obs[n]
        chosen = {p.index for p in o.data.polygons if pick([o.data.vertices[i].co for i in p.vertices])}
        me2 = o.data.copy()
        me2.name = "ck_" + new
        for me_, drop in ((me2, lambda i: i not in chosen), (o.data, lambda i: i in chosen)):
            bm_ = bmesh.new()
            bm_.from_mesh(me_)
            bm_.faces.ensure_lookup_table()
            bmesh.ops.delete(bm_, geom=[f for f in bm_.faces if drop(f.index)], context="FACES")
            bm_.to_mesh(me_)
            bm_.free()
        ob_ = bpy.data.objects.new("ck_" + new, me2)
        lod.objects.link(ob_)
        ob_.location = o.location.copy()
        obs[new] = ob_
        return ob_

    def click_part(eid, *ns, front=0.0010, grow=0.0004, lo_y=0.0, hi_y=0.0):
        """clickable box around a part, from its base to just in front of it (lo_y / hi_y: cut off right / left, metres)"""
        lo_, hi_ = ob_box(*ns)
        lo_, hi_ = lo_ + Vector((0, lo_y, 0)), hi_ - Vector((0, hi_y, 0))
        c_ = (lo_ + hi_) / 2
        con("PNT_" + eid, lod, c_ - Vector((front / 2, 0, 0)), ((hi_.x - lo_.x + front) / 2, (hi_.y - lo_.y) / 2 + grow, (hi_.z - lo_.z) / 2 + grow))

    PRESS = Vector((0.0012, 0, 0))
    # a "9" for the transponder: the purchased row ends with 7 and 8 after a gap; a copy of the 6 key fills the gap and
    # becomes 7, the last two become 8 and 9 (as on the real unit)
    k6, k7 = obs["Radio Button.017"], obs["Radio Button.004"]
    (a6, b6), (a7, b7) = ob_box("Radio Button.017"), ob_box("Radio Button.004")
    me7 = k6.data.copy()
    me7.name = "ck_key7"
    me7.transform(Matrix.Translation(Vector((((a7 + b7) / 2 - (a6 + b6) / 2).x * 0.5, ((a7 + b7) / 2 - (a6 + b6) / 2).y * 0.5, 0))))
    obs["key7"] = bpy.data.objects.new("ck_key7", me7)
    lod.objects.link(obs["key7"])
    # the row as on the real unit: 0-4, locking screw, 5-7, photocell, 8 9 (places in mm from the left edge of the face)
    row_z = (a6.z + b6.z) / 2
    row_x = min(a6.x, b6.x)
    FACE_L = -0.27722                                      # left edge of the face (model frame)
    for d_, x_ in zip("0123456789", (10.9, 26.7, 42.9, 59.1, 75.3, 94.9, 111.0, 127.3, 154.7, 170.6)):
        n = STACK_PART["XPDR_" + d_]
        (a_, b_) = ob_box(n)
        obs[n].location.y += FACE_L - x_ / 1000 - (a_.y + b_.y) / 2
        obs[n].location.x += row_x - a_.x                      # (the last three lie deeper in the purchased model)
    if "Radio Dor" in obs:                                 # the locking screw's hole
        (a_, b_) = ob_box("Radio Dor")
        obs["Radio Dor"].location.y += FACE_L - 0.0849 - (a_.y + b_.y) / 2
    # the old recesses of the keys are closed by a band with the profile of the strip, taken between two of them
    face_ = obs["GPS and Radio"]
    from mathutils.bvhtree import BVHTree as _Tree
    tree_ = _Tree.FromPolygons([face_.location + v.co for v in face_.data.vertices], [list(p_.vertices) for p_ in face_.data.polygons])

    def strip_at(x_, z_):
        return tree_.ray_cast(Vector((0.60, FACE_L - x_, z_)), Vector((1, 0, 0)), 0.2)
    mi_ = face_.data.polygons[strip_at(0.0194, row_z)[2]].material_index
    bm_ = bmesh.new()
    bm_.from_mesh(face_.data)
    rows_ = []
    for k_ in range(15):
        z_ = row_z + 0.0048 - 0.0084 * k_ / 14
        x_ = strip_at(0.0194, z_)[0].x - 0.00018
        rows_.append([bm_.verts.new(Vector((x_, FACE_L - s_, z_)) - face_.location) for s_ in (0.0012, 0.1788)])
    for a_, b_ in zip(rows_, rows_[1:]):
        f_ = bm_.faces.new((a_[0], b_[0], b_[1], a_[1]))
        f_.material_index = mi_
        f_.smooth = True
        f_.normal_update()
        if f_.normal.x > 0:
            f_.normal_flip()
    bm_.to_mesh(face_.data)
    bm_.free()
    cell_ = strip_at(0.0194, row_z)[0] - Vector((0.00018, 0, 0))
    cell_.y = FACE_L - 0.1380
    H["mesh_object"]("gtx_photocell_rim", H["bm_cyl"](cell_, (1, 0, 0), 0.0021, 0.0008, 24), lod, [M["knob"]])
    H["mesh_object"]("gtx_photocell", H["bm_sphere"](cell_, (0.0009, 0.0016, 0.0016), 16, 8), lod, [mat("ck_photocell", (0.50, 0.42, 0.32), rough=0.10)])

    # concentric knobs: large and small one turn on their own; pushing the small one is a click on it
    for n, (e_out, e_in, e_push) in STACK_DUAL.items():
        lo_, hi_ = ob_box(n)
        cen = (lo_ + hi_) / 2
        r_in, x_in = 0.62 * (hi_.y - lo_.y) / 2, lo_.x + 0.5 * (hi_.x - lo_.x)
        if n == "Radio Knob":
            r_in *= 0.78 / 0.62
        else:
            x_in = lo_.x + 0.72 * (hi_.x - lo_.x)          # the small knob reaches into the hollow of the large one
        small = n + " small"
        split_off(n, small, lambda ps: all(math.hypot(q.y - cen.y, q.z - cen.z) < r_in and q.x < x_in for q in ps))
        click_part(e_out, n)
        click_part(e_in, small)
        set_pivot(obs[n], cen)
        H["anim_rotate_full"](obs[n], by_id[e_out]["arg"], "knob_" + e_out, -H["BN"])
        set_pivot(obs[small], cen)
        if e_push:
            push = H["empty"]("push_" + e_push, lod, cen)
            H["anim_translate"](push, by_id[e_push]["arg"], "btn_" + e_push, [(0.0, (0, 0, 0)), (1.0, PRESS * 1.4)])
            H["attach"](obs[small], push)
        H["anim_rotate_full"](obs[small], by_id[e_in]["arg"], "knob_" + e_in, -H["BN"])

    # GMA 340, left knob: the small one turns (fully left = off), the large one, the squelch of the intercom, stays as it is
    n, small = "GPS Knob.001", "GPS Knob.001 small"
    lo_, hi_ = ob_box(n)
    cen = (lo_ + hi_) / 2
    r_in, x_in = 0.62 * (hi_.y - lo_.y) / 2, lo_.x + 0.72 * (hi_.x - lo_.x)
    split_off(n, small, lambda ps: all(math.hypot(q.y - cen.y, q.z - cen.z) < r_in and q.x < x_in for q in ps))
    click_part("GMA_VOL", small)
    set_pivot(obs[small], cen)
    H["anim_rotate"](obs[small], by_id["GMA_VOL"]["arg"], "knob_GMA_VOL", -H["BN"], [(0.0, -135.0), (1.0, 135.0)])

    # single knobs and keys
    for eid, n in STACK_PART.items():
        if eid not in by_id or n not in obs:
            print("[N227] stack part missing:", eid, n)
            continue
        e, o = by_id[eid], obs[n]
        click_part(eid, n)
        if e["kind"] == "knob":
            lo_, hi_ = ob_box(n)
            set_pivot(o, (lo_ + hi_) / 2)
            H["anim_rotate"](o, e["arg"], "knob_" + eid, -H["BN"], [(0.0, -135.0), (1.0, 135.0)])
        else:
            H["anim_translate"](o, e["arg"], "btn_" + eid, [(0.0, (0, 0, 0)), (1.0, PRESS)])
    # RNG: one rocker with an arrow at each end, tilting to the side that is pressed
    n = "GPS Button.026"
    lo_, hi_ = ob_box(n)
    third = (hi_.y - lo_.y) * 0.5
    click_part("GNS_RNG_OUT", n, lo_y=third)               # left end, arrow down
    click_part("GNS_RNG_IN", n, hi_y=third)                # right end, arrow up
    cen = (lo_ + hi_) / 2
    set_pivot(obs[n], cen)
    tilt = H["empty"]("rng_tilt", lod, cen)
    for ob_, eid, side in ((tilt, "GNS_RNG_OUT", 1.0), (obs[n], "GNS_RNG_IN", -1.0)):
        ax_ = H["signed_axis"](cen, Vector((0, 0, 1)), cen + Vector((0, side * 0.01, 0)), Vector((1, 0, 0)))
        if ob_ is obs[n]:
            H["attach"](ob_, tilt)
        H["anim_rotate"](ob_, by_id[eid]["arg"], "btn_" + eid, ax_, [(0.0, 0.0), (1.0, 5.0)])

    # ---- lettering of the radio stack, breaker buttons and flap selector: the purchased texture is far too coarse for it (about 5 px
    # per mm), so the printed faces take a plain spot of the part's own texture and new letters (n227_labels.py) lie just in front
    lab_m = mat("ck_key_labels", (1, 1, 1), tex="da20_keys", blend="ALPHA_BLENDING", rough=0.6)
    lab_dark = mat("ck_cb_numbers", (1, 1, 1), tex="da20_keys", blend="ALPHA_BLENDING", rough=0.6)       # (not backlit)
    import json as _json
    CELLS = _json.load(open(_os.path.join(_here, "key_cells.json")))

    def label_bm(name, c_, right=Vector((0, -1, 0)), up=Vector((0, 0, 1))):
        """flat quad with the lettering, centred on c_; without right / up it stands upright and faces aft"""
        qx, qy, qw, qh = CELLS[name]
        w_, h_ = T.SHEET
        hy, hz = qw / T.PPM / 2000, qh / T.PPM / 2000
        bm_ = bmesh.new()
        lay = bm_.loops.layers.uv.new("UVMap")
        f = bm_.faces.new([bm_.verts.new(c_ + right * a_ + up * b_) for a_, b_ in ((-hy, -hz), (hy, -hz), (hy, hz), (-hy, hz))])
        f.normal_update()
        for l, uv in zip(f.loops, ((qx, qy + qh), (qx + qw, qy + qh), (qx + qw, qy), (qx, qy))):
            l[lay].uv = (uv[0] / w_, 1 - uv[1] / h_)
        if f.normal.dot(right.cross(up)) < 0:
            f.normal_flip()
        return bm_

    def label_quad(name, c_, parent=None, nm=None, m_=None):
        ob_ = H["mesh_object"](nm or "keylabel_" + name, label_bm(name, c_), lod, [m_ or lab_m])
        if parent is not None:
            ob_.data.transform(Matrix.Translation(-H["rest_location"](parent)))
            ob_.parent = parent
        return ob_

    def blank_faces(o, nx=-0.5):
        """the faces toward the pilot lose their printed lettering"""
        me_ = o.data
        uvl = me_.uv_layers.active.data
        side = [p_ for p_ in me_.polygons if abs(p_.normal.x) < 0.3]
        if side:
            plain = uvl[max(side, key=lambda p_: p_.area).loop_indices[0]].uv.copy()
        else:                                              # a cushion without straight sides: its rounded end
            plain = uvl[max(me_.polygons, key=lambda p_: abs(p_.normal.y)).loop_indices[0]].uv.copy()
            nx = -0.35
        for p_ in me_.polygons:
            if p_.normal.x < nx:
                for li in p_.loop_indices:
                    uvl[li].uv = plain

    def part_obj(n):
        return obs.get(n) or bpy.data.objects.get("ck_" + n)
    LABEL_PART = dict(STACK_PART, GNS_RNG="GPS Button.026", GNS_PUSH_L="GPS Knob.003 small", GNS_PUSH_R="GPS Knob.004 small")
    for eid, st in T.KEYS.items():
        o = part_obj(LABEL_PART[eid])
        if o is None:
            print("[N227] no part for the label", eid)
            continue
        blank_faces(o)
        base = H["rest_location"](o)
        q_ = [base + v.co for v in o.data.vertices]
        lo_, hi_ = (Vector([f_(v[i] for v in q_) for i in range(3)]) for f_ in (min, max))
        dx_, dz_ = st.get("at", (0, 0))
        label_quad(eid, Vector((lo_.x - 0.00012, (lo_.y + hi_.y) / 2 - dx_ / 1000, (lo_.z + hi_.z) / 2 + dz_ / 1000)), o)
    for n_ in ("Radio Knob.001", "Radio Knob small", "GPS and Radio", "Flaps Box"):
        o = part_obj(n_)
        if o is not None:
            blank_faces(o, -0.9 if n_ == "Flaps Box" else -0.3)
    from mathutils.bvhtree import BVHTree

    def on_faces(o_name, table, m_, nm):
        o = part_obj(o_name)
        tree = BVHTree.FromPolygons([o.location + v.co for v in o.data.vertices], [list(p_.vertices) for p_ in o.data.polygons])
        bms = []
        for k_, st in table.items():
            y_, z_ = st["yz"]
            hit = tree.ray_cast(Vector((0.60, y_, z_)), Vector((1, 0, 0)), 0.2)[0]
            if hit is None:
                print("[N227] no face behind the label", k_)
                continue
            bms.append(label_bm(k_, Vector((hit.x - 0.00012, y_, z_))))
        H["mesh_object"](nm, H["join_bms"](bms), lod, [m_])
    on_faces("GPS and Radio", T.FACES, lab_m, "stack_legends")
    on_faces("Flaps Box", T.FLAP_FACES, lab_dark, "flap_legends")

    def sl40_window(at):
        """point just in front of the SL40's window, millimetres from its lower left corner (negative: from the right / upper edge)"""
        (sx0, sz0), (sx1, sz1) = stack_xf(DISPLAYS["SL40"][0], DISPLAYS["SL40"][2]), stack_xf(DISPLAYS["SL40"][1], DISPLAYS["SL40"][3])
        a_, b_ = ck(sx0, FACE_Y + (1.2625 - FACE_Y) * STACK_SCALE, sz0), ck(sx1, FACE_Y + (1.2625 - FACE_Y) * STACK_SCALE, sz1)
        yl, yr, zd, zu = max(a_.y, b_.y), min(a_.y, b_.y), min(a_.z, b_.z), max(a_.z, b_.z)
        return Vector((a_.x, (yl if at[0] >= 0 else yr) - at[0] / 1000, (zd if at[1] >= 0 else zu) + at[1] / 1000))
    H["mesh_object"]("sl40_window_legends", H["join_bms"]([label_bm(k_, sl40_window(st["at"]) - Vector((0.00015, 0, 0))) for k_, st in T.SL40_WINDOW.items()]), lod, [lab_dark])

    # the two white placards of the console
    for n_, pre in (("Gear Panel", "C1_"), ("Gear Panel.001", "C2_")):
        o = part_obj(n_)
        if o is None:
            continue
        me_ = o.data
        big = max(me_.polygons, key=lambda p_: p_.area).normal.normalized()
        nn = big if big.x < -0.1 or big.z > 0.9 else -big
        rt = Vector((0, -1, 0))
        up_ = nn.cross(rt).normalized()
        q_ = [o.location + v.co for v in me_.vertices]
        c_ = Vector([(min(v[i] for v in q_) + max(v[i] for v in q_)) / 2 for i in range(3)])
        dmax = max((v - c_).dot(nn) for v in q_)
        uvl = me_.uv_layers.active.data
        front = [p_ for p_ in me_.polygons if p_.normal.dot(nn) > 0.98]
        # the plain spot: the lowest corner of the plate
        plain = uvl[min((li for p_ in front for li in p_.loop_indices), key=lambda li: (q_[me_.loops[li].vertex_index] - c_).dot(up_))].uv.copy()
        for p_ in front:
            for li in p_.loop_indices:
                uvl[li].uv = plain
        H["mesh_object"]("console_legends_" + pre[:2], H["join_bms"]([
            label_bm(pre + k_, c_ + rt * (st["at"][0] / 1000) + up_ * (st["at"][1] / 1000) + nn * (dmax + 0.00012), rt, up_)
            for k_, st in T.CONSOLE[n_].items()]), lod, [lab_dark])

    # the number on every breaker button, on a plain cap over the purchased one
    for amps, x_, kc_, r_, kn_ in cb_faces:
        cap_ = H["mesh_object"]("cb_cap", H["bm_cyl"](Vector((x_ + 0.0002, kc_.y, kc_.z)), (1, 0, 0), r_ * 0.86, 0.0009, 24), lod, [M["knob"]])
        cap_.parent = kn_
        label_quad("AMP_" + amps, Vector((x_ - 0.0004, kc_.y, kc_.z)), kn_, "cb_amps", lab_dark)

    # ---- lights: GMA 340 selection lights in the little windows of the keys, HI / LO, marker lamps, SL40 MON / RCL
    led_mats = {k: lit_mat("ck_led_" + k, LIT[k]) for k in ("green", "white", "blue", "amber", "orange")}

    def light_quad(nm, x_, c_, hy, hz, m_, parent=None):
        bmq = H["bm_quad"]([Vector((x_, c_.y + hy, c_.z - hz)), Vector((x_, c_.y - hy, c_.z - hz)), Vector((x_, c_.y - hy, c_.z + hz)),
                            Vector((x_, c_.y + hy, c_.z + hz))])
        for f in bmq.faces:
            f.normal_update()
            if f.normal.x > 0:
                f.normal_flip()
        ob_ = H["mesh_object"](nm, bmq, lod, [m_])
        if parent is not None:
            ob_.data.transform(Matrix.Translation(-H["rest_location"](parent)))
            ob_.parent = parent
        return ob_

    def key_window(o):
        """the recessed light window of a key: its flat faces sunk behind the front -> (x, centre, half width, half height)"""
        me_ = o.data
        x0 = min(v.co.x for v in me_.vertices)
        q = [me_.vertices[i].co for p_ in me_.polygons if p_.normal.x < -0.9995 and me_.vertices[p_.vertices[0]].co.x > x0 + 0.0006
             for i in p_.vertices]
        if not q:
            return None
        lo_ = o.location + Vector((min(v[i] for v in q) for i in range(3)))
        hi_ = o.location + Vector((max(v[i] for v in q) for i in range(3)))
        if hi_.y - lo_.y > 0.0085 or hi_.z - lo_.z > 0.004:
            return None
        return lo_.x, (lo_ + hi_) / 2, (hi_.y - lo_.y) / 2, (hi_.z - lo_.z) / 2

    # marker lamps: printed at the top left of the purchased face; position measured there (model frame)
    MKR_AT = {"MKR_A": (-0.28265, "A"), "MKR_O": (-0.28895, "O"), "MKR_M": (-0.29510, "M")}
    OFF_RGB = {"MKR_A": (0.30, 0.30, 0.28), "MKR_O": (0.035, 0.06, 0.20), "MKR_M": (0.26, 0.12, 0.02)}
    for e in elements:
        if e["kind"] != "led":
            continue
        nm = e["id"][4:]                                   # LED_<name>
        m_ = led_mats[e.get("color", "green")]
        if nm in MKR_AT:
            c_ = Vector((0, MKR_AT[nm][0], -0.14365))
            x_ = min(v.co.x for v in obs["GPS and Radio"].data.vertices
                     if abs(v.co.z - c_.z) < 0.02 and abs(v.co.y - c_.y) < 0.012) - 0.0002
            light_quad("mkr_off_" + nm, x_, c_, 0.0030, 0.0028, mat("ck_" + nm.lower() + "_off", OFF_RGB[nm], rough=0.25))
            ob = light_quad("led_" + e["id"], x_ - 0.0001, c_, 0.0030, 0.0028, m_)
            label_quad("MKR_" + MKR_AT[nm][1], Vector((x_ - 0.0002, c_.y, c_.z)))
        elif nm in T.SL40_LAMPS:                           # lamps of the SL40: at the lower edge of its window
            at_ = T.SL40_LAMPS[nm]
            if isinstance(at_, str):
                lo_, hi_ = ob_box(STACK_PART[at_])
                c_ = Vector((0, (lo_.y + hi_.y) / 2, sl40_window((0, 1.5)).z))
            else:
                c_ = sl40_window(at_)
            # (in front of the display's plane, which darkens what lies behind it at night)
            ob = light_quad("led_" + e["id"], sl40_window((0, 0)).x - 0.0019, c_, 0.0011, 0.00052, m_)
        elif nm in ("HI", "LO"):
            lo_, hi_ = ob_box("GPS %s Light" % nm)
            ob = light_quad("led_" + e["id"], lo_.x - 0.0002, (lo_ + hi_) / 2, (hi_.y - lo_.y) / 2, (hi_.z - lo_.z) / 2, m_)
        else:
            part = STACK_PART.get("GMA_" + nm)
            if part is None or part not in obs:
                continue
            o = obs[part]
            w_ = key_window(o)
            if w_:
                x_, c_, hy, hz = w_
                ob = light_quad("led_" + e["id"], x_ - 0.0002, c_, hy, hz, m_, o)
            else:                                          # no window in the key: a small bar at its top edge
                lo_, hi_ = ob_box(part)
                ob = light_quad("led_" + e["id"], lo_.x - 0.0001, Vector((0, (lo_.y + hi_.y) / 2, hi_.z - 0.0010)), 0.0014, 0.0004, m_, o)
        vis_range(ob, e["arg"], "led_" + e["id"], 0.5, 1.0)

    # standby altimeter baro knob (moved with the altimeter)
    if "Alt Meter Knob" in obs:
        c, a, b = src_c("Alt Meter Knob")
        click_box("STBY_BARO", c, (0.02, 0.02))
    # displays of the radio stack and Hobbs: black glass over the purchased windows + indicator connectors
    for dname, (x0, x1, z0, z1) in list(DISPLAYS.items()) + [("HOBBS", HOBBS_WIN)]:
        if dname != "HOBBS":
            x0, z0d = stack_xf(x0, z0)
            x1, z1d = stack_xf(x1, z1)
            yy = FACE_Y + ((1.2665 if dname == "GNS" else 1.2625) - FACE_Y) * STACK_SCALE
        else:
            z0d, z1d = z0, z1
            yy = INSERT_Y + (1.240 + LIFT - INSERT_Y) * HOBBS_SCALE
        quad = [ck(x0, yy, z0d), ck(x1, yy, z0d), ck(x1, yy, z1d), ck(x0, yy, z1d)]
        bmq = H["bm_quad"](quad)
        for f in bmq.faces:
            f.normal_update()
            if f.normal.dot(Vector((-1, 0, 0))) < 0:
                f.normal_flip()
        H["mesh_object"](dname.lower() + "_screen", bmq, lod, [M["screen"]])
        if dname == "HOBBS":               # real counter wheels, lit by whatever light there is; they reach through the black plate
            c_ = ck((x0 + x1) / 2, yy, (z0d + z1d) / 2)
            hobbs_wheels(lod, c_, mat("ck_hobbs", (1, 1, 1), tex="da20_hobbs", rough=0.6))
            H["mesh_object"]("hobbs_legends", H["join_bms"]([label_bm(k_, c_ + Vector((-0.00015, -st["at"][0] / 1000, st["at"][1] / 1000)))
                                                            for k_, st in T.HOBBS_FACE.items()]), lod, [lab_dark])
            continue
        if dname == "GTX":                 # the LCD is only a part of the black window
            x0, z0d = stack_xf(GTX_LCD[0], GTX_LCD[2])
            x1, z1d = stack_xf(GTX_LCD[1], GTX_LCD[3])
        cx, cz = (x0 + x1) / 2, (z0d + z1d) / 2
        left_x = max(x0, x1)          # source +x is the pilot's left
        con("PNT_%s_CENTER" % dname, lod, ck(cx, yy + 0.0015, cz), (0.002, 0.002, 0.002), qs)
        con("PNT_%s_DOWN" % dname, lod, ck(cx, yy + 0.0015, min(z0d, z1d)), (0.002, 0.002, 0.002), qs)
        con("PNT_%s_RIGHT" % dname, lod, ck(min(x0, x1), yy + 0.0015, cz), (0.002, 0.002, 0.002), qs)

    def stick_boot(cloth, piv, axr, axp):
        """skinned to two bones: 'hold' never moves, 'pitch' (child of 'roll') moves exactly like the stick; every vertex is
        shared between them by its distance from the stick"""
        if cloth not in obs:
            return
        o = obs[cloth]
        o.data.transform(Matrix.Translation(o.location))
        o.location = (0, 0, 0)
        me_ = o.data
        zt = max(v.co.z for v in me_.vertices)
        neck = [v.co for v in me_.vertices if v.co.z > zt - 0.005]
        c_ = sum(neck, Vector()) / len(neck)
        r0 = max((Vector((p.x - c_.x, p.y - c_.y))).length for p in neck) + 0.002
        ad = bpy.data.armatures.new("boot_" + cloth.replace(" ", "_").replace(".", "_"))
        arm = bpy.data.objects.new(ad.name, ad)
        lod.objects.link(arm)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="EDIT")
        for nm, dx in (("hold", -0.05), ("roll", 0.0), ("pitch", 0.0)):
            eb = ad.edit_bones.new(nm)
            eb.head = piv + Vector((dx, 0, 0))
            eb.tail = eb.head + Vector((0, 0, 0.10))
            if nm == "pitch":
                eb.parent = ad.edit_bones["roll"]
        bpy.ops.object.mode_set(mode="OBJECT")
        # one action per argument, on its own bone; ED's exporter reads several arguments from NLA strips named after them
        arm.animation_data_create()
        for nm, arg, ax_, deg_ in (("roll", 341, axr, 14.0), ("pitch", 340, axp, 12.0)):
            pb = arm.pose.bones[nm]
            pb.rotation_mode = "QUATERNION"
            q_ = pb.bone.matrix_local.to_quaternion()
            arm.animation_data.action = None
            for a_ in (-1.0, 0.0, 1.0):
                pb.rotation_quaternion = q_.inverted() @ Quaternion(ax_, math.radians(deg_ * a_)) @ q_
                pb.keyframe_insert("rotation_quaternion", frame=H["frame_of"](a_))
            pb.rotation_quaternion = Quaternion((1, 0, 0, 0))
            act = arm.animation_data.action
            act.name = "%d_%s_%s" % (arg, ad.name, nm)
            act.use_fake_user = True
            for fc in fcurves_of(arm):
                for kp in fc.keyframe_points:
                    kp.interpolation = "LINEAR"
            slot_ = getattr(arm.animation_data, "action_slot", None)
            arm.animation_data.action = None
            tr = arm.animation_data.nla_tracks.new()
            tr.name = act.name
            st = tr.strips.new(act.name, 0, act)
            st.name = act.name
            if slot_ is not None:
                st.action_slot = slot_
            st.blend_type = "COMBINE"
            st.extrapolation = "HOLD"
        o.vertex_groups.clear()                              # (left over from the purchased model's own rig)
        o.modifiers.clear()
        gh, gp = o.vertex_groups.new(name="hold"), o.vertex_groups.new(name="pitch")
        for v in me_.vertices:
            # distance from the stick, measured in the plane of the cushion under it
            d_ = Vector((v.co.x - c_.x - (c_.x - piv.x) * (v.co.z - c_.z) / max(c_.z - piv.z, 0.05), v.co.y - c_.y)).length
            t = min(1.0, max(0.0, (d_ - r0) / (0.050 - r0)))
            w_ = 1.0 - (0.75 * t + 0.25 * t * t * (3 - 2 * t))
            if w_ > 0.001:
                gp.add([v.index], w_, "REPLACE")
            if w_ < 0.999:
                gh.add([v.index], 1.0 - w_, "REPLACE")
        o.parent = arm
        md = o.modifiers.new("Armature", "ARMATURE")
        md.object = arm

    # ---- 8. flight controls: sticks (340 pitch, 341 roll), pedals (342), throttle 345, mixture 346
    for n, piv_src in (("Lever.003", (0.45, 1.696, -0.406)), ("Lever.001", (-0.45, 1.696, -0.406))):
        if n not in obs:
            continue
        piv = ck(*piv_src)
        roll = H["empty"]("stick_roll_" + n, lod, piv)
        axr = H["signed_axis"](piv, Vector((1, 0, 0)), piv + Vector((0, 0, 0.3)), Vector((0, -1, 0)))   # + = top to the right
        H["anim_rotate"](roll, 341, "stick_roll", axr, [(-1.0, -14.0), (0.0, 0.0), (1.0, 14.0)])
        pit = H["empty"]("stick_pitch_" + n, lod, piv)
        H["attach"](pit, roll)
        axp = H["signed_axis"](piv, Vector((0, 1, 0)), piv + Vector((0, 0, 0.3)), Vector((-1, 0, 0)))   # + = stick aft (pull)
        H["anim_rotate"](pit, 340, "stick_pitch", axp, [(-1.0, -12.0), (0.0, 0.0), (1.0, 12.0)])
        parts = [n] + {"Lever.003": ["Cylinder.009", "Lever Knob.001", "Lever Button", "Lever Button.001"],
                       "Lever.001": ["Cylinder.003", "Lever Knob.002"]}[n]
        for pn in parts:
            if pn not in obs:
                continue
            o = obs[pn]
            o.data.transform(Matrix.Translation(-piv))
            o.location = (0, 0, 0)
            o.parent = pit
        # the leather boot round the foot of the stick: its neck follows the stick, its rim stays sewn to the cushion
        stick_boot({"Lever.003": "Lever Cloth.002", "Lever.001": "Lever Cloth.001"}[n], piv, axr, axp)
        if n == "Lever.003":
            tsw = H["empty"]("trim_sw_pos", lod, ck(0.45, 1.68, 0.05))
            con("PNT_TRIM_SW", lod, ck(0.45, 1.68, 0.05), (0.012, 0.012, 0.012), qp, parent=pit)
    for n, piv_src, side in (("Pedal Tube", (0.851, 0.905, -0.34), "L"), ("Pedal Tube.002", (0.119, 0.905, -0.34), "R"),
                             ("Pedal Tube.001", (-0.122, 0.905, -0.341), "L"), ("Pedal Tube.003", (-0.854, 0.905, -0.341), "R")):
        if n not in obs:
            continue
        o = obs[n]
        piv = ck(*piv_src)
        set_pivot(o, piv)
        ax = H["signed_axis"](piv, Vector((0, 1, 0)), piv + Vector((0, 0, -0.2)), Vector((1, 0, 0)))   # + = foot forward
        k = 12.0 if side == "R" else -12.0
        H["anim_rotate"](o, 342, "pedal_" + n.replace(" ", "_").replace(".", "_"), ax, [(-1.0, -k), (0.0, 0.0), (1.0, k)])
    # console levers: each swings about a pivot under the middle of its slot, so the knob is highest in the middle of
    # the slot and sinks a little at both ends. The purchased levers have slanted stems; a lever whose stem does not
    # point at the pivot is first turned about the point where it leaves the slot.
    LV_PLATES = {"up": (Vector((0.0, 1.323, -0.273)), Vector((0.0, 0.8773, 0.48)).normalized(), 0.0073, 0.092),
                 "lo": (Vector((0.0, 1.5365, -0.403)), Vector((0.0, 0.0917, 0.9958)).normalized(), 0.002, 0.13)}
    for n, pl, eid, arg in (("Small Gear", "up", "CABIN_HEAT", 116), ("Small Gear.001", "up", "DEFROST", 117),
                            ("Small Gear.002", "up", "PARK_BRAKE", 113), ("Alternate Gear", "lo", "ALT_AIR", 115),
                            ("Power Gear", "lo", "THROTTLE", 345), ("Mixture Gear", "lo", "MIXTURE", 346)):
        if n not in obs:
            continue
        o = obs[n]
        pc, nn, s_c, D_ = LV_PLATES[pl]
        tt = Vector((0.0, -nn.z, nn.y))                     # along the slot, toward the front / top end
        pts = [to_src(o.location + v.co + eye) for v in o.data.vertices]
        sh = [((q - pc).dot(tt), (q - pc).dot(nn)) for q in pts]
        mid = [v_ for v_ in sh if 0.0 <= v_[1] < 0.04] or [v_ for v_ in sh if 0.0 <= v_[1] < 0.08]
        deep = [v_ for v_ in sh if v_[1] < -0.02]
        sA, hA = sum(v_[0] for v_ in mid) / len(mid), sum(v_[1] for v_ in mid) / len(mid)
        sB, hB = sum(v_[0] for v_ in deep) / len(deep), sum(v_[1] for v_ in deep) / len(deep)
        s0 = sA - hA * (sA - sB) / (hA - hB)                # where the stem leaves the slot
        beta = math.atan2(sA - sB, hA - hB)                 # stem tilt now (from the plate normal toward +slot)
        gamma = math.atan2(s0 - s_c, D_)                    # tilt that points the stem at the pivot
        xm = sum(q.x for q in pts) / len(pts)
        Q = pc + tt * s0
        th = gamma - beta
        if abs(th) > 1e-4:
            cth, sth = math.cos(th), math.sin(th)
            for v, q in zip(o.data.vertices, pts):
                d_ = q - Q
                ds, dh = d_.dot(tt), d_.dot(nn)
                q2 = Q + tt * (ds * cth + dh * sth) + nn * (dh * cth - ds * sth) + Vector((d_.x, 0.0, 0.0))
                v.co = ck(q2.x, q2.y, q2.z) - o.location
            o.data.update()
        P = pc + tt * s_c - nn * D_
        P.x = xm
        alpha = abs(math.degrees(gamma))
        other = -1.0 if s0 > s_c else 1.0                  # direction of travel toward the other end of the slot
        piv = ck(P.x, P.y, P.z)
        set_pivot(o, piv)
        sA, hA = s0 + hA * math.tan(gamma), hA            # knob point after the turn (along the stem)
        knob = pc + tt * sA + nn * hA
        knob.x = xm
        ax = H["signed_axis"](piv, Vector((0, 1, 0)), ck(knob.x, knob.y, knob.z), dv(*(tt * other)))
        H["anim_rotate"](o, arg, "lever_" + eid, ax, [(0.0, 0.0), (1.0, 2.0 * alpha)])
        hP = -D_
        print("[N227] lever %-10s pivot depth %.3f  swing +-%.1f deg  turned %.1f deg" % (eid, D_, alpha, math.degrees(th)))
        # click area over the whole travel (both ends and the raised middle)
        R_ = math.hypot(sA - s_c, hA - hP)
        ends = [knob, pc + tt * (2 * s_c - sA) + nn * hA, pc + tt * s_c + nn * (hP + R_)]
        for e_ in ends:
            e_.x = xm
        lo_ = Vector((0.0, min(e_.y for e_ in ends), min(e_.z for e_ in ends)))
        hi_ = Vector((0.0, max(e_.y for e_ in ends), max(e_.z for e_ in ends)))
        cc_ = ck(xm, (lo_.y + hi_.y) / 2, (lo_.z + hi_.z) / 2)
        con("PNT_" + eid, lod, cc_, ((hi_.y - lo_.y) / 2 * G["S"] + 0.010, 0.012 if eid != "THROTTLE" else 0.016,
                                     (hi_.z - lo_.z) / 2 * G["S"] + 0.010))
    rain_glass(lod, baked)
    # canopy handles (the canopy itself is drawn by the exterior model, argument 38)
    con("PNT_CANOPY_HANDLE", lod, ck(0.96, 1.477, 0.09), (0.09, 0.03, 0.045))         # (from the unlocked to the locked position of the lever)
    night_lighting(lod, obs, M, lit_mat)
    # emergency locator transmitter in the baggage area
    G["elt_module"]().build(H, lod, baked["Base"][0], -eye)
    # fabric lining of the cabin sides, with the map pouches
    if "Door Support Left" in baked:
        bm_ = H["bmesh"].new() if "bmesh" in H else __import__("bmesh").new()
        for n_ in ("Door Support Left", "Door Support Right"):
            bm_.from_mesh(baked[n_][0])
        spring = bpy.data.meshes.new("tmp_spring")
        bm_.to_mesh(spring)
        bm_.free()
    else:
        spring = None
    G["sides_module"]().build(H, lod, baked["Base"][0], -eye, strut=spring)
    # ED's exporter needs an explicit bounding box in a model with bones (the stick boots)
    lo_, hi_ = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in lod.objects:
        if o.type == "MESH":
            w_ = H["rest_location"](o)
            for v in o.data.vertices:
                for k in range(3):
                    lo_[k], hi_[k] = min(lo_[k], w_[k] + v.co[k]), max(hi_[k], w_[k] + v.co[k])
    for nm, t_, m_ in (("Bounding_Box", "BOUNDING_BOX", 0.25), ("User_Box", "USER_BOX", 0.20)):
        bb = H["empty"](nm, root, (lo_ + hi_) / 2, kind="CUBE", size=1.0)
        bb.scale = (hi_ - lo_) / 2 + Vector((m_, m_, m_))
        H["set_type"](bb, t_)
    print("[N227] cockpit box x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % (lo_.x, hi_.x, lo_.y, hi_.y, lo_.z, hi_.z))
    return root
