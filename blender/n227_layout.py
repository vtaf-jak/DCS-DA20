"""
Layout of the N227-based DA20-C1 instrument panel (reference aircraft), shared by blender/n227_cockpit.py (3D model) and
tools/gen_n227_panel.py (panel artwork), so the two always agree.

Units are the purchased model's source units (1 unit = 0.5914 m): x = pilot's left, z = up, y = aft (toward the pilot).
Rectangles are (x_left, x_right, z_bottom, z_top) with x_left > x_right.

Positions come from the reference panel photo, corrected for perspective with a homography fitted to the G500 bezel
(25.4 x 17.0 cm) and the Garmin radio stack (15.9 cm wide), converted to centimetres and placed on the model's panel
with real distances: panel centreline at 37.0 cm right of the G500's left edge, panel bottom 7.0 cm below the G500.
The purchased panel face is about 20 % wider and 10 % taller than the reference aircraft's, so the extra width is left at the ends.
"""
FACE_Y = 1.229            # face of the purchased panel
INSERT_Y = 1.235          # front of the grey one-piece panel
TOP_Y = INSERT_Y + 0.004  # front of the black sub-plates / placards on the grey panel
TX0, TX1, TZ0, TZ1 = 0.95, -0.95, -0.15, 0.49     # planar texture mapping of the panel artwork

# outline of the panel face (x >= 0 half; the panel is symmetric)
FACE_R = [(0.0, 0.477), (0.16, 0.474), (0.28, 0.466), (0.40, 0.450), (0.52, 0.418), (0.60, 0.390), (0.68, 0.360),
          (0.757, 0.320), (0.801, 0.280), (0.834, 0.240), (0.870, 0.200), (0.890, 0.160), (0.903, 0.120), (0.917, 0.080),
          (0.924, 0.030), (0.924, -0.129)]

# ---------------------------------------------------------------- avionics
G500_HALF = (0.2147, 0.1437)                      # GDU 620: 25.4 x 17.0 cm
G500_C = (0.4109, 0.1331)
BOTTOM = G500_C[1] - G500_HALF[1]
# purchased radio stack: scaled to real Garmin size (6.25 in wide) about its centre and moved
STACK_OLD_C = (-0.100, 0.205)                     # original x 0.053..-0.253, z 0.042..0.368
STACK_SCALE = 0.8788
STACK_C = (-0.1092, 0.129)
STACK = (STACK_C[0] + 0.153 * STACK_SCALE, STACK_C[0] - 0.153 * STACK_SCALE,
         STACK_C[1] - 0.163 * STACK_SCALE, STACK_C[1] + 0.163 * STACK_SCALE)


def stack_xf(x, z):
    """original (purchased) stack position -> new position"""
    return (STACK_C[0] + (x - STACK_OLD_C[0]) * STACK_SCALE, STACK_C[1] + (z - STACK_OLD_C[1]) * STACK_SCALE)


# ---------------------------------------------------------------- flight instruments
# (airspeed, altimeter and rpm sit a few millimetres lower than on the photo so that their bezels clear the glare shield)
STBY = {"ASI": (0.1176, 0.349), "AI": (0.1176, 0.203), "ALT": (-0.0389, 0.349), "RPM": (0.2557, 0.350)}
STBY_SCALE = {"ASI": 0.96, "AI": 0.96, "ALT": 0.96, "RPM": 0.74}
STBY_R = {k: 0.0625 * v for k, v in STBY_SCALE.items()}
RPM_SCALE = STBY_SCALE["RPM"]
COMPASS_C, COMPASS_SCALE = (-0.1774, 0.370), 0.96
PLACARD = (0.1823, 0.0509, -0.0103, 0.1285)       # manoeuvring speed / registration placard under the attitude indicator
TRIM_BOX = (0.4961, 0.4033, 0.2961, 0.3487)       # trim indicator box (labels painted, LED bar on its right part)
TRIM_LED = (0.4251, 0.3237)
TRIM_Z = 0.3221
ANN_X = {"ANN_GEN": 0.3859, "ANN_CANOPY": 0.3709, "ANN_START": 0.3485, "ANN_EPU": 0.3335}

# ---------------------------------------------------------------- engine instruments: original centres -> reference aircraft centres
ENGINE_SCALE = 0.94
ENGINE_MAP = {(-0.366, 0.361): (-0.3050, 0.2463), (-0.490, 0.361): (-0.4099, 0.2463),
              (-0.366, 0.250): (-0.3050, 0.1460), (-0.490, 0.250): (-0.4099, 0.1460),
              (-0.366, 0.138): (-0.3050, 0.0436), (-0.490, 0.138): (-0.4099, 0.0436),
              (-0.366, 0.025): (-0.3050, -0.0584), (-0.490, 0.025): (-0.4099, -0.0584)}
ENGINE_GAUGES = list(ENGINE_MAP.values())
ENGINE_R = 0.049 * ENGINE_SCALE
# Dials of the eight engine instruments as on the reference aircraft: (value, needle angle in degrees clockwise from 12 o'clock). Without
# power the white needles rest at DIAL_OFF, below the scale ("off" is the value sent for that). One table for the faces
# (tools/gen_dials.py), the gauge arguments (tools/cockpit_spec.py) and the needles (n227_cockpit.py).
DIAL_OFF, DIAL_END, DIAL_HALF = -163.0, 140.0, 0.0250
DIALS = {
    "EGT": dict(cell=0, off=500, cal=[(700, -135), (1700, 135)]),
    "CHT": dict(cell=1, off=60, cal=[(100, -135), (600, 135)]),
    "FUELP": dict(cell=2, off=-1.5, cal=[(0, -135), (20, 135)]),
    "FUELQTY": dict(cell=3, off=-2, cal=[(0, -135), (24, 135)]),
    "OILT": dict(cell=4, off=20, cal=[(40, -135), (100, -98), (140, -60), (180, 0), (220, 57), (260, 100), (300, 135)]),
    "OILP": dict(cell=5, off=-8, cal=[(0, -123), (100, 123)]),
    "AMPS": dict(cell=6, off=-75, cal=[(-60, -135), (60, 135)]),
    "VOLTS": dict(cell=7, off=7.5, cal=[(9, -128), (17, 128)]),
}


def dial_angle(k, v):
    cal = DIALS[k]["cal"]
    for (x0, y0), (x1, y1) in zip(cal, cal[1:]):
        if v <= x1:
            break
    return y0 + (y1 - y0) * (v - x0) / (x1 - x0)


CO_CARD = (-0.2279, -0.3561, 0.3032, 0.3867)

# ---------------------------------------------------------------- left column: MUTE plate with the traffic annunciator,
# air vent, Hobbs meter, accessory power socket under its placard bar
MUTE_PLATE = (0.7139, 0.6473, 0.1791, 0.2165)
MUTE_SW = (0.7009, 0.1926)
TFC_LENS = (0.6782, 0.6547, 0.1836, 0.2104)
VENT_SCALE = 0.87                                  # purchased vents are larger than the reference aircraft's
VENT_RING = 0.0735 * VENT_SCALE
VENT_L = (0.700, 0.113)
VENT_R = (-0.6155, 0.122)
HOBBS_C = (0.6955, 0.0042)
HOBBS_SCALE = 0.80
HOBBS_HALF = (0.0555 * HOBBS_SCALE, 0.035 * HOBBS_SCALE)
HOBBS_GLASSES = 6                                  # hourglasses round the wheel of the hour meter's running indicator
SOCKET_C, SOCKET_SCALE = (0.7377, -0.087), 0.85
NO_SMOKING = (-0.5049, 0.2631)

# ---------------------------------------------------------------- the black switch strip along the bottom, from the
# accessory power placard bar to the flap selector under the radio stack
STRIP_TOP, STRIP_BOT = -0.028, -0.121
STRIP_X0, STRIP_X1 = 0.685, -0.236
SOCKET_BAR = (0.781, STRIP_X0, -0.052, -0.032)
SW_Z = -0.0775                        # centre of the light switches
LABEL_Z = -0.0401
LIGHT_SW = {"EPU": 0.6409, "LAND": 0.5856, "TAXI": 0.5575, "NAV": 0.5206, "STROBE": 0.4814, "MAP": 0.4549}
NAV_WIDE = 1.9                        # the POSITION rocker is a wide one
LIGHT_SW_KZ = 0.66                    # purchased rockers are taller than the reference aircraft's
LIGHT_LABELS = [("AUTO", 0.6690, -0.0431), ("PILOT", 0.6695, -0.0502), ("EPU", 0.6409, LABEL_Z), ("PITOT", 0.6130, LABEL_Z),
                ("LANDING", 0.5856, LABEL_Z), ("TAXI", 0.5575, LABEL_Z), ("POSITION", 0.5206, LABEL_Z),
                ("STROBE", 0.4814, LABEL_Z), ("MAP", 0.4549, LABEL_Z)]
INSTLT_C = (0.4036, -0.0842)
INSTLT_LABELS = [("INSTRUMENT LT.", 0.4079, -0.0393), ("ON", 0.4278, -0.0604), ("OFF", 0.4281, -0.0923)]
LIGHTS_BRACKET = (0.600, 0.392, -0.1094)
KEY_C, KEY_SCALE = (0.2925, -0.0735), 0.49
KEY_LABELS = [("OFF", 0.3264, -0.061), ("R", 0.3086, -0.047), ("L", 0.2952, -0.0427), ("BOTH", 0.2739, -0.0435),
              ("START", 0.2532, -0.0629), ("PUSH", 0.2535, -0.0709)]
CAUTION = [("CAUTION! GROUND OPS.", 0.2908, -0.1028), ("DO NOT ENGAGE STARTER WHEN PROP IS MOVING.", 0.2911, -0.1109)]
PRIME_C, PRIME_SIZE = (0.1868, -0.0773), (0.030, 0.040)
PRIME_KNOB = (0.1524, -0.0752)
PRIME_LABELS = [("FUEL PRIME", 0.1838, -0.0379), ("NORMAL FLIGHT - OFF", 0.1811, -0.0454)]
GENBAT_C, GENBAT_K = (0.0857, -0.0747), (0.87, 0.72)
AVM_C = (0.0463, -0.0772)              # (a little lower than on the photo: the rockers stay clear of their labels)
FPUMP_C = (-0.0037, -0.0772)
RIGHT_SW_KZ = 0.53
RIGHT_LABELS = [("GEN/BAT", 0.085, -0.0375), ("ON", 0.1148, -0.0581), ("OFF", 0.1165, -0.0905),
                ("AVIONIC", 0.0452, -0.0372), ("MASTER", 0.0452, -0.0447), ("FUEL", -0.0026, -0.0378), ("PUMP", -0.0027, -0.0453)]
# purchased flap selector box: scaled like the stack about its lever slot, slot moved to the reference position
FLAP_OLD_SLOT, FLAP_SLOT, FLAP_SCALE, FLAP_DY = (0.032, -0.0655), (-0.1211, -0.0658), 0.88, 0.012


def flap_xf(x, z):
    return (FLAP_SLOT[0] + (x - FLAP_OLD_SLOT[0]) * FLAP_SCALE, FLAP_SLOT[1] + (z - FLAP_OLD_SLOT[1]) * FLAP_SCALE)


FLAP_BOX = flap_xf(0.088, -0.107) + flap_xf(-0.106, -0.024)
FLAP_BOX = (FLAP_BOX[0], FLAP_BOX[2], FLAP_BOX[1], FLAP_BOX[3])
FLAP_PLACARD = (-0.031, -0.071, -0.099, -0.034)

# ---------------------------------------------------------------- circuit breaker panel (reference aircraft), rebuilt: an
# L-shaped black plate wrapping the right vent, breakers copied from the purchased ones
BRK_POLY = [(-0.468, 0.2487), (-0.468, -0.1195), (-0.7036, -0.1195), (-0.7036, 0.0573), (-0.5507, 0.0573),
            (-0.5507, 0.1864), (-0.6052, 0.1864), (-0.6052, 0.2487)]
BRK_COLS = [-0.497, -0.529, -0.562, -0.594, -0.624, -0.655, -0.685]
# (x, z, amps label on the knob, function eid / None, label lines)
BREAKERS_TC = [
    (-0.500, 0.2057, "2", "CB_ENG_INST", ("CHT", "AMP")), (-0.530, 0.2057, "2", "CB_FUEL_PRESS", ("FUEL PRESS", "OIL PRESS")),
    (-0.5594, 0.2057, "5", "CB_STARTER", ("START",)), (-0.5941, 0.2057, "2", "CB_EGT", ("EGT", "OIL TEMP")),
    (-0.495, 0.161, "blank", None, ()), (-0.525, 0.161, "blank", None, ()),
    (-0.495, 0.109, "3", "CB_TAS", ("TAS",)), (-0.525, 0.109, "1", "CB_COOLING", ("EQUIP", "COOLING")),
    (-0.495, 0.058, "20", "CB_AVIONICS", ("MASTER",)), (-0.525, 0.058, "2", "CB_MASTER_CTRL", ("MASTER", "CONTROL")),
] + [(x, 0.0078, n, f, l) for x, n, f, l in zip(BRK_COLS, ("5", "10", "7.5", "10", "5", "2", "blank"),
                                               ("CB_AUDIO", "CB_COM1", "CB_COM_NAV", "CB_COM2", "CB_XPDR", "CB_AH", None),
                                               (("ICS",), ("COM 1",), ("GPS/NAV", "1"), ("COM 2",), ("ATC",), ("AH",), ("PITOT",)))] \
  + [(x, -0.0406, n, f, l) for x, n, f, l in zip(BRK_COLS, ("50", "50", "2", "blank", "7.5", "5", "5"),
                                                ("CB_BATTERY", "CB_GEN", "CB_GEN_CONTROL", None, "CB_PFD", "CB_ADC", "CB_AHRS"),
                                                (("BATTERY",), ("GEN",), ("GEN", "CONTROL"), ("TURN", "& SLIP"), ("PFD",), ("ADC",), ("AHRS",)))] \
  + [(x, -0.0918, n, f, l) for x, n, f, l in zip(BRK_COLS, ("5", "3", "2", "10", "5", "7.5", "5"),
                                                ("CB_FLAPS", "CB_TRIM", "CB_FUEL_QTY", "CB_FUEL_PUMP", "CB_LAND_LT", "CB_TAXI_LT", "CB_INST_LT"),
                                                (("FLAPS",), ("TRIM",), ("FUEL QTY",), ("FUEL", "PUMP"), ("LANDING",), ("TAXI/MAP", "ACL"),
                                                 ("INST LT", "NAV LT")))]
BRK_LABEL_DZ = 0.025                  # label centre above its knob
BRK_HEADERS = [("ENGINE", -0.5376, 0.2418, -0.481, -0.597), ("AVIONICS", -0.5105, 0.1907, -0.481, -0.540),
               ("AVIONICS", -0.5105, 0.1400, -0.481, -0.540), ("AVIONICS", -0.5105, 0.0904, -0.481, -0.540),
               ("AVIONICS", -0.560, 0.0451, -0.481, -0.641), ("SYSTEM", -0.672, 0.0451, -0.641, -0.698),
               ("ELECTRICAL", -0.590, -0.0047, -0.481, -0.698),
               ("SYSTEM", -0.545, -0.0558, -0.481, -0.610), ("LIGHTS", -0.656, -0.0558, -0.610, -0.698)]


def face_outline(inset=0.004):
    def ins(x, z):
        return (max(0.0, abs(x) - inset) * (1 if x >= 0 else -1), z - inset if z > -0.1 else z + inset)
    left = [ins(x, z) for (x, z) in reversed(FACE_R)]
    right = [ins(-x, z) for (x, z) in FACE_R[1:]]
    return left + right


def strip_outline():
    """L-shaped black strip: placard bar over the accessory socket, then the full-height strip to the flap selector"""
    bx0, bx1, bz0, bz1 = SOCKET_BAR
    return [(bx0, bz1), (STRIP_X0, bz1), (STRIP_X0, STRIP_TOP), (STRIP_X1, STRIP_TOP), (STRIP_X1, STRIP_BOT),
            (STRIP_X0, STRIP_BOT), (STRIP_X0, bz0), (bx0, bz0)]


# ---------------------------------------------------------------- centreline correction
# The console under the panel (on the aircraft centreline) sits under the reference aircraft's flap placard / fuel pump switch, about
# 2 cm right of the first estimate: the whole layout moves right, which also leaves equal spare width at both ends.
_DX = -0.036


def _px(p):
    return (p[0] + _DX, p[1])


def _rx(r):
    return (r[0] + _DX, r[1] + _DX, r[2], r[3])


G500_C = _px(G500_C)
BOTTOM = G500_C[1] - G500_HALF[1]
STACK_C = _px(STACK_C)
STACK = _rx(STACK)
STBY = {k: _px(v) for k, v in STBY.items()}
COMPASS_C = _px(COMPASS_C)
PLACARD = _rx(PLACARD)
TRIM_BOX = _rx(TRIM_BOX)
TRIM_LED = _px(TRIM_LED)
ANN_X = {k: v + _DX for k, v in ANN_X.items()}
ENGINE_MAP = {k: _px(v) for k, v in ENGINE_MAP.items()}
ENGINE_GAUGES = list(ENGINE_MAP.values())
CO_CARD = _rx(CO_CARD)
MUTE_PLATE = _rx(MUTE_PLATE)
MUTE_SW = _px(MUTE_SW)
TFC_LENS = _rx(TFC_LENS)
VENT_L, VENT_R, HOBBS_C, SOCKET_C, NO_SMOKING = (_px(p) for p in (VENT_L, VENT_R, HOBBS_C, SOCKET_C, NO_SMOKING))
STRIP_X0, STRIP_X1 = STRIP_X0 + _DX, STRIP_X1 + _DX
SOCKET_BAR = _rx(SOCKET_BAR)
LIGHT_SW = {k: v + _DX for k, v in LIGHT_SW.items()}
LIGHT_LABELS = [(t, x + _DX, z) for t, x, z in LIGHT_LABELS]
INSTLT_C = _px(INSTLT_C)
INSTLT_LABELS = [(t, x + _DX, z) for t, x, z in INSTLT_LABELS]
LIGHTS_BRACKET = (LIGHTS_BRACKET[0] + _DX, LIGHTS_BRACKET[1] + _DX, LIGHTS_BRACKET[2])
KEY_C = _px(KEY_C)
KEY_LABELS = [(t, x + _DX, z) for t, x, z in KEY_LABELS]
CAUTION = [(t, x + _DX, z) for t, x, z in CAUTION]
PRIME_C, PRIME_KNOB = _px(PRIME_C), _px(PRIME_KNOB)
PRIME_LABELS = [(t, x + _DX, z) for t, x, z in PRIME_LABELS]
GENBAT_C, AVM_C, FPUMP_C = _px(GENBAT_C), _px(AVM_C), _px(FPUMP_C)
RIGHT_LABELS = [(t, x + _DX, z) for t, x, z in RIGHT_LABELS]
FLAP_SLOT = _px(FLAP_SLOT)
FLAP_BOX = flap_xf(0.088, -0.107) + flap_xf(-0.106, -0.024)
FLAP_BOX = (FLAP_BOX[0], FLAP_BOX[2], FLAP_BOX[1], FLAP_BOX[3])
FLAP_PLACARD = _rx(FLAP_PLACARD)
BRK_POLY = [_px(p) for p in BRK_POLY]
BRK_COLS = [x + _DX for x in BRK_COLS]
BREAKERS_TC = [(x + _DX, z, a, f, l) for (x, z, a, f, l) in BREAKERS_TC]
BRK_HEADERS = [(t, cx + _DX, cz, xa + _DX, xb + _DX) for (t, cx, cz, xa, xb) in BRK_HEADERS]


# ---------------------------------------------------------------- fit to the model's panel
# The purchased panel is about 21 % wider and 10 % taller than the reference aircraft's. Everything grows by KS; positions spread by KX
# sideways (from the centreline) and KZ upward (from the bottom edge), so the layout fills the panel like the photo
# without the top row running into the glareshield.
KX, KZ, KS, ZA, ZOFF = 1.17, 1.085, 1.13, -0.126, -0.004


def _P(p):
    return (p[0] * KX, ZA + (p[1] - ZA) * KZ + ZOFF)


def _R(r):
    """plate: its centre moves, its size grows by KS"""
    cx, cz = _P(((r[0] + r[1]) / 2, (r[2] + r[3]) / 2))
    hx, hz = (r[0] - r[1]) / 2 * KS, (r[3] - r[2]) / 2 * KS
    return (cx + hx, cx - hx, cz - hz, cz + hz)


def _RP(r):
    """panel region: its corners move"""
    a, b = _P((r[0], r[2])), _P((r[1], r[3]))
    return (a[0], b[0], a[1], b[1])


def _L(lst):
    return [(t,) + _P((x, z)) for t, x, z in lst]


G500_C = _P(G500_C)
G500_HALF = (G500_HALF[0] * KS, G500_HALF[1] * KS)
BOTTOM = G500_C[1] - G500_HALF[1]
STACK_C = _P(STACK_C)
STACK_SCALE *= KS
STACK = (STACK_C[0] + 0.153 * STACK_SCALE, STACK_C[0] - 0.153 * STACK_SCALE,
         STACK_C[1] - 0.163 * STACK_SCALE, STACK_C[1] + 0.163 * STACK_SCALE)
STBY = {k: _P(v) for k, v in STBY.items()}
STBY_SCALE = {k: v * KS for k, v in STBY_SCALE.items()}
STBY_R = {k: 0.0625 * v for k, v in STBY_SCALE.items()}
RPM_SCALE = STBY_SCALE["RPM"]
COMPASS_C = _P(COMPASS_C)
COMPASS_SCALE *= KS
PLACARD, TRIM_BOX, CO_CARD, MUTE_PLATE, TFC_LENS = (_R(r) for r in (PLACARD, TRIM_BOX, CO_CARD, MUTE_PLATE, TFC_LENS))
TRIM_LED = _P(TRIM_LED)
TRIM_Z = _P((0, TRIM_Z))[1]
ANN_X = {k: v * KX for k, v in ANN_X.items()}
ANN_K = KS                                         # annunciator lens / trim bar size
ENGINE_MAP = {k: _P(v) for k, v in ENGINE_MAP.items()}
ENGINE_GAUGES = list(ENGINE_MAP.values())
ENGINE_SCALE *= KS
ENGINE_R = 0.049 * ENGINE_SCALE
MUTE_SW = _P(MUTE_SW)
VENT_SCALE *= KS
VENT_RING = 0.0735 * VENT_SCALE
VENT_L, VENT_R, HOBBS_C, SOCKET_C, NO_SMOKING = (_P(p) for p in (VENT_L, VENT_R, HOBBS_C, SOCKET_C, NO_SMOKING))
HOBBS_SCALE *= KS
HOBBS_HALF = (0.0555 * HOBBS_SCALE, 0.035 * HOBBS_SCALE)
SOCKET_SCALE *= KS
STRIP_TOP, STRIP_BOT = _P((0, STRIP_TOP))[1], _P((0, STRIP_BOT))[1]
STRIP_X0, STRIP_X1 = STRIP_X0 * KX, STRIP_X1 * KX
SOCKET_BAR = _RP(SOCKET_BAR)
SW_Z, LABEL_Z = _P((0, SW_Z))[1], _P((0, LABEL_Z))[1]
LIGHT_SW = {k: v * KX for k, v in LIGHT_SW.items()}
LIGHT_SW_KZ *= KS
SW_KX = KS                                          # rocker widths
LIGHT_LABELS, INSTLT_LABELS, KEY_LABELS, CAUTION, PRIME_LABELS, RIGHT_LABELS = (
    _L(l) for l in (LIGHT_LABELS, INSTLT_LABELS, KEY_LABELS, CAUTION, PRIME_LABELS, RIGHT_LABELS))
INSTLT_C, KEY_C, PRIME_C, PRIME_KNOB, GENBAT_C, AVM_C, FPUMP_C = (_P(p) for p in (INSTLT_C, KEY_C, PRIME_C, PRIME_KNOB,
                                                                                 GENBAT_C, AVM_C, FPUMP_C))
LIGHTS_BRACKET = (LIGHTS_BRACKET[0] * KX, LIGHTS_BRACKET[1] * KX, _P((0, LIGHTS_BRACKET[2]))[1])
KEY_SCALE *= KS
PRIME_SIZE = (PRIME_SIZE[0] * KS, PRIME_SIZE[1] * KS)
GENBAT_K = (GENBAT_K[0] * KS, GENBAT_K[1] * KS)
RIGHT_SW_KZ *= KS
FLAP_SLOT = _P(FLAP_SLOT)
FLAP_SCALE *= KS
FLAP_BOX = flap_xf(0.088, -0.107) + flap_xf(-0.106, -0.024)
FLAP_BOX = (FLAP_BOX[0], FLAP_BOX[2], FLAP_BOX[1], FLAP_BOX[3])
FLAP_PLACARD = _RP(FLAP_PLACARD)
BRK_POLY = [_P(p) for p in BRK_POLY]
BRK_COLS = [x * KX for x in BRK_COLS]
BREAKERS_TC = [_P((x, z)) + (a, f, l) for (x, z, a, f, l) in BREAKERS_TC]
BRK_HEADERS = [(t, cx * KX, _P((0, cz))[1], xa * KX, xb * KX) for (t, cx, cz, xa, xb) in BRK_HEADERS]
BRK_LABEL_DZ *= KS
BRK_K = KS                                          # breaker knob size
TEXT_K = KS                                         # lettering size
G500_K = KS                                         # the G500 unit (built at real size, then scaled)

# a few items nudged clear of the panel edge / each other after the fit
VENT_L = (VENT_L[0], VENT_L[1] - 0.006)
COMPASS_C = (COMPASS_C[0], COMPASS_C[1] - 0.006)
CO_CARD = (CO_CARD[0] + 0.010, CO_CARD[1] + 0.010, CO_CARD[2] - 0.007, CO_CARD[3] - 0.007)
# the right vent fits its notch in the breaker panel
BRK_POLY = [(x, z - 0.0035) if abs(z - BRK_POLY[3][1]) < 1e-9 else ((x, z + 0.0035) if abs(z - BRK_POLY[5][1]) < 1e-9 else (x, z))
            for (x, z) in BRK_POLY]

# round 16: compass level with the altimeter; CO card's top-right corner against the glareshield frame
COMPASS_C = (COMPASS_C[0], COMPASS_C[1] - 0.0116)
CO_CARD = (CO_CARD[0] - 0.0465, CO_CARD[1] - 0.0465, CO_CARD[2], CO_CARD[3])

# the lit TRAFFIC annunciator legend is drawn in an unused corner of the panel texture (outside the face outline);
# the lit lens mesh maps its uv there by shifting its source coordinates by this much
TFC_LIT_SHIFT = (0.88 - (TFC_LENS[0] + TFC_LENS[1]) / 2, 0.42 - (TFC_LENS[2] + TFC_LENS[3]) / 2)


# ---------------------------------------------------------------- lettering plates at high resolution (round 31)
# breaker panel: group headers and labels centred in the free band between two rows of buttons
BRK_R = 0.0154                                      # outside radius of a breaker's collar
BRK_LINES = {1: (0.0203,), 2: (0.0250, 0.0186)}     # label line centres above their button


def _hdr_z(z, xa, xb):
    """header centre: just under the collar of the row above (the top headers keep their place)"""
    lo, hi = min(xa, xb) - 0.01, max(xa, xb) + 0.01
    above = [b[1] for b in BREAKERS_TC if lo < b[0] < hi and b[1] > z]
    return min(above) - BRK_R - 0.0041 if above else z


_hz = {}
for (t, cx, cz, xa, xb) in BRK_HEADERS:             # headers side by side share the lower height
    _hz[cz] = min(_hz.get(cz, 9.0), _hdr_z(cz, xa, xb))
BRK_HEADERS = [(t, cx, _hz[cz], xa, xb) for (t, cx, cz, xa, xb) in BRK_HEADERS]

# Every black plate, placard and card takes its artwork from its own piece of two 4096 x 4096 sheets (15 - 17 px per mm):
# (sheet, (x, y, width, height) in pixels from the top left, (left x, right x, bottom z, top z) in source units)
PLATE_PX = 4096


def _plates():
    out = []
    xl, xr = max(p[0] for p in strip_outline()) + 0.002, min(p[0] for p in strip_outline()) - 0.002
    zb, zt = min(p[1] for p in strip_outline()) - 0.002, max(p[1] for p in strip_outline()) + 0.002
    st = (xl - xr) / 3
    for i in range(3):
        out.append(("n227_plates_a", (0, 1024 * i, 4096, 1024), (xl - st * i, xl - st * (i + 1), zb, zt)))

    def add(sheet, x, y, ppu, box, m=0.002):
        a, b, c, d = max(box[0], box[1]) + m, min(box[0], box[1]) - m, min(box[2], box[3]) - m, max(box[2], box[3]) + m
        out.append((sheet, (x, y, int(round((a - b) * ppu)), int(round((d - c) * ppu))), (a, b, c, d)))
    nx, nz = NO_SMOKING
    add("n227_plates_a", 8, 3080, 10000, TRIM_BOX)
    add("n227_plates_a", 1120, 3080, 10000, MUTE_PLATE)
    add("n227_plates_a", 1940, 3080, 10000, (nx + 0.024 * KS, nx - 0.024 * KS, nz - 0.007 * KS, nz + 0.007 * KS))
    sx, sz = TFC_LIT_SHIFT
    add("n227_plates_a", 2560, 3080, 10000, (TFC_LENS[0] + sx, TFC_LENS[1] + sx, TFC_LENS[2] + sz, TFC_LENS[3] + sz), 0.003)
    bx, bz = [p[0] for p in BRK_POLY], [p[1] for p in BRK_POLY]
    add("n227_plates_b", 0, 0, 10000, (max(bx), min(bx), min(bz), max(bz)))
    add("n227_plates_b", 2816, 8, 8300, PLACARD)
    add("n227_plates_b", 2816, 1400, 8300, CO_CARD)
    return out


PLATES = _plates()


def plate_uv(x, z, cx=None, cz=None):
    """(sheet, u, v) of a point; (cx, cz) = a point inside the same plate when (x, z) lies on its edge"""
    cx, cz = (x if cx is None else cx), (z if cz is None else cz)
    for sheet, (px, py, w, h), (xl, xr, zb, zt) in PLATES:
        if xr <= cx <= xl and zb <= cz <= zt:
            return sheet, (px + (xl - x) / (xl - xr) * w) / PLATE_PX, 1 - (py + (zt - z) / (zt - zb) * h) / PLATE_PX
    return None


# ---------------------------------------------------------------- faces of airspeed, altimeter, rpm and compass (round 31)
# scales (value, angle clockwise from 12 o'clock): airspeed measured on the reference photo, rpm on the purchased dial
TACH_CAL = [(0, -130.0), (500, -95.0), (1000, -60.0), (2000, 9.7), (2500, 45.0), (2800, 65.0), (3500, 112.0)]
ASI_CAL = [(0, 0.0), (20, 12.0), (30, 33.0), (40, 62.0), (50, 91.0), (60, 122.0), (70, 153.0), (80, 180.0), (90, 200.0), (100, 218.0),
           (110, 236.0), (120, 253.0), (130, 268.0), (140, 283.0), (150, 298.0), (160, 313.0), (170, 328.0), (200, 358.0)]
FLIGHT_PX = 4096                                    # sheet da20_flight: (x, y, size in px, half width in metres)
FLIGHT = {"ASI": (0, 0, 1792, 0.0420), "ALT": (1792, 0, 1792, 0.0420), "RPM": (0, 1792, 1792, 0.0320)}
COMPASS_STRIP = (0, 3584, 4096, 512, 32.0)          # the whole card, 360 degrees wide, + - 32 degrees high

# pressure scales of the standby altimeter: two discs behind its windows. mm: radius of the numbers, half size of the artwork, distance
# of the disc centre from the dial centre; deg = turn for one inch of mercury; lo..hi = range of the knob (in Hg)
ALT_SCALE = dict(r=17.5, half=22.8, off=6.7, deg=96.0, lo=27.9, hi=31.4, arg=322)
