-- G500 MFD (right half of the GDU 620), loaded by Systems/g500.lua (same device). After the G500 Pilot's Guide 190-00601-02 Rev. N
-- (software 7) with details of 190-01102-02 Rev. E; options this aircraft does not have (charts, weather, video, ADS-B) are left out.
--   MAP: Navigation Map 1, Navigation Map 2, Traffic Map, Terrain Proximity      AUX: System Setup, System Status      FPL: Active Flight Plan, Waypoint Information
-- The work is done in Systems/MFD:
--   draw.lua  texts, lines, marks       cells.lua  the map picture              view.lua   which piece of the ground is where
--   map.lua   what the maps show        pages.lua  the text pages               setup.lua  menus, alerts, Map Setup          taxi.lua  database, airport pictures
-- Large knob: page group (cursor on: moves the cursor), small knob: page (cursor on: changes the value), push: cursor / map pointer,
-- MENU: page menu, ENT: confirm, CLR: back (held: Navigation Map 1), RNG: map range.
Terrain = nil
do
    local ok, t = pcall(require, "terrain")
    if ok and type(t) == "table" and t.GetHeight then Terrain = t end
end
local sensor = get_base_data()
dofile(LockOn_Options.script_path .. "Systems/g500_traffic.lua")
dofile(LockOn_Options.script_path .. "Systems/gns_approach.lua")
for _, f in ipairs({ "taxi", "cells", "view", "map", "pages", "setup" }) do dofile(LockOn_Options.script_path .. "Systems/MFD/" .. f .. ".lua") end
local floor, abs, max, min, rad = math.floor, math.abs, math.max, math.min, math.rad
local L, NUM = MFDL, MFDL.PG

-- ------------------------------------------------------------------ pages
local GROUPS = {
    { "MAP", { "MAP1", "MAP2", "TERRAIN" } }, { "AUX", { "SETUP", "STATUS" } }, { "FPL", { "FPL", "WPT" } },
}
local NAME = { MAP1 = "NAVIGATION MAP 1", MAP2 = "NAVIGATION MAP 2", TRAFFIC = "TRAFFIC MAP", TERRAIN = "TERRAIN PROXIMITY", SETUP = "SYSTEM SETUP", STATUS = "SYSTEM STATUS",
               FPL = "ACTIVE FLIGHT PLAN", WPT = "WAYPOINT INFORMATION" }
local gi, pi_ = 1, 1
local page = "MAP1"
local started = false                                         -- start-up page acknowledged
local sub_ = nil                                              -- lower level of the soft keys: "MAP", "VIEW", "ALT"
local sub_t = 0
local pop, pop_gone = false, false                            -- traffic pop-up shown; closed with CLR until the advisory is over
local trf_i = 2                                               -- ranges of the traffic page
local TRNG = { { 2, 0.5 }, { 6, 2 }, { 12, 6 }, { 24, 12 }, { 40, 24 } }
MINS_SRC = "BARO"
local clock_, near_t, flash_t = 0, 0, 0
local soon = false                                            -- something was pressed: the pages are worked out in the next update

-- the traffic page comes in as soon as something sends traffic (g500_traffic.lua)
local function traffic_in()
    local t = GROUPS[1][2]
    if not TRF.have or t[3] == "TRAFFIC" then return end
    table.insert(t, 3, "TRAFFIC")
    if gi == 1 and pi_ >= 3 then pi_ = pi_ + 1 end
end
local function set_page(g, p)
    gi = (g - 1) % #GROUPS + 1
    pi_ = clamp(p, 1, #GROUPS[gi][2])
    page = GROUPS[gi][2][pi_]
    sub_ = nil
    WIN.close(); MSET.stop(); PG.reset(); MAP.pointer(false)
    MAP.key = nil
end
function PG.info(w) if w then PG.show_wpt(w); set_page(3, 2) end end
local function nav() return page == "MAP1" and MAPSET[1] or (page == "MAP2" and MAPSET[2] or nil) end

function mfd_init()
    pcall(DB.load)
    set_page(1, 1)
end
function mfd_power_on() started = false; set_page(1, 1); ALERT.seen = {} end
function mfd_skip_splash() started = true end

-- ------------------------------------------------------------------ knobs and keys
local function zoom(s)
    local ms = nav()
    if ms then MAP.zoom(ms, s)
    elseif page == "TERRAIN" then MAP.terrain_zoom(s)
    elseif page == "TRAFFIC" then trf_i = clamp(trf_i + s, 1, #TRNG)
    elseif PG[page] and PG[page].rng then PG[page].rng(s) end
end
local function page_menu()
    if nav() then
        local n = page == "MAP1" and 1 or 2
        return { { "Map Setup", function() MSET.start(n) end }, { "Measure Bearing/Distance", function() MAP.pointer(true, true) end } }
    elseif page == "TERRAIN" then
        return { { MAP.TER.arc and "View 360" .. DEG or "View Arc", function() MAP.TER.arc = not MAP.TER.arc; VIEW.now = true end },
                 { (MAP.TER.avn and "Hide" or "Show") .. " Aviation Data", function() MAP.TER.avn = not MAP.TER.avn end } }
    elseif page == "TRAFFIC" then
        return { { TRF.mode == "STANDBY" and "Operate Mode" or "Standby Mode", function() TRF.mode = TRF.mode == "STANDBY" and "OPERATING" or "STANDBY" end },
                 { "Test Mode", function() TRF.mode = "TEST"; TRF.test_t = 8 end, TRF.mode ~= "STANDBY" },
                 { TRF.voice == 1 and "Voice: Traffic, Traffic" or "Voice: Bearing, Altitude, Distance", function() TRF.voice = 1 - TRF.voice; pset("DA20_TFC_VOICE", TRF.voice) end } }
    end
    return PG[page].menu and PG[page].menu() or {}
end

-- soft keys: { text, chosen, dim } or text; the fifth is ALERTS except on lower levels
local function keys()
    if not started then return { "", "", "", "", "" } end
    local a = { ALERT.new and "ADVISORY" or "ALERTS", WIN.alerts ~= nil, false, ALERT.new }
    if pop then return { "", "", "", "", a } end
    if WIN.alerts then return { "", "", "", "", "BACK" } end
    if MSET.on or WIN.m then return { "", "", "", "", a } end
    local ms = nav()
    if ms then
        if sub_ == "MAP" then
            local no = Terrain == nil
            return { "", TRF.have and { "TRAFFIC", ms.traf > 1 } or "", { "TOPO", ms.topo, no }, { "TERRAIN", ms.terr, no }, "BACK" }
        end
        return { ms.dcl > 0 and "DCLTR-" .. ms.dcl or "DCLTR", "", "MAP", "", a }
    elseif page == "TERRAIN" then
        if sub_ == "VIEW" then return { { "360", not MAP.TER.arc }, { "ARC", MAP.TER.arc }, "", "BACK", a } end
        return { "VIEW", "", "", "", a }
    elseif page == "TRAFFIC" then
        if sub_ == "ALT" then return { { "BELOW", TRF.alt_mode == "BELOW" }, { "NORMAL", TRF.alt_mode == "NORMAL" }, { "ABOVE", TRF.alt_mode == "ABOVE" }, { "UNRSTD", TRF.alt_mode == "UNREST" }, "BACK" } end
        return { { "STANDBY", TRF.mode == "STANDBY", not TRF.powered }, { "OPERATE", TRF.mode == "OPERATING", not TRF.powered }, "ALT MODE", "", a }
    end
    local k = PG[page].keys and PG[page].keys() or {}
    return { k[1] or "", k[2] or "", k[3] or "", k[4] or "", a }
end
function mfd_softkey(i)
    if not started then if i == 5 then started = true end return end
    if WIN.alerts then if i == 5 then WIN.alerts = nil end return end
    local ms = nav()
    sub_t = 45
    if i == 5 and not ((ms and sub_ == "MAP") or sub_ == "ALT") then WIN.m = nil; WIN.alerts, WIN.first = true, 0 return end
    if pop or MSET.on or WIN.m then return end
    if ms then
        if sub_ == "MAP" then
            if i == 2 then if TRF.have then ms.traf = ms.traf > 1 and 1 or 2 end
            elseif i == 3 then if Terrain then ms.topo = not ms.topo end
            elseif i == 4 then if Terrain then ms.terr = not ms.terr end
            elseif i == 5 then sub_ = nil end
        elseif i == 1 then ms.dcl = (ms.dcl + 1) % 4; MAP.key = nil
        elseif i == 3 then sub_ = "MAP" end
    elseif page == "TERRAIN" then
        if sub_ == "VIEW" then
            if i == 1 then MAP.TER.arc = false elseif i == 2 then MAP.TER.arc = true elseif i == 4 then sub_ = nil end
            VIEW.now = true
        elseif i == 1 then sub_ = "VIEW" end
    elseif page == "TRAFFIC" then
        if sub_ == "ALT" then
            if i < 5 then TRF.alt_mode = ({ "BELOW", "NORMAL", "ABOVE", "UNREST" })[i] end
            sub_ = nil
        elseif i == 3 then sub_ = "ALT"
        elseif TRF.powered and i == 1 then TRF.mode = "STANDBY" elseif TRF.powered and i == 2 then TRF.mode = "OPERATING" end
    elseif PG[page].key then PG[page].key(i) end
end

local function push()
    if WIN.open() then WIN.close()
    elseif MSET.on then MSET.push()
    elseif nav() then MAP.pointer(MAP.ptr == nil)
    elseif PG[page] and PG[page].push then PG[page].push() end
end
local function enter()
    if WIN.open() then WIN.ent()
    elseif MSET.on then MSET.ent()
    elseif MAP.ptr then
        local p = MAP.ptr
        if p.measure then if not p.from then p.from = { x = p.x, z = p.z } else p.from = nil end MAP.key = nil
        elseif p.hits and p.hits[p.hit or 1] then PG.info(p.hits[p.hit or 1].w) end
    elseif PG[page] and PG[page].ent then PG[page].ent() end
end
local function clear()
    if pop then pop_gone = true
    elseif WIN.open() then WIN.close()
    elseif MSET.on then MSET.clr()
    elseif MAP.ptr then
        local p = MAP.ptr
        if p.hits and #p.hits > 1 and not p.measure then p.hit = (p.hit or 1) % #p.hits + 1; MAP.key = nil else MAP.pointer(false) end
    elseif sub_ then sub_ = nil
    elseif PG[page] and PG[page].clr then PG[page].clr() end
end
local function knob(s, big)
    if WIN.open() then WIN.knob(s)
    elseif MSET.on then MSET.knob(s, big)
    elseif MAP.ptr then if big then MAP.move(s, 0) else MAP.move(0, s) end
    elseif PG[page] and PG[page].knob and PG[page].knob(s, big) then return
    elseif big then set_page(gi + s, 1)
    else set_page(gi, (pi_ - 1 + s) % #GROUPS[gi][2] + 1) end
end

-- returns true when the command was one of the MFD
local clr_down
local sk_down = {}
function mfd_command(command, value)
    local dc = device_commands
    if trf_command(command, value) then return true end
    soon = true
    local t = get_model_time and get_model_time() or 0
    if command == dc.mfd_rng_in then if started then zoom(-1) end return true end
    if command == dc.mfd_rng_out then if started then zoom(1) end return true end
    if command == dc.mfd_knob or command == dc.mfd_knob_in then if started then knob(value > 0 and 1 or -1, command == dc.mfd_knob) end return true end
    -- soft keys act when they are let go (held longer than a second: nothing)
    for i = 1, 5 do
        if command == dc["mfd_sk" .. i] then
            if value > 0.5 then sk_down[i] = t; da20_click()
            elseif sk_down[i] then if t - sk_down[i] <= 1.0 then mfd_softkey(i) end sk_down[i] = nil end
            return true
        end
    end
    if command == dc.mfd_clr then
        if value > 0.5 then clr_down = t; da20_click()
        elseif clr_down then if t - clr_down < 1.0 and started then clear() end clr_down = nil end
        return true
    end
    if not (command == dc.mfd_rng_up or command == dc.mfd_rng_dn or command == dc.mfd_menu or command == dc.mfd_ent or command == dc.mfd_knob_push) then return false end
    if value < 0.5 then return true end
    da20_click()
    if not started then if command == dc.mfd_ent then started = true end return true end
    if command == dc.mfd_rng_up then zoom(1)
    elseif command == dc.mfd_rng_dn then zoom(-1)
    elseif command == dc.mfd_menu then if WIN.m then WIN.close() elseif not MSET.on then WIN.alerts = nil; WIN.menu(page_menu()) end
    elseif command == dc.mfd_knob_push then push()
    elseif command == dc.mfd_ent then
        if pop then set_page(1, 3) else enter() end
    end
    return true
end

-- ------------------------------------------------------------------ traffic page
local function traffic_page(c)
    local r = TRNG[trf_i]
    UI.str("MFD_TRM", not TRF.powered and "TAS: FAIL" or ({ STANDBY = "TAS: STBY", OPERATING = "TAS: OPER", TEST = "TAS: TEST" })[TRF.mode])
    UI.str("MFD_TRA", "ALT: " .. ({ BELOW = "BELOW", NORMAL = "NORMAL", ABOVE = "ABOVE", UNREST = "UNRSTD" })[TRF.alt_mode])
    UI.str("MFD_TR1", MAP.rng_txt(r[1])); UI.str("MFD_TR2", MAP.rng_txt(r[2]))
    UI.num("MFD_TRS", trf_i)
    local msg, white = " ", 0
    if not TRF.powered then msg = "FAILED" elseif TRF.mode == "STANDBY" then msg, white = "STANDBY", 1 elseif TRF.mode == "TEST" then msg, white = "TEST", 1 elseif not TRF.data_ok then msg = "NO DATA" end
    UI.str("MFD_TRG", msg); UI.num("MFD_TRW", white)
    return MAP.traffic({ x = c.x, y = c.y, z = c.z, cx = 0, cy = 0.105, k = 0.985 / (r[1] * NM), lim = 0.985, up = c.th, mode = 2, edge = true }, true)
end

-- ------------------------------------------------------------------ update
local function locator()
    UI.str("MFD_PAGE", NAME[page])
    if page == "WPT" and PG.WPT.pg() == "DIR" then UI.str("MFD_PAGE", "AIRPORT DIRECTORY") end
    for i = 1, 3 do UI.num("MFD_GRP" .. i, i == gi and 1 or 0) end
    for i = 1, 4 do UI.num("MFD_BOX" .. i, i > #GROUPS[gi][2] and 0 or (i == pi_ and 2 or 1)) end
    local k = keys()
    local flash = floor(flash_t * 2) % 2 == 0
    for i = 1, 5 do
        local q = k[i]
        if type(q) ~= "table" then q = { q } end
        local blink = q[4]                                    -- a new alert: the key flashes in reverse
        UI.str("MFD_SK" .. i .. "_TXT", q[1])
        local st = q[3] and 3 or ((q[2] or (blink and flash)) and 2 or 1)
        UI.num("MFD_SK" .. i .. "_ST", st)
    end
end
local gen_seen
function mfd_update(c)
    clock_ = clock_ + c.dt
    if c.on then VIEW.run(c.dt, false) end
    -- the ground has just changed to another scale or origin: names, symbols and legs must move with it in this same update, or the aircraft
    -- seems to jump about between them
    if CELLS.gen ~= gen_seen then gen_seen = CELLS.gen; soon = true end
    -- CLR held for a second: Navigation Map 1
    if clr_down and (get_model_time and get_model_time() or 0) - clr_down > 1.0 then clr_down = nil; if started then set_page(1, 1) end end
    if clock_ < 0.1 - 1e-6 and not soon then return end
    local dt = clock_
    clock_, soon = 0, false
    if not c.on then
        MAP.traffic(nil); VIEW.set(nil)
        pset("PFD_TRAFFIC", 0); pset("DA20_TFC_LAMP", 0)
        return
    end
    flash_t = flash_t + dt
    c.x, c.y, c.z = sensor.getSelfCoordinates()
    c.vs = pget("DA20_VS_FPM")
    c.trk_t = wrap360(c.trk + pget("DA20_MAGVAR"))
    trf_eval(c, dt)
    traffic_in()
    if TRF.n_ta == 0 then pop_gone = false end
    pop = started and TRF.popup and not pop_gone and page ~= "TRAFFIC" and not WIN.open() and not MSET.on
    ALERT.update(c, dt)
    DB.position(c.x, c.z)
    near_t = near_t - dt
    if near_t <= 0 then near_t = 0.3; DB.refresh(c.x, c.z); DB.towns_step() end
    PG.esa_step()
    if sub_ and sub_ ~= nil then sub_t = sub_t - dt; if sub_t <= 0 then sub_ = nil end end
    c.ground = nil
    if Terrain then local ok, h = pcall(Terrain.GetHeight, c.x, c.z); c.ground = ok and tonumber(h) or nil end
    -- ---------------- which page is drawn
    local ms = nav()
    local pg, kind, wpt
    if not started then pg = "START"
    elseif MSET.on then pg = "MAPSET"
    elseif ms then pg, kind = "MAP", "MAP"
    elseif page == "TERRAIN" then pg, kind = "TERRAIN", "TERRAIN"
    elseif page == "TRAFFIC" then pg = "TRAFFIC"
    elseif page == "WPT" then
        pg = PG.WPT.pg()
        wpt = PG.WPT.map()
        if wpt then kind = "WPTMAP" end
    elseif page == "STATUS" then pg = PG.STATUS.pg()
    else pg = page end
    UI.num("MFD_PG", NUM[pg])
    UI.num("MFD_RUN", started and 1 or 0)
    UI.num("MFD_MAPV", kind and 1 or 0)
    MAP.update(kind, c, dt, pg == "MAP" and ms or nil, wpt)
    TAXI.step(dt, wpt and wpt.x or c.x, wpt and wpt.z or c.z, kind == "MAP" and ms.taxi > 0 and MAP.RANGE[ms.rng] <= ms.taxi + 0.01 or (wpt ~= nil and MAP.RANGE[MAP.wpt_rng] <= MAPSET[1].taxi + 0.01))
    -- ---------------- traffic: its page, the pop-up over any other page, or the maps
    local off, icon = false, 0
    UI.num("MFD_POP", pop and 1 or 0)
    if pg == "TRAFFIC" then off = traffic_page(c)
    elseif pop then
        off = MAP.traffic({ x = c.x, y = c.y, z = c.z, cx = -0.555, cy = -0.67, k = 0.255 / (6 * NM), lim = 0.255, up = c.th, mode = 2, edge = true }, true)
    elseif TRF.have and kind and not wpt and (ms == nil or ms.traf > 1) and pg ~= "TERRAIN" then
        local live = TRF.powered and TRF.mode ~= "STANDBY"
        icon = live and TRF.data_ok and 1 or (TRF.mode == "TEST" and 1 or 2)
        local r = MAP.RANGE[ms.rng]
        if live and r <= 40 and VIEW.x then
            local ox, oy = VIEW.project(c.x, c.z)
            off = MAP.traffic({ x = c.x, y = c.y, z = c.z, cx = ox, cy = oy, k = VIEW.k, lim = 4, up = VIEW.up, mode = ms.traf, box = { -1.0, 1.0, VIEW.BOT, VIEW.TOP } }, r <= 15 and ms.dcl < 1)
        else MAP.traffic(nil) end
    else MAP.traffic(nil) end
    UI.num("MFD_TM", (pg == "TRAFFIC" or pop) and 1 or 0)
    UI.num("MFD_ICF", icon)
    UI.str("MFD_BAN", off and "TA OFF SCALE" or " "); UI.num("MFD_BANV", off and not pop and 1 or 0)
    -- ---------------- texts
    if pg == "START" then PG.START.draw(c)
    elseif pg == "MAPSET" then MSET.draw()
    elseif PG[page] and PG[page].draw then PG[page].draw(c) end
    if pg == "TERRAIN" then
        local r = MAP.terrain_range()
        UI.str("MFD_TER1", MAP.rng_txt(r)); UI.str("MFD_TER2", MAP.rng_txt(r / 2)); UI.num("MFD_TERA", MAP.TER.arc and 2 or 1)
        UI.str("MFD_TERH", c.gps_pos and fmt_alt(c.y / FT) or "_____" .. sc("FT"))
    end
    if not PG.listed then UI.num("MFD_PLN", 0) end
    PG.listed = false
    WIN.draw()
    UI.done(1); UI.done(2)
    locator()
end
-- the right seat of a shared cockpit: moves and draws the map picture itself
local loaded = false
function mfd_right(dt)
    if not loaded then loaded = true; end
    local x, _, z = sensor.getSelfCoordinates()
    near_t = near_t - dt
    if near_t <= 0 then near_t = 0.3; DB.position(x, z); DB.refresh(x, z); if VIEW.v then TAXI.step(0.3, VIEW.x or x, VIEW.z or z, string.find(VIEW.v.ov or "", "taxi=", 1, true) ~= nil) end end
    VIEW.run(dt, true)
end
