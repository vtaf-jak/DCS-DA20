-- GNS 430W display (240 x 128 pixel colour LCD), after the GNS 430W Pilot's Guide 190-00356-00.
--   left: COM and VLOC windows, three annunciation lines (terrain, phase of flight, integrity); bottom line: CDI source, OBS / SUSP, MSG,
--   page group or the waypoint and turn prompts
--   main: one page out of layouts.lua (windows, labels), the map or terrain picture, and texts, symbols and cursor bars that the unit places
--   (Systems/GNS/draw.lua); on top of it menus and other windows over a darkened page
-- Positions in display pixels: PX(x), PY(y) convert to screen units.
CLIP_BASE = 6                                       -- clipping levels 7 and 8, see da20_ind_defs.lua
dofile(LockOn_Options.script_path .. "Indicators/da20_ind_defs.lua")
dofile(LockOn_Options.script_path .. "Indicators/display_sizes.lua")
dofile(LockOn_Options.script_path .. "Indicators/GNS430/layouts.lua")
HALF_W = DISPLAY_HALF_W.GNS
MIN_LINE = 0.0085
local A = ASPECT
local U = 2 / 240                                   -- one display pixel in screen units
local function PX(x) return -1 + x * U end
local function PY(y) return A - y * U end

-- frame of a window in one piece (there are nearly two hundred of them)
local function frame(name, cx, cy, w, h, t, material, parent)
    if t < MIN_LINE then t = MIN_LINE end
    local a, b, k = w / 2, h / 2, t / 2
    local e = CreateElement "ceMeshPoly"
    e.name = name; e.init_pos = { cx, cy, 0 }; e.parent_element = parent
    e.h_clip_relation = h_clip_relations.COMPARE; e.level = CLIP_BASE + 1
    e.additive_alpha = false; e.collimated = false; e.use_mipfilter = true
    e.primitivetype = "triangles"; e.material = material
    e.vertices = { { -a - k, -b - k }, { -a - k, b + k }, { a + k, b + k }, { a + k, -b - k }, { -a + k, -b + k }, { -a + k, b - k }, { a - k, b - k }, { a - k, -b + k } }
    e.indices = { 0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7 }
    Add(e)
    return e
end
-- text with letters of the size s (GNS_LETTERS): DCS stretches each letter cell to distance x height
local function letters(e, s)
    local cap, adv = GNS_LETTERS[s][1], GNS_LETTERS[s][2]
    if s == "Y" then e.stringdefs = { 10 * U * HALF_W, 10 * U * HALF_W, 0, 0 }
    else e.stringdefs = { cap / FONT_CAP * U * HALF_W, adv * U * HALF_W, 0, 0 } end
    return e
end
local function label(name, x, y, value, font, s, align, parent, param)
    return letters(text(name, x, y, value, font, 0.1, align or "LeftCenter", parent, param), s)
end
-- a text the unit moves: parameters <n>_S text (a blank: not there), _X _Y place (screen units)
local function sprite(name, n, font, parent, h, w)
    local e = CreateElement "ceStringPoly"
    e.name = name; e.init_pos = { 0, 0, 0 }; e.parent_element = parent
    e.h_clip_relation = h_clip_relations.COMPARE; e.level = CLIP_BASE + 1
    e.additive_alpha = false; e.collimated = false; e.use_mipfilter = true
    e.material = font; e.alignment = "LeftCenter"
    e.stringdefs = { h * U * HALF_W, w * U * HALF_W, 0, 0 }
    e.element_params = { n .. "_S", "DA20_TXT_READY", n .. "_X", n .. "_Y" }
    e.formats = { "%s" }
    e.controllers = { { "parameter_in_range", 1, 0.5, 1.5 }, { "move_left_right_using_parameter", 2, HALF_W }, { "move_up_down_using_parameter", 3, HALF_W }, { "text_using_parameter", 0, 0 } }
    Add(e)
    return e
end
local TFONT = { G = "GNS_TG", W = "GNS_FW", C = "GNS_TC", M = "GNS_TM", K = "GNS_FK", D = "GNS_TD", Y = "GNS_FY", B = "GNS_TB", E = "GNS_TE" }
local function pool(id, parent)
    local kind = string.sub(id, 2, 2)
    local cols = {}
    for c in pairs(GNS_POOL[id]) do cols[#cols + 1] = c end
    table.sort(cols)
    for _, c in ipairs(cols) do
        for i = 1, GNS_POOL[id][c] do
            local n = "GNS_" .. id .. c .. i
            local name = string.lower(id .. c) .. i
            if kind == "A" then sprite(name, n, "GNS_H" .. string.sub(c, 1, 1), parent, string.sub(c, 2) == "L" and 12.5 or 9, 2)
            elseif kind == "Y" then sprite(name, n, "GNS_Y" .. c, parent, 10, 10)
            else local l = GNS_LETTERS[kind]; sprite(name, n, TFONT[c], parent, l[1] / FONT_CAP, l[2]) end
        end
    end
end
-- black window with a cyan frame (display pixels: left, top, right, bottom)
local function window(name, x0, y0, x1, y1, parent)
    rect(name .. "_w", PX((x0 + x1) / 2), PY((y0 + y1) / 2), (x1 - x0) * U, (y1 - y0) * U, "GNS_BG", parent)
    frame(name .. "_wf", PX((x0 + x1) / 2), PY((y0 + y1) / 2), (x1 - x0) * U, (y1 - y0) * U, 1.0 * U, "GNS_LINE", parent)
end
local function when(name, parent, param, lo, hi) return grp(name, 0, 0, parent, { param }, { { "parameter_in_range", 0, lo - 0.5, (hi or lo) + 0.5 } }) end
local function at_xy(name, parent, px, py, extra_params, extra_ctrl)
    local params = { px, py }
    local ctrl = { { "move_left_right_using_parameter", 0, 1 }, { "move_up_down_using_parameter", 1, 1 } }
    if extra_params then for i, p in ipairs(extra_params) do params[#params + 1] = p; ctrl[#ctrl + 1] = { extra_ctrl[i][1], 1 + i, extra_ctrl[i][3], extra_ctrl[i][4] } end end
    return grp(name, 0, 0, parent, params, ctrl)
end

grp("gns_root", 0, 0, nil, { "GNS_PWR" }, { vis(0) })
mask_rect("gns_mask", 0, 0, 2.0, 2 * A, "gns_root", h_clip_relations.REWRITE_LEVEL, 1)
rect("page_bg", 0, 0, 2.0, 2 * A, "GNS_BLUE", "gns_root")

-- ---------------------------------------------------------------- pages
for i, l in ipairs(GNS_LAYOUTS) do
    local g = "lay" .. i
    when(g, "gns_root", "GNS_LAY", i)
    if l.black then rect(g .. "_bk", 0, 0, 2.0, 2 * A, "GNS_BG", g) end
    for k, w in ipairs(l.w or {}) do
        if l.plain == true or l.plain == k then rect(g .. "_" .. k, PX((w[1] + w[3]) / 2), PY((w[2] + w[4]) / 2), (w[3] - w[1]) * U, (w[4] - w[2]) * U, "GNS_BG", g)
        else window(g .. "_" .. k, w[1], w[2], w[3], w[4], g) end
    end
    for k, s in ipairs(l.s or {}) do
        label(g .. "_s" .. k, PX(s[1]), PY(s[2]), s[3], s[5] == "W" and "GNS_FW" or (s[5] == "G" and "GNS_TG" or "GNS_TC"), "S", s[4] == "c" and "CenterCenter" or (s[4] == "r" and "RightCenter" or "LeftCenter"), g)
    end
end

-- ---------------------------------------------------------------- picture made of small blocks: map (GNS_RAS 1), terrain (2)
do
    local w, h = GNS_RPX * U, GNS_RPX * U
    when("ras", "gns_root", "GNS_RAS", 1, 2); when("ras1", "ras", "GNS_RAS", 1); when("ras2", "ras", "GNS_RAS", 2)
    for r = 1, GNS_RROWS do
        local y = PY((r - 0.5) * GNS_RPX)
        for k, c in ipairs(GNS_RCH) do
            for m = 1, (c == "A" or c == "B") and 2 or 1 do
                local col = m == 2 and (c == "A" and "Y" or "R") or c
                local both = not (c == "A" or c == "B")
                local e = text("r" .. r .. c .. m, PX(GNS_RX0), y, nil, "GNS_R" .. col, 0.05, "LeftCenter", both and "ras" or "ras" .. m, "GNS_R" .. r .. "_" .. k)
                e.stringdefs = { (h + 0.0006) * HALF_W, w * HALF_W, 0, 0 }
            end
        end
    end
end

-- ---------------------------------------------------------------- Default NAV page: course deviation
grp("dnav", 0, 0, "gns_root", { "GNS_LAY" }, { { "parameter_in_range", 0, GNS_LAYOUT_ID.DNAV - 0.5, GNS_LAYOUT_ID.DNAV + 0.5 } })
local CX, CY, DOT = PX(149), PY(16), 16 * U
for i = -5, 5 do if i ~= 0 then rect("dn_dot" .. i, CX + i * DOT, CY, 3.6 * U, 3.6 * U, "GNS_DOT", "dnav") end end
grp("dn_ndl", 0, 0, "dnav", { "GNS_DN_DEV" }, { { "parameter_in_range", 0, -5.3, 5.3 }, { "move_left_right_using_parameter", 0, DOT } })
frame("dn_ndl_r", CX, PY(17.5), 4 * U, 27 * U, 1.0 * U, "GNS_DATA", "dn_ndl")
when("dn_l", "dnav", "GNS_DN_OFF", -1); poly("dn_l_p", { { -5 * U, 0 }, { 4 * U, 6 * U }, { 4 * U, -6 * U } }, "GNS_DATA", "dn_l", PX(68), PY(12))
when("dn_r", "dnav", "GNS_DN_OFF", 1); poly("dn_r_p", { { 5 * U, 0 }, { -4 * U, -6 * U }, { -4 * U, 6 * U } }, "GNS_DATA", "dn_r", PX(230), PY(12))
when("dn_to", "dnav", "GNS_DN_TOFR", 1); poly("dn_to_p", { { -9 * U, -4 * U }, { 0, 5 * U }, { 9 * U, -4 * U } }, "GNS_DATA", "dn_to", CX, PY(12))
when("dn_fr", "dnav", "GNS_DN_TOFR", -1); poly("dn_fr_p", { { -9 * U, 4 * U }, { 9 * U, 4 * U }, { 0, -5 * U } }, "GNS_DATA", "dn_fr", CX, PY(21))

-- ---------------------------------------------------------------- Position page: track tape (30 degrees = 24 pixels)
grp("ptape", 0, 0, "gns_root", { "GNS_LAY" }, { { "parameter_in_range", 0, GNS_LAYOUT_ID.POS - 0.5, GNS_LAYOUT_ID.POS + 0.5 } })
grp("ptick", 0, 0, "ptape", { "GNS_TAPE" }, { { "move_left_right_using_parameter", 0, U } })
for i = -22, 22 do line("ptk" .. i, PX(149 + i * 4), PY(30.5), PX(149 + i * 4), PY(i % 6 == 0 and 23 or 26), 0.9 * U, "GNS_DATA", "ptick") end
poly("ptri", { { 0, 4 * U }, { 4 * U, -3 * U }, { -4 * U, -3 * U } }, "GNS_WHITE", "ptape", PX(149), PY(29))
rect("ptl", PX(59), PY(26), 3 * U, 12 * U, "GNS_BLUE", "ptape"); rect("ptr", PX(239.3), PY(26), 2.4 * U, 12 * U, "GNS_BLUE", "ptape")

-- ---------------------------------------------------------------- Satellite Status page: sky view
grp("sky", 0, 0, "gns_root", { "GNS_LAY" }, { { "parameter_in_range", 0, GNS_LAYOUT_ID.SAT - 0.5, GNS_LAYOUT_ID.SAT + 0.5 } })
circle("sky_o", PX(104), PY(38.5), 34 * U, 0.9 * U, "GNS_LINE", "sky", 40); circle("sky_i", PX(104), PY(38.5), 17 * U, 0.9 * U, "GNS_LINE", "sky", 28)
for k = 1, 3 do line("sig" .. k, PX(62), PY(82 + 8 * k), PX(236), PY(82 + 8 * k), 0.7 * U, "GNS_LINE", "sky") end
line("sky_n", PX(65), PY(14), PX(65), PY(5), 1.0 * U, "GNS_DATA", "sky"); poly("sky_na", { { -2.5 * U, -2 * U }, { 0, 3 * U }, { 2.5 * U, -2 * U } }, "GNS_DATA", "sky", PX(65), PY(5.5))
label("sky_nt", PX(65), PY(18), "N", "GNS_TG", "S", "CenterCenter", "sky")

-- ---------------------------------------------------------------- Terrain and traffic pages: rings; terrain view 360 or 120 degrees
grp("t360", 0, 0, "gns_root", { "GNS_TVIEW" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
for q, r in ipairs({ 23.5, 47 }) do for k = 0, 35 do
    local a0, a1 = math.rad(k * 10 + 1.5), math.rad(k * 10 + 6)
    line("t36" .. q .. "_" .. k, PX(149) + r * U * math.sin(a0), PY(65) + r * U * math.cos(a0), PX(149) + r * U * math.sin(a1), PY(65) + r * U * math.cos(a1), 0.9 * U, "GNS_DATA", "t360")
end end
grp("t120", 0, 0, "gns_root", { "GNS_TVIEW" }, { { "parameter_in_range", 0, 1.5, 2.5 } })
for q, r in ipairs({ 47, 94 }) do
    circle("t12" .. q, PX(149), PY(110), r * U, 0.9 * U, "GNS_LINE", "t120", 20, math.rad(30), math.rad(150))
end
for q, a in ipairs({ -60, 60 }) do line("t12l" .. q, PX(149), PY(110), PX(149) + 94 * U * math.sin(math.rad(a)), PY(110) + 94 * U * math.cos(math.rad(a)), 0.9 * U, "GNS_LINE", "t120") end

-- ---------------------------------------------------------------- cursor bars, symbols, texts
pool("BA", "gns_root"); pool("SY", "gns_root"); pool("TS", "gns_root"); pool("TL", "gns_root"); pool("TX", "gns_root"); pool("TT", "gns_root")

-- north arrow (turns with the map), own aircraft (white; yellow without GPS), map pointer
at_xy("mnorp", "gns_root", "GNS_NOR_X", "GNS_NOR_Y", { "GNS_NOR_V" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
grp("mnor", 0, 0, "mnorp", { "GNS_NOR_R" }, { { "rotate_using_parameter", 0, 1 } })
do
    local q = { { 0, 11 }, { 7, -9 }, { 0, -4.5 }, { -7, -9 } }
    for k = 1, 4 do local a, b = q[k], q[k % 4 + 1]; line("mnor" .. k, a[1] * U, a[2] * U, b[1] * U, b[2] * U, 0.9 * U, "GNS_WHITE", "mnor") end
end
label("mnor_n", 0, -0.5 * U, "N", "GNS_FW", "S", "CenterCenter", "mnor")
at_xy("mownp", "gns_root", "GNS_OWN_X", "GNS_OWN_Y", { "GNS_OWN_V" }, { { "parameter_in_range", 0, 0.5, 2.5 } })
grp("mown", 0, 0, "mownp", { "GNS_OWN_R" }, { { "rotate_using_parameter", 0, 1 } })
for k, m in ipairs({ "GNS_WHITE", "GNS_YEL" }) do
    local g = when("mown" .. k, "mown", "GNS_OWN_V", k).name
    rect(g .. "f", 0, -0.5 * U, 2.6 * U, 13 * U, m, g); rect(g .. "w", 0, 1.5 * U, 14 * U, 2.8 * U, m, g); rect(g .. "t", 0, -6 * U, 7 * U, 2.0 * U, m, g)
end
at_xy("mptr", "gns_root", "GNS_PTR_X", "GNS_PTR_Y", { "GNS_PTR_V" }, { { "parameter_in_range", 0, 0.5, 1.5 } })
poly("mptr_a", { { 0, 0 }, { 9 * U, -6 * U }, { 5.4 * U, -6.6 * U } }, "GNS_WHITE", "mptr"); poly("mptr_b", { { 0, 0 }, { 5.4 * U, -6.6 * U }, { 3.6 * U, -10 * U } }, "GNS_WHITE", "mptr")
line("mptr_c", 4 * U, -6 * U, 10 * U, -14 * U, 2.6 * U, "GNS_WHITE", "mptr")

-- scroll bar of a list: a line with a thumb
when("sbar", "gns_root", "GNS_SB_V", 1); line("sbar_l", PX(235.6), PY(45), PX(235.6), PY(110), 0.8 * U, "GNS_LINE", "sbar")
grp("sbar_t", 0, 0, "sbar", { "GNS_SB_Y" }, { { "move_up_down_using_parameter", 0, 1 } }); rect("sbar_r", PX(235.6), 0, 2.6 * U, 14 * U, "GNS_LINE", "sbar_t")

-- ---------------------------------------------------------------- radios and annunciations (not on the self-test pages)
when("left", "gns_root", "GNS_LEFT", 1)
rect("left_bg", PX(28.5), PY(43.5), 57 * U, 87 * U, "GNS_BLUE", "left")
local function freq_box(n, y0, act_p, sby_p, tune_val)
    frame(n .. "_f", PX(28.5), PY(y0 + 21.5), 55.5 * U, 42.5 * U, 1.0 * U, "GNS_LINE", "left")
    label(n .. "_l", PX(3), PY(y0 + 5), nil, "GNS_TC", "S", "LeftCenter", "left", n == "com" and "GNS_COM_LBL" or "GNS_NAV_LBL")
    local e = text(n .. "_a", PX(3), PY(y0 + 17), nil, "GNS_FW", 0.1, "LeftCenter", "left", act_p)
    e.stringdefs = { 11 / FONT_CAP * U * HALF_W, 7.5 * U * HALF_W, 0, 0 }
    -- standby: cyan, or inverted (cyan field, blue text) where the tuning cursor is
    when(n .. "_sn", "left", "GNS_TUNE_NAV", 1 - tune_val)
    e = text(n .. "_s", PX(3), PY(y0 + 33.5), nil, "GNS_TC", 0.1, "LeftCenter", n .. "_sn", sby_p)
    e.stringdefs = { 11 / FONT_CAP * U * HALF_W, 7.5 * U * HALF_W, 0, 0 }
    when(n .. "_st", "left", "GNS_TUNE_NAV", tune_val)
    rect(n .. "_st_bg", PX(28.5), PY(y0 + 33.5), 54 * U, 16 * U, "GNS_DOT", n .. "_st")
    e = text(n .. "_st_t", PX(3), PY(y0 + 33.5), nil, "GNS_FB", 0.1, "LeftCenter", n .. "_st", sby_p)
    e.stringdefs = { 11 / FONT_CAP * U * HALF_W, 7.5 * U * HALF_W, 0, 0 }
end
freq_box("com", 0, "GNS_COM_ACT", "GNS_COM_SBY", 0)
freq_box("nav", 43, "GNS_NAV_ACT", "GNS_NAV_SBY", 1)
rect("ann_bg", PX(28.5), PY(103), 57 * U, 32 * U, "GNS_BG", "left")
for k, y in ipairs({ 87.5, 98.5, 109 }) do line("ann_ln" .. k, PX(0.5), PY(y), PX(57), PY(y), 1.0 * U, "GNS_LINE", "left") end
line("ann_lv", PX(57), PY(87), PX(57), PY(119), 1.0 * U, "GNS_LINE", "left"); line("ann_ll", PX(0.6), PY(87), PX(0.6), PY(119), 1.0 * U, "GNS_LINE", "left")
-- three lines: 0 nothing, 1 green on black, 2 black on green, 3 black on yellow, 4 black on white
for k, y in ipairs({ 93, 103.8, 114 }) do
    for m, v in ipairs({ { nil, "GNS_TG" }, { "GNS_DATA", "GNS_FK" }, { "GNS_YEL", "GNS_FK" }, { "GNS_WHITE", "GNS_FK" } }) do
        local g = "an" .. k .. "_" .. m
        when(g, "left", "GNS_AN" .. k .. "_C", m)
        if v[1] then rect(g .. "b", PX(28.8), PY(y), 55 * U, 9.2 * U, v[1], g) end
        label(g .. "t", PX(28.8), PY(y), nil, v[2], "S", "CenterCenter", g, "GNS_AN" .. k)
    end
end
rect("bot_bg", PX(72), PY(123.5), 144 * U, 9 * U, "GNS_BG", "left"); rect("bot_bl", PX(192), PY(123.5), 96 * U, 9 * U, "GNS_BLUE", "left")
line("bot_ln", PX(0), PY(118.8), PX(240), PY(118.8), 0.8 * U, "GNS_LINE", "left")
when("cdi_g", "left", "DA20_CDI_SRC", 0); label("cdi_gt", PX(6), PY(123.7), "GPS", "GNS_TG", "S", "LeftCenter", "cdi_g")
when("cdi_v", "left", "DA20_CDI_SRC", 1); label("cdi_vt", PX(6), PY(123.7), "VLOC", "GNS_FW", "S", "LeftCenter", "cdi_v")
label("ann_obs", PX(52), PY(123.7), nil, "GNS_TG", "S", "LeftCenter", "left", "GNS_ANN_OBS")
when("ann_msg", "left", "GNS_ANN_MSG", 1); label("ann_msg_t", PX(104), PY(123.7), "MSG", "GNS_FY", "S", "LeftCenter", "ann_msg")
when("ann_msk", "left", "GNS_ANN_MSG", 2); rect("ann_msk_b", PX(113), PY(123.5), 22 * U, 9 * U, "GNS_YEL", "ann_msk"); label("ann_msk_t", PX(104), PY(123.7), "MSG", "GNS_FK", "S", "LeftCenter", "ann_msk")
-- page group with a box for each page
label("pg_name", PX(163), PY(123.7), nil, "GNS_FW", "S", "RightCenter", "left", "GNS_PG_NAME")
for i = 1, 11 do
    local x = PX(168 + (i - 1) * 6.5)
    when("pg" .. i, "left", "GNS_PG_N", i, 11); frame("pg" .. i .. "_f", x, PY(123.7), 4.6 * U, 6 * U, 0.8 * U, "GNS_LINE", "pg" .. i)
    when("pg" .. i .. "_on", "pg" .. i, "GNS_PG_I", i); rect("pg" .. i .. "_r", x, PY(123.7), 5 * U, 7 * U, "GNS_WHITE", "pg" .. i .. "_on")
end
-- waypoint and turn prompts over the page group
when("prm", "left", "GNS_PRM_V", 1); rect("prm_b", PX(192), PY(123.5), 95 * U, 9 * U, "GNS_WHITE", "prm")
label("prm_t", PX(148), PY(123.7), nil, "GNS_FK", "S", "LeftCenter", "prm", "GNS_PRM")

-- ---------------------------------------------------------------- windows on top: menus, lists, questions
when("pop", "gns_root", "GNS_POP", 1)
rect("pop_sh", PX(149), PY(59), 182 * U, 118 * U, "GNS_SHEET", "pop")
at_xy("popw", "pop", "GNS_POP_X", "GNS_POP_Y")               -- its top left corner
for i, w in ipairs(GNS_POPW) do
    when("pw" .. i, "popw", "GNS_POP_W", i)
    for r = 1, GNS_POPR do
        local g, h = "pw" .. i .. "_" .. r, gns_pop_h(r)
        when(g, "pw" .. i, "GNS_POP_R", r)
        rect(g .. "a", w / 2 * U, -h / 2 * U, w * U, h * U, "GNS_WHITE", g); rect(g .. "b", w / 2 * U, -h / 2 * U, (w - 2) * U, (h - 2) * U, "GNS_LINE", g)
        rect(g .. "c", w / 2 * U, -h / 2 * U, (w - 7) * U, (h - 7) * U, "GNS_WIN", g)
        line(g .. "l", 7 * U, -17 * U, (w - 7) * U, -17 * U, 0.9 * U, "GNS_LINE", g)
        line(g .. "s", (w - 5.5) * U, -20 * U, (w - 5.5) * U, -(h - 6) * U, 0.8 * U, "GNS_LINE", when(g .. "sv", g, "GNS_POP_SB", 1).name)
    end
end
grp("pop_th", 0, 0, "pop", { "GNS_POP_SX", "GNS_POP_SY", "GNS_POP_SB" }, { { "move_left_right_using_parameter", 0, 1 }, { "move_up_down_using_parameter", 1, 1 }, { "parameter_in_range", 2, 0.5, 1.5 } })
rect("pop_tr", 0, 0, 2.6 * U, 11 * U, "GNS_DOT", "pop_th")
pool("QA", "pop"); pool("QY", "pop"); pool("QL", "pop")

-- brightness: by itself after dark, or as set on the Display page
dimmer("gns", "GNS_DIM", "gns_root", A)
