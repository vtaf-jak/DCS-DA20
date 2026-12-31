-- GNS 430W: the picture made of small blocks in which the map's lines and areas are drawn (rows of texts, Indicators/GNS430/page.lua)
dofile(LockOn_Options.script_path .. "Systems/navmap.lua")
local GEO = GEO
local floor, ceil, sin, cos, rad, abs, max, min = math.floor, math.ceil, math.sin, math.cos, math.rad, math.abs, math.max, math.min

-- ------------------------------------------------------------------ the picture: GNS_RROWS rows of GNS_RCOLS blocks, one layer for each colour
local NC, NR, PXS, X0 = GNS_RCOLS, GNS_RROWS, GNS_RPX, GNS_RX0
local R = { ch = {} }
RAS = R
for k, c in ipairs(GNS_RCH) do R.ch[c] = k end
R.ch.Y, R.ch.R = R.ch.A, R.ch.B                    -- (terrain page: the same rows in other colours)
local nch = #GNS_RCH
local cell, top, last, out = {}, {}, {}, {}
for k = 1, nch do
    cell[k], top[k], last[k], out[k] = {}, {}, {}, {}
    for r = 1, NR do
        local t = {}
        for c = 1, NC do t[c] = " " end
        cell[k][r], top[k][r], last[k][r], out[k][r] = t, 0, " ", get_param_handle("GNS_R" .. r .. "_" .. k)
        out[k][r]:set(" ")
    end
end
-- window of the picture that may be drawn in (display pixels)
local c0, c1, r0, r1 = 1, NC, 1, NR
function R.clip(x0, y0, x1, y1)
    c0, c1 = max(1, floor((x0 - X0) / PXS + 1.5)), min(NC, floor((x1 - X0) / PXS + 0.5))
    r0, r1 = max(1, floor(y0 / PXS + 1.5)), min(NR, floor(y1 / PXS + 0.5))
end
local function span(k, r, a_, b_)
    if r < r0 or r > r1 then return end
    if a_ < c0 then a_ = c0 end
    if b_ > c1 then b_ = c1 end
    local t = cell[k][r]
    for c = a_, b_ do t[c] = "#" end
    if b_ >= a_ and b_ > top[k][r] then top[k][r] = b_ end
end
R.span = span
-- line between two points in blocks (column, row; fractions allowed); w = width in blocks, on / off = dashes in blocks
local function line(k, x0, y0, x1, y1, w, on, off)
    local dx, dy = x1 - x0, y1 - y0
    local t0, t1 = 0, 1
    local lo_x, hi_x, lo_y, hi_y = c0 - 1, c1 + 1, r0 - 1, r1 + 1
    if dx == 0 then if x0 < lo_x or x0 > hi_x then return end
    else local p, q = (lo_x - x0) / dx, (hi_x - x0) / dx; if p > q then p, q = q, p end; if p > t0 then t0 = p end; if q < t1 then t1 = q end end
    if dy == 0 then if y0 < lo_y or y0 > hi_y then return end
    else local p, q = (lo_y - y0) / dy, (hi_y - y0) / dy; if p > q then p, q = q, p end; if p > t0 then t0 = p end; if q < t1 then t1 = q end end
    if t0 >= t1 then return end
    local steep = abs(dy) > abs(dx)
    local full = steep and abs(dy) or abs(dx)
    local n = floor(full * (t1 - t0) + 0.5)
    local sx, sy = dx / full, dy / full
    local x, y = x0 + dx * t0 + 0.5, y0 + dy * t0 + 0.5
    local from = floor(full * t0)
    local rows, tops = cell[k], top[k]
    for i = 0, n do
        if not on or (from + i) % (on + off) < on then
            local c, r = floor(x), floor(y)
            for j = 0, (w or 1) - 1 do
                local cc, rr = steep and c + j or c, steep and r or r + j
                if cc >= c0 and cc <= c1 and rr >= r0 and rr <= r1 then
                    rows[rr][cc] = "#"
                    if cc > tops[rr] then tops[rr] = cc end
                end
            end
        end
        x, y = x + sx, y + sy
    end
end
R.line = line
-- the same in display pixels
local function C(x) return (x - X0) / PXS + 0.5 end
local function Q(y) return y / PXS + 0.5 end
R.col, R.row = C, Q
function R.pline(c, x0, y0, x1, y1, w, on, off) line(R.ch[c], C(x0), Q(y0), C(x1), Q(y1), w, on, off) end
function R.arc(c, x, y, r, a0, a1, w, on, off)              -- circle part, angles clockwise from straight up in degrees, r in pixels
    local n = max(6, floor(abs(a1 - a0) / 360 * max(16, min(72, r * 1.6))))
    local px_, py_ = x + r * sin(rad(a0)), y - r * cos(rad(a0))
    for i = 1, n do
        local t = rad(a0 + (a1 - a0) * i / n)
        local qx, qy = x + r * sin(t), y - r * cos(t)
        if not on or i % 2 == 0 then line(R.ch[c], C(px_), Q(py_), C(qx), Q(qy), w) end
        px_, py_ = qx, qy
    end
end
function R.box(c, x0, y0, x1, y1) local k = R.ch[c]; for r = floor(Q(y0) + 0.5), floor(Q(y1) - 0.5) do span(k, r, floor(C(x0) + 0.5), floor(C(x1) - 0.5)) end end
function R.clear() for k = 1, nch do local tk, ck = top[k], cell[k]; for r = 1, NR do local m = tk[r]; if m > 0 then local t = ck[r]; for c = 1, m do t[c] = " " end tk[r] = 0 end end end end
-- hands the finished picture to the display (rows that changed)
local concat = table.concat
function R.show(first, count)
    local n = 0
    for k = 1, nch do
        local tk, ck, lk = top[k], cell[k], last[k]
        for r = 1, NR do
            local m = tk[r]
            local s = m > 0 and concat(ck[r], "", 1, m) or " "
            if lk[r] ~= s then lk[r] = s; out[k][r]:set(s); n = n + 1 end
        end
    end
    return n
end
function R.blank() R.clear(); R.show() end

-- ------------------------------------------------------------------ lines and areas of the map data
local tile = GEO.tile
-- view: { x, z = point of the map at the display pixel cx, cy; up = true direction at the top; k = pixels per metre }
function GEO.project(v, x, z)
    local dn, de = x - v.x, z - v.z
    return v.cx + (de * v.cs - dn * v.sn) * v.k, v.cy - (dn * v.cs + de * v.sn) * v.k
end
function GEO.unproject(v, px, py)
    local r, u = (px - v.cx) / v.k, (v.cy - py) / v.k
    return v.x + u * v.cs - r * v.sn, v.z + r * v.cs + u * v.sn
end
function GEO.view(x, z, cx, cy, up, k) return { x = x, z = z, cx = cx, cy = cy, up = up, k = k, cs = cos(rad(up)), sn = sin(rad(up)) } end

-- draws layers of the map data into the picture. what: { {layer, colour, width, on, off}, ... }; tick() is called now and then (it may yield)
function GEO.draw(v, what, tick)
    if not GEO.data then return end
    local mpp = 1 / v.k                                       -- metres per display pixel
    local lv = mpp < 620 and 1 or (mpp < 5000 and 2 or 3)
    local size = GEO.data.tiles[lv].size
    -- corners of the drawing window in the world
    local x0, x1, z0, z1 = 1e12, -1e12, 1e12, -1e12
    for _, q in ipairs({ { c0, r0 }, { c1, r0 }, { c0, r1 }, { c1, r1 } }) do
        local wx, wz = GEO.unproject(v, X0 + (q[1] - 0.5) * PXS, (q[2] - 0.5) * PXS)
        x0, x1, z0, z1 = min(x0, wx), max(x1, wx), min(z0, wz), max(z1, wz)
    end
    local kk, cs, sn = v.k / PXS, v.cs, v.sn
    local bx, by = (v.cx - X0) / PXS + 0.5, v.cy / PXS + 0.5
    local vx, vz = v.x, v.z
    local work = 0
    for ix = floor(x0 / size), floor(x1 / size) do
        for iz = floor(z0 / size), floor(z1 / size) do
            local t = tile(lv, ix, iz)
            if t then
                for _, w in ipairs(what) do
                    local g = t[w[1]]
                    if g and w[1] == "W" then
                        -- areas: the crossings of every row with all edges, filled between each pair
                        local xs, k = {}, R.ch[w[2]]
                        if g == "F" then
                            local s = size
                            g = { { ix * s, iz * s, ix * s + s, iz * s, ix * s + s, iz * s + s, ix * s, iz * s + s } }
                        end
                        for _, l in ipairs(g) do
                            local n = #l
                            local dn, de = l[n - 1] - vx, l[n] - vz
                            local px, py = bx + (de * cs - dn * sn) * kk, by - (dn * cs + de * sn) * kk
                            for i = 1, n, 2 do
                                dn, de = l[i] - vx, l[i + 1] - vz
                                local qx, qy = bx + (de * cs - dn * sn) * kk, by - (dn * cs + de * sn) * kk
                                if (py < r1 + 0.5 or qy < r1 + 0.5) and (py > r0 - 0.5 or qy > r0 - 0.5) and py ~= qy then
                                    local ax, ay, bx_, by_ = px, py, qx, qy
                                    if ay > by_ then ax, ay, bx_, by_ = bx_, by_, ax, ay end
                                    local f0, f1 = max(r0, ceil(ay)), min(r1, ceil(by_) - 1)
                                    if f0 <= f1 then
                                        local m = (bx_ - ax) / (by_ - ay)
                                        local xx = ax + (f0 - ay) * m
                                        for r = f0, f1 do
                                            local q = xs[r]
                                            if q then q[#q + 1] = xx else xs[r] = { xx } end
                                            xx = xx + m
                                        end
                                    end
                                end
                                px, py = qx, qy
                            end
                            work = work + n
                            if tick and work > 700 then work = 0; tick() end
                        end
                        for r, q in pairs(xs) do
                            table.sort(q)
                            for i = 1, #q - 1, 2 do span(k, r, ceil(q[i]), ceil(q[i + 1]) - 1) end
                        end
                    elseif g then
                        local k, wd, on, off = R.ch[w[2]], w[3], w[4], w[5]
                        for _, l in ipairs(g) do
                            local n = #l
                            local dn, de = l[1] - vx, l[2] - vz
                            local px, py = bx + (de * cs - dn * sn) * kk, by - (dn * cs + de * sn) * kk
                            for i = 3, n, 2 do
                                dn, de = l[i] - vx, l[i + 1] - vz
                                local qx, qy = bx + (de * cs - dn * sn) * kk, by - (dn * cs + de * sn) * kk
                                if not (px < c0 and qx < c0 or px > c1 and qx > c1 or py < r0 and qy < r0 or py > r1 and qy > r1) then
                                    line(k, px, py, qx, qy, wd, on, off); work = work + 14
                                end
                                px, py = qx, qy
                            end
                            work = work + n
                            if tick and work > 700 then work = 0; tick() end
                        end
                    end
                end
            end
        end
    end
end
