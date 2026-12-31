-- Panel clock and Hobbs meter text
dofile(LockOn_Options.script_path .. "Systems/da20_common.lua")
dofile(LockOn_Options.script_path .. "Systems/crew_status.lua")
local dev = GetSelf()
make_default_activity(0.5)
dev:listen_command(device_commands.crew_take)

-- weights from the mission editor (options of the aircraft): the flight model adds them. (+ 1000: 0 means not set)
local WEIGHTS = { PilotWeight = "DA20_W_PILOT", PassengerWeight = "DA20_W_RIGHT", BaggageWeight = "DA20_W_BAG", NetCrewControlPriority = "DA20_CTL_PRIO" }
function post_initialize()
    for n, p in pairs(WEIGHTS) do
        local ok, v = pcall(function() return get_aircraft_property(n) end)
        v = ok and tonumber(v)
        if v then pset(p, v + 1000) end
    end
end
local MTOW, clock_t, heavy = 800, 0, false
local function overweight()
    clock_t = clock_t + 0.5
    if clock_t < 6 or pget("DA20_WOW") < 0.5 then return end
    local m = pget("DA20_MASS_KG")
    if m > MTOW + 1.5 and not heavy and print_message_to_user then
        pcall(print_message_to_user, string.format("DA20: %d kg, %d kg over the maximum take-off mass. Less fuel or baggage in the Mission Editor", m + 0.5, m - MTOW + 0.5))
    end
    heavy = m > MTOW + 1.5 or (heavy and m > MTOW - 5)
end

-- take the controls with the key binding of version 1.0 (link_config.lua, DA20_DCS_HANDOVER = false); otherwise C goes to DCS and to the flight model DLL
function SetCommand(command, value)
    if command == device_commands.crew_take and value > 0 then da20_crew_take() end
end

-- the wheels of a counter showing v; a wheel turns on during the last tenth of the way of the one to its right
local function wheels(name, n, v, geared)
    v = math.max(0, v) % 10 ^ n
    local f = v % 1
    local turn = clamp((f - 0.9) / 0.1, 0, 1)
    v = math.floor(v + 1e-6)
    for k = n, 1, -1 do
        local d = v % 10
        pset(name .. k, (d + ((geared and k == n) and f or turn)) / 10 % 1)
        if d ~= 9 then turn = 0 end
        v = math.floor(v / 10)
    end
end
local hours, hourglass = nil, 0
function update()
    da20_crew_status()
    overweight()
    local t = get_absolute_model_time() or 0
    local h = (t / 3600) % 12
    local m = (t / 60) % 60
    pset("DA20_CLOCK_H", h / 12)
    pset("DA20_CLOCK_M", m / 60)
    -- hour meter: engine hours counted and kept between flights by the flight model (DA20_hours.txt in the mod folder). Five wheels,
    -- the last one tenths. The counter in the rpm gauge has six, the last two tenths and hundredths; it is driven by a gear, so its
    -- last wheel moves all the time
    wheels("DA20_HOBBS_W", 5, pget("DA20_HOBBS") * 10, false)
    wheels("DA20_TACH_W", 6, pget("DA20_TACH_HOURS") * 100, true)
    -- its little wheel with the hourglasses moves on as long as it counts
    local now = pget("DA20_HOBBS")
    if hours and now > hours then hourglass = (hourglass + 1 / 96) % 1 end
    hours = now
    pset("DA20_HOBBS_RUN", hourglass)
end

need_to_be_closed = false
