-- helpers for building the DA20-C1 indicator pages
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

ASPECT = GetAspect and GetAspect() or 0.75
FONT_CAP = 0.54            -- capital height / cell height in da20_font
FONT_ADV = 0.42            -- character advance / cell height (cells are 64 x 128 px, glyphs widened to match)
NOCLIP = h_clip_relations.NULL or 0
-- All displays share one stencil buffer in DCS: what one display marks as its area stays marked while the next one is drawn. So every
-- display that clips needs levels of its own, or its map shows on its neighbour. A page sets CLIP_BASE before it loads this file; level 1
-- of the page is CLIP_BASE + 1 in the buffer. PFD 0, MFD 3, GNS 430 6.
CLIP_BASE = CLIP_BASE or 0

-- DCS takes the distances of the move_*_using_parameter controllers in metres on the panel, like text sizes,
-- while vertices and init_pos are in screen units (x = -1..1 across the display). The pages write every move gain
-- in screen units per unit of parameter; scale it here with the display's half width (HALF_W, metres per screen
-- unit, set by each page). Always a new table, because some helpers share one controllers list between elements.
local MOVES = { move_up_down_using_parameter = true, move_left_right_using_parameter = true }
local function scaled(list)
    if not list then return nil end
    local k = HALF_W or 0.0495
    local out = {}
    for i = 1, #list do
        local c = list[i]
        if MOVES[c[1]] and c[3] then
            local cc = { c[1], c[2], c[3] * k }
            for j = 4, #c do cc[j] = c[j] end
            out[i] = cc
        else
            out[i] = c
        end
    end
    return out
end

local function base(e, name, x, y, parent, level, clip)
    e.name = name
    e.init_pos = { x or 0, y or 0, 0 }
    if parent then e.parent_element = parent end
    e.h_clip_relation = clip or h_clip_relations.COMPARE
    e.level = CLIP_BASE + (level or 1)
    e.additive_alpha = false
    e.collimated = false
    e.use_mipfilter = true
    return e
end

-- invisible group node
function grp(name, x, y, parent, params, controllers)
    local e = base(CreateElement "ceSimple", name, x, y, parent)
    if params then e.element_params = params end
    if controllers then e.controllers = scaled(controllers) end
    Add(e)
    return e
end

-- filled polygon from a vertex list (triangle fan)
function poly(name, verts, material, parent, x, y, params, controllers, level, clip)
    local e = base(CreateElement "ceMeshPoly", name, x, y, parent, level, clip)
    e.primitivetype = "triangles"
    e.vertices = verts
    local idx = {}
    for i = 2, #verts - 1 do idx[#idx + 1] = 0; idx[#idx + 1] = i - 1; idx[#idx + 1] = i end
    e.indices = idx
    e.material = material
    if params then e.element_params = params end
    if controllers then e.controllers = scaled(controllers) end
    Add(e)
    return e
end

function rect(name, cx, cy, w, h, material, parent, params, controllers, level, clip)
    local hw, hh = w / 2, h / 2
    return poly(name, { { -hw, -hh }, { -hw, hh }, { hw, hh }, { hw, -hh } }, material, parent, cx, cy, params, controllers, level, clip)
end

-- darkening overlays over a whole display, chosen by a brightness parameter (0 = none .. 9 = darkest); add them last
function dimmer(prefix, param, parent, a)
    for k = 1, 9 do
        rect(prefix .. "_dim" .. k, 0, 0, 2.0, 2 * a, "G500_DIM_" .. k, parent, { param }, { { "parameter_in_range", 0, k - 0.5, k + 0.5 } }, 1, NOCLIP)
    end
end

-- Seen from the seat on a 1080p screen half a display is only about 115 pixels wide. A page may set MIN_LINE (no line thinner than
-- this) and SMALL_TEXT (letters up to 0.052 high are drawn larger by this factor), so that it stays readable there.
MIN_LINE, SMALL_TEXT = nil, nil

-- thick line segment as a quad
function line(name, x1, y1, x2, y2, width, material, parent, params, controllers, level, clip)
    local dx, dy = x2 - x1, y2 - y1
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 1e-6 then return nil end
    if MIN_LINE and width < MIN_LINE then width = MIN_LINE end
    local nx, ny = -dy / l * width / 2, dx / l * width / 2
    return poly(name, { { x1 + nx, y1 + ny }, { x2 + nx, y2 + ny }, { x2 - nx, y2 - ny }, { x1 - nx, y1 - ny } },
        material, parent, 0, 0, params, controllers, level, clip)
end

-- solid line between two points that move (see pline in Systems/da20_common.lua): name_X/_Y, _EX/_EY = ends, _R = direction,
-- _K = which bar length fits (0 = no line)
function routeline(name, width, material, parent)
    local move = { { "move_left_right_using_parameter", 0, 1 }, { "move_up_down_using_parameter", 1, 1 }, { "parameter_in_range", 2, 0.5, 20 } }
    for e, s in ipairs({ "", "E" }) do
        local g = string.lower(name) .. "_" .. (e == 1 and "a" or "b")
        grp(g, 0, 0, parent, { name .. "_" .. s .. "X", name .. "_" .. s .. "Y", name .. "_K" }, move)
        grp(g .. "r", 0, 0, g, { name .. "_R" }, { { "rotate_using_parameter", 0, -1 } })
        for k = 1, 8 do
            local l = 0.0125 * 2 ^ (k - 1)
            rect(g .. k, 0, (e == 1 and 0.5 or -0.5) * l, width, l, material, g .. "r", { name .. "_K" }, { { "parameter_in_range", 0, k - 0.5, k + 0.5 } })
        end
    end
end

-- outline rectangle
function frame(name, cx, cy, w, h, t, material, parent, params, controllers, level, clip)
    local hw, hh = w / 2, h / 2
    line(name .. "_t", cx - hw, cy + hh, cx + hw, cy + hh, t, material, parent, params, controllers, level, clip)
    line(name .. "_b", cx - hw, cy - hh, cx + hw, cy - hh, t, material, parent, params, controllers, level, clip)
    line(name .. "_l", cx - hw, cy - hh, cx - hw, cy + hh, t, material, parent, params, controllers, level, clip)
    line(name .. "_r", cx + hw, cy - hh, cx + hw, cy + hh, t, material, parent, params, controllers, level, clip)
end

-- circle outline (polyline of quads) or filled disc
function circle(name, cx, cy, r, t, material, parent, segs, a0, a1, params, controllers, level, clip)
    segs = segs or 48
    a0 = a0 or 0
    a1 = a1 or 2 * math.pi
    for i = 0, segs - 1 do
        local t0 = a0 + (a1 - a0) * i / segs
        local t1 = a0 + (a1 - a0) * (i + 1) / segs
        line(name .. "_" .. i, cx + r * math.cos(t0), cy + r * math.sin(t0), cx + r * math.cos(t1), cy + r * math.sin(t1),
            t, material, parent, params, controllers, level, clip)
    end
end

function disc(name, cx, cy, r, material, parent, segs, params, controllers, level, clip)
    segs = segs or 40
    local v = { { 0, 0 } }
    for i = 0, segs do
        local a = 2 * math.pi * i / segs
        v[#v + 1] = { r * math.cos(a), r * math.sin(a) }
    end
    return poly(name, v, material, parent, cx, cy, params, controllers, level, clip)
end

-- text: static string or bound to a (string or number) parameter
function text(name, x, y, value, font, size, align, parent, param, controllers, level, clip, fmt)
    local e = base(CreateElement "ceStringPoly", name, x, y, parent, level, clip)
    e.material = font
    e.alignment = align or "CenterCenter"
    -- DCS sizes text in metres on the panel, not in screen units: convert with the display's half width
    -- (HALF_W, set by each page). The font cell is twice as tall as the capital letters, hence / FONT_CAP.
    if SMALL_TEXT and size <= 0.052 then size = size * SMALL_TEXT end
    local h = size * (HALF_W or 0.0495) / FONT_CAP
    e.stringdefs = { h, h * FONT_ADV, 0, 0 }
    if param then
        -- param 1 gates the text: nothing is printed until the devices have made every text parameter a
        -- string (DA20_TXT_READY = 1), because printing a numeric parameter with "%s" crashes DCS
        e.element_params = { param, "DA20_TXT_READY" }
        e.formats = { fmt or "%s" }
        local c = { { "parameter_in_range", 1, 0.5, 1.5 }, { "text_using_parameter", 0, 0 } }
        if controllers then for _, cc in ipairs(controllers) do c[#c + 1] = cc end end
        e.controllers = scaled(c)
    else
        e.value = value or ""
        if controllers then e.controllers = scaled(controllers) end
    end
    Add(e)
    return e
end

-- stencil helpers
function mask_rect(name, cx, cy, w, h, parent, clip, level)
    return rect(name, cx, cy, w, h, "G500_MASK", parent, nil, nil, level or 1, clip or h_clip_relations.REWRITE_LEVEL)
end

-- visibility controller on a 0/1 parameter
function vis(param_index) return { "parameter_in_range", param_index or 0, 0.5, 1.5 } end

-- G500 soft key tab: outline of a slot 0.37 wide and 0.085 high, standing on the screen's bottom edge (y0), with
-- chamfered top corners
local TAB_W, TAB_H, TAB_C, TAB_T = 0.37, 0.085, 0.025, 0.007
local function tab_pts(cx, y0, inset)
    local hw, h, c = TAB_W / 2 - inset, TAB_H - inset, TAB_C
    return { { cx - hw, y0 }, { cx - hw, y0 + h - c }, { cx - hw + c, y0 + h }, { cx + hw - c, y0 + h }, { cx + hw, y0 + h - c },
             { cx + hw, y0 } }
end
function sk_tab(name, cx, y0, parent)
    local p = tab_pts(cx, y0, 0)
    for k = 1, #p - 1 do
        line(name .. "_e" .. k, p[k][1], p[k][2], p[k + 1][1], p[k + 1][2], TAB_T, "G500_GREY", parent)
    end
end
function sk_tab_fill(name, cx, y0, material, parent)
    return poly(name, tab_pts(cx, y0, TAB_T), material, parent)      -- convex: poly() fans it into triangles
end
