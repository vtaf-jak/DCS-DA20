-- GNS 430W: settings and what is kept of them, AUX pages (flight planning, utility, setup) and the start-up pages.
-- (the file is not called aux.lua: Windows cannot store a file of that name)
local NM, FT = 1852.0, 0.3048
local floor, abs, max, min, rad, deg = math.floor, math.abs, math.max, math.min, math.rad, math.deg
local brg, dist = DB.brg, DB.dist
local F, Q, ROW, LB = PG.F, PG.Q, PG.ROW, PG.LB
local T = 149

-- ------------------------------------------------------------------ settings
SET = { sbas = true, ils_auto = true, cdi = 0, arr_on = false, arr_nm = 1, abuf = 200, hdg = 1, uvar = 0, dist = 1, alt = 1, pres = 1, temp = 1, fuel = 1, posf = 1, tfmt = 2, toff = G.zone, bl_auto = true, bl = 80,
        con_auto = true, con = 80, surf = 1, minlen = 0, com83 = false, poscat = 1, mfields = true, vmsg = false, inh = false, fsort = 1, csort = 1, cap = 24.0, ff = 5.5, odo = 0, dep_m = 2, trip_m = 2,
        f = {}, alm = { C = false, D = false }, pre = {} }
local SET = SET
local DEF = { dn1 = "DIS", dn2 = "DTK", dn3 = "BRG", dn4 = "GS", dn5 = "TRK", dn6 = "ETE", mf1 = "WPT", mf2 = "DTK", mf3 = "DIS", mf4 = "GS", ps1 = "TRK", ps2 = "GS", ps3 = "GSL", fp1 = "DTK", fp2 = "DIS",
              fu1 = "REQ", fu2 = "LFOB", fu3 = "LRES", fu4 = "EFF", fu5 = "RNG", fu6 = "ENDUR" }
for k, v in pairs(DEF) do SET.f[k] = v end
SET.map = MAP.defaults()
function SET.defaults(g) for k, v in pairs(DEF) do if string.sub(k, 1, 2) == g then SET.f[k] = v end end SAVE("f") end
local GEN = { "sbas", "ils_auto", "cdi", "arr_on", "arr_nm", "abuf", "hdg", "uvar", "dist", "alt", "pres", "temp", "fuel", "posf", "tfmt", "toff", "bl_auto", "bl", "con_auto", "con", "surf", "minlen", "com83", "poscat", "mfields", "vmsg", "inh",
              "fsort", "csort", "cap", "ff", "odo", "dep_m", "trip_m" }
local function out(t, keys)
    local s = {}
    for _, k in ipairs(keys) do local v = t[k]; if v ~= nil then s[#s + 1] = k .. "=" .. (v == true and "1" or (v == false and "0" or tostring(v))) end end
    return table.concat(s, ";")
end
local function into(t, s)
    for k, v in string.gmatch(s or "", "([%w_]+)=([^;]*)") do
        if type(t[k]) == "boolean" then t[k] = v == "1" elseif type(t[k]) == "number" then t[k] = tonumber(v) or t[k] elseif type(t[k]) == "string" then t[k] = v end
    end
end
local function sorted(t) local k = {}; for n in pairs(t) do k[#k + 1] = n end table.sort(k) return k end
CHK, SCH = {}, {}                                      -- checklists { name, {text, done}, ... } and reminders { s, ty 1 event 2 once 3 periodic, at, iv, t0 }
local function chk_text(c) local t = { c.name }; for i, q in ipairs(c) do t[i + 1] = q[1] end return table.concat(t, ";") end
function SAVE(what)
    if what == "u" then STORE.put(40, out(SET, GEN) .. ";almC=" .. (SET.alm.C and 1 or 0) .. ";almD=" .. (SET.alm.D and 1 or 0))
    elseif what == "f" then STORE.put(41, out(SET.f, sorted(SET.f)))
    elseif what == "m" then STORE.put(42, out(SET.map, sorted(SET.map)))
    elseif what == "p" then local t = {}; for i = 1, 15 do t[i] = SET.pre[i] and string.format("%.3f", SET.pre[i]) or "-" end STORE.put(43, table.concat(t, ";"))
    elseif what == "s" then local t = {}; for i, q in ipairs(SCH) do t[i] = string.format("%s,%d,%d", (string.gsub(q.s, "[,;|]", " ")), q.ty, floor(q.iv or 0)) end STORE.put(44, #t > 0 and table.concat(t, ";") or nil)
    elseif what == "c" then for i = 1, 9 do STORE.put(45 + i, CHK[i] and chk_text(CHK[i]) or (i == 1 and "*") or nil) end end
end
-- lists the owner of the aeroplane has put in, after the checklists of the flight manual; 16 letters in a line
local OWN = { { "BEFORE START", "PREFLIGHT DONE", "FUEL QTY CHECK", "CANOPY LOCKED", "BRAKES SET", "BATTERY ON", "FUEL PUMP ON" },
    { "BEFORE TAKEOFF", "RUN UP 1700 RPM", "MAGNETOS CHECK", "FUEL PUMP ON", "FLAPS T/O", "TRIM T/O", "FLT CONTROLS OK", "TRANSPONDER ALT" },
    { "BEFORE LANDING", "FUEL PUMP ON", "MIXTURE RICH", "FLAPS AS REQD", "LANDING LT ON", "SPEED 55 KIAS" },
    { "SHUTDOWN", "AVIONICS OFF", "ELEC OFF", "MIXTURE CUTOFF", "IGNITION OFF", "BATTERY OFF" } }
for i, c in ipairs(OWN) do local l = { name = c[1] }; for k = 2, #c do l[k - 1] = { c[k], false } end CHK[i] = l end
function SET.load()
    local s = STORE.t[40]
    if s then into(SET, s); SET.alm.C = string.find(s, "almC=1", 1, true) ~= nil; SET.alm.D = string.find(s, "almD=1", 1, true) ~= nil end
    into(SET.f, STORE.t[41]); into(SET.map, STORE.t[42])
    if STORE.t[43] then local i = 0; for v in string.gmatch(STORE.t[43], "[^;]+") do i = i + 1; SET.pre[i] = tonumber(v) end end
    if STORE.t[44] then for a, ty, iv in string.gmatch(STORE.t[44], "([^,;]+),(%d),(%d+)") do SCH[#SCH + 1] = { s = a, ty = tonumber(ty), iv = tonumber(iv), t0 = G.t } end end
    if STORE.t[46] then
        for i = #CHK, 1, -1 do CHK[i] = nil end
        for n = 46, 54 do
            local v = STORE.t[n]
            if v and v ~= "*" then local l = {}; for q in string.gmatch(v, "[^;]+") do if not l.name then l.name = q else l[#l + 1] = { q, false } end end CHK[#CHK + 1] = l end
        end
    end
    MAP.fields, VN.msg, TER.inh = SET.mfields, SET.vmsg, SET.inh
    G.units()
end
function SET.apt_ok(a)
    if (a.len or 0) / FT < SET.minlen then return false end
    if SET.surf == 1 then return true end
    local s = a.rwys[1] and a.rwys[1].surf
    local soft = s == "TURF" or s == "DIRT" or s == "GRAVEL"
    return SET.surf == 3 or (SET.surf == 2 and not soft)
end

-- ------------------------------------------------------------------ list pages
local YL = { 25, 44, 62.5, 81, 100.5 }
local function list_page(id, title, items)
    PG.def[id] = { lay = "LIST", draw = function()
        D.S(T, 6, title, "W", "c")
        PG.list(id, #items, 5, 1, function(i, k) local q = items[i]; ROW(YL[k], q[1], { ent = function() if q[2] then PG.sub_page(q[2]) end end }, not q[2], 61, #items > 5 and 233 or 237) end)
    end }
end
list_page("PLAN", "FLIGHT PLANNING", { { "Fuel Planning", "FUEL" }, { "Trip Planning", "TRIP" }, { "Density Alt / TAS / Winds", "DENS" }, { "Crossfill" }, { "Scheduler", "SCHD" } })
list_page("UTIL", "UTILITY", { { "Checklists", "CKLS" }, { "Flight Timers", "TIMR" }, { "Trip Statistics", "STAT" }, { "RAIM Prediction", "RAIM" }, { "Sunrise / Sunset", "SUNR" }, { "Software Versions", "SWV" },
    { "Database Versions", "DBV" }, { "Terrain Database Versions", "TDV" } })
list_page("SET1", "SETUP 1", { { "Airspace Alarms", "ASPA" }, { "CDI / Alarms", "CDIA" }, { "Units / Mag Var", "UNIT" }, { "Position / Map Datum", "PDAT" }, { "Date / Time", "DTIM" } })
list_page("SET2", "SETUP 2", { { "Display", "DISP" }, { "Nearest Airport Criteria", "NAPC" }, { "SBAS Selection", "SBAS" }, { "COM Configuration", "COMC" } })
local function digits(tmpl, cls, done) return function() return { tmpl = tmpl, cls = cls, done = function(s) done(tonumber(s) or s); PG.next_field() end } end end

-- ------------------------------------------------------------------ fuel and trip planning: both work on the same leg and ground speed
local TP = { mode = 1, plan = 0, leg = 0 }
local function tp_list() if TP.plan == 0 then return NAV.legs end return PLANS.t[TP.plan] or {} end
local function tp_points()                             -- from, to, metres
    if TP.mode == 2 then
        local a, b = TP.a or { name = "P.POS", x = G.x, z = G.z }, TP.b
        return a, b, b and dist(a.x, a.z, b.x, b.z) or nil
    end
    local l = tp_list()
    if #l < 2 then return nil, nil, nil end
    TP.leg = clamp(TP.leg, 0, #l - 1)
    local function len(i) if TP.plan == 0 then return NAV.length(i) end return dist(l[i - 1].x, l[i - 1].z, l[i].x, l[i].z) end
    if TP.leg == 0 then local s = 0; for i = 2, #l do s = s + len(i) end return l[1], l[#l], s end
    return l[TP.leg], l[TP.leg + 1], len(TP.leg + 1)
end
local function tp_gs() return TP.gs or (G.gs > 5 and G.gs / 0.514444 or 0) end
local function tp_head()
    D.S(62, 14, TP.mode == 1 and "FPL LEG" or "POINT TO POINT", "C")
    local a, b, d = tp_points()
    if TP.mode == 1 then
        F("L", 64, 29, string.format("%02d", TP.plan), nil, { spin = function(s) TP.plan = clamp(TP.plan + s, 0, 19); TP.leg = 0 end })
        F("L", 84, 29, TP.leg == 0 and "Cum" or string.format("%02d", TP.leg), nil, { spin = function(s) TP.leg = clamp(TP.leg + s, 0, max(0, #tp_list() - 1)) end })
        D.L(178, 29, a and a.name or "_____", "G", "r"); D.sym(188, 29, "i", "G"); D.L(196, 29, b and b.name or "_____", "G")
    else
        F("L", 178, 29, a and a.name or "P.POS", "r", { id = { set = "AVNIU", done = function(w) TP.a = w; PG.next_field() end }, clr = function() TP.a = nil end })
        D.sym(188, 29, "i", "G")
        F("L", 196, 29, b and b.name or "_____", nil, { id = { set = "AVNIU", done = function(w) TP.b = w; PG.next_field() end } })
    end
    return a, b, d
end
local function tp_menu(g) return { { TP.mode == 1 and "Point To Point?" or "Flight Plan?", function() TP.mode = 3 - TP.mode; PG.fi = 1 end }, { "Change Fields?", PG.change, g == nil }, { "Restore Defaults?", function() if g then SET.defaults(g) end TP.gs, TP.fob, TP.dep = nil, nil, nil end } } end
local fu = {}
PG.TYPES.EFF, PG.TYPES.ENDUR, PG.TYPES.LFOB, PG.TYPES.LRES, PG.TYPES.REQ, PG.TYPES.RNG = "Efficiency", "Endurance", "Landing FOB", "Landing Reserve", "Fuel Required", "Range"
local FUT = { "EFF", "ENDUR", "LFOB", "LRES", "REQ", "RNG" }
local function gal(v) return G.fuel_txt(v) end
PG.def.FUEL = { lay = "FUEL", menu = function() return tp_menu("fu") end,
    draw = function()
        local _, _, d = tp_head()
        local gs = tp_gs()
        F("L", 101, 45, gal(G.fob), "r", { num = digits(string.format("%05.1f", G.fob), "ddd d", function(v) G.fob = v end) })
        F("L", 162, 45, gal(SET.ff), "r", { num = digits(string.format("%05.1f", SET.ff), "ddd d", function(v) SET.ff = v; SAVE("u") end) })
        F("L", 231, 45, string.format("%d{kt}", floor(gs + 0.5)), "r", { num = digits(string.format("%03d", floor(gs + 0.5)), "ddd", function(v) TP.gs = v > 0 and v or nil end) })
        local ff = SET.ff
        local ete = d and gs > 0 and d / NM / gs or 0
        local req = ete * ff
        fu.REQ, fu.LFOB, fu.LRES = gal(req), gal(G.fob - req), G.hm_txt(ff > 0 and max(0, (G.fob - req) / ff) * 3600 or 0)
        fu.EFF, fu.RNG, fu.ENDUR = string.format("%.1f", ff > 0 and gs / ff or 0), G.dis_txt(ff > 0 and G.fob / ff * gs * NM or 0), G.hm_txt(ff > 0 and G.fob / ff * 3600 or 0)
        for i = 1, 6 do
            local k = (i - 1) % 3 + 1
            LB(({ 86, 146, 212 })[k], i <= 3 and 70 or 113, "fu" .. i, FUT)
            D.L(({ 101, 162, 231 })[k], i <= 3 and 84.5 or 100.5, fu[SET.f["fu" .. i]] or "", "G", "r")
        end
    end }
PG.def.TRIP = { lay = "TRIP", menu = function() return tp_menu(nil) end,
    draw = function()
        local a, b, d = tp_head()
        local gs = tp_gs()
        local dep = TP.dep or G.tod
        F("L", 101, 45, G.clock_txt(dep), "r", { num = digits(string.gsub(G.clock_txt(dep, false, true), " ", "0") .. "", "td ad", function(s) local h, m = string.match(tostring(s), "(%d+):(%d+)"); if h then TP.dep = G.from_clock(tonumber(h) * 3600 + tonumber(m) * 60) end end) })
        F("L", 231, 45, string.format("%d{kt}", floor(gs + 0.5)), "r", { num = digits(string.format("%03d", floor(gs + 0.5)), "ddd", function(v) TP.gs = v > 0 and v or nil end) })
        local ete = d and gs > 0 and d / (gs * 0.514444) or nil
        D.L(101, 84.5, a and b and dist(a.x, a.z, b.x, b.z) > 100 and G.brg_txt(brg(a.x, a.z, b.x, b.z)) or "___{dm}", "G", "r"); D.L(162, 84.5, G.dis_txt(d), "G", "r"); D.L(231, 84.5, G.hm_txt(ete), "G", "r")
        local h
        if a and b then h = 0; for i = 0, 5 do local m = TER.msa(a.x + (b.x - a.x) * i / 5, a.z + (b.z - a.z) * i / 5); if not m then h = nil break end h = max(h, m) end end
        D.L(101, 100.5, h and G.alt_txt(h) or "____{ft}", "G", "r"); D.L(231, 100.5, ete and G.clock_txt(dep + ete) or "__:__", "G", "r")
    end }

-- ------------------------------------------------------------------ density altitude, true airspeed, wind: filled in by the air data computer, or by hand
local DA = {}
PG.def.DENS = { lay = "DENS", menu = function() return { { "Restore Defaults?", function() DA = {} end } } end,
    draw = function()
        local alt, cas, baro = DA.alt or pget("DA20_ALT_FT"), DA.cas or pget("DA20_IAS_KT"), DA.baro or max(27, pget("DA20_BARO_INHG", 29.92))
        local tat, hdg = DA.tat or pget("DA20_OAT_C"), DA.hdg or (G.hdg - G.dec) % 360
        F("L", 104, 30, string.format("%d{ft}", floor(alt / 10 + 0.5) * 10), "r", { num = digits(string.format("%05d", clamp(floor(alt / 10 + 0.5) * 10, 0, 99990)), "ddddd", function(v) DA.alt = v end) })
        F("L", 165, 30, string.format("%d{kt}", floor(cas + 0.5)), "r", { num = digits(string.format("%03d", floor(cas + 0.5)), "ddd", function(v) DA.cas = v end) })
        F("L", 234, 30, G.baro_txt(baro), "r", { num = digits(string.format("%05.2f", baro), "dd dd", function(v) DA.baro = clamp(v, 25, 33) end) })
        F("L", 104, 46, G.temp_txt(tat), "r", { num = digits(string.format("%s%02d", tat < 0 and "-" or "+", floor(abs(tat) + 0.5)), "sdd", function(v) DA.tat = v end) })
        F("L", 165, 46, G.brg_txt((hdg + G.dec) % 360), "r", { num = digits(string.format("%03d", floor(hdg + 0.5) % 360), "cdd", function(v) DA.hdg = v end) })
        local pa = alt + (29.92 - baro) * 1000
        local isa = 15 - 1.98 * pa / 1000
        local da = pa + 118.8 * (tat - isa)
        local sig = (1 - 6.8756e-6 * da) ^ 4.2559
        local tas = cas / math.sqrt(max(0.2, sig))
        D.L(104, 85.4, string.format("%+d{ft}", floor(da / 10 + 0.5) * 10), "G", "r"); D.L(165, 85.4, string.format("%d{kt}", floor(tas + 0.5)), "G", "r")
        -- wind: ground track and speed less heading and airspeed
        local gs, h, t = G.gs / 0.514444, rad(hdg + G.dec), rad(G.trk)
        local wn, we = gs * math.cos(t) - tas * math.cos(h), gs * math.sin(t) - tas * math.sin(h)
        local w = math.sqrt(wn * wn + we * we)
        local ok = cas > 25 and gs > 15
        local from = (deg(math.atan2(we, wn)) + 180) % 360
        D.L(104, 101, ok and G.brg_txt(from) or "___{dm}", "G", "r"); D.L(110, 101, "at", "G"); D.L(165, 101, ok and string.format("%d{kt}", floor(w + 0.5)) or "___{kt}", "G", "r")
        local head = w * math.cos(rad(from) - h)
        D.L(234, 101, ok and string.format("%d{kt}", floor(abs(head) + 0.5)) or "___{kt}", "G", "r"); D.S(234, 114, head < 0 and ok and "TAIL WIND" or "HEAD WIND", "C", "r")
    end }

-- ------------------------------------------------------------------ scheduler: nine reminders
local STY = { "Event", "One Time", "Periodic" }
local LET = { "", " " }
for c in string.gmatch("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-/.", ".") do LET[#LET + 1] = c end
PG.def.SCHD = { lay = "SCHD",
    draw = function()
        local n = min(9, #SCH + 1)
        PG.list("SCHD", n, 2, 3, function(i, k)
            local q = SCH[i]
            local y0 = k == 1 and 0 or 51
            F("L", 65, 22.5 + y0, q and q.s or string.rep("_", 20), nil, { id = { free = true, set = "", max = 20, chars = LET, done = function(s) if q then q.s = s else SCH[i] = { s = s, ty = 2, iv = 600, t0 = G.t } end SAVE("s"); PG.next_field() end },
                clr = function() if q then table.remove(SCH, i); SAVE("s") end end })
            local ty = q and q.ty or 2
            D.S(74, 36.5 + y0, "TYPE", "C"); D.S(ty == 1 and 150 or 158, 36.5 + y0, ty == 1 and "DATE" or "TIME", "C", "c"); D.S(208, 36.5 + y0, ty == 1 and "TIME" or "REMAINING", "C", "c")
            F("L", 65, 51 + y0, STY[ty], nil, { spin = function() if q then PG.pick("TYPE", STY, ty, function(v) q.ty = v; q.t0 = G.t; if v == 1 then q.at = G.tod + 3600 end SAVE("s"); PG.next_field() end) end end })
            if ty == 1 then
                D.L(158, 51 + y0, G.date_txt(q and q.at or G.tod), "G", "c")
                local v = q and G.clock_txt(q.at or G.tod) or "__:__"
                F("L", 232, 51 + y0, v, "r", { num = q and digits(G.clock_txt(q.at or G.tod, false, true), "td ad", function(s) local h, m = string.match(tostring(s), "(%d+):(%d+)"); q.at = G.from_clock(tonumber(h) * 3600 + tonumber(m) * 60); if q.at < G.tod then q.at = q.at + 86400 end q.said = nil; SAVE("s") end) or function() return nil end })
            else
                local iv = q and q.iv or 0
                F("L", 174, 51 + y0, q and string.format("%03d:%02d", floor(iv / 3600), floor(iv / 60) % 60) or "___:__", "r", { num = q and digits(string.format("%03d:%02d", floor(iv / 3600), floor(iv / 60) % 60), "ddd ad", function(s)
                    local h, m = string.match(tostring(s), "(%d+):(%d+)"); q.iv = tonumber(h) * 3600 + tonumber(m) * 60; q.t0, q.said = G.t, nil; SAVE("s") end) or function() return nil end })
                local r = q and max(0, iv - (G.t - q.t0)) or nil
                D.L(233, 51 + y0, r and string.format("%02d:%02d:%02d", floor(r / 3600), floor(r / 60) % 60, floor(r) % 60) or "__:__:__", "G", "r")
            end
        end)
    end }
function SCH_STEP()
    for _, q in ipairs(SCH) do
        if q.ty == 1 then if q.at and not q.said and G.tod >= q.at then q.said = true; MSG("Scheduler message -- " .. q.s) end
        elseif (q.iv or 0) > 0 and not q.said and G.t - q.t0 >= q.iv then
            MSG("Scheduler message -- " .. q.s)
            if q.ty == 3 then q.t0 = G.t else q.said = true end
        end
    end
end

-- ------------------------------------------------------------------ checklists
local function chk_order() local t = {}; for i in ipairs(CHK) do t[i] = i end; if SET.csort == 2 then table.sort(t, function(a, b) return CHK[a].name < CHK[b].name end) end return t end
local function chk_new() if #CHK < 9 then CHK[#CHK + 1] = { name = "CHECKLIST " .. (#CHK + 1) }; SAVE("c"); PG.ck = #CHK; PG.sub_page("CKL"); PG.cursor, PG.fi = true, 1 end end
PG.def.CKLS = { lay = "CKLS",
    draw = function()
        D.L(121, 21, string.format("%d", #CHK), "G", "r"); D.L(205, 21, string.format("%d", 9 - #CHK), "G", "r")
        local o = chk_order()
        PG.list("CKLS", min(9, #CHK + 1), 4, 1, function(i, k)
            local c = CHK[o[i] or 0]
            F("L", 70, ({ 43.6, 63.7, 83, 104.5 })[k], c and c.name or string.rep("_", 16), nil, { ent = function() if c then PG.ck = o[i]; PG.sub_page("CKL"); PG.cursor, PG.fi = true, 2 else chk_new() end end,
                id = { free = true, set = "", max = 16, chars = LET, done = function(s) if c then c.name = s elseif #CHK < 9 then CHK[#CHK + 1] = { name = s } end SAVE("c") end },
                clr = function() if c then PG.ask("DELETE CHECKLIST", c.name .. "?", function() table.remove(CHK, o[i]); SAVE("c") end) end end })
        end)
    end,
    menu = function()
        local o = chk_order()
        local c = PG.cursor and CHK[o[PG.fi] or 0]
        return { { "Create New Checklist?", chk_new, #CHK >= 9 }, { "Copy Checklist?", function() local n = { name = c.name }; for i, q in ipairs(c) do n[i] = { q[1], false } end CHK[#CHK + 1] = n; SAVE("c") end, not c or #CHK >= 9 },
            { "Delete Checklist?", function() PG.ask("DELETE CHECKLIST", c.name .. "?", function() table.remove(CHK, o[PG.fi]); SAVE("c") end) end, not c },
            { "Delete All Checklists?", function() PG.ask("DELETE ALL", "Delete all checklists?", function() for i = #CHK, 1, -1 do CHK[i] = nil end SAVE("c") end) end, #CHK == 0 },
            { SET.csort == 2 and "Sort List By Entry?" or "Sort List By Name?", function() SET.csort = 3 - SET.csort; SAVE("u") end } }
    end }
PG.def.CKL = { lay = "CKL", fi = 2,
    draw = function()
        local c = CHK[PG.ck or 1]
        if not c then return end
        F("L", 68, 22.5, c.name, nil, { id = { free = true, set = "", max = 16, chars = LET, done = function(s) c.name = s; SAVE("c"); PG.fi = 2 end } })
        PG.list("CKL", min(30, #c + 1), 4, 1, function(i, k)
            local q, y = c[i], ({ 44, 63, 82.6, 102 })[k]
            if q then D.sym(69, y, "s", "C"); if q[2] then D.sym(70, y - 1, "t", "M") end end
            F("L", 78, y, q and q[1] or string.rep("_", 16), nil, { ent = function() if q then q[2] = true; PG.fi = min(PG.fi + 1, #c + 1) end end,
                id = { free = true, set = "", max = 16, chars = LET, done = function(s) if q then q[1] = s else c[i] = { s, false } end SAVE("c"); PG.next_field() end },
                clr = function() if q then if q[2] then q[2] = false else PG.ask("DELETE ITEM", q[1] .. "?", function() table.remove(c, i); SAVE("c") end) end end end })
        end)
    end,
    menu = function()
        local c = CHK[PG.ck or 1] or {}
        local i = PG.cursor and PG.fi - 1 or 0
        return { { "Uncheck All Items?", function() for _, q in ipairs(c) do q[2] = false end PG.fi = 2 end }, { "Insert Item?", function() table.insert(c, max(1, i), { "NEW ITEM", false }); SAVE("c") end, #c >= 30 or i < 1 },
            { "Delete Item?", function() table.remove(c, i); SAVE("c") end, not c[i] }, { "Delete All Items?", function() for k = #c, 1, -1 do c[k] = nil end SAVE("c") end, #c == 0 } }
    end }

-- ------------------------------------------------------------------ timers, trip statistics
local TM = { gen = 0, up = true, run = false, set = 0 }
TIM = { dep = nil, pwr = nil, trip = 0, odo = 0, tmax = 0, tsum = 0, tt = 0 }
local TIM = TIM
function TIMERS(dt)
    if TM.run then
        TM.gen = TM.up and TM.gen + dt or TM.gen - dt
        if not TM.up and TM.gen <= 0 and not TM.exp then TM.exp = true; MSG("Timer has expired") end
    end
    if not TIM.pwr then TIM.pwr = G.tod end
    local air = G.pos and G.gs > 30 * 0.514444
    if air and not TIM.dep then TIM.dep = G.tod end
    if (SET.trip_m == 1) or air then TIM.trip = TIM.trip + dt end
    if G.pos and G.gs > 1.5 then TIM.odo = TIM.odo + G.gs * dt; TIM.tsum = TIM.tsum + G.gs * dt; TIM.tt = TIM.tt + dt; if G.gs > TIM.tmax then TIM.tmax = G.gs end; TIM.od = (TIM.od or 0) + G.gs * dt end
    if (TIM.od or 0) > 18520 then SET.odo = SET.odo + TIM.od / NM; TIM.od = 0; SET.odo = floor(SET.odo * 10 + 0.5) / 10; SAVE("u") end
    if G.fob > 0 and pget("DA20_ENG_RUN") > 0.5 then G.fob = max(0, G.fob - SET.ff * dt / 3600) end
end
local function hms(s) s = floor(abs(s)); return string.format("%02d:%02d:%02d", floor(s / 3600), floor(s / 60) % 60, s % 60) end
local MODES = { "Pwr-on", "In air" }
PG.def.TIMR = { lay = "TIMR",
    draw = function()
        F("L", 64, 35, (not TM.up and TM.gen < 0 and "-" or "") .. hms(TM.gen), nil, { num = digits(hms(TM.gen), "dd ad ad", function(s) local h, m, q = string.match(tostring(s), "(%d+):(%d+):(%d+)"); TM.gen = h * 3600 + m * 60 + q; TM.exp = nil end) })
        F("L", 132, 35, TM.up and "Up" or "Down", nil, { spin = function() PG.pick("COUNT", { "Down", "Up" }, TM.up and 2 or 1, function(i) TM.up = i == 2 end) end })
        Q(232, 35, TM.run and "Stop?" or "Start?", "r", { ent = function() TM.run = not TM.run end, clr = function() TM.run = false; TM.gen, TM.exp = 0, nil end })
        local dep = SET.dep_m == 1 and TIM.pwr or TIM.dep
        D.L(64, 69, dep and G.clock_txt(dep) or "__:__", "G")
        F("L", 128, 69, MODES[SET.dep_m], nil, { spin = function() PG.pick("RESET MODE", MODES, SET.dep_m, function(i) SET.dep_m = i; SAVE("u") end) end })
        Q(232, 69, "Reset?", "r", { ent = function() TIM.dep = nil; TIM.pwr = G.tod end })
        D.L(64, 105, hms(TIM.trip), "G")
        F("L", 128, 105, MODES[SET.trip_m], nil, { spin = function() PG.pick("RESET MODE", MODES, SET.trip_m, function(i) SET.trip_m = i; SAVE("u") end) end })
        Q(232, 105, "Reset?", "r", { ent = function() TIM.trip = 0 end })
    end,
    menu = function() return { { "Reset Generic Timer?", function() TM.gen, TM.run, TM.exp = 0, false, nil end }, { "Reset Departure Time?", function() TIM.dep = nil; TIM.pwr = G.tod end }, { "Reset Total Trip Time?", function() TIM.trip = 0 end } } end }
PG.def.STAT = { lay = "STAT", fields = false,
    draw = function()
        D.L(140, 35, G.dis_txt(TIM.odo), "G", "r"); D.L(232, 35, G.dis_txt(SET.odo * NM + (TIM.od or 0)), "G", "r")
        D.L(140, 76, G.spd_txt(TIM.tt > 0 and TIM.tsum / TIM.tt or 0), "G", "r"); D.L(232, 76, G.spd_txt(TIM.tmax), "G", "r")
    end,
    menu = function()
        local function trip() TIM.odo, TIM.tsum, TIM.tt = 0, 0, 0 end
        return { { "Reset Trip?", trip }, { "Reset Max Speed?", function() TIM.tmax = 0 end }, { "Reset Odometer?", function() SET.odo, TIM.od = 0, 0; SAVE("u") end }, { "Reset All?", function() trip(); TIM.tmax, SET.odo, TIM.od = 0, 0, 0; SAVE("u") end } }
    end }

-- ------------------------------------------------------------------ RAIM prediction, sunrise and sunset
local RA = {}
local function default_wpt() return (NAV.wps[#NAV.wps] and (NAV.wps[#NAV.wps].src or NAV.wps[#NAV.wps])) or DB.near.A[1] end
local MON = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" }
PG.def.RAIM = { lay = "RAIM",
    draw = function()
        local w = RA.w or default_wpt()
        F("L", 97, 32, w and w.name or "_____", "c", { id = { set = "AVNIU", done = function(q) RA.w, RA.s = q, nil; PG.next_field() end } })
        F("L", 192, 32, G.date_txt(G.tod + (RA.day or 0) * 86400), "c", { spin = function(s) RA.day, RA.s = clamp((RA.day or 0) + s, 0, 60), nil end })
        F("L", 97, 64, G.clock_txt(RA.t or G.tod), "c", { num = digits(G.clock_txt(RA.t or G.tod, false, true), "td ad", function(s) local h, m = string.match(tostring(s), "(%d+):(%d+)"); RA.t, RA.s = G.from_clock(h * 3600 + m * 60), nil end) })
        Q(237, 64, "Compute RAIM?", "r", { ent = function() RA.s = G.t end })
        D.L(150, 98, RA.s and (G.t - RA.s < 4 and "Computing Availability" or "RAIM Available") or "", "G", "c")
    end }
local SU = {}
-- sun times at a place: seconds of the clock DCS shows, nil when it stays up or down
local function sun(la, lo, n, rise)
    local t = n + ((rise and 6 or 18) - lo / 15) / 24
    local M = 0.9856 * t - 3.289
    local L = (M + 1.916 * math.sin(rad(M)) + 0.020 * math.sin(rad(2 * M)) + 282.634) % 360
    local ra = deg(math.atan(0.91764 * math.tan(rad(L)))) % 360
    ra = (ra + floor(L / 90) * 90 - floor(ra / 90) * 90) / 15
    local sd = 0.39782 * math.sin(rad(L))
    local cd = math.cos(math.asin(sd))
    local ch = (math.cos(rad(90.833)) - sd * math.sin(rad(la))) / (cd * math.cos(rad(la)))
    if abs(ch) > 1 then return nil end
    local h = (rise and 360 - deg(math.acos(ch)) or deg(math.acos(ch))) / 15
    return ((h + ra - 0.06571 * t - 6.622 - lo / 15) % 24 + G.zone) % 24 * 3600
end
PG.def.SUNR = { lay = "SUNR",
    draw = function()
        local w = SU.w or default_wpt() or { name = "P.POS", x = G.x, z = G.z }
        F("L", 97, 32, w.name, "c", { id = { set = "AVNIU", done = function(q) SU.w = q; PG.next_field() end } })
        F("L", 192, 32, G.date_txt(G.tod + (SU.day or 0) * 86400), "c", { spin = function(s) SU.day = (SU.day or 0) + s end })
        local la, lo = GEO.ll(w.x, w.z)
        local n = G.yday(G.tod + (SU.day or 0) * 86400)
        D.L(97, 70, la and G.clock_txt(sun(la, lo, n, true)) or "__:__", "G", "c"); D.L(192, 70, la and G.clock_txt(sun(la, lo, n, false)) or "__:__", "G", "c")
    end }
local function info(title, lines)
    return { lay = "LIST", fields = false, draw = function() D.S(T, 6, title, "W", "c"); for i, l in ipairs(lines()) do D[l[3] or "L"](66, 24 + (i - 1) * 13.5, l[1], l[2] or "G") end end }
end
PG.def.SWV = info("SOFTWARE VERSIONS", function() return { { "MAIN      VERSION 5.40" }, { "GPS       VERSION 5.0" }, { "COM       VERSION 7.00" }, { "VLOC      VERSION 5.03" }, { "G/S       VERSION 4.00" }, { "BOOT BLK  VERSION 3.00" } } end)
PG.def.DBV = info("DATABASE VERSIONS", function() return { { "Land Database" }, { GEO.has and "COAST ROADS CITIES" or "NOT AVAILABLE", "C", "S" }, { "Aviation Database" }, { (GEO.map or "WORLD"):upper() .. string.format("  %d APT  %d NAVAID", #DB.apt, #DB.vor + #DB.ndb), "C", "S" }, { string.format("%d INT  %d ARTCC", #DB.int, #DB.ctr), "C", "S" }, { "NOT FOR REAL NAVIGATION", "Y", "S" } } end)
PG.def.TDV = info("TERRAIN DATABASE VERSIONS", function() return { { "Terrain Database" }, { Terrain and "THEATRE GROUND" or "NOT AVAILABLE", "C", "S" }, { "Airport Terrain DB" }, { "FROM RUNWAY DATA", "C", "S" } } end)

-- ------------------------------------------------------------------ setup 1
local YA = { 22, 39, 56, 73, 89.6, 106 }
PG.def.ASPA = { lay = "LIST",
    draw = function()
        D.S(T, 6, "AIRSPACE ALARMS", "W", "c")
        for i, q in ipairs({ { "CLASS B/TMA" }, { "CLASS C/TCA", "C" }, { "CLASS D", "D" }, { "RESTRICTED" }, { "MOA (MILITARY)" } }) do
            D.L(65, YA[i], q[1], q[2] and "G" or "D")
            if q[2] then F("L", 233, YA[i], SET.alm[q[2]] and "On" or "Off", "r", { spin = function() PG.pick(q[1], { "Off", "On" }, SET.alm[q[2]] and 2 or 1, function(v) SET.alm[q[2]] = v == 2; SAVE("u"); PG.next_field() end) end })
            else D.L(233, YA[i], "Off", "D", "r") end
        end
        D.L(65, YA[6], "Altitude Buffer", "G")
        F("L", 233, YA[6], string.format("%d{ft}", SET.abuf), "r", { num = digits(string.format("%04d", SET.abuf), "dddd", function(v) SET.abuf = v; SAVE("u") end) })
    end,
    menu = function() return { { "Restore Defaults?", function() SET.alm.C, SET.alm.D, SET.abuf = false, false, 200; SAVE("u") end } } end }
local SC = { 0.3, 1.0, 2.0, 0 }
local function nm2(v) return v == 0 and "Auto" or string.format("%.2f{nm}", v) end
PG.def.CDIA = { lay = "CDIA",
    draw = function()
        F("L", 104, 34, nm2(SET.cdi), "c", { spin = function() local now = 4; for i, v in ipairs(SC) do if v == SET.cdi then now = i end end PG.pick("SCALE", { "0.30{nm}", "1.00{nm}", "2.00{nm}", "Auto" }, now, function(i) SET.cdi = SC[i]; SAVE("u"); PG.next_field() end) end })
        D.L(194, 34, nm2(NAV.scale), "G", "c")
        F("L", 149, 68, SET.ils_auto and "Auto" or "Manual", "c", { spin = function() PG.pick("ILS CDI", { "Auto", "Manual" }, SET.ils_auto and 1 or 2, function(i) SET.ils_auto = i == 1; SAVE("u"); PG.next_field() end) end })
        F("L", 104, 103, SET.arr_on and "On" or "Off", "c", { spin = function() PG.pick("ARRIVAL", { "Off", "On" }, SET.arr_on and 2 or 1, function(i) SET.arr_on = i == 2; NAV.arr_key = nil; SAVE("u"); PG.next_field() end) end })
        F("L", 194, 103, string.format("%.1f{nm}", SET.arr_nm), "c", { num = digits(string.format("%04.1f", SET.arr_nm), "dd d", function(v) SET.arr_nm = v; NAV.arr_key = nil; SAVE("u") end) })
    end,
    menu = function() return { { "Restore Defaults?", function() SET.cdi, SET.ils_auto, SET.arr_on, SET.arr_nm = 0, true, false, 1; SAVE("u") end } } end }
local UN = { { "hdg", "HEADING MODE", { "Magnetic", "True", "User" } }, { "dist", "DIS, SPD", { "Nautical (nm, kt)", "Statute (mi, mph)", "Metric (km, kph)" } }, { "alt", "ALT, VS", { "Feet (ft, fpm)", "Meters (m, mpm)" } },
    { "pres", "PRESSURE", { "Inches (hg)", "Millibars (mb)" } }, { "temp", "TEMP", { "Celsius (C)", "Fahrenheit (F)" } }, { "fuel", "FUEL", { "Gallons (gl)", "Imp Gal (ig)", "Kilograms (kg)", "Liters (lt)", "Pounds (lb)" } } }
PG.def.UNIT = { lay = "UNIT",
    draw = function()
        for i, y in ipairs({ 24, 39, 55.5, 71, 87, 103 }) do
            local u = UN[i]
            F("L", 119, y, u[3][SET[u[1]]], nil, { spin = function() PG.pick(u[2], u[3], SET[u[1]], function(v) SET[u[1]] = v; G.units(); SAVE("u"); PG.next_field() end) end })
            if i == 1 then
                local v = SET.hdg == 3 and SET.uvar or (SET.hdg == 1 and G.dec or 0)
                local s = (v >= 0 and "E" or "W") .. string.format("%03d~", floor(abs(v) + 0.5))
                if SET.hdg == 3 then F("L", 234, y, s, "r", { num = digits((SET.uvar >= 0 and "E" or "W") .. string.format("%03d~", abs(SET.uvar)), "ebdd ", function(q) local e, n = string.match(tostring(q), "(%u)(%d+)"); SET.uvar = tonumber(n) * (e == "W" and -1 or 1); SAVE("u") end) })
                else D.L(234, y, s, "G", "r") end
            end
        end
    end,
    menu = function() return { { "Restore Defaults?", function() for _, u in ipairs(UN) do SET[u[1]] = 1 end G.units(); SAVE("u") end } } end }
PG.def.PDAT = { lay = "PDAT",
    draw = function()
        local P_ = { "hddd~mm.mm'", "hddd~mm'ss\"", "MGRS", "UTM/UPS" }
        F("L", 66, 38, P_[SET.posf], nil, { spin = function() PG.pick("POSITION FORMAT", P_, SET.posf, function(i) SET.posf = i; SAVE("u") end) end })
        D.L(66, 78, "WGS 84", "G")
    end,
    menu = function() return { { "Restore Defaults?", function() SET.posf = 1; SAVE("u") end } } end }
PG.def.DTIM = { lay = "DTIM",
    draw = function()
        D.L(104, 36, G.date_txt(G.tod), "G", "c"); D.L(194, 36, G.clock_txt(G.tod, true), "G", "c")
        local n = { "Local 12hr", "Local 24hr", "UTC" }
        F("L", 104, 76, n[SET.tfmt], "c", { spin = function() PG.pick("TIME FORMAT", n, SET.tfmt, function(i) SET.tfmt = i; SAVE("u"); PG.next_field() end) end })
        local o = SET.toff
        F("L", 194, 76, string.format("%s%02d:%02d", o < 0 and "-" or "+", floor(abs(o)), floor(abs(o) * 60 + 0.5) % 60), "c", { num = digits(string.format("%s%02d:%02d", o < 0 and "-" or "+", floor(abs(o)), floor(abs(o) * 60 + 0.5) % 60), "sbd ad", function(s)
            local g, h, m = string.match(tostring(s), "([%+%-])(%d+):(%d+)"); SET.toff = (tonumber(h) + tonumber(m) / 60) * (g == "-" and -1 or 1); SAVE("u") end) })
    end,
    menu = function() return { { "Restore Defaults?", function() SET.tfmt, SET.toff = 2, G.zone; SAVE("u") end } } end }

-- ------------------------------------------------------------------ setup 2
PG.def.DISP = { lay = "DISP",
    draw = function()
        for i, q in ipairs({ { "bl", 36, function() return G.bl_auto_lvl end }, { "con", 74, function() return 80 end } }) do
            local a = q[1] .. "_auto"
            F("L", 129, q[2], SET[a] and "Auto" or "Manual", nil, { spin = function() PG.pick("MODE", { "Auto", "Manual" }, SET[a] and 1 or 2, function(v) SET[a] = v == 1; if v == 2 and q[1] == "bl" then SET.bl = max(5, floor(G.bl_auto_lvl / 5 + 0.5) * 5) end SAVE("u"); PG.next_field() end) end })
            local v = SET[a] and q[3]() or SET[q[1]]
            if SET[a] then D.L(233, q[2], string.format("%d", floor(v + 0.5)), "G", "r") else F("L", 233, q[2], string.format("%d", v), "r", { spin = function(s) SET[q[1]] = clamp(SET[q[1]] + s * 5, 5, 100); SAVE("u") end }) end
        end
    end,
    menu = function() return { { "Restore Defaults?", function() SET.bl_auto, SET.con_auto, SET.bl, SET.con = true, true, 80, 80; SAVE("u") end } } end }
PG.def.NAPC = { lay = "NAPC",
    draw = function()
        local n = { "Any", "Hard Only", "Hard / Soft" }
        F("L", 197, 38, n[SET.surf], "c", { spin = function() PG.pick("SURFACE TYPE", n, SET.surf, function(i) SET.surf = i; SAVE("u"); PG.next_field() end) end })
        F("L", 233, 72, string.format("%d{ft}", SET.minlen), "r", { num = digits(string.format("%05d", SET.minlen), "ddddd", function(v) SET.minlen = v; SAVE("u") end) })
    end,
    menu = function() return { { "Restore Defaults?", function() SET.surf, SET.minlen = 1, 0; SAVE("u") end } } end }
PG.def.SBAS = { lay = "LIST",
    draw = function()
        D.S(T, 6, "SBAS SELECTION", "W", "c")
        D.L(72, 25, "WAAS", "G")
        F("L", 214, 25, SET.sbas and "On" or "Off", "r", { spin = function() PG.pick("ENABLED", { "Off", "On" }, SET.sbas and 2 or 1, function(i) SET.sbas = i == 2; SAVE("u") end) end })
    end }
PG.def.COMC = { lay = "COMC",
    draw = function()
        F("L", 234, 28, SET.com83 and "8.33 kHz" or "25.0 kHz", "r", { spin = function() PG.pick("SPACING", { "8.33 kHz", "25.0 kHz" }, SET.com83 and 1 or 2, function(i) SET.com83 = i == 1; SAVE("u"); PG.next_field() end) end })
        PG.list("COMC", 15, 3, 1, function(i, k)
            local y = ({ 64, 84, 102 })[k]
            D.L(63, y, string.format("PRESET %2d", i), "G")
            F("L", 232, y, SET.pre[i] and string.format("%.3f", SET.pre[i]) or "___.___", "r", { num = digits(string.format("%.3f", SET.pre[i] or 118), "  d dad", function(v) SET.pre[i] = clamp(floor(v / (SET.com83 and 0.005 or 0.025) + 0.5) * (SET.com83 and 0.005 or 0.025), 118, 136.975); SAVE("p") end),
                clr = function() SET.pre[i] = nil; SAVE("p") end })
        end)
    end }

-- ------------------------------------------------------------------ start-up. BOOT.t seconds since power came on, BOOT.p the page: 1 to 6, 7 self-test, nil finished
BOOT = { t = 0, p = 1 }
local BOOT = BOOT
local function cx(y, s, c, f) D[f or "L"](120, y, s, c or "G", "c") end
PG.def.B1 = { lay = "BLNK", fields = false, draw = function()
    local t = BOOT.t
    if t < 1.2 then return end
    if t < 5 then cx(61, "GNS 430W", "W", "X")
    elseif t < 7.5 then cx(34, "GNS 430W", "W", "X"); cx(60, "MAIN  VERSION 5.40"); cx(76, "GPS   VERSION 5.0")
    elseif t < 10 then cx(26, "LAND DATA", "C", "S"); cx(40, GEO.has and "COAST ROADS CITIES" or "NOT AVAILABLE"); cx(62, "TERRAIN DATA", "C", "S"); cx(76, Terrain and "DCS THEATRE" or "NOT AVAILABLE")
    elseif t < 12.5 then cx(26, "AVIATION DATABASE", "C", "S"); cx(42, GEO.map and string.upper(GEO.map) or "THEATRE"); cx(60, string.format("%d AIRPORTS  %d NAVAIDS", #DB.apt, #DB.vor + #DB.ndb)); cx(76, string.format("%d INTERSECTIONS", #DB.int))
    else cx(34, "Map and terrain data"); cx(48, "provided only as a"); cx(62, "general reference to your"); cx(76, "surroundings.") end
end }
PG.def.B2 = { lay = "BLNK", draw = function()
    cx(8, "DATABASE LIST", "W", "S")
    for i, q in ipairs({ { "Basemap", GEO.has }, { "Terrain", Terrain ~= nil }, { "Airport Terrain", Terrain ~= nil }, { "Obstacle", nil }, { "Aviation", #DB.apt > 0 } }) do
        D.L(30, 12 + i * 15, q[1], "C"); D.L(214, 12 + i * 15, q[2] and "CURRENT" or "NOT AVAILABLE", q[2] and "G" or "Y", "r")
    end
    Q(120, 112, "OK?", "c", { ent = function() BOOT.p = 7; PG.sp = "B3"; PG.cursor, PG.fi = true, 6 end })
end, crsr = function() end, clr = function() return true end }
PG.def.B3 = { lay = "SELF", draw = function()
    for i, s in ipairs({ "Half Left", "Out of View", "Half Up", "Out of View" }) do D.L(37, 20 + (i - 1) * 12.7, s, "G") end
    D.L(7, 86, "To", "G"); D.L(71, 86, "135~", "G", "c"); D.L(119, 86, string.format("%03d{dm}", floor(G.sel_crs + 0.5) % 360), "G", "c"); D.L(7, 116, "On", "G"); D.L(71, 116, "150{dm}", "G", "c")
    F("L", 228, 20, gal(SET.cap), "r", { num = digits(string.format("%05.1f", SET.cap), "ddd d", function(v) SET.cap = v; SAVE("u") end) })
    F("L", 228, 38, gal(G.fob), "r", { num = digits(string.format("%05.1f", G.fob), "ddd d", function(v) G.fob = v end) })
    F("L", 228, 57, gal(SET.ff), "r", { num = digits(string.format("%05.1f", SET.ff), "ddd d", function(v) SET.ff = v; SAVE("u") end) })
    Q(236, 85, "Set Full Fuel?", "r", { ent = function() G.fob = SET.cap; PG.fi = 6 end })
    Q(236, 100, "Go To Chklist?", "r", { ent = function() BOOT.done(); PG.go(3, 2); PG.sub_page("CKLS") end })
    Q(236, 115, "OK?", "r", { ent = function() BOOT.done(); if G.pos then PG.go(1, 2) else PG.go(PG.find("SAT")) end end })
end, crsr = function() end, clr = function() return true end }
function BOOT.start() BOOT.t, BOOT.p = 0, 1; PG.sp, PG.sub, PG.stack, PG.win, PG.ent, PG.chg = "B1", nil, {}, nil, nil, nil; PG.cursor = false; MSGS.list = {}; RAS_USER = nil; RAS.blank() end
function BOOT.done() BOOT.p = nil; PG.sp = nil; PG.cursor = false; PG.fi = 1; if not G.pos then BOOT.wait = true end end
function BOOT.step(dt)
    BOOT.t = BOOT.t + dt
    if BOOT.p == 1 and BOOT.t > 15 then BOOT.p = 6; PG.sp = "B2"; PG.cursor, PG.fi = true, 1 end
    if BOOT.wait and G.pos then BOOT.wait = nil; if PG.page() == "SAT" and not PG.cursor then PG.go(1, 2) end end
end
