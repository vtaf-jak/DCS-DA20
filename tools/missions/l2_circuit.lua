MISSION = {
    file = "2_traffic_pattern", title = "Take-off, traffic pattern and landing", base = "senaki", start = "runway", hour = 10,
    text = "One left-hand traffic pattern at 1000 ft around Senaki-Kolkhi, from take-off to landing.\n\n" ..
           "You start on the runway with the engine running. The instructor tells you when to turn, how fast to fly and corrects you on final. The pattern is drawn on the F10 map.\n\n" ..
           "Rotate 44 knots, climb 68 (flaps T/O) and 75 (flaps up), final 55 knots.\nYour landing gets points. Time: about 8 minutes.",
    route = "pattern", use = "pattern", altsel = 1000,
}
function lesson(d)
    use_runway("senaki", d.hdg); pattern_setup()
    add({ { id = "tp_intro", text = "You are lined up on runway {rwy} at Senaki, engine running.\nWe fly one left-hand pattern at 1000 ft and land. The F10 map shows the pattern.", done = function() return true end } })
    add(takeoff_steps())
    add(pattern_steps())
    add({ { id = "tp_end", text = "{result}\n\nLesson complete. For another pattern: flaps T/O, back to the start of the runway, or fly the mission again.",
      enter = function(d) score_landing(); finish(d) end } })
end
