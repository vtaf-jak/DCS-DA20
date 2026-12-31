-- DA20-C1 training missions: common part (runs in DCS's mission scripting environment, one copy inside every .miz).
-- Cockpit values reach this script as user flags, set by the mission's triggers (tools/gen_missions.py makes them from
-- COND); this script asks for highlights through flags too: 200 + n wanted, 300 + n shown.
UNIT = "DA20"
FT, KT, NM = 0.3048, 0.514444, 1852

-- cockpit conditions: name = { cockpit parameter, lowest, highest }
COND = {
    bat = { "DA20_SW_BAT", 0.5, 1.5 }, gen = { "DA20_SW_GEN", 0.5, 1.5 }, avionics = { "DA20_SW_AVMASTER", 0.5, 1.5 },
    pump = { "DA20_SW_FUELPUMP", 0.5, 1.5 }, pump_off = { "DA20_SW_FUELPUMP", -0.5, 0.5 }, prime = { "DA20_SW_PRIME", 0.5, 1.5 }, prime_off = { "DA20_SW_PRIME", -0.5, 0.5 },
    land_lt = { "DA20_SW_LAND", 0.5, 1.5 }, nav_lt = { "DA20_SW_NAV", 0.5, 1.5 }, strobe = { "DA20_SW_STROBE", 0.5, 1.5 },
    park = { "DA20_PARK_BRAKE", 0.5, 1.5 }, park_off = { "DA20_PARK_BRAKE", -0.5, 0.5 },
    valve_open = { "DA20_FUEL_VALVE_CLOSED", -0.5, 0.5 }, canopy_shut = { "DA20_CANOPY_LATCH", -0.5, 0.05 },
    rich = { "DA20_MIXTURE", 0.92, 1.5 }, alt_air = { "DA20_ALT_AIR", 0.5, 1.5 },
    thr_full = { "DA20_THROTTLE_POS", 0.88, 1.5 }, thr_idle = { "DA20_THROTTLE_POS", -0.5, 0.06 }, thr_start = { "DA20_THROTTLE_POS", 0.03, 0.30 },
    ign_l = { "DA20_IGNITION", 1.5, 2.5 }, ign_r = { "DA20_IGNITION", 0.5, 1.5 }, ign_both = { "DA20_IGNITION", 2.5, 3.5 },
    running = { "DA20_ENGINE_RUNNING", 0.5, 1.5 }, rpm_warm = { "DA20_RPM", 900, 1350 }, rpm_runup = { "DA20_RPM", 1600, 1850 }, rpm_low = { "DA20_RPM", 300, 1250 },
    oil = { "DA20_OIL_P_PSI", 10, 200 }, fuel_p = { "DA20_FUEL_P_PSI", 3.0, 40 }, av_bus = { "DA20_AV_BUS_V", 9, 40 },
    flap_up = { "DA20_FLAP_POS", -0.5, 0.05 }, flap_to = { "DA20_FLAP_POS", 0.28, 0.40 }, flap_ldg = { "DA20_FLAP_POS", 0.95, 1.5 },
    inst_lt = { "DA20_INST_LT", 0.05, 1.5 },
    test_l = { "DA20_ANN_TEST", 0.5, 3.5 },
    horn = { "DA20_STALL_HORN", 0.5, 1.5 },
    com1 = { "DA20_COM1_PWR", 0.5, 1.5 }, xpdr = { "DA20_XPDR_ACTIVE", 0.5, 1.5 },
    nav_sel = { "DA20_NAV1_SEL", 0.5, 1.5 }, vloc = { "DA20_CDI_SRC", 0.5, 1.5 },
    nav_kts = { "DA20_NAV1_FREQ", 113.59, 113.61 }, nav_ilu = { "DA20_NAV1_FREQ", 110.29, 110.31 },
}

-- runways: centre, true course of the first direction, name of both directions, length (m). DCS's own numbers replace centre and length when they agree.
RUNWAYS = {
    senaki  = { base = "Senaki-Kolkhi", x = -281782, z = 647279, crs = 94.7, len = 2300, mag = 88, names = { "09", "27" } },
    kutaisi = { base = "Kutaisi", x = -284887, z = 683859, crs = 74.0, len = 2400, mag = 68, names = { "07", "25" } },
    batumi  = { base = "Batumi", x = -355811, z = 617386, crs = 125.585, len = 2050, mag = 119, names = { "13", "31" } },
}

local floor, abs, min, max, rad, deg, sqrt = math.floor, math.abs, math.min, math.max, math.rad, math.deg, math.sqrt
function w180(a) a = a % 360; if a > 180 then a = a - 360 end return a end
function w360(a) return (a % 360 + 360) % 360 end
function clamp(v, a, b) return v < a and a or (v > b and b or v) end
function ramp(v, best, worst) return clamp((v - worst) / (best - worst), 0, 1) end       -- 1 at best (or beyond), 0 at worst (or beyond)
function hdg3(a) a = floor(w360(a) / 5 + 0.5) * 5 % 360; return string.format("%03d", a == 0 and 360 or a) end

local function flag(n) local v = trigger.misc.getUserFlag(tostring(n)); return v == true or (tonumber(v) or 0) ~= 0 end
local function setflag(n, on) trigger.action.setUserFlag(tostring(n), on and 1 or 0) end
function C(name) return flag(CFLAG[name]) end

-- ------------------------------------------------------------------ runway geometry
function runway(key)
    local r = RUNWAYS[key]
    if r.ready then return r end
    r.ready = true
    pcall(function()
        local a = Airbase.getByName(r.base)
        for _, w in pairs(a:getRunways()) do
            local dx, dz = w.position.x - r.x, w.position.z - r.z
            if sqrt(dx * dx + dz * dz) < 500 and w.length > 1000 and w.length < 4000 then r.x, r.z, r.len = w.position.x, w.position.z, w.length end
        end
    end)
    return r
end
-- the direction of the runway nearest to a true heading; every position is then given as metres past the landing threshold and right of the centre line
function use_runway(key, hdg)
    local r = runway(key)
    local first = abs(w180(hdg - r.crs)) < 90
    RW = { x = r.x, z = r.z, len = r.len, crs = w360(first and r.crs or r.crs + 180), mag = w360(first and r.mag or r.mag + 180), name = r.names[first and 1 or 2], field = r.base }
    RW.y = land.getHeight({ x = r.x, y = r.z })
    return RW
end
function rw_pos(d)
    local c = rad(RW.crs); local dx, dz = d.x - RW.x, d.z - RW.z
    return dx * math.cos(c) + dz * math.sin(c) + RW.len / 2, -dx * math.sin(c) + dz * math.cos(c)
end
function rw_point(along, right)
    local c = rad(RW.crs); local a = along - RW.len / 2
    return RW.x + a * math.cos(c) - right * math.sin(c), RW.z + a * math.sin(c) + right * math.cos(c)
end
local mark_id = 7100
function draw_line(x1, z1, x2, z2)
    mark_id = mark_id + 1
    pcall(function() trigger.action.lineToAll(-1, mark_id, { x = x1, y = 0, z = z1 }, { x = x2, y = 0, z = z2 }, { 0.9, 0.1, 0.8, 1 }, 1, true) end)
end

-- ------------------------------------------------------------------ the aircraft, ten times a second
GEAR_H = 0.95              -- reference point above the ground on the wheels (measured again when the mission starts on the ground)
local last_h, last_hdg
function sample()
    local u = Unit.getByName(UNIT)
    if not (u and u:isExist()) then return nil end
    local p, v, o = u:getPoint(), u:getVelocity(), u:getPosition()
    local d = { t = timer.getTime(), x = p.x, y = p.y, z = p.z }
    local w = { x = 0, y = 0, z = 0 }
    pcall(function() w = atmosphere.getWind(p) end)
    local rho = 1.225 * math.exp(-p.y / 9900)
    pcall(function() local T, P = atmosphere.getTemperatureAndPressure(p); if T > 200 and P > 20000 then rho = P / (287.05 * T) end end)
    local ax, ay, az = v.x - w.x, v.y - w.y, v.z - w.z
    local tas = sqrt(ax * ax + ay * ay + az * az)
    local fwd = ax * o.x.x + ay * o.x.y + az * o.x.z
    local up = ax * o.y.x + ay * o.y.y + az * o.y.z
    d.aoa = tas > 8 and deg(math.atan2(-up, fwd)) or 0
    d.cas = tas * sqrt(rho / 1.225) / KT
    -- the airspeed indicator of the DA20 reads up to 10 kt low near the stall (flight manual)
    local k = clamp((d.aoa + 0.5 - 2.5) / 11, 0, 1); k = k * k * (3 - 2 * k)
    local s = clamp((d.cas - 5) / 15, 0, 1); s = s * s * (3 - 2 * s)
    d.ias = max(0, d.cas - 10 * k * s)
    d.gs = sqrt(v.x * v.x + v.z * v.z) / KT
    d.vs = v.y / FT * 60
    d.alt = p.y / FT
    d.h = p.y - land.getHeight({ x = p.x, y = p.z }) - GEAR_H
    d.agl = d.h / FT
    d.hdg = w360(deg(math.atan2(o.x.z, o.x.x)))
    d.trk = d.gs > 5 and w360(deg(math.atan2(v.z, v.x))) or d.hdg
    d.pitch = deg(math.asin(clamp(o.x.y, -1, 1)))
    d.bank = deg(math.atan2(-o.z.y, o.y.y))             -- right wing down: positive
    d.air = u:inAir()
    d.turn = last_hdg and w180(d.hdg - last_hdg) / 0.1 or 0
    last_hdg = d.hdg
    if RW then d.along, d.cross = rw_pos(d); d.hrw = (p.y - RW.y - GEAR_H) / FT end
    return d
end

-- ------------------------------------------------------------------ the text on the screen, and the time it takes to read it
MARK = ">> "
local free_at, main_text = 0, ""
function fmt(s) return (string.gsub(s, "{(%w+)}", function(k) return tostring((VARS or {})[k] or "?") end)) end
local function reading(text)
    local t = clamp(1 + #text / 18, 2.5, 14)
    free_at = timer.getTime() + t
    return t
end
function show(text, sec, clear) trigger.action.outText(text, sec, clear and true or false) end
-- a short remark under the instruction, once that has been read
local said_at = {}
function remark(key, every)
    local l, now = LINES[key], timer.getTime()
    if now < free_at or now - (said_at[key] or -99) < (every or 10) or now - (said_at.any or -99) < 3 then return end
    said_at[key], said_at.any = now, now
    show(fmt(l.text), 6)
    reading(l.text)
end

LINES = {
    slow = { text = "Airspeed low: {spd} knots. Nose down a little." },
    fast = { text = "Airspeed high: {spd} knots. Nose up a little." },
    low = { text = "You are low: {alt} ft." },
    high = { text = "You are high: {alt} ft." },
    bank = { text = "Too much bank: {bnk} degrees." },
    flat = { text = "More bank: {bnk} degrees now, 45 wanted." },
    left = { text = "You are left of the centre line." },
    right = { text = "You are right of the centre line." },
    swing = { text = "Keep straight with the rudder." },
    steep = { text = "Too high on the approach. Less power." },
    shallow = { text = "Too low on the approach. Add power." },
    crash = { text = "The aircraft is damaged. This lesson is over: end the mission and fly it again." },
}

-- ------------------------------------------------------------------ steps
-- step = { id, text, hl = {elements}, done = function(d), hold = seconds, enter = f(d), leave = f(d), tick = f(d), coach = f(d), hint = seconds until it is shown again (twice at most), live = true: numbers in the text are refreshed, max = seconds, fast = true: goes on before the text has been read, skip = f(d) }
STEPS = {}
S, step_no = nil, 0
SCORE = {}                  -- { name, points 0..100, note }
function points(name, p, note) SCORE[#SCORE + 1] = { name = name, p = floor(clamp(p, 0, 100) + 0.5), note = note } end

local function highlight(list)
    for e, n in pairs(HL) do
        local on = false
        for _, x in ipairs(list or {}) do if x == e then on = true end end
        setflag(200 + n, on)
    end
end
local function instruct()
    main_text = fmt(S.text)
    show(MARK .. main_text, 900, true)
    S.read_at = timer.getTime() + reading(main_text)
end
function start_step(i, d)
    step_no = i
    S = STEPS[i]
    if not S then return end
    if S.skip and d and S.skip(d) then return start_step(i + 1, d) end
    S.t0, S.ok_since, S.told, S.times = timer.getTime(), nil, timer.getTime(), 1
    highlight(S.hl)
    if S.enter then S.enter(d) end
    if S.tick and d then S.tick(d) end
    instruct()
end
function next_step(d) if S and S.leave then S.leave(d) end start_step(step_no + 1, d) end
function goto_step(id, d) for i, s in ipairs(STEPS) do if s.id == id then start_step(i, d) return end end end
function since() return timer.getTime() - (S and S.t0 or 0) end

function finish(d)
    local sum, n, t = 0, 0, {}
    for _, s in ipairs(SCORE) do sum, n = sum + s.p, n + 1; t[#t + 1] = string.format("%s: %d of 100%s", s.name, s.p, s.note and ("  (" .. s.note .. ")") or "") end
    if n > 0 then t[#t + 1] = string.format("Lesson: %d of 100", floor(sum / n + 0.5)) end
    setflag(900, true)
    if n == 0 or sum / n >= 60 then setflag(901, true) end
    if n == 0 or sum / n >= 80 then setflag(902, true) end
    VARS.result = table.concat(t, "\n")
    FINISHED = true
end

-- ------------------------------------------------------------------ landings
LD = { armed = false, hist = {} }
function arm_landing() LD = { armed = true, hist = {}, bounces = 0, up = true } end
local function landing_tick(d)
    if not LD.armed or LD.scored then return end
    local h = LD.hist
    h[#h + 1] = { d.t, d.vs, d.ias, d.bank, d.pitch, d.along, d.cross, d.hdg, d.trk }
    if #h > 40 then table.remove(h, 1) end
    local down = (not d.air) and d.h < 3 or d.h < 0.12
    if down and LD.up then
        LD.up = false
        local vs, r = 0, h[max(1, #h - 4)]
        for i = max(1, #h - 12), #h do if h[i][2] < vs then vs = h[i][2] end end
        if not LD.td then LD.td = { vs = -vs, ias = r[3], bank = r[4], pitch = r[5], along = r[6], cross = r[7], hdg = r[8], trk = r[9] } else LD.bounces = LD.bounces + 1; LD.td.vs = max(LD.td.vs, -vs) end
    elseif not down and d.h > 0.6 then LD.up = true end
end
function touched() return LD.td ~= nil and not LD.up end
-- points for a landing on the runway (field = true: anywhere, only how it touched down counts)
function score_landing(field)
    local t = LD.td; LD.scored = true
    local note
    local p
    if field then
        p = 60 * ramp(t.vs, 150, 700) + 20 * ramp(abs(t.bank), 3, 15) + 20 * ramp(t.ias, 50, 70) - 5 * LD.bounces
        note = string.format("%d ft/min, %d knots, bank %d degrees", t.vs, t.ias, abs(t.bank))
    else
        local off = abs(w180(t.hdg - RW.crs))
        local far = t.along < 0 and ramp(-t.along, 0, 60) or ramp(t.along, 400, 1100)
        p = 40 * ramp(t.vs, 150, 700) + 20 * ramp(abs(t.cross), 2, 15) + 15 * far + 10 * ramp(off, 3, 12) + 15 * ramp(t.ias, 50, 68) - 5 * LD.bounces
        if abs(t.cross) > 35 or t.along < -60 or t.along > RW.len then p = min(p, 25) end
        note = string.format("%d ft/min, %d knots, %d m past the threshold, %d m %s of the centre line", t.vs, t.ias, t.along, abs(t.cross), t.cross < 0 and "left" or "right")
    end
    if LD.bounces > 0 then note = note .. ", bounced" end
    points("Landing", p, note)
    p = SCORE[#SCORE].p
    return p
end

-- the engine stops: the mission's triggers act on flag 800, and on 801 when it still runs after 5 seconds
function engine_fail()
    setflag(800, true)
    timer.scheduleFunction(function() if C("running") then setflag(801, true) end end, nil, timer.getTime() + 5)
end

-- ------------------------------------------------------------------ remarks shared by several steps
function watch_speed(d, lo, hi) if d.ias < lo then remark("slow") elseif d.ias > hi then remark("fast") end end
function watch_final(d)
    local aim = d.along - 120                                -- aiming point 120 m past the threshold
    if aim < -250 then
        local a = deg(math.atan2(d.hrw * FT, -aim))
        if a > 6.0 then remark("steep", 9) elseif a < 2.2 then remark("shallow", 7) end
        local side = max(15, -aim * 0.045)
        if d.cross < -side then remark("left", 9) elseif d.cross > side then remark("right", 9) end
    end
end

-- ------------------------------------------------------------------ the first steps of every take-off
function takeoff_steps(text)          -- text = { step id = another text }
    local t = {
        { id = "to_config", text = "Flaps to T/O, fuel pump on, mixture full rich.",
          hl = { "PNT_FLAPS", "PNT_FUELPUMP", "PNT_MIXTURE" }, hint = 25, done = function() return C("flap_to") and C("pump") and C("rich") and C("park_off") end },
        { id = "to_power", text = "Open the throttle smoothly, all the way. Keep straight with the rudder: the nose wants to go left.", hl = { "PNT_THROTTLE" }, hint = 25, fast = true,
          coach = function(d) if d.gs > 8 and abs(w180(d.hdg - RW.crs)) > 6 then remark("swing", 6) end end, done = function(d) return d.ias > 38 end },
        { id = "to_rotate", text = "44 knots: lift the nose gently and let it fly off.", fast = true, max = 40, enter = function() to_t = timer.getTime() end,
          done = function(d) return d.agl > 30 end },
        { id = "to_climb", text = "Climb straight ahead at 68 knots. Flaps stay at T/O up to 400 ft.", fast = true,
          coach = function(d) if since() > 6 then watch_speed(d, 58, 82) end if d.hrw > 60 and abs(w180(d.trk - RW.crs)) > 12 then remark("swing", 12) end end, done = function(d) return d.hrw > 400 end },
    }
    for _, s in ipairs(t) do if text and text[s.id] then s.text = text[s.id] end end
    return t
end
function add(list) for _, s in ipairs(list) do STEPS[#STEPS + 1] = s end end

-- ------------------------------------------------------------------ main loop
local lost_t
local function tick()
    local d = sample()
    if not d then
        lost_t = (lost_t or 0) + 1
        if lost_t > 30 and not OVER then OVER = true; show(LINES.crash.text, 60, true) end
        return
    end
    lost_t = 0
    VARS.spd, VARS.alt, VARS.bnk = floor(d.ias + 0.5), floor(d.alt / 10 + 0.5) * 10, floor(abs(d.bank) + 0.5)
    landing_tick(d)
    if OVER or not S then return end
    if each_tick then each_tick(d) end
    if S.tick then S.tick(d) end
    if S.coach then S.coach(d) end
    local now = timer.getTime()
    local ok = S.done and S.done(d)
    if ok then S.ok_since = S.ok_since or now else S.ok_since = nil end
    local read = S.fast or now >= S.read_at
    if (ok and read and now - S.ok_since >= (S.hold or 0)) or (S.max and since() > S.max) then return next_step(d) end
    if S.hint and S.times < 3 and now - S.told > S.hint and now > free_at then S.told, S.times = now, S.times + 1; instruct()
    elseif S.live and now - S.told > 8 and now > free_at then S.told = now; show(MARK .. fmt(S.text), 900, true) end            -- (numbers in the text kept up to date)
end

function begin()
    VARS = VARS or {}
    local d = sample()
    if not d then return false end
    if not d.air then GEAR_H = GEAR_H + d.h; d = sample() end
    world.addEventHandler({ onEvent = function(_, e)
        if OVER or not e or not e.initiator then return end
        local ok, n = pcall(function() return e.initiator:getName() end)
        if ok and n == UNIT and (e.id == world.event.S_EVENT_CRASH or e.id == world.event.S_EVENT_PILOT_DEAD or e.id == world.event.S_EVENT_DEAD) then
            OVER = true; highlight(); show(LINES.crash.text, 60, true)
        end
    end })
    pcall(function()
        missionCommands.addCommand("Show the instruction again", nil, function() if S then instruct() end end)
        missionCommands.addCommand("Skip this step", nil, function() local n = sample(); if S and n and STEPS[step_no + 1] then next_step(n) end end)
    end)
    lesson(d)
    start_step(1, d)
    timer.scheduleFunction(function(_, t)
        local ok, err = pcall(tick)
        if not ok and env and env.error then env.error("DA20 lesson: " .. tostring(err)) end
        return t + 0.1
    end, nil, timer.getTime() + 0.1)
    return true
end
