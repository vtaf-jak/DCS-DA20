-- Runways, tower frequencies and localizers of the theatre's airfields, final approach scales and glidepath: used by the GNS 430W
-- (its procedures are made in GNS/proc.lua) and by the G500 map.
local NM, FT = 1852.0, 0.3048
local M = {}
GNS_APR = M

local LOC_T = BEACON_TYPE_ILS_LOCALIZER or 16640
local GS_T = BEACON_TYPE_ILS_GLIDESLOPE or 16896
local FAF_D = 5 * NM
local TCH = 50 * FT                      -- threshold crossing height
M.TCH = TCH

function M.is_loc(b) return b.type == LOC_T end
function M.is_gs(b) return b.type == GS_T end

local function crs_of(x1, z1, x2, z2) return math.deg(math.atan2(z2 - z1, x2 - x1)) % 360 end
local function dif(a, b) return (a - b + 180) % 360 - 180 end

-- runways of an airfield: { {n1=, x1=, z1=, n2=, x2=, z2=, len=}, ... } (edge 1 = threshold of runway n1)
function M.runways(a, Terrain)
    local out = {}
    local function add(n1, x1, z1, n2, x2, z2)
        if not (tonumber(x1) and tonumber(z1) and tonumber(x2) and tonumber(z2)) then return end
        local len = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2)
        if len < 200 then return end
        local c = crs_of(x1, z1, x2, z2)
        local function nm(n, crs)
            n = n and tostring(n) or ""
            if not string.match(n, "%d") then n = string.format("%02d", (math.floor(crs / 10 + 0.5) - 1) % 36 + 1) end
            local num, side = string.match(n, "(%d+)%s*([LRC]?)")
            return string.format("%02d", tonumber(num)) .. (side or ""), tonumber(num) * 10
        end
        local s1, h1 = nm(n1, c)
        local s2 = nm(n2, c + 180)
        -- the names must fit the direction of landing: swap them where the list has them at the other end
        if math.abs(dif(h1, c)) > 90 then s1, s2 = s2, s1 end
        out[#out + 1] = { n1 = s1, x1 = x1, z1 = z1, n2 = s2, x2 = x2, z2 = z2, len = len }
    end
    if Terrain and Terrain.getRunwayList and a.roadnet then
        local ok, rl = pcall(Terrain.getRunwayList, a.roadnet)
        if ok and type(rl) == "table" then
            for _, r in pairs(rl) do add(r.edge1name, r.edge1x, r.edge1y, r.edge2name, r.edge2x, r.edge2y) end
        end
    end
    if #out == 0 and type(a.runways) == "table" then
        for _, r in pairs(a.runways) do
            if type(r) == "table" and type(r.edge1) == "table" and type(r.edge2) == "table" then
                add(r.start or r.name, r.edge1.x, r.edge1.y, r["end"], r.edge2.x, r.edge2.y)
            end
        end
    end
    return out
end

-- tower frequencies (MHz, VHF) by airfield number, from the theatre's Radio.lua next to its beacon file
function M.tower_freqs(folder)
    local out = {}
    local f = folder and loadfile(folder .. "Radio.lua")
    if not f then return out end
    local env = { require = function() return { translate = function(s) return s end } end, _ = function(s) return s end }
    setmetatable(env, { __index = getfenv(1) })
    setfenv(f, env)
    if not pcall(f) or type(env.radio) ~= "table" then return out end
    for _, r in pairs(env.radio) do
        local id = tonumber(string.match(tostring(r.radioId or ""), "^airfield(%d+)_"))
        if id and type(r.frequency) == "table" then
            for _, q in pairs(r.frequency) do
                local mhz = type(q) == "table" and tonumber(q[2]) and q[2] / 1e6
                if mhz and mhz >= 118 and mhz < 150 then
                    out[id] = out[id] or {}
                    out[id][#out[id] + 1] = mhz
                end
            end
        end
    end
    return out
end

-- the runway end a localizer serves: its antenna stands past the far end, on the centreline
function M.serves(b, e)
    local inbound = b.dir and (b.dir + 180) % 360 or nil
    if inbound and math.abs(dif(inbound, e.crs)) > 15 then return false end
    local r = math.rad(e.crs)
    local dx, dz = b.x - e.x, b.z - e.z
    local along, across = dx * math.cos(r) + dz * math.sin(r), dz * math.cos(r) - dx * math.sin(r)
    return along > e.len * 0.5 and along < e.len + 3000 and math.abs(across) < 250
end

function M.ends_of(rw)
    local c = crs_of(rw.x1, rw.z1, rw.x2, rw.z2)
    return { { name = rw.n1, x = rw.x1, z = rw.z1, fx = rw.x2, fz = rw.z2, crs = c, len = rw.len },
             { name = rw.n2, x = rw.x2, z = rw.z2, fx = rw.x1, fz = rw.z1, crs = (c + 180) % 360, len = rw.len } }
end

-- true inbound course of a localizer: the centreline of its runway, otherwise the beacon's own direction (which points from
-- the antenna back towards the approaching aircraft)
function M.loc_course(b, airports)
    if b.inbound then return b.inbound end
    b.inbound = b.dir and (b.dir + 180) % 360 or 0
    for _, a in ipairs(airports) do
        if (a.x - b.x) ^ 2 + (a.z - b.z) ^ 2 < 8000 ^ 2 then
            for _, rw in ipairs(a.rw or {}) do
                for _, e in ipairs(M.ends_of(rw)) do if M.serves(b, e) then b.inbound = e.crs; return b.inbound end end
            end
        end
    end
    return b.inbound
end

-- CDI full scale in NM on the final: angular (2 deg), 350 ft at the threshold, as a WAAS receiver does; it closes from the
-- terminal 1 NM over the last 2 NM before the final approach fix
function M.scale_final(d) return 350 * FT / NM + d / NM * math.tan(math.rad(2)) end
function M.scale_to_faf(d_faf)
    local s = M.scale_final(FAF_D)
    return s + (1.0 - s) * math.min(1, math.max(0, d_faf / NM / 2))
end

-- GPS glidepath deviation (full scale = 1, positive = path above the aircraft); nil when it does not apply
function M.glidepath(p, x, y, z)
    local r = math.rad(p.crs)
    local d = (p.thr.x - x) * math.cos(r) + (p.thr.z - z) * math.sin(r)      -- distance to the threshold along the course
    local off = math.abs((z - p.thr.z) * math.cos(r) - (x - p.thr.x) * math.sin(r))
    if d < 0 or d > 11 * NM or off > math.max(1.0 * NM, d * 0.6) then return nil end
    local path = p.thr.h + TCH + d * math.tan(math.rad(p.gp))
    local full = math.max(15, (d + TCH / math.tan(math.rad(p.gp))) * math.tan(math.rad(p.gp * 0.25)))
    return (path - y) / full
end
