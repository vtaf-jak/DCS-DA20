-- Drawing helpers of the two G500 pages (Indicators/PFD, Indicators/MFD), on top of da20_ind_defs.lua. Coordinates and sizes in display units
-- (x -1 .. 1), sizes of texts = height of their capitals.
-- LVL: clipping level of what is drawn next (2 inside a window opened with open_win).
local sin, cos, rad = math.sin, math.cos, math.rad
LVL = 1

function at(name, parent, px, py) return grp(name, 0, 0, parent, { px, py }, { { "move_left_right_using_parameter", 0, 1 }, { "move_up_down_using_parameter", 1, 1 } }) end
function turn(name, parent, p, x, y) return grp(name, x or 0, y or 0, parent, { p }, { { "rotate_using_parameter", 0, 1 } }) end
function when(name, parent, p, lo, hi) return grp(name, 0, 0, parent, { p }, { { "parameter_in_range", 0, (lo or 1) - 0.5, (hi or lo or 1) + 0.5 } }) end
-- text with letter cells of a given height and width (display units); param: the text comes from it, px, py: so does its place
function glyphs(name, x, y, font, h, w, align, parent, param, value, px, py)
    local e = CreateElement "ceStringPoly"
    e.name = name; e.init_pos = { x, y, 0 }; e.parent_element = parent
    e.h_clip_relation = h_clip_relations.COMPARE; e.level = CLIP_BASE + LVL
    e.additive_alpha = false; e.collimated = false; e.use_mipfilter = true
    e.material = font; e.alignment = align or "LeftCenter"
    e.stringdefs = { h * HALF_W, w * HALF_W, 0, 0 }
    if param then
        e.element_params = { param, "DA20_TXT_READY", px, py }
        e.formats = { "%s" }
        local c = { { "parameter_in_range", 1, 0.5, 1.5 } }
        if px then c[2] = { "move_left_right_using_parameter", 2, HALF_W }; c[3] = { "move_up_down_using_parameter", 3, HALF_W } end
        c[#c + 1] = { "text_using_parameter", 0, 0 }
        e.controllers = c
    else e.value = value end
    Add(e)
    return e
end
TS, CAP = 0.049, 0.54                                          -- height of the capitals on text pages; share of the letter cell they fill
function word(name, x, y, value, col, align, parent, param, size)
    size = size or TS
    return glyphs(name, x, y, "GDU_F" .. (col or "W"), size / CAP, size / CAP * 0.42, align, parent, param, value)
end
-- the same with a black edge, for the map
function edged(name, x, y, value, col, align, parent, param, size)
    glyphs(name .. "h", x, y, "GDU_HALO", size / CAP, size / CAP * 0.42, align, parent, param, value)
    return word(name, x, y, value, col, align, parent, param, size)
end
-- frame in one piece
function ring4(name, x0, y0, x1, y1, t, material, parent)
    if t < MIN_LINE then t = MIN_LINE end
    local a, b, k = (x1 - x0) / 2, (y1 - y0) / 2, t / 2
    local e = CreateElement "ceMeshPoly"
    e.name = name; e.init_pos = { (x0 + x1) / 2, (y0 + y1) / 2, 0 }; e.parent_element = parent
    e.h_clip_relation = h_clip_relations.COMPARE; e.level = CLIP_BASE + LVL
    e.additive_alpha = false; e.collimated = false; e.use_mipfilter = true
    e.primitivetype = "triangles"; e.material = material
    e.vertices = { { -a - k, -b - k }, { -a - k, b + k }, { a + k, b + k }, { a + k, -b - k }, { -a + k, -b + k }, { -a + k, b - k }, { a - k, b - k }, { a - k, -b + k } }
    e.indices = { 0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7 }
    Add(e)
    return e
end
function area(name, x0, y0, x1, y1, material, parent, p, c) return rect(name, (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0, material, parent, p, c) end
-- circle or part of one in one piece (angles in degrees, counterclockwise from the right)
function band(name, x, y, r, t, material, parent, a0, a1, segs)
    a0, a1 = rad(a0 or 0), rad(a1 or 360)
    segs = segs or 72
    if t < MIN_LINE then t = MIN_LINE end
    local v, idx = {}, {}
    for i = 0, segs do
        local a = a0 + (a1 - a0) * i / segs
        v[#v + 1] = { (r - t / 2) * cos(a), (r - t / 2) * sin(a) }; v[#v + 1] = { (r + t / 2) * cos(a), (r + t / 2) * sin(a) }
        if i > 0 then local n = 2 * i; for _, q in ipairs({ n - 2, n - 1, n + 1, n - 2, n + 1, n }) do idx[#idx + 1] = q end end
    end
    local e = CreateElement "ceMeshPoly"
    e.name = name; e.init_pos = { x, y, 0 }; e.parent_element = parent
    e.h_clip_relation = h_clip_relations.COMPARE; e.level = CLIP_BASE + LVL
    e.additive_alpha = false; e.collimated = false; e.use_mipfilter = true
    e.primitivetype = "triangles"; e.vertices = v; e.indices = idx; e.material = material
    Add(e)
    return e
end
-- black plate with a grey edge and a text in it
function plate(name, x0, y0, x1, y1, parent, edge)
    area(name .. "_pb", x0, y0, x1, y1, "GDU_K", parent)
    ring4(name .. "_pf", x0, y0, x1, y1, 0.007, edge or "GDU_EDGE", parent)
end
-- a clipped window: open_win(...), draw, close_win(...). Groups inside it must be made after it was opened: DCS draws the children of a group
-- straight after the group
function open_win(name, x0, y0, x1, y1, parent)
    rect(name .. "_in", (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0, "G500_MASK", parent, nil, nil, 1, h_clip_relations.INCREASE_IF_LEVEL)
    LVL = 2
end
function close_win(name, x0, y0, x1, y1, parent)
    rect(name .. "_out", (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0, "G500_MASK", parent, nil, nil, 2, h_clip_relations.DECREASE_IF_LEVEL)
    LVL = 1
end
-- soft key labels in their tabs: white, chosen black on grey, not available dark. PRE_SK<i>_TXT, PRE_SK<i>_ST = 1, 2, 3
function softkeys(pre, y0, parent)
    local g = string.lower(pre) .. "_sk"
    for i = 1, 5 do
        local x, p = -0.8 + (i - 1) * 0.4, pre .. "_SK" .. i
        sk_tab(g .. "t" .. i, x, y0, parent)
        when(g .. "s" .. i, parent, p .. "_ST", 2); sk_tab_fill(g .. "f" .. i, x, y0, "G500_SKBG", g .. "s" .. i); word(g .. "k" .. i, x, y0 + 0.042, nil, "K", "CenterCenter", g .. "s" .. i, p .. "_TXT", 0.044)
        when(g .. "n" .. i, parent, p .. "_ST", 1); word(g .. "w" .. i, x, y0 + 0.042, nil, "W", "CenterCenter", g .. "n" .. i, p .. "_TXT", 0.044)
        when(g .. "d" .. i, parent, p .. "_ST", 3); word(g .. "e" .. i, x, y0 + 0.042, nil, "D", "CenterCenter", g .. "d" .. i, p .. "_TXT", 0.044)
    end
end
