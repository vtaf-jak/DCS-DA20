-- Operates the G500 offline: lua5.1 tools/g500_test.lua <mod folder> <map name> <folder with the theatre's Beacons.lua> [random steps] [seed] [picture folder]
-- First every page and the PFD's states, then random keys. Pictures: tools/page_render.py <PFD|MFD> <folder>/<name>.json <picture>.png
local MOD, MAPNAME, FOLDER, STEPS, SEED, SHOTS = arg[1], arg[2], arg[3], tonumber(arg[4] or 1500), tonumber(arg[5] or 1), arg[6]
local here = string.match(arg[0], "^(.*[/\\])") or ""
BENCH = { mod = MOD, map = MAPNAME, ter = FOLDER, birth = "GROUND_COLD", shots = SHOTS, route = {} }
if SHOTS then os.execute("mkdir -p '" .. SHOTS .. "'") end
math.randomseed(SEED)
local R = math.random
local F1
BENCH.prepare = function(fields)                    -- a route between four airfields that lie near each other
    F1 = fields[1]
    local l = {}
    for i, f in ipairs(fields) do l[i] = f end
    table.sort(l, function(p, q) return (p.x - F1.x) ^ 2 + (p.z - F1.z) ^ 2 < (q.x - F1.x) ^ 2 + (q.z - F1.z) ^ 2 end)
    for i = 1, math.min(4, #l) do BENCH.route[i] = { x = l[i].x, y = l[i].z, name = i == 2 and "TESTPOINT" or nil } end
end
dofile(here .. "g500_bench.lua")
local fails = 0
local function check(ok, what) if not ok then fails = fails + 1; print("  FAIL " .. what) end end
local function P(n) local v = PARAMS[n]; return type(v) == "string" and (string.gsub(v, "`$", "")) or v or 0 end
local function alert(h) for _, a in ipairs(G5.ALERT.list) do if a[1] == h then return true end end return false end
local function part(name, f) local n = fails; local ok, e = xpcall(f, debug.traceback); if not ok then fails = fails + 1; print("  ERROR " .. e) end print((fails == n and "  ok   " or "  FAIL ") .. name) end
local function rng(r) G5.MAPSET[1].auto = false; G5.MAPSET[1].rng = G5.MAP.index(r); G5.VIEW.now = true end
local over = {}
local traffic
do
    local up = G5.update
    G5.update = function() for k, v in pairs(over) do PARAMS[k] = v end if traffic then traffic() end up() end
end

part("cold start, alignment, alerts without the GPS", function()
    S.x, S.z, S.v, S.y, S.wow, S.pitch, S.roll = F1.x, F1.z, 0, 31, true, 0, 0
    PARAMS.DA20_AV_BUS_V = 0; run(1); PARAMS.DA20_AV_BUS_V = 13.8; run(9); shot("start"); check(string.find(P("PFD_MSG_TXT"), "AHRS ALIGN", 1, true), "AHRS ALIGN")
    key("mfd_ent"); run(2); check(alert("GPS1 FAIL") and alert("NAV1"), "alerts"); key("mfd_sk5"); shot("alerts"); key("mfd_sk5")
    cmd("gns_compwr", 0.6); run(70); key("gns_ent"); run(0.5); key("gns_ent"); run(50); check(P("PFD_MSG_TXT") == " ", "aligned"); check(not alert("GPS1 FAIL"), "GPS back"); shot("ground")
end)
part("range key: ground, names and legs change in the same update", function()
    local n, late = 0, 0
    rng(4); run(2)
    for _, k in ipairs({ "mfd_rng_out", "mfd_rng_out", "mfd_rng_out", "mfd_rng_in", "mfd_rng_in", "mfd_rng_in", "mfd_rng_in" }) do
        local g0 = G5.CELLS.gen
        local function look()
            if G5.CELLS.gen == g0 then return end
            n = n + 1
            local it, X, Y = G5.MAP.items[1]
            if it then
                X, Y = G5.CELLS.xy(it.x, it.z)
                local ok = false
                for _, c in ipairs({ "F", "A" }) do for i = 1, 30 do if math.abs((PARAMS["MM_" .. c .. i .. "_X"] or 9e9) - X) < 1e-6 and math.abs((PARAMS["MM_" .. c .. i .. "_Y"] or 9e9) - Y) < 1e-6 then ok = true end end end
                if not ok then late = late + 1 end
            end
        end
        cmd(k, 1); run(0.06, look); cmd(k, 0); run(0.3, look)
    end
    check(n > 50, "the range did not change (" .. n .. ")"); check(late == 0, late .. " of " .. n .. " pictures with names of the old scale")
end)
part("map: ranges, orientation, declutter", function()
    for _, r in ipairs({ 0.5, 1, 4 }) do rng(r); run(3); shot("map") end
    S.wow, S.y, S.v = false, 1200, 48; PARAMS.DA20_IAS_KT = 90
    for _, r in ipairs({ 10, 25, 100, 250 }) do rng(r); run(3); shot("map") end
    rng(15); for o = 1, 4 do G5.MAPSET[1].orient = o; run(2); shot("orient") end G5.MAPSET[1].orient = 1
    for _ = 1, 4 do key("mfd_sk1"); run(1); shot("declutter") end
    key("mfd_knob_push"); turn("mfd_knob", 5); turn("mfd_knob_in", 9); shot("pointer"); key("mfd_clr"); menu("Measure"); key("mfd_ent"); turn("mfd_knob", 9); shot("measure"); key("mfd_knob_push")
end)
part("map setup, setup, LRU and data base pages", function()
    key("mfd_menu"); shot("menu"); key("mfd_ent"); for _ = 1, 13 do turn("mfd_knob", 1); turn("mfd_knob_in", 1); key("mfd_clr") end shot("mapsetup"); key("mfd_clr"); key("mfd_clr")
    turn("mfd_knob", -3); turn("mfd_knob", 1); shot("setup"); key("mfd_knob_push"); turn("mfd_knob", 3); key("mfd_knob_push"); turn("mfd_knob_in", 1); shot("lru"); key("mfd_sk1"); shot("base"); key("mfd_sk2"); key("mfd_sk3")
end)
part("flight plan and waypoint pages", function()
    turn("mfd_knob", 1); run(2); shot("fpl"); key("mfd_knob_push"); turn("mfd_knob", 9); turn("mfd_knob_in", 2); key("mfd_ent"); shot("fpl_min"); key("mfd_clr")
    turn("mfd_knob_in", 1); run(2); shot("wpt"); for _, k in ipairs({ "mfd_sk1", "mfd_sk2", "mfd_sk3" }) do key(k); run(0.5); shot("wpt") end
    key("mfd_knob_push"); turn("mfd_knob_in", -1); shot("wpt_list"); turn("mfd_knob_in", 2); key("mfd_ent"); shot("wpt_type"); key("mfd_clr"); key("mfd_clr")
end)
part("nothing sends traffic (as in the public mod): no page, key or sign of it", function()
    S.wow = false; S.v = 50; run(6)
    local names = {}
    key("mfd_clr"); cmd("mfd_clr", 1); run(1.3); cmd("mfd_clr", 0); run(0.5)
    for _ = 1, 4 do names[#names + 1] = P("MFD_PAGE"); turn("mfd_knob_in", 1); run(0.5) end
    local l = table.concat(names, "|"); check(not l:find("TRAFFIC") and l:find("TERRAIN") and names[4] == names[1], "map pages: " .. l)
    cmd("mfd_clr", 1); run(1.3); cmd("mfd_clr", 0); run(0.5); check(P("MFD_BOX3") > 0 and P("MFD_BOX4") == 0, "three pages in the group")
    key("mfd_sk3"); run(0.5); check(P("MFD_SK2_TXT") ~= "TRAFFIC" and P("MFD_SK3_TXT") == "TOPO", "soft keys: " .. tostring(P("MFD_SK2_TXT")) .. "|" .. tostring(P("MFD_SK3_TXT"))); key("mfd_sk2"); key("mfd_sk5"); run(0.5)
    check(P("MFD_ICF") == 0 and P("DA20_TFC_LAMP") == 0 and not alert("TRAFFIC FAIL") and not alert("TRAFFIC STBY"), "no icon, no alert"); shot("map_no_traffic")
    key("mfd_menu"); key("mfd_ent"); run(0.5); check(P("MFD_PG") == 13, "map setup"); turn("mfd_knob_in", 1); shot("setup_no_traffic"); key("mfd_ent"); shot("setup_aviation"); key("mfd_clr"); key("mfd_clr"); run(0.5); turn("mfd_knob", 2)
end)
if not os.getenv("NO_TRAFFIC") then
part("traffic and terrain", function()
    traffic = function()
        local t = {}
        for _, q in ipairs({ { 30, 1.5, 200, 0 }, { 300, 4, 900, 4 }, { 180, 5, -2000, -5 }, { 70, 0.5, 100, 3 } }) do
            local b = math.rad(S.h + q[1]); t[#t + 1] = { dx = math.cos(b) * q[2] * 1852, dz = math.sin(b) * q[2] * 1852, dy = q[3] * 0.3048, vx = 0, vy = q[4], vz = 0, t = clock }
        end
        G5.TRF.raw = t; G5.TRF.last_rx = clock; G5.TRF.rx = {}
    end
    run(4); check(P("PFD_TRAFFIC") == 1 or G5.TRF.n_ta > 0, "traffic advisory"); shot("traffic")
    check(P("MFD_POP") == 1, "pop-up"); turn("mfd_knob", -1); run(1); shot("popup"); key("mfd_clr"); run(0.5); check(P("MFD_POP") == 0, "CLR closes it")
    turn("mfd_knob", -1); check(P("MFD_PAGE") == "NAVIGATION MAP 1", "map page: " .. P("MFD_PAGE")); rng(5); run(2); shot("map_traffic")
    for _ = 1, 3 do turn("mfd_knob_in", 1); run(2); shot(string.gsub(P("MFD_PAGE"), " ", "_")); key("mfd_rng_up"); run(1); key("mfd_sk1"); run(1); shot("sk1"); key("mfd_sk2"); run(2); shot("sk2") end
    check(P("MFD_PAGE") == "TERRAIN PROXIMITY", "last page of the group: " .. P("MFD_PAGE"))
    traffic = nil
end)
end
part("PFD: failures, attitudes, approach", function()
    PARAMS.DA20_FAIL_AHRS = 1; run(2); check(alert("AHRS1") and alert("HDG LOST") and P("PFD_MSG_TXT") == "ATTITUDE FAIL", "AHRS failure"); shot("ahrs"); PARAMS.DA20_FAIL_AHRS = 0
    PARAMS.DA20_FAIL_ADC = 1; run(1); check(alert("ADC1") and alert("AHRS1 TAS"), "ADC failure"); shot("adc"); PARAMS.DA20_FAIL_ADC = 0; run(60)
    S.pitch, S.roll = 0.75, 0.1; run(0.3); shot("nose_up"); S.pitch, S.roll = -0.45, -1.3; run(0.3); shot("nose_down"); S.pitch, S.roll = 0.03, 0
    over = { DA20_VLOC_VALID = 1, DA20_VLOC_IS_LOC = 1, DA20_LOC_COURSE = 70, DA20_VLOC_RADIAL = 251.2, DA20_GS_VALID = 1, DA20_GS_DEV = 0.6, DA20_CDI_SRC = 1, DA20_MKR = 1 }; run(1); shot("ils")
    over = { DA20_CDI_SRC = 0, DA20_GPS_VALID = 1, DA20_GPS_DTK = 65, DA20_GPS_XTK_NM = -0.2, DA20_GPS_PHASE = 3, DA20_GP_VALID = 1, DA20_GP_DEV = -0.4 }; run(1); shot("lpv"); over = {}
    for _, k in ipairs({ "pfd_sk5", "pfd_sk2", "pfd_sk3", "pfd_sk5", "pfd_sk3", "pfd_sk1", "pfd_sk5", "pfd_sk4", "pfd_sk2", "pfd_sk5", "pfd_hdg", "pfd_crs", "pfd_alt", "pfd_vs", "pfd_baro" }) do if G5.device_commands[k] then key(k); for _ = 1, 3 do cmd("pfd_knob", 1) end run(0.2); shot(k) end end
end)

print("== random keys")
local TR = {}
for i = 1, 9 do TR[i] = { x = R(-9000, 9000), z = R(-9000, 9000), y = R(-900, 900), vx = R(-60, 60), vz = R(-60, 60), vy = R(-5, 5) } end
local flying = true
traffic = function()
    if not flying or os.getenv("NO_TRAFFIC") then return end
    local t = {}
    for _, q in ipairs(TR) do
        q.x, q.z = q.x + q.vx * 0.02, q.z + q.vz * 0.02
        if math.abs(q.x) > 12000 or math.abs(q.z) > 12000 then q.x, q.z = R(-9000, 9000), R(-9000, 9000) end
        t[#t + 1] = { dx = q.x, dz = q.z, dy = q.y, vx = q.vx, vy = q.vy, vz = q.vz, t = clock }
    end
    G5.TRF.raw = t; G5.TRF.last_rx = clock; G5.TRF.rx = {}
end
local K = { "mfd_menu", "mfd_ent", "mfd_clr", "mfd_knob_push", "mfd_rng_up", "mfd_rng_dn", "mfd_sk1", "mfd_sk2", "mfd_sk3", "mfd_sk4", "mfd_sk5", "mfd_ent", "mfd_menu" }
local GK, PK = {}, {}
for n in pairs(GNS.device_commands) do if string.sub(n, 1, 4) == "gns_" then GK[#GK + 1] = n end end
for n in pairs(G5.device_commands) do if string.sub(n, 1, 4) == "pfd_" or string.sub(n, 1, 5) == "g500_" then PK[#PK + 1] = n end end
table.sort(GK); table.sort(PK)
local hist, pages = {}, {}
local function step()
    local r, d = R(), "wait"
    if r < 0.45 then d = R() < 0.6 and "mfd_knob_in" or "mfd_knob"; local v = R() < 0.6 and 1 or -1; for _ = 1, R(1, 5) do cmd(d, v); if R() < 0.4 then run(0.02) end end
    elseif r < 0.78 then d = K[R(#K)]; cmd(d, 1); run(R() < 0.05 and 1.3 or 0.04); cmd(d, 0)
    elseif r < 0.88 then d = GK[R(#GK)]; cmd(d, R() < 0.5 and 1 or -1); run(0.02); if R() < 0.8 then cmd(d, 0) end
    elseif r < 0.94 then d = PK[R(#PK)]; cmd(d, R() < 0.5 and 1 or -1); run(0.02); cmd(d, 0)
    elseif r < 0.95 then d = "jump"; S.x, S.z = F1.x + R(-250000, 250000), F1.z + R(-250000, 250000)
    elseif r < 0.96 then d = "turn"; S.h = R(0, 359); TURN = R(-9, 9)
    elseif r < 0.965 then d = "power"; PARAMS.DA20_AV_BUS_V = PARAMS.DA20_AV_BUS_V > 5 and 0 or 13.8
    elseif r < 0.975 then d = "height"; PARAMS.DA20_VS_FPM = R(-1200, 1200); S.y = R(5, 4000); S.wow = R() < 0.3; S.v = S.wow and R(0, 20) or R(25, 80)
    elseif r < 0.98 then d = "traffic"; flying = not flying
    else run(R() * 1.5) end
    hist[#hist + 1] = d
    run(0.02 * R(0, 6))
    if PARAMS.DA20_AV_BUS_V < 5 and R() < 0.2 then PARAMS.DA20_AV_BUS_V = 13.8 end
    pages[P("MFD_PG")] = true
end
N5, T5, M5 = 0, 0, 0
part(STEPS .. " steps, seed " .. SEED, function() for _ = 1, STEPS do step() end end)
if fails > 0 then print("  last keys: " .. table.concat(hist, " ", math.max(1, #hist - 15))) end
local n = 0
for _ in pairs(pages) do n = n + 1 end
print(string.format("     %d pages seen, an update takes %.2f ms, the longest %.1f ms%s", n, T5 / math.max(N5, 1) * 1000, M5 * 1000, OVER and ", texts that did not fit: " .. OVER or ""))
print(fails == 0 and not OVER and "ALL OK" or "FAILED")
os.exit(fails == 0 and not OVER and 0 or 1)
