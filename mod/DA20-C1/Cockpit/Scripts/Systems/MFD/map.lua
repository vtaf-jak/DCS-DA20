-- G500 MFD: Navigation Map 1 and 2, Terrain Proximity, the map window of the Waypoint Information page, traffic symbols, map pointer.
-- The ground itself is drawn by cells.lua, this file decides what is shown on it and puts names, symbols and legs in their places.
MAP = {}
local MAP, L = MAP, MFDL
local floor, abs, max, min, rad, deg, sin, cos, sqrt, ceil = math.floor, math.abs, math.max, math.min, math.rad, math.deg, math.sin, math.cos, math.sqrt, math.ceil
local fmt = string.format

-- ------------------------------------------------------------------ ranges: radius of the range ring, 250 ft to 500 NM
local F = 1 / 6076.115
local RANGE = { 250 * F, 400 * F, 500 * F, 750 * F, 1000 * F, 1500 * F, 2500 * F, 0.5, 0.75, 1, 1.5, 2.5, 4, 5, 7.5, 10, 15, 25, 40, 50, 75, 100, 150, 250, 400, 500 }
MAP.RANGE = RANGE
function MAP.rng_txt(r)
    if r < 0.45 then return fmt("%d%s", floor(r / F + 0.5), sc("FT")) end
    local q = dis_val(r)
    return (abs(q - floor(q + 0.5)) < 0.04 and fmt("%d", floor(q + 0.5)) or (q < 0.995 and abs(q * 10 - floor(q * 10 + 0.5)) > 0.04 and fmt("%.2f", q) or fmt("%.1f", q))) .. sc(dis_unit())
end
function MAP.index(r) for i, q in ipairs(RANGE) do if abs(q - r) < 1e-6 then return i end end return 16 end

-- ------------------------------------------------------------------ settings of the two navigation maps (page menu, Map Setup)
local SEC = { 0, 30, 60, 120, 300, 600, 1200 }
local function defaults()
    return { orient = 1, nup = 0, auto = true, land = true, trkv = 3, wind = true, ring2 = true, topo = true, toposc = true, terr = false, terrsc = true, grid = 0, arc = true,
             traf = 2, taxi = 1.5, ext = 10, int = 7.5, vor = 75, clsc = 100, clsd = 50, awy = 1, smart = true, show = 1, aslab = true, rng = 16, dcl = 0 }
end
MAPSET = { defaults(), defaults() }
MAPSET[2].orient = 4; MAPSET[2].rng = 18; MAPSET[2].auto = false
MAP.defaults = defaults
local TER = { rng = 14, arc = false, avn = true }        -- Terrain Proximity page
MAP.TER = TER
local TER_R = { 1, 2, 5, 10, 25, 50, 100, 200 }
MAP.wpt_rng = 14                                         -- map window of the Waypoint Information page
local ALTS = { 1e9, 18000, 15000, 12000, 9000, 6000, 3000 }

-- ------------------------------------------------------------------ zoom
local auto_i, hand_i, hand_wp                            -- the scale auto zoom wants; the one chosen by hand, and the waypoint it is for
function MAP.zoom(ms, s)
    ms.rng = clamp(ms.rng + s, 1, #RANGE)
    if ms.auto then hand_i, hand_wp = ms.rng, MAP.act_name end
    VIEW.now = true
end
local was_air, landed = false, 0
local function auto_zoom(ms, c)
    if was_air and not c.in_air then landed = 1 end
    if c.in_air then landed = 0 end
    was_air = c.in_air
    if not ms.auto or MAP.ptr or not c.gps_pos then return end
    local want
    if landed == 1 and c.gs < 60 then
        want = MAP.index(1); landed = 2; ms.dcl = 0; hand_i = nil          -- on the ground after landing: the airport picture
    elseif c.gps_ok and c.in_air and pget("DA20_GPS_OBS") < 0.5 then
        local d = pget("DA20_GPS_DIS_NM")
        want = 21
        for i = 10, 21 do if RANGE[i] * 1.9 >= d then want = i break end end
        -- no jumping to and fro at the limits
        if auto_i and want > auto_i and d < RANGE[auto_i] * 2.05 then want = auto_i end
    end
    if not want then return end
    if hand_i then
        if MAP.act_name ~= hand_wp or want == hand_i then hand_i = nil else return end
    end
    if want ~= auto_i or ms.rng ~= want then auto_i = want; if ms.rng ~= want then ms.rng = want; VIEW.now = true end end
end
function MAP.auto_on(ms) return ms.auto and not hand_i and auto_i ~= nil and ms.rng == auto_i end

-- ------------------------------------------------------------------ legs of the flight plan, from the GNS 430W (DA20_LG0 = a direct-to outside the plan, 1 ... 40)
MAP.legs = {}
local raw = {}
local function read_legs()
    local n = 0
    local changed = false
    for i = 0, 40 do
        local s = P("DA20_LG" .. i):get()
        if type(s) ~= "string" then s = " " end
        if raw[i] ~= s then
            raw[i], changed = s, true
            local nm, sym, fl, crs, len, x, z, pts = string.match(s, "^([^;]*);(%a?);(%w*);(%-?[%d%.]*);(%d*);(%-?%d+),(%-?%d+);(.*)$")
            if nm then
                local p, q = {}, nil
                for v in string.gmatch(pts, "%-?%d+") do if q then p[#p + 1] = { q, tonumber(v) }; q = nil else q = tonumber(v) end end
                MAP.legs[i] = { name = nm, sym = sym ~= "" and sym or nil, act = string.find(fl, "a", 1, true) ~= nil, miss = string.find(fl, "m", 1, true) ~= nil, hold = string.find(fl, "h", 1, true) ~= nil,
                                noname = string.find(fl, "n", 1, true) ~= nil, crs = tonumber(crs), len = tonumber(len), x = tonumber(x), z = tonumber(z), pts = p }
            else MAP.legs[i] = nil end
        end
        if i > 0 and MAP.legs[i] then n = i elseif i > 0 then for k = i + 1, 40 do if raw[k] ~= nil and raw[k] ~= " " then changed = true; raw[k] = " "; MAP.legs[k] = nil end end break end
    end
    MAP.n = n
    MAP.act, MAP.act_name = 0, nil
    for i = 0, n do local l = MAP.legs[i]; if l and l.act then MAP.act, MAP.act_name = i, l.name; if i == 0 then break end end end
    return changed
end

local function draw_legs(show)
    if show then
        local mx, my = CELLS.slide(VIEW.x, VIEW.z)
        local cx, cy = floor(-mx * 10 + 0.5) / 10, floor(-my * 10 + 0.5) / 10
        for i = 0, MAP.n or 0 do
            local l = MAP.legs[i]
            if l then
                local p = l.pts
                for k = 2, #p do
                    local x0, y0 = CELLS.xy(p[k - 1][1], p[k - 1][2])
                    local x1, y1 = CELLS.xy(p[k][1], p[k][2])
                    UI.line(l.act and "M" or "W", x0, y0, x1, y1, cx, cy, 1.95)
                end
            end
        end
        for _, e in ipairs(MAP.extra or {}) do
            local x0, y0 = CELLS.xy(e[1], e[2]); local x1, y1 = CELLS.xy(e[3], e[4])
            UI.line("W", x0, y0, x1, y1, cx, cy, 1.95, true)
        end
    end
    UI.lines_done()
end

-- ------------------------------------------------------------------ symbols and names. Placed about once a second; they then move with the ground
local boxes = {}
local win = { -1, 1, VIEW.BOT, VIEW.TOP }
MAP.items = {}                                           -- what stands on the map: { x, y (display), w = waypoint, name }
local function free(a, b, c, d) for _, q in ipairs(boxes) do if a < q[3] and c > q[1] and b < q[4] and d > q[2] then return false end end return true end
local LW = L.LADV / 2
-- must: drawn even over others. dy: height of the name over the symbol
local function add(pool, x, z, sym, name, w, must)
    local px, py = VIEW.project(x, z)
    if px < win[1] - 0.10 or px > win[2] + 0.10 or py < win[3] - 0.12 or py > win[4] + 0.06 then return end
    if not UI.room(pool) then return end
    if sym and not must and not free(px - 0.030, py - 0.030, px + 0.030, py + 0.030) then return end
    if name and name ~= "" then
        local h = UI.len(name) * LW + 0.006
        local y = sym and py + 0.080 or py
        if not must and not free(px - h, y - 0.034, px + h, y + 0.034) then name = nil
        else boxes[#boxes + 1] = { px - h, y - 0.034, px + h, y + 0.034 } end
    end
    if not sym and not name then return end
    if sym then boxes[#boxes + 1] = { px - 0.040, py - 0.040, px + 0.040, py + 0.040 } end
    local X, Y = CELLS.xy(x, z)
    UI.mark(pool, X, Y, sym, name)
    if w then MAP.items[#MAP.items + 1] = { x = x, z = z, w = w, name = name } end
    return true
end
local APT_SYM = { A = "A", B = "B" }
local function apt_sym(a) return #a.freqs > 0 and "A" or "B" end
MAP.apt_sym = apt_sym
local function vor_sym(w) return w.sym == "F" and "X" or (w.sym == "E" and "W" or "V") end
MAP.vor_sym = vor_sym

local GRID = { { 0.5, 0.02 }, { 1.5, 0.05 }, { 4, 0.1 }, { 7.5, 0.2 }, { 15, 0.5 }, { 40, 1 }, { 100, 2 }, { 250, 5 }, { 1e9, 10 } }
local function grid_step(r) for _, g in ipairs(GRID) do if r <= g[1] then return g[2] end end end

-- o: what is wanted. r range, dcl level, plan, apt, vor, ndb, towns, grid, asp, taxi
local function place(o)
    boxes, MAP.items = {}, {}
    local r = o.r
    win[1], win[2], win[3], win[4] = o.x0, o.x1, o.y0, o.y1
    -- windows over the map: no names under them
    for _, b in ipairs(o.covered or {}) do boxes[#boxes + 1] = b end
    local done = {}
    if o.mark then add("F", o.mark.x, o.mark.z, o.mark.msym, o.mark.name, o.mark, true); done[o.mark] = true end
    if o.plan then
        local at = {}
        for i = 0, MAP.n or 0 do
            local l = MAP.legs[i]
            if l and not l.noname then
                local key = l.name .. floor(l.x / 50) .. ":" .. floor(l.z / 50)
                if not at[key] or l.act then
                    at[key] = true
                    local w = MAP.waypoint(l)
                    if not done[w] then done[w] = true; add("F", l.x, l.z, l.sym and l.sym ~= "P" and l.sym or (l.act and "Q" or "P"), l.name, w, true) end
                end
            end
        end
    end
    local d = o.dcl or 0
    if o.taxi and d < 3 then
        -- runway numbers of the airport picture
        for _, a in ipairs(DB.near.A) do
            if abs(a.x - VIEW.x) + abs(a.z - VIEW.z) < 9000 then
                for _, q in ipairs(a.rw or {}) do
                    for e = 1, 2 do
                        local ax, az, bx, bz = q["x" .. e], q["z" .. e], q["x" .. 3 - e], q["z" .. 3 - e]
                        local b = rad(DB.brg(bx, bz, ax, az))
                        local m = 0.055 / VIEW.k
                        add("F", ax + cos(b) * m, az + sin(b) * m, nil, tostring(q["n" .. e] or ""), nil)
                    end
                end
            end
        end
    end
    if o.apt and d < 3 then
        for _, a in ipairs(DB.apt) do
            if not done[a] then
                local len = (a.len or 0) / FT
                local lim = len > 8000 and 150 or ((len > 4500 or #a.freqs > 0) and 75 or 25)
                if r <= lim then add("A", a.x, a.z, apt_sym(a), a.name, a) end
            end
        end
    end
    if o.vor and r <= o.vor and d < 2 then for _, w in ipairs(DB.vor) do if not done[w] then add("A", w.x, w.z, vor_sym(w), w.name, w) end end end
    if o.int and r <= o.int and d < 2 then
        for _, w in ipairs(DB.ndb) do if not done[w] then add("A", w.x, w.z, "N", w.name, w) end end
        for _, w in ipairs(DB.int) do if abs(w.x - VIEW.x) + abs(w.z - VIEW.z) < 3.2 / VIEW.k and not done[w] then add("A", w.x, w.z, "I", w.name, w) end end
    end
    -- limits of the airspaces, upper over lower, where the circle comes nearest to the middle of the map
    if o.aslab and r <= 15 and d < 2 then
        for _, s in ipairs(DB.asp) do
            if r <= (s.cls == "C" and o.clsc or o.clsd) and (s.lo or 0) <= o.show then
                local dx, dz = VIEW.x - s.x, VIEW.z - s.z
                local q = sqrt(dx * dx + dz * dz)
                if q > 1 and abs(q - s.r) * VIEW.k < 1.2 then
                    local e = s.r - 0.09 / VIEW.k
                    add("S", s.x + dx / q * e, s.z + dz / q * e, nil, floor(s.hi / 100 + 0.5) .. "/" .. (s.lo and floor(s.lo / 100 + 0.5) or "SFC"), nil)
                end
            end
        end
    end
    -- names of the airways, each once, on the piece nearest to the middle of the map
    if o.awy and r <= 50 then
        local got, n, lim = {}, 0, 0.95 / VIEW.k
        for _, q in ipairs(DB.awy) do
            if n >= 8 then break end
            if not got[q.n] and (o.awy == 1 or q.t == o.awy - 1) and q.x1 > VIEW.x - lim and q.x0 < VIEW.x + lim and q.z1 > VIEW.z - lim and q.z0 < VIEW.z + lim then
                local dx, dz = q[3] - q[1], q[4] - q[2]
                local len = sqrt(dx * dx + dz * dz)
                if len > 1 then
                    local at = clamp(((VIEW.x - q[1]) * dx + (VIEW.z - q[2]) * dz) / len, 0, len)
                    at = at < len / 2 and min(len - 1, at + 0.33 / VIEW.k) or max(1, at - 0.33 / VIEW.k)
                    if add("S", q[1] + dx / len * at, q[2] + dz / len * at, nil, q.n, nil) then got[q.n] = true; n = n + 1 end
                end
            end
        end
    end
    if o.towns and d < 1 then
        for pass = 3, 0, -1 do
            local lim = ({ [3] = 250, [2] = 75, [1] = 25, [0] = 10 })[pass]
            if r <= lim then
                for _, c in ipairs(DB.cities) do
                    if c.c == pass and abs(c.x - VIEW.x) + abs(c.z - VIEW.z) < 3.2 / VIEW.k then add("T", c.x, c.z, pass == 3 and "l" or (pass == 2 and "m" or "o"), c.name, nil) end
                end
            end
        end
    end
    if o.grid and d < 2 then
        local st = o.grid
        local la, lo = GEO.ll(VIEW.x, VIEW.z)
        if la then
            local n = 0
            local span = 1.2 / VIEW.k / 111000
            local a0 = floor(la / st + 0.5) * st
            local o0 = floor(lo / st + 0.5) * st
            for k = -2, 2 do
                local a = a0 + k * st
                if abs(a - la) < span then local x, z = GEO.xz(a, lo + 0.35 / VIEW.k / 111000 / max(0.2, cos(rad(la)))); add("S", x, z, nil, fmt("%s%02d%s%04.1f'", a >= 0 and "N" or "S", floor(abs(a) + 1e-6), DEG, (abs(a) * 60) % 60), nil) end
                local b = o0 + k * st
                if abs(b - lo) < span * 1.3 then local x, z = GEO.xz(la - 0.35 / VIEW.k / 111000, b); add("S", x, z, nil, fmt("%s%03d%s%04.1f'", b >= 0 and "E" or "W", floor(abs(b) + 1e-6), DEG, (abs(b) * 60) % 60), nil) end
            end
        end
    end
    -- the thing under the pointer: its name black on white
    local h = MAP.ptr and MAP.ptr.hits and MAP.ptr.hits[MAP.ptr.hit or 1]
    if h then local X, Y = CELLS.xy(h.x, h.z); UI.mark("F", X, Y, h.w.k == "A" and apt_sym(h.w) or nil, h.w.name) end
    UI.marks_done()
end

-- the waypoint of the database behind a leg
local wps = {}
function MAP.waypoint(l)
    local key = l.name .. floor(l.x) .. ":" .. floor(l.z)
    if wps[key] then return wps[key] end
    local best
    for _, t in ipairs({ DB.apt, DB.vor, DB.ndb, DB.int }) do for _, w in ipairs(t) do if w.name == l.name and abs(w.x - l.x) + abs(w.z - l.z) < 3000 then best = w break end end if best then break end end
    best = best or { name = l.name, x = l.x, z = l.z, k = "U" }
    wps[key] = best
    return best
end

-- ------------------------------------------------------------------ map pointer. MAP.ptr = { x, z = its place, cx, cz = place at the anchor of the map, up }
function MAP.pointer(on, measure)
    if not on then MAP.ptr = nil
    else MAP.ptr = { x = MAP.ox, z = MAP.oz, cx = VIEW.x, cz = VIEW.z, up = VIEW.up, measure = measure, t = 0 } end
    VIEW.now, MAP.t = true, nil
end
function MAP.move(right, up)
    local p = MAP.ptr
    local X, Y = VIEW.project(p.x, p.z)
    X, Y = X + right * 0.04, Y + up * 0.04
    p.x, p.z = VIEW.unproject(X, Y)
    p.hit, p.t = 1, 0
    -- at the edge of the display the map comes along
    local ex = X > 0.85 and X - 0.85 or (X < -0.85 and X + 0.85 or 0)
    local ey = Y > 0.90 and Y - 0.90 or (Y < -0.98 and Y + 0.98 or 0)
    if ex ~= 0 or ey ~= 0 then
        local x, z = VIEW.unproject(VIEW.sx + ex, VIEW.sy + ey)
        p.cx, p.cz = p.cx + x - VIEW.x, p.cz + z - VIEW.z
        VIEW.now = true
    end
    MAP.t = min(MAP.t or 0, 0.3)
end
local function under()
    local p = MAP.ptr
    local X, Y = VIEW.project(p.x, p.z)
    local t = {}
    for _, q in ipairs(MAP.items) do
        local a, b = VIEW.project(q.x, q.z)
        local d = (a - X) ^ 2 + (b - Y) ^ 2
        if d < 0.0020 then t[#t + 1] = { d = d, w = q.w, x = q.x, z = q.z } end
    end
    table.sort(t, function(a, b) return a.d < b.d end)
    -- inside an airspace: named after the symbols
    p.hits = t
    p.asp = #t == 0 and DB.airspace_at(p.x, p.z) or nil
end

-- ------------------------------------------------------------------ traffic symbols on the maps, the traffic page and its pop-up window
-- where: cx, cy = own aircraft on the display, up = direction at the top, k = display units per metre, lim = distance shown, mode 2 all 3 TA and PA 4 TA only
function MAP.traffic(where, names)
    local off = false
    local n = 0
    if where then
        UI.num("MFD_TX", where.cx); UI.num("MFD_TY", where.cy)
        local ox, oy, oz = where.x, where.y, where.z
        for _, s in ipairs(TRF.shown) do
            if n >= L.TRAFFIC then break end
            local kind = s.kind
            if where.mode == 2 or kind == "TA" or (where.mode == 3 and kind == "PA") then
                local e, nn = (s.az - oz) * where.k, (s.ax - ox) * where.k
                local d = sqrt(e * e + nn * nn)
                local sym = kind == "TA" and "t" or (kind == "PA" and "p" or "q")
                local vis = d <= where.lim
                if where.box and vis then
                    local a = rad(where.up)
                    local px, py = where.cx + e * cos(a) - nn * sin(a), where.cy + nn * cos(a) + e * sin(a)
                    vis = px > where.box[1] and px < where.box[2] and py > where.box[3] and py < where.box[4]
                end
                if not vis and kind == "TA" then
                    off = true
                    if where.edge then e, nn, sym, vis = e / d * where.lim, nn / d * where.lim, "h", true end       -- half a symbol on the outer ring
                end
                if vis then
                    n = n + 1
                    local q = "MR" .. n .. "_"
                    UI.num(q .. "X", e); UI.num(q .. "Y", nn)
                    UI.str(q .. "S", sym)
                    local dy = (s.ay - oy) / FT
                    local vs = (s.vy or 0) * 196.85
                    local arrow = vs > 500 and "u" or (vs < -500 and "d" or nil)
                    if arrow and kind == "TA" then arrow = arrow == "u" and "v" or "w" end
                    UI.str(q .. "A", names and arrow or " ")
                    local t = names and fmt("%s%02d", dy >= 0 and "+" or "-", min(99, floor(abs(dy) / 100 + 0.5))) or " "
                    local ta = kind == "TA"
                    UI.str(q .. "U", dy >= 0 and t or " "); UI.str(q .. "D", dy < 0 and t or " ")
                    UI.num(q .. "K", ta and 1 or 0)
                end
            end
        end
    end
    for i = n + 1, L.TRAFFIC do local q = "MR" .. i .. "_"; UI.str(q .. "S", " "); UI.str(q .. "A", " "); UI.str(q .. "U", " "); UI.str(q .. "D", " ") end
    return off
end

-- ------------------------------------------------------------------ the pages with a map. ms: settings of the navigation map, nil on the terrain page; wpt: waypoint of the information page
local SCALE_TOP, SCALE_H = -0.262, 0.0733                   -- elevation scale: top of its first band, height of a band
local BANDS = { 28000, 20000, 12000, 9000, 7000, 5000, 3000, 2000, 1000, 0, -1000 }
local function scale_y(ft)                                  -- height on the scale, bands of unequal span but equal size
    if ft >= 28000 then return SCALE_TOP - SCALE_H * max(0, 1 - (ft - 28000) / 8000) end
    for i = 2, #BANDS do if ft >= BANDS[i] then return SCALE_TOP - SCALE_H * (i - (ft - BANDS[i]) / (BANDS[i - 1] - BANDS[i])) end end
    return SCALE_TOP - SCALE_H * (11 + min(1, (-1000 - ft) / 1000))
end
local INF = { "HDG UP", "TRACK UP", "DTK UP", "NORTH UP" }
MAP.ORIENT = INF
local spots = {}
local had_hdg = false
function MAP.update(kind, c, dt, ms, wpt)
    MAP.ox, MAP.oz = c.x, c.z
    local new_legs = read_legs()
    if not kind then VIEW.set(nil); UI.lines_done(); UI.marks_done(); return end
    local o = {}
    local d = { on = true, follow = true, x = c.x, z = c.z, sx = 0, x0 = -1, x1 = 1, y0 = VIEW.BOT, y1 = VIEW.TOP, upf = 0 }
    local r, orient
    if kind == "TERRAIN" then
        r = TER_R[clamp(TER.i or 5, 1, #TER_R)]
        orient = 1
        d.sy = TER.arc and -0.867 or 0.05
        d.k = (TER.arc and 1.18 or 0.985) / (r * NM)
        d.topo, d.terr = false, true
        o.plan, o.apt, o.vor, o.int = TER.avn, TER.avn, TER.avn and 50 or nil, TER.avn and 10 or nil
        o.covered = { { 0.60, 0.98, 1.0, VIEW.TOP }, { 0.56, VIEW.BOT, 1.0, -0.80 } }
    else
        local s = ms or MAPSET[1]
        if ms then auto_zoom(ms, c) end
        r = RANGE[ms and ms.rng or MAP.wpt_rng]
        orient = s.orient
        if s.nup > 0 and r >= s.nup - 0.01 then orient = 4 end
        if orient == 3 and not c.gps_ok then orient = 2 end
        -- heading lost: the maps go over to TRACK UP and stay there until it is set back by hand; while the AHRS aligns that is only shown
        if had_hdg and not c.ahrs_ok then for i = 1, 2 do if MAPSET[i].orient == 1 then MAPSET[i].orient = 2 end end end
        had_hdg = c.ahrs_ok
        if orient == 1 and not c.ahrs_ok then orient = 2 end
        if orient == 2 and c.gs < 3 then orient = c.ahrs_ok and 1 or 4 end
        d.sy = orient == 4 and 0.095 or -0.17
        d.k = VIEW.RR / (r * NM)
        d.topo, d.terr = s.topo, s.terr and c.in_air ~= nil
        local dcl = s.dcl
        o.dcl = dcl
        o.plan, o.apt, o.towns = true, true, s.land
        o.vor, o.int = s.vor > 0 and s.vor, s.int > 0 and s.int
        o.clsc, o.clsd, o.show, o.aslab = s.clsc, s.clsd, ALTS[s.show], s.aslab
        o.taxi = s.taxi > 0 and r <= s.taxi + 0.01
        if s.grid > 0 and r <= s.grid + 0.01 then o.grid = grid_step(r) end
        local t = { "any=1" }
        local function put(k, n) if n and n ~= 0 then t[#t + 1] = k .. "=" .. n end end
        if s.land then
            put("water", 1); put("riv", r <= 100 and 1)
            if dcl < 1 then
                put("fwy", r <= 100 and (r <= 10 and 2 or 1)); put("hwy", r <= 25 and 1); put("loc", r <= 7.5 and 1); put("rail", r <= 7.5 and 1); put("bord", r <= 10 and 2 or 1)
            end
        else put("water", s.topo and 1) end
        if dcl < 1 and s.awy > 1 and r <= 150 then o.awy = s.awy - 1; put("awy", o.awy) end
        if dcl < 2 then
            put("grid", o.grid)
            put("clsc", r <= s.clsc + 0.01 and 1); put("clsd", r <= s.clsd + 0.01 and 1)
            if ALTS[s.show] < 1e8 then put("show", ALTS[s.show]) end
            if s.smart then put("smart", max(0, floor(c.alt / 500 + 0.5) * 500) + 1) end
        end
        if o.taxi and dcl < 3 then put("taxi", 1 + (TAXI and TAXI.n or 0)) end
        d.ov = table.concat(t, ";")
        if ms then
            o.covered = { { -1.0, 1.12, -0.42, VIEW.TOP }, { 0.60, 1.05, 1.0, VIEW.TOP } }
            if s.toposc and s.topo then o.covered[3] = { 0.60, VIEW.BOT, 1.0, 0.0 } end
        end
        if wpt then
            local w, q = L.WIN, L.WRING
            orient = 4
            d.sx, d.sy, d.x0, d.x1, d.y0, d.y1, d.k = 0, q.y, w[1], w[2], w[3], w[4], q.r / (r * NM)
            d.follow, d.x, d.z = false, wpt.x, wpt.z
            wpt.msym = wpt.k == "A" and apt_sym(wpt) or (wpt.k == "V" and vor_sym(wpt) or (wpt.k == "N" and "N" or (wpt.k == "I" and "I" or "U")))
            o.mark = wpt
            o.covered = { { -1, w[4] - 0.34, -0.56, w[4] }, { -0.71 * q.r - 0.12, q.y + 0.71 * q.r - 0.045, -0.71 * q.r + 0.12, q.y + 0.71 * q.r + 0.045 } }
        end
    end
    d.ov = d.ov or "any=0"
    d.orient = orient
    if MAP.ptr then d.follow, d.x, d.z, d.orient, d.upf = false, MAP.ptr.cx, MAP.ptr.cz, 5, MAP.ptr.up end
    if not c.gps_pos then d.follow = false; if VIEW.x then d.x, d.z = VIEW.x, VIEW.z end end
    VIEW.set(d)
    if not VIEW.x or not CELLS.ready() or VIEW.k ~= d.k then VIEW.now, MAP.t = true, nil return end          -- (the picture of this scale begins with the next update)
    -- ---------------- symbols, names, legs
    o.r, o.x0, o.x1, o.y0, o.y1 = r, d.x0, d.x1, d.y0, d.y1
    MAP.t = (MAP.t or 0) - dt
    local key = kind .. d.k .. ":" .. CELLS.gen .. ":" .. orient .. ":" .. (ms and ms.dcl or 0) .. tostring(wpt) .. tostring(TER.avn) .. tostring(TER.arc) .. tostring(MAP.ptr and MAP.ptr.hit)
    if MAP.t <= 0 or key ~= MAP.key or new_legs then
        MAP.key, MAP.t = key, 1.0
        if MAP.ptr then under() end
        place(o)
    end
    draw_legs(o.plan and not wpt or wpt ~= nil)
    -- ---------------- fixed things over it
    UI.num("MFD_RINGV", kind == "MAP" and (c.gps_pos and 1 or 0) or 0)
    UI.num("MFD_RING2", ms and ms.ring2 and 1 or 0)
    UI.num("MFD_OWNV", c.gps_pos and 1 or 0)
    UI.num("MFD_NOGPS", (c.gps_pos or wpt) and 0 or 1)
    if ms then
        local t = MAP.rng_txt(r)
        UI.str("MFD_RNGT", t); UI.num("MFD_RNGN", clamp(UI.len(t), 3, 6)); UI.num("MFD_AUTOV", MAP.auto_on(ms) and 1 or 0)
    elseif wpt then UI.str("MFD_WRNG", MAP.rng_txt(r)) end
    UI.str("MFD_ORNT", MAP.ptr and " " or (kind == "TERRAIN" and "HDG UP" or INF[orient]))
    -- track vector: dashed, with an arrow head
    local tv = ms and SEC[ms.trkv] or 0
    local on = tv > 0 and c.gps_ok and c.gs > 5
    UI.num("MFD_TVV", on and 1 or 0)
    if on then
        local len = clamp(c.gs / 3600 * tv * NM * d.k, 0.08, 2.4)
        UI.num("MFD_TVL", len); UI.str("MFD_TVS", UI.long(len - 0.02, true)); pset("MFD_TVR", -rad(c.trk_t))
    end
    -- where the selected altitude is reached
    local av = 0
    if ms and ms.arc and c.in_air and c.gps_pos and abs(c.vs) >= 150 and c.alt_sel and (c.alt_sel - c.alt) * c.vs > 0 and abs(c.alt_sel - c.alt) > 50 then
        local q = (c.alt_sel - c.alt) / c.vs / 60 * c.gs * NM * d.k
        if q > 0.10 and q < 2.0 then av = q < 0.35 and 1 or (q < 0.8 and 2 or 3); pset("MFD_ARCY", q); pset("MFD_TVR", -rad(c.trk_t)) end
    end
    UI.num("MFD_ARCV", av)
    -- wind
    local wv = ms and ms.wind and not MAP.ptr
    UI.num("MFD_WINDV", wv and 1 or 0)
    if wv then
        UI.num("MFD_WINDA", c.wind_ok and c.wspd > 1 and 1 or 0)
        if c.wind_ok then pset("MFD_WINDR", rad(wrap180(VIEW.up - c.wfrom))) end
        UI.str("MFD_WINDT", c.wind_ok and fmt_spd(c.wspd) or "---" .. sc("KT"))
    end
    -- elevation scale
    local sv = ms and ms.toposc and ms.topo and not MAP.ptr
    UI.num("MFD_SCV", sv and 1 or 0)
    if sv then
        MAP.st = (MAP.st or 0) - dt
        if MAP.st <= 0 then
            MAP.st = 1.0
            local lo, hi = CELLS.range()
            if hi > lo - 1 and hi > -1e8 then
                lo, hi = lo / FT, hi / FT
                UI.str("MFD_ELMAX", fmt("%d", floor((SET.alt_units == "METERS" and hi * FT or hi) + 0.5))); UI.str("MFD_ELMIN", fmt("%d", floor((SET.alt_units == "METERS" and lo * FT or lo) + 0.5)))
                local a, b = scale_y(hi), scale_y(lo)
                UI.num("MFD_BRT", a); UI.num("MFD_BRB", b); UI.str("MFD_BRS", UI.long(max(0.01, a - b)))
            end
            local g = c.ground and scale_y(c.ground / FT) or VIEW.BOT
            UI.str("MFD_GNDS", UI.long(max(0.005, g - VIEW.BOT)))
        end
        UI.num("MFD_ALTY", floor(scale_y(c.alt) * 200) / 200)
    end
    UI.num("MFD_TSV", (kind == "TERRAIN" or (ms and ms.terr and ms.terrsc and not sv)) and 1 or 0)
    UI.num("MFD_ICT", ms and ms.terr and 1 or 0)
    -- ---------------- pointer and its window
    local p = MAP.ptr
    UI.num("MFD_PTRW", p and 1 or 0)
    if p then
        p.t = p.t + dt
        local X, Y = VIEW.project(p.x, p.z)
        UI.num("MFD_PTRX", X); UI.num("MFD_PTRY", Y)
        UI.num("MFD_PTRV", (p.t % 1.0) < 0.75 and 1 or 0)
        UI.num("MFD_PTRE", p.measure and not p.from and 1 or 0)
        under()
        local fx, fz = c.x, c.z
        if p.from then fx, fz = p.from.x, p.from.z end
        local dis, b = DB.dist(fx, fz, p.x, p.z) / NM, DB.brg(fx, fz, p.x, p.z)
        local T = function(x, y, s, col, side) UI.T(x, y, s, col, side) end
        UI.layer(2)
        local y1, y2, y3 = 1.268, 1.170, 1.072
        local la, lo = GEO.ll(p.x, p.z)
        local ll1, ll2 = "", ""
        if la then ll1, ll2 = MAP.lat_lon(la, lo) end
        if p.measure then
            T(-0.95, y1, "DISTANCE/BEARING", "W")
            T(-0.95, y2, fmt_dis(dis, dis < 100), "C"); T(-0.60, y2, fmt_ang(nav_ang(b)), "C")
            T(-0.95, y3, p.from and "FROM THE REFERENCE POINT" or "Press \"ENT\" to set the reference", "W")
        else
            local h = p.hits and p.hits[p.hit or 1]
            T(-0.95, y1, "DIS", "W"); T(-0.80, y1, fmt_dis(dis, dis < 100), "C"); T(-0.50, y1, "BRG", "W"); T(-0.35, y1, fmt_ang(nav_ang(b)), "C")
            local el
            if Terrain then local ok, q = pcall(Terrain.GetHeight, p.x, p.z); el = ok and tonumber(q) end
            T(-0.95, y2, "ELEV", "W"); T(-0.76, y2, el and fmt_alt(el / FT) or "_____", "C")
            T(-0.42, y2, "ETE", "W"); T(-0.27, y2, MAP.ete(dis, c.gs), "C")
            if h then
                T(-0.95, y3, h.w.name, "C")
                T(-0.68, y3, #p.hits > 1 and fmt("\"CLR\": next item (%d of %d)", p.hit or 1, #p.hits) or "Press \"ENT\" for waypoint info", "W")
            elseif p.asp then T(-0.95, y3, p.asp.name .. "  " .. fmt_alt(p.asp.hi) .. " / " .. (p.asp.lo and fmt_alt(p.asp.lo) or "SFC"), "C") end
        end
        T(0.955, y1, ll1, "C", "r"); T(0.955, y2, ll2, "C", "r")
        UI.layer(1)
    end
    MAP.extra = nil
    if p and p.from then MAP.extra = { { p.from.x, p.from.z, p.x, p.z } }
    elseif ms and ms.ext > 0 and r <= ms.ext + 0.01 then MAP.extra = MAP.runway_line() end
end
-- extended centre line of the destination's runway (10 NM), when an approach is in the plan or on the last airport's longest runway into the wind
function MAP.runway_line()
    local l = MAP.legs[MAP.n or 0]
    local s = P("DA20_LGR"):get()                                                 -- runway of the approach: x,z,course from the GNS
    local x, z, crs = string.match(type(s) == "string" and s or "", "(%-?%d+),(%-?%d+),([%d%.]+)")
    if not (l and x) then return nil end
    x, z, crs = tonumber(x), tonumber(z), rad(tonumber(crs) + 180)
    return { { x, z, x + cos(crs) * 10 * NM, z + sin(crs) * 10 * NM } }
end
function MAP.ete(nm, gs)
    if not (gs and gs > 5) then return "__:__" end
    local m = nm / gs * 60
    if m >= 60 then m = min(m, 5999); return fmt("%02d:%02d", floor(m / 60), floor(m % 60)) end
    return fmt("%02d:%02d", floor(m), floor(m * 60) % 60)
end
function MAP.lat_lon(la, lo)
    local function dm(v, p, n, w)
        local q = floor(abs(v) * 6000 + 0.5)
        return fmt("%s%s%0" .. w .. "d%s%05.2f'", v >= 0 and p or n, w == 2 and " " or "", floor(q / 6000), DEG, (q % 6000) / 100)
    end
    return dm(la, "N", "S", 2), dm(lo, "E", "W", 3)
end
function MAP.terrain_zoom(s) TER.i = clamp((TER.i or 5) + s, 1, #TER_R); VIEW.now = true end
function MAP.terrain_range() return TER_R[TER.i or 5] end
