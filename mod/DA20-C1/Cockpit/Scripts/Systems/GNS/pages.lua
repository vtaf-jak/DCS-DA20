-- GNS 430W: NAV pages, flight plans, direct-to, procedures, messages. Positions in display pixels, measured from the pictures of the guide.
local NM, FT = 1852.0, 0.3048
local floor, abs, max, min, rad, deg = math.floor, math.abs, math.max, math.min, math.rad, math.deg
local brg, dist = DB.brg, DB.dist
local F, Q, ROW, LB = PG.F, PG.Q, PG.ROW, PG.LB
local T = 149
local SFX = { ia = "IA", fa = "FA", ma = "MA", mh = "MH" }
local function nothing() end

-- ------------------------------------------------------------------ values of the data fields
local function eta_to(m) if not m or G.gs < 2 then return nil end return G.tod + m / G.gs end
function VAL(t)
    local g, l, ok = NAV.g, NAV.leg(), NAV.valid
    if t == "BRG" then return ok and G.brg_txt(g.brg) or "___{dm}"
    elseif t == "DTK" then return ok and G.brg_txt(g.dtk) or "___{dm}"
    elseif t == "TRK" then return G.pos and G.brg_txt(G.trk) or "___{dm}"
    elseif t == "DIS" then return G.dis_txt(ok and g.dis or nil)
    elseif t == "GS" then return G.spd_txt(G.pos and G.gs or nil)
    elseif t == "ETE" then return G.ete_txt(ok and G.gs > 2 and g.dis / G.gs or nil)
    elseif t == "ETA" then return G.clock_txt(ok and eta_to(g.dis) or nil)
    elseif t == "TKE" then local a = ok and wrap180(G.trk - g.dtk); return a and string.format("%03d%s", min(180, floor(abs(a) + 0.5)), a < 0 and "L" or "R") or "____"
    elseif t == "XTK" then return ok and G.dis_txt(abs(g.xtk)) .. (abs(g.xtk) < 9 and "" or (g.xtk > 0 and "{lf}" or "{rt}")) or "_._{nm}"
    elseif t == "MSA" then local m = G.pos and TER.msa(G.x, G.z); return m and G.alt_txt(m) or "_____{ft}"
    elseif t == "ESA" then
        -- highest square between here and the waypoint
        if not ok then return "_____{ft}" end
        local h = 0
        for i = 0, 4 do local m = TER.msa(G.x + (l.x - G.x) * i / 4, G.z + (l.z - G.z) * i / 4); if not m then return "_____{ft}" end h = max(h, m) end
        return G.alt_txt(h)
    elseif t == "GSL" or t == "ALT" then return G.pos and G.alt_txt(floor((t == "GSL" and G.y / FT or G.alt_ft) / 10 + 0.5) * 10) or "_____{ft}"
    elseif t == "VSR" then return VN.vsr and string.format("%d{fm}", floor(VN.vsr / 10 + 0.5) * 10) or "____{fm}"
    elseif t == "WPT" then return ok and ((l.t == "PT" or l.t == "HF" or l.t == "HM") and l.src and l.src.name or l.name) or "_____"
    end
    return "____"
end
-- name of a leg for the leg window: text, small suffix
local function leg_name(l) return l.t == "HF" and "hold" or l.name, SFX[l.sfx or ""] end

-- ------------------------------------------------------------------ Default NAV
local DN = { "BRG", "DIS", "DTK", "ESA", "ETA", "ETE", "GS", "MSA", "TKE", "TRK", "VSR", "XTK" }
PG.def.DNAV = { lay = "DNAV", fields = false,
    draw = function()
        local g, l, ok = NAV.g, NAV.leg(), NAV.valid
        local d = ok and -g.xtk / (NAV.scale * NM) or 0
        local off = abs(d) > 1.06
        D.num("GNS_DN_DEV", ok and not off and floor(d * 250 + 0.5) / 50 or 99)
        D.num("GNS_DN_OFF", ok and off and (d < 0 and -1 or 1) or 0)
        D.num("GNS_DN_TOFR", ok and g.tofr or 0)
        local s = NAV.scale < 9.95 and string.format("%.1f{nm}", NAV.scale * G.dfac) or string.format("%.0f{nm}", NAV.scale * G.dfac)
        local x = string.gsub(G.dis_txt(ok and abs(g.xtk) or nil), "{nm}", "") .. "{nm}"
        D.S(64, 26, (ok and off and d < 0) and x or s, "G"); D.S(235, 26, (ok and off and d > 0) and x or s, "G", "r")
        if ok then
            local n, sf = leg_name(l)
            local w = D.len(n) * 8.5
            local x1 = 172
            if l.t == "HF" or l.t == "HM" then
                if NAV.st.on and not NAV.direct then
                    D.X(64, 44, G.ete_txt(G.t - (NAV.st.t0 or G.t), true), "G")
                    D.sym(146, 44, l.dir > 0 and "WXY" or "abc", "M"); D.X(x1, 44, l.name == "hold" and (l.src and l.src.name or "") or l.name, "G")
                else D.sym(150, 44, "QR", "M"); D.X(x1, 44, l.src and l.src.name or "", "G") end
            elseif l.t == "PT" then
                local f = NAV.legs[NAV.active - 1]
                if f then local a = D.len(f.name) * 8.5; D.X(126 - a, 44, f.name, "G"); if f.sfx then D.S(128, 46, SFX[f.sfx], "M") end end
                D.sym(154, 44, l.dir > 0 and "de" or "fg", "M")
            elseif l.t == "VTF" then
                D.S(140, 44, "VTF", "M", "c"); D.X(x1, 44, n, "G"); if sf then D.S(x1 + w + 3, 46, sf, "M") end
            else
                local f = NAV.dct == nil and not NAV.direct and NAV.legs[NAV.active - 1]
                if f then
                    if f.t == "PT" or f.t == "HF" then D.sym(116, 44, f.t == "PT" and (f.dir > 0 and "de" or "fg") or (f.dir > 0 and "WXY" or "abc"), "M")
                    else local fn = f.name; local a = D.len(fn) * 8.5; D.X((f.sfx and 124 or 134) - a, 44, fn, "G"); if f.sfx then D.S(126, 46, SFX[f.sfx], "M") end end
                    D.sym(154, 44, l.t == "AF" and (l.dir > 0 and "ST" or "UV") or "qr", "M")
                else D.sym(152, 44, "QR", "M") end
                D.X(x1, 44, n, "G"); if sf then D.S(x1 + w + 2, 46, sf, "M") end
            end
        else D.X(T, 44, NAV.legs[1] and "_____" or "_____  _____", "D", "c") end
        for i = 1, 6 do
            local cx = ({ 88, 147, 209 })[(i - 1) % 3 + 1]
            LB(cx, i <= 3 and 62 or 113, "dn" .. i, DN)
            D.X(cx + 25, i <= 3 and 77 or 97, VAL(SET.f["dn" .. i]), "G", "r")
        end
    end,
    menu = function() return { { "Crossfill?", nothing, true }, { "Change Fields?", PG.change }, { "Restore Defaults?", function() SET.defaults("dn") end } } end }

-- ------------------------------------------------------------------ Map
local MF = { "BRG", "DIS", "DTK", "ESA", "ETA", "ETE", "GS", "MSA", "TKE", "TRK", "WPT", "XTK" }
local function map_fields()
    for i, y in ipairs({ 9, 38, 67, 96 }) do
        LB(188, y, "mf" .. i, MF, "l")
        local t = SET.f["mf" .. i]
        if t == "WPT" and NAV.valid and SFX[NAV.leg().sfx or ""] then D.S(222, y, SFX[NAV.leg().sfx], "M") end
        local v = VAL(t)
        D.text(D.len(v) > 5 and "L" or "X", 237, y + 13.5, v, "G", "r")
    end
end
local function pan_strip()
    local p = MAP.pan
    if not p then return end
    local w, q, a = MAP.under()
    local la, lo = G.ll_txt(p.x, p.z)
    local wide = not MAP.fields
    local r = wide and 238 or 184
    local n = p.measure and "MEASURE" or (w and (w.long and w.long ~= "" and w.k == "A" and w.long or w.name) or (a and a.name or "POINTER"))
    D.S(60, 4.5, string.sub(n, 1, wide and 17 or 9), "G"); D.S(r, 4.5, la, "G", "r")
    local f = p.from or G
    local d = dist(f.x, f.z, p.x, p.z)
    D.S(60, 11.5, G.brg_txt(brg(f.x, f.z, p.x, p.z)) .. (d < 185 and G.alt_txt(d / FT) or G.dis_txt(d)), "G"); D.S(r, 11.5, lo, "G", "r")
    if MAP.v then local X, Y = GEO.project(MAP.v, p.x, p.z); D.pointer(X, Y) end
end
local MTEXT = { "None", "Sml", "Med", "Lrg" }
PG.def.MAP = { lay = function() return MAP.fields and "MAPF" or "MAP" end,
    enter = function() RAS_USER = "MAP"; MAP.reset() end,
    draw = function()
        MAP.sprites(not MAP.fields)
        if MAP.fields then map_fields() end
        pan_strip()
    end,
    crsr = function() if MAP.v then MAP.pan_start() end end,
    enter_key = function()
        local p = MAP.pan
        if not p then return end
        if p.measure then p.from = p.from and nil or { x = p.x, z = p.z }; MAP.t = nil return end
        local w, _, a = MAP.under()
        if w and w.k and w.k ~= "R" then PG.look_at(w)
        elseif a then PG.menu("PAGE MENU", { { "Review Airspace?", function() PG.asp = a; PG.open("ASP", true, 2) end }, { "Create User Wpt?", function() PG.new_user(p.x, p.z) end } })
        else PG.new_user(p.x, p.z) end
    end,
    clr = function()
        if MAP.pan then if MAP.pan.from then MAP.pan.from = nil; MAP.t = nil else MAP.pan_end() end return true end
        MAP.dcl = (MAP.dcl + 1) % 4; MAP.t = nil
        return true
    end,
    rng = function(s) MAP.zoom(s) end,
    menu = function()
        return { { "Setup Map?", function() MAP.pan_end(); PG.setup_group = 1; PG.open("MSET", true, 1) end }, { "Measure Dist?", function() MAP.pan_start(true) end },
                 { MAP.fields and "Data Fields Off?" or "Data Fields On?", function() MAP.fields = not MAP.fields; SET.mfields = MAP.fields; SAVE("u"); MAP.reset() end },
                 { "Change Fields?", function() if not MAP.fields then MAP.fields = true; MAP.reset() end PG.change() end, false }, { "Restore Defaults?", function() SET.defaults("mf") end } }
    end }
-- Map setup: group, then for each thing the size of its name and the greatest range it is shown at
PG.def.MSET = { lay = "MSET", name = "NAV", pages = { 8, 2 }, enter = function() RAS_USER = "MSET"; MAP.reset() end,
    draw = function()
        MAP.sprites(false)
        local gi = PG.setup_group or 1
        local grp = MAP.GROUPS[gi]
        F("L", 188, 18, grp[1], nil, { spin = function(s)
            local n = {}
            for i, q in ipairs(MAP.GROUPS) do n[i] = q[1] end
            PG.pick("GROUP", n, gi, function(i) PG.setup_group = i; PG.fi = 2 end) end })
        if gi > 1 then D.S(188, 30, "TEXT RNG", "C") end
        for k = 2, #grp do
            local it = grp[k]
            local y = 45 + (k - 2) * 20
            local a, b = string.match(it[2], "^(%S+) (.+)$")
            D.S(183, b and y - 3.5 or y, a or it[2], "C", "r"); if b then D.S(183, y + 3.5, b, "C", "r") end
            local id = it[1]
            if gi == 1 then
                local names = id == "orient" and { "North up", "Track up", "DTK up" } or { "Off", "On" }
                F("L", 188, y, names[SET.map[id]] or "", nil, { spin = function() PG.pick(it[2], names, SET.map[id], function(i) SET.map[id] = i; SAVE("m"); MAP.t = nil end) end })
            else
                if it[4] then F("L", 188, y, MTEXT[(SET.map[id .. "_t"] or 0) + 1], nil, { spin = function() PG.pick("TEXT", MTEXT, (SET.map[id .. "_t"] or 0) + 1, function(i) SET.map[id .. "_t"] = i - 1; SAVE("m"); MAP.t = nil end) end }) end
                local v = SET.map[id] or 0
                F("L", 238, y, v <= 0 and "Off" or (string.gsub(MAP.rng_txt(v), "{nm}", v >= 100 and "" or "{nm}")), "r", { spin = function()
                    local n, now = { "Off" }, 1
                    for i, r in ipairs(MAP.R) do n[i + 1] = MAP.rng_txt(r); if abs(r - v) < 0.01 then now = i + 1 end end
                    PG.pick("RANGE", n, now, function(i) SET.map[id] = i == 1 and 0 or MAP.R[i - 1]; SAVE("m"); MAP.t = nil end) end })
            end
        end
    end,
    clr = function() PG.back(); return true end, crsr = function() PG.back() end,
    menu = function() return { { "Group Defaults?", function() local m = MAP.defaults(); for k = 2, #MAP.GROUPS[PG.setup_group or 1] do local id = MAP.GROUPS[PG.setup_group or 1][k][1]; SET.map[id], SET.map[id .. "_t"] = m[id], m[id .. "_t"] end SAVE("m") end },
                               { "All Defaults?", function() SET.map = MAP.defaults(); SAVE("m") end } } end }

-- ------------------------------------------------------------------ Terrain
PG.def.TERR = { lay = "TERR", fields = false, enter = function() RAS_USER = "TERR"; RAS.blank(); TER.t, TER.v = nil, nil; TER.ack = TER.alert end,
    draw = function()
        D.used.ras = 2; D.used.tview = TER.v360 and 1 or 2
        local v = TER.v
        if not (Terrain and G.pos) then D.L(T, 50, Terrain and "NO GPS POSITION" or "TERRAIN", "Y", "c"); if not Terrain then D.L(T, 64, "NOT AVAILABLE", "Y", "c") end return end
        local r = TER.R[TER.ri]
        local unit = "{nm}"
        if TER.v360 then D.S(T + 33, 100, r .. unit, "G"); D.S(T + 17, 82, string.format("%g", r / 2) .. unit, "G")
        else D.S(66, 104, r .. unit, "G"); D.S(100, 86, string.format("%g", r / 2) .. unit, "G") end
        D.X(238, 17, string.format("%d{ft}", floor(G.y / FT / 20 + 0.5) * 20), "G", "r")
        D.own(149, TER.v360 and 65 or 110, 0)
        if v then D.north(70, 21, -v.up) end
        if TER.inh then D.L(T, 46, "TERRAIN", "Y", "c"); D.L(T, 60, "INHIBITED", "Y", "c") return end
        if v and TER.avn then
            local n = 0
            local lim = TER.v360 and 50 or 96
            for _, w in ipairs(DB.near.A) do
                local X, Y = GEO.project(v, w.x, w.z)
                if n < 9 and X > 66 and X < 232 and Y > 24 and Y < 112 and (X - 149) ^ 2 + (Y - (TER.v360 and 65 or 110)) ^ 2 < lim * lim then n = n + 1; D.sym(X, Y, w.sym, "M"); D.S(X, Y - 9, w.name, "W", "c") end
            end
            for i = max(1, NAV.active - 2), min(#NAV.legs, NAV.active + 4) do
                local l = NAV.legs[i]
                if l.k ~= "A" and l.t ~= "HM" and l.t ~= "HF" and l.t ~= "PT" then
                    local X, Y = GEO.project(v, l.x, l.z)
                    if X > 66 and X < 232 and Y > 24 and Y < 112 and (X - 149) ^ 2 + (Y - (TER.v360 and 65 or 110)) ^ 2 < lim * lim then D.sym(X, Y, l.sym or "H", "C"); D.S(X, Y - 9, l.name, "W", "c") end
                end
            end
        end
        if v and TER.px then local X, Y = GEO.project(v, TER.px.x, TER.px.z); if X > 62 and X < 236 and Y > 12 and Y < 116 then D.sym(X, Y, "N", "R") end end
    end,
    clr = function() TER.avn = not TER.avn return true end,
    rng = function(s) TER.ri = clamp(TER.ri + s, 1, #TER.R); TER.t = nil end,
    menu = function() return { { TER.inh and "Enable Terrain?" or "Inhibit Terrain?", function() TER.inh = not TER.inh; SET.inh = TER.inh; SAVE("u"); TER.t = nil end },
                               { TER.v360 and "View 120~?" or "View 360~?", function() TER.v360 = not TER.v360; TER.t = nil end },
                               { TER.avn and "Hide Aviation Data?" or "Show Aviation Data?", function() TER.avn = not TER.avn end } } end }

-- ------------------------------------------------------------------ Traffic (from the traffic system, as on the G500)
local TR = { 2, 6, 12 }
PG.tr = 2
PG.def.TRAF = { lay = "TRAF", fields = false, enter = function() RAS_USER = "TRAF"; RAS.blank() end,
    draw = function()
        D.used.tview = 1
        local m = pget("DA20_TFC_MODE")
        D.S(60, 6, m == 1 and "OPERATE" or (m == 2 and "TEST" or "STANDBY"), "G"); D.S(T, 6, "TRAFFIC", "W", "c"); D.S(238, 6, ({ "BELOW", "NORMAL", "ABOVE", "UNREST" })[pget("DA20_TFC_BAND")] or "NORMAL", "G", "r")
        local r = TR[PG.tr]
        D.S(T + 33, 100, r .. "{nm}", "G"); D.S(T + 17, 82, r / 2 .. "{nm}", "G")
        D.own(149, 65, 0)
        if pget("DA20_TFC_MODE") == 0 or pget("DA20_TFC_OK") < 0.5 then if m ~= 0 then D.L(T, 30, "NO DATA", "Y", "c") end end
        local k = 47 / (r * NM)
        local h = rad(G.hdg)
        for i = 1, 8 do
            local n = "DA20_TFC_T" .. i
            local kind = pget(n .. "_K")
            if kind > 0 and m > 0 then
                local dn, de = pget(n .. "_X") - G.x, pget(n .. "_Z") - G.z
                local X, Y = 149 + (de * math.cos(h) - dn * math.sin(h)) * k, 65 - (dn * math.cos(h) + de * math.sin(h)) * k
                local dy = (pget(n .. "_A") - G.y) / FT
                if X > 64 and X < 234 and Y > 14 and Y < 114 then
                    D.sym(X, Y, kind == 3 and "o" or (kind == 2 and "P" or "O"), kind == 3 and "Y" or "W")
                    local up = dy >= 0
                    D.S(X, Y + (up and -9 or 9), string.format("%s%02d", up and "+" or "-", min(99, floor(abs(dy) / 100 + 0.5))), kind == 3 and "Y" or "W", "c")
                    local v = pget(n .. "_V")
                    if abs(v) > 2.54 then D.S(X + 9, Y, v > 0 and "\094" or "v", kind == 3 and "Y" or "W", "c") end
                end
            end
        end
    end,
    rng = function(s) PG.tr = clamp(PG.tr + s, 1, #TR) end }

-- ------------------------------------------------------------------ NAVCOM: frequencies of the airports of the plan
-- rows { name, MHz, "C" COM / "V" VLOC }
function PG.freqs(a)
    if not a then return {} end
    if a.fq and a.fq_apr == (a.apr ~= nil) then return a.fq end
    local t = {}
    local names = { "Tower", "Ground", "ATIS", "Approach" }
    for i, f in ipairs(a.freqs or {}) do if i <= 4 then t[#t + 1] = { names[i], f, "C" } end end
    for _, rw in ipairs(a.rw or {}) do for _, e in ipairs(APR.ends_of(rw)) do for _, b in ipairs(DB.beacons) do if APR.is_loc(b) and APR.serves(b, e) then t[#t + 1] = { "ILS " .. e.name, b.freq, "V" } end end end end
    for _, w in ipairs(DB.vor) do if dist(w.x, w.z, a.x, a.z) < 6 * NM then t[#t + 1] = { "VOR " .. w.name, w.freq, "V" } end end
    a.fq, a.fq_apr = t, a.apr ~= nil
    return t
end
local function fq_txt(q) return q[3] == "V" and string.format("%.2f", q[2]) or string.format("%.3f", q[2]) end
local function fq_use(q)
    if q[3] == "V" then G.nav_sby = q[2]; G.tune_nav = true
    else G.com_sby = q[2]; G.tune_nav = false end
    G.tune_t = G.t
end
PG.fq_use = fq_use
function PG.freq_rows(id, a, ys)
    local t = PG.freqs(a)
    if #t == 0 then D.L(66, ys[1], "No Frequencies", "D") end
    PG.list(id, #t, #ys, 1, function(i, k)
        local q = t[i]
        D.L(64, ys[k], q[1], "G")
        local act = q[3] == "C" and abs(q[2] - G.com_act) < 0.004
        if act then D.S(178, ys[k], G.ptt and "{tx}" or "{rx}", "W") end
        F("L", 233, ys[k], fq_txt(q), "r", { ent = function() fq_use(q) end })
    end)
end
local NC = { "DEPARTURE", "EN ROUTE", "ARRIVAL" }
local function ncom_apts()
    local t, seen = {}, {}
    local function add(a) if a and a.rw and not seen[a] then seen[a] = true; t[#t + 1] = a end end
    for _, w in ipairs(NAV.wps) do if w.k == "A" then add(w.src) end end
    if NAV.apr then add(NAV.apr.apt) end
    if #t == 0 then add(DB.near.A[1]) end
    return t
end
PG.def.NCOM = { lay = "NCOM", fi = 2,
    draw = function()
        local t = ncom_apts()
        PG.nc = clamp(PG.nc or (G.wow and 1 or #t), 1, max(1, #t))
        local a = t[PG.nc]
        D.S(60, 9, a and (PG.nc == 1 and #t > 1 and NC[1] or (PG.nc == #t and #t > 1 and NC[3] or (#t == 1 and (G.wow and NC[1] or NC[3]) or NC[2]))) or "NAVCOM", "W")
        F("X", 125, 9, a and a.name or "_____", nil, { spin = function(s) PG.nc = clamp(PG.nc + s, 1, #t) end })
        if a then D.sym(175, 9, a.sym, "M"); D.L(184, 9, a.kind, "G") end
        PG.freq_rows("NCOM", a, { 31, 49, 66.6, 84.6, 102 })
    end }

-- ------------------------------------------------------------------ Position
local PF = { "GSL", "GS", "MSA", "TRK" }
local CAT = { { "APT", "A" }, { "INT", "I" }, { "NDB", "N" }, { "VOR", "V" }, { "USR", "U" }, { "WPT", nil } }
PG.def.POS = { lay = "POS", fields = false,
    draw = function()
        local trk = (G.trk - G.dec) % 360
        local base = floor(trk / 30 + 0.5) * 30
        D.num("GNS_TAPE", floor(-(trk - base) * 0.8 * 2 + 0.5) / 2)
        for i = -3, 3 do
            local a = (base + i * 30) % 360
            local x = 149 + (i * 30 - (trk - base)) * 0.8
            local s = ({ [0] = "N", [90] = "E", [180] = "S", [270] = "W" })[a]
            if x > 70 and x < 228 then if s then D.X(x, 13, s, "G", "c") else D.L(x, 13, string.format("%03d", a), "G", "c") end end
        end
        for i, x in ipairs({ 91, 148, 205 }) do LB(x, 38, "ps" .. i, PF); D.X(x + 25, 51.5, VAL(SET.f["ps" .. i]), "G", "r") end
        local la, lo = G.ll_txt(G.x, G.z)
        if G.pos then D.L(116, 81, la, "G", "c"); D.L(116, 93.5, lo, "G", "c") else D.L(116, 87, "___________", "G", "c") end
        D.L(204, 87, G.clock_txt(G.tod, true), "G", "c")
        -- reference waypoint: nearest of a kind, or the active one
        local k = CAT[SET.poscat or 1]
        local on = false
        if PG.chg then PG.nf = PG.nf + 1; on = PG.nf == PG.fi; if on then
            local f = function() local n = {}; for i, c in ipairs(CAT) do n[i] = c[1] end PG.pick("CATEGORY", n, SET.poscat or 1, function(i) SET.poscat = i; SAVE("u") end) end
            PG.cur = { spin = f, ent = f } end end
        if on and D.blink then D.bar(61, 82, 110.5, "C", true) end
        D.S(62, 110.5, k[1], on and D.blink and "K" or "C")
        local w = k[2] and DB.near[k[2]][1] or (not k[2] and NAV.leg()) or nil
        D.S(133, 110.5, "FROM", "C")
        D.L(87, 110.5, w and w.name or "_____", "G")
        D.L(196, 110.5, w and G.pos and G.brg_txt(brg(w.x, w.z, G.x, G.z)) or "___{dm}", "G", "r"); D.L(236, 110.5, G.dis_txt(w and G.pos and dist(w.x, w.z, G.x, G.z) or nil), "G", "r")
    end,
    menu = function() return { { "Change Fields?", PG.change }, { "Restore Defaults?", function() SET.defaults("ps") end } } end }

-- ------------------------------------------------------------------ Satellite Status. The satellites run on made up but regular orbits
local sats, sat_t = {}, nil
local function satellites()
    if sat_t and G.t - sat_t < 10 then return end
    sat_t = G.t
    sats = {}
    local la, lo = GEO.ll(G.x, G.z)
    la, lo = rad(la or 41), rad(lo or 41)
    local ox, oy, oz = math.cos(la) * math.cos(lo), math.cos(la) * math.sin(lo), math.sin(la)
    for n = 1, 31 do
        local plane = (n * 7) % 6
        local u = rad(n * 137.5 + G.tod / 43082 * 360)
        local O, i = rad(plane * 60 + 17), rad(55)
        local x, y, z = 4.164 * (math.cos(O) * math.cos(u) - math.sin(O) * math.sin(u) * math.cos(i)), 4.164 * (math.sin(O) * math.cos(u) + math.cos(O) * math.sin(u) * math.cos(i)), 4.164 * math.sin(u) * math.sin(i)
        local rot = rad(G.tod / 86164 * 360)
        x, y = x * math.cos(rot) + y * math.sin(rot), -x * math.sin(rot) + y * math.cos(rot)
        local dx, dy, dz = x - ox, y - oy, z - oz
        local r = math.sqrt(dx * dx + dy * dy + dz * dz)
        local up = (dx * ox + dy * oy + dz * oz) / r
        local e = (-dx * math.sin(lo) + dy * math.cos(lo)) / r
        local nn = (-dx * math.sin(la) * math.cos(lo) - dy * math.sin(la) * math.sin(lo) + dz * math.cos(la)) / r
        local el = deg(math.asin(up))
        if el > 7 then sats[#sats + 1] = { n = n, el = el, az = deg(math.atan2(e, nn)) } end
    end
    for _, s in ipairs({ { 36, 38, 224 }, { 49, 34, 190 } }) do sats[#sats + 1] = { n = s[1], el = s[2], az = s[3], sbas = true } end     -- the geostationary ones that send the corrections
    table.sort(sats, function(a, b) return a.n < b.n end)
    while #sats > 15 do local k, lo_ = 1, 99; for i, s in ipairs(sats) do if s.el < lo_ and not s.sbas then k, lo_ = i, s.el end end table.remove(sats, k) end
end
PG.def.SAT = { lay = "SAT", fields = false, enter = function() RAS_USER = "SAT"; RAS.blank(); PG.sat_n = nil end,
    draw = function()
        satellites()
        D.used.ras = 1
        local a = G.acq or 1                                          -- 0 .. 1 while the receiver finds them
        local st = a < 0.25 and "SEARCHING SKY" or (a < 1 and "ACQUIRING" or (G.diff and "3D DIFF NAV" or "3D NAV"))
        D.L(193, 19.5, st, "G", "c")
        local n = #sats
        for i, s in ipairs(sats) do
            if i <= 12 or s.sbas then
                local r = (90 - s.el) / 90 * 32
                D.T(104 + r * math.sin(rad(s.az)), 38.5 - r * math.cos(rad(s.az)), string.format("%02d", s.n), "G", "c")
            end
        end
        local got = floor(a * n + 0.5)
        local key = n .. ":" .. got .. (G.diff and "d" or "") .. (sat_t or 0)
        if PG.sat_n ~= key then
            PG.sat_n = key
            RAS.clear(); RAS.clip(58, 78, 240, 118)
            for i, s in ipairs(sats) do
                local x = 63 + (i - 1) * 11.7
                local h = max(2, min(28, 8 + s.el * 0.32 + (s.n * 7 % 5)))
                if i <= got then
                    if a < 1 or i > 12 and not s.sbas then RAS.box("A", x, 109 - h, x + 9.5, 109) else RAS.box("G", x, 109 - h, x + 9.5, 109) end
                elseif i <= got + 2 and a > 0.1 then local y = 109 - h; RAS.pline("G", x, y, x + 8, y); RAS.pline("G", x, y, x, 108); RAS.pline("G", x + 8, y, x + 8, 108) end
            end
            RAS.show()
        end
        for i, s in ipairs(sats) do
            local x = 67.7 + (i - 1) * 11.7
            D.T(x, 113.5, string.format("%02d", s.n), "W", "c")
            if a >= 1 and G.diff and not s.sbas and i <= 12 then D.S(x, 104, "D", "K", "c") end
        end
        local v = a >= 1 and (G.diff and { 6, 9, 0.02 } or { 16, 23, 0.03 }) or nil
        local j = floor(G.t / 7) % 3
        D.L(236, 37, v and string.format("%d{ft}", v[1] + j) or "____{ft}", "G", "r"); D.L(236, 51, v and string.format("%d{ft}", v[2] + j) or "____{ft}", "G", "r"); D.L(236, 66, v and string.format("%.2f{nm}", v[3]) or "_.__{nm}", "G", "r")
    end }

-- ------------------------------------------------------------------ Vertical navigation
PG.def.VNAV = { lay = "VNAV",
    draw = function()
        local function digits(v, n, u, set) return function() return { tmpl = string.format("%0" .. n .. "d", v), cls = string.rep("d", n), done = function(s) set(tonumber(s)); PG.next_field() end } end end
        F("L", 67, 34.7, string.format("%d", VN.alt) .. "{ft}", nil, { num = digits(VN.alt, 5, "ft", function(v) VN.alt = v end) })
        F("L", 228, 34.7, VN.above and "Above Wpt" or "MSL", "r", { spin = function() PG.pick("REFERENCE", { "Above Wpt", "MSL" }, VN.above and 1 or 2, function(i) VN.above = i == 1 end) end })
        F("L", 67, 68, string.format("%.1f", VN.d) .. "{nm}", nil, { num = function() return { tmpl = string.format("%04.1f", VN.d), cls = "dd d", done = function(s) VN.d = tonumber(s); PG.next_field() end } end })
        F("L", 120, 68, VN.before and "Before" or "After", nil, { spin = function() PG.pick("REFERENCE", { "Before", "After" }, VN.before and 1 or 2, function(i) VN.before = i == 1 end) end })
        local w = VN.k or VN.w
        F("L", 170, 68, w and w.name or "_____", nil, { spin = function()
            local n, t, now = {}, {}, 1
            for i, l in ipairs(NAV.legs) do if i >= NAV.active and l.t ~= "HF" and l.t ~= "HM" and l.t ~= "PT" then t[#t + 1] = l; n[#n + 1] = l.name; if l == w then now = #t end end end
            if #n > 0 then PG.pick("WAYPOINT", n, now, function(i) VN.k = t[i] end) end end })
        F("L", 67, 101, string.format("%d", VN.fpm) .. "{fm}", nil, { num = digits(VN.fpm, 4, "fm", function(v) VN.fpm = max(1, v) end) })
        D.L(216, 101, VN.vsr and string.format("%d{fm}", floor(VN.vsr + 0.5)) or "____{fm}", "G", "r")
    end,
    menu = function() return { { VN.msg and "VNAV Messages Off?" or "VNAV Messages On?", function() VN.msg = not VN.msg; SET.vmsg = VN.msg; SAVE("u") end },
                               { "Restore Defaults?", function() VN.alt, VN.above, VN.d, VN.before, VN.k, VN.fpm = 1000, true, 4.0, true, nil, 400 end } } end }

-- ------------------------------------------------------------------ Messages
PG.def.MSG = { lay = "MSG", name = "MSG", pages = { 1, 1 }, fields = false,
    draw = function()
        MSGS.read()
        if #MSGS.list == 0 then D.L(T, 26, "No Messages", "G", "c") return end
        local y = 24
        for _, m in ipairs(MSGS.list) do
            -- at most 24 letters in a line
            local s = m.s
            while s ~= "" and y < 108 do
                local a = s
                if #s > 24 then local k = 24; while k > 8 and string.sub(s, k + 1, k + 1) ~= " " do k = k - 1 end a = string.sub(s, 1, k) end
                D.L(66, y, a, "G"); y = y + 13
                s = string.gsub(string.sub(s, #a + 1), "^ ", "")
            end
            y = y + 4
        end
    end,
    clr = function() PG.back() return true end }

-- ------------------------------------------------------------------ Direct-to
local DS = { w = nil, crs = nil }
PG.DS = DS
function PG.direct_page(w, crs)                       -- the page with a waypoint already in it: only ENT is left to press
    if PG.sp ~= "DCT" then PG.key_page("DCT", true) end
    DS.w, DS.crs = w, crs
    PG.cursor, PG.fi = true, w and 7 or 1
end
local function dct_set(w) DS.w, DS.crs = w, nil; PG.fi = 7 end
PG.def.DCT = { lay = "DCT", name = "DRCT", pages = { 1, 1 },
    draw = function()
        D.S(96, 7, "SELECT", "W"); D.sym(T, 7, "QR", "W"); D.S(163, 7, "WAYPOINT", "W")
        local w = PG.ent and PG.ent.hit or DS.w
        if w and w.src and not w.city and not w.freq and w.src.k then w = w.src end
        if w and w.k and w.k ~= "R" then DB.place(w) end
        F("L", 64, 24.7, w and w.name or "_____", nil, { id = { set = "AVNIUM", done = dct_set } })
        if w then if w.sym then D.sym(122, 24.7, w.sym, w.k == "A" and "M" or "C") end; D.L(132, 24.7, string.sub(w.reg or "", 1, 15), "G") else D.L(132, 24.7, "_______________", "D") end
        local pre = PG.ent and PG.ent.hit
        F("L", 64, 39.3, w and string.sub(w.long and w.long ~= "" and w.long or (w.k == "I" and "INTERSECTION" or (w.k == "U" and "USER WAYPOINT" or w.name)), 1, 24) or "________________________", nil, { id = { set = "AVN", what = "long", pad = 18, done = dct_set } }, not w and "D" or nil)
        F("L", 64, 54, w and string.sub(w.city or "", 1, 24) or "________________________", nil, { id = { set = "A", what = "city", pad = 18, done = dct_set } }, not w and "D" or nil)
        local function in_plan() for _, l in ipairs(NAV.legs) do if w and NAV.same(l, w) and l.t ~= "HM" and l.t ~= "HF" then return l end end end
        local p = in_plan()
        F("L", 86, 75, p and p.name or (NAV.legs[1] and NAV.legs[max(1, NAV.active)].name or "_____"), nil, { spin = function()
            local n, t, now = {}, {}, 1
            for i, l in ipairs(NAV.legs) do if l.t == "TF" or l.t == "CF" or l.t == "AF" then t[#t + 1] = l; n[#n + 1] = l.name .. (l.sfx and " " .. l.sfx or ""); if i == NAV.active then now = #t end end end
            if #n > 0 then PG.pick("FPL", n, now, function(i) dct_set(t[i]) end) end end }, not p and "D" or nil)
        local nr
        for _, a in ipairs(DB.near.A) do if a == w then nr = a end end
        F("L", 184, 75, nr and nr.name or (DB.near.A[1] and DB.near.A[1].name or "_____"), nil, { spin = function()
            local n = {}
            for i = 1, min(9, #DB.near.A) do n[i] = DB.near.A[i].name end
            if #n > 0 then PG.pick("NRST", n, 1, function(i) dct_set(DB.near.A[i]) end) end end }, not nr and "D" or nil)
        if w then local la, lo = G.ll_txt(w.x, w.z); D.L(101, 95, la, "G", "c"); D.L(101, 109, lo, "G", "c") else D.L(101, 95, "___________", "D", "c"); D.L(101, 109, "___________", "D", "c") end
        local c = DS.crs or (w and G.pos and brg(G.x, G.z, w.x, w.z))
        F("L", 184, 95, c and G.brg_txt(c) or "___{dm}", nil, { num = function() if not w then return nil end return { tmpl = string.sub(G.brg_txt(c or 0), 1, 3), cls = "cdd", done = function(s) DS.crs = (tonumber(s) + G.dec) % 360; PG.fi = 7 end } end })
        Q(237, 111, "Activate?", "r", { ent = function()
            if not w then return end
            NAV.direct_to(w, DS.crs)
            DS.w, DS.crs = nil, nil
            PG.stack = {}
            PG.go(1, 1) end })
    end,
    menu = function() return { { "Cancel Direct-To NAV?", function() NAV.cancel_direct(); PG.stack = {}; PG.go(1, 1) end, not (NAV.dct or NAV.direct) } } end }

-- ------------------------------------------------------------------ Flight plans
PLANS = { t = {} }                                    -- [number 1..19] = { c = comment, {name, x, z, k}, ... }
local PLANS = PLANS
function PLANS.text(p)
    local t = {}
    for i, w in ipairs(p) do t[i] = string.format("%s,%d,%d", DB.clean(w.name), floor(w.x + 0.5), floor(w.z + 0.5)) end
    if #t == 0 then return nil end
    return (p.c and p.c ~= "" and "#" .. (string.gsub(p.c, "[;|#,]", " ")) .. ";" or "") .. table.concat(t, ";")
end
local function known(n, x, z)                         -- the waypoint of the data base that a stored one stands for
    for _, w in ipairs(DB.find("AVNIUM", n)) do if abs(w.x - x) + abs(w.z - z) < 300 then return w end end
    return { name = n, x = x, z = z, k = "U", sym = "I" }
end
function PLANS.load()
    for n = 1, 19 do
        local s = STORE.t[n]
        if s and not PLANS.t[n] then
            local p = { c = string.match(s, "^#([^;]*);") }
            for nm, x, z in string.gmatch(string.gsub(s, "^#[^;]*;", ""), "(%w+),(%-?%d+),(%-?%d+)") do if #p < NAV.MAX then p[#p + 1] = known(nm, tonumber(x), tonumber(z)) end end
            if #p > 0 then PLANS.t[n] = p end
        end
    end
end
function PLANS.save(n) STORE.put(n, PLANS.t[n] and PLANS.text(PLANS.t[n]) or nil) end
function PLANS.numbers() local t = {}; for n = 1, 19 do if PLANS.t[n] then t[#t + 1] = n end end; if SET.fsort == 2 then table.sort(t, function(a, b) return NAV.name_of(PLANS.t[a], PLANS.t[a].c) < NAV.name_of(PLANS.t[b], PLANS.t[b].c) end) end return t end
function PLANS.free() for n = 1, 19 do if not PLANS.t[n] then return n end end MSG("Stored flight plan memory is full") end
local function copy_plan(src, c)
    local n = PLANS.free()
    if not n or #src == 0 then return end
    local pick = n
    PG.win = { title = "COPY FLIGHT PLAN", w = 6, draw = function()
            D.window(6, 2, "COPY FLIGHT PLAN")
            D.wtext(1, 89, "Copy to flight plan " .. string.format("%02d", pick) .. "?", "W", "c"); D.wbar(2, 76, 102, "W"); D.wtext(2, 89, "Yes?", "B", "c")
        end, spin = function(s) pick = clamp(pick + s, 1, 19) end, enter = function()
            PG.win = nil
            local p = { c = c }
            for i, w in ipairs(src) do p[i] = { name = w.name, x = w.x, z = w.z, k = w.k, sym = w.sym } end
            PLANS.t[pick] = p; PLANS.save(pick)
        end }
end
local function activate_plan(n)
    if not PLANS.t[n] then return end
    NAV.set(PLANS.t[n], PLANS.t[n].c)
    if PG.sp ~= "FPL" then PG.sp = "FPL"; PG.cursor, PG.fi = false, 1 end
end
local function look_or_type(w) if w and w.k and w.k ~= "R" then PG.look_at(w.src or w) end end
-- lines of the active plan: { head = text, kind } or { l = leg, i = index }
local function lines()
    local t, seg = {}, "e"
    for i, l in ipairs(NAV.legs) do
        if l.seg ~= seg then
            seg = l.seg
            if seg == "d" then t[#t + 1] = { head = "Departure " .. NAV.dep.name, kind = "dep" } elseif seg == "a" then t[#t + 1] = { head = "Arrival " .. NAV.arr.name, kind = "arr" }
            elseif seg == "p" then t[#t + 1] = { head = "Approach " .. NAV.apr.name, kind = "apr" } end
        end
        t[#t + 1] = { l = l, i = i }
    end
    t[#t + 1] = { blank = true }
    return t
end
local FT_ = { "CUM", "DIS", "DTK", "ESA", "ETA", "ETE" }
local function col(t, i)                               -- the two columns of the plan page
    local l = NAV.legs[i]
    if t == "DTK" then
        if i == NAV.active and NAV.valid and not NAV.dct then return G.brg_txt(NAV.g.dtk) end
        if i == 1 then return "" end
        local c, c2 = NAV.courses(i)
        return G.brg_txt(l.t == "PT" and l.ocrs or (l.t == "AF" and c2 or c))
    end
    if l.t == "HF" or l.t == "HM" then if t == "DIS" then return l.nm and G.dis_txt(l.nm * NM) or "01:00" end end
    local d = (i == NAV.active and NAV.valid and not NAV.dct) and NAV.g.dis or (i > 1 and NAV.length(i) or nil)
    if t == "DIS" then return d and (l.t ~= "PT" and l.t ~= "FM") and G.dis_txt(d) or "" end
    local togo = NAV.togo(i)
    if t == "CUM" then
        if togo then return G.dis_txt(togo) end
        local s = 0
        for k = 2, i do s = s + NAV.length(k) end
        return G.dis_txt(s)
    elseif t == "ETE" then return togo and G.ete_txt(G.gs > 2 and togo / G.gs or nil) or "__:__"
    elseif t == "ETA" then return togo and G.clock_txt(eta_to(togo)) or "__:__"
    elseif t == "ESA" then local m = TER.msa(l.x, l.z); return m and G.alt_txt(m) or "_____{ft}" end
    return ""
end
local RY = { 50.7, 68, 86, 103.3 }
local function remove_proc(kind)
    local r = NAV[kind]
    if r then PG.ask("REMOVE " .. ({ apr = "APPROACH", arr = "ARRIVAL", dep = "DEPARTURE" })[kind], "Remove " .. r.name .. " from FPL?", function() NAV.unload(kind) end) end
end
local function row_leg(i) return lines()[i] end
local function fpl_enter(k, w)                         -- a typed waypoint goes in before line k
    local t = lines()
    local at_ = #NAV.wps + 1
    for i = k, #t do if t[i].l and t[i].l.seg == "e" then at_ = t[i].l.no break elseif t[i].head and t[i].kind ~= "dep" then at_ = (function() for j = i, 1, -1 do if t[j].l and t[j].l.seg == "e" then return t[j].l.no + 1 end end return 1 end)() break end end
    if t[k] and t[k].l and t[k].l.seg ~= "e" and t[k].l.seg ~= nil then MSG("Invalid FPL modification") return end
    if NAV.insert(at_, w) then PG.fi = PG.fi + 1 end
end
local function activate_leg(i)
    local l = NAV.legs[i]
    if not l then return end
    local f = NAV.legs[i - 1]
    PG.win = { w = 6, draw = function()
            D.window(6, 3, "ACTIVATE LEG")
            D.wtext(1, 89, (l.t == "HF" or l.t == "HM") and "Holding Pattern" or (l.t == "PT" and "Procedure Turn" or (l.t == "AF" and "DME Arc" or "Fly Leg")), "G", "c")
            if l.t == "HF" or l.t == "HM" then D.wsym(2, 68, l.dir > 0 and "WXY" or "abc", "M"); D.wtext(2, 92, l.src and l.src.name or l.name, "G")
            else if f then D.wtext(2, 72, f.name, "G", "r") end; D.wsym(2, 86, "qr", "M"); D.wtext(2, 102, l.t == "PT" and "turn" or l.name, "G") end
            D.wbar(3, 108, 172, "W"); D.wtext(3, 170, "Activate?", "B", "r")
        end, spin = function() end, enter = function() PG.win = nil; NAV.activate(i); PG.go(1, 1) end }
    if i == 1 or l.t == "FA" then PG.win.enter = function() PG.win = nil; NAV.activate(i, NAV.present(), true); PG.go(1, 1) end end
end
PG.activate_leg = activate_leg
local function bracket(rows)                           -- magenta arrow from the fix behind to the one ahead; rows: line on the page -> leg index
    local a, b
    if NAV.active > 0 and not NAV.dct then for k = 1, 4 do if rows[k] == NAV.active - 1 then a = k elseif rows[k] == NAV.active then b = k end end end
    local key = (a or 0) .. ":" .. (b or 0) .. (NAV.direct and "d" or "")
    if PG.brk ~= key then
        PG.brk = key
        RAS.clear(); RAS.clip(58, 41, 240, 114)
        if b then
            local y1 = NAV.direct and RY[b] or (a and RY[a] or 42)
            if a and not NAV.direct then RAS.pline("M", 63, y1, 67, y1) end
            RAS.pline("M", 63, y1, 63, RY[b]); RAS.pline("M", 63, RY[b], 66, RY[b])
        elseif a and NAV.active > 0 and not NAV.direct then RAS.pline("M", 63, RY[a], 67, RY[a]); RAS.pline("M", 63, RY[a], 63, 113) end
        RAS.show()
    end
    D.used.ras = 1
    if b then D.sym(65.5, RY[b], "i", "M") end
end
local function plan_menu()
    local sel = PG.cursor and row_leg(PG.fi - 1)
    local has = #NAV.legs > 0
    return { { "Activate Leg?", function() if sel and sel.l then activate_leg(sel.i) end end, not (sel and sel.l) }, { "Crossfill?", nothing, true },
        { "Copy Flight Plan?", function() copy_plan(NAV.wps, NAV.comment) end, #NAV.wps == 0 },
        { "Invert Flight Plan?", function() PG.ask("INVERT FLIGHT PLAN", "Invert active flight plan?", NAV.invert) end, #NAV.wps < 2 },
        { "Delete Flight Plan?", function() PG.ask("DELETE FLIGHT PLAN", { "Delete all waypoints in", "flight plan?" }, function() NAV.set({}, nil) end) end, not has },
        { "Select Approach?", function() PG.open("PAPR", true, 2) end }, { "Select Arrival?", function() PG.open("PARR", true, 2) end }, { "Select Departure?", function() PG.open("PDEP", true, 2) end },
        { "Remove Approach?", function() remove_proc("apr") end, not NAV.apr }, { "Remove Arrival?", function() remove_proc("arr") end, not NAV.arr }, { "Remove Departure?", function() remove_proc("dep") end, not NAV.dep },
        { "Closest Point of FPL?", function() PG.closest() end, #NAV.wps < 2 }, { NAV.ptk and "Cancel Parallel Track?" or "Parallel Track?", function() if NAV.ptk then NAV.offset(nil) else PG.parallel() end end, not has },
        { "Change Fields?", PG.change }, { "Restore Defaults?", function() SET.defaults("fp") end } }
end
PG.def.FPL = { lay = "FPL", name = "FPL", pages = { 2, 1 }, fi = 2, enter = function() RAS_USER = "FPL"; PG.brk = nil; RAS.blank() end,
    small = function(s) if s > 0 then PG.sp = "CAT"; PG.cursor, PG.fi, PG.brk = false, 1, nil; RAS.blank(); PG.def.CAT.enter() end end,
    draw = function()
        D.S(T, 5, "ACTIVE FLIGHT PLAN", "W", "c")
        D.L(64, 18.7, "00", "G")
        local cm = NAV.name_of(NAV.wps, NAV.comment)
        F("L", 88, 18.7, cm ~= "" and cm or "_____ / _____", nil, { id = { free = true, max = 15, set = "", done = function(s) NAV.comment = s ~= "" and s or nil end } })
        D.S(62, 34, "WAYPOINT", "C"); LB(158, 34, "fp1", FT_); LB(214, 34, "fp2", FT_)
        local t = lines()
        local shown = {}
        PG.list("FPL", #t, 4, 1, function(i, k)
            local q, y = t[i], RY[k]
            if q.head then
                local on = PG.here({ clr = function() remove_proc(q.kind) end, ent = function() PG.open(({ apr = "PAPR", arr = "PARR", dep = "PDEP" })[q.kind], true, 2) end })
                if on and D.blink then D.bar(61, 234, y, "C"); D.L(64, y, q.head, "K") else D.L(64, y, q.head, "C") end
            elseif q.blank then
                F("L", 70, y, "_____", nil, { id = { set = "AVNIUM", done = function(w) fpl_enter(i, w) end } })
            else
                local l = q.l
                shown[k] = q.i
                local e = l.seg == "e"
                F("L", 70, y, l.name, nil, { id = e and { set = "AVNIUM", done = function(w) fpl_enter(i, w) end } or nil, ent = function() look_or_type(l) end,
                    clr = function()
                        if not e then return remove_proc(l.seg == "p" and "apr" or (l.seg == "a" and "arr" or "dep")) end
                        PG.ask("REMOVE WAYPOINT", "Remove " .. l.name .. "?", function() NAV.remove(l.no) end)
                    end })
                if l.sfx then D.S(71 + D.len(l.name) * 6.95, y + 1.5, SFX[l.sfx], "M") end
                D.L(182, y, col(SET.f.fp1, q.i), "G", "r"); D.L(233, y, col(SET.f.fp2, q.i), "G", "r")
            end
        end)
        bracket(shown)
    end,
    enter_key = nothing, menu = plan_menu,
    direct = function()                                -- Direct-to on a line: to that waypoint; twice: the leg to it
        local q = PG.cursor and row_leg(PG.fi - 1)
        if q and q.l then return q.l, q.i end
    end }

-- catalog
local function cat_line() local t = PLANS.numbers(); return PG.cursor and t[PG.fi] or nil end
local function edit_plan(n) PG.plan = n; PG.sp = "FPLS"; PG.cursor, PG.fi, PG.brk = true, 1, nil; RAS.blank() end
PG.def.CAT = { lay = "CAT", name = "FPL", pages = { 2, 2 }, enter = function() RAS_USER = "CAT"; RAS.blank() end,
    small = function(s) if s < 0 then PG.sp = "FPL"; PG.cursor, PG.fi, PG.brk = false, 1, nil end end,
    draw = function()
        local t = PLANS.numbers()
        D.L(127, 21, string.format("%d", #t), "G", "r"); D.L(211, 21, string.format("%d", 19 - #t), "G", "r")
        if #t == 0 then D.L(66, 50.7, "No Flight Plans", "D") end
        PG.list("CAT", #t, 4, 1, function(i, k)
            local n = t[i]
            ROW(RY[k], string.format("%02d  %s", n, NAV.name_of(PLANS.t[n], PLANS.t[n].c)), { ent = function() edit_plan(n) end,
                clr = function() PG.ask("DELETE FLIGHT PLAN", string.format("Delete flight plan %02d?", n), function() PLANS.t[n] = nil; PLANS.save(n) end) end }, nil, 61, 235)
        end)
    end,
    menu = function()
        local n = cat_line()
        return { { "Activate Flight Plan?", function() activate_plan(n) end, not n }, { "Invert & Activate FPL?", function() activate_plan(n); NAV.invert() end, not n },
            { "Create New Flight Plan?", function() local k = PLANS.free(); if k then edit_plan(k) end end }, { "Crossfill?", nothing, true },
            { "Copy Flight Plan?", function() copy_plan(PLANS.t[n], PLANS.t[n].c) end, not n }, { "Delete Flight Plan?", function() PG.ask("DELETE FLIGHT PLAN", string.format("Delete flight plan %02d?", n), function() PLANS.t[n] = nil; PLANS.save(n) end) end, not n },
            { "Delete All Flight Plans?", function() PG.ask("DELETE ALL", "Delete all stored flight plans?", function() for k = 1, 19 do if PLANS.t[k] then PLANS.t[k] = nil; PLANS.save(k) end end end) end },
            { SET.fsort == 2 and "Sort List By Number?" or "Sort List By Comment?", function() SET.fsort = SET.fsort == 2 and 1 or 2; SAVE("u") end } }
    end }
-- a stored plan being edited
PG.def.FPLS = { lay = "FPL", name = "FPL", pages = { 2, 2 }, enter = function() RAS_USER = "FPL"; RAS.blank() end,
    draw = function()
        local n = PG.plan or 1
        local p = PLANS.t[n] or {}
        D.S(T, 5, "FLIGHT PLAN", "W", "c")
        D.L(64, 18.7, string.format("%02d", n), "G")
        F("L", 88, 18.7, NAV.name_of(p, p.c) ~= "" and NAV.name_of(p, p.c) or "_____ / _____", nil, { id = { free = true, max = 15, set = "", done = function(s) if PLANS.t[n] then PLANS.t[n].c = s ~= "" and s or nil; PLANS.save(n) end end } })
        D.S(62, 34, "WAYPOINT", "C"); D.S(158, 34, "DTK", "C", "c"); D.S(214, 34, "DIS", "C", "c")
        PG.list("FPLS", #p + 1, 4, 1, function(i, k)
            local w, y = p[i], RY[k]
            F("L", 70, y, w and w.name or "_____", nil, { id = { set = "AVNIUM", done = function(q)
                if #p >= NAV.MAX then MSG("FPL is full - remove unnecessary waypoints") return end
                PLANS.t[n] = p; table.insert(p, i, q); PLANS.save(n); PG.fi = PG.fi + 1 end }, ent = function() if w then look_or_type(w) end end,
                clr = w and function() PG.ask("REMOVE WAYPOINT", "Remove " .. w.name .. "?", function() table.remove(p, i); if #p == 0 then PLANS.t[n] = nil end PLANS.save(n) end) end or nil })
            if w and i > 1 then local f = p[i - 1]; D.L(182, y, G.brg_txt(brg(f.x, f.z, w.x, w.z)), "G", "r"); D.L(233, y, G.dis_txt(dist(f.x, f.z, w.x, w.z)), "G", "r") end
        end)
    end,
    clr = function() PG.sp = "CAT"; PG.cursor, PG.fi = false, 1 return true end,
    crsr = function() if PG.cursor then PG.sp = "CAT"; PG.cursor, PG.fi = false, 1 else PG.cursor, PG.fi = true, 2 end end,
    menu = function()
        local n = PG.plan or 1
        local none = not PLANS.t[n]
        return { { "Activate Flight Plan?", function() activate_plan(n) end, none }, { "Crossfill?", nothing, true }, { "Copy Flight Plan?", function() copy_plan(PLANS.t[n], PLANS.t[n].c) end, none },
            { "Invert Flight Plan?", function() local p, t = PLANS.t[n], { c = nil }; for i = #p, 1, -1 do t[#t + 1] = p[i] end PLANS.t[n] = t; PLANS.save(n) end, none },
            { "Delete Flight Plan?", function() PG.ask("DELETE FLIGHT PLAN", { "Delete all waypoints in", "flight plan?" }, function() PLANS.t[n] = nil; PLANS.save(n); PG.sp = "CAT"; PG.cursor = false end) end, none } }
    end }

-- closest point of the plan to a waypoint
function PG.closest()
    local ref
    PG.CP = {}
    PG.open("CPT", true, 1)
end
PG.def.CPT = { lay = "LIST", name = "FPL", pages = { 2, 1 }, enter = function() RAS_USER = nil; RAS.blank() end,
    draw = function()
        D.S(T, 6, "CLOSEST POINT OF FPL", "W", "c")
        local c = PG.CP
        D.S(66, 32, "FROM", "C"); D.S(66, 56, "BRG", "C"); D.S(66, 78, "DIS", "C")
        F("L", 100, 32, PG.ent and PG.ent.hit and PG.ent.hit.name or (c.w and c.w.name) or "_____", nil, { id = { set = "AVNIUM", done = function(w) c.w = w; c.p = NAV.closest(w); if not c.p then MSG("Invalid closest pt of FPL") end PG.fi = 2 end } })
        D.L(100, 56, c.p and G.brg_txt(c.p.brg) or "___{dm}", "G"); D.L(100, 78, G.dis_txt(c.p and c.p.d or nil), "G")
        Q(230, 102, "Load?", "r", { ent = function()
            if not c.p then return end
            local n = string.sub(c.w.name, 1, 4)
            for k = 0, 99 do local s = string.sub(n, 1, 5 - #tostring(k)) .. k; if not DB.usr_find(s) then n = s break end end
            local w = DB.usr_add(n, c.p.x, c.p.z, c.w.name)
            if w then NAV.insert(c.p.no, w) end
            PG.back() end }, not c.p)
    end }
function PG.parallel()
    local o, side = 1, 1
    local f = 1
    PG.win = { w = 5, draw = function()
            D.window(5, 3, "PARALLEL TRACK")
            D.wtext(1, 12, "OFFSET", "C"); D.wtext(2, 12, "DIRECTION", "C")
            if f == 1 and D.blink then D.wbar(1, 104, 132, "G") end
            D.wtext(1, 106, string.format("%02d{nm}", o), f == 1 and D.blink and "K" or "G")
            if f == 2 and D.blink then D.wbar(2, 104, 144, "G") end
            D.wtext(2, 106, side > 0 and "Right" or "Left", f == 2 and D.blink and "K" or "G")
            if f == 3 then D.wbar(3, 88, 154, "W") end
            D.wtext(3, 152, "Activate?", f == 3 and "B" or "W", "r")
        end, spin = function(s) if f == 1 then o = clamp(o + s, 1, 99) elseif f == 2 then side = -side end end, move = function(s) f = clamp(f + s, 1, 3) end,
        enter = function() if f < 3 then f = f + 1 else PG.win = nil; NAV.offset(o * side) end end }
end

-- ------------------------------------------------------------------ Procedures
PG.def.PROC = { lay = "PROC", name = "PROC", pages = { 1, 1 }, fi = 1,
    draw = function()
        local a = NAV.apr
        local before = a and not (NAV.leg() and NAV.leg().seg == "p" and (NAV.leg().sfx == "ma" and NAV.g.ahead and NAV.g.ahead < 0))
        ROW(22, "Activate Vector-To-Final?", { ent = function() if a then PG.start_apr(a.p, a.p.trans[1]) end end }, not a, 61, 237)
        ROW(38.5, "Activate Approach?", { ent = function() if a then
            local l = NAV.leg()
            if l and l.seg == "p" and not NAV.dct and before then PG.ask("RESTART APPROACH", { "Are you sure you want to", "discontinue the current", "approach?" }, function() PG.start_apr(a.p, a.tr, a.nohold) end)
            else PG.start_apr(a.p, a.tr, a.nohold) end end end }, not a, 61, 237)
        ROW(55, "Select Approach?", { ent = function() PG.open("PAPR", true, 2) end }, false, 61, 237)
        ROW(72, "Select Arrival?", { ent = function() PG.open("PARR", true, 2) end }, false, 61, 237)
        ROW(88.5, "Select Departure?", { ent = function() PG.open("PDEP", true, 2) end }, false, 61, 237)
    end }
-- loads an approach and flies it from its first fix (vectors: along the final course)
function PG.start_apr(p, tr, nohold)
    local function go(nh)
        local r = PRC.approach(p, tr, nh)
        r.nohold = nh
        if not NAV.load(r) then return end
        local i = NAV.first(r)
        if i then if tr.vtf then NAV.activate(i, nil, false) else NAV.activate(i, NAV.present(), true) end end
        if p.freq then PG.tune(p) end
        PG.stack = {}; PG.go(1, 1)
    end
    if tr.hold and nohold == nil then PG.ask("HOLDING PATTERN", "Fly holding pattern?", function() go(false) end, function() go(true) end) else go(nohold) end
end
function PG.load_apr(p, tr)
    local function go(nh)
        local r = PRC.approach(p, tr, nh)
        r.nohold = nh
        if NAV.load(r) then if p.freq then PG.tune(p) end PG.stack = {}; PG.key_page("FPL") end
    end
    if tr.hold then PG.ask("HOLDING PATTERN", "Fly holding pattern?", function() go(false) end, function() go(true) end) else go() end
end
function PG.tune(p) if abs(G.nav_act - p.freq) > 0.004 then G.nav_sby = p.freq end end
