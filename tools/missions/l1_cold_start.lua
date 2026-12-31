MISSION = {
    file = "1_cold_start", title = "Cold start and taxi", base = "batumi", start = "parking", hour = 9,
    text = "Start the DA20 from cold and dark, bring the G500 and the radios to life, taxi to the runway and do the run-up.\n\n" ..
           "The instructor tells you every step and the control to use is highlighted. Take your time: nothing goes on before you have done the step.\n\n" ..
           "Airfield: Batumi, runway 31. Time: about 10 minutes.",
}
function lesson(d)
    use_runway("batumi", 306)
    -- the runway end nearest to the apron is the threshold of 31
    add({
    { id = "cs_intro", text = "Welcome aboard. We start the engine from cold, wake up the avionics, taxi and do the run-up.\nThe control to use is highlighted in the cockpit.\n(Radio menu, F10: show the instruction again, skip a step.)", done = function() return true end },
    { id = "cs_brake", text = "Parking brake SET, fuel shut-off OPEN (pushed in).",
      hl = { "PNT_PARK_BRAKE", "PNT_FUEL_VALVE" }, done = function() return C("park") and C("valve_open") end },
    { id = "cs_canopy", text = "Canopy closed and locked.", hl = { "PNT_CANOPY_HANDLE" }, done = function() return C("canopy_shut") end },
    { id = "cs_master", text = "Master switch: BAT on, then GEN on. The GEN light comes on, because the engine is not turning.", hl = { "PNT_BAT", "PNT_GEN" }, done = function() return C("bat") and C("gen") end },
    { id = "cs_test", text = "Test the warning lights: press each of the two units left of the rpm gauge. All their lamps must light.",
      hl = { "PNT_ANN_L", "PNT_ANN_R" }, max = 40, hold = 1, done = function() return C("test_l") end },
    { id = "cs_lights", text = "Strobe lights and position lights on, to warn people around us.", hl = { "PNT_STROBE", "PNT_NAV" }, done = function() return C("strobe") and C("nav_lt") end },
    { id = "cs_mixture", text = "Mixture full rich: lever all the way forward.", hl = { "PNT_MIXTURE" }, done = function() return C("rich") end },
    { id = "cs_pump", text = "Fuel pump on. Listen to it, and look for fuel pressure.", hl = { "PNT_FUELPUMP" }, done = function() return C("pump") end },
    { id = "cs_prime", text = "To prime a cold engine: throttle full open and FUEL PRIME on, for 5 seconds.",
      hl = { "PNT_THROTTLE", "PNT_PRIME" }, hold = 4, done = function() return C("thr_full") and C("prime") end },
    { id = "cs_thr", text = "Enough. Throttle back to about 1/4 inch open (10 %).", hl = { "PNT_THROTTLE" }, done = function() return C("thr_start") end },
    { id = "cs_start", text = "Propeller area clear? Turn the key to START and hold it until the engine runs (10 seconds at most).\nKey: Home, held.", hl = { "PNT_IGNITION" }, hint = 40, hold = 2, done = function() return C("running") and C("ign_both") end },
    { id = "cs_oil", text = "It runs! FUEL PRIME off. Oil pressure over 10 psi, and 1000 to 1200 rpm.",
      hl = { "PNT_PRIME", "PNT_THROTTLE" }, done = function() return C("prime_off") and C("oil") and C("rpm_warm") end },
    { id = "cs_av", text = "Avionics master on. The G500 starts and aligns itself: do not move for about 45 seconds.",
      hl = { "PNT_AVMASTER" }, done = function() return C("avionics") and C("av_bus") end },
    { id = "cs_radio", text = "Turn on the GNS 430 with its small COM knob (mouse wheel), top left.", hl = { "PNT_GNS_COMPWR" }, hint = 40, done = function() return C("com1") end },
    { id = "cs_xpdr", text = "Transponder: press ALT, so that air traffic control sees our altitude.", hl = { "PNT_XPDR_ALT" }, done = function() return C("xpdr") end },
    { id = "cs_wait", text = "The G500 is aligning. Look over your instruments: oil pressure, fuel quantity, voltmeter in the green.\nThe standby altimeter and the G500 must show the same: the airfield is at 30 ft.", max = 45, done = function() return false end },
    { id = "cs_taxi", text = "Release the parking brake, add a little power and roll slowly.\nThe nosewheel turns freely: steer with the left and right brake, and help with the rudder.", hl = { "PNT_PARK_BRAKE" }, hint = 60,
      done = function(d) return d.gs > 3 and C("park_off") end },
    { id = "cs_taxi2", text = "Try both brakes. Then taxi to runway 31, not faster than a brisk walk on the apron.\nRunway end: {brg}, {dist} m.",
      live = true, enter = function(d) TX = { x = d.x, z = d.z } end, tick = function(d) taxi_vars(d) end,
      -- close to the runway, or stopped with the parking brake after a real taxi
      done = function(d) return math.abs(d.cross) < 120 or C("park") and d.gs < 0.5 and math.abs(d.x - TX.x) + math.abs(d.z - TX.z) > 120 end },
    { id = "cs_runup", text = "Stop before the runway and set the parking brake. Then the run-up: fuel pump on, 1700 rpm.",
      hl = { "PNT_PARK_BRAKE", "PNT_THROTTLE" }, hint = 60, hold = 2, done = function(d) return C("park") and C("rpm_runup") and C("pump") end },
    { id = "cs_magl", text = "Magnetos: turn the key to L. The rpm drops by 25 to 150.", hl = { "PNT_IGNITION" }, hint = 30, hold = 2, done = function() return C("ign_l") end },
    { id = "cs_magb", text = "Back to BOTH: the rpm comes back.", hl = { "PNT_IGNITION" }, hold = 1, done = function() return C("ign_both") end },
    { id = "cs_magr", text = "Now to R. The drop must be nearly the same (50 rpm difference at most).", hl = { "PNT_IGNITION" }, hint = 30, hold = 2, done = function() return C("ign_r") end },
    { id = "cs_magb2", text = "And back to BOTH.", hl = { "PNT_IGNITION" }, hold = 1, done = function() return C("ign_both") end },
    { id = "cs_idle", text = "Throttle to idle: the engine must keep running smoothly. Then 1000 rpm again.", hl = { "PNT_THROTTLE" }, hold = 2, done = function() return C("rpm_low") and C("running") end },
    { id = "cs_before", text = "Before take-off: flaps T/O, landing light on, trim at the take-off mark, canopy locked.",
      hl = { "PNT_FLAPS", "PNT_LAND", "PNT_TRIM_SW" }, hint = 40, done = function() return C("flap_to") and C("land_lt") and C("canopy_shut") end },
    { id = "cs_end", text = "The aircraft is ready for take-off, and this lesson is complete. Well done!\nYou can line up and fly on from here if you like, or end the mission and go on with the traffic pattern.", enter = function(d) finish(d) end },
    })
end
function taxi_vars(d)
    local x, z = rw_point(30, 0)
    local dx, dz = x - d.x, z - d.z
    VARS.dist = math.floor(math.sqrt(dx * dx + dz * dz) / 50 + 0.5) * 50
    VARS.brg = "heading " .. hdg3(math.deg(math.atan2(dz, dx)) - 6)
end
