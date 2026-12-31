-- G500 MFD (right half of the GDU 620), driven by Systems/g500_mfd.lua. After pictures of the unit with software 7.
-- From back to front: map picture, legs, marks, range ring | terrain and traffic pages, traffic symbols | text pages and Map Setup | page name,
-- soft keys | lists, menus, alerts | brightness. Positions and numbers of the texts: layout.lua.
CLIP_BASE = 3                                       -- clipping levels 4 and 5, see da20_ind_defs.lua
dofile(LockOn_Options.script_path .. "Indicators/da20_ind_defs.lua")
dofile(LockOn_Options.script_path .. "Indicators/display_sizes.lua")
dofile(LockOn_Options.script_path .. "Indicators/gdu_draw.lua")
dofile(LockOn_Options.script_path .. "Indicators/MFD/layout.lua")
HALF_W = DISPLAY_HALF_W.MFD
MIN_LINE = 0.0085
local L, NUM = MFDL, MFDL.PG
local A = ASPECT                                              -- portrait screen: x -1 .. 1, y -A .. A
local BOT = -A + 0.19                                         -- lower edge of the map
local REWRITE = h_clip_relations.REWRITE_LEVEL
local sin, cos, rad, pi = math.sin, math.cos, math.rad, math.pi

grp("mfd_root", 0, 0, nil, { "G500_PWR" }, { vis(0) })
mask_rect("mfd_mask", 0, 0, 2.0, 2 * A, "mfd_root", REWRITE, 1)
rect("mfd_bg", 0, 0, 2.0, 2 * A, "GDU_K", "mfd_root")
grp("mfd_splash", 0, 0, "mfd_root", { "G500_SPLASH" }, { vis(0) })
word("mfd_spl1", 0, 0, "G500", "W", "CenterCenter", "mfd_splash", nil, 0.16)
grp("mfd_run", 0, 0, "mfd_root", { "G500_RUN" }, { vis(0) })

-- ================================================================== the map
when("map", "mfd_run", "MFD_MAPV", 1)
at("mat", "map", "MFD_SX", "MFD_SY")
turn("mrot", "mat", "MFD_ROT")
at("mmv", "mrot", "MFD_MX", "MFD_MY")
-- picture: 40 blocks of 32 rows, a text each; a letter of da20_cells is a coloured cell 1/64 wide (Systems/MFD/cells.lua)
local CELL = 1 / 64
grp("mcells", 0, 0, "mmv")
for s = 1, 40 do
    local g = "mb" .. s
    grp(g, 0, 0, "mcells", { "MB" .. s .. "_X", "MB" .. s .. "_Y", "MB" .. s .. "_V" }, { { "move_left_right_using_parameter", 0, 1 }, { "move_up_down_using_parameter", 1, 1 }, { "parameter_in_range", 2, 0.5, 1.5 } })
    for r = 1, 32 do glyphs(g .. "_" .. r, -CELL * 0.02, (r - 0.5) * CELL, "GDU_CELLS", CELL * 1.05, CELL * 1.0015, "LeftCenter", g, "MB" .. s .. "_" .. r) end
end
-- legs of the flight plan: a text of solid letters as long as the leg, with a black edge under it
for _, c in ipairs({ "W", "M" }) do
    for i = 1, L.LINE[c] do
        local n = "ML_" .. c .. i
        local g = string.lower(n)
        at(g, "mmv", n .. "_X", n .. "_Y")
        turn(g .. "r", g, n .. "_R")
        glyphs(g .. "k", 0, 0, "GDU_LK", 0.030, L.LSTEP, "LeftCenter", g .. "r", n .. "_S")
        glyphs(g .. "c", 0, 0, "GDU_L" .. c, 0.017, L.LSTEP, "LeftCenter", g .. "r", n .. "_S")
    end
end
-- marks: symbol and name, always upright
local SY = 0.086
local function mark(c, i, col, size)
    local n = "MM_" .. c .. i
    local g = string.lower(n)
    at(g, "mmv", n .. "_X", n .. "_Y")
    turn(g .. "u", g, "MFD_UNR")
    glyphs(g .. "s", 0, 0, "GDU_SYM", SY, SY, "CenterCenter", g .. "u", n .. "_S")
    local h = size / CAP
    if c == "F" then
        glyphs(g .. "b", 0, 0.080, "GDU_FW", h, h * 0.42, "CenterCenter", g .. "u", n .. "_B")
        word(g .. "n", 0, 0.080, nil, "K", "CenterCenter", g .. "u", n .. "_N", size)
    else
        local y = (c == "S") and 0 or 0.080
        edged(g .. "n", 0, y, nil, col, "CenterCenter", g .. "u", n .. "_N", size)
    end
end
for i = 1, L.MARK.T do mark("T", i, "L", 0.047) end
for i = 1, L.MARK.S do mark("S", i, "B", 0.044) end
for i = 1, L.MARK.A do mark("A", i, "W", 0.052) end
for i = 1, L.MARK.F do mark("F", i, "K", 0.052) end

-- own position: range ring with compass rose, track vector, aircraft
at("mown", "mrot", "MFD_OX", "MFD_OY")
local RR = 0.59
when("ring", "mown", "MFD_RINGV", 1)
band("ring_k", 0, 0, RR, 0.022, "GDU_K", "ring"); band("ring_w", 0, 0, RR, 0.010, "GDU_W", "ring")
turn("ring_card", "ring", "MFD_CARD")
for d = 0, 330, 30 do
    local t = rad(90 - d)
    local c_, s_ = cos(t), sin(t)
    line("ring_tk" .. d, RR * c_, RR * s_, (RR - 0.052) * c_, (RR - 0.052) * s_, 0.018, "GDU_K", "ring_card")
    line("ring_tw" .. d, RR * c_, RR * s_, (RR - 0.048) * c_, (RR - 0.048) * s_, 0.010, "GDU_W", "ring_card")
end
for d, s in pairs({ [0] = "N", [90] = "E", [180] = "S", [270] = "W" }) do
    local t = rad(90 - d)
    turn("ring_cl" .. d, "ring_card", "MFD_CARDU", 0.815 * RR * cos(t), 0.815 * RR * sin(t))
    word("ring_c" .. d, 0, 0, s, "W", "CenterCenter", "ring_cl" .. d, nil, 0.062)
end
when("ring2", "ring", "MFD_RING2", 1)
turn("ring2_card", "ring2", "MFD_CARD")
for q = 0, 3 do band("ring2_" .. q, 0, 0, RR / 2, 0.009, "GDU_W", "ring2_card", 90 * q + 10, 90 * q + 80, 16) end
-- range in a box on the ring, on the upper left whatever the map does
turn("rngu", "ring", "MFD_UNR")
local RX, RY = -0.71 * RR, 0.71 * RR
for n = 3, 6 do
    local g = "rng" .. n
    grp(g, RX, RY, "rngu", { "MFD_RNGN" }, { { "parameter_in_range", 0, n - 0.5, n + 0.5 } })
    local w = n * 0.0405 + 0.028
    plate(g, -w / 2, -0.041, w / 2, 0.041, g)
end
word("rng_t", RX, RY, nil, "C", "CenterCenter", "rngu", "MFD_RNGT", 0.052)
grp("rng_auto", RX, RY + 0.082, "rngu", { "MFD_AUTOV" }, { vis(0) })
plate("rng_auto", -0.095, -0.041, 0.095, 0.041, "rng_auto")
word("rng_at", 0, 0, "AUTO", "C", "CenterCenter", "rng_auto", nil, 0.046)
-- track vector and the arc where the selected altitude is reached
turn("trk_r", "mown", "MFD_TVR")
when("tv", "trk_r", "MFD_TVV", 1)
glyphs("tv_l", 0, 0, "GDU_LC", 0.013, L.LSTEP, "LeftCenter", "tv", "MFD_TVS").init_rot = { 90, 0, 0 }
grp("tv_h", 0, 0, "tv", { "MFD_TVL" }, { { "move_up_down_using_parameter", 0, 1 } })
line("tv_h1", 0, 0, -0.030, -0.048, 0.013, "GDU_C", "tv_h"); line("tv_h2", 0, 0, 0.030, -0.048, 0.013, "GDU_C", "tv_h")
grp("arc", 0, 0, "trk_r", { "MFD_ARCY" }, { { "move_up_down_using_parameter", 0, 1 } })
for k, q in ipairs({ { 0.20, 42 }, { 0.55, 19 }, { 1.10, 10.5 } }) do
    when("arc" .. k, "arc", "MFD_ARCV", k)
    band("arc" .. k .. "k", 0, -q[1], q[1], 0.024, "GDU_K", "arc" .. k, 90 - q[2], 90 + q[2], 14); band("arc" .. k .. "c", 0, -q[1], q[1], 0.012, "GDU_C", "arc" .. k, 90 - q[2], 90 + q[2], 14)
end

-- ================================================================== Terrain Proximity: rings or arcs
when("ter", "mfd_run", "MFD_PG", NUM.TERRAIN)
local function dashed(name, x, y, r, parent, n, a0, a1)
    a0, a1 = a0 or 0, a1 or 360
    for k = 0, n - 1 do local s = (a1 - a0) / n; band(name .. k, x, y, r, 0.009, "GDU_SETL", parent, a0 + k * s + s * 0.18, a0 + k * s + s * 0.82, 3) end
end
local function squares(name, x, y, r, parent) for d = 0, 270, 90 do rect(name .. d, x + r * cos(rad(d)), y + r * sin(rad(d)), 0.028, 0.028, "GDU_W", parent) end end
local function rlabel(name, x, y, param, parent) plate(name, x - 0.125, y - 0.038, x + 0.125, y + 0.038, parent); word(name .. "t", x, y, nil, "C", "CenterCenter", parent, param, 0.046) end
when("ter360", "ter", "MFD_TERA", 1)
dashed("t3a", 0, 0.05, 0.985, "ter360", 72); squares("t3s", 0, 0.05, 0.985, "ter360")
dashed("t3b", 0, 0.05, 0.4925, "ter360", 40); squares("t3q", 0, 0.05, 0.4925, "ter360")
rlabel("t3l", 0.70, 0.75, "MFD_TER1", "ter360"); rlabel("t3m", 0.35, 0.40, "MFD_TER2", "ter360")
when("terarc", "ter", "MFD_TERA", 2)
local TY = -0.867
band("taa", 0, TY, 1.18, 0.009, "GDU_SETL", "terarc", 32, 148, 48); band("tab", 0, TY, 0.59, 0.009, "GDU_SETL", "terarc", 32, 148, 30)
for k, d in ipairs({ 32, 148 }) do line("tal" .. k, 0, TY, 1.18 * cos(rad(d)), TY + 1.18 * sin(rad(d)), 0.009, "GDU_SETL", "terarc") end
for k, d in ipairs({ 62, 118 }) do line("tam" .. k, 0.59 * cos(rad(d)), TY + 0.59 * sin(rad(d)), 1.18 * cos(rad(d)), TY + 1.18 * sin(rad(d)), 0.009, "GDU_SETL", "terarc") end
rlabel("tal", 0, TY + 1.18, "MFD_TER1", "terarc"); rlabel("tam", 0, TY + 0.59, "MFD_TER2", "terarc")
plate("ter_ga", 0.64, 0.985, 0.995, 1.215, "ter")
word("ter_g1", 0.8175, 1.170, "GPS ALT", "W", "CenterCenter", "ter", nil, 0.044); word("ter_g2", 0.8175, 1.100, "GSL", "W", "CenterCenter", "ter", nil, 0.040); word("ter_g3", 0.8175, 1.030, nil, "M", "CenterCenter", "ter", "MFD_TERH", 0.046)

-- own aircraft (white with a black edge; its nose is the present position), on the maps and the terrain page
local function aircraft(parent, k, dy)
    local function part(n, v, mat) local t = {}; for i, p in ipairs(v) do t[i] = { p[1] * k, p[2] * k + dy } end poly(parent .. n, t, mat, parent) end
    local E = 0.009
    for m, q in ipairs({ { E, "GDU_K" }, { 0, "GDU_W" } }) do
        local e, mat = q[1], q[2]
        part("fu" .. m, { { 0, e * 1.4 }, { 0.010 + e, -0.014 }, { 0.012 + e, -0.045 }, { 0.006 + e, -0.125 - e }, { -0.006 - e, -0.125 - e }, { -0.012 - e, -0.045 }, { -0.010 - e, -0.014 } }, mat)
        part("wi" .. m, { { -0.080 - e, -0.046 + e }, { 0.080 + e, -0.046 + e }, { 0.080 + e, -0.063 - e }, { 0.012, -0.070 - e }, { -0.012, -0.070 - e }, { -0.080 - e, -0.063 - e } }, mat)
        part("ta" .. m, { { -0.027 - e, -0.108 + e }, { 0.027 + e, -0.108 + e }, { 0.027 + e, -0.119 - e }, { -0.027 - e, -0.119 - e } }, mat)
    end
end
when("ownv", "mown", "MFD_OWNV", 1)
turn("ownr", "ownv", "MFD_OWNR")
aircraft("ownr", 1, 0)

-- ------------------------------------------------------------------ things that stand still over the maps
when("over", "mfd_run", "MFD_PG", NUM.MAP, NUM.TERRAIN)
when("nav", "mfd_run", "MFD_PG", NUM.MAP)
grp("nptr", 0, 0, "over", { "MFD_PTRW" }, { { "parameter_in_range", 0, -0.5, 0.5 } })
plate("orn", -0.995, 1.215, -0.52, 1.328, "nptr"); word("orn_t", -0.757, 1.272, nil, "C", "CenterCenter", "nptr", "MFD_ORNT", 0.050)
turn("north", "nptr", "MFD_ROT", -0.90, 1.105)
glyphs("north_s", 0, 0, "GDU_SYM", 0.17, 0.17, "CenterCenter", "north", nil, "n")
-- wind
when("wnd", "nav", "MFD_WINDV", 1)
plate("wnd", 0.60, 1.215, 0.995, 1.328, "wnd")
when("wnda", "wnd", "MFD_WINDA", 1)
turn("wndr", "wnda", "MFD_WINDR", 0.69, 1.272)
line("wnd_1", 0, 0.045, 0, -0.030, 0.012, "GDU_W", "wndr"); poly("wnd_2", { { 0, -0.050 }, { 0.022, -0.014 }, { -0.022, -0.014 } }, "GDU_W", "wndr")
word("wnd_t", 0.965, 1.272, nil, "W", "RightCenter", "wnd", "MFD_WINDT", 0.050)
-- elevation scale: numbers, coloured bands, bracket of the heights on the map, sky and earth with the own altitude
when("elv", "nav", "MFD_SCV", 1)
plate("elv", 0.622, -0.245, 0.997, 0.020, "elv")
word("elv_t", 0.8095, -0.030, "ELEV (FT)", "W", "CenterCenter", "elv", nil, 0.047)
word("elv_a", 0.645, -0.114, "MAX", "W", "LeftCenter", "elv", nil, 0.047); word("elv_b", 0.980, -0.114, nil, "C", "RightCenter", "elv", "MFD_ELMAX", 0.047)
word("elv_c", 0.645, -0.198, "MIN", "W", "LeftCenter", "elv", nil, 0.047); word("elv_d", 0.980, -0.198, nil, "C", "RightCenter", "elv", "MFD_ELMIN", 0.047)
local ST, SH, SX0, SX1 = -0.262, 0.0733, 0.630, 0.905
area("sc_bg", 0.617, BOT, 1.0, ST + 0.014, "GDU_EDGE", "elv")
for k = 1, 12 do area("sc_e" .. k, SX0, math.max(BOT, ST - k * SH), SX1, ST - (k - 1) * SH - 0.0045, "GDU_E" .. k, "elv") end
local zero = "\195\145"
for k, s in ipairs({ "28" .. zero, "20" .. zero, "12" .. zero, "9" .. zero, "7" .. zero, "5" .. zero, "3" .. zero, "2" .. zero, "1" .. zero, "Sea", "-1" .. zero }) do
    local x = (s == "Sea" or string.sub(s, 1, 1) == "-") and 0.835 or 0.850
    edged("sc_n" .. k, x, ST - k * SH, s, "W", "RightCenter", "elv", nil, 0.049)
end
-- (bracket: two short bars that move, a line between them)
grp("br_t", 0, 0, "elv", { "MFD_BRT" }, { { "move_up_down_using_parameter", 0, 1 } }); rect("br_tb", 0.660, 0, 0.044, 0.014, "GDU_BRACKET", "br_t")
grp("br_b", 0, 0, "elv", { "MFD_BRB" }, { { "move_up_down_using_parameter", 0, 1 } }); rect("br_bb", 0.660, 0, 0.044, 0.014, "GDU_BRACKET", "br_b")
glyphs("br_l", 0.644, 0, "GDU_LG", 0.014, L.LSTEP, "LeftCenter", "br_b", "MFD_BRS").init_rot = { 90, 0, 0 }
area("sky", 0.918, BOT, 0.990, ST - 0.0045, "GDU_SKY", "elv")
glyphs("earth", 0.954, BOT, "GDU_LE", 0.072, L.LSTEP, "LeftCenter", "elv", "MFD_GNDS").init_rot = { 90, 0, 0 }
grp("alt_m", 0, 0, "elv", { "MFD_ALTY" }, { { "move_up_down_using_parameter", 0, 1 } }); rect("alt_mb", 0.954, 0, 0.072, 0.014, "GDU_W", "alt_m")
-- colours of the terrain
when("tsc", "over", "MFD_TSV", 1)
plate("tsc", 0.60, -1.135, 0.995, -0.815, "tsc")
word("tsc_t", 0.7975, -0.862, "TERRAIN", "W", "CenterCenter", "tsc", nil, 0.047)
area("tsc_r", 0.905, -0.995, 0.965, -0.910, "GDU_R", "tsc"); area("tsc_y", 0.905, -1.070, 0.965, -0.995, "GDU_Y", "tsc"); ring4("tsc_f", 0.905, -1.115, 0.965, -0.910, 0.006, "GDU_EDGE", "tsc")
local ft = "\195\132\195\143"                                 -- FT in small capitals
word("tsc_1", 0.875, -0.995, "-100" .. ft, "W", "RightCenter", "tsc", nil, 0.042); word("tsc_2", 0.875, -1.070, "-1000" .. ft, "W", "RightCenter", "tsc", nil, 0.042)
-- icons: terrain, traffic (crossed out: chosen but without data)
when("ict", "nav", "MFD_ICT", 1); glyphs("ict_s", 0.555, -1.080, "GDU_SYM", 0.105, 0.105, "CenterCenter", "ict", nil, "a")
when("icf", "nav", "MFD_ICF", 1, 2); glyphs("icf_s", 0.440, -1.080, "GDU_SYM", 0.105, 0.105, "CenterCenter", "icf", nil, "b")
when("icx", "nav", "MFD_ICF", 2); glyphs("icx_s", 0.440, -1.080, "GDU_SYM", 0.105, 0.105, "CenterCenter", "icx", nil, "x")
when("nogps", "over", "MFD_NOGPS", 1)
plate("nogps", -0.36, -0.055, 0.36, 0.055, "nogps", "GDU_W"); word("nogps_t", 0, 0, "NO GPS POSITION", "W", "CenterCenter", "nogps", nil, 0.050)
-- map pointer and the window above the map
grp("ptr", 0, 0, "nav", { "MFD_PTRX", "MFD_PTRY", "MFD_PTRW" }, { { "move_left_right_using_parameter", 0, 1 }, { "move_up_down_using_parameter", 1, 1 }, { "parameter_in_range", 2, 0.5, 1.5 } })
when("ptrb", "ptr", "MFD_PTRV", 1)
poly("ptr_1", { { -0.010, 0.012 }, { -0.004, -0.088 }, { 0.020, -0.070 }, { 0.056, -0.112 }, { 0.080, -0.090 }, { 0.044, -0.050 }, { 0.074, -0.028 } }, "GDU_K", "ptrb")
poly("ptr_2", { { 0, 0 }, { 0.006, -0.068 }, { 0.022, -0.050 }, { 0.055, -0.094 }, { 0.064, -0.086 }, { 0.032, -0.044 }, { 0.052, -0.030 } }, "GDU_W", "ptrb")
when("ptre", "ptr", "MFD_PTRE", 1)
area("ptre_b", 0.030, -0.235, 0.175, -0.110, "GDU_W", "ptre"); word("ptre_1", 0.1025, -0.140, "ENT", "K", "CenterCenter", "ptre", nil, 0.044); word("ptre_2", 0.1025, -0.202, "REF", "K", "CenterCenter", "ptre", nil, 0.044)
when("ptrw", "nav", "MFD_PTRW", 1)
area("ptrw_b", -1, 1.018, 1, A, "GDU_WIND", "ptrw"); line("ptrw_l", -1, 1.018, 1, 1.018, 0.010, "GDU_EDGE", "ptrw"); line("ptrw_m", 0.44, 1.018, 0.44, A, 0.008, "GDU_EDGE", "ptrw")

-- ================================================================== traffic: page, pop-up, symbols
when("trf", "mfd_run", "MFD_PG", NUM.TRAFFIC)
local TCY = 0.105
band("trf_a", 0, TCY, 0.985, 0.008, "GDU_EDGE", "trf"); squares("trf_s", 0, TCY, 0.985, "trf")
for d = 30, 330, 30 do if d % 90 ~= 0 then disc("trf_d" .. d, 0.985 * cos(rad(d)), TCY + 0.985 * sin(rad(d)), 0.011, "GDU_W", "trf", 8) end end
for k, r in ipairs({ 0.25, 0.3333, 0.5, 0.5, 0.6 }) do
    local g = "trf_i" .. k
    when(g, "trf", "MFD_TRS", k)
    band(g .. "b", 0, TCY, 0.985 * r, 0.008, "GDU_EDGE", g); squares(g .. "s", 0, TCY, 0.985 * r, g)
    rlabel(g .. "l", 0.985 * r * 0.71, TCY + 0.985 * r * 0.71, "MFD_TR2", g)
end
rlabel("trf_l", 0.71, TCY + 0.70, "MFD_TR1", "trf")
grp("trf_own", 0, TCY, "trf"); aircraft("trf_own", 1, 0.055)
plate("trf_m", -0.995, 1.215, -0.45, 1.328, "trf"); word("trf_mt", -0.965, 1.272, nil, "C", "LeftCenter", "trf", "MFD_TRM", 0.050)
plate("trf_z", -0.995, 1.102, -0.45, 1.215, "trf"); word("trf_zt", -0.965, 1.159, nil, "C", "LeftCenter", "trf", "MFD_TRA", 0.050)
plate("trf_h", 0.62, 1.215, 0.995, 1.328, "trf"); word("trf_ht", 0.8075, 1.272, "HDG UP", "C", "CenterCenter", "trf", nil, 0.050)
for k, c in ipairs({ "Y", "W" }) do when("trf_g" .. k, "trf", "MFD_TRW", k - 1); word("trf_g" .. k .. "t", 0, TCY - 0.28, nil, c, "CenterCenter", "trf_g" .. k, "MFD_TRG", 0.075) end

-- ================================================================== text pages: ground, boxes with their titles, words that never change
when("txt", "mfd_run", "MFD_PG", NUM.SETUP, NUM.START)
for _, q in ipairs({ { NUM.SETUP, NUM.FPL }, { NUM.RWY, NUM.START } }) do when("txt_g" .. q[1], "txt", "MFD_PG", q[1], q[2]); area("txt_b" .. q[1], -1, BOT, 1, A, "GDU_PAGE", "txt_g" .. q[1]) end
-- (over the map of the Waypoint Information page)
local W = L.WIN
when("txt_w", "txt", "MFD_PG", NUM.WPT)
area("txt_w1", -1, W[4], 1, A, "GDU_PAGE", "txt_w"); line("txt_w2", -1, W[4], 1, W[4], 0.009, "GDU_EDGE", "txt_w")
for k in pairs(NUM) do if NUM[k] >= NUM.SETUP and NUM[k] <= NUM.START then when("pg_" .. k, "txt", "MFD_PG", NUM[k]) end end
local function box(name, x0, x1, top, bottom, title, parent)
    area(name .. "k", x0, bottom, x1, top, "GDU_K", parent)
    local n = string.len(title) * L.ADV
    local a, b = x0 + 0.045, x0 + 0.045 + n + 0.030
    local T, M = 0.009, "GDU_EDGE"
    line(name .. "1", x0, top, a, top, T, M, parent); line(name .. "2", b, top, x1, top, T, M, parent); line(name .. "3", x0, bottom, x1, bottom, T, M, parent)
    line(name .. "4", x0, bottom, x0, top, T, M, parent); line(name .. "5", x1, bottom, x1, top, T, M, parent)
    line(name .. "6", a, top + 0.004, a, top - 0.022, T, M, parent); line(name .. "7", b, top + 0.004, b, top - 0.022, T, M, parent)
    word(name .. "t", a + 0.015, top, title, "W", "LeftCenter", parent)
end
for i, q in ipairs(L.BOX) do box("bx" .. i, q[2], q[3], q[4], q[5], q[6], "pg_" .. q[1]) end
for i, q in ipairs(L.WORD) do word("wd" .. i, q[2], q[3], q[4], "W", q[5] == "c" and "CenterCenter" or (q[5] == "r" and "RightCenter" or "LeftCenter"), "pg_" .. q[1]) end
-- start-up page
word("st_1", 0, 1.10, "G500", "W", "CenterCenter", "pg_START", nil, 0.085)
word("st_2", 0, 0.955, "GDU Version 7.10     P/N 006-B1071-31", "W", "CenterCenter", "pg_START", nil, 0.042)
for i, s in ipairs({ "All map and terrain data provided is only to be", "used as a general reference to your surroundings", "and as an aid to situational awareness." }) do word("st_t" .. i, -0.92, -0.52 - i * 0.085, s, "W", "LeftCenter", "pg_START", nil, 0.040) end
word("st_3", 0.80, -1.00, "Press \"ENT\" or this softkey to continue", "W", "RightCenter", "pg_START", nil, 0.043)
line("st_4", 0.815, -1.00, 0.86, -1.00, 0.010, "GDU_W", "pg_START"); line("st_5", 0.86, -1.00, 0.86, -1.13, 0.010, "GDU_W", "pg_START"); poly("st_6", { { 0.86, -1.165 }, { 0.885, -1.125 }, { 0.835, -1.125 } }, "GDU_W", "pg_START")
-- scroll bars: System Status (databases), frequencies, airport directory
local function scrollbar(name, x, y0, y1, parent, v)
    if v then parent = when(name, parent, "MFD_SBV", 1) and name end
    line(name .. "l", x, y0, x, y1, 0.009, "GDU_DIMEDGE", parent)
    local h = math.min(0.42, (y1 - y0) * 0.4)
    grp(name .. "m", x, y1 - h / 2, parent, { "MFD_SBP" }, { { "move_up_down_using_parameter", 0, -(y1 - y0 - h) } }); rect(name .. "b", 0, 0, 0.016, h, "GDU_W", name .. "m")
end
scrollbar("sb1", 0.922, -1.02, 1.18, "pg_DBACTV"); scrollbar("sb2", 0.922, -1.01, -0.09, "pg_RWY", true); scrollbar("sb3", 0.922, -1.01, 0.64, "pg_DIR", true)
-- symbol of the waypoint
for _, k in ipairs({ "WPT", "RWY", "DIR" }) do glyphs("wsy_" .. k, 0.42, 1.13, "GDU_SYM", 0.10, 0.10, "CenterCenter", "pg_" .. k, "MFD_WSY") end
-- its map: orientation, north arrow, ring with compass rose and range round the waypoint
plate("wmo", -0.995, W[4] - 0.108, -0.560, W[4] - 0.010, "pg_WPT"); word("wmo_t", -0.7775, W[4] - 0.059, nil, "C", "CenterCenter", "pg_WPT", "MFD_ORNT", 0.048)
turn("wno", "pg_WPT", "MFD_ROT", -0.89, W[4] - 0.235); glyphs("wno_s", 0, 0, "GDU_SYM", 0.16, 0.16, "CenterCenter", "wno", nil, "n")
do
    local y, r = L.WRING.y, L.WRING.r
    band("wri_k", 0, y, r, 0.020, "GDU_K", "pg_WPT", 0, 360, 56); band("wri_w", 0, y, r, 0.010, "GDU_W", "pg_WPT", 0, 360, 56)
    turn("wri_r", "pg_WPT", "MFD_ROT", 0, y); turn("wri_c", "wri_r", "MFD_CARD")
    for d = 0, 330, 30 do local t = rad(90 - d); line("wri_t" .. d, r * cos(t), r * sin(t), (r - 0.032) * cos(t), (r - 0.032) * sin(t), 0.010, "GDU_W", "wri_c") end
    for d, s in pairs({ [0] = "N", [90] = "E", [180] = "S", [270] = "W" }) do
        local t = rad(90 - d)
        turn("wri_l" .. d, "wri_c", "MFD_CARDU", 0.76 * r * cos(t), 0.76 * r * sin(t)); edged("wri_s" .. d, 0, 0, s, "W", "CenterCenter", "wri_l" .. d, nil, 0.056)
    end
    plate("wmr", -0.71 * r - 0.115, y + 0.71 * r - 0.040, -0.71 * r + 0.115, y + 0.71 * r + 0.040, "pg_WPT"); word("wmr_t", -0.71 * r, y + 0.71 * r, nil, "C", "CenterCenter", "pg_WPT", "MFD_WRNG", 0.047)
end
line("fpl_hl", -0.955, 1.086, 0.955, 1.086, 0.008, "GDU_EDGE", "pg_FPL")
-- flight plan: bracket from the waypoint left behind to the active one (1), arrow alone (2)
grp("act", 0, 0, "pg_FPL", { "MFD_ACTY", "MFD_ACTV" }, { { "move_up_down_using_parameter", 0, 1 }, { "parameter_in_range", 1, 0.5, 2.5 } })
line("act_1", -0.905, 0, -0.855, 0, 0.016, "GDU_M", "act"); poly("act_2", { { -0.822, 0 }, { -0.862, 0.028 }, { -0.862, -0.028 } }, "GDU_M", "act")
when("actb", "act", "MFD_ACTV", 1); line("act_3", -0.905, -0.008, -0.905, 0.113, 0.016, "GDU_M", "actb"); line("act_4", -0.905, 0.105, -0.840, 0.105, 0.016, "GDU_M", "actb")

-- ------------------------------------------------------------------ Map Setup: a grey page with a column of values
when("mset", "mfd_run", "MFD_PG", NUM.MAPSET)
area("ms_b", -1, BOT, 1, A, "GDU_SET", "mset")
line("ms_l", -0.985, BOT, -0.985, A - 0.012, 0.014, "GDU_SETL", "mset"); line("ms_t", -0.985, A - 0.012, 0.985, A - 0.012, 0.014, "GDU_SETL", "mset"); line("ms_r", 0.985, BOT, 0.985, A - 0.012, 0.014, "GDU_SETD", "mset")
area("ms_g", -0.94, 0.905, 0.94, 1.075, "GDU_SETV", "mset"); ring4("ms_gf", -0.94, 0.905, 0.94, 1.075, 0.009, "GDU_SETL", "mset")
area("ms_gt", -0.89, 1.045, -0.655, 1.105, "GDU_SET", "mset"); word("ms_gw", -0.875, 1.075, "GROUP", "W", "LeftCenter", "mset")
for k = 1, 13 do
    local g = "ms_v" .. k
    grp(g, 0, 0, "mset", { "MFD_MSN" }, { { "parameter_in_range", 0, k - 0.5, 99 } })
    local y = 0.735 - (k - 1) * 0.1255
    area(g .. "a", 0.13, y - 0.063, 0.94, y + 0.063, "GDU_SETV", g)
end

-- ------------------------------------------------------------------ texts the pages put where they want: bars, then letters
local function pools(lay, parent)
    local cols = {}
    for c in pairs(L.BARS[lay]) do cols[#cols + 1] = c end
    table.sort(cols, function(a, b) return (a == "K" and "0" or a) < (b == "K" and "0" or b) end)       -- (black bands under coloured ones)
    for _, c in ipairs(cols) do for i = 1, L.BARS[lay][c] do local n = "MT_B" .. lay .. c .. i; glyphs(string.lower(n), 0, 0, "GDU_F" .. c, TS / CAP, L.ADV, "LeftCenter", parent, n .. "_S", nil, n .. "_X", n .. "_Y") end end
    cols = {}
    for c in pairs(L.TEXT[lay]) do cols[#cols + 1] = c end
    table.sort(cols)
    for _, c in ipairs(cols) do for i = 1, L.TEXT[lay][c] do local n = "MT_T" .. lay .. c .. i; glyphs(string.lower(n), 0, 0, "GDU_F" .. c, TS / CAP, L.ADV, "LeftCenter", parent, n .. "_S", nil, n .. "_X", n .. "_Y") end end
end
pools(1, "mfd_run")

-- ------------------------------------------------------------------ traffic over the pages (created after them: later elements cover earlier ones)
-- pop-up: a new traffic advisory over any other page
when("pop", "mfd_run", "MFD_POP", 1)
area("pop_b", -0.995, BOT + 0.005, -0.115, -0.265, "GDU_SETL", "pop"); area("pop_k", -0.975, -1.020, -0.135, -0.365, "GDU_K", "pop")
word("pop_t", -0.555, -0.315, "TRAFFIC ADVISORY", "K", "CenterCenter", "pop", nil, 0.043)
word("pop_1", -0.555, -1.050, "PRESS \"ENT\" - TRFC PAGE", "K", "CenterCenter", "pop", nil, 0.036); word("pop_2", -0.555, -1.105, "PRESS \"CLR\" - PREV PAGE", "K", "CenterCenter", "pop", nil, 0.036)
band("pop_r", -0.555, -0.67, 0.255, 0.008, "GDU_EDGE", "pop", 0, 360, 40); band("pop_q", -0.555, -0.67, 0.085, 0.008, "GDU_EDGE", "pop", 0, 360, 24)
word("pop_a", -0.29, -0.43, "HDG UP", "C", "CenterCenter", "pop", nil, 0.036); word("pop_6", -0.355, -0.853, "6", "C", "CenterCenter", "pop", nil, 0.036); word("pop_3", -0.4785, -0.742, "2", "C", "CenterCenter", "pop", nil, 0.036)
grp("pop_own", -0.555, -0.67, "pop"); aircraft("pop_own", 0.55, 0.03)
-- symbols, turned with the map or the heading, their numbers upright
at("trat", "mfd_run", "MFD_TX", "MFD_TY")
turn("trro", "trat", "MFD_TROT")
for i = 1, L.TRAFFIC do
    local n, g = "MR" .. i, "mr" .. i
    at(g, "trro", n .. "_X", n .. "_Y")
    turn(g .. "u", g, "MFD_TUNR")
    glyphs(g .. "s", 0, 0, "GDU_SYM", 0.095, 0.095, "CenterCenter", g .. "u", n .. "_S")
    glyphs(g .. "a", 0.067, 0, "GDU_SYM", 0.070, 0.070, "CenterCenter", g .. "u", n .. "_A")
    for k, c in ipairs({ "W", "Y" }) do
        when(g .. "k" .. k, g .. "u", n .. "_K", k - 1)
        edged(g .. "t" .. k, 0, 0.075, nil, c, "CenterCenter", g .. "k" .. k, n .. "_U", 0.046); edged(g .. "b" .. k, 0, -0.075, nil, c, "CenterCenter", g .. "k" .. k, n .. "_D", 0.046)
    end
end
when("ban", "mfd_run", "MFD_BANV", 1)
plate("ban", -0.32, -1.125, 0.32, -1.030, "ban"); word("ban_t", 0, -1.078, nil, "Y", "CenterCenter", "ban", "MFD_BAN", 0.048)

-- ------------------------------------------------------------------ page name, page groups, boxes of the pages
local LY = -A + 0.143
rect("loc_bg", 0, -A + 0.095, 2.0, 0.19, "GDU_K", "mfd_run")
line("loc_ln", -1, BOT, 1, BOT, 0.009, "GDU_EDGE", "mfd_run")
when("loc", "mfd_run", "MFD_RUN", 1)
word("loc_n", -0.955, LY, nil, "W", "LeftCenter", "loc", "MFD_PAGE", 0.050)
for i, q in ipairs({ { "MAP", -0.10 }, { "AUX", 0.045 }, { "FPL", 0.19 } }) do
    when("loc_o" .. i, "loc", "MFD_GRP" .. i, 0); word("loc_a" .. i, q[2], LY, q[1], "D", "CenterCenter", "loc_o" .. i, nil, 0.050)
    when("loc_c" .. i, "loc", "MFD_GRP" .. i, 1); word("loc_b" .. i, q[2], LY, q[1], "C", "CenterCenter", "loc_c" .. i, nil, 0.050)
end
for p = 1, 4 do
    local x = 0.40 + (p - 1) * 0.079
    when("loc_e" .. p, "loc", "MFD_BOX" .. p, 1); ring4("loc_f" .. p, x - 0.018, LY - 0.031, x + 0.018, LY + 0.031, 0.007, "GDU_EDGE", "loc_e" .. p)
    when("loc_g" .. p, "loc", "MFD_BOX" .. p, 2); rect("loc_h" .. p, x, LY, 0.040, 0.066, "GDU_C", "loc_g" .. p)
end
softkeys("MFD", -A, "mfd_run")

-- ================================================================== windows over the page
-- grey window with light and dark edges
local function window(name, x0, y0, x1, y1, parent)
    area(name .. "b", x0, y0, x1, y1, "GDU_WIN", parent)
    local t = 0.022
    line(name .. "l", x0 + t / 2, y0, x0 + t / 2, y1, t, "GDU_WINL", parent); line(name .. "t", x0, y1 - t / 2, x1, y1 - t / 2, t, "GDU_WINL", parent)
    line(name .. "r", x1 - t / 2, y0, x1 - t / 2, y1, t, "GDU_WIND", parent); line(name .. "u", x0, y0 + t / 2, x1, y0 + t / 2, t, "GDU_WIND", parent)
    ring4(name .. "k", x0, y0, x1, y1, 0.008, "GDU_K", parent)
end
when("wmenu", "mfd_run", "MFD_WIN", 1)
for n = 1, 6 do
    local g = "wm" .. n
    when(g, "wmenu", "MFD_WNN", n)
    local y1 = 0.150 - n * 0.105 - 0.235
    window(g, -0.92, y1, 0.92, 0.420, g)
    local top, bot = 0.238, 0.150 - (n - 1) * 0.105 - 0.075
    area(g .. "i", -0.84, bot, 0.84, top, "GDU_K", g); ring4(g .. "j", -0.84, bot, 0.84, top, 0.008, "GDU_EDGE", g)
    area(g .. "o", -0.80, top - 0.020, -0.80 + 7 * L.ADV + 0.03, top + 0.035, "GDU_WIN", g); word(g .. "p", -0.785, top + 0.004, "OPTIONS", "W", "LeftCenter", g)
end
when("walert", "mfd_run", "MFD_WIN", 2)
window("wal", -0.96, -0.80, 0.96, 1.215, "walert"); area("wal_i", -0.88, -0.60, 0.88, 1.025, "GDU_K", "walert"); ring4("wal_j", -0.88, -0.60, 0.88, 1.025, 0.008, "GDU_EDGE", "walert")
-- list of choices, its upper left corner where the page wants it; 21 ... 26 have a heading
at("lst", "mfd_run", "MFD_PLX", "MFD_PLY")
for _, n in ipairs({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 21, 22, 23, 24, 25, 26 }) do
    local g = "ls" .. n
    when(g, "lst", "MFD_PLN", n)
    local rows, head = n % 20, n > 20
    local w = head and 0.42 or 0.395
    local h = rows * 0.095 + (head and 0.115 or 0) + 0.056
    window(g, 0, -h, w, 0, g); area(g .. "i", 0.024, -h + 0.024, w - 0.024, -0.024, "GDU_K", g)
    if head then line(g .. "h", 0.024, -0.134, w - 0.024, -0.134, 0.008, "GDU_EDGE", g) end
end
pools(2, "mfd_run")

-- display brightness (AUX > SYSTEM SETUP): darkening overlay
for k = 1, 12 do rect("mfd_dim" .. k, 0, 0, 2.0, 2 * A, "G500_BRT_" .. k, "mfd_root", { "G500_DIM" }, { { "parameter_in_range", 0, k - 0.5, k + 0.5 } }) end
