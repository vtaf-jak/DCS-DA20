-- GNS 430W: waypoint pages (airport, runway, frequency, approach, arrival, departure, intersection, NDB, VOR, user), nearest pages
local NM, FT = 1852.0, 0.3048
local floor, abs, max, min, rad = math.floor, math.abs, math.max, math.min, math.rad
local brg, dist, at = DB.brg, DB.dist, DB.at
local F, Q, ROW = PG.F, PG.Q, PG.ROW
local T = 149
PG.wpt = {}                                            -- the waypoint each group of pages shows; it stays until the pilot picks another
local W = PG.wpt
local KIND = { A = "APT", V = "VOR", N = "NDB", I = "INT", U = "USR" }
function PG.look_at(w)
    local p = KIND[w.k or ""]
    if not p then return end
    if w.k == "U" and not DB.usr_find(w.name) then return end
    W[w.k] = w
    PG.open(p, true, 99)                               -- (the last field: Done?)
    PG.look = true
end
local function apt() if not W.A then W.A = DB.near.A[1] or DB.apt[1] end return PG.ent and PG.ent.hit and PG.ent.hit.k == "A" and PG.ent.hit or W.A end
local function done() if PG.look and PG.sp then Q(236, 9, "Done?", "r", { ent = function() PG.look = nil; PG.back() end }) end end
local function head_apt(a, f)
    F("X", 85, 8.5, a and a.name or "_____", nil, { id = { set = "A", done = function(w) W.A = w; if f then f() end end } })
    if a then D.sym(135, 8.5, a.sym, "M"); D.L(143, 8.5, a.kind, "G") end
end
local function wpt_label(n, tot) return "WPT", { 10, n } end
local function apt_menu()
    return { { "Select Next FPL Apt?", function()
                local t, now = {}, 0
                for _, w in ipairs(NAV.wps) do if w.k == "A" and w.src and w.src.rw then t[#t + 1] = w.src; if w.src == W.A then now = #t end end end
                if #t > 0 then W.A = t[now % #t + 1] end end },
             { "Select Destination Apt?", function() for i = #NAV.wps, 1, -1 do local w = NAV.wps[i]; if w.k == "A" and w.src and w.src.rw then W.A = w.src return end end end } }
end

-- ------------------------------------------------------------------ airport
PG.def.APT = { lay = "APT", name = "WPT", pages = { 10, 1 }, menu = apt_menu,
    draw = function()
        local a = apt()
        head_apt(a)
        if not a then return end
        PRC.want(a)
        DB.place(a)
        F("L", 63, 37, string.sub(a.long, 1, 25), nil, { id = { set = "A", what = "long", pad = 24, done = function(w) W.A = w end } })
        F("L", 63, 50.6, string.sub(a.city, 1, 25), nil, { id = { set = "A", what = "city", pad = 24, done = function(w) W.A = w end } })
        local la, lo = G.ll_txt(a.x, a.z)
        D.L(107, 80, la, "G", "c"); D.L(107, 91.6, lo, "G", "c")
        D.L(195, 85, G.alt_txt(MAP.elev(a)), "G", "r")
        D.L(218, 80, "Avgas", "G", "c"); D.L(218, 91.6, "Jet", "G", "c")
        D.L(94, 109.5, PRC.best(a), "G", "c"); D.L(158.5, 109.5, #a.freqs > 0 and "Yes" or "No", "G", "c")
        local s = DB.airspace_at(a.x, a.z)
        D.L(224, 109.5, s and s.cls or "", "G", "c")
        done()
    end }
local SURF = { ASPHALT = "HARD", CONCRETE = "HARD", HARD = "HARD", TURF = "TURF", DIRT = "DIRT", GRAVEL = "GRAVEL" }
PG.rw_i, PG.rw_r = 1, 9
local rwy_v
local function rwy_map(a, r)
    local key = a.name .. PG.rw_r .. PG.rw_i
    if rwy_v and rwy_v.key == key then return end
    local rng = MAP.R[PG.rw_r]
    rwy_v = GEO.view(a.x, a.z, 111, 67, 0, 99 / (rng * NM)); rwy_v.key = key
    RAS.clear(); RAS.clip(60, 18, 163, 117)
    GEO.draw(rwy_v, { { "W", "W" }, { "V", "W", 1 }, { "C", "B", 1 }, { "B", "B", 1 }, { "A", "A", 1 }, { "T", "N", 1, 2, 1 } })
    for _, q in ipairs(a.rw or {}) do
        local x1, y1 = GEO.project(rwy_v, q.x1, q.z1); local x2, y2 = GEO.project(rwy_v, q.x2, q.z2)
        RAS.pline("L", x1, y1, x2, y2, q == (r and r.r) and 3 or 2)
    end
    RAS.show()
end
PG.def.RWY = { lay = "RWY", name = "WPT", pages = { 10, 2 }, menu = apt_menu, enter = function() RAS_USER = "RWY"; RAS.blank(); rwy_v = nil end,
    rng = function(s) PG.rw_r = clamp(PG.rw_r + s, 5, 12) end,
    draw = function()
        local a = apt()
        head_apt(a, function() PG.rw_i = 1 end)
        if not a then return end
        PG.rw_i = clamp(PG.rw_i, 1, max(1, #a.rwys))
        local r = a.rwys[PG.rw_i]
        F("L", 169, 37, r and r.name or "_____", nil, { spin = function()
            local n = {}
            for i, q in ipairs(a.rwys) do n[i] = q.name end
            if #n > 0 then PG.pick("RUNWAY", n, PG.rw_i, function(i) PG.rw_i = i end) end end })
        if r then
            D.L(168, 66, string.format("%d{ft}", floor(r.len / FT / 10 + 0.5) * 10), "G"); D.L(236, 79, string.format("x %d{ft}", floor((r.wid or 45) / FT + 0.5)), "G", "r")
            D.L(168, 93, SURF[r.surf or "HARD"] or "HARD", "G"); D.L(168, 108, r.lit == false and "NO LIGHTS" or "FULL TIME", "G")
        else D.L(168, 66, "No Data", "D") end
        rwy_map(a, r)
        D.used.ras = 1
        local v = rwy_v
        for _, q in ipairs(a.rw or {}) do
            for e = 1, 2 do
                local c = brg(q["x" .. 3 - e], q["z" .. 3 - e], q["x" .. e], q["z" .. e])
                local X, Y = GEO.project(v, at(q["x" .. e], q["z" .. e], c, 8 / v.k))
                local n = q["n" .. e]
                local w = #n * 3.1 + 1
                if X - w > 61 and X + w < 162 and Y > 23 and Y < 104 then D.bar(X - w, X + w, Y, "W", true); D.S(X + 0.3, Y + 0.2, n, "K", "c") end
            end
        end
        D.sym(111, 62, a.sym, "M"); D.S(111, 53, a.name, "W", "c")
        D.L(63, 111, MAP.rng_txt(MAP.R[PG.rw_r]), "W")
        done()
    end }
PG.def.FREQ = { lay = "FREQ", name = "WPT", pages = { 10, 3 }, menu = apt_menu,
    draw = function()
        local a = apt()
        head_apt(a, function() PG.first.FREQ = 1 end)
        PG.freq_rows("FREQ", a, { 31, 49, 66.6, 84.6, 102 })
        done()
    end }

-- ------------------------------------------------------------------ procedures of the airport. SEL: what is chosen; also opened from the PROC page (PAPR ...)
local SEL = {}
PG.SEL = SEL
local prv
-- small map of a chain of legs in the window x0 .. 173, 18 .. 117
local function preview(key, a, legs)
    if prv and prv.key == key then return prv end
    local x0, x1, z0, z1 = a.x, a.x, a.z, a.z
    for _, l in ipairs(legs) do
        if l.t ~= "HM" and not l.missed then x0, x1, z0, z1 = min(x0, l.x), max(x1, l.x), min(z0, l.z), max(z1, l.z) end
        if l.missed == 2 then x0, x1, z0, z1 = min(x0, l.x), max(x1, l.x), min(z0, l.z), max(z1, l.z) end
        if l.t == "VTF" then local x, z = at(l.x, l.z, l.crs + 180, 6 * NM); x0, x1, z0, z1 = min(x0, x), max(x1, x), min(z0, z), max(z1, z) end
        if l.t == "PT" then local x, z = at(l.x, l.z, l.ocrs, 6 * NM); x0, x1, z0, z1 = min(x0, x), max(x1, x), min(z0, z), max(z1, z) end
    end
    local k = min(80 / max(4000, x1 - x0), 88 / max(4000, z1 - z0))
    local v = GEO.view((x0 + x1) / 2, (z0 + z1) / 2, 116.5, 69, 0, k)
    prv = v; v.key = key
    RAS.clear(); RAS.clip(60, 18, 173, 117)
    GEO.draw(v, { { "W", "W" }, { "V", "W", 1 } })
    for _, q in ipairs(a.rw or {}) do local X, Y = GEO.project(v, q.x1, q.z1); local X2, Y2 = GEO.project(v, q.x2, q.z2); RAS.pline("L", X, Y, X2, Y2, 2) end
    for i, l in ipairs(legs) do
        local f = legs[i - 1]
        if l.missed then if l.t ~= "HM" and f then local X, Y = GEO.project(v, f.x, f.z); local X2, Y2 = GEO.project(v, l.x, l.z); RAS.pline("L", X, Y, X2, Y2, 1, 2, 2) else MAP.leg(v, l, f, "L") end
        elseif i > 1 or l.t ~= "TF" then MAP.leg(v, l, f, "L") end
    end
    RAS.show()
    -- names of the fixes, not over one another
    v.t = {}
    local box = {}
    for _, l in ipairs(legs) do
        if l.t ~= "HF" and l.t ~= "HM" and l.t ~= "PT" and l.t ~= "FA" then
            local X, Y = GEO.project(v, l.x, l.z)
            local w = #l.name * 3.05
            for _, dy in ipairs({ -8, 8 }) do
                local ok = X - w > 60 and X + w < 173 and Y + dy > 21 and Y + dy < 114
                for _, b in ipairs(box) do if X - w < b[2] and X + w > b[1] and abs(Y + dy - b[3]) < 7 then ok = false end end
                if ok then box[#box + 1] = { X - w, X + w, Y + dy }; v.t[#v.t + 1] = { X, Y, l, Y + dy } break end
                if dy == 8 then v.t[#v.t + 1] = { X, Y, l } end
            end
        end
    end
    return v
end
local function show_preview(v)
    D.used.ras = 1
    for _, q in ipairs(v.t) do
        if q[1] > 63 and q[1] < 170 and q[2] > 22 and q[2] < 114 then D.sym(q[1], q[2], q[3].sym or "H", q[3].k == "A" and "M" or "C") end
        if q[4] then D.S(q[1], q[4], q[3].name, "W", "c") end
    end
end
local function loading() D.bar(66, 116, 26, "W"); D.S(91, 26, "LOADING...", "K", "c") end
local function names(t, f) local n = {}; for i, q in ipairs(t) do n[i] = f and f(q) or q.name end return n end
local function sel_apt()                                  -- airport for the procedure pages: destination of the plan first
    for i = #NAV.wps, 1, -1 do local w = NAV.wps[i]; if w.k == "A" and w.src and w.src.rw then return w.src end end
    return nil
end
local function apr_page(from_proc)
    local a = apt()
    head_apt(a, function() SEL.p, SEL.t = 1, 1 end)
    if not a then return end
    local t = PRC.want(a)
    if not t then loading(); D.used.ras = 0 return end
    if SEL.a ~= a then SEL.a, SEL.p, SEL.t = a, 1, 1 end
    local p = t[clamp(SEL.p or 1, 1, max(1, #t))]
    if not p then D.L(179, 37, "NONE", "G"); D.L(179, 79, "NONE", "G"); RAS.blank(); prv = nil return end
    local tr = p.trans[clamp(SEL.t or 1, 1, #p.trans)]
    F("L", 179, 37, p.name .. (p.gps and "{gs}" or ""), nil, { spin = function() PG.pick("APR", names(t, function(q) return q.name .. (q.gps and "{gs}" or "") end), SEL.p or 1, function(i) SEL.p, SEL.t = i, 1; PG.fi = 3 end) end, ent = function() PG.fi = 3 end })
    D.L(179, 51, p.kind == "RNAV" and (p.gp <= 3.55 and "LPV" or "LNAV+V") or (p.freq and string.format("%.2f", p.freq) or ""), "G")
    F("L", 179, 79, tr.name, nil, { spin = function() PG.pick("TRANS", names(p.trans, function(q) return q.vtf and q.name or string.format("%-6s IA", q.name) end), SEL.t or 1, function(i) SEL.t = i; PG.fi = 4 end) end, ent = function() PG.fi = 4 end })
    Q(236, 98, "Load?", "r", { ent = function() PG.warn_gps(p, function() PG.load_apr(p, tr) end) end })
    Q(236, 111, "Activate?", "r", { ent = function() PG.warn_gps(p, function() PG.start_apr(p, tr) end) end })
    show_preview(preview("A" .. a.name .. p.name .. tr.name, a, PRC.approach(p, tr).legs))
end
-- an ILS is flown on the VLOC receiver: the unit says so once when it is loaded
function PG.warn_gps(p, go)
    if p.kind ~= "ILS" then return go() end
    PG.ask("NOT APPROVED FOR GPS", { "GPS guidance is for", "monitoring only.", "Load approach?" }, go)
end
local function arr_page()
    local a = apt()
    head_apt(a, function() SEL.ar, SEL.at = 1, 0 end)
    if not a then return end
    local t = PRC.arrivals(a)
    if SEL.aa ~= a then SEL.aa, SEL.ar, SEL.at = a, 1, 0 end
    local d = t[clamp(SEL.ar or 1, 1, max(1, #t))]
    if not d then for _, y in ipairs({ 33, 61, 89 }) do D.L(179, y, "NONE", "G") end RAS.blank(); prv = nil return end
    local tr = d.trans[SEL.at or 0]
    F("L", 179, 33, d.name, nil, { spin = function() PG.pick("ARRIVAL", names(t), SEL.ar, function(i) SEL.ar, SEL.at = i, 0; PG.fi = 3 end) end, ent = PG.next_field })
    F("L", 179, 61, tr and tr.name or "NONE", nil, { spin = function() local n = names(d.trans); table.insert(n, 1, "NONE"); PG.pick("TRANS", n, (SEL.at or 0) + 1, function(i) SEL.at = i - 1; PG.fi = 4 end) end, ent = PG.next_field })
    F("L", 179, 89, "ALL", nil, { spin = function() PG.pick("RUNWAY", { "ALL" }, 1, function() PG.fi = 5 end) end, ent = PG.next_field })
    local r = PRC.arrival(d, tr, d.rwys[1])
    Q(236, 109, "Load?", "r", { ent = function() if NAV.load(PRC.arrival(d, tr, d.rwys[1])) then PG.stack = {}; PG.key_page("FPL") end end })
    show_preview(preview("S" .. a.name .. d.name .. (tr and tr.name or ""), a, r.legs))
end
local function dep_page()
    local a = apt()
    head_apt(a, function() SEL.dr, SEL.dw, SEL.dt = 1, 1, 0 end)
    if not a then return end
    local t = PRC.departures(a)
    if SEL.da ~= a then SEL.da, SEL.dr, SEL.dw, SEL.dt = a, 1, 1, 0 end
    local d = t[clamp(SEL.dr or 1, 1, max(1, #t))]
    if not d or #d.rwys == 0 then for _, y in ipairs({ 33, 61, 89 }) do D.L(179, y, "NONE", "G") end RAS.blank(); prv = nil return end
    local rw = d.rwys[clamp(SEL.dw or 1, 1, #d.rwys)]
    local tr = d.trans[SEL.dt or 0]
    F("L", 179, 33, d.name, nil, { spin = function() PG.pick("DEP", names(t), SEL.dr, function(i) SEL.dr, SEL.dt = i, 0; PG.fi = 3 end) end, ent = PG.next_field })
    F("L", 179, 61, rw.name, nil, { spin = function() PG.pick("RUNWAY", names(d.rwys), SEL.dw, function(i) SEL.dw = i; PG.fi = 4 end) end, ent = PG.next_field })
    F("L", 179, 89, tr and tr.name or "NONE", nil, { spin = function() local n = names(d.trans); table.insert(n, 1, "NONE"); PG.pick("TRANS", n, (SEL.dt or 0) + 1, function(i) SEL.dt = i - 1; PG.fi = 5 end) end, ent = PG.next_field })
    local r = PRC.departure(d, rw, tr)
    Q(236, 109, "Load?", "r", { ent = function() if NAV.load(PRC.departure(d, rw, tr)) then PG.stack = {}; PG.key_page("FPL") end end })
    show_preview(preview("D" .. a.name .. d.name .. rw.name .. (tr and tr.name or ""), a, r.legs))
end
local function ras_page() RAS_USER = "PRV"; RAS.blank(); prv = nil end
PG.def.APR = { lay = "APR", name = "WPT", pages = { 10, 4 }, menu = apt_menu, draw = apr_page, enter = ras_page }
PG.def.ARR = { lay = "ARR", name = "WPT", pages = { 10, 5 }, menu = apt_menu, draw = arr_page, enter = ras_page }
PG.def.DEP = { lay = "DEP", name = "WPT", pages = { 10, 6 }, menu = apt_menu, draw = dep_page, enter = ras_page }
local function from_plan(which)
    ras_page()
    local a
    if which == "dep" then for _, w in ipairs(NAV.wps) do if w.k == "A" and w.src and w.src.rw then a = w.src break end end; if not a then a = DB.near.A[1] end
    else
        a = NAV.apr and which == "apr" and NAV.apr.apt or sel_apt()
        -- flying direct to an airport, or no plan: that one, or the nearest
        if NAV.dct and NAV.dct.k == "A" and NAV.dct.src and NAV.dct.src.rw then a = NAV.dct.src end
        if not a then a = DB.near.A[1] end
    end
    if a and W.A ~= a then W.A = a end
end
PG.def.PAPR = { lay = "APR", name = "WPT", pages = { 10, 4 }, menu = apt_menu, draw = apr_page, enter = function() from_plan("apr") end }
PG.def.PARR = { lay = "ARR", name = "WPT", pages = { 10, 5 }, menu = apt_menu, draw = arr_page, enter = function() from_plan("arr") end }
PG.def.PDEP = { lay = "DEP", name = "WPT", pages = { 10, 6 }, menu = apt_menu, draw = dep_page, enter = function() from_plan("dep") end }

-- ------------------------------------------------------------------ intersection, NDB, VOR
local function pick(k, set)
    if not W[k] then W[k] = DB.near[k][1] end
    local h = PG.ent and PG.ent.hit
    return h and h.k == k and h or W[k]
end
local function var_txt() local d = floor(abs(G.dec) + 0.5); return (G.dec >= 0 and "E" or "W") .. string.format("%03d~", d) end
PG.def.INT = { lay = "INT", name = "WPT", pages = { 10, 7 },
    draw = function()
        local w = pick("I")
        F("X", 85, 8.5, w and w.name or "_____", nil, { id = { set = "I", done = function(q) W.I = q end } })
        if not w then D.L(63, 37, "NO DATA", "D") return end
        DB.place(w)
        D.sym(152, 8.5, "H", "C")
        D.L(63, 37, w.reg, "G")
        local la, lo = G.ll_txt(w.x, w.z)
        D.L(110, 70, la, "G", "c"); D.L(110, 83, lo, "G", "c")
        local v, vd = nil, 1e12
        for _, q in ipairs(DB.vor) do local d = dist(q.x, q.z, w.x, w.z); if d < vd then v, vd = q, d end end
        if v then
            D.L(113, 104.5, v.name, "G"); D.L(196, 104.5, G.brg_txt(brg(v.x, v.z, w.x, w.z)), "G", "r"); D.L(236, 104.5, G.dis_txt(vd), "G", "r")
        end
        done()
    end }
local function beacon(k)
    local w = pick(k)
    F("X", 85, 8.5, w and w.name or "_____", nil, { id = { set = k, done = function(q) W[k] = q end } })
    if not w then D.L(63, 37.6, "NO DATA", "D") return end
    DB.place(w)
    D.sym(131, 8.5, w.sym, k == "V" and "C" or "M")
    D.L(139, 8.5, k == "V" and "High Alt." or "", "G")
    F("L", 63, 37.6, string.sub(w.long ~= "" and w.long or w.name, 1, 25), nil, { id = { set = k, what = "long", pad = 24, done = function(q) W[k] = q end } })
    F("L", 63, 51.7, string.sub(w.city, 1, 25), nil, { id = { set = k, what = "city", pad = 24, done = function(q) W[k] = q end } })
    D.L(63, 65.8, w.reg, "G")
    if k == "V" then D.S(178, 66.5, "VAR", "C"); D.L(236, 66, var_txt(), "G", "r") end
    local la, lo = G.ll_txt(w.x, w.z)
    D.L(110, 96, la, "G", "c"); D.L(110, 109, lo, "G", "c")
    F("L", 206, 96, k == "V" and string.format("%.2f", w.freq) or string.format("%.1f", w.freq * 1000), "c", { ent = function() if k == "V" then PG.fq_use({ "", w.freq, "V" }) end end })
    done()
end
PG.def.NDB = { lay = "NDB", name = "WPT", pages = { 10, 8 }, draw = function() beacon("N") end }
PG.def.VOR = { lay = "VOR", name = "WPT", pages = { 10, 9 }, draw = function() beacon("V") end }

-- ------------------------------------------------------------------ user waypoints. N: the one on the page while it is made or changed
local N = {}
local function near_ref(x, z, not_) local b, bd = nil, 1e12; for _, l in ipairs({ DB.vor, DB.apt }) do for _, q in ipairs(l) do local d = dist(q.x, q.z, x, z); if q ~= not_ and d < bd then b, bd = q, d end end if b and bd < 100 * NM then break end end return b end
local function load_user(w)
    N = { w = w, name = w and w.name or nil, x = w and w.x, z = w and w.z }
    if w then
        N.r1 = w.r1 and DB.find("AVNIU", w.r1)[1] or near_ref(w.x, w.z)
        N.r2 = w.r2 and DB.find("AVNIU", w.r2)[1] or near_ref(w.x, w.z, N.r1)
    end
end
function PG.new_user(x, z, name)
    load_user(nil)
    N.name, N.x, N.z = name or DB.usr_auto(), x, z
    N.r1 = near_ref(x, z); N.r2 = near_ref(x, z, N.r1)
    N.keep = true
    PG.open("USR", true, 9)
end
local function store_user()
    if not (N.name and N.x) then return end
    local w = DB.usr_find(N.name)
    if N.w and w == N.w or w then
        for _, l in ipairs(NAV.legs) do if l.src == w then MSG("Can't change an active waypoint") return end end
        w.x, w.z, w.r1, w.r2, w.city = N.x, N.z, N.r1 and N.r1.name, N.r2 and N.r2.name, nil
        DB.usr_save(); DB.reindex()
    else w = DB.usr_add(N.name, N.x, N.z, N.r1 and N.r1.name, N.r2 and N.r2.name) end
    if w then load_user(w); W.U = w end
    if PG.sp == "USR" then PG.back() else PG.cursor = false end
end
local function cross()                                    -- position from the two references: radial and distance, or two radials
    if not (N.r1 and N.b1) then return end
    if N.d1 and not (N.r2 and N.b2 and N.by2) then N.x, N.z = at(N.r1.x, N.r1.z, N.b1, N.d1) return end
    if N.r2 and N.b2 then
        local a, b = rad(N.b1), rad(N.b2)
        local s = math.sin(b - a)
        if abs(s) > 0.02 then
            local dx, dz = N.r2.x - N.r1.x, N.r2.z - N.r1.z
            local t = (dx * math.sin(b) - dz * math.cos(b)) / s
            N.x, N.z = N.r1.x + math.cos(a) * t, N.r1.z + math.sin(a) * t
        end
    end
end
local function ll_field(y, lat)
    local la, lo = nil, nil
    if N.x then la, lo = GEO.ll(N.x, N.z) end
    local function num()
        local v = lat and (la or 41) or (lo or 41)
        local h = lat and (v < 0 and "S" or "N") or (v < 0 and "W" or "E")
        v = abs(v)
        local d = floor(v)
        local t = string.format(lat and "%s %02d~%05.2f'" or "%s%03d~%05.2f'", h, d, min(59.99, (v - d) * 60))
        return { tmpl = t, cls = lat and "n dd ad dd " or "ebdd ad dd ", done = function(s)
            local hh, dd, mm = string.match(s, "^(%u)%s*(%d+)~([%d%.]+)'")
            local q = (tonumber(dd) + tonumber(mm) / 60) * ((hh == "S" or hh == "W") and -1 or 1)
            local A, O = la or 41, lo or 41
            if lat then A = q else O = q end
            N.x, N.z = GEO.xz(A, O)
            if N.x then N.r1 = near_ref(N.x, N.z); N.r2 = near_ref(N.x, N.z, N.r1); N.b1, N.b2, N.d1 = nil, nil, nil end
            PG.next_field()
        end }
    end
    local a, b = "_ __~__.__'", "____~__.__'"
    if N.x then a, b = G.ll_txt(N.x, N.z, true) end
    F("L", 110, y, lat and a or b, "c", { num = num })
end
PG.def.USR = { lay = "USR", name = "WPT", pages = { 10, 10 },
    enter = function() if N.keep then N.keep = nil return end if not W.U or not DB.usr_find(W.U.name) then W.U = DB.near.U[1] or DB.usr[1] end load_user(W.U) end,
    draw = function()
        if not N.name and W.U then load_user(W.U) elseif N.w and W.U and N.w ~= W.U and not PG.cursor then load_user(W.U) end
        F("X", 85, 8.5, N.name or "_____", nil, { id = { free = true, set = "", max = 5, done = function(s)
            local w = DB.usr_find(s)
            if w then W.U = w; load_user(w) else local x, z = N.x, N.z; if N.w then x, z = nil, nil end N = { name = s, x = x, z = z } end
            PG.fi = 2 end }, clr = function() if N.w then PG.del_user(N.w) end end })
        if N.w then D.sym(140, 8.5, "I", "C") end
        local function ref(k, y)
            local r = N["r" .. k]
            F("L", 63, y, r and r.name or "_____", nil, { id = { set = "AVNIU", done = function(w) N["r" .. k] = w; N["b" .. k] = nil; if N.x then N["b" .. k] = brg(w.x, w.z, N.x, N.z); if k == 1 then N.d1 = dist(w.x, w.z, N.x, N.z) end end PG.next_field() end },
                clr = function() N.r1 = { name = "P.POS", x = G.x, z = G.z }; N.b1, N.d1 = nil, nil; PG.next_field() end })
            local b = N["b" .. k] or (r and N.x and brg(r.x, r.z, N.x, N.z)) or nil
            F("L", 164, y, b and G.brg1_txt(b) or "___._{dm}", "r", { num = function() if not r then return nil end return { tmpl = string.format("%05.1f", ((b or 0) - G.dec) % 360), cls = "cdd d", done = function(s)
                N["b" .. k] = (tonumber(s) + G.dec) % 360; if k == 2 then N.by2 = true else N.by2 = nil end; if k == 1 and not N.d1 and N.x then N.d1 = dist(r.x, r.z, N.x, N.z) end cross(); PG.next_field() end } end })
            if k == 1 then
                local d = N.d1 or (r and N.x and dist(r.x, r.z, N.x, N.z)) or nil
                F("L", 224, y, d and string.format("%.1f{nm}", d / NM) or "___._{nm}", "r", { num = function() if not r then return nil end return { tmpl = string.format("%05.1f", min(999.9, (d or 0) / NM)), cls = "ddd d", done = function(s)
                    N.d1 = tonumber(s) * NM; N.b1 = N.b1 or b or 0; N.by2 = nil; cross(); PG.next_field() end } end })
            end
        end
        ref(1, 42.4); ref(2, 59.3)
        ll_field(95, true); ll_field(108, false)
        Q(225, 102, N.w and "Modify?" or "Create?", "r", { ent = store_user }, not N.x)
        done()
    end,
    menu = function() return { { "View User Waypoint List?", function() PG.open("ULST", true, 1) end }, { "Delete User Waypoint?", function() PG.del_user(N.w) end, not N.w }, { "Crossfill?", function() end, true } } end }
function PG.del_user(w)
    for _, l in ipairs(NAV.legs) do if l.src == w or l.name == w.name and NAV.same(l, w) then MSG("Waypoint is active and can't be deleted") return end end
    if NAV.dct and NAV.dct.src == w then MSG("Waypoint is active and can't be deleted") return end
    PG.ask("DELETE WAYPOINT", { w.name, "Waypoint is not currently used." }, function() local _, i = DB.usr_find(w.name); if i then DB.usr_del(i) end W.U = nil; N = {} end)
end
PG.def.ULST = { lay = "ULST", name = "WPT", pages = { 10, 10 },
    draw = function()
        D.L(133, 22, string.format("%d", #DB.usr), "G", "r"); D.L(224, 22, string.format("%d", DB.USR_MAX - #DB.usr), "G", "r")
        local n = #DB.usr
        if n == 0 then D.L(70, 44, "No User Waypoints", "D") end
        PG.list("ULST", math.ceil(n / 3), 4, 3, function(i, k)
            for c = 1, 3 do
                local w = DB.usr[(i - 1) * 3 + c]
                if w then F("L", ({ 70, 129, 187 })[c], ({ 44, 64.5, 85, 105.5 })[k], w.name, nil, { ent = function() W.U = w; load_user(w); PG.back() end, clr = function() PG.del_user(w) end,
                    id = { free = true, set = "", max = 5, done = function(s) if DB.usr_find(s) then MSG("Waypoint already exists") else for _, l in ipairs(NAV.legs) do if l.src == w then MSG("Can't change an active waypoint") return end end w.name = s; DB.usr_sort(); DB.usr_save(); DB.reindex() end end } })
                else PG.nf = PG.nf + 1 end
            end
        end)
        if PG.nf > n then PG.nf = n end
    end,
    menu = function() return { { "Delete User Waypoint?", function() local w = DB.usr[PG.fi]; if PG.cursor and w then PG.del_user(w) end end, not (PG.cursor and DB.usr[PG.fi]) },
        { "Delete All User Wpts?", function() PG.ask("DELETE ALL", "Delete all user waypoints?", function()
            for i = #DB.usr, 1, -1 do local w, used = DB.usr[i], false; for _, l in ipairs(NAV.legs) do if l.src == w then used = true end end if not used then table.remove(DB.usr, i) end end
            DB.usr_save(); DB.reindex(); W.U = nil; N = {} end) end, #DB.usr == 0 } } end }

-- ------------------------------------------------------------------ nearest: 25 within 200 NM
local function brg_dis(w) return G.pos and G.brg_txt(brg(G.x, G.z, w.x, w.z)) or "___{dm}", G.dis_txt(G.pos and dist(G.x, G.z, w.x, w.z) or nil) end
PG.def.NAPT = { lay = "NAPT",
    draw = function()
        local t = DB.near.A
        if #t == 0 then D.L(66, 32, "None within 200{nm}", "D") end
        PG.list("NAPT", #t, 3, 2, function(i, k)
            local a = t[i]
            local y, y2 = ({ 32, 62.5, 93 })[k], ({ 45.6, 76, 107 })[k]
            F("L", 65, y, a.name, nil, { ent = function() PG.look_at(a) end, w = a })
            D.sym(107, y, a.sym, "M")
            local b, d = brg_dis(a)
            D.L(148, y, b, "G", "r"); D.L(193, y, d, "G", "r"); D.L(231, y, PRC.best(a), "G", "r")
            local f = a.freqs[1]
            D.L(96, y2, f and "twr" or "___", "G", "r")
            F("L", 159, y2, f and string.format("%.3f", f) or "_______", "r", { ent = function() if f then PG.fq_use({ "", f, "C" }) end end, w = a })
            D.L(164, y2, "rwy", "G"); D.L(231, y2, G.len_txt(a.len), "G", "r")
        end)
    end }
local function near_list(k, title, l1, l4)
    return function()
        D.S(T, 5, title, "W", "c"); D.S(63, 16, l1, "C"); if l4 then D.S(234, 16, l4, "C", "r") end
        local t = DB.near[k]
        if #t == 0 then D.L(66, 32, "None within 200{nm}", "D") end
        PG.list("N" .. k, #t, 5, l4 and k == "V" and 2 or 1, function(i, q)
            local w, y = t[i], ({ 32, 49.7, 68, 85.4, 103.6 })[q]
            F("L", 63, y, w.name, nil, { ent = function() PG.look_at(w) end, w = w })
            D.sym(105, y, w.sym, k == "N" and "M" or "C")
            local b, d = brg_dis(w)
            D.L(148, y, b, "G", "r"); D.L(188, y, d, "G", "r")
            if k == "V" then F("L", 233, y, string.format("%.2f", w.freq), "r", { ent = function() PG.fq_use({ "", w.freq, "V" }) end, w = w })
            elseif k == "N" then D.L(233, y, string.format("%.0f", w.freq * 1000), "G", "r") end
        end)
    end
end
PG.def.NINT = { lay = "NBCN", draw = near_list("I", "NEAREST INTERSECTION", "INT") }
PG.def.NNDB = { lay = "NBCN", draw = near_list("N", "NEAREST NDB", "NDB", "FREQ") }
PG.def.NVOR = { lay = "NBCN", draw = near_list("V", "NEAREST VOR", "VOR", "FREQ") }
PG.def.NUSR = { lay = "NBCN", draw = near_list("U", "NEAREST USER WPTS", "USR") }
-- control centres and flight information: DCS has no such stations, so the names are real and the frequencies are the emergency one
local function centres() -- by distance to their borders (coarse: ring corners), the one the aircraft is in first
    if PG.ct_t and G.t - PG.ct_t < 10 then return PG.ct end
    PG.ct_t = G.t
    local t = {}
    local _, inn = DB.region(G.x, G.z)
    for _, c in ipairs(DB.ctr) do
        local d, bx, bz = 1e12, 0, 0
        for _, r in ipairs(c.rings) do for i = 1, #r, 2 do local q = (r[i] - G.x) ^ 2 + (r[i + 1] - G.z) ^ 2; if q < d then d, bx, bz = q, r[i], r[i + 1] end end end
        t[#t + 1] = { c = c, d = c == inn and 0 or math.sqrt(d), b = brg(G.x, G.z, bx, bz) }
    end
    table.sort(t, function(a, b) return a.d < b.d end)
    PG.ct = t
    return t
end
local function centre_page(title, lab, suffix, freqs)
    return function()
        D.S(T, 5, title, "W", "c"); D.S(62, 17, lab, "C")
        local t = centres()
        PG.ci = clamp(PG.ci or 1, 1, max(1, min(5, #t)))
        local q = t[PG.ci]
        F("L", 64, 31, q and string.format("%d %s", PG.ci, string.sub(q.c.name, 1, 20)) or "_____", nil, { spin = function(s) PG.ci = clamp((PG.ci or 1) + s, 1, max(1, min(5, #t))) end })
        for i, y in ipairs({ 77, 90, 103 }) do
            local f = q and freqs[i]
            if f then F("L", 130, y, string.format("%.3f", f), "r", { ent = function() PG.fq_use({ "", f, "C" }) end }) else D.L(130, y, "_______", "D", "r") end
        end
        D.L(236, 77, q and (q.d < 1 and "___{dm}" or G.brg_txt(q.b)) or "___{dm}", "G", "r"); D.L(236, 97, G.dis_txt(q and q.d or nil), "G", "r")
    end
end
PG.def.NCTR = { lay = "NCTR", draw = centre_page("NEAREST ARTCC", "ARTCC", " CENTER", { 121.5 }) }
PG.def.NFSS = { lay = "NCTR", draw = centre_page("NEAREST FSS", "FSS", " INFORMATION", { 121.5 }) }
local AST = { "Ahead", "Ahead < 2{nm}", "Within 2{nm}", "Inside" }
local function near_asp()
    if PG.as_t and G.t - PG.as_t < 2 then return PG.as end
    PG.as_t = G.t
    local t = {}
    for _, s in ipairs(DB.asp) do
        local d = dist(G.x, G.z, s.x, s.z)
        if d < s.r + 200 * NM and (G.alt_ft < s.hi + 5000) then
            local b = rad(wrap180(brg(G.x, G.z, s.x, s.z) - G.trk))
            local along, off = math.cos(b) * d, abs(math.sin(b)) * d
            local ahead = along > 0 and off < s.r and G.gs > 5
            local tm = ahead and (along - math.sqrt(s.r ^ 2 - off ^ 2)) / G.gs or nil
            local st = d < s.r and 4 or (d < s.r + 2 * NM and (ahead and 2 or 3) or ((ahead and tm < 600) and 1 or nil))
            if st then t[#t + 1] = { s = s, st = st, tm = tm, d = d - s.r } end
        end
    end
    table.sort(t, function(a, b) if a.st ~= b.st then return a.st > b.st end return a.d < b.d end)
    while #t > 9 do table.remove(t) end
    PG.as = t
    return t
end
PG.def.NASP = { lay = "NASP",
    draw = function()
        local t = near_asp()
        if #t == 0 then D.L(66, 25, "None", "D") end
        PG.list("NASP", #t, 3, 1, function(i, k)
            local q = t[i]
            local y = ({ 23, 55, 87 })[k]
            F("L", 65, y, q.s.name, nil, { ent = function() PG.asp = q.s; PG.open("ASP", true, 2) end })
            D.L(72, y + 14, AST[q.st], "G")
            if q.st <= 2 and q.tm then D.L(232, y + 14, G.ete_txt(q.tm), "G", "r") end
        end)
    end }
PG.def.ASP = { lay = "ASP", name = "NRST", pages = { 8, 8 },
    draw = function()
        local s = PG.asp
        if not s then return end
        D.S(60, 9, "CLASS " .. s.cls, "W")
        D.L(63, 22.5, s.name, "G"); D.L(63, 50, s.by, "G")
        F("L", 236, 64, "Frequencies?", "r", { ent = function() W.A = s.apt; PG.open("FREQ", true, 2) end })
        local d = dist(G.x, G.z, s.x, s.z)
        D.L(63, 95, d < s.r and "Inside of" or (d < s.r + 2 * NM and "Within 2{nm}" or "No alarms"), "G"); if d < s.r then D.L(63, 108, "airspace", "G") end
        D.L(233, 94, string.format("%d{ft}{ms}", s.hi), "G", "r"); D.L(233, 109, s.lo and string.format("%d{ft}{ms}", s.lo) or "Surface", "G", "r")
        Q(237, 8, "Done?", "r", { ent = PG.back })
    end }
