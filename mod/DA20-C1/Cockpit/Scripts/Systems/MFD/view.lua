-- G500 MFD: which piece of the ground is drawn where. The left seat writes the description of the view into two texts (MFD_VW, MFD_VO); from
-- them, and from its own copy of the aircraft, every computer of a shared cockpit moves and draws the map itself (VIEW.run).
-- Display units: x -1 .. 1, y -4/3 .. 4/3. World: metres, x north, z east; directions true.
VIEW = { on = false }
local VIEW = VIEW
local floor, abs, max, min, rad, deg, sin, cos, sqrt = math.floor, math.abs, math.max, math.min, math.rad, math.deg, math.sin, math.cos, math.sqrt
local A = 4 / 3
VIEW.BOT, VIEW.TOP = -A + 0.19, A                      -- the map above the page locator
VIEW.RR = 0.59                                         -- radius of the range ring
local sensor = get_base_data()

local FIELDS = { "on", "k", "orient", "follow", "x", "z", "sx", "sy", "x0", "x1", "y0", "y1", "upf", "topo", "terr", "rx", "rz" }
local FLAG = { on = true, follow = true, topo = true, terr = true }
local text, v

-- left seat: d = the fields above and ov
function VIEW.set(d)
    if not d then
        if VIEW.on then VIEW.on = false; tset("MFD_VW", "off") end
        v = nil; CELLS.frame(nil)
        return
    end
    VIEW.on = true
    local t = {}
    for i, f in ipairs(FIELDS) do
        local q = d[f]
        if FLAG[f] then t[i] = q and "1" or "0" elseif f == "rx" or f == "rz" then t[i] = "" else t[i] = string.format("%.9g", q or 0) end
    end
    d.key = table.concat(t, ";")
    v = d
end
-- after CELLS.frame has chosen the origin
local function publish()
    local rx, rz = CELLS.origin()
    local s = string.sub(v.key, 1, -2) .. rx .. ";" .. rz
    if s ~= text then text = s; tset("MFD_VW", s) end
    tset("MFD_VO", v.ov)
end
-- right seat: the same from the texts
local function read()
    local s = P("MFD_VW"):get()
    if type(s) ~= "string" or s == text then if v then v.ov = P("MFD_VO"):get() end return end
    text = s
    local d, i = {}, 0
    for q in string.gmatch(s, "[^;]+") do i = i + 1; local f = FIELDS[i]; if f then d[f] = FLAG[f] and q == "1" or (not FLAG[f] and tonumber(q) or false) end end
    d.ov = P("MFD_VO"):get()
    v = i == #FIELDS and d or nil
    if not v then CELLS.frame(nil) end
end

local acc = 1
-- every update of the device, on both seats
function VIEW.run(dt, right)
    if right then read() end
    local th = (360 - deg(sensor.getHeading())) % 360
    if pget("PFD_HMODE") == 2 then th = (pget("DA20_GPS_TRK") + pget("DA20_MAGVAR")) % 360 end          -- no heading: turned by the track
    if not v then VIEW.turn(th) return end
    local ox, oy, oz = sensor.getSelfCoordinates()
    local var = pget("DA20_MAGVAR")
    local up = 0
    if v.orient == 1 then up = th
    elseif v.orient == 2 then up = (pget("DA20_GPS_TRK") + var) % 360
    elseif v.orient == 3 then up = (pget("DA20_GPS_DTK") + var) % 360
    elseif v.orient == 5 then up = v.upf end                                       -- (standing still while the map pointer is used)
    local x, z = v.x, v.z
    if v.follow then x, z = ox, oz end
    acc = acc + dt
    if acc >= 0.1 or VIEW.now then
        acc, VIEW.now = 0, false
        v.x, v.z, v.up, v.alt = x, z, up, oy
        CELLS.frame(v)
        if not right then publish() end
    end
    local mx, my = CELLS.slide(x, z)
    pset("MFD_SX", v.sx); pset("MFD_SY", v.sy)
    pset("MFD_ROT", rad(up)); pset("MFD_UNR", -rad(up))
    pset("MFD_MX", mx); pset("MFD_MY", my)
    pset("MFD_OX", (oz - z) * v.k); pset("MFD_OY", (ox - x) * v.k)
    pset("MFD_OWNR", -rad(th))
    pset("MFD_CARD", -rad(var)); pset("MFD_CARDU", rad(var - up))
    VIEW.turn(th)
    VIEW.x, VIEW.z, VIEW.up, VIEW.k, VIEW.sx, VIEW.sy, VIEW.v = x, z, up, v.k, v.sx, v.sy, v
    CELLS.work(dt)
end

-- the traffic symbols turn with the map, on the traffic page and in its pop-up with the heading (MFD_TM = 1)
function VIEW.turn(th)
    local a = pget("MFD_TM") > 0.5 and th or VIEW.up or 0
    pset("MFD_TROT", rad(a)); pset("MFD_TUNR", -rad(a))
end

-- a ground point on the display, and back
function VIEW.project(x, z)
    local a = rad(VIEW.up)
    local n, e = (x - VIEW.x) * VIEW.k, (z - VIEW.z) * VIEW.k
    return VIEW.sx + e * cos(a) - n * sin(a), VIEW.sy + n * cos(a) + e * sin(a)
end
function VIEW.unproject(px, py)
    local a = rad(VIEW.up)
    local dx, dy = (px - VIEW.sx) / VIEW.k, (py - VIEW.sy) / VIEW.k
    return VIEW.x + dy * cos(a) - dx * sin(a), VIEW.z + dy * sin(a) + dx * cos(a)
end
