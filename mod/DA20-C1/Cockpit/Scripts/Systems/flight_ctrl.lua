-- Flap selector, electric trim rocker, parking brake, canopy, cabin heat; flap / trim / canopy annunciators
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")

local dev = da20_link_dev(GetSelf())
local DT = 0.02
make_default_activity(DT)

local flap_sw = 0          -- 0 CRUISE, 1 T/O, 2 LDG
local trim_sw = 0
local trim_key = 0
local park = false
local canopy_target, canopy = 0, 0   -- 0 closed .. 1 open
local canopy_locked = true
local latch = 0                      -- canopy levers: 0 forward (locked) .. 1 back

local cmds = { "flap_switch", "flaps_up", "flaps_down", "trim", "trim_up", "trim_down", "trim_stop", "park_brake",
               "park_brake_toggle", "canopy", "canopy_toggle", "cabin_heat", "defrost" }
for _, c in ipairs(cmds) do dev:listen_command(device_commands[c]) end

local function set_flaps(i, move)
    flap_sw = clamp(i, 0, 2)
    pset("DA20_FLAP_SW", flap_sw)
    if move then dev:performClickableAction(device_commands.flap_switch, flap_sw * 0.5, false) end
end

local function set_park(on, move)
    park = on
    pset("DA20_PARK_BRAKE", on and 1 or 0)
    if move then dev:performClickableAction(device_commands.park_brake, on and 1 or 0, false) end
end

local function set_canopy(open, move)
    canopy_target = open and 1 or 0
    if move then dev:performClickableAction(device_commands.canopy, open and 1 or 0, false) end
end

function post_initialize()
    set_flaps(0, true)
    set_park(not da20_is_hot(), true)
    canopy, canopy_target, canopy_locked = 0, 0, true
    latch = 0
    pset("DA20_CANOPY", 0)
    pset("DA20_CANOPY_LATCH", 0)
    dev:performClickableAction(device_commands.cabin_heat, 0, false)
    dev:performClickableAction(device_commands.defrost, 0, false)
    pset("DA20_TRIM_SW", 0)
end

function SetCommand(command, value)
    if command == device_commands.flap_switch then set_flaps(math.floor(value * 2 + 0.5), false); da20_click()
    elseif command == device_commands.flaps_up then set_flaps(flap_sw - 1, true); da20_click()
    elseif command == device_commands.flaps_down then set_flaps(flap_sw + 1, true); da20_click()
    elseif command == device_commands.trim then trim_sw = (value > 0.5 and 1) or (value < -0.5 and -1) or 0
    elseif command == device_commands.trim_up then trim_key = 1
    elseif command == device_commands.trim_down then trim_key = -1
    elseif command == device_commands.trim_stop then trim_key = 0
    elseif command == device_commands.park_brake then set_park(as_bool(value), false); da20_click()
    elseif command == device_commands.park_brake_toggle then set_park(not park, true); da20_click()
    elseif command == device_commands.canopy then set_canopy(as_bool(value), false); da20_click()
    elseif command == device_commands.canopy_toggle then set_canopy(canopy_target < 0.5, true); da20_click()
    elseif command == device_commands.cabin_heat then pset("DA20_CABIN_HEAT", value)
    elseif command == device_commands.defrost then pset("DA20_DEFROST", value)
    end
end

function update()
    -- trim: rocker on the console or keyboard (rocker forward = nose down)
    local t = trim_sw ~= 0 and trim_sw or trim_key
    pset("DA20_TRIM_SW", t)
    pset("DA20_TRIM_ROCKER", t)

    -- canopy torn off by the airflow (flight model): nothing left to open, close or lock
    if pget("DA20_CANOPY_GONE") > 0.5 then
        canopy_target = 1
        canopy, latch = 1, 1
    end
    -- opening: levers back, then the canopy goes up (~2.5 s); closing: canopy down, then the levers go forward and lock it
    if canopy_target > 0 and latch < 1 then latch = math.min(1, latch + DT / 0.6)
    elseif canopy_target == 0 and canopy <= 0 and latch > 0 then latch = math.max(0, latch - DT / 0.6)
    elseif canopy < canopy_target then canopy = math.min(canopy_target, canopy + DT / 2.5)
    elseif canopy > canopy_target then canopy = math.max(canopy_target, canopy - DT / 2.5) end
    canopy_locked = latch <= 0.02 and canopy <= 0.001
    pset("DA20_CANOPY", canopy)
    pset("DA20_CANOPY_LATCH", latch)

    local powered = bus_ok()
    pset("DA20_ANN_CANOPY", (powered and not canopy_locked) and 1 or 0)

    -- flap position lights: CRUISE green, T/O and LDG yellow; two lights = in transit
    local f = pget("DA20_FLAP_POS")
    local lit = powered and cb_in("FLAPS")
    local c, to, l = 0, 0, 0
    if lit then
        if f < 0.02 then c = 1
        elseif f < 0.31 then c, to = 1, 1
        elseif f < 0.35 then to = 1
        elseif f < 0.98 then to, l = 1, 1
        else l = 1 end
    end
    pset("DA20_FLAP_LT_CRUISE", c); pset("DA20_FLAP_LT_TO", to); pset("DA20_FLAP_LT_LDG", l)

    -- digital trim indicator (LED bar), T/O mark at +0.3
    local tpwr = powered and cb_in("TRIM")
    -- ten green LEDs, nose down (bottom) to nose up (top): one LED lit at its position, two between positions
    -- (19 steps); no power: none lit
    local step = math.floor((clamp(pget("DA20_TRIM_POS"), -1, 1) + 1) / 2 * 18 + 0.5)
    pset("DA20_TRIM_IND", tpwr and (step / 9 - 1) or -1.2)
    pset("DA20_TRIM_IND_PWR", tpwr and 1 or 0)
end

da20_link_install("FLIGHT_CTRL", DT)
need_to_be_closed = false
