"""Lettering of the radio stack, the breaker buttons and the flap selector (sheet da20_keys). tools/gen_key_labels.py draws every
label at PPM pixels per millimetre and writes its place on the sheet to key_cells.json; blender/n227_cockpit.py lays it on the part.
Style of a label: lines, cap = height of a capital in mm, optional pitch (line distance), narrow, bold, rot (degrees, + = clockwise),
draw (name of a drawn sign). Texts after the reference photos."""
PPM = 40.0
SHEET = (4096, 2048)

G = 2.05                       # capital height of the Garmin keys

# lettering on a moving key or knob: element -> style, with its offset from the middle of the key (right, up) in mm
KEYS = {
    "GMA_MKR": dict(draw="MKR", at=(0, -2.1)),
    "GMA_TEST": dict(lines=("TEST",), cap=G), "GMA_SENS": dict(lines=("SENS",), cap=G),
    "GMA_COM12": dict(lines=("COM", "1/2"), cap=G, pitch=3.5, at=(0, -1.6)),
    "GMA_SPKR": dict(lines=("SPKR",), cap=1.85, at=(3.5, 0)), "GMA_PA": dict(lines=("PA",), cap=1.85, at=(3.5, 0)),
    "GMA_PILOT": dict(lines=("PILOT",), cap=1.85, at=(3.7, 0)), "GMA_CREW": dict(lines=("CREW",), cap=1.85, at=(3.7, 0)),
    "GNS_COMPWR": dict(lines=("C",), cap=2.2), "GNS_VLOCVOL": dict(lines=("V",), cap=2.2),
    "GNS_COMFLIP": dict(draw="C_UD"), "GNS_NAVFLIP": dict(draw="V_UD"),
    "GNS_DIRECT": dict(draw="DIRECT"), "GNS_RNG": dict(draw="RNG"),
    "GNS_PUSH_L": dict(lines=("PUSH", "C/V"), cap=1.9, pitch=3.1), "GNS_PUSH_R": dict(lines=("PUSH", "CRSR"), cap=1.9, pitch=3.1),
    "SL40_FLIP": dict(draw="FLIP"),
    "XPDR_ON": dict(lines=("ON",), cap=1.8), "XPDR_ALT": dict(lines=("ALT",), cap=1.8),
    "XPDR_STBY": dict(lines=("STBY",), cap=1.7, rot=57), "XPDR_OFF": dict(lines=("OFF",), cap=1.7, rot=-57),
    "XPDR_STARTSTOP": dict(draw="STARTSTOP"),
}
for _k in ("COM1", "COM2", "COM3", "NAV1", "NAV2", "DME", "ADF"):
    KEYS["GMA_" + _k] = dict(lines=(_k,), cap=G, at=(0, -2.0))
for _k in ("COM1", "COM2", "COM3"):
    KEYS["GMA_" + _k + "MIC"] = dict(lines=(_k, "MIC"), cap=G, pitch=3.1, at=(0, -1.9))
for _k in ("CDI", "OBS", "MSG", "FPL", "PROC", "MENU", "CLR", "ENT"):
    KEYS["GNS_" + _k] = dict(lines=(_k,), cap=G)
for _k in ("EC", "MON", "RCL", "MEM"):
    KEYS["SL40_" + _k] = dict(lines=(_k,), cap=2.8, narrow=True, bold=True, at=(0, -0.3))
for _k in ("IDENT", "VFR", "FUNC", "CLR", "CRSR"):
    KEYS["XPDR_" + _k] = dict(lines=(_k,), cap=G)
for _k in range(10):
    KEYS["XPDR_%d" % _k] = dict(lines=(str(_k),), cap=2.9)

# lettering printed on the fixed faces: name -> style and place (y, z) of its centre in the cockpit frame (metres, y left)


def _at(px, py, off):
    """from a flat picture of the stack (10.256 px per mm)"""
    return (-0.270 - px / 10256.0, -0.125 - (py + off) / 10256.0)


FACES = {
    "GMA_GARMIN": dict(draw="GARMIN", yz=_at(165, 144, 0)), "GMA_NAME": dict(lines=("GMA 340",), cap=1.35, yz=_at(1796, 149, 0)),
    "GMA_HI": dict(lines=("HI",), cap=1.75, yz=_at(470, 333, 0)), "GMA_LO": dict(lines=("LO",), cap=1.75, yz=_at(470, 371, 0)),
    "GMA_CABIN": dict(lines=("CABIN AUDIO",), cap=1.45, yz=_at(1296, 384, 0)), "GMA_ICS": dict(lines=("ICS ISOLATION",), cap=1.45, yz=_at(1555, 384, 0)),
    "GMA_L_PILOT": dict(lines=("PILOT",), cap=1.9, yz=_at(201, 478, 0)), "GMA_L_COPILOT": dict(lines=("COPILOT",), cap=1.9, yz=_at(1785, 478, 0)),
    "GMA_SQ_L": dict(draw="SQVOL_OFF", yz=_at(331, 363, 0)), "GMA_SQ_R": dict(draw="SQVOL", yz=_at(1669, 446, 0)),
    "GNS_GARMIN": dict(draw="GARMIN", yz=_at(192, 556, 0)), "GNS_NAME": dict(lines=("GNS 430",), cap=1.45, yz=_at(1793, 556, 0)),
    "GNS_PWRVOL": dict(lines=("PWR", "VOL"), cap=1.05, pitch=1.5, yz=_at(158, 92, 609)),
    "GNS_PUSHSQ": dict(lines=("PUSH", "SQ"), cap=1.05, pitch=1.5, yz=_at(208, 100, 609)),
    "GNS_VOL": dict(lines=("VOL",), cap=1.05, yz=_at(158, 330, 609)), "GNS_PUSHID": dict(lines=("PUSH", "ID"), cap=1.05, pitch=1.5, yz=_at(208, 336, 609)),
    "GNS_COMVLOC": dict(draw="COMVLOC", yz=_at(272, 432, 609)), "GNS_GPSNAME": dict(lines=("GPS",), cap=2.0, yz=_at(1850, 457, 609)),
    "GNS_UP": dict(draw="UP", yz=_at(1690, 306, 609)), "GNS_DEFNAV": dict(draw="DEFNAV", yz=_at(1691, 366, 609)),
    "SL40_ARC": dict(draw="VOLARC", yz=_at(137, 204, 1423)),
    "GTX_GARMIN": dict(draw="GARMIN", yz=_at(152, 330, 1423)), "GTX_NAME": dict(lines=("GTX 330",), cap=1.15, yz=(-0.4474, -0.29452)),
}
# printed inside the window of the SL40: place from the window's lower left corner, millimetres (reference aircraft photo). None: from the upper / right edge
SL40_WINDOW = {"SL40W_GARMIN": dict(draw="GARMIN", at=(8.4, -2.0)), "SL40W_NAME": dict(lines=("SL 40",), cap=1.40, at=(-6.0, -1.7)),
               "SL40W_PULL": dict(lines=("PULL SQUELCH",), cap=1.15, at=(9.6, 2.2)), "SL40W_TX": dict(lines=("TX",), cap=1.25, at=(34.0, 1.5))}
# lamps in the same window: name -> place (from the lower left corner) or the key they stand over
SL40_LAMPS = {"SL40_TX": (37.6, 1.5), "SL40_MON": "SL40_MON", "SL40_RCL": "SL40_RCL"}
# face of the hour meter (not lit): place from its middle, right and up in mm, after the reference photo
HOBBS_FACE = {"HB_BRAND": dict(lines=("Honeywell",), cap=2.45, bold=True, wide=1.10, at=(-4.2, 7.3)), "HB_QUARTZ": dict(lines=("QUARTZ",), cap=1.55, bold=True, wide=1.75, at=(-3.7, 4.3)),
              "HB_HOURS": dict(lines=("HOURS",), cap=1.75, bold=True, wide=1.45, at=(-0.2, -4.6)), "HB_TENTH": dict(draw="TENTH", at=(9.0, 0.1))}
# flap selector box (not lit)
FLAP_FACES = {"FLAPS": dict(lines=("Flaps",), cap=2.7, bold=True, yz=(-0.4079, -0.3660)), "WINGS": dict(draw="WINGS", yz=(-0.4117, -0.3478))}
# breaker buttons: rating -> style
AMPS = {a: dict(lines=(a,), cap=5.2, bold=True, narrow=len(a) > 1) for a in ("1", "2", "3", "5", "10", "20", "50")}
AMPS["7.5"] = dict(lines=("7\u00bd",), cap=4.9, bold=True, narrow=True)
# makers' names: not shown in a public mod. They keep their places on the sheet (empty), so that a model built earlier fits it too
BLANK = {"GMA_GARMIN", "GNS_GARMIN", "GTX_GARMIN", "SL40W_GARMIN", "HB_BRAND"}
GROUPS = (("", SL40_WINDOW), ("", HOBBS_FACE))
MARKER = {"A": dict(lines=("A",), cap=3.6, dark=True), "O": dict(lines=("O",), cap=3.6, dark=True), "M": dict(lines=("M",), cap=3.6, dark=True)}

# console placards: part -> labels with their place (right, up) in mm from the middle of the plate


def _pl(cx, px, py):
    """from a flat picture of the two plates (11.01 px per mm)"""
    return ((px - cx) / 11.01, (826 - py) / 11.01)


CONSOLE = {"Gear Panel": {}, "Gear Panel.001": {}}
for _t, _x, _y, _c in (("HEAT", 370, 166, 4.4), ("OFF", 232, 240, 3.2), ("FROST", 443, 240, 3.2), ("PARK", 792, 173, 3.2), ("BRAKE", 800, 236, 3.2),
                       ("OFF", 710, 315, 3.2), ("ON", 719, 1342, 3.2), ("ON", 238, 1408, 3.2), ("FLOOR", 445, 1408, 3.2)):
    CONSOLE["Gear Panel"]["%s_%d" % (_t, _y)] = dict(lines=(_t,), cap=_c, dark=True, at=_pl(556.0, _x, _y))
for _t, _x, _y, _c in (("OFF", 1434, 259, 3.0), ("FULL", 1669, 259, 3.0), ("RICH", 1929, 259, 3.0), ("ON", 1434, 1406, 3.0), ("IDLE", 1669, 1406, 3.0),
                       ("LEAN", 1929, 1406, 3.0)):
    CONSOLE["Gear Panel.001"]["%s_%d" % (_t, _y)] = dict(lines=(_t,), cap=_c, dark=True, at=_pl(1668.7, _x, _y))
for _w, _x in (("ALTERNATE", 1352), ("POWER", 1584), ("MIXTURE", 1834)):
    for _i, _t in enumerate(_w):
        CONSOLE["Gear Panel.001"]["%s%d" % (_w, _i)] = dict(lines=(_t,), cap=4.8, dark=True, at=_pl(1668.7, _x, 1090 - 77.5 * (len(_w) - 1 - _i)))


def all_labels():
    out = {}
    for grp, d in (("", KEYS), ("", FACES), ("", FLAP_FACES), *GROUPS, ("AMP_", AMPS), ("MKR_", MARKER),
                   ("C1_", CONSOLE["Gear Panel"]), ("C2_", CONSOLE["Gear Panel.001"])):
        for k, st in d.items():
            out[grp + k] = st
    return out
