-- Student pilot and stand-in for DCS, used by efm/test/lessontest.cpp:   lessontest <mission.miz> [quiet]
local miz, QUIET = arg[1], arg[2] == "quiet"
local dir = os.tmpname(); os.remove(dir); os.execute(string.format('mkdir -p "%s" && unzip -q -o "%s" -d "%s"', dir, miz, dir))
assert(loadfile(dir .. "/mission"))(); assert(loadfile(dir .. "/l10n/DEFAULT/mapResource"))(); assert(loadfile(dir .. "/l10n/DEFAULT/dictionary"))()
local name = string.match(miz, "([^/]+)%.miz$")
local bad, seen = 0, {}
local function fail(s) if not seen[s] then seen[s] = true; bad = bad + 1; print("  BAD  " .. s) end end
local g; for _, k in pairs(mission.coalition.blue.country) do if k.plane then g = k.plane.group[1] end end local u = g.units[1]
if u.type ~= "DA20-C1" or u.skill ~= "Player" or u.name ~= "DA20" then fail("player aircraft") end
local f = io.open(dir .. "/theatre"); if not f or f:read("*a") ~= "Caucasus" then fail("theatre") end

local START, T = g.route.points[1].type, 0
local FIELD = { [22] = { -355811, 617386, 125.585, 2050, 10 }, [23] = { -281782, 647279, 94.7, 2300, 13 }, [25] = { -284887, 683859, 74.0, 2400, 45 } }
local lf = assert(io.open(dir .. "/l10n/DEFAULT/lesson.lua")); local base = string.match(lf:read("*a"), 'title = "[^"]*", base = "(%w+)"'); lf:close()
local ap = FIELD[g.route.points[1].airdromeId or ({ batumi = 22, senaki = 23, kutaisi = 25 })[base]]
local wg = mission.weather.wind.atGround; local WN, WE = wg.speed * math.cos(math.rad(wg.dir)), wg.speed * math.sin(math.rad(wg.dir))        -- the wind blows towards this
XW = -WN * math.sin(math.rad(ap[3])) + WE * math.cos(math.rad(ap[3]))
sim_wind(WN, WE)
-- controls of the student: thr 0..1, mode 1 speed / 2 vertical speed / 3 attitude / 4 raw stick; switches
c = { thr = 0, mode = 0, val = 0, bank = 0, flap = 0, ign = 3, mix = 1, pump = 1, prime = 0, bat = 1, gen = 1, av = 1, brake = 0, steer = 0, stick = 0 }
P = { park = 0, valve = 0, canopy = 0, land = 0, nav = 1, strobe = 1, alt_air = 0, com1 = 1, xpdr = 1, nav1sel = 0, cdi = 0, nav1 = 110.50, crs = 0 }
failed = false
if START == "TakeOffParking" then
    sim_start(u.x, u.y, ap[5], ap[5], 306, 0, 0, false)
    for _, k in ipairs { "bat", "gen", "av", "pump", "ign", "mix" } do c[k] = 0 end
    P.park, P.nav, P.strobe, P.com1, P.xpdr = 1, 0, 0, 0, 0
elseif START == "TakeOff" then
    if os.getenv("OPP") then ap[3] = (ap[3] + 180) % 360 end          -- DCS picked the other end of the runway
    local k = math.rad(ap[3]); sim_start(ap[1] - (ap[4] / 2 - 60) * math.cos(k), ap[2] - (ap[4] / 2 - 60) * math.sin(k), ap[5], ap[5], ap[3], 0, 0, true)
else sim_start(u.x, u.y, u.alt, ap[5], math.deg(u.heading), u.speed / 0.514444 / (1 + u.alt / 0.3048 * 1.55e-5), 0, true); c.mode, c.val, c.thr, c.pump = 2, 0, 0.55, 0 end
local st = sim_get()

-- ---------------------------------------------------------------- mission scripting environment
local flags, queue, menu, handler = {}, {}, {}, nil
local function log(s) if not QUIET then print(string.format("%7.1f  %s", T, (s:gsub("\n", "\n         ")))) end end
timer = { getTime = function() return T end, scheduleFunction = function(fn, a, t) queue[#queue + 1] = { fn, a, t } end }
trigger = { misc = { getUserFlag = function(n) return flags[tostring(n)] or 0 end }, action = {
    setUserFlag = function(n, v) assert(type(n) == "string"); flags[n] = v end,
    outText = function(t, s, cl) assert(type(t) == "string" and type(s) == "number"); if t:find("{") or t:find("%f[%S]%?%f[%s%.]") then fail("unfilled text: " .. t) end log((cl and "" or "   . ") .. t) end,
    outSound = function(p) fail("a sound: " .. p) end,
    lineToAll = function() end } }
land = { getHeight = function() return ap[5] end }
atmosphere = { getWind = function() return { x = WN, y = 0, z = WE } end, getTemperatureAndPressure = function(p) local TT = 288.15 - 0.0065 * p.y; return TT, 101325 * (1 - 0.0065 * p.y / 288.15) ^ 5.2559 end }
world = { event = { S_EVENT_CRASH = 5, S_EVENT_DEAD = 8, S_EVENT_PILOT_DEAD = 9 }, addEventHandler = function(h) handler = h end }
missionCommands = { addCommand = function(n, p, fn) menu[n] = fn end }
Airbase = { getByName = function(n) return { getRunways = function() return { { position = { x = ap[1] + 3, y = ap[5], z = ap[2] }, length = ap[4], width = 45, course = -math.rad(ap[3]), Name = 9 } } end } end }
local unit = { isExist = function() return true end, getName = function() return "DA20" end, inAir = function() return st.air == 1 end,
    getPoint = function() return { x = st.n, y = st.alt, z = st.e } end, getVelocity = function() return { x = st.vn, y = st.vu, z = st.ve } end,
    getPosition = function()
        local cp, sp, ct, s_, cf, sf = math.cos(st.ps), math.sin(st.ps), math.cos(st.th), math.sin(st.th), math.cos(st.ph), math.sin(st.ph)
        return { p = {}, x = { x = ct * cp, y = s_, z = ct * sp }, y = { x = -(cf * s_ * cp + sf * sp), y = cf * ct, z = -(cf * s_ * sp - sf * cp) }, z = { x = sf * s_ * cp - cf * sp, y = -sf * ct, z = sf * s_ * sp + cf * cp } } end }
Unit = { getByName = function(n) return n == "DA20" and unit or nil end }
env = { error = function(s) fail(s) end }

-- ---------------------------------------------------------------- the mission's triggers
local shown, evt = {}, 0
local function params()
    return { DA20_SW_BAT = c.bat, DA20_SW_GEN = c.gen, DA20_SW_AVMASTER = c.av, DA20_SW_FUELPUMP = c.pump, DA20_SW_PRIME = c.prime, DA20_SW_LAND = P.land, DA20_SW_NAV = P.nav, DA20_SW_STROBE = P.strobe,
        DA20_PARK_BRAKE = P.park, DA20_FUEL_VALVE_CLOSED = P.valve, DA20_CANOPY_LATCH = P.canopy, DA20_MIXTURE = c.mix, DA20_ALT_AIR = P.alt_air, DA20_THROTTLE_POS = c.thr, DA20_IGNITION = c.ign,
        DA20_ENGINE_RUNNING = st.running, DA20_RPM = st.rpm, DA20_OIL_P_PSI = st.oil, DA20_AV_BUS_V = c.av * 13, DA20_FLAP_POS = st.flap, DA20_STALL_HORN = st.horn, DA20_COM1_PWR = P.com1 * c.av, DA20_XPDR_ACTIVE = P.xpdr,
        DA20_NAV1_SEL = P.nav1sel, DA20_CDI_SRC = P.cdi, DA20_NAV1_FREQ = P.nav1, DA20_SEL_CRS = P.crs, DA20_FUEL_P_PSI = c.pump * 6, DA20_ANN_TEST = P.test or 0, DA20_INST_LT = P.inst or 0 }
end
local PV
local me = { mission = mission, getValueResourceByKey = function(k) return assert(mapResource[k], k) end, getValueDictByKey = function(k) return dictionary[k] end,
    c_flag_is_true = function(n) return (flags[tostring(n)] or 0) ~= 0 end, c_flag_is_false = function(n) return (flags[tostring(n)] or 0) == 0 end, c_time_after = function(t) return T >= t end,
    c_cockpit_param_in_range = function(p, a, b) local v = PV[p]; if not v then fail("unknown parameter " .. p); return false end return v >= a and v <= b end,
    a_set_flag = function(n) flags[tostring(n)] = 1 end, a_clear_flag = function(n) flags[tostring(n)] = 0 end,
    a_cockpit_highlight = function(id, e) shown[id] = e end, a_cockpit_remove_highlight = function(id) shown[id] = nil end,
    a_cockpit_perform_clickable_action = function(d, cmd, v) log("[device " .. d .. " command " .. cmd .. " = " .. v .. "]"); if d == 6 and v == 1 and cmd == 3211 then MIRRORED = true elseif d == 4 and cmd == 3212 then ALTSEL = v * 10000 elseif name:sub(1, 2) == "11" then G500_OUT = (G500_OUT or 0) + 1 else failed = true; c.ign = 0 end end,
    a_set_failure = function(n) log("[failure " .. n .. "]") end, a_set_mission_result = function() end,
    a_do_script_file = function(p) assert(loadfile(dir .. "/l10n/DEFAULT/" .. p))() end }
local function compile(t) for i, s in pairs(t) do if type(s) == "string" then t[i] = setfenv(assert(loadstring(s)), me) end end end
local trig = mission.trig
compile(trig.actions); compile(trig.conditions); compile(trig.func)

-- ---------------------------------------------------------------- student pilot
local KT, FT = 0.514444, 0.3048
local function w180(a) a = a % 360; return a > 180 and a - 360 or a end
local function cl(v, a, b) return math.max(a, math.min(b, v)) end
local hdg, trk, alt, agl
local function fly_hdg(h, lim) c.bank = cl(w180(h - hdg) * 1.2, -(lim or 22), lim or 22) end
local function hold_alt(a, spd) c.mode = 2; c.val = cl((a - alt) * 4, -600, 700); c.thr = cl(0.5 + (spd - st.ias) * 0.02 + (a - alt) * 0.0006, 0.05, 1) end
local function follow(crs, cross, k) fly_hdg(crs - cl(cross * (k or 0.09), -35, 35)) end
local function approach(crs, along, cross, h)      -- 3.5 degree path to 120 m past the threshold
    local aim = -(along - 120)
    follow(crs, cross, 0.12); c.mode = 1; c.val = st.flap > 0.5 and 63 or 73
    local want = aim * math.tan(math.rad(3.5)) / FT
    c.thr = cl(0.27 + (want - h) * 0.0022 - (st.vu / FT * 60 + 330) * 0.0002, 0, 0.8); if failed then c.thr = 0 end
end
local function flare(h) if RW and math.abs(XW) > 3 and h < 12 then c.align = RW.crs end c.thr = 0; c.mode = 2; c.val = h > 14 and -300 or -110; c.bank = 0; if c.align then local _, cr = rw_pos({ x = st.n, z = st.e }); c.bank = cl(-XW * 1.1 - cr * 0.5, -9, 9) end end
local cs = {}                              -- cold start: what the student does in every step, after a moment
local function student()
    hdg, trk = math.deg(st.ps) % 360, math.deg(math.atan2(st.ve, st.vn)) % 360; c.align = nil; if st.air == 1 and WN * WN + WE * WE > 9 then hdg = trk end      -- (with wind the student steers by the track)
    alt, agl = st.alt / FT, (st.alt - ap[5] - 0.9) / FT
    if not S then return end
    local id, t = S.id, since()
    local al, cr = 0, 0; if RW then al, cr = rw_pos({ x = st.n, z = st.e }) end
    local crs = RW and RW.crs or 0
    if S0 ~= id then S0 = id; for e in pairs(shown) do end end
    -- take-off
    if id == "to_config" and t > 4 then c.flap = 1; c.pump = 1; c.mode = 0 elseif id == "to_power" and t > 3 then c.thr = 1; c.mode = 0; c.stick = 0; c.steer = 0
    elseif id == "to_rotate" then c.stick = 0.45; if st.air == 1 then c.mode = 1; c.val = 66 end
    elseif id == "to_climb" then c.mode = 1; c.val = 74; fly_hdg(crs)
    elseif id == "tp_flapup" then c.flap = 0; c.val = 82; fly_hdg(crs)
    elseif id == "tp_xwind" then fly_hdg(crs - 90)
    elseif id == "tp_xwind2" then fly_hdg(crs - 90); if agl > 950 then hold_alt(1000 + ap[5] / FT, 85) end
    elseif id == "tp_downwind" or id == "tp_level" or id == "tp_checks" or id == "tp_abeam" then follow(crs + 180, -(cr + 1500), 0.05); hold_alt(1000 + ap[5] / FT, 85); if id == "tp_checks" and t > 5 then P.land = 1; c.pump = 1 end
    elseif id == "tp_descend" then follow(crs + 180, -(cr + 1500), 0.05); c.flap = 1; c.mode = 1; c.val = 76; c.thr = 0.27
    elseif id == "tp_base" or id == "tp_base2" then fly_hdg(crs + 90, 25); c.mode = 1; c.val = 73; c.thr = 0.27
    elseif id == "tp_final" or id == "tp_ldgflap" then approach(crs, al, cr, agl); if id == "tp_ldgflap" then c.flap = 2 end
    elseif id == "tp_flare" or id == "ef_low" or id == "fl_flare" then flare(agl)
    elseif id == "tp_roll" or id == "nt_none" or id == "ef_roll" or id == "fl_roll" or id == "il_roll" then c.thr = 0; c.mode = 0; c.stick = 0; c.brake = 0.6
    -- lesson 3
    elseif id == "st_intro" or id == "st_out" then hold_alt(5500, 92); c.bank = 0
    elseif id == "st_steep" then c.bank = t > 4 and 45 or 0; c.mode = 2; c.val = cl((ST.ref / 0.3048 * 0.3048 - alt) * 6, -500, 500); c.thr = 0.8
    elseif id == "st_slow" or id == "st_feel" then c.bank = 0; c.flap = st.ias < 76 and 2 or (st.ias < 95 and 1 or 0); c.mode = 2; c.val = cl((5400 - alt) * 3, -200, 200); c.thr = cl(0.35 + (50 - st.ias) * 0.03, 0, 0.9)
    elseif id == "st_go" then c.thr = 1; c.mode = 2; c.val = 0; c.flap = st.ias > 60 and 0 or 1
    elseif id == "st_climb1" or id == "st_climb2" or id == "st_climb3" then c.flap = 0; c.thr = 1; c.mode = 1; c.val = 81; c.bank = 0; c.rud, c.ail = 0, 0
    elseif id == "st_stall" or id == "st_stall2" then c.thr = 0; c.mode = 2; c.val = 0; c.bank = 0; if id == "st_stall2" and st.ias < 76 then c.flap = 2 end
    elseif id == "st_rec" or id == "st_rec2" then c.thr = 1; if c.flap == 2 and st.ias > 45 then c.flap = 1 end if st.cas < 62 and t < 6 then c.mode = 3; c.val = -6 else c.mode = 1; c.val = 74 end
    elseif id == "st_spin" then c.thr = 0; if st.ias > 42 and not SP then c.mode = 2; c.val = 0 else SP = true; c.mode = 4; c.stick, c.rud, c.ail = 1, -1, 0 end
    elseif id == "st_spinrec" then c.mode = 4; c.stick, c.rud, c.ail = 0.25, 1, 0
    elseif id == "st_pull" then c.bank = 0; if st.vu < -5 and since() < 14 then c.mode = 5 else c.mode = 1; c.val = 85 end
    -- lesson 4 and 5
    elseif id == "ef_fail" then c.mode = 1; c.val = 67; fly_hdg(crs)
    elseif id == "fl_intro" then hold_alt(3500, 90); c.bank = 0
    elseif id == "fl_fail" then c.mode = 1; c.val = 80
    elseif id:sub(1, 3) == "fl_" and id ~= "fl_end" then
        if id == "fl_restart" and t > 9 then P.alt_air = 1; c.pump = 1 end
        c.mode = 1; c.val = 80
        -- spiral down beside the runway, then downwind, base, final from 1000 ft
        local field = { crs = 94.7 }
        if not FL then
            local bx, bz = rw_point(200, -900)
            local dx, dz = bx - st.n, bz - st.e; local dist = math.sqrt(dx * dx + dz * dz)
            if dist > 700 then fly_hdg(math.deg(math.atan2(dz, dx)), 30) else c.bank = -30 end
            if agl < 1300 and math.abs(w180(hdg - 274.7)) < 25 then FL = 1 end
        elseif FL == 1 then follow(274.7, -(cr + 900), 0.05); if al < -150 - (agl - 900) * 1.5 then FL = 2 end
        elseif FL == 2 then fly_hdg(184.7, 30); if cr > -330 then FL = 3 end
        else follow(94.7, cr, 0.12); local need = -(al - 250) / math.max(20, agl * FT); if id == "fl_final" and al > -900 and need < 7.5 then c.flap = math.max(c.flap, 1) end if id == "fl_final" and need < 5.5 then c.flap = 2; c.val = 65 elseif c.flap == 1 then c.val = 70 end end
    -- lesson 6
    elseif id:sub(1, 3) == "vr_" and id ~= "vr_end" then
        local s, r = vor_pos({ x = st.n, z = st.e })
        if id == "vr_tune" and t > 12 then P.nav1 = 113.60 elseif id == "vr_ident" and t > 5 then P.nav1sel = 1 elseif id == "vr_cdi" and t > 5 then P.cdi = 1 elseif id == "vr_crs" and t > 8 then P.crs = 68 end
        if (id == "vr_int" or VI) and r > -900 or VI then VI = true; follow(74, r, 0.05) else fly_hdg(106) end
        if id == "vr_station" then
            c.flap = al > -1500 and 2 or 1; P.pass = true
            if touched() or agl < 1 and al > 0 then c.thr = 0; c.mode = 0; c.stick = 0; c.brake = 0.6 elseif agl < 40 then flare(agl) else approach(74, al, cr, agl) end
        elseif id == "vr_down" or id == "vr_pass" then P.land = 1; c.pump = 1; c.flap = 1; approach(74, al, cr, agl); follow(74, r, 0.05) else hold_alt(2500, 95) end
    -- lesson 7
    elseif id:sub(1, 3) == "il_" and id ~= "il_end" then
        local s, l, gs = ils({ x = st.n, z = st.e, y = st.alt })
        if id == "il_tune" and t > 12 then P.nav1 = 110.30 elseif id == "il_ident" and t > 4 then P.nav1sel = 1 elseif id == "il_cdi" and t > 4 then P.cdi = 1 end
        if IL or l > -1.6 then IL = true; fly_hdg(125.6 - cl(l * 9, -30, 30)) else fly_hdg(156) end
        if id == "il_gs" or id == "il_1000" then c.flap = 1; c.mode = 1; c.val = 82; c.thr = cl(0.36 - gs * 0.35 - (st.vu / FT * 60 + 430) * 0.0002, 0, 0.9)
        elseif id == "il_min" then c.flap = 2; if agl > 40 then approach(125.6, al, cr, agl) else flare(agl) end
        else if id == "il_before" then c.pump = 1; P.land = 1; hold_alt(2500, 80) else hold_alt(2500, 95) end end
    elseif id == "nt_panel" and t > 4 then P.inst = 0.4 elseif id == "nt_lights" and t > 4 then P.land = 1
    elseif id == "ra_intro" or id == "ra_scan" then hold_alt(2500, 95); fly_hdg(156)
    -- lesson 11
    elseif id:sub(1, 3) == "si_" and id ~= "si_end" then
        c.flap = 0; c.pump = 1
        if id == "si_t1" then fly_hdg(136.7, 15) elseif id == "si_t2" then fly_hdg(56.7, 18) elseif id == "si_t3" then fly_hdg(94.7, 15) else follow(94.7, cr, 0.05) end
        if id == "si_down" then c.mode = 2; c.val = -500; c.thr = cl(0.4 + (90 - st.ias) * 0.02, 0, 1) elseif id == "si_find" then hold_alt(1500, 90)
        elseif id == "si_final" then P.land = 1; c.flap = 1; if (al - 120) * -math.tan(math.rad(3.5)) / FT > agl then hold_alt(1500, 80) else approach(94.7, al, cr, agl) end
        else hold_alt(2500, 95) end
    -- lesson 1
    elseif id:sub(1, 3) == "cs_" and t > 3 then
        if id == "cs_master" then c.bat, c.gen = 1, 1 elseif id == "cs_test" then P.test = 1 elseif id == "cs_lights" then P.test = 0; P.strobe, P.nav = 1, 1 elseif id == "cs_mixture" then c.mix = 1 elseif id == "cs_pump" then c.pump = 1
        elseif id == "cs_prime" then c.thr, c.prime = 1, 1 elseif id == "cs_thr" then c.thr = 0.12 elseif id == "cs_start" then c.ign = (st.rpm > 700 or t > 20) and 3 or 4 elseif id == "cs_oil" then c.prime, c.thr = 0, 0.10
        elseif id == "cs_av" then c.av = 1 elseif id == "cs_radio" then P.com1 = 1 elseif id == "cs_xpdr" then P.xpdr = 1 elseif id == "cs_taxi" then P.park = 0; c.thr = 0.3
        elseif id == "cs_taxi2" then
            local x, z = rw_point(60, 90); local b = math.deg(math.atan2(z - st.e, x - st.n)); c.steer = cl(w180(b - hdg) * 0.8, -25, 25); c.thr = math.sqrt(st.vn ^ 2 + st.ve ^ 2) < 7 and 0.3 or 0; c.brake = 0
        elseif id == "cs_runup" then c.brake = 1; P.park = 1; c.thr = 0.55 + 0; c.steer = 0; if st.rpm > 1720 then c.thr = c.thr - 0.05 end RU = cl((RU or 0.3) + (1700 - st.rpm) * 0.00002, 0.1, 0.8); c.thr = RU
        elseif id == "cs_magl" then c.ign = 2 elseif id == "cs_magb" or id == "cs_magb2" then c.ign = 3 elseif id == "cs_magr" then c.ign = 1 elseif id == "cs_idle" then c.thr = 0
        elseif id == "cs_before" then c.flap = 1; P.land = 1 end
    end
    if P.park == 1 then c.brake = 1 elseif id == "cs_taxi" then c.brake = 0 end
end

-- ---------------------------------------------------------------- run
print("== " .. name)
local last, tlast, ended = nil, 0, nil
local iasErr, iasN = 0, 0
for i = 1, 60 * 60 * 10 do
    T = i * 0.1
    st = sim_get(); PV = params(); st.air = st.air
    if i % 10 == 0 then for k in ipairs(trig.conditions) do if trig.func[k] then trig.func[k]() end end end
    for k = #queue, 1, -1 do local q = queue[k]; if q[3] <= T + 1e-6 then local r = q[1](q[2], T); if type(r) == "number" then q[3] = r else table.remove(queue, k) end end end
    student()
    if S and S ~= last then
        if last and not QUIET then print(string.format("         (%s took %.0f s; %d kt, %d ft above the field, %d ft/min, %d rpm, heading %03d, lit: %s)", last.id, T - tlast, st.ias, (st.alt - ap[5]) / FT, st.vu / FT * 60, st.rpm, hdg or 0, (function() local t = {}; for _, e in pairs(shown) do t[#t + 1] = e end return table.concat(t, " ") end)())) end
        last, tlast = S, T
    end
    if S and i % 5 == 0 and sample then local h = sample(); if h and st.ias > 25 then local e = h.ias - st.ias; iasErr = math.max(iasErr, math.abs(e)); IE = IE or {}; IE[#IE + 1] = e end end
    if S and STEPS[#STEPS] == S and not ended then ended = T end
    if ended and T > ended + 25 then break end
    if S and T - tlast > 330 then fail("stuck in step " .. S.id) break end
    sim_step(c)
end
if not ended then fail("the lesson did not end") end
-- the radio menu items, the message after a crash, and an aircraft that is gone
local n = 0; for k, fn in pairs(menu) do n = n + 1; local ok, e = pcall(fn); if not ok then fail("menu " .. k .. ": " .. tostring(e)) end end
if name:sub(1, 2) == "11" and G500_OUT ~= 2 then fail("G500 failure") end
if os.getenv("OPP") and not MIRRORED then fail("the flight plan was not turned round") end
if n ~= 2 then fail("radio menu") end
if handler then handler:onEvent({ id = 5, initiator = unit }); if not OVER then fail("crash not noticed") end; handler:onEvent({ id = 99 }) else fail("no event handler") end
OVER = false; unit.isExist = function() return false end
for i = 1, 40 do T = T + 0.1; for k = #queue, 1, -1 do local q = queue[k]; if q[3] <= T + 1e-6 then local r = q[1](q[2], T); if type(r) == "number" then q[3] = r else table.remove(queue, k) end end end end
if not OVER then fail("missing aircraft not noticed") end
for _, k in ipairs { "900", "901", "902" } do if (flags[k] or 0) == 0 then print("  flag " .. k .. " not set") end end
local s2 = 0; for _, e in ipairs(IE or {}) do s2 = s2 + math.abs(e) end
print(string.format("%s  %s, %.1f minutes, script airspeed within %.1f kt (average %.1f)", bad == 0 and "ok  " or "BAD ", name, T / 60, iasErr, s2 / math.max(1, #(IE or {}))))
os.execute('rm -rf "' .. dir .. '"')
if bad > 0 then os.exit(1) end
