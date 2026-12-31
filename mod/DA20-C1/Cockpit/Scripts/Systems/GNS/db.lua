-- GNS 430W: navigation data. Airfields, runways, tower frequencies and radio beacons come from the DCS theatre, intersections, cities and
-- control centres from Systems/navdata (GEO), user waypoints and flight plans from the unit's memory (kept by the flight model DLL).
-- A waypoint: { name, x, z, k = kind, long = facility, city, reg = region, ... }; kinds: A airport, V VOR, N NDB, I intersection,
-- U user waypoint, R runway or other point of a procedure
DB = { apt = {}, vor = {}, ndb = {}, int = {}, usr = {}, asp = {}, ctr = {}, beacons = {}, msn = {} }
local DB = DB
local NM, FT = 1852.0, 0.3048
local floor, abs, sqrt, min, max = math.floor, math.abs, math.sqrt, math.min, math.max
local function clean(n) return (string.gsub(string.upper(tostring(n or "")), "[^%w]", "")) end
local function plain(n) return (string.gsub(string.gsub(string.upper(tostring(n or "")), "[^%w %-/]", ""), "%s+", " ")) end
DB.clean = clean
function DB.brg(x1, z1, x2, z2) return math.deg(math.atan2(z2 - z1, x2 - x1)) % 360 end
function DB.dist(x1, z1, x2, z2) return sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) end
function DB.at(x, z, crs, d) local r = math.rad(crs); return x + math.cos(r) * d, z + math.sin(r) * d end
local brg, dist = DB.brg, DB.dist

-- ------------------------------------------------------------------ regions and cities
local REG = { UG = "GEORGIA", UR = "RUSSIA", UK = "UKRAINE", UD = "ARMENIA", UB = "AZERBAIJAN", LT = "TURKEY", OM = "UAE", OI = "IRAN", OO = "OMAN", OB = "BAHRAIN", OT = "QATAR", OE = "SAUDI ARABIA",
              OK = "KUWAIT", OS = "SYRIA", OL = "LEBANON", OJ = "JORDAN", LL = "ISRAEL", LC = "CYPRUS", OR = "IRAQ", HE = "EGYPT", LG = "GREECE" }
local function inside(ring, x, z)
    local c, n = false, #ring
    local px, pz = ring[n - 1], ring[n]
    for i = 1, n, 2 do
        local qx, qz = ring[i], ring[i + 1]
        if (qz > z) ~= (pz > z) and x < (px - qx) * (z - qz) / (pz - qz) + qx then c = not c end
        px, pz = qx, qz
    end
    return c
end
function DB.region(x, z)
    for _, f in ipairs(DB.ctr) do for _, r in ipairs(f.rings) do if inside(r, x, z) then return REG[string.sub(f.id, 1, 2)] or f.name, f end end end
    return ""
end
function DB.city(x, z)
    local best, d = nil, 25000 ^ 2
    for _, c in ipairs(DB.cities) do
        local q = (c.x - x) ^ 2 + (c.z - z) ^ 2
        q = q / (c.c == 3 and 6 or (c.c == 2 and 3 or 1))
        if q < d then best, d = c, q end
    end
    return best and best.name or ""
end
local function place(w)                     -- facility, city and region are worked out when a page asks for them
    if w.city then return w end
    local reg = DB.region(w.x, w.z)
    local c = DB.city(w.x, w.z)
    w.reg, w.city = reg, c ~= "" and (c .. (reg ~= "" and " " or "") .. reg) or reg
    return w
end
DB.place = place

-- ------------------------------------------------------------------ beacons
local function is_type(b, ...)
    for _, k in ipairs({ ... }) do
        local v = getfenv(1)[k]
        if v ~= nil and b.type == v then return true end
    end
    return false
end
DB.is_type = is_type
local function is_vor(b)
    if BEACON_TYPE_VOR == nil then return b.freq >= 108 and b.freq < 118 and not b.dir end
    return is_type(b, "BEACON_TYPE_VOR", "BEACON_TYPE_VOR_DME", "BEACON_TYPE_VORTAC")
end
local function is_ndb(b)
    if BEACON_TYPE_HOMER == nil then return b.freq < 2 end
    return is_type(b, "BEACON_TYPE_HOMER", "BEACON_TYPE_AIRPORT_HOMER", "BEACON_TYPE_AIRPORT_HOMER_WITH_MARKER", "BEACON_TYPE_BROADCAST_STATION")
end
local function has_dme(b)
    if BEACON_TYPE_VOR_DME == nil then return true end
    return is_type(b, "BEACON_TYPE_VOR_DME", "BEACON_TYPE_VORTAC", "BEACON_TYPE_TACAN", "BEACON_TYPE_DME", "BEACON_TYPE_ILS_DME", "BEACON_TYPE_RSBN")
end
DB.has_dme = has_dme
local folder
local function load_beacons()
    pcall(dofile, "Scripts/World/Radio/BeaconTypes.lua")
    local ok = pcall(function()
        local fn = get_terrain_related_data("beacons") or get_terrain_related_data("beaconsFile")
        if fn then
            folder = string.match(fn, "^(.*[/\\])[^/\\]*$")
            local f = loadfile(fn)
            if f then f() end
        end
    end)
    if ok and type(beacons) == "table" then
        for _, b in pairs(beacons) do
            -- the distance part of a TACAN is an ordinary DME: a civil set gets it on the VHF frequency paired with the channel
            local freq, ch = b.frequency and b.frequency / 1e6, tonumber(b.channel)
            if ch and BEACON_TYPE_TACAN ~= nil and b.type == BEACON_TYPE_TACAN then
                freq = (ch >= 17 and ch <= 59 and 108 + (ch - 17) * 0.1) or (ch >= 70 and ch <= 126 and 112.3 + (ch - 70) * 0.1) or freq
            end
            if freq and b.position then
                DB.beacons[#DB.beacons + 1] = { freq = freq, x = b.position[1], y = b.position[2] or 0, z = b.position[3], type = b.type, dir = b.direction,
                                                callsign = b.callsign or "", name = b.display_name or "" }
            end
        end
    end
    for _, b in ipairs(DB.beacons) do
        local v = is_vor(b)
        if (v or is_ndb(b)) and clean(b.callsign) ~= "" then
            local w = { name = string.sub(clean(b.callsign), 1, 5), x = b.x, z = b.z, y = b.y, k = v and "V" or "N", long = string.sub(plain(b.name), 1, 24), freq = b.freq, dme = has_dme(b), src = b }
            w.sym = not v and "G" or (is_type(b, "BEACON_TYPE_VORTAC") and "F" or (w.dme and "E" or "D"))
            local t = v and DB.vor or DB.ndb
            local twin
            for _, o in ipairs(t) do if o.name == w.name and abs(o.x - w.x) + abs(o.z - w.z) < 4000 and abs(o.freq - w.freq) < 0.0005 then twin = true end end
            if not twin then t[#t + 1] = w end
        end
    end
end

-- ------------------------------------------------------------------ airfields
local function load_airports(APR, Terrain)
    local ok, ad = pcall(get_terrain_related_data, "Airdromes")
    if not ok or type(ad) ~= "table" then return end
    local okt, tower = pcall(APR.tower_freqs, folder)
    if not okt then tower = {} end
    for id, a in pairs(ad) do
        local x, z
        if type(a.reference_point) == "table" then x, z = a.reference_point.x, a.reference_point.y end
        if not x and type(a.position) == "table" then x, z = a.position.x or a.position[1], a.position.z or a.position[3] end
        local nm = (type(a.names) == "table" and (a.names.en or a.names[1])) or a.display_name or tostring(id)
        if x and z then
            local code = clean(a.code)
            local rec = { x = x, z = z, k = "A", name = string.sub(code ~= "" and code or clean(nm), 1, 5), long = string.sub(plain(nm), 1, 24), rwys = {}, freqs = {}, id = id, net = a.roadnet }
            rec.kind = a.civilian == false and "Military" or "Public"
            rec.rw = APR.runways(a, Terrain)
            for _, r in ipairs(rec.rw) do rec.rwys[#rec.rwys + 1] = { name = r.n1 .. "-" .. r.n2, len = r.len, wid = tonumber(r.width), r = r } end
            table.sort(rec.rwys, function(p, q) return p.len > q.len end)
            rec.len = rec.rwys[1] and rec.rwys[1].len or 0
            local fq = a.frequencyList or a.frequency
            if type(fq) ~= "table" then fq = { fq } end
            for _, q in pairs(fq) do
                local mhz = tonumber(q)
                if mhz then mhz = mhz > 1e5 and mhz / 1e6 or mhz; if mhz >= 118 and mhz < 137 then rec.freqs[#rec.freqs + 1] = mhz end end
            end
            if #rec.freqs == 0 then for _, q in ipairs(tower[tonumber(id)] or {}) do if q < 137 then rec.freqs[#rec.freqs + 1] = q end end end
            -- runway surfaces and lights where they are known
            local info = GEO.has and GEO.data.apt and GEO.data.apt[code]
            for n, s, l in string.gmatch(info or "", "([^,;]+),(%a+),(%d)") do
                for _, r in ipairs(rec.rwys) do
                    local d = tonumber(string.match(r.name, "^%d+")) or 0
                    local q = tonumber(string.match(n, "^%d+")) or 99
                    if (q - d) % 18 <= 1 or (q - d) % 18 == 17 then r.surf, r.lit = s, tonumber(l) > 0 end
                end
            end
            -- symbol: with a tower solid, without open
            rec.sym = #rec.freqs > 0 and "A" or "B"
            DB.apt[#DB.apt + 1] = rec
        end
    end
    table.sort(DB.apt, function(p, q) return p.name < q.name end)
end

-- ------------------------------------------------------------------ airspace. DCS has none: a control zone (class D) around every airfield with a
-- tower and a terminal area (class C) over the larger ones, made up from the airfields; for the simulator only
local function make_airspace(Terrain)
    for _, a in ipairs(DB.apt) do
        if #a.freqs > 0 then
            local ok, h = false, 0
            if Terrain then ok, h = pcall(Terrain.GetHeight, a.x, a.z) end
            local el = ok and tonumber(h) and h / FT or 0
            local short = string.gsub(string.match(a.long, "^[^%-/]+") or a.long, "%s+$", "")
            if #short > 14 then short = string.match(short, "^%S+") end
            local top = math.ceil((el + 2500) / 100) * 100
            DB.asp[#DB.asp + 1] = { name = short .. " CTR", cls = "D", x = a.x, z = a.z, r = 5 * NM, lo = nil, hi = top, by = short .. " TOWER", freq = a.freqs[1], apt = a }
            if a.len > 2300 and a.kind ~= "Military" then
                DB.asp[#DB.asp + 1] = { name = short .. " TMA", cls = "C", x = a.x, z = a.z, r = 18 * NM, lo = top, hi = max(9500, math.ceil((el + 7000) / 500) * 500), by = short .. " APPROACH", freq = a.freqs[1], apt = a }
            end
        end
    end
end
function DB.airspace_at(x, z)
    local best
    for _, s in ipairs(DB.asp) do if (s.x - x) ^ 2 + (s.z - z) ^ 2 < s.r ^ 2 and (not best or s.cls > best.cls) then best = s end end
    return best
end

-- ------------------------------------------------------------------ data of Systems/navdata, DCS's own list of towns
local function load_navdata()
    DB.cities = {}
    if not GEO.has then return end
    local m = GEO.data
    for n, x, z in string.gmatch(m.fix, "(%w+),(%-?%d+),(%-?%d+)") do DB.int[#DB.int + 1] = { name = n, x = x * 10, z = z * 10, k = "I", sym = "H" } end
    for n, x, z, c in string.gmatch(m.city, "([^,;]+),(%-?%d+),(%-?%d+),(%d)") do DB.cities[#DB.cities + 1] = { name = n, x = x * 10, z = z * 10, c = tonumber(c) } end
    for _, f in ipairs(m.fir or {}) do
        local rings = {}
        for part in string.gmatch(f[3], "[^/]+") do
            local l, z = {}, nil
            for v in string.gmatch(part, "%-?%d+") do if z then l[#l + 1] = v * 100; l[#l + 1] = z * 100; z = nil else z = v end end
            rings[#rings + 1] = l
        end
        DB.ctr[#DB.ctr + 1] = { id = f[1], name = f[2], rings = rings }
    end
end
-- the towns of the DCS map (Map/towns.lua next to the beacon file), read a few at a time
local towns, town_i, cell
local function cell_of(x, z) return floor(x / 10000) * 4096 + floor(z / 10000) end
function DB.towns_step()
    if town_i == nil then
        town_i = false
        local f = folder and (loadfile(folder .. "Map/towns.lua") or loadfile(folder .. "map/towns.lua"))
        if not f then return end
        local env = { require = function() return { translate = function(s) return s end } end, _ = function(s) return s end }
        setmetatable(env, { __index = getfenv(1) })
        setfenv(f, env)
        if pcall(f) and type(env.towns) == "table" then
            towns, town_i, cell = {}, 1, {}
            for _, t in pairs(env.towns) do if tonumber(t.latitude) and tonumber(t.longitude) then towns[#towns + 1] = t end end
            for _, c in ipairs(DB.cities) do local k = cell_of(c.x, c.z); cell[k] = cell[k] or {}; table.insert(cell[k], c) end
        end
        return
    end
    if not town_i then return end
    for _ = 1, 30 do
        local t = towns[town_i]
        if not t then towns, town_i, cell = nil, false, nil return end
        town_i = town_i + 1
        local x, z = GEO.xz(t.latitude, t.longitude)
        if x then
            local n = string.sub(plain(t.display_name), 1, 14)
            local twin
            local k0 = cell_of(x, z)
            for i = -1, 1 do for j = -1, 1 do for _, c in ipairs(cell[k0 + i * 4096 + j] or {}) do
                local d = (c.x - x) ^ 2 + (c.z - z) ^ 2
                if d < 3e6 or c.name == n and d < 1e8 then twin = true end
            end end end
            if not twin then
                local c = { name = n, x = x, z = z, c = 0 }
                DB.cities[#DB.cities + 1] = c
                cell[k0] = cell[k0] or {}; table.insert(cell[k0], c)
            end
        end
    end
end

-- ------------------------------------------------------------------ the unit's memory: numbers 1-19 flight plans, 20-39 user waypoints of this map,
-- 40-59 settings, checklists and reminders for every map (efm/src/dcs_api.cpp, DA20_flightplans.txt). 60: the SL40 keeps its frequencies there, too
STORE = { ready = false, t = {} }
local STORE = STORE
local outq, seq = {}, 0
local OTHERS, oth_t = { [60] = "DA20_SL40_MEM" }, 0
function STORE.start()
    local ok, name = pcall(get_terrain_related_data, "name")
    P("DA20_FPL_MAP"):set("M" .. clean(ok and type(name) == "string" and name or "map"))
end
function STORE.step()
    if not STORE.ready then
        if pget("DA20_FPL_READY") > 0.5 then
            for n = 1, 63 do local s = P("DA20_FPL_" .. n):get(); if type(s) == "string" and #s > 1 and s ~= "-" and STORE.t[n] == nil then STORE.t[n] = (string.gsub(s, "`$", "")) end end
            seq = pget("DA20_FPL_ACK"); STORE.ready = true
            if STORE.loaded then STORE.loaded() end
        end
    else
        oth_t = oth_t + 1
        if oth_t >= 10 then
            oth_t = 0
            for n, p in pairs(OTHERS) do local s = P(p):get(); if type(s) == "string" and #s > 1 then STORE.put(n, (string.gsub(s, "`$", ""))) end end
        end
    end
    if STORE.ready and #outq > 0 and pget("DA20_FPL_ACK") == seq then
        seq = seq + 1
        local n = table.remove(outq, 1)
        P("DA20_FPL_W"):set(n .. "|" .. (STORE.t[n] and STORE.t[n] ~= "" and STORE.t[n] or "-"))
        pset("DA20_FPL_WSEQ", seq)
    end
end
function STORE.put(n, s)
    if STORE.t[n] == s then return end
    STORE.t[n] = s
    for i = #outq, 1, -1 do if outq[i] == n then table.remove(outq, i) end end
    outq[#outq + 1] = n
end

-- user waypoints
local USR_MAX = 200
DB.USR_MAX = USR_MAX
function DB.usr_save()
    local per = 10
    for n = 20, 39 do
        local t = {}
        for i = (n - 20) * per + 1, (n - 19) * per do
            local w = DB.usr[i]
            if w then t[#t + 1] = string.format("%s,%d,%d,%s,%s", w.name, floor(w.x + 0.5), floor(w.z + 0.5), w.r1 and w.r1 or "", w.r2 and w.r2 or "") end
        end
        STORE.put(n, #t > 0 and table.concat(t, ";") or nil)
    end
end
function DB.usr_load()
    for n = 20, 39 do
        for nm, x, z, r1, r2 in string.gmatch(STORE.t[n] or "", "(%w+),(%-?%d+),(%-?%d+),(%w*),(%w*)") do
            DB.usr[#DB.usr + 1] = { name = nm, x = tonumber(x), z = tonumber(z), k = "U", sym = "I", r1 = r1 ~= "" and r1 or nil, r2 = r2 ~= "" and r2 or nil }
        end
    end
    DB.reindex()
end
function DB.usr_sort() table.sort(DB.usr, function(p, q) return p.name < q.name end) end
function DB.usr_find(name) for i, w in ipairs(DB.usr) do if w.name == name then return w, i end end end
function DB.usr_add(name, x, z, r1, r2)
    if #DB.usr >= USR_MAX then MSG("Waypoint memory is full") return end
    local w = { name = name, x = x, z = z, k = "U", sym = "I", r1 = r1, r2 = r2 }
    DB.usr[#DB.usr + 1] = w
    DB.usr_sort(); DB.usr_save(); DB.reindex()
    return w
end
function DB.usr_del(i) table.remove(DB.usr, i); DB.usr_save(); DB.reindex() end
function DB.usr_auto()                        -- a free name of four digits, as the map pointer gives
    for n = 0, 9999 do local s = string.format("%04d", n); if not DB.usr_find(s) then return s end end
end

-- ------------------------------------------------------------------ search by identifier, facility and city name. set: letters of the kinds wanted
-- ("AVNIU" ...); what: "name", "long", "city"
local idx = {}
function DB.reindex() idx = {} end
local LISTS = { A = "apt", V = "vor", N = "ndb", I = "int", U = "usr", M = "msn" }
local function index(set, what)
    local id = set .. "/" .. what
    local t = idx[id]
    if t then return t end
    t = { keys = {}, m = {} }
    for i = 1, #set do
        for _, w in ipairs(DB[LISTS[string.sub(set, i, i)]] or {}) do
            local key = what == "city" and place(w).city or w[what]
            if key and key ~= "" then
                if not t.m[key] then t.m[key] = {}; t.keys[#t.keys + 1] = key end
                table.insert(t.m[key], w)
            end
        end
    end
    table.sort(t.keys)
    idx[id] = t
    return t
end
-- all waypoints with this identifier, the nearest first
function DB.find(set, key, what)
    local x, z = G.x, G.z
    local t = {}
    for _, w in ipairs(index(set, what or "name").m[key] or {}) do t[#t + 1] = w end
    table.sort(t, function(p, q) return (p.x - x) ^ 2 + (p.z - z) ^ 2 < (q.x - x) ^ 2 + (q.z - z) ^ 2 end)
    return t
end
-- the letters that can stand at position pos after pre: some name goes on that way ("" = it ends there)
function DB.letters(set, what, pre, pos)
    local t, was = {}, nil
    for _, k in ipairs(index(set, what).keys) do
        if string.sub(k, 1, pos - 1) == pre then local c = string.sub(k, pos, pos); if c ~= was then t[#t + 1] = c; was = c end end
    end
    return t
end
function DB.first(set, what, want, exact)
    for _, k in ipairs(index(set, what).keys) do if exact and k == want or not exact and string.sub(k, 1, #want) == want then return k end end
end

-- ------------------------------------------------------------------ nearest lists, 25 within 200 NM, worked out again every two seconds
DB.near = { A = {}, V = {}, N = {}, I = {}, U = {} }
local near_t, near_k = 0, 1
local ORDER = { "A", "V", "N", "I", "U" }
local function nearest(list, x, z, ok, n, lim)
    local out, m = {}, 0
    for _, w in ipairs(list) do
        local d = (w.x - x) ^ 2 + (w.z - z) ^ 2
        if d < lim and (not ok or ok(w)) then
            -- insertion into a short sorted list
            local i = m
            while i > 0 and out[i].d > d do i = i - 1 end
            if i < n then table.insert(out, i + 1, { w = w, d = d }); if m < n then m = m + 1 else out[n + 1] = nil end end
        end
    end
    local r = {}
    for i = 1, m do r[i] = out[i].w end
    return r
end
function DB.refresh(x, z, all)
    near_t = near_t - 1
    if not all and near_t > 0 then return end
    near_t = 4                                 -- one list every 0.4 s
    for _ = 1, all and #ORDER or 1 do
        local k = ORDER[near_k]
        near_k = near_k % #ORDER + 1
        DB.near[k] = nearest(DB[LISTS[k]], x, z, k == "A" and SET and function(a) return SET.apt_ok(a) end or nil, 25, (200 * NM) ^ 2)
    end
end

function DB.start(APR, Terrain)
    pcall(load_beacons)
    pcall(function() GEO.load(folder) end)
    pcall(load_navdata)
    pcall(load_airports, APR, Terrain)
    pcall(make_airspace, Terrain)
    DB.folder = folder
    STORE.start()
end

-- ------------------------------------------------------------------ VLOC receiver
-- A glideslope transmitter on the same channel is not the station, and of two localizers sharing a frequency (one per runway end) the one
-- whose front course the aircraft is on is heard
function DB.station(APR, freq, x, z)
    local best, bestd = nil, 1e12
    for _, b in ipairs(DB.beacons) do
        if abs(b.freq - freq) < 0.004 and not APR.is_gs(b) and not is_type(b, "BEACON_TYPE_TACAN", "BEACON_TYPE_DME") then    -- (these send no course)
            local d = (b.x - x) ^ 2 + (b.z - z) ^ 2
            if APR.is_loc(b) and abs(wrap180(brg(x, z, b.x, b.z) - APR.loc_course(b, DB.apt))) > 90 then d = d * 4 + 1e9 end
            if d < bestd then best, bestd = b, d end
        end
    end
    if best then
        local d = dist(best.x, best.z, x, z)
        if d < (APR.is_loc(best) and 25 or 120) * NM then return best, d end
    end
    return nil, 0
end
-- the glide slope transmitter of a localizer's runway end: same channel, before the localizer
function DB.glide_of(APR, b)
    local gsb, gsd = nil, 5000
    for _, gb in ipairs(DB.beacons) do
        if APR.is_gs(gb) and abs(gb.freq - b.freq) < 0.004 then
            local dd = dist(gb.x, gb.z, b.x, b.z)
            if dd < gsd and abs(wrap180(brg(gb.x, gb.z, b.x, b.z) - APR.loc_course(b, DB.apt))) < 40 then gsb, gsd = gb, dd end
        end
    end
    return gsb
end

