MISSION = {
    file = "5_landing_without_engine", title = "Landing without engine", base = "senaki", start = "air", hour = 10, failure = true,
    air = { x = -284600, z = 644800, alt = 3500, hdg = 95, kt = 90 },
    text = "The engine stops at 3500 ft next to Senaki-Kolkhi. Glide at 73 knots, try to restart it, and land on the runway without power.\n\n" ..
           "The DA20 glides about 11 times its height: from 3000 ft, 5 nautical miles.\nAim for 1000 ft on downwind, abeam the point where you want to land. Use flaps only when you are sure to reach the runway.\n\n" ..
           "Either direction of the runway is fine. Time: about 7 minutes.",
}
function lesson(d)
    use_runway("senaki", 94.7)
    add({
    { id = "fl_intro", text = "We are at 3500 ft. The airfield of Senaki is ahead, on the left. Find the runway: you will need it in a moment.", done = function() return since() > 13 end },
    { id = "fl_fail", text = "The engine has stopped! Best glide: 73 knots. Trim for it.", hl = { "PNT_TRIM_SW" }, fast = true, hold = 3, hint = 20,
      enter = function(d) engine_fail(); arm_landing() end, coach = function(d) if since() > 8 then watch_speed(d, 65, 84) end end, done = function(d) return since() > 5 and d.ias > 64 and d.ias < 84 end },
    { id = "fl_turn", text = "Turn towards the runway now, and stay close to it.", fast = true, hint = 25, coach = glide_watch,
      done = function(d) return math.abs(w180(to_field(d) - d.hdg)) < 35 or field_dist(d) < 1400 end },
    { id = "fl_restart", text = "Try a restart: fuel shut-off open, mixture rich, fuel pump on, alternate air ON, ignition BOTH.",
      hl = { "PNT_FUEL_VALVE", "PNT_MIXTURE", "PNT_FUELPUMP", "PNT_ALT_AIR", "PNT_IGNITION" }, hint = 30, max = 60, coach = glide_watch, done = function() return C("valve_open") and C("rich") and C("pump")  and C("alt_air") end },
    { id = "fl_no", text = "It does not start. Forget the engine and fly the aircraft.\nLose height near the runway, and be at 1000 ft on downwind, abeam your landing point.", hint = 90, coach = glide_watch, done = function(d) return d.hrw < 1050 end },
    { id = "fl_key", text = "1000 ft. Turn base and final when it looks right: rather a little too high than too low.", fast = true, coach = glide_watch,
      done = function(d) return d.hrw < 420 or lined_up(d) end },
    { id = "fl_final", text = "Sure to reach it? Then flaps T/O and LDG, 55 to 60 knots.", hl = { "PNT_FLAPS" }, fast = true, coach = function(d) if since() > 6 then watch_speed(d, 49, 80) end end,
      done = function(d) return d.agl < 40 end },
    { id = "fl_flare", text = "Hold it off.", fast = true, done = function() return touched() end },
    { id = "fl_roll", text = "Down. Let it roll, and brake gently.", fast = true, done = function(d) return d.gs < 5 end },
    { id = "fl_end", text = "{result}\n\nLesson complete.", enter = function(d)
        use_runway("senaki", LD.td.hdg)                          -- (landed in either direction)
        local x, z = LD.td.along, LD.td.cross
        if RW.name == "27" then LD.td.along, LD.td.cross = RW.len - x, -z end
        local on = math.abs(LD.td.cross) < 40 and LD.td.along > -30 and LD.td.along < RW.len
        points("Reached the runway", on and 100 or 100 * ramp(math.max(math.abs(LD.td.cross), -LD.td.along, LD.td.along - RW.len), 40, 1500), on and "yes" or "no: outside")
        score_landing(not on); finish(d) end },
    })
    LINES.fl_far = { text = "You are getting far from the runway for your height. Turn towards it." }
end
function field_dist(d) local dx, dz = RW.x - d.x, RW.z - d.z; return math.sqrt(dx * dx + dz * dz) end
function to_field(d) return w360(math.deg(math.atan2(RW.z - d.z, RW.x - d.x))) end
function lined_up(d) return math.abs(d.cross) < 200 and math.min(math.abs(w180(d.hdg - RW.crs)), math.abs(w180(d.hdg - RW.crs - 180))) < 20 end
function glide_watch(d) if since() > 6 then watch_speed(d, 62, 88) end if math.max(0, field_dist(d) - 900) > d.hrw * FT * 7.5 then remark("fl_far", 12) end end
