MISSION = {
    file = "7_ils_approach", title = "ILS approach into Batumi", base = "batumi", start = "air", hour = 11,
    air = { x = -340116, z = 600285, alt = 2500, hdg = 156, kt = 95, leg = 5556 }, route = "none", use = "ils",
    text = "An instrument approach to runway 13 of Batumi: tune the ILS 110.30, identify it (ILU), catch the localizer over the sea at 2500 ft, follow the glide slope down to 200 ft, and land.\n\n" ..
           "Your average distance from the needles and the landing get points.\n\nClear weather here: the mission \"ILS approach in cloud and rain\" is the same approach the hard way.\nTime: about 10 minutes.",
}
function lesson(d)
    add({ { id = "il_intro", text = "We are over the sea at 2500 ft, 12 miles from Batumi. Keep heading 150, 2500 ft and 95 knots.\nThe ILS leads us down to runway 13.", done = function() return true end } })
    add(ils_steps())
    add({ { id = "il_end", text = "{result}\n\nLesson complete. Next: a landing with the wind from the side.", enter = function(d) score_landing(); finish(d) end } })
end
