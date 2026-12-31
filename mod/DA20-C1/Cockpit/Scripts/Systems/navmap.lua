-- Map data of the theatre for the GNS 430W and the G500 (Systems/navdata/<Map>.lua, made by tools/gen_navdata.py): which map, geographic
-- coordinates, and the tiles of coast, rivers, roads and borders. Every device that needs it loads its own copy.
GEO = { has = false }
local GEO = GEO
local floor, ceil, sin, cos, rad, deg, sqrt, abs, max, min = math.floor, math.ceil, math.sin, math.cos, math.rad, math.deg, math.sqrt, math.abs, math.max, math.min

-- ------------------------------------------------------------------ which map
function GEO.load(folder)
    local s = string.lower(tostring(folder or ""))
    for _, m in ipairs({ "Caucasus", "PersianGulf", "Syria" }) do
        if string.find(s, string.lower(m), 1, true) then
            local ok = pcall(dofile, LockOn_Options.script_path .. "Systems/navdata/" .. m .. ".lua")
            if ok and type(NAVDATA) == "table" then GEO.data = NAVDATA; NAVDATA = nil; GEO.has = true; GEO.map = m end
            return
        end
    end
end

-- ------------------------------------------------------------------ latitude / longitude <-> metres
-- transverse Mercator on WGS 84 (series good to millimetres over these maps); without map data DCS is asked
local a, f = 6378137.0, 1 / 298.257223563
local e2 = f * (2 - f)
local ep2 = e2 / (1 - e2)
local function arc(p)
    return a * ((1 - e2 / 4 - 3 * e2 ^ 2 / 64 - 5 * e2 ^ 3 / 256) * p - (3 * e2 / 8 + 3 * e2 ^ 2 / 32 + 45 * e2 ^ 3 / 1024) * sin(2 * p)
                + (15 * e2 ^ 2 / 256 + 45 * e2 ^ 3 / 1024) * sin(4 * p) - (35 * e2 ^ 3 / 3072) * sin(6 * p))
end
function GEO.xz(la, lo)
    local m = GEO.data
    if not m then
        if type(geo_to_lo_coords) == "function" then local ok, x, z = pcall(geo_to_lo_coords, la, lo); if ok and tonumber(x) and tonumber(z) then return x, z end end
        return nil
    end
    local p, l = rad(la), rad(lo - m.lon0)
    local s, c = sin(p), cos(p)
    local n, t, cc = a / sqrt(1 - e2 * s * s), (s / c) ^ 2, ep2 * c * c
    local q = l * c
    local z = 0.9996 * n * (q + (1 - t + cc) * q ^ 3 / 6 + (5 - 18 * t + t * t + 72 * cc - 58 * ep2) * q ^ 5 / 120)
    local x = 0.9996 * (arc(p) + n * (s / c) * (q * q / 2 + (5 - t + 9 * cc + 4 * cc * cc) * q ^ 4 / 24 + (61 - 58 * t + t * t + 600 * cc - 330 * ep2) * q ^ 6 / 720))
    return x + m.fn, z + m.fe
end
function GEO.ll(x, z)
    local m = GEO.data
    if not m then
        if type(lo_to_geo_coords) == "function" then local ok, la, lo = pcall(lo_to_geo_coords, x, z); if ok and tonumber(la) and tonumber(lo) then return la, lo end end
        return nil
    end
    local M = (x - m.fn) / 0.9996
    local mu = M / (a * (1 - e2 / 4 - 3 * e2 ^ 2 / 64 - 5 * e2 ^ 3 / 256))
    local e1 = (1 - sqrt(1 - e2)) / (1 + sqrt(1 - e2))
    local p = mu + (3 * e1 / 2 - 27 * e1 ^ 3 / 32) * sin(2 * mu) + (21 * e1 ^ 2 / 16 - 55 * e1 ^ 4 / 32) * sin(4 * mu) + (151 * e1 ^ 3 / 96) * sin(6 * mu) + (1097 * e1 ^ 4 / 512) * sin(8 * mu)
    local s, c = sin(p), cos(p)
    local n, t, cc = a / sqrt(1 - e2 * s * s), (s / c) ^ 2, ep2 * c * c
    local r = a * (1 - e2) / (1 - e2 * s * s) ^ 1.5
    local d = (z - m.fe) / (n * 0.9996)
    local la = p - (n * (s / c) / r) * (d * d / 2 - (5 + 3 * t + 10 * cc - 4 * cc * cc - 9 * ep2) * d ^ 4 / 24 + (61 + 90 * t + 298 * cc + 45 * t * t - 252 * ep2 - 3 * cc * cc) * d ^ 6 / 720)
    local lo = (d - (1 + 2 * t + cc) * d ^ 3 / 6 + (5 - 2 * cc + 28 * t - 3 * cc * cc + 8 * ep2 + 24 * t * t) * d ^ 5 / 120) / c
    return deg(la), m.lon0 + deg(lo)
end

-- ------------------------------------------------------------------ lines and areas of the map data
local parsed, parsed_n = {}, 0
function GEO.tile(lv, ix, iz)
    local t = GEO.data.tiles[lv]
    local key = lv .. "|" .. ix .. ":" .. iz
    local p = parsed[key]
    if p == nil then
        local src = t[ix .. ":" .. iz]
        if not src then p = false
        else
            p = {}
            local size, ox, oz = t.size, ix * t.size, iz * t.size
            local u = size / 2000
            for layer, s in pairs(src) do
                if s == "F" then p[layer] = "F"
                else
                    local list = {}
                    for part in string.gmatch(s, "[^/]+") do
                        local l, n, z = {}, 0, nil
                        for v in string.gmatch(part, "%-?%d+") do
                            if z then l[n + 1], l[n + 2] = ox + v * u, oz + z * u; n = n + 2; z = nil else z = v end
                        end
                        -- the space it takes, to pass over it quickly
                        local x0, x1, z0, z1 = 1e12, -1e12, 1e12, -1e12
                        for i = 1, n, 2 do
                            local a, b = l[i], l[i + 1]
                            if a < x0 then x0 = a end
                            if a > x1 then x1 = a end
                            if b < z0 then z0 = b end
                            if b > z1 then z1 = b end
                        end
                        l.x0, l.x1, l.z0, l.z1 = x0, x1, z0, z1
                        list[#list + 1] = l
                    end
                    p[layer] = list
                end
            end
        end
        if parsed_n > 160 then parsed, parsed_n = {}, 0 end
        parsed[key] = p; parsed_n = parsed_n + 1
    end
    return p
end
