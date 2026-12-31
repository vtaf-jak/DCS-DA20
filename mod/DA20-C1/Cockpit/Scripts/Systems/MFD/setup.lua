-- G500 MFD: windows (page menu, alerts, lists) and the Map Setup pages.
-- WIN.menu(items) opens the page menu; items: { text, function, dim }.
WIN = {}
local WIN, L = WIN, MFDL
local T, F = UI.T, UI.F
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local ADV = L.ADV

-- ------------------------------------------------------------------ page menu
function WIN.menu(items)
    if #items == 0 then items = { { "No Options", nil, true } } end
    WIN.m = { items = items, sel = 1 }
end
function WIN.close() WIN.m, WIN.alerts = nil, nil end
function WIN.open() return WIN.m ~= nil or WIN.alerts ~= nil end
function WIN.knob(s)
    if WIN.m then WIN.m.sel = clamp(WIN.m.sel + s, 1, #WIN.m.items) else WIN.first = max(0, (WIN.first or 0) + s) end
end
function WIN.ent()
    if WIN.m then
        local it = WIN.m.items[WIN.m.sel]
        if it and it[3] then return end
        WIN.m = nil
        if it and it[2] then it[2]() end
    else WIN.alerts = nil end
end

-- ------------------------------------------------------------------ alerts (heading in reverse, then the text)
ALERT = { list = {}, seen = {} }
local function wrap(s, n)
    local t, l = {}, ""
    for w in string.gmatch(s, "%S+") do if #l + #w + 1 > n and l ~= "" then t[#t + 1] = l; l = w else l = l == "" and w or l .. " " .. w end end
    if l ~= "" then t[#t + 1] = l end
    return t
end
local stby_t = 0
function ALERT.update(c, dt)
    local t = {}
    local function put(on, h, s) if on then t[#t + 1] = { h, s } end end
    local gps = pget("GNS_PWR") > 0.5
    put(c.fail_adc, "ADC1", "ADC1 has failed or the connection to it has been lost.")
    put(c.fail_adc and not c.fail_ahrs, "AHRS1 TAS", "AHRS1 not receiving true airspeed. Heading, pitch and roll remain valid.")
    put(c.fail_ahrs, "AHRS1", "AHRS1 has failed or the connection to it has been lost.")
    put(c.fail_ahrs, "HDG LOST", c.hmode == 2 and "Magnetic heading has been lost. HSI and map follow the GPS track." or "Magnetic heading has been lost.")
    put(gps and not c.gps_pos, "AHRS1 GPS", "AHRS1 not receiving GPS information. Heading, pitch and roll remain valid.")
    put(not gps, "GPS1 FAIL", "Communication lost with GPS1.")
    put(not gps, "NAV1", "Communication lost with NAV1.")
    put(pget("DA20_XPDR_PWR", 1) < 0.5, "XPDR1", "XPDR1 is inoperative or the connection to it has been lost.")
    put(TRF.have and not TRF.powered, "TRAFFIC FAIL", "Traffic device is inoperative or the connection to it has been lost.")
    if TRF.powered and TRF.mode == "STANDBY" and c.in_air then stby_t = stby_t + dt else stby_t = 0 end
    put(TRF.have and stby_t > 0, "TRAFFIC STBY", "Traffic device is in standby while airborne.")
    put(c.volts and c.volts < 11.0, "GDU1 VOLTAGE", "GDU1 has low voltage.")
    ALERT.list = t
    local new = false
    local now = {}
    for _, a in ipairs(t) do now[a[1]] = true; if not ALERT.seen[a[1]] then new = true end end
    for k in pairs(ALERT.seen) do if not now[k] then ALERT.seen[k] = nil end end
    if WIN.alerts then for k in pairs(now) do ALERT.seen[k] = true end new = false end
    ALERT.new = new
end

function WIN.draw()
    UI.layer(2)
    local w = 0
    if WIN.m then
        local n = #WIN.m.items
        w = 1
        UI.num("MFD_WNN", clamp(n, 1, 6))
        T(0, 0.335, "PAGE MENU", "W", "c")
        for k = 1, min(n, 6) do
            local it = WIN.m.items[k]
            local y = 0.150 - (k - 1) * 0.105
            if k == WIN.m.sel and not it[3] then UI.B(-0.80, 0.80, y, "C"); T(-0.79, y, it[1], "K") else T(-0.79, y, it[1], it[3] and "D" or "C") end
        end
        T(0, 0.150 - n * 0.105 - 0.135, "Press the MFD knob to return to base page", "W", "c")
    elseif WIN.alerts then
        w = 2
        T(0, 1.125, "ALERTS", "W", "c")
        local lines = {}
        for i, a in ipairs(ALERT.list) do
            local first = true
            for _, l in ipairs(wrap(a[1] .. " - " .. a[2], 43)) do lines[#lines + 1] = { l, first and #a[1] or nil }; first = false end
            if i < #ALERT.list then lines[#lines + 1] = { "" } end
        end
        if #lines == 0 then lines[1] = { "No alerts" } end
        local rows = 14
        WIN.first = clamp(WIN.first or 0, 0, max(0, #lines - rows))
        for k = 1, rows do
            local l = lines[k + WIN.first]
            if l and l[1] ~= "" then
                local y = 0.94 - (k - 1) * 0.105
                if l[2] then
                    UI.B(-0.83, -0.83 + l[2] * ADV, y, "W"); T(-0.83, y, string.sub(l[1], 1, l[2]), "K")
                    T(-0.83 + l[2] * ADV, y, string.sub(l[1], l[2] + 1), "W")
                else T(-0.83, y, l[1], "W") end
            end
        end
        T(0, -0.70, "Press the \"ENT\" key to return to the base page", "W", "c")
    end
    UI.num("MFD_WIN", w)
    UI.layer(1)
end

-- ================================================================== Map Setup
MSET = {}
local MSET = MSET
local OFFON = { "Off", "On" }
local ORI = { "HDG up", "Track up", "DTK up", "North up" }
local TV = { "Off", "30 sec", "60 sec", "2 min", "5 min", "10 min", "20 min" }
local TM = { "Off", "All Traffic", "TA/PA", "TA Only" }
local AW = { "Off", "All", "LO Only", "HI Only" }
local SHOW = { "All", "Below 18000FT", "Below 15000FT", "Below 12000FT", "Below 9000FT", "Below 6000FT", "Below 3000FT" }
local function rlist(lo, hi)                                -- "Off" and the ranges from lo to hi
    return function()
        local t, v = { "Off" }, { 0 }
        for _, r in ipairs(MAP.RANGE) do if r >= lo - 1e-6 and r <= hi + 1e-6 then t[#t + 1] = MAP.rng_txt(r); v[#v + 1] = r end end
        return t, v
    end
end
local function onoff(k) return { get = function(m) return m[k] and 2 or 1 end, set = function(m, i) m[k] = i == 2 end, list = function() return OFFON end } end
local function pick(k, names) return { get = function(m) return m[k] end, set = function(m, i) m[k] = i end, list = function() return names end } end
local function range(k, lo, hi)
    local l = rlist(lo, hi)
    return { list = l, get = function(m) local _, v = l(); local b = 1; for i, r in ipairs(v) do if abs(r - m[k]) < 1e-6 then b = i end end return b end, set = function(m, i) local _, v = l(); m[k] = v[i] end }
end
local FT250 = 250 / 6076.115
local GROUP = {
    { "Map", { "ORIENTATION", pick("orient", ORI) }, { "NORTH UP AT", range("nup", 25, 500) }, { "AUTO ZOOM", onoff("auto") }, { "LAND DATA", onoff("land") }, { "TRACK VECTOR LENGTH", pick("trkv", TV) },
      { "WIND VECTOR", onoff("wind") }, { "ENHANCED RANGE RING", onoff("ring2") }, { "TOPO DATA", onoff("topo") }, { "TOPO SCALE", onoff("toposc") }, { "TERRAIN DATA", onoff("terr") }, { "TERRAIN SCALE", onoff("terrsc") },
      { "LAT/LON VIEWING RANGE", range("grid", FT250, 500) }, { "SELECTED ALT RANGE ARC", onoff("arc") } },
    { "Aviation", { "TAXIWAYS VIEWING RANGE", range("taxi", FT250, 5) }, { "RNWY EXTENSION RANGE", range("ext", FT250, 50) }, { "INT/NDB VIEWING RANGE", range("int", FT250, 50) }, { "VOR VIEWING RANGE", range("vor", FT250, 250) },
      { "CLASS C/TMA", range("clsc", FT250, 250) }, { "CLASS D", range("clsd", FT250, 250) }, { "AIRWAYS", pick("awy", AW) }, { "SMART AIRSPACE", onoff("smart") }, { "SHOW AIRSPACES", pick("show", SHOW) }, { "AIRSPACE LABELS", onoff("aslab") } },
}
local g, cur, pop = 1, 0, nil                                -- group, line with the cursor (0: the group itself), list opened
local function groups() local t = {}; for i, q in ipairs(GROUP) do t[i] = q[1] end return t end
function MSET.start(n)
    if TRF.have and #GROUP == 2 then table.insert(GROUP, 2, { "Traffic", { "TRAFFIC MODE", pick("traf", TM) } }) end      -- (only with something that sends traffic)
    MSET.map = n; g, cur, pop = 1, 0, nil; MSET.on = true
end
function MSET.stop() MSET.on = false; pop = nil end
local function field() local q = GROUP[g][cur + 1]; return q[2] end
local function accept()
    if not pop then return end
    if cur == 0 then g = pop else field().set(MAPSET[MSET.map], pop) end
    if cur == 0 then cur = 0 end
    pop = nil
    MAP.key = nil
end
function MSET.knob(s, big)
    if big then accept(); cur = clamp(cur + s, 0, #GROUP[g] - 1) return end
    local names, v
    if cur == 0 then names, v = groups(), g else names, v = field().list(), field().get(MAPSET[MSET.map]) end
    pop = clamp((pop or v) + s, 1, #names)
end
function MSET.ent() if pop then accept() end cur = min(cur + 1, #GROUP[g] - 1) end
function MSET.clr() if pop then pop = nil else MSET.stop() end end
function MSET.push() if pop then pop = nil else MSET.stop() end end
local Y0, DY = 0.735, 0.1255
function MSET.draw()
    local m = MAPSET[MSET.map]
    T(0, 1.255, "NAVIGATION MAP " .. MSET.map .. " SETUP", "W", "c")
    F(-0.90, 0.985, GROUP[g][1], cur == 0)
    UI.num("MFD_MSN", #GROUP[g] - 1)
    for k = 2, #GROUP[g] do
        local q = GROUP[g][k]
        local y = Y0 - (k - 2) * DY
        local names = q[2].list()
        local v = names[q[2].get(m)] or "?"
        v = string.gsub(v, "FT$", sc("FT"))
        if cur == k - 1 then
            UI.B(-0.945, 0.945, y, "K")
            T(-0.92, y, q[1], "W"); F(0.17, y, v, true)
        else T(-0.92, y, q[1], "W"); T(0.17, y, v, "C") end
    end
    if pop then
        local names = cur == 0 and groups() or field().list()
        local n = min(#names, 10)
        local y = cur == 0 and 0.92 or Y0 - (cur - 1) * DY - 0.06
        local h = n * 0.095 + 0.08
        if y - h < -1.12 then y = y + 0.12 + h end                      -- no room below: above the line
        PG.list(cur == 0 and -0.60 or 0.40, y, names, pop)
    end
end
