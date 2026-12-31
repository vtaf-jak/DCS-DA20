-- G500 MFD: data. The navigation database (the same module as the GNS 430W's, in a copy of its own), airways, and the airport pictures (Taxiways):
-- taxiways from the installed DCS map (the flight model DLL reads them, efm/src/taxiways.cpp), parking places from DCS itself.
local env = setmetatable({ SET = false, MSG = function() end, G = { x = 0, z = 0 } }, { __index = getfenv(1) })
do
    local f = loadfile(LockOn_Options.script_path .. "Systems/navmap.lua")
    setfenv(f, env); f()
    f = loadfile(LockOn_Options.script_path .. "Systems/GNS/db.lua")
    setfenv(f, env); f()
end
DB, GEO = env.DB, env.GEO
DB.awy = {}
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
function DB.position(x, z) env.G.x, env.G.z = x, z end
function DB.load()
    DB.start(GNS_APR, Terrain)
    if GEO.data and GEO.data.awy then
        for n, t, a, b, c, d in string.gmatch(GEO.data.awy, "([^,;]+),(%d),(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+)") do a, b, c, d = a * 10, b * 10, c * 10, d * 10; DB.awy[#DB.awy + 1] = { a, b, c, d, n = n, t = tonumber(t), x0 = math.min(a, c), x1 = math.max(a, c), z0 = math.min(b, d), z1 = math.max(b, d) } end
        GEO.data.awy = nil
    end
end

-- ------------------------------------------------------------------ airport pictures, one at a time, the nearest first
TAXI = { n = 0 }
local TAXI = TAXI
local asked, waiting, since = 0, nil, 0
local function stands(a)
    local t = {}
    if Terrain and Terrain.getStandList and a.net then
        local ok, l = pcall(Terrain.getStandList, a.net, { "SHELTER", "FOR_HELICOPTERS", "FOR_AIRPLANES", "WIDTH", "LENGTH", "HEIGHT" })
        if ok and type(l) == "table" then
            for _, s in pairs(l) do
                local x, z = tonumber(s.x), tonumber(s.y)
                if x and z then
                    local p = type(s.params) == "table" and s.params or {}
                    local size = max(tonumber(p.WIDTH) or 30, tonumber(p.LENGTH) or 30)
                    t[#t + 1] = { x, z, clamp(size * 0.6, 14, 38) }
                end
            end
        end
    end
    return t
end
local function parse(s, a)
    local x0, z0, body = string.match(s, "^(%-?%d+),(%-?%d+)|(.*)$")
    local ways = {}
    if x0 then
        for w, pts in string.gmatch(body, "(%d+):([%d%-,]+)") do
            local l, x = { w = tonumber(w) }, nil
            local a0, a1, b0, b1 = 1e12, -1e12, 1e12, -1e12
            for v in string.gmatch(pts, "%-?%d+") do
                if x then
                    local p, q = x0 + x, z0 + v
                    l[#l + 1] = p; l[#l + 1] = q; x = nil
                    a0, a1, b0, b1 = min(a0, p), max(a1, p), min(b0, q), max(b1, q)
                else x = v end
            end
            if #l >= 4 then l.x0, l.x1, l.z0, l.z1 = a0, a1, b0, b1; ways[#ways + 1] = l end
        end
    end
    TAXI[a] = { way = ways, stand = stands(a) }
    TAXI.n = TAXI.n + 1
    CELLS.repaint()                                     -- the map is painted anew
end
-- wanted: the airport picture is shown on the present map
function TAXI.step(dt, x, z, wanted)
    if waiting then
        since = since + dt
        if pget("DA20_TXW_SEQ") == asked then
            local t = {}
            for i = 1, min(64, pget("DA20_TXW_N")) do local s = P("DA20_TXW_" .. i):get(); if type(s) == "string" then t[#t + 1] = string.gsub(string.sub(s, 2), "`$", "") end end
            parse(table.concat(t), waiting); waiting = nil
        elseif since > 15 then parse("", waiting); waiting = nil end          -- no answer: runways and parking places only
        return
    end
    if not wanted then return end
    for _, a in ipairs(DB.near.A) do
        if abs(a.x - x) + abs(a.z - z) > 16000 then return end
        if not TAXI[a] then
            asked, since, waiting = asked + 1, 0, a
            P("DA20_TXW_REQ"):set("R" .. asked .. "|" .. tostring(a.net or "") .. "|" .. tostring(DB.folder or ""))
            return
        end
    end
end
