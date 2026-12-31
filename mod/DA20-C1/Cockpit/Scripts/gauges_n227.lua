-- Extra needles of the N227-based cockpit: standby attitude indicator (pitch slides the horizon card, roll turns
-- the card and the bank-scale disc). Parameters written by Systems/stby.lua (radians).
local function pgauge(name, arg, param, input, output)
    local g = CreateGauge("parameter")
    g.arg_number = arg
    g.input = input
    g.output = output
    g.parameter_name = param
    _G["gauge_" .. name] = g
end

pgauge("STBY_ATT_PITCH", 314, "DA20_STBY_ATT_PITCH", {-0.5236, 0.5236}, {-1, 1})
pgauge("STBY_ATT_ROLL", 315, "DA20_STBY_ATT_ROLL", {-3.1416, 3.1416}, {-1, 1})
pgauge("STBY_ATT_FLAG", 316, "DA20_STBY_ATT_FLAG", {0, 1}, {0, 1})
pgauge("STBY_SLIP", 317, "DA20_SLIP", {-1, 1}, {-1, 1})
-- TRAFFIC annunciator on the MUTE plate (lit while the TAS has a traffic advisory)
pgauge("TFC_LAMP", 169, "DA20_TFC_LAMP", {0, 1}, {0, 1})
