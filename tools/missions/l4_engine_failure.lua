MISSION = {
    file = "4_engine_failure_after_takeoff", title = "Engine failure after take-off", base = "senaki", start = "runway", hour = 10, failure = true,
    text = "A normal take-off from Senaki-Kolkhi, but the engine stops somewhere between 400 and 700 ft.\n\n" ..
           "Nose down at once, 60 knots, and land straight ahead: on what is left of the runway, or on the field behind it. Do not turn back.\n\n" ..
           "You get points for the speed and for the touchdown. Time: about 4 minutes.",
}
function lesson(d)
    use_runway("senaki", d.hdg)
    add({ { id = "ef_intro", text = "A normal take-off from runway {rwy}, but be ready: the engine will fail in the climb.\nSay it to yourself before every take-off: engine stops, nose down, 60 knots, land ahead.", enter = function() VARS.rwy = RW.name end, done = function() return true end } })
    add(takeoff_steps())
    STEPS[#STEPS].enter = function(d) FAIL_AT = 420 + math.floor((math.abs(d.x) * 1000 + math.abs(d.z) * 777 + d.t * 1313) % 260) end      -- (different every time)
    STEPS[#STEPS].done = function(d) return d.hrw > FAIL_AT end          -- (the climb goes on until the failure)
    add({
    { id = "ef_fail", text = "ENGINE FAILURE! Nose down, 60 knots. Land straight ahead.", fast = true, enter = function(d) engine_fail(); arm_landing(); EF = { t = 0, good = 0, slow = 99, turn = 0 } end,
      tick = ef_watch, coach = function(d) if since() > 5 and d.agl > 60 then watch_speed(d, 53, 74); if math.abs(w180(d.trk - RW.crs)) > 70 then remark("ef_turn") end end end, done = function(d) return d.agl < 130 end },
    { id = "ef_low", text = "Flaps LDG when you are sure of your landing place. Hold it off, and touch down as slowly as you can.", hl = { "PNT_FLAPS" }, fast = true, tick = ef_watch, done = function() return touched() end },
    { id = "ef_roll", text = "Down. Hold the nose up, and brake gently.", fast = true, done = function(d) return d.gs < 4 end },
    { id = "ef_end", text = "{result}\n\nLesson complete. In a real one: fuel shut-off closed, ignition off, master off, and out.",
      enter = function(d) points("Speed in the glide", 100 * (EF.t > 0 and EF.good / EF.t or 0), string.format("slowest %d knots", EF.slow)); score_landing(true); finish(d) end },
    })
    LINES.ef_turn = { text = "Do not turn back: you are too low for it. Pick a field ahead." }
end
function ef_watch(d) if d.agl > 60 and since() > 3 or S.id == "ef_low" and d.agl > 60 then EF.t = EF.t + 1; if d.ias > 53 and d.ias < 74 then EF.good = EF.good + 1 end EF.slow = math.min(EF.slow, d.ias) end end
