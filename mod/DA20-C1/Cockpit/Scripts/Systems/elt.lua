-- 406 MHz emergency locator transmitter, strapped down in the baggage area behind the right seat; works like the ACK E-04 (its manual, section 8).
--   toggle: ARM (g-switch may trigger it) - OFF - ON (starts at once). It runs on its own battery.
--   A crash (the flight model's g-switch: a sudden loss of forward speed, or a very hard blow) sets it off while armed.
--   Active: the red light flashes, the horn gives nine beeps, again every 50 seconds, and the swept tone is on 121.5 MHz: tune a COM radio to hear it.
--   From OFF to ARM it tests itself: one second on 121.5 (three sweeps), then one flash with one beep = all is well.
--   Back to OFF silences and resets it.
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")
local dev = da20_link_dev(GetSelf())
local DT = 0.05
make_default_activity(DT)

local sw = 0                     -- 0 ARM, 0.5 OFF, 1 ON
local active, since = false, 0
local impact = nil
local t = 0
local test, was_off = nil, false -- self test: seconds since it began

local KEYS = { [device_commands.elt_arm] = 0, [device_commands.elt_off] = 0.5, [device_commands.elt_on] = 1 }
dev:listen_command(device_commands.elt_switch)
for c in pairs(KEYS) do dev:listen_command(c) end

function post_initialize()
    dev:performClickableAction(device_commands.elt_switch, 0, false)      -- flown armed
end

function SetCommand(command, value)
    if KEYS[command] then                      -- keys move the switch
        if value > 0.5 then
            local v = KEYS[command]
            SetCommand(device_commands.elt_switch, v)
            dev:performClickableAction(device_commands.elt_switch, v, false)
        end
        return
    end
    if command ~= device_commands.elt_switch then return end
    if math.abs(value - sw) > 0.1 then da20_click() end
    sw = value
end

function update()
    t = t + DT
    local seq = pget("DA20_IMPACT_SEQ")
    local arm, on = sw < 0.25, sw > 0.75
    local go = active
    if impact and seq > impact and arm then go = true end
    impact = seq
    if on then go = true elseif not arm then go = false end
    if go and not active then since = t; test = nil end
    active = go
    -- horn: DA20_ELT_HORN counts, + 0.5 = a single beep (Systems/sounds.lua)
    local horn = math.floor(pget("DA20_ELT_HORN"))
    if active and (t - since) % 50 < DT then pset("DA20_ELT_HORN", horn + 1) end
    if arm and was_off and not active then test = 0 end
    was_off = not arm and not on
    local flash = active and (t - since) % 1.0 < 0.5
    local radio = active
    if test then
        local t0 = test
        test = test + DT
        if not arm then test = nil
        else
            radio = test < 1.0
            flash = test > 1.7 and test < 2.1
            if t0 < 1.7 and test >= 1.7 then pset("DA20_ELT_HORN", horn + 1.5) end
            if test > 2.5 then test = nil end
        end
    end
    pset("DA20_ELT_ON", active and 1 or 0)
    pset("DA20_ELT_TX", radio and 1 or 0)
    pset("DA20_LED_ELT", flash and 1 or 0)
end

da20_link_install("ELT", DT)
need_to_be_closed = false
