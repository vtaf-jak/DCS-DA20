-- Ignition key, mixture, throttle lever, fuel pump / prime, fuel valve, alternate air
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")

local dev = da20_link_dev(GetSelf())
local DT = 0.05
make_default_activity(DT)

local IGN_POS = { [0] = 0, [1] = 0.25, [2] = 0.5, [3] = 0.75, [4] = 1.0 }  -- OFF R L BOTH START
local ign = 0
local start_held = false        -- keyboard START (spring loaded)
local start_from_click = false
local start_timer = 0
local mixture = 1.0
local mix_rate = 0
local mix_hold = 0              -- time a richer / leaner key has been held
local pump, prime = false, false
local valve_closed, alt_air = false, false
local thr_sync = -1             -- throttle position last given to the clickable lever (follows the HOTAS axis)
local thr_wait = 0

local cmds = { "ignition", "ignition_start", "ignition_cycle", "ign_off", "ign_both", "sw_fuelpump", "sw_prime", "fuelpump_toggle",
               "prime_toggle", "mixture_click", "mixture_axis", "mixture_inc", "mixture_dec", "mixture_rich", "mixture_cutoff",
               "throttle_click", "fuel_valve", "fuel_valve_toggle", "alt_air", "mixture_stop", "training_fail" }
for _, c in ipairs(cmds) do dev:listen_command(device_commands[c]) end

-- training missions stop the engine here (no spark, whatever the key says), so nothing in the cockpit gives it away
local trn_fail = false
local function set_ign(i, move)
    ign = i
    pset("DA20_IGNITION", trn_fail and 0 or i)
    if move then dev:performClickableAction(device_commands.ignition, IGN_POS[i], false) end
end

local function set_mixture(m, move)
    mixture = clamp(m, 0, 1)
    pset("DA20_MIXTURE", mixture)
    if move then dev:performClickableAction(device_commands.mixture_click, mixture, false) end
end
local function set_alt_air(on, move) alt_air = on; pset("DA20_ALT_AIR", on and 1 or 0)
    if move then dev:performClickableAction(device_commands.alt_air, on and 1 or 0, false) end end

local function set_pump(on, move) pump = on; pset("DA20_SW_FUELPUMP", on and 1 or 0)
    if move then dev:performClickableAction(device_commands.sw_fuelpump, on and 1 or 0, false) end end
local function set_prime(on, move) prime = on; pset("DA20_SW_PRIME", on and 1 or 0)
    if move then dev:performClickableAction(device_commands.sw_prime, on and 1 or 0, false) end end
local function set_valve(closed, move) valve_closed = closed; pset("DA20_FUEL_VALVE_CLOSED", closed and 1 or 0)
    if move then dev:performClickableAction(device_commands.fuel_valve, closed and 1 or 0, false) end end

function post_initialize()
    set_valve(false, true)
    set_alt_air(false, true)
    set_prime(false, true)
    if da20_is_hot() then
        set_ign(3, true)
        set_mixture(1.0, true)
        set_pump(da20_in_air() and false or true, true)
    else
        set_ign(0, true)
        set_mixture(0.0, true)   -- idle cut-off
        set_pump(false, true)
    end
end

function SetCommand(command, value)
    if command == device_commands.ignition then
        local i = math.floor(value * 4 + 0.5)
        if i >= 4 then start_from_click = true; start_timer = 0 end
        set_ign(i, false)
        da20_click()
    elseif command == device_commands.ignition_start then
        start_held = value > 0.5
        if start_held then set_ign(4, true) elseif ign == 4 then set_ign(3, true) end
    elseif command == device_commands.ignition_cycle then
        set_ign((ign + 1) % 4, true); da20_click()
    elseif command == device_commands.ign_off then set_ign(0, true); da20_click()
    elseif command == device_commands.ign_both then set_ign(3, true); da20_click()
    elseif command == device_commands.sw_fuelpump then set_pump(as_bool(value), false); da20_click()
    elseif command == device_commands.sw_prime then set_prime(as_bool(value), false); da20_click()
    elseif command == device_commands.fuelpump_toggle then set_pump(not pump, true); da20_click()
    elseif command == device_commands.prime_toggle then set_prime(not prime, true); da20_click()
    elseif command == device_commands.mixture_click then set_mixture(value, false)
    elseif command == device_commands.mixture_axis then set_mixture((1 - value) * 0.5, true)
    -- richer / leaner: one press moves the lever one small step; held down it keeps moving after a short pause.
    -- (key release sends mixture_stop; a press with value 0 is treated as a release too)
    elseif command == device_commands.mixture_inc or command == device_commands.mixture_dec then
        if value > 0.5 then
            local s = command == device_commands.mixture_inc and 1 or -1
            set_mixture(mixture + s * 0.04, true)
            mix_rate, mix_hold = s * 0.25, 0
        else
            mix_rate = 0
        end
    elseif command == device_commands.mixture_stop then mix_rate = 0
    elseif command == device_commands.mixture_rich then set_mixture(1.0, true)
    elseif command == device_commands.mixture_cutoff then set_mixture(0.0, true)
    elseif command == device_commands.throttle_click then
        if math.abs(value - thr_sync) > 0.002 then            -- (not our own update below)
            thr_sync, thr_wait = value, 0.3
            dispatch_action(nil, Keys.ThrottleSet, clamp(value, 0, 1))
        end
    elseif command == device_commands.fuel_valve then set_valve(as_bool(value), false); da20_click()
    elseif command == device_commands.fuel_valve_toggle then set_valve(not valve_closed, true); da20_click()
    elseif command == device_commands.training_fail then trn_fail = value > 0.5; set_ign(ign, false)
    elseif command == device_commands.alt_air then set_alt_air(as_bool(value), false); da20_click()
    end
end

-- the lever on screen shows the real throttle position; its click element is told about axis and key movements, so that
-- the mouse carries on from there
local function throttle_lever()
    thr_wait = math.max(0, thr_wait - DT)
    local thr = clamp(pget("DA20_THROTTLE_POS"), 0, 1)
    if thr_wait == 0 and math.abs(thr - thr_sync) > 0.004 then
        thr_sync = thr
        dev:performClickableAction(device_commands.throttle_click, thr, false)
    end
end

function update()
    throttle_lever()
    if mix_rate ~= 0 then
        mix_hold = mix_hold + DT
        if mix_hold > 0.4 then set_mixture(mixture + mix_rate * DT, true) end
        if mix_hold > 8 or mixture <= 0 or mixture >= 1 then mix_rate = 0 end     -- never runs on by itself
    end
    -- spring loaded START: a clicked key returns to BOTH when the engine fires or after 15 s
    if ign == 4 and not start_held then
        start_timer = start_timer + DT
        if pget("DA20_RPM") > 700 or start_timer > 15 then
            set_ign(3, true)
            start_from_click = false
        end
    end
    local powered = bus_ok()
    pset("DA20_ANN_PRIME", (powered and prime and cb_in("FUEL_PUMP")) and 1 or 0)
    pset("DA20_ANN_START", (powered and pget("DA20_STARTER_ENGAGED") > 0.5) and 1 or 0)
end

da20_link_install("ENGINE_CTRL", DT, { here = { [device_commands.throttle_click] = true }, right = throttle_lever })
need_to_be_closed = false
