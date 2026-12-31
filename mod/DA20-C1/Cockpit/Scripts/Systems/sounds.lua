-- Cockpit sounds: engine (recorded: idle, full power, throttle closed, first firings), propeller/airflow, starter, stall horn,
-- flap and trim motors, fuel pump, avionics fans, switch clicks, ground roll.
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")

local dev = GetSelf()
local DT = 0.02
make_default_activity(DT)
local sensor = get_base_data()

local host = nil
local S = {}
local playing = {}
local last_click = 0
local last_tone, last_mins, last_xpdr, last_horn = 0, 0, 0, 0
-- TAS voice (male, TCAS style): "Traffic, traffic" or, when the traffic page menu selects it, the descriptive callout
-- "Traffic! <n> o'clock. High / Low / Same altitude. <d> miles." played clip after clip
local VOICE_LEN = { tfc_c1 = 0.771, tfc_c10 = 0.818, tfc_c11 = 0.965, tfc_c12 = 0.871, tfc_c2 = 0.745, tfc_c3 = 0.762, tfc_c4 = 0.741, tfc_c5 = 0.825, tfc_c6 = 0.773, tfc_c7 = 0.872, tfc_c8 = 0.78, tfc_c9 = 0.931, tfc_d0 = 1.158, tfc_d1 = 0.726, tfc_d2 = 0.741, tfc_d3 = 0.771, tfc_d4 = 0.734, tfc_d5 = 0.836, tfc_d6 = 0.78, tfc_high = 0.435, tfc_low = 0.463, tfc_same = 1.126, tfc_traffic = 0.604, tfc_tt = 1.46,
                    g500_minimums = 1.288,                                                 -- G500: "Minimums, minimums"
                    xpdr_altitude = 1.230, xpdr_timer = 1.116 }                            -- GTX 330: "Leaving altitude", "Timer expired"
local voice_q, voice_t, voice_cur = {}, 0, nil
local last_aural, last_mute = 0, 0
local last_strike = nil
local elt_was = false
local last_crack = nil
-- station identification: letters of the tuned VOR / ILS in Morse, again and again every ten seconds or so
dofile(LockOn_Options.script_path .. "Systems/morse_len.lua")
local mc = { t = 0, id = "", k = 0, period = 0, cur = nil }
local function morse(id, vol)
    if vol < 0.02 then id = "" end
    if id ~= mc.id then                                   -- another station, switched off: stop at once, start with a short pause
        if mc.cur and S[mc.cur] then S[mc.cur]:stop() end
        mc.id, mc.k, mc.t, mc.period, mc.cur = id, 0, 0.6, 0, nil
    end
    if id == "" then return end
    mc.t, mc.period = mc.t - DT, mc.period + DT
    if mc.t > 0 then return end
    mc.k = mc.k + 1
    if mc.k > #id then                                    -- pause until the next round
        mc.k, mc.t, mc.period, mc.cur = 0, math.max(2.5, 10 - mc.period), 0, nil
        return
    end
    local c = string.lower(string.sub(id, mc.k, mc.k))
    mc.cur = nil
    mc.t = MORSE_UNIT * 3
    if MORSE_LEN[c] then
        mc.cur = "mc_" .. c
        mc.t = MORSE_LEN[c] + MORSE_UNIT * 3
        if S[mc.cur] then
            S[mc.cur]:play_once()
            pcall(function() S[mc.cur]:update(1.0, vol, nil) end)
        end
    end
end
local last_comb = nil

local function make(name)
    local ok, snd = pcall(function() return host:create_sound("Aircrafts/DA20-C1/" .. name) end)
    if ok and snd then S[name] = snd end
end

local function loop(name, on, pitch, gain)
    local s = S[name]
    if not s then return end
    if on and gain > 0.002 then
        if not playing[name] then s:play_continue(); playing[name] = true end
        s:update(pitch, gain, nil)
    elseif playing[name] then
        s:stop(); playing[name] = false
    end
end

-- a sound played once, at a pitch and loudness of its own
local function once(name, pitch, gain)
    if not S[name] or gain < 0.01 then return end
    S[name]:play_once()
    pcall(function() S[name]:update(pitch, gain, nil) end)
end
local function handling(gs, canopy)
    -- brakes: squeal at taxi speed, and just before the aircraft stops
    local brake = math.max(pget("DA20_BRAKE_L"), pget("DA20_BRAKE_R"))
    local slow = clamp((gs - 1.0) / 1.5, 0, 1) * clamp((17 - gs) / 9, 0, 1)
    loop("brake_squeal", pget("DA20_WOW") > 0.5 and brake > 0.12, 0.90 + 0.012 * clamp(gs, 0, 17), 0.22 * slow * clamp((brake - 0.12) / 0.5, 0, 1))
    -- structure: something breaks; shaking beyond the never-exceed speed
    local crack = pget("DA20_CRACK_SEQ")
    if last_crack and crack > last_crack then once("airframe_crack", 1.0, 1.0) end
    last_crack = crack
    local fl = pget("DA20_FLUTTER")
    loop("flutter", fl > 0.02, 0.85 + 0.3 * fl, clamp(fl, 0, 1))
end

function post_initialize()
    local ok = pcall(function() host = create_sound_host("COCKPIT", "2D", 0, 0, 0) end)
    if not ok or not host then return end
    for _, n in ipairs({ "engine_idle", "engine_power", "engine_soft", "engine_fire", "prop_wind", "starter", "stall_horn", "flap_motor", "trim_motor",
                         "fuel_pump", "avionics_fan", "click", "ground_roll", "gyro", "g500_alert", "mkr_outer", "mkr_middle", "prop_strike", "prop_shake", "rain",
                         "brake_squeal", "airframe_crack", "flutter", "com_noise", "elt_sweep" }) do
        make(n)
    end
    for n in pairs(VOICE_LEN) do make(n) end
    for c in pairs(MORSE_LEN) do make("mc_" .. c) end
    -- the ELT's horn is heard from where the box is: behind the right seat
    local ok3, h3 = pcall(function() return create_sound_host("COCKPIT_ELT", "3D", -1.0, 0.1, 0.35) end)
    for _, n in ipairs({ "elt_alert", "elt_beep" }) do
        local ok4, snd = pcall(function() return ((ok3 and h3) or host):create_sound("Aircrafts/DA20-C1/" .. n) end)
        if ok4 and snd then S[n] = snd end
    end
    last_aural = pget("DA20_TFC_AURAL_SEQ")
    last_mute = pget("DA20_TFC_MUTE_SEQ")
    last_click = pget("DA20_CLICK_SEQ")
    last_tone, last_mins = pget("DA20_G500_TONE_SEQ"), pget("DA20_G500_MIN_SEQ")
    last_xpdr, last_horn = pget("DA20_XPDR_VOICE_SEQ"), pget("DA20_ELT_HORN")
end

function update()
    if not host then return end
    local rpm = pget("DA20_RPM")
    local comb = pget("DA20_COMBUSTION")
    local thr = pget("DA20_THROTTLE_POS")
    local ias = pget("DA20_IAS_KT")
    local canopy = pget("DA20_CANOPY")
    local open = 1.0 + 1.5 * canopy

    -- engine, from recordings of a light single (tools/gen_engine_sounds.py): idle at 897 rpm, full power and throttle
    -- closed at 2430 rpm, each played faster or slower with the rpm. Idle blends into the others between 1050 and 1550 rpm.
    local hi = clamp((rpm - 1050) / 500, 0, 1)
    local w_lo, w_hi = math.cos(hi * math.pi / 2), math.sin(hi * math.pi / 2)
    local load = clamp((thr - 0.08) * 1.25, 0, 1)
    -- not firing (mixture cut, failure): the propeller and the compressions are still heard, quietly
    local turning = clamp(rpm / 700, 0, 1)
    local fire = 0.22 * turning + (1 - 0.22 * turning) * comb
    loop("engine_idle", rpm > 60, clamp(rpm / 897, 0.2, 2.0), w_lo * fire * 0.75 * open)
    loop("engine_power", rpm > 600, clamp(rpm / 2430, 0.3, 1.4), w_hi * comb * math.sqrt(load) * (0.6 + 0.4 * clamp(rpm / 2430, 0, 1)) * open)
    loop("engine_soft", rpm > 600, clamp(rpm / 2430, 0.3, 1.4), w_hi * fire * math.sqrt(1 - load) * open)
    -- the first firings when it catches
    if last_comb and comb > 0.25 and last_comb <= 0.25 and rpm < 900 and S.engine_fire then S.engine_fire:play_once() end
    last_comb = comb
    -- propeller blade swish / windmilling + airflow
    local swish = clamp(rpm / 2600, 0, 1) ^ 2 * 0.25 + clamp(ias / 130, 0, 1.3) ^ 2 * 0.45
    loop("prop_wind", swish > 0.01, 0.7 + 0.5 * clamp(ias / 130, 0, 1.3) + 0.2 * clamp(rpm / 2600, 0, 1), swish * open)
    -- rain drumming on the canopy (DA20_RAIN from the flight model: weather of the mission, below the cloud base), harder the faster one flies
    local rain = pget("DA20_RAIN")
    loop("rain", rain > 0.01, 1.0 + 0.10 * clamp(ias / 130, 0, 1.3), rain * (0.45 + 0.50 * clamp(ias / 100, 0, 1.3)) * (1 - 0.5 * canopy))
    -- starter
    local st = pget("DA20_STARTER_ENGAGED") > 0.5
    loop("starter", st, clamp(0.6 + rpm / 500, 0.6, 1.4), 0.6)
    -- pneumatic stall horn (no electrical power needed)
    loop("stall_horn", pget("DA20_STALL_HORN") > 0.5, 1.0, 0.7)
    -- motors and pumps
    loop("flap_motor", pget("DA20_FLAP_MOVING") > 0.5 and bus_ok() and cb_in("FLAPS"), 1.0, 0.35)
    loop("trim_motor", false, 1.0, 0.25)        -- the DA20 trim actuator is not audible in the cabin
    local pump = bus_ok() and cb_in("FUEL_PUMP") and (pget("DA20_SW_FUELPUMP") > 0.5 or pget("DA20_SW_PRIME") > 0.5)
    loop("fuel_pump", pump, pget("DA20_SW_PRIME") > 0.5 and 1.25 or 1.0, 0.18)
    loop("avionics_fan", av_ok() and cb_in("COOLING"), 1.0, 0.06)      -- EQUIP COOLING breaker
    loop("gyro", pget("DA20_STBY_GYRO") > 0.05, 0.5 + 0.5 * pget("DA20_STBY_GYRO"), 0.05 * pget("DA20_STBY_GYRO"))   -- standby horizon, runs down slowly
    -- ground roll rumble
    local agl_ground = pget("DA20_WOW") > 0.5
    local vx, _, vz = sensor.getSelfVelocity()
    local gs = math.sqrt(vx * vx + vz * vz) / 0.514444
    loop("ground_roll", agl_ground and gs > 2, clamp(0.6 + gs / 60, 0.6, 1.6), clamp(gs / 50, 0, 0.6))
    handling(gs, canopy)
    -- switch clicks
    local seq = pget("DA20_CLICK_SEQ")
    if seq ~= last_click then
        last_click = seq
        if S.click then S.click:play_once() end
    end
    -- everything that comes through the audio panel is silent without it; in a shared cockpit its PILOT key cuts the right seat off
    -- from the radios, not from the alerts
    local panel = av_ok() and pget("DA20_AUDIO_PWR") > 0.5
    local radios = panel and (pget("DA20_LINK_MODE") < 1.5 or pget("DA20_R_RADIOS") > 0.5)
    local right = pget("DA20_LINK_MODE") > 1.5
    local rx1, rx2 = pget(right and "DA20_R_COM1_RX" or "DA20_COM1_RX") > 0.5, pget(right and "DA20_R_COM2_RX" or "DA20_COM2_RX") > 0.5
    -- G500 altitude alerter
    local tone = pget("DA20_G500_TONE_SEQ")
    if tone ~= last_tone then
        last_tone = tone
        if S.g500_alert and panel then S.g500_alert:play_once() end
    end
    -- its "Minimums, minimums", and the two voices of the transponder (odd: leaving altitude, even: timer expired)
    local mins = pget("DA20_G500_MIN_SEQ")
    if mins ~= last_mins then last_mins = mins; voice_q[#voice_q + 1] = "g500_minimums" end
    local xv = pget("DA20_XPDR_VOICE_SEQ")
    if xv ~= last_xpdr then last_xpdr = xv; voice_q[#voice_q + 1] = xv % 2 == 1 and "xpdr_altitude" or "xpdr_timer" end
    -- marker beacon tones through the GMA 340 (outer 400 Hz dashes, middle 1300 Hz dot-dash)
    local mt = radios and pget("DA20_MKR_TONE") or 0
    loop("mkr_outer", mt > 0.5 and mt < 1.5, 1.0, 1.0)
    loop("mkr_middle", mt > 1.5 and mt < 2.5, 1.0, 1.0)
    -- NAV1 on the audio panel: identification of the station on the GNS 430's VLOC frequency, at its VLOC volume
    local id = P("DA20_NAV1_IDENT"):get()
    morse((type(id) == "string" and radios and pget("DA20_NAV1_SEL") > 0.5) and (string.gsub(id, "[^%w]", "")) or "", pget("DA20_VLOC_VOL"))
    -- receiver noise while the squelch of a COM radio is switched off (its volume knob pushed / pulled) and the radio is selected
    local hiss = math.max(rx1 and pget("DA20_COM1_NOISE") or 0, rx2 and pget("DA20_COM2_NOISE") or 0)
    loop("com_noise", hiss > 0.02, 1.0, 0.35 * hiss)
    -- ELT: horn on the box; its swept tone in a COM radio tuned to 121.5
    local horn = pget("DA20_ELT_HORN")
    if horn ~= last_horn then
        last_horn = horn
        local s = S[horn % 1 > 0.25 and "elt_beep" or "elt_alert"]
        if s then s:play_once() end
    end
    if pget("DA20_ELT_ON") < 0.5 and S.elt_alert and elt_was then S.elt_alert:stop() end
    elt_was = pget("DA20_ELT_ON") > 0.5
    local sweep = 0
    if pget("DA20_ELT_TX") > 0.5 then
        local function on(rx, pwr, f, v) return (rx and pget(pwr) > 0.5 and math.abs(pget(f) - 121.5) < 0.012) and pget(v) or 0 end
        sweep = math.max(on(rx1, "DA20_COM1_PWR", "DA20_COM1_MHZ", "DA20_COM1_VOL"), on(rx2, "DA20_COM2_PWR", "DA20_COM2_HEARD", "DA20_COM2_VOL"))
    end
    loop("elt_sweep", sweep > 0.01, 1.0, 0.7 * sweep)
    -- propeller strike, and the shaking of a bent propeller at its own speed
    local strike = pget("DA20_PROP_STRIKE")
    if last_strike and strike > last_strike + 0.05 and S.prop_strike then S.prop_strike:play_once() end
    last_strike = strike
    loop("prop_shake", strike > 0 and rpm > 80, clamp(rpm / 2100, 0.1, 1.4), strike * clamp(rpm / 1500, 0, 1))
    -- traffic advisory voice (TAS through the audio panel); MUTE stops it
    local aural = pget("DA20_TFC_AURAL_SEQ")
    if aural ~= last_aural then
        last_aural = aural
        local clk, hl, d = pget("DA20_TFC_CLK"), pget("DA20_TFC_HL"), pget("DA20_TFC_DIST")
        if pget("DA20_TFC_VOICE") > 0.5 then
            voice_q = { "tfc_tt", "tfc_c" .. clamp(math.floor(clk + 0.5), 1, 12), hl > 0.5 and "tfc_high" or (hl < -0.5 and "tfc_low" or "tfc_same"),
                        "tfc_d" .. clamp(math.floor(d + 0.5), 0, 6) }
        else
            voice_q = { "tfc_tt" }
        end
        voice_t = 0
    end
    local mute = pget("DA20_TFC_MUTE_SEQ")
    if mute ~= last_mute then
        last_mute = mute
        voice_q = {}
        if voice_cur and S[voice_cur] then S[voice_cur]:stop() end
        voice_cur = nil
    end
    if not panel then voice_q = {} end
    voice_t = voice_t - DT
    if voice_t <= 0 and #voice_q > 0 then
        voice_cur = table.remove(voice_q, 1)
        if S[voice_cur] then S[voice_cur]:play_once() end
        voice_t = (VOICE_LEN[voice_cur] or 0.8) + 0.25   -- + 0.05 s tail in each clip = the same 0.3 s pause as inside "traffic, traffic"
    end
end

need_to_be_closed = false
