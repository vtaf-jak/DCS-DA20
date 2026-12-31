-- GMA 340 audio panel (Pilot's Guide 190-00149-10, installation manual 190-00149-01): selection keys with green LEDs, marker beacon
-- lamps and tones.
--   PILOT knob: fully left = off. Off, or without power, the pilot's headset and microphone hang directly on COM1 (fail-safe):
--               nothing else is heard, neither the alerts of the G500 nor the markers
--   COM1 / COM2: hear that radio (GNS 430W COM / SL40); both can be on at once
--   COM1 MIC / COM2 MIC: transmit on that radio, one at a time (also turns its audio on). Its light blinks while transmitting
--   COM 1/2 (split COM): the left seat has COM1, the right seat COM2, each for itself; pressed again = back
--   COM3, COM3 MIC: can be pressed, but do nothing and never light (this aircraft has two COM radios)
--   MKR / MUTE: mutes the marker now sounding (its lamp goes on, the next marker is heard again), otherwise marker audio on / off;
--               SENS: HI / LO
--   NAV1: hear the Morse identification of the VOR or ILS tuned on the GNS 430 (its VLOC volume knob sets the level)
--   PILOT: the left seat alone has the radios; CREW and neither: both seats
--   NAV2, DME, ADF, SPKR, PA: selections shown by their lights only
--   TEST: held, lights every light (lamp test)
--   A key on the stick (key bindings: "COM swap") changes the microphone between COM1 and COM2
-- The radios themselves are DCS radio devices, switched by the flight model DLL (efm/src/radio_link.cpp).
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")
local dev = da20_link_dev(GetSelf())
local DT = 0.05
make_default_activity(DT)

local rx = { com1 = true, com2 = false, nav1 = false, nav2 = false, dme = false, adf = false }
local mic = 1                    -- 1 = COM1, 2 = COM2
local split = false              -- COM 1/2
local mkr_audio = true
local mkr_muted_kind = 0         -- the marker whose tone MKR/MUTE silenced
local sens_hi = false
local spkr, pa = false, false
local iso = ""                   -- "" (ALL), "PILOT", "CREW"
local test = false
local knob = 0.5                 -- PILOT knob, 0 = off
local t = 0

local KEYS = { "gma_com1", "gma_com2", "gma_nav1", "gma_nav2", "gma_dme", "gma_adf", "gma_com1mic", "gma_com2mic", "gma_com12",
               "gma_com3", "gma_com3mic", "gma_mkr", "gma_sens", "gma_spkr", "gma_pa", "gma_pilot", "gma_crew", "gma_test", "com_ptt",
               "gma_vol", "gma_swap" }
for _, k in ipairs(KEYS) do dev:listen_command(device_commands[k]) end

local LEDS = { "COM1", "COM2", "NAV1", "NAV2", "DME", "ADF", "COM1MIC", "COM2MIC", "COM12", "SPKR", "PA", "PILOT", "CREW",
               "MKR", "HI", "LO", "MKR_A", "MKR_O", "MKR_M", "COM3", "COM3MIC" }

function post_initialize()
    dev:performClickableAction(device_commands.gma_vol, knob, false)
end

local function works() return av_ok() and cb_in("AUDIO") and knob > 0.04 end

function SetCommand(command, value)
    local dc = device_commands
    if command == dc.gma_vol then
        if (value > 0.04) ~= (knob > 0.04) then da20_click() end          -- the detent
        knob = value
        return
    elseif command == dc.gma_test then test = value > 0.5; if test then da20_click() end; return
    elseif command == dc.com_ptt then                                     -- microphone key: radio menu; held = transmitting
        pset("DA20_PTT_KEY", value > 0.5 and 1 or 0)
        if value > 0.5 then pset("DA20_PTT_SEQ", pget("DA20_PTT_SEQ") + 1) end
        return
    end
    if value < 0.5 then return end            -- keys act when pressed
    if command == dc.gma_swap then
        if works() and not split then mic = 3 - mic; rx[mic == 1 and "com1" or "com2"] = true end
        return
    end
    da20_click()
    if not works() then return end
    -- the radio selected for the microphone is always heard: its COM key does nothing
    if command == dc.gma_com1 then if mic ~= 1 then rx.com1 = not rx.com1 end
    elseif command == dc.gma_com2 then if mic ~= 2 then rx.com2 = not rx.com2 end
    elseif command == dc.gma_nav1 then rx.nav1 = not rx.nav1
    elseif command == dc.gma_nav2 then rx.nav2 = not rx.nav2
    elseif command == dc.gma_dme then rx.dme = not rx.dme
    elseif command == dc.gma_adf then rx.adf = not rx.adf
    elseif command == dc.gma_com1mic then if not split then mic = 1; rx.com1 = true end
    elseif command == dc.gma_com2mic then if not split then mic = 2; rx.com2 = true end
    elseif command == dc.gma_com12 then split = not split
    elseif command == dc.gma_mkr then
        local kind = pget("DA20_MKR_KIND")
        if kind > 0.5 and mkr_audio then mkr_muted_kind = kind else mkr_audio = not mkr_audio end
    elseif command == dc.gma_sens then sens_hi = not sens_hi
    elseif command == dc.gma_spkr then spkr = not spkr
    elseif command == dc.gma_pa then pa = not pa
    elseif command == dc.gma_pilot then iso = iso == "PILOT" and "" or "PILOT"
    elseif command == dc.gma_crew then iso = iso == "CREW" and "" or "CREW"
    end
end

local function flag(name, on) pset(name, on and 1 or 0) end

function update()
    t = t + DT
    local pwr = works()
    flag("DA20_AUDIO_PWR", pwr)
    flag("DA20_MKR_SENS_HI", sens_hi)
    pset("DA20_GMA_MIC", (pwr and not split) and mic or 1)
    flag("DA20_NAV1_SEL", pwr and rx.nav1)                       -- station identification (Systems/sounds.lua)
    -- what the two COM radios do (read by the flight model DLL), for each seat; panel dead: the left seat has COM1, the right none
    local rx1, rx2, tx1, tx2 = rx.com1, rx.com2, mic == 1, mic == 2
    if split then rx1, rx2, tx1, tx2 = true, false, true, false end
    if not pwr then rx1, rx2, tx1, tx2 = true, false, true, false end
    flag("DA20_COM1_RX", rx1); flag("DA20_COM2_RX", rx2); flag("DA20_COM1_TX", tx1); flag("DA20_COM2_TX", tx2)
    local right = pwr and iso ~= "PILOT"                         -- PILOT: the right seat is cut off from the radios
    if split then rx1, rx2, tx1, tx2 = false, true, false, true end
    flag("DA20_R_COM1_RX", right and rx1); flag("DA20_R_COM2_RX", right and rx2); flag("DA20_R_COM1_TX", right and tx1); flag("DA20_R_COM2_TX", right and tx2)
    flag("DA20_R_RADIOS", right)
    -- marker beacons (outer: blue lamp, 400 Hz dashes; middle: amber, 1300 Hz dot-dash), from the G500's receiver data
    local kind = pwr and pget("DA20_MKR_KIND") or 0
    if kind < 0.5 or kind ~= mkr_muted_kind then mkr_muted_kind = 0 end
    local blink = kind == 1 and 0.75 or 0.333
    local lamp_on = (t % (2 * blink)) < blink
    pset("DA20_MKR_TONE", (pwr and mkr_audio and kind > 0.5 and mkr_muted_kind ~= kind) and kind or 0)
    -- the light of the microphone key blinks once a second while its radio transmits
    local wink = t % 1.0 < 0.5
    local s1, s2 = pget("DA20_COM1_TXON") > 0.5, pget("DA20_COM2_TXON") > 0.5
    local on = {
        COM1 = rx.com1 or split, COM2 = rx.com2 or split, NAV1 = rx.nav1, NAV2 = rx.nav2, DME = rx.dme, ADF = rx.adf,
        COM1MIC = (split or mic == 1) and (not s1 or wink), COM2MIC = (split or mic == 2) and (not s2 or wink), COM12 = split,
        SPKR = spkr, PA = pa, PILOT = iso == "PILOT", CREW = iso == "CREW",
        MKR = mkr_audio, HI = sens_hi, LO = not sens_hi,
        MKR_A = kind == 3 and lamp_on, MKR_O = kind == 1 and lamp_on, MKR_M = kind == 2 and lamp_on,
    }
    for _, n in ipairs(LEDS) do
        pset("DA20_LED_" .. n, (pwr and (test or on[n])) and 1 or 0)
    end
end

da20_link_install("AUDIO_PANEL", DT, { here = { [device_commands.com_ptt] = true } })
need_to_be_closed = false
