-- a left-hand traffic pattern from take-off to landing (lessons with use = "pattern"). text = { step id = another text }
PAT = { alt = 1000, wide = 1500, long = 1700 }         -- pattern height (ft), downwind distance and base leg distance (m)
-- the lines of the pattern on the F10 map, and the headings for the texts
function pattern_setup()
    VARS.rwy, VARS.xw, VARS.dw, VARS.base, VARS.fin = RW.name, hdg3(RW.mag - 90), hdg3(RW.mag + 180), hdg3(RW.mag + 90), hdg3(RW.mag)
    -- the flight plan of the mission is made for the first runway name; turned round for the other one
    for _, r in pairs(RUNWAYS) do if r.base == RW.field and r.names[1] ~= RW.name then trigger.action.setUserFlag("803", 1) end end
    local L = RW.len
    local c = { { -PAT.long, 0 }, { L + 600, 0 }, { L + 600, -PAT.wide }, { -PAT.long, -PAT.wide }, { -PAT.long, 0 } }
    for i = 1, 4 do local x1, z1 = rw_point(c[i][1], c[i][2]); local x2, z2 = rw_point(c[i + 1][1], c[i + 1][2]); draw_line(x1, z1, x2, z2) end
end
function pattern_steps(text, coach)
    local L = RW.len
    local t = {
    { id = "tp_flapup", text = "400 ft: flaps up (CRUISE), and 75 knots.", hl = { "PNT_FLAPS" }, hint = 15, coach = function(d) if since() > 5 then watch_speed(d, 62, 92) end end,
      done = function(d) return C("flap_up") and d.hrw > 650 and d.along > L * 0.75 end },
    { id = "tp_xwind", text = "Look left. Clear? Turn left to heading {xw}, 20 to 25 degrees of bank, still climbing.", hint = 25, fast = true,
      coach = function(d) if math.abs(d.bank) > 38 then remark("bank") end watch_speed(d, 62, 95) end, done = function(d) return math.abs(w180(d.trk - RW.crs + 90)) < 22 end },
    { id = "tp_xwind2", text = "Keep climbing to 1000 ft.", fast = true, coach = function(d) watch_speed(d, 62, 98) end,
      done = function(d) return d.cross < -(PAT.wide - 480) end },
    { id = "tp_downwind", text = "Turn left onto downwind: heading {dw}, parallel to the runway.", hint = 25, fast = true,
      coach = function(d) if math.abs(d.bank) > 38 then remark("bank") end end, done = function(d) return math.abs(w180(d.trk - RW.crs - 180)) < 15 end },
    { id = "tp_level", text = "Level off at 1000 ft. Throttle back to about 2300 rpm, and trim until the stick is light.",
      hl = { "PNT_THROTTLE", "PNT_TRIM_SW" }, hint = 30, coach = function(d) pattern_alt(d) end, done = function(d) return math.abs(d.hrw - PAT.alt) < 170 and math.abs(d.vs) < 400 or d.along < 500 end },
    { id = "tp_checks", text = "Downwind checks: fuel pump on, mixture rich, landing light on.", hl = { "PNT_FUELPUMP", "PNT_MIXTURE", "PNT_LAND" }, hint = 20,
      coach = function(d) pattern_alt(d) end, done = function(d) return C("pump") and C("rich") and C("land_lt") or d.along < 60 end },
    { id = "tp_abeam", text = "Keep 1000 ft. Wait until you are abeam the numbers of runway {rwy}.", coach = function(d) pattern_alt(d) end, done = function(d) return d.along < 120 end },
    { id = "tp_descend", text = "Abeam the numbers: throttle back to 1500 rpm, flaps T/O. Hold 70 knots and let it descend.", hl = { "PNT_THROTTLE", "PNT_FLAPS" }, fast = true,
      done = function(d) return d.along < -(PAT.long - 330) end },
    { id = "tp_base", text = "The runway is 45 degrees behind your shoulder. Turn left onto base: heading {base}.", hint = 25, fast = true,
      coach = function(d) if math.abs(d.bank) > 38 then remark("bank") end watch_speed(d, 58, 90) end, done = function(d) return math.abs(w180(d.trk - RW.crs - 90)) < 22 end },
    { id = "tp_base2", text = "65 knots. Look for the runway, and be ready for the last turn.", fast = true, coach = function(d) watch_speed(d, 56, 88) end,
      done = function(d) return d.cross > -330 end },
    { id = "tp_final", text = "Turn left onto final: heading {fin}. Line up with the centre line.", fast = true, hint = 25, enter = function() arm_landing() end,
      coach = function(d) if math.abs(d.bank) > 38 then remark("bank") end watch_speed(d, 54, 85) end, done = function(d) return math.abs(w180(d.trk - RW.crs)) < 14 end },
    { id = "tp_ldgflap", text = "Flaps LDG (below 78 knots). 55 to 60 knots: pitch for speed, throttle for the glide path (about 1700 rpm).", hl = { "PNT_FLAPS" }, fast = true,
      coach = function(d) if since() > 8 then watch_final(d); watch_speed(d, 49, 70) end end, done = function(d) return d.hrw < 45 end },
    { id = "tp_flare", text = "Over the runway: throttle idle, look far ahead, hold it off with the stick.", fast = true, done = function(d) return touched() end },
    { id = "tp_roll", text = "Down. Keep straight, and brake gently.", fast = true, done = function(d) return d.gs < 6 end },
    }
    for _, s in ipairs(t) do
        if text and text[s.id] then s.text = text[s.id] end
        if coach and coach[s.id] then local was, more = s.coach, coach[s.id]; s.coach = function(d) more(d); if was then was(d) end end end
    end
    return t
end
function pattern_alt(d) if since() > 6 then if d.hrw < PAT.alt - 170 then remark("low", 14) elseif d.hrw > PAT.alt + 200 then remark("high", 14) end end if d.ias < 62 then remark("slow") end end
