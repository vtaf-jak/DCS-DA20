-- GNS 430W: active flight plan, legs, guidance, sequencing, turn prompts, CDI scales, vertical navigation, messages.
-- Every line of the plan is a leg: how to get to its fix from the one before. l.t:
--   TF straight to a fix     CF on course l.crs to a fix     VTF the same after "vectors to final"     AF arc about l.cx l.cz, radius l.r, l.dir 1 right / -1 left
--   HF holding pattern flown once, HM until OBS is pressed (inbound course l.crs, turns l.dir, l.time seconds or l.nm)     PT procedure turn (outbound l.ocrs, inbound l.crs, side l.dir)
--   FA from the last fix on l.crs up to l.alt feet     FD ... for l.nm     FM ... until OBS is pressed
-- l.sfx: ia fa ma mh (initial, final, missed approach point, missed approach hold). l.seg: e en route, d departure, a arrival, p approach.
-- Courses inside the unit are true; positions in metres, x north, z east.
NAV = { wps = {}, legs = {}, active = 0, susp = false, obs = false, ptk = nil, st = {}, g = {}, valid = false, scale = 2.0, phase = "ENR" }
local NAV = NAV
local NM, FT, GR = 1852.0, 0.3048, 9.80665
local rad, deg, sin, cos, abs, max, min, floor, sqrt = math.rad, math.deg, math.sin, math.cos, math.abs, math.max, math.min, math.floor, math.sqrt
local brg, dist, at = DB.brg, DB.dist, DB.at
NAV.MAX = 31

-- ------------------------------------------------------------------ messages (yellow MSG): events stay until they were read, conditions while they last
-- (MSGC with keep: a condition that is over stays until it was read, too)
MSGS = { list = {} }
function MSG(s)
    for _, m in ipairs(MSGS.list) do if m.s == s and not m.seen then return end end
    table.insert(MSGS.list, 1, { s = s })
    if #MSGS.list > 14 then table.remove(MSGS.list) end
end
function MSGC(key, s, keep)
    for i, m in ipairs(MSGS.list) do
        if m.key == key then
            if s then m.s, m.over = s, nil elseif m.seen or not keep then table.remove(MSGS.list, i) else m.over = true end
            return
        end
    end
    if s then table.insert(MSGS.list, 1, { s = s, key = key }) end
end
function MSGS.new() for _, m in ipairs(MSGS.list) do if not m.seen then return true end end return false end
function MSGS.read() for _, m in ipairs(MSGS.list) do m.seen = true end end
function MSGS.leave() for i = #MSGS.list, 1, -1 do local m = MSGS.list[i]; if m.seen and (not m.key or m.over) then table.remove(MSGS.list, i) end end end

-- ------------------------------------------------------------------ the plan
local function same(a, b) return a and b and abs(a.x - b.x) + abs(a.z - b.z) < 60 end
NAV.same = same
function NAV.wp(w) return { t = "TF", name = w.name, x = w.x, z = w.z, k = w.k, sym = w.sym, src = w.src or w } end
function NAV.leg() return NAV.dct or NAV.legs[NAV.active] end
function NAV.rebuild()
    local cur = NAV.legs[NAV.active]
    local L, e = {}, NAV.wps
    local n = #e
    local function put(l, seg, k) l.seg, l.no = seg, k; L[#L + 1] = l end
    local d0 = (NAV.dep and same(e[1], NAV.dep.apt)) and 1 or 0
    for i = 1, d0 do put(e[i], "e", i) end
    if NAV.dep then for k, l in ipairs(NAV.dep.legs) do put(l, "d", k) end end
    local last = (NAV.arr and n > d0 and same(e[n], NAV.arr.apt)) and n - 1 or n
    for i = d0 + 1, last do put(e[i], "e", i) end
    if NAV.arr then for k, l in ipairs(NAV.arr.legs) do put(l, "a", k) end end
    for i = last + 1, n do put(e[i], "e", i) end
    if NAV.apr then for k, l in ipairs(NAV.apr.legs) do put(l, "p", k) end end
    NAV.legs = L
    local was = NAV.active
    NAV.active = 0
    for i, l in ipairs(L) do if l == cur then NAV.active = i end end
    if NAV.active == 0 and cur and was > 0 then NAV.active = min(was, #L); NAV.from = nil; NAV.st = {} end
    if NAV.active > 0 and not NAV.from and not L[NAV.active - 1] then NAV.from = { x = G.x, z = G.z } end
    NAV.rev = (NAV.rev or 0) + 1                                  -- the pages see that something changed
end
-- where leg i starts
local function from_of(i)
    if i == NAV.active and NAV.from and not NAV.dct then return NAV.from end
    return NAV.legs[i - 1] or NAV.from or G
end
NAV.from_of = from_of
-- course at the beginning and at the end of leg i
local function courses(i)
    local l = NAV.legs[i]
    if l.t == "PT" then return l.ocrs, l.crs end
    if l.crs and l.t ~= "TF" then return l.crs, l.crs end
    local f = from_of(i)
    if l.t == "AF" then return (brg(l.cx, l.cz, f.x, f.z) + 90 * l.dir) % 360, (brg(l.cx, l.cz, l.x, l.z) + 90 * l.dir) % 360 end
    if dist(f.x, f.z, l.x, l.z) < 60 then return l.crs or G.trk, l.crs or G.trk end
    local c = brg(f.x, f.z, l.x, l.z)
    return c, c
end
NAV.courses = courses
function NAV.length(i)                          -- metres; holds and procedure turns count nothing
    local l = NAV.legs[i]
    local t = l.t
    if t == "HF" or t == "HM" or t == "PT" or t == "FM" then return 0 end
    local f = NAV.legs[i - 1]
    if not f then return i == NAV.active and dist(from_of(i).x, from_of(i).z, l.x, l.z) or 0 end
    if t == "AF" then return rad(((brg(l.cx, l.cz, l.x, l.z) - brg(l.cx, l.cz, f.x, f.z)) * l.dir) % 360) * l.r end
    return dist(f.x, f.z, l.x, l.z)
end
-- way to go to the end of leg i along the plan
function NAV.togo(i)
    if NAV.dct or NAV.active == 0 or i < NAV.active then return nil end
    local d = max(0, NAV.g.dis or 0)
    for k = NAV.active + 1, i do d = d + NAV.length(k) end
    return d
end

function NAV.activate(i, from, direct)
    local l = NAV.legs[i]
    if not l then return end
    NAV.dct, NAV.obs, NAV.susp, NAV.active, NAV.direct, NAV.from, NAV.st = nil, false, false, i, direct, from, {}
    if l.t == "FA" or l.t == "FM" or l.t == "FD" or l.t == "PT" or l.t == "HF" or l.t == "HM" then
        if not from then NAV.st.on = true end                                    -- started from the leg window: at once
    end
    if not from and not NAV.legs[i - 1] then NAV.from = { x = G.x, z = G.z }; NAV.direct = true end
    -- a leg whose end already lies behind: no sequencing until the pilot asks
    if not from and l.t == "TF" and NAV.legs[i - 1] then
        local c = courses(i)
        if cos(rad(brg(G.x, G.z, l.x, l.z) - c)) * dist(G.x, G.z, l.x, l.z) < 0 then NAV.susp = true end
    end
    NAV.ptk = nil
    NAV.cdi_done = nil
end
function NAV.present() return { x = G.x, z = G.z } end
-- direct to a waypoint (crs: along this true course). One of the plan: the plan goes on from there
function NAV.direct_to(w, crs)
    local from = crs and { x = select(1, at(w.x, w.z, crs + 180, 60 * NM)), z = select(2, at(w.x, w.z, crs + 180, 60 * NM)) } or NAV.present()
    for i, l in ipairs(NAV.legs) do
        if same(l, w) and l.t ~= "PT" and l.t ~= "HF" and l.t ~= "HM" and (not w.leg or w.leg == l) then NAV.activate(i, from, true); return end
    end
    NAV.dct = NAV.wp(w)
    NAV.obs, NAV.susp, NAV.from, NAV.st, NAV.direct, NAV.ptk = false, false, from, {}, true, nil
end
-- the leg of the plan nearest to the aircraft goes on (Cancel Direct-To NAV?)
function NAV.cancel_direct()
    NAV.dct, NAV.direct, NAV.from, NAV.st = nil, false, nil, {}
    local best, bd = nil, 1e12
    for i = 2, #NAV.legs do
        local a, b = NAV.legs[i - 1], NAV.legs[i]
        local dx, dz = b.x - a.x, b.z - a.z
        local q = dx * dx + dz * dz
        if q > 1 and b.t == "TF" then
            local t = max(0, min(1, ((G.x - a.x) * dx + (G.z - a.z) * dz) / q))
            local d = dist(G.x, G.z, a.x + dx * t, a.z + dz * t)
            if d < bd - 1 then best, bd = i, d end
        end
    end
    if best then NAV.activate(best) elseif #NAV.legs > 0 then NAV.activate(1) else NAV.active = 0 end
end

local function count() return #NAV.legs end
function NAV.insert(k, w)                       -- before en route waypoint k
    if count() >= NAV.MAX then MSG("FPL is full - remove unnecessary waypoints") return false end
    table.insert(NAV.wps, k, NAV.wp(w))
    local first = NAV.active == 0
    NAV.rebuild()
    if first and not NAV.dct then
        if #NAV.legs >= 2 then NAV.activate(2) else NAV.activate(1, NAV.present(), true) end
    elseif G.wow and #NAV.wps == 2 and NAV.active == 1 and NAV.wps[1].seg == "e" then NAV.activate(2) end
    return true
end
function NAV.remove(k)
    local w = NAV.wps[k]
    if not w then return end
    table.remove(NAV.wps, k)
    NAV.rebuild()
end
function NAV.set(list, comment)                 -- a stored plan becomes the active one
    NAV.wps, NAV.dep, NAV.arr, NAV.apr, NAV.dct = {}, nil, nil, nil, nil
    for i, w in ipairs(list) do NAV.wps[i] = NAV.wp(w) end
    NAV.comment, NAV.active, NAV.legs, NAV.from, NAV.obs, NAV.susp, NAV.ptk = comment, 0, {}, nil, false, false, nil
    NAV.rebuild()
    if #NAV.legs >= 2 then
        -- on the way already: the leg the aircraft is nearest to
        if G.wow then NAV.activate(2) else NAV.cancel_direct() end
    elseif #NAV.legs == 1 then NAV.activate(1, NAV.present(), true) end
end
function NAV.invert()
    local t = {}
    for i = #NAV.wps, 1, -1 do t[#t + 1] = NAV.wps[i] end
    NAV.set(t, nil)
end
function NAV.name_of(list, c)                   -- the comment of a plan: first and last waypoint unless the pilot wrote one
    if c and c ~= "" then return c end
    if #list == 0 then return "" end
    return (list[1].name or "") .. " / " .. (list[#list].name or "")
end

-- ------------------------------------------------------------------ procedures in the plan. rec: { slot = "apr" / "arr" / "dep", apt, name, legs, crs, ... }
function NAV.load(rec)
    local n = #rec.legs
    local old = NAV[rec.slot]
    if count() - (old and #old.legs or 0) + n > NAV.MAX then MSG("FPL is full - remove unnecessary waypoints") return false end
    local cur = NAV.legs[NAV.active]
    local in_old = old and cur and cur.seg == (rec.slot == "apr" and "p" or (rec.slot == "arr" and "a" or "d")) and not NAV.dct
    NAV[rec.slot] = rec
    if in_old then NAV.active = 0 end
    -- without its airport in the plan the procedure would hang in the air
    if rec.slot ~= "apr" or #NAV.wps == 0 then
        local at_, have = rec.slot == "dep" and 1 or #NAV.wps + 1, false
        for _, w in ipairs(NAV.wps) do if same(w, rec.apt) then have = true end end
        if not have and count() < NAV.MAX then table.insert(NAV.wps, at_, NAV.wp(rec.apt)) end
    end
    NAV.rebuild()
    if NAV.active == 0 and not NAV.dct then
        for i, l in ipairs(NAV.legs) do if l == rec.legs[1] then NAV.activate(i, NAV.present(), true) break end end
    end
    if rec.slot == "dep" and G.wow then for i, l in ipairs(NAV.legs) do if l == rec.legs[1] then NAV.activate(math.min(i + 1, #NAV.legs)) break end end end
    return true
end
function NAV.unload(kind)
    local rec = NAV[kind]
    if not rec then return end
    local cur = NAV.legs[NAV.active]
    local was = false
    for _, l in ipairs(rec.legs) do if l == cur then was = true end end
    NAV[kind] = nil
    NAV.rebuild()
    NAV.cdi_done = nil
    if was and not NAV.dct then
        if #NAV.legs == 0 then NAV.active = 0
        else NAV.activate(min(max(1, NAV.active), #NAV.legs), NAV.present(), true) end
    end
end
function NAV.first(rec) for i, l in ipairs(NAV.legs) do if l == rec.legs[1] then return i end end end

-- ------------------------------------------------------------------ guidance on the active leg: NAV.g = { dtk, xtk (right of the course +), dis, brg, ahead, tofr }
local function line_to(g, x, z, c)              -- along course c to the point
    g.brg, g.dis = brg(G.x, G.z, x, z), dist(G.x, G.z, x, z)
    g.dtk, g.xtk, g.ahead = c, sin(rad(c - g.brg)) * g.dis, cos(rad(g.brg - c)) * g.dis
    g.tofr = g.ahead >= 0 and 1 or -1
end
local function guide(l)
    local g = NAV.g
    local t = l.t
    local f = NAV.dct and NAV.from or from_of(NAV.active)
    if NAV.obs then line_to(g, l.x, l.z, (G.sel_crs + G.dec) % 360)
    elseif t == "AF" and not NAV.direct then
        local now, last = brg(l.cx, l.cz, G.x, G.z), brg(l.cx, l.cz, l.x, l.z)
        g.dtk, g.xtk = (now + 90 * l.dir) % 360, (l.r - dist(l.cx, l.cz, G.x, G.z)) * l.dir
        local a = ((last - now) * l.dir) % 360
        if a > 300 then a = a - 360 end
        g.ahead = rad(a) * l.r
        g.dis, g.brg, g.tofr = max(0, g.ahead), brg(G.x, G.z, l.x, l.z), g.ahead >= 0 and 1 or -1
    elseif (t == "FA" or t == "FM" or t == "FD") then
        local d, b = dist(f.x, f.z, G.x, G.z), brg(f.x, f.z, G.x, G.z)
        local along = cos(rad(b - l.crs)) * d
        g.dtk, g.xtk, g.brg = l.crs, sin(rad(b - l.crs)) * d, l.crs
        if t == "FD" then g.ahead = l.nm * NM - along; g.dis, g.tofr = max(0, g.ahead), 1
        else g.ahead, g.dis, g.tofr = 1e6, max(0, along), -1 end
    elseif t == "PT" and not NAV.direct then
        local s = NAV.st
        line_to(g, l.x, l.z, l.crs)
        local d45 = (l.ocrs + 45 * l.dir) % 360
        if (s.p or 1) < 3 then g.xtk = -g.xtk; g.tofr = -1 end
        g.dtk = (s.p or 1) == 1 and l.ocrs or (s.p == 2 and d45 or (d45 + 180) % 360)
        g.ahead = 1e6
    elseif l.crs and t ~= "TF" and not NAV.direct then line_to(g, l.x, l.z, l.crs)
    else
        local c = dist(f.x, f.z, l.x, l.z) > 60 and brg(f.x, f.z, l.x, l.z) or (l.crs or G.trk)
        line_to(g, l.x, l.z, c)
    end
    if NAV.ptk then g.xtk = g.xtk - NAV.ptk * NM end
    return g
end

-- ------------------------------------------------------------------ turns: at the end of the active leg to the next: angle (right +), new course, distance before the fix where it begins
local function lead_of(th, l1, l2)
    local v = max(30, G.gs)
    local r = v * v / (GR * math.tan(rad(15)))
    local d = r * math.tan(rad(min(abs(th), 140) / 2))
    local room = min(l1 or 1e9, l2 or 1e9) * 0.9
    if d > room then
        -- short legs: steeper, up to 25 degrees of bank
        NAV.bank = deg(math.atan(v * v / (GR * max(1, room) / math.tan(rad(min(abs(th), 140) / 2)))))
        d = max(room, d * math.tan(rad(15)) / math.tan(rad(25)))
    else NAV.bank = 15 end
    return d
end
local function next_turn()
    local i = NAV.active
    local l, n = NAV.legs[i], NAV.legs[i + 1]
    if not n or NAV.dct then return nil end
    local over = l.sfx == "ma" or l.over
    if n.t == "HF" or n.t == "HM" then return 0, n.crs, 0, n end
    local _, c1 = courses(i)
    if NAV.g.dtk and l.t ~= "AF" and l.t ~= "PT" then c1 = NAV.g.dtk end
    local c2 = courses(i + 1)
    if n.t == "TF" and dist(l.x, l.z, n.x, n.z) < 60 then c2 = c1 end
    local th = wrap180(c2 - c1)
    return th, c2, over and 0 or lead_of(th, NAV.length(i) > 0 and NAV.length(i) or nil, NAV.length(i + 1) > 0 and NAV.length(i + 1) or nil), n
end

function NAV.sequence(here)
    local cur = NAV.legs[NAV.active]
    local n = NAV.legs[NAV.active + 1]
    if not n then return false end
    NAV.active, NAV.direct, NAV.st = NAV.active + 1, false, { t0 = G.t, was = cur }
    NAV.from = nil
    if here or cur.t == "FA" or cur.t == "FM" then NAV.from = NAV.present() end
    if n.t == "HF" or n.t == "HM" then NAV.st.on = true; NAV.susp = n.t == "HM" end
    if n.t == "PT" then NAV.st.on, NAV.st.p = true, 1 end
    if n.t == "FM" then NAV.susp = true end
    if NAV.ptk and (n.seg == "p" or n.t ~= "TF") then NAV.ptk = nil end
    return true
end

local function hdg_txt(c) return G.brg_txt(c) end
local function secs(d) return d / max(5, G.gs) end
-- entry into a holding pattern from the course flown: DIRECT, PARALLEL, TEARDROP
local function entry(l, crs)
    local a = wrap180(crs - l.crs) * l.dir                      -- (right turns: + = the course flown is to the right of the inbound course)
    if a > 110 or a < -180 + 0 then return "PARALLEL" end
    if a < -110 then return "TEARDROP" end
    return "DIRECT"
end
NAV.entry = entry

local function hold(l, g)
    local s = NAV.st
    if not s.h then s.h, s.t0 = "out", G.t end
    local off = abs(wrap180(G.trk - l.crs))
    if s.h == "out" then
        -- abeam the fix on the outbound side the clock starts again
        if g.ahead < 0 then s.past = true elseif s.past and not s.abeam and off > 90 then s.abeam, s.t0 = true, G.t end
        if off < 30 and g.ahead > 0.2 * NM and G.t - (s.start or 0) > 20 then s.h, s.t0 = "in", G.t end
        s.start = s.start or G.t
    elseif g.ahead <= 0 then
        s.h, s.t0, s.abeam, s.past, s.start = "out", G.t, false, false, G.t
        if l.t == "HF" and not NAV.susp then NAV.sequence() return end
    end
    if s.h == "out" and l.t == "HF" and not NAV.susp then NAV.prompt = nil end
    if s.h == "in" and l.t == "HF" and not NAV.susp and NAV.legs[NAV.active + 1] then
        local c2 = courses(NAV.active + 1)
        if secs(g.ahead) < 10 then NAV.prompt = "NEXT DTK " .. hdg_txt(c2) end
    end
end

local function proc_turn(l, g)
    local s = NAV.st
    s.p = s.p or 1
    s.t0 = s.t0 or G.t
    local d45 = (l.ocrs + 45 * l.dir) % 360
    local back = (d45 + 180) % 360
    local left = function(d) return d < 0 and "LT TO " or "RT TO " end
    local el = G.t - s.t0
    if s.p == 1 then
        if el >= 60 then s.p, s.t0 = 2, G.t; NAV.say(left(l.dir) .. hdg_txt(d45) .. " NOW")
        elseif el >= 50 then NAV.prompt = string.format("%s%s %2d S", left(l.dir), hdg_txt(d45), math.ceil(60 - el)) end
    elseif s.p == 2 then
        -- one minute on the 45 degree leg, then the turn away from the airport side
        if el >= 60 then s.p, s.t0 = 3, G.t; NAV.say(left(-l.dir) .. hdg_txt(back) .. " NOW")
        elseif el >= 50 then NAV.prompt = string.format("%s%s %2d S", left(-l.dir), hdg_txt(back), math.ceil(60 - el)) end
    else
        local a = wrap180(l.crs - G.trk)
        local v = max(30, G.gs)
        local r = v * v / (GR * math.tan(rad(15)))
        if abs(a) < 100 and -g.xtk * l.dir < r * (1 - cos(rad(a))) + 0.15 * NM and el > 15 then       -- (still on the side of the turn, or across already)
            NAV.sequence(); NAV.say("DTK " .. hdg_txt(l.crs) .. " NOW")
        end
    end
end

function NAV.say(s, t) NAV.said, NAV.said_t = s, G.t + (t or 8) end

-- ------------------------------------------------------------------ sequencing and prompts
local function follow(l, g)
    local t = l.t
    local s = NAV.st
    if t == "HF" or t == "HM" then if s.on then return hold(l, g) end
    elseif t == "PT" then if s.on then return proc_turn(l, g) end
    elseif t == "FA" then
        if G.alt_ft >= l.alt then NAV.sequence(true) end
        return
    elseif t == "FM" then NAV.susp = true return end
    if NAV.obs then return end
    local before = s.ahead
    s.ahead = g.ahead
    -- vectors to final: from the far side of the fix nothing happens until the aircraft is in front of it and on the course
    if t == "VTF" and s.hold_seq == nil then s.hold_seq = g.ahead < 0 end
    if s.hold_seq then if g.ahead > 0 and abs(g.xtk) < NAV.scale * NM then s.hold_seq = false; NAV.susp = false else NAV.susp = true return end end
    -- a hold or procedure turn reached by "direct to": it begins at its fix
    if (t == "HF" or t == "HM" or t == "PT") then
        if g.ahead <= 0 and before and before > 0 then
            NAV.direct, NAV.from = false, nil
            NAV.st = { on = true, p = t == "PT" and 1 or nil, t0 = G.t }
            if t == "HM" then NAV.susp = true end
        elseif secs(g.ahead) < 10 and t ~= "PT" then NAV.prompt = "HOLD " .. entry(l, g.dtk) end
        return
    end
    local th, c2, lead, n = next_turn()
    local left = secs(g.ahead - (lead or 0))
    if NAV.susp then
        if l.sfx == "ma" and g.ahead > 0 and left < 10 then NAV.prompt = "ARRIVING WPT" end
        return
    end
    local ok = abs(wrap180(G.trk - g.dtk)) < 100
    if not n then                                                 -- the last one (or a direct-to outside the plan)
        if g.ahead > 0 and secs(g.ahead) < 10 and ok then NAV.prompt = "ARRIVING WPT" end
        return
    end
    if l.sfx == "ma" then
        if g.ahead > 0 and left < 10 and ok then NAV.prompt = "ARRIVING WPT"
        elseif g.ahead <= 0 and ok then NAV.susp = true end        -- the missed approach waits for OBS
        return
    end
    if n.t == "HF" or n.t == "HM" then
        if g.ahead <= 0 and ok then
            NAV.say("HOLD " .. entry(n, g.dtk)); NAV.sequence()
        elseif secs(g.ahead) < 10 and ok then NAV.prompt = "HOLD " .. entry(n, g.dtk) end
        return
    end
    local big = abs(th) >= 10
    local ending = NAV.ptk and (n.seg == "p" or n.t ~= "TF" or abs(th) > 120)
    if left > 0 and left <= 10 and ok then
        if ending then NAV.prompt = string.format("PTK END %2d S", math.ceil(left))
        elseif big then NAV.prompt = string.format("%s%s %2d S", th < 0 and "LT TO " or "RT TO ", hdg_txt(c2), math.ceil(left))
        else NAV.prompt = "NEXT DTK " .. hdg_txt(c2) end
    elseif left <= 0 and ok then
        if not s.now then s.now = true; NAV.say((big and (th < 0 and "LT TO " or "RT TO ") or "DTK ") .. hdg_txt(c2) .. " NOW", 10) end
    end
    if not s.steep and left < 60 and left > 12 and (NAV.bank or 0) > 25.5 and big or abs(th) > 175 and left < 60 and not s.steep then s.steep = true; MSG("Steep turn ahead") end
    -- the next leg begins on the line that halves the corner
    local passed
    if abs(th) > 150 or l.over then passed = g.ahead <= 0
    else
        local c1 = g.dtk
        local ux, uz = cos(rad(c1)) + cos(rad(c2)), sin(rad(c1)) + sin(rad(c2))
        local ox, oz = 0, 0
        if NAV.ptk then                                            -- corner of the parallel track
            local k = NAV.ptk * NM / max(0.2, cos(rad(th / 2)))
            local h = rad(c1 + th / 2 + 90); ox, oz = cos(h) * k, sin(h) * k
        end
        passed = (G.x - l.x - ox) * ux + (G.z - l.z - oz) * uz >= 0
        if t == "AF" then passed = g.ahead <= lead * 0.45 end
    end
    if passed and ok and (g.ahead < 0.3 * NM + lead * 1.5 or t == "AF") then NAV.sequence() end
end

-- ------------------------------------------------------------------ phase of flight and CDI scale (NM full scale)
local function scales(l, g)
    local s, ph = 2.0, "ENR"
    local a, b = NAV.legs[1], NAV.wps[#NAV.wps] or NAV.legs[#NAV.legs]
    local d = 1e9
    if a then d = dist(G.x, G.z, a.x, a.z) end
    if b then d = min(d, dist(G.x, G.z, b.x, b.z)) end
    if NAV.dct then d = min(l.k == "A" and dist(G.x, G.z, l.x, l.z) or 1e9, a and d or 1e9) end
    if l.seg == "p" then d = 0 end
    if d < 31 * NM then s = 1 + clamp(d / NM - 30, 0, 1); ph = d < 30.5 * NM and "TERM" or "ENR" end
    if ph == "ENR" and G.far then ph = "OCN"; s = 4 end
    if l.seg == "d" and (l.no or 1) <= 2 and l.t ~= "TF" then s, ph = 0.3, "DPRT" end
    local p = NAV.apr
    NAV.gp, NAV.final = nil, false
    if p and l.seg == "p" and not NAV.dct then
        local mode = p.kind == "RNAV" and (SET.sbas and (p.gp <= 3.55 and "LPV" or "LNAV+V") or "LNAV") or "LNAV"
        local on = abs(wrap180(G.trk - p.crs)) < 45
        local role = l.sfx
        if role == "fa" and l.t ~= "PT" then
            local straight = NAV.g.ahead
            if l.t == "VTF" then s = min(1.0, APR.scale_final(max(0, straight) + p.flen)) end
            if on and straight < 2 * NM and straight > -0.5 * NM and (abs(wrap180(g.dtk - p.crs)) < 45) then
                s = min(s, APR.scale_to_faf(max(0, straight))); ph = mode
            end
            NAV.final = on and abs(wrap180(g.dtk - p.crs)) < 45
            if on and (mode == "LPV" or mode == "LNAV+V") and straight < 6 * NM then NAV.gp = true end
        elseif role == "ma" then
            s, ph = APR.scale_final(max(0, g.ahead)), mode
            NAV.final = true
            if mode ~= "LNAV" and g.ahead > 0 then NAV.gp = true end
        elseif l.missed then
            if l.missed == 1 and abs(wrap180(g.dtk - p.crs)) < 5 then s, ph = 0.3, "MAPR" else s, ph = 1.0, "TERM" end
        end
    end
    if NAV.obs then NAV.gp = nil end
    if (SET.cdi or 0) > 0 then s = min(s, SET.cdi) end             -- a scale chosen by hand is the widest one used
    -- the needle does not jump when the scale changes
    local q = NAV.scale
    NAV.scale = abs(q - s) < 0.01 and s or q + clamp(s - q, -0.05, 0.05)
    NAV.phase = ph
end

-- ------------------------------------------------------------------ approach: ILS on the CDI, frequencies, reminders
local function approach(l, g)
    local p = NAV.apr
    if not p or NAV.dct then NAV.near_faf = nil return end
    local faf = p.faf
    local d = dist(G.x, G.z, faf.x, faf.z)
    if l.seg ~= "p" then
        MSGC("noapr", d < 2 * NM and not G.wow and "Approach is not active" or nil)
        return
    end
    MSGC("noapr", nil)
    if p.kind ~= "RNAV" and p.freq and l.sfx == "fa" and abs(wrap180(G.trk - p.crs)) < 90 then
        local off = abs(sin(rad(p.crs - brg(G.x, G.z, faf.x, faf.z))) * d)
        local tuned = abs(G.nav_act - p.freq) < 0.004
        local inbound = cos(rad(p.crs - brg(G.x, G.z, faf.x, faf.z))) > 0
        MSGC("freq", (not tuned and d < 3 * NM and inbound) and "Select appropriate frequency for approach" or nil)
        if p.kind == "ILS" then
            if SET.ils_auto and tuned and not NAV.cdi_done and inbound and d > 2 * NM * 0.5 and d < 15 * NM and off < 1.2 * NM and abs(wrap180(G.trk - p.crs)) < 60 then
                NAV.cdi_done = true; G.cdi_vloc = true
            end
            MSGC("vloc", (not SET.ils_auto and not G.cdi_vloc and d < 3 * NM and inbound) and "Select VLOC on CDI for approach" or nil)
        end
    else MSGC("freq", nil); MSGC("vloc", nil) end
end

-- ------------------------------------------------------------------ vertical navigation
VN = { alt = 1000, above = true, d = 4.0, before = true, k = nil, fpm = 400, msg = false }
function NAV.vnav()
    VN.vsr, VN.on = nil, false
    local l = NAV.leg()
    if not (NAV.valid and l) or G.gs < 35 * 0.514444 or NAV.susp or NAV.obs or G.cdi_vloc then return end
    if l.seg == "p" and (l.sfx == "ma" or l.missed or l.t == "VTF") then return end
    -- the waypoint: chosen, or the last one of the plan before the approach
    local i, w
    if NAV.dct then w = NAV.dct
    else
        for k, q in ipairs(NAV.legs) do if VN.k and q == VN.k then i = k end end
        if not i then for k, q in ipairs(NAV.legs) do if q.seg == "e" then i = k end end end
        i = i or #NAV.legs
        if i < NAV.active then return end
        w = NAV.legs[i]
    end
    VN.w = w
    local d = (NAV.dct and NAV.g.dis or NAV.togo(i) or 0) + (VN.before and -1 or 1) * VN.d * NM
    local tgt = VN.alt + (VN.above and (w.elev or 0) or 0)
    if d <= 0 then return end
    local dh = tgt - G.alt_ft
    local tmin = d / G.gs / 60
    local v = dh / tmin
    VN.tgt, VN.on, VN.togo = tgt, true, d
    if v < -6000 or v > 6000 then return end
    if abs(dh) < 500 then VN.vsr = nil
        if VN.msg and VN.armed then VN.armed = nil; MSG("Approaching target altitude") end
        return
    end
    VN.vsr = v
    -- one minute before the descent (or climb) at the chosen rate begins
    local need = abs(dh) / max(50, VN.fpm)
    local start = tmin - need
    VN.start = start
    if start < 1 and start > 0 and not VN.armed then VN.armed = true; if VN.msg then MSG("Approaching VNAV profile") end end
    if start > 2 then VN.armed = nil end
end

-- ------------------------------------------------------------------ every update
function NAV.update()
    NAV.prompt = nil
    local l = NAV.leg()
    NAV.valid = G.pos and l ~= nil
    if not l then NAV.obs, NAV.susp = false, false end
    if not NAV.valid then NAV.phase = "ENR"; NAV.scale = 2.0; NAV.gp = nil; NAV.said = nil; return end
    local g = guide(l)
    follow(l, g)
    local n = NAV.leg()
    if n ~= l then l = n; g = guide(l) end
    scales(l, g)
    approach(l, g)
    NAV.vnav()
    if NAV.prompt then NAV.said = nil
    elseif NAV.said then if G.t < NAV.said_t then NAV.prompt = NAV.said else NAV.said = nil end end
    -- the course selected on the HSI should be the one to fly
    local c = wrap180(G.sel_crs + G.dec - g.dtk)
    local straight = l.t ~= "AF" and l.t ~= "PT" and l.t ~= "HF" and l.t ~= "HM"
    NAV.crs_t = (not G.cdi_vloc and not NAV.obs and straight and abs(c) >= 10 and not G.wow and G.crs_auto ~= true) and (NAV.crs_t or G.t) or nil
    MSGC("crs", NAV.crs_t and G.t - NAV.crs_t > 6 and "Set course to " .. G.brg_txt(g.dtk) or nil)
    -- arrival alarm
    if SET.arr_on then
        local last = NAV.dct or NAV.wps[#NAV.wps] or NAV.legs[#NAV.legs]
        local d = dist(G.x, G.z, last.x, last.z)
        if NAV.arr_key ~= last then NAV.arr_key = last; NAV.arr_said = d < SET.arr_nm * NM end
        if d < SET.arr_nm * NM and not NAV.arr_said then NAV.arr_said = true; MSG("Arrival at " .. last.name) end
    end
end

-- OBS key: sequencing goes on after a suspension, otherwise the course is chosen by hand (from the G500's course)
function NAV.obs_key()
    local l = NAV.leg()
    if not l then MSG("OBS not available") return end
    if NAV.obs then
        NAV.obs = false
        local x, z = at(l.x, l.z, G.sel_crs + G.dec + 180, max(20 * NM, NAV.g.dis or 0))
        NAV.from, NAV.direct = { x = x, z = z }, true
        NAV.st = {}
        return
    end
    if NAV.susp then
        NAV.susp = false
        NAV.st.hold_seq = false
        if (l.sfx == "ma" and NAV.g.ahead < 0.2 * NM) or l.t == "FM" then NAV.sequence()
        elseif l.t == "HM" and NAV.st.on then
            if not NAV.sequence() then NAV.susp = true end
        elseif l.t == "TF" and NAV.g.ahead < 0 then NAV.sequence() end
        return
    end
    if l.t == "HF" or l.t == "HM" then NAV.susp = true return end    -- once more round
    if l.seg == "p" and l.sfx == "ma" then NAV.susp = true return end
    if l.t == "AF" or l.t == "PT" or l.t == "FA" then NAV.susp = true return end
    NAV.obs, NAV.ptk = true, nil
end

-- ------------------------------------------------------------------ closest point of the plan to a waypoint, parallel track
function NAV.closest(w)
    local best, bd
    for i = 2, #NAV.legs do
        local a, b = NAV.legs[i - 1], NAV.legs[i]
        local dx, dz = b.x - a.x, b.z - a.z
        local q = dx * dx + dz * dz
        if b.seg == "e" and a.seg == "e" and q > 1 then
            local t = max(0, min(1, ((w.x - a.x) * dx + (w.z - a.z) * dz) / q))
            local x, z = a.x + dx * t, a.z + dz * t
            local d = dist(w.x, w.z, x, z)
            if not bd or d < bd then best, bd = { x = x, z = z, i = i, t = t, no = b.no }, d end
        end
    end
    if not best then return nil end
    best.d, best.brg = bd, brg(w.x, w.z, best.x, best.z)
    return best
end
function NAV.offset(nm)                          -- + right, - left; nil ends it
    local l = NAV.leg()
    if not nm then NAV.ptk = nil return end
    if not l or l.seg == "p" or (l.t ~= "TF") then MSG("Bad geometry, parallel offset not activated") return end
    NAV.ptk = nm
end
