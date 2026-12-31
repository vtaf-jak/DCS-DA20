-- GNS 430W, after the GNS 430W Pilot's Guide 190-00356-00: COM and VLOC radios, GPS navigator, pages and keys.
--   COM / VLOC: flip-flop keys (COM held 2 s: 121.500), large / small knob tune the standby (push: COM <-> VLOC, held 2 s: COM presets),
--               volume knobs (push COM: squelch off, push VLOC: Morse identification)
--   GPS knobs: large = page group or cursor, small = page or data, push = cursor; Direct-to, MENU, CLR (held 2 s: Default NAV page), ENT, RNG, CDI, OBS, MSG, FPL, PROC
-- The work is done in Systems/GNS:
--   draw.lua texts, symbols and bars on the screen         ui.lua   cursor, windows, typing, keys          pages.lua, pages2.lua, auxpages.lua the pages
--   geo.lua  coordinates, picture of the map               map.lua  map, terrain, alerts, traffic          db.lua airfields, beacons, intersections, user waypoints, memory
--   legs.lua the plan for the map of the G500
--   nav.lua  legs, guidance, sequencing, messages, VNAV    proc.lua approaches, departures, arrivals worked out from the theatre
-- COM is a real DCS radio (Systems/dcs_radio, efm/src/radio_link.cpp): ATC answers on the active frequency.
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")

local dev = da20_link_dev(GetSelf())
local DT = 0.1
make_default_activity(DT)
local sensor = get_base_data()
dofile(LockOn_Options.script_path .. "Systems/gns_approach.lua")
APR = GNS_APR
Terrain = nil
do
    local ok, t = pcall(require, "terrain")
    if ok and type(t) == "table" and t.GetHeight then Terrain = t end
end
local NM, FT = 1852.0, 0.3048
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
-- state every module sees: position, track and heading (true), clock, radios
G = { x = 0, y = 0, z = 0, gs = 0, trk = 0, hdg = 0, vs = 0, dec = 0, alt_ft = 0, t = 0, tod = 0, pos = false, acq = 0, wow = true, sel_crs = 0, cdi_vloc = false, fob = 0, zone = 0, dfac = 1,
      com_act = 124.000, com_sby = 121.500, nav_act = 110.50, nav_sby = 113.30, tune_nav = false, tune_t = 0, bl_auto_lvl = 100 }
local G = G
do
    local ok, name = pcall(get_terrain_related_data, "name")
    local s = string.lower(ok and type(name) == "string" and name or "")
    G.zone = ({ caucasus = 4, persiangulf = 4, syria = 3, nevada = -7, normandy = 1, thechannel = 1, marianaislands = 10, falklands = -3, sinaimap = 2, kola = 3, afghanistan = 4.5, iraq = 3, germanycw = 1 })[string.gsub(s, "%s", "")] or 0
end
RAS_USER = nil                                          -- the page whose picture is in the raster
for _, f in ipairs({ "draw", "geo", "db", "nav", "legs", "proc", "map", "ui", "pages", "pages2", "auxpages" }) do dofile(LockOn_Options.script_path .. "Systems/GNS/" .. f .. ".lua") end

-- ------------------------------------------------------------------ how numbers are written: units chosen on the Units / Mag Var page
local DU = { { 1, "{nm}", "{kt}", 1 }, { 1.150779, "{mi}", "{mh}", 1.150779 }, { 1.852, "{km}", "{kh}", 1.852 } }
function G.units() G.du = DU[SET.dist] or DU[1]; G.dfac = G.du[1] end
G.du = DU[1]
function G.brg_txt(c)
    local v = SET.hdg == 2 and c or c - (SET.hdg == 3 and SET.uvar or G.dec)
    v = floor(v % 360 + 0.5) % 360
    return string.format("%03d", v == 0 and 360 or v) .. (SET.hdg == 2 and "{dt}" or "{dm}")
end
function G.brg1_txt(c) return string.format("%05.1f", (SET.hdg == 2 and c or c - (SET.hdg == 3 and SET.uvar or G.dec)) % 360) .. (SET.hdg == 2 and "{dt}" or "{dm}") end
function G.dis_txt(m, fine)
    local u = G.du
    if not m then return (fine and "_.__" or "__._") .. u[2] end
    local v = m / NM * u[1]
    return (fine and v < 9.995 and string.format("%.2f", v) or (v < 99.95 and string.format("%.1f", v) or string.format("%d", floor(v + 0.5)))) .. u[2]
end
function G.spd_txt(v) local u = G.du; return v and string.format("%d", floor(v / 0.514444 * u[4] + 0.5)) .. u[3] or "___" .. u[3] end
function G.alt_txt(ft) if SET.alt == 2 then return string.format("%d{mt}", floor(ft * FT + 0.5)) end return string.format("%d{ft}", floor(ft + 0.5)) end
function G.len_txt(m) return SET.alt == 2 and string.format("%d{mt}", floor((m or 0) + 0.5)) or string.format("%d{ft}", floor((m or 0) / FT + 0.5)) end
function G.ete_txt(s, now)
    if not s or s > 99 * 3600 or (s < 0 and not now) then return "__:__" end
    s = max(0, s)
    if s >= 3600 then return string.format("%02d:%02d", floor(s / 3600), floor(s / 60) % 60) end
    return string.format("%02d:%02d", floor(s / 60), floor(s) % 60)
end
function G.hm_txt(s) if not s then return "__:__" end s = min(max(0, s), 99 * 3600 + 3540); return string.format("%02d:%02d", floor(s / 3600), floor(s / 60 + 0.001) % 60) end
-- clock: s is DCS's local time in seconds; shown as chosen on the Date / Time page
local function shown_time(s) return SET.tfmt == 3 and s - G.zone * 3600 or s + ((SET.toff or G.zone) - G.zone) * 3600 end
function G.clock_txt(s, secs, plain)
    if not s then return "__:__" end
    local q = floor(shown_time(s)) % 86400
    local h, m = floor(q / 3600), floor(q / 60) % 60
    local ap = ""
    if SET.tfmt == 1 and not plain then ap = h >= 12 and "PM" or "AM"; h = (h - 1) % 12 + 1 end
    if secs then return string.format("%02d:%02d:%02d%s", h, m, q % 60, ap) end
    return string.format("%02d:%02d%s", h, m, ap)
end
function G.from_clock(q) local now = shown_time(G.tod); return G.tod + (q - now % 86400) end
local MDAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local MNAME = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" }
local function date(s)
    local d = LockOn_Options.date
    local y, m, dd = 2026, 6, 21
    if type(d) == "table" and d.month and d.day then y, m, dd = d.year or y, d.month, d.day end
    dd = dd + floor(shown_time(s) / 86400)
    local function dim(k) return k == 2 and (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) and 29 or MDAYS[k] end
    while dd > dim(m) do dd = dd - dim(m); m = m + 1; if m > 12 then m = 1; y = y + 1 end end
    while dd < 1 do m = m - 1; if m < 1 then m = 12; y = y - 1 end dd = dd + dim(m) end
    return y, m, dd
end
function G.date_txt(s) local y, m, d = date(s); return string.format("%02d-%s-%02d", d, MNAME[m], y % 100) end
function G.yday(s) local _, m, d = date(s); for k = 1, m - 1 do d = d + MDAYS[k] end return d end
function G.fuel_txt(g)
    local f = ({ 1, 0.832674, 2.7216, 3.78541, 6.0 })[SET.fuel] or 1
    return string.format("%.1f%s", max(0, g) * f, ({ "{gl}", "{ig}", "{kg}", "{lt}", "{lb}" })[SET.fuel] or "{gl}")
end
function G.temp_txt(c) return SET.temp == 2 and string.format("%d{df}", floor(c * 1.8 + 32.5)) or string.format("%d{dc}", floor(c + 0.5)) end
function G.baro_txt(b) return SET.pres == 2 and string.format("%d{mb}", floor(b * 33.8639 + 0.5)) or string.format("%.2f{hg}", b) end
-- UTM zone and coordinates (for the UTM and MGRS position formats)
local function utm(la, lo)
    local z = floor((lo + 180) / 6) + 1
    local a, e2 = 6378137.0, 0.00669437999014
    local ep = e2 / (1 - e2)
    local p, l = math.rad(la), math.rad(lo - (z * 6 - 183))
    local n = a / math.sqrt(1 - e2 * math.sin(p) ^ 2)
    local t, c, q = math.tan(p) ^ 2, ep * math.cos(p) ^ 2, math.cos(p) * l
    local m = a * ((1 - e2 / 4 - 3 * e2 ^ 2 / 64 - 5 * e2 ^ 3 / 256) * p - (3 * e2 / 8 + 3 * e2 ^ 2 / 32 + 45 * e2 ^ 3 / 1024) * math.sin(2 * p) + (15 * e2 ^ 2 / 256 + 45 * e2 ^ 3 / 1024) * math.sin(4 * p) - 35 * e2 ^ 3 / 3072 * math.sin(6 * p))
    local e = 0.9996 * n * (q + (1 - t + c) * q ^ 3 / 6 + (5 - 18 * t + t * t + 72 * c - 58 * ep) * q ^ 5 / 120) + 500000
    local k = 0.9996 * (m + n * math.tan(p) * (q * q / 2 + (5 - t + 9 * c + 4 * c * c) * q ^ 4 / 24 + (61 - 58 * t + t * t + 600 * c - 330 * ep) * q ^ 6 / 720))
    if la < 0 then k = k + 10000000 end
    local band = string.sub("CDEFGHJKLMNPQRSTUVWX", clamp(floor((la + 80) / 8) + 1, 1, 20), clamp(floor((la + 80) / 8) + 1, 1, 20))
    return z, band, e, k
end
function G.ll_txt(x, z, plain)
    local la, lo = GEO.ll(x, z)
    if not la then return "_ __~__.__'", "____~__.__'" end
    local f = plain and 1 or SET.posf
    if f >= 3 then
        local zn, bd, e, n = utm(la, lo)
        if f == 4 then return string.format("%02d%s %07d", zn, bd, floor(e)), string.format("%07d", floor(n)) end
        local c = string.sub(({ "STUVWXYZ", "ABCDEFGH", "JKLMNPQR" })[zn % 3 + 1], floor(e / 100000), floor(e / 100000))
        local k = floor(n / 100000) % 20 + (zn % 2 == 0 and 5 or 0)
        return string.format("%02d%s %s%s", zn, bd, c, string.sub("ABCDEFGHJKLMNPQRSTUV", k % 20 + 1, k % 20 + 1)), string.format("%05d %05d", floor(e) % 100000, floor(n) % 100000)
    end
    local function dm(v, p, n, w)
        local h = v >= 0 and p or n
        v = abs(v)
        if f == 2 then local s = floor(v * 3600 + 0.5); return string.format("%s%s%0" .. w .. "d~%02d'%02d\"", h, w == 2 and " " or "", floor(s / 3600), floor(s / 60) % 60, s % 60) end
        local m = floor(v * 6000 + 0.5)
        return string.format("%s%s%0" .. w .. "d~%02d.%02d'", h, w == 2 and " " or "", floor(m / 6000), floor(m / 100) % 60, m % 100)
    end
    return dm(la, "N", "S", 2), dm(lo, "E", "W", 3)
end

-- ------------------------------------------------------------------ radios
local volume, vloc_vol = 0.0, 0.8
local squelch, ident = true, true                       -- squelch works; Morse identification heard
local hold = {}                                         -- keys being held: time they went down
local preset                                            -- COM preset number while they are being chosen
local tune_seq, last_cdi_req, last_dct_seq = nil, 0, 0
local com_was = true
function com_power(pwr)                                 -- the transceiver has its own breaker (COM 1); a message when it is lost
    local ok = pwr and cb_in("COM1")
    if pwr then MSGC("com", not ok and "COM has failed" or nil); com_was = ok end
    return ok
end
local function step_mhz(v, lo, hi, s) local m = floor(v + 1e-6); local k = v - m; m = m + s; if m > hi then m = lo elseif m < lo then m = hi end return m + k end
-- kHz knob. 8.33 kHz spacing shows channel names: 118.005, .010, .015 ... without those that are 25 kHz frequencies plus .02
local function step_khz(v, s, sp)
    local m = floor(v + 1e-6)
    local n = floor(1 / sp + 0.5)
    return m + (floor((v - m) / sp + 0.5) + s) % n * sp
end
local function step833(v, s)
    local m = floor(v + 1e-6)
    local k = floor((v - m) * 1000 + 0.5)
    repeat k = (k + 5 * s) % 1000 until k % 25 ~= 20
    return m + k / 1000
end
local cmds = { "gns_compwr", "gns_comflip", "gns_navflip", "gns_knob_out", "gns_knob_in", "gns_knob_push", "gns_cdi", "gns_direct",
               "gns_vlocvol", "gns_obs", "gns_msg", "gns_fpl", "gns_proc", "gns_rng_out", "gns_rng_in", "gns_menu", "gns_clr",
               "gns_ent", "gns_gps_out", "gns_gps_in", "gns_crsr", "gns_com_push", "gns_vloc_push", "gns_fpl_mirror" }
for _, c in ipairs(cmds) do if device_commands[c] then dev:listen_command(device_commands[c]) end end

-- ------------------------------------------------------------------ the mission's route is the active flight plan at the start
local function load_route()
    local ok, mr = pcall(get_mission_route)
    local t = {}
    if ok and type(mr) == "table" then
        for i, w in ipairs(mr) do
            if w.x and w.y then
                local n = DB.clean(w.name)
                local r = { name = n ~= "" and string.sub(n, 1, 6) or "WPT" .. (i - 1), x = w.x, z = w.y, k = "M", sym = "H", long = "MISSION WAYPOINT" }
                DB.msn[#DB.msn + 1] = r
                -- a point without a name of its own at an airfield is that airfield
                if n == "" then for _, a in ipairs(DB.apt) do if DB.dist(a.x, a.z, r.x, r.z) < 2500 then r = a break end end end
                t[#t + 1] = r
            end
        end
    end
    while #t > NAV.MAX do table.remove(t) end
    for i, w in ipairs(t) do NAV.wps[i] = NAV.wp(w) end
    NAV.rebuild()
    NAV.active = #NAV.legs >= 2 and 2 or #NAV.legs
    if #NAV.legs == 1 then NAV.from, NAV.direct = NAV.present(), true end
end
-- training missions: the traffic pattern in the flight plan is drawn for one runway direction; when DCS starts the aircraft at the other
-- end, the plan is turned about the middle of the runway, which gives the same pattern for that end
local function mirror_route()
    local best, cx, cz = 9000, nil, nil
    for _, a in ipairs(DB.apt) do
        for _, r in ipairs(a.rw or {}) do
            local mx, mz = (r.x1 + r.x2) / 2, (r.z1 + r.z2) / 2
            local d = DB.dist(mx, mz, G.x, G.z)
            if d < best then best, cx, cz = d, mx, mz end
        end
    end
    if not cx then return end
    for _, w in ipairs(NAV.wps) do if w.k ~= "A" then w.x, w.z = 2 * cx - w.x, 2 * cz - w.z; w.src = { name = w.name, x = w.x, z = w.z, k = "M", sym = "H", long = "MISSION WAYPOINT" } end end
    NAV.rebuild()
    if #NAV.legs >= 2 then NAV.activate(2) end
end

local function sense()
    local x, y, z = sensor.getSelfCoordinates()
    local vx, vy, vz = sensor.getSelfVelocity()
    local mh, th = sensor.getMagneticHeading(), 2 * math.pi - sensor.getHeading()
    G.x, G.y, G.z = x, y, z
    G.gs = math.sqrt(vx * vx + vz * vz)
    G.dec = wrap180(math.deg(th - mh))
    G.hdg = wrap360(math.deg(th))
    G.trk = G.gs > 1 and wrap360(math.deg(math.atan2(vz, vx))) or G.hdg
    G.vs = (vy or 0) * 196.850394
    G.t = get_model_time and get_model_time() or 0
    G.tod = get_absolute_model_time and get_absolute_model_time() or 0
    G.wow = pget("DA20_WOW") > 0.5
    local ind = pget("DA20_ALT_FT")
    G.alt_ft = ind ~= 0 and ind or y / FT                 -- altitude from the air data computer
    G.sel_crs = pget("DA20_SEL_CRS")
end

local up_t, was_on, on_t = 0, false, 0
function post_initialize()
    volume = da20_is_hot() and 0.8 or 0.0
    dev:performClickableAction(device_commands.gns_compwr, volume, false)
    dev:performClickableAction(device_commands.gns_vlocvol, vloc_vol, false)
    pcall(sense)
    DB.start(APR, Terrain)
    STORE.loaded = function() SET.load(); DB.usr_load(); PLANS.load() end
    pcall(load_route)
    pset("DA20_CDI_SRC", 0)
    G.fob = da20_is_hot() and pget("DA20_FUEL_QTY_GAL") or 0
    BOOT.p = nil
    if da20_is_hot() then was_on, G.acq, on_t, G.pos, G.diff = true, 1, 1000, true, true; PG.go(1, 2)
    else BOOT.start() end
end

local function hold_key(name, on, long)                 -- true once when the key has been down for 2 s
    if on then hold[name] = { t = G.t, f = long } else hold[name] = nil end
end
local function direct_key()
    local d = PG.cur_def()
    local w = PG.cursor and PG.cur and PG.cur.w
    if PG.win then return end
    if PG.sp == "DCT" then PG.key_page("DCT") return end
    if d.direct then local l, i = d.direct(); if l then if PG.dct_leg == i and PG.dct_t and G.t - PG.dct_t < 4 then PG.dct_leg = nil; PG.activate_leg(i) return end PG.dct_leg, PG.dct_t = i, G.t; w = l; w.leg = l end end
    if not w and MAP.pan then local u = MAP.under(); w = u and u.k and u or { name = "+MAP", x = MAP.pan.x, z = MAP.pan.z, k = "U", sym = "I", city = "", reg = "" } end
    local p = PG.page()
    local k = ({ APT = "A", RWY = "A", FREQ = "A", INT = "I", NDB = "N", VOR = "V", USR = "U" })[p]
    if not w and k then w = PG.wpt[k] end
    if w then PG.direct_page(w)
    else
        PG.key_page("DCT", true)
        local l = NAV.leg()
        PG.DS.w, PG.DS.crs = l and l.t ~= "HM" and l.t ~= "HF" and l.t ~= "PT" and l or nil, nil
    end
end
function SetCommand(command, value)
    local dc = device_commands
    local on = value > 0.5
    if command == dc.gns_compwr then volume = value; return end
    if command == dc.gns_fpl_mirror then if on then mirror_route() end return end
    if command == dc.gns_vlocvol then vloc_vol = value; return end
    if pget("GNS_PWR") < 0.5 then return end          -- off: only the two volume knobs move
    PG.wake()
    -- COM / VLOC radios
    if command == dc.gns_com_push then if on then squelch = not squelch; da20_click() end return
    elseif command == dc.gns_vloc_push then if on then ident = not ident; da20_click() end return
    elseif command == dc.gns_comflip then
        if on then
            G.com_act, G.com_sby = G.com_sby, G.com_act; da20_click()
            local old = G.com_sby
            hold_key("com", true, function() G.com_act, G.com_sby = 121.500, old end)
        else hold_key("com", false) end
        return
    elseif command == dc.gns_navflip then if on then G.nav_act, G.nav_sby = G.nav_sby, G.nav_act; da20_click() end return
    elseif command == dc.gns_knob_push then
        if on then hold_key("knob", true, function() preset, G.tune_nav, G.tune_t = 1, false, G.t end)
        elseif hold.knob or preset then
            local long = not hold.knob
            hold_key("knob", false)
            if not long then if preset then preset = nil else G.tune_nav = not G.tune_nav end end
            G.tune_t = G.t
        end
        return
    elseif command == dc.gns_knob_out or command == dc.gns_knob_in then
        local s = value > 0 and 1 or -1
        G.tune_t = G.t
        if preset then
            if command == dc.gns_knob_in then preset = (preset - 1 + s) % 15 + 1; if SET.pre[preset] then G.com_sby = SET.pre[preset] end end
        elseif command == dc.gns_knob_out then
            if G.tune_nav then G.nav_sby = step_mhz(G.nav_sby, 108, 117, s) else G.com_sby = step_mhz(G.com_sby, 118, 136, s) end
        elseif G.tune_nav then G.nav_sby = step_khz(G.nav_sby, s, 0.05)
        elseif SET.com83 then G.com_sby = step833(G.com_sby, s) else G.com_sby = step_khz(G.com_sby, s, 0.025) end
        return
    end
    if BOOT.p == 1 then return end
    local alert = TER.show
    if command == dc.gns_clr then
        if on then
            da20_click()
            if alert then TER.ack = TER.alert; hold_key("clr", false) return end
            hold_key("clr", true, function() if not BOOT.p then PG.go(1, 1) end end)
        elseif hold.clr then hold_key("clr", false); if not BOOT.p then PG.clear() end end
        return
    elseif command == dc.gns_gps_in then PG.small(value > 0 and 1 or -1) return
    elseif command == dc.gns_gps_out then PG.large(value > 0 and 1 or -1) return end
    if not on then return end
    da20_click()
    if command == dc.gns_ent then
        if alert then TER.ack = TER.alert; PG.go(PG.find("TERR")) else PG.enter() end
        return
    end
    if BOOT.p then return end
    if command == dc.gns_crsr then PG.crsr()
    elseif command == dc.gns_menu then PG.menu_key()
    elseif command == dc.gns_cdi then G.cdi_vloc = not G.cdi_vloc
    elseif command == dc.gns_obs then NAV.obs_key()
    elseif command == dc.gns_msg then PG.win, PG.ent = nil, nil; PG.key_page("MSG")
    elseif command == dc.gns_fpl then PG.win, PG.ent = nil, nil; PG.key_page("FPL")
    elseif command == dc.gns_proc then PG.win, PG.ent = nil, nil; PG.key_page("PROC", true, NAV.apr and 1 or 3)
    elseif command == dc.gns_direct then PG.ent = nil; direct_key()
    elseif command == dc.gns_rng_in or command == dc.gns_rng_out then local d = PG.cur_def(); if d.rng and not PG.win then d.rng(command == dc.gns_rng_in and -1 or 1) end end
end

-- ------------------------------------------------------------------ what the G500, the audio panel and the flight model get
local PHASE = { ENR = 1, TERM = 2, LPV = 3, LNAV = 4, MAPR = 5, ["LNAV+V"] = 6, ["L/VNAV"] = 7, DPRT = 8, OCN = 9 }
local function publish_gps()
    local g, l, ok = NAV.g, NAV.leg(), NAV.valid
    pset("DA20_GPS_GS_KT", G.gs / 0.514444); pset("DA20_GPS_TRK", wrap360(G.trk - G.dec))
    pset("DA20_GPS_POS", G.pos and 1 or 0)          -- the G500 has no GPS receiver of its own: position, ground speed and track come from here
    pset("DA20_MAGVAR", G.dec)
    pset("DA20_GPS_VALID", ok and 1 or 0)
    pset("DA20_GPS_OBS", (ok and NAV.obs) and 1 or 0)
    local gp
    if ok then
        local f = NAV.dct and NAV.from or NAV.from_of(NAV.active)
        if l.crs and l.t ~= "TF" and not NAV.direct then local x, z = DB.at(l.x, l.z, l.crs + 180, max(5 * NM, abs(g.ahead or 0) < 5e5 and g.ahead or 0)); if l.t == "FA" or l.t == "FM" or l.t == "FD" then x, z = f.x, f.z end f = { x = x, z = z } end
        if NAV.obs then local x, z = DB.at(l.x, l.z, g.dtk + 180, 100 * NM); f = { x = x, z = z } end
        P("DA20_GPS_WPT"):set((l.t == "HF" or l.t == "HM" or l.t == "PT") and (l.src and l.src.name or l.name) or l.name or "WPT")
        pset("DA20_GPS_TOFR", g.tofr)
        pset("DA20_GPS_DIS_NM", g.dis / NM); pset("DA20_GPS_BRG", wrap360(g.brg - G.dec)); pset("DA20_GPS_DTK", wrap360(g.dtk - G.dec)); pset("DA20_GPS_XTK_NM", g.xtk / NM)
        pset("DA20_GPS_ETE_MIN", G.gs > 15 and (g.dis / G.gs / 60) or 0)
        pset("DA20_GPS_WPT_X", l.x); pset("DA20_GPS_WPT_Z", l.z); pset("DA20_GPS_FROM_X", f.x); pset("DA20_GPS_FROM_Z", f.z)
        if NAV.gp and NAV.apr then gp = APR.glidepath(NAV.apr, G.x, G.y, G.z) end
    end
    pset("DA20_GPS_SCALE_NM", NAV.scale)
    pset("DA20_GPS_PHASE", ok and PHASE[NAV.phase] or 0)
    pset("DA20_GPS_SUSP", ok and NAV.susp and 1 or 0)
    pset("DA20_GPS_APL", NAV.apr and NAV.apr.kind == "ILS" and 1 or 0)                -- the approach in the flight plan is flown by a localizer
    pset("DA20_GP_VALID", gp and 1 or 0); pset("DA20_GP_DEV", gp or 0)
end
-- the other displays hold nine waypoints: a part of the plan around the active one (holds and procedure turns are not points of their own)
local rt_key
local function publish_route()
    local key = (NAV.rev or 0) .. "/" .. NAV.active .. "/" .. (NAV.dct and 1 or 0) .. (G.pos and "p" or "")
    if key == rt_key then return end
    rt_key = key
    local t, act = {}, 0
    for i, l in ipairs(NAV.legs) do
        if l.t ~= "HF" and l.t ~= "HM" and l.t ~= "PT" and l.t ~= "FM" then t[#t + 1] = l; if i <= NAV.active or act == 0 and i > NAV.active then act = #t end end
    end
    local w0 = clamp(act - 3, 0, max(0, #t - 9))
    pset("DA20_GPS_ACTIVE_IDX", (NAV.dct or act == 0) and 0 or act - w0)        -- 0: flying direct to a point outside the plan
    pset("DA20_ROUTE_COUNT", G.pos and min(9, #t) or 0)
    for i = 1, 9 do
        local w = t[w0 + i]
        P("DA20_ROUTE_" .. i .. "_NAME"):set(w and w.name or "")
        pset("DA20_ROUTE_" .. i .. "_X", w and w.x or 0); pset("DA20_ROUTE_" .. i .. "_Z", w and w.z or 0)
    end
end
local function vloc(pwr)
    local x, y, z = G.x, G.y, G.z
    local b, bd = nil, 0
    if pwr then b, bd = DB.station(APR, G.nav_act, x, z) end
    pset("DA20_VLOC_VALID", b and 1 or 0)
    pset("DA20_NAV1_FREQ", pwr and G.nav_act or 0)
    local gs_ok, gs_dev = false, 0
    if b then
        pset("DA20_VLOC_RADIAL", wrap360(DB.brg(b.x, b.z, x, z) - G.dec)); pset("DA20_VLOC_DIST_NM", bd / NM); P("DA20_VLOC_ID"):set(b.callsign)
        local loc = APR.is_loc(b)
        pset("DA20_VLOC_IS_LOC", loc and 1 or 0)
        if loc then
            pset("DA20_LOC_COURSE", wrap360(APR.loc_course(b, DB.apt) - G.dec))
            local g = DB.glide_of(APR, b)
            if g then
                local hd = DB.dist(x, z, g.x, g.z)
                if hd < 10 * NM and hd > 50 and abs(wrap180(DB.brg(x, z, g.x, g.z) - APR.loc_course(b, DB.apt))) < 35 then gs_ok, gs_dev = true, (3.0 - math.deg(math.atan2(y - g.y, hd))) / 0.7 end
            end
        end
    end
    pset("DA20_GS_VALID", gs_ok and 1 or 0); pset("DA20_GS_DEV", gs_dev)
    D.str("DA20_NAV1_IDENT", (b and pwr) and b.callsign or "")
    pset("DA20_VLOC_VOL", (pwr and ident) and clamp(vloc_vol, 0, 1) or 0)
end

local function left_side(com_ok)                        -- radio windows and the three annunciator lines
    local flash = floor(G.t * 2) % 2 == 0
    local key = com_ok and pget("DA20_PTT_KEY") > 0.5 and pget("DA20_COM1_TX") > 0.5       -- microphone key held, audio panel on COM 1
    if key then G.key0 = G.key0 or G.t else G.key0 = nil end
    local stuck = key and G.t - G.key0 > 35              -- the transmitter gives up after 35 seconds
    MSGC("ptt", stuck and "COM push-to-talk key stuck" or nil)
    if key and not stuck then G.ptt_t = G.t end
    G.ptt = G.ptt_t ~= nil and G.t - G.ptt_t < 1
    pset("DA20_COM1_TXON", G.ptt and 1 or 0)
    D.str("GNS_COM_LBL", "COM" .. (com_ok and (G.ptt and "   " .. UNIT.tx or (squelch and "" or "   " .. UNIT.rx)) or "")); D.str("GNS_NAV_LBL", "VLOC" .. (ident and "  ID" or ""))
    D.str("GNS_COM_ACT", com_ok and string.format("%.3f", G.com_act) or "---.---"); D.str("GNS_COM_SBY", com_ok and string.format("%.3f", G.com_sby) or "---.---")
    D.str("GNS_NAV_ACT", string.format("%.2f", G.nav_act)); D.str("GNS_NAV_SBY", string.format("%.2f", G.nav_sby))
    D.num("GNS_TUNE_NAV", G.tune_nav and 1 or 0)
    local s, c = " ", 0
    if TER.alert then s, c = "TERRAIN", (TER.alert == "ADV" or flash) and 3 or 0
    elseif not Terrain then s, c = "TER FAIL", 3 elseif TER.inh then s, c = "TER INHB", 4 elseif not G.pos then s, c = "TER N/A", 4 end
    D.str("GNS_AN1", s); D.num("GNS_AN1_C", c)
    local ph = NAV.valid and NAV.phase or (G.pos and "ENR" or " ")
    D.str("GNS_AN2", ph); D.num("GNS_AN2_C", ph == " " and 0 or ((ph == "LPV" or ph == "LNAV" or ph == "LNAV+V" or ph == "L/VNAV") and 2 or 1))
    D.str("GNS_AN3", G.pos and " " or "INTEG"); D.num("GNS_AN3_C", G.pos and 0 or 3)
    D.str("GNS_ANN_OBS", NAV.obs and "OBS" or (NAV.susp and NAV.valid and "SUSP" or " "))
    D.num("GNS_ANN_MSG", MSGS.new() and (flash and 2 or 1) or (#MSGS.list > 0 and 1 or 0))
    local p = NAV.prompt
    D.num("GNS_PRM_V", p and PG.page() ~= "MSG" and 1 or 0)
    if p then D.str("GNS_PRM", (string.gsub(p, "{(%l%l)}", UNIT))) end
end
local function terrain_window()
    local s = ({ ADV = "TERRAIN ADVISORY", AHEAD = "TERRAIN AHEAD", LOW = "TOO LOW - TERRAIN" })[TER.alert]
    D.window(6, 3, "TERRAIN ALERT")
    if TER.alert == "ADV" or floor(G.t * 2) % 2 == 0 then D.wbar(1, 12, 166, "Y"); D.wtext(1, 89, s, "K", "c") else D.wtext(1, 89, s, "Y", "c") end
    D.wtext(2, 89, "ENT - TERRAIN PAGE", "W", "c"); D.wtext(3, 89, "CLR - PREVIOUS PAGE", "W", "c")
    D.window_end(true)
end
local function preset_window()
    D.window(3, 2, "COM PRESET", 60, 2)
    D.wtext(1, 52, string.format("%d", preset), "W", "c"); D.wtext(2, 52, SET.pre[preset] and string.format("%.3f", SET.pre[preset]) or "not set", "W", "c")
    D.window_end(true)
end
-- the self-test shows the same values on the G500's HSI
local function self_test()
    pset("DA20_GPS_VALID", 1); pset("DA20_GPS_TOFR", 1); pset("DA20_GPS_SCALE_NM", 1); pset("DA20_GPS_XTK_NM", 0.5); pset("DA20_GPS_DTK", 150); pset("DA20_GPS_DIS_NM", 0); pset("DA20_GPS_BRG", 135); pset("DA20_GPS_PHASE", 0)
    P("DA20_GPS_WPT"):set("TEST"); pset("DA20_GP_VALID", 1); pset("DA20_GP_DEV", 0.5)
end

local tick, night_t = 0, 0
function update()
    up_t = up_t + DT
    tick = tick + 1
    STORE.step()
    sense()
    local pwr = av_ok() and cb_in("COM_NAV") and volume > 0.03
    pset("GNS_PWR", pwr and 1 or 0)
    -- a hot start finds the unit running, the buses come up in the first moments
    if not pwr then
        if up_t > 5 and was_on then was_on = false; G.pos, G.acq, G.diff = false, 0, false; NAV.valid = false; PG.win, PG.ent, preset = nil, nil, nil; NAV.said, NAV.prompt = nil, nil end
    elseif not was_on then was_on = true; on_t = 0; G.acq = 0; BOOT.start(); hold = {} end
    -- satellites: about 40 s to a position, the corrections some time later
    if pwr and was_on then
        on_t = on_t + DT
        if not G.pos then G.acq = min(1, on_t / 42); if on_t >= 42 then G.pos = true end end
        G.diff = SET.sbas and G.pos and on_t > 75
        MSGC("sky", not G.pos and not BOOT.p and "Searching the sky" or nil)
        if BOOT.p or BOOT.wait then BOOT.step(DT) end
    end
    -- radios
    local com_ok = com_power(pwr)
    for k, h in pairs(hold) do if G.t - h.t >= 2.0 then hold[k] = nil; h.f(); da20_click(); PG.wake() end end
    if G.tune_nav and G.t - G.tune_t > 30 then G.tune_nav = false end          -- the tuning cursor goes back to COM
    if preset and G.t - G.tune_t > 15 then preset = nil end
    pset("DA20_COM1_MHZ", G.com_act); pset("DA20_COM1_VOL", clamp(volume, 0, 1) ^ 1.5); pset("DA20_COM1_PWR", com_ok and 1 or 0)
    pset("DA20_COM1_NOISE", (com_ok and not squelch) and clamp(volume, 0, 1) or 0)
    local ts = pget("DA20_COM_TUNE_SEQ")                                      -- easy communication: DCS picked the station itself, so show its frequency
    if tune_seq and ts ~= tune_seq and pget("DA20_COM_TUNE_COM") ~= 2 then G.com_act = pget("DA20_COM_TUNE_MHZ") end
    tune_seq = ts
    local q = pget("DA20_CDI_TOGGLE_SEQ")
    if q ~= last_cdi_req then last_cdi_req = q; G.cdi_vloc = not G.cdi_vloc end
    local seq = pget("DA20_DCT_REQ_SEQ")                                      -- Direct-to from the G500's nearest page
    if seq ~= last_dct_seq then
        last_dct_seq = seq
        local n = P("DA20_DCT_REQ_NAME"):get()
        if type(n) == "string" then n = string.gsub(n, "`$", "") end
        local w = { x = pget("DA20_DCT_REQ_X"), z = pget("DA20_DCT_REQ_Z"), name = type(n) == "string" and n or "DCT", k = "M", sym = "H" }
        for _, a in ipairs(DB.apt) do if DB.dist(a.x, a.z, w.x, w.z) < 500 then w = a break end end
        NAV.direct_to(w)
    end

    DB.refresh(G.x, G.z); DB.towns_step()
    if tick % 50 == 0 then local a = DB.near.A[1]; G.far = #DB.apt > 0 and not a end
    if pwr then
        TIMERS(DT); SCH_STEP(); NAV.update(); TER.alerts(); MAP.airspace_alarms()
        if #DB.near.A > 0 then PRC.step() end
    else NAV.valid = false end
    pset("DA20_CDI_SRC", G.cdi_vloc and 1 or 0)
    pset("DA20_GPS_MSG", pwr and not BOOT.p and (MSGS.new() and 1 or (not G.pos and 2 or 0)) or 0)      -- for the G500's HSI: 1 unread message, 2 no position
    publish_gps(); publish_route(); LEGS.publish(pwr); vloc(pwr)
    if pwr and BOOT.p == 7 then self_test() end
    if not pwr then return end

    -- ---------------- screen
    PG.traffic_in()
    local page = PG.page()
    TER.show = TER.alert and TER.ack ~= TER.alert and page ~= "TERR" and not BOOT.p
    if page == "MAP" and RAS_USER == "MAP" then MAP.step(not MAP.fields) elseif page == "MSET" and RAS_USER == "MSET" then MAP.step(false) elseif page == "TERR" and RAS_USER == "TERR" then TER.step() end
    night_t = night_t - DT
    if night_t <= 0 then
        night_t = 5
        local n = da20_night and da20_night() or 0
        G.bl_auto_lvl = floor(100 - 45 * n + 0.5)
    end
    D.num("GNS_DIM", clamp(floor((100 - (SET.bl_auto and G.bl_auto_lvl or SET.bl)) / 10 + 0.5), 0, 9))
    if not (PG.dirty or tick % 2 == 0) then return end
    PG.dirty = false
    PG.draw()
    if TER.show then terrain_window() elseif preset then preset_window() end
    left_side(com_ok)
end
pcall(dofile, LockOn_Options.script_path .. "Systems/daylight.lua")

da20_link_install("GNS430", DT)
need_to_be_closed = false
