"""
DA20-C1 (G500) cockpit layout - single source of truth.

Generates:
  mod/DA20-C1/Cockpit/Scripts/clickabledata.lua      (clickable elements)
  mod/DA20-C1/Cockpit/Scripts/command_defs.lua       (device commands)
  mod/DA20-C1/Cockpit/Scripts/gauges_generated.lua   (arg <- parameter gauges)
  blender/cockpit_layout.json                        (positions/args for the Blender model builder)

Coordinates: DCS aircraft body axes (x forward, y up, z right), metres, origin = reference CG.
Panel elements are given in panel coordinates (u = right, v = up along the tilted panel face).
"""
import json, math, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# mod folder: <root>/DA20-C1 in the release package, <root>/mod/DA20-C1 in the dev tree
MODROOT = os.path.join(ROOT, "DA20-C1") if os.path.isdir(os.path.join(ROOT, "DA20-C1")) else os.path.join(ROOT, "mod", "DA20-C1")
SCRIPTS = os.path.join(MODROOT, "Cockpit", "Scripts")

# ------------------------------------------------------------------ geometry references
EYE = (0.10, 0.60, -0.27)               # pilot (left seat) eye point, aircraft axes
PANEL_ORIGIN = (0.745, 0.265, 0.0)   # lowered to sit under the DA20 windshield (3-view drawing)
PANEL_TILT_DEG = 12.0                    # top of panel leans forward (away from the pilot)
_t = math.radians(PANEL_TILT_DEG)
PANEL_U = (0.0, 0.0, 1.0)
PANEL_V = (math.sin(_t), math.cos(_t), 0.0)
PANEL_N = (-math.cos(_t), math.sin(_t), 0.0)  # towards the pilot
PANEL_EXTENT = dict(u0=-0.44, u1=0.44, v0=-0.20, v1=0.165)
# panel outline (DA20 "D" shape: flat bottom, arched top), as half width at height v. Traced from the reference photo
# through a perspective mapping anchored on the G500 and radio-stack corners (left and right sides averaged).
PANEL_OUTLINE = [(-0.20, 0.433), (-0.10, 0.433), (-0.05, 0.428), (0.0, 0.415), (0.04, 0.391), (0.08, 0.352), (0.105, 0.316),
                 (0.125, 0.276), (0.140, 0.232), (0.150, 0.183), (0.157, 0.112), (0.160, 0.0)]


def panel_point(u, v, w=0.0):
    return tuple(PANEL_ORIGIN[i] + u * PANEL_U[i] + v * PANEL_V[i] + w * PANEL_N[i] for i in range(3))


# ------------------------------------------------------------------ devices
DEVICES = ["ELEC", "ENGINE_CTRL", "FLIGHT_CTRL", "G500", "STBY", "GNS430", "AUDIO_PANEL", "XPDR", "SOUNDS", "CLOCK", "SL40",
           "ELT", "DCS_ELEC", "DCS_ICOM", "DCS_COM1", "DCS_COM2", "AUTOSTART", "CREW_NET"]

# ------------------------------------------------------------------ avionics boxes and displays (panel coordinates)
# real sizes: GDU 620 10.0 x 6.7 in with two 3.9 x 5.2 in portrait screens; 6.25 in wide stack units
G500 = dict(u=-0.200, v=-0.037, w=0.254, h=0.170)
STACK_U = 0.0145
BOXES = {            # faceplate centre and size
    "G500":   G500,
    "GMA340": dict(u=STACK_U, v=0.0365, w=0.159, h=0.033),
    "GNS430": dict(u=STACK_U, v=-0.0135, w=0.159, h=0.067),
    "SL40":   dict(u=STACK_U, v=-0.0625, w=0.159, h=0.031),
    "GTX330": dict(u=STACK_U, v=-0.100, w=0.159, h=0.044),
    "HOBBS":  dict(u=-0.371, v=-0.076, w=0.054, h=0.030),
}

# The radio stack is laid out from a close-up photo of a DA20-C1 G500 stack: every unit's controls are given in that
# photo's pixels, mapped onto the unit's real faceplate rectangle (UNIT_PX = the unit's corners in the photo).
UNIT_PX = {"GMA340": (10, 415, 1040, 635), "GNS430": (10, 640, 1040, 1070), "SL40": (30, 1080, 1040, 1290),
           "GTX330": (50, 1285, 1045, 1580)}


def unit_uv(bid, x, y):
    b = BOXES[bid]
    x0, y0, x1, y1 = UNIT_PX[bid]
    return (b["u"] - b["w"] / 2 + (x - x0) / (x1 - x0) * b["w"], b["v"] + b["h"] / 2 - (y - y0) / (y1 - y0) * b["h"])
_scr_v = G500["v"] + G500["h"] / 2 - 0.010 - 0.066
DISPLAYS = {         # indicator screens: centre, width, height (the indicator's x -1..1 spans the width)
    # GDU 620: two 6.5 in portrait LCDs (9.9 x 13.2 cm) either side of a 1.3 cm bar (measured on the reference photo)
    "PFD":   dict(u=G500["u"] - 0.0580, v=_scr_v, w=0.099, h=0.132),
    "MFD":   dict(u=G500["u"] + 0.0588, v=_scr_v, w=0.099, h=0.132),
    "GNS":   dict(zip(("u", "v"), unit_uv("GNS430", 547, 845)), w=0.078, h=0.046),
    "SL40":  dict(zip(("u", "v"), unit_uv("SL40", 560, 1138)), w=0.120, h=0.0095),
    "GTX":   dict(zip(("u", "v"), unit_uv("GTX330", 590, 1392)), w=0.080, h=0.020),
    "HOBBS": dict(u=-0.371, v=-0.0755, w=0.030, h=0.0085),
}
PFD_SCREEN, MFD_SCREEN = DISPLAYS["PFD"], DISPLAYS["MFD"]
# Half widths of the screens as built in the N227 cockpit (distance PNT_<x>_CENTER -> PNT_<x>_RIGHT, measured on the
# exported model): the N227 panel and radio stack are scaled after this layout, so the screens are larger than the
# DISPLAYS sizes above. Text sizes and moves are given to DCS in metres, so they must use the real half widths,
# or every text comes out smaller and every moving symbol travels too short (PFD / MFD by 12 %).
MODEL_HALF_W = dict(PFD=0.05593, MFD=0.05594, GNS=0.05726, GTX=0.04310, SL40=0.08721, HOBBS=0.01745)
G500_CENTER = (G500["u"], G500["v"])

# raised black plates with their own outline (u, v polygon): bottom switch strip, breaker panel, trim box, flap box
PLATES = {
    "strip": [(-0.405, -0.200), (0.092, -0.200), (0.092, -0.130), (-0.405, -0.130)],
    # breaker panel (photo of the right side): ENGINE row on top, a two-wide column down the left of the right vent,
    # three full rows of seven under it
    "cbpanel": [(0.218, 0.036), (0.320, 0.036), (0.320, 0.004), (0.266, 0.004), (0.266, -0.087), (0.405, -0.087),
                (0.405, -0.188), (0.218, -0.188)],
    "trimbox": [(-0.263, 0.058), (-0.207, 0.058), (-0.207, 0.090), (-0.263, 0.090)],
    "limits": [(0.226, 0.040), (0.316, 0.040), (0.316, 0.085), (0.226, 0.085)],
    "mute": [(-0.384, 0.025), (-0.338, 0.025), (-0.338, 0.048), (-0.384, 0.048)],
    "accessory": [(-0.412, -0.126), (-0.338, -0.126), (-0.338, -0.093), (-0.412, -0.093)],
}
VENTS = [dict(u=-0.370, v=-0.018, r=0.038), dict(u=0.336, v=-0.043, r=0.039)]

# ------------------------------------------------------------------ elements
# kind: rocker | cb | cb_dummy | switch3 | key | rocker_mom | button | knob | lever | lever2 | slider | lamp | gauge | ...
E = []


def add(**kw):
    E.append(kw)


SW_V = -0.163                      # switch row on the bottom strip
# --- bottom strip, left to right (as in the reference photo) ---
rockers = [
    ("EPU", "ELEC", "sw_epu", 98, -0.385, "External Power (no ground power cart in DCS: no effect)", "EPU"),
    ("PITOT", "ELEC", "sw_pitot", 99, -0.368, "Pulse Light", "PULSE"),
    ("LAND", "ELEC", "sw_land", 107, -0.351, "Landing Light", "LANDING"),
    ("TAXI", "ELEC", "sw_taxi", 108, -0.334, "Taxi Light", "TAXI"),
    ("NAV", "ELEC", "sw_nav", 105, -0.312, "Position (navigation) Lights", "POSITION"),
    ("STROBE", "ELEC", "sw_strobe", 106, -0.290, "Strobe Lights", "STROBE"),
    ("MAP", "ELEC", "sw_map", 97, -0.273, "Map / Flood Light", "MAP"),
    ("PRIME", "ENGINE_CTRL", "sw_prime", 104, -0.158, "Fuel Prime (high speed pump)", "FUEL PRIME"),
    ("BAT", "ELEC", "sw_bat", 100, -0.104, "Master BAT", "BAT"),
    ("GEN", "ELEC", "sw_gen", 101, -0.092, "Master GEN", "GEN"),
    ("AVMASTER", "ELEC", "sw_avionics", 102, -0.072, "Avionics Master", "AVIONIC MASTER"),
    ("FUELPUMP", "ENGINE_CTRL", "sw_fuelpump", 103, -0.050, "Fuel Pump (low speed)", "FUEL PUMP"),
]
for tid, dev, cmd, arg, u, hint, label in rockers:
    add(id=tid, kind="rocker", dev=dev, cmd=cmd, arg=arg, u=u, v=SW_V, hint=hint, label=label,
        size=(0.020 if tid == "NAV" else 0.011, 0.019), color="orange" if tid in ("BAT", "GEN") else "white")
add(id="INSTLT", kind="knob", dev="ELEC", cmd="inst_lt", arg=109, u=-0.249, v=SW_V, hint="Instrument / Panel Lights Dimmer",
    absolute=True, radius=0.0075, style="dimmer")
add(id="IGNITION", kind="key", dev="ENGINE_CTRL", cmd="ignition", arg=110, u=-0.201, v=SW_V + 0.001,
    hint="Ignition / Start (OFF-R-L-BOTH-START)", positions=5)
# flap selector: a handle sliding in a gated box (CRUISE top, T/O, LDG bottom); position lamps and flap pictogram on its right
FLAP_BOX = dict(u=0.028, v=-0.1515, w=0.048, h=0.041)
add(id="FLAPS", kind="switch3", dev="FLIGHT_CTRL", cmd="flap_switch", arg=111, u=0.032, v=-0.1515, hint="Flaps (left click: extend, right click: retract)",
    travel=0.0135)

# --- lamps: flap position, prime, annunciators ---
for i, (aid, arg, param, col, label) in enumerate([("FLAP_LT_CRUISE", 331, "DA20_FLAP_LT_CRUISE", "green", "CRUISE"),
                                                    ("FLAP_LT_TO", 332, "DA20_FLAP_LT_TO", "amber", "T/O"),
                                                    ("FLAP_LT_LDG", 333, "DA20_FLAP_LT_LDG", "amber", "LDG")]):
    add(id=aid, kind="lamp", arg=arg, param=param, color=col, u=0.073, v=-0.138 - i * 0.0105, d=0.0060, label=label)
add(id="ANN_PRIME", kind="lamp", arg=336, param="DA20_ANN_PRIME", color="amber", u=-0.139, v=SW_V, d=0.0065, label="PRIME")
# caution lights as on the DA20-C1: two red push-to-test caps in square black housings, each cap split down the middle
# with the legends written vertically: [GEN | CANOPY] and [START | EPU]
_ANN_V, _ANN_W, _ANN_H = 0.0745, 0.0086, 0.0275
ANNS = [("ANN_GEN", 334, "DA20_LAMP_GEN", "GEN", -0.1975, 1), ("ANN_CANOPY", 335, "DA20_LAMP_CANOPY", "CANOPY", -0.1889, 1),
        ("ANN_START", 338, "DA20_LAMP_START", "START", -0.1729, 2), ("ANN_EPU", 337, "DA20_LAMP_EPU", "EPU", -0.1643, 2)]
for aid, arg, param, label, u, hs in ANNS:
    add(id=aid, kind="light", arg=arg, param=param, color="amber" if aid == "ANN_EPU" else "red", u=u, v=_ANN_V, size=(_ANN_W, _ANN_H), label=label, housing=hs)
add(id="TRIM_IND", kind="trimbar", arg=330, param="DA20_TRIM_IND", pwr_arg=339, pwr_param="DA20_TRIM_IND_PWR", u=-0.216, v=0.074,
    size=(0.0040, 0.026))

# --- circuit breakers (black panel, right): functional ones by row, plus the rest of the real rows as dummies ---
CB_NAMES = ["GEN", "PFD", "ENG_INST", "FUEL_PUMP", "FLAPS", "TRIM", "STARTER", "AVIONICS",
            "COM_NAV", "XPDR", "AUDIO", "NAV_LT", "STROBE", "LAND_LT", "TAXI_LT", "INST_LT",
            # the rest of the reference panel (arguments 270 ...)
            "BATTERY", "GEN_CONTROL", "MASTER_CTRL", "COM1", "COM2", "AH", "TAS", "COOLING", "FUEL_PRESS", "EGT", "FUEL_QTY",
            "ADC", "AHRS"]


def cb_arg(name):
    i = CB_NAMES.index(name)
    return 120 + i if i < 16 else 270 + i - 16


# (group labels [(text, first, last column)], v of the breakers, u of the first breaker, pitch, [(CB name, None = dummy,
# "blank" = blanking plug; label; rating)])  NAV_LT and STROBE share the TAXI/MAP ACL and INST LT NAV LT breakers (elec.lua)
CB_ROWS = [
    ([("ENGINE", 0, 3)], 0.0110, 0.232, 0.0245,
     [("ENG_INST", "CHT|AMP", "2"), ("FUEL_PRESS", "FUEL PRESS|OIL PRESS", "2"), ("STARTER", "START", "5"), ("EGT", "EGT|OIL TEMP", "2")]),
    ([("AVIONICS", 0, 1)], -0.0175, 0.231, 0.0225, [("blank", "", ""), ("blank", "AUTOPILOT", "")]),
    ([("AVIONICS", 0, 1)], -0.0450, 0.231, 0.0225, [("TAS", "TAS", "3"), ("COOLING", "EQUIP|COOLING", "1")]),
    ([("AVIONICS", 0, 1)], -0.0725, 0.231, 0.0225, [("AVIONICS", "MASTER", "20"), ("MASTER_CTRL", "MASTER|CONTROL", "2")]),
    ([("AVIONICS", 0, 4), ("SYSTEM", 5, 6)], -0.1085, 0.232, 0.0272,
     [("AUDIO", "ICS", "5"), ("COM1", "COM 1", "10"), ("COM_NAV", "GPS/NAV|1", "7.5"), ("COM2", "COM 2", "10"), ("XPDR", "ATC", "5"),
      ("AH", "AH", "2"), ("blank", "PITOT", "")]),
    ([("ELECTRICAL", 0, 6)], -0.1405, 0.232, 0.0272,
     [("BATTERY", "BATTERY", "50"), ("GEN", "GEN", "50"), ("GEN_CONTROL", "GEN|CONTROL", "2"), ("blank", "TURN|&|SLIP", ""), ("PFD", "PFD", "7.5"),
      ("ADC", "ADC", "5"), ("AHRS", "AHRS", "5")]),
    ([("SYSTEM", 0, 3), ("LIGHTS", 4, 6)], -0.1725, 0.232, 0.0272,
     [("FLAPS", "FLAPS", "5"), ("TRIM", "TRIM", "3"), ("FUEL_QTY", "FUEL QTY", "2"), ("FUEL_PUMP", "FUEL|PUMP", "10"), ("LAND_LT", "LANDING", "5"),
      ("TAXI_LT", "TAXI/MAP|ACL", "7.5"), ("INST_LT", "INST LT|NAV LT", "5")]),
]
_dummy = 0
for r_i, (groups, v, u0, pitch, row) in enumerate(CB_ROWS):
    for j, (n, lab, amp) in enumerate(row):
        u = u0 + j * pitch
        if n == "blank":
            _dummy += 1
            add(id="CBD_%d" % _dummy, kind="cb_blank", u=u, v=v, label=lab, row=r_i)
        elif n:
            add(id="CB_" + n, kind="cb", dev="ELEC", cmd="cb_" + n.lower(), arg=cb_arg(n), u=u, v=v,
                hint="Circuit Breaker %s, %s A (left click: pull, right click: push in)" % (lab.replace("|", " "), amp), label=lab, amp=amp, row=r_i)
        else:
            _dummy += 1
            add(id="CBD_%d" % _dummy, kind="cb_dummy", u=u, v=v, label=lab, amp=amp, row=r_i)

# --- G500 (GDU 620), as in the Pilot's Guide 190-01102-02: PFD bezel keys HDG / CRS / ALT / V/S / BARO select what the
# PFD knob adjusts (pressing the knob syncs); MFD bezel keys RNG (up / down rocker), MENU, CLR, ENT; dual MFD knob (large:
# page group, small: page, push: cursor); five soft keys under each screen whose labels are drawn on the displays ---
# key positions and sizes measured on the reference photo (perspective-corrected, cm from the bezel centre)
_gu, _gv = G500["u"], G500["v"]
_g_l, _g_r = _gu - 0.1192, _gu + 0.1188
for i, (name, cmd) in enumerate([("HDG", "pfd_hdg"), ("CRS", "pfd_crs"), ("ALT", "pfd_alt"), ("V/S", "pfd_vs"), ("BARO", "pfd_baro")]):
    add(id="PFD_" + name.replace("/", ""), kind="button", dev="G500", cmd=cmd, arg=140 + i, u=_g_l, v=_gv - 0.0090 - i * 0.0122,
        hint="G500 PFD " + name + " key", label=name, size=(0.0090, 0.0048))
_kv = _gv - 0.0766
add(id="PFD_KNOB", kind="knob", dev="G500", cmd="pfd_knob", arg=145, u=_gu - 0.1066, v=_kv, hint="G500 PFD knob (turn)", radius=0.0068)
add(id="PFD_KNOB_PUSH", kind="button", dev="G500", cmd="pfd_knob_push", arg=146, u=_gu - 0.1066, v=_kv, w=0.010,
    hint="G500 PFD knob (push: sync)", size=(0.0055, 0.0055), cap=True)
_sk_v = _gv - 0.0745
for i, du in enumerate((-0.0924, -0.0746, -0.0574, -0.0401, -0.0227)):
    add(id="PFD_SK%d" % (i + 1), kind="button", dev="G500", cmd="pfd_sk%d" % (i + 1), arg=147 + i,
        u=_gu + du, v=_sk_v, hint="G500 PFD soft key %d" % (i + 1), size=(0.0097, 0.0068))
add(id="MFD_RNG_UP", kind="button", dev="G500", cmd="mfd_rng_up", arg=152, u=_g_r, v=_gv - 0.0068, hint="G500 RNG up (zoom out)",
    label="^", size=(0.0086, 0.0058), rocker="top")
add(id="MFD_RNG_DN", kind="button", dev="G500", cmd="mfd_rng_dn", arg=153, u=_g_r, v=_gv - 0.0196, hint="G500 RNG down (zoom in)",
    label="v", size=(0.0086, 0.0058), rocker="bottom")
for i, (name, cmd) in enumerate([("MENU", "mfd_menu"), ("CLR", "mfd_clr"), ("ENT", "mfd_ent")]):
    add(id="MFD_" + name, kind="button", dev="G500", cmd=cmd, arg=154 + i, u=_g_r, v=_gv - 0.0319 - i * 0.0122,
        hint="G500 " + name + " key", label=name, size=(0.0090, 0.0048))
add(id="MFD_KNOB", kind="knob", dev="G500", cmd="mfd_knob", arg=157, u=_gu + 0.1066, v=_kv, hint="G500 large MFD knob (page group / cursor field)",
    radius=0.0068)
add(id="MFD_KNOB_IN", kind="knob", dev="G500", cmd="mfd_knob_in", arg=165, u=_gu + 0.1066, v=_kv, w=0.010,
    hint="G500 small MFD knob (page / value)", radius=0.0042)
add(id="MFD_KNOB_PUSH", kind="button", dev="G500", cmd="mfd_knob_push", arg=158, u=_gu + 0.1066, v=_kv, w=0.018,
    hint="G500 small MFD knob push (cursor on / off)", size=(0.0035, 0.0035), cap=True)
for i, du in enumerate((0.0230, 0.0400, 0.0574, 0.0746, 0.0915)):
    add(id="MFD_SK%d" % (i + 1), kind="button", dev="G500", cmd="mfd_sk%d" % (i + 1), arg=159 + i,
        u=_gu + du, v=_sk_v, hint="G500 MFD soft key %d" % (i + 1), size=(0.0097, 0.0068))

# --- standby instruments, tachometer, compass (top row) ---
add(id="TACH", kind="gauge", face="tach", u=-0.115, v=0.101, d=0.057, style="vdo",
    needles=[dict(arg=300, param="DA20_RPM_IND", inp=[0, 3500], out=[0, 1], span=270, start=-135, length=0.021)])
add(id="STBY_ASI", kind="gauge", face="stby_asi", u=-0.033, v=0.101, d=0.077, style="std",
    needles=[dict(arg=310, param="DA20_STBY_ASI", inp=[0, 40, 200], out=[0, 0.0889, 0.9], span=360, length=0.030)])
add(id="STBY_ALT", kind="gauge", face="stby_alt", u=0.051, v=0.101, d=0.077, style="std",
    needles=[dict(arg=311, param="DA20_STBY_ALT_100", inp=[0, 1], out=[0, 1], span=360, length=0.029, cyclic=True),
             dict(arg=312, param="DA20_STBY_ALT_1000", inp=[0, 1], out=[0, 1], span=360, length=0.020, width=2.0, cyclic=True),
             dict(arg=313, param="DA20_STBY_ALT_10000", inp=[0, 1], out=[0, 1], span=360, length=0.012, width=1.2, cyclic=True)])
add(id="STBY_BARO", kind="knob", dev="STBY", cmd="stby_baro", arg=164, u=0.051 - 0.0315, v=0.101 - 0.0325, w=0.003,
    hint="Standby Altimeter Baro Set", radius=0.0050)
add(id="COMPASS", kind="compass", arg=320, param="DA20_COMPASS", u=0.131, v=0.126)

# --- avionics stack ---
for bid in ("GMA340", "GNS430", "SL40", "GTX330", "HOBBS"):
    b = BOXES[bid]
    add(id=bid, kind="bezel", face=bid.lower(), u=b["u"], v=b["v"], wh=(b["w"], b["h"]))


def unit_key(bid, dev, x, y, size, label, eid=None, cmd=None, arg=None, hint=None, **kw):
    u, v = unit_uv(bid, x, y)
    if cmd:
        add(id=eid, kind="button", dev=dev, cmd=cmd, arg=arg, u=u, v=v, size=size, label=label, hint=hint, **kw)
    else:
        add(id=eid or "%s_%s_%d" % (bid, label.replace(" ", "").replace("/", "").replace("<->", "FLIP") or "KEY", len(E)),
            kind="button_dummy", dev=dev, u=u, v=v, size=size, label=label, **kw)


def unit_knob(bid, dev, x, y, r, eid, cmd=None, arg=None, hint=None, **kw):
    u, v = unit_uv(bid, x, y)
    if cmd:
        add(id=eid, kind="knob", dev=dev, cmd=cmd, arg=arg, u=u, v=v, radius=r, hint=hint, **kw)
    else:
        add(id=eid, kind="knob_static", dev=dev, u=u, v=v, radius=r, **kw)


# --- GMA 340 audio panel: momentary keys, green selection LEDs in the keys (lamp test with TEST) ---
K = (0.0105, 0.0072)
KW = (0.0115, 0.0045)
G = ("GMA340", "AUDIO_PANEL")
def gma(x, y, size, label, name, arg, hint):
    unit_key(*G, x, y, size, label, "GMA_" + name.upper(), "gma_" + name, arg, "Audio panel " + hint)
gma(207, 480, K, "MKR|MUTE", "mkr", 192, "MKR / MUTE (marker beacon audio)")
gma(300, 485, K, "COM1", "com1", 190, "COM1 receive")
gma(385, 485, K, "COM2", "com2", 179, "COM2 receive")
gma(470, 485, K, "COM3", "com3", 180, "COM3 receive")
gma(588, 485, K, "NAV1", "nav1", 191, "NAV1 audio")
gma(672, 485, K, "NAV2", "nav2", 181, "NAV2 audio")
gma(757, 485, K, "DME", "dme", 182, "DME audio")
gma(840, 485, K, "ADF", "adf", 183, "ADF audio")
gma(300, 578, K, "COM1|MIC", "com1mic", 184, "COM1 MIC (transmit on COM1)")
gma(385, 578, K, "COM2|MIC", "com2mic", 185, "COM2 MIC (transmit on COM2)")
gma(470, 578, K, "COM3|MIC", "com3mic", 186, "COM3 MIC")
gma(590, 572, (0.0100, 0.0095), "COM|1/2", "com12", 187, "COM 1/2 (split: left seat COM1, right seat COM2)")
gma(695, 532, KW, "", "spkr", 193, "SPKR (cabin speaker)")
gma(695, 595, KW, "", "pa", 188, "PA")
gma(795, 532, KW, "", "pilot", 189, "PILOT (ICS isolation)")
gma(795, 595, KW, "", "crew", 194, "CREW (ICS isolation)")
gma(965, 467, (0.0095, 0.0060), "TEST", "test", 208, "TEST (annunciator test)")
gma(218, 612, (0.0090, 0.0050), "SENS", "sens", 209, "SENS (marker sensitivity HI / LO)")
unit_knob(*G, 92, 572, 0.0055, "GMA_VOL", "gma_vol", 266, "Audio panel OFF (fully left) / ON, intercom volume", absolute=True)
unit_knob(*G, 990, 545, 0.0055, "GMA_COPILOT")


def led(bid, dev, x, y, size, name, arg, color="green", on_key=True):
    """an indicator light: a small emissive quad, shown while parameter DA20_LED_<name> is 1. on_key: it sits on (and
    moves with) the purchased key under it, otherwise on the faceplate"""
    u, v = unit_uv(bid, x, y)
    add(id="LED_" + name, kind="led", dev=dev, u=u, v=v, size=size, arg=arg, param="DA20_LED_" + name, color=color, on_key=on_key)


LS = (0.0045, 0.0010)                 # LED bar at the top of a key
LW = (0.0040, 0.0011)                 # LED bar at the left of a wide key
for x, y, n, a in ((300, 466, "COM1", 210), (385, 466, "COM2", 211), (470, 466, "COM3", 212), (588, 466, "NAV1", 213),
                   (672, 466, "NAV2", 214), (757, 466, "DME", 215), (840, 466, "ADF", 216), (300, 560, "COM1MIC", 217),
                   (385, 560, "COM2MIC", 218), (470, 560, "COM3MIC", 219), (588, 556, "COM12", 263)):
    led("GMA340", "AUDIO_PANEL", x, y, LS, n, a)
for x, y, n, a in ((663, 532, "SPKR", 220), (663, 595, "PA", 221), (763, 532, "PILOT", 222), (763, 595, "CREW", 223)):
    led("GMA340", "AUDIO_PANEL", x, y, LW, n, a)
led("GMA340", "AUDIO_PANEL", 207, 461, LS, "MKR", 262)          # marker audio on
led("GMA340", "AUDIO_PANEL", 186, 548, (0.0030, 0.0013), "HI", 224, on_key=False)
led("GMA340", "AUDIO_PANEL", 186, 576, (0.0030, 0.0013), "LO", 225, on_key=False)
# marker beacon lamps A (white), O (blue), M (amber) at the top left of the faceplate
led("GMA340", "AUDIO_PANEL", 45, 503, (0.0040, 0.0050), "MKR_A", 226, "white", on_key=False)
led("GMA340", "AUDIO_PANEL", 95, 503, (0.0040, 0.0050), "MKR_O", 227, "blue", on_key=False)
led("GMA340", "AUDIO_PANEL", 140, 503, (0.0040, 0.0050), "MKR_M", 228, "amber", on_key=False)

# --- GNS 430W ---
N = ("GNS430", "GNS430")
unit_knob(*N, 125, 745, 0.0036, "GNS_COMPWR", "gns_compwr", 170, "GNS 430W COM power / volume (push: squelch)", absolute=True)
unit_knob(*N, 125, 850, 0.0036, "GNS_VLOCVOL", "gns_vlocvol", 246, "GNS 430W VLOC volume (push: ident)", absolute=True)
unit_key(*N, 230, 778, (0.0055, 0.0125), "C", "GNS_COMFLIP", "gns_comflip", 172, "GNS 430W COM flip-flop (hold: 121.5)")
unit_key(*N, 230, 885, (0.0055, 0.0125), "V", "GNS_NAVFLIP", "gns_navflip", 173, "GNS 430W VLOC flip-flop")
unit_knob(*N, 140, 1010, 0.0085, "GNS_KNOB_OUT", "gns_knob_out", 174, "GNS 430W large knob (MHz)")
unit_knob(*N, 140, 1010, 0.0050, "GNS_KNOB_IN", "gns_knob_in", 175, "GNS 430W small knob (turn: kHz, click: COM / VLOC, hold: COM presets)", w=0.010)
_ku, _kv = unit_uv("GNS430", 140, 1010)
add(id="GNS_KNOB_PUSH", kind="button", dev="GNS430", cmd="gns_knob_push", arg=176, u=_ku, v=_kv, w=0.018,
    hint="GNS 430W small knob push (COM/VLOC tune)", size=(0.004, 0.004), cap=True)
unit_key(*N, 340, 1045, (0.0130, 0.0055), "CDI", "GNS_CDI", "gns_cdi", 177, "GNS 430W CDI (GPS/VLOC)")
for x, lab, a in ((452, "OBS", 247), (565, "MSG", 248), (678, "FPL", 249), (790, "PROC", 250)):
    unit_key(*N, x, 1045, (0.0130, 0.0055), lab, "GNS_" + lab, "gns_" + lab.lower(), a, "GNS 430W " + lab)
unit_key(*N, 895, 762, (0.0105, 0.0065), "D->", "GNS_DIRECT", "gns_direct", 178, "GNS 430W Direct-To")
unit_key(*N, 893, 700, (0.0105, 0.0065), "RNG-", "GNS_RNG_OUT", "gns_rng_out", 251, "GNS 430W RNG (zoom out)")
unit_key(*N, 977, 700, (0.0105, 0.0065), "RNG+", "GNS_RNG_IN", "gns_rng_in", 252, "GNS 430W RNG (zoom in)")
unit_key(*N, 980, 760, (0.0105, 0.0065), "MENU", "GNS_MENU", "gns_menu", 253, "GNS 430W MENU")
unit_key(*N, 895, 825, (0.0105, 0.0065), "CLR", "GNS_CLR", "gns_clr", 254, "GNS 430W CLR (hold: Default NAV page)")
unit_key(*N, 980, 825, (0.0105, 0.0065), "ENT", "GNS_ENT", "gns_ent", 255, "GNS 430W ENT")
unit_knob(*N, 985, 975, 0.0085, "GNS_GPS_OUT", "gns_gps_out", 256, "GNS 430W GPS large knob (page group / cursor)")
unit_knob(*N, 985, 975, 0.0050, "GNS_GPS_IN", "gns_gps_in", 257, "GNS 430W GPS small knob (turn: page / data, click: CRSR)", w=0.010)
_gu, _gv = unit_uv("GNS430", 985, 975)
add(id="GNS_GPS_PUSH", kind="button", dev="GNS430", cmd="gns_crsr", arg=258, u=_gu, v=_gv, w=0.018,
    hint="GNS 430W GPS small knob push (CRSR)", size=(0.004, 0.004), cap=True)

# --- SL40 (COM 2): display across the top, keys along the bottom ---
S = ("SL40", "SL40")
unit_knob(*S, 118, 1250, 0.0050, "SL40_VOL", "sl40_vol", 229, "SL40 power / volume (click: pull for squelch off)", absolute=True)
unit_key(*S, 255, 1262, (0.0160, 0.0065), "<->", "SL40_FLIP", "sl40_flip", 230, "SL40 flip-flop (active / standby)")
for x, lab, a, h in ((357, "EC", 231, "EC (121.50 to standby, monitor on)"), (425, "MON", 232, "MON (listen to standby; hold 3 s: system functions)"),
                     (492, "RCL", 233, "RCL (recall: last used, memory, weather)"), (560, "MEM", 234, "MEM (store standby; in the MEM list: edit, hold 2 s: name)")):
    unit_key(*S, x, 1255, (0.0090, 0.0075), lab, "SL40_" + lab, "sl40_" + lab.lower(), a, "SL40 " + h)
led("SL40", "SL40", 425, 1226, (0.0024, 0.0012), "SL40_MON", 237, "orange", on_key=False)
led("SL40", "SL40", 492, 1226, (0.0024, 0.0012), "SL40_RCL", 238, "orange", on_key=False)
led("SL40", "SL40", 330, 1200, (0.0024, 0.0012), "SL40_TX", 264, "orange", on_key=False)         # lit while transmitting (beside TX)
for x in (680, 745, 810, 875):
    unit_key(*S, x, 1228, (0.0090, 0.0072), "")
unit_knob(*S, 982, 1212, 0.0075, "SL40_FREQ_OUT", "sl40_knob_out", 235, "SL40 large knob (MHz / list)")
unit_knob(*S, 982, 1212, 0.0045, "SL40_FREQ_IN", "sl40_knob_in", 236, "SL40 small knob (kHz / entry)", w=0.010)

# --- GTX 330 transponder ---
X = ("GTX330", "XPDR")
for i, x in enumerate((128, 218, 308, 398, 487, 593, 680, 768)):
    unit_key(*X, x, 1528, (0.0105, 0.0065), str(i), "XPDR_%d" % i, "xpdr_%d" % i, 195 + i, "Transponder %d" % i)
for x, y, lab, a in ((918, 1495, "8", 244), (1000, 1495, "9", 245)):
    unit_key(*X, x, y, (0.0105, 0.0065), lab, "XPDR_" + lab, "xpdr_" + lab, a, "Transponder " + lab)
for i, (n, cmd, x, y) in enumerate([("IDENT", "xpdr_ident", 122, 1395), ("OFF", "xpdr_off", 283, 1445), ("STBY", "xpdr_stby", 190, 1445),
                                     ("ON", "xpdr_on", 233, 1367), ("ALT", "xpdr_alt", 237, 1420)]):
    unit_key(*X, x, y, (0.0105 if n == "IDENT" else 0.0085, 0.0060), n, "XPDR_" + n, cmd, 203 + i, "Transponder " + n)
for x, y, lab, nm, a in ((125, 1462, "VFR", "vfr", 239), (915, 1345, "FUNC", "func", 240), (995, 1340, "CRSR", "crsr", 241),
                         (915, 1410, "START|STOP", "startstop", 242), (995, 1405, "CLR", "clr", 243)):
    unit_key(*X, x, y, (0.0105, 0.0070), lab, "XPDR_" + nm.upper(), "xpdr_" + nm, a, "Transponder " + lab.replace("|", "/"))

# --- engine instruments: 2 x 4 grid of 2 in VDO-style gauges right of the stack ---
# VDO engine instruments as on the DA20-C1 panel: EGT and CHT pivot in the centre; fuel pressure, fuel quantity, oil
# temperature / pressure, volts and amps are "edgewise" dials - the needle pivots low on the face and swings across a
# short arc at the top (pivot = fraction of the dial radius below the centre)
def gauge(gid, face, col, row, arg, param, inp, span, start, pivot=0.0):
    r = 0.025
    L = 0.019 if pivot == 0 else r * (0.62 + pivot) + 0.0035
    add(id=gid, kind="gauge", face=face, u=0.131 + col * 0.056, v=0.027 - row * 0.0585, d=0.050, style="vdo", pivot_frac=pivot,
        needles=[dict(arg=arg, param=param, inp=inp, out=[0, 1], span=span, start=start, length=L, pivot=(0.0, -pivot * r))])
EDGE_PIV = 0.52
gauge("EGT", "egt", 0, 0, 304, "DA20_EGT_F", [250, 1650], 266, -133)
gauge("CHT", "cht", 1, 0, 303, "DA20_CHT_F", [100, 600], 124, -62)
gauge("FUELP", "fuelp", 0, 1, 306, "DA20_FUEL_P_PSI", [0, 20], 84, -38, EDGE_PIV)
gauge("FUELQTY", "fuelqty", 1, 1, 305, "DA20_FUEL_QTY_GAL", [0, 24], 70, -35, EDGE_PIV)
gauge("OILT", "oilt", 0, 2, 301, "DA20_OIL_T_F", [50, 260], 78, -40, EDGE_PIV)
gauge("OILP", "oilp", 1, 2, 302, "DA20_OIL_P_PSI", [0, 120], 74, -34, EDGE_PIV)
gauge("VOLTS", "volts", 0, 3, 307, "DA20_BUS_V", [8, 16], 66, -33, EDGE_PIV)
gauge("AMPS", "amps", 1, 3, 308, "DA20_AMPS", [-60, 60], 66, -33, EDGE_PIV)
# left side (photo): audio MUTE switch and light above the vent, Hobbs meter under it, 14 V accessory socket at the strip
add(id="MUTE", kind="mute", u=-0.361, v=0.0365)
add(id="SOCKET", kind="socket", u=-0.375, v=-0.1155, d=0.020)

# --- centre console (between the seats, aircraft axes) ---
# upper face: cabin heat / air distribution / alternate air sliders; lower part: throttle quadrant
# Layout after DA20-C1 console photos: the steep upper face carries cabin HEAT, air distribution and the PARKING BRAKE
# (chrome knobs in slots); the long lower face is the quadrant with ALTERNATE AIR, POWER (throttle) and MIXTURE levers
# moving fore and aft in slots, and the friction knob on the left side wall.
CONSOLE = dict(x_front=0.715, x_rear=0.28, half_w=0.072, y_front_top=0.062, y_knee=-0.020, x_knee=0.600, y_rear_top=-0.078)
_lo_mid = lambda f: (0.600 + (0.28 - 0.600) * f, -0.020 + (-0.078 + 0.020) * f)
add(id="CABIN_HEAT", kind="slider", dev="FLIGHT_CTRL", cmd="cabin_heat", arg=116, pos=(0.691, 0.045, -0.030), travel=0.060,
    hint="Cabin Heat (OFF / ON)", knob="chrome", noparam=True, clickable="lever")
add(id="DEFROST", kind="slider", dev="FLIGHT_CTRL", cmd="defrost", arg=117, pos=(0.691, 0.045, 0.0), travel=0.060,
    hint="Air Distribution (DEFROST / FLOOR)", knob="chrome", noparam=True, clickable="lever")
add(id="PARK_BRAKE", kind="slider", dev="FLIGHT_CTRL", cmd="park_brake", arg=113, pos=(0.691, 0.045, 0.031), travel=0.060,
    hint="Parking Brake (pull = set)", knob="brake", clickable="toggle")
add(id="ALT_AIR", kind="lever", dev="ENGINE_CTRL", cmd="alt_air", arg=115, param="DA20_ALT_AIR", pos=_lo_mid(0.42) + (-0.040,),
    hint="Alternate Air (OFF / ON)", knob="altair", swing=(18, -18), clickable="toggle", noparam=True, speed=4)
add(id="THROTTLE", kind="lever", dev="ENGINE_CTRL", cmd="throttle_click", arg=345, param="DA20_THROTTLE_POS", pos=_lo_mid(0.42) + (-0.010,),
    hint="Throttle", knob="power", swing=(-27, 27), click_arg=347)      # the lever itself follows the flight model (gauge)
add(id="MIXTURE", kind="lever", dev="ENGINE_CTRL", cmd="mixture_click", arg=346, param="DA20_MIXTURE", pos=_lo_mid(0.42) + (0.030,),
    hint="Mixture (full forward = full rich, aft = idle cut-off)", knob="red", swing=(-27, 27), noparam=True)

# --- seats (aircraft x, y side profile from the front lip over the cushion and up the backrest), 4-point harness ---
SEAT = dict(
    zc=0.278,
    # (x, y, half width, bolster height) along the seat, front lip -> cushion -> crease -> backrest top
    path=[(0.535, -0.275, 0.200, 0.0), (0.545, -0.170, 0.200, 0.0), (0.515, -0.118, 0.200, 0.012), (0.42, -0.120, 0.200, 0.020),
          (0.28, -0.135, 0.200, 0.026), (0.12, -0.158, 0.198, 0.030), (0.00, -0.175, 0.196, 0.030), (-0.075, -0.160, 0.194, 0.024),
          (-0.125, -0.060, 0.192, 0.030), (-0.190, 0.075, 0.190, 0.034), (-0.255, 0.210, 0.186, 0.032), (-0.315, 0.340, 0.180, 0.026),
          (-0.360, 0.445, 0.172, 0.014), (-0.385, 0.505, 0.165, 0.0)],
    pad=0.048,                 # cushion thickness above the shell line
    seams=[0.115, 0.27, 0.40, 0.64, 0.76, 0.875],   # horizontal seams (fraction of the profile length)
    crease=0.509,              # cushion / backrest crease (fraction)
    panel=0.58,                # centre panel half width (fraction of the half width); bolsters outside it
    stick=(0.40, 0.065),       # stick well in the cushion: x and radius
)
add(id="FUEL_VALVE", kind="lever2", dev="ENGINE_CTRL", cmd="fuel_valve", arg=114, pos=(0.68, 0.010, 0.070),
    hint="Fuel Shutoff Valve (pull = OFF)", motion="pull_side", side=1)
add(id="TRIM_SW", kind="rocker_mom", dev="FLIGHT_CTRL", cmd="trim", arg=112, pos=(0.0, 0.0, 0.0), on_stick=-1,
    hint="Electric Pitch Trim (fwd = nose down)")
add(id="CANOPY_HANDLE", kind="lever2", dev="FLIGHT_CTRL", cmd="canopy", arg=118, pos=(0.12, 0.13, -0.53), hint="Canopy: unlock & open / close & lock",
    motion="rotate")

# the engine instruments follow the reference dials (blender/n227_layout.py): argument 0 = needle at rest without power, 1 = end stop
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "blender"))
import n227_layout as _L
for _e in E:
    if _e["id"] in _L.DIALS:
        _d = _L.DIALS[_e["id"]]
        _n = _e["needles"][0]
        _n["inp"] = [_d["off"]] + [v for v, _a in _d["cal"]]
        _n["out"] = [0] + [round((_a - _L.DIAL_OFF) / (_L.DIAL_END - _L.DIAL_OFF), 5) for _v, _a in _d["cal"]]

# --- ELT in the baggage area behind the right seat (built by blender/n227_cockpit.py): ARM - OFF - ON toggle, red light ---
add(id="ELT_SWITCH", kind="elt_switch", dev="ELT", cmd="elt_switch", arg=260, u=0.0, v=0.0, hint="ELT: ARM / OFF / ON")
add(id="STBY_CAGE", kind="button_n227", dev="STBY", cmd="stby_cage", arg=318, u=0.0, v=0.0, hint="Standby horizon: PULL TO CAGE (hold)")
# (the symbol adjuster at the bottom centre: the argument of the click element moves nothing, the symbol itself is argument 265)
add(id="STBY_SYMBOL", kind="knob_n227", dev="STBY", cmd="stby_symbol", arg=267, u=0.0, v=0.0, hint="Standby horizon: aircraft symbol up / down (mouse wheel)")
# warning light units: press the front to test the lamps
add(id="ANN_L", kind="button_n227", dev="ELEC", cmd="ann_test_l", arg=319, u=0.0, v=0.0, hint="Warning lights GEN / CANOPY (press to test)")
add(id="ANN_R", kind="button_n227", dev="ELEC", cmd="ann_test_r", arg=321, u=0.0, v=0.0, hint="Warning lights START / EPU (press to test)")
add(id="LED_ELT", kind="led_elt", dev="ELT", u=0.0, v=0.0, arg=261, param="DA20_LED_ELT")

# --- N227 panel (reference aircraft): traffic MUTE switch left of the G500 (built by blender/n227_cockpit.py; no function) ---
add(id="TFC_MUTE", kind="button_n227", dev="ELEC", cmd="tfc_mute", arg=168, u=0.0, v=0.0, hint="Traffic Alert MUTE")
LATE_CMDS = ["tfc_mute", "mixture_stop", "tfc_slot", "tfc_dx", "tfc_dz", "tfc_dy", "tfc_vx", "tfc_vz", "tfc_vy", "tfc_count",
             "gma_com2", "gma_com3", "gma_nav2", "gma_dme", "gma_adf", "gma_com1mic", "gma_com2mic", "gma_com3mic", "gma_com12",
             "gma_pa", "gma_pilot", "gma_crew", "gma_test", "gma_sens",
             "sl40_vol", "sl40_flip", "sl40_ec", "sl40_mon", "sl40_rcl", "sl40_mem", "sl40_knob_out", "sl40_knob_in",
             "xpdr_vfr", "xpdr_func", "xpdr_crsr", "xpdr_startstop", "xpdr_clr", "xpdr_8", "xpdr_9",
             "gns_vlocvol", "gns_obs", "gns_msg", "gns_fpl", "gns_proc", "gns_rng_out", "gns_rng_in", "gns_menu", "gns_clr",
             "gns_ent", "gns_gps_out", "gns_gps_in", "gns_crsr", "elt_switch", "com_ptt",
             "elt_arm", "elt_off", "elt_on",
             "cb_battery", "cb_gen_control", "cb_master_ctrl", "cb_com1", "cb_com2", "cb_ah", "cb_tas", "cb_cooling", "cb_fuel_press",
             "cb_egt", "cb_fuel_qty", "cb_adc", "cb_ahrs", "map_toggle", "inst_lt_inc", "inst_lt_dec",
             "stby_cage", "training_fail", "ann_test_l", "ann_test_r", "crew_take", "g500_brt_up", "g500_brt_dn", "g500_brt_auto", "auto_start", "auto_stop", "gns_fpl_mirror", "g500_alt_set",
             "gns_com_push", "gns_vloc_push", "gma_vol", "gma_swap", "sl40_squelch", "stby_symbol"]
# keys without a clickable spot: PITOT has no switch on the reference panel (COM3 and COM3 MIC of the GMA 340 can be pressed, but do
# nothing: this aircraft has two COM radios)
NO_CLICK = {"PITOT", "GNS_KNOB_PUSH", "GNS_GPS_PUSH"}
# small knobs that are also push buttons: one clickable spot, mouse wheel (or drag) turns, a click pushes
PUSH_OF = {"GNS_KNOB_IN": "GNS_KNOB_PUSH", "GNS_GPS_IN": "GNS_GPS_PUSH"}
# volume knobs that are pushed too: command and an argument of their own for the push (nothing in the model moves with it)
VOL_PUSH = {"GNS_COMPWR": ("gns_com_push", 349), "GNS_VLOCVOL": ("gns_vloc_push", 351), "SL40_VOL": ("sl40_squelch", 352)}
# (tfc_*: traffic data sent by tools/traffic_feed/DA20_traffic_export.lua, which is not in the mod, from DCS's export interface to the G500)          # numbered after every older command, so saved key bindings keep their numbers

# --- primary controls (animation only) ---
ANIM_ONLY = dict(stick_pitch=340, stick_roll=341, pedals=342, brake_l=343, brake_r=344, canopy=119, panel_light=360,
                 map_light=285, flood_light=286, led_dim=287)

# ------------------------------------------------------------------ helpers for code generation
def commands():
    seen, out = set(), []
    for e in E:
        c = e.get("cmd")
        if c and c not in seen and c not in LATE_CMDS:
            seen.add(c); out.append(c)
    extra = ["ignition_start", "ignition_cycle", "mixture_axis", "mixture_inc", "mixture_dec", "mixture_rich", "mixture_cutoff",
             "flaps_up", "flaps_down", "trim_up", "trim_down", "trim_stop", "throttle_axis_fine",
             "canopy_toggle", "park_brake_toggle", "fuel_valve_toggle", "bat_toggle", "gen_toggle", "master_toggle", "avionics_toggle",
             "fuelpump_toggle", "prime_toggle", "nav_toggle", "strobe_toggle", "land_toggle", "taxi_toggle",
             "baro_inc", "baro_dec", "hdg_inc", "hdg_dec", "hdg_sync", "alt_inc", "alt_dec", "mfd_rng_in", "mfd_rng_out",
             "ign_off", "ign_both", "stby_pwr"]
    for c in extra + LATE_CMDS:
        if c not in seen:
            seen.add(c); out.append(c)
    return out


def lua_clickables():
    L = ['-- GENERATED by tools/cockpit_spec.py - edit the spec, not this file',
         'dofile(LockOn_Options.script_path.."clickable_defs.lua")',
         'dofile(LockOn_Options.script_path.."devices.lua")',
         'dofile(LockOn_Options.script_path.."command_defs.lua")',
         '',
         '-- the cockpit Lua environment has no global _() translation function',
         'local _ok, _i18n = pcall(require, "i_18n")',
         '_ = (_ok and type(_i18n) == "table" and _i18n.translate) or function(s) return s end',
         '', 'elements = {}', '']
    for e in E:
        k = e["kind"]
        if "cmd" not in e or e["id"] in NO_CLICK:
            continue
        pnt = '"PNT_%s"' % e["id"]
        dev = "devices.%s" % e["dev"]
        cmd = "device_commands.%s" % e["cmd"]
        hint = e.get("hint", e["id"]).replace('"', "'")
        a = e["arg"]
        if k == "rocker":
            L.append('elements[%s] = da20_rocker_lmb(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
        elif k == "toggle":
            L.append('elements[%s] = da20_toggle(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
        elif k == "slider":
            fn = "da20_lever" if e.get("clickable") == "lever" else "da20_toggle"
            L.append('elements[%s] = %s(_("%s"), %s, %s, %d)' % (pnt, fn, hint, dev, cmd, a))
        elif k == "cb":
            L.append('elements[%s] = da20_breaker(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
        elif k == "switch3":
            L.append('elements[%s] = da20_flaps(_("%s"), %s, %s, %d, 3, 0.5)' % (pnt, hint, dev, cmd, a))
        elif k == "elt_switch":
            L.append('elements[%s] = da20_flaps(_("%s"), %s, %s, %d, 3, 0.5)' % (pnt, hint, dev, cmd, a))
        elif k == "key":
            L.append('elements[%s] = da20_multipos(_("%s"), %s, %s, %d, 5, 0.25, 3)' % (pnt, hint, dev, cmd, a))
        elif k == "rocker_mom":
            L.append('elements[%s] = da20_rocker(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
        elif k in ("button", "button_n227"):
            if e.get("latching"):
                L.append('elements[%s] = da20_toggle(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
            else:
                L.append('elements[%s] = da20_button(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
        elif k == "knob_n227":
            L.append('elements[%s] = da20_knob_rel(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
        elif k == "knob" and e["id"] in PUSH_OF:
            pu = next(q for q in E if q["id"] == PUSH_OF[e["id"]])
            L.append('elements[%s] = da20_knob_push(_("%s"), %s, device_commands.%s, %s, %d, %d)' % (pnt, hint, dev, pu["cmd"], cmd, pu["arg"], a))
        elif k == "knob":
            if e["id"] in VOL_PUSH:
                L.append('elements[%s] = da20_knob_abs_push(_("%s"), %s, device_commands.%s, %s, %d, %d)' % (pnt, hint, dev, VOL_PUSH[e["id"]][0], cmd, VOL_PUSH[e["id"]][1], a))
            elif e.get("absolute"):
                L.append('elements[%s] = da20_knob_abs(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
            else:
                L.append('elements[%s] = da20_knob_rel(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
        elif k == "lever":
            # one argument, one owner: a lever drawn by its click element has no gauge (noparam); one drawn by a gauge
            # (throttle) gives its click element a spare argument (click_arg)
            fn = "da20_toggle" if e.get("clickable") == "toggle" else "da20_lever"
            L.append('elements[%s] = %s(_("%s"), %s, %s, %d%s)' % (pnt, fn, hint, dev, cmd, e.get("click_arg", a),
                                                                  ", %g" % e["speed"] if "speed" in e else ""))
        elif k == "lever2":
            L.append('elements[%s] = da20_toggle(_("%s"), %s, %s, %d)' % (pnt, hint, dev, cmd, a))
    return "\n".join(L) + "\n"


def lua_gauges():
    L = ['-- GENERATED by tools/cockpit_spec.py - arguments driven directly from cockpit parameters',
         'local function pgauge(name, arg, param, input, output)',
         '    local g = CreateGauge("parameter")',
         '    g.arg_number = arg',
         '    g.input = input',
         '    g.output = output',
         '    g.parameter_name = param',
         '    _G["gauge_" .. name] = g',
         'end', '']
    for e in E:
        if e["kind"] == "gauge":
            for i, n in enumerate(e.get("needles", [])):
                L.append('pgauge("%s_%d", %d, "%s", {%s}, {%s})' % (e["id"], i, n["arg"], n["param"],
                                                                     ", ".join(str(x) for x in n["inp"]), ", ".join(str(x) for x in n["out"])))
            if "att" in e:
                at = e["att"]
                L.append('pgauge("STBY_ATT_P", %d, "DA20_STBY_ATT_PITCH", {-0.5236, 0.5236}, {-1, 1})' % at["pitch_arg"])
                L.append('pgauge("STBY_ATT_R", %d, "DA20_STBY_ATT_ROLL", {-3.1416, 3.1416}, {-1, 1})' % at["roll_arg"])
                L.append('pgauge("STBY_ATT_F", %d, "DA20_STBY_ATT_FLAG", {0, 1}, {0, 1})' % at["flag_arg"])
        elif e["kind"] in ("light", "lamp", "led", "led_elt"):
            L.append('pgauge("%s", %d, "%s", {0, 1}, {0, 1})' % (e["id"], e["arg"], e["param"]))
        elif e["kind"] == "trimbar":
            # -1.2 (no power) maps to arg -1, where no LED is lit; -1 .. +1 = the trim positions
            L.append('pgauge("TRIM_IND", %d, "%s", {-1.2, 1}, {-1, 1})' % (e["arg"], e["param"]))
            L.append('pgauge("TRIM_IND_PWR", %d, "%s", {0, 1}, {0, 1})' % (e["pwr_arg"], e["pwr_param"]))
        elif e["kind"] == "compass":
            L.append('pgauge("COMPASS", %d, "%s", {0, 360}, {0, 1})' % (e["arg"], e["param"]))
        elif e["kind"] == "lever" and not e.get("noparam"):
            L.append('pgauge("%s", %d, "%s", {0, 1}, {0, 1})' % (e["id"], e["arg"], e["param"]))
    for k in range(5):
        L.append('pgauge("HOBBS_W%d", %d, "DA20_HOBBS_W%d", {0, 1}, {0, 1})' % (k + 1, 324 + k, k + 1))
    for k in range(6):
        L.append('pgauge("TACH_W%d", %d, "DA20_TACH_W%d", {0, 1}, {0, 1})' % (k + 1, 353 + k, k + 1))
    L.append('pgauge("HOBBS_RUN", 269, "DA20_HOBBS_RUN", {0, 1}, {0, 1})')
    L.append('pgauge("CANOPY_GONE", 323, "DA20_CANOPY_GONE", {0, 1}, {0, 1})')
    L.append('pgauge("STBY_SYMBOL_POS", 265, "DA20_STBY_SYMBOL", {-4, 4}, {-1, 1})')
    L.append('pgauge("STBY_BARO_SCALE", 322, "DA20_STBY_BARO_INHG", {27.9, 31.4}, {0, 1})')
    L.append('pgauge("STICK_P", %d, "DA20_STICK_PITCH", {-1, 1}, {-1, 1})' % ANIM_ONLY["stick_pitch"])
    L.append('pgauge("STICK_R", %d, "DA20_STICK_ROLL", {-1, 1}, {-1, 1})' % ANIM_ONLY["stick_roll"])
    L.append('pgauge("PEDALS", %d, "DA20_PEDALS", {-1, 1}, {-1, 1})' % ANIM_ONLY["pedals"])
    L.append('pgauge("BRAKE_L", %d, "DA20_BRAKE_L", {0, 1}, {0, 1})' % ANIM_ONLY["brake_l"])
    L.append('pgauge("BRAKE_R", %d, "DA20_BRAKE_R", {0, 1}, {0, 1})' % ANIM_ONLY["brake_r"])
    L.append('pgauge("CANOPY", %d, "DA20_CANOPY", {0, 1}, {0, 1})' % ANIM_ONLY["canopy"])
    L.append('pgauge("PANEL_LIGHT", %d, "DA20_PANEL_LIGHT", {0, 1}, {0, 1})' % ANIM_ONLY["panel_light"])
    L.append('pgauge("FLOOD_LIGHT", %d, "DA20_FLOOD_LIGHT", {0, 1}, {0, 1})' % ANIM_ONLY["flood_light"])
    L.append('pgauge("MAP_LIGHT", %d, "DA20_MAP_LIGHT", {0, 1}, {0, 1})' % ANIM_ONLY["map_light"])
    L.append('pgauge("LED_DIM", %d, "DA20_LED_DIM", {0, 1}, {0, 1})' % ANIM_ONLY["led_dim"])
    return "\n".join(L) + "\n"


def lua_commands():
    L = ['-- GENERATED by tools/cockpit_spec.py',
         'local __count = 3000',
         'local function __counter() __count = __count + 1; return __count end',
         '', 'device_commands = {']
    for c in commands():
        L.append('    %s = __counter(),' % c)
    L.append('}')
    L.append('')
    L.append('-- commands handled directly by the external flight model (sent without a cockpit device)')
    L.append('Keys = {')
    for name, val in [("BrakeLeftAxis", 10101), ("BrakeRightAxis", 10102), ("BrakeBothAxis", 10103), ("BrakeLeftOn", 10104),
                      ("BrakeLeftOff", 10105), ("BrakeRightOn", 10106), ("BrakeRightOff", 10107), ("ThrottleSet", 10110), ("TakeControls", 10111)]:
        L.append('    %s = %d,' % (name, val))
    L.append('}')
    return "\n".join(L) + "\n"


def lua_link_cmds():
    """Shared cockpit: which commands belong to click elements that keep their position, and which are held down."""
    import re
    keep, press = [], []
    for fn, args in re.findall(r"= (da20_\w+)\((.*)\)\n", lua_clickables()):
        cmds = re.findall(r"device_commands\.(\w+)", args)
        if fn in ("da20_rocker_lmb", "da20_toggle", "da20_breaker", "da20_flaps", "da20_multipos", "da20_knob_abs", "da20_lever"):
            keep += [c for c in cmds if c != "throttle_click"]          # (the throttle belongs to the flight model)
        elif fn in ("da20_button", "da20_rocker"):
            press += cmds
        elif fn == "da20_knob_push":
            press += cmds[:1]
        elif fn == "da20_knob_abs_push":
            press += cmds[:1]
            keep += cmds[1:]
        elif fn != "da20_knob_rel":
            raise SystemExit("shared cockpit: unknown click element " + fn)
    L = ["-- GENERATED by tools/cockpit_spec.py: how the shared cockpit (da20_link.lua) treats each command",
         "local dc = device_commands",
         "-- switches, breakers, levers and knobs that stay where they are put: their position is copied to the right seat",
         "DA20_LINK_POS = {"]
    L += ["    [dc.%s] = true," % c for c in dict.fromkeys(keep)]
    L += ["}", "-- keys that count while they are held: let go if the right seat's link is lost", "DA20_LINK_HOLD = {"]
    L += ["    [dc.%s] = true," % c for c in dict.fromkeys(press)]
    L += ["    [dc.%s] = true," % c for c in ("trim_up", "trim_down", "mixture_inc", "mixture_dec", "ignition_start")]
    L += ["}", "-- ... and the command that ends them, where value 0 does not", "DA20_LINK_STOP = {",
          "    [dc.trim_up] = dc.trim_stop, [dc.trim_down] = dc.trim_stop,", "}",
          "-- axes of the right seat's own hardware: count only once they are moved", "DA20_LINK_AXIS = { [dc.mixture_axis] = true }"]
    return "\n".join(L) + "\n"


def blender_layout():
    out = dict(eye=EYE, panel=dict(origin=PANEL_ORIGIN, u=PANEL_U, v=PANEL_V, n=PANEL_N, extent=PANEL_EXTENT, tilt=PANEL_TILT_DEG,
                                   outline=PANEL_OUTLINE),
               pfd=PFD_SCREEN, mfd=MFD_SCREEN, g500_center=G500_CENTER, boxes=BOXES, displays=DISPLAYS, plates=PLATES, vents=VENTS, flap_box=FLAP_BOX,
               console=CONSOLE, seat=SEAT, anim=ANIM_ONLY, elements=E)
    return out


if __name__ == "__main__":
    os.makedirs(SCRIPTS, exist_ok=True)
    open(os.path.join(SCRIPTS, "clickabledata.lua"), "w").write(lua_clickables())
    open(os.path.join(SCRIPTS, "gauges_generated.lua"), "w").write(lua_gauges())
    open(os.path.join(SCRIPTS, "command_defs.lua"), "w").write(lua_commands())
    import re as _re
    prm = _re.findall(r'pgauge\("\w+", \d+, "(\w+)"', lua_gauges() + open(os.path.join(SCRIPTS, "gauges_n227.lua")).read())
    open(os.path.join(SCRIPTS, "Systems", "da20_gauge_params.lua"), "w").write(
        "-- GENERATED by tools/cockpit_spec.py: the parameters that move something in the cockpit model (used by Systems/stby.lua)\nDA20_GAUGE_PARAMS = {\n"
        + "".join('    "%s",\n' % p for p in dict.fromkeys(prm)) + "}\n")
    open(os.path.join(SCRIPTS, "Systems", "da20_link_cmds.lua"), "w").write(lua_link_cmds())
    L = ["-- GENERATED by tools/cockpit_spec.py: physical half widths of the display screens (metres).",
         "-- DCS sizes indicator text in metres, so each page converts its sizes with these.", "DISPLAY_HALF_W = {"]
    for k, d in DISPLAYS.items():
        L.append("    %s = %.5f," % (k, MODEL_HALF_W.get(k, d["w"] / 2)))
    L.append("}")
    open(os.path.join(SCRIPTS, "Indicators", "display_sizes.lua"), "w").write("\n".join(L) + "\n")
    os.makedirs(os.path.join(ROOT, "blender"), exist_ok=True)
    json.dump(blender_layout(), open(os.path.join(ROOT, "blender", "cockpit_layout.json"), "w"), indent=1)
    args = {}
    for e in E:
        if "arg" in e:
            args.setdefault(e["arg"], []).append(e["id"])
        for n in e.get("needles", []):
            args.setdefault(n["arg"], []).append(e["id"])
    dup = {a: v for a, v in args.items() if len(v) > 1}
    print("elements:", len(E), "commands:", len(commands()), "clickables:", sum(1 for e in E if "cmd" in e and e["id"] not in NO_CLICK))
    print("duplicate args:", dup if dup else "none")
    # an argument has one owner: a click element must not move one that a gauge draws, nor one of another click element
    import re
    gauges = {int(n): g for g, n in re.findall(r'pgauge\("(\w+)", (\d+)', lua_gauges() + open(os.path.join(SCRIPTS, "gauges_n227.lua")).read())}
    clicks = {}
    for pnt, args in re.findall(r'elements\["(\w+)"\] = \w+\((.*)\)\n', lua_clickables()):
        for n in set(int(x) for x in re.findall(r", (\d+)(?=[,)])", args.split("devices.")[-1] + ")") if int(x) > 20):
            if n in gauges or n in clicks:
                raise SystemExit("argument %d is used twice: %s and %s" % (n, pnt, gauges.get(n) or clicks.get(n)))
            clicks[n] = pnt
