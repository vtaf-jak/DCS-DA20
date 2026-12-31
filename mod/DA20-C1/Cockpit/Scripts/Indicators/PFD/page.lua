-- G500 PFD (left half of the GDU 620), driven by Systems/g500.lua. Arranged after the figures of the G500/G600 Pilot's Guide 190-00601-02
-- Rev. N (software 7), measured from "PFD Description"; details from 190-01102-02 Rev. E.
-- Display units: x -1 .. 1, y -A .. A with A = 4/3. The attitude fills the whole display, the tapes lie over it and let it shine through.
-- Rolling digits and tapes are drawn inside windows (clipping level 2), see open_win in gdu_draw.lua.
CLIP_BASE = 0                                       -- clipping levels 1 and 2, see da20_ind_defs.lua
dofile(LockOn_Options.script_path .. "Indicators/da20_ind_defs.lua")
dofile(LockOn_Options.script_path .. "Indicators/display_sizes.lua")
dofile(LockOn_Options.script_path .. "Indicators/gdu_draw.lua")
HALF_W = DISPLAY_HALF_W.PFD
MIN_LINE = 0.009
local A = ASPECT
local CMP = h_clip_relations.COMPARE
local sin, cos, rad = math.sin, math.cos, math.rad

local CX, AY = -0.041, 0.452            -- aircraft symbol of the attitude indicator
local HX, HY, HR = -0.043, -0.687, 0.505       -- HSI: middle, radius of the card
local TOP = A - 0.10                    -- lower edge of the navigation status bar
local PK = 3.00                         -- display units per radian of pitch (5 deg = 0.26, measured on the G500 of the reference aircraft)
local T_TOP, T_BOT = 1.0325, -0.128     -- tapes
local FR = "GDU_FRAME"

-- ------------------------------------------------------------------ helpers
local function r2(name, cx, cy, w, h, mat, parent) return rect(name, cx, cy, w, h, mat, parent, nil, nil, 2, CMP) end
local function p2(name, verts, mat, parent) return poly(name, verts, mat, parent, 0, 0, nil, nil, 2, CMP) end
local function l2(name, x1, y1, x2, y2, w, mat, parent) return line(name, x1, y1, x2, y2, w, mat, parent, nil, nil, 2, CMP) end
local function up(name, x, y, parent, p, k) return grp(name, x, y, parent, { p }, { { "move_up_down_using_parameter", 0, k } }) end
-- black field with a thin light frame; its corners are given
local function pane(name, pts, parent, mat)
    poly(name .. "_b", pts, mat or "GDU_K", parent)
    for i = 1, #pts do local p, q = pts[i], pts[i % #pts + 1]; line(name .. "_l" .. i, p[1], p[2], q[1], q[2], 0.007, FR, parent) end
end
local function field(name, x0, y0, x1, y1, parent) pane(name, { { x0, y0 }, { x0, y1 }, { x1, y1 }, { x1, y0 } }, parent) end
-- one figure of a readout: the digits 0-9 on a strip that slides behind a window. param: position 0 .. 10 (10 = the next 0).
-- dir 1: higher digits above (they come down as the value grows), -1: mirrored, for altitudes below sea level.
-- gate: { parameter, from, to } shows the strip; zero: { parameter, from } shows a 0 (none = leading zeros stay blank)
local function digit_strip(name, x, y, parent, param, pitch, size, col, dir, gate, zero)
    local params, ctrl = { param }, { { "move_up_down_using_parameter", 0, -pitch * dir } }
    if gate then params[2] = gate[1]; ctrl[2] = { "parameter_in_range", 1, gate[2], gate[3] } end
    grp(name, x, y, parent, params, ctrl)
    for k = 0, 10 do
        if k > 0 then word(name .. "_" .. k, 0, k * pitch * dir, tostring(k % 10), col, "CenterCenter", name, nil, size)
        elseif zero then
            grp(name .. "_z", 0, 0, name, { zero[1] }, { { "parameter_in_range", 0, zero[2], 1000000 } })
            word(name .. "_0", 0, 0, "0", col, "CenterCenter", name .. "_z", nil, size)
        end
    end
end

-- ------------------------------------------------------------------ power, start
grp("pfd_root", 0, 0, nil, { "G500_PWR" }, { vis(0) })
mask_rect("pfd_mask", 0, 0, 2.0, 2 * A, "pfd_root", h_clip_relations.REWRITE_LEVEL, 1)
rect("pfd_bg", 0, 0, 2.0, 2 * A, "GDU_K", "pfd_root")
grp("pfd_splash", 0, 0, "pfd_root", { "G500_SPLASH" }, { vis(0) })
word("splash_g500", 0, 0.08, "G500", "W", "CenterCenter", "pfd_splash", nil, 0.16)
word("splash_ver", 0, -0.30, "INITIALIZING SYSTEM", "W", "CenterCenter", "pfd_splash", nil, 0.056)
grp("pfd_run", 0, 0, "pfd_root", { "G500_RUN" }, { vis(0) })

-- ================================================================== attitude
grp("att_ok", 0, 0, "pfd_run", { "G500_AHRS_OK" }, { vis(0) })
grp("att_roll", CX, AY, "att_ok", { "PFD_ROLL" }, { { "rotate_using_parameter", 0, 1 } })
up("att_pitch", 0, 0, "att_roll", "PFD_PITCH", -PK)
rect("sky", 0, 3.0, 7.0, 6.0, "G500_SKY", "att_pitch")
for k = 1, 6 do rect("sky_haze" .. k, 0, 0.30 * k / 6 / 2, 7.0, 0.30 * k / 6, "G500_SKY_HAZE", "att_pitch") end                 -- the sky lightens towards the horizon
rect("ground", 0, -3.0, 7.0, 6.0, "G500_GROUND", "att_pitch")
for k = 1, 6 do rect("gnd_haze" .. k, 0, -0.30 * k / 6 / 2, 7.0, 0.30 * k / 6, "G500_GROUND_HAZE", "att_pitch") end              -- and so does the ground
rect("horizon", 0, 0, 7.0, 0.012, "GDU_W", "att_pitch")
-- pitch scale: every 10 deg to 80 and every 5 deg from 25 down to 45 up numbered, 2.5 deg within 20
local LX0, LX1, LY0, LY1 = CX - 0.37, CX + 0.37, -0.010, 1.022
open_win("ladder", LX0, LY0, LX1, LY1, "att_ok")
grp("lad_roll", CX, AY, "att_ok", { "PFD_ROLL" }, { { "rotate_using_parameter", 0, 1 } })
up("lad_pitch", 0, 0, "lad_roll", "PFD_PITCH", -PK)
for p = -80, 80, 2.5 do
    local major, mid = p % 10 == 0, p % 5 == 0
    if p ~= 0 and (major or (mid and p >= -25 and p <= 45) or (p >= -20 and p <= 20)) then
        local y = rad(p) * PK
        r2("pl_" .. p, 0, y, major and 0.37 or (mid and 0.19 or 0.10), 0.009, "GDU_W", "lad_pitch")
        if mid then for _, s in ipairs({ -1, 1 }) do edged("plt_" .. s .. "_" .. p, s * (major and 0.250 or 0.150), y, tostring(math.abs(p)), "W", "CenterCenter", "lad_pitch", nil, 0.058) end end
    end
end
-- far from level: red chevrons that point back to the horizon
for i, q in ipairs({ { 50, 1 }, { 57, 1 }, { 64, 1 }, { 71, 1 }, { 78, 1 }, { -30, -1 }, { -37, -1 }, { -44, -1 }, { -51, -1 }, { -58, -1 }, { -65, -1 }, { -72, -1 }, { -79, -1 } }) do
    local y, s = rad(q[1]) * PK, q[2]
    local h = 0.25 * s
    for _, m in ipairs({ -1, 1 }) do p2("chev" .. i .. "_" .. m, { { 0, y }, { m * 0.079, y }, { m * 0.131, y + h }, { m * 0.050, y + h }, { 0, y + h * 0.50 } }, "GDU_R", "lad_pitch") end
end
close_win("ladder", LX0, LY0, LX1, LY1, "att_ok")
-- roll pointer with the slip bar
local RR = 0.702
grp("roll_ptr", CX, AY, "att_ok", { "PFD_ROLL" }, { { "rotate_using_parameter", 0, 1 } })
poly("roll_tri", { { 0, RR - 0.010 }, { 0.036, RR - 0.076 }, { -0.036, RR - 0.076 } }, "GDU_W", "roll_ptr")
grp("slip_brick", 0, RR - 0.100, "roll_ptr", { "PFD_SLIP" }, { { "move_left_right_using_parameter", 0, 0.11 } })
poly("slip_b", { { -0.045, 0.013 }, { 0.045, 0.013 }, { 0.055, -0.013 }, { -0.055, -0.013 } }, "GDU_W", "slip_brick")
-- no attitude: black, the pointers in the middle; red cross when it has failed
grp("att_fail", 0, 0, "pfd_run", { "G500_AHRS_FAIL" }, { vis(0) })
rect("att_fail_bg", 0, 0, 2.0, 2 * A, "GDU_K", "att_fail")
poly("att_fail_t", { { CX, AY + RR - 0.010 }, { CX + 0.036, AY + RR - 0.076 }, { CX - 0.036, AY + RR - 0.076 } }, "GDU_W", "att_fail")
grp("att_x", 0, 0, "att_fail", { "PFD_ATT_X" }, { vis(0) })
line("att_x1", -0.72, 0.0, 0.615, 1.20, 0.012, "GDU_R", "att_x"); line("att_x2", -0.72, 1.20, 0.615, 0.0, 0.012, "GDU_R", "att_x")
word("att_msg", CX, AY + 0.205, nil, "Y", "CenterCenter", "att_fail", "PFD_MSG_TXT", 0.058)
-- roll scale and aircraft symbol
band("rs_arc", CX, AY, RR, 0.009, "GDU_W", "pfd_run", 30, 150, 40)
for _, a in ipairs({ -60, -45, -30, -20, -10, 10, 20, 30, 45, 60 }) do
    local t, l = rad(90 + a), (a == 30 or a == -30 or a == 60 or a == -60) and 0.078 or 0.054
    line("rs_" .. a, CX + RR * cos(t), AY + RR * sin(t), CX + (RR + l) * cos(t), AY + (RR + l) * sin(t), 0.010, "GDU_W", "pfd_run")
end
poly("rs_zero", { { CX, AY + RR + 0.010 }, { CX - 0.034, AY + RR + 0.066 }, { CX + 0.034, AY + RR + 0.066 } }, "GDU_W", "pfd_run")
for _, s in ipairs({ -1, 1 }) do
    poly("acft_k" .. s, { { CX, AY + 0.006 }, { CX + s * 0.306, AY - 0.115 }, { CX + s * 0.143, AY - 0.115 }, { CX, AY - 0.014 } }, "GDU_K", "pfd_run")
    poly("acft_y" .. s, { { CX + s * 0.012, AY - 0.006 }, { CX + s * 0.282, AY - 0.106 }, { CX + s * 0.200, AY - 0.106 } }, "GDU_Y", "pfd_run")
    poly("acft_o" .. s, { { CX + s * 0.012, AY - 0.006 }, { CX + s * 0.200, AY - 0.106 }, { CX + s * 0.152, AY - 0.106 } }, "GDU_OLIVE", "pfd_run")
end
for i, q in ipairs({ { -0.731, -0.568 }, { 0.626, 0.486 } }) do
    local x0, x1, s = q[1], q[2], i == 1 and -1 or 1
    poly("wing_k" .. i, { { x0, AY + 0.020 }, { x1 + s * 0.018, AY + 0.020 }, { x1, AY }, { x1 + s * 0.018, AY - 0.020 }, { x0, AY - 0.020 } }, "GDU_K", "pfd_run")
    poly("wing_y" .. i, { { x0, AY + 0.012 }, { x1 + s * 0.022, AY + 0.012 }, { x1 + s * 0.010, AY }, { x1 + s * 0.022, AY - 0.012 }, { x0, AY - 0.012 } }, "GDU_Y", "pfd_run")
end

-- ================================================================== navigation status, style 1: bar across the top
when("nb1", "pfd_run", "PFD_NB1", 1)
area("top_bar", -1, TOP, 1, A, "GDU_K", "nb1"); line("top_ln", -1, TOP, 1, TOP, 0.009, "GDU_DIMEDGE", "nb1")
local NY = A - 0.051
for _, q in ipairs({ { "PFD_CDI_GPS", "M" }, { "PFD_CDI_VLOC", "G" } }) do      -- source: magenta GPS, green VOR and localizer
    when("nb_s" .. q[2], "nb1", q[1], 1); word("nb_src" .. q[2], -0.985, NY, nil, q[2], "LeftCenter", "nb_s" .. q[2], "PFD_NB_SRC", 0.056)
end
word("nb_wpt_l", -0.725, NY - 0.004, "WPT", "W", "LeftCenter", "nb1", nil, 0.047); word("nb_wpt", -0.607, NY, nil, "M", "LeftCenter", "nb1", "PFD_NB_WPT", 0.056)
word("nb_dis_l", -0.300, NY - 0.004, "DIS", "W", "LeftCenter", "nb1", nil, 0.047); word("nb_dis", -0.182, NY, nil, "M", "LeftCenter", "nb1", "PFD_NB_DIS", 0.056)
word("nb_dtk_l", 0.190, NY - 0.004, "DTK", "W", "LeftCenter", "nb1", nil, 0.047); word("nb_dtk", 0.308, NY, nil, "M", "LeftCenter", "nb1", "PFD_NB_DTK", 0.056)
word("nb_trk_l", 0.630, NY - 0.004, "TRK", "W", "LeftCenter", "nb1", nil, 0.047); word("nb_trk", 0.748, NY, nil, "M", "LeftCenter", "nb1", "PFD_NB_TRK", 0.056)

-- ================================================================== airspeed
local SX1 = -0.731                       -- right edge of the tape
local KIAS = (T_TOP - T_BOT) / 60        -- 60 kt from top to bottom
grp("ias", 0, 0, "pfd_run", { "G500_ADC_OK" }, { vis(0) })
area("ias_bg", -1, T_BOT, SX1, T_TOP, "G500_TAPE_BG", "ias")
local WX1 = SX1 + 0.090                  -- the window reaches over the reference marks beside the tape
open_win("ias_w", -1, T_BOT, WX1, T_TOP, "ias")
up("ias_tape", SX1, AY, "ias", "PFD_IAS", -KIAS)
local function mark(name, s0, s1, x0, x1, mat) r2(name, (x0 + x1) / 2, (s0 + s1) / 2 * KIAS, x1 - x0, (s1 - s0) * KIAS, mat, "ias_tape") end
local B0, B1 = -0.040, -0.002
mark("b_red_lo", 20, 34, B0, B1, "GDU_R")                                    -- below the stall speed in landing configuration
mark("b_white", 34, 42, B0, B1, "GDU_W"); mark("b_white2", 42, 78, B0, (B0 + B1) / 2, "GDU_W")      -- flap operating range (VS0 34 .. VFE 78)
mark("b_green2", 42, 78, (B0 + B1) / 2, B1, "GDU_TAPEG"); mark("b_green", 78, 118, B0, B1, "GDU_TAPEG")       -- normal operating range (VS1 42 .. VNO 118)
mark("b_yellow", 118, 164, B0, B1, "GDU_Y")                                  -- caution range (.. VNE 164)
mark("b_red_hi", 164, 245, B0, B1, "GDU_R")                                  -- barber pole
for k = 0, 15 do
    local y, h, w = (164 + k * 5) * KIAS, 2.3 * KIAS, B1 - B0
    p2("b_wht_hi" .. k, { { B0, y }, { B0, y + h }, { B1, y + h + w }, { B1, y + w } }, "GDU_W", "ias_tape")
end
for s = 20, 240, 5 do
    local major = s % 10 == 0
    r2("ias_t" .. s, major and -0.037 or -0.021, s * KIAS, major and 0.070 or 0.038, 0.009, "GDU_W", "ias_tape")
    if major then word("ias_n" .. s, -0.086, s * KIAS, tostring(s), "W", "RightCenter", "ias_tape", nil, 0.061) end
end
line("ias_edge", SX1, T_BOT, SX1, T_TOP, 0.009, "GDU_W", "ias", nil, nil, 2, CMP)
-- reference speeds (G best glide, R rotation, X, Y): marks beside the tape
local function flag(name, y, parent, letter, param)
    pane(name, { { 0.014, y }, { 0.034, y + 0.030 }, { 0.082, y + 0.030 }, { 0.082, y - 0.030 }, { 0.034, y - 0.030 } }, parent)
    word(name .. "_t", 0.056, y, letter, "C", "CenterCenter", parent, param, 0.046)
end
local function flag2(name, parent, letter)                 -- (the same inside the window)
    p2(name .. "_b", { { 0.014, 0 }, { 0.034, 0.030 }, { 0.082, 0.030 }, { 0.082, -0.030 }, { 0.034, -0.030 } }, "GDU_K", parent)
    word(name .. "_t", 0.056, 0, letter, "C", "CenterCenter", parent, nil, 0.046)
end
for i, l in ipairs({ "G", "R", "X", "Y" }) do
    grp("vref" .. i, 0, 0, "ias_tape", { "PFD_VREF" .. i, "PFD_VREF" .. i .. "_ON" }, { { "move_up_down_using_parameter", 0, KIAS }, { "parameter_in_range", 1, 0.5, 1.5 } })
    flag2("vref_f" .. i, "vref" .. i, l)
end
-- trend: the speed in 6 seconds
local TRW = 0.012
grp("ias_trend", SX1 + 0.011, AY, "ias")
for k = 1, 20 do
    local lo = (k - 1) * 2 + 0.5
    rect("ias_tu" .. k, 0, (k - 0.5) * 2 * KIAS, TRW, 2 * KIAS + 0.002, "GDU_M", "ias_trend", { "PFD_IAS_TREND" }, { { "parameter_in_range", 0, lo, 999 } }, 2, CMP)
    rect("ias_td" .. k, 0, -(k - 0.5) * 2 * KIAS, TRW, 2 * KIAS + 0.002, "GDU_M", "ias_trend", { "PFD_IAS_TREND" }, { { "parameter_in_range", 0, -999, -lo } }, 2, CMP)
end
close_win("ias_w", -1, T_BOT, WX1, T_TOP, "ias")
-- standing: the reference speeds in a list at the foot of the tape
when("vl", "ias", "PFD_VL", 1)
for i = 1, 4 do
    local y = T_BOT + 0.059 + (4 - i) * 0.0887
    grp("vl" .. i, SX1, 0, "vl", { "PFD_VL" .. i }, { vis(0) })
    word("vl_v" .. i, -0.030, y, nil, "C", "RightCenter", "vl" .. i, "PFD_VL" .. i .. "_V", 0.056)
    flag("vl_f" .. i, y, "vl" .. i, nil, "PFD_VL" .. i .. "_F")
end
-- pointer: hundreds and tens stand still and turn on, the ones roll
local IX1, IH, IDW, IDH = -0.768, 0.082, 0.072, 0.126
local function box_poly(e) return { { -1 - e, AY - IH - e }, { -1 - e, AY + IH + e }, { IX1 - IDW - e, AY + IH + e }, { IX1 - IDW - e, AY + IDH + e }, { IX1 + e, AY + IDH + e }, { IX1 + e, AY + 0.028 + e * 0.4 }, { SX1 - 0.006 + e * 1.3, AY },
    { IX1 + e, AY - 0.028 - e * 0.4 }, { IX1 + e, AY - IDH - e }, { IX1 - IDW - e, AY - IDH - e }, { IX1 - IDW - e, AY - IH - e } } end
local function shape(name, pts, mid, mat, parent)              -- a shape all of whose corners are seen from the point mid
    local v = { mid }
    for _, p in ipairs(pts) do v[#v + 1] = p end
    v[#v + 1] = pts[1]
    return poly(name, v, mat, parent)
end
shape("ias_boxw", box_poly(0.007), { IX1 - IDW / 2, AY }, FR, "ias"); shape("ias_box", box_poly(0), { IX1 - IDW / 2, AY }, "GDU_K", "ias")
grp("ias_none_v", 0, 0, "ias", { "PFD_IAS_DRUM" }, { { "parameter_in_range", 0, -0.5, 0.5 } })
word("ias_none", -0.780, AY, "---", "W", "RightCenter", "ias_none_v", nil, 0.082)       -- below 20 kt
grp("ias_drum_v", 0, 0, "ias", { "PFD_IAS_DRUM" }, { vis(0) })
local DX, DP, BIG = IX1 - IDW / 2, 0.112, 0.135           -- the rolling ones, distance of two of them, distance of two digits of the others
local COLS = { "W", "Y", "R" }
open_win("ias_bw", -0.995, AY - IH, IX1 - IDW, AY + IH, "ias_drum_v")
for ci, c in ipairs(COLS) do
    local gate = { "PFD_IAS_COL", ci - 1.5, ci - 0.5 }
    digit_strip("ias_ten" .. ci, DX - 0.071, AY, "ias_drum_v", "PFD_IAS_T", BIG, 0.090, c, 1, gate, { "PFD_IAS", 99.99 })
    digit_strip("ias_hun" .. ci, DX - 0.142, AY, "ias_drum_v", "PFD_IAS_H", BIG, 0.090, c, 1, gate)
end
close_win("ias_bw", -0.995, AY - IH, IX1 - IDW, AY + IH, "ias_drum_v")
open_win("ias_dw", IX1 - IDW, AY - IDH, IX1, AY + IDH, "ias_drum_v")
for ci, c in ipairs(COLS) do
    grp("ias_drum" .. ci, DX, AY, "ias_drum_v", { "PFD_IAS_ONES", "PFD_IAS_COL" }, { { "move_up_down_using_parameter", 0, -DP }, { "parameter_in_range", 1, ci - 1.5, ci - 0.5 } })
    for k = -2, 12 do word("ias_d" .. ci .. "_" .. k, 0, k * DP, tostring(k % 10), c, "CenterCenter", "ias_drum" .. ci, nil, 0.090) end
end
close_win("ias_dw", IX1 - IDW, AY - IDH, IX1, AY + IDH, "ias_drum_v")
-- ground speed above, true airspeed and units below
field("gs_box", -1, T_TOP, SX1, 1.120, "pfd_run")
word("gs_l", -0.986, 1.073, "GS", "W", "LeftCenter", "pfd_run", nil, 0.046); word("gs_v", SX1 - 0.012, 1.076, nil, "W", "RightCenter", "pfd_run", "PFD_GS_V", 0.058)
grp("dcl", 0, 0, "pfd_run", { "PFD_NODCL" }, { vis(0) })          -- what follows is taken away in an extreme attitude
field("tas_box", -1, -0.218, SX1, -0.132, "dcl")
word("tas_l", -0.986, -0.178, "TAS", "W", "LeftCenter", "dcl", nil, 0.044); word("tas_v", SX1 - 0.012, -0.175, nil, "W", "RightCenter", "dcl", "PFD_TAS_V", 0.058)
field("kts_box", -1, -0.316, SX1, -0.226, "dcl")
word("kts_l", (SX1 - 1) / 2, -0.271, "KNOTS", "W", "CenterCenter", "dcl", nil, 0.052)
grp("ias_fail", 0, 0, "pfd_run", { "G500_ADC_FAIL" }, { vis(0) })
field("ias_fail_bg", -1, T_BOT, SX1, T_TOP, "ias_fail")
line("ias_x1", -0.99, T_BOT + 0.01, SX1 - 0.01, T_TOP - 0.01, 0.012, "GDU_R", "ias_fail"); line("ias_x2", -0.99, T_TOP - 0.01, SX1 - 0.01, T_BOT + 0.01, 0.012, "GDU_R", "ias_fail")

-- ================================================================== altitude
local LX = 0.626                         -- left edge of the tape
local KALT = (T_TOP - T_BOT) / 500       -- 500 ft from top to bottom
grp("alt", 0, 0, "pfd_run", { "G500_ADC_OK" }, { vis(0) })
area("alt_bg", LX, T_BOT, 1, T_TOP, "G500_TAPE_BG", "alt")
open_win("alt_w", LX - 0.004, T_BOT, 1, T_TOP, "alt")
up("alt_tape", LX, AY, "alt", "PFD_ALT", -KALT)
for a = -1000, 18000, 20 do
    local y = a * KALT
    if a % 100 == 0 then
        r2("alt_t" .. a, 0.034, y, 0.052, 0.009, "GDU_W", "alt_tape")
        -- thousands large, the rest smaller
        if a >= 1000 then
            word("alt_k" .. a, 0.198, y, tostring(math.floor(a / 1000)), "W", "RightCenter", "alt_tape", nil, 0.066)
            word("alt_n" .. a, 0.198, y, string.format("%03d", a % 1000), "W", "LeftCenter", "alt_tape", nil, 0.055)
        else word("alt_n" .. a, 0.198 + 0.1284, y, tostring(a), "W", "RightCenter", "alt_tape", nil, 0.055) end
    else r2("alt_m" .. a, 0.021, y, 0.030, 0.009, "GDU_W", "alt_tape") end
end
line("alt_edge", LX, T_BOT, LX, T_TOP, 0.009, "GDU_W", "alt", nil, nil, 2, CMP)
up("alt_bug", LX, AY, "alt", "PFD_ALTBUG_REL", KALT)
p2("alt_bug_p", { { 0, 0 }, { 0, 0.080 }, { 0.050, 0.080 }, { 0.050, 0.026 }, { 0.020, 0 }, { 0.050, -0.026 }, { 0.050, -0.080 }, { 0, -0.080 }, { 0, 0 } }, "GDU_C", "alt_bug")
-- minimums: bracket on the tape
grp("mins_bug", LX + 0.010, AY, "alt", { "PFD_MIN_REL", "PFD_MIN_BUG" }, { { "move_up_down_using_parameter", 0, KALT }, { "parameter_in_range", 1, 0.5, 1.5 } })
for st, m in pairs({ [1] = "GDU_C", [2] = "GDU_W", [3] = "GDU_Y" }) do
    grp("mins_b" .. st, 0, 0, "mins_bug", { "PFD_MIN_STATE" }, { { "parameter_in_range", 0, st - 0.5, st + 0.5 } })
    for _, s in ipairs({ -1, 1 }) do l2("mins_c" .. st .. s, 0.036, s * 0.072, 0.036, s * 0.024, 0.012, m, "mins_b" .. st); l2("mins_d" .. st .. s, 0.036, s * 0.026, 0.002, 0, 0.012, m, "mins_b" .. st) end
end
grp("alt_trend", LX + 0.009, AY, "alt")
for k = 1, 20 do
    local lo = (k - 1) * 20 + 5
    rect("alt_tu" .. k, 0, (k - 0.5) * 20 * KALT, TRW, 20 * KALT + 0.002, "GDU_M", "alt_trend", { "PFD_ALT_TREND" }, { { "parameter_in_range", 0, lo, 99999 } }, 2, CMP)
    rect("alt_td" .. k, 0, -(k - 0.5) * 20 * KALT, TRW, 20 * KALT + 0.002, "GDU_M", "alt_trend", { "PFD_ALT_TREND" }, { { "parameter_in_range", 0, -99999, -lo } }, 2, CMP)
end
close_win("alt_w", LX - 0.004, T_BOT, 1, T_TOP, "alt")
-- pointer: hundreds and thousands stand still and turn on, the last two figures roll in steps of 20 ft
local PX0, PDX, PH, PDH = 0.673, 0.880, 0.070, 0.128
local function alt_poly(e) return { { LX + 0.006 - e * 1.3, AY }, { PX0 - e, AY + 0.028 + e * 0.4 }, { PX0 - e, AY + PH + e }, { PDX - e, AY + PH + e }, { PDX - e, AY + PDH + e }, { 1 + e, AY + PDH + e }, { 1 + e, AY - PDH - e },
    { PDX - e, AY - PDH - e }, { PDX - e, AY - PH - e }, { PX0 - e, AY - PH - e }, { PX0 - e, AY - 0.028 - e * 0.4 } } end
shape("alt_boxw", alt_poly(0.007), { 0.94, AY }, FR, "alt"); shape("alt_box", alt_poly(0), { 0.94, AY }, "GDU_K", "alt")
local AHX, DRUM = { 0.849, 0.786, 0.716 }, 0.096          -- hundreds, thousands, ten thousands
open_win("alt_hw", 0.678, AY - PH, PDX, AY + PH, "alt")
for i, dir in ipairs({ 1, -1 }) do      -- above and below sea level
    local gate = { "PFD_ALT_NEG", i - 1.5, i - 0.5 }
    digit_strip("alt_hun" .. i, AHX[1], AY, "alt", "PFD_ALT_H", BIG, 0.074, "W", dir, gate, { "PFD_ALT_ABS", 999.99 })
    digit_strip("alt_tho" .. i, AHX[2], AY, "alt", "PFD_ALT_K", BIG, 0.090, "W", dir, gate, { "PFD_ALT_ABS", 9999.99 })
    if dir == 1 then digit_strip("alt_ten" .. i, AHX[3], AY, "alt", "PFD_ALT_TK", BIG, 0.090, "W", dir, gate) end
end
close_win("alt_hw", 0.678, AY - PH, PDX, AY + PH, "alt")
for i, r in ipairs({ { -80, -0.5 }, { -980, -80 }, { -99999, -980 } }) do       -- minus sign left of the first figure
    grp("alt_neg" .. i, 0, 0, "alt", { "PFD_ALT" }, { { "parameter_in_range", 0, r[1], r[2] } })
    word("alt_minus" .. i, AHX[i], AY, "-", "W", "CenterCenter", "alt_neg" .. i, nil, 0.080)
end
open_win("alt_bw", PDX, AY - PDH, 1, AY + PDH, "alt")
for i, dir in ipairs({ 1, -1 }) do
    local g = "alt_drum" .. i
    grp(g, 0.938, AY, "alt", { "PFD_ALT_TENS", "PFD_ALT_NEG" }, { { "move_up_down_using_parameter", 0, -DRUM * dir }, { "parameter_in_range", 1, i - 1.5, i - 0.5 } })
    for k = 0, 7 do word(g .. "_" .. k, 0, k * DRUM * dir, string.format("%02d", (k % 5) * 20), "W", "CenterCenter", g, nil, 0.074) end
    -- on the other side of 00: 80, 60 .. of the hundred before, or 20, 40 .. across sea level
    grp(g .. "_h", 0, 0, g, { "PFD_ALT_ABS" }, { { "parameter_in_range", 0, 100, 1000000 } })
    grp(g .. "_s", 0, 0, g, { "PFD_ALT_ABS" }, { { "parameter_in_range", 0, -1, 99.999 } })
    for k = 1, 2 do
        word(g .. "_h" .. k, 0, -k * DRUM * dir, tostring(100 - 20 * k), "W", "CenterCenter", g .. "_h", nil, 0.074)
        word(g .. "_s" .. k, 0, -k * DRUM * dir, tostring(20 * k), "W", "CenterCenter", g .. "_s", nil, 0.074)
    end
end
close_win("alt_bw", PDX, AY - PDH, 1, AY + PDH, "alt")
grp("alt_fail", 0, 0, "pfd_run", { "G500_ADC_FAIL" }, { vis(0) })
field("alt_fail_bg", LX, T_BOT, 1, T_TOP, "alt_fail")
line("alt_x1", LX + 0.01, T_BOT + 0.01, 0.99, T_TOP - 0.01, 0.012, "GDU_R", "alt_fail"); line("alt_x2", LX + 0.01, T_TOP - 0.01, 0.99, T_BOT + 0.01, 0.012, "GDU_R", "alt_fail")
-- selected altitude above the tape: cyan; passing 1000 ft before it black on cyan, from 200 ft on cyan again, both flashing for 5 s; yellow
-- when it was left by more than 200 ft
field("altsel", LX, T_TOP, 1, 1.120, "dcl")
grp("altsel_show", 0, 0, "dcl", { "PFD_ALTSEL_SHOW" }, { vis(0) })
grp("altsel_m1", 0, 0, "altsel_show", { "PFD_ALTSEL_MODE" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
area("altsel_cy", LX + 0.005, T_TOP + 0.005, 0.996, 1.115, "GDU_C", "altsel_m1")
for m, c in pairs({ [0] = "C", [1] = "K", [2] = "C", [3] = "Y" }) do
    local g = "altsel_t" .. m
    grp(g, 0, 0, "altsel_show", { "PFD_ALTSEL_MODE" }, { { "parameter_in_range", 0, m - 0.5, m + 0.5 } })
    word("altsel_k" .. m, 0.855, 1.077, nil, c, "RightCenter", g, "PFD_ALTSEL_K", 0.070); word("altsel_h" .. m, 0.855, 1.074, nil, c, "LeftCenter", g, "PFD_ALTSEL_H", 0.058)
    local x, y = LX + 0.018, 1.076
    poly("altsel_b" .. m, { { x, y }, { x, y + 0.029 }, { x + 0.030, y + 0.029 }, { x + 0.030, y + 0.012 }, { x + 0.012, y }, { x + 0.030, y - 0.012 }, { x + 0.030, y - 0.029 }, { x, y - 0.029 }, { x, y } }, "GDU_" .. c, g)
end
-- barometric setting
field("baro", LX, -0.218, 1, -0.136, "dcl")
word("baro_val", (LX + 1) / 2, -0.177, nil, "C", "CenterCenter", "dcl", "PFD_BARO_TXT", 0.056)
-- minimums (box beside it): cyan, white within 100 ft, yellow when they are reached
when("mins", "dcl", "PFD_MIN_BUG", 1)
pane("minsb", { { 0.262, -0.077 }, { 0.602, -0.077 }, { 0.602, -0.300 }, { 0.425, -0.300 }, { 0.350, -0.232 }, { 0.262, -0.168 } }, "mins")
for st, c in pairs({ [1] = "C", [2] = "W", [3] = "Y" }) do
    grp("mins_t" .. st, 0, 0, "mins", { "PFD_MIN_STATE" }, { { "parameter_in_range", 0, st - 0.5, st + 0.5 } })
    word("mins_k" .. st, 0.458, -0.125, nil, c, "RightCenter", "mins_t" .. st, "PFD_MIN_K", 0.066); word("mins_h" .. st, 0.458, -0.128, nil, c, "LeftCenter", "mins_t" .. st, "PFD_MIN_H", 0.057)
end
word("mins_l1", 0.588, -0.198, "BARO", "W", "RightCenter", "mins", nil, 0.047); word("mins_l2", 0.588, -0.260, "MIN", "W", "RightCenter", "mins", nil, 0.047)

-- ================================================================== vertical speed
local VX, V_TOP, V_BOT, VY, KVS = 0.766, -0.271, -1.109, -0.689, 0.000186         -- (+-2000 ft/min)
grp("vsi", 0, 0, "pfd_run", { "G500_ADC_OK" }, { vis(0) })
area("vsi_bg", VX, V_BOT, 1, V_TOP, "G500_TAPE_BG", "vsi")
ring4("vsi_f", VX, V_BOT, 0.998, V_TOP, 0.007, FR, "vsi")
for v = -2000, 2000, 500 do
    local major = v % 1000 == 0
    rect("vsi_t" .. v, VX + (major and 0.034 or 0.024), VY + v * KVS, major and 0.050 or 0.030, 0.009, "GDU_W", "vsi")
    if major then word("vsi_n" .. v, 0.900, VY + v * KVS, tostring(math.abs(v / 1000)), "W", "CenterCenter", "vsi", nil, 0.058) end
end
up("vsi_bug", VX + 0.006, VY, "vsi", "PFD_VSBUG", KVS)
poly("vsi_bug_p", { { 0, 0 }, { 0, 0.044 }, { 0.036, 0.044 }, { 0.036, 0.016 }, { 0.014, 0 }, { 0.036, -0.016 }, { 0.036, -0.044 }, { 0, -0.044 }, { 0, 0 } }, "GDU_C", "vsi_bug")
up("vsi_ptr", VX, VY, "vsi", "PFD_VS", KVS)
local function vs_poly(e) return { { 0.013 - e * 1.4, 0 }, { 0.060 - e * 0.5, 0.043 + e }, { 0.228 + e, 0.043 + e }, { 0.228 + e, -0.043 - e }, { 0.060 - e * 0.5, -0.043 - e } } end
poly("vsi_ptr_w", vs_poly(0.007), FR, "vsi_ptr"); poly("vsi_ptr_k", vs_poly(0), "GDU_K", "vsi_ptr")
word("vsi_ptr_t", 0.220, 0, nil, "W", "RightCenter", "vsi_ptr", "PFD_VS_TXT", 0.060)
field("vsb", VX, -1.195, 0.998, V_BOT, "dcl"); word("vsb_t", (VX + 1) / 2, -1.152, nil, "C", "CenterCenter", "dcl", "PFD_VSBUG_TXT", 0.058)

grp("vsi_fail", 0, 0, "pfd_run", { "G500_ADC_FAIL" }, { vis(0) })
field("vsi_fail_bg", VX, V_BOT, 0.998, V_TOP, "vsi_fail")
line("vsi_x1", VX + 0.01, V_BOT + 0.01, 0.988, V_TOP - 0.01, 0.012, "GDU_R", "vsi_fail"); line("vsi_x2", VX + 0.01, V_TOP - 0.01, 0.988, V_BOT + 0.01, 0.012, "GDU_R", "vsi_fail")

-- vertical deviation: ILS green, GPS magenta, coming up (preview) grey and hollow
local GX, GY, GD = 0.700, -0.691, 0.303
when("vdi", "dcl", "PFD_VDI_ON", 1)
area("vdi_bg", GX - 0.044, -1.0625, GX + 0.044, -0.320, "G500_TAPE_BG", "vdi"); ring4("vdi_f", GX - 0.044, -1.0625, GX + 0.044, -0.320, 0.007, FR, "vdi")
for _, k in ipairs({ -1, -0.5, 0.5, 1 }) do band("vdi_dot" .. k, GX, GY + k * GD, 0.014, 0.008, "GDU_W", "vdi", 0, 360, 14) end
when("vdi_cv", "vdi", "PFD_VDI_NO", 0); line("vdi_c", GX - 0.044, GY, GX + 0.044, GY, 0.009, "GDU_W", "vdi_cv")
when("vdi_no", "vdi", "PFD_VDI_NO", 1, 2)                       -- NO GS, NO GP
for i, l in ipairs({ "N", "O", "G" }) do word("vdi_n" .. i, GX, GY + ({ 0.215, 0.140, 0.030 })[i], l, "W", "CenterCenter", "vdi_no", nil, 0.050) end
for i, l in ipairs({ "S", "P" }) do when("vdi_w" .. i, "vdi_no", "PFD_VDI_NO", i); word("vdi_x" .. i, GX, GY - 0.045, l, "W", "CenterCenter", "vdi_w" .. i, nil, 0.050) end
local DIA = { { 0, 0.044 }, { 0.036, 0 }, { 0, -0.044 }, { -0.036, 0 } }
when("vdi_p", "vdi", "PFD_VDI_PRV", 1)
up("vdi_pd", GX, GY, "vdi_p", "PFD_VDI_PRVD", GD)
for i = 1, 4 do local p, q = DIA[i], DIA[i % 4 + 1]; line("vdi_pl" .. i, p[1], p[2], q[1], q[2], 0.009, "GDU_PRV", "vdi_pd") end
when("vdi_ok", "vdi", "PFD_VDI_VIS", 1)
up("vdi_dia", GX, GY, "vdi_ok", "PFD_VDI_DEV", GD)
for _, q in ipairs({ { "g", "PFD_CDI_GPS", "M", "GDU_M" }, { "v", "PFD_CDI_VLOC", "G", "GDU_G" } }) do
    when("vdi_" .. q[1], "vdi_ok", q[2], 1)
    field("vdi_s" .. q[1], GX - 0.140, -0.405, GX - 0.048, -0.320, "vdi_" .. q[1]); word("vdi_l" .. q[1], GX - 0.094, -0.363, "G", q[3], "CenterCenter", "vdi_" .. q[1], nil, 0.062)
    grp("vdi_d" .. q[1], 0, 0, "vdi_dia", { q[2] }, { vis(0) }); poly("vdi_k" .. q[1], { { 0, 0.052 }, { 0.043, 0 }, { 0, -0.052 }, { -0.043, 0 } }, "GDU_K", "vdi_d" .. q[1]); poly("vdi_q" .. q[1], DIA, q[4], "vdi_d" .. q[1])
end
-- marker beacons, left of the altitude tape
for k, q in ipairs({ { "O", "GDU_C", "PFD_MKR_O", "C" }, { "M", "GDU_ORANGE", "PFD_MKR_M", "O" } }) do
    when("mkr" .. k, "dcl", q[3], 1, 2)
    area("mkr_e" .. k, 0.524, 0.944, 0.612, 1.032, FR, "mkr" .. k)
    when("mkr_a" .. k, "mkr" .. k, q[3], 1); area("mkr_b" .. k, 0.530, 0.950, 0.606, 1.026, q[2], "mkr_a" .. k); word("mkr_t" .. k, 0.568, 0.988, q[1], "K", "CenterCenter", "mkr_a" .. k, nil, 0.062)
    when("mkr_c" .. k, "mkr" .. k, q[3], 2); area("mkr_d" .. k, 0.530, 0.950, 0.606, 1.026, "GDU_K", "mkr_c" .. k); word("mkr_u" .. k, 0.568, 0.988, q[1], q[4], "CenterCenter", "mkr_c" .. k, nil, 0.062)
end

-- ================================================================== boxes on the left: wind, temperature, clock or timer
local BX = -0.667
local WY = -0.462
grp("wind_box", 0, 0, "dcl", { "PFD_WIND_BOX" }, { vis(0) })
field("wind", -1, -0.576, BX, -0.348, "wind_box")
grp("wind_none", 0, 0, "wind_box", { "PFD_WIND_NONE" }, { vis(0) })
word("wind_n1", (BX - 1) / 2, WY + 0.045, "NO WIND", "W", "CenterCenter", "wind_none", nil, 0.050); word("wind_n2", (BX - 1) / 2, WY - 0.040, "DATA", "W", "CenterCenter", "wind_none", nil, 0.050)
grp("wind_v", 0, 0, "wind_box", { "PFD_WIND_VIS" }, { vis(0) })
local function arrow(name, x, y, parent, p, k)             -- arrow that points down
    grp(name, x, y, parent, p and { p } or nil, p and { { "rotate_using_parameter", 0, k } } or nil)
    line(name .. "_s", 0, 0.064, 0, -0.030, 0.014, "GDU_W", name); poly(name .. "_h", { { 0, -0.066 }, { 0.026, -0.018 }, { -0.026, -0.018 } }, "GDU_W", name)
end
when("wind_av", "wind_v", "PFD_WIND_STYLE", 2, 4)
arrow("wind_arrow", -0.925, WY, "wind_av", "PFD_WIND_REL", -1)
local function wstyle(n) return when("wind_s" .. n, "wind_v", "PFD_WIND_STYLE", n) end
-- style 1: components with an arrow each; 2: speed; 3: components as H / T and X; 4: direction and speed
wstyle(1)
local W1X, W1Y = -0.905, WY + 0.040
for k, q in ipairs({ { "PFD_WIND_HEAD", 1, 1 }, { "PFD_WIND_HEAD", 0, -1 } }) do
    when("w1_h" .. k, "wind_s1", q[1], q[2]); local s = q[3]
    line("w1_hs" .. k, W1X, W1Y + s * 0.055, W1X, W1Y - s * 0.030, 0.013, "GDU_W", "w1_h" .. k); poly("w1_hh" .. k, { { W1X, W1Y - s * 0.066 }, { W1X + 0.026, W1Y - s * 0.022 }, { W1X - 0.026, W1Y - s * 0.022 } }, "GDU_W", "w1_h" .. k)
end
for k, q in ipairs({ { "PFD_WIND_XRIGHT", 1, 1 }, { "PFD_WIND_XRIGHT", 0, -1 } }) do
    when("w1_x" .. k, "wind_s1", q[1], q[2]); local s = q[3]
    line("w1_xs" .. k, W1X + s * 0.055, W1Y, W1X - s * 0.030, W1Y, 0.013, "GDU_W", "w1_x" .. k); poly("w1_xh" .. k, { { W1X - s * 0.066, W1Y }, { W1X - s * 0.022, W1Y + 0.026 }, { W1X - s * 0.022, W1Y - 0.026 } }, "GDU_W", "w1_x" .. k)
end
word("w1_x", W1X + 0.082, W1Y, nil, "W", "LeftCenter", "wind_s1", "PFD_WIND_X", 0.060); word("w1_h", W1X, WY - 0.074, nil, "W", "CenterCenter", "wind_s1", "PFD_WIND_H", 0.060)
wstyle(2); word("wind2_s", -0.760, WY, nil, "W", "CenterCenter", "wind_s2", "PFD_WIND_SPD", 0.066)
wstyle(3); word("wind3_h", -0.840, WY + 0.050, nil, "W", "LeftCenter", "wind_s3", "PFD_WIND_HX", 0.062); word("wind3_x", -0.840, WY - 0.050, nil, "W", "LeftCenter", "wind_s3", "PFD_WIND_XX", 0.062)
wstyle(4); word("wind_dir", BX - 0.010, WY + 0.048, nil, "W", "RightCenter", "wind_s4", "PFD_WIND_DIR", 0.054); word("wind_spd", BX - 0.010, WY - 0.048, nil, "W", "RightCenter", "wind_s4", "PFD_WIND_SPDKT", 0.054)
-- temperature: SAT, TAT or ISA
field("oat", -1, -0.690, BX, -0.604, "dcl")
word("oat_l", -0.986, -0.648, nil, "W", "LeftCenter", "dcl", "PFD_OAT_L", 0.047); word("oat_v", BX - 0.010, -0.646, nil, "W", "RightCenter", "dcl", "PFD_SAT_V", 0.058)
-- clock or timer
when("clk", "dcl", "PFD_CLK", 1, 2)
field("clk", -1, -0.804, BX, -0.712, "clk")
when("clk_c", "clk", "PFD_CLK", 1); word("clk_v", (BX - 1) / 2, -0.758, nil, "W", "CenterCenter", "clk_c", "PFD_UTC_V", 0.051)
when("clk_t", "clk", "PFD_CLK", 2); word("clk_l", -0.988, -0.761, nil, "W", "LeftCenter", "clk_t", "PFD_TMR_L", 0.040); word("clk_w", BX - 0.010, -0.758, nil, "W", "RightCenter", "clk_t", "PFD_TMR_V", 0.053)
-- navigation status, style 2
when("nb2", "dcl", "PFD_NB2", 1)
pane("nb2", { { -1, -1.115 }, { -1, -0.835 }, { -0.785, -0.835 }, { -0.785, -0.930 }, { BX + 0.025, -0.930 }, { BX + 0.025, -1.115 } }, "nb2")
for _, q in ipairs({ { "PFD_CDI_GPS", "M" }, { "PFD_CDI_VLOC", "G" } }) do when("nb2_s" .. q[2], "nb2", q[1], 1); word("nb2_src" .. q[2], -0.986, -0.882, nil, q[2], "LeftCenter", "nb2_s" .. q[2], "PFD_NB_SRC", 0.058) end
word("nb2_wl", -0.986, -0.978, "WPT", "W", "LeftCenter", "nb2", nil, 0.044); word("nb2_w", BX + 0.015, -0.976, nil, "M", "RightCenter", "nb2", "PFD_NB_WPT", 0.050)
word("nb2_dl", -0.986, -1.066, "DIS", "W", "LeftCenter", "nb2", nil, 0.044); word("nb2_d", BX + 0.015, -1.064, nil, "M", "RightCenter", "nb2", "PFD_NB_DIS", 0.050)

-- ================================================================== HSI. PFD_HMODE: 1 heading, 2 without heading: turned by the GPS track, 3 neither
grp("hsi", 0, 0, "pfd_run")
disc("hsi_bg", HX, HY, HR, "G500_HSI_DISC", "hsi", 64)
for a = 45, 315, 45 do                                     -- fixed marks every 45 degrees
    local t = rad(90 - a)
    line("hsi_m" .. a, HX + (HR + 0.022) * cos(t), HY + (HR + 0.022) * sin(t), HX + (HR + 0.075) * cos(t), HY + (HR + 0.075) * sin(t), 0.013, "GDU_W", "hsi")
end
for _, a in ipairs({ -18, -9, 9, 18 }) do                  -- half and full standard rate of turn
    local t = rad(90 + a)
    line("tr_m" .. a, HX + (HR + 0.012) * cos(t), HY + (HR + 0.012) * sin(t), HX + (HR + 0.062) * cos(t), HY + (HR + 0.062) * sin(t), 0.009, "GDU_W", "hsi")
end
when("hcard", "hsi", "PFD_HMODE", 1, 2)
grp("rose", HX, HY, "hcard", { "PFD_HDG_RAD" }, { { "rotate_using_parameter", 0, 1 } })
for d = 0, 355, 5 do
    local t, l = rad(90 - d), d % 10 == 0 and 0.055 or 0.032
    line("rose_t" .. d, HR * cos(t), HR * sin(t), (HR - l) * cos(t), (HR - l) * sin(t), 0.009, "GDU_W", "rose")
end
for d, s in pairs({ [0] = "N", [30] = "3", [60] = "6", [90] = "E", [120] = "12", [150] = "15", [180] = "S", [210] = "21", [240] = "24", [270] = "W", [300] = "30", [330] = "33" }) do
    local t = rad(90 - d)
    word("rose_l" .. d, (HR - 0.098) * cos(t), (HR - 0.098) * sin(t), s, "W", "CenterCenter", "rose", nil, d % 90 == 0 and 0.072 or 0.062).init_rot = { -d, 0, 0 }
end
when("brg_ring", "hcard", "PFD_BRG1_WIN", 1); band("hsi_ring", HX, HY, 0.293, 0.009, "GDU_W", "brg_ring", 0, 360, 56)
grp("hdg_bug", HX, HY, "hcard", { "PFD_HDGBUG_REL" }, { { "rotate_using_parameter", 0, -1 } })
poly("hdg_bug_p", { { 0, HR - 0.046 }, { -0.052, HR - 0.046 }, { -0.052, HR + 0.002 }, { -0.024, HR + 0.002 }, { 0, HR - 0.024 }, { 0.024, HR + 0.002 }, { 0.052, HR + 0.002 }, { 0.052, HR - 0.046 } }, "GDU_C", "hdg_bug")
-- turn: magenta arc to the heading in 6 s (standard rate = 18 deg), arrow head above 4 deg/s
local TTR = HR + 0.034
for k = 1, 12 do
    for _, s in ipairs({ -1, 1 }) do
        local a0, a1 = rad(90 - s * (k - 1) * 2), rad(90 - s * k * 2)
        local lo, hi = (k - 0.5) / 3, 99
        if s < 0 then lo, hi = -hi, -lo end
        line("tt" .. s .. "_" .. k, HX + TTR * cos(a0), HY + TTR * sin(a0), HX + TTR * cos(a1), HY + TTR * sin(a1), 0.018, "GDU_M", "hcard", { "PFD_TURN" }, { { "parameter_in_range", 0, lo, hi } })
    end
end
for _, s in ipairs({ -1, 1 }) do
    local a = rad(90 - s * 24)
    local tx, ty, dx, dy = HX + TTR * cos(a), HY + TTR * sin(a), sin(a) * s, -cos(a) * s        -- (dx, dy: along the arc)
    poly("tt_arrow" .. s, { { tx + dx * 0.045, ty + dy * 0.045 }, { tx + cos(a) * 0.028, ty + sin(a) * 0.028 }, { tx - cos(a) * 0.028, ty - sin(a) * 0.028 } }, "GDU_M", "hcard", 0, 0, { s > 0 and "PFD_TURN_ARROW_R" or "PFD_TURN_ARROW_L" }, { vis(0) })
end
-- track over the ground
grp("trk_dia", HX, HY, "hcard", { "PFD_TRK_REL", "PFD_TRK_VIS" }, { { "rotate_using_parameter", 0, -1 }, { "parameter_in_range", 1, 0.5, 1.5 } })
poly("trk_dia_k", { { 0, HR + 0.018 }, { 0.036, HR - 0.028 }, { 0, HR - 0.074 }, { -0.036, HR - 0.028 } }, "GDU_K", "trk_dia"); poly("trk_dia_p", { { 0, HR + 0.010 }, { 0.029, HR - 0.028 }, { 0, HR - 0.066 }, { -0.029, HR - 0.028 } }, "GDU_M", "trk_dia")
-- the approach to come (CDI preview), grey and hollow
local DOT = 0.115                                           -- distance of the dots; full deflection = two dots
when("prv", "hcard", "PFD_PRV", 1)
grp("prv_r", HX, HY, "prv", { "PFD_PRV_REL" }, { { "rotate_using_parameter", 0, -1 } })
local function hollow(name, pts, parent) for i = 1, #pts - 1 do line(name .. i, pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2], 0.009, "GDU_PRV", parent) end end
hollow("prv_h", { { -0.013, 0.215 }, { -0.013, 0.395 }, { -0.055, 0.395 }, { 0, 0.468 }, { 0.055, 0.395 }, { 0.013, 0.395 }, { 0.013, 0.215 } }, "prv_r")
hollow("prv_t", { { -0.013, -0.215 }, { -0.013, -0.465 }, { 0.013, -0.465 }, { 0.013, -0.215 } }, "prv_r")
grp("prv_d", 0, 0, "prv_r", { "PFD_PRV_DEV" }, { { "move_left_right_using_parameter", 0, 2 * DOT } })
for k = 0, 4 do line("prv_b" .. k, 0, -0.195 + k * 0.081, 0, -0.195 + k * 0.081 + 0.058, 0.016, "GDU_PRV", "prv_d") end
word("prv_x", HX, HY - 0.300, nil, "L", "CenterCenter", "prv", "PFD_PRV_TXT", 0.050)
-- course pointer, deviation, TO / FROM: magenta GPS, green VOR and localizer
grp("crs", HX, HY, "hcard", { "PFD_CRS_REL" }, { { "rotate_using_parameter", 0, -1 } })
for _, x in ipairs({ -2, -1, 1, 2 }) do band("cdi_dot" .. x, x * DOT, 0, 0.017, 0.008, "GDU_W", "crs", 0, 360, 14) end
for _, q in ipairs({ { "cg", "PFD_CDI_GPS", "GDU_M" }, { "cv", "PFD_CDI_VLOC", "GDU_G" } }) do
    local p, m = q[1], q[3]
    grp(p, 0, 0, "crs", { q[2] }, { vis(0) })
    for i, e in ipairs({ { 0.007, "GDU_K" }, { 0, m } }) do
        local k, mat = e[1], e[2]
        poly(p .. "h" .. i, { { 0, 0.478 + k * 1.3 }, { 0.058 + k * 1.3, 0.402 - k }, { -0.058 - k * 1.3, 0.402 - k } }, mat, p)
        rect(p .. "s" .. i, 0, 0.308, 0.024 + 2 * k, 0.190 + 2 * k, mat, p); rect(p .. "t" .. i, 0, -0.340, 0.024 + 2 * k, 0.254 + 2 * k, mat, p)
    end
    for _, f in ipairs({ { "PFD_TO", 1 }, { "PFD_FROM", -1 } }) do
        local s, g = f[2], p .. (f[2] > 0 and "to" or "fr")
        grp(g, 0, 0, p, { f[1] }, { vis(0) })
        poly(g .. "k", { { 0, s * 0.264 }, { 0.056, s * 0.183 }, { -0.056, s * 0.183 } }, "GDU_K", g); poly(g .. "c", { { 0, s * 0.250 }, { 0.045, s * 0.190 }, { -0.045, s * 0.190 } }, m, g)
    end
    grp(p .. "d", 0, 0, p, { "PFD_CDI_DEV", "PFD_CDI_VALID" }, { { "move_left_right_using_parameter", 0, 2 * DOT }, { "parameter_in_range", 1, 0.5, 1.5 } })
    rect(p .. "bk", 0, 0, 0.038, 0.404, "GDU_K", p .. "d"); rect(p .. "b", 0, 0, 0.024, 0.390, m, p .. "d")
end
-- bearing pointer 1: a thin line with an open arrow
grp("brg1", HX, HY, "hcard", { "PFD_BRG1_REL", "PFD_BRG1_VIS" }, { { "rotate_using_parameter", 0, -1 }, { "parameter_in_range", 1, 0.5, 1.5 } })
line("brg1_a", 0, 0.297, 0, 0.440, 0.011, "GDU_C", "brg1"); line("brg1_b", 0, 0.415, -0.044, 0.352, 0.011, "GDU_C", "brg1"); line("brg1_c", 0, 0.415, 0.044, 0.352, 0.011, "GDU_C", "brg1")
line("brg1_t", 0, -0.297, 0, -0.440, 0.011, "GDU_C", "brg1")
-- own aircraft
for i, e in ipairs({ { 0.007, "GDU_K" }, { 0, "GDU_W" } }) do
    local k, m = e[1], e[2]
    poly("hac_f" .. i, { { HX, HY + 0.078 + k }, { HX + 0.013 + k, HY + 0.055 }, { HX + 0.013 + k, HY - 0.050 }, { HX - 0.013 - k, HY - 0.050 }, { HX - 0.013 - k, HY + 0.055 } }, m, "hsi")
    poly("hac_w" .. i, { { HX, HY + 0.034 + k }, { HX + 0.070 + k, HY - 0.004 + k }, { HX + 0.070 + k, HY - 0.018 - k }, { HX, HY - 0.006 - k }, { HX - 0.070 - k, HY - 0.018 - k }, { HX - 0.070 - k, HY - 0.004 + k } }, m, "hsi")
    poly("hac_t" .. i, { { HX, HY - 0.040 + k }, { HX + 0.030 + k, HY - 0.064 + k }, { HX + 0.030 + k, HY - 0.074 - k }, { HX - 0.030 - k, HY - 0.074 - k }, { HX - 0.030 - k, HY - 0.064 + k } }, m, "hsi")
end
-- heading, white; the track instead of it, magenta, with the marks HDG (crossed out) and TRK
local BY0, BY1 = -0.133, -0.022
for h = 1, 2 do
    local g = "hbox" .. h
    when(g, "hsi", "PFD_HMODE", h)
    for t = 0, 1 do                                        -- (1: wider, for the T behind true headings)
        when(g .. t, g, "PFD_HTRUE", t)
        local w = t == 1 and 0.155 or 0.127
        area(g .. "b" .. t, HX - w, BY0, HX + w, BY1, "GDU_K", g .. t)
    end
    word(g .. "v", HX, (BY0 + BY1) / 2, nil, h == 1 and "W" or "M", "CenterCenter", g, "PFD_HDG_TXT", 0.076)
end
poly("lubber", { { HX, HY + HR - 0.012 }, { HX + 0.030, BY0 }, { HX - 0.030, BY0 } }, "GDU_W", "hbox1")
when("hno", "hsi", "PFD_HMODE", 2, 3)
for i, x in ipairs({ HX - 0.275, HX }) do
    local g = "hno" .. i
    when(g, "hno", "PFD_HMODE", i + 1)
    field(g, x - 0.070, BY0 + 0.014, x + 0.070, BY1 - 0.014, g); word(g .. "t", x, (BY0 + BY1) / 2, "HDG", "Y", "CenterCenter", g, nil, 0.054)
    line(g .. "x", x - 0.066, BY0 + 0.018, x + 0.066, BY1 - 0.018, 0.010, "GDU_R", g); line(g .. "y", x - 0.066, BY1 - 0.018, x + 0.066, BY0 + 0.018, 0.010, "GDU_R", g)
end
field("htrk", HX + 0.205, BY0 + 0.014, HX + 0.345, BY1 - 0.014, "hno1"); word("htrk_t", HX + 0.275, (BY0 + BY1) / 2, "TRK", "M", "CenterCenter", "hno1", nil, 0.054)
-- words on the HSI: source and phase of flight, cross track distance, OBS / SUSP, MSG / LOI of the navigator
for _, q in ipairs({ { "g", "PFD_CDI_GPS", "M" }, { "v", "PFD_CDI_VLOC", "G" } }) do
    when("src_" .. q[1], "hsi", q[2], 1); word("navsrc_" .. q[1], HX - 0.136, HY + 0.130, nil, q[3], "CenterCenter", "src_" .. q[1], "PFD_NAVSRC", 0.056)
end
word("gps_mode", HX + 0.060, HY + 0.130, nil, "M", "LeftCenter", "hsi", "PFD_GPS_MODE", 0.056)
grp("xtk", 0, 0, "hsi", { "PFD_XTK_VIS" }, { vis(0) })
word("xtk_t", HX, HY - 0.128, nil, "M", "CenterCenter", "xtk", "PFD_XTK_TXT", 0.052)
word("obs_txt", HX + 0.140, HY - 0.215, nil, "M", "CenterCenter", "hsi", "PFD_OBS_TXT", 0.054)
when("hmsg1", "hsi", "PFD_NMSG", 1); word("hmsg1_t", HX - 0.200, HY - 0.226, "MSG", "W", "CenterCenter", "hmsg1", nil, 0.056)
when("hmsg2", "hsi", "PFD_NMSG", 2); word("hmsg2_t", HX - 0.200, HY - 0.226, "LOI", "Y", "CenterCenter", "hmsg2", nil, 0.056)
-- source of the bearing pointer
when("brg1_win", "dcl", "PFD_BRG1_WIN", 1)
field("brg1w", 0.366, -1.158, 0.744, -1.078, "brg1_win")
line("brg1_i1", 0.385, -1.118, 0.555, -1.118, 0.011, "GDU_C", "brg1_win"); line("brg1_i2", 0.545, -1.118, 0.500, -1.093, 0.011, "GDU_C", "brg1_win"); line("brg1_i3", 0.545, -1.118, 0.500, -1.143, 0.011, "GDU_C", "brg1_win")
word("brg1_src", 0.734, -1.118, nil, "W", "RightCenter", "brg1_win", "PFD_BRG1_SRC", 0.052)

-- ================================================================== what the PFD knob is setting, for 10 s: value over HDG, CRS, ALT, V/S or BARO
grp("sel_win", 0, 0, "dcl", { "PFD_SEL_VIS" }, { vis(0) })
pane("sel", { { -0.703, -0.324 }, { -0.703, -0.068 }, { -0.376, -0.068 }, { -0.376, -0.178 }, { -0.455, -0.240 }, { -0.520, -0.324 } }, "sel_win")
when("sel_n", "sel_win", "PFD_SEL_BIG", 0); word("sel_v", -0.688, -0.140, nil, "C", "LeftCenter", "sel_n", "PFD_SEL_TXT", 0.062)
when("sel_a", "sel_win", "PFD_SEL_BIG", 1); word("sel_k", -0.578, -0.138, nil, "C", "RightCenter", "sel_a", "PFD_SEL_K", 0.074); word("sel_h", -0.578, -0.143, nil, "C", "LeftCenter", "sel_a", "PFD_SEL_H", 0.062)
word("sel_l", -0.688, -0.260, nil, "W", "LeftCenter", "sel_win", "PFD_SEL_LBL", 0.062)

-- soft keys
rect("sk_bar", 0, -A + 0.045, 2.0, 0.092, "GDU_K", "pfd_run")
softkeys("PFD", -A, "pfd_run")

-- traffic advisory: flashes for 5 s, then stays as long as there is one
grp("tfc_ann", 0, 0, "dcl", { "PFD_TRAFFIC" }, { vis(0) })
area("tfc_ann_e", -0.722, 1.038, -0.398, 1.120, "GDU_K", "tfc_ann"); area("tfc_ann_b", -0.716, 1.044, -0.404, 1.114, "GDU_Y", "tfc_ann")
word("tfc_ann_t", -0.560, 1.079, "TRAFFIC", "K", "CenterCenter", "tfc_ann", nil, 0.054)

-- display brightness (AUX > SYSTEM SETUP): darkening overlay
for k = 1, 12 do rect("pfd_dim" .. k, 0, 0, 2.0, 2 * A, "G500_BRT_" .. k, "pfd_root", { "G500_DIM" }, { { "parameter_in_range", 0, k - 0.5, k + 0.5 } }) end
