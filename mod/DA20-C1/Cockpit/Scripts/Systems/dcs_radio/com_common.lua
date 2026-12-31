-- One of DCS's own radios (class avUHF_ARC_164), given the civil VHF COM band: the radio ATC and the radio menu really use.
-- It has no controls of its own: the flight model DLL (efm/src/radio_link.cpp) powers it, tunes it and switches its receiver
-- and transmitter from the GNS 430W / SL40 and the GMA 340.
dofile(LockOn_Options.common_script_path .. "Radio.lua")
dofile(LockOn_Options.common_script_path .. "mission_prepare.lua")

local dev = GetSelf()
device_timer_dt = 1.0

-- receiver and transmitter: 2 uV for 10 dB (S+N)/N, 25 kHz channels, 10 W carrier (GNS 430W COM / SL40 data sheets)
innerNoise         = getInnerNoise(2.0E-6, 10.0)   -- V/m
frequency_accuracy = 500.0                         -- Hz
band_width         = 12E3                          -- Hz
power              = 10.0                          -- W
goniometer = { isLagElement = true, T1 = 0.3, bias = { { valmin = 0.0, valmax = 2 * math.pi, bias = 0.0 } } }
agr = {
    input_signal_deviation   = rangeUtoDb(4E-6, 0.5),
    output_signal_deviation  = 6,
    input_signal_linear_zone = 10.0,
    regulation_time          = 0.25,
}

GUI = {
    range = { min = 118.0E6, max = 136.975E6, step = 25E3 },
    displayName = DA20_COM_TITLE,
    AM = true,
    FM = false,
}

-- the address of this device's object for the DLL, as "p<hex>" (the letter keeps DCS from reading it as a number)
local obj = get_param_handle(DA20_COM_PARAM)
obj:set("-")

function post_initialize()
    pcall(function() dev:set_modulation(MODULATION_AM) end)
    local hex = string.match(tostring(dev.link), "(%x+)%s*$")
    if hex then obj:set("p" .. hex) end
end

function SetCommand(command, value) end

need_to_be_closed = false
