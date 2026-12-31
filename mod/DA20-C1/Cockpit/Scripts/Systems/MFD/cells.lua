-- G500 MFD: the map picture. It is laid out in squares ("blocks") of 32 x 32 cells that lie fixed on the ground, north up; a cell is 1/64 of
-- half the display's width. A row of a block is one text in the font da20_cells, whose letters are flat colours: 30 heights in 5 shades (light
-- from the north west), water, roads, borders, airspace, runways ... The page (Indicators/MFD/map.lua) has places for 40 blocks in a group
-- that slides and turns with the aircraft: a block is worked out once and then only moves.
--   CELLS.frame(v)   what is to be seen (10 times a second); v: see below       CELLS.work(dt)   works on it, a little in every update
-- In a shared cockpit both computers do this for themselves from the same v, so that the picture need not go over the network.
CELLS = { gen = 0, SLOTS = 40 }
local C = CELLS
local floor, ceil, abs, max, min, sqrt, sin, cos, rad = math.floor, math.ceil, math.abs, math.max, math.min, math.sqrt, math.sin, math.cos, math.rad
local concat, char = table.concat, string.char
local N, S = 32, 0.5                                   -- cells of a block along one side, its size in display units
local FT = 0.3048
local GetHeight, GetType = Terrain and Terrain.GetHeight, Terrain and Terrain.GetSurfaceType
local clock = type(os) == "table" and type(os.clock) == "function" and os.clock or nil

-- ------------------------------------------------------------------ colours: letters in the order of the font (tools/gen_g500_fonts.py)
local CODE = {}
for _, r in ipairs({ { 33, 47 }, { 58, 95 }, { 97, 126 }, { 161, 255 } }) do
    for k = r[1], r[2] do CODE[#CODE + 1] = k < 128 and char(k) or (k < 192 and "\194" .. char(k) or "\195" .. char(k - 64)) end
end
local LEVELS = { -1400, -500, 0, 200, 400, 600, 800, 1000, 1130, 1270, 1410, 1550, 1700, 1850, 2000, 2400, 3000, 3500, 4000, 4500, 5000, 5700, 6400, 7000, 8000, 9500, 12000, 16000, 20000, 28000 }
local TOPO = {}                                        -- [shade 0-4][height in steps of 5 m]
for s = 0, 4 do
    local t, k = {}, 1
    for i = -120, 1900 do
        local ft = (i + 0.5) * 5 / FT
        while k < 30 and ft > (LEVELS[k] + LEVELS[k + 1]) / 2 do k = k + 1 end
        t[i] = CODE[s * 32 + k]
    end
    TOPO[s] = t
end
local COL = {}
do
    local at = { 32, 64, 96, 128, 31, 63, 95, 127, 159 }
    for p = 160, 180 do at[#at + 1] = p end
    for i, n in ipairs({ "W", "V", "F", "B", "C", "T", "N", "g", "b", "c", "d", "G", "R", "Y", "K", "rw", "rl", "tw", "ap", "bd", "L", "M", "a" }) do COL[n] = CODE[at[i]] end
end
C.COL = COL

-- ------------------------------------------------------------------ places on the page
local place = {}
for s = 1, C.SLOTS do
    local p = { h = {}, was = {}, X = get_param_handle("MB" .. s .. "_X"), Y = get_param_handle("MB" .. s .. "_Y"), V = get_param_handle("MB" .. s .. "_V"), on = false }
    for r = 1, N do p.h[r] = get_param_handle("MB" .. s .. "_" .. r); p.h[r]:set(" "); p.was[r] = " " end
    p.V:set(0); p.X:set(0); p.Y:set(0)
    place[s] = p
end
local free = {}
for s = C.SLOTS, 1, -1 do free[#free + 1] = s end

local V, O = nil, {}                                   -- what is to be seen, its overlays
local Z                                                -- blocks of the present scale: { k = display units per metre, c = metres per cell, rx, rz = origin (blocks), b = {} }
local zooms, order = {}, {}
local seen, near = {}, {}                              -- blocks to be seen, and those around them, nearest first
local job                                              -- the block being worked on

local function hide(b) local s = b.s; if s then place[s].V:set(0); free[#free + 1] = s; b.s = nil end end
local function show(b)
    local s = b.s
    if not s then
        s = table.remove(free)
        if not s then return end
        b.s = s
        local p = place[s]
        p.X:set((b.z - Z.rz) * S); p.Y:set((b.x - Z.rx) * S)
    end
    local p = place[s]
    local was, h = p.was, p.h
    for r = 1, N do local t = b.rows[r]; if was[r] ~= t then was[r] = t; h[r]:set(t) end end
    p.V:set(1)
end

-- where a point of the ground lies in the sliding group (display units from its origin)
function C.xy(x, z) return z * Z.k - Z.rz * S, x * Z.k - Z.rx * S end
function C.ready() return Z ~= nil end
function C.origin() return Z.rx, Z.rz end

local function scale(k, x, z)
    if Z and Z.k == k then return end
    if Z then for _, b in pairs(Z.b) do hide(b) end end
    job = nil
    local q = zooms[k]
    if not q then
        q = { k = k, c = 1 / (64 * k), b = {}, n = 0 }
        zooms[k] = q
    end
    for i = #order, 1, -1 do if order[i] == q then table.remove(order, i) end end
    order[#order + 1] = q
    if #order > 5 then zooms[order[1].k] = nil; table.remove(order, 1) end      -- the pictures of the last scales are kept
    Z = q
    Z.rx, Z.rz = floor(x * k / S), floor(z * k / S)
    C.gen = C.gen + 1
    C.hurry = 0.6                                                               -- a new scale may take a little more time per update
end

-- blocks in the window (m: a little more), nearest to the aircraft first
local function find(m)
    local a = rad(V.up)
    local ca, sa = cos(a), sin(a)
    local hw, hh = (V.x1 - V.x0) / 2 + m, (V.y1 - V.y0) / 2 + m
    local cx, cy = (V.x0 + V.x1) / 2 - V.sx, (V.y0 + V.y1) / 2 - V.sy
    local mn, me = cy * ca - cx * sa, cy * sa + cx * ca
    local pn, pe = V.x * Z.k + mn, V.z * Z.k + me
    local en, ee = hh * abs(ca) + hw * abs(sa), hh * abs(sa) + hw * abs(ca)
    local q = S / 2 * (abs(ca) + abs(sa))
    local list = {}
    for bx = floor((pn - en) / S), floor((pn + en) / S) do
        for bz = floor((pe - ee) / S), floor((pe + ee) / S) do
            local dn, de = (bx + 0.5) * S - pn, (bz + 0.5) * S - pe
            if abs(de * ca - dn * sa) < hw + q and abs(dn * ca + de * sa) < hh + q then
                local key = (bx + 1048576) * 2097152 + bz
                local b = Z.b[key]
                if not b then b = { x = bx, z = bz, q = 0, row = 0, key = key }; Z.b[key] = b; Z.n = Z.n + 1 end
                b.d = (dn + mn) ^ 2 + (de + me) ^ 2
                list[#list + 1] = b
            end
        end
    end
    table.sort(list, function(p, q_) return p.d < q_.d end)
    return list
end

local parsed_ov
local tick = 0
-- v: on; x, z = ground position drawn at the display point sx, sy; up = true direction at the top; k = display units per metre; x0, x1, y0, y1 = window;
--    topo = heights in colours; terr = red and yellow against the altitude alt (m); ov = overlays as text, "name=number;..." (see marks below)
function C.frame(v)
    if not (v and v.on) then
        if V then for _, b in pairs(Z and Z.b or {}) do hide(b) end end
        V, job = nil, nil
        return
    end
    V = v
    scale(v.k, v.x, v.z)
    local rx, rz = v.rx or Z.rx, v.rz or Z.rz                                        -- (given on the right seat: the origin of the left one)
    if not v.rx and (abs(v.x * v.k - rx * S) > 400 or abs(v.z * v.k - rz * S) > 400) then      -- far from the origin: a new one, or the numbers get coarse
        rx, rz = floor(v.x * v.k / S), floor(v.z * v.k / S)
    end
    if rx ~= Z.rx or rz ~= Z.rz then
        Z.rx, Z.rz = rx, rz
        for _, b in pairs(Z.b) do hide(b) end
        C.gen = C.gen + 1
    end
    if parsed_ov ~= v.ov then
        parsed_ov = v.ov; O = {}
        for key, n in string.gmatch(v.ov or "", "(%a+)=(%-?[%d%.]+)") do O[key] = tonumber(n) end
    end
    v.sig = (v.topo and "P" or "") .. (v.terr and "T" .. floor(v.alt / 15.24) or "") .. (v.ov or "")
    seen = find(0.03)
    tick = tick + 1
    for _, b in ipairs(seen) do b.t = tick end
    for _, b in pairs(Z.b) do if b.s and b.t ~= tick then hide(b) end end
    for _, b in ipairs(seen) do if b.rows and not b.s then show(b) end end
    if tick % 5 == 0 or #near == 0 then near = find(0.45) end
    if Z.n > 150 then                                     -- blocks left far behind are dropped
        for _, b in ipairs(near) do b.t = tick end
        for key, b in pairs(Z.b) do if b.t ~= tick then Z.b[key] = nil; Z.n = Z.n - 1 end end
        if job and job.t ~= tick then job = nil end
    end
end

-- where the sliding group stands: called in every update
function C.slide(x, z)
    if not Z then return 0, 0 end
    return Z.rz * S - z * Z.k, Z.rx * S - x * Z.k
end

-- ------------------------------------------------------------------ the ground: heights, water
local function water(x, z)
    local st = GetType and GetType(x, z)
    return st == "sea" or st == "lake" or (st == "river" and Z.c < 150) or st == 2 or st == 3
end
-- first look: 8 x 8 points
local function rough(b)
    local c = Z.c
    local h, w, n = {}, {}, 0
    for i = 0, 7 do
        for j = 0, 7 do
            local x, z = (b.x * N + i * 4 + 2) * c, (b.z * N + j * 4 + 2) * c
            local k = i * 8 + j + 1
            h[k] = GetHeight(x, z) or 0
            if h[k] < 3500 and water(x, z) then w[k] = true; n = n + 1 end
        end
    end
    b.rh, b.rw, b.wet = h, w, n == 64
end
-- every cell and one around the block
local function row_heights(b, r)
    local c, h = Z.c, b.h
    local x = (b.x * N + r - 0.5) * c
    local z0 = (b.z * N - 0.5) * c
    local i = r * 34
    for q = 0, 33 do h[i + q + 1] = GetHeight(x, z0 + q * c) or 0 end
end
-- water is flat: DCS is asked only where neighbours are equally high
local function row_water(b, g)
    local c, h, w = Z.c, b.h, b.w
    for q = 1, 31, 2 do
        local i = (g * 2 + 1) * 34 + q + 1
        local a = h[i]
        if a < 3500 then
            local e, n, ne = h[i + 1], h[i + 34], h[i + 35]
            if abs(e - a) < 0.002 and abs(n - a) < 0.002 and abs(ne - a) < 0.002 then
                if water((b.x * N + g * 2 + 1) * c, (b.z * N + q) * c) then w[i], w[i + 1], w[i + 34], w[i + 35] = true, true, true, true end
            else
                for u = 0, 1 do for v = 0, 1 do
                    local j = i + u * 34 + v
                    local p = h[j]
                    if (abs(h[j - 1] - p) < 0.002 or abs(h[j + 1] - p) < 0.002 or abs(h[j - 34] - p) < 0.002 or abs(h[j + 34] - p) < 0.002)
                        and water((b.x * N + g * 2 + u + 0.5) * c, (b.z * N + q - 1 + v + 0.5) * c) then w[j] = true end
                end end
            end
        end
    end
end

-- ------------------------------------------------------------------ lines and areas over the ground, in cells of the block being painted
local cell = {}
for i = 1, N * N do cell[i] = " " end
local bx0, bz0 = 0, 0                                    -- first cell of the block
-- a line from the ground point x0, z0 to x1, z1; w cells wide, on / off: dashes in cells counted from its beginning (so they fit across blocks)
local function line(x0, z0, x1, z1, code, w, on, off)
    local ic = 64 * Z.k
    local c0, r0, c1, r1 = z0 * ic - bz0, x0 * ic - bx0, z1 * ic - bz0, x1 * ic - bx0
    local dc, dr = c1 - c0, r1 - r0
    local t0, t1 = 0, 1
    w = w or 1
    local lo, hi = -w, N + w
    if dc == 0 then if c0 < lo or c0 > hi then return end
    else local p, q = (lo - c0) / dc, (hi - c0) / dc; if p > q then p, q = q, p end; if p > t0 then t0 = p end; if q < t1 then t1 = q end end
    if dr == 0 then if r0 < lo or r0 > hi then return end
    else local p, q = (lo - r0) / dr, (hi - r0) / dr; if p > q then p, q = q, p end; if p > t0 then t0 = p end; if q < t1 then t1 = q end end
    if t0 >= t1 then return end
    local steep = abs(dr) > abs(dc)
    local full = max(steep and abs(dr) or abs(dc), 1e-6)
    local sc, sr = dc / full, dr / full
    local h = (w - 1) / 2
    if steep then c0 = c0 - h else r0 = r0 - h end
    local pc, pr
    for i = ceil(full * t0), floor(full * t1) do
        if not on or i % (on + off) < on then
            local c, r = floor(c0 + sc * i), floor(r0 + sr * i)
            if w == 1 then                                 -- (no gaps at the corners of a thin slanting line)
                if pc and c ~= pc and r ~= pr and c >= 0 and c < N and pr >= 0 and pr < N then cell[pr * N + c + 1] = code end
                pc, pr = c, r
            end
            for j = 0, w - 1 do
                local cc, rr = steep and c + j or c, steep and r or r + j
                if cc >= 0 and cc < N and rr >= 0 and rr < N then cell[rr * N + cc + 1] = code end
            end
        else pc = nil end
    end
end
-- a strip of the ground hw metres to either side of a line
local function strip(x0, z0, x1, z1, hw, code)
    local ic = 64 * Z.k
    local c0, r0, c1, r1, h = z0 * ic - bz0 - 0.5, x0 * ic - bx0 - 0.5, z1 * ic - bz0 - 0.5, x1 * ic - bx0 - 0.5, max(0.5, hw * ic)
    local ca, cb = max(0, ceil(min(c0, c1) - h)), min(N - 1, floor(max(c0, c1) + h))
    local ra, rb = max(0, ceil(min(r0, r1) - h)), min(N - 1, floor(max(r0, r1) + h))
    if ca > cb or ra > rb then return end
    local dc, dr = c1 - c0, r1 - r0
    local l2 = dc * dc + dr * dr
    for r = ra, rb do
        for c = ca, cb do
            local t = l2 > 0 and ((c - c0) * dc + (r - r0) * dr) / l2 or 0
            if t < 0 then t = 0 elseif t > 1 then t = 1 end
            local ex, ey = c - c0 - dc * t, r - r0 - dr * t
            if ex * ex + ey * ey <= h * h then cell[r * N + c + 1] = code end
        end
    end
end
local function paths(list, code, w, on, off, x0, x1, z0, z1)
    for _, l in ipairs(list) do
        if l.x1 > x0 and l.x0 < x1 and l.z1 > z0 and l.z0 < z1 then
            local px, pz = l[1], l[2]
            for i = 3, #l, 2 do
                local qx, qz = l[i], l[i + 1]
                if not (px < x0 and qx < x0 or px > x1 and qx > x1 or pz < z0 and qz < z0 or pz > z1 and qz > z1) then line(px, pz, qx, qz, code, w, on, off) end
                px, pz = qx, qz
            end
        end
    end
end
-- circle of an airspace (r in metres), when it runs through the block
local function circle(x, z, r, code, w, on, off, x0, x1, z0, z1)
    local nx, nz = max(x0 - x, 0, x - x1), max(z0 - z, 0, z - z1)
    if nx * nx + nz * nz > r * r then return end
    local fx, fz = max(abs(x0 - x), abs(x1 - x)), max(abs(z0 - z), abs(z1 - z))
    if fx * fx + fz * fz < r * r then return end
    local n = max(48, min(360, floor(r * 64 * Z.k * 1.5)))
    local px, pz = x + r, z
    for i = 1, n do
        local a = i / n * 6.283185307
        local qx, qz = x + r * cos(a), z + r * sin(a)
        if not on or i % 2 == 0 then line(px, pz, qx, qz, code, w) end
        px, pz = qx, qz
    end
end

local LAY = { { "riv", "V", "V" }, { "rail", "T", "T", 3, 2 }, { "loc", "C", "C" }, { "hwy", "B", "B" }, { "fwy", "A", "F" }, { "bord", "N", "N", 5, 4 } }
local function overlays(b)
    local c = Z.c
    local x0, z0 = b.x * N * c, b.z * N * c
    local x1, z1 = x0 + N * c, z0 + N * c
    local m = 2 * c
    x0, x1, z0, z1 = x0 - m, x1 + m, z0 - m, z1 + m
    if GEO.data then
        local lv = c < 700 and 1 or (c < 4500 and 2 or 3)
        local size = GEO.data.tiles[lv].size
        for ix = floor(x0 / size), floor(x1 / size) do
            for iz = floor(z0 / size), floor(z1 / size) do
                local t = GEO.tile(lv, ix, iz)
                if t then
                    for _, q in ipairs(LAY) do
                        local w = O[q[1]] or 0
                        if w > 0 and t[q[2]] and t[q[2]] ~= "F" then paths(t[q[2]], COL[q[3]], w, q[4], q[5], x0, x1, z0, z1) end
                    end
                end
            end
        end
        local st = O.grid or 0
        if st > 0 then
            local a0, o0 = GEO.ll(x0, z0); local a1, o1 = GEO.ll(x1, z1); local a2, o2 = GEO.ll(x0, z1); local a3, o3 = GEO.ll(x1, z0)
            local la0, la1, lo0, lo1 = min(a0, a2), max(a1, a3), min(o0, o3), max(o1, o2)
            for a = ceil(la0 / st), floor(la1 / st) do
                local px, pz = GEO.xz(a * st, lo0); local qx, qz = GEO.xz(a * st, lo1)
                line(px, pz, qx, qz, COL.g, 1, 3, 3)
            end
            for o = ceil(lo0 / st), floor(lo1 / st) do
                local px, pz = GEO.xz(la0, o * st); local qx, qz = GEO.xz(la1, o * st)
                line(px, pz, qx, qz, COL.g, 1, 3, 3)
            end
        end
    end
    -- airways: 1 all, 2 low, 3 high
    local aw = O.awy or 0
    if aw > 0 then
        for _, q in ipairs(DB.awy) do
            if q.x1 > x0 and q.x0 < x1 and q.z1 > z0 and q.z0 < z1 and (aw == 1 or q.t == aw - 1) then line(q[1], q[2], q[3], q[4], COL.a, 1) end
        end
    end
    -- airspace: class C solid magenta, class D dashed blue; grey when far above or below ("smart airspace")
    for _, s in ipairs(DB.asp) do
        if (O[s.cls == "C" and "clsc" or "clsd"] or 0) > 0 and (s.lo or 0) <= (O.show or 1e9) then
            local col = s.cls == "C" and COL.c or COL.d
            if (O.smart or -1) >= 0 then
                local gap = 1000 + min(1000, max(0, O.smart) / 10)
                if O.smart > s.hi + gap or O.smart < (s.lo or 0) - gap then col = COL.G end
            end
            circle(s.x, s.z, s.r, col, (s.cls == "D" or Z.c > 1200) and 1 or 2, s.cls == "D", 1, x0, x1, z0, z1)
        end
    end
    -- the airport picture (Taxiways): parking areas, taxiways, runways with their centre lines
    if (O.taxi or 0) > 0 then
        for _, a in ipairs(DB.apt) do
            if abs(a.x - (x0 + x1) / 2) < 6000 + N * c and abs(a.z - (z0 + z1) / 2) < 6000 + N * c then
                local t = TAXI and TAXI[a]
                if t then
                    for _, p in ipairs(t.stand or {}) do if p[1] > x0 - 60 and p[1] < x1 + 60 and p[2] > z0 - 60 and p[2] < z1 + 60 then strip(p[1], p[2], p[1], p[2], p[3], COL.ap) end end
                    for _, l in ipairs(t.way or {}) do
                        if l.x1 > x0 - 40 and l.x0 < x1 + 40 and l.z1 > z0 - 40 and l.z0 < z1 + 40 then
                            for i = 3, #l, 2 do strip(l[i - 2], l[i - 1], l[i], l[i + 1], l.w / 2, COL.tw) end
                        end
                    end
                end
                for _, q in ipairs(a.rw or {}) do
                    strip(q.x1, q.z1, q.x2, q.z2, (tonumber(q.width) or 45) / 2, COL.rw)
                    if c < 3.5 then line(q.x1, q.z1, q.x2, q.z2, COL.rl, 2, 6, 5) end
                end
            end
        end
    end
end

-- ------------------------------------------------------------------ colours of a block
local BLANK = {}
for r = 1, N do BLANK[r] = " " end
local function paint(b)
    local topo, terr, alt = V.topo, V.terr, V.alt
    local wcol = (O.water or 0) > 0 and COL.W or " "
    bx0, bz0 = b.x * N, b.z * N
    if b.wet and b.q ~= 2 then
        for i = 1, N * N do cell[i] = wcol end
    elseif b.q == 1 then
        local T = TOPO[2]
        for i = 0, 7 do
            for j = 0, 7 do
                local k = i * 8 + j + 1
                local h = b.rh[k]
                local code = topo and T[floor(h * 0.2)] or " "
                if b.rw[k] then code = wcol
                elseif terr then local d = alt - h; if d < 30.48 then code = COL.R elseif d < 304.8 then code = COL.Y end end
                for u = 0, 3 do local n = (i * 4 + u) * N + j * 4; cell[n + 1], cell[n + 2], cell[n + 3], cell[n + 4] = code, code, code, code end
            end
        end
    else
        local H, W = b.h, b.w
        local c = Z.c
        -- slopes look flatter in larger cells: the shading is made stronger there
        local g = 4.2 * max(1, (c / 60)) ^ 0.45 / (2 * c)
        local T0, T1, T2, T3, T4 = TOPO[0], TOPO[1], TOPO[2], TOPO[3], TOPO[4]
        local R_, Y_ = COL.R, COL.Y
        local n = 0
        for r = 1, N do
            local i = r * 34 + 1
            for _ = 1, N do
                i = i + 1
                n = n + 1
                if W[i] then cell[n] = wcol
                else
                    local h = H[i]
                    local d = terr and alt - h or 1e9
                    if d < 30.48 then cell[n] = R_
                    elseif d < 304.8 then cell[n] = Y_
                    elseif topo then
                        local s = ((H[i + 1] - H[i - 1]) - (H[i + 34] - H[i - 34])) * g
                        local e = floor(h * 0.2)
                        cell[n] = s > 1.5 and T4[e] or (s > 0.5 and T3[e] or (s > -0.5 and T2[e] or (s > -1.5 and T1[e] or T0[e])))
                    else cell[n] = " " end
                end
            end
        end
    end
    if O.any then overlays(b) end
    local rows = b.rows or {}
    for r = 1, N do
        local t = concat(cell, "", (r - 1) * N + 1, r * N)
        rows[r] = t
    end
    b.rows, b.sig, b.sq = rows, V.sig, b.q
end

-- ------------------------------------------------------------------ the work, in small pieces
local function finish(b) paint(b); if b.t == tick or b.s then show(b) end end
local function step()
    local b = job
    if not b then
        -- first everything that is to be seen once roughly, then what has changed, then finely, then the blocks around
        for _, q in ipairs(seen) do if q.q == 0 then b = q break end end
        if not b then for _, q in ipairs(seen) do if q.sig ~= V.sig or q.sq ~= q.q then finish(q) return true end end end
        if not b then for _, q in ipairs(seen) do if q.q == 1 then b = q break end end end
        if not b then for _, q in ipairs(near) do if q.q < 2 then b = q break end end end
        if not b then return false end
        if b.q == 0 then
            rough(b)
            b.q = b.wet and 3 or 1                       -- (3: nothing but water)
            finish(b)
            return true
        end
        b.h, b.w, b.row = {}, {}, 0
        job = b
    end
    if b.row < 34 then row_heights(b, b.row); b.row = b.row + 1
    elseif b.row < 50 then row_water(b, b.row - 34); b.row = b.row + 1
    else
        b.q, job = 2, nil
        b.rh, b.rw = nil, nil
        finish(b)
    end
    return true
end

local wall, credit = nil, 0
C.hurry = 0
-- at most a tenth of the time that has really passed (and never more than 2 ms at once): when the game falls behind it runs these updates faster
-- than real time to catch up, and the map must not make that worse
function C.work(dt)
    if not (V and Z and GetHeight) then return end
    C.hurry = max(0, C.hurry - dt)
    if not clock then
        for _ = 1, 6 do if not step() then return end end
        return
    end
    local t0 = clock()
    local top = C.hurry > 0 and 0.004 or 0.002
    credit = min(top, credit + max(0, t0 - (wall or t0 - dt)) * (C.hurry > 0 and 0.22 or 0.10))
    wall = t0
    if credit <= 0 then return end
    local lim = pget("DA20_LUA_BEHIND") > 0.5 and credit / 4 or credit
    repeat
        local ok, more = pcall(step)
        if not ok then C.err = more; if job then job.q, job = 3, nil end return end
    until not more or clock() - t0 > lim
    credit = credit - (clock() - t0)
end

-- lowest and highest ground in the picture (metres)
function C.range()
    local lo, hi = 1e9, -1e9
    for _, b in ipairs(seen) do
        if b.lo == nil or b.lq ~= b.q then
            local h = b.q == 2 and b.h or b.rh
            local a, z = 1e9, -1e9
            if h then for i = 1, #h do local v = h[i]; if v < a then a = v end; if v > z then z = v end end end
            b.lo, b.hi, b.lq = a, z, b.q
        end
        if b.lo < lo then lo = b.lo end
        if b.hi > hi then hi = b.hi end
    end
    return lo, hi
end
-- all blocks are painted anew (new data)
function C.repaint() for _, q in pairs(zooms) do for _, b in pairs(q.b) do b.sig = nil end end end
-- for the tests: how far the picture is
function C.state() local n, r, f = #seen, 0, 0; for _, b in ipairs(seen) do if b.rows then r = r + 1 end if b.q >= 2 then f = f + 1 end end return n, r, f end
