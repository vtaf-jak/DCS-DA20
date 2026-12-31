-- Reads a display page: its elements, materials and fonts for page_render.py. lua5.1 page_elements.lua <mod folder> <page> <output file>
local page, out = arg[2], arg[3]
local SCRIPTS = arg[1] .. "/Cockpit/Scripts/"
LockOn_Options = { script_path = SCRIPTS, common_script_path = "_stub/", init_conditions = {} }
local rd = dofile
dofile = function(p) if string.find(p, "_stub") then return end return rd(p) end
indicator_types, render_purpose = { COMMON = 0 }, { GENERAL = 0 }
h_clip_relations = { NULL = 0, COMPARE = 1, REWRITE_LEVEL = 2, INCREASE_LEVEL = 3, INCREASE_IF_LEVEL = 4, DECREASE_LEVEL = 5, DECREASE_IF_LEVEL = 6 }
FOV = 1
function SetScale() end
local ASP = { PFD = 4 / 3, MFD = 4 / 3, GNS430 = 0.531, GTX330 = 0.148, SL40 = 0.081 }
function GetAspect() return ASP[page] end
dofile(SCRIPTS .. "materials.lua")
for n, f in pairs(fonts) do if materials[n] then materials[n] = f[3] end end      -- as DCS does it: both are in one list, the font wins
local E, names = {}, {}
function CreateElement(k) return { kind = k } end
function Add(e)
    assert(e.name); assert(not names[e.name], "twice: " .. e.name); names[e.name] = e
    if e.parent_element then assert(names[e.parent_element], "no parent " .. e.parent_element .. " <- " .. e.name) end
    if e.kind == "ceStringPoly" then assert(fonts[e.material], "font " .. tostring(e.material) .. " " .. e.name) end
    if e.kind == "ceMeshPoly" then assert(materials[e.material], "material " .. tostring(e.material) .. " " .. e.name) end
    for _, c in ipairs(e.controllers or {}) do assert(e.element_params and e.element_params[c[2] + 1], "param " .. e.name) end
    E[#E + 1] = e
end
dofile(SCRIPTS .. "Indicators/" .. page .. "/page.lua")
local function ser(v)
    local t = type(v)
    if t == "number" then return string.format("%.7g", v) elseif t == "string" then return '"' .. string.gsub(string.gsub(v, "\\", "\\\\"), '"', '\\"') .. '"' elseif t == "boolean" then return tostring(v)
    elseif t == "table" then
        local p = {}
        if #v > 0 or next(v) == nil then for i = 1, #v do p[i] = ser(v[i]) end return "[" .. table.concat(p, ",") .. "]" end
        for k, x in pairs(v) do p[#p + 1] = '"' .. tostring(k) .. '":' .. ser(x) end
        return "{" .. table.concat(p, ",") .. "}"
    end
    return "null"
end
local F = {}
for n, f in pairs(fonts) do
    local d = f[1]
    local pos = {}
    for i, c in ipairs(d.chars) do pos["" .. c[1]] = i - 1 end
    F[n] = { atlas = string.match(d.texture, "([^/\\]+)%.%w+$"), rows = d.size[1], cols = d.size[2], cw = d.resolution[1] / d.size[2], ch = d.resolution[2] / d.size[1], pos = pos, rgba = f[3] }
end
local M = {}
for n, m in pairs(materials) do M[n] = m end
local f = io.open(out, "w")
f:write(ser({ elements = E, fonts = F, materials = M, half_w = HALF_W, aspect = GetAspect(), clip_base = CLIP_BASE or 0 })); f:close()
