-- Tests of the small instruments: every function of their guides that the mod has
MOD, SHOTS = arg[1], arg[2]
dofile((string.match(arg[0], "^(.*)/[^/]*$") or ".") .. "/instr_bench.lua")

-- ------------------------------------------------------------------------------------------ GTX 330
do
    begin({ XPDR = "xpdr.lua" })
    PARAMS.DA20_GPS_POS = 1
    run(1); shot("x_boot"); run(3); shot("x_fl")
    PARAMS.DA20_VS_FPM = 700; run(.2); shot("x_flu"); PARAMS.DA20_VS_FPM = -1200; run(.2); shot("x_fld")
    key("XPDR", "xpdr_4"); shot("x_c1"); key("XPDR", "xpdr_2"); key("XPDR", "xpdr_1"); shot("x_c3")
    key("XPDR", "xpdr_7"); check(txt("DA20_XPDR_CODE") == "4217", "code"); key("XPDR", "xpdr_ident"); shot("x_ident")
    key("XPDR", "xpdr_clr"); shot("x_clr4"); check(PARAMS.DA20_XPDR_CUR == 4, "clr back"); key("XPDR", "xpdr_crsr"); check(txt("DA20_XPDR_CODE") == "4217", "crsr")
    key("XPDR", "xpdr_func"); run(5); shot("x_flt")
    key("XPDR", "xpdr_func"); shot("x_mon0"); key("XPDR", "xpdr_startstop"); PARAMS.DA20_PALT_FT = 4650; run(.2); shot("x_mon1")
    key("XPDR", "xpdr_func"); shot("x_oat"); PARAMS.DA20_PALT_FT = 4280; run(.3); check(PARAMS.DA20_XPDR_VOICE_SEQ == 1, "voice alt"); while NOW % 1 > .4 do run(.01) end run(.1); shot("x_mon2")
    PARAMS.DA20_PALT_FT = 4500; run(.3); for _ = 1, 2 do key("XPDR", "xpdr_func") end run(1); shot("x_up"); key("XPDR", "xpdr_func"); key("XPDR", "xpdr_crsr"); shot("x_cd0")
    key("XPDR", "xpdr_0"); key("XPDR", "xpdr_0"); shot("x_cd2"); key("XPDR", "xpdr_0"); key("XPDR", "xpdr_0"); key("XPDR", "xpdr_0"); key("XPDR", "xpdr_3"); shot("x_cd6")
    key("XPDR", "xpdr_startstop"); run(4); check(PARAMS.DA20_XPDR_VOICE_SEQ == 2, "voice timer " .. PARAMS.DA20_XPDR_VOICE_SEQ); while NOW % 1 > .3 do run(.01) end run(.1); shot("x_exp")
    key("XPDR", "xpdr_func"); shot("x_con"); for _ = 1, 5 do key("XPDR", "xpdr_8") end shot("x_con2"); for _ = 1, 5 do key("XPDR", "xpdr_9") end
    key("XPDR", "xpdr_func"); key("XPDR", "xpdr_8"); key("XPDR", "xpdr_8"); shot("x_dis"); key("XPDR", "xpdr_func"); shot("x_ads"); key("XPDR", "xpdr_startstop"); run(18); shot("x_ads2")
    key("XPDR", "xpdr_func"); PARAMS.DA20_VS_FPM = 0; PARAMS.DA20_WOW = 1; run(30); shot("x_gnd"); check(txt("DA20_XPDR_MODE") == "GND", "gnd"); key("XPDR", "xpdr_alt"); check(txt("DA20_XPDR_MODE") == "ALT", "override")
    PARAMS.DA20_WOW = 0; run(1); check(txt("DA20_XPDR_MODE") == "ALT", "air"); key("XPDR", "xpdr_stby"); shot("x_stby")
    key("XPDR", "xpdr_vfr"); check(txt("DA20_XPDR_CODE") == "7000", "vfr"); key("XPDR", "xpdr_vfr"); check(txt("DA20_XPDR_CODE") == "4217", "vfr back")
    key("XPDR", "xpdr_off"); run(.3); key("XPDR", "xpdr_on"); run(4); check(txt("DA20_XPDR_MODE") == "ON" and txt("DA20_XPDR_CODE") == "4217", "on again")
    done("GTX 330")
end

-- ------------------------------------------------------------------------------------------ SL40
do
    begin({ SL40 = "sl40.lua", AUDIO = "audio_panel.lua" })
    local function T() return txt("SL40_TXT") end
    local function is(s, w) check(T() == s, (w or "") .. " want [" .. s .. "] got [" .. T() .. "]") end
    run(1); shot("s_boot"); PARAMS.DA20_FPL_READY = 1; run(3); is("124.00   s121.50", "start"); shot("s_norm")
    cmd("AUDIO", "gma_com2mic", 1); run(.2)
    turn("SL40", "sl40_knob_out", -2); turn("SL40", "sl40_knob_in", 3); is("124.00   s119.57", "tune"); check(math.abs(PARAMS.DA20_COM2_MHZ - 124) < 1e-6, "act")
    key("SL40", "sl40_flip"); is("119.57   s124.00", "flip"); check(math.abs(PARAMS.DA20_COM2_MHZ - 119.575) < 1e-6, "act 2")
    key("SL40", "sl40_mon"); is("119.57 > m124.00", "mon"); shot("s_mon"); check(PARAMS.DA20_LED_SL40_MON == 1, "led"); check(math.abs(PARAMS.DA20_COM2_MHZ - 119.575) < 1e-6, "mic on COM2: DCS stays on the active")
    cmd("AUDIO", "gma_com1mic", 1); run(.2); check(PARAMS.DA20_COM2_MHZ == 124, "mic on COM1: listens to the standby"); cmd("AUDIO", "gma_com2mic", 1); run(.2)
    cmd("AUDIO", "com_ptt", 1); run(.3); is("119.57 < m124.00", "tx"); check(PARAMS.DA20_COM2_TXON == 1, "txon"); check(PARAMS.DA20_LED_SL40_TX == 1, "tx led"); shot("s_tx")
    key("SL40", "sl40_flip"); is("119.57 < m124.00", "no flip while transmitting"); cmd("AUDIO", "com_ptt", 0); run(1); is("119.57 < m124.00", "answer"); run(21); is("119.57 > m124.00", "back")
    key("SL40", "sl40_mon"); is("119.57   s124.00", "mon off")
    key("SL40", "sl40_ec"); is("119.57 > m121.50", "ec"); key("SL40", "sl40_mon")
    key("SL40", "sl40_rcl"); is("119.57 LST124.00", "rcl"); shot("s_lst"); check(PARAMS.DA20_LED_SL40_RCL == 1, "rcl led")
    turn("SL40", "sl40_knob_out", 1); is("119.57 MEM118.10", "mem"); turn("SL40", "sl40_knob_in", 1); is("119.57 MEM119.70", "mem 2")
    turn("SL40", "sl40_knob_out", 1); is("119.57 WTH162.40", "wth"); shot("s_wth")
    key("SL40", "sl40_mem"); is("Abort RCL", "abort"); shot("s_abort"); key("SL40", "sl40_mem"); is("119.57   s121.50", "aborted")
    key("SL40", "sl40_rcl"); turn("SL40", "sl40_knob_out", 1); key("SL40", "sl40_rcl"); is("119.57   s118.10", "rcl to standby")
    key("SL40", "sl40_rcl"); turn("SL40", "sl40_knob_out", 1); turn("SL40", "sl40_knob_in", 3); key("SL40", "sl40_flip"); is("122.80   s119.57", "rcl to active")
    key("SL40", "sl40_rcl"); is("122.80 LST119.57", "last used"); turn("SL40", "sl40_knob_out", 1); key("SL40", "sl40_mem"); is("Remove    118.10", "remove"); shot("s_rem"); turn("SL40", "sl40_knob_in", 1); is("Remove    119.70", "remove 2")
    key("SL40", "sl40_mem"); is("122.80 MEM121.50", "removed"); key("SL40", "sl40_mem"); turn("SL40", "sl40_knob_out", 1); is("Replace   121.50", "replace"); key("SL40", "sl40_mem"); is("122.80 MEM119.57", "replaced")
    -- name
    key("SL40", "sl40_mem", 2.3); is("Assign ID 119.57", "id"); turn("SL40", "sl40_knob_in", 1); is("Assign ID 122.80", "id 2"); key("SL40", "sl40_mem")
    turn("SL40", "sl40_knob_in", 20); turn("SL40", "sl40_knob_out", 1); turn("SL40", "sl40_knob_in", 23); turn("SL40", "sl40_knob_out", 1); turn("SL40", "sl40_knob_in", 18); run(.3); shot("s_id")
    key("SL40", "sl40_mem"); is("Assign ID TWR___", "saved"); turn("SL40", "sl40_knob_out", 1); is("Done      TWR___", "done"); shot("s_done"); key("SL40", "sl40_mem"); is("122.80 MEMTWR   ", "named"); shot("s_named")
    key("SL40", "sl40_flip"); is("122.80   s119.57", "same frequency")
    for i = 1, 4 do turn("SL40", "sl40_knob_out", 1); key("SL40", "sl40_mem"); run(1.6) end
    is("122.80   s123.57", "stored"); turn("SL40", "sl40_knob_out", 2); key("SL40", "sl40_mem"); is("122.80 MEM Full ", "full"); shot("s_full"); run(2)
    is("Replace   118.10", "full: replace"); turn("SL40", "sl40_knob_out", 1); is("Abort", "full: abort"); key("SL40", "sl40_mem"); is("122.80   s125.57", "left")
    -- system
    key("SL40", "sl40_mon", 3.2); is("SW VER      1.05", "sys"); shot("s_sys1"); for i = 1, 10 do turn("SL40", "sl40_knob_out", 1); shot("s_sys" .. string.char(97 + i)); print(T()) end
    turn("SL40", "sl40_knob_in", -60); is("Hi Dsp Lvl     0", "hi 0"); check(PARAMS.SL40_DIM == 6, "dim"); turn("SL40", "sl40_knob_in", 60); is("Hi Dsp Lvl    50", "hi 50"); check(PARAMS.SL40_DIM == 0, "dim 0"); key("SL40", "sl40_mon"); is("122.80   s125.57", "out of sys")
    -- stuck
    cmd("AUDIO", "com_ptt", 1); run(36); while NOW % 1 > .3 do run(.01) end; shot("s_stuck"); check(PARAMS.DA20_COM2_TXON == 0, "stuck off"); print("[" .. T() .. "]"); cmd("AUDIO", "com_ptt", 0); run(.2); is("122.80   s125.57", "released")
    key("SL40", "sl40_squelch"); check(PARAMS.DA20_COM2_NOISE > .5, "noise"); key("SL40", "sl40_squelch"); check(PARAMS.DA20_COM2_NOISE == 0, "no noise")
    run(4); local m = txt("DA20_SL40_MEM"); print(m)
    PARAMS.DA20_AV_BUS_V = 0; run(1); is(" ", "dead"); PARAMS.DA20_AV_BUS_V = 13.8; run(3); is("122.80   s125.57", "alive")
    -- the next flight
    PARAMS.DA20_FPL_60 = m; PARAMS.DA20_SL40_MEM = nil; start({ SL40 = "sl40.lua" }); run(3); is("122.80   s125.57", "next flight"); key("SL40", "sl40_rcl"); turn("SL40", "sl40_knob_out", 1); turn("SL40", "sl40_knob_in", 3); print(T())
    done("SL40")
end

-- ------------------------------------------------------------------------------------------ GMA 340 and ELT
do
    begin({ SL40 = "sl40.lua", AUDIO = "audio_panel.lua", ELT = "elt.lua" })
    PARAMS.DA20_COM1_PWR, PARAMS.DA20_COM1_MHZ, PARAMS.DA20_COM1_VOL = 1, 121.5, .8
    local function L(n) return PARAMS["DA20_LED_" .. n] == 1 end
    local function leds() local s = "" for _, n in ipairs({ "COM1", "COM2", "COM1MIC", "COM2MIC", "COM12", "NAV1", "PILOT", "CREW", "MKR", "HI", "LO", "COM3" }) do if L(n) then s = s .. n .. " " end end return s end
    run(3)
    check(leds() == "COM1 COM1MIC MKR LO ", leds())
    key("AUDIO", "gma_com2mic"); check(leds() == "COM1 COM2 COM2MIC MKR LO ", leds()); key("AUDIO", "gma_com1"); check(leds() == "COM2 COM2MIC MKR LO ", leds()); key("AUDIO", "gma_com2"); check(leds() == "COM2 COM2MIC MKR LO ", "own COM key")
    key("AUDIO", "gma_swap"); check(leds() == "COM1 COM2 COM1MIC MKR LO ", "swap " .. leds())
    key("AUDIO", "gma_com12"); check(leds() == "COM1 COM2 COM1MIC COM2MIC COM12 MKR LO ", "split " .. leds())
    check(PARAMS.DA20_COM1_RX == 1 and PARAMS.DA20_COM2_RX == 0 and PARAMS.DA20_COM1_TX == 1 and PARAMS.DA20_COM2_TX == 0, "left seat"); check(PARAMS.DA20_R_COM1_RX == 0 and PARAMS.DA20_R_COM2_RX == 1 and PARAMS.DA20_R_COM2_TX == 1 and PARAMS.DA20_R_COM1_TX == 0, "right seat")
    key("AUDIO", "gma_com2mic"); check(PARAMS.DA20_COM1_TX == 1, "no change in split mode"); key("AUDIO", "gma_com12"); check(not L("COM12"), "split off")
    key("AUDIO", "gma_pilot"); check(PARAMS.DA20_R_COM1_RX == 0 and PARAMS.DA20_R_RADIOS == 0 and PARAMS.DA20_COM1_RX == 1, "pilot"); key("AUDIO", "gma_crew"); check(L("CREW") and not L("PILOT") and PARAMS.DA20_R_RADIOS == 1, "crew"); key("AUDIO", "gma_crew")
    -- lamp test
    cmd("AUDIO", "gma_test", 1); run(.1); check(L("COM3") and L("COM3MIC") and L("MKR_O") and L("ADF"), "test"); cmd("AUDIO", "gma_test", 0); run(.1); check(not L("COM3"), "test off")
    -- blinking microphone light
    local on, off = 0, 0; PARAMS.DA20_COM1_TXON = 1; run(4, function() if L("COM1MIC") then on = on + 1 else off = off + 1 end end); check(math.abs(on - off) < 40, "blink " .. on .. "/" .. off); PARAMS.DA20_COM1_TXON = 0
    -- markers
    PARAMS.DA20_MKR_KIND = 1; run(.2); check(PARAMS.DA20_MKR_TONE == 1, "outer"); key("AUDIO", "gma_mkr"); check(PARAMS.DA20_MKR_TONE == 0 and L("MKR"), "muted"); PARAMS.DA20_MKR_KIND = 0; run(1); PARAMS.DA20_MKR_KIND = 2; run(.2); check(PARAMS.DA20_MKR_TONE == 2, "the next one is heard"); PARAMS.DA20_MKR_KIND = 0; run(.2); key("AUDIO", "gma_mkr"); check(not L("MKR"), "deselected")
    -- off: fail-safe
    cmd("AUDIO", "gma_vol", 0); run(.2); check(leds() == "" and PARAMS.DA20_COM1_RX == 1 and PARAMS.DA20_COM1_TX == 1 and PARAMS.DA20_COM2_RX == 0 and PARAMS.DA20_AUDIO_PWR == 0 and PARAMS.DA20_R_RADIOS == 0, "off"); cmd("AUDIO", "gma_vol", .4); run(.2); check(PARAMS.DA20_AUDIO_PWR == 1, "on")
    -- ELT
    check(PARAMS.DA20_ELT_TX == 0 and (PARAMS.DA20_ELT_HORN or 0) == 0, "quiet at the start")
    cmd("ELT", "elt_switch", .5); run(1); cmd("ELT", "elt_switch", 0); local sw, fl, hb = 0, 0, 0; local h0 = PARAMS.DA20_ELT_HORN or 0
    run(4, function() if PARAMS.DA20_ELT_TX == 1 then sw = sw + .01 end if PARAMS.DA20_LED_ELT == 1 then fl = fl + .01 end end); check(math.abs(sw - 1) < .1 and math.abs(fl - .4) < .1 and PARAMS.DA20_ELT_HORN == 1.5, "self test " .. sw .. " " .. fl .. " " .. PARAMS.DA20_ELT_HORN)
    PARAMS.DA20_IMPACT_SEQ = 1; run(.2); check(PARAMS.DA20_ELT_ON == 1 and PARAMS.DA20_ELT_TX == 1 and PARAMS.DA20_ELT_HORN == 2, "crash " .. PARAMS.DA20_ELT_HORN); run(49); check(PARAMS.DA20_ELT_HORN == 2, "still"); run(1.5); check(PARAMS.DA20_ELT_HORN == 3, "again " .. PARAMS.DA20_ELT_HORN)
    cmd("ELT", "elt_switch", .5); run(.2); check(PARAMS.DA20_ELT_ON == 0 and PARAMS.DA20_ELT_TX == 0 and PARAMS.DA20_LED_ELT == 0, "off"); PARAMS.DA20_IMPACT_SEQ = 2; run(.2); check(PARAMS.DA20_ELT_ON == 0, "off: no g-switch"); cmd("ELT", "elt_switch", 1); run(.2); check(PARAMS.DA20_ELT_ON == 1, "on")
    cmd("ELT", "elt_switch", 0); run(.2); print("ON -> ARM directly:", PARAMS.DA20_ELT_ON)
    done("GMA 340 and ELT")
end

-- ------------------------------------------------------------------------------------------ standby instruments
do
    begin({ STBY = "stby.lua" })
    local R, D = math.rad, math.deg
    local function att() return D(PARAMS.DA20_STBY_ATT_PITCH), D(PARAMS.DA20_STBY_ATT_ROLL) end
    local function near(a, b, e, w) check(math.abs((a - b + 180) % 360 - 180) <= e, string.format("%s: %.2f, wanted %.2f", w, a, b)) end
    local function coord(bank) ATT.roll = R(bank); PARAMS.DA20_NY = 1 / math.cos(R(bank)); PARAMS.DA20_NX = 0 end
    -- the picture follows the aircraft in every attitude
    for _, a in ipairs({ { 0, 0, 0 }, { 10, 20, 70 }, { -15, -40, 200 }, { 5, 60, 340 }, { 30, -80, 100 } }) do
        ATT.pitch, ATT.roll, ATT.hdg = R(a[1]), R(a[2]), R(a[3]); PARAMS.DA20_NY = 0; PARAMS.DA20_NX = 0; run(.04); local p, r = att(); near(p, a[1], .3, "pitch"); near(r, a[2], .3, "roll")
    end
    -- standard rate turn, 156 kt: 24 degrees of bank, half a turn in a minute: at most 3 degrees of error
    ATT.pitch, ATT.hdg = 0, 0; coord(0); run(60); coord(23.2); run(.1); local worst = 0
    run(60, function() ATT.hdg = ATT.hdg + R(3) * .01; local p, r = att(); worst = math.max(worst, math.abs(p), math.abs(r - 23.2)) end); print("largest error in a standard rate half turn", worst)
    check(worst > 1 and worst < 3.3, "turn error"); coord(0); run(60); local p, r = att(); near(p, 0, .3, "erected p"); near(r, 0, .3, "erected r")
    -- take-off run: 0.3 g for 15 s
    PARAMS.DA20_NX = .3; run(15); p = att(); print("after a take-off run", p); check(math.abs(p) > .8 and math.abs(p) < 1.6, "acceleration"); PARAMS.DA20_NX = 0; run(60)
    -- compass
    coord(0); ATT.hdg = 0; run(20); near(PARAMS.DA20_COMPASS, 0, .1, "north"); coord(15); run(8); near(PARAMS.DA20_COMPASS, -24, 3, "north, right bank"); ATT.hdg = R(180); run(12); near(PARAMS.DA20_COMPASS, 180 + 24, 3, "south, right bank")
    coord(0); ATT.hdg = R(90); run(12); near(PARAMS.DA20_COMPASS, 90, .1, "east"); PARAMS.DA20_NX = .15; run(10); print("east, accelerating", PARAMS.DA20_COMPASS); check(PARAMS.DA20_COMPASS < 80, "to the north"); PARAMS.DA20_NX = 0; run(10)
    -- caging in a bank: wrong by the bank afterwards
    coord(20); run(1); cmd("STBY", "stby_cage", 1); run(1); p, r = att(); near(r, 0, .2, "caged"); cmd("STBY", "stby_cage", 0); coord(0); run(.2); p, r = att(); near(r, -20, .5, "after caging in a bank"); cmd("STBY", "stby_cage", 1); run(1); cmd("STBY", "stby_cage", 0); run(1); p, r = att(); near(r, 0, .2, "caged level")
    -- power off
    -- set anew in every update, also when nothing changes (or DCS lets the pointer run on), and in the right seat too
    for _, n in ipairs({ "DA20_STBY_SYMBOL", "DA20_STBY_BARO_INHG", "DA20_THROTTLE_POS", "DA20_TACH_W3" }) do
        PARAMS[n] = PARAMS[n] or 0.4; run(.1)
        local m, c0 = getmetatable(PARAMS), 0
        local real = PARAMS; PARAMS = setmetatable({}, { __index = real, __newindex = function(_, k, v) if k == n then c0 = c0 + 1 end real[k] = v end })
        run(.2); PARAMS = real; check(c0 >= 9, n .. " set " .. c0 .. " times in 0.2 s")
    end
    cmd("STBY", "stby_baro", 0.05); run(.1); near(PARAMS.DA20_STBY_BARO_INHG, 29.93, 1e-6, "scale after a click"); cmd("STBY", "stby_baro", -0.05); run(.1)
    -- the symbol: a quarter of a degree a step, four degrees either way
    check(PARAMS.DA20_STBY_SYMBOL == 0, "symbol in the middle"); cmd("STBY", "stby_symbol", 0.05); run(.1); check(PARAMS.DA20_STBY_SYMBOL == 0.25, "symbol up")
    for _ = 1, 30 do cmd("STBY", "stby_symbol", 0.05) end run(1); check(PARAMS.DA20_STBY_SYMBOL == 4, "symbol's upper end")
    for _ = 1, 40 do cmd("STBY", "stby_symbol", -0.05) end run(1); check(PARAMS.DA20_STBY_SYMBOL == -4, "symbol's lower end")
    check(PARAMS.DA20_STBY_ATT_FLAG == 0, "flag away"); PARAMS.DA20_BUS_V = 0; run(.1); check(PARAMS.DA20_STBY_ATT_FLAG == 1, "flag at once")
    ATT.hdg = 0
    for m = 1, 11 do ATT.roll = R(10); run(30); ATT.roll = 0; run(30); p, r = att(); print(string.format("minute %2d: gyro %.2f  shows %.1f %.1f", m, PARAMS.DA20_STBY_GYRO, p, r)) end
    PARAMS.DA20_BUS_V = 13; run(.1); check(PARAMS.DA20_STBY_ATT_FLAG == 0, "flag away 2"); for m = 1, 4 do run(60); p, r = att(); print(string.format("on again, minute %d: gyro %.2f  shows %.1f %.1f", m, PARAMS.DA20_STBY_GYRO, p, r)) end
    near(r, 0, 1, "erected without the knob")
    done("standby instruments")
end

-- ------------------------------------------------------------------------------------------ hour meter and the counter in the rpm gauge
do
    begin({ CLOCK = "clock.lua" })
    local function shows(name, n) local s = "" for k = 1, n do s = s .. string.format(" %.2f", (PARAMS[name .. k] or -1) * 10) end return s end
    for _, w in ipairs({ { 0, " 0.00 0.00 0.00 0.00 0.00", " 0.00 0.00 0.00 0.00 0.00 0.00" },
                         { 12.345, " 0.00 0.00 1.00 2.00 3.00", " 0.00 0.00 1.00 2.00 3.00 4.50" },
                         { 12.395, " 0.00 0.00 1.00 2.00 3.50", " 0.00 0.00 1.00 2.00 3.00 9.50" },
                         { 199.9995, " 0.00 1.95 9.95 9.95 9.95", " 0.00 1.50 9.50 9.50 9.50 9.95" },
                         { 4021.21, " 4.00 0.00 2.00 1.00 2.00", " 4.00 0.00 2.00 1.00 2.00 1.00" } }) do
        PARAMS.DA20_HOBBS, PARAMS.DA20_TACH_HOURS = w[1], w[1]; run(.6)
        check(shows("DA20_HOBBS_W", 5) == w[2], "hour meter at " .. w[1] .. shows("DA20_HOBBS_W", 5))
        check(shows("DA20_TACH_W", 6) == w[3], "counter at " .. w[1] .. shows("DA20_TACH_W", 6))
    end
    local a = PARAMS.DA20_HOBBS_RUN; run(3); check(PARAMS.DA20_HOBBS_RUN == a, "hourglass still"); run(3, function() PARAMS.DA20_HOBBS = PARAMS.DA20_HOBBS + .01 / 3600 end)
    check(math.abs(PARAMS.DA20_HOBBS_RUN - a - 6 / 96) < .012, "hourglass turns " .. PARAMS.DA20_HOBBS_RUN - a)
end
done("counters")
finish()
