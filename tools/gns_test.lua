-- Operates and flies the GNS 430W offline: lua5.1 tools/gns_test.lua <mod folder> <map name> <folder with the theatre's Beacons.lua>
local MOD, MAPNAME, FOLDER = arg[1], arg[2], arg[3]
local here = string.match(arg[0], "^(.*[/\\])") or ""
BENCH = { mod = MOD, map = MAPNAME, ter = FOLDER, birth = "GROUND_COLD" }
dofile(here .. "gns_bench.lua")
local NM, FT = 1852, 0.3048
local fails = 0
local function check(ok, what) print((ok and "  ok   " or "  FAIL ") .. what); if not ok then fails = fails + 1 end return ok end
local function near(a, b, tol) return math.abs(a - b) <= tol end
local function has_msg(s) for _, m in ipairs(MSGS.list) do if string.find(m.s, s, 1, true) then return true end end return false end
local function at(x, z, c, d) return x + math.cos(math.rad(c)) * d, z + math.sin(math.rad(c)) * d end
local dc

print("== cold start: data base pages, self-test, satellites")
local F1 = FIELDS[1]
S.x, S.z, S.v, S.y, S.wow = F1.x, F1.z, 0, 31, true
start(); dc = device_commands
run(1); check(g("GNS_PWR") == 0, "off until its volume knob is turned")
SetCommand(dc.gns_compwr, 0.8); run(3); check(g("GNS_PWR") == 1 and sees("GNS 430W"), "unit name"); check(g("DA20_GPS_POS") == 0, "no position yet")
run(13); check(sees("DATABASE LIST") and sees("OK?"), "data base list waits for ENT"); key("gns_ent"); check(PG.page() == "B3" and sees("Half Left") and near(g("DA20_GPS_XTK_NM"), 0.5, 0.01) and g("DA20_GPS_DTK") == 150, "self-test, the HSI shows the same values")
key("gns_ent"); check(PG.page() == "SAT" and sees("ACQUIRING"), "satellite status page"); check(txt("GNS_AN3") == "INTEG" and has_msg("Searching the sky"), "INTEG and the message")
run(40); check(g("DA20_GPS_POS") == 1 and PG.page() == "MAP", "position after about 40 s, then the map"); check(not has_msg("Searching"), "message gone")
SetCommand(dc.gns_compwr, 0); run(1); check(g("GNS_PWR") == 0 and g("DA20_GPS_POS") == 0, "off")

print("== hot start, nothing moves by itself")
start("AIR_HOT"); S.v, S.wow, S.y = 50, false, 900
run(3); check(PG.page() == "MAP" and g("DA20_GPS_POS") == 1, "runs at once")
local A = DB.apt[1]
S.x, S.z = at(A.x, A.z, 200, 12000); S.h = 20; run(2)
PG.go(2, 1); run(1)
local first = PG.wpt.A
check(first ~= nil and sees(first.name), "airport page: " .. (first and first.name or "-"))
local C = A
for _, a in ipairs(DB.apt) do if DB.dist(a.x, a.z, A.x, A.z) > DB.dist(C.x, C.z, A.x, A.z) then C = a end end
S.x, S.z = at(C.x, C.z, 60, 9000); run(8)
check(PG.wpt.A == first and sees(first.name) and DB.near.A[1] ~= first, "it stays, though " .. DB.near.A[1].name .. " is nearer now")
turn("gns_gps_in", 2); key("gns_crsr"); turn("gns_gps_out", 1); key("gns_ent"); check(near(G.com_sby, first.freqs[1], 0.001), "its tower is loaded, not another one's")
PG.go(1, 1); key("gns_menu"); key("gns_clr"); check(menu("Change Fields"), "Change Fields"); turn("gns_gps_in", 1); choose("GS "); key("gns_crsr"); check(SET.f.dn1 == "GS", "field changed"); check(menu("Restore Defaults") and SET.f.dn1 == "DIS", "Restore Defaults puts it back")

print("== radios")
G.com_act, G.com_sby = 124.0, 122.8
key("gns_comflip"); check(near(G.com_act, 122.8, 1e-6) and near(G.com_sby, 124.0, 1e-6), "flip-flop"); key("gns_comflip", 2.3); check(near(G.com_act, 121.5, 1e-6) and near(G.com_sby, 122.8, 1e-6), "held 2 s: 121.500")
key("gns_knob_push"); check(g("GNS_TUNE_NAV") == 1, "small knob push: VLOC"); turn("gns_knob_out", 1); run(28); check(g("GNS_TUNE_NAV") == 1, "still there after 28 s"); run(4); check(g("GNS_TUNE_NAV") == 0, "back to COM after 30 s")
key("gns_com_push"); run(0.2); check(g("DA20_COM1_NOISE") > 0.5, "squelch off: noise"); key("gns_com_push"); run(0.2); check(g("DA20_COM1_NOISE") == 0, "squelch on again")
key("gns_vloc_push"); run(0.2); check(g("DA20_VLOC_VOL") == 0 and not txt("GNS_NAV_LBL"):find("ID"), "ident off"); key("gns_vloc_push"); run(0.2); check(g("DA20_VLOC_VOL") > 0.5 and txt("GNS_NAV_LBL"):find("ID"), "ident on")
SET.pre[2] = 127.5; key("gns_knob_push", 2.3); turn("gns_knob_in", 1); run(0.2); check(near(G.com_sby, 127.5, 1e-6) and sees("COM PRESET"), "COM preset 2 (" .. G.com_sby .. ")"); key("gns_knob_push"); run(0.2)
SET.com83 = true; G.com_sby = 118.015; turn("gns_knob_in", 1); check(near(G.com_sby, 118.025, 1e-6), "8.33 kHz channels skip .020 (" .. G.com_sby .. ")"); SET.com83 = false

print("== flight plan: typing, editing, catalog")
local B1, B2, V1 = DB.apt[2], DB.apt[3], (DB.vor[1] or DB.ndb[1])
key("gns_fpl"); run(0.5); check(PG.page() == "FPL" and #NAV.legs == 0, "empty plan"); key("gns_crsr")
turn("gns_gps_in", 1); check(spell(A.name), "typing " .. A.name); key("gns_ent"); turn("gns_gps_in", 1); spell(B1.name); key("gns_ent"); turn("gns_gps_in", 1); spell(B2.name); key("gns_ent"); run(0.5)
local function plan() local t = {}; for i, l in ipairs(NAV.legs) do t[i] = l.name end return table.concat(t, " ") end
check(plan() == table.concat({ A.name, B1.name, B2.name }, " "), "three airports: " .. plan()); check(g("DA20_ROUTE_COUNT") == 3 and txt("DA20_ROUTE_1_NAME") == A.name, "the G500 gets them")
turn("gns_gps_out", -20); turn("gns_gps_out", 2); turn("gns_gps_in", 1); if spell(V1.name) then key("gns_ent") end if PG.win then key("gns_ent") end run(0.5)
check(NAV.legs[2] and NAV.legs[2].name == V1.name and #NAV.legs == 4, "inserted before the second: " .. plan())
PG.fi = 3; key("gns_clr"); check(PG.win ~= nil and sees("Remove " .. V1.name .. "?"), "CLR asks"); key("gns_ent"); run(0.3); check(#NAV.legs == 3, "removed: " .. plan())
key("gns_crsr"); check(menu("Copy Flight Plan"), "copy to the catalog"); key("gns_ent"); run(2); check(FILE[1] and FILE[1]:find("^" .. A.name .. ","), "stored: " .. tostring(FILE[1]))
turn("gns_gps_in", 1); run(0.3); check(PG.page() == "CAT" and sees("01  " .. A.name .. " / " .. B2.name), "catalog page"); key("gns_crsr"); key("gns_ent"); run(0.3); check(PG.page() == "FPLS" and sees("FLIGHT PLAN"), "a stored plan opened"); key("gns_clr"); key("gns_crsr")
if PG.cursor then check(menu("Invert & Activate"), "invert and activate") else key("gns_crsr"); check(menu("Invert & Activate"), "invert and activate") end run(0.5); check(plan() == table.concat({ B2.name, B1.name, A.name }, " "), plan())
key("gns_fpl"); check(PG.page() ~= "FPL", "FPL again goes back")

print("== flying it: turns, prompts, no needless messages")
S.x, S.z = at(B2.x, B2.z, 10, 3000); run(0.2); NAV.activate(2); MSGS.list = {}
local w0 = NAV.legs[2]
local d0 = DB.dist(S.x, S.z, w0.x, w0.z)
S.x, S.z = S.x + (w0.x - S.x) * 0.85, S.z + (w0.z - S.z) * 0.85; S.h = NAV.courses(2)
run(1)
local prompt, nowp
fly(3000, function() local p = txt("GNS_PRM"); if g("GNS_PRM_V") == 1 then if p:find("TO.*%d+ S$") or p:find("NEXT DTK") then prompt = prompt or p end if p:find("NOW") then nowp = p end end return NAV.active == 3 end); fly(20, function() if g("GNS_PRM_V") == 1 and txt("GNS_PRM"):find("NOW") then nowp = txt("GNS_PRM") end end)
check(NAV.active == 3, string.format("next leg (%s, active %d%s, to %s %.1f NM ahead, off %.2f)", plan(), NAV.active, NAV.susp and " SUSP" or "", tostring(txt("DA20_GPS_WPT")), (NAV.g.ahead or 0) / NM, (NAV.g.xtk or 0) / NM)); check(prompt ~= nil and nowp ~= nil, "prompts: " .. tostring(prompt) .. " / " .. tostring(nowp)); check(#MSGS.list == 0 or not has_msg("NEXT WAYPOINT"), "no message for an ordinary waypoint")
fly(200); check(math.abs(NAV.g.xtk) < 200, string.format("on the new leg (%.0f m)", NAV.g.xtk))

print("== OBS, direct-to, cancel")
PARAMS.DA20_SEL_CRS = 90; key("gns_obs"); run(0.3); check(txt("GNS_ANN_OBS") == "OBS" and near(g("DA20_GPS_DTK"), 90, 0.1), "OBS: course from the HSI"); key("gns_obs"); run(0.3); check(txt("GNS_ANN_OBS") ~= "OBS" and near(g("DA20_GPS_DTK"), 90, 0.1), "released: sequencing goes on along that course")
key("gns_direct"); check(PG.page() == "DCT", "direct-to page"); turn("gns_gps_in", 1); check(spell(B1.name), "typing"); key("gns_ent"); key("gns_ent"); run(0.5); check(txt("DA20_GPS_WPT") == B1.name and math.abs(NAV.g.xtk) < 100 and PG.page() == "DNAV", "flying direct " .. B1.name); check(NAV.active == 2, "the plan goes on from there")
local far = DB.near.V[1] or DB.near.N[1]
NAV.direct_to(far); run(0.5); check(txt("DA20_GPS_WPT") == far.name and g("DA20_GPS_ACTIVE_IDX") == 0, "a point outside the plan"); key("gns_direct"); check(menu("Cancel Direct-To"), "Cancel Direct-To NAV?"); run(0.3); check(NAV.dct == nil and NAV.active >= 1, "back on the plan, leg " .. NAV.active)
NAV.activate(2); check(menu("x") == false, "(menu closed)")
key("gns_fpl"); menu("Parallel Track"); turn("gns_gps_in", 2); turn("gns_gps_out", 2); key("gns_ent"); run(0.5); check(NAV.ptk == 3, "parallel track 3 NM right"); local x0 = NAV.g.xtk; menu("Cancel Parallel"); run(0.3); check(NAV.ptk == nil and near(NAV.g.xtk - x0, 3 * NM, 400), "cancelled: " .. string.format("%.1f NM", (NAV.g.xtk - x0) / NM)); PG.go(1, 2)

print("== user waypoints")
run(3); key("gns_crsr"); check(MAP.pan ~= nil, "map pointer"); turn("gns_gps_out", 6); turn("gns_gps_in", 3); run(1); key("gns_ent"); if PG.win then choose("Create") end run(0.3)
if PG.page() == "USR" then key("gns_ent") else PG.new_user(MAP.pan and MAP.pan.x or S.x, MAP.pan and MAP.pan.z or S.z); run(0.3); key("gns_ent") end run(2)
check(#DB.usr == 1 and DB.usr[1].name == "0000" and FILE[20] ~= nil, "made from the pointer: " .. tostring(FILE[20])); if MAP.pan then key("gns_crsr") end
PG.go(2, 10); key("gns_crsr"); PG.fi = 1; run(0.2); turn("gns_gps_in", 1); spell("HOME"); key("gns_ent"); run(0.2); turn("gns_gps_in", 1); spell(A.name); key("gns_ent"); if PG.win then key("gns_ent") end run(0.2)
turn("gns_gps_in", 1); turn("gns_gps_out", 1); turn("gns_gps_in", 9); turn("gns_gps_out", 1); key("gns_ent"); run(0.2); turn("gns_gps_out", 0)
turn("gns_gps_out", 0); PG.fi = 4; run(0.2); turn("gns_gps_out", 0); turn("gns_gps_in", 0); PG.fi = 4; turn("gns_gps_in", 1); turn("gns_gps_out", 1); turn("gns_gps_in", 1); key("gns_ent"); run(0.2); PG.fi = 9; run(0.2); key("gns_ent"); run(2)
local H = DB.usr_find("HOME"); check(H ~= nil and near(DB.dist(H.x, H.z, A.x, A.z), 110 * NM, 3 * NM), "from a reference, radial and distance: " .. (H and string.format("%.0f / %.1f NM", (DB.brg(A.x, A.z, H.x, H.z) - DEC) % 360, DB.dist(H.x, H.z, A.x, A.z) / NM) or "-"))
check(DB.find("AVNIU", "HOME")[1] == H, "found by its name")

print("== approaches")
local done_kinds = {}
local function approach(a, p, t, nohold)
    NAV.unload("apr"); NAV.set({}, nil); NAV.dct = nil; MSGS.list = {}; G.cdi_vloc = false
    local r = PRC.approach(p, t, nohold)
    local f = r.legs[1]
    if t.vtf then S.x, S.z = at(p.faf.x, p.faf.z, p.crs + 180, 6 * NM); S.x, S.z = at(S.x, S.z, p.crs + 90, 3 * NM); S.h = (p.crs - 40) % 360
    else S.x, S.z = at(f.x, f.z, 200, 6 * NM); S.h = 20 end
    S.y, S.v = 900, 50
    PG.start_apr(p, t, nohold and true or false); run(0.5)
    local seen, last, minscale, gp, prompts, vl = {}, nil, 9, false, {}, false
    G.nav_act = p.freq or G.nav_act
    local ok = fly(5000, function()
        local l = NAV.leg()
        if l ~= last then seen[#seen + 1] = l.name; last = l end
        minscale = math.min(minscale, NAV.scale)
        if g("DA20_GP_VALID") == 1 then gp = true end
        if G.cdi_vloc then vl = true end
        if g("GNS_PRM_V") == 1 then prompts[(string.gsub(txt("GNS_PRM"), "[%d%s]+S$", ""))] = true end
        if l.sfx == "ma" then S.y = 30 + math.max(60, (NAV.g.dis or 0) * 0.052) end
        return NAV.susp and l.sfx == "ma"
    end)
    local fin = NAV.phase
    if ok then key("gns_obs"); S.y = 300; ok = fly(2500, function() local l = NAV.leg(); if l ~= last then seen[#seen + 1] = l.name; last = l end S.y = S.y + 0.4; return l.t == "HM" and NAV.st.on end); fly(200) end
    return ok, table.concat(seen, " "), minscale, gp, vl, prompts, fin
end
local n, bad = 0, 0
for _, a in ipairs(DB.apt) do
    for _, p in ipairs(PRC.now(a)) do
        for _, t in ipairs(p.trans) do
            local id = p.kind .. (t.vtf and "/VTF" or (string.find(t.name, "^D%d") and "/ARC" or (string.sub(t.name, 1, 2) == "IF" and "/IF" or (string.find(t.name, "^I[LR]") and "/BASE" or "/PT"))))
            if not done_kinds[id] then
                done_kinds[id] = true
                local ok, seen, sc, gp, vl, pr, fin = approach(a, p, t, false)
                local q = p.kind == "ILS" and vl or p.kind == "RNAV" and gp or p.kind ~= "ILS" and p.kind ~= "RNAV"
                check(ok and q and sc < 0.2, string.format("%-9s %s %s %s: %s, scale down to %.2f, %s%s", id, a.name, p.name, t.name, seen, sc, fin, vl and ", CDI to VLOC" or (gp and ", glidepath" or "")))
                n = n + 1
            end
        end
    end
end
check(n >= 6, n .. " kinds of approach and transition flown")
check(txt("GNS_ANN_OBS") == "SUSP", "holding: SUSP")

print("== arrival, departure, full plan")
NAV.unload("apr"); NAV.set({ B1, B2 }, nil); run(0.3)
local dep, arr
for _, a in ipairs(DB.apt) do if #PRC.departures(a) > 0 and not dep then dep = { a, PRC.departures(a)[1] } end if #PRC.arrivals(a) > 0 and not arr then arr = { a, PRC.arrivals(a)[1] } end end
if dep then
    NAV.set({ dep[1], B2 }, nil); check(NAV.load(PRC.departure(dep[2], dep[2].rwys[1], dep[2].trans[1])), "departure " .. dep[2].name .. " from " .. dep[1].name .. ": " .. plan()); check(NAV.legs[1].name == dep[1].name and NAV.legs[2].t == "TF" and NAV.legs[3].t == "FA", "after its airport")
    key("gns_fpl"); run(0.5); check(sees("Departure " .. dep[2].name), "header on the plan page"); key("gns_fpl"); NAV.unload("dep"); check(#NAV.legs == 2, "removed")
end
if arr then NAV.set({ B1, arr[1] }, nil); NAV.load(PRC.arrival(arr[2], arr[2].trans[1], arr[2].rwys[1])); check(NAV.legs[#NAV.legs].name == arr[1].name and #NAV.legs >= 3, "arrival " .. arr[2].name .. ": " .. plan()); NAV.unload("arr") end
NAV.set({}, nil); for i = 1, 40 do NAV.insert(#NAV.wps + 1, i % 2 == 0 and B1 or B2) end check(#NAV.legs == 31 and has_msg("FPL is full"), "31 waypoints at most")

print("== vertical navigation, terrain, timers")
S.x, S.z = at(B1.x, B1.z, 0, 25 * NM); S.h = 180; S.y = 6000 * FT; S.v = 50; run(0.2); NAV.set({ B2, B1 }, nil); NAV.activate(2, NAV.present(), true); G.cdi_vloc = false; MSGS.list = {}; run(1)
VN.alt, VN.above, VN.d, VN.before, VN.k, VN.fpm, VN.msg = 2000, false, 4.0, true, nil, 500, true; run(1)
check(VN.vsr and VN.vsr < 0, string.format("VSR %.0f fpm", VN.vsr or 0)); fly(2000, function() return has_msg("Approaching VNAV") end); check(has_msg("Approaching VNAV profile"), string.format("one minute before the descent, %.1f NM out", NAV.g.dis / NM))
BENCH.ground = function(x, z) return 1700 end; S.y = 1700 + 110; NAV.set({}, nil); S.x, S.z = at(B1.x, B1.z, 0, 60 * NM); S.h = 0; run(3); check(TER.alert == "AHEAD" and sees("TERRAIN AHEAD") and txt("GNS_AN1") == "TERRAIN", "TERRAIN AHEAD window (" .. tostring(TER.alert) .. ", " .. tostring(TER.agl) .. " ft, " .. PG.page() .. ")"); key("gns_ent"); run(0.3); check(PG.page() == "TERR" and not sees("TERRAIN AHEAD"), "ENT: terrain page"); run(3); local red = false; for r = 1, GNS_RROWS do if txt("GNS_R" .. r .. "_2"):find("#") then red = true end end check(red, "ground 100 to 1000 ft below in yellow")
check(menu("Inhibit"), "inhibit"); run(2); check(TER.alert == nil and txt("GNS_AN1") == "TER INHB", "TER INHB"); menu("Enable"); BENCH.ground = nil; run(3)
PG.go(3, 2); PG.sub_page("TIMR"); key("gns_crsr"); PG.fi = 3; run(0.2); key("gns_ent"); run(5); check(sees("00:00:05") or sees("00:00:04") or sees("00:00:06"), "timer runs " .. PG.page() .. screen()); key("gns_clr"); PG.go(1, 1)

print("== next flight: the memory is still there")
SET.cdi = 1.0; SAVE("u"); run(3)
start("AIR_HOT"); run(3); check(#PLANS.numbers() == 1 and DB.usr_find("HOME") ~= nil and SET.cdi == 1.0, "plan, user waypoints and settings are back")
print(fails == 0 and "ALL OK" or (fails .. " FAILED")); os.exit(fails == 0 and 0 or 1)
