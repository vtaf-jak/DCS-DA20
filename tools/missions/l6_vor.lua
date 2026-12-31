MISSION = {
    file = "6_vor_navigation", title = "Flying to a VOR", base = "kutaisi", start = "air", hour = 11,
    air = { x = -289013, z = 656750, alt = 2500, hdg = 106, kt = 95 }, route = "none",
    text = "Find Kutaisi with its VOR: tune 113.60 on the GNS 430W, listen to the Morse identification (KT), show it on the G500, and fly the course 068 to the station.\n\n" ..
           "The VOR stands on the extended centre line of runway 07, so the course leads you straight to the runway. Land there if you like: the landing gets points.\n\nTime: about 12 minutes.",
}
VOR = { x = -285487, z = 681747.5 }
function vor_pos(d)              -- distance to the station (m, positive before it) along course 074 true, and metres right of the course
    local c = math.rad(74.0); local dx, dz = d.x - VOR.x, d.z - VOR.z
    return -(dx * math.cos(c) + dz * math.sin(c)), -dx * math.sin(c) + dz * math.cos(c)
end
function lesson(d)
    use_runway("kutaisi", 74)
    VT = { n = 0, sum = 0 }
    LINES.vr_left = { text = "The needle is to the right: the course is on your right. Turn right a little." }
    LINES.vr_right = { text = "The needle is to the left: the course is on your left. Turn left a little." }
    local function lv(d) if since() > 10 then if d.alt < 2150 then remark("low", 20) elseif d.alt > 2900 then remark("high", 20) end end end
    add({
    { id = "vr_intro", text = "We are at 2500 ft, 13 miles west of Kutaisi. Keep heading 100 and 2500 ft, about 95 knots.\nWe want to follow the course 068 to the VOR of Kutaisi.", done = function() return true end },
    { id = "vr_tune", text = "Tune 113.60 on the GNS 430W. Click the small left knob to move the cursor to the VLOC window,\nset 113.60 with both left knobs (mouse wheel), then press the VLOC flip key (the lower <-> key).",
      hl = { "PNT_GNS_KNOB_OUT", "PNT_GNS_KNOB_IN", "PNT_GNS_NAVFLIP" }, hint = 50, coach = lv, done = function() return C("nav_kts") end },
    { id = "vr_ident", text = "Identify it: press NAV1 on the audio panel and listen.\nK is  long-short-long,  T is  long.", hl = { "PNT_GMA_NAV1" }, hint = 30, hold = 9, coach = lv, done = function() return C("nav_sel") end },
    { id = "vr_cdi", text = "KT: that is Kutaisi. Press CDI on the GNS 430W: the course needle now follows the VOR (green VLOC).", hl = { "PNT_GNS_CDI" }, hint = 30, coach = lv, done = function() return C("vloc") end },
    { id = "vr_crs", text = "On the G500: press CRS and set the course 068 with the PFD knob.\nThe needle shows where the course is: on your right.",
      hl = { "PNT_PFD_CRS", "PNT_PFD_KNOB" }, hint = 40, coach = lv, max = 60, done = function(d) return since() > 12 and sel_crs(d) end },
    { id = "vr_int", text = "Wait for the needle. When it starts to move to the middle, turn left to heading 068.", hint = 60, coach = lv,
      done = function(d) local _, r = vor_pos(d); return math.abs(r) < 450 and math.abs(w180(d.trk - 74)) < 25 end },
    { id = "vr_track", text = "On course. Keep the needle in the middle with small turns, 5 degrees at a time.\nDistance to the VOR: {nm} NM.", live = true,
      tick = function(d) local s, r = vor_pos(d); VARS.nm = string.format("%.1f", s / NM); VT.n = VT.n + 1; VT.sum = VT.sum + math.min(10, math.abs(math.deg(math.atan2(r, math.max(500, s))))) end,
      coach = function(d) local s, r = vor_pos(d); local a = math.deg(math.atan2(r, math.max(500, s))); if since() > 8 then if a < -3 and w180(d.trk - 74) < 8 then remark("vr_left", 14) elseif a > 3 and w180(d.trk - 74) > -8 then remark("vr_right", 14) end end lv(d) end,
      done = function(d) local s = vor_pos(d); return s < 7 * NM end },
    { id = "vr_down", text = "The runway lies straight behind the VOR, so we descend as on a long final: 80 knots, about 1700 rpm, 450 ft per minute.\nFlaps T/O, fuel pump and landing light on. Cross the VOR at about 400 ft. Still {nm} NM.",
      hl = { "PNT_THROTTLE", "PNT_FLAPS", "PNT_FUELPUMP", "PNT_LAND" }, live = true, coach = function(d) local s = vor_pos(d); local want = 400 + math.max(0, s) / NM * 325; if since() > 25 then if d.alt > want + 450 then remark("steep", 20) elseif d.alt < want - 350 then remark("shallow", 15) end end end, tick = function(d) local s, r = vor_pos(d); VARS.nm = string.format("%.1f", math.max(0, s) / NM); if s > 1200 then VT.n = VT.n + 1; VT.sum = VT.sum + math.min(10, math.abs(math.deg(math.atan2(r, s)))) end end,
      done = function(d) local s = vor_pos(d); return s < 0.9 * NM end },
    { id = "vr_pass", text = "Nearly there. The needle becomes nervous close to the station: do not chase it. Watch TO change to FROM.", fast = true, done = function(d) local s = vor_pos(d); return s < 0 end,
      leave = function() points("Tracking", 100 * ramp(VT.sum / math.max(1, VT.n), 1.0, 6.0), string.format("%.1f degrees off on average", VT.sum / math.max(1, VT.n))) end },
    { id = "vr_station", text = "That was the station. Navigation done, well flown!\nRunway 07 is straight ahead: flaps LDG, 55 to 60 knots, and land. Too high? Fly a left-hand pattern. Or end the mission here.", enter = function(d) arm_landing(); finish(d) end, tick = function(d) if touched() and d.gs > 5 then VT.down = true end end,
      done = function(d) return touched() and d.gs < 5 end },
    { id = "vr_end", text = "{result}\n\nLesson complete.", enter = function(d) use_runway("kutaisi", LD.td.hdg); local x, z = LD.td.along, LD.td.cross
        if RW.name == "25" then LD.td.along, LD.td.cross = RW.len - x, -z end score_landing(); finish(d) end },
    })
end
function sel_crs() return C("crs_kts") end
COND.crs_kts = { "DA20_SEL_CRS", 64.5, 71.5 }
