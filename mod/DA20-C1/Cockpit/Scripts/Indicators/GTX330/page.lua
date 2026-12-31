-- GTX 330 display: green LCD with dark characters, laid out from a photo of the unit in a DA20-C1 and the pictures of its Pilot's
-- Guide. Left: mode (ALT / ON / STBY / GND) over the reply symbol, IDENT or NO ADSB above; centre: squawk code; right: function display.
-- Text from Systems/xpdr.lua. Positions: x -1 .. 1 across the LCD, y -A .. A.
dofile(LockOn_Options.script_path .. "Indicators/da20_ind_defs.lua")
dofile(LockOn_Options.script_path .. "Indicators/display_sizes.lua")
HALF_W = DISPLAY_HALF_W.GTX
local A = ASPECT
-- letters of a given advance (screen units) instead of the font's own
local function wide(e, adv) e.stringdefs[2] = adv * HALF_W return e end
local function T(name, x, y, value, font, size, align, parent, param, adv, ctl)
    return wide(text(name, x, y, value, font, size, align, parent, param, ctl, 1, NOCLIP), adv)
end
-- (switched off nothing is drawn: every colour here shines by itself, and even the darkest green stands out at night)
grp("gtx_root", 0, 0, nil, { "DA20_XPDR_PWR" }, { vis(0) })
rect("gtx_bg", 0, 0, 2.0, 2 * A, "GTX_BG", "gtx_root", nil, nil, 1, NOCLIP)
-- ------------------------------------------------------------------ start-up page
grp("gtx_boot", 0, 0, "gtx_root", { "DA20_XPDR_BOOT" }, { vis(0) })
T("gtx_b1", 0, A * 0.50, "GTX 330ES", "GTX_FK", 0.082, "CenterCenter", "gtx_boot", nil, 0.074)
T("gtx_b2", 0, -A * 0.12, "SW Version 7.00", "GTX_FK", 0.050, "CenterCenter", "gtx_boot", nil, 0.043)
T("gtx_b3", 0, -A * 0.62, "Self Test In Progress", "GTX_FK", 0.050, "CenterCenter", "gtx_boot", nil, 0.043)
grp("gtx_main", 0, 0, "gtx_root", { "DA20_XPDR_BOOT" }, { { "parameter_in_range", 0, -0.5, 0.5 } })
-- ------------------------------------------------------------------ left: mode and reply symbol (R in a circle while the transponder answers)
T("gtx_ident", -0.97, A * 0.70, nil, "GTX_FK", 0.056, "LeftCenter", "gtx_main", "DA20_XPDR_IDENT", 0.047)
grp("gtx_noads", 0, 0, "gtx_main", { "DA20_XPDR_NOADS" }, { vis(0) })
for i, l in ipairs({ { -0.985, 0.94, -0.665, 0.94 }, { -0.985, 0.46, -0.665, 0.46 }, { -0.985, 0.46, -0.985, 0.94 }, { -0.665, 0.46, -0.665, 0.94 } }) do
    line("gtx_na" .. i, l[1], A * l[2], l[3], A * l[4], 0.008, "GTX_INK", "gtx_noads", nil, nil, 1, NOCLIP)
end
T("gtx_noads_t", -0.825, A * 0.70, "NO ADSB", "GTX_FK", 0.050, "CenterCenter", "gtx_noads", nil, 0.043)
T("gtx_mode", -0.97, A * 0.04, nil, "GTX_FK", 0.064, "LeftCenter", "gtx_main", "DA20_XPDR_MODE", 0.056)
grp("gtx_reply", -0.905, -A * 0.64, "gtx_main", { "DA20_XPDR_REPLY" }, { vis(0) })
for k = 0, 15 do
    local a0, a1 = math.rad(k * 22.5), math.rad((k + 1) * 22.5)
    line("gtx_rc" .. k, 0.042 * math.cos(a0), 0.042 * math.sin(a0), 0.042 * math.cos(a1), 0.042 * math.sin(a1), 0.009, "GTX_INK", "gtx_reply",
        nil, nil, 1, NOCLIP)
end
text("gtx_r", 0, 0, "R", "GTX_FK", 0.042, "CenterCenter", "gtx_reply", nil, nil, 1, NOCLIP)
-- ------------------------------------------------------------------ squawk code; the place that is entered next is a dark block with a light character
local CX, CADV = -0.217, 0.168
T("gtx_code", CX, -A * 0.02, nil, "GTX_FK", 0.200, "CenterCenter", "gtx_main", "DA20_XPDR_CODE", CADV)
grp("gtx_cur", CX - 2.5 * CADV, 0, "gtx_main", { "DA20_XPDR_CUR" }, { { "parameter_in_range", 0, 0.5, 4.5 }, { "move_left_right_using_parameter", 0, CADV } })
rect("gtx_cur_b", 0, 0, CADV * 0.98, 1.72 * A, "GTX_INK", "gtx_cur", nil, nil, 1, NOCLIP)
T("gtx_cur_c", 0, -A * 0.02, nil, "GTX_FB", 0.200, "CenterCenter", "gtx_cur", "DA20_XPDR_CURCH", CADV)
-- ------------------------------------------------------------------ right: function display. DA20_XPDR_FN: 1 label and value, 2 pressure altitude,
-- 3 altitude monitor, 4 temperature and density altitude, 5 bar, 6 count down time being entered
local FX, LY, VY, VS, VA = 0.615, A * 0.45, -A * 0.40, 0.108, 0.0745
local function FN(n) return { { "parameter_in_range", 0, n - 0.5, n + 0.5 } } end
T("gtx_flbl", FX, LY, nil, "GTX_FT", 0.062, "CenterCenter", "gtx_main", "DA20_XPDR_FLBL", 0.0565)
grp("gtx_f1", 0, 0, "gtx_main", { "DA20_XPDR_FN" }, FN(1))
T("gtx_fval", FX, VY, nil, "GTX_FK", VS, "CenterCenter", "gtx_f1", "DA20_XPDR_FL", VA)
grp("gtx_f2", 0, 0, "gtx_main", { "DA20_XPDR_FN" }, FN(2))
T("gtx_fl", 0.475, VY - 0.020, "FL", "GTX_FK", 0.064, "CenterCenter", "gtx_f2", nil, 0.056)
T("gtx_fln", 0.675, VY, nil, "GTX_FK", VS, "CenterCenter", "gtx_f2", "DA20_XPDR_V", 0.082)
-- trend arrow: 1 / 2 climbing slowly / fast, -1 / -2 descending
for _, s in ipairs({ { 1, 1 }, { 2, 1 }, { -1, -1 }, { -2, -1 } }) do
    local n, d = s[1], s[2]
    local big = math.abs(n) == 2
    local g = "gtx_tr" .. (n > 0 and "u" or "d") .. math.abs(n)
    grp(g, 0.875, VY, "gtx_f2", { "DA20_XPDR_TREND" }, { { "parameter_in_range", 0, n - 0.5, n + 0.5 } })
    local h, w = big and 0.060 or 0.036, big and 0.036 or 0.026
    poly(g .. "h", { { 0, d * h }, { d * w, 0 }, { -d * w, 0 } }, "GTX_INK", g, 0, 0, nil, nil, 1, NOCLIP)
    rect(g .. "s", 0, -d * h * 0.42, w * 0.62, h * 0.86, "GTX_INK", g, nil, nil, 1, NOCLIP)
end
grp("gtx_f3", 0, 0, "gtx_main", { "DA20_XPDR_FN" }, FN(3))
T("gtx_amn", 0.555, VY, nil, "GTX_FK", VS, "RightCenter", "gtx_f3", "DA20_XPDR_V", VA)
T("gtx_amf", 0.585, VY + 0.024, "f", "GTX_FK", 0.046, "CenterCenter", "gtx_f3", nil, 0.036)
T("gtx_amt", 0.597, VY - 0.022, "t", "GTX_FK", 0.046, "CenterCenter", "gtx_f3", nil, 0.036)
T("gtx_amw", 0.650, VY - 0.012, nil, "GTX_FK", 0.062, "LeftCenter", "gtx_f3", "DA20_XPDR_W", 0.0565)
grp("gtx_f4", 0, 0, "gtx_main", { "DA20_XPDR_FN" }, FN(4))
T("gtx_oal", 0.300, LY - 0.006, "OAT", "GTX_FK", 0.056, "LeftCenter", "gtx_f4", nil, 0.050)
T("gtx_oav", 0.880, LY - 0.004, nil, "GTX_FK", 0.100, "RightCenter", "gtx_f4", "DA20_XPDR_W", 0.076)
T("gtx_oac", 0.930, LY - 0.022, "C", "GTX_FK", 0.050, "CenterCenter", "gtx_f4", nil, 0.045)
T("gtx_dal", 0.265, VY - 0.018, "DALT", "GTX_FK", 0.056, "LeftCenter", "gtx_f4", nil, 0.050)
T("gtx_dav", 0.880, VY - 0.008, nil, "GTX_FK", 0.100, "RightCenter", "gtx_f4", "DA20_XPDR_V", 0.076)
T("gtx_daf", 0.905, VY + 0.016, "f", "GTX_FK", 0.046, "CenterCenter", "gtx_f4", nil, 0.036)
T("gtx_dat", 0.917, VY - 0.030, "t", "GTX_FK", 0.046, "CenterCenter", "gtx_f4", nil, 0.036)
grp("gtx_f5", 0, 0, "gtx_main", { "DA20_XPDR_FN" }, FN(5))
frame("gtx_bar", FX, VY, 0.61, 0.112, 0.010, "GTX_INK", "gtx_f5", nil, nil, 1, NOCLIP)
for k = 1, 10 do rect("gtx_bar" .. k, FX - 0.305 + 0.061 * (k - 0.5), VY, 0.061, 0.104, "GTX_INK", "gtx_f5", { "DA20_XPDR_BAR" }, { { "parameter_in_range", 0, k - 0.5, 99 } }, 1, NOCLIP) end
grp("gtx_f6", 0, 0, "gtx_main", { "DA20_XPDR_FN" }, FN(6))
T("gtx_cdt", FX, VY, nil, "GTX_FK", VS, "CenterCenter", "gtx_f6", "DA20_XPDR_FL", VA)
grp("gtx_cdc", FX - 4.5 * VA, VY, "gtx_f6", { "DA20_XPDR_CDC" }, { { "parameter_in_range", 0, 0.5, 8.5 }, { "move_left_right_using_parameter", 0, VA } })
rect("gtx_cdc_b", 0, 0, VA * 0.98, 0.84 * A, "GTX_INK", "gtx_cdc", nil, nil, 1, NOCLIP)
T("gtx_cdc_c", 0, 0, "-", "GTX_FB", VS, "CenterCenter", "gtx_cdc", nil, VA)
-- contrast below the middle of its bar: paler characters
for k = 1, 4 do rect("gtx_fade" .. k, 0, 0, 2.0, 2 * A, "GTX_FADE_" .. k, "gtx_root", { "DA20_XPDR_FADE" }, { { "parameter_in_range", 0, k - 0.5, k + 0.5 } }, 1, NOCLIP) end
-- dims by itself after dark, and with its DISPLAY page
dimmer("gtx", "DA20_XPDR_DIM", "gtx_root", A)
