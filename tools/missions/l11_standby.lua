MISSION = {
    file = "11_standby_instruments", title = "The G500 fails: standby instruments", base = "senaki", start = "air", hour = 16,
    air = { x = -279886, z = 624207, alt = 2500, hdg = 94.7, kt = 95 }, route = "none", use = "pattern",
    wx = { clouds = "Overcast1", base = 1300 },
    text = "Twelve miles west of Senaki, the G500 loses its horizon, airspeed and altitude. You fly on with the three standby instruments and the magnetic compass: straight and level, turns, a descent, and the landing on runway 09.\n\n" ..
           "Height and heading without the G500, the turns and the landing get points. Time: about 11 minutes.",
}
function lesson(d)
    use_runway("senaki", 94.7); pattern_setup()
    local var = w180(RW.crs - RW.mag)                       -- magnetic variation
    SI = { n = 0, alt = 0, hdg = 0, tn = 0, th = 0, bk = 0 }
    LINES.si_hdg = { text = "Look at the compass: {cmp}. We want {fin}." }
    LINES.si_off_l = { text = "The runway is more to the right: turn right 10 degrees." }
    LINES.si_off_r = { text = "The runway is more to the left: turn left 10 degrees." }
    each_tick = function(d) VARS.cmp = hdg3(d.hdg - var); VARS.nm = string.format("%.1f", math.max(0, -d.along) / NM) end
    local function level(d) if since() > 8 then if d.alt < VARS.want - 170 then remark("low", 14) elseif d.alt > VARS.want + 200 then remark("high", 14) elseif math.abs(w180(d.hdg - RW.crs)) > 14 then remark("si_hdg", 14) end end end
    local function turn(id, text, mag)
        return { id = id, text = text, hint = 40, fast = true, hold = 2,
          coach = function(d) if math.abs(d.bank) > 28 then remark("bank", 6) end if d.alt < VARS.want - 200 then remark("low", 12) elseif d.alt > VARS.want + 230 then remark("high", 12) end end,
          done = function(d) return math.abs(w180(d.hdg - var - mag)) < 16 and math.abs(d.bank) < 7 end,
          leave = function(d) SI.tn = SI.tn + 1; SI.th = SI.th + math.abs(w180(d.hdg - var - mag)); SI.bk = SI.bk + math.min(200, math.abs(d.alt - VARS.want)) end }
    end
    VARS.want = 2500
    add({
    { id = "si_intro", text = "We are 12 miles west of Senaki, below the clouds. Runway {rwy} is straight ahead.\nKeep heading {fin}, 2500 ft and 95 knots, and trim.", hold = 6, done = function() return true end },
    { id = "si_fail", text = "Red crosses: the G500 has lost its horizon, airspeed and altitude. Fly the aeroplane first: wings level!\nUse the standby instruments in the middle of the panel: airspeed, horizon and altimeter. The heading is on the compass, above the panel.\nIts breakers AHRS and ADC have popped: leave them out.",
      enter = function() setflag_fail(802) end, max = 14, done = function() return false end },
    { id = "si_level", text = "Keep 2500 ft, 95 knots and heading {fin} with them for a while.\nThe horizon in the middle, then altimeter, horizon, compass, horizon, airspeed.", max = 45, coach = level,
      tick = function(d) if since() > 5 then SI.n = SI.n + 1; SI.alt = SI.alt + math.min(400, math.abs(d.alt - 2500)); SI.hdg = SI.hdg + math.min(40, math.abs(w180(d.hdg - RW.crs))) end end, done = function() return false end,
      leave = function() local n = math.max(1, SI.n); points("Straight and level", 100 * (0.5 * ramp(SI.alt / n, 40, 250) + 0.5 * ramp(SI.hdg / n, 3, 18)), string.format("%d ft and %d degrees off on average", SI.alt / n, SI.hdg / n)) end },
    turn("si_t1", "Turn right to 130, with 15 degrees of bank on the standby horizon. Keep 2500 ft.\nThat makes 3 degrees a second: count 14 seconds, wings level, let the compass settle and correct. In a turn it is wrong: towards the south it runs ahead.", 130),
    turn("si_t2", "Good. Now left, to 050, again with 15 degrees of bank: 80 degrees, 27 seconds.\nTowards the north the compass lags behind.", 50),
    turn("si_t3", "And right again, back to {fin}: 13 seconds.", RW.mag),
    { id = "si_down", text = "Descend to 1500 ft: about 1900 rpm and 90 knots.\nThere is no needle for the rate now. Count: the altimeter should lose about 80 ft in 10 seconds.", hl = { "PNT_THROTTLE" }, hint = 60, fast = true,
      enter = function() local n = math.max(1, SI.tn); points("Turns", 100 * (0.5 * ramp(SI.th / n, 5, 18) + 0.5 * ramp(SI.bk / n, 40, 200)), string.format("%d degrees and %d ft off on average", SI.th / n, SI.bk / n)); VARS.want = 1500 end,
      coach = function(d) if d.vs < -950 then remark("si_rate", 8) end if d.ias > 118 then remark("fast") elseif d.ias < 70 then remark("slow") end end, done = function(d) return d.alt < 1600 end },
    { id = "si_find", text = "Level off at 1500 ft. Runway {rwy} is straight ahead, {nm} NM. The GNS 430 still works: its map shows you the way.", live = true,
      coach = function(d) if since() > 8 then if d.along < -3000 and math.abs(d.cross) > 350 and math.abs(d.cross + (-d.along) * math.tan(math.rad(w180(d.trk - RW.crs)))) > 350 then remark(d.cross < 0 and "si_off_l" or "si_off_r", 16) elseif d.alt < 1300 then remark("low", 14) elseif d.alt > 1750 then remark("high", 14) end end end,
      done = function(d) return d.along > -7300 end },
    { id = "si_final", text = "Four miles. Fuel pump on, landing light on, flaps T/O, and descend with 70 knots on the standby airspeed indicator.", hl = { "PNT_FUELPUMP", "PNT_LAND", "PNT_FLAPS", "PNT_THROTTLE" }, hint = 40, fast = true,
      enter = function() arm_landing() end, coach = function(d) if since() > 12 then watch_final(d) end end, done = function(d) return d.along > -2600 end },
    })
    LINES.si_rate = { text = "Too fast down: add a little power." }
    for _, s in ipairs(pattern_steps({ tp_ldgflap = "Flaps LDG (below 78 knots). 55 to 60 knots on the standby airspeed indicator: it is the only one you have.\nPitch for speed, throttle for the glide path." })) do
        if s.id == "tp_ldgflap" or s.id == "tp_flare" or s.id == "tp_roll" then add({ s }) end
    end
    add({ { id = "si_end", text = "{result}\n\nLesson complete. That was the last one: you know this aircraft now!", enter = function(d) score_landing(); finish(d) end } })
end
function setflag_fail(n) trigger.action.setUserFlag(tostring(n), 1) end
