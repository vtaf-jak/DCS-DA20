MISSION = {
    file = "10_ils_in_rain", title = "ILS approach in cloud and rain", base = "batumi", start = "air", hour = 11,
    air = { x = -340116, z = 600285, alt = 2500, hdg = 156, kt = 95, leg = 5556 }, route = "none", use = "ils",
    wx = { clouds = "OvercastAndRain1", base = 430, wind = { from = 35, ms = 3 } },
    text = "The instrument approach to runway 13 of Batumi in real weather: rain, cloud down to about 1400 ft, and the wind from the right.\n\n" ..
           "Fly the ILS before this one: here the instructor explains less. ILS 110.30, identification ILU, final course 119, 2500 ft, minimum 200 ft.\n\n" ..
           "Your average distance from the needles and the landing get points. Time: about 10 minutes.",
}
function lesson(d)
    add({
    { id = "ra_intro", text = "2500 ft over the sea, 12 miles from Batumi, in cloud and rain. From now on we look at the instruments only.\nKeep heading 150, 2500 ft and 95 knots, wings level.", done = function() return true end },
    { id = "ra_scan", text = "Your eyes always go back to the horizon of the G500: horizon, altitude, horizon, heading, horizon, speed.\nWhat your body feels in cloud is often wrong. Trim until you can let go.", hl = { "PNT_TRIM_SW" }, max = 12,
      coach = function(d) if math.abs(d.bank) > 12 then remark("ra_bank", 8) elseif d.alt < 2250 then remark("low", 15) elseif d.alt > 2800 then remark("high", 15) end end, done = function() return false end },
    })
    LINES.ra_bank = { text = "Watch the bank: {bnk} degrees. Wings level." }
    add(ils_steps({
        il_tune = "Tune the ILS, 110.30, on the GNS 430W, and make it active with the lower <-> key.",
        il_ident = "Identify it: NAV1 on the audio panel. ILU:  short-short,  short-long-short-short,  short-short-long.",
        il_int = "Wait for the localizer, then turn left to about 119, and a few degrees more to the right for the wind. Do not chase the needle: small turns, then wait.",
        il_gs = "Glide slope! Flaps T/O, about 1700 rpm, 80 knots, about 430 ft per minute. Both needles in the middle.\n{nm} NM to go.",
        il_1000 = "1000 ft: we should be out of the cloud. The rain makes the runway hard to see: stay on the needles, and look up only for a moment.",
        il_min = "Minimum! Runway in sight: land. Flaps LDG, 55 to 60 knots, the nose straight before you touch. Not in sight: full throttle and climb.",
        il_roll = "Down. The runway is wet: keep straight, and brake very gently.",
    }))
    add({ { id = "ra_end", text = "{result}\n\nLesson complete. That was real instrument flying.", enter = function(d) score_landing(); finish(d) end } })
end
