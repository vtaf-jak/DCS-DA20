-- Master / avionics / light switches, circuit breakers, panel lighting
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")
dofile(LockOn_Options.script_path .. "Systems/daylight.lua")
pcall(dofile, LockOn_Options.script_path .. "lighting_config.lua")
local LT = DA20_LIGHTS or {}

local dev = da20_link_dev(GetSelf())
make_default_activity(0.05)

local SW = {
    [device_commands.sw_bat]      = "DA20_SW_BAT",
    [device_commands.sw_gen]      = "DA20_SW_GEN",
    [device_commands.sw_avionics] = "DA20_SW_AVMASTER",
    [device_commands.sw_nav]      = "DA20_SW_NAV",
    [device_commands.sw_strobe]   = "DA20_SW_STROBE",
    [device_commands.sw_land]     = "DA20_SW_LAND",
    [device_commands.sw_taxi]     = "DA20_SW_TAXI",
    [device_commands.sw_epu]      = "DA20_SW_EPU",
    [device_commands.sw_pitot]    = "DA20_SW_PITOT",
    [device_commands.sw_map]      = "DA20_SW_MAP",
}
local TOGGLE = {
    [device_commands.bat_toggle]      = device_commands.sw_bat,
    [device_commands.gen_toggle]      = device_commands.sw_gen,
    [device_commands.avionics_toggle] = device_commands.sw_avionics,
    [device_commands.nav_toggle]      = device_commands.sw_nav,
    [device_commands.strobe_toggle]   = device_commands.sw_strobe,
    [device_commands.land_toggle]     = device_commands.sw_land,
    [device_commands.taxi_toggle]     = device_commands.sw_taxi,
    [device_commands.map_toggle]      = device_commands.sw_map,
}
local CBS = { "GEN", "PFD", "ENG_INST", "FUEL_PUMP", "FLAPS", "TRIM", "STARTER", "AVIONICS",
              "COM_NAV", "XPDR", "AUDIO", "NAV_LT", "STROBE", "LAND_LT", "TAXI_LT", "INST_LT",
              "BATTERY", "GEN_CONTROL", "MASTER_CTRL", "COM1", "COM2", "AH", "TAS", "COOLING", "FUEL_PRESS", "EGT",
              "FUEL_QTY", "ADC", "AHRS" }
local CB_CMD = {}
for _, n in ipairs(CBS) do
    local c = device_commands["cb_" .. string.lower(n)]
    if c then CB_CMD[c] = n end
end
-- the DA20-C1 breaker panel combines some lights on one breaker: TAXI/MAP ACL (taxi, map, strobe) and INST LT NAV LT
local CB_ALSO = { TAXI_LT = { "STROBE" }, INST_LT = { "NAV_LT" } }

local state = {}

for cmd, _ in pairs(SW) do dev:listen_command(cmd) end
for cmd, _ in pairs(TOGGLE) do dev:listen_command(cmd) end
for cmd, _ in pairs(CB_CMD) do dev:listen_command(cmd) end
dev:listen_command(device_commands.inst_lt)
dev:listen_command(device_commands.inst_lt_inc)
dev:listen_command(device_commands.inst_lt_dec)
dev:listen_command(device_commands.master_toggle)
dev:listen_command(device_commands.ann_test_l)
dev:listen_command(device_commands.ann_test_r)

-- warning lights left of the rpm gauge: two units, GEN | CANOPY and START | EPU. Pressing the front of a unit tests its lamps;
-- the test is fed from the FUEL PRESS / OIL PRESS breaker
local ann_test = { false, false }
local LAMPS = { { "GEN", 1 }, { "CANOPY", 1 }, { "START", 2 }, { "EPU", 2 } }

local function set_switch(cmd, on, move_clickable)
    state[cmd] = on
    pset(SW[cmd], on and 1 or 0)
    if move_clickable then dev:performClickableAction(cmd, on and 1 or 0, false) end
end

function post_initialize()
    pset("DA20_LUA_ALIVE", 1)
    local hot = da20_is_hot()
    for cmd, _ in pairs(SW) do set_switch(cmd, false, true) end
    for cmd, n in pairs(CB_CMD) do pset("DA20_CB_" .. n .. "_PULLED", 0); dev:performClickableAction(cmd, 0, false) end
    if hot then
        set_switch(device_commands.sw_bat, true, true)
        set_switch(device_commands.sw_gen, true, true)
        set_switch(device_commands.sw_avionics, true, true)
        set_switch(device_commands.sw_nav, true, true)
        set_switch(device_commands.sw_strobe, true, true)
    end
    -- the dimmer is off by day; a mission that starts after dark finds it turned up
    local night = da20_night()
    pset("DA20_NIGHT", night)
    local dim = night > 0.4 and 0.6 or 0
    pset("DA20_INST_LT", dim)
    dev:performClickableAction(device_commands.inst_lt, dim, false)
end

function SetCommand(command, value)
    if SW[command] then
        local on = as_bool(value)
        set_switch(command, on, false)
        da20_click()
    elseif TOGGLE[command] then
        local target = TOGGLE[command]
        local on = not state[target]
        SetCommand(target, on and 1 or 0)
        dev:performClickableAction(target, on and 1 or 0, false)
    elseif command == device_commands.master_toggle then
        local on = not state[device_commands.sw_bat]
        SetCommand(device_commands.sw_bat, on and 1 or 0)
        SetCommand(device_commands.sw_gen, on and 1 or 0)
        dev:performClickableAction(device_commands.sw_bat, on and 1 or 0, false)
        dev:performClickableAction(device_commands.sw_gen, on and 1 or 0, false)
    elseif CB_CMD[command] then
        local pulled = as_bool(value) and 1 or 0
        pset("DA20_CB_" .. CB_CMD[command] .. "_PULLED", pulled)
        for _, also in ipairs(CB_ALSO[CB_CMD[command]] or {}) do pset("DA20_CB_" .. also .. "_PULLED", pulled) end
        da20_click()
    elseif command == device_commands.inst_lt then
        pset("DA20_INST_LT", clamp(value, 0, 1))
    elseif command == device_commands.inst_lt_inc or command == device_commands.inst_lt_dec then
        local v = clamp(pget("DA20_INST_LT") + (command == device_commands.inst_lt_inc and 0.1 or -0.1), 0, 1)
        pset("DA20_INST_LT", v)
        dev:performClickableAction(device_commands.inst_lt, v, false)
    elseif command == device_commands.tfc_mute then
        -- traffic alert MUTE: silences the TAS aural alert for the traffic advisories shown now (G500 device)
        if value > 0 then da20_click(); pset("DA20_TFC_MUTE_SEQ", pget("DA20_TFC_MUTE_SEQ") + 1) end
    elseif command == device_commands.ann_test_l then ann_test[1] = value > 0.5; da20_click()
    elseif command == device_commands.ann_test_r then ann_test[2] = value > 0.5; da20_click()
    end
end

local night_t, jam_t = 0, 0
function update()
    -- bent flap drive: the motor pushes against it, and after a moment the FLAPS breaker pops
    jam_t = (pget("DA20_FLAP_JAM") > 0.5 and bus_ok() and cb_in("FLAPS")) and jam_t + 0.05 or 0
    if jam_t > 1.5 then
        jam_t = 0
        pset("DA20_CB_FLAPS_PULLED", 1); dev:performClickableAction(device_commands.cb_flaps, 1, false); da20_click()
    end
    pset("DA20_LUA_ALIVE", 1)
    local test_ok = bus_ok() and cb_in("FUEL_PRESS")
    for _, l in ipairs(LAMPS) do
        pset("DA20_LAMP_" .. l[1], (pget("DA20_ANN_" .. l[1]) > 0.5 or (ann_test[l[2]] and test_ok)) and 1 or 0)
    end
    pset("DA20_ANN_TEST", (ann_test[1] and test_ok and 1 or 0) + (ann_test[2] and test_ok and 2 or 0))       -- (training missions look at this)
    night_t = night_t - 0.05
    if night_t <= 0 then night_t = 1.0; pset("DA20_NIGHT", da20_night()) end
    local night = pget("DA20_NIGHT")
    -- INST LT knob: gauge / key lighting and the two overhead panel lamps; the lamps fade with the bus voltage. The model's
    -- lights reach their design brightness at argument 0.5 (lighting_config.lua can go up to twice that).
    local v = clamp((pget("DA20_BUS_V") - 8) / 5, 0, 1)
    local lit = cb_in("INST_LT") and pget("DA20_INST_LT") * v or 0
    pset("DA20_PANEL_LIGHT", clamp(lit * 0.5 * (LT.backlight or 1), 0, 1))
    pset("DA20_FLOOD_LIGHT", clamp(lit * 0.5 * (LT.flood or 1), 0, 1))
    pset("DA20_MAP_LIGHT", (state[device_commands.sw_map] and cb_in("TAXI_LT")) and clamp(v * 0.5 * (LT.map or 1), 0, 1) or 0)
    -- photocells: indicator lights and radio displays (0 full .. 8 darkest) dim after dark
    local dim = clamp(night * (LT.night_dim or 1), 0, 1)
    pset("DA20_LED_DIM", dim)
    pset("DA20_DISP_DIM", math.floor(6 * dim + 0.5))
end

da20_link_install("ELEC", 0.05)
need_to_be_closed = false
