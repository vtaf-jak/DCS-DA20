-- Materials, textures and fonts used by the DA20-C1 glass displays
local TEX = LockOn_Options.script_path .. "../IndicationTextures/"

materials = materials or {}
local function M(name, rgba) materials[name] = rgba end
M("G500_MASK",    { 0, 0, 0, 0 })
M("G500_BLACK",   { 0, 0, 0, 255 })
M("G500_TAPE_BG", { 15, 15, 15, 130 })
M("G500_GREY",    { 90, 90, 90, 255 })
M("G500_DGREY",   { 45, 45, 45, 220 })
M("G500_SKBG",    { 175, 175, 175, 255 })
M("G500_HSI_BG",  { 30, 30, 32, 235 })
M("G500_HSI_DISC", { 0, 0, 0, 95 })
-- topographic map bands: water, below 500 ft, 500, 1000, 2000, 3000, 5000, 7000, above 10000 ft
M("G500_TOPO_0", { 28, 60, 150, 255 })
M("G500_TOPO_1", { 52, 128, 58, 255 })
M("G500_TOPO_2", { 112, 160, 66, 255 })
M("G500_TOPO_3", { 188, 182, 86, 255 })
M("G500_TOPO_4", { 212, 160, 72, 255 })
M("G500_TOPO_5", { 196, 124, 52, 255 })
M("G500_TOPO_6", { 162, 92, 42, 255 })
M("G500_TOPO_7", { 124, 70, 38, 255 })
M("G500_TOPO_8", { 205, 205, 205, 255 })
-- Terrain Proximity page: terrain far below, within 1000 ft, within 100 ft or above the aircraft
M("G500_TOPO_9", { 0, 0, 0, 255 })
M("G500_TOPO_10", { 235, 225, 0, 255 })
M("G500_TOPO_11", { 230, 20, 20, 255 })
M("G500_SKY_HAZE", { 85, 130, 235, 22 })
M("G500_WHITE",   { 255, 255, 255, 255 })
-- attitude background after photos of the real unit (deep blue, dark brown, both a little lighter at the horizon). DCS shows these
-- numbers much lighter than they look here: 124 comes out as 158, 70 as 109
M("G500_SKY",     { 9, 32, 245, 255 })
M("G500_GROUND",  { 56, 34, 4, 255 })
M("G500_GROUND_HAZE", { 150, 82, 45, 22 })
M("G500_CYAN",    { 0, 255, 255, 255 })
M("G500_MAGENTA", { 255, 0, 255, 255 })
M("G500_GREEN",   { 0, 220, 0, 255 })
M("G500_YELLOW",  { 255, 230, 0, 255 })
M("G500_RED",     { 255, 0, 0, 255 })
M("G500_AMBER",   { 255, 170, 0, 255 })
-- radio display brightness: black overlays of increasing opacity (G500_DIM 1..8)
M("G500_DIM_1", { 0, 0, 0, 25 })
M("G500_DIM_2", { 0, 0, 0, 50 })
M("G500_DIM_3", { 0, 0, 0, 75 })
M("G500_DIM_4", { 0, 0, 0, 100 })
M("G500_DIM_5", { 0, 0, 0, 125 })
M("G500_DIM_6", { 0, 0, 0, 150 })
M("G500_DIM_7", { 0, 0, 0, 175 })
M("G500_DIM_8", { 0, 0, 0, 200 })
M("G500_DIM_9", { 0, 0, 0, 238 })
-- G500 display brightness, as set on its AUX page or by the photocell: 12 steps, even to the eye
for k, a in ipairs({ 30, 57, 82, 106, 128, 150, 170, 188, 204, 218, 230, 240 }) do M("G500_BRT_" .. k, { 0, 0, 0, a }) end
-- G500 MFD, colours as they look on pictures of the unit (0-255 as on a screen), turned into the linear light DCS wants
local function S(name, r, g, b, a) M(name, { 255 * (r / 255) ^ 2.2, 255 * (g / 255) ^ 2.2, 255 * (b / 255) ^ 2.2, a or 255 }) end
S("GDU_K", 0, 0, 0); S("GDU_W", 255, 255, 255); S("GDU_C", 0, 255, 255); S("GDU_M", 255, 0, 255); S("GDU_Y", 255, 235, 0); S("GDU_R", 255, 20, 20)
S("GDU_PAGE", 30, 29, 29)                                 -- text pages behind the boxes
S("GDU_EDGE", 128, 128, 128)                              -- frames of boxes and windows
S("GDU_DIMEDGE", 70, 70, 70)
S("GDU_SET", 146, 142, 139); S("GDU_SETV", 112, 109, 107); S("GDU_SETL", 205, 203, 200); S("GDU_SETD", 88, 86, 84)      -- Map Setup page: page, value column, light and dark edges
S("GDU_WIN", 52, 52, 52); S("GDU_WINL", 120, 120, 120); S("GDU_WIND", 26, 26, 26)                                        -- windows: face, light and dark edge
S("GDU_SKY", 39, 73, 135); S("GDU_EARTH", 84, 52, 29); S("GDU_BRACKET", 66, 72, 72)
for k, c in ipairs({ { 196, 196, 196 }, { 93, 51, 29 }, { 150, 68, 38 }, { 180, 90, 49 }, { 188, 112, 56 }, { 215, 151, 73 }, { 246, 193, 100 }, { 239, 220, 104 }, { 118, 157, 70 }, { 62, 165, 108 },
                     { 50, 148, 153 }, { 30, 98, 121 } }) do S("GDU_E" .. k, c[1], c[2], c[3]) end                       -- elevation scale from above 28000 ft down to below -1000 ft
S("GDU_FRAME", 190, 190, 190); S("GDU_OLIVE", 128, 120, 38); S("GDU_TAPEG", 10, 142, 60); S("GDU_G", 0, 218, 45); S("GDU_PRV", 158, 158, 158); S("GDU_ORANGE", 255, 140, 0)      -- PFD
M("G500_NDB", { 190, 120, 255, 255 })
M("G500_VOR", { 90, 190, 255, 255 })

M("GNS_BG",       { 2, 2, 6, 255 })
M("GNS_BLUE",     { 0, 0, 255, 255 })              -- the page and the COM / VLOC windows: pure blue (any green in it comes out much lighter in DCS)
M("GNS_AMBER",    { 245, 225, 120, 255 })
M("GNS_GREEN",    { 60, 225, 40, 255 })
M("GNS_CYANLINE", { 0, 255, 255, 255 })           -- window frames, tuning cursor, page boxes
M("GNS_WHITE",    { 235, 235, 225, 255 })
M("GNS_GREY",     { 110, 110, 120, 255 })
M("GNS_SHEET",    { 0, 0, 0, 150 })                 -- over the page behind a window
M("GNS_LINE",     { 0, 190, 205, 255 })             -- window frames
M("GNS_DOT",      { 0, 215, 225, 255 })
M("GNS_DATA",     { 0, 200, 80, 255 })
M("GNS_WIN",      { 0, 20, 235, 255 })              -- menu and list windows
M("GNS_YEL",      { 255, 225, 0, 255 })
M("GNS_MAGENTA",  { 255, 60, 255, 255 })
M("GNS_VOR",      { 90, 190, 255, 255 })
M("GNS_NDB",      { 190, 120, 255, 255 })
-- GTX 330 LCD, matched to a photo of the lit unit (olive green about 95 / 130 / 40 on screen). DCS takes these as linear
-- light, so they are much darker here than they look: { 150, 160, 128 } came out nearly white.
M("GTX_BG",       { 26, 50, 5, 255 })
M("GTX_INK",      { 3, 6, 1, 255 })
for k = 1, 4 do M("GTX_FADE_" .. k, { 26, 50, 5, 40 * k }) end       -- less contrast
M("SL40_BG",      { 3, 2, 2, 255 })

textures = textures or {}

fontdescription = fontdescription or {}
do
    -- monospace atlas generated by tools/gen_textures.py: 16 x 8 cells of 64 x 128 px, one glyph filling each
    -- whole cell (cell n holds chars[n])
    local chars = {}
    local n = 0
    -- "`" (96) is a blank, zero-width guard glyph: it keeps numeric-looking display strings from being turned
    -- into numbers by DCS (see Systems/da20_common.lua)
    for code = 32, 126 do n = n + 1; chars[n] = { code, code == 96 and 1 or 64, 128 } end
    n = n + 1; chars[n] = { 127, 64, 128 }   -- blank cell: keeps the edge of the solid block "~" away from the next one
    n = n + 1; chars[n] = { 176, 64, 128 }   -- degree sign
    -- unit marks, slashed zero and arrows of the GNS 430W (GNS_UNITS in tools/gen_textures.py), only in da20_font
    for code = 192, 222 do n = n + 1; chars[n] = { code, 64, 128 } end       -- (220-222: solid blocks of da20_gdu)
    -- da20_gdu: the lettering of the G500, da20_halo: the same letters thicker, for black edges on the map (tools/gen_g500_fonts.py; from 192 on:
    -- small capitals, raised zero, arrows, tick and cross, see Systems/MFD/draw.lua)
    -- da20_font: the glass display font; da20_dotfont / da20_pixfont: 5 x 7 dot-matrix fonts of the SL40 (round dots)
    -- and GTX 330 (square LCD pixels), same layout ("~" = every dot of the matrix, for the unlit dots)
    -- What fills its cell up to the edge shines into the next one when the picture is made smaller, also from the last column round to the first.
    -- So the G500's letters have blanks next to the solid blocks (same swaps in tools/gen_g500_fonts.py)
    local gdu = {}
    for i, c in ipairs(chars) do gdu[i] = c end
    for _, s in ipairs({ { 65, 113 }, { 96, 125 } }) do gdu[s[1]], gdu[s[2]] = gdu[s[2]], gdu[s[1]] end
    for _, name in ipairs({ "da20_font", "da20_dotfont", "da20_pixfont", "da20_blockfont", "da20_gdu", "da20_halo" }) do
        fontdescription[name] = {
            texture    = TEX .. name .. ((name == "da20_font" or name == "da20_gdu" or name == "da20_halo") and ".dds" or ".tga"),       -- (.dds: with mip levels, readable from the seat at 1080p)
            -- DCS reads size as { rows, columns }: 8 rows x 16 columns of 64 x 128 px cells (with { 16, 8 } every
            -- character was sampled from the wrong cell: "1200" drew as "2400")
            size       = { 8, 16 },
            resolution = { 1024, 1024 },
            default    = { 64, 128 },
            chars      = (name == "da20_gdu" or name == "da20_halo") and gdu or chars,
        }
    end
    -- da20_symfont: symbols of the GNS 430W, square cells (make_symfont in tools/gen_textures.py: SYM_ORDER). Symbols of two or three cells stand
    -- side by side in one row
    local order, sf = " ABCDEFGHIJKLMNOPhijklmZQRSTUVdefgqrnopsWXYuabcvtwxyz`", {}
    for i = 1, #order do local c = string.byte(order, i); sf[i] = { c, c == 96 and 2 or 128, 128 } end
    local sym = { { 32, 128, 128 } }
    for _, r in ipairs({ { 65, 90 }, { 97, 122 } }) do for code = r[1], r[2] do sym[#sym + 1] = { code, 128, 128 } end end
    sym[#sym + 1] = { 96, 2, 128 }
    fontdescription["da20_symfont"] = { texture = TEX .. "da20_symfont.dds", size = { 8, 8 }, resolution = { 1024, 1024 }, default = { 128, 128 }, chars = sf }
    -- da20_mapsym: map symbols of the G500 in their own colours, same letters
    fontdescription["da20_mapsym"] = { texture = TEX .. "da20_mapsym.dds", size = { 8, 8 }, resolution = { 1024, 1024 }, default = { 128, 128 }, chars = sym }
    -- da20_cells: the colours of the G500 map; every letter is a flat colour (heights x shades, water, roads ...). The order is the one of
    -- CODE in Systems/MFD/cells.lua; no digits, so that a row never looks like a number
    local cells = { { 32, 32, 128 } }
    for _, r in ipairs({ { 33, 47 }, { 58, 95 }, { 97, 126 }, { 161, 255 } }) do for code = r[1], r[2] do cells[#cells + 1] = { code, 32, 128 } end end
    fontdescription["da20_cells"] = { texture = TEX .. "da20_cells.dds", size = { 8, 32 }, resolution = { 1024, 1024 }, default = { 32, 128 }, chars = cells }
    -- da20_line: lines of any length: "#" solid, A-P filled by 1/16 ... 16/16 of the letter's width, "d" half (dashes)
    local lines = { { 32, 32, 32 }, { 33, 32, 32 }, { 34, 32, 32 }, { 35, 32, 32 }, { 36, 32, 32 }, { 37, 32, 32 }, { 38, 32, 32 }, { 39, 32, 32 } }
    for code = 65, 80 do lines[#lines + 1] = { code, 32, 32 } end
    for _, code in ipairs({ 100, 101, 115 }) do lines[#lines + 1] = { code, 32, 32 } end
    lines[#lines + 1] = { 96, 1, 32 }
    fontdescription["da20_line"] = { texture = TEX .. "da20_line.dds", size = { 8, 8 }, resolution = { 256, 256 }, default = { 32, 32 }, chars = lines }
end

-- DCS keeps materials and fonts in one list: a font with the name of a material takes its place (once the black GNS_BG was a green font)
fonts = fonts or {}
local function F(name, rgba) fonts[name] = { fontdescription["da20_font"], 10, rgba } end
F("G500_FW", { 255, 255, 255, 255 })
F("G500_FC", { 0, 255, 255, 255 })
F("G500_FM", { 255, 0, 255, 255 })
F("G500_FG", { 0, 230, 0, 255 })
F("G500_FY", { 255, 230, 0, 255 })
F("G500_FR", { 255, 40, 40, 255 })
F("G500_FK", { 0, 0, 0, 255 })
F("G500_FD", { 105, 105, 105, 255 })
F("GNS_FG",  { 95, 245, 60, 255 })
F("GNS_FW",  { 240, 238, 225, 255 })
F("GNS_FC",  { 0, 255, 255, 255 })
F("GNS_FB",  { 0, 0, 255, 255 })
F("GNS_FM",  { 255, 60, 255, 255 })
F("GNS_FY",  { 255, 225, 0, 255 })
F("GNS_FK",  { 0, 0, 0, 255 })
F("GNS_FD",  { 120, 120, 130, 255 })
F("GTX_FA",  { 255, 150, 20, 255 })
local function FD(name, font, rgba) fonts[name] = { fontdescription[font], 10, rgba } end
-- G500 (PFD and MFD) in its own lettering
for c, rgba in pairs({ W = { 255, 255, 255, 255 }, C = { 0, 255, 255, 255 }, M = { 255, 0, 255, 255 }, G = { 0, 230, 0, 255 }, Y = { 255, 230, 0, 255 }, R = { 255, 40, 40, 255 },
                       K = { 0, 0, 0, 255 }, D = { 40, 40, 42, 255 }, L = { 150, 150, 150, 255 }, B = { 55, 110, 255, 255 }, O = { 255, 67, 0, 255 } }) do
    FD("GDU_F" .. c, "da20_gdu", rgba)
end
FD("GDU_HALO", "da20_halo", { 0, 0, 0, 255 })                -- black edge under letters on the map
FD("GDU_CELLS", "da20_cells", { 255, 255, 255, 255 })
FD("GDU_SYM", "da20_mapsym", { 255, 255, 255, 255 })
for c, rgba in pairs({ W = { 255, 255, 255, 255 }, M = { 255, 0, 255, 255 }, K = { 0, 0, 0, 255 }, C = { 0, 225, 240, 255 }, E = { 22, 8, 2, 255 }, G = { 13, 16, 16, 255 } }) do
    FD("GDU_L" .. c, "da20_line", rgba)                       -- (E earth of the elevation scale, G its bracket)
end
-- MFD topographic / relative terrain shading: one block-font colour per band (same colours as G500_TOPO_n)
for b, rgba in pairs({ [0] = { 28, 60, 150, 255 }, { 52, 128, 58, 255 }, { 112, 160, 66, 255 }, { 188, 182, 86, 255 },
                       { 212, 160, 72, 255 }, { 196, 124, 52, 255 }, { 162, 92, 42, 255 }, { 124, 70, 38, 255 },
                       { 205, 205, 205, 255 }, { 0, 0, 0, 255 }, { 235, 225, 0, 255 }, { 230, 20, 20, 255 } }) do
    FD("G500_TOPOF_" .. b, "da20_blockfont", rgba)
end
FD("SL40_FA", "da20_dotfont", { 255, 40, 4, 255 })       -- lit dots: seen as 255, 110, 40, red-orange (photos of the unit in two DA20-C1)
FD("SL40_FU", "da20_dotfont", { 255, 40, 4, 16 })      -- unlit dots, faintly visible
F("GTX_FK",  { 3, 6, 1, 255 })                -- LCD characters
F("GTX_FT",  { 9, 19, 2, 255 })               -- thin function label (paler in the real display)
F("GTX_FB",  { 26, 50, 5, 255 })              -- character under the cursor, in the colour of the background
-- GNS 430W: symbols (GNS_Y?), map lines and areas (GNS_R?: one text of solid blocks for each row and colour), dimmed text
for c, rgba in pairs({ G = { 0, 200, 80, 255 }, W = { 240, 238, 225, 255 }, C = { 0, 215, 225, 255 }, M = { 255, 80, 200, 255 }, Y = { 255, 225, 0, 255 },
                       K = { 0, 0, 0, 255 }, D = { 0, 78, 34, 255 }, R = { 255, 40, 40, 255 } }) do
    FD("GNS_Y" .. c, "da20_symfont", rgba)
end
for c, rgba in pairs({ W = { 40, 62, 190, 255 }, V = { 70, 95, 235, 255 }, A = { 0, 200, 210, 255 }, B = { 0, 120, 130, 255 }, T = { 105, 105, 110, 255 },
                       N = { 150, 150, 140, 255 }, G = { 0, 170, 70, 255 }, L = { 235, 235, 225, 255 }, M = { 255, 80, 200, 255 }, Y = { 235, 225, 0, 255 }, R = { 230, 20, 20, 255 } }) do
    FD("GNS_R" .. c, "da20_blockfont", rgba)
end
for c, rgba in pairs({ G = { 0, 200, 80, 255 }, W = { 240, 238, 225, 255 }, C = { 0, 215, 225, 255 }, Y = { 255, 225, 0, 255 }, K = { 0, 0, 0, 255 } }) do
    FD("GNS_H" .. c, "da20_blockfont", rgba)              -- cursor bars
end
F("GNS_TG",  { 0, 215, 85, 255 })             -- data
F("GNS_TC",  { 0, 215, 225, 255 })            -- labels
F("GNS_TM",  { 255, 80, 200, 255 })           -- active leg
F("GNS_TD",  { 0, 84, 38, 255 })              -- data that cannot be chosen now
F("GNS_TE",  { 0, 100, 150, 255 })            -- menu lines that cannot be chosen now
F("GNS_TB",  { 0, 0, 200, 255 })              -- on a white bar
