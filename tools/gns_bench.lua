-- Test bench of the GNS 430W: the unit's real script with DCS's cockpit functions replaced, the real beacon files of a theatre, runways
-- rebuilt from its ILS antennas and invented ground. Used by gns_test.lua.
--   BENCH = { mod = mod folder, ter = folder with Beacons.lua, map = "Caucasus" ..., birth = "AIR_HOT" ..., route = mission route }
-- then: key("gns_ent" [, seconds held]), turn("gns_gps_in", 1), run(seconds [, stop function]), fly(...) follows the needle, menu("text"), spell("NAME"), g("PARAMETER"), txt("PARAMETER")
local B = BENCH
SCRIPTS = B.mod .. "/Cockpit/Scripts/"
PARAMS = {}
function get_param_handle(n) return { set = function(_, v) assert(v ~= nil, n); PARAMS[n] = v end, get = function() return PARAMS[n] or 0 end } end
real_dofile = real_dofile or dofile
BEACON_TYPE_NULL, BEACON_TYPE_VOR, BEACON_TYPE_DME, BEACON_TYPE_VOR_DME, BEACON_TYPE_TACAN, BEACON_TYPE_VORTAC = 0, 1, 2, 3, 4, 5
BEACON_TYPE_HOMER, BEACON_TYPE_RSBN, BEACON_TYPE_BROADCAST_STATION = 8, 128, 1024
BEACON_TYPE_AIRPORT_HOMER, BEACON_TYPE_AIRPORT_HOMER_WITH_MARKER, BEACON_TYPE_ILS_FAR_HOMER, BEACON_TYPE_ILS_NEAR_HOMER = 4104, 4136, 16408, 16424
BEACON_TYPE_ILS_LOCALIZER, BEACON_TYPE_ILS_GLIDESLOPE = 16640, 16896
HF, VHF_LOW, VHF_HI, UHF, MODULATIONTYPE_AM = 0, 1, 2, 3, 0
package.preload["i_18n"] = function() return { translate = function(s) return s end } end
dofile = function(p) if string.find(p, "^[%./]*Scripts/%u%l+/") or string.find(p, "_stub") then return end return real_dofile(p) end
LockOn_Options = { script_path = SCRIPTS, common_script_path = "_stub/", init_conditions = { birth_place = B.birth or "AIR_HOT" }, date = { year = 2026, month = 6, day = 21 } }
real_dofile((string.match(debug.getinfo(1, "S").source, "^@(.*[/\\])") or "") .. "bench_fields.lua")
local fields = bench_fields(B.ter)
FIELDS = fields
function GROUND(x, z) if B.ground then return B.ground(x, z) end return 30 end
package.preload.terrain = function() return { GetHeight = function(x, z) return GROUND(x, z) end, GetSurfaceType = function() return "land" end, getRunwayList = function(rn) return fields[rn] and fields[rn].rl or {} end } end
function get_terrain_related_data(n)
    if n == "beacons" then return B.ter .. "/Beacons.lua" end
    if n == "name" then return B.map end
    if n == "Airdromes" then local t = {}; for i, a in ipairs(fields) do t[1000 + i] = { reference_point = { x = a.x, y = a.z }, code = "T" .. string.char(64 + math.floor((i - 1) / 26) + 1) .. string.char(65 + (i - 1) % 26) .. "X", names = { en = a.name }, roadnet = i, frequency = { 118.0 + i * 0.1 } } end return t end
end
function get_mission_route() return B.route or {} end
clock = 0
function get_model_time() return clock end
function get_absolute_model_time() return 36000 + clock end
function make_default_activity() end
S = { x = 0, y = 700, z = 0, h = 150, v = 46, wow = false }        -- the aeroplane; h: true track
DEC = 6
function get_base_data()
    return { getSelfCoordinates = function() return S.x, S.y, S.z end, getSelfVelocity = function() return math.cos(math.rad(S.h)) * S.v, S.vy or 0, math.sin(math.rad(S.h)) * S.v end,
             getHeading = function() return 2 * math.pi - math.rad(S.h % 360) end, getMagneticHeading = function() return math.rad((S.h - DEC) % 360) end }
end
FILE = FILE or {}
function start(birth)                                    -- a new flight; FILE is what the unit's memory still holds
    if birth then LockOn_Options.init_conditions.birth_place = birth end
    PARAMS = { DA20_AV_BUS_V = 13.8, DA20_BUS_V = 13.8, DA20_ALT_FT = 2300, DA20_IAS_KT = 92, DA20_BARO_INHG = 29.92, DA20_OAT_C = 12, DA20_FUEL_QTY_GAL = 18.4, DA20_COM1_TX = 1 }
    PENDING = {}
    function GetSelf() return { listen_command = function() end, performClickableAction = function(_, c, v) PENDING[#PENDING + 1] = { c, v } end } end
    real_dofile(SCRIPTS .. "Systems/gns430.lua")
    post_initialize()
    for _, p in ipairs(PENDING) do SetCommand(p[1], p[2]) end
end
local function dll()
    if (PARAMS.DA20_FPL_READY or 0) == 0 and type(PARAMS.DA20_FPL_MAP) == "string" then
        for n = 1, 63 do PARAMS["DA20_FPL_" .. n] = FILE[n] or "-" end
        PARAMS.DA20_FPL_ACK = PARAMS.DA20_FPL_WSEQ or 0; PARAMS.DA20_FPL_READY = 1
    elseif (PARAMS.DA20_FPL_WSEQ or 0) ~= (PARAMS.DA20_FPL_ACK or 0) then
        local n, s = string.match(PARAMS.DA20_FPL_W, "^(%d+)|(.*)$")
        FILE[tonumber(n)] = s ~= "-" and s or nil
        PARAMS.DA20_FPL_ACK = PARAMS.DA20_FPL_WSEQ
    end
end
function run(s, stop)
    for _ = 1, math.floor(s * 10 + 0.5) do
        clock = clock + 0.1
        S.x, S.z, S.y = S.x + math.cos(math.rad(S.h)) * S.v * 0.1, S.z + math.sin(math.rad(S.h)) * S.v * 0.1, S.y + (S.vy or 0) * 0.1
        PARAMS.DA20_ALT_FT = S.y / 0.3048; PARAMS.DA20_WOW = S.wow and 1 or 0
        update(); dll()
        assert(not MAP.err, MAP.err); assert(not next(D.over), "too many texts or symbols on page " .. PG.page())
        if stop and stop() then return true end
    end
    return false
end
-- a simple pilot: on the needle; holding patterns and procedure turns by heading and clock
function fly(s, stop)
    return run(s, function()
        local l, q = NAV.leg(), NAV.g
        if l and NAV.valid then
            local want = q.dtk - math.max(-60, math.min(60, q.xtk / 1852 * 90))
            if l.t == "PT" and NAV.st.on and NAV.st.p ~= 1 then want = q.dtk end
            local e = wrap180(want - S.h)
            if (l.t == "HF" or l.t == "HM") and NAV.st.on and NAV.st.h == "out" then
                local s_ = NAV.st
                if s_.abeam and G.t - s_.t0 > 60 or not s_.past and G.t - s_.t0 > 60 then s_.tt = true end
                e = wrap180((s_.tt and l.crs or l.crs + 180) - S.h)
                if math.abs(e) > 20 then e = l.dir * math.abs(e) end
            end
            S.h = (S.h + math.max(-0.3, math.min(0.3, e))) % 360
        end
        return stop and stop()
    end)
end
function key(c, long) SetCommand(device_commands[c], 1); run(long or 0.1); SetCommand(device_commands[c], 0); run(0.2) end
function turn(c, n) for _ = 1, math.abs(n) do SetCommand(device_commands[c], n > 0 and 1 or -1); run(0.1) end end
function menu(text)
    key("gns_menu")
    for _ = 1, 25 do
        local it = PG.win and PG.win.items and PG.win.items[PG.win.sel]
        if not it then break end
        if string.find(it[1], text, 1, true) and not it[3] then key("gns_ent"); return true end
        turn("gns_gps_in", 1)
    end
    if PG.win then key("gns_menu") end
    return false
end
function choose(text)                                    -- in an open list
    for _ = 1, 2 do for _ = 1, 25 do
        local it = PG.win and PG.win.items and PG.win.items[PG.win.sel]
        if not it then return false end
        if string.find(it[1], text, 1, true) then key("gns_ent"); return true end
        turn("gns_gps_in", 1)
    end turn("gns_gps_in", -25) end
    return false
end
function spell(w)
    for i = 1, #w do
        for _ = 1, 80 do if string.sub(PG.ent and PG.ent.text or "", 1, i) == string.sub(w, 1, i) then break end turn("gns_gps_in", 1) end
        if i < #w then turn("gns_gps_out", 1) end
    end
    return PG.ent and PG.ent.text == w
end
function g(n) return PARAMS[n] or 0 end
function txt(n) return (string.gsub(tostring(PARAMS[n] or ""), "`$", "")) end
-- all texts now on the page
function screen()
    local t = {}
    for _, id in ipairs({ "TS", "TL", "TX", "TT", "QL" }) do for c, n in pairs(GNS_POOL[id]) do for i = 1, n do local s = txt("GNS_" .. id .. c .. i .. "_S"); if s ~= " " and s ~= "" and s ~= "0" then t[#t + 1] = (string.gsub(s, UNIT.zz, "0")) end end end end
    return "|" .. table.concat(t, "|") .. "|"
end
function sees(s) return string.find(screen(), s, 1, true) ~= nil end
