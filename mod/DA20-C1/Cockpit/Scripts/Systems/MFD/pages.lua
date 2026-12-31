-- G500 MFD: the text pages (AUX and FPL groups, start-up page), after the Pilot's Guide 190-00601-02 Rev. N.
-- PG.<page> = { draw(c), knob(step, large), push(), ent(), clr(), menu(), keys(), key(i) }; what a page does not have it leaves out.
PG = {}
local PG, L = PG, MFDL
local T, B, F = UI.T, UI.B, UI.F
local floor, abs, max, min, sqrt, ceil = math.floor, math.abs, math.max, math.min, math.sqrt, math.ceil
local fmt, sub, rep = string.format, string.sub, string.rep
local ADV = L.ADV
local function cyc(list, i, s) return (i - 1 + s) % #list + 1 end
local function index(list, v) for i, q in ipairs(list) do if q == v then return i end end return 1 end

-- dates of the databases: a 28 day cycle around the day of the mission
local MON = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" }
local function days(y, m, d) local a = floor((14 - m) / 12); y = y + 4800 - a; m = m + 12 * a - 3; return d + floor((153 * m + 2) / 5) + 365 * y + floor(y / 4) - floor(y / 100) + floor(y / 400) - 32045 end
local function civil(j)
    local a = j + 32044; local b = floor((4 * a + 3) / 146097); local c = a - floor(146097 * b / 4); local d = floor((4 * c + 3) / 1461); local e = c - floor(1461 * d / 4); local m = floor((5 * e + 2) / 153)
    return 100 * b + d - 4800 + floor(m / 10), m + 3 - 12 * floor(m / 10), e - floor((153 * m + 2) / 5) + 1
end
local function date_txt(j) local y, m, d = civil(j); return fmt("%02d-%s-%02d", d, MON[m], y % 100) end
local today
do
    local d = LockOn_Options.date
    local y, m, dd = 2026, 6, 21
    if type(d) == "table" and d.month and d.day then y, m, dd = d.year or y, d.month, d.day end
    today = days(y, m, dd)
end
local function cycle(len, base)                              -- first day, number in the year
    local n = floor((today - base) / len)
    local s = base + n * len
    local y = civil(s)
    local k = floor((s - days(y, 1, 1)) / len) + 1
    return s, fmt("%02d%02d", y % 100, k), s + len
end
local a0, acyc, a1 = cycle(28, 2459967)                      -- (26 January 2023 began cycle 2301)
local o0, _, o1 = cycle(56, 2459967)
local ocyc = fmt("%02dB%d", civil(o0) % 100, floor((o0 - days(civil(o0), 1, 1)) / 56) + 1)
PG.today = today
function PG.date() return date_txt(today + floor(clock_day())) end

-- ================================================================== start-up page
PG.START = {}
local DBL = {
    { "Aviation", acyc, "Expires " .. date_txt(a1) }, { "Basemap Land", "4.03", "" }, { "Obstacle", ocyc, "Expires " .. date_txt(o1) }, { "Terrain", "4.01", "" },
    { "Taxiways", acyc, "Expires " .. date_txt(o1) }, { "Apt Directory", acyc, "Expires " .. date_txt(o1) }, { "Chart data", "", "not installed" },
}
function PG.START.draw(c)
    for i, d in ipairs(DBL) do
        local y = 0.69 - (i - 1) * 0.125
        -- white: current; yellow: no date yet from the GPS receiver
        local col = (d[3] == "not installed") and "L" or ((sub(d[3], 1, 3) == "Exp" and not c.gps_pos) and "Y" or "W")
        T(-0.92, y, d[1], col); T(-0.20, y, d[2], col); T(0.93, y, d[3], col, "r")
    end
end

-- ================================================================== AUX: System Setup
local TFMT, TNAME = { "UTC", "LOCAL 12HR", "LOCAL 24HR" }, { ["UTC"] = "UTC", ["LOCAL 12HR"] = "LOCAL 12hr", ["LOCAL 24HR"] = "LOCAL 24hr" }
local DISU = { "NAUTICAL", "METRIC", "IMPERIAL" }
local TREF = { "SAT", "TAT", "ISA" }
local cur = 1                                                -- field with the cursor
local on = false                                             -- cursor shown
PG.cursor = function(v) if v ~= nil then on = v end return on end
local function vref(i, y)
    return { x = -0.36, y = y, v = function() return fmt("%d", VREF[i].spd) .. sc("KT") end, f = function(s) VREF[i].spd = clamp(VREF[i].spd + s, 30, 160) end },
           { x = -0.13, y = y, arrows = true, v = function() return VREF[i].on and "ON" or "OFF" end, f = function(s) VREF[i].on = s < 0 end, lo = function() return not VREF[i].on end, hi = function() return VREF[i].on end }
end
local XL, XR = -0.075, 0.925
local FLD
local function fields()
    if FLD then return FLD end
    FLD = {
        { x = XL, y = 1.122, v = function() return fmt("%.1f%%", SET.bright_mode == "AUTO" and (SET.bright_auto or 100) or SET.bright_lvl) end, f = function(s) bright_manual(); SET.bright_lvl = clamp(floor(SET.bright_lvl / 5 + 0.5) * 5 + s * 5, 5, 100) end },
        { x = XL, y = 0.998, v = function() return SET.bright_mode end, f = function() if SET.bright_mode == "AUTO" then bright_manual() else SET.bright_mode = "AUTO" end end },
    }
    for i, y in ipairs({ 0.715, 0.591, 0.467, 0.343 }) do local a, b = vref(i, y); FLD[#FLD + 1] = a; FLD[#FLD + 1] = b end
    local function add(x, y, v, f) FLD[#FLD + 1] = { x = x, y = y, v = v, f = f } end
    add(XL, 0.062, function() return SET.wind_style == 0 and "OFF" or "STYLE " .. SET.wind_style end, function(s) SET.wind_style = (SET.wind_style + s) % 5 end)
    add(XL, -0.062, function() return "STYLE " .. SET.nav_style end, function() SET.nav_style = 3 - SET.nav_style end)
    add(XL, -0.186, function() return SET.temp_ref end, function(s) SET.temp_ref = TREF[cyc(TREF, index(TREF, SET.temp_ref), s)] end)
    add(XL, -0.310, function() return SET.cdi_preview and "ON" or "OFF" end, function() SET.cdi_preview = not SET.cdi_preview end)
    add(XR, 0.874, function() return TNAME[SET.time_fmt] end, function(s) SET.time_fmt = TFMT[cyc(TFMT, index(TFMT, SET.time_fmt), s)] end)
    add(XR, 0.750, function() local o = SET.time_off; return fmt("%s%02d:%02d", o < 0 and "-" or "+", floor(abs(o) / 60), abs(o) % 60) end, function(s) SET.time_off = clamp(SET.time_off + s * 15, -14 * 60, 14 * 60) end)
    add(XR, 0.467, function() return ({ NAUTICAL = "NAUTICAL(" .. sc("NM,KT") .. ")", METRIC = "METRIC(" .. sc("KM,KPH") .. ")", IMPERIAL = "IMPERIAL(" .. sc("SM,MPH") .. ")" })[SET.dis_units] end,
        function(s) SET.dis_units = DISU[cyc(DISU, index(DISU, SET.dis_units), s)] end)
    add(XR, 0.343, function() return SET.alt_units == "FEET" and "FEET(" .. sc("FT,FPM") .. ")" or "METERS(" .. sc("M,MPS") .. ")" end, function() SET.alt_units = SET.alt_units == "FEET" and "METERS" or "FEET" end)
    add(XR, 0.062, function() return SET.nav_angle == "MAGNETIC" and "MAGNETIC(" .. DEG .. ")" or "TRUE(" .. DEG .. sc("T") .. ")" end, function() SET.nav_angle = SET.nav_angle == "MAGNETIC" and "TRUE" or "MAGNETIC" end)
    add(XR, -0.062, function() return SET.baro_units == "INCHES" and "INCHES(" .. sc("IN") .. ")" or "HECTOPASCALS(" .. sc("HPA") .. ")" end, function() SET.baro_units = SET.baro_units == "INCHES" and "HECTOPASCALS" or "INCHES" end)
    add(XR, -0.186, function() return SET.temp_units == "CELSIUS" and "CELSIUS(" .. DEG .. sc("C") .. ")" or "FAHRENHEIT(" .. DEG .. sc("F") .. ")" end, function() SET.temp_units = SET.temp_units == "CELSIUS" and "FAHRENHEIT" or "CELSIUS" end)
    return FLD
end
local function default_units() for k, v in pairs(UNIT_DEFAULTS) do SET[k] = v end end
PG.SETUP = {
    title = "SYSTEM SETUP",
    draw = function()
        for i, f in ipairs(fields()) do
            local sel = on and cur == i
            if f.arrows then
                T(f.x - 5.6 * ADV, f.y, SIGN.left, f.lo() and "G" or "D"); T(f.x + 0.012, f.y, SIGN.right, f.hi() and "G" or "D")
                F(f.x, f.y, f.v(), sel, "r")
            else F(f.x, f.y, f.v(), sel, "r") end
        end
        T(XR, 1.122, PG.date(), "C", "r"); T(XR, 0.998, fmt_clock(true), "C", "r")
    end,
    push = function() on = not on; cur = 1 end,
    knob = function(s, big) if not on then return false end if big then cur = clamp(cur + s, 1, #fields()) else fields()[cur].f(s) end return true end,
    ent = function() if on then cur = min(#fields(), cur + 1) end end,
    clr = function() on = false end,
    menu = function() return { { "Restore Unit Defaults", default_units }, { "Restore Airspeed Defaults", reset_vref } } end,
    keys = function() return { "DFLT UNIT", "", "", "DFLT SPD" } end,
    key = function(i) if i == 1 then default_units() elseif i == 4 then reset_vref() end end,
}

-- ================================================================== AUX: System Status
local view, scroll = "LRU", 0
local sync_msg = "NOT RECEIVING ANY DATABASES"
local LRU = {
    { "GDC", "45326206", "3.05", function(c) return not c.fail_adc end }, { "GDU 1", "16510047", "7.10", function() return true end }, { "GEA", "", "", nil }, { "GMU", "47509295", "2.10", function(c) return not c.fail_ahrs end },
    { "GRS", "42006397", "3.03", function(c) return not c.fail_ahrs end }, { "GPS1 (GNS 430W)", "97112843", "5.30", function() return pget("GNS_PWR") > 0.5 end },
    { "NAV1 (GNS 430W)", "97112843", "5.02", function() return pget("GNS_PWR") > 0.5 end }, { "XPDR1 (GTX 330)", "84146629", "8.02", function() return pget("DA20_XPDR_PWR", 1) > 0.5 end },
    { "TRAFFIC (TAS)", "20417735", "1.12", function() return TRF.powered end }, { "AUDIO (GMA 340)", "", "", function() return pget("DA20_AUDIO_PWR", 1) > 0.5 end },
}
local DBA = {
    { "AIRPORT DIRECTORY REGION", "THEATER" }, { "AIRPORT DIRECTORY CYCLE", acyc }, { "AIRPORT DIRECTORY EFFECTIVE", date_txt(o0) }, { "AIRPORT DIRECTORY EXPIRES", date_txt(o1) }, {},
    { "AVIATION REGION", "WORLDWIDE" }, { "AVIATION CYCLE", acyc }, { "AVIATION EFFECTIVE", date_txt(a0) }, { "AVIATION EXPIRES", date_txt(a1) }, {},
    { "BASEMAP REGION", "WORLDWIDE" }, { "BASEMAP CYCLE", "03" }, { "BASEMAP VERSION", "4.03" }, {},
    { "CHART DATA", "NOT INSTALLED" }, {},
    { "OBSTACLE REGION", "THEATER" }, { "OBSTACLE CYCLE", ocyc }, { "OBSTACLE EFFECTIVE", date_txt(o0) }, { "OBSTACLE EXPIRES", date_txt(o1) }, {},
    { "TAXIWAYS REGION", "THEATER" }, { "TAXIWAYS CYCLE", acyc }, { "TAXIWAYS EFFECTIVE", date_txt(o0) }, { "TAXIWAYS EXPIRES", date_txt(o1) }, {},
    { "TERRAIN REGION", "WORLDWIDE" }, { "TERRAIN VERSION", "4.01" },
}
PG.STATUS = {
    title = "SYSTEM STATUS",
    pg = function() return ({ LRU = "LRU", ACTV = "DBACTV", SYNC = "DBSYNC" })[view] end,
    draw = function(c)
        if view == "LRU" then
            local y = 1.0
            for i, l in ipairs(LRU) do
                if l[4] and (TRF.have or l[1] ~= "TRAFFIC (TAS)") then
                    local ok = l[4](c)
                    T(-0.93, y, l[1], "W"); T(-0.22, y, ok and SIGN.ok or SIGN.no, ok and "G" or "R", "c")
                    if ok then T(0.47, y, l[2], "C", "r"); T(0.93, y, l[3], "C", "r") end
                    y = y - 0.118
                end
            end
        elseif view == "ACTV" then
            local rows = 19
            scroll = clamp(scroll, 0, max(0, #DBA - rows))
            for k = 1, rows do
                local d = DBA[k + scroll]
                if d and d[1] then
                    local y = 1.13 - (k - 1) * 0.113
                    if on and k == 1 then F(-0.93, y, d[1], true) else T(-0.93, y, d[1], "W") end
                    T(0.88, y, d[2], d[2] == "NOT INSTALLED" and "L" or "C", "r")
                end
            end
            UI.num("MFD_SBP", scroll / max(1, #DBA - rows))
        else
            for i, n in ipairs({ { "Aviation", acyc }, { "Basemap Land", "4.03" }, { "Obstacle", ocyc }, { "Terrain", "4.01" }, { "Taxiways", acyc }, { "Apt Directory", acyc } }) do
                local y = 1.0 - (i - 1) * 0.118
                T(-0.93, y, n[1], "W"); T(0.16, y, n[2], "C", "c"); T(0.50, y, "SD", "C", "c"); T(0.93, y, "ACTIVE", "G", "r")
            end
            T(0, -0.10, sync_msg, "W", "c"); T(0, -0.24, "One display installed: nothing to synchronize.", "L", "c")
        end
    end,
    push = function() on = not on end,
    knob = function(s) if not on then return false end scroll = max(0, scroll + s); return true end,
    rng = function(s) scroll = max(0, scroll + s) end,
    clr = function() on = false end,
    keys = function() return { { "DB ACTV", view == "ACTV" }, { "DB SYNC", view == "SYNC" }, { "LRU", view == "LRU" }, "" } end,
    key = function(i) view = ({ "ACTV", "SYNC", "LRU" })[i] or view; scroll = 0; on = false end,
}

-- ================================================================== FPL: Active Flight Plan
local COLX, COLW = { -0.16, 0.36, 0.92 }, 6
local KINDS = { "DIS", "DTK", "ESA", "ETA", "ETE", "CUM" }
local cols = { "DTK", "DIS", "ETA" }
local edit                                                    -- nil, or number of the column being chosen
local top, sel = 0, 1                                         -- first line shown, line with the cursor; after the last waypoint: source and altitude of the minimums
local dig, val                                                -- digit of the altitude being set
local ROWS = 14
local esa = {}
-- en route safe altitude of a leg: highest ground within 4 NM of it, 1000 ft above (2000 ft over ground above 5000 ft); worked out a little at a time
local ej
local function esa_step()
    if not ej or not Terrain then return end
    for _ = 1, 10 do
        local f, o = floor(ej.i / 5) / 40, (ej.i % 5 - 2) * 2
        if f > 1 then
            local ft = ej.h / FT
            esa[ej.key] = ceil((ft + (ft > 5000 and 2000 or 1000)) / 100) * 100
            ej = nil
            return
        end
        ej.i = ej.i + 1
        local ok, h = pcall(Terrain.GetHeight, ej.x1 + ej.dx * f + ej.nx * o * NM, ej.z1 + ej.dz * f + ej.nz * o * NM)
        if ok and tonumber(h) then ej.h = max(ej.h, h) end
    end
end
PG.esa_step = esa_step
local function leg_esa(l)
    local a, b = l.pts[1], l.pts[#l.pts]
    if not a or #l.pts < 2 or l.hold then return nil end
    local key = floor(a[1] / 200) .. ":" .. floor(a[2] / 200) .. ":" .. floor(b[1] / 200) .. ":" .. floor(b[2] / 200)
    if esa[key] then return esa[key] end
    if not ej then
        local dx, dz = b[1] - a[1], b[2] - a[2]
        local n = max(1, sqrt(dx * dx + dz * dz))
        ej = { key = key, i = 0, h = 0, x1 = a[1], z1 = a[2], dx = dx, dz = dz, nx = -dz / n, nz = dx / n }
    end
end
local function hhmm(sec) local q = sec % 86400; return q end
local function eta_txt(s)                                     -- s seconds from now
    if not s then return "__:__" .. sc(SET.time_fmt == "UTC" and "UTC" or "LCL") end
    local q = floor((clock_secs() + s) % 86400)
    local h, m = floor(q / 3600), floor(q / 60) % 60
    if SET.time_fmt == "LOCAL 12HR" then local ap = h < 12 and "AM" or "PM"; h = (h - 1) % 12 + 1; return fmt("%d:%02d", h, m) .. sc(ap) end
    return fmt("%02d:%02d", h, m) .. sc(SET.time_fmt == "UTC" and "UTC" or "LCL")
end
local function plan()                                          -- lines of the plan: waypoint and values
    local t, cum = {}, 0
    local dct = MAP.legs[0]
    if dct then return { dct }, true end
    for i = 1, MAP.n or 0 do t[i] = MAP.legs[i] end
    return t
end
local function cell(kind, l, i, act, cum, gs)
    if kind == "DTK" then return l.crs and fmt_ang(nav_ang(l.crs)) or "" end
    if kind == "DIS" then local d = (l.len or 0) / NM; return (i > 1 or act == i) and fmt_dis(d, d < 99.95) or "" end
    if kind == "ESA" then local e = leg_esa(l); return e and fmt_alt(e) or ((i > 1) and "_____" .. sc("FT") or "") end
    if i < act then return "" end
    if kind == "CUM" then return cum and fmt_dis(cum, cum < 99.95) or "" end
    if kind == "ETE" then return MAP.ete(cum or 0, gs) end
    return eta_txt(cum and gs > 5 and cum / gs * 3600 or nil)
end
local function count() local t = plan(); return #t end
PG.FPL = {
    title = "ACTIVE FLIGHT PLAN",
    draw = function(c)
        for k = 1, 3 do
            if edit == k then UI.B(COLX[k] - 3 * ADV, COLX[k], 1.145, "C"); T(COLX[k], 1.145, cols[k], "K", "r") else T(COLX[k], 1.145, cols[k], "W", "r") end
        end
        local t, dct = plan()
        local act = dct and 1 or (MAP.act or 0)
        local n = #t
        if on and sel <= n then if sel > top + ROWS then top = sel - ROWS elseif sel <= top then top = sel - 1 end
        elseif not on and act > 0 then top = clamp(act - 5, 0, max(0, n - ROWS)) end
        top = clamp(top, 0, max(0, n - ROWS))
        local cum, sum = nil, {}
        for i = 1, n do if act > 0 and i >= act then cum = (cum or 0) + (t[i].len or 0) / NM; sum[i] = cum end end
        if n == 0 then T(-0.80, 1.01, "NO FPL", "C") end
        for k = 1, ROWS do
            local i = k + top
            local l = t[i]
            if l then
                local y = 1.01 - (k - 1) * 0.105
                local col = l.miss and i ~= act and "L" or "C"
                F(-0.80, y, l.name .. (l.hold and " HOLD" or ""), on and sel == i, nil, col)
                for q = 1, 3 do T(COLX[q], y, cell(cols[q], l, i, act, sum[i], c.gs), col, "r") end
            end
        end
        -- magenta bracket from the waypoint left behind to the one flown to
        local ka = act - top
        UI.num("MFD_ACTV", (act > 0 and ka >= 1 and ka <= ROWS) and ((act > 1 and ka >= 2) and 1 or 2) or 0)
        if ka >= 1 then UI.num("MFD_ACTY", 1.01 - (ka - 1) * 0.105) end
        -- minimums
        local src = MINS and "BARO" or "OFF"
        local s1, s2 = on and sel == n + 1, on and sel == n + 2
        T(-0.62, -0.60, SIGN.left, MINS and "G" or "D"); F(-0.41, -0.60, src, s1, "c"); T(-0.26, -0.60, SIGN.right, MINS and "D" or "G")
        if s2 and dig then local v = fmt("%04d", max(0, val)); T(0.48 + 4 * ADV, -0.60, sc("FT"), "C"); UI.E(0.48, -0.60, v, dig)
        else F(0.48, -0.60, (MINS and fmt("%04d", max(0, MINS)) or "____") .. sc("FT"), s2) end
        -- the leg being flown
        local l = t[act]
        if l and act > 0 then
            local from = (not dct and t[act - 1]) and t[act - 1].name or nil
            T(-0.93, -0.87, from and fmt("Course %s from %s to %s", fmt_ang(nav_ang(l.crs or 0)), from, l.name) or fmt("Course %s direct to %s", fmt_ang(nav_ang(l.crs or 0)), l.name), "C")
            local e, best = leg_esa(l), nil
            for i = max(2, dct and 1 or 2), n do local q = leg_esa(t[i]); if q then best = max(best or 0, q) end end
            T(-0.36, -0.98, e and fmt_alt(e) or "_____" .. sc("FT"), "C"); T(0.62, -0.98, best and fmt_alt(best) or "_____" .. sc("FT"), "C")
        end
        if edit then PG.list(COLX[edit] - 0.30, 1.065, KINDS, index(KINDS, cols[edit])) end
    end,
    push = function() if edit then edit = nil else on = not on; dig = nil; sel = max(1, MAP.legs[0] and 1 or (MAP.act or 1)) end end,
    knob = function(s, big)
        if edit then
            if big then edit = clamp(edit + s, 1, 3) else cols[edit] = KINDS[clamp(index(KINDS, cols[edit]) + s, 1, #KINDS)] end
            return true
        end
        if not on then return false end
        local n = count()
        if dig then
            if big then dig = clamp(dig + s, 1, 4)
            else
                local p = 10 ^ (4 - dig)
                local d = floor(val / p) % 10
                val = val + ((d + s) % 10 - d) * p
            end
            return true
        end
        if not big and sel == n + 1 then if MINS then MINS = nil else MINS = clamp(floor(pget("DA20_ALT_FT") / 100) * 100 - 500, 0, 9900) end
        elseif not big and sel == n + 2 then dig, val = 2, MINS or 0
        else sel = clamp(sel + s, n == 0 and n + 1 or 1, n + 2) end
        return true
    end,
    ent = function()
        if edit then edit = edit < 3 and edit + 1 or nil return end
        if not on then return end
        local n = count()
        if dig then MINS = clamp(val, 0, 9999); dig = nil; on = false
        elseif sel <= n then PG.info(MAP.waypoint(plan()[sel]))
        elseif sel == n + 1 then sel = n + 2 else dig, val = 2, MINS or 0 end
    end,
    clr = function()
        if edit then edit = nil elseif dig then dig = nil elseif on and sel == count() + 2 then MINS = nil else on = false end
    end,
    menu = function() return { { "Change Fields", function() edit = 1; on = false end }, { "Restore Defaults", function() cols = { "DTK", "DIS", "ETA" } end } } end,
    keys = function() local ok = on and sel <= count() and not dig; return { { "INFO", false, not ok }, "", "", "" } end,
    key = function(i) if i == 1 and on and sel <= count() then PG.info(MAP.waypoint(plan()[sel])) end end,
}

-- ================================================================== FPL: Waypoint Information
local wpt                                                      -- the waypoint shown
local wv = "WPT"                                               -- WPT (map), RWY, DIR
local fld, typ, list                                           -- field with the cursor (1 ident 2 facility 3 city); typing { s, p }; list { cat, i }
local recent = {}
local rwy_i, frq_i, dir_i = 1, 0, 0
local SETS = "AVNI"
local WHAT = { "name", "long", "city" }
local CAT = { "FPL", "NRST", "RECENT" }
function PG.wpt() return wpt end
local function show(w)
    if not w then return end
    wpt = w
    if w.k ~= "U" and w.city == nil then pcall(DB.place, w) end
    rwy_i, frq_i, dir_i = 1, 0, 0
    if w.k ~= "A" and wv ~= "WPT" then wv = "WPT" end
    for i = #recent, 1, -1 do if recent[i] == w then table.remove(recent, i) end end
    table.insert(recent, 1, w)
    while #recent > 20 do table.remove(recent) end
end
PG.show_wpt = show
local function clean(s) return s or "" end
local function candidates()
    local t = {}
    if list.cat == 1 then for i = 1, MAP.n or 0 do local l = MAP.legs[i]; if l and not l.noname then local w = MAP.waypoint(l); if t[#t] ~= w then t[#t + 1] = w end end end
    elseif list.cat == 2 then for _, w in ipairs(DB.near.A) do t[#t + 1] = w end
    else t = recent end
    return t
end
local LETTERS = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-/"
local function spell(s)                                        -- small knob: the next letter that leads to a name of the database
    local what = WHAT[fld]
    if not typ then
        local cur_ = wpt and clean(wpt[what]) or ""
        typ = { s = cur_, p = 1 }
        if s < 0 then return end
    end
    local pre = sub(typ.s, 1, typ.p - 1)
    local L_ = DB.letters(SETS, what, pre, typ.p)
    if #L_ == 0 then return end
    local ch = sub(typ.s, typ.p, typ.p)
    local k = 0
    for i, q in ipairs(L_) do if q == ch then k = i end end
    k = (k - 1 + s) % #L_ + 1
    typ.s = DB.first(SETS, what, pre .. L_[k]) or pre .. L_[k]
end
local function top_box()
    if wpt then
        for i, y in ipairs({ 1.13, 1.015, 0.90 }) do
            local s = clean(wpt[WHAT[i]])
            if on and fld == i and typ then UI.E(-0.93, y, sub(typ.s .. "__________", 1, max(#typ.s, i == 1 and 5 or 16)), typ.p)
            else F(-0.93, y, s ~= "" and s or "_____", on and fld == i and not list) end
        end
        if wpt.k == "A" then T(0.93, 1.13, wpt.kind == "Military" and "MILITARY" or "PUBLIC", "C", "r") end
        UI.str("MFD_WSY", wpt.k == "A" and MAP.apt_sym(wpt) or (wpt.k == "V" and MAP.vor_sym(wpt) or (wpt.k == "N" and "N" or (wpt.k == "I" and "I" or "U"))))
    else T(-0.93, 1.13, "_____", "C"); UI.str("MFD_WSY", " ") end
end
local function frequencies(w)
    local t = {}
    for i, f in ipairs(w.freqs or {}) do t[#t + 1] = { "TOWER", fmt("%.3f", f) } end
    for _, b in ipairs(DB.beacons) do
        if GNS_APR.is_loc(b) and DB.dist(b.x, b.z, w.x, w.z) < 7000 then
            local crs = GNS_APR.loc_course(b, DB.apt)
            local best, bd = "", 60
            for _, r in ipairs(w.rw or {}) do for e = 1, 2 do local d = abs(wrap180(DB.brg(r["x" .. e], r["z" .. e], r["x" .. 3 - e], r["z" .. 3 - e]) - crs)); if d < bd then best, bd = tostring(r["n" .. e]), d end end end
            t[#t + 1] = { "ILS " .. best, fmt("%.2f", b.freq) }
        end
    end
    for _, v in ipairs(DB.vor) do if DB.dist(v.x, v.z, w.x, w.z) < 9000 then t[#t + 1] = { "VOR " .. v.name, fmt("%.2f", v.freq) } end end
    for _, v in ipairs(DB.ndb) do if DB.dist(v.x, v.z, w.x, w.z) < 9000 and #t < 14 then t[#t + 1] = { "NDB " .. v.name, fmt("%.0f", v.freq * 1000) } end end
    return t
end
local function elevation(w)
    if w.el == nil and Terrain then local ok, h = pcall(Terrain.GetHeight, w.x, w.z); w.el = ok and tonumber(h) and h / FT or false end
    return w.el or nil
end
local SURF = { hard = "HARD SURFACE", soft = "SOFT SURFACE", turf = "TURF", gravel = "GRAVEL", dirt = "DIRT" }
local function directory(w)
    local t = {}
    local function put(a, b) t[#t + 1] = { a, b } end
    put("Facility Use:", wpt.kind == "Military" and "military" or "public")
    put("Region:", w.reg and w.reg ~= "" and w.reg or "unknown")
    local off = floor(UTC_OFFSET_H * 60 + 0.5)
    put("Time Zone:", fmt("UTC%s%d%s", off < 0 and "-" or "+", floor(abs(off) / 60), off % 60 ~= 0 and fmt(":%02d", abs(off) % 60) or ""))
    local el = elevation(w)
    put("Elevation:", el and fmt_alt(el) or "unknown")
    put("Mag Var:", fmt("%d%s %s", floor(abs(pget("DA20_MAGVAR")) + 0.5), DEG, pget("DA20_MAGVAR") >= 0 and "East" or "West"))
    put("Max Runway:", w.rwys and w.rwys[1] and fmt("%d ft", floor(w.rwys[1].len / FT + 0.5)) or "unknown")
    t[#t + 1] = {}
    put("Runways:", "")
    for _, r in ipairs(w.rwys or {}) do put("", fmt("%s   %d x %d ft%s", r.name, floor(r.len / FT + 0.5), floor((r.wid or 45) / FT + 0.5), r.lit and ", lighted" or "")) end
    t[#t + 1] = {}
    put("Frequencies:", "")
    for _, f in ipairs(frequencies(w)) do put("", fmt("%-14s %s", f[1], f[2])) end
    t[#t + 1] = {}
    local a = DB.airspace_at(w.x, w.z)
    if a then put("Airspace:", fmt("%s, class %s, up to %s", a.name, a.cls, fmt_alt(a.hi))) end
    put("Pattern Altitude:", el and fmt_alt(ceil((el + 1000) / 100) * 100) .. " (light aircraft)" or "unknown")
    return t
end
PG.WPT = {
    title = "WAYPOINT INFORMATION",
    pg = function() return wv end,
    map = function() return wv == "WPT" and wpt or nil end,
    draw = function(c)
        if not wpt then show(DB.near.A[1]) end
        top_box()
        local w = wpt
        if not w then return end
        if wv == "WPT" then
            local d = DB.dist(c.x, c.z, w.x, w.z) / NM
            T(-0.70, 0.583, c.gps_pos and fmt_ang(nav_ang(DB.brg(c.x, c.z, w.x, w.z))) or "___" .. DEG, "C"); T(-0.70, 0.461, c.gps_pos and fmt_dis(d, d < 100) or "_____" .. sc("NM"), "C")
            local el = (w.k == "A") and elevation(w)
            T(-0.70, 0.339, el and fmt_alt(el) or "_____" .. sc("FT"), "C")
            if w.freq then T(0.20, 0.583, fmt(w.k == "N" and "%.0f" or "%.2f", w.k == "N" and w.freq * 1000 or w.freq), "C", "r") end
            T(0.93, 0.583, w.reg and w.reg ~= "" and w.reg or "", "C", "r")
            local la, lo = GEO.ll(w.x, w.z)
            if la then local a, b = MAP.lat_lon(la, lo); T(0.93, 0.461, a, "C", "r"); T(0.93, 0.372, b, "C", "r") end
        elseif wv == "RWY" then
            local r = w.rwys and w.rwys[clamp(rwy_i, 1, max(1, #w.rwys))]
            if r then
                T(-0.92, 0.575, SIGN.left, rwy_i > 1 and "G" or "D"); local x, q = F(-0.86, 0.575, r.name, on and fld == 1); T(x + q + 0.03, 0.575, SIGN.right, rwy_i < #w.rwys and "G" or "D")
                T(-0.86, 0.455, fmt("%d", floor(r.len / FT + 0.5)) .. sc("FT") .. "  x  " .. fmt("%d", floor((r.wid or 45) / FT + 0.5)) .. sc("FT"), "C")
                T(-0.86, 0.335, SURF[r.surf or "hard"] or "HARD SURFACE", "C"); T(-0.86, 0.215, r.lit == false and "NO LIGHTING" or "LIGHTING", "C")
            else T(-0.86, 0.575, "NO RUNWAY DATA", "L") end
            local f = frequencies(w)
            frq_i = clamp(frq_i, 0, max(0, #f - 8))
            for k = 1, 8 do local q = f[k + frq_i]; if q then local y = -0.155 - (k - 1) * 0.112; if on and fld == 2 and k == 1 then F(-0.93, y, q[1], true) else T(-0.93, y, q[1], "C") end T(0.86, y, q[2], "C", "r") end end
            UI.num("MFD_SBP", frq_i / max(1, #f - 8)); UI.num("MFD_SBV", #f > 8 and 1 or 0)
        else
            local t = directory(w)
            dir_i = clamp(dir_i, 0, max(0, #t - 15))
            for k = 1, 15 do
                local q = t[k + dir_i]
                if q and q[1] then local y = 0.585 - (k - 1) * 0.108; local x, wd = -0.93, 0; if q[1] ~= "" then x, wd = T(-0.93, y, q[1], "W") else x = -0.89 end T(q[1] ~= "" and x + wd + ADV or x, y, q[2], "C") end
            end
            UI.num("MFD_SBP", dir_i / max(1, #t - 15)); UI.num("MFD_SBV", #t > 15 and 1 or 0)
        end
        if list then
            local t = candidates()
            local n = {}
            for i, q in ipairs(t) do n[i] = q.name end
            PG.list(-0.94, 1.18, n, list.i, CAT[list.cat], list.cat > 1, list.cat < 3)
        end
    end,
    push = function() if list then list = nil elseif typ then typ = nil; on = false else on = not on; fld = 1 end end,
    knob = function(s, big)
        if not on then return false end
        if wv == "DIR" then dir_i = max(0, dir_i + s) return true end
        if wv == "RWY" then
            if big then fld = clamp(fld + s, 1, 2) elseif fld == 1 then rwy_i = clamp(rwy_i + s, 1, max(1, #(wpt.rwys or {}))) else frq_i = max(0, frq_i + s) end
            return true
        end
        if list then
            if big then list.i = clamp(list.i + s, 1, max(1, #candidates())) else list.cat = clamp(list.cat + s, 1, 3); list.i = 1 end
        elseif typ then
            if big then typ.p = clamp(typ.p + s, 1, max(1, min(#typ.s + (fld == 1 and 0 or 0), 16))) else spell(s) end
        elseif big then fld = clamp(fld + s, 1, 3)
        elseif s < 0 and fld == 1 then list = { cat = (MAP.n or 0) > 0 and 1 or 2, i = 1 }
        else spell(s) end
        return true
    end,
    ent = function()
        if list then show(candidates()[list.i]); list = nil; on = false
        elseif typ then local f = DB.find(SETS, typ.s, WHAT[fld]); if f[1] then show(f[1]) end typ = nil; on = false end
    end,
    clr = function() if list then list = nil elseif typ then typ = nil else on = false end end,
    rng = function(s) if wv == "WPT" then MAP.wpt_rng = clamp(MAP.wpt_rng + s, 1, #MAP.RANGE) elseif wv == "DIR" then dir_i = max(0, dir_i + s) else frq_i = max(0, frq_i + s) end end,
    keys = function()
        local apt = wpt and wpt.k == "A"
        return { { "INFO/MAP", wv == "WPT" }, { "RWY/FREQ", wv == "RWY", not apt }, { "APT DIR", wv == "DIR", not apt }, "" }
    end,
    key = function(i)
        local apt = wpt and wpt.k == "A"
        if i == 1 then wv = "WPT" elseif i == 2 and apt then wv = "RWY" elseif i == 3 and apt then wv = "DIR" end
        on, typ, list, fld = false, nil, nil, 1
    end,
}
function PG.reset() on, typ, list, edit, dig, cur, fld = false, nil, nil, nil, nil, 1, 1 end

-- ================================================================== a list of choices under a field, in the window layer. names, chosen one, heading with arrows
function PG.list(x, y, names, i, head, more_l, more_r)
    local n = clamp(#names, 1, head and 6 or 10)
    local first = clamp(i - floor(n / 2), 1, max(1, #names - n + 1))
    UI.num("MFD_PLN", head and 20 + n or n); UI.num("MFD_PLX", x); UI.num("MFD_PLY", y)
    UI.layer(2)
    local yy = y - 0.075
    if head then
        T(x + 0.030, yy, SIGN.left, more_l and "G" or "D"); T(x + 0.390, yy, SIGN.right, more_r and "G" or "D", "r")
        F(x + 0.21, yy, head, true, "c")
        yy = yy - 0.115
    end
    for k = 0, n - 1 do
        local s = names[first + k]
        if s then if first + k == i then UI.B(x + 0.035, x + 0.36, yy, "C"); T(x + 0.045, yy, s, "K") else T(x + 0.045, yy, s, "C") end end
        yy = yy - 0.095
    end
    UI.layer(1)
    PG.listed = true
end
