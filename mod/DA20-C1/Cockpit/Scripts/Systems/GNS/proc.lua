-- GNS 430W procedures. DCS has no published ones, so approaches, departures and arrivals are worked out from the theatre itself: runways,
-- localizers, VORs, NDBs, the real intersections around and the ground under each path. For the simulator only.
--   Approaches of a runway end: ILS (localizer), RNAV (GPS with its own glidepath, 3 to 4.5 degrees), VOR and NDB (station on the field or before it).
--   Transitions: VECTORS, IFnn (straight in), ILnn / IRnn (base legs), DME arcs (Drrrl: radial and distance letter), the station with a procedure turn.
--   Shape: IAF - IFnn 10 NM - FFnn 5 NM - RWnn (missed approach point) - climb on the runway course - missed approach fix with holding pattern.
--   Departures: runway - climb on its course - an intersection 12 to 45 NM away - transition. Arrivals the other way round.
-- The ground is looked at a little in every update, the airfields nearby first (PRC.step).
PRC = {}
local PRC = PRC
local NM, FT = 1852.0, 0.3048
local brg, dist, at = DB.brg, DB.dist, DB.at
local FAF_D, IF_D, BASE_L, MISS_D = 5 * NM, 10 * NM, 5 * NM, 8 * NM
local TCH = APR.TCH
local max, min, abs, floor, rad, deg = math.max, math.min, math.abs, math.floor, math.rad, math.deg
local function up100(ft) return math.ceil(ft / 100 - 0.05) * 100 end
local function n3(c) c = floor((c - G.dec) % 360 + 0.5) % 360; return string.format("%03d", c == 0 and 360 or c) end
local calls = 0
local function H(x, z)
    if not Terrain then return 0 end
    calls = calls + 1
    if calls % 10 == 0 then CO.pause() end
    local ok, h = pcall(Terrain.GetHeight, x, z)
    return ok and tonumber(h) or 0
end
-- highest ground across a strip (centreline and both sides)
local function strip(x, z, crs, half)
    local x1, z1 = at(x, z, crs + 90, half); local x2, z2 = at(x, z, crs - 90, half)
    return max(H(x, z), H(x1, z1), H(x2, z2))
end

-- ------------------------------------------------------------------ one runway end
local function build_end(a, e)
    local back = (e.crs + 180) % 360
    local h0 = H(e.x, e.z)
    -- final: glidepath that clears the ground by 250 ft outside 1 NM
    local gp = 3.0
    for i = 2, 10 do
        local d = i * 0.5 * NM
        local x, z = at(e.x, e.z, back, d)
        gp = max(gp, deg(math.atan((strip(x, z, back, 0.2 * NM) + 250 * FT - h0 - TCH) / d)))
    end
    gp = math.ceil(gp * 10 - 0.05) / 10
    local loc
    for _, b in ipairs(DB.beacons) do if APR.is_loc(b) and APR.serves(b, e) then loc = b; break end end
    if gp > 4.5 and not loc then return {} end
    local blocked = gp > 4.5
    if blocked then gp = 3.0 end
    local faf_ft = (h0 + TCH + FAF_D * math.tan(rad(gp))) / FT
    -- intermediate segment: 500 ft over the ground, no lower than the final approach fix
    local if_ft = faf_ft
    for i = 1, 5 do
        local x, z = at(e.x, e.z, back, FAF_D + i * NM)
        if_ft = max(if_ft, strip(x, z, back, 0.5 * NM) / FT + 500)
    end
    faf_ft, if_ft = floor(faf_ft / 100 + 0.5) * 100, up100(if_ft)
    if if_ft > faf_ft + 1700 then
        if not loc then return {} end
        blocked = true
    end
    local function fix(name, crs, d, x, z)
        if not x then x, z = at(e.x, e.z, crs, d) end
        return { name = name .. e.name, x = x, z = z, k = "R", sym = "H", apt = a }
    end
    local faf, wif = fix("FF", back, FAF_D), fix("IF", back, IF_D)
    local map = { name = "RW" .. e.name, x = e.x, z = e.z, k = "R", sym = "H", apt = a }

    -- missed approach: straight ahead if there is little in it, otherwise towards the lowest ground; to a real fix if one lies there
    local best
    for _, t in ipairs({ 0, -45, 45, -90, 90, -135, 135, 180 }) do
        local crs = (e.crs + t) % 360
        local top = h0 / FT + 2000
        for i = 1, 8 do local x, z = at(e.fx, e.fz, crs, i * NM); top = max(top, strip(x, z, crs, 0.7 * NM) / FT + 1000) end
        local cost = top + abs(t) * 6
        if not best or cost < best.cost then best = { cost = cost, crs = crs, alt = up100(top) } end
    end
    local mx, mz = at(e.fx, e.fz, best.crs, MISS_D)
    local mh, md = { name = "MH" .. e.name, x = mx, z = mz, k = "R", sym = "H", apt = a }, 3.5 * NM
    for _, set in ipairs({ DB.vor, DB.ndb, DB.int }) do
        for _, w in ipairs(set) do
            local d = dist(w.x, w.z, mx, mz)
            if d < md and dist(w.x, w.z, e.fx, e.fz) > 5 * NM then mh, md = w, d end
        end
    end
    local calt = up100(h0 / FT + (best.crs == e.crs % 360 and 1000 or 600))
    local cd = max(1.2 * NM, (calt - h0 / FT) / 350 * NM)
    local cx, cz = at(e.x, e.z, e.crs, cd)
    local hc = brg(cx, cz, mh.x, mh.z)
    local function missed()
        return { { t = "FA", name = calt .. "ft", x = cx, z = cz, k = "R", crs = e.crs, alt = calt, missed = 1, apt = a },
                 { t = "TF", name = mh.name, x = mh.x, z = mh.z, k = mh.k, sym = mh.sym, src = mh, sfx = "mh", missed = 2 },
                 { t = "HM", name = "hold", x = mh.x, z = mh.z, k = mh.k, src = mh, crs = hc, dir = 1, time = 60, missed = 3 } }
    end
    -- way from FAF (or the vectors) to the missed approach
    local function leg(w, sfx, t, q)
        local l = { t = t or "TF", name = w.name, x = w.x, z = w.z, k = w.k, sym = w.sym, src = w, sfx = sfx, apt = a }
        for k, v in pairs(q or {}) do l[k] = v end
        return l
    end
    -- base legs, seen by the landing pilot: the left one starts on the left of the final course
    local bases = {}
    if not blocked then
        for _, s in ipairs({ { "IL", -90 }, { "IR", 90 } }) do
            local crs = (e.crs + s[2]) % 360
            local top = 0
            for i = 0, 5 do local x, z = at(wif.x, wif.z, crs, i * NM); top = max(top, strip(x, z, crs, 0.5 * NM) / FT + 1000) end
            if up100(max(top, if_ft)) <= if_ft + 1700 then
                local x, z = at(wif.x, wif.z, crs, BASE_L)
                bases[#bases + 1] = fix(s[1], nil, nil, x, z)
            end
        end
    end
    -- DME arcs onto the final course, about a VOR/DME near the field
    local arcs = {}
    if not blocked then
        local v, vd = nil, 4 * NM
        for _, w in ipairs(DB.vor) do local d = dist(w.x, w.z, e.x, e.z); if w.dme and d < vd then v, vd = w, d end end
        if v then
            local ux, uz = math.cos(rad(back)), math.sin(rad(back))
            local px, pz = e.x - v.x, e.z - v.z
            for r = 10, 15 do
                local b, c = px * ux + pz * uz, px * px + pz * pz - (r * NM) ^ 2
                local s = -b + math.sqrt(max(0, b * b - c))
                if s > 7.5 * NM then
                    local ex, ez = at(e.x, e.z, back, s)
                    local rend = brg(v.x, v.z, ex, ez)
                    local L = string.char(64 + r)
                    for _, side in ipairs({ -1, 1 }) do                 -- arc flown clockwise (1) or the other way
                        local rst = (rend - side * 65) % 360
                        local top = 0
                        for i = 0, 6 do local x, z = at(v.x, v.z, rst + side * i * 65 / 6, r * NM); top = max(top, strip(x, z, rst, 1.0 * NM) / FT + 1000) end
                        if up100(top) <= if_ft + 2200 then
                            local sx, sz = at(v.x, v.z, rst, r * NM)
                            arcs[#arcs + 1] = { from = { name = "D" .. n3(rst) .. L, x = sx, z = sz, k = "R", sym = "H", apt = a },
                                                to = { name = "D" .. n3(rend) .. L, x = ex, z = ez, k = "R", sym = "H", apt = a }, v = v, r = r * NM, dir = side }
                        end
                    end
                    break
                end
            end
        end
    end
    local function proc(kind, q)
        local p = { kind = kind, name = kind .. " " .. e.name, rwy = e.name, crs = e.crs, gp = gp, thr = { x = e.x, z = e.z, h = h0 }, len = e.len, faf = faf, map = map, missed = missed, trans = {}, apt = a, gps = kind ~= "ILS" }
        for k, v in pairs(q or {}) do p[k] = v end
        p.flen = dist(p.faf.x, p.faf.z, e.x, e.z)
        local t = p.trans
        t[1] = { name = "VECTORS", vtf = true, legs = function() return { leg(p.faf, "fa", "VTF", { crs = p.crs }) } end }
        if not blocked and p.faf == faf then
            if kind == "RNAV" then
                t[#t + 1] = { name = wif.name, hold = true, legs = function(nohold)
                    local l = { leg(wif, "ia") }
                    if not nohold then l[2] = { t = "HF", name = "hold", x = wif.x, z = wif.z, k = "R", src = wif, crs = e.crs, dir = 1, time = 60, apt = a } end
                    l[#l + 1] = leg(faf, "fa", nohold and "TF" or "CF", { crs = e.crs })
                    return l end }
            else t[#t + 1] = { name = wif.name, legs = function() return { leg(wif, "ia"), leg(faf, "fa") } end } end
            for _, b in ipairs(bases) do t[#t + 1] = { name = b.name, legs = function() return { leg(b, "ia"), leg(wif), leg(faf, "fa") } end } end
            if kind == "ILS" or kind == "VOR" then
                for _, c in ipairs(arcs) do
                    t[#t + 1] = { name = c.from.name, legs = function() return { leg(c.from, "ia"), leg(c.to, nil, "AF", { cx = c.v.x, cz = c.v.z, r = c.r, dir = c.dir }), leg(faf, "fa") } end }
                end
            end
        end
        return p
    end
    local out = {}
    if loc then out[1] = proc("ILS", { freq = loc.freq, loc = loc }) end
    if not blocked then
        out[#out + 1] = proc("RNAV")
        for _, q in ipairs({ { "VOR", DB.vor }, { "NDB", DB.ndb } }) do
            local w, best_d = nil, 1e9
            for _, s in ipairs(q[2]) do
                local d, b = dist(s.x, s.z, e.x, e.z), brg(s.x, s.z, e.x, e.z)
                local along, across = d * math.cos(rad(b - e.crs)), abs(d * math.sin(rad(b - e.crs)))
                local before = along > 3 * NM and along < 9 * NM and abs(wrap180(b - e.crs)) < 25
                local field = along > -3 * NM and along <= 3 * NM and across < (q[1] == "VOR" and 1.0 or 0.4) * NM
                if (before or field) and d < best_d then w, best_d = { s = s, before = before, crs = before and b or e.crs }, d end
            end
            if w then
                local s = w.s
                local side = 1
                -- procedure turn away from the higher ground
                local hl, hr = 0, 0
                for i = 1, 4 do
                    local x, z = at(w.before and s.x or faf.x, w.before and s.z or faf.z, w.crs + 180, i * 1.2 * NM)
                    local x1, z1 = at(x, z, w.crs + 90, 2.5 * NM); local x2, z2 = at(x, z, w.crs - 90, 2.5 * NM)
                    hl, hr = max(hl, H(x1, z1)), max(hr, H(x2, z2))     -- (flying out: left is the right side of the final course)
                end
                if hl < hr then side = -1 end
                local p = proc(q[1], { crs = w.crs, freq = q[1] == "VOR" and s.freq or nil, faf = w.before and s or faf })
                table.insert(p.trans, 2, { name = s.name, legs = function()
                    return { leg(s, "ia"), { t = "PT", name = "proc. turn", x = s.x, z = s.z, k = s.k, src = s, ocrs = (w.crs + 180) % 360, crs = w.crs, dir = side, apt = a }, leg(p.faf, "fa", "CF", { crs = w.crs }) }
                end })
                out[#out + 1] = p
            end
        end
    end
    return out
end

local ORDER = { ILS = 1, RNAV = 2, VOR = 3, NDB = 4 }
local function build(a)
    local t = {}
    for _, rw in ipairs(a.rw or {}) do for _, e in ipairs(APR.ends_of(rw)) do for _, p in ipairs(build_end(a, e)) do t[#t + 1] = p end end end
    table.sort(t, function(p, q) if p.kind ~= q.kind then return ORDER[p.kind] < ORDER[q.kind] end return p.name < q.name end)
    a.apr = t
end
-- in the background: the airfield a page asks for first, then those of the plan, then the nearest
local job, job_a, wanted
function PRC.want(a) if a and not a.apr then wanted = a end return a and a.apr end
function PRC.step()
    if job and wanted and job_a ~= wanted then job = nil end
    if not job then
        local a = wanted
        if not a then
            for _, w in ipairs(NAV.wps) do if w.k == "A" and w.src and w.src.rw and not w.src.apr then a = w.src break end end
            if not a then for _, w in ipairs(DB.near.A) do if not w.apr and dist(w.x, w.z, G.x, G.z) < 80 * NM then a = w break end end end
        end
        if not a then return end
        job_a, job = a, CO.create(function() build(a) end)
    end
    local t0 = os and os.clock and os.clock() or 0
    local lim = wanted and 0.002 or 0.0002
    for _ = 1, wanted and 60 or 4 do
        local ok = CO.resume(job)
        if not ok or CO.dead(job) then
            if not job_a.apr then job_a.apr = {} end
            if wanted == job_a then wanted = nil end
            job = nil
            return
        end
        if os and os.clock and os.clock() - t0 > lim then return end
    end
end
function PRC.now(a)                              -- all at once (tests, lessons)
    if not a.apr then local c = CO.create(function() build(a) end); while not CO.dead(c) do assert(CO.resume(c)) end end
    return a.apr
end
-- best approach of an airfield for the nearest list
function PRC.best(a)
    if a.apr then return a.apr[1] and (a.apr[1].kind == "RNAV" and "GPS" or a.apr[1].kind) or "VFR" end
    if a.has_loc == nil then
        a.has_loc = false
        for _, rw in ipairs(a.rw or {}) do for _, e in ipairs(APR.ends_of(rw)) do for _, b in ipairs(DB.beacons) do if APR.is_loc(b) and APR.serves(b, e) then a.has_loc = true end end end end
    end
    return a.has_loc and "ILS" or "___"
end
-- the record NAV.load takes. tr: transition, nohold: the holding pattern of a course reversal is left out
function PRC.approach(p, tr, nohold)
    local l = tr.legs(nohold)
    l[#l + 1] = { t = "TF", name = p.map.name, x = p.map.x, z = p.map.z, k = "R", sym = "H", src = p.map, sfx = "ma", apt = p.apt }
    for _, m in ipairs(p.missed()) do l[#l + 1] = m end
    return { slot = "apr", kind = p.kind, name = p.name, apt = p.apt, crs = p.crs, gp = p.gp, thr = p.thr, freq = p.freq, faf = p.faf, flen = p.flen, tr = tr, p = p, legs = l }
end

-- ------------------------------------------------------------------ departures and arrivals
local function around(a, d0, d1, x, z, crs, lim, ref)       -- intersections and VORs d0 .. d1 NM from a point
    local t = {}
    for _, set in ipairs({ DB.int, DB.vor }) do
        for _, w in ipairs(set) do
            local d = dist(x, z, w.x, w.z) / NM
            if d >= d0 and d <= d1 and #w.name >= (set == DB.int and 5 or 2) then
                local c = brg(x, z, w.x, w.z)
                if not crs or abs(wrap180(c - crs)) <= lim then t[#t + 1] = { w = w, d = d, c = c } end
            end
        end
    end
    table.sort(t, function(p, q) return abs(p.d - ref) < abs(q.d - ref) end)
    return t
end
local function fixes(a, d0, d1, ref, n)                     -- the best one in each eighth of the circle
    local out, used = {}, {}
    for _, q in ipairs(around(a, d0, d1, a.x, a.z, nil, nil, ref)) do
        local s = floor(q.c / 45)
        if not used[s] and #out < n then used[s] = true; out[#out + 1] = q end
    end
    table.sort(out, function(p, q) return p.w.name < q.w.name end)
    return out
end
local function big(a) return (a.len or 0) > 1300 and #(a.freqs or {}) > 0 end
local function rwys(a)
    local t = {}
    for _, rw in ipairs(a.rw or {}) do for _, e in ipairs(APR.ends_of(rw)) do t[#t + 1] = { name = "RW" .. e.name, e = e } end end
    table.sort(t, function(p, q) return p.name < q.name end)
    return t
end
local function beyond(a, q, d0, d1)
    local t = {}
    for _, o in ipairs(around(a, d0, d1, q.w.x, q.w.z, q.c, 35, 30)) do if #t < 3 and dist(o.w.x, o.w.z, a.x, a.z) > (q.d + 8) * NM then t[#t + 1] = { name = o.w.name, w = o.w } end end
    return t
end
local function tf(w, a) return { t = "TF", name = w.name, x = w.x, z = w.z, k = w.k, sym = w.sym, src = w, apt = a } end
function PRC.departures(a)
    if a.dep then return a.dep end
    a.dep = {}
    if not big(a) then return a.dep end
    for _, q in ipairs(fixes(a, 12, 45, 24, 6)) do
        a.dep[#a.dep + 1] = { name = string.sub(q.w.name, 1, 4) .. "1D", w = q.w, rwys = rwys(a), trans = beyond(a, q, 12, 60), apt = a }
    end
    return a.dep
end
function PRC.arrivals(a)
    if a.arr then return a.arr end
    a.arr = {}
    if not big(a) then return a.arr end
    for _, q in ipairs(fixes(a, 18, 50, 30, 6)) do
        -- a fix on the way in, if there is one
        local mid
        for _, o in ipairs(around(a, 7, 17, a.x, a.z, q.c, 50, 11)) do mid = o.w break end
        a.arr[#a.arr + 1] = { name = string.sub(q.w.name, 1, 4) .. "1A", w = q.w, mid = mid, trans = beyond(a, q, 12, 60), rwys = { { name = "ALL" } }, apt = a }
    end
    return a.arr
end
function PRC.departure(d, rw, tr)
    local a, e = d.apt, rw.e
    local h0 = 0
    if Terrain then local ok, h = pcall(Terrain.GetHeight, e.x, e.z); h0 = ok and tonumber(h) or 0 end
    local alt = up100(h0 / FT + 700)
    local cx, cz = at(e.x, e.z, e.crs, max(1.5 * NM, 700 / 350 * NM))
    local l = { { t = "TF", name = rw.name, x = e.x, z = e.z, k = "R", sym = "H", apt = a }, { t = "FA", name = alt .. "ft", x = cx, z = cz, k = "R", crs = e.crs, alt = alt, apt = a }, tf(d.w, a) }
    if tr then l[#l + 1] = tf(tr.w, a) end
    return { slot = "dep", name = d.name, apt = a, legs = l, d = d, rw = rw, tr = tr }
end
function PRC.arrival(d, tr, rw)
    local l = {}
    if tr then l[1] = tf(tr.w, d.apt) end
    l[#l + 1] = tf(d.w, d.apt)
    if d.mid then l[#l + 1] = tf(d.mid, d.apt) end
    return { slot = "arr", name = d.name, apt = d.apt, legs = l, d = d, rw = rw, tr = tr }
end
