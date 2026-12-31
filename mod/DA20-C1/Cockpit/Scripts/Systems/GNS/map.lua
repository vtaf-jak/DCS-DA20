-- GNS 430W: Map page (with panning, measuring, declutter, autozoom), Terrain page, terrain and airspace alerts, Traffic page.
-- The picture (coast, lakes, rivers, roads, railways, borders, legs, runways, airspace) is worked out about once a second in small steps (MAP.step)
-- from a snapshot of the position; symbols and names are placed with the same snapshot, so everything moves together.
MAP = { ri = 11, dcl = 0, fields = true, on = nil }
TER = { ri = 4, v360 = true, avn = true, inh = false }
local MAP, TER = MAP, TER
local NM, FT = 1852.0, 0.3048
local floor, abs, sin, cos, rad, deg, sqrt, max, min = math.floor, math.abs, math.sin, math.cos, math.rad, math.deg, math.sqrt, math.max, math.min
local brg, dist, at = DB.brg, DB.dist, DB.at
-- top to bottom of the page: 500 ft .. 2000 NM
MAP.R = { 500 * FT / NM, 1000 * FT / NM, 1500 * FT / NM, 2000 * FT / NM, 0.5, 0.75, 1, 1.5, 2, 3.5, 5, 10, 15, 20, 35, 50, 100, 150, 200, 350, 500, 1000, 2000 }
local R = MAP.R
TER.R = { 1, 2, 5, 10, 25, 50, 100 }
local clock = os and os.clock
local function rng_txt(r) if r < 0.45 then return string.format("%d{ft}", floor(r * NM / FT + 0.5)) end return (r < 1 and string.format("%.2f", r) or string.format("%g", r)) .. "{nm}" end
MAP.rng_txt = rng_txt

-- Map Setup: greatest range at which a thing is drawn (0: off) and the size of its name (0 none, 1 small, 2 medium, 3 large)
MAP.GROUPS = {
    { "Map", { "orient", "ORIENTATION" }, { "auto", "AUTO ZOOM" }, { "land", "LAND DATA" }, { "avn", "AVTN DATA" } },
    { "Airport", { "aptl", "LARGE APT", 200, 2 }, { "aptm", "MEDIUM APT", 100, 2 }, { "apts", "SMALL APT", 50, 1 } },
    { "NAVAID", { "vor", "VOR", 100, 1 }, { "ndb", "NDB", 15, 1 }, { "int", "INTER- SECTION", 15, 1 } },
    { "Waypoint", { "usr", "USER WPT", 150, 1 }, { "fpl", "FPL WPT", 2000, 1 } },
    { "Line", { "leg", "ACTIVE FPL", 2000 }, { "grid", "LAT/ LONG", 0 } },
    { "Control", { "clsb", "CLASS B TMA", 200 }, { "clsc", "CLASS C TCA", 100 }, { "clsd", "CLASS D", 50 } },
    { "City", { "cityl", "LARGE CITY", 1000, 2 }, { "citym", "MED CITY", 150, 1 }, { "citys", "SMALL CITY", 35, 1 } },
    { "Road", { "fwy", "FREEWAY", 200 }, { "hwy", "NATIONAL HWY", 50 }, { "loc", "LOCAL HWY", 15 } },
    { "Other", { "bord", "STATE/ PROV", 2000 }, { "riv", "RIVER/ LAKE", 500 }, { "rail", "RAIL- ROAD", 15 }, { "wind", "WIND VECTOR", 0 } },
}
function MAP.defaults()
    local m = { orient = 2, auto = 1, land = 2, avn = 2 }             -- 1 north up 2 track up 3 DTK up; 1 off 2 on
    for g = 2, #MAP.GROUPS do for i = 2, #MAP.GROUPS[g] do local t = MAP.GROUPS[g][i]; m[t[1]] = t[3]; if t[4] then m[t[1] .. "_t"] = t[4] end end end
    return m
end
local function shows(k, r) local v = SET.map[k] or 0; return v > 0 and r <= v + 0.01 end

-- ------------------------------------------------------------------ view
local function up_dir()
    local o = SET.map.orient
    if o == 1 then return 0 end
    if o == 3 and NAV.valid and NAV.g.dtk then return NAV.g.dtk end
    return G.trk
end
function MAP.range() return R[MAP.ri] end
local function own_xy(r, wide)
    local cx = wide and 149 or 121.5
    if SET.map.orient == 1 then return cx, 59 end
    return cx, 79
end
function MAP.zoom(s)
    MAP.ri = clamp(MAP.ri + s, 1, #R); MAP.hand = true; MAP.t = nil
end
local function autozoom()
    if SET.map.auto ~= 2 or MAP.pan or not NAV.valid then return end
    local d = (NAV.g.dis or 0) / NM
    if MAP.hand and MAP.hand_w == NAV.leg() then return end          -- a scale chosen by hand stays until the next waypoint
    MAP.hand, MAP.hand_w = false, NAV.leg()
    local want = #R
    for i = 7, 19 do if R[i] * 0.55 >= d then want = i break end end
    if want ~= MAP.ri and (want < MAP.ri or d > R[MAP.ri] * 0.6) then MAP.ri = min(want, 19); MAP.t = nil end
end

-- ------------------------------------------------------------------ legs as lines
local function P2(v, x, z) return GEO.project(v, x, z) end
-- one leg in the picture; c: M the active one, L white
function MAP.leg(v, l, f, c, off)
    local X, Y = P2(v, l.x, l.z)
    local r2 = rad(v.up)
    if l.t == "AF" and f then
        local cx, cy = P2(v, l.cx, l.cz)
        local a0, a1 = brg(l.cx, l.cz, f.x, f.z) - v.up, brg(l.cx, l.cz, l.x, l.z) - v.up
        local d = ((a1 - a0) * l.dir) % 360
        if d > 300 then d = d - 360 end
        RAS.arc(c, cx, cy, l.r * v.k, a0, a0 + d * l.dir, 1)
    elseif l.t == "HF" or l.t == "HM" then
        -- racetrack: inbound leg to the fix, two half circles on the holding side
        local vv = max(45, G.gs)
        local L_, rr = vv * (l.time or 60), vv / rad(3)
        local bx, bz = at(l.x, l.z, l.crs + 180, L_)
        local side = l.crs + 90 * l.dir
        local cx, cz = at(l.x, l.z, side, rr); local ex, ez = at(bx, bz, side, rr)
        local ox, oz = at(l.x, l.z, side, 2 * rr); local qx, qz = at(bx, bz, side, 2 * rr)
        local x1, y1 = P2(v, bx, bz); local x2, y2 = P2(v, ox, oz); local x3, y3 = P2(v, qx, qz)
        RAS.pline(c, X, Y, x1, y1); RAS.pline(c, x2, y2, x3, y3)
        local a = l.crs - v.up
        local mx, my = P2(v, cx, cz); RAS.arc(c, mx, my, rr * v.k, a - 90 * l.dir, a + 90 * l.dir, 1)
        mx, my = P2(v, ex, ez); RAS.arc(c, mx, my, rr * v.k, a + 90 * l.dir, a + 270 * l.dir, 1)
    elseif l.t == "PT" then
        -- barb: outbound about a minute, 45 degrees, round and back
        local vv = max(45, G.gs)
        local ax, az = at(l.x, l.z, l.ocrs, vv * 60); local bx, bz = at(ax, az, l.ocrs + 45 * l.dir, vv * 45)
        local x1, y1 = P2(v, ax, az); local x2, y2 = P2(v, bx, bz)
        RAS.pline(c, X, Y, x1, y1); RAS.pline(c, x1, y1, x2, y2)
        local h1x, h1z = at(bx, bz, l.ocrs + (45 + 150) * l.dir, vv * 12)
        local x3, y3 = P2(v, h1x, h1z); RAS.pline(c, x2, y2, x3, y3)
    elseif l.t == "VTF" or (l.t == "CF" and l.crs) then
        local bx, bz = at(l.x, l.z, l.crs + 180, l.t == "VTF" and 25 * NM or (f and min(12 * NM, max(3 * NM, dist(f.x, f.z, l.x, l.z))) or 5 * NM))
        local x1, y1 = P2(v, bx, bz); RAS.pline(c, x1, y1, X, Y)
    elseif l.t == "FM" and f then
        local bx, bz = at(f.x, f.z, l.crs, 6 * NM); local x0, y0 = P2(v, f.x, f.z); local x1, y1 = P2(v, bx, bz); RAS.pline(c, x0, y0, x1, y1)
    elseif f then
        local x0, y0 = P2(v, f.x, f.z)
        if off then local h = rad(brg(f.x, f.z, l.x, l.z) + 90 - v.up); local q = off * NM * v.k; local dx, dy = sin(h) * q, -cos(h) * q; x0, y0, X, Y = x0 + dx, y0 + dy, X + dx, Y + dy end
        RAS.pline(c, x0, y0, X, Y)
    end
end
local function draw_plan(v)
    local L = NAV.legs
    local cur = NAV.dct == nil and NAV.active or 0
    for i = 1, #L do
        if i ~= cur then
            local f = L[i - 1]
            if f and (f.t == "FA" or f.t == "FM") and L[i].missed then f = { x = f.x, z = f.z } end
            MAP.leg(v, L[i], f, "L")
        elseif NAV.ptk then MAP.leg(v, L[i], NAV.from_of(i), "L") end
    end
    local l = NAV.leg()
    if l and NAV.valid then
        local f = NAV.dct and NAV.from or NAV.from_of(NAV.active)
        if NAV.obs then
            local c = NAV.g.dtk
            local x0, z0 = at(l.x, l.z, c + 180, 200 * NM); local x1, z1 = at(l.x, l.z, c, 200 * NM)
            local a, b = P2(v, x0, z0); local X, Y = P2(v, l.x, l.z); local e, g = P2(v, x1, z1)
            RAS.pline("M", a, b, X, Y); RAS.pline("M", X, Y, e, g, 1, 2, 2)
        else
            MAP.leg(v, l, f, "M", NAV.ptk)
            if l.sfx == "ma" then                                     -- the course goes on past the missed approach point
                local x1, z1 = at(l.x, l.z, NAV.apr and NAV.apr.crs or G.trk, 20 * NM)
                local a, b = P2(v, l.x, l.z); local e, g = P2(v, x1, z1); RAS.pline("L", a, b, e, g, 1, 2, 2)
            end
        end
    end
end
local function draw_airspace(v, r)
    for _, s in ipairs(DB.asp) do
        if shows(s.cls == "C" and "clsc" or "clsd", r) then
            local x, y = P2(v, s.x, s.z)
            local q = s.r * v.k
            if q > 3 and x + q > 56 and x - q < 242 and y + q > -2 and y - q < 120 then RAS.arc("G", x, y, q, 0, 360, s.cls == "C" and 2 or 1, s.cls == "D", 1) end
        end
    end
end
local function draw_runways(v)
    for _, a in ipairs(DB.near.A) do
        local x, y = P2(v, a.x, a.z)
        if x > 20 and x < 280 and y > -40 and y < 160 then
            for _, q in ipairs(a.rw or {}) do local x1, y1 = P2(v, q.x1, q.z1); local x2, y2 = P2(v, q.x2, q.z2); RAS.pline("L", x1, y1, x2, y2, max(1, min(6, floor(60 * v.k / 1.5)))) end
        end
    end
end
local function draw_grid(v, r)
    local st = r > 700 and 5 or (r > 250 and 2 or (r > 90 and 1 or (r > 40 and 0.5 or (r > 14 and 0.25 or 0.1))))
    local la, lo = GEO.ll(v.x, v.z)
    if not la then return end
    local n = r / 60 * 0.9 + st
    local m = n / max(0.2, cos(rad(la)))
    for a = floor((la - n) / st) * st, la + n, st do
        local px, py
        for o = lo - m, lo + m, m / 4 do local x, z = GEO.xz(a, o); if x then local X, Y = P2(v, x, z); if px then RAS.pline("N", px, py, X, Y, 1, 1, 3) end px, py = X, Y end end
    end
    for o = floor((lo - m) / st) * st, lo + m, st do
        local px, py
        for a = la - n, la + n, n / 4 do local x, z = GEO.xz(a, o); if x then local X, Y = P2(v, x, z); if px then RAS.pline("N", px, py, X, Y, 1, 1, 3) end px, py = X, Y end end
    end
end

-- ------------------------------------------------------------------ the picture, in small steps
local job, pend
local limit = 0.0012
local function tick() if clock and clock() - MAP.t0 > limit then CO.pause() end end
local function picture(v, r, wide)
    RAS.clear()
    RAS.clip(58, MAP.pan and 15 or 0, wide and 239 or 185, 118)
    local what = {}
    local d = MAP.level()
    if SET.map.land == 2 then
        if shows("riv", r) then what[1] = { "W", "W" }; what[2] = { "V", "W", 1 } end
        if d == 0 then
            if shows("loc", r) then what[#what + 1] = { "C", "B", 1 } end
            if shows("hwy", r) then what[#what + 1] = { "B", "B", 1 } end
            if shows("fwy", r) then what[#what + 1] = { "A", "A", 1 } end
            if shows("rail", r) then what[#what + 1] = { "T", "N", 1, 2, 1 } end
            if shows("bord", r) then what[#what + 1] = { "N", "N", 1, 2, 2 } end
        end
    end
    GEO.draw(v, what, tick)
    if shows("grid", r) then draw_grid(v, r) end
    if SET.map.avn == 2 and d < 2 and r <= 200 then draw_airspace(v, r) end
    tick()
    if r <= 5 and SET.map.avn == 2 then draw_runways(v) end
    if shows("leg", r) then draw_plan(v) end
    if MAP.pan and MAP.pan.from then local a, b = P2(v, MAP.pan.from.x, MAP.pan.from.z); local e, g = P2(v, MAP.pan.x, MAP.pan.z); RAS.pline("L", a, b, e, g, 1, 2, 2) end
end
-- symbols and names of a view, most important first; labels that would cover one another are left out
local function symbols(v, r, wide)
    local out, box = {}, {}
    local x0, x1, y0, y1 = 61, wide and 237 or 182, MAP.pan and 18 or 4, 114
    local d = MAP.level()
    local ny = 0
    local num, txt = {}, { W = 5, C = 5 }                              -- no more than the display has (a few names are used by the page itself)
    local function free(a, b, c, e) for _, q in ipairs(box) do if a < q[3] and c > q[1] and b < q[4] and e > q[2] then return false end end return true end
    local function add(w, s, c, tx, name, tc)
        if ny >= 40 then return end
        local X, Y = P2(v, w.x, w.z)
        if X < x0 or X > x1 or Y < y0 or Y > y1 then return end
        if not free(X - 3, Y - 3, X + 3, Y + 3) and not w.must then return end
        if (num[c] or 0) >= GNS_POOL.SY[c] then return end
        num[c] = (num[c] or 0) + 1
        ny = ny + 1
        local n = #name
        local wd = n * 6.1 / 2
        local q = { X, Y, s, c }
        tc = tc or "W"
        if tx > 0 and n > 0 and (txt[tc] or 0) < GNS_POOL.TS[tc] then
            for _, ty in ipairs({ Y - 9, Y + 9 }) do
                if ty > y0 and ty < y1 + 2 and X - wd > x0 - 3 and X + wd < x1 + 3 and free(X - wd, ty - 3.4, X + wd, ty + 3.4) then
                    q[5], q[6], q[7] = name, ty, tc; txt[tc] = (txt[tc] or 0) + 1; box[#box + 1] = { X - wd, ty - 3.4, X + wd, ty + 3.4 }
                    break
                end
            end
        end
        q[8] = w.w or w
        box[#box + 1] = { X - 4, Y - 4, X + 4, Y + 4 }
        out[#out + 1] = q
    end
    local M_ = SET.map
    local done = {}
    if shows("fpl", r) then
        for i, l in ipairs(NAV.legs) do
            if l.t ~= "HF" and l.t ~= "HM" and l.t ~= "PT" and l.t ~= "FA" and l.t ~= "FM" then
                local src = l.src or l
                if not done[src] then done[src] = true
                    if d < 3 or true then add({ x = l.x, z = l.z, w = src, must = l == NAV.leg() }, l.sym or "H", l.k == "A" and "M" or "C", M_.fpl_t or 1, l.name) end
                end
            end
        end
        if NAV.dct then local l = NAV.dct; if not done[l.src or l] then done[l.src or l] = true; add({ x = l.x, z = l.z, w = l.src or l, must = true }, l.sym or "H", l.k == "A" and "M" or "C", 1, l.name) end end
    end
    if M_.avn == 2 and d < 3 then
        for _, a in ipairs(DB.apt) do
            local big = (a.len or 0) / FT
            local k = big > 8100 and "aptl" or ((big > 5000 or #a.freqs > 0) and "aptm" or "apts")
            if not done[a] and shows(k, r) then add(a, a.sym, "M", M_[k .. "_t"] or 1, a.name) end
        end
        if shows("vor", r) then for _, w in ipairs(DB.vor) do if not done[w] then add(w, w.sym, "C", M_.vor_t or 1, w.name) end end end
        if d < 2 then
            if shows("usr", r) then for _, w in ipairs(DB.usr) do if not done[w] then add(w, "I", "W", M_.usr_t or 1, w.name) end end end
            if shows("ndb", r) then for _, w in ipairs(DB.ndb) do if not done[w] then add(w, "G", "M", M_.ndb_t or 1, w.name) end end end
            if shows("int", r) then for _, w in ipairs(DB.int) do if not done[w] then add(w, "H", "C", M_.int_t or 1, w.name) end end end
        end
    end
    if M_.land == 2 and d == 0 then
        for q, id in ipairs({ "cityl", "citym", "citys" }) do
            if shows(id, r) then for _, c in ipairs(DB.cities) do if c.c == 4 - q or (q == 3 and c.c == 0 and r <= 10) then add(c, q == 1 and "L" or (q == 2 and "K" or "J"), "W", M_[id .. "_t"] or 1, c.name, "C") end end end
        end
    end
    -- runway numbers
    if r <= 5 and M_.avn == 2 then
        for _, a in ipairs(DB.near.A) do
            local X, Y = P2(v, a.x, a.z)
            if X > 40 and X < 260 and Y > -20 and Y < 140 then
                for _, q in ipairs(a.rw or {}) do
                    for e = 1, 2 do
                        local ax, az, bx, bz = q["x" .. e], q["z" .. e], q["x" .. 3 - e], q["z" .. 3 - e]
                        local c = brg(bx, bz, ax, az)
                        local x, z = at(ax, az, c, 8 / v.k)
                        local X_, Y_ = P2(v, x, z)
                        local n = q["n" .. e]
                        local wd = #n * 3.1 + 1.5
                        if X_ - wd > x0 - 2 and X_ + wd < x1 and Y_ > y0 and Y_ < y1 and (num.box or 0) < 12 and free(X_ - wd, Y_ - 4, X_ + wd, Y_ + 4) then
                            num.box = (num.box or 0) + 1
                            box[#box + 1] = { X_ - wd, Y_ - 4, X_ + wd, Y_ + 4 }
                            out[#out + 1] = { X_, Y_, nil, nil, n, Y_, "box" }
                        end
                    end
                end
            end
        end
    end
    return out
end
function MAP.level() return (NAV.final and MAP.dcl < 3 and SET.map.auto == 2) and 3 or MAP.dcl end
-- called every update while a page with the map is open: view(): x, z, cx, cy, up, range; refreshes about once a second
function MAP.step(wide)
    MAP.t0 = clock and clock() or 0
    if job then
        local ok, err = CO.resume(job)
        if not ok then job = nil; MAP.err = err
        elseif CO.dead(job) then
            job = nil; RAS.show(); MAP.v, MAP.vr, MAP.sy = pend.v, pend.r, pend.sy; MAP.shown = true
        end
        return
    end
    autozoom()
    local every = pget("DA20_LUA_BEHIND") > 0.5 and 3 or (R[MAP.ri] < 3 and 0.5 or 1.0)
    if MAP.t and G.t - MAP.t < every and MAP.was_wide == wide then return end
    MAP.t, MAP.was_wide = G.t, wide
    local r = R[MAP.ri]
    local cx, cy = own_xy(r, wide)
    local k = 118 / (r * NM)
    local v
    if MAP.pan then v = GEO.view(MAP.pan.cx, MAP.pan.cz, wide and 149 or 121.5, 66, up_dir(), k)
    else v = GEO.view(G.x, G.z, cx, cy, up_dir(), k) end
    pend = { v = v, r = r }
    job = CO.create(function() picture(v, r, wide); tick(); pend.sy = symbols(v, r, wide) end)
    limit = MAP.shown and 0.0012 or 0.006
    local ok, err = CO.resume(job)
    if not ok then job = nil; MAP.err = err
    elseif CO.dead(job) then job = nil; RAS.show(); MAP.v, MAP.vr, MAP.sy = pend.v, pend.r, pend.sy; MAP.shown = true end
end
function MAP.reset() job, MAP.t, MAP.v, MAP.shown = nil, nil, nil, false; RAS.blank() end

-- ------------------------------------------------------------------ Map page: places everything that stands over the picture
function MAP.sprites(wide)
    local v = MAP.v
    D.used.ras = v and 1 or 0
    if not v then return end
    for _, q in ipairs(MAP.sy or {}) do
        if q[7] == "box" then
            local wd = #q[5] * 3.1 + 1
            D.bar(q[1] - wd, q[1] + wd, q[2], "W", true); D.S(q[1] + 0.3, q[2] + 0.2, q[5], "K", "c")
        else
            D.sym(q[1], q[2], q[3], q[4])
            if q[5] then D.S(q[1], q[6], q[5], q[7], "c") end
        end
    end
    if not (MAP.pan and MAP.pan.moved) then local ox, oy = GEO.project(v, G.x, G.z); if ox > 60 and ox < (wide and 238 or 183) and oy > 2 and oy < 116 then D.own(ox, oy, G.trk - v.up, not G.pos) end
    else local ox, oy = GEO.project(v, G.x, G.z); if ox > 60 and ox < (wide and 238 or 183) and oy > 18 and oy < 116 then D.own(ox, oy, G.trk - v.up, not G.pos) end end
    D.north(70, MAP.pan and 32 or 18, -v.up)
    local r = MAP.vr
    local t = rng_txt(r)
    local d = MAP.level()
    if d > 0 then t = t .. (NAV.final and MAP.dcl < 3 and "-A" or "-" .. d) end
    D.L(63, 106, t, "W")
    if r < 1.0 then D.S(60, 114, "overzoom", "W") end
end

-- ------------------------------------------------------------------ panning. MAP.pan = { cx, cz middle of the view, x, z the pointer }
function MAP.pan_start(measure)
    local v = MAP.v or GEO.view(G.x, G.z, 121.5, 66, up_dir(), 118 / (R[MAP.ri] * NM))
    local x, z = GEO.unproject(v, 121.5, 66)
    MAP.pan = { cx = x, cz = z, x = G.x, z = G.z, measure = measure }
    if measure then MAP.pan.x, MAP.pan.z = G.x, G.z end
    MAP.t = nil
end
function MAP.pan_end() MAP.pan = nil; MAP.t = nil end
function MAP.pan_move(right, up)
    local p, v = MAP.pan, MAP.v
    if not (p and v) then return end
    local X, Y = GEO.project(v, p.x, p.z)
    X, Y = X + right * 5, Y - up * 5
    p.x, p.z = GEO.unproject(v, X, Y)
    p.moved = true
    -- at the edge of the window the map comes along
    if X < 72 or X > (MAP.was_wide and 226 or 170) or Y < 28 or Y > 106 then p.cx, p.cz = p.cx + (p.x - p.cx) * 0.6, p.cz + (p.z - p.cz) * 0.6; MAP.t = nil end
    if p.from then MAP.t = nil end
end
-- what lies under the pointer
function MAP.under()
    local p, v = MAP.pan, MAP.v
    if not (p and v) then return nil end
    local X, Y = GEO.project(v, p.x, p.z)
    local best, bd = nil, 6
    for _, q in ipairs(MAP.sy or {}) do if q[8] and q[3] then local d = sqrt((q[1] - X) ^ 2 + (q[2] - Y) ^ 2); if d < bd then best, bd = q, d end end end
    if best then return best[8], best end
    local s = R[MAP.ri] <= 100 and SET.map.avn == 2 and DB.airspace_at(p.x, p.z)
    return nil, nil, s or nil
end

-- ------------------------------------------------------------------ Terrain: heights of the ground in squares, asked for a few at a time and kept
local seen, seen_n, seen_s = {}, 0, 0
local want, want_n = {}, 0
local SQ = { 250, 400, 800, 1600, 4000, 8000, 16000 }
local function height(x, z, s)
    if s ~= seen_s or seen_n > 40000 then seen, seen_n, seen_s, want, want_n = {}, 0, s, {}, 0 end
    local key = floor(x / s) * 4194304 + floor(z / s)
    local h = seen[key]
    if h == nil and want_n < 4000 then want_n = want_n + 1; want[want_n] = key; seen[key] = false end
    return h
end
local function heights(budget)
    if want_n == 0 or not Terrain then return end
    local t0 = clock and clock() or 0
    local s = seen_s
    for i = 1, 400 do
        local key = want[want_n]
        if not key then break end
        want[want_n] = nil; want_n = want_n - 1
        local a = floor(key / 4194304 + 0.5)
        local b = key - a * 4194304
        local ok, h = pcall(Terrain.GetHeight, (a + 0.5) * s, (b + 0.5) * s)
        seen[key] = ok and tonumber(h) or 0; seen_n = seen_n + 1
        if i % 8 == 0 and clock and clock() - t0 > budget then break end
    end
end
function TER.step()
    heights(pget("DA20_LUA_BEHIND") > 0.5 and 0.0003 or 0.0010)
    if TER.t and G.t - TER.t < 1.0 then return end
    TER.t = G.t
    local r = TER.R[TER.ri]
    local v
    if TER.v360 then v = GEO.view(G.x, G.z, 149, 65, G.trk, 47 / (r * NM)) else v = GEO.view(G.x, G.z, 149, 110, G.trk, 94 / (r * NM)) end
    TER.v = v
    RAS.clear(); RAS.clip(58, 11, 240, 118)
    if not TER.inh and G.pos and Terrain then
        local s = SQ[TER.ri]
        local A_, B_ = RAS.ch.Y, RAS.ch.R
        for row = 8, GNS_RROWS - 1, 2 do
            local y = (row + 0.5) * GNS_RPX
            local run, kind = nil, 0
            local x0 = nil
            for col = 1, GNS_RCOLS + 1, 2 do
                local k = 0
                if col < GNS_RCOLS then
                    local x = GNS_RX0 + col * GNS_RPX
                    local ok = true
                    if not TER.v360 then local dx, dy = x - 149, 110 - y; ok = dy > 0 and dx * dx + dy * dy < 94 * 94 and abs(dx) < dy * 1.74 end
                    if ok then
                        local wx, wz = GEO.unproject(v, x, y)
                        local h = height(wx, wz, s)
                        if h then local c = (G.y - h) / FT; k = c < 100 and 2 or (c < 1000 and 1 or 0) end
                    end
                end
                if k ~= kind then
                    if kind > 0 then local ch = kind == 2 and B_ or A_; RAS.span(ch, row, x0, col - 1); RAS.span(ch, row + 1, x0, col - 1) end
                    x0, kind = col, k
                end
            end
        end
    end
    RAS.show()
end
-- highest ground of the one degree square (rounded up, with 1000 ft over it, 2000 ft in the mountains): minimum safe altitude
local mora, mora_job = {}, nil
function TER.msa(x, z)
    local la, lo = GEO.ll(x, z)
    if not la then return nil end
    local a, o = floor(la), floor(lo)
    local key = a * 1000 + o
    if mora[key] then return mora[key] end
    if not mora_job and Terrain then mora_job = { key = key, a = a, o = o, i = 0, h = 0 } end
end
local function msa_step()
    local j = mora_job
    if not j then return end
    for _ = 1, 6 do
        local r, c = floor(j.i / 34), j.i % 34
        if r >= 40 then
            local ft = j.h / FT
            mora[j.key] = math.ceil((ft + (ft > 5000 and 2000 or 1000)) / 100) * 100
            mora_job = nil
            return
        end
        j.i = j.i + 1
        local x, z = GEO.xz(j.a + (r + 0.5) / 40, j.o + (c + 0.5) / 34)
        if x then local ok, h = pcall(Terrain.GetHeight, x, z); if ok and tonumber(h) then j.h = max(j.h, h) end end
    end
end

-- ------------------------------------------------------------------ TERRAIN alerts: the path ahead (FLTA) and too early descent (PDA)
local PDA = { { 0.5, 0 }, { 1, 130 }, { 2, 230 }, { 3, 290 }, { 4, 325 }, { 5, 350 }, { 10, 385 }, { 12, 415 }, { 13, 455 }, { 14, 530 }, { 15, 700 } }
local al_t = 0
function TER.alerts()
    msa_step()
    al_t = al_t + 1
    if al_t % 10 ~= 0 then return end                                   -- once a second
    local was = TER.alert
    TER.alert, TER.px = nil, nil
    if TER.inh or not (Terrain and G.pos) or G.wow or G.gs < 20 then TER.agl = nil; if was then TER.ack = nil end return end
    local ok, h0 = pcall(Terrain.GetHeight, G.x, G.z)
    h0 = ok and tonumber(h0) or 0
    local agl = (G.y - h0) / FT
    TER.agl = agl
    local ph = NAV.phase
    local apr_ph = ph == "LPV" or ph == "LNAV" or ph == "LNAV+V"
    local down = G.vs < -500
    local need = apr_ph and (down and 100 or 150) or (ph == "DPRT" and 100 or (ph == "TERM" and (down and 300 or 350) or (down and 500 or 700)))
    -- distance to the nearest runway
    local a = DB.near.A[1]
    local rd, runway = 1e9, nil
    for k = 1, 2 do
        local q = DB.near.A[k]
        if q then for _, w in ipairs(q.rw or {}) do for e = 1, 2 do local d = dist(G.x, G.z, w["x" .. e], w["z" .. e]); if d < rd then rd, runway = d, w end end end end
    end
    local nm = rd / NM
    if agl < 125 and nm < 1 or agl < 200 and nm < 0.5 then return end
    if ph == "ENR" and nm < 15 then need = down and 300 or 350 end
    if nm < 5 then need = min(need, down and 100 or 150) end
    -- a minute ahead along the track, the first half of it as a warning
    local best
    for t = 5, 60, 5 do
        local d = G.gs * t
        local x, z = at(G.x, G.z, G.trk, d)
        local ok2, h = pcall(Terrain.GetHeight, x, z)
        h = ok2 and tonumber(h) or 0
        local alt = G.y + min(0, G.vs * FT / 60) * t
        local near_rwy = false
        if a and dist(x, z, a.x, a.z) < 2.0 * NM then near_rwy = true end
        if not near_rwy and (alt - h) / FT < need and not best then best = { t = t, x = x, z = z } end
    end
    if best then TER.alert = best.t <= 30 and "AHEAD" or "ADV"; TER.px = best end
    -- descending too early
    if not TER.alert and nm < 15 and (down or G.vs < -250) and G.vs < 0 then
        local lim = 0
        for i = 2, #PDA do local p, q = PDA[i - 1], PDA[i]; if nm >= p[1] and nm <= q[1] then lim = p[2] + (q[2] - p[2]) * (nm - p[1]) / (q[1] - p[1]) end end
        if agl < lim then TER.alert = "LOW" end
    end
    if TER.alert ~= was then TER.ack = nil end
end

-- ------------------------------------------------------------------ airspace alarms
local as_t, as_k = 0, {}
function MAP.airspace_alarms()
    as_t = as_t + 1
    if as_t % 20 ~= 0 then return end
    local s, near_apt = nil, NAV.apr and dist(G.x, G.z, NAV.apr.apt.x, NAV.apr.apt.z) < 30 * NM
    local rank = 0
    if G.pos and not G.wow and not near_apt and (SET.alm.C or SET.alm.D) then
        for _, q in ipairs(DB.asp) do
            if SET.alm[q.cls] and G.alt_ft < q.hi + SET.abuf and (not q.lo or G.alt_ft > q.lo - SET.abuf) then
                local d = dist(G.x, G.z, q.x, q.z)
                if d < q.r then if rank < 4 then s, rank = "Inside airspace", 4 end
                elseif d < q.r + 60 * NM then
                    -- time until the circle is reached on this track
                    local b = rad(wrap180(brg(G.x, G.z, q.x, q.z) - G.trk))
                    local along, off = cos(b) * d, abs(sin(b)) * d
                    local hit = along > 0 and off < q.r and (along - sqrt(q.r ^ 2 - off ^ 2)) / max(10, G.gs) < 600
                    local close = d < q.r + 2 * NM
                    if hit and close then if rank < 3 then s, rank = "Airspace near and ahead", 3 end
                    elseif hit then if rank < 2 then s, rank = "Airspace ahead -- less than 10 minutes", 2 end
                    elseif close then if rank < 1 then s, rank = "Near airspace less than 2nm", 1 end end
                end
            end
        end
    end
    if as_k.s ~= s then if as_k.s then MSGC("asp", nil, true) end as_k.s = s; if s then MSGC("asp", s) end end
end

-- ------------------------------------------------------------------ ground below, sun
function MAP.elev(w)
    if w.el == nil then
        w.el = 0
        if Terrain then local ok, h = pcall(Terrain.GetHeight, w.x, w.z); if ok and tonumber(h) then w.el = h / FT end end
    end
    return w.el
end
