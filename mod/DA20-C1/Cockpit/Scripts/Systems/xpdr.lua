-- GTX 330 Mode S transponder (GTX 330 Pilot's Guide 190-00207-00, software 7):
--   mode keys OFF / STBY / ON / ALT. On the ground it goes to GND by itself (no replies), at lift-off back to ALT; a mode key pressed on the
--   ground overrides that. IDENT (18 s). VFR (code 7000; pressed again restores the previous code)
--   code entry with 0 - 7: the new code counts with its fourth digit. CLR goes back one digit (from the first one, or with CRSR: the old
--   code stays); up to 5 s after the fourth digit CLR takes that one back
--   FUNC steps the function display: PRESSURE ALT (arrow: climbing / descending, two sizes), FLIGHT TIME, ALT MONITOR, OAT / DALT, COUNT UP,
--   COUNT DOWN, CONTRAST, DISPLAY, ADS-B TX. START/STOP runs the timers, the altitude monitor and ADS-B, CLR resets the timers,
--   CRSR begins the count down time (hours, minutes, seconds: all six digits), 8 / 9 adjust contrast and backlight
--   Voices: "Leaving altitude", "Timer expired" (Systems/sounds.lua)
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")
local dev = da20_link_dev(GetSelf())
local DT = 0.1
make_default_activity(DT)

local VFR = "7000"
local code, prev_code = "7000", nil
local entry, done_t = nil, 0    -- digits being entered; time left to take the fourth one back
local mode = "ALT"              -- key pressed: OFF / STBY / ON / ALT
local gnd, wow_t, was_air = nil, 0, nil      -- GND by itself; seconds on the ground
local ident_timer = 0
local PAGES = { "PRESSURE ALT", "FLIGHT TIME", "ALT MONITOR", "OAT/DALT", "COUNT UP", "COUNT DOWN", "CONTRAST", "DISPLAY", "ADS-B TX" }
local page = 1
local flt = { t = 0, run = false }
local up = { t = 0, run = false }
local down = { t0 = 300, t = 300, run = false, entry = nil, expired = false }
local LIMIT = 200               -- altitude monitor: feet
local mon = { on = false, ref = 0, warn = false }
local contrast, backlight = 7, 10          -- of 10
local adsb = true
local boot_t = -1
local GROUND_DELAY = 24         -- seconds from the touchdown to GND

for i = 0, 9 do dev:listen_command(device_commands["xpdr_" .. i]) end
for _, c in ipairs({ "xpdr_ident", "xpdr_off", "xpdr_stby", "xpdr_on", "xpdr_alt", "xpdr_vfr", "xpdr_func", "xpdr_crsr",
                     "xpdr_startstop", "xpdr_clr" }) do dev:listen_command(device_commands[c]) end

local function hms(t)
    t = math.max(0, math.floor(t))
    return string.format("%02d:%02d:%02d", math.floor(t / 3600) % 100, math.floor(t / 60) % 60, t % 60)
end
local function say(altitude)                   -- odd numbers: "Leaving altitude", even ones: "Timer expired"
    local s = pget("DA20_XPDR_VOICE_SEQ") + 1
    if (s % 2 == 1) ~= altitude then s = s + 1 end
    pset("DA20_XPDR_VOICE_SEQ", s)
end
-- altitude and temperature come from the G500's air data computer
local function air_data() return cb_in("ADC") and pget("DA20_FAIL_ADC") < 0.5 end

function post_initialize()
    mode = da20_is_hot() and "ALT" or "STBY"
end

local function digit(i)
    if down.entry then
        local e = down.entry
        if (#e == 2 or #e == 4) and i > 5 then return end               -- tens of minutes and seconds
        e[#e + 1] = i
        if #e == 6 then
            down.t0 = (e[1] * 10 + e[2]) * 3600 + (e[3] * 10 + e[4]) * 60 + e[5] * 10 + e[6]
            down.t, down.entry, down.expired = down.t0, nil, false
        end
    elseif PAGES[page] == "CONTRAST" and i >= 8 then contrast = clamp(contrast + (i == 9 and 1 or -1), 0, 10)
    elseif PAGES[page] == "DISPLAY" and i >= 8 then backlight = clamp(backlight + (i == 9 and 1 or -1), 0, 10)
    elseif i <= 7 then
        entry = (entry or "") .. i
        done_t = 0
        if #entry == 4 then
            if entry ~= code then prev_code = code end
            code, entry, done_t = entry, nil, 5
        end
    end
end

local MODE = { [device_commands.xpdr_off] = "OFF", [device_commands.xpdr_stby] = "STBY", [device_commands.xpdr_on] = "ON", [device_commands.xpdr_alt] = "ALT" }
function SetCommand(command, value)
    if value < 0.5 then return end   -- act on press only
    local dc = device_commands
    da20_click()
    if MODE[command] then
        mode = MODE[command]
        if boot_t >= 0 then gnd = false end                            -- by hand
        return
    end
    if pget("DA20_XPDR_PWR") < 0.5 or boot_t < 3 then return end
    for i = 0, 9 do if command == dc["xpdr_" .. i] then digit(i) return end end
    local p = PAGES[page]
    if command == dc.xpdr_ident then ident_timer = 18
    elseif command == dc.xpdr_vfr then
        if code == VFR and prev_code then code, prev_code = prev_code, nil elseif code ~= VFR then prev_code, code = code, VFR end
        entry = nil
    elseif command == dc.xpdr_func then page = page % #PAGES + 1; down.entry = nil
    elseif command == dc.xpdr_crsr then
        if entry then entry = nil
        elseif p == "COUNT DOWN" then if down.entry then down.entry = nil else down.entry = {}; down.run = false end end
    elseif command == dc.xpdr_clr then
        if entry then entry = #entry > 0 and string.sub(entry, 1, -2) or nil                    -- (nil: the old code stays)
        elseif down.entry then if #down.entry > 0 then table.remove(down.entry) else down.entry = nil end
        elseif done_t > 0 then entry, done_t = string.sub(code, 1, 3), 0
        elseif p == "FLIGHT TIME" then flt.t = 0
        elseif p == "COUNT UP" then up.t = 0
        elseif p == "COUNT DOWN" then down.t, down.expired = down.t0, false end
    elseif command == dc.xpdr_startstop then
        if p == "FLIGHT TIME" then flt.run = not flt.run
        elseif p == "COUNT UP" then up.run = not up.run
        elseif p == "COUNT DOWN" then down.run, down.entry = not down.run, nil
        elseif p == "ADS-B TX" then adsb = not adsb
        elseif p == "ALT MONITOR" then
            mon.on, mon.warn = not mon.on and air_data(), false
            mon.ref = pget("DA20_PALT_FT")
        end
    end
end

local function timers(air)
    if done_t > 0 then done_t = done_t - DT end
    if ident_timer > 0 then ident_timer = ident_timer - DT end
    if flt.run then flt.t = flt.t + DT end
    if up.run then up.t = up.t + DT end
    if down.run then
        down.t = down.t + (down.expired and DT or -DT)
        if down.t <= 0 and not down.expired then down.expired = true; down.t = 0; say(false) end
    end
end

-- on the ground: GND by itself; the flight timer runs from lift-off to touchdown
local function air_ground()
    local air = pget("DA20_WOW") < 0.5
    if was_air == nil then was_air = air; gnd = not air; wow_t = 0 end
    if air and not was_air then flt.run = true; gnd = false
    elseif was_air and not air then flt.run = false; wow_t = 0 end
    if not air then
        wow_t = wow_t + DT
        if wow_t >= GROUND_DELAY and wow_t - DT < GROUND_DELAY then gnd = true end
    end
    was_air = air
end

local function monitor(palt)
    if not mon.on then return end
    local d = palt - mon.ref
    if not air_data() or math.abs(d) > 1000 + LIMIT then mon.on, mon.warn = false, false return end
    if not mon.warn and math.abs(d) > LIMIT then mon.warn = true; page = 3; down.entry = nil; say(true)
    elseif mon.warn and math.abs(d) < 100 then mon.warn = false end
end

local function show(lbl, fn, big, small, v)
    P("DA20_XPDR_FLBL"):set(lbl); pset("DA20_XPDR_FN", fn)
    P("DA20_XPDR_FL"):set(big or ""); P("DA20_XPDR_W"):set(small or ""); P("DA20_XPDR_V"):set(v or "")
end

local function function_display(t, palt)
    local p = PAGES[page]
    local on = t % 1.0 < 0.5
    if p == "PRESSURE ALT" then
        local vs = pget("DA20_VS_FPM")
        local ok = air_data()
        show(p, 2, nil, nil, ok and string.format("%03d", math.max(0, math.floor(palt / 100 + 0.5))) or "---")
        pset("DA20_XPDR_TREND", (not ok or math.abs(vs) < 300) and 0 or (vs > 0 and 1 or -1) * (math.abs(vs) >= 1000 and 2 or 1))
    elseif p == "FLIGHT TIME" then show(p, 1, hms(flt.t))
    elseif p == "ALT MONITOR" then
        if not mon.on then show(p, 1, "OFF") return end
        local d = palt - mon.ref
        show(p, 3, nil, (mon.warn and not on) and "" or (math.abs(d) < 50 and "" or (d > 0 and "ABOVE" or "BELOW")), string.format("%d", math.floor(math.abs(d) / 100 + 0.5) * 100))
    elseif p == "OAT/DALT" then
        local oat = pget("DA20_OAT_C")
        local dalt = palt + 120 * (oat - (15 - 1.98 * palt / 1000))
        if air_data() then show("", 4, nil, string.format("%d\194\176", math.floor(oat + 0.5)), string.format("%d", math.floor(dalt + 0.5))) else show("", 4, nil, "--", "----") end
    elseif p == "COUNT UP" then show(p, 1, hms(up.t))
    elseif p == "COUNT DOWN" then
        if down.entry then
            local s, e = "", down.entry
            for i = 1, 6 do s = s .. (e[i] or (i == #e + 1 and " " or "-")) .. ((i == 2 or i == 4) and ":" or "") end
            show(p, 6, s); pset("DA20_XPDR_CDC", #e + 1 + math.floor(#e / 2))
        else show(down.expired and (on and "EXPIRED" or "") or p, 1, hms(down.t)) end
    elseif p == "CONTRAST" then show(p, 5); pset("DA20_XPDR_BAR", contrast)
    elseif p == "DISPLAY" then show(p, 5); pset("DA20_XPDR_BAR", backlight)
    else show(p, 1, adsb and "ON" or "OFF") end
end

function update()
    local pwr = av_ok() and cb_in("XPDR") and mode ~= "OFF"
    pset("DA20_XPDR_PWR", pwr and 1 or 0)
    air_ground()
    if not pwr then boot_t = -1; pset("DA20_XPDR_ACTIVE", 0); entry, ident_timer, adsb, mon.on, mon.warn = nil, 0, true, false, false return end
    if boot_t < 0 then boot_t = 0 end
    boot_t = boot_t + DT
    local t = get_model_time()
    timers()
    local palt = pget("DA20_PALT_FT")
    monitor(palt)
    local ready = boot_t >= 3
    local set = mode == "ON" or mode == "ALT"
    local answers = ready and set and not gnd
    pset("DA20_XPDR_ACTIVE", (ready and set) and 1 or 0)               -- (training missions look at this)
    pset("DA20_XPDR_BOOT", ready and 0 or 1)
    pset("DA20_XPDR_DIM", clamp(math.floor(pget("DA20_DISP_DIM") + (10 - backlight) * 0.45 + 0.5), 0, 9))
    pset("DA20_XPDR_FADE", clamp(5 - contrast, 0, 4))
    if not ready then pset("DA20_XPDR_REPLY", 0); pset("DA20_XPDR_NOADS", 0); return end
    -- code: the digits not entered yet are dashes, the next one stands in the cursor
    if entry then
        local n = #entry
        P("DA20_XPDR_CODE"):set(entry .. " " .. string.rep("-", 3 - n))
        pset("DA20_XPDR_CUR", n + 1); P("DA20_XPDR_CURCH"):set("-")
    else P("DA20_XPDR_CODE"):set(code); pset("DA20_XPDR_CUR", 0) end
    P("DA20_XPDR_MODE"):set((gnd and set) and "GND" or mode)
    local ident = ident_timer > 0 and set
    P("DA20_XPDR_IDENT"):set(ident and "IDENT" or "")
    pset("DA20_XPDR_NOADS", (not ident and set and (not adsb or pget("DA20_GPS_POS") < 0.5)) and 1 or 0)
    pset("DA20_XPDR_REPLY", (answers and (ident or math.floor(t * 1.3) % 3 == 0)) and 1 or 0)
    function_display(t, palt)
end

da20_link_install("XPDR", DT)
need_to_be_closed = false
