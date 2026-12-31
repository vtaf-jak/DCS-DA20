MISSION = {
    file = "3_steep_turn_stalls_spin", title = "Steep turn, slow flight, stalls and a spin", base = "senaki", start = "air", hour = 10,
    air = { x = -287000, z = 636000, alt = 5500, hdg = 40, kt = 95 },
    text = "Get to know the edges of the DA20 at 5500 ft over the Kolkheti plain: a 45 degree steep turn, slow flight with full flaps, a stall with and without flaps, and one spin.\n\n" ..
           "The DA20-C1 is approved for spins with flaps up.\n\nTo stop a spin: throttle idle, full rudder against the turn, stick forward, and when it stops, rudder neutral and pull out gently.\n\nTime: about 12 minutes.",
}
function lesson(d)
    local A = 5500
    BASE_ALT = A
    local function floor_ok(d) if d.alt < 2300 and since() > 5 then remark("st_floor", 15) end end
    LINES.st_floor = { text = "Too low for this exercise. Climb back above 4000 ft." }
    LINES.st_spiral = { text = "That is a spiral dive, not a spin: the speed is rising. Throttle idle, level the wings, pull out. Then try again." }
    LINES.st_loss = { text = "Height lost: {loss} ft." }
    add({
    { id = "st_intro", text = "We are at 5500 ft over the plain near Senaki. You have control.\nFly straight and level: about 90 knots, 2400 rpm, and trim.", hl = { "PNT_THROTTLE", "PNT_TRIM_SW" }, hint = 45, hold = 5,
      coach = function(d) level_alt(d, A, 250) end, done = function(d) return math.abs(d.alt - A) < 250 and math.abs(d.vs) < 350 and math.abs(d.bank) < 10 end },
    { id = "st_steep", text = "Steep turn: look out, then bank 45 degrees to either side for a full circle.\nPull a little, add some power, and keep {ref} ft.", fast = true, hint = 45,
      enter = function(d) VARS.ref = math.floor(d.alt / 50 + 0.5) * 50; ST = { sum = 0, dev = 0, ref = d.alt } end,
      tick = function(d) if math.abs(d.bank) > 25 then ST.sum = ST.sum + d.turn * 0.1; ST.dev = math.max(ST.dev, math.abs(d.alt - ST.ref)) elseif math.abs(ST.sum) < 90 then ST = { sum = 0, dev = 0, ref = ST.ref } end end,
      coach = function(d) if math.abs(ST.sum) > 25 then if math.abs(d.bank) > 57 then remark("bank", 8) elseif math.abs(d.bank) < 36 then remark("flat", 8) end end
        if d.alt < ST.ref - 150 then remark("low") elseif d.alt > ST.ref + 150 then remark("high") end end,
      done = function(d) return math.abs(ST.sum) > 335 end, leave = function() points("Steep turn", 100 * ramp(ST.dev, 100, 450), string.format("height within %d ft", ST.dev)) end },
    { id = "st_out", text = "Roll out, straight and level again.", hold = 3, max = 60, fast = true, done = function(d) return math.abs(d.bank) < 8 and math.abs(d.vs) < 500 end },
    { id = "st_slow", text = "Slow flight: throttle back to 1500 rpm and hold your height. Flaps T/O, then LDG below 78 knots.\nThen use power to stay level at 50 knots (about 2000 rpm). The stall horn may sound: that is fine.", hl = { "PNT_THROTTLE", "PNT_FLAPS" }, hint = 60, hold = 8,
      done = function(d) return C("flap_ldg") and d.ias > 40 and d.ias < 58 and math.abs(d.vs) < 450 end },
    { id = "st_feel", text = "Feel how soft the controls are, and how much rudder you need. Small movements only.", max = 10, done = function() return false end },
    { id = "st_go", text = "Back to normal: full throttle, flaps T/O, then CRUISE above 60 knots.", hl = { "PNT_THROTTLE", "PNT_FLAPS" }, hint = 30, fast = true, coach = floor_ok,
      done = function(d) return C("flap_up") and d.ias > 65 end },
    { id = "st_climb1", skip = function(d) return d.alt > 4950 end, text = "Climb back to 5000 ft or more, and level off.", fast = true, hint = 60, done = function(d) return d.alt > 4950 end },
    { id = "st_stall", text = "First stall, flaps up. Throttle idle, hold the height with the stick, further and further back, until the nose drops.\nKeep the wings level and the ball in the middle.", hl = { "PNT_THROTTLE" }, hint = 45, fast = true, enter = stall_enter, tick = stall_tick,
      done = function(d) return ST.stalled end },
    { id = "st_rec", text = "Recover: stick forward, full throttle, wings level, then climb away.", hint = 20, fast = true, tick = stall_low, done = stall_out, leave = function(d) stall_score("Stall, flaps up", d) end },
    { id = "st_climb2", text = "Climb to 5000 ft again.", hint = 60, done = function(d) return d.alt > 4950 end },
    { id = "st_stall2", text = "Landing stall: throttle idle, flaps LDG below 78 knots, and hold the height until it stalls.", hl = { "PNT_THROTTLE", "PNT_FLAPS" }, hint = 45, fast = true,
      enter = stall_enter, tick = function(d) if C("flap_ldg") then stall_tick(d) end end, done = function(d) return ST.stalled end },
    { id = "st_rec2", text = "Recover: stick forward, full throttle, flaps T/O, then climb away.", hl = { "PNT_FLAPS" }, hint = 20, fast = true, tick = stall_low,
      done = function(d) return stall_out(d) and not C("flap_ldg") end, leave = function(d) stall_score("Stall, flaps LDG", d) end },
    { id = "st_climb3", text = "Flaps up, and climb to 5500 ft for the spin.", hl = { "PNT_FLAPS" }, hint = 60, done = function(d) return C("flap_up") and d.alt > 5400 end },
    { id = "st_spin", text = "Spin to the left. Flaps up. Throttle idle, hold the height.\nAt 42 knots: stick all the way back and full LEFT rudder. Hold both.", hl = { "PNT_THROTTLE" }, hint = 45, fast = true,
      enter = function(d) ST = { sum = 0, top = d.alt } end,
      tick = function(d) ST.top = math.max(ST.top - (d.ias > 60 and 5 or 0), d.alt)
        if math.abs(d.turn) > 25 and d.ias < 72 then ST.dir = d.turn > 0 and 1 or -1; ST.sum = ST.sum + math.abs(d.turn) * 0.1 elseif math.abs(d.turn) < 12 then ST.sum = 0 end
        if d.ias > 85 and d.vs < -2500 then remark("st_spiral", 20) end floor_ok(d) end,
      done = function(d) return ST.sum > 330 end },
    { id = "st_spinrec", text = "Recover! Throttle idle, full RIGHT rudder, stick forward.", fast = true, hint = 8,
      -- over when the turn stops or goes the other way, or when the speed rises: then the rudder must come back to the middle at once
      done = function(d) return since() > 0.4 and (d.turn * ST.dir < 20 or d.ias > 72) end },
    { id = "st_pull", text = "It stopped. Rudder neutral, and pull out gently. Then power again.", fast = true, hint = 15, tick = function(d) ST.fast = math.max(ST.fast or 0, d.ias) end,
      done = function(d) return d.vs > -300 and math.abs(d.bank) < 25 end,
      leave = function(d) local loss = ST.top - d.alt; points("Spin", 100 * ramp(loss, 2200, 4200), string.format("%d ft lost, fastest %d knots", loss, ST.fast or 0)) end },
    { id = "st_end", text = "{result}\n\nLesson complete, well done! Climb again and repeat what you like: Senaki airfield is to the north-east.", enter = function(d) finish(d) end },
    })
end
function level_alt(d, a, tol) if since() > 12 then if d.alt < a - tol then remark("low", 12) elseif d.alt > a + tol then remark("high", 12) end end end
function stall_enter(d) ST = { t = 0 } end
-- stalled: horn on, nearly full back and it sinks anyway
function stall_tick(d) if C("horn") and d.ias < 47 and d.vs < -550 then ST.t = ST.t + 0.1 else ST.t = math.max(0, ST.t - 0.05) end
    if d.ias < 60 and not ST.stalled then ST.alt = d.alt end
    if ST.t > 0.8 or (C("horn") and d.ias < 36) then ST.stalled = true; ST.min = d.alt end end
function stall_low(d) ST.min = math.min(ST.min or d.alt, d.alt) end
function stall_out(d) return d.vs > 100 and d.ias > 52 and math.abs(d.bank) < 25 and not C("horn") end
function stall_score(name, d) local loss = math.max(0, (ST.alt or d.alt) - ST.min); VARS.loss = math.floor(loss / 10 + 0.5) * 10; points(name, 100 * ramp(loss, 300, 1000), string.format("%d ft lost", loss)); remark("st_loss", 0) end
