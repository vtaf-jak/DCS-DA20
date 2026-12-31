-- GNS 430W: the plan for the G500. The navigator sends every leg with the line it is flown on, so that the map of the G500 shows arcs, holding
-- patterns and procedure turns too: DA20_LG1 ... 40, and DA20_LG0 for a direct-to outside the plan:
--   name;symbol;flags;true course;length in m;x,z of its fix;x,z x,z ... the points of the line       flags: a active, m missed approach, h hold, n without a mark of its own
-- DA20_LGR: threshold and true course of the runway of the loaded approach
LEGS = { MAX = 40 }
local LEGS = LEGS
local NM = 1852.0
local floor, abs, max, min, rad = math.floor, math.abs, math.max, math.min, math.rad
local brg, dist, at = DB.brg, DB.dist, DB.at
local SYM = { A = "A", B = "B", D = "V", E = "W", F = "X", G = "N", I = "U" }

local function arc(t, cx, cz, r, a0, sweep)
    local n = max(1, math.ceil(abs(sweep) / 12))
    for i = 0, n do t[#t + 1] = { at(cx, cz, a0 + sweep * i / n, r) } end
end
-- points of a leg from f (where it starts) to its fix
function LEGS.shape(l, f)
    local t = {}
    local vv = max(45, G.gs)
    if l.t == "AF" and f then
        local a0, a1 = brg(l.cx, l.cz, f.x, f.z), brg(l.cx, l.cz, l.x, l.z)
        local d = ((a1 - a0) * l.dir) % 360
        if d > 300 then d = d - 360 end
        arc(t, l.cx, l.cz, l.r, a0, d * l.dir)
    elseif l.t == "HF" or l.t == "HM" then
        vv = floor(vv / 10 + 0.5) * 10                                 -- (the size follows the speed, in steps)
        local len, rr = vv * (l.time or 60), vv / rad(3)
        local side = l.crs + 90 * l.dir
        local bx, bz = at(l.x, l.z, l.crs + 180, len)
        local cx, cz = at(l.x, l.z, side, rr)
        local ex, ez = at(bx, bz, side, rr)
        arc(t, cx, cz, rr, l.crs - 90 * l.dir, 180 * l.dir)
        arc(t, ex, ez, rr, l.crs + 90 * l.dir, 180 * l.dir)
        t[#t + 1] = { l.x, l.z }
    elseif l.t == "PT" then
        vv = floor(vv / 10 + 0.5) * 10
        local ax, az = at(l.x, l.z, l.ocrs, vv * 60)
        local bx, bz = at(ax, az, l.ocrs + 45 * l.dir, vv * 50)
        local h = l.ocrs + 45 * l.dir
        local r = vv / rad(3)
        t[1], t[2], t[3] = { l.x, l.z }, { ax, az }, { bx, bz }
        local cx, cz = at(bx, bz, h - 90 * l.dir, r)                      -- round to the other side and back to the course
        arc(t, cx, cz, r, h + 90 * l.dir, -180 * l.dir)
        local q = t[#t]
        local back = (h + 180) % 360
        local k = math.sin(rad(brg(l.x, l.z, q[1], q[2]) - l.ocrs)) * dist(l.x, l.z, q[1], q[2]) * l.dir
        t[#t + 1] = { at(q[1], q[2], back, max(0, k) / math.sin(rad(45))) }
        t[#t + 1] = { l.x, l.z }
    elseif l.t == "VTF" or (l.t == "CF" and l.crs) then
        local d = l.t == "VTF" and 25 * NM or (f and min(12 * NM, max(3 * NM, dist(f.x, f.z, l.x, l.z))) or 5 * NM)
        t[1], t[2] = { at(l.x, l.z, l.crs + 180, d) }, { l.x, l.z }
    elseif l.t == "FM" and f then t[1], t[2] = { f.x, f.z }, { at(f.x, f.z, l.crs, 6 * NM) }
    elseif f then t[1], t[2] = { f.x, f.z }, { l.x, l.z } end
    return t
end

local last = {}
local function send(i, s) if last[i] ~= s then last[i] = s; P("DA20_LG" .. i):set(s) end end
local function text(l, f, active, len, crs, plain)
    local pts = plain or LEGS.shape(l, f)
    if NAV.ptk and active and #pts == 2 then
        local h = brg(pts[1][1], pts[1][2], pts[2][1], pts[2][2]) + 90
        for k = 1, 2 do pts[k] = { at(pts[k][1], pts[k][2], h, NAV.ptk * NM) } end
    end
    local t = {}
    for k, p in ipairs(pts) do t[k] = floor(p[1] + 0.5) .. "," .. floor(p[2] + 0.5) end
    local own = l.t == "HF" or l.t == "HM" or l.t == "PT" or l.t == "FA" or l.t == "FM" or l.t == "FD"
    local fl = (active and "a" or "") .. (l.missed and "m" or "") .. ((l.t == "HF" or l.t == "HM") and "h" or "") .. (own and "n" or "")
    return string.format("%s;%s;%s;%s;%s;%d,%d;%s", string.gsub(l.name or "", "[;,]", ""), SYM[l.sym or ""] or "", fl, crs and string.format("%.1f", crs % 360) or "", len and floor(len + 0.5) or "",
                         floor(l.x + 0.5), floor(l.z + 0.5), table.concat(t, " "))
end

local tick, was_n = 0, 0
function LEGS.publish(on)
    tick = tick + 1
    if tick % 5 ~= 0 and NAV.rev == LEGS.rev and NAV.active == LEGS.act and NAV.dct == LEGS.dct then return end
    LEGS.rev, LEGS.act, LEGS.dct = NAV.rev, NAV.active, NAV.dct
    local n = 0
    if NAV.dct and NAV.valid then
        local l = NAV.dct
        send(0, text(l, NAV.from, true, NAV.g.dis, NAV.g.dtk, NAV.obs and { { at(l.x, l.z, NAV.g.dtk + 180, 100 * NM) }, { l.x, l.z } } or nil))
    else send(0, " ") end
    if on then
        for i, l in ipairs(NAV.legs) do
            if n >= LEGS.MAX then break end
            n = n + 1
            local act = i == NAV.active and not NAV.dct and NAV.valid
            local f = act and NAV.from_of(i) or NAV.legs[i - 1]
            if f and (f.t == "FA" or f.t == "FM") and l.missed then f = { x = f.x, z = f.z } end
            local plain
            if act and NAV.obs then plain = { { at(l.x, l.z, NAV.g.dtk + 180, 100 * NM) }, { l.x, l.z } } end
            local ok, c = pcall(NAV.courses, i)
            send(n, text(l, f, act, act and NAV.g.dis or NAV.length(i), act and NAV.g.dtk or (f and ok and c or nil), plain))
        end
    end
    for i = n + 1, max(was_n, n + 1) do if i <= LEGS.MAX then send(i, " ") end end
    was_n = n
    local r = " "
    if NAV.apr and on then for _, l in ipairs(NAV.apr.legs) do if l.sfx == "ma" then r = string.format("%d,%d,%.1f", floor(l.x + 0.5), floor(l.z + 0.5), NAV.apr.crs % 360) end end end
    send("R", r)
end
