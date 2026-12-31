MISSION = {
    file = "9_night_pattern", title = "Traffic pattern at night", base = "kutaisi", start = "runway", hour = 22,
    wx = { clouds = "LightScattered1", base = 3000, date = { 2026, 5, 31 } },
    text = "One left-hand traffic pattern at Kutaisi, one and a half hours after sunset, with a full moon.\n\n" ..
           "There is not much of a horizon outside: after take-off you fly by the G500, and on final the shape of the runway lights tells you if you are too high or too low.\n\n" ..
           "The height you keep on downwind and the landing get points. Time: about 9 minutes.",
    route = "pattern", use = "pattern", altsel = 1150,
}
function lesson(d)
    use_runway("kutaisi", d.hdg); pattern_setup()
    VARS.pat = math.floor((RW.y / FT + PAT.alt) / 50 + 0.5) * 50
    VARS.field = math.floor(RW.y / FT / 10 + 0.5) * 10
    NH = { n = 0, sum = 0 }
    each_tick = function(d) if S.id == "tp_checks" or S.id == "tp_abeam" then NH.n = NH.n + 1; NH.sum = NH.sum + math.min(500, math.abs(d.hrw - PAT.alt)) end end
    add({
    { id = "nt_intro", text = "Good evening. You are lined up on runway {rwy} at Kutaisi, engine running.\nWe fly one left-hand pattern at 1000 ft above the airfield, which is {pat} ft on the altimeter, and land.", done = function() return true end },
    { id = "nt_panel", text = "First the light inside: turn the instrument light knob until you can just read everything. Too bright, and you see nothing outside.\nThe G500 dims itself; its MENU key lets you correct it.",
      hl = { "PNT_INSTLT" }, hint = 30, done = function() return C("inst_lt") end },
    { id = "nt_lights", text = "Then the lights outside: position lights, strobe lights and landing light on.", hl = { "PNT_NAV", "PNT_STROBE", "PNT_LAND" }, hint = 25, done = function() return C("nav_lt") and C("strobe") and C("land_lt") end },
    })
    add(takeoff_steps({
        to_climb = "It is dark ahead: do not look for the horizon, fly the G500. Nose 7 degrees up, wings level, 68 knots, and see that the altitude goes up.",
    }))
    add(pattern_steps({
        tp_flapup = "Flaps up (CRUISE), and 75 knots. Keep looking at the G500, and outside only for a moment at a time.",
        tp_xwind = "Look left. Any lights of other aircraft? Turn left to heading {xw}, not more than 20 degrees of bank, still climbing.",
        tp_xwind2 = "Keep climbing to {pat} ft.",
        tp_downwind = "Turn left onto downwind: heading {dw}. The two rows of runway lights must be parallel to you, on your left.",
        tp_level = "Level off at {pat} ft. Throttle back to about 2300 rpm, and trim until the stick is light.",
        tp_checks = "Downwind checks: fuel pump on, mixture rich, landing light on.",
        tp_abeam = "Keep {pat} ft. Wait until you are abeam the first lights of runway {rwy}.",
        tp_base = "The runway lights are 45 degrees behind your shoulder. Turn left onto base: heading {base}. Watch the bank on the G500.",
        tp_base2 = "65 knots. Look for the runway lights, and be ready for the last turn.",
        tp_final = "Turn left onto final: heading {fin}. Between the two rows of lights is your runway.",
        tp_ldgflap = "Flaps LDG, 55 to 60 knots. Look at the shape of the lights: long and narrow means too high, short and wide means too low.\nIt is easy to be too low at night: check the altimeter too, the airfield is at {field} ft.",
        tp_flare = "Do not stare into the landing light: look at the far end of the runway. When the lights on both sides seem to rise up to your eyes, throttle idle and hold it off.",
    }))
    add({ { id = "nt_end", text = "{result}\n\nLesson complete. Well done, that was not an easy one.",
      enter = function(d)
          local a = NH.sum / math.max(1, NH.n)
          points("Height on downwind", 100 * ramp(a, 50, 250), string.format("%d ft off on average", math.floor(a + 0.5)))
          score_landing(); finish(d)
      end } })
end
