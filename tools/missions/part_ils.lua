-- the ILS approach to runway 13 of Batumi (lessons with use = "ils"). text = { step id = another text }
GSX = { x = -355396.8, z = 616600.5, y = 10 }       -- glide slope antenna
LOC = { x = -356584.8, z = 618472.4 }               -- localizer antenna
function ils(d)                  -- distance to touchdown (m), degrees right of the localizer, degrees above the 3 degree glide slope
    local c = math.rad(125.585); local dx, dz = d.x - LOC.x, d.z - LOC.z
    local back = -(dx * math.cos(c) + dz * math.sin(c)); local r = -dx * math.sin(c) + dz * math.cos(c)
    local gx, gz = d.x - GSX.x, d.z - GSX.z
    local s = -(gx * math.cos(c) + gz * math.sin(c))
    return s, math.deg(math.atan2(r, math.max(300, back))), math.deg(math.atan2(d.y - GSX.y, math.max(200, s))) - 3.0
end
function ils_steps(text)
    use_runway("batumi", 125.6)
    IT = { n = 0, loc = 0, gs = 0 }
    LINES.il_right = { text = "Localizer: you are right of it. Fly left, 5 degrees." }
    LINES.il_left = { text = "Localizer: you are left of it. Fly right, 5 degrees." }
    LINES.il_high = { text = "Above the glide slope: a little less power." }
    LINES.il_low = { text = "Below the glide slope: a little more power." }
    local function lv(d) if since() > 10 then if d.alt < 2200 then remark("low", 20) elseif d.alt > 2850 then remark("high", 20) end end end
    local function track(d) local s, l, g = ils(d); IT.n = IT.n + 1; IT.loc = IT.loc + math.min(5, math.abs(l)); IT.gs = IT.gs + math.min(2, math.abs(g)); VARS.nm = string.format("%.1f", s / NM) end
    local function needles(d) local s, l, g = ils(d)
        if since() > 6 and s > 900 then
            local off = w180(d.trk - 125.6)
            if l > 0.8 and off > -4 then remark("il_right", 11) elseif l < -0.8 and off < 4 then remark("il_left", 11) elseif g > 0.45 then remark("il_high", 11) elseif g < -0.45 then remark("il_low", 9) end
            if d.ias < 60 then remark("slow") end
        end end
    local t = {
    { id = "il_tune", text = "Tune the ILS, 110.30. Click the small left knob of the GNS 430W for the VLOC window,\nset 110.30 with both left knobs (mouse wheel), then press the lower <-> key.",
      hl = { "PNT_GNS_KNOB_OUT", "PNT_GNS_KNOB_IN", "PNT_GNS_NAVFLIP" }, hint = 45, coach = lv, done = function() return C("nav_ilu") end },
    { id = "il_ident", text = "Identify it: NAV1 on the audio panel.\nI is  short-short,  L is  short-long-short-short,  U is  short-short-long.", hl = { "PNT_GMA_NAV1" }, hint = 30, hold = 8, coach = lv, done = function() return C("nav_sel") end },
    { id = "il_cdi", text = "Press CDI on the GNS 430W for VLOC. The G500 sets the course by itself: 119.", hl = { "PNT_GNS_CDI" }, hint = 30, coach = lv, done = function() return C("vloc") end },
    { id = "il_int", text = "Wait for the localizer. When the needle comes in from the side, turn left to heading 119 and keep it in the middle.", hint = 60, coach = lv,
      done = function(d) local s, l = ils(d); return math.abs(l) < 1.2 and math.abs(w180(d.trk - 125.6)) < 20 end },
    { id = "il_before", text = "On the localizer. Now prepare for the descent: fuel pump on, mixture rich, landing light on, slow down to 80 knots.\nThe glide slope is still above us: its diamond comes down.",
      hl = { "PNT_FUELPUMP", "PNT_MIXTURE", "PNT_LAND", "PNT_THROTTLE" }, coach = function(d) local s, l = ils(d); if since() > 8 then if l > 0.9 then remark("il_right", 12) elseif l < -0.9 then remark("il_left", 12) end end end,
      done = function(d) local s, l, g = ils(d); return g > -0.30 end },
    { id = "il_gs", text = "Glide slope! Flaps T/O, throttle about 1700 rpm. Follow both needles down at 80 knots, about 430 ft per minute.\n{nm} NM to go.", live = true,
      hl = { "PNT_FLAPS", "PNT_THROTTLE" }, fast = true, tick = track, coach = needles, done = function(d) return d.hrw < 1000 end },
    { id = "il_1000", text = "1000 ft. Small corrections. Look out for the runway lights.", fast = true, tick = track, coach = needles, enter = function() arm_landing() end, done = function(d) return d.hrw < 300 end },
    { id = "il_min", text = "Minimum! Runway in sight: land. Flaps LDG, 55 to 60 knots. Not in sight: full throttle and climb.", hl = { "PNT_FLAPS" }, fast = true,
      enter = function() points("On the needles", 100 * (0.5 * ramp(IT.loc / math.max(1, IT.n), 0.25, 2.0) + 0.5 * ramp(IT.gs / math.max(1, IT.n), 0.12, 0.7)), string.format("localizer %.1f, glide slope %.2f degrees off on average", IT.loc / math.max(1, IT.n), IT.gs / math.max(1, IT.n))) end,
      coach = function(d) if since() > 5 and d.hrw > 60 then watch_speed(d, 49, 82) end end, done = function(d) return touched() end },
    { id = "il_roll", text = "Down. Keep straight, and brake gently.", fast = true, done = function(d) return d.gs < 6 end },
    }
    for _, s in ipairs(t) do if text and text[s.id] then s.text = text[s.id] end end
    return t
end
