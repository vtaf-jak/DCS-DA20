-- DCS electrical system, used only as the supply of the two DCS radios: its battery bus follows the aircraft's avionics bus
-- (whether a radio is switched on is decided in the DLL)
local dev = GetSelf()
make_default_activity(0.2)
local av = get_param_handle("DA20_AV_BUS_V")
local on = nil

function post_initialize()
    dev:DC_Battery_on(true)
    on = true
end

function SetCommand(command, value) end

function update()
    local want = (tonumber(av:get()) or 0) > 9.0
    if want ~= on then on = want; dev:DC_Battery_on(want) end
end

need_to_be_closed = false
