-- Test bench of the G500 with the GNS 430W beside it: the units' real scripts with DCS's cockpit functions replaced, the real beacon
-- file of a theatre, runways rebuilt from its ILS antennas and invented hills. Every unit has its own globals, as in DCS. Used by g500_test.lua.
--   BENCH = { mod = mod folder, ter = folder with Beacons.lua, map = "Caucasus" ..., birth = "AIR_HOT" ..., route = mission route, shots = folder,
--             prepare = function(airfields) called before the units start }
-- then: key("mfd_ent" [, seconds held]), turn("mfd_knob", 1), run(seconds [, stop function]), menu("text"), shot("name")
local B = BENCH
SCRIPTS = B.mod .. "/Cockpit/Scripts/"
PARAMS = {}
function get_param_handle(n) return { set = function(_, v) assert(v ~= nil, n .. " nil"); if type(v) == "string" and tonumber(v) then v = tonumber(v) end PARAMS[n] = v end, get = function() return PARAMS[n] or 0 end } end
BEACON_TYPE_NULL, BEACON_TYPE_VOR, BEACON_TYPE_DME, BEACON_TYPE_VOR_DME, BEACON_TYPE_TACAN, BEACON_TYPE_VORTAC = 0, 1, 2, 3, 4, 5
BEACON_TYPE_HOMER, BEACON_TYPE_RSBN, BEACON_TYPE_BROADCAST_STATION = 8, 128, 1024
BEACON_TYPE_AIRPORT_HOMER, BEACON_TYPE_AIRPORT_HOMER_WITH_MARKER, BEACON_TYPE_ILS_FAR_HOMER, BEACON_TYPE_ILS_NEAR_HOMER = 4104, 4136, 16408, 16424
BEACON_TYPE_ILS_LOCALIZER, BEACON_TYPE_ILS_GLIDESLOPE = 16640, 16896
HF, VHF_LOW, VHF_HI, UHF, MODULATIONTYPE_AM = 0, 1, 2, 3, 0
package.preload["i_18n"] = function() return { translate = function(s) return s end } end
-- hills with a sea to the west, unless BENCH.ground is given
function GROUND(x, z)
    if B.ground then return B.ground(x, z) end
    local h = 380 * (math.sin(x / 9000) * math.cos(z / 7000) + 0.6 * math.sin((x + z) / 21000) + 0.25)
    return math.max(h, 0), h < 0
end
real_dofile = dofile
dofile = function(p) if string.find(p, "^[%./]*Scripts/%u%l+/") or string.find(p, "_stub") then return end return real_dofile(p) end
real_dofile((string.match(debug.getinfo(1, "S").source, "^@(.*[/\\])") or "") .. "bench_fields.lua")
local airfields = bench_fields(B.ter)
if B.prepare then B.prepare(airfields) end
package.preload.terrain = function()
    return { GetHeight = function(x, z) return (GROUND(x, z)) end, GetSurfaceType = function(x, z) local _, w = GROUND(x, z); return w and "sea" or "land" end,
             getRunwayList = function(rn) return airfields[rn] and airfields[rn].rl or {} end, getStandList = function() return {} end }
end
function get_terrain_related_data(n)
    if n == "beacons" then return B.ter .. "/Beacons.lua" end
    if n == "name" then return B.map end
    if n == "Airdromes" then local t = {}; for i, a in ipairs(airfields) do t[1000 + i] = { reference_point = { x = a.x, y = a.z }, code = "T" .. string.char(65 + math.floor((i - 1) / 26)) .. string.char(65 + (i - 1) % 26), names = { en = a.name }, roadnet = i, frequency = i % 5 ~= 0 and { 118.0 + (i % 60) * 0.1 } or nil } end return t end
end
FIELDS = airfields
function get_mission_route() return B.route or {} end
clock = 0
function get_model_time() return clock end
function get_absolute_model_time() return 36000 + clock end
function make_default_activity() end
function create_sound_host() return { create_sound = function() return { play_once = function() end, play_continue = function() end, stop = function() end, update = function() end } end } end
S = { x = -330000, y = 700, z = 600000, h = 150, v = 46, pitch = 0.03, roll = 0 }        -- h: true track
DEC = 6
function get_base_data()
    return { getSelfCoordinates = function() return S.x, S.y, S.z end,
             getSelfVelocity = function() return math.cos(math.rad(S.h)) * S.v, 0, math.sin(math.rad(S.h)) * S.v end,
             getHeading = function() return 2 * math.pi - math.rad(S.h % 360) end, getMagneticHeading = function() return math.rad((S.h - DEC) % 360) end,
             getPitch = function() return S.pitch end, getRoll = function() return S.roll end }
end
function fresh(name, extra)
    local env = {}
    setmetatable(env, { __index = _G })
    env._G = env
    env.LockOn_Options = { script_path = SCRIPTS, common_script_path = "_stub/", init_conditions = { birth_place = B.birth or "AIR_HOT" }, date = { day = 30, month = 12, year = 2026 } }
    env.dofile = function(p)
        if string.find(p, "^[%./]*Scripts/%u%l+/") or string.find(p, "_stub") then return end
        local f = assert(loadfile(p)); setfenv(f, env); return f()
    end
    env.PENDING = {}
    env.GetSelf = function() return { listen_command = function() end, performClickableAction = function(_, c, v) env.PENDING[#env.PENDING + 1] = { c, v } end } end
    if extra then extra(env) end
    env.dofile(SCRIPTS .. "Systems/" .. name .. ".lua")
    return env
end
local cpu = os.clock
-- time as the scripts see it: the simulated time plus what the present update has taken (SLOW times: a slower computer)
T_ = { b = 0, c = cpu() }
SLOW = SLOW or 1
os.clock = function() return T_.b + (cpu() - T_.c) * SLOW end
local P0 = { DA20_AV_BUS_V = 13.8, DA20_BUS_V = 13.8, DA20_IAS_KT = 92, DA20_BARO_INHG = 29.92, DA20_OAT_C = 12, DA20_TAS_KT = 96, DA20_MAGVAR = DEC, DA20_FUEL_QTY_GAL = 18.4, DA20_XPDR_PWR = 1, DA20_AUDIO_PWR = 1, DA20_VS_FPM = 0 }
for k, v in pairs(P0) do PARAMS[k] = v end
PARAMS.DA20_ALT_FT = S.y / 0.3048
GNS = fresh("gns430"); G5 = fresh("g500")
GNS.post_initialize(); G5.post_initialize()
for _, e in ipairs({ GNS, G5 }) do for _, p in ipairs(e.PENDING) do e.SetCommand(p[1], p[2]) end e.PENDING = {} end
FILE = FILE or {}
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
MOVE = true
T5, TG, N5, M5 = 0, 0, 0, 0
function run(s, f)
    for i = 1, math.floor(s * 50 + 0.5) do
        clock = clock + 0.02
        if TURN then S.h = (S.h + TURN * 0.02) % 360 end
        if MOVE then S.x, S.z = S.x + math.cos(math.rad(S.h)) * S.v * 0.02, S.z + math.sin(math.rad(S.h)) * S.v * 0.02; S.y = S.y + (PARAMS.DA20_VS_FPM or 0) * 0.00508 * 0.02 end
        PARAMS.DA20_ALT_FT = S.y / 0.3048; PARAMS.DA20_WOW = S.wow and 1 or 0
        T_.b, T_.c = clock, cpu()
        if i % 5 == 0 then local t = cpu(); GNS.update(); TG = TG + cpu() - t; dll() end
        T_.b, T_.c = clock, cpu(); local t = cpu(); G5.update(); t = cpu() - t; T5 = T5 + t; N5 = N5 + 1; if t > M5 then M5 = t end
        if G5.CELLS.err then error("CELLS: " .. tostring(G5.CELLS.err)) end
        if f and f() then return true end
    end
end
function cmd(c, v) local n = G5.device_commands[c]; assert(n, c); (string.sub(c, 1, 3) == "gns" and GNS or G5).SetCommand(n, v) end
function key(c, long) cmd(c, 1); run(long or 0.1); cmd(c, 0); run(0.2) end
function turn(c, n) for i = 1, math.abs(n) do cmd(c, n > 0 and 1 or -1); run(0.1) end end
function dump(path)
    local f = io.open(path, "w")
    local t = {}
    for k, v in pairs(PARAMS) do
        if type(v) == "number" then if v ~= v or v == math.huge then v = 0 end t[#t + 1] = string.format("%q:%.7g", k, v) else t[#t + 1] = '"' .. k .. '":"' .. string.gsub(string.gsub(v, "\\", "\\\\"), '"', '\\"') .. '"' end
    end
    f:write("{", table.concat(t, ","), "}"); f:close()
end
-- parameters of the moment for page_render.py; also: texts that did not fit
local nshot = 0
function shot(name)
    if B.shots then nshot = nshot + 1; dump(string.format("%s/%02d_%s.json", B.shots, nshot, name or "")) end
    for k, v in pairs(G5.UI.over) do print("  too long: " .. tostring(name) .. " " .. k .. " " .. tostring(v)); OVER = (OVER or 0) + 1 end
    G5.UI.over = {}
end
function menu(txt)
    key("mfd_menu")
    for i = 1, 8 do
        local w = G5.WIN.m
        if not w then break end
        if string.find(w.items[w.sel][1], txt, 1, true) then key("mfd_ent") return true end
        turn("mfd_knob_in", 1)
    end
    print("menu item not found: " .. txt); G5.WIN.close()
end
