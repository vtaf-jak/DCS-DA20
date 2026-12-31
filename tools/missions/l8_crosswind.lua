MISSION = {
    file = "8_crosswind", title = "Landing with a crosswind", base = "senaki", start = "runway", hour = 15,
    wx = { clouds = "Scattered1", base = 1800, wind = { from = 82, ms = 5 } },
    text = "One left-hand traffic pattern at Senaki-Kolkhi with about 10 knots of wind straight across the runway, a little more in the pattern.\n\n" ..
           "You learn to take off with the stick into the wind, to let the nose point into the wind in the pattern and on final (crab), and to straighten it just before the wheels touch (one wing low).\n\n" ..
           "The landing gets points, and so does how straight the wheels meet the runway. Time: about 8 minutes.",
    route = "pattern", use = "pattern", altsel = 1000,
}
function lesson(d)
    use_runway("senaki", d.hdg); pattern_setup()
    -- which side the wind really comes from (it blows towards w)
    local w = { x = 0, y = 0, z = 0 }
    pcall(function() w = atmosphere.getWind({ x = d.x, y = d.y + 10, z = d.z }) end)
    local c = math.rad(RW.crs)
    local right = -w.x * math.sin(c) + w.z * math.cos(c)                  -- towards the right: the wind comes from the left
    VARS.wind = math.max(5, math.floor(math.sqrt(w.x * w.x + w.z * w.z) / KT + 0.5))
    VARS.side, VARS.lee = right > 0 and "left" or "right", right > 0 and "right" or "left"
    VARS.basew = right > 0 and "The wind is behind you now and hurries you along: start the last turn early." or "The wind is on your nose now: this leg takes longer than usual."
    add({ { id = "xw_intro", text = "Runway {rwy} at Senaki, engine running. The wind comes from the {side}, about {wind} knots, straight across the runway.\nWe fly one left-hand pattern at 1000 ft and land.", done = function() return true end } })
    add(takeoff_steps({
        to_config = "Flaps to T/O, fuel pump on, mixture full rich.\nThen hold the stick to the {side}, into the wind, so that the wind cannot lift that wing.",
        to_power = "Stick to the {side}. Open the throttle smoothly, all the way, and keep straight with the rudder: the nose wants to turn into the wind.\nTake the stick back to the middle little by little as the speed builds up.",
        to_rotate = "50 knots, a little more than usual: lift off cleanly, so that it does not skip sideways on its wheels.",
        to_climb = "Now let the nose point a few degrees to the {side}, into the wind, wings level: that way you stay on the centre line. 68 knots.",
    }))
    add(pattern_steps({
        tp_downwind = "Turn left onto downwind, parallel to the runway: heading {dw}, and about 10 degrees into the wind, to the {lee}.",
        tp_abeam = "Keep 1000 ft and the same distance from the runway. Closer or further away? Change the angle into the wind.\nWait until you are abeam the numbers of runway {rwy}.",
        tp_base = "Turn left onto base: heading {base}. {basew}",
        tp_final = "Turn left onto final: runway heading {fin}, and then the nose about 10 degrees to the {side}, into the wind. Wings level, and no drift: this is the crab.",
        tp_ldgflap = "Flaps LDG (below 78 knots), 60 knots. Keep the crab all the way down: the runway is not straight ahead of the nose, but you must fly straight towards it.",
        tp_flare = "Throttle idle. Now straighten the nose with the {lee} rudder, and lower the {side} wing just enough that it does not drift.\nThe {side} wheel touches first.",
        tp_roll = "Down. Stick to the {side} again, more and more as it slows down. Keep straight, and brake gently.",
    }, { tp_flare = function(d)
        if d.hrw < 15 and math.abs(w180(d.hdg - RW.crs)) > 5 then remark("xw_nose", 4) elseif d.hrw < 15 and math.abs(d.cross) > 9 then remark(d.cross < 0 and "left" or "right", 4) end
    end }))
    LINES.xw_nose = { text = "Straighten the nose!" }
    add({ { id = "xw_end", text = "{result}\n\nLesson complete. It gets easier every time: fly it again, or set a stronger wind in the Mission Editor.",
      enter = function(d)
          local t = LD.td
          score_landing()
          local a = math.abs(w180(t.trk - t.hdg))
          points("Wheels straight", 100 * ramp(a, 1.5, 9), string.format("the nose was %d degrees off the way you moved", math.floor(a + 0.5)))
          finish(d)
      end } })
end
